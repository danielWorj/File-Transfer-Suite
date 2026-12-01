import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:pdfx/pdfx.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../state/app_state.dart';
import '../widgets/ui.dart';

/// Aperçu d'un fichier de la session (sur le PC).
Future<void> openPreview(BuildContext context, TransferFile file) => Navigator.of(context)
    .push(MaterialPageRoute(builder: (_) => PreviewScreen(file: file)));

/// Aperçu d'un fichier du téléphone (explorateur, appui long).
Future<void> openLocalPreview(BuildContext context, String path) => Navigator.of(context)
    .push(MaterialPageRoute(builder: (_) => PreviewScreen(localPath: path)));

class PreviewScreen extends StatefulWidget {
  const PreviewScreen({super.key, this.file, this.localPath}) : assert(file != null || localPath != null);
  final TransferFile? file;
  final String? localPath;

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  late final String _name;
  late final String _mime;
  late final FileKind _kind;
  int _size = 0;

  String? _local; // copie locale (PDF, texte, ouvrir avec…)
  double? _fetch; // progression de la copie locale
  String? _error;

  VideoPlayerController? _video;
  PdfControllerPinch? _pdf;
  int _page = 1, _pages = 0;
  String? _text;

  AppState get _app => AppScope.read(context);

  @override
  void initState() {
    super.initState();
    final f = widget.file;
    if (f != null) {
      _name = f.name;
      _mime = f.mimeType;
      _size = f.size;
    } else {
      _name = widget.localPath!.substring(widget.localPath!.lastIndexOf('/') + 1);
      _mime = '';
      _local = widget.localPath;
      try {
        _size = File(_local!).lengthSync();
      } catch (_) {}
    }
    _kind = kindOf(_name, _mime);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _video?.dispose();
    _pdf?.dispose();
    super.dispose();
  }

  String get _remoteUrl => _app.api.fileUrl(widget.file!.id);

  Future<String?> _ensureLocal() async {
    if (_local != null) return _local;
    setState(() => _fetch = 0);
    try {
      final p = await _app.localCopy(widget.file!, onProgress: (v) {
        if (mounted) setState(() => _fetch = v);
      });
      if (mounted) setState(() => _local = p);
      return p;
    } catch (e) {
      if (mounted) setState(() => _error = 'Impossible de récupérer le fichier : $e');
      return null;
    } finally {
      if (mounted) setState(() => _fetch = null);
    }
  }

  Future<void> _load() async {
    try {
      switch (_kind) {
        case FileKind.video:
        case FileKind.audio:
          final c = _local != null
              ? VideoPlayerController.file(File(_local!))
              : VideoPlayerController.networkUrl(Uri.parse(_remoteUrl));
          _video = c;
          await c.initialize();
          c.addListener(() {
            if (mounted) setState(() {});
          });
          await c.play();
          if (mounted) setState(() {});
        case FileKind.pdf:
          final p = await _ensureLocal();
          if (p == null) return;
          _pdf = PdfControllerPinch(document: PdfDocument.openFile(p));
          if (mounted) setState(() {});
        case FileKind.text:
          final p = await _ensureLocal();
          if (p == null) return;
          var t = await File(p).readAsString().catchError((_) => '(Fichier illisible en texte)');
          if (t.length > 300000) t = '${t.substring(0, 300000)}\n\n… (aperçu tronqué)';
          if (mounted) setState(() => _text = t);
        default:
          break;
      }
    } catch (e) {
      if (mounted) setState(() => _error = "L'aperçu n'a pas pu être chargé.");
    }
  }

  Future<void> _openWith() async {
    final p = await _ensureLocal();
    if (p == null || !mounted) return;
    final r = await OpenFilex.open(p);
    if (r.type != ResultType.done && mounted) {
      showToast(context, 'Aucune application installée ne peut ouvrir ce fichier.', error: true);
    }
  }

  Future<void> _share() async {
    final p = await _ensureLocal();
    if (p == null) return;
    await SharePlus.instance.share(ShareParams(files: [XFile(p)]));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final f = widget.file;
    final canSave = f != null && f.fromPc;
    final saved = f != null && app.isDownloaded(f);
    final saving = f != null && app.downloading.containsKey(f.id);
    final sub = [
      fmtSize(_size),
      if (_kind == FileKind.pdf && _pages > 0) 'page $_page sur $_pages',
      if (f?.uploadedAt != null) fmtAgo(f!.uploadedAt),
    ].join(' · ');

    return AnnotatedRegion(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: C.dark, systemNavigationBarColor: C.dark),
      child: Scaffold(
        backgroundColor: C.dark,
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
              child: Row(children: [
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back, color: Colors.white)),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_name, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                    Text(sub, style: const TextStyle(color: Colors.white60, fontSize: 11)),
                  ]),
                ),
                IconButton(onPressed: _share, icon: const Icon(Icons.share_outlined, color: Colors.white)),
              ]),
            ),
            Expanded(child: _stage()),
            Container(
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: Colors.white12))),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _openWith,
                    icon: const Icon(Icons.open_in_new, size: 17),
                    label: const Text('Ouvrir avec…'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white30),
                    ),
                  ),
                ),
                if (canSave) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: saved || saving ? null : () => app.download(f),
                      icon: Icon(saved ? Icons.check : Icons.download, size: 17),
                      label: Text(saved
                          ? 'Enregistré'
                          : saving
                              ? '${((app.downloading[f.id] ?? 0) * 100).round()} %'
                              : 'Enregistrer'),
                    ),
                  ),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _stage() {
    if (_error != null) return _message(Icons.error_outline, 'Aperçu indisponible', _error!);
    if (_fetch != null) {
      return Center(
        child: SizedBox(
          width: 220,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Chargement de l\'aperçu…', style: TextStyle(color: Colors.white70)),
            const SizedBox(height: 12),
            LinearProgressIndicator(value: _fetch == 0 ? null : _fetch, color: Colors.white, backgroundColor: Colors.white24),
          ]),
        ),
      );
    }
    switch (_kind) {
      case FileKind.image:
        final img = _local != null
            ? Image.file(File(_local!), fit: BoxFit.contain)
            : Image.network(
                _remoteUrl,
                fit: BoxFit.contain,
                loadingBuilder: (_, child, p) => p == null ? child : const Center(child: CircularProgressIndicator(color: Colors.white)),
                errorBuilder: (_, __, ___) => _message(Icons.broken_image_outlined, 'Image illisible', 'Ouvrez-la avec une autre application.'),
              );
        return InteractiveViewer(maxScale: 6, child: Center(child: img));
      case FileKind.video:
      case FileKind.audio:
        return _player();
      case FileKind.pdf:
        if (_pdf == null) return const Center(child: CircularProgressIndicator(color: Colors.white));
        return PdfViewPinch(
          controller: _pdf!,
          onDocumentLoaded: (d) => setState(() => _pages = d.pagesCount),
          onPageChanged: (p) => setState(() => _page = p),
          builders: PdfViewPinchBuilders<DefaultBuilderOptions>(
            options: const DefaultBuilderOptions(),
            errorBuilder: (_, e) => _message(Icons.error_outline, 'PDF illisible', 'Ouvrez-le avec une autre application.'),
          ),
        );
      case FileKind.text:
        if (_text == null) return const Center(child: CircularProgressIndicator(color: Colors.white));
        return Container(
          color: C.surface,
          width: double.infinity,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SelectableText(_text!, style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.5, color: C.ink)),
          ),
        );
      case FileKind.office:
        return _message(Icons.description_outlined, 'Document ${extOf(_name).toUpperCase()}',
            'Touchez « Ouvrir avec… » pour l\'afficher dans Word, Excel ou une autre application installée.');
      default:
        return _message(iconOf(_kind), 'Aperçu indisponible', 'Ce type de fichier ne peut pas être affiché. Touchez « Ouvrir avec… ».');
    }
  }

  Widget _player() {
    final c = _video;
    if (c == null || !c.value.isInitialized) {
      return const Center(child: CircularProgressIndicator(color: Colors.white));
    }
    final v = c.value;
    String t(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
    final isAudio = _kind == FileKind.audio;
    return Column(children: [
      Expanded(
        child: GestureDetector(
          onTap: () => v.isPlaying ? c.pause() : c.play(),
          child: Center(
            child: isAudio
                ? Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(kRadius)),
                    child: const Icon(Icons.music_note, size: 56, color: Colors.white70),
                  )
                : AspectRatio(aspectRatio: v.aspectRatio == 0 ? 16 / 9 : v.aspectRatio, child: VideoPlayer(c)),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 16, 8),
        child: Row(children: [
          IconButton(
            onPressed: () => v.isPlaying ? c.pause() : c.play(),
            icon: Icon(v.isPlaying ? Icons.pause : Icons.play_arrow, color: Colors.white, size: 28),
          ),
          Text(t(v.position), style: const TextStyle(color: Colors.white70, fontSize: 12, fontFamily: 'monospace')),
          Expanded(
            child: Slider(
              value: v.position.inMilliseconds.clamp(0, v.duration.inMilliseconds).toDouble(),
              max: v.duration.inMilliseconds <= 0 ? 1 : v.duration.inMilliseconds.toDouble(),
              activeColor: Colors.white,
              inactiveColor: Colors.white24,
              onChanged: (x) => c.seekTo(Duration(milliseconds: x.round())),
            ),
          ),
          Text(t(v.duration), style: const TextStyle(color: Colors.white70, fontSize: 12, fontFamily: 'monospace')),
        ]),
      ),
    ]);
  }

  Widget _message(IconData icon, String title, String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(kRadius)),
              child: Icon(icon, color: Colors.white70, size: 30),
            ),
            const SizedBox(height: 16),
            Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15)),
            const SizedBox(height: 6),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60, fontSize: 13)),
          ]),
        ),
      );
}
