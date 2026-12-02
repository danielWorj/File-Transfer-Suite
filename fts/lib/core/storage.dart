/// Accès au stockage du téléphone : dossier de téléchargement, autorisation
/// « Accès à tous les fichiers », racines (mémoire interne, carte SD).
library;

import 'dart:io';
import 'dart:math';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

class StorageRoot {
  const StorageRoot(this.label, this.path, {this.removable = false});
  final String label;
  final String path;
  final bool removable;
}

class DeviceStorage {
  DeviceStorage._();

  static int _sdk = 0;
  static String deviceName = 'Téléphone Android';

  static const internalRoot = '/storage/emulated/0';

  /// Identifiant aléatoire propre à cette installation (fichier privé de
  /// l'app) : un hôte reconnaît ainsi un téléphone qui rescanne son QR.
  static String installId = '';

  static Future<void> _loadInstallId() async {
    try {
      final f = File('${(await getApplicationSupportDirectory()).path}/install_id');
      if (await f.exists()) {
        installId = (await f.readAsString()).trim();
      }
      if (installId.isEmpty) {
        final r = Random.secure();
        installId = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
        await f.writeAsString(installId);
      }
    } catch (_) {}
  }

  static Future<void> init() async {
    await _loadInstallId();
    if (!Platform.isAndroid) return;
    try {
      final info = await DeviceInfoPlugin().androidInfo;
      _sdk = info.version.sdkInt;
      final brand = info.manufacturer.isEmpty
          ? ''
          : '${info.manufacturer[0].toUpperCase()}${info.manufacturer.substring(1)} ';
      deviceName = info.model.toLowerCase().startsWith(info.manufacturer.toLowerCase())
          ? info.model
          : '$brand${info.model}';
    } catch (_) {}
  }

  // ----------------------------------------------------------- Autorisation

  /// Vrai si l'application peut parcourir tout le stockage.
  static Future<bool> hasFullAccess() async {
    if (!Platform.isAndroid) return true;
    if (_sdk >= 30) return Permission.manageExternalStorage.isGranted;
    return Permission.storage.isGranted;
  }

  /// Demande l'accès complet. Sur Android 11+, ouvre l'écran système
  /// « Accès à tous les fichiers » pour SenIci.
  static Future<bool> requestFullAccess() async {
    if (!Platform.isAndroid) return true;
    if (_sdk >= 30) {
      final s = await Permission.manageExternalStorage.request();
      return s.isGranted;
    }
    final s = await Permission.storage.request();
    return s.isGranted;
  }

  // ----------------------------------------------------------- Racines

  static Future<List<StorageRoot>> roots() async {
    final out = <StorageRoot>[const StorageRoot('Mémoire interne', internalRoot)];
    try {
      final dirs = await getExternalStorageDirectories() ?? const [];
      for (final d in dirs) {
        // /storage/XXXX-XXXX/Android/data/<pkg>/files → /storage/XXXX-XXXX
        final p = d.path;
        final i = p.indexOf('/Android/');
        if (i <= 0) continue;
        final root = p.substring(0, i);
        if (root == internalRoot || out.any((r) => r.path == root)) continue;
        out.add(StorageRoot('Carte SD', root, removable: true));
      }
    } catch (_) {}
    return out;
  }

  // ----------------------------------------------------------- Téléchargements

  /// Dossier visible par l'utilisateur : Téléchargements/SenIci.
  static Future<Directory> downloadDir() async {
    if (Platform.isAndroid) {
      if (_sdk > 0 && _sdk < 29 && !await Permission.storage.isGranted) {
        await Permission.storage.request();
      }
      final d = Directory('$internalRoot/Download/SenIci');
      try {
        await d.create(recursive: true);
        // Test d'écriture : sur certains appareils le dossier public est refusé.
        final probe = File('${d.path}/.fts_probe');
        await probe.writeAsString('ok');
        await probe.delete();
        return d;
      } catch (_) {
        final ext = await getExternalStorageDirectory();
        final fb = Directory('${(ext ?? await getApplicationDocumentsDirectory()).path}/SenIci');
        await fb.create(recursive: true);
        return fb;
      }
    }
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/SenIci');
    await d.create(recursive: true);
    return d;
  }

  /// Chemin libre : « photo.jpg », sinon « photo (1).jpg », « photo (2).jpg »…
  static Future<String> uniquePath(Directory dir, String name) async {
    var candidate = '${dir.path}/$name';
    if (!await File(candidate).exists()) return candidate;
    final dot = name.lastIndexOf('.');
    final stem = dot > 0 ? name.substring(0, dot) : name;
    final ext = dot > 0 ? name.substring(dot) : '';
    for (var n = 1; n < 1000; n++) {
      candidate = '${dir.path}/$stem ($n)$ext';
      if (!await File(candidate).exists()) return candidate;
    }
    return '${dir.path}/${DateTime.now().millisecondsSinceEpoch}_$name';
  }

  /// Dossier temporaire pour les aperçus (PDF, texte, documents).
  static Future<Directory> previewDir() async {
    final d = Directory('${(await getTemporaryDirectory()).path}/preview');
    await d.create(recursive: true);
    return d;
  }

  /// « Téléchargements/SenIci » pour l'affichage.
  static String prettyPath(String path) => path
      .replaceFirst('$internalRoot/Download', 'Téléchargements')
      .replaceFirst(internalRoot, 'Mémoire interne');
}
