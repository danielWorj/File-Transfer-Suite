import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import 'server_io.dart';

const bool isWebPreview = false;

final ServerManager _server = ServerManager();

/// Démarre (ou retrouve) le serveur local. Retourne son port.
Future<int> ensureServer() => _server.start();

Future<bool> serverCrashed() => _server.crashed;

void stopServer() => _server.stop();

/// Fichiers et dossiers (parcourus récursivement) → liste de fichiers.
List<XFile> expandPaths(Iterable<String> paths) {
  final out = <XFile>[];
  for (final p in paths) {
    final type = FileSystemEntity.typeSync(p);
    if (type == FileSystemEntityType.directory) {
      try {
        out.addAll(Directory(p).listSync(recursive: true, followLinks: false).whereType<File>().map((f) => XFile(f.path)));
      } catch (_) {}
    } else if (type == FileSystemEntityType.file) {
      out.add(XFile(p));
    }
  }
  return out;
}

/// Envoi en flux depuis le disque (pas de chargement en mémoire).
Future<MultipartFile> toMultipart(XFile f) => MultipartFile.fromFile(f.path, filename: f.name);

Future<Directory> downloadDir() async {
  Directory? base;
  try {
    base = await getDownloadsDirectory();
  } catch (_) {}
  base ??= Directory('${Platform.environment['USERPROFILE']}\\Downloads');
  final d = Directory('${base.path}\\SenIci');
  await d.create(recursive: true);
  return d;
}

Future<String> downloadDirLabel() async => (await downloadDir()).path;

Future<String> _unique(Directory dir, String name) async {
  var c = '${dir.path}\\$name';
  if (!File(c).existsSync()) return c;
  final dot = name.lastIndexOf('.');
  final stem = dot > 0 ? name.substring(0, dot) : name;
  final ext = dot > 0 ? name.substring(dot) : '';
  for (var n = 1;; n++) {
    c = '${dir.path}\\$stem ($n)$ext';
    if (!File(c).existsSync()) return c;
  }
}

/// Enregistre le fichier dans Téléchargements\SenIci. Retourne le chemin.
Future<String> saveFile(DesktopApi api, TransferFile f, void Function(double) onProgress, {CancelToken? cancel}) async {
  final dir = await downloadDir();
  final path = await _unique(dir, f.name);
  try {
    await api.download(f.id, path, onProgress: onProgress, cancel: cancel);
  } catch (_) {
    if (File(path).existsSync()) File(path).deleteSync();
    rethrow;
  }
  return path;
}

bool savedExists(String path) => File(path).existsSync();

Future<void> openDownloadsUrl(String url) async => launchUrl(Uri.parse(url));

/// Page des Paramètres Windows (ex. « network-mobilehotspot », « network-wifi »).
Future<bool> openWindowsSettings(String page) async {
  try {
    return await launchUrl(Uri.parse('ms-settings:$page'));
  } catch (_) {
    return false;
  }
}

Future<void> openDownloads() async => launchUrl(Uri.directory((await downloadDir()).path));

Future<String> _tempCopy(DesktopApi api, TransferFile f, String? saved) async {
  if (saved != null && File(saved).existsSync()) return saved;
  final tmp = Directory('${(await getTemporaryDirectory()).path}\\fts_preview');
  await tmp.create(recursive: true);
  final path = '${tmp.path}\\${f.id}_${f.name}';
  if (!File(path).existsSync()) await api.download(f.id, path);
  return path;
}

/// Ouvre avec l'application Windows par défaut (Word, Excel, lecteur…).
Future<bool> openWithDefault(DesktopApi api, TransferFile f, String? saved) async =>
    launchUrl(Uri.file(await _tempCopy(api, f, saved)));

Future<PdfDocument> openPdf(DesktopApi api, TransferFile f, String? saved) async =>
    PdfDocument.openFile(await _tempCopy(api, f, saved));
