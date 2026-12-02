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

  void _notify(String msg, {bool error = false}) {
    notice = msg;
    noticeIsError = error;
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

  /// Enregistre le fichier dans Téléchargements/SenIci. Retourne le chemin.
  Future<String?> download(TransferFile f, {bool silent = false}) async {
    if (isDownloaded(f)) return downloaded[f.id];
    if (downloading.containsKey(f.id)) return null;
    downloading[f.id] = 0;
    notifyListeners();
    try {
      final dir = await DeviceStorage.downloadDir();
      final path = await DeviceStorage.uniquePath(dir, f.name);
      await api.download(f.id, path, onProgress: (p) {
        downloading[f.id] = p;
        notifyListeners();
      });
      downloaded[f.id] = path;
      if (!silent) _notify('Enregistré dans ${DeviceStorage.prettyPath(dir.path)}');
      return path;
    } catch (e) {
      if (!_handle(e)) _notify('Échec du téléchargement de ${f.name} : $e', error: true);
      return null;
    } finally {
      downloading.remove(f.id);
      notifyListeners();
    }
  }

  /// « Tout télécharger » : enregistre tous les fichiers reçus pas encore
  /// téléchargés, l'un après l'autre.
  Future<void> downloadAll() async {
    if (bulkRunning) return;
    final todo = pendingDownloads;
    if (todo.isEmpty) return;
    bulkRunning = true;
    notifyListeners();
    var ok = 0;
    for (final f in todo) {
      if (!connected) break;
      if (await download(f, silent: true) != null) ok++;
    }
    bulkRunning = false;
    if (connected) {
      final dir = await DeviceStorage.downloadDir();
      _notify(ok == todo.length
          ? '$ok fichier${ok > 1 ? 's' : ''} enregistré${ok > 1 ? 's' : ''} dans ${DeviceStorage.prettyPath(dir.path)}'
          : '$ok sur ${todo.length} fichiers enregistrés.', error: ok != todo.length);
    }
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
    uploads.addAll(list.map(UploadTask.new));
    notifyListeners();
    _pump();
  }

  void retry(UploadTask t) {
    t
      ..status = UploadStatus.waiting
      ..error = ''
      ..progress = 0;
    notifyListeners();
    _pump();
  }

  void cancelUpload(UploadTask t) {
    if (t.status == UploadStatus.running) t.cancel?.cancel();
    uploads.remove(t);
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
        notifyListeners();
        try {
          await api.upload(
            next.file,
            source: DeviceStorage.deviceName,
            cancel: next.cancel,
            onProgress: (p) {
              next.progress = p;
              notifyListeners();
            },
          );
          next
            ..status = UploadStatus.done
            ..at = DateTime.now();
        } catch (e) {
          if (_handle(e)) break;
          next
            ..status = UploadStatus.failed
            ..error = '$e'
            ..at = DateTime.now();
        }
        notifyListeners();
      }
      final failed = failedUploads.length;
      if (connected && activeUploads.isEmpty && uploads.isNotEmpty) {
        _notify('Fichiers envoyés ${isPhone ? 'au téléphone' : 'au PC'}.');
      } else if (failed > 0 && activeUploads.every((u) => u.status == UploadStatus.failed)) {
        _notify('$failed envoi${failed > 1 ? 's ont' : ' a'} échoué.', error: true);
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
