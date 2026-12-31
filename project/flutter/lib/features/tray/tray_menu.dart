/// What the tray menu offers (F-20, M-11).
///
/// Kept as a plain model so the menu's content and its status line are
/// testable without a real tray: `tray_manager` talks to Shell_NotifyIcon,
/// which a widget test cannot exercise.
///
/// M-11 is the measure this serves — TabBridge stays usable with its window
/// closed — so "Open dashboard" restores rather than relaunches, and quitting
/// is an explicit choice rather than a side effect of closing a window.
library;

/// The actions the tray menu exposes. Exactly the three the contract names.
enum TrayAction {
  /// Show the dashboard window again.
  openDashboard('open_dashboard', 'Open dashboard'),

  /// Quit for real. The only way out, now that closing hides.
  exit('exit', 'Exit TabBridge');

  const TrayAction(this.key, this.label);

  /// Identifier passed to the native menu item.
  final String key;

  final String label;

  /// Resolves a menu item key, or null when it is not one of ours.
  static TrayAction? fromKey(String key) {
    for (final action in TrayAction.values) {
      if (action.key == key) return action;
    }
    return null;
  }
}

/// The one-line summary shown at the top of the tray menu, and as the icon's
/// tooltip.
///
/// Deliberately derived from counts rather than stored: ADR N3 keeps
/// availability derived, and the tray must not become a second, staler copy
/// of what the dashboard shows.
String trayStatusLine({required int deviceCount, required int activeModes}) {
  if (deviceCount == 0) return 'TabBridge — no devices';
  if (activeModes == 0) {
    return deviceCount == 1
        ? 'TabBridge — 1 device, idle'
        : 'TabBridge — $deviceCount devices, idle';
  }
  final modes = activeModes == 1 ? '1 mode' : '$activeModes modes';
  return deviceCount == 1
      ? 'TabBridge — 1 device, $modes active'
      : 'TabBridge — $deviceCount devices, $modes active';
}
