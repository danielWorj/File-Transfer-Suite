import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'screens/shell.dart';
import 'state/desktop_state.dart';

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
          title: 'FTS — File Transfer Suite',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          home: const Shell(),
        ),
      );
}
