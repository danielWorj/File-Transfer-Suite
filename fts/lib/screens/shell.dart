import 'package:flutter/material.dart';

import '../core/storage.dart';
import '../core/theme.dart';
import '../state/app_state.dart';
import '../widgets/network_gate.dart';
import '../widgets/ui.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'received_screen.dart';
import 'scan_screen.dart';
import 'send_screen.dart';

/// Coquille : contenu de l'onglet + barre de navigation à 4 onglets.
class Shell extends StatefulWidget {
  const Shell({super.key});

  static void goTo(BuildContext context, int tab) =>
      context.findAncestorStateOfType<_ShellState>()?.select(tab);

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;
  AppState? _app;

  void select(int i) => setState(() => _tab = i);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.read(context);
    if (_app != app) {
      _app?.removeListener(_onState);
      _app = app..addListener(_onState);
    }
  }

  void _onState() {
    final app = _app!;
    final msg = app.takeNotice();
    if (msg != null && mounted) {
      final error = app.noticeIsError;
      final success = app.noticeIsSuccess;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showToast(context, msg, error: error, success: success);
      });
    }
  }

  @override
  void dispose() {
    _app?.removeListener(_onState);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final pages = [
      const HomeScreen(),
      const ReceivedScreen(),
      const SendScreen(),
      const HistoryScreen(),
    ];
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) select(0);
      },
      child: Scaffold(
        body: SafeArea(bottom: false, child: IndexedStack(index: _tab, children: pages)),
        bottomNavigationBar: _BottomNav(
          index: _tab,
          badge: app.connected ? app.newCount : 0,
          onTap: select,
        ),
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.index, required this.onTap, this.badge = 0});
  final int index;
  final int badge;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.home_outlined, Icons.home, 'Accueil'),
      (Icons.move_to_inbox_outlined, Icons.move_to_inbox, 'Reçus'),
      (Icons.folder_outlined, Icons.folder, 'Envoyer'),
      (Icons.history, Icons.history, 'Historique'),
    ];
    return Container(
      decoration: const BoxDecoration(
        color: C.surface,
        border: Border(top: BorderSide(color: C.border)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: InkWell(
                  onTap: () => onTap(i),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Badge(
                      isLabelVisible: i == 1 && badge > 0,
                      label: Text('$badge'),
                      backgroundColor: C.primary,
                      child: Icon(index == i ? items[i].$2 : items[i].$1,
                          size: 22, color: index == i ? C.primary : C.muted),
                    ),
                    const SizedBox(height: 3),
                    Text(items[i].$3,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: index == i ? FontWeight.w600 : FontWeight.w500,
                          color: index == i ? C.primary : C.muted,
                        )),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// En-tête d'écran : titre + actions.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({super.key, required this.title, this.leading, this.actions = const []});
  final String title;
  final Widget? leading;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Container(
        color: C.bg,
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(children: [
          if (leading != null) ...[leading!, const SizedBox(width: 10)],
          Expanded(child: Text(title, style: T.title)),
          ...actions,
        ]),
      );
}

/// Ouvre le scanner ; retourne quand la connexion est établie ou annulée.
/// Sans WiFi ni point d'accès, explique d'abord comment relier les appareils.
Future<void> openScanner(BuildContext context) async {
  if (!await ensureLocalNetwork(context, NetPurpose.connect)) return;
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ScanScreen()));
}

/// Feuille « Paramètres » : PC connecté, dossier, autorisation.
Future<void> openSettings(BuildContext context) async {
  final app = AppScope.read(context);
  final full = await DeviceStorage.hasFullAccess();
  final dir = await DeviceStorage.downloadDir();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Paramètres', style: T.title),
          const SizedBox(height: 16),
          FtsListCard(children: [
            FileRow(
              leading: Icon(app.isPhone ? Icons.smartphone_outlined : Icons.computer_outlined, color: C.ink2),
              title: app.connected ? app.hostName : 'Aucun appareil connecté',
              subtitle: app.connected ? app.address : 'Scannez le QR code du PC ou d\'un autre téléphone',
              trailing: app.connected
                  ? TextButton(
                      onPressed: () {
                        app.disconnect();
                        Navigator.pop(ctx);
                      },
                      child: const Text('Déconnecter'))
                  : null,
            ),
            FileRow(
              leading: const Icon(Icons.folder_outlined, color: C.ink2),
              title: 'Fichiers reçus',
              subtitle: DeviceStorage.prettyPath(dir.path),
            ),
            FileRow(
              leading: const Icon(Icons.shield_outlined, color: C.ink2),
              title: 'Accès à tous les fichiers',
              subtitle: full ? 'Autorisé' : 'Non autorisé',
              trailing: full
                  ? const FtsBadge('Actif', tone: BadgeTone.ok, dot: true)
                  : TextButton(
                      onPressed: () async {
                        await DeviceStorage.requestFullAccess();
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: const Text('Autoriser')),
            ),
          ]),
        ]),
      ),
    ),
  );
}
