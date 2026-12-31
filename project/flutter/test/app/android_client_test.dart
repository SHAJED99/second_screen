import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/features/devices/device_dashboard.dart';
import 'package:tabbridge/main.dart' show createApp;

void main() {
  testWidgets('Android starts without desktop plugins or device polling', (
    tester,
  ) async {
    // There are no window or tray channel mocks. A desktop call would fail.
    final app = await createApp(TargetPlatform.android);
    await tester.pumpWidget(app);
    await tester.pump(const Duration(seconds: 3));

    expect(find.text('TabBridge'), findsOneWidget);
    expect(find.textContaining('Windows desktop'), findsOneWidget);
    expect(find.byType(DeviceDashboard), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
