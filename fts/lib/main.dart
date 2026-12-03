import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/storage.dart';
import 'core/theme.dart';
import 'screens/share_phone_screen.dart';
import 'screens/shell.dart';
import 'state/app_state.dart';
import 'widgets/transfer_popup.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DeviceStorage.init();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: C.surface,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: C.surface,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  final state = AppState();
  // Notification « Partage actif » touchée : retour sur l'écran de partage.
  state.host.onOpenRequest = () {
    final ctx = _navigator.currentContext;
    if (ctx != null) openPhoneShare(ctx);
  };
  runApp(FtsApp(state: state));
}

final _navigator = GlobalKey<NavigatorState>();

class FtsApp extends StatelessWidget {
  const FtsApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: MaterialApp(
        navigatorKey: _navigator,
        title: 'SenIci',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const Shell(),
        // Fenêtre de progression au-dessus de tous les écrans.
        builder: (context, child) => Stack(children: [child!, const _Transfers()]),
      ),
    );
  }
}

class _Transfers extends StatelessWidget {
  const _Transfers();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return TransferPopupView(
      batch: app.batch,
      onHide: app.hideBatch,
      onShow: app.showBatch,
      onCancel: app.cancelBatch,
      onClose: app.closeBatch,
      onRetry: app.retryFailed,
    );
  }
}
