import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'app/android_client.dart';
import 'app/app.dart';
import 'features/tray/tray_controller.dart';

/// Only the Windows controller owns a tray and polls the native device layer.
Future<Widget> createApp(TargetPlatform platform) async {
  if (platform != TargetPlatform.windows) return const AndroidClient();

  // FE-07 / M-11: the window must be ours to hide before the first frame,
  // otherwise closing it during startup would quit the app.
  await windowManager.ensureInitialized();
  final tray = TrayController();
  await tray.install();
  return TabBridgeApp(loader: tray.loadDashboard);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(await createApp(defaultTargetPlatform));
}
