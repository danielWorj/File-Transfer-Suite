import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../state/desktop_state.dart';
import '../ui/widgets.dart';
import 'preview_panel.dart';
import 'shell.dart';

enum _Filter { all, received, sent }

class FilesScreen extends StatefulWidget {
  const FilesScreen({super.key});
  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  _Filter _filter = _Filter.all;
  String _query = '';
  final Set<String> _selected = {};
  String? _previewId;

  @override
  Widget build(BuildContext context) {
    final s = StateScope.of(context);
    final all = s.files;
    var list = switch (_filter) {
      _Filter.all => all,
      _Filter.received => s.received,
      _Filter.sent => s.sentToMobile,
    };
    if (_query.isNotEmpty) {
      list = list.where((f) => f.name.toLowerCase().contains(_query.toLowerCase())).toList();
    }
    _selected.removeWhere((id) => !all.any((f) => f.id == id));
    final selectedFiles = all.where((f) => _selected.contains(f.id)).toList();
    final preview = all.where((f) => f.id == _previewId).firstOrNull;
    final allSelected = list.isNotEmpty && list.every((f) => _selected.contains(f.id));

    return Column(children: [
      TopBar(title: 'Fichiers', actions: [
        SizedBox(
          width: 240,
          child: TextField(
            onChanged: (v) => setState(() => _query = v),
            style: const TextStyle(fontSize: 13),
            decoration: const InputDecoration(hintText: 'Rechercher', prefixIcon: Icon(Icons.search, size: 18)),
          ),
        ),
        FilledButton.icon(
          onPressed: list.isEmpty || s.bulkRunning ? null : () => s.downloadMany(list),
          icon: s.bulkRunning
              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.download, size: 17),
          label: Text(s.bulkRunning ? 'Téléchargement…' : 'Tout télécharger (${list.length})'),
        ),
      ]),
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Container(
              color: C.surface,
              child: Column(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.border))),
                  child: Row(children: [
                    Segmented<_Filter>(
                      value: _filter,
                      onChanged: (v) => setState(() => _filter = v),
                      items: [
                        (_Filter.all, 'Tous · ${all.length}'),
                        (_Filter.received, 'Reçus · ${s.received.length}'),
                        (_Filter.sent, 'Envoyés · ${s.sentToMobile.length}'),
                      ],
                    ),
                    const Spacer(),
                    IconButton(tooltip: 'Actualiser', onPressed: s.refresh, icon: const Icon(Icons.refresh)),
                  ]),
                ),
                if (_selected.isNotEmpty)
                  Container(
                    color: C.navy,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(children: [
                      Text('${_selected.length} sélectionné${_selected.length > 1 ? 's' : ''}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
                      Text('  ·  ${fmtSize(selectedFiles.fold(0, (a, f) => a + f.size))}',
                          style: const TextStyle(color: Colors.white70, fontSize: 13)),
                      const Spacer(),
                      TextButton(
                        onPressed: () => setState(_selected.clear),
                        style: TextButton.styleFrom(foregroundColor: Colors.white70),
                        child: const Text('Désélectionner'),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await s.deleteMany(selectedFiles);
                          setState(_selected.clear);
                        },
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white38),
                          minimumSize: const Size(0, 32),
                        ),
                        icon: const Icon(Icons.delete_outline, size: 16),
                        label: const Text('Supprimer'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: () => s.downloadMany(selectedFiles),
                        style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: C.navy, minimumSize: const Size(0, 32)),
                        icon: const Icon(Icons.download, size: 16),
                        label: const Text('Télécharger'),
                      ),
                    ]),
                  ),
                _HeaderRow(
                  allSelected: allSelected,
                  onToggleAll: () => setState(() {
                    if (allSelected) {
                      _selected.removeAll(list.map((f) => f.id));
                    } else {
                      _selected.addAll(list.map((f) => f.id));
                    }
                  }),
                ),
                Expanded(
                  child: list.isEmpty
                      ? Center(
                          child: EmptyBlock(
                            icon: Icons.inbox_outlined,
                            title: _query.isEmpty ? 'Aucun fichier' : 'Aucun résultat',
                            text: _query.isEmpty
                                ? 'Les fichiers envoyés par le téléphone, ou vers lui, apparaîtront ici.'
                                : 'Aucun fichier ne correspond à « $_query ».',
                            action: _query.isEmpty
                                ? OutlinedButton.icon(
                                    onPressed: () => Shell.goTo(context, AppPage.send),
                                    icon: const Icon(Icons.upload_outlined, size: 16),
                                    label: const Text('Envoyer des fichiers'))
                                : null,
                          ),
                        )
                      : ListView.builder(
                          itemCount: list.length,
                          itemBuilder: (_, i) => _FileRow(
                            file: list[i],
                            selected: _selected.contains(list[i].id),
                            active: list[i].id == _previewId,
                            onToggle: () => setState(() {
                              final id = list[i].id;
                              _selected.contains(id) ? _selected.remove(id) : _selected.add(id);
                            }),
                            onOpen: () => setState(() => _previewId = list[i].id),
                          ),
                        ),
                ),
              ]),
            ),
          ),
          if (preview != null)
            Container(
              width: 360,
              decoration: const BoxDecoration(color: C.surface, border: Border(left: BorderSide(color: C.border))),
              child: PreviewPanel(key: ValueKey(preview.id), file: preview, onClose: () => setState(() => _previewId = null)),
            ),
        ]),
      ),
    ]);
  }
}

const _cols = [28.0, -1.0, 120.0, 90.0, 130.0, 84.0];

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.allSelected, required this.onToggleAll});
  final bool allSelected;
  final VoidCallback onToggleAll;
  @override
  Widget build(BuildContext context) {
    const st = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.5, color: C.muted);
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(color: C.surface2, border: Border(bottom: BorderSide(color: C.border))),
      child: Row(children: [
        SizedBox(width: _cols[0], child: Checkbox(value: allSelected, onChanged: (_) => onToggleAll())),
        const SizedBox(width: 12),
        const Expanded(child: Text('NOM', style: st)),
        SizedBox(width: _cols[2], child: const Text('SENS', style: st)),
        SizedBox(width: _cols[3], child: const Text('TAILLE', style: st)),
        SizedBox(width: _cols[4], child: const Text('DATE', style: st)),
        SizedBox(width: _cols[5]),
      ]),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({required this.file, required this.selected, required this.active, required this.onToggle, required this.onOpen});
  final TransferFile file;
  final bool selected;
  final bool active;
  final VoidCallback onToggle;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final s = StateScope.of(context);
    final p = s.downloading[file.id];
    final date = file.uploadedAt;
    return Material(
      color: selected || active ? C.primarySoft : C.surface,
      child: InkWell(
        onTap: onOpen,
        onDoubleTap: () => s.openWithDefault(file),
        hoverColor: C.surface2,
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.border))),
          child: Row(children: [
            SizedBox(width: _cols[0], child: Checkbox(value: selected, onChanged: (_) => onToggle())),
            const SizedBox(width: 12),
            Expanded(
              child: Row(children: [
                TypeTile(name: file.name, mime: file.mimeType, imageUrl: s.api!.fileUrl(file.id), size: 30, showExt: false),
                const SizedBox(width: 10),
                Expanded(child: Text(file.name, style: T.name, overflow: TextOverflow.ellipsis)),
              ]),
            ),
            SizedBox(
              width: _cols[2],
              child: Text(file.toMobile ? 'PC → Mobile' : 'Mobile → PC', style: const TextStyle(fontSize: 13, color: C.muted)),
            ),
            SizedBox(width: _cols[3], child: Text(fmtSize(file.size), style: const TextStyle(fontSize: 13))),
            SizedBox(
              width: _cols[4],
              child: Text(date == null ? '' : '${dayLabel(date)} ${fmtTime(date)}', style: const TextStyle(fontSize: 13, color: C.muted)),
            ),
            SizedBox(
              width: _cols[5],
              child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                if (p != null)
                  Text('${(p * 100).round()} %', style: T.mono)
                else if (s.isDownloaded(file))
                  const Tooltip(message: 'Enregistré', child: Padding(padding: EdgeInsets.all(6), child: Icon(Icons.check, size: 18, color: C.success)))
                else
                  IconButton(tooltip: 'Télécharger', onPressed: () => s.download(file), icon: const Icon(Icons.download_outlined)),
                IconButton(tooltip: 'Ouvrir', onPressed: () => s.openWithDefault(file), icon: const Icon(Icons.open_in_new)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
