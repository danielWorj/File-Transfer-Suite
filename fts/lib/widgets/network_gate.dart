import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/phone_host.dart';
import '../core/theme.dart';

/// Ce que l'utilisateur s'apprête à faire (adapte les explications).
enum NetPurpose {
  /// Se connecter au PC ou à un autre téléphone (scan du QR code).
  connect,

  /// Partager avec des téléphones (ce téléphone affiche le QR code).
  share,
}

const _system = MethodChannel('senici/system');

/// Vérifie que le téléphone est sur un réseau local (WiFi ou point d'accès).
///
/// Sinon, affiche une fenêtre qui explique la méthode et propose d'ouvrir les
/// réglages du point d'accès (ou du WiFi). Au retour des réglages, le réseau
/// est revérifié. Renvoie true quand on peut continuer, false si annulé.
Future<bool> ensureLocalNetwork(BuildContext context, NetPurpose purpose) async {
  if (!Platform.isAndroid) return true;
  while (true) {
    if (await PhoneHost.localIp() != null) return true;
    if (!context.mounted) return false;
    final choice = await showDialog<_Choice>(
      context: context,
      builder: (_) => _NoNetworkDialog(purpose: purpose),
    );
    if (choice == null || choice == _Choice.cancel) return false;
    final opened = await _open(choice);
    if (!opened) {
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
          content: Text("Ouvrez les Paramètres du téléphone, puis « Point d'accès » ou « Partage de connexion »."),
        ));
      }
      return false;
    }
    // L'utilisateur est dans les réglages : on attend son retour, puis on
    // laisse un instant au réseau pour obtenir son adresse.
    await _waitForResume();
    await Future<void>.delayed(const Duration(milliseconds: 800));
  }
}

enum _Choice { hotspot, wifi, cancel }

Future<bool> _open(_Choice c) async {
  try {
    final ok = await _system.invokeMethod<bool>(c == _Choice.hotspot ? 'openHotspotSettings' : 'openWifiSettings');
    return ok ?? false;
  } catch (_) {
    return false;
  }
}

Future<void> _waitForResume() {
  final done = Completer<void>();
  late final AppLifecycleListener listener;
  var left = false;
  listener = AppLifecycleListener(onStateChange: (s) {
    if (s == AppLifecycleState.paused || s == AppLifecycleState.hidden) left = true;
    if (s == AppLifecycleState.resumed && left && !done.isCompleted) {
      listener.dispose();
      done.complete();
    }
  });
  // Sécurité : si les réglages ne mettent pas l'app en pause, on ne bloque pas.
  Timer(const Duration(minutes: 5), () {
    if (!done.isCompleted) {
      listener.dispose();
      done.complete();
    }
  });
  return done.future;
}

class _NoNetworkDialog extends StatelessWidget {
  const _NoNetworkDialog({required this.purpose});

  final NetPurpose purpose;

  @override
  Widget build(BuildContext context) {
    final share = purpose == NetPurpose.share;
    final steps = share
        ? const [
            "Activez le point d'accès de ce téléphone.",
            'Connectez les autres téléphones à ce point d’accès (dans leurs réglages WiFi).',
            'Revenez dans SenIci : le QR code s’affiche, ils n’ont plus qu’à le scanner.',
          ]
        : const [
            "Activez le point d'accès de ce téléphone.",
            "Connectez l'autre appareil (PC ou téléphone) à ce point d'accès.",
            'Revenez dans SenIci et scannez le QR code.',
          ];
    return AlertDialog(
      icon: const Icon(Icons.wifi_tethering, color: C.primary, size: 32),
      title: const Text('Pas de réseau WiFi'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            share
                ? 'Pour partager, les téléphones doivent être sur le même WiFi. Ce téléphone n’est connecté à aucun WiFi.'
                : "Ce téléphone et l'autre appareil doivent être connectés au même WiFi. Ce téléphone n’est connecté à aucun WiFi.",
            style: const TextStyle(fontSize: 14, color: C.ink2),
          ),
          const SizedBox(height: 14),
          const Text('Sans WiFi, utilisez le point d’accès :', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          for (final (i, s) in steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 20, child: Text('${i + 1}.', style: const TextStyle(fontSize: 13, color: C.primary, fontWeight: FontWeight.w600))),
                Expanded(child: Text(s, style: const TextStyle(fontSize: 13, color: C.ink2))),
              ]),
            ),
          const SizedBox(height: 4),
          const Text('Le transfert ne consomme pas de données mobiles.', style: TextStyle(fontSize: 12, color: C.muted)),
        ]),
      ),
      actionsOverflowDirection: VerticalDirection.up,
      actionsOverflowButtonSpacing: 4,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, _Choice.cancel), child: const Text('Annuler')),
        TextButton(onPressed: () => Navigator.pop(context, _Choice.wifi), child: const Text('Choisir un WiFi')),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context, _Choice.hotspot),
          icon: const Icon(Icons.wifi_tethering, size: 18),
          label: const Text("Activer le point d'accès"),
        ),
      ],
    );
  }
}
