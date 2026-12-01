import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/storage.dart';
import '../core/theme.dart';
import '../state/app_state.dart';
import '../widgets/ui.dart';
import 'permission_screen.dart';
import 'preview_screen.dart';
import 'shell.dart';

/// Envoyer : explorateur de tout le stockage du téléphone (mémoire interne,
/// carte SD), sélection multiple, puis envoi au PC.
class SendScreen extends StatefulWidget {
  const SendScreen({super.key});

  @override
  State<SendScreen> createState() => _SendScreenState();
}

class _SendScreenState extends State<SendScreen> with WidgetsBindingObserver {
  bool? _fullAccess;
  List<StorageRoot> _roots = const [];
  StorageRoot? _root;
  String _path = DeviceStorage.internalRoot;
  List<FileSystemEntity> _entries = const [];
  bool _loading = false;
  String? _error;
  final Set<String> _selected = {};
  final Map<String, int> _sizes = {};
  String _query = '';
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAccess();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Au retour des paramètres Android, on revérifie l'autorisation.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkAccess();
  }

  Future<void> _checkAccess() async {
    final ok = await DeviceStorage.hasFullAccess();
    if (!mounted) return;
    if (ok && _fullAccess != true) {
      final roots = await DeviceStorage.roots();
      setState(() {
        _fullAccess = true;
        _roots = roots;
        _root = roots.first;
      });
      _open(_root!.path);
    } else if (!ok) {
      setState(() => _fullAccess = false);
    }
  }

  Future<void> _open(String path) async {
    setState(() {
      _loading = true;
      _error = null;
      _path = path;
      _query = '';
      _searching = false;
    });
    try {
      final list = await Directory(path).list(followLinks: false).toList();
      list.removeWhere((e) => _name(e).startsWith('.'));
      list.sort((a, b) {
        final da = a is Directory, db = b is Directory;
        if (da != db) return da ? -1 : 1;
        return _name(a).toLowerCase().compareTo(_name(b).toLowerCase());
      });
      for (final e in list) {
        if (e is File) {
          try {
            _sizes[e.path] = e.lengthSync();
          } catch (_) {}
        }
      }
      if (mounted) setState(() => _entries = list);
    } catch (e) {
      if (mounted) {
        setState(() {
          _entries = const [];
          _error = 'Impossible d\'ouvrir ce dossier.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _name(FileSystemEntity e) {
    final p = e.path;
    return p.substring(p.lastIndexOf('/') + 1);
  }

  bool get _atRoot => _root == null || _path == _root!.path;

  void _up() {
    if (_atRoot) return;
    _open(_path.substring(0, _path.lastIndexOf('/')));
  }

  int get _selectedBytes => _selected.fold(0, (a, p) => a + (_sizes[p] ?? 0));

  Future<void> _pickWithSystem({bool media = false}) async {
    final res = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: media ? FileType.media : FileType.any,
    );
    if (res == null || !mounted) return;
    final files = res.files.where((f) => f.path != null).map((f) => File(f.path!)).toList();
    _send(files);
  }

  void _send(List<File> files) {
    final app = AppScope.read(context);
    if (!app.connected) {
      showToast(context, 'Connectez-vous d\'abord à un PC ou à un téléphone.', error: true);
      return;
    }
    app.enqueue(files);
    setState(_selected.clear);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);

    if (_fullAccess == false) {
      return Column(children: [
        const ScreenHeader(title: 'Envoyer'),
        Expanded(
          child: PermissionPanel(
            onGrant: () async {
              await DeviceStorage.requestFullAccess();
              _checkAccess();
            },
            onLimited: () => _pickWithSystem(media: true),
          ),
        ),
        if (app.activeUploads.isNotEmpty) const _UploadPanel(),
      ]);
    }

    final shown = _query.isEmpty
        ? _entries
        : _entries.where((e) => _name(e).toLowerCase().contains(_query.toLowerCase())).toList();

    return PopScope(
      canPop: _atRoot && _selected.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_selected.isNotEmpty) {
          setState(_selected.clear);
        } else {
          _up();
        }
      },
      child: Column(children: [
        ScreenHeader(
          title: _selected.isEmpty ? 'Envoyer' : '${_selected.length} sélectionné${_selected.length > 1 ? 's' : ''}',
          leading: _atRoot && _selected.isEmpty
              ? null
              : IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _selected.isNotEmpty ? setState(_selected.clear) : _up(),
                  icon: Icon(_selected.isNotEmpty ? Icons.close : Icons.arrow_back, color: C.ink),
                ),
          actions: [
            IconButton(
              onPressed: () => setState(() {
                _searching = !_searching;
                _query = '';
              }),
              icon: Icon(_searching ? Icons.search_off : Icons.search, color: C.ink2),
            ),
          ],
        ),
        if (_searching)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: TextField(
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Rechercher dans ce dossier', prefixIcon: Icon(Icons.search, size: 18)),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
        // Emplacements
        SizedBox(
          height: 34,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
            for (final r in _roots)
              _Chip(
                icon: r.removable ? Icons.sd_card_outlined : Icons.smartphone,
                label: r.label,
                on: _root == r,
                onTap: () {
                  setState(() => _root = r);
                  _open(r.path);
                },
              ),
            _Chip(icon: Icons.download_outlined, label: 'Téléchargements', on: false, onTap: () {
              setState(() => _root = _roots.first);
              _open('${DeviceStorage.internalRoot}/Download');
            }),
            _Chip(icon: Icons.photo_library_outlined, label: 'Galerie', on: false, onTap: () => _pickWithSystem(media: true)),
          ]),
        ),
        // Fil d'Ariane
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Row(children: [
            Expanded(
              child: Text(
                DeviceStorage.prettyPath(_path).replaceAll('/', '  ›  '),
                style: T.sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ]),
        ),
        if (app.activeUploads.isNotEmpty) const _UploadPanel(),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Padding(padding: const EdgeInsets.all(16), child: EmptyState(icon: Icons.folder_off_outlined, title: _error!, text: 'Ce dossier est protégé par Android.'))
                  : shown.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(16),
                          child: EmptyState(icon: Icons.folder_open_outlined, title: 'Dossier vide', text: 'Aucun fichier à afficher ici.'),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          itemCount: shown.length,
                          itemBuilder: (ctx, i) => _entryTile(shown[i], first: i == 0, last: i == shown.length - 1),
                        ),
        ),
        if (_selected.isNotEmpty)
          ActionBar(children: [
            OutlinedButton(
              onPressed: () => setState(_selected.clear),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              child: const Text('Annuler'),
            ),
            Expanded(
              child: PrimaryButton(
                icon: Icons.upload,
                label: 'Envoyer ${_selected.length} fichier${_selected.length > 1 ? 's' : ''} · ${fmtSize(_selectedBytes)}',
                onPressed: () => _send(_selected.map(File.new).toList()),
              ),
            ),
          ]),
      ]),
    );
  }

  Widget _entryTile(FileSystemEntity e, {required bool first, required bool last}) {
    final name = _name(e);
    final isDir = e is Directory;
    final sel = _selected.contains(e.path);
    final radius = BorderRadius.vertical(
      top: first ? const Radius.circular(kRadius) : Radius.zero,
      bottom: last ? const Radius.circular(kRadius) : Radius.zero,
    );
    return Container(
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: radius,
        border: Border(
          left: const BorderSide(color: C.border),
          right: const BorderSide(color: C.border),
          top: first ? const BorderSide(color: C.border) : BorderSide.none,
          bottom: const BorderSide(color: C.border),
        ),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: FileRow(
          selected: sel,
          leading: isDir
              ? TypeTile(name: name, folder: true)
              : Row(mainAxisSize: MainAxisSize.min, children: [
                  FtsCheck(value: sel),
                  const SizedBox(width: 12),
                  _LocalThumb(path: e.path, name: name),
                ]),
          title: name,
          subtitle: isDir ? 'Dossier' : fmtSize(_sizes[e.path] ?? 0),
          trailing: isDir ? const Icon(Icons.chevron_right, color: C.muted) : null,
          onTap: () {
            if (isDir) {
              _open(e.path);
            } else {
              setState(() => sel ? _selected.remove(e.path) : _selected.add(e.path));
            }
          },
          onLongPress: isDir ? null : () => openLocalPreview(context, e.path),
        ),
      ),
    );
  }
}

class _LocalThumb extends StatelessWidget {
  const _LocalThumb({required this.path, required this.name});
  final String path;
  final String name;

  @override
  Widget build(BuildContext context) {
    if (kindOf(name) != FileKind.image) return TypeTile(name: name);
    return SizedBox(
      width: 40,
      height: 44,
      child: Align(
        alignment: Alignment.topCenter,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(kRadiusSm),
          child: Image.file(File(path), width: 40, height: 40, fit: BoxFit.cover, cacheWidth: 120,
              errorBuilder: (_, __, ___) => TypeTile(name: name)),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label, required this.on, required this.onTap});
  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Material(
          color: on ? C.primarySoft : C.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kRadiusSm),
            side: BorderSide(color: on ? C.primary : C.borderStrong),
          ),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(children: [
                Icon(icon, size: 15, color: on ? C.primary : C.ink2),
                const SizedBox(width: 6),
                Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: on ? C.primary : C.ink)),
              ]),
            ),
          ),
        ),
      );
}

/// Progression des envois en cours.
class _UploadPanel extends StatelessWidget {
  const _UploadPanel();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final active = app.activeUploads;
    final total = app.uploads.length;
    final done = total - active.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: FtsCard(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Row(children: [
              Expanded(child: Text('Envoi vers ${app.peer} · $done sur $total', style: T.h)),
            ]),
          ),
          const Divider(),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
            child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
              for (final t in active)
                FileRow(
                  leading: TypeTile(name: t.name),
                  title: t.name,
                  subtitleWidget: switch (t.status) {
                    UploadStatus.running => Bar(t.progress),
                    UploadStatus.failed => Text(t.error, style: const TextStyle(fontSize: 12, color: C.danger), maxLines: 1, overflow: TextOverflow.ellipsis),
                    _ => Text('En attente · ${fmtSize(t.size)}', style: T.sub),
                  },
                  trailing: switch (t.status) {
                    UploadStatus.running => SizedBox(width: 44, child: Text('${(t.progress * 100).round()} %', textAlign: TextAlign.right, style: T.mono)),
                    UploadStatus.failed => TextButton(onPressed: () => app.retry(t), child: const Text('Réessayer')),
                    _ => IconButton(onPressed: () => app.cancelUpload(t), icon: const Icon(Icons.close, size: 18, color: C.muted)),
                  },
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}
