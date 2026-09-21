import 'package:flutter/material.dart';

import '../domain/device/device_identity.dart';
import '../features/devices/device_list.dart';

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
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  AppSection _section = AppSection.devices;

  /// The devices pane renders whatever list it is given. Discovery is BE-01
  /// and lives native (D-08); INT-01 is the task that supplies this list, so
  /// until then it is empty and the pane shows its empty state.
  static const List<DeviceIdentity> _devices = <DeviceIdentity>[];

  Widget _body() => switch (_section) {
    AppSection.devices => const DeviceList(devices: _devices),
    AppSection.settings => const _SectionPlaceholder(
      section: AppSection.settings,
    ),
  };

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
          Expanded(child: _body()),
        ],
      ),
    );
  }
}

/// Stands in until the feature tasks land. Each section names the task that
/// will replace it, so an empty pane is obviously scaffolding and not a bug.
class _SectionPlaceholder extends StatelessWidget {
  const _SectionPlaceholder({required this.section});

  final AppSection section;

  static const Map<AppSection, String> _owner = <AppSection, String>{
    AppSection.devices: 'FE-02',
    AppSection.settings: 'FE-06',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(
            section.selectedIcon,
            size: 48,
            color: theme.colorScheme.outline,
          ),
          const SizedBox(height: 12),
          Text(section.label, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Coming with ${_owner[section]}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}
