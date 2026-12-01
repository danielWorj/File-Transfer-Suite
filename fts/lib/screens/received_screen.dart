import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../state/app_state.dart';
import '../widgets/ui.dart';
import 'preview_screen.dart';
import 'shell.dart';

/// Fichiers envoyés par le PC : aperçu, téléchargement, « Tout télécharger ».
class ReceivedScreen extends StatelessWidget {
  const ReceivedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final files = app.received;
    final pending = app.pendingDownloads;
    final total = files.fold<int>(0, (a, f) => a + f.size);

    return Column(children: [
      ScreenHeader(title: 'Reçus', actions: [
        if (app.connected)
          IconButton(onPressed: app.refresh, icon: const Icon(Icons.refresh, color: C.ink2)),
      ]),
      Expanded(
        child: !app.connected
            ? ListView(padding: const EdgeInsets.all(16), children: [
                EmptyState(
                  icon: Icons.computer_outlined,
                  title: 'Aucun appareil connecté',
                  text: 'Connectez-vous à un PC ou à un autre téléphone pour recevoir ses fichiers.',
                  action: FilledButton.icon(
                    onPressed: () => openScanner(context),
                    icon: const Icon(Icons.qr_code_scanner, size: 18),
                    label: const Text('Scanner un QR code'),
                  ),
                ),
              ])
            : RefreshIndicator(
                onRefresh: app.refresh,
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 16), children: [
                  if (files.isEmpty)
                    EmptyState(
                      icon: Icons.move_to_inbox_outlined,
                      title: 'Aucun fichier pour l\'instant',
                      text: 'Les fichiers envoyés depuis ${app.peer} apparaîtront ici automatiquement.',
                    )
                  else ...[
                    SectionLabel('${app.isPhone ? 'Du téléphone' : 'Du PC'} · ${files.length} fichier${files.length > 1 ? 's' : ''} · ${fmtSize(total)}'),
                    const SizedBox(height: 8),
                    FtsListCard(children: [
                      for (final f in files)
                        SessionFileRow(
                          file: f,
                          onTap: () => openPreview(context, f),
                          subtitle: app.downloading.containsKey(f.id) ? null : '${fmtSize(f.size)} · ${fmtAgo(f.uploadedAt)}',
                          trailing: _DownloadButton(file: f),
                        ),
                    ]),
                    const SizedBox(height: 10),
                    const Row(children: [
                      Icon(Icons.folder_outlined, size: 15, color: C.muted),
                      SizedBox(width: 6),
                      Text('Enregistrés dans Téléchargements/SenIci', style: T.sub),
                    ]),
                  ],
                ]),
              ),
      ),
      if (app.connected && pending.isNotEmpty)
        ActionBar(children: [
          Expanded(
            child: PrimaryButton(
              icon: Icons.download,
              busy: app.bulkRunning,
              label: app.bulkRunning
                  ? 'Téléchargement… ${files.length - pending.length}/${files.length}'
                  : pending.length == 1
                      ? 'Télécharger (1)'
                      : 'Tout télécharger (${pending.length})',
              onPressed: app.downloadAll,
            ),
          ),
        ]),
    ]);
  }
}

class _DownloadButton extends StatelessWidget {
  const _DownloadButton({required this.file});
  final TransferFile file;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = app.downloading[file.id];
    if (p != null) {
      return SizedBox(
        width: 48,
        child: Text('${(p * 100).round()} %', textAlign: TextAlign.right, style: T.mono),
      );
    }
    if (app.isDownloaded(file)) {
      return const SizedBox(width: 48, child: Icon(Icons.check, color: C.success));
    }
    return IconButton(
      tooltip: 'Télécharger',
      onPressed: () => app.download(file),
      icon: const Icon(Icons.download_outlined, color: C.ink2),
    );
  }
}
