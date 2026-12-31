import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../devices/dashboard_source.dart' show DashboardSnapshot;
import '../devices/device_dashboard.dart';
import 'tray_menu.dart';

/// Wires the Windows tray icon to the window (F-20, M-11).
///
/// Closing the window hides it instead of quitting, so TabBridge keeps
/// bridging with nothing on screen — that is M-11. Exit is therefore an
/// explicit tray action, never a side effect of the close button.
///
/// The menu's content lives in tray_menu.dart and is tested there; this class
/// is the thin part that talks to the platform, which a unit test cannot.
class TrayController with TrayListener, WindowListener {
  TrayController({
    this.onExitRequested,
    this.loader = loadDashboardInBackground,
  });

  final DashboardLoader loader;

  /// Called instead of quitting outright, so the app can shut down cleanly.
  final Future<void> Function()? onExitRequested;

  bool _installed = false;
  String? _lastStatus;

  /// Use the same snapshot for the tray and dashboard, without extra adb calls.
  Future<DashboardSnapshot> loadDashboard(DashboardSnapshot previous) async {
    final snapshot = await loader(previous);
    if (_installed && snapshot.error == null) {
      try {
        // Capability probes do not start sessions. Neither mode runs yet.
        await updateStatus(
          deviceCount: snapshot.connectedCount,
          activeModes: 0,
        );
      } on PlatformException catch (error) {
        // Retry on the next poll without discarding the dashboard's data.
        debugPrint('Could not update the tray. $error');
      }
    }
    return snapshot;
  }

  /// Installs the icon, the menu and the close-to-tray behaviour.
  ///
  /// The icon is the application's own `app_icon.ico` rather than a second
  /// asset: one icon means the tray and the taskbar cannot drift apart.
  Future<void> install({int deviceCount = 0, int activeModes = 0}) async {
    if (_installed) return;
    _installed = true;

    trayManager.addListener(this);
    windowManager.addListener(this);

    // Hand the close button to us rather than to the OS.
    await windowManager.setPreventClose(true);

    await trayManager.setIcon('windows/runner/resources/app_icon.ico');
    await updateStatus(deviceCount: deviceCount, activeModes: activeModes);
  }

  /// Refreshes the tooltip and the status line in the menu.
  Future<void> updateStatus({
    required int deviceCount,
    required int activeModes,
  }) async {
    final status = trayStatusLine(
      deviceCount: deviceCount,
      activeModes: activeModes,
    );
    if (status == _lastStatus) return;

    await trayManager.setToolTip(status);
    await trayManager.setContextMenu(
      Menu(
        items: <MenuItem>[
          MenuItem(key: 'status', label: status, disabled: true),
          MenuItem.separator(),
          for (final action in TrayAction.values)
            MenuItem(key: action.key, label: action.label),
        ],
      ),
    );
    _lastStatus = status;
  }

  Future<void> dispose() async {
    if (!_installed) return;
    _installed = false;
    _lastStatus = null;
    trayManager.removeListener(this);
    windowManager.removeListener(this);
    await trayManager.destroy();
  }

  @override
  void onTrayIconMouseDown() {
    // Left click is the shortcut for the commonest action.
    unawaited(_showWindow());
  }

  @override
  void onTrayIconRightMouseDown() {
    unawaited(trayManager.popUpContextMenu());
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    final action = TrayAction.fromKey(menuItem.key ?? '');
    if (action == null) return;

    switch (action) {
      case TrayAction.openDashboard:
        unawaited(_showWindow());
      case TrayAction.exit:
        unawaited(_exit());
    }
  }

  /// M-11: closing hides. Without this the app would stop bridging the moment
  /// the user tidied their desktop.
  @override
  void onWindowClose() {
    unawaited(windowManager.hide());
  }

  Future<void> _showWindow() async {
    await windowManager.show();
    await windowManager.focus();
  }

  /// Lets an update close the app the same way as the tray menu.
  Future<void> exit() => _exit();

  Future<void> _exit() async {
    await onExitRequested?.call();
    await dispose();
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
  }
}
