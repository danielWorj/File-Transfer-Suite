import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../state/desktop_state.dart';
import '../ui/network_help.dart';
import '../ui/widgets.dart';
import 'send_screen.dart';
import 'shell.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = StateScope.of(context);
    return Column(children: [
      TopBar(title: 'Accueil', actions: [
        OutlinedButton.icon(
          onPressed: s.regenerate,
          icon: const Icon(Icons.refresh, size: 16),
          label: const Text('Nouveau code'),
        ),
      ]),
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(width: 340, child: _QrCard()),
            const SizedBox(width: 20),
            Expanded(
              child: Column(children: [
                const _DeviceCard(),
                const SizedBox(height: 20),
                FtsCard(
                  child: Column(children: [
                    const CardHeader('Envoyer vers le téléphone'),
                    const Padding(padding: EdgeInsets.all(16), child: DropZone(compact: true)),
                    const UploadList(max: 3),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
      ),
    ]);
  }
}

class _QrCard extends StatelessWidget {
  const _QrCard();

  @override
  Widget build(BuildContext context) {
    final s = StateScope.of(context);
    final url = s.info?.pairingUrl;
    final address = s.info == null ? '' : '${s.info!.ip}:${s.info!.port}';
    return FtsCard(
      child: Column(children: [
        const CardHeader('Connecter un téléphone'),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(children: [
            Container(
              width: 220,
              height: 220,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(border: Border.all(color: C.border), borderRadius: BorderRadius.circular(kRadius)),
              child: url == null
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.wifi_off_outlined, color: C.danger),
                        const SizedBox(height: 8),
                        const Text('Aucun réseau détecté.\nConnectez ce PC au WiFi.',
                            textAlign: TextAlign.center, style: TextStyle(color: C.danger, fontSize: 13)),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => showNoNetworkDialog(context),
                          child: const Text('Pas de WiFi ?'),
                        ),
                      ]),
                    )
                  : QrImageView(
                      data: url,
                      padding: EdgeInsets.zero,
                      eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: C.ink),
                      dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: C.ink),
                    ),
            ),
            const SizedBox(height: 16),
            const Text('Scannez avec l\'application SenIci', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            const Text('ou avec l\'appareil photo pour ouvrir la version web',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: C.muted)),
            const SizedBox(height: 16),
            Container(
              height: 38,
              padding: const EdgeInsets.only(left: 12, right: 4),
              decoration: BoxDecoration(
                color: C.surface2,
                border: Border.all(color: C.border),
                borderRadius: BorderRadius.circular(kRadius),
              ),
              child: Row(children: [
                const Text('Adresse  ', style: T.sub),
                Expanded(child: SelectableText(address, style: T.mono, maxLines: 1)),
                IconButton(
                  tooltip: 'Copier le lien',
                  onPressed: url == null
                      ? null
                      : () {
                          Clipboard.setData(ClipboardData(text: url));
                          toast(context, 'Lien copié.', success: true);
                        },
                  icon: const Icon(Icons.copy_outlined, size: 16),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            const Text('Le téléphone doit être connecté au même WiFi que ce PC.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: C.muted, fontWeight: FontWeight.w600)),
            TextButton(
              onPressed: () => showNoNetworkDialog(context),
              child: const Text('Pas de WiFi ? Utiliser un point d’accès', style: TextStyle(fontSize: 12)),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard();

  @override
  Widget build(BuildContext context) {
    final s = StateScope.of(context);
    final d = s.devices.isEmpty ? null : s.devices.first;
    final toMobile = s.sentToMobile.length;
    return FtsCard(
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(border: Border.all(color: C.border), borderRadius: BorderRadius.circular(kRadius)),
              child: Icon(d == null ? Icons.phonelink_off_outlined : Icons.smartphone, color: C.ink2),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d?.name ?? 'Aucun téléphone connecté', style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  d == null
                      ? 'Scannez le QR code avec votre téléphone pour commencer.'
                      : 'Connecté depuis ${d.connectedAt == null ? '' : fmtTime(d.connectedAt!)} · ${d.kindLabel}'
                          '${s.devices.length > 1 ? ' · +${s.devices.length - 1} autre${s.devices.length > 2 ? 's' : ''}' : ''}',
                  style: T.sub,
                ),
              ]),
            ),
            d == null ? const Pill('En attente', dot: true) : const Pill('Connecté', tone: Tone.ok, dot: true),
          ]),
        ),
        Container(
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.border))),
          child: IntrinsicHeight(
            child: Row(children: [
              _Stat('${s.files.length}', 'Fichiers dans la session', onTap: () => Shell.goTo(context, AppPage.files)),
              const VerticalDivider(width: 1, color: C.border),
              _Stat(fmtSize(s.volume), 'Volume transféré'),
              const VerticalDivider(width: 1, color: C.border),
              _Stat('$toMobile', 'Envoyés vers le mobile'),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label, {this.onTap});
  final String value;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Expanded(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.4)),
              Text(label, style: T.sub),
            ]),
          ),
        ),
      );
}
