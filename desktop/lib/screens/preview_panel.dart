import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';
import 'package:video_player/video_player.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../platform/platform.dart' as platform;
import '../state/desktop_state.dart';
import '../ui/widgets.dart';

/// Panneau d'aperçu à droite de la liste des fichiers.
class PreviewPanel extends StatefulWidget {
  const PreviewPanel({super.key, required this.file, required this.onClose});
  final TransferFile file;
  final VoidCallback onClose;
  @override
  State<PreviewPanel> createState() => _PreviewPanelState();
}

class _PreviewPanelState extends State<PreviewPanel> {
  VideoPlayerController? _video;
  PdfControllerPinch? _pdf;
  int _pages = 0;
  String? _text;
  String? _error;
  bool _loading = false;

  TransferFile get f => widget.file;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _video?.dispose();
    _pdf?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final s = StateScope.read(context);
    setState(() => _loading = true);
    try {
      switch (f.kind) {
        case FileKind.video:
        case FileKind.audio:
          final c = VideoPlayerController.networkUrl(Uri.parse(s.api!.fileUrl(f.id)));
          _video = c;
          await c.initialize();
          c.addListener(() {
            if (mounted) setState(() {});
          });
        case FileKind.pdf:
          _pdf = PdfControllerPinch(document: platform.openPdf(s.api!, f, s.downloaded[f.id]));
        case FileKind.text:
          var t = await s.api!.readText(f.id);
          if (t.length > 200000) t = '${t.substring(0, 200000)}\n\n… (aperçu tronqué)';
          _text = t;
        default:
          break;
      }
    } catch (e) {
      _error = 'Aperçu indisponible. Ouvrez le fichier avec une autre application.';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = StateScope.of(context);
    final saved = s.isDownloaded(f);
    final saving = s.downloading[f.id];
    final d = f.uploadedAt;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CardHeader('Aperçu', trailing: [
        IconButton(tooltip: 'Ouvrir avec l\'application par défaut', onPressed: () => s.openWithDefault(f), icon: const Icon(Icons.open_in_new)),
        IconButton(tooltip: 'Fermer', onPressed: widget.onClose, icon: const Icon(Icons.close)),
      ]),
      Expanded(
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Container(
                height: f.kind == FileKind.pdf || f.kind == FileKind.text ? 380 : 240,
                decoration: BoxDecoration(
                  color: f.kind == FileKind.video ? Colors.black : C.surface2,
                  border: Border.all(color: C.border),
                  borderRadius: BorderRadius.circular(kRadius),
                ),
                clipBehavior: Clip.antiAlias,
                child: _media(s),
              ),
            ),
            if (_video != null && _video!.value.isInitialized) _controls(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SelectableText(f.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                _kv('Type', _typeLabel()),
                _kv('Taille', fmtSize(f.size)),
                if (_pages > 0) _kv('Pages', '$_pages'),
                _kv('Provenance', f.toMobile ? 'Ce PC' : (f.source.isEmpty ? 'Téléphone' : f.source)),
                _kv(f.toMobile ? 'Envoyé' : 'Reçu', d == null ? '—' : '${fmtDate(d)} ${d.year}, ${fmtTime(d)}'),
              ]),
            ),
          ]),
        ),
      ),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.border))),
        child: Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: s.isWebPreview ? () => s.openWithDefault(f) : s.openFolder,
              icon: Icon(s.isWebPreview ? Icons.open_in_new : Icons.folder_open_outlined, size: 16),
              label: Text(s.isWebPreview ? 'Ouvrir' : 'Ouvrir le dossier'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.icon(
              onPressed: saved || saving != null ? null : () => s.download(f),
              icon: Icon(saved ? Icons.check : Icons.download, size: 16),
              label: Text(saved ? 'Enregistré' : saving != null ? '${(saving * 100).round()} %' : 'Enregistrer'),
            ),
          ),
        ]),
      ),
    ]);
  }

  String _typeLabel() {
    final e = extOf(f.name).toUpperCase();
    return switch (f.kind) {
      FileKind.image => 'Image $e',
      FileKind.video => 'Vidéo $e',
      FileKind.audio => 'Audio $e',
      FileKind.pdf => 'Document PDF',
      FileKind.text => 'Texte $e',
      FileKind.office => 'Document $e',
      FileKind.archive => 'Archive $e',
      FileKind.other => e.isEmpty ? 'Fichier' : 'Fichier $e',
    };
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 90, child: Text(k, style: T.sub)),
          Expanded(child: Text(v, style: const TextStyle(fontSize: 12.5))),
        ]),
      );

  Widget _media(DesktopState s) {
    if (_error != null) return _msg(Icons.error_outline, _error!);
    if (_loading) return const Center(child: CircularProgressIndicator());
    switch (f.kind) {
      case FileKind.image:
        return InteractiveViewer(
          maxScale: 6,
          child: Image.network(s.api!.fileUrl(f.id), fit: BoxFit.contain,
              errorBuilder: (_, _, _) => _msg(Icons.broken_image_outlined, 'Image illisible.')),
        );
      case FileKind.video:
        final c = _video;
        if (c == null || !c.value.isInitialized) return _msg(Icons.videocam_off_outlined, 'Vidéo illisible.');
        return GestureDetector(
          onTap: () => c.value.isPlaying ? c.pause() : c.play(),
          child: Center(child: AspectRatio(aspectRatio: c.value.aspectRatio == 0 ? 16 / 9 : c.value.aspectRatio, child: VideoPlayer(c))),
        );
      case FileKind.audio:
        return const Center(child: Icon(Icons.music_note_outlined, size: 56, color: C.ink2));
      case FileKind.pdf:
        if (_pdf == null) return _msg(Icons.picture_as_pdf_outlined, 'PDF illisible.');
        return PdfViewPinch(
          controller: _pdf!,
          onDocumentLoaded: (d) => setState(() => _pages = d.pagesCount),
        );
      case FileKind.text:
        return SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: SelectableText(_text ?? '', style: const TextStyle(fontFamily: 'Consolas', fontSize: 12, height: 1.5)),
        );
      default:
        return _msg(iconOf(f.kind), 'Aperçu indisponible pour ce type de fichier.\nDouble-cliquez pour l\'ouvrir avec Word, Excel…');
    }
  }

  Widget _controls() {
    final c = _video!;
    final v = c.value;
    String t(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 16, 8),
      child: Row(children: [
        IconButton(onPressed: () => v.isPlaying ? c.pause() : c.play(), icon: Icon(v.isPlaying ? Icons.pause : Icons.play_arrow)),
        Text(t(v.position), style: T.mono),
        Expanded(
          child: Slider(
            value: v.position.inMilliseconds.clamp(0, v.duration.inMilliseconds).toDouble(),
            max: v.duration.inMilliseconds <= 0 ? 1 : v.duration.inMilliseconds.toDouble(),
            onChanged: (x) => c.seekTo(Duration(milliseconds: x.round())),
          ),
        ),
        Text(t(v.duration), style: T.mono),
      ]),
    );
  }

  Widget _msg(IconData icon, String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 32, color: C.muted),
            const SizedBox(height: 10),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: C.muted)),
          ]),
        ),
      );
}
