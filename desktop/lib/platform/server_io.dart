/// Lance et surveille le serveur Python (SenIciServer.exe) en arrière-plan, sans
/// fenêtre de console. Le serveur s'arrête tout seul quand l'application
/// se ferme (option --parent-pid).
library;

import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';

class ServerException implements Exception {
  ServerException(this.message);
  final String message;
  @override
  String toString() => message;
}

class ServerManager {
  ServerManager();

  static const firstPort = 8443;
  static const lastPort = 8453;

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(milliseconds: 800),
    receiveTimeout: const Duration(seconds: 3),
    validateStatus: (_) => true,
  ));

  Process? _process;
  int? port;

  String get baseUrl => 'http://127.0.0.1:$port';

  /// Résout l'exécutable du serveur :
  /// 1. `<dossier de l'app>\server\SenIciServer.exe` (version installée)
  /// 2. `SENICI_SERVER` (variable d'environnement)
  /// 3. en développement : `backend\env\Scripts\pythonw.exe backend\main.py`
  (String exe, List<String> args, String cwd)? _resolve() {
    final appDir = File(Platform.resolvedExecutable).parent;
    final installed = File('${appDir.path}\\server\\SenIciServer.exe');
    if (installed.existsSync()) return (installed.path, const [], installed.parent.path);

    final env = Platform.environment['SENICI_SERVER'];
    if (env != null && File(env).existsSync()) return (env, const [], File(env).parent.path);

    // Remonte l'arborescence à la recherche du dossier backend du projet.
    Directory? d = appDir;
    for (var i = 0; i < 10 && d != null; i++) {
      final backend = Directory('${d.path}\\backend');
      final py = File('${backend.path}\\env\\Scripts\\pythonw.exe');
      final main = File('${backend.path}\\main.py');
      if (py.existsSync() && main.existsSync()) return (py.path, [main.path], backend.path);
      final parent = d.parent;
      d = parent.path == d.path ? null : parent;
    }
    return null;
  }

  /// Vrai si le port est réellement libre (on peut l'ouvrir nous-mêmes).
  Future<bool> _isFree(int p) async {
    try {
      final s = await ServerSocket.bind(InternetAddress.anyIPv4, p);
      await s.close();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Dossier du serveur SenIci qui écoute sur [p], ou null si ce n'en est pas un.
  Future<String?> _serverDir(int p) async {
    try {
      final r = await _dio.get('http://127.0.0.1:$p/api/info');
      if (r.statusCode == 200 && r.data is Map && r.data['app'] == 'fts') return '${r.data['base_dir'] ?? ''}';
    } catch (_) {}
    return null;
  }

  String _norm(String path) => path.replaceAll('/', r'\').toLowerCase().replaceAll(RegExp(r'\\+$'), '');

  /// Démarre le serveur, ou réutilise celui de cette même installation s'il
  /// tourne déjà (application ouverte deux fois). Retourne le port.
  Future<int> start() async {
    final target = _resolve();
    if (target == null) {
      throw ServerException("Serveur SenIci introuvable. Réinstallez l'application.");
    }
    final (exe, args, cwd) = target;

    // 1. Un serveur de cette installation tourne déjà ?
    for (var p = firstPort; p <= lastPort; p++) {
      if (await _isFree(p)) continue;
      final dir = await _serverDir(p);
      if (dir != null && _norm(dir) == _norm(cwd)) {
        port = p;
        return p;
      }
    }

    // 2. Sinon, premier port libre.
    int? free;
    for (var p = firstPort; p <= lastPort && free == null; p++) {
      if (await _isFree(p)) free = p;
    }
    if (free == null) throw ServerException('Aucun port disponible (8443 à 8453).');
    final p = free;

    _process = await Process.start(
      exe,
      [...args, '--port', '$p', '--parent-pid', '$pid'],
      workingDirectory: cwd,
      mode: ProcessStartMode.normal,
    );
    // Vide les flux pour ne jamais bloquer le serveur.
    _process!.stdout.drain<void>();
    _process!.stderr.drain<void>();

    var exited = false;
    unawaited(_process!.exitCode.then((_) => exited = true));
    for (var i = 0; i < 60; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (exited) break;
      if (await _probe(p) == 'fts') {
        port = p;
        return p;
      }
    }
    if (!exited) _process?.kill();
    throw ServerException(
      "Le serveur SenIci n'a pas pu démarrer. Vérifiez que le pare-feu Windows autorise SenIci.",
    );
  }

  Future<String> _probe(int p) async {
    try {
      final r = await _dio.get('http://127.0.0.1:$p/api/ping');
      if (r.statusCode == 200 && r.data is Map && r.data['app'] == 'fts') return 'fts';
    } catch (_) {}
    return 'other';
  }

  /// Vrai si le processus lancé par l'app s'est arrêté.
  Future<bool> get crashed async {
    final p = _process;
    if (p == null) return false;
    return await _probe(port ?? firstPort) != 'fts';
  }

  void stop() {
    _process?.kill();
    _process = null;
  }
}
