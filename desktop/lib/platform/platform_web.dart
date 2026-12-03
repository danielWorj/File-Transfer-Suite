/// Mode test dans le navigateur : l'interface de bureau se connecte au
/// serveur SenIci déjà lancé sur ce PC (python main.py).
library;

import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:dio/dio.dart';
import 'package:pdfx/pdfx.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';

const bool isWebPreview = true;

int? _port;

Future<int> ensureServer() async {
  final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 1), validateStatus: (_) => true));
  for (var p = 8443; p <= 8453; p++) {
    try {
      final r = await dio.get('http://127.0.0.1:$p/api/ping');
      if (r.statusCode == 200 && r.data is Map && r.data['app'] == 'fts') return _port = p;
    } catch (_) {}
  }
  throw Exception(
    'Mode navigateur : aucun serveur SenIci trouvé. Lancez d\'abord le serveur (python main.py dans le dossier backend).',
  );
}

Future<bool> serverCrashed() async {
  try {
    final r = await Dio(BaseOptions(validateStatus: (_) => true)).get('http://127.0.0.1:$_port/api/ping');
    return r.statusCode != 200;
  } catch (_) {
    return true;
  }
}

void stopServer() {}

List<XFile> expandPaths(Iterable<String> paths) => const [];

Future<MultipartFile> toMultipart(XFile f) async => MultipartFile.fromBytes(await f.readAsBytes(), filename: f.name);

Future<String> downloadDirLabel() async => 'le dossier Téléchargements du navigateur';

/// Le navigateur gère l'enregistrement (lien de téléchargement).
Future<String> saveFile(DesktopApi api, TransferFile f, void Function(double) onProgress, {CancelToken? cancel}) async {
  await launchUrl(Uri.parse(api.fileUrl(f.id, inline: false)), webOnlyWindowName: '_self');
  onProgress(1);
  return 'browser:${f.id}';
}

bool savedExists(String path) => true;

Future<void> openDownloads() async {}

Future<void> openDownloadsUrl(String url) async => launchUrl(Uri.parse(url), webOnlyWindowName: '_self');

/// Aperçu web : pas d'accès aux Paramètres Windows.
Future<bool> openWindowsSettings(String page) async => false;

Future<bool> openWithDefault(DesktopApi api, TransferFile f, String? saved) =>
    launchUrl(Uri.parse(api.fileUrl(f.id)), webOnlyWindowName: '_blank');

Future<PdfDocument> openPdf(DesktopApi api, TransferFile f, String? saved) async {
  final r = await Dio().get<List<int>>(api.fileUrl(f.id), options: Options(responseType: ResponseType.bytes));
  return PdfDocument.openData(Uint8List.fromList(r.data ?? const []));
}
