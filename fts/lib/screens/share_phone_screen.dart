import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/format.dart';
import '../core/phone_host.dart';
import '../core/storage.dart';
import '../core/theme.dart';
import '../state/app_state.dart';
import '../widgets/ui.dart';

/// Ouvre l'écran de partage (sans doublon si déjà affiché).
Future<void> openPhoneShare(BuildContext context) async {
  if (SharePhoneScreen.isOpen) return;
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SharePhoneScreen()));
}

/// Partage entre téléphones, côté hôte : ce téléphone affiche un QR code,
/// l'autre le scanne avec « Scanner le QR code » comme pour un PC.
class SharePhoneScreen extends StatefulWidget {
  const SharePhoneScreen({super.key});

  static bool isOpen = false;

  @override
  State<SharePhoneScreen> createState() => _SharePhoneScreenState();
}

class _SharePhoneScreenState extends State<SharePhoneScreen> with WidgetsBindingObserver {
  late final PhoneHost _host = AppScope.read(context).host;
  bool _starting = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    SharePhoneScreen.isOpen = true;
    WidgetsBinding.instance.addObserver(this);
    _host.addListener(_changed);
    // Partage déjà actif (écran rouvert) : on l'affiche tel quel.
    if (_host.running) {
      _starting = false;
    } else {
      _start();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _host.removeListener(_changed);
    // Le partage continue après la fermeture de l'écran (service Android).
    SharePhoneScreen.isOpen = false;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Retour des réglages (WiFi / point d'accès activé) : adresse à jour.
    if (state == AppLifecycleState.resumed) {
      if (_host.running) {
        _host.refreshIp();
      } else if (_error != null) {
        _start();
      }
    }
  }

  void _changed() {
    if (!mounted) return;
    // Arrêté ailleurs (notification, bandeau de l'accueil) : le QR affiché
    // ne fonctionne plus, on ferme l'écran.
    if (!_host.running && !_starting && _error == null) {
      showToast(context, 'Partage arrêté.');
      Navigator.of(context).maybePop();
      return;
    }
    setState(() {});
  }

  Future<void> _start() async {
    setState(() {
      _starting = true;
      _error = null;
    });
    String? err;
    try {
      err = await _host.start();
    } catch (e) {
      err = 'Impossible de démarrer le partage : $e';
    }
    if (!mounted) return;
    setState(() {
      _starting = false;
      _error = err;
    });
  }

  Future<void> _pick() async {
    final res = await FilePicker.platform.pickFiles(allowMultiple: true);
    if (res == null || !mounted) return;
    final files = res.files.where((f) => f.path != null).map((f) => File(f.path!)).toList();
    _host.share(files);
    if (files.isNotEmpty) {
      showToast(context, _host.guestOnline
          ? '${files.length} fichier${files.length > 1 ? 's' : ''} disponible${files.length > 1 ? 's' : ''} sur l\'autre téléphone'
          : 'Fichiers prêts : ils apparaîtront sur l\'autre téléphone dès sa connexion.');
    }
  }

  Future<void> _stopSharing() async {
    if (_host.guestOnline || _host.receiving.isNotEmpty) {
      if (!await _confirmStop()) return;
    }
    // _changed() ferme l'écran quand le serveur s'arrête.
    await _host.stop();
  }

  Future<bool> _confirmStop() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Arrêter le partage ?'),
        content: const Text("L'autre téléphone sera déconnecté."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Continuer')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Arrêter')),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        body: SafeArea(
          child: Column(children: [
            Container(
              color: C.bg,
              padding: const EdgeInsets.fromLTRB(4, 6, 16, 6),
              child: Row(children: [
                IconButton(onPressed: () => Navigator.maybePop(context), icon: const Icon(Icons.arrow_back)),
                const SizedBox(width: 4),
                const Expanded(child: Text('Partager avec un téléphone', style: T.title, overflow: TextOverflow.ellipsis)),
              ]),
            ),
            Expanded(child: _body()),
            if (_host.running)
              ActionBar(children: [
                OutlinedButton(
                  onPressed: _stopSharing,
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), foregroundColor: C.danger),
                  child: const Text('Arrêter'),
                ),
                Expanded(
                  child: PrimaryButton(label: 'Envoyer des fichiers', icon: Icons.upload_outlined, onPressed: _pick),
                ),
              ]),
          ]),
        ),
    );
  }

  Widget _body() {
    if (_starting) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        EmptyState(
          icon: Icons.wifi_off_outlined,
          title: 'Partage impossible',
          text: _error!,
          action: OutlinedButton(onPressed: _start, child: const Text('Réessayer')),
        ),
      ]);
    }

    final online = _host.guestOnline;
    final files = _host.files;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
      FtsCard(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
        child: Column(children: [
          if (online)
            _Connected(name: _host.guestName ?? 'Téléphone invité')
          else ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: C.border),
                borderRadius: BorderRadius.circular(kRadius),
              ),
              child: QrImageView(data: _host.pairingUrl, size: 200, padding: EdgeInsets.zero),
            ),
            const SizedBox(height: 14),
            const Text('Sur l\'autre téléphone, ouvrez SenIci et touchez « Scanner un QR code ».',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: C.ink2)),
            const SizedBox(height: 6),
            SelectableText('${_host.address}/?token=${_host.token}', textAlign: TextAlign.center, style: T.mono),
            const SizedBox(height: 12),
            const FtsBadge('En attente de connexion', tone: BadgeTone.neutral, dot: true),
          ],
        ]),
      ),
      if (!online) ...[
        const SizedBox(height: 10),
        const _Tip(),
      ],
      for (final e in _host.receiving.entries) ...[
        const SizedBox(height: 10),
        FtsCard(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Réception : ${e.key}', style: T.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            Bar(e.value),
          ]),
        ),
      ],
      const SizedBox(height: 16),
      SectionLabel('Échanges · ${files.length}'),
      const SizedBox(height: 8),
      if (files.isEmpty)
        const EmptyState(
          icon: Icons.swap_horiz,
          title: 'Aucun fichier pour l\'instant',
          text: 'Les fichiers reçus sont enregistrés dans Téléchargements/SenIci.',
        )
      else
        FtsListCard(children: [
          for (final f in files)
            FileRow(
              leading: TypeTile(name: f.name, mime: f.mimeType),
              title: f.name,
              subtitle: '${fmtSize(f.size)} · ${f.toGuest ? 'envoyé' : 'reçu · ${DeviceStorage.prettyPath(f.path.substring(0, f.path.lastIndexOf('/')))}'}',
              trailing: f.toGuest
                  ? const Padding(padding: EdgeInsets.only(right: 6), child: Icon(Icons.north_east, size: 18, color: C.muted))
                  : const Padding(padding: EdgeInsets.only(right: 6), child: FtsBadge('Reçu', tone: BadgeTone.ok)),
              onTap: () => OpenFilex.open(f.path),
            ),
        ]),
    ]);
  }
}

class _Connected extends StatelessWidget {
  const _Connected({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: C.successSoft, borderRadius: BorderRadius.circular(kRadius)),
          child: const Icon(Icons.smartphone_outlined, color: C.success, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: const TextStyle(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
            const Text('Vous pouvez quitter cet écran : le partage continue.', style: T.sub),
          ]),
        ),
        const FtsBadge('Connecté', tone: BadgeTone.ok, dot: true),
      ]);
}

class _Tip extends StatelessWidget {
  const _Tip();

  @override
  Widget build(BuildContext context) => const FtsCard(
        padding: EdgeInsets.all(14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.wifi_tethering, size: 20, color: C.primary),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              "Pas de WiFi ? Activez le point d'accès mobile de ce téléphone et connectez l'autre dessus. "
              "Le transfert ne consomme pas de données mobiles.",
              style: TextStyle(fontSize: 13, color: C.ink2),
            ),
          ),
        ]),
      );
}
