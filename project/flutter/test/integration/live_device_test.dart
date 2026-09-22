// INT-01 done-when: with a real device, list, probe, cache, state and reasons
// all surface in the UI.
//
// Run against the device plugged in over USB, e4813f500601 (D3). Nothing on it
// is changed: every step is a read, and its authorisation is never touched.
// The pipeline is the one the app runs — native connection manager, D-12
// events, BE-06 cache, BE-08 derivation — minus the background isolate.

@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/app/theme.dart';
import 'package:tabbridge/domain/connection/authorisation.dart';
import 'package:tabbridge/domain/connection/connection_state.dart';
import 'package:tabbridge/domain/connection/device_capabilities.dart';
import 'package:tabbridge/domain/connection/reachability.dart';
import 'package:tabbridge/domain/connection/transport_session.dart';
import 'package:tabbridge/domain/connection/unavailability_reason.dart';
import 'package:tabbridge/features/devices/dashboard_source.dart';
import 'package:tabbridge/features/devices/device_dashboard.dart';
import 'package:tabbridge/features/status/mode_availability_view.dart';
import 'package:tabbridge/platform/capability_cache_bridge.dart';
import 'package:tabbridge/platform/device_bridge.dart';

const String _serial = 'e4813f500601';

/// The copy fetch-adb.ps1 places, relative to project/flutter.
final String _vendorAdb = [
  '..',
  'packaging',
  'adb',
  'vendor',
  'adb.exe',
].join(Platform.pathSeparator);

DeviceView _find(DashboardSnapshot snapshot) =>
    snapshot.devices.firstWhere((d) => d.serial == _serial);

void main() {
  late DashboardSnapshot snapshot;

  setUpAll(() {
    expect(
      File(_vendorAdb).existsSync(),
      isTrue,
      reason: r'run project\packaging\adb\fetch-adb.ps1 first (ADB-BIN)',
    );
    setAdbPath(_vendorAdb);
    expect(
      listDevices().map((d) => d.serial),
      contains(_serial),
      reason: 'INT-01 validates on $_serial over USB; plug it in and re-run',
    );
    snapshot = loadDashboard(DashboardSnapshot.empty);
  });

  tearDownAll(() => setAdbPath(null));

  group('R-01…R-07 on $_serial', () {
    test('enumerated, with its own serial and identity', () {
      final view = _find(snapshot);
      expect(view.identity, isNotNull);
      expect(view.identity!.serial, _serial);
      expect(view.identity!.manufacturer, isNotEmpty);
    });

    test('USB reachability and authorisation are detected', () {
      final state = _find(snapshot).state;
      expect(state.reachability, Reachability.usbPresent);
      expect(state.authorisation, Authorisation.authUsb);
    });

    test('the USB transport reaches USB, not CONNECTING (D-12)', () {
      expect(_find(snapshot).state.transport, TransportSession.usb);
      expect(_find(snapshot).recovery, Recovery.auto);
    });

    test('capabilities are probed: UHID opens, AOA has no host driver', () {
      final capabilities = _find(snapshot).state.capabilities;
      expect(capabilities.uhid, UhidCapability.available);
      expect(capabilities.aoa, AoaCapability.noHostDriver);
    });

    test('availability is derived from the axes, with its reasons', () {
      final availability = _find(snapshot).availability;

      expect(availability.mode2, isTrue, reason: 'UHID over the USB link');
      expect(
        availability.reasons,
        isNot(contains(UnavailabilityReason.notConnected)),
        reason: 'a live USB device is never "not connected"',
      );
      // Mode 1 is gated on D-09: no driver, no renderer — and it says so.
      expect(availability.mode1, isFalse);
      expect(availability.mode1Reasons, <UnavailabilityReason>{
        UnavailabilityReason.noDisplayDriver,
        UnavailabilityReason.noRenderer,
      });
    });

    test('resolutions come from the real panel', () {
      final resolutions = _find(snapshot).resolutions;
      expect(resolutions, isNotEmpty);
      expect((resolutions.first.width, resolutions.first.height), (1080, 2400));
    });

    test('the second pass is served from the cache, not re-probed', () {
      final before = capabilityProbeCount();
      final again = loadDashboard(snapshot);

      expect(capabilityProbeCount(), before);
      expect(_find(again).state, _find(snapshot).state);
    });
  });

  group('the UI', () {
    testWidgets('shows the live device, its state and its reasons', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: TabBridgeTheme.light(),
          home: Scaffold(
            body: DeviceDashboard(
              loader: (previous) async => loadDashboard(previous),
              interval: const Duration(hours: 1),
            ),
          ),
        ),
      );
      await tester.pump();

      final identity = _find(snapshot).identity!;
      expect(
        find.text('${identity.manufacturer} ${identity.model}'),
        findsOneWidget,
      );
      expect(find.text(_serial), findsOneWidget);
      // findsWidgets: any other attached device renders its own panel.
      expect(find.text('Connected'), findsWidgets);
      expect(find.text('Over USB.'), findsOneWidget);
      expect(
        find.text(messageFor(UnavailabilityReason.noDisplayDriver)),
        findsWidgets,
      );
      expect(
        find.text(messageFor(UnavailabilityReason.notConnected)),
        findsNothing,
      );
      expect(find.text('Resolution'), findsWidgets);
    });
  });
}
