import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../state/app_state.dart';
import '../widgets/ui.dart';
import 'preview_screen.dart';
import 'shell.dart';

enum _Filter { all, sent, received }

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final all = app.files;
    final sent = all.where((f) => !f.fromPc).toList();
    final volume = all.fold<int>(0, (a, f) => a + f.size);

    final shown = switch (_filter) {
      _Filter.all => all,
      _Filter.sent => sent,
      _Filter.received => all.where((f) => f.fromPc).toList(),
    };
    final failed = _filter == _Filter.received ? <UploadTask>[] : app.failedUploads;

    // Regroupement par jour (fichiers + envois échoués).
    final entries = <(DateTime, Object)>[
      for (final f in shown) (f.uploadedAt ?? DateTime.now(), f),
      for (final u in failed) (u.at, u),
    ]..sort((a, b) => b.$1.compareTo(a.$1));

    final rows = <Widget>[];
    String? day;
    for (final (at, item) in entries) {
      final label = dayLabel(at);
      if (label != day) {
        day = label;
        rows.add(Container(
          width: double.infinity,
          color: C.surface2,
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Text(label.toUpperCase(), style: T.label.copyWith(fontSize: 11)),
        ));
      }
      if (item is TransferFile) {
        rows.add(FileRow(
          leading: _DirIcon(item.fromPc ? Icons.download : Icons.upload),
          title: item.name,
          subtitle: '${item.fromPc ? 'Reçu' : 'Envoyé'} · ${fmtSize(item.size)} · ${item.uploadedAt == null ? '' : fmtTime(item.uploadedAt!)}',
          onTap: () => openPreview(context, item),
        ));
      } else if (item is UploadTask) {
        rows.add(FileRow(
          leading: const _DirIcon(Icons.close, color: C.danger),
          title: item.name,
          subtitleWidget: Text('Interrompu · ${fmtTime(item.at)}', style: const TextStyle(fontSize: 12, color: C.danger)),
          trailing: app.connected
              ? OutlinedButton(
                  onPressed: () => app.retry(item),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 32), padding: const EdgeInsets.symmetric(horizontal: 10)),
                  child: const Text('Réessayer', style: TextStyle(fontSize: 12)),
                )
              : null,
        ));
      }
    }

    return Column(children: [
      const ScreenHeader(title: 'Historique'),
      Expanded(
        child: RefreshIndicator(
          onRefresh: app.refresh,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
            FtsCard(
              child: IntrinsicHeight(
                child: Row(children: [
                  _Stat('${all.length}', 'Transferts'),
                  const VerticalDivider(width: 1, color: C.border),
                  _Stat('${sent.length}', 'Envoyés'),
                  const VerticalDivider(width: 1, color: C.border),
                  _Stat(fmtSize(volume), 'Volume'),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<_Filter>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  backgroundColor: C.surface,
                  selectedBackgroundColor: C.surface2,
                  selectedForegroundColor: C.ink,
                  foregroundColor: C.ink2,
                  side: const BorderSide(color: C.borderStrong),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                segments: const [
                  ButtonSegment(value: _Filter.all, label: Text('Tout')),
                  ButtonSegment(value: _Filter.sent, label: Text('Envoyés')),
                  ButtonSegment(value: _Filter.received, label: Text('Reçus')),
                ],
                selected: {_filter},
                onSelectionChanged: (s) => setState(() => _filter = s.first),
              ),
            ),
            const SizedBox(height: 12),
            if (rows.isEmpty)
              EmptyState(
                icon: Icons.history,
                title: 'Aucun transfert',
                text: app.connected
                    ? 'Les fichiers échangés pendant cette session apparaîtront ici.'
                    : 'Connectez-vous à un PC ou à un téléphone pour voir les transferts de la session.',
              )
            else
              FtsCard(child: Column(children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) const Divider(),
                  rows[i],
                ]
              ])),
          ]),
        ),
      ),
    ]);
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value;
  final String label;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
            Text(label, style: T.sub),
          ]),
        ),
      );
}

class _DirIcon extends StatelessWidget {
  const _DirIcon(this.icon, {this.color = C.ink2});
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(border: Border.all(color: C.border), borderRadius: BorderRadius.circular(kRadiusSm)),
        child: Icon(icon, size: 16, color: color),
      );
}
