/// Mode « hôte » du partage entre téléphones : ce téléphone joue le rôle du
/// PC. Il expose la même API HTTP que le serveur SenIci du PC (ping, pair,
/// files, upload, download), si bien que le téléphone invité utilise son
/// client habituel sans modification.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:mime/mime.dart';
import 'package:permission_handler/permission_handler.dart';

import 'storage.dart';

/// Fichier échangé pendant la session de partage.
class HostedFile {
  HostedFile({
    required this.id,
    required this.name,
    required this.size,
    required this.mimeType,
    required this.path,
    required this.toGuest,
    required this.source,
  }) : at = DateTime.now();

  final String id;
  final String name;
  final int size;
  final String mimeType;
  final String path;

  /// Vrai : envoyé par ce téléphone à l'invité. Faux : reçu de l'invité.
  final bool toGuest;
  final String source;
  final DateTime at;

  /// Même format que le serveur du PC. Côté invité, « pc-to-mobile »
  /// signifie « reçu de l'hôte ».
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'size': size,
        'mime_type': mimeType,
        'direction': toGuest ? 'pc-to-mobile' : 'mobile-to-pc',
        'uploaded_at': at.toUtc().toIso8601String(),
        'source': source,
      };
}

class PhoneHost extends ChangeNotifier {
  PhoneHost() {
    _native.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'stoppedByUser': // bouton « Arrêter » de la notification
          await stop(fromNotification: true);
        case 'openShare': // notification touchée
          onOpenRequest?.call();
      }
    });
    addListener(_syncNotification);
  }

  static const defaultPort = 8443;

  /// Service Android de premier plan (voir ShareService.kt) : garde le
  /// partage actif quand l'application est en arrière-plan.
  static const _native = MethodChannel('senici/share');

  /// Appelé quand l'utilisateur touche la notification « Partage actif ».
  VoidCallback? onOpenRequest;
  String? _notifText;

  HttpServer? _server;
  String token = '';
  String? ip;
  int port = defaultPort;

  /// Nom de l'appareil invité (dès qu'il s'est appairé).
  String? guestName;
  DateTime? _lastSeen;
  Timer? _presence;

  final List<HostedFile> files = [];

  /// Réceptions en cours : nom → progression (0..1, ou null si inconnue).
  final Map<String, double?> receiving = {};

  bool get running => _server != null;

  /// Invité vu dans les 8 dernières secondes (il interroge toutes les 2 s).
  bool get guestOnline =>
      guestName != null && _lastSeen != null && DateTime.now().difference(_lastSeen!) < const Duration(seconds: 8);

  String get address => '$ip:$port';

  /// Contenu du QR code : même format que celui du PC.
  String get pairingUrl => 'http://$address/app/?token=$token';

  List<HostedFile> get received => files.where((f) => !f.toGuest).toList();

  // ------------------------------------------------------------ Démarrage

  /// Démarre le serveur. Renvoie un message d'erreur, ou null si tout va bien.
  Future<String?> start() async {
    if (running) return null;
    ip = await localIp();
    if (ip == null) {
      return "Aucun réseau local. Activez le WiFi, ou le point d'accès mobile de l'un des deux téléphones.";
    }
    token = _randomToken();
    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, defaultPort, shared: false);
    } on SocketException {
      // Port occupé (ex. une autre application) : port libre au hasard.
      _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    }
    port = _server!.port;
    _server!.listen(_handle, onError: (_) {});
    _presence = Timer.periodic(const Duration(seconds: 3), (_) => notifyListeners());
    await _startService();
    notifyListeners();
    return null;
  }

  // ------------------------------------------------------------ Notification

  Future<void> _startService() async {
    if (!Platform.isAndroid) return;
    // Android 13+ : sans cette autorisation le service tourne quand même,
    // mais la notification (et son bouton « Arrêter ») reste invisible.
    try {
      await Permission.notification.request();
    } catch (_) {}
    _notifText = _statusText;
    try {
      await _native.invokeMethod('start', {'title': _notifTitle, 'text': _notifText});
    } catch (_) {
      // Service indisponible : le partage marche tant que l'app est ouverte.
    }
  }

  static const _notifTitle = 'SenIci · Partage actif';

  String get _statusText {
    if (receiving.isNotEmpty) {
      final p = receiving.values.first;
      return 'Réception : ${receiving.keys.first}${p != null ? ' (${(p * 100).round()} %)' : ''}';
    }
    if (guestOnline) return 'Connecté à ${guestName ?? 'un téléphone'}';
    return "En attente de l'autre téléphone";
  }

  void _syncNotification() {
    if (!running || !Platform.isAndroid) return;
    final t = _statusText;
    if (t == _notifText) return;
    _notifText = t;
    _native.invokeMethod('update', {'title': _notifTitle, 'text': t}).catchError((_) => null);
  }

  /// Le réseau a pu changer (point d'accès activé après coup…) : le serveur
  /// écoute sur toutes les interfaces, seule l'adresse du QR est à revoir.
  Future<void> refreshIp() async {
    if (!running) return;
    final now = await localIp();
    if (now != null && now != ip) {
      ip = now;
      notifyListeners();
    }
  }

  Future<void> stop({bool fromNotification = false}) async {
    _presence?.cancel();
    _presence = null;
    await _server?.close(force: true);
    _server = null;
    guestName = null;
    _lastSeen = null;
    receiving.clear();
    files.clear();
    _notifText = null;
    if (!fromNotification && Platform.isAndroid) {
      await _native.invokeMethod('stop').catchError((_) => null);
    }
    notifyListeners();
  }

  /// Fichiers que ce téléphone met à disposition de l'invité.
  void share(List<File> list) {
    for (final f in list) {
      final name = f.uri.pathSegments.isEmpty ? 'fichier' : Uri.decodeComponent(f.uri.pathSegments.last);
      int size;
      try {
        size = f.lengthSync();
      } catch (_) {
        continue;
      }
      files.insert(
        0,
        HostedFile(
          id: _randomToken(12),
          name: name,
          size: size,
          mimeType: lookupMimeType(name) ?? 'application/octet-stream',
          path: f.path,
          toGuest: true,
          source: DeviceStorage.deviceName,
        ),
      );
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _presence?.cancel();
    _server?.close(force: true);
    super.dispose();
  }

  // ------------------------------------------------------------ Réseau

  /// Adresse IPv4 du téléphone sur le WiFi ou sur son point d'accès.
  static Future<String?> localIp() async {
    try {
      final ifaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
      String? fallback;
      for (final i in ifaces) {
        // Données mobiles (rmnet, ccmni…) : inutilisables entre deux téléphones.
        final n = i.name.toLowerCase();
        if (n.startsWith('rmnet') || n.startsWith('ccmni') || n.startsWith('dummy') || n.startsWith('tun')) continue;
        for (final a in i.addresses) {
          if (a.isLoopback || !_isPrivate(a.address)) continue;
          if (n.startsWith('wlan') || n.startsWith('ap') || n.startsWith('swlan') || n.startsWith('eth')) {
            return a.address;
          }
          fallback ??= a.address;
        }
      }
      return fallback;
    } catch (_) {
      return null;
    }
  }

  static bool _isPrivate(String ip) {
    final p = ip.split('.').map(int.tryParse).toList();
    if (p.length != 4 || p.contains(null)) return false;
    return p[0] == 10 || (p[0] == 172 && p[1]! >= 16 && p[1]! <= 31) || (p[0] == 192 && p[1] == 168);
  }

  static String _randomToken([int len = 8]) {
    const chars = 'abcdefghjkmnpqrstuvwxyz23456789';
    final r = Random.secure();
    return List.generate(len, (_) => chars[r.nextInt(chars.length)]).join();
  }

  // ------------------------------------------------------------ Routes

  Future<void> _handle(HttpRequest req) async {
    try {
      req.response.headers.set('Access-Control-Allow-Origin', '*');
      final path = req.uri.path;
      final method = req.method;

      if (path == '/api/ping') return await _json(req, {'status': 'ok', 'app': 'fts', 'kind': 'phone'});
      if (path == '/api/session') return await _json(req, {'detail': 'Scannez le QR code du téléphone.'}, 404);
      if (path == '/api/pair' && method == 'POST') return await _pair(req);

      if (!_authorized(req)) return await _json(req, {'detail': 'Session expirée. Scannez à nouveau le QR code.'}, 401);
      _seen();

      if (path == '/api/files' && method == 'GET') {
        return await _json(req, {'files': files.map((f) => f.toJson()).toList()});
      }
      if (path == '/api/upload' && method == 'POST') return await _upload(req);
      if (path.startsWith('/api/download/') && method == 'GET') {
        return await _download(req, path.substring('/api/download/'.length));
      }
      return await _json(req, {'detail': 'Introuvable'}, 404);
    } catch (e) {
      try {
        await _json(req, {'detail': 'Erreur : $e'}, 500);
      } catch (_) {}
    }
  }

  bool _authorized(HttpRequest req) {
    final h = req.headers.value(HttpHeaders.authorizationHeader) ?? '';
    final t = h.startsWith('Bearer ') ? h.substring(7) : (req.uri.queryParameters['token'] ?? '');
    return t.isNotEmpty && t == token;
  }

  void _seen() {
    final wasOnline = guestOnline;
    _lastSeen = DateTime.now();
    if (!wasOnline) notifyListeners();
  }

  Future<void> _pair(HttpRequest req) async {
    final body = await utf8.decodeStream(req);
    String? tk;
    try {
      tk = (jsonDecode(body) as Map)['token']?.toString();
    } catch (_) {}
    if (tk != token) {
      return _json(req, {'detail': 'Code expiré. Scannez le nouveau QR code affiché sur le téléphone.'}, 401);
    }
    final ua = req.headers.value('x-device') ?? '';
    guestName = ua.isNotEmpty ? ua : 'Téléphone invité';
    _seen();
    notifyListeners();
    return await _json(req, {'status': 'paired', 'host': DeviceStorage.deviceName});
  }

  Future<void> _upload(HttpRequest req) async {
    final ct = req.headers.contentType;
    final boundary = ct?.parameters['boundary'];
    if (ct?.mimeType != 'multipart/form-data' || boundary == null) {
      return _json(req, {'detail': 'Aucun fichier fourni'}, 400);
    }
    final total = req.contentLength;
    var read = 0;
    final counted = req.map<List<int>>((chunk) {
      read += chunk.length;
      return chunk;
    });

    final fields = <String, String>{};
    final saved = <HostedFile>[];
    await for (final part in MimeMultipartTransformer(boundary).bind(counted)) {
      final disp = HeaderValue.parse(part.headers['content-disposition'] ?? '');
      final field = disp.parameters['name'] ?? '';
      final filename = disp.parameters['filename'];
      if (filename == null) {
        fields[field] = await utf8.decodeStream(part);
        continue;
      }
      final name = _safeName(filename);
      final dir = await DeviceStorage.downloadDir();
      final target = await DeviceStorage.uniquePath(dir, name);
      final out = File(target).openWrite();
      receiving[name] = total > 0 ? 0 : null;
      notifyListeners();
      var lastTick = DateTime.now();
      try {
        await for (final data in part) {
          out.add(data);
          if (total > 0 && DateTime.now().difference(lastTick) > const Duration(milliseconds: 200)) {
            lastTick = DateTime.now();
            receiving[name] = read / total;
            _seen();
            notifyListeners();
          }
        }
        await out.close();
      } catch (_) {
        // Envoi annulé ou connexion coupée : on ne garde pas un fichier tronqué.
        await out.close().catchError((_) {});
        await File(target).delete().catchError((_) => File(target));
        receiving.remove(name);
        notifyListeners();
        rethrow;
      }
      receiving.remove(name);
      final f = HostedFile(
        id: _randomToken(12),
        name: target.split('/').last,
        size: await File(target).length(),
        mimeType: part.headers['content-type'] ?? lookupMimeType(name) ?? 'application/octet-stream',
        path: target,
        toGuest: false,
        source: fields['source'] ?? guestName ?? '',
      );
      files.insert(0, f);
      saved.add(f);
      notifyListeners();
    }
    if (saved.isEmpty) return _json(req, {'detail': 'Aucun fichier fourni'}, 400);
    if (fields['source']?.isNotEmpty ?? false) guestName = fields['source'];
    return _json(req, {...saved.first.toJson(), 'files': saved.map((f) => f.toJson()).toList()});
  }

  Future<void> _download(HttpRequest req, String id) async {
    final f = files.where((x) => x.id == id).firstOrNull;
    final file = f == null ? null : File(f.path);
    if (f == null || !await file!.exists()) return _json(req, {'detail': 'Fichier introuvable'}, 404);
    final res = req.response;
    final inline = req.uri.queryParameters['inline'] == '1';
    res.headers
      ..contentType = ContentType.parse(f.mimeType)
      ..contentLength = await file.length()
      ..set('Content-Disposition',
          "${inline ? 'inline' : 'attachment'}; filename*=UTF-8''${Uri.encodeComponent(f.name)}");
    await res.addStream(file.openRead());
    await res.close();
  }

  /// Nom de fichier sans chemin ni caractères interdits.
  static String _safeName(String raw) {
    var n = raw.replaceAll('\\', '/').split('/').last.trim();
    n = n.replaceAll(RegExp(r'[<>:"|?*\x00-\x1F]'), '_');
    if (n.isEmpty || n == '.' || n == '..') n = 'fichier';
    return n;
  }

  Future<void> _json(HttpRequest req, Object data, [int status = 200]) async {
    final res = req.response
      ..statusCode = status
      ..headers.contentType = ContentType.json;
    res.write(jsonEncode(data));
    await res.close();
  }
}
