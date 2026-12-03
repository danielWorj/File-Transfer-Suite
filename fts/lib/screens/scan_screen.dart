import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/theme.dart';
import '../state/app_state.dart';
import '../widgets/ui.dart';

/// Scan du QR code affiché par l'application de bureau.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

enum _Cam { checking, granted, denied, blocked }

class _ScanScreenState extends State<ScanScreen> with WidgetsBindingObserver {
  // Démarrage piloté par l'écran (et non automatique) : la caméra n'est
  // ouverte qu'une fois l'autorisation confirmée, et relancée au retour
  // dans l'application (paramètres Android, écran verrouillé…).
  final _scanner = MobileScannerController(
    autoStart: false,
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.qrCode],
  );
  _Cam _cam = _Cam.checking;
  bool _busy = false;
  bool _torch = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ensurePermission();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _watchdog?.cancel();
    _scanner.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        // Retour des paramètres : l'autorisation a pu changer. On ne fait
        // que relire l'état (pas de nouvelle demande), sinon la fermeture
        // de la boîte d'autorisation relancerait une demande en boucle.
        if (!_requesting) _ensurePermission(ask: false);
      case AppLifecycleState.paused:
        // Pas sur « inactive » : la boîte d'autorisation Android rend
        // l'app inactive et couperait la caméra en plein démarrage.
        _scanner.stop();
      default:
        break;
    }
  }

  bool _requesting = false;

  Future<void> _ensurePermission({bool ask = true}) async {
    if (_requesting) return;
    _requesting = true;
    try {
      var status = await Permission.camera.status;
      if (ask && !status.isGranted && !status.isPermanentlyDenied) {
        status = await Permission.camera.request();
      }
      if (!mounted) return;
      setState(() => _cam = status.isGranted
          ? _Cam.granted
          : status.isPermanentlyDenied
              ? _Cam.blocked
              : _Cam.denied);
      if (status.isGranted) await _startCamera();
    } finally {
      _requesting = false;
    }
  }

  /// Erreur levée par start() mais non exposée par le contrôleur
  /// (ex. controllerNotAttached), ou démarrage qui ne répond pas.
  String? _startError;
  Timer? _watchdog;

  Future<void> _startCamera() async {
    // Le widget MobileScanner doit être monté avant start() : sinon le
    // contrôleur lève controllerNotAttached sans passer par errorBuilder.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final s = _scanner.value;
    // Évite un double start() (erreur controllerInitializing/AlreadyInitialized).
    if (s.isRunning || s.isStarting) return;
    _watchdog?.cancel();
    _watchdog = Timer(const Duration(seconds: 8), () {
      final v = _scanner.value;
      if (mounted && !v.isRunning && v.error == null) {
        setState(() => _startError = 'timeout — isStarting=${v.isStarting} isInitialized=${v.isInitialized}');
      }
    });
    try {
      await _scanner.start();
    } on MobileScannerException catch (e) {
      if (_scanner.value.error == null) {
        _startError = '${e.errorCode.name}${e.errorDetails?.message != null ? ' — ${e.errorDetails!.message}' : ''}';
      }
    } catch (e) {
      _startError = e.toString();
    }
    if (_scanner.value.isRunning) _watchdog?.cancel();
    if (mounted) setState(() {});
  }

  Future<void> _retry() async {
    setState(() => _startError = null);
    await _scanner.stop();
    await _startCamera();
  }

  /// Message lisible selon l'erreur réelle remontée par la caméra.
  String _cameraMessage(MobileScannerException e) => switch (e.errorCode) {
        MobileScannerErrorCode.permissionDenied => "L'accès à la caméra est refusé.",
        MobileScannerErrorCode.unsupported => 'Aucune caméra compatible sur cet appareil.',
        MobileScannerErrorCode.controllerAlreadyInitialized ||
        MobileScannerErrorCode.controllerInitializing =>
          'La caméra démarre…',
        _ => 'La caméra n\'a pas pu démarrer.',
      };

  Future<void> _connect(String raw) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    HapticFeedback.selectionClick();
    final err = await AppScope.read(context).pair(raw);
    if (!mounted) return;
    if (err == null) {
      Navigator.of(context).pop();
      showToast(context, 'Connecté à ${AppScope.read(context).hostName}', success: true);
    } else {
      setState(() {
        _busy = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: C.dark, systemNavigationBarColor: C.dark),
      child: Scaffold(
        backgroundColor: C.dark,
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Row(children: [
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close, color: Colors.white)),
                const Expanded(
                  child: Text('Scanner le QR code',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15)),
                ),
                IconButton(
                  onPressed: () async {
                    await _scanner.toggleTorch();
                    setState(() => _torch = !_torch);
                  },
                  icon: Icon(_torch ? Icons.flash_on : Icons.flash_off, color: Colors.white),
                ),
              ]),
            ),
            Expanded(
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(
                    width: 260,
                    height: 260,
                    child: Stack(children: [
                      Positioned.fill(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: switch (_cam) {
                            _Cam.checking => const ColoredBox(
                                color: Colors.black,
                                child: Center(child: CircularProgressIndicator(color: Colors.white)),
                              ),
                            _Cam.denied => _CameraProblem(
                                message: "SenIci a besoin de la caméra pour scanner le QR code.",
                                action: 'Autoriser la caméra',
                                onAction: _ensurePermission,
                              ),
                            _Cam.blocked => const _CameraProblem(
                                message: "L'accès à la caméra est bloqué. Activez-le dans les paramètres de SenIci.",
                                action: 'Ouvrir les paramètres',
                                onAction: openAppSettings,
                              ),
                            _Cam.granted when _startError != null => _CameraProblem(
                                message: "La caméra n'a pas pu démarrer.",
                                detail: _startError,
                                action: 'Réessayer',
                                onAction: _retry,
                              ),
                            _Cam.granted => MobileScanner(
                                controller: _scanner,
                                onDetect: (capture) {
                                  final raw = capture.barcodes.firstOrNull?.rawValue;
                                  if (raw != null && raw.isNotEmpty) _connect(raw);
                                },
                                errorBuilder: (ctx, error) => _CameraProblem(
                                  message: _cameraMessage(error),
                                  // Code technique affiché pour le diagnostic.
                                  detail: '${error.errorCode.name}'
                                      '${error.errorDetails?.message != null ? ' — ${error.errorDetails!.message}' : ''}',
                                  action: 'Réessayer',
                                  onAction: _retry,
                                ),
                              ),
                          },
                        ),
                      ),
                      const Positioned.fill(child: CustomPaint(painter: _FramePainter())),
                      if (_busy)
                        Positioned.fill(
                          child: Container(
                            color: Colors.black54,
                            alignment: Alignment.center,
                            child: const Column(mainAxisSize: MainAxisSize.min, children: [
                              CircularProgressIndicator(color: Colors.white),
                              SizedBox(height: 12),
                              Text('Connexion…', style: TextStyle(color: Colors.white)),
                            ]),
                          ),
                        ),
                    ]),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: 260,
                    child: Text(
                      _error ?? "Placez le QR code affiché sur le PC ou sur l'autre téléphone dans le cadre.",
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _error != null ? const Color(0xFFFF8A80) : Colors.white70, fontSize: 13),
                    ),
                  ),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: OutlinedButton(
                onPressed: _busy
                    ? null
                    : () async {
                        final v = await askAddress(context);
                        if (v != null) _connect(v);
                      },
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white38),
                  minimumSize: const Size.fromHeight(48),
                ),
                child: const Text("Saisir l'adresse manuellement"),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Message d'erreur caméra avec une action (réessayer, autoriser…).
class _CameraProblem extends StatelessWidget {
  const _CameraProblem({required this.message, required this.action, required this.onAction, this.detail});
  final String message;
  final String? detail;
  final String action;
  final Future<void> Function() onAction;

  @override
  Widget build(BuildContext context) => Container(
        color: Colors.black,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.no_photography_outlined, color: Colors.white54, size: 30),
          const SizedBox(height: 10),
          Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13)),
          if (detail != null) ...[
            const SizedBox(height: 6),
            Text(detail!, textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white38, fontSize: 10.5, fontFamily: 'monospace')),
          ],
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: onAction,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white38),
              minimumSize: const Size(0, 38),
            ),
            child: Text(action),
          ),
        ]),
      );
}

class _FramePainter extends CustomPainter {
  const _FramePainter();
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = Colors.white
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    const l = 34.0;
    final path = Path()
      ..moveTo(0, l)
      ..lineTo(0, 0)
      ..lineTo(l, 0)
      ..moveTo(s.width - l, 0)
      ..lineTo(s.width, 0)
      ..lineTo(s.width, l)
      ..moveTo(s.width, s.height - l)
      ..lineTo(s.width, s.height)
      ..lineTo(s.width - l, s.height)
      ..moveTo(l, s.height)
      ..lineTo(0, s.height)
      ..lineTo(0, s.height - l);
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Feuille de saisie de l'adresse affichée sur le PC (ex. 192.168.1.20:8443).
Future<String?> askAddress(BuildContext context) {
  final ctrl = TextEditingController();
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Adresse de l\'appareil', style: T.title),
        const SizedBox(height: 6),
        const Text("Recopiez l'adresse affichée sous le QR code dans SenIci, sur l'ordinateur ou sur l'autre téléphone.",
            style: TextStyle(fontSize: 13, color: C.muted)),
        const SizedBox(height: 16),
        TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(hintText: '192.168.1.20:8443'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: const Text('Se connecter'),
        ),
      ]),
    ),
  );
}

/// Saisie manuelle depuis l'accueil (sans passer par la caméra).
Future<void> showManualEntry(BuildContext context) async {
  final v = await askAddress(context);
  if (v == null || v.isEmpty || !context.mounted) return;
  final app = AppScope.read(context);
  final err = await app.pair(v);
  if (!context.mounted) return;
  showToast(context, err ?? 'Connecté à ${app.hostName}', error: err != null, success: err == null);
}
