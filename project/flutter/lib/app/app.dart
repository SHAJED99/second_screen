import 'package:flutter/material.dart';

import 'app_shell.dart';
import 'theme.dart';

/// The root widget (FE-01).
///
/// Follows the host's light/dark setting rather than offering a toggle: a
/// preference control is FE-06's, and inventing one here would pre-empt it.
class TabBridgeApp extends StatelessWidget {
  const TabBridgeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TabBridge',
      debugShowCheckedModeBanner: false,
      theme: TabBridgeTheme.light(),
      darkTheme: TabBridgeTheme.dark(),
      home: const AppShell(),
    );
  }
}
