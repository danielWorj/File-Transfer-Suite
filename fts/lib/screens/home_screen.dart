import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../state/app_state.dart';
import '../widgets/ui.dart';
import 'preview_screen.dart';
import 'scan_screen.dart';
import 'shell.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Column(children: [
      ScreenHeader(
        title: 'FTS',
        leading: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(color: C.navy, borderRadius: BorderRadius.circular(kRadiusSm)),
          child: const Icon(Icons.swap_horiz, size: 18, color: Colors.white),
        ),
        actions: [
          IconButton(onPressed: () => openSettings(context), icon: const Icon(Icons.settings_outlined, color: C.ink2)),
        ],
      ),
      Expanded(child: app.connected ? const _Connected() : const _NotConnected()),
    ]);
  }
}

class _NotConnected extends StatelessWidget {
  const _NotConnected();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final busy = app.status == ConnStatus.connecting;
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 16), children: [
          FtsCard(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
            child: Column(children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(border: Border.all(color: C.border), borderRadius: BorderRadius.circular(kRadius)),
                child: const Icon(Icons.computer_outlined, color: C.ink2),
              ),
              const SizedBox(height: 14),
              const Text('Aucun PC connecté', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              const Text('Connectez-vous à votre ordinateur pour échanger des fichiers.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: C.muted)),
              const SizedBox(height: 18),
              const Divider(),
              const SizedBox(height: 14),
              for (final (i, s) in const [
                'Lancez FTS sur votre ordinateur',
                'Connectez les deux appareils au même WiFi',
                'Scannez le QR code affiché sur le PC',
              ].indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(children: [
                    Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.borderStrong)),
                      child: Text('${i + 1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(s, style: const TextStyle(fontSize: 13, color: C.ink2))),
                  ]),
                ),
            ]),
          ),
        ]),
      ),
      Container(
        decoration: const BoxDecoration(color: C.surface, border: Border(top: BorderSide(color: C.border))),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(children: [
          PrimaryButton(
            label: busy ? 'Connexion…' : 'Scanner le QR code du PC',
            icon: Icons.qr_code_scanner,
            busy: busy,
            onPressed: () => openScanner(context),
          ),
          TextButton(
            onPressed: busy ? null : () => showManualEntry(context),
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(44)),
            child: const Text("Saisir l'adresse manuellement"),
          ),
        ]),
      ),
    ]);
  }
}

class _Connected extends StatelessWidget {
  const _Connected();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final recent = app.files.take(5).toList();
    final newCount = app.newCount;
    return RefreshIndicator(
      onRefresh: app.refresh,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        FtsCard(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: C.successSoft, borderRadius: BorderRadius.circular(kRadius)),
              child: const Icon(Icons.computer_outlined, color: C.success, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(app.hostName, style: const TextStyle(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(app.address, style: T.mono),
              ]),
            ),
            app.realtime
                ? const FtsBadge('Connecté', tone: BadgeTone.ok, dot: true)
                : const FtsBadge('Reconnexion…', tone: BadgeTone.error, dot: true),
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: _Quick(
              icon: Icons.upload_outlined,
              title: 'Envoyer',
              sub: 'Vers le PC',
              onTap: () => Shell.goTo(context, 2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _Quick(
              icon: Icons.move_to_inbox_outlined,
              title: 'Recevoir',
              sub: newCount == 0 ? 'À jour' : '$newCount nouveau${newCount > 1 ? 'x' : ''}',
              onTap: () => Shell.goTo(context, 1),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        SectionLabel('Récents',
            trailing: recent.isEmpty
                ? null
                : GestureDetector(
                    onTap: () => Shell.goTo(context, 3),
                    child: const Text('Tout voir', style: TextStyle(fontSize: 13, color: C.primary, fontWeight: FontWeight.w600)),
                  )),
        const SizedBox(height: 8),
        if (recent.isEmpty)
          const EmptyState(
            icon: Icons.swap_horiz,
            title: 'Aucun échange pour l\'instant',
            text: 'Les fichiers envoyés et reçus apparaîtront ici.',
          )
        else
          FtsListCard(children: [
            for (final f in recent)
              SessionFileRow(
                file: f,
                subtitle: '${fmtSize(f.size)} · ${f.fromPc ? 'du PC' : 'envoyé'}',
                trailing: f.fromPc && !app.isDownloaded(f)
                    ? const Padding(padding: EdgeInsets.only(right: 6), child: FtsBadge('Nouveau', tone: BadgeTone.info))
                    : null,
                onTap: () => openPreview(context, f),
              ),
          ]),
      ]),
    );
  }
}

class _Quick extends StatelessWidget {
  const _Quick({required this.icon, required this.title, required this.sub, required this.onTap});
  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FtsCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: C.primarySoft, borderRadius: BorderRadius.circular(kRadius)),
            child: Icon(icon, color: C.primary, size: 20),
          ),
          const SizedBox(height: 10),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          Text(sub, style: T.sub),
        ]),
      );
}
