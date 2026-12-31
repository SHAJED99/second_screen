import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/authorisation.dart';
import 'package:tabbridge/domain/connection/connection_state.dart';
import 'package:tabbridge/domain/connection/mode_availability.dart';
import 'package:tabbridge/domain/connection/transport_session.dart';
import 'package:tabbridge/features/devices/dashboard_source.dart';
import 'package:tabbridge/features/tray/tray_controller.dart';

DashboardSnapshot _devices(Iterable<TransportSession> sessions) =>
    DashboardSnapshot(
      devices: [
        for (final session in sessions)
          DeviceView(
            serial: session.name,
            state: ConnectionState.initial.copyWith(
              authorisation: Authorisation.authBoth,
              transport: session,
            ),
            recovery: Recovery.auto,
            availability: const ModeAvailability(
              mode1: true,
              mode2: true,
              reasons: {},
            ),
          ),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the Windows tray icon ships in the asset bundle', () async {
    final data = await rootBundle.load('windows/runner/resources/app_icon.ico');
    expect(data.lengthInBytes, greaterThan(0));
  });

  test('the tooltip and menu count live devices, never capabilities', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final tips = <String>[];
    final labels = <String>[];
    messenger.setMockMethodCallHandler(
      const MethodChannel('window_manager'),
      (call) async => null,
    );
    messenger.setMockMethodCallHandler(const MethodChannel('tray_manager'), (
      call,
    ) async {
      if (call.method == 'setToolTip') {
        tips.add(call.arguments['toolTip'] as String);
      } else if (call.method == 'setContextMenu') {
        labels.add(call.arguments['menu']['items'][0]['label'] as String);
      }
      return null;
    });

    var next = _devices(TransportSession.values);
    final tray = TrayController(loader: (_) async => next);
    addTearDown(tray.dispose);
    await tray.install();
    final first = await tray.loadDashboard(DashboardSnapshot.empty);
    expect(first, same(next));
    await tray.loadDashboard(first);
    next = const DashboardSnapshot(error: 'Refresh failed');
    await tray.loadDashboard(first);
    next = _devices([TransportSession.none]);
    await tray.loadDashboard(first);
    expect(tips, [
      'TabBridge — no devices',
      'TabBridge — 3 devices, idle',
      'TabBridge — no devices',
    ]);
    expect(labels, tips);
  });
}
