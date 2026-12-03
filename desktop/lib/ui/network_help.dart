import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../platform/platform.dart' as platform;
import 'widgets.dart';

/// Fenêtre « Pas de réseau » : le PC n'est relié à aucun réseau local, le
/// téléphone ne peut donc pas le joindre. Explique les deux méthodes sans WiFi
/// et ouvre directement la bonne page des Paramètres Windows.
Future<void> showNoNetworkDialog(BuildContext context) => showDialog<void>(
      context: context,
      builder: (_) => const _NoNetworkDialog(),
    );

class _NoNetworkDialog extends StatelessWidget {
  const _NoNetworkDialog();

  Future<void> _open(BuildContext context, String page) async {
    final ok = await platform.openWindowsSettings(page);
    if (!context.mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      toast(context, 'Ouvrez Paramètres Windows › Réseau et Internet.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: const Icon(Icons.wifi_tethering, color: C.primary, size: 32),
      title: const Text('Ce PC n’est connecté à aucun réseau'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text(
              'Le PC et le téléphone doivent être connectés au même WiFi pour échanger des fichiers. '
              'Pas de WiFi ? Utilisez un point d’accès :',
              style: TextStyle(fontSize: 14, color: C.ink2),
            ),
            const SizedBox(height: 16),
            _Method(
              title: 'Méthode 1 · Point d’accès du téléphone (recommandé)',
              steps: const [
                'Sur le téléphone, activez le point d’accès (Paramètres › Point d’accès).',
                'Sur ce PC, connectez-vous à ce réseau dans la liste des WiFi.',
                'Le QR code s’affiche : scannez-le avec SenIci.',
              ],
              button: OutlinedButton.icon(
                onPressed: () => _open(context, 'network-wifi'),
                icon: const Icon(Icons.wifi, size: 18),
                label: const Text('Ouvrir les réseaux WiFi'),
              ),
            ),
            const SizedBox(height: 12),
            _Method(
              title: 'Méthode 2 · Point d’accès mobile de Windows',
              steps: const [
                'Activez « Point d’accès sans fil mobile » sur ce PC.',
                'Sur le téléphone, connectez-vous au réseau affiché par Windows.',
                'Revenez dans SenIci et scannez le QR code.',
              ],
              button: FilledButton.icon(
                onPressed: () => _open(context, 'network-mobilehotspot'),
                icon: const Icon(Icons.wifi_tethering, size: 18),
                label: const Text('Activer le point d’accès Windows'),
              ),
            ),
            const SizedBox(height: 12),
            const Text('Le transfert reste local : il ne consomme pas de données mobiles.',
                style: TextStyle(fontSize: 12, color: C.muted)),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer')),
      ],
    );
  }
}

class _Method extends StatelessWidget {
  const _Method({required this.title, required this.steps, required this.button});

  final String title;
  final List<String> steps;
  final Widget button;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: C.surface2,
        border: Border.all(color: C.border),
        borderRadius: BorderRadius.circular(kRadius),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        for (final (i, s) in steps.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 20,
                child: Text('${i + 1}.', style: const TextStyle(fontSize: 13, color: C.primary, fontWeight: FontWeight.w600)),
              ),
              Expanded(child: Text(s, style: const TextStyle(fontSize: 13, color: C.ink2))),
            ]),
          ),
        const SizedBox(height: 8),
        button,
      ]),
    );
  }
}
