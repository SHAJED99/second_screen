import 'package:flutter/material.dart';

/// The settings pane (FE-06).
///
/// A shell: it lays out the sections and states what is not here. The controls
/// themselves arrive with the tasks that own them, and each placeholder names
/// its gate so an empty section reads as scheduled rather than forgotten.
///
/// R-16 is the hard rule — no arrangement, extend/duplicate, main-display or
/// orientation control appears here or anywhere in TabBridge. Windows Display
/// Settings owns all of it, and duplicating it would mean two places to change
/// one thing.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(24),
      children: <Widget>[
        Text('Settings', style: theme.textTheme.titleLarge),
        const SizedBox(height: 24),
        const _Section(
          title: 'Second screen',
          body: 'Resolution is chosen per device on the Devices tab.',
          pending:
              'Startup behaviour and quality arrive with the display '
              'driver (D-09).',
        ),
        const SizedBox(height: 20),
        const _Section(
          title: 'Mouse and keyboard',
          body:
              'TabBridge picks the input path automatically for each '
              'device.',
          pending:
              'The release hotkey and edge behaviour arrive with input '
              'capture (D-10).',
        ),
        const SizedBox(height: 20),
        const _Section(
          title: 'Devices',
          body:
              'The TabBridge app is installed on a device the first time '
              'you use the second screen, and can be removed at any time.',
          pending: 'Install and removal controls arrive with BE-11.',
        ),
        const SizedBox(height: 28),
        const _DisplayArrangementNote(),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.body,
    required this.pending,
  });

  final String title;
  final String body;

  /// Names the gate rather than showing a dead control.
  final String pending;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(title, style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Text(
          body,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          pending,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
      ],
    );
  }
}

/// Points at Windows rather than reimplementing it (R-16, BRD §13).
class _DisplayArrangementNote extends StatelessWidget {
  const _DisplayArrangementNote();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              Icons.open_in_new,
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Where the second screen sits, and whether it extends or '
                'mirrors, is set in Windows Display Settings — TabBridge '
                'treats it as a normal monitor.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
