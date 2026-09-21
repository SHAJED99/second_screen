import 'package:flutter/material.dart';

import '../../domain/device/device_identity.dart';
import 'device_card.dart';

/// The devices pane (F-19).
///
/// Takes the list rather than fetching it: discovery is BE-01's and lives
/// native (D-08), and INT-01 is the task that connects the two. Until then
/// this renders whatever it is given, which is also what makes it testable
/// without a device attached.
class DeviceList extends StatelessWidget {
  const DeviceList({
    required this.devices,
    this.selectedSerial,
    this.onSelect,
    super.key,
  });

  final List<DeviceIdentity> devices;
  final String? selectedSerial;
  final ValueChanged<DeviceIdentity>? onSelect;

  @override
  Widget build(BuildContext context) {
    if (devices.isEmpty) return const _NoDevices();

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: devices.length,
      itemBuilder: (context, index) {
        final device = devices[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: DeviceCard(
            identity: device,
            selected: device.serial == selectedSerial,
            onTap: onSelect == null ? null : () => onSelect!(device),
          ),
        );
      },
    );
  }
}

/// Nothing attached.
///
/// Says what to do, not just that the list is empty. It deliberately does not
/// mention installing adb — ADB-BIN bundles it, so a missing adb is never the
/// user's problem to solve.
class _NoDevices extends StatelessWidget {
  const _NoDevices();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              Icons.phonelink_off_outlined,
              size: 48,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text('No devices', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Connect a phone or tablet over USB, or pair it over Wi-Fi.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
