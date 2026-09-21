import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'app/app.dart';
import 'features/tray/tray_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // FE-07 / M-11: the window must be ours to hide before the first frame,
  // otherwise closing it during startup would quit the app.
  await windowManager.ensureInitialized();
  await TrayController().install();

  runApp(const TabBridgeApp());
}
