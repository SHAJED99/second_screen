import 'dart:async';
import 'dart:isolate';

// Flutter's StreamBuilder exports a ConnectionState of its own; this pane
// shows the ADR §5 one.
import 'package:flutter/material.dart' hide ConnectionState;

import '../second_screen/resolution_dropdown.dart';
import '../status/connection_status.dart';
import '../status/mode_availability_view.dart';
import 'dashboard_source.dart';
import 'device_card.dart';
import 'device_list.dart';

/// Produces the next snapshot from the previous one.
typedef DashboardLoader =
    Future<DashboardSnapshot> Function(DashboardSnapshot previous);

/// The live loader: [loadDashboard] on a background isolate, because every
/// native call behind it runs adb and would otherwise stall the UI.
Future<DashboardSnapshot> loadDashboardInBackground(
  DashboardSnapshot previous,
) => Isolate.run(() => loadDashboard(previous));

/// The devices pane, live (INT-01): list, connection state, mode availability
/// with its reasons, and the resolution options — for every device the native
/// connection manager knows, including ones that left but stay authorised.
class DeviceDashboard extends StatefulWidget {
  const DeviceDashboard({
    this.loader = loadDashboardInBackground,
    this.interval = const Duration(seconds: 2),
    super.key,
  });

  final DashboardLoader loader;
  final Duration interval;

  @override
  State<DeviceDashboard> createState() => _DeviceDashboardState();
}

class _DeviceDashboardState extends State<DeviceDashboard> {
  DashboardSnapshot _snapshot = DashboardSnapshot.empty;
  Timer? _next;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // Each load schedules the next only when it finishes, so a slow adb never
  // stacks up overlapping passes.
  Future<void> _load() async {
    DashboardSnapshot snapshot;
    try {
      snapshot = await widget.loader(_snapshot);
    } catch (error) {
      // The background isolate itself can fail before it returns a snapshot.
      snapshot = DashboardSnapshot(devices: _snapshot.devices, error: '$error');
    }
    if (!mounted) return;
    setState(() => _snapshot = snapshot);
    _next = Timer(widget.interval, _load);
  }

  @override
  void dispose() {
    _next?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final devices = _snapshot.devices;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_snapshot.error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(
              'Could not refresh devices. Retrying… ${_snapshot.error}',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        Expanded(
          child: devices.isEmpty
              ? const DeviceList(devices: [])
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: <Widget>[
                    for (final view in devices) _DevicePanel(view: view),
                  ],
                ),
        ),
      ],
    );
  }
}

class _DevicePanel extends StatelessWidget {
  const _DevicePanel({required this.view});

  final DeviceView view;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final identity = view.identity;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (identity != null)
            DeviceCard(identity: identity)
          else
            Text(view.serial, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          ConnectionStatus(state: view.state),
          const SizedBox(height: 12),
          ModeAvailabilityView(availability: view.availability),
          const SizedBox(height: 12),
          ResolutionDropdown(options: view.resolutions),
        ],
      ),
    );
  }
}
