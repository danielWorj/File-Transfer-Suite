import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'screens/shell.dart';
import 'state/desktop_state.dart';
import 'ui/transfer_popup.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final state = DesktopState()..start();
  runApp(FtsDesktop(state: state));
}

class FtsDesktop extends StatelessWidget {
  const FtsDesktop({super.key, required this.state});
  final DesktopState state;

  @override
  Widget build(BuildContext context) => StateScope(
        state: state,
        child: MaterialApp(
          title: 'SenIci',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          home: const Shell(),
          // Fenêtre de progression au-dessus de tous les écrans.
          builder: (context, child) => Stack(children: [child!, const _Transfers()]),
        ),
      );
}

class _Transfers extends StatelessWidget {
  const _Transfers();

  @override
  Widget build(BuildContext context) {
    final s = StateScope.of(context);
    return TransferPopupView(
      batch: s.batch,
      onHide: s.hideBatch,
      onShow: s.showBatch,
      onCancel: s.cancelBatch,
      onClose: s.closeBatch,
      onRetry: s.retryFailed,
      onOpenFolder: s.isWebPreview
          ? null
          : () {
              s.closeBatch();
              s.openFolder();
            },
    );
  }
}
