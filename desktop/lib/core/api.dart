/// Client local (127.0.0.1) du serveur SenIci pour l'application de bureau.
library;

import 'package:dio/dio.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;

import 'format.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

class TransferFile {
  TransferFile({
    required this.id,
    required this.name,
    required this.size,
    required this.mimeType,
    required this.toMobile,
    this.uploadedAt,
    this.source = '',
  });

  final String id;
  final String name;
  final int size;
  final String mimeType;

  /// Vrai si le fichier a été envoyé par le PC vers le téléphone.
  final bool toMobile;
  final DateTime? uploadedAt;
  final String source;

  FileKind get kind => kindOf(name, mimeType);

  factory TransferFile.fromJson(Map<String, dynamic> j) => TransferFile(
        id: '${j['id']}',
        name: '${j['name'] ?? 'fichier'}',
        size: (j['size'] as num?)?.toInt() ?? 0,
        mimeType: '${j['mime_type'] ?? ''}',
        toMobile: j['direction'] == 'pc-to-mobile',
        uploadedAt: DateTime.tryParse('${j['uploaded_at'] ?? ''}')?.toLocal(),
        source: '${j['source'] ?? ''}',
      );
}

class Device {
  Device(this.name, this.kind, this.connectedAt);
  final String name;
  final String kind;
  final DateTime? connectedAt;

  factory Device.fromJson(Map<String, dynamic> j) =>
      Device('${j['name'] ?? 'Appareil'}', '${j['kind'] ?? 'web'}', DateTime.tryParse('${j['connected_at'] ?? ''}')?.toLocal());

  String get kindLabel => kind == 'android' ? 'application Android' : 'navigateur web';
}

class ServerInfo {
  ServerInfo({
    required this.hostname,
    required this.ip,
    required this.port,
    required this.token,
    required this.pairingUrl,
    required this.devices,
  });
  final String hostname;
  final String? ip;
  final int port;
  final String token;
  final String? pairingUrl;
  final List<Device> devices;

  factory ServerInfo.fromJson(Map<String, dynamic> j) => ServerInfo(
        hostname: '${j['hostname'] ?? 'PC'}',
        ip: j['ip'] as String?,
        port: (j['port'] as num?)?.toInt() ?? 8443,
        token: '${j['token'] ?? ''}',
        pairingUrl: j['pairing_url'] as String?,
        devices: ((j['devices'] as List?) ?? const [])
            .map((e) => Device.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class DesktopApi {
  DesktopApi(this.baseUrl);
  final String baseUrl;
  String token = '';

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 3),
    receiveTimeout: const Duration(minutes: 30),
    sendTimeout: const Duration(minutes: 30),
    validateStatus: (_) => true,
  ));
  sio.Socket? _socket;

  Map<String, String> get _auth => {'Authorization': 'Bearer $token'};

  String fileUrl(String id, {bool inline = true}) =>
      '$baseUrl/api/download/$id?token=${Uri.encodeQueryComponent(token)}${inline ? '&inline=1' : ''}';

  Future<ServerInfo> info() async {
    final r = await _guard(() => _dio.get('$baseUrl/api/info'));
    _check(r);
    final i = ServerInfo.fromJson(Map<String, dynamic>.from(r.data as Map));
    token = i.token;
    return i;
  }

  Future<ServerInfo> regenerate() async {
    final r = await _guard(() => _dio.post('$baseUrl/api/session/regenerate'));
    _check(r);
    return info();
  }

  Future<List<TransferFile>> listFiles() async {
    final r = await _guard(() => _dio.get('$baseUrl/api/files', options: Options(headers: _auth)));
    _check(r);
    return ((r.data['files'] as List?) ?? const [])
        .map((e) => TransferFile.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> upload(MultipartFile file, {required String source, void Function(double)? onProgress, CancelToken? cancel}) async {
    final form = FormData.fromMap({
      'direction': 'pc-to-mobile',
      'source': source,
      'file': file,
    });
    final r = await _guard(() => _dio.post(
          '$baseUrl/api/upload',
          data: form,
          options: Options(headers: _auth),
          cancelToken: cancel,
          onSendProgress: (s, t) {
            if (t > 0) onProgress?.call(s / t);
          },
        ));
    _check(r);
  }

  Future<void> download(String id, String savePath, {void Function(double)? onProgress, CancelToken? cancel}) async {
    final r = await _guard(() => _dio.download(
          '$baseUrl/api/download/$id',
          savePath,
          options: Options(headers: _auth),
          cancelToken: cancel,
          deleteOnError: true,
          onReceiveProgress: (a, t) {
            if (t > 0) onProgress?.call(a / t);
          },
        ));
    if ((r.statusCode ?? 0) >= 300) {
      throw ApiException('Téléchargement impossible (${r.statusCode}).', statusCode: r.statusCode);
    }
  }

  Future<String> readText(String id) async {
    final r = await _guard(() => _dio.get<String>(
          '$baseUrl/api/download/$id',
          options: Options(headers: _auth, responseType: ResponseType.plain),
        ));
    _check(r);
    return r.data ?? '';
  }

  Future<void> delete(String id) async {
    final r = await _guard(() => _dio.delete('$baseUrl/api/files/$id', options: Options(headers: _auth)));
    _check(r);
  }

  void connectSocket({
    required String device,
    required void Function(List<TransferFile>) onFiles,
    required void Function(TransferFile) onNewFile,
    required void Function() onDevices,
    required void Function() onSessionChanged,
  }) {
    disconnectSocket();
    final s = sio.io(
      '$baseUrl/api/ws',
      sio.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': token, 'device': device, 'kind': 'desktop'})
          .disableAutoConnect()
          .enableReconnection()
          .build(),
    );
    Map<String, dynamic>? unwrap(dynamic raw) {
      var v = raw;
      if (v is List && v.isNotEmpty) v = v.first;
      if (v is Map && v['data'] is Map) return Map<String, dynamic>.from(v['data'] as Map);
      return v is Map ? Map<String, dynamic>.from(v) : null;
    }

    s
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
      ..on('devices:updated', (_) => onDevices())
      ..on('session:expired', (_) => onSessionChanged());
    _socket = s;
    s.connect();
  }

  void disconnectSocket() {
    _socket?.dispose();
    _socket = null;
  }

  Future<Response> _guard(Future<Response> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) throw ApiException('Annulé.');
      throw ApiException('Serveur SenIci injoignable.');
    }
  }

  void _check(Response r) {
    final c = r.statusCode ?? 0;
    if (c >= 200 && c < 300) return;
    final d = r.data;
    throw ApiException(d is Map && d['detail'] != null ? '${d['detail']}' : 'Erreur serveur ($c)', statusCode: c);
  }
}
