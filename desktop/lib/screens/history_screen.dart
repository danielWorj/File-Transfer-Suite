import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../state/desktop_state.dart';
import '../ui/widgets.dart';
import 'shell.dart';

enum _Filter { all, received, sent }

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    final s = StateScope.of(context);
    final files = switch (_filter) {
      _Filter.all => s.files,
      _Filter.received => s.received,
      _Filter.sent => s.sentToMobile,
    };
    final failed = _filter == _Filter.received ? <UploadTask>[] : s.failedUploads;
    final entries = <(DateTime, Object)>[
      for (final f in files) (f.uploadedAt ?? DateTime.now(), f),
      for (final u in failed) (u.at, u),
    ]..sort((a, b) => b.$1.compareTo(a.$1));

    final rows = <Widget>[];
    String? day;
    for (final (at, item) in entries) {
      final label = dayLabel(at);
      if (label != day) {
        day = label;
        rows.add(Container(
          color: C.surface2,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Text(label.toUpperCase(), style: T.label),
        ));
      }
      rows.add(item is TransferFile ? _fileRow(s, item) : _failedRow(s, item as UploadTask));
    }

    return Column(children: [
      TopBar(title: 'Historique', actions: [
        Segmented<_Filter>(
          value: _filter,
          onChanged: (v) => setState(() => _filter = v),
          items: const [(_Filter.all, 'Tout'), (_Filter.received, 'Reçus'), (_Filter.sent, 'Envoyés')],
        ),
      ]),
      Expanded(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          FtsCard(
            child: IntrinsicHeight(
              child: Row(children: [
                _Stat('${s.files.length}', 'Transferts'),
                const VerticalDivider(width: 1, color: C.border),
                _Stat('${s.received.length}', 'Reçus du mobile'),
                const VerticalDivider(width: 1, color: C.border),
                _Stat('${s.sentToMobile.length}', 'Envoyés au mobile'),
                const VerticalDivider(width: 1, color: C.border),
                _Stat(fmtSize(s.volume), 'Volume total'),
              ]),
            ),
          ),
          const SizedBox(height: 20),
          FtsCard(
            child: rows.isEmpty
                ? const EmptyBlock(icon: Icons.history, title: 'Aucun transfert', text: 'Les échanges de cette session apparaîtront ici.')
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (var i = 0; i < rows.length; i++) ...[if (i > 0) const Divider(), rows[i]],
                  ]),
          ),
        ]),
      ),
    ]);
  }

  Widget _fileRow(DesktopState s, TransferFile f) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(children: [
          _DirIcon(f.toMobile ? Icons.upload : Icons.download),
          const SizedBox(width: 12),
          TypeTile(name: f.name, mime: f.mimeType),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(f.name, style: T.name, overflow: TextOverflow.ellipsis),
              Text(
                '${f.toMobile ? 'Envoyé à ${s.hasDevice ? s.devices.first.name : 'le mobile'}' : 'Reçu de ${f.source.isEmpty ? 'le mobile' : f.source}'} · ${fmtSize(f.size)}',
                style: T.sub,
              ),
            ]),
          ),
          Text(f.uploadedAt == null ? '' : fmtTime(f.uploadedAt!), style: T.mono),
          const SizedBox(width: 16),
          const Pill('Terminé', tone: Tone.ok),
        ]),
      );

  Widget _failedRow(DesktopState s, UploadTask t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(children: [
          const _DirIcon(Icons.upload),
          const SizedBox(width: 12),
          TypeTile(name: t.name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.name, style: T.name, overflow: TextOverflow.ellipsis),
              Text('Envoi vers le mobile · ${fmtSize(t.size)}', style: T.sub),
            ]),
          ),
          Text(fmtTime(t.at), style: T.mono),
          const SizedBox(width: 16),
          OutlinedButton(onPressed: () => s.retry(t), style: OutlinedButton.styleFrom(minimumSize: const Size(0, 28)), child: const Text('Réessayer')),
          const SizedBox(width: 8),
          const Pill('Interrompu', tone: Tone.error),
        ]),
      );
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value;
  final String label;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.4)),
            Text(label, style: T.sub),
          ]),
        ),
      );
}

class _DirIcon extends StatelessWidget {
  const _DirIcon(this.icon);
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(border: Border.all(color: C.border), borderRadius: BorderRadius.circular(kRadiusSm)),
        child: Icon(icon, size: 14, color: C.ink2),
      );
}
