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
import '../widgets/network_gate.dart';
import '../widgets/ui.dart';

/// Ouvre l'écran de partage (sans doublon si déjà affiché).
/// Sans WiFi ni point d'accès, propose d'abord d'activer le point d'accès.
Future<void> openPhoneShare(BuildContext context) async {
  if (SharePhoneScreen.isOpen) return;
  final host = AppScope.read(context).host;
  if (!host.running && !await ensureLocalNetwork(context, NetPurpose.share)) return;
  if (!context.mounted || SharePhoneScreen.isOpen) return;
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
    if (files.isEmpty) return;
    final n = _host.onlineGuests.length;
    showToast(
        context,
        n == 0
            ? 'Fichiers prêts : ils apparaîtront sur chaque téléphone qui se connecte.'
            : '${files.length > 1 ? 'Fichiers disponibles' : 'Fichier disponible'} sur $n téléphone${n > 1 ? 's' : ''}.');
  }

  Future<void> _stopSharing() async {
    if (_host.guestOnline || _host.receiving.isNotEmpty) {
      if (!await _confirmStop()) return;
    }
    // _changed() ferme l'écran quand le serveur s'arrête.
    await _host.stop();
  }

  Future<bool> _confirmStop() async {
    final n = _host.onlineGuests.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Arrêter le partage ?'),
        content: Text(n > 1 ? 'Les $n téléphones connectés seront déconnectés.' : "L'autre téléphone sera déconnecté."),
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
              const Expanded(child: Text('Partager avec des téléphones', style: T.title, overflow: TextOverflow.ellipsis)),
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
          // Le réseau a disparu entre-temps : même aide que depuis l'accueil.
          action: OutlinedButton(
            onPressed: () async {
              if (await ensureLocalNetwork(context, NetPurpose.share) && mounted) _start();
            },
            child: const Text('Réessayer'),
          ),
        ),
      ]);
    }

    final online = _host.onlineGuests;
    final shared = _host.files.where((f) => f.toGuest).toList();
    final received = _host.received;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
      // Le QR reste affiché : d'autres téléphones peuvent rejoindre à tout moment.
      FtsCard(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
        child: Column(children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: C.border),
              borderRadius: BorderRadius.circular(kRadius),
            ),
            child: QrImageView(data: _host.pairingUrl, size: online.isEmpty ? 200 : 150, padding: EdgeInsets.zero),
          ),
          const SizedBox(height: 14),
          const Text(
              'Sur les autres téléphones, ouvrez SenIci et touchez « Scanner un QR code ». '
              'Plusieurs téléphones peuvent se connecter.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: C.ink2)),
          const SizedBox(height: 6),
          SelectableText('${_host.address}/?token=${_host.token}', textAlign: TextAlign.center, style: T.mono),
          const SizedBox(height: 12),
          online.isEmpty
              ? const FtsBadge('En attente de téléphones', tone: BadgeTone.neutral, dot: true)
              : FtsBadge('${online.length} connecté${online.length > 1 ? 's' : ''}', tone: BadgeTone.ok, dot: true),
        ]),
      ),
      if (online.isEmpty) ...[
        const SizedBox(height: 10),
        const _Tip(),
      ] else ...[
        const SizedBox(height: 16),
        SectionLabel('Connectés · ${online.length}'),
        const SizedBox(height: 8),
        FtsListCard(children: [
          for (final g in online)
            FileRow(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: C.successSoft, borderRadius: BorderRadius.circular(kRadius)),
                child: const Icon(Icons.smartphone_outlined, color: C.success, size: 20),
              ),
              title: g.name,
              subtitle: shared.isEmpty
                  ? 'Connecté'
                  : 'A reçu ${shared.where((f) => f.receivedBy.contains(g.id)).length} sur ${shared.length}',
            ),
        ]),
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text('Vous pouvez quitter cet écran : le partage continue.', style: T.sub),
        ),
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
      SectionLabel('Partagés · ${shared.length}'),
      const SizedBox(height: 8),
      if (shared.isEmpty)
        const EmptyState(
          icon: Icons.co_present_outlined,
          title: 'Rien de partagé pour l\'instant',
          text: 'Touchez « Envoyer des fichiers » : un cours ou un TP partagé ici arrive sur tous les téléphones connectés.',
        )
      else
        FtsListCard(children: [
          for (final f in shared)
            FileRow(
              leading: TypeTile(name: f.name, mime: f.mimeType),
              title: f.name,
              // Sur : les connectés + ceux déjà partis après l'avoir reçu.
              subtitle: () {
                final total = {...online.map((g) => g.id), ...f.receivedBy}.length;
                return '${fmtSize(f.size)} · reçu par ${f.receivedBy.length}${total > 0 ? ' sur $total' : ''}';
              }(),
              trailing: IconButton(
                tooltip: 'Ne plus partager',
                onPressed: () => _host.unshare(f),
                icon: const Icon(Icons.close, size: 20, color: C.muted),
              ),
              onTap: () => OpenFilex.open(f.path),
            ),
        ]),
      if (received.isNotEmpty) ...[
        const SizedBox(height: 16),
        SectionLabel('Reçus · ${received.length}'),
        const SizedBox(height: 8),
        FtsListCard(children: [
          for (final f in received)
            FileRow(
              leading: TypeTile(name: f.name, mime: f.mimeType),
              title: f.name,
              subtitle: '${fmtSize(f.size)} · de ${f.source}',
              trailing: const Padding(padding: EdgeInsets.only(right: 6), child: FtsBadge('Reçu', tone: BadgeTone.ok)),
              onTap: () => OpenFilex.open(f.path),
            ),
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Enregistrés dans ${DeviceStorage.prettyPath(received.first.path.substring(0, received.first.path.lastIndexOf('/')))}',
              style: T.sub),
        ),
      ],
    ]);
  }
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
              "Pas de WiFi ? Activez le point d'accès mobile de ce téléphone et connectez les autres dessus "
              "(une dizaine de téléphones au maximum selon les modèles). Le transfert ne consomme pas de données mobiles.",
              style: TextStyle(fontSize: 13, color: C.ink2),
            ),
          ),
        ]),
      );
}