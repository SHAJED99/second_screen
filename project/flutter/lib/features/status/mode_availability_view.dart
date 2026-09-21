import 'package:flutter/material.dart';

import '../../domain/connection/mode_availability.dart';
import '../../domain/connection/unavailability_reason.dart';

/// The message shown for each reason a mode is unavailable (R-06, F-33).
///
/// D-05 binds this: the UI must distinguish OEM-denied UHID from a missing
/// host driver from not being connected. One entry per value, and a test
/// asserts they are all different — a shared "Not available" string would
/// satisfy the type system and break the requirement.
///
/// Each says what is wrong and, where there is one, what to do. Two of them
/// have no user action at all, and saying so plainly is better than implying
/// the user failed to configure something.
String messageFor(UnavailabilityReason reason) => switch (reason) {
  UnavailabilityReason.uhidDeniedByPolicy =>
    'This device’s manufacturer blocks the virtual input device '
        'TabBridge uses. Connect over USB to use the accessory path instead.',
  UnavailabilityReason.noHostUsbDriver =>
    'Windows has no USB accessory driver for this device yet. TabBridge can '
        'install one.',
  UnavailabilityReason.notConnected => 'The device is not connected.',
  UnavailabilityReason.noRenderer =>
    'The TabBridge app is not installed on the device yet. It installs '
        'automatically when you start the second screen.',
  UnavailabilityReason.noDisplayDriver =>
    'The TabBridge display driver is not installed on this PC.',
  UnavailabilityReason.aoaUnsupported =>
    'This device supports neither of the input methods TabBridge can use. '
        'The second screen still works.',
  UnavailabilityReason.usbRequired =>
    'This device needs a USB cable for mouse and keyboard control. Wi-Fi is '
        'enough for the second screen.',
  UnavailabilityReason.capabilitiesUnknown =>
    'Still checking what this device supports…',
};

/// Short label for each mode, so the two panels read consistently.
enum _Mode {
  second('Second screen', Icons.desktop_windows_outlined),
  input('Mouse and keyboard', Icons.mouse_outlined);

  const _Mode(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Whether each mode is available and, if not, why (F-33).
///
/// Availability is never stored (R-05, ADR N3) — this renders whatever was
/// derived for the current axes and holds no state of its own.
class ModeAvailabilityView extends StatelessWidget {
  const ModeAvailabilityView({required this.availability, super.key});

  final ModeAvailability availability;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _ModeTile(
          mode: _Mode.second,
          available: availability.mode1,
          reasons: availability.mode1Reasons,
        ),
        const SizedBox(height: 12),
        _ModeTile(
          mode: _Mode.input,
          available: availability.mode2,
          reasons: availability.mode2Reasons,
        ),
      ],
    );
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.mode,
    required this.available,
    required this.reasons,
  });

  final _Mode mode;
  final bool available;
  final Set<UnavailabilityReason> reasons;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(
          mode.icon,
          size: 20,
          color: available
              ? theme.colorScheme.primary
              : theme.colorScheme.outline,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                mode.label,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: available ? null : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              if (available)
                Text(
                  'Available',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                )
              else
                // Every reason that applies, not just one: a device can be
                // missing the renderer and have UHID denied at the same time,
                // and hiding one would send the user round in circles.
                for (final reason in reasons)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      messageFor(reason),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}
