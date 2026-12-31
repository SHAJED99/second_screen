import 'dart:async';

import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/connection_state.dart';
import 'package:tabbridge/domain/connection/mode_availability.dart';
import 'package:tabbridge/features/devices/dashboard_source.dart';
import 'package:tabbridge/features/devices/device_dashboard.dart';

const _snapshot = DashboardSnapshot(
  devices: [
    DeviceView(
      serial: 'test-tablet',
      state: ConnectionState.initial,
      recovery: Recovery.auto,
      availability: ModeAvailability(mode1: false, mode2: false, reasons: {}),
    ),
  ],
);

Widget _dashboard(DashboardLoader loader) => MaterialApp(
  home: Scaffold(body: DeviceDashboard(loader: loader)),
);

void main() {
  testWidgets('keeps the last device on error and clears it on recovery', (
    tester,
  ) async {
    var polls = 0;
    await tester.pumpWidget(
      _dashboard((previous) async {
        polls++;
        if (polls == 1) return _snapshot;
        if (polls == 2) throw Exception('Identity lookup failed');
        return DashboardSnapshot.empty;
      }),
    );
    await tester.pump();
    expect(find.text('test-tablet'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('Identity lookup failed'), findsOneWidget);
    expect(find.text('test-tablet'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(polls, 3);
    expect(find.textContaining('Identity lookup failed'), findsNothing);
    expect(find.text('No devices'), findsOneWidget);
  });

  testWidgets('a slow poll never overlaps or restarts after disposal', (
    tester,
  ) async {
    final result = Completer<DashboardSnapshot>();
    var polls = 0;
    await tester.pumpWidget(
      _dashboard((previous) {
        polls++;
        return result.future;
      }),
    );
    await tester.pump(const Duration(seconds: 5));
    expect(polls, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    result.complete(_snapshot);
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(polls, 1);
    expect(tester.takeException(), isNull);
  });
}
