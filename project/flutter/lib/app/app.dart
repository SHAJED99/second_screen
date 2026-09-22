import 'package:flutter/material.dart';

import '../features/devices/device_dashboard.dart';
import 'app_shell.dart';
import 'theme.dart';

/// The root widget (FE-01).
///
/// Follows the host's light/dark setting rather than offering a toggle: a
/// preference control is FE-06's, and inventing one here would pre-empt it.
class TabBridgeApp extends StatelessWidget {
  const TabBridgeApp({this.loader = loadDashboardInBackground, super.key});

  /// Passed to the devices pane; see [AppShell.loader].
  final DashboardLoader loader;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TabBridge',
      debugShowCheckedModeBanner: false,
      theme: TabBridgeTheme.light(),
      darkTheme: TabBridgeTheme.dark(),
      home: AppShell(loader: loader),
    );
  }
}
