import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../state/desktop_state.dart';
import '../ui/network_help.dart';
import '../ui/widgets.dart';
import 'files_screen.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'send_screen.dart';

enum AppPage { home, files, send, history }

class Shell extends StatefulWidget {
  const Shell({super.key});
  static void goTo(BuildContext context, AppPage p) => context.findAncestorStateOfType<_ShellState>()?.go(p);

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  AppPage _page = AppPage.home;
  DesktopState? _s;

  void go(AppPage p) => setState(() => _page = p);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = StateScope.read(context);
    if (_s != s) {
      _s?.removeListener(_onState);
      _s = s..addListener(_onState);
    }
  }

  /// Fenêtre « pas de réseau » déjà montrée pour la coupure en cours.
  bool _netPrompted = false;

  void _checkNetwork() {
    final s = _s!;
    if (s.status != ServerStatus.running || s.info == null || s.isWebPreview) return;
    if (s.info!.pairingUrl != null) {
      _netPrompted = false; // réseau revenu : on pourra prévenir à la prochaine coupure
      return;
    }
    if (_netPrompted) return;
    _netPrompted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showNoNetworkDialog(context);
    });
  }

  void _onState() {
    _checkNetwork();
    final msg = _s!.takeNotice();
    if (msg != null) {
      final err = _s!.noticeError;
      final ok = _s!.noticeSuccess;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) toast(context, msg, error: err, success: ok);
      });
    }
  }

  @override
  void dispose() {
    _s?.removeListener(_onState);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = StateScope.of(context);
    if (s.status != ServerStatus.running) return _Startup(state: s);

    final body = switch (_page) {
      AppPage.home => const HomeScreen(),
      AppPage.files => const FilesScreen(),
      AppPage.send => const SendScreen(),
      AppPage.history => const HistoryScreen(),
    };
    return Scaffold(
      body: Row(children: [
        _Sidebar(page: _page, onSelect: go),
        Expanded(child: body),
      ]),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.page, required this.onSelect});
  final AppPage page;
  final ValueChanged<AppPage> onSelect;

  @override
  Widget build(BuildContext context) {
    final s = StateScope.of(context);
    final info = s.info;
    return Container(
      width: 232,
      decoration: const BoxDecoration(
        color: C.surface2,
        border: Border(right: BorderSide(color: C.border)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 18, 12, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(8, 0, 8, 20),
          child: Brand(),
        ),
        _NavItem(icon: Icons.home_outlined, label: 'Accueil', on: page == AppPage.home, onTap: () => onSelect(AppPage.home)),
        _NavItem(
          icon: Icons.move_to_inbox_outlined,
          label: 'Fichiers',
          count: s.files.length,
          on: page == AppPage.files,
          onTap: () => onSelect(AppPage.files),
        ),
        _NavItem(icon: Icons.upload_outlined, label: 'Envoyer', on: page == AppPage.send, onTap: () => onSelect(AppPage.send)),
        _NavItem(icon: Icons.history, label: 'Historique', on: page == AppPage.history, onTap: () => onSelect(AppPage.history)),
        const Spacer(),
        const Divider(),
        const SizedBox(height: 12),
        _FootRow('Serveur', const Pill('Actif', tone: Tone.ok, dot: true)),
        _FootRow('Adresse', Text(info?.ip ?? '—', style: T.mono)),
        _FootRow(
          'Appareil',
          Flexible(
            child: Text(s.hasDevice ? s.devices.first.name : 'Aucun',
                style: const TextStyle(fontSize: 12, color: C.ink), overflow: TextOverflow.ellipsis),
          ),
        ),
        const SizedBox(height: 6),
        _NavItem(icon: Icons.folder_open_outlined, label: 'Dossier de réception', on: false, onTap: s.openFolder),
      ]),
    );
  }
}

class Brand extends StatelessWidget {
  const Brand({super.key, this.subtitle = 'Transfert local'});
  final String subtitle;
  @override
  Widget build(BuildContext context) => Row(children: [
        Image.asset('assets/senici.png', width: 32, height: 32, filterQuality: FilterQuality.medium),
        const SizedBox(width: 10),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('SenIci', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          Text(subtitle, style: T.sub),
        ]),
      ]);
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.label, required this.on, required this.onTap, this.count});
  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;
  final int? count;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Material(
          color: on ? C.surface : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kRadius),
            side: on ? const BorderSide(color: C.border) : BorderSide.none,
          ),
          child: InkWell(
            onTap: onTap,
            hoverColor: C.hover,
            borderRadius: BorderRadius.circular(kRadius),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(children: [
                Icon(icon, size: 18, color: on ? C.primary : C.ink2),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(label,
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: on ? C.ink : C.ink2)),
                ),
                if (count != null && count! > 0)
                  Text('$count', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: C.muted)),
              ]),
            ),
          ),
        ),
      );
}

class _FootRow extends StatelessWidget {
  const _FootRow(this.label, this.value);
  final String label;
  final Widget value;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        child: Row(children: [
          Text(label, style: T.sub),
          const SizedBox(width: 8),
          const Spacer(),
          value,
        ]),
      );
}

/// En-tête de page (titre + actions).
class TopBar extends StatelessWidget {
  const TopBar({super.key, required this.title, this.actions = const []});
  final String title;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Container(
        height: 60,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: const BoxDecoration(color: C.surface, border: Border(bottom: BorderSide(color: C.border))),
        child: Row(children: [
          Text(title, style: T.page),
          const Spacer(),
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            actions[i],
          ],
        ]),
      );
}

/// Écran affiché pendant le démarrage du serveur ou en cas d'erreur.
class _Startup extends StatelessWidget {
  const _Startup({required this.state});
  final DesktopState state;

  @override
  Widget build(BuildContext context) {
    final failed = state.status == ServerStatus.error;
    return Scaffold(
      body: Center(
        child: SizedBox(
          width: 420,
          child: FtsCard(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Brand(subtitle: 'File Transfer Suite'),
              const SizedBox(height: 24),
              if (!failed) ...[
                const Text('Démarrage…', style: T.page),
                const SizedBox(height: 6),
                const Text('Préparation du partage de fichiers sur votre réseau local.', style: TextStyle(color: C.muted, fontSize: 13)),
                const SizedBox(height: 18),
                const Bar(null),
              ] else ...[
                Row(children: [
                  const Icon(Icons.error_outline, color: C.danger, size: 20),
                  const SizedBox(width: 8),
                  Text('Impossible de démarrer', style: T.page.copyWith(color: C.danger)),
                ]),
                const SizedBox(height: 8),
                Text(state.error, style: const TextStyle(color: C.ink2, fontSize: 13)),
                const SizedBox(height: 20),
                FilledButton.icon(onPressed: state.start, icon: const Icon(Icons.refresh, size: 18), label: const Text('Réessayer')),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
