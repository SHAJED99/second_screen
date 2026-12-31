import 'package:flutter/material.dart';

import '../../domain/device/resolution.dart';

/// Picks one of the aspect-locked options (R-15, R-16).
///
/// Deliberately a dropdown over a supplied list and nothing else. There is no
/// width field, no height field and no custom entry anywhere in this file:
/// R-15 offers only ratio-preserving options, which BE-12 generates natively
/// from the device's own geometry.
///
/// Selecting does **not** apply anything. Applying a resolution goes through
/// the display driver, which is gated on D-09, so the callback reports the
/// choice and the caller does nothing with it yet.
class ResolutionDropdown extends StatelessWidget {
  const ResolutionDropdown({
    required this.options,
    this.selected,
    this.onSelected,
    super.key,
  });

  /// As produced by BE-12, largest first, native resolution included.
  final List<Resolution> options;

  final Resolution? selected;
  final ValueChanged<Resolution>? onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (options.isEmpty) {
      return Text(
        'Resolutions appear once a device is connected.',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('Resolution', style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        DropdownButtonFormField<Resolution>(
          initialValue: selected ?? options.first,
          isExpanded: true,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
          ),
          items: <DropdownMenuItem<Resolution>>[
            for (final option in options)
              DropdownMenuItem<Resolution>(
                value: option,
                child: Text(_label(option, options.first)),
              ),
          ],
          onChanged: onSelected == null
              ? null
              : (value) {
                  if (value != null) onSelected!(value);
                },
        ),
        const SizedBox(height: 6),
        Text(
          // R-16: arrangement, orientation and which display is main all stay
          // in Windows Display Settings. Saying so pre-empts the search for
          // controls TabBridge deliberately does not have.
          'Position and arrangement are set in Windows Display Settings.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
      ],
    );
  }

  /// The device's own resolution is worth marking — it is the one that needs
  /// no scaling at all.
  static String _label(Resolution option, Resolution native) =>
      option == native ? '$option  (native)' : '$option';
}
