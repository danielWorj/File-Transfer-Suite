import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../state/desktop_state.dart';
import '../ui/widgets.dart';
import 'shell.dart';

class SendScreen extends StatelessWidget {
  const SendScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = StateScope.of(context);
    final active = s.activeUploads;
    final done = s.uploads.length - active.length;
    return Column(children: [
      TopBar(title: 'Envoyer', actions: [
        const Text('Destination :', style: TextStyle(fontSize: 13, color: C.muted)),
        Pill(s.hasDevice ? s.devices.first.name : 'Aucun appareil connecté', icon: Icons.smartphone),
      ]),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Expanded(child: DropZone()),
            const SizedBox(width: 20),
            Expanded(
              child: FtsCard(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  CardHeader('File d\'envoi', trailing: [
                    if (s.uploads.isNotEmpty) Pill('$done sur ${s.uploads.length}'),
                    if (active.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      TextButton(onPressed: s.cancelAll, child: const Text('Tout annuler')),
                    ],
                  ]),
                  if (s.uploads.isEmpty)
                    const EmptyBlock(
                      icon: Icons.upload_outlined,
                      title: 'Rien à envoyer',
                      text: 'Les fichiers ajoutés apparaîtront ici avec leur progression.',
                    )
                  else
                    const Flexible(child: UploadList(showDone: true)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    ]);
  }
}

/// Zone de dépôt : glisser-déposer de fichiers et dossiers, ou sélection.
class DropZone extends StatefulWidget {
  const DropZone({super.key, this.compact = false});
  final bool compact;
  @override
  State<DropZone> createState() => _DropZoneState();
}

class _DropZoneState extends State<DropZone> {
  bool _over = false;

  Future<void> _pickFiles() async {
    final res = await FilePicker.pickFiles(dialogTitle: 'Choisir des fichiers à envoyer');
    if (!mounted || res.isEmpty) return;
    StateScope.read(context).enqueueFiles(res.map((f) => f.xFile).toList());
  }

  Future<void> _pickFolder() async {
    final uri = await FilePicker.pickDirectory(dialogTitle: 'Choisir un dossier à envoyer');
    if (uri == null || !mounted) return;
    StateScope.read(context).enqueuePaths([uri.toFilePath(windows: true)]);
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    return DropTarget(
      onDragEntered: (_) => setState(() => _over = true),
      onDragExited: (_) => setState(() => _over = false),
      onDragDone: (d) {
        setState(() => _over = false);
        final s = StateScope.read(context);
        // Windows : chemins (dossiers parcourus) ; navigateur : contenu des fichiers.
        s.isWebPreview ? s.enqueueFiles(d.files) : s.enqueuePaths(d.files.map((f) => f.path));
      },
      child: CustomPaint(
        painter: _DashedBorder(color: _over ? C.primary : C.borderStrong),
        child: Container(
          constraints: BoxConstraints(minHeight: compact ? 0 : 420),
          width: double.infinity,
          decoration: BoxDecoration(
            color: _over ? C.primarySoft : C.surface,
            borderRadius: BorderRadius.circular(kRadius),
          ),
          padding: EdgeInsets.symmetric(vertical: compact ? 26 : 40, horizontal: 24),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(
              width: compact ? 44 : 56,
              height: compact ? 44 : 56,
              decoration: BoxDecoration(color: C.primarySoft, borderRadius: BorderRadius.circular(kRadius)),
              child: Icon(Icons.upload_outlined, color: C.primary, size: compact ? 22 : 26),
            ),
            const SizedBox(height: 12),
            Text(_over ? 'Déposez pour envoyer' : 'Glissez vos fichiers ou dossiers ici',
                style: TextStyle(fontSize: compact ? 14 : 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(
              compact
                  ? 'Plusieurs fichiers à la fois, sans limite de taille'
                  : 'Ils apparaîtront aussitôt sur le téléphone, dans l\'onglet Reçus.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: C.muted),
            ),
            const SizedBox(height: 16),
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (!StateScope.of(context).isWebPreview) ...[
                OutlinedButton.icon(
                  onPressed: _pickFolder,
                  icon: const Icon(Icons.folder_outlined, size: 16),
                  label: const Text('Choisir un dossier'),
                ),
                const SizedBox(width: 8),
              ],
              FilledButton.icon(
                onPressed: _pickFiles,
                icon: const Icon(Icons.insert_drive_file_outlined, size: 16),
                label: const Text('Choisir des fichiers'),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  _DashedBorder({required this.color});
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final rr = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(kRadius));
    final path = Path()..addRRect(rr);
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, d + 5), p);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color;
}

/// Liste des envois (en cours, en attente, échoués et terminés).
class UploadList extends StatelessWidget {
  const UploadList({super.key, this.max, this.showDone = false});
  final int? max;
  final bool showDone;

  @override
  Widget build(BuildContext context) {
    final s = StateScope.of(context);
    var list = showDone ? s.uploads.reversed.toList() : s.activeUploads;
    if (max != null && list.length > max!) list = list.take(max!).toList();
    if (list.isEmpty) return const SizedBox.shrink();
    return ListView.separated(
      shrinkWrap: true,
      itemCount: list.length,
      separatorBuilder: (_, _) => const Divider(),
      itemBuilder: (_, i) {
        final t = list[i];
        return Container(
          decoration: i == 0 ? const BoxDecoration(border: Border(top: BorderSide(color: C.border))) : null,
          padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
          child: Row(children: [
            TypeTile(name: t.name),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(t.name, style: T.name, overflow: TextOverflow.ellipsis)),
                  switch (t.status) {
                    UploadStatus.done => const Pill('Envoyé', tone: Tone.ok),
                    UploadStatus.failed => const Pill('Échec', tone: Tone.error),
                    UploadStatus.running => Text('${(t.progress * 100).round()} %', style: T.mono),
                    UploadStatus.waiting => const Text('En attente', style: T.sub),
                  },
                ]),
                const SizedBox(height: 5),
                if (t.status == UploadStatus.running || t.status == UploadStatus.waiting)
                  Bar(t.status == UploadStatus.running ? t.progress : 0)
                else if (t.status == UploadStatus.failed)
                  Text(t.error, style: const TextStyle(fontSize: 12, color: C.danger), maxLines: 1, overflow: TextOverflow.ellipsis)
                else
                  Text(fmtSize(t.size), style: T.sub),
              ]),
            ),
            const SizedBox(width: 6),
            if (t.status == UploadStatus.failed)
              IconButton(tooltip: 'Réessayer', onPressed: () => s.retry(t), icon: const Icon(Icons.refresh))
            else if (t.status != UploadStatus.done)
              IconButton(tooltip: 'Annuler', onPressed: () => s.cancel(t), icon: const Icon(Icons.close))
            else
              const SizedBox(width: 32),
          ]),
        );
      },
    );
  }
}
