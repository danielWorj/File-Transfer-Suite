/// État global de l'application de bureau.
library;

import 'dart:async';

import 'package:cross_file/cross_file.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';

import '../core/api.dart';
import '../platform/platform.dart' as platform;
import 'transfer_batch.dart';

export 'transfer_batch.dart';

enum ServerStatus { starting, running, error }

enum UploadStatus { waiting, running, done, failed }

class UploadTask {
  UploadTask(this.file) : name = file.name {
    file.length().then((v) => size = v).catchError((_) => 0);
  }
  final XFile file;
  final String name;
  int size = 0;
  UploadStatus status = UploadStatus.waiting;
  double progress = 0;
  String error = '';
  DateTime at = DateTime.now();
  CancelToken? cancel;

  /// Ligne correspondante dans la fenêtre de progression.
  BatchItem? item;
}

class DesktopState extends ChangeNotifier {
  DesktopApi? api;

  ServerStatus status = ServerStatus.starting;
  String error = '';
  ServerInfo? info;
  List<TransferFile> files = [];
  Timer? _health;

  bool get isWebPreview => platform.isWebPreview;

  String? notice;
  bool noticeError = false;
  bool noticeSuccess = false;
  void _notify(String m, {bool error = false, bool success = false}) {
    notice = m;
    noticeError = error;
    noticeSuccess = success && !error;
    notifyListeners();
  }

  String? takeNotice() {
    final n = notice;
    notice = null;
    return n;
  }

  List<Device> get devices => info?.devices ?? const [];
  bool get hasDevice => devices.isNotEmpty;
  List<TransferFile> get received => files.where((f) => !f.toMobile).toList();
  List<TransferFile> get sentToMobile => files.where((f) => f.toMobile).toList();
  int get volume => files.fold(0, (a, f) => a + f.size);

  // ---------------------------------------------------------------- Serveur

  Future<void> start() async {
    status = ServerStatus.starting;
    error = '';
    notifyListeners();
    try {
      final port = await platform.ensureServer();
      final a = DesktopApi('http://127.0.0.1:$port');
      api = a;
      info = await a.info();
      files = await a.listFiles();
      _connectSocket();
      status = ServerStatus.running;
      _health?.cancel();
      _health = Timer.periodic(const Duration(seconds: 10), (_) => _checkHealth());
    } catch (e) {
      status = ServerStatus.error;
      error = '$e'.replaceFirst('Exception: ', '');
    }
    notifyListeners();
  }

  void _connectSocket() {
    api!.connectSocket(
      device: info?.hostname ?? 'PC',
      onFiles: (f) {
        files = f;
        notifyListeners();
      },
      onNewFile: (f) {
        if (!f.toMobile) _notify('Fichier reçu : ${f.name}');
      },
      onDevices: _reloadInfo,
      onSessionChanged: () async {
        await _reloadInfo();
        _connectSocket();
      },
    );
  }

  Future<void> _reloadInfo() async {
    try {
      info = await api!.info();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _checkHealth() async {
    if (status != ServerStatus.running) return;
    if (await platform.serverCrashed()) {
      _notify('Le serveur s\'est arrêté. Redémarrage…', error: true);
      api?.disconnectSocket();
      await start();
    } else {
      await _reloadInfo();
    }
  }

  Future<void> regenerate() async {
    try {
      info = await api!.regenerate();
      _connectSocket();
      _notify('Nouveau code généré. Les appareils connectés doivent le scanner à nouveau.');
    } catch (e) {
      _notify('$e', error: true);
    }
  }

  Future<void> refresh() async {
    try {
      files = await api!.listFiles();
      notifyListeners();
    } catch (_) {}
  }

  // ---------------------------------------------------------------- Envoi

  final List<UploadTask> uploads = [];
  bool _pumping = false;
  List<UploadTask> get activeUploads => uploads.where((u) => u.status != UploadStatus.done).toList();
  List<UploadTask> get failedUploads => uploads.where((u) => u.status == UploadStatus.failed).toList();

  /// Chemins de fichiers ou de dossiers (Windows).
  void enqueuePaths(Iterable<String> paths) => enqueueFiles(platform.expandPaths(paths));

  Future<void> enqueueFiles(List<XFile> list) async {
    if (list.isEmpty) return;
    uploads.removeWhere((u) => u.status == UploadStatus.done);
    final tasks = list.map(UploadTask.new).toList();
    for (final t in tasks) {
      // Taille connue d'avance : progression globale juste.
      try {
        t.size = await t.file.length();
      } catch (_) {}
      t.item = _track('u:${identityHashCode(t)}', t.name, t.size, upload: true);
    }
    uploads.addAll(tasks);
    notifyListeners();
    _pump();
  }

  void retry(UploadTask t) {
    t
      ..status = UploadStatus.waiting
      ..error = ''
      ..progress = 0
      ..item = _track('u:${identityHashCode(t)}', t.name, t.size, upload: true);
    notifyListeners();
    _pump();
  }

  void cancel(UploadTask t) {
    t.cancel?.cancel();
    uploads.remove(t);
    if (t.item?.active ?? false) t.item!.status = ItemStatus.cancelled;
    _itemFinished();
  }

  void cancelAll() {
    for (final u in uploads.where((u) => u.status == UploadStatus.waiting || u.status == UploadStatus.running).toList()) {
      cancel(u);
    }
  }

  // ---------------------------------------------------------------- Fenêtre de progression

  /// Lot en cours (ou terminé, tant que la fenêtre est ouverte).
  TransferBatch? batch;
  final Map<String, CancelToken> _dlCancel = {};

  /// Ajoute un transfert au lot en cours, ou en ouvre un nouveau.
  BatchItem _track(String key, String name, int size, {required bool upload}) {
    var b = batch;
    if (b == null || b.finished) b = batch = TransferBatch();
    final existing = b.find(key);
    if (existing != null && existing.active) return existing;
    if (existing != null) b.items.remove(existing);
    final item = BatchItem(key, name, size, upload: upload);
    b.items.add(item);
    return item;
  }

  void _progress(BatchItem item, double p) {
    item.progress = p;
    batch?.tick();
    notifyListeners();
  }

  /// Fin d'un transfert : si la fenêtre est réduite et que tout est fini,
  /// le résumé s'affiche en toast.
  void _itemFinished() {
    final b = batch;
    if (b != null && b.finished && b.hidden) {
      batch = null;
      if (b.counted.isNotEmpty) _notify(b.summary, error: b.failed.isNotEmpty, success: b.failed.isEmpty);
    }
    notifyListeners();
  }

  void hideBatch() {
    batch?.hidden = true;
    _itemFinished();
  }

  void showBatch() {
    batch?.hidden = false;
    notifyListeners();
  }

  void closeBatch() {
    if (batch?.running ?? false) return;
    batch = null;
    notifyListeners();
  }

  /// « Annuler » : arrête tous les envois et téléchargements du lot.
  void cancelBatch() {
    cancelAll();
    for (final c in _dlCancel.values) {
      c.cancel();
    }
    for (final i in batch?.items ?? const <BatchItem>[]) {
      if (i.status == ItemStatus.waiting) i.status = ItemStatus.cancelled;
    }
    notifyListeners();
  }

  /// Relance les transferts en échec du lot.
  void retryFailed() {
    final b = batch;
    if (b == null) return;
    final failed = b.failed;
    batch = null;
    for (final i in failed) {
      if (i.upload) {
        final t = uploads.where((u) => u.item == i).firstOrNull;
        if (t != null) retry(t);
      } else {
        final f = files.where((f) => 'd:${f.id}' == i.key).firstOrNull;
        if (f != null) download(f);
      }
    }
    notifyListeners();
  }

  Future<void> _pump() async {
    if (_pumping) return;
    _pumping = true;
    try {
      while (true) {
        final next = uploads.where((u) => u.status == UploadStatus.waiting).firstOrNull;
        if (next == null) break;
        next
          ..status = UploadStatus.running
          ..cancel = CancelToken();
        next.item?.status = ItemStatus.running;
        notifyListeners();
        try {
          await api!.upload(
            await platform.toMultipart(next.file),
            source: info?.hostname ?? 'PC',
            cancel: next.cancel,
            onProgress: (p) {
              next.progress = p;
              final item = next.item;
              item != null ? _progress(item, p) : notifyListeners();
            },
          );
          next.status = UploadStatus.done;
          next.item?.status = ItemStatus.done;
        } catch (e) {
          if (!uploads.contains(next)) continue; // annulé
          next
            ..status = UploadStatus.failed
            ..error = '$e';
          next.item
            ?..status = ItemStatus.failed
            ..error = '$e';
        }
        next.at = DateTime.now();
        _itemFinished();
      }
    } finally {
      _pumping = false;
    }
  }

  // ---------------------------------------------------------------- Téléchargement

  final Map<String, String> downloaded = {};
  final Map<String, double> downloading = {};
  bool bulkRunning = false;

  bool isDownloaded(TransferFile f) => downloaded[f.id] != null && platform.savedExists(downloaded[f.id]!);

  /// Enregistre le fichier ; la progression s'affiche dans la fenêtre de transfert.
  Future<String?> download(TransferFile f) async {
    if (isDownloaded(f)) return downloaded[f.id];
    if (downloading.containsKey(f.id)) return null;
    final item = _track('d:${f.id}', f.name, f.size, upload: false);
    if (item.status == ItemStatus.cancelled) return null;
    final cancel = CancelToken();
    _dlCancel[f.id] = cancel;
    downloading[f.id] = 0;
    item.status = ItemStatus.running;
    batch?.savedIn = await platform.downloadDirLabel();
    notifyListeners();
    try {
      final path = await platform.saveFile(api!, f, (p) {
        downloading[f.id] = p;
        _progress(item, p);
      }, cancel: cancel);
      downloaded[f.id] = path;
      item.status = ItemStatus.done;
      return path;
    } catch (e) {
      if (cancel.isCancelled) {
        item.status = ItemStatus.cancelled;
      } else {
        item
          ..status = ItemStatus.failed
          ..error = '$e';
      }
      return null;
    } finally {
      _dlCancel.remove(f.id);
      downloading.remove(f.id);
      _itemFinished();
    }
  }

  /// « Tout télécharger » : enregistre les fichiers dans Téléchargements\SenIci
  /// puis ouvre le dossier.
  Future<void> downloadMany(List<TransferFile> list) async {
    if (bulkRunning || list.isEmpty) return;
    bulkRunning = true;
    notifyListeners();
    var ok = 0;
    if (platform.isWebPreview) {
      // Navigateur : une seule archive ZIP plutôt que N téléchargements.
      final ids = list.map((f) => f.id).join(',');
      await platform.openDownloadsUrl('${api!.baseUrl}/api/download-all?token=${Uri.encodeQueryComponent(api!.token)}&ids=$ids');
      ok = list.length;
    } else {
      // Tous les fichiers sont annoncés d'avance : progression globale juste.
      for (final f in list) {
        _track('d:${f.id}', f.name, f.size, upload: false);
      }
      notifyListeners();
      for (final f in list) {
        if (batch?.find('d:${f.id}')?.status == ItemStatus.cancelled) continue;
        if (await download(f) != null) ok++;
      }
    }
    bulkRunning = false;
    // Fin affichée dans la fenêtre de transfert (« Ouvrir le dossier »).
    if (platform.isWebPreview) {
      _notify('$ok fichier${ok > 1 ? 's' : ''} : téléchargement lancé dans le navigateur.', success: true);
    }
    notifyListeners();
  }

  Future<void> openFolder() => platform.openDownloads();

  Future<void> openWithDefault(TransferFile f) async {
    try {
      if (!await platform.openWithDefault(api!, f, downloaded[f.id])) {
        _notify('Aucune application ne peut ouvrir ce fichier.', error: true);
      }
    } catch (e) {
      _notify('$e', error: true);
    }
  }

  Future<void> deleteMany(List<TransferFile> list) async {
    for (final f in list) {
      try {
        await api!.delete(f.id);
      } catch (_) {}
    }
    await refresh();
  }

  @override
  void dispose() {
    _health?.cancel();
    api?.disconnectSocket();
    platform.stopServer();
    super.dispose();
  }
}

class StateScope extends InheritedNotifier<DesktopState> {
  const StateScope({super.key, required DesktopState state, required super.child}) : super(notifier: state);
  static DesktopState of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<StateScope>()!.notifier!;
  static DesktopState read(BuildContext c) =>
      (c.getElementForInheritedWidgetOfExactType<StateScope>()!.widget as StateScope).notifier!;
}
