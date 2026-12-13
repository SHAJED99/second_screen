import 'package:flutter/material.dart';

import '../features/devices/device_dashboard.dart';
import '../features/settings/settings_screen.dart';

/// The sections of the Windows controller.
///
/// One entry per contracted UI task, so the shell has somewhere to put each as
/// it lands: devices is FE-02/FE-03/FE-04, settings is FE-06.
enum AppSection {
  devices('Devices', Icons.devices_outlined, Icons.devices),
  settings('Settings', Icons.settings_outlined, Icons.settings);

  const AppSection(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// The application frame: navigation on the left, the selected section beside
/// it (FE-01).
///
/// Navigation is the shell's own state, not a route table — `harness`
/// conventions keep routing out of this project, and a desktop app with two
/// permanent sections has nothing to route.
class AppShell extends StatefulWidget {
  const AppShell({this.loader = loadDashboardInBackground, super.key});

  /// Where the devices pane gets its data. The live native layers by default;
  /// tests supply their own so they need no device and no adb.
  final DashboardLoader loader;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  AppSection _section = AppSection.devices;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: <Widget>[
          NavigationRail(
            selectedIndex: _section.index,
            onDestinationSelected: (index) =>
                setState(() => _section = AppSection.values[index]),
            labelType: NavigationRailLabelType.all,
            destinations: <NavigationRailDestination>[
              for (final section in AppSection.values)
                NavigationRailDestination(
                  icon: Icon(section.icon),
                  selectedIcon: Icon(section.selectedIcon),
                  label: Text(section.label),
                ),
            ],
          ),
          const VerticalDivider(width: 1),
          // Keep one device poll running for the tray while Settings is open.
          Expanded(
            child: IndexedStack(
              index: _section.index,
              children: <Widget>[
                DeviceDashboard(loader: widget.loader),
                const SettingsScreen(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
