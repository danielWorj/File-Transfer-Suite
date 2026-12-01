import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Explique puis demande l'autorisation « Accès à tous les fichiers ».
class PermissionPanel extends StatelessWidget {
  const PermissionPanel({super.key, required this.onGrant, required this.onLimited});
  final VoidCallback onGrant;
  final VoidCallback onLimited;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(24, 12, 24, 16), children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: C.primarySoft, borderRadius: BorderRadius.circular(kRadius)),
            child: const Icon(Icons.shield_outlined, color: C.primary, size: 26),
          ),
          const SizedBox(height: 18),
          const Text('Autoriser SenIci à accéder à vos fichiers',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.3, height: 1.3)),
          const SizedBox(height: 10),
          const Text(
            'Pour parcourir et envoyer n\'importe quel fichier de votre téléphone, SenIci a besoin de l\'autorisation « Accès à tous les fichiers ».',
            style: TextStyle(fontSize: 13, color: C.muted, height: 1.5),
          ),
          const SizedBox(height: 20),
          for (final (icon, text) in const [
            (Icons.check, 'Parcourir tous vos dossiers, y compris la carte SD'),
            (Icons.check, 'Envoyer plusieurs fichiers en une fois'),
            (Icons.lock_outline, 'Vos fichiers restent sur votre réseau local, rien n\'est envoyé sur Internet'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon, size: 17, color: C.success),
                const SizedBox(width: 10),
                Expanded(child: Text(text, style: const TextStyle(fontSize: 13, color: C.ink2))),
              ]),
            ),
          const SizedBox(height: 8),
          const Divider(),
          const SizedBox(height: 12),
          const Text(
            'Vous pouvez retirer cette autorisation à tout moment dans Paramètres › Applications › SenIci.',
            style: TextStyle(fontSize: 12, color: C.muted),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(children: [
          FilledButton(
            onPressed: onGrant,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: const Text('Autoriser l\'accès'),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: onLimited,
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(44)),
            child: const Text('Utiliser seulement la galerie'),
          ),
        ]),
      ),
    ]);
  }
}
