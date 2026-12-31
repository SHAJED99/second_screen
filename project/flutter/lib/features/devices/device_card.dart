import 'package:flutter/material.dart';

import '../../domain/device/device_identity.dart';

/// One device, as the dashboard shows it (F-19).
///
/// Every string comes from the device verbatim. D-02/D-05 rule out matching
/// these against an OEM list, so nothing here interprets them — no "supported"
/// badge, no version check. The card reports; the capability probe judges.
class DeviceCard extends StatelessWidget {
  const DeviceCard({
    required this.identity,
    this.selected = false,
    this.onTap,
    super.key,
  });

  final DeviceIdentity identity;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(
                selected ? Icons.smartphone : Icons.smartphone_outlined,
                color: selected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${identity.manufacturer} ${identity.model}',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Android ${identity.release}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _Details(identity: identity),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The rest of the identity, in one line per fact.
///
/// `sdk`, `buildId` and `abi` look like diagnostics, but each earns its place:
/// buildId is what invalidates a cached capability probe (ADR N2), and abi
/// picks the renderer APK (D-06). Showing them is how a support conversation
/// gets answered without asking the user to run adb.
class _Details extends StatelessWidget {
  const _Details({required this.identity});

  final DeviceIdentity identity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.outline,
    );

    return Wrap(
      spacing: 16,
      runSpacing: 4,
      children: <Widget>[
        Text('API ${identity.sdk}', style: style),
        Text(identity.abi, style: style),
        Text(identity.buildId, style: style),
        Text(identity.serial, style: style),
      ],
    );
  }
}
