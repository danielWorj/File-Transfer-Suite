/// Client réseau du serveur SenIci : celui du PC (Flask + Socket.IO) ou celui
/// d'un autre téléphone en mode partage (voir phone_host.dart).
library;

import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;

import 'format.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  bool get isAuth => statusCode == 401;
  @override
  String toString() => message;
}

enum Direction { mobileToPc, pcToMobile }

class TransferFile {
  TransferFile({
    required this.id,
    required this.name,
    required this.size,
    required this.mimeType,
    required this.direction,
    this.uploadedAt,
    this.source = '',
  });

  final String id;
  final String name;
  final int size;
  final String mimeType;
  final Direction direction;
  final DateTime? uploadedAt;
  final String source;

  FileKind get kind => kindOf(name, mimeType);
  bool get fromPc => direction == Direction.pcToMobile;

  factory TransferFile.fromJson(Map<String, dynamic> j) => TransferFile(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? 'fichier'}',
        size: (j['size'] as num?)?.toInt() ?? 0,
        mimeType: '${j['mime_type'] ?? 'application/octet-stream'}',
        direction: j['direction'] == 'pc-to-mobile' ? Direction.pcToMobile : Direction.mobileToPc,
        uploadedAt: DateTime.tryParse('${j['uploaded_at'] ?? ''}')?.toLocal(),
        source: '${j['source'] ?? ''}',
      );
}

/// Résultat d'un appairage réussi.
class Pairing {
  Pairing(this.baseUrl, this.token, this.hostName, {this.isPhone = false});
  final String baseUrl;
  final String token;
  final String hostName;

  /// Hôte = un autre téléphone (partage entre téléphones), pas le PC.
  final bool isPhone;
}

class FtsApi {
  FtsApi()
      : _dio = Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(minutes: 30),
          sendTimeout: const Duration(minutes: 30),
          validateStatus: (_) => true,
        ));

  final Dio _dio;
  sio.Socket? _socket;

  String? baseUrl;
  String? token;

  /// Connecté à un autre téléphone plutôt qu'au PC.
  bool isPhone = false;
  String get peer => isPhone ? 'le téléphone' : 'le PC';

  Map<String, String> get _auth => {'Authorization': 'Bearer $token'};

  /// URL directe d'un fichier (aperçu image / vidéo / audio en flux).
  String fileUrl(String id, {bool inline = true}) =>
      '$baseUrl/api/download/$id?token=${Uri.encodeQueryComponent(token ?? '')}${inline ? '&inline=1' : ''}';

  // ---------------------------------------------------------------- Pairing

  /// Accepte l'URL du QR code (`http://IP:PORT/app/?token=...`) ou une
  /// adresse saisie à la main (`192.168.1.20:8443`).
  Future<Pairing> pair(String input, {String device = '', String deviceId = ''}) async {
    var raw = input.trim();
    if (raw.isEmpty) throw ApiException('Adresse vide.');
    if (!raw.contains('://')) raw = 'http://$raw';
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.host.isEmpty) {
      throw ApiException("Ce QR code n'est pas un code SenIci.");
    }
    final origin = '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ':8443'}';
    var tk = uri.queryParameters['token'] ?? '';

    final ping = await _guard(() => _dio.get('$origin/api/ping'));
    if (ping.statusCode != 200) {
      throw ApiException("Aucun serveur SenIci à cette adresse.");
    }
    final phone = ping.data is Map && ping.data['kind'] == 'phone';

    if (tk.isEmpty) {
      final s = await _guard(() => _dio.get('$origin/api/session'));
      if (s.statusCode == 200 && s.data is Map) tk = '${s.data['token'] ?? ''}';
      if (tk.isEmpty) throw ApiException('Aucune session active sur le PC.');
    }

    final res = await _guard(() => _dio.post(
          '$origin/api/pair',
          data: {'token': tk},
          options: Options(contentType: Headers.jsonContentType, headers: {'X-Device': device, 'X-Device-Id': deviceId}),
        ));
    if (res.statusCode == 401) {
      throw ApiException('Code expiré. Scannez le nouveau QR code affiché sur .', statusCode: 401);
    }
    if (res.statusCode != 200) {
      throw ApiException('Connexion refusée par  (${res.statusCode}).');
    }
    // Un téléphone hôte attribue un jeton propre à chaque invité.
    final personal = res.data is Map ? '${res.data['token'] ?? ''}' : '';
    if (personal.isNotEmpty) tk = personal;
    baseUrl = origin;
    token = tk;
    isPhone = phone;
    final host = (res.data is Map ? res.data['host'] : null)?.toString() ?? uri.host;
    return Pairing(origin, tk, host, isPhone: phone);
  }

  void reset() {
    disconnectSocket();
    baseUrl = null;
    token = null;
    isPhone = false;
  }

  // ---------------------------------------------------------------- Fichiers

  Future<List<TransferFile>> listFiles() async {
    final res = await _guard(() => _dio.get('$baseUrl/api/files', options: Options(headers: _auth)));
    _check(res);
    final list = (res.data['files'] as List?) ?? const [];
    return list.map((e) => TransferFile.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<TransferFile> upload(
    File file, {
    required String source,
    void Function(double)? onProgress,
    CancelToken? cancel,
  }) async {
    final name = file.uri.pathSegments.isNotEmpty ? file.uri.pathSegments.last : 'fichier';
    final form = FormData.fromMap({
      'direction': 'mobile-to-pc',
      'source': source,
      'file': await MultipartFile.fromFile(file.path, filename: Uri.decodeComponent(name)),
    });
    final res = await _guard(() => _dio.post(
          '$baseUrl/api/upload',
          data: form,
          options: Options(headers: _auth),
          cancelToken: cancel,
          onSendProgress: (s, t) {
            if (t > 0) onProgress?.call(s / t);
          },
        ));
    _check(res);
    return TransferFile.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<void> download(
    String id,
    String savePath, {
    void Function(double)? onProgress,
    CancelToken? cancel,
  }) async {
    final res = await _guard(() => _dio.download(
          '$baseUrl/api/download/$id',
          savePath,
          options: Options(headers: _auth),
          cancelToken: cancel,
          deleteOnError: true,
          onReceiveProgress: (r, t) {
            if (t > 0) onProgress?.call(r / t);
          },
        ));
    if ((res.statusCode ?? 0) >= 300) {
      final f = File(savePath);
      if (await f.exists()) await f.delete();
      _check(res);
    }
  }

  // ---------------------------------------------------------------- Temps réel

  void connectSocket({
    required String device,
    required void Function(List<TransferFile>) onFiles,
    required void Function(TransferFile) onNewFile,
    required void Function() onExpired,
    required void Function(bool) onConnection,
  }) {
    disconnectSocket();
    final s = sio.io(
      '$baseUrl/api/ws',
      sio.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .setAuth({'token': token, 'device': device, 'kind': 'android'})
          .disableAutoConnect()
          .enableReconnection()
          .build(),
    );
    Map<String, dynamic>? unwrap(dynamic raw) {
      var v = raw;
      if (v is List && v.isNotEmpty) v = v.first;
      if (v is Map && v['data'] is Map) return Map<String, dynamic>.from(v['data'] as Map);
      if (v is Map) return Map<String, dynamic>.from(v);
      return null;
    }

    s
      ..onConnect((_) => onConnection(true))
      ..onDisconnect((_) => onConnection(false))
      ..on('files:updated', (d) {
        final list = unwrap(d)?['files'] as List?;
        if (list != null) {
          onFiles(list.map((e) => TransferFile.fromJson(Map<String, dynamic>.from(e as Map))).toList());
        }
      })
      ..on('transfer:complete', (d) {
        final m = unwrap(d);
        if (m != null) onNewFile(TransferFile.fromJson(m));
      })
      ..on('session:expired', (_) => onExpired());
    _socket = s;
    s.connect();
  }

  void disconnectSocket() {
    _socket?.dispose();
    _socket = null;
  }

  // ---------------------------------------------------------------- Aides

  Future<Response> _guard(Future<Response> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) throw ApiException('Annulé.');
      if (e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.connectionError) {
        throw ApiException(
          isPhone
              ? 'Téléphone injoignable. Vérifiez que l\'écran de partage est ouvert sur l\'autre téléphone et que les deux sont sur le même réseau.'
              : 'PC injoignable. Vérifiez que SenIci est ouvert sur l\'ordinateur et que les deux appareils sont sur le même WiFi.',
        );
      }
      throw ApiException('Erreur réseau : ${e.message ?? e.type.name}');
    }
  }

  void _check(Response res) {
    final code = res.statusCode ?? 0;
    if (code >= 200 && code < 300) return;
    final d = res.data;
    final detail = d is Map && d['detail'] != null ? '${d['detail']}' : 'Erreur serveur ($code)';
    throw ApiException(detail, statusCode: code);
  }
}
