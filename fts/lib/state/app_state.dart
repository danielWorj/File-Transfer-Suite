/// État global de l'application mobile : connexion au PC, fichiers de la
/// session, file d'envoi et téléchargements.
library;

import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';

import '../core/api.dart';
import '../core/phone_host.dart';
import '../core/storage.dart';
import 'transfer_batch.dart';

export 'transfer_batch.dart';

enum ConnStatus { disconnected, connecting, connected }

enum UploadStatus { waiting, running, done, failed }

class UploadTask {
  UploadTask(this.file) : name = file.uri.pathSegments.isEmpty ? 'fichier' : Uri.decodeComponent(file.uri.pathSegments.last), size = _len(file);
  final File file;
  final String name;
  final int size;
  UploadStatus status = UploadStatus.waiting;
  double progress = 0;
  String error = '';
  DateTime at = DateTime.now();
  CancelToken? cancel;

  /// Ligne correspondante dans la fenêtre de progression.
  BatchItem? item;

  static int _len(File f) {
    try {
      return f.lengthSync();
    } catch (_) {
      return 0;
    }
  }
}

class AppState extends ChangeNotifier {
  final FtsApi api = FtsApi();

  /// Partage entre téléphones, côté hôte. Vit aussi longtemps que l'app :
  /// le partage continue quand on quitte son écran (service Android).
  final PhoneHost host = PhoneHost();

  // ------------------------------------------------------------ Connexion
  ConnStatus status = ConnStatus.disconnected;
  bool realtime = false;
  String hostName = '';
  String get address => api.baseUrl?.replaceFirst(RegExp(r'^https?://'), '') ?? '';
  bool get connected => status == ConnStatus.connected;

  /// Message à afficher une fois (toast), puis effacé par l'UI.
  String? notice;
  bool noticeIsError = false;
  bool noticeIsSuccess = false;

  void _notify(String msg, {bool error = false, bool success = false}) {
    notice = msg;
    noticeIsError = error;
    noticeIsSuccess = success && !error;
    notifyListeners();
  }

  String? takeNotice() {
    final n = notice;
    notice = null;
    return n;
  }

  Future<String?> pair(String input) async {
    status = ConnStatus.connecting;
    notifyListeners();
    try {
      final p = await api.pair(input, device: DeviceStorage.deviceName, deviceId: DeviceStorage.installId);
      hostName = p.hostName;
      status = ConnStatus.connected;
      downloaded.clear();
      uploads.clear();
      notifyListeners();
      if (p.isPhone) {
        // Le téléphone hôte n'a pas de Socket.IO : on interroge sa liste.
        _startPolling();
      } else {
        api.connectSocket(
          device: DeviceStorage.deviceName,
          onFiles: (f) {
            files = f;
            notifyListeners();
          },
          onNewFile: (f) {
            if (f.fromPc) _notify('Nouveau fichier $fromPeer : ${f.name}');
          },
          onExpired: () => _expire(),
          onConnection: (ok) {
            realtime = ok;
            notifyListeners();
          },
        );
      }
      await refresh();
      return null;
    } on ApiException catch (e) {
      status = ConnStatus.disconnected;
      notifyListeners();
      return e.message;
    } catch (e) {
      status = ConnStatus.disconnected;
      notifyListeners();
      return 'Connexion impossible : $e';
    }
  }

  /// Connecté à un autre téléphone (partage entre téléphones).
  bool get isPhone => api.isPhone;

  /// « le PC » / « le téléphone », « du PC » / « du téléphone ».
  String get peer => api.peer;
  String get fromPeer => isPhone ? 'du téléphone' : 'du PC';

  // ------------------------------------------------------------ Interrogation
  Timer? _poll;
  int _pollFailures = 0;

  void _startPolling() {
    _poll?.cancel();
    _pollFailures = 0;
    realtime = true;
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _pollOnce());
  }

  Future<void> _pollOnce() async {
    if (!connected) return;
    try {
      final before = files.map((f) => f.id).toSet();
      final list = await api.listFiles();
      final fresh = list.where((f) => f.fromPc && !before.contains(f.id)).toList();
      files = list;
      _pollFailures = 0;
      realtime = true;
      if (fresh.isNotEmpty) {
        _notify(fresh.length == 1
            ? 'Nouveau fichier du téléphone : ${fresh.first.name}'
            : '${fresh.length} nouveaux fichiers du téléphone');
      } else {
        notifyListeners();
      }
    } catch (e) {
      if (_handle(e)) return;
      _pollFailures++;
      realtime = false;
      notifyListeners();
      // ~20 s sans réponse : l'hôte a fermé l'écran de partage.
      if (_pollFailures >= 10) {
        disconnect();
        _notify("L'autre téléphone a arrêté le partage.", error: true);
      }
    }
  }

  void disconnect() {
    _poll?.cancel();
    _poll = null;
    for (final u in uploads) {
      u.cancel?.cancel();
    }
    _stopBatch();
    api.reset();
    status = ConnStatus.disconnected;
    realtime = false;
    files = [];
    notifyListeners();
  }

  void _expire() {
    if (!connected) return;
    final who = peer; // disconnect() remet api.isPhone à faux
    disconnect();
    _notify('Session expirée. Scannez à nouveau le QR code affiché sur $who.', error: true);
  }

  /// Toute erreur 401 signifie que la session a été réinitialisée côté PC.
  bool _handle(Object e) {
    if (e is ApiException && e.isAuth) {
      _expire();
      return true;
    }
    return false;
  }

  // ------------------------------------------------------------ Fichiers
  List<TransferFile> files = [];
  List<TransferFile> get received => files.where((f) => f.fromPc).toList();
  List<TransferFile> get sent => files.where((f) => !f.fromPc).toList();

  Future<void> refresh() async {
    if (!connected) return;
    try {
      files = await api.listFiles();
      notifyListeners();
    } catch (e) {
      if (!_handle(e)) _notify('$e', error: true);
    }
  }

  // ------------------------------------------------------------ Téléchargements
  /// id → chemin local du fichier enregistré.
  final Map<String, String> downloaded = {};

  /// id → progression (0..1) des téléchargements en cours.
  final Map<String, double> downloading = {};
  bool bulkRunning = false;

  bool isDownloaded(TransferFile f) {
    final p = downloaded[f.id];
    return p != null && File(p).existsSync();
  }

  List<TransferFile> get pendingDownloads => received.where((f) => !isDownloaded(f)).toList();
  int get newCount => pendingDownloads.length;

  final Map<String, CancelToken> _dlCancel = {};

  /// Enregistre le fichier dans Téléchargements/SenIci. Retourne le chemin.
  /// La progression s'affiche dans la fenêtre de transfert.
  Future<String?> download(TransferFile f) async {
    if (isDownloaded(f)) return downloaded[f.id];
    if (downloading.containsKey(f.id)) return null;
    final item = _track('d:${f.id}', f.name, f.size, upload: false);
    if (item.status == ItemStatus.cancelled) return null;
    final cancel = CancelToken();
    _dlCancel[f.id] = cancel;
    downloading[f.id] = 0;
    item.status = ItemStatus.running;
    notifyListeners();
    try {
      final dir = await DeviceStorage.downloadDir();
      batch?.savedIn = DeviceStorage.prettyPath(dir.path);
      final path = await DeviceStorage.uniquePath(dir, f.name);
      await api.download(f.id, path, cancel: cancel, onProgress: (p) {
        downloading[f.id] = p;
        _progress(item, p);
      });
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
        _handle(e);
      }
      return null;
    } finally {
      _dlCancel.remove(f.id);
      downloading.remove(f.id);
      _itemFinished();
    }
  }

  /// « Tout télécharger » : enregistre tous les fichiers reçus pas encore
  /// téléchargés, l'un après l'autre, dans une seule fenêtre de progression.
  Future<void> downloadAll() async {
    if (bulkRunning) return;
    final todo = pendingDownloads;
    if (todo.isEmpty) return;
    bulkRunning = true;
    // Tous les fichiers sont annoncés d'avance : progression globale juste.
    for (final f in todo) {
      _track('d:${f.id}', f.name, f.size, upload: false);
    }
    notifyListeners();
    for (final f in todo) {
      if (!connected) break;
      if (batch?.find('d:${f.id}')?.status == ItemStatus.cancelled) continue;
      await download(f);
    }
    bulkRunning = false;
    notifyListeners();
  }

  /// Copie locale pour l'aperçu (fichier déjà enregistré, sinon cache).
  Future<String?> localCopy(TransferFile f, {void Function(double)? onProgress}) async {
    if (isDownloaded(f)) return downloaded[f.id];
    try {
      final dir = await DeviceStorage.previewDir();
      final path = '${dir.path}/${f.id}_${f.name}';
      if (await File(path).exists()) return path;
      await api.download(f.id, path, onProgress: onProgress);
      return path;
    } catch (e) {
      _handle(e);
      rethrow;
    }
  }

  // ------------------------------------------------------------ Envois
  final List<UploadTask> uploads = [];
  bool _pumping = false;

  List<UploadTask> get activeUploads => uploads.where((u) => u.status != UploadStatus.done).toList();
  List<UploadTask> get failedUploads => uploads.where((u) => u.status == UploadStatus.failed).toList();

  void enqueue(List<File> list) {
    if (list.isEmpty) return;
    for (final t in list.map(UploadTask.new)) {
      t.item = _track('u:${identityHashCode(t)}', t.name, t.size, upload: true);
      uploads.add(t);
    }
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

  void cancelUpload(UploadTask t) {
    if (t.status == UploadStatus.running) t.cancel?.cancel();
    uploads.remove(t);
    if (t.item?.active ?? false) t.item!.status = ItemStatus.cancelled;
    _itemFinished();
  }

  // ------------------------------------------------------------ Fenêtre de progression
  /// Lot en cours (ou terminé, tant que la fenêtre est ouverte).
  TransferBatch? batch;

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
    for (final u in uploads.where((u) => u.status != UploadStatus.done).toList()) {
      cancelUpload(u);
    }
    _stopBatch();
    notifyListeners();
  }

  void _stopBatch() {
    for (final c in _dlCancel.values) {
      c.cancel();
    }
    for (final i in batch?.items ?? const <BatchItem>[]) {
      if (i.status == ItemStatus.waiting) i.status = ItemStatus.cancelled;
    }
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
      while (connected) {
        final next = uploads.where((u) => u.status == UploadStatus.waiting).firstOrNull;
        if (next == null) break;
        next
          ..status = UploadStatus.running
          ..progress = 0
          ..cancel = CancelToken();
        next.item?.status = ItemStatus.running;
        notifyListeners();
        try {
          await api.upload(
            next.file,
            source: DeviceStorage.deviceName,
            cancel: next.cancel,
            onProgress: (p) {
              next.progress = p;
              final item = next.item;
              item != null ? _progress(item, p) : notifyListeners();
            },
          );
          next
            ..status = UploadStatus.done
            ..at = DateTime.now();
          next.item?.status = ItemStatus.done;
        } catch (e) {
          if (!uploads.contains(next)) continue; // annulé
          if (_handle(e)) break;
          next
            ..status = UploadStatus.failed
            ..error = '$e'
            ..at = DateTime.now();
          next.item
            ?..status = ItemStatus.failed
            ..error = '$e';
        }
        _itemFinished();
      }
    } finally {
      _pumping = false;
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    api.reset();
    super.dispose();
  }
}

/// Accès à l'état depuis n'importe quel widget.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppState read(BuildContext context) =>
      (context.getElementForInheritedWidgetOfExactType<AppScope>()!.widget as AppScope).notifier!;
}
