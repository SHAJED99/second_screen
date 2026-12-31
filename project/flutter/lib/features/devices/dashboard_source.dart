import '../../domain/connection/connection_state.dart';
import '../../domain/connection/host_capabilities.dart';
import '../../domain/connection/mode_availability.dart';
import '../../domain/connection/transport_session.dart';
import '../../domain/device/device_identity.dart';
import '../../domain/device/resolution.dart';
import '../../platform/capability_bridge.dart';
import '../../platform/connection_bridge.dart';
import '../../platform/device_bridge.dart';
import '../../platform/display_bridge.dart';

/// The Windows host as it stands: no display driver yet (D-09), capture in
/// the user session (D-10 open). Neither changes at runtime.
const HostCapabilities kHost = HostCapabilities(
  displayDriver: DisplayDriverCapability.absent,
  inputCapture: InputCaptureMode.user,
);

/// One device as the dashboard shows it (INT-01).
class DeviceView {
  const DeviceView({
    required this.serial,
    required this.state,
    required this.recovery,
    required this.availability,
    this.identity,
    this.resolutions = const <Resolution>[],
  });

  final String serial;

  /// Null until the device has been readable: an unauthorised device answers
  /// no getprop, and a departed one cannot be asked.
  final DeviceIdentity? identity;

  final ConnectionState state;
  final Recovery recovery;

  /// Derived on each load from the axes (ADR N3); never stored natively.
  final ModeAvailability availability;

  final List<Resolution> resolutions;
}

/// Everything the dashboard renders, from one pass over the native layers.
class DashboardSnapshot {
  const DashboardSnapshot({this.devices = const <DeviceView>[], this.error});

  static const DashboardSnapshot empty = DashboardSnapshot();

  final List<DeviceView> devices;

  /// The manager retains disconnected devices for later reconnection.
  int get connectedCount =>
      devices.where((view) => _live(view.state.transport)).length;

  /// On a failed refresh [devices] is the last successful snapshot.
  final String? error;
}

bool _live(TransportSession t) =>
    t == TransportSession.usb ||
    t == TransportSession.wifi ||
    t == TransportSession.both;

/// One pass: refresh every connection, then fill in what the UI needs.
///
/// Composition only — every rule it relies on is native (D-08). Identity and
/// resolutions are carried over from [previous] once read, because the
/// device's getprop and panel do not change while it stays attached.
DashboardSnapshot loadDashboard(DashboardSnapshot previous) {
  try {
    return DashboardSnapshot(devices: _readDevices(previous));
  } on Exception catch (e) {
    // Identity lookup can also fail after connection discovery succeeded.
    return DashboardSnapshot(devices: previous.devices, error: '$e');
  }
}

List<DeviceView> _readDevices(DashboardSnapshot previous) {
  final connections = refreshConnections();
  final known = <String, DeviceView>{
    for (final view in previous.devices) view.serial: view,
  };
  Map<String, DeviceIdentity>? listed;

  final views = <DeviceView>[];
  for (final c in connections) {
    final live = _live(c.state.transport);
    var identity = known[c.serial]?.identity;
    var resolutions = known[c.serial]?.resolutions ?? const <Resolution>[];

    if (live && identity == null) {
      listed ??= <String, DeviceIdentity>{
        for (final d in listDevices()) d.serial: d,
      };
      identity = listed[c.serial];
    }
    if (live && resolutions.isEmpty) {
      try {
        resolutions = resolutionOptions(readDisplayMetrics(c.serial));
      } on Exception {
        // Not readable this pass; asked again on the next.
      }
    }

    views.add(
      DeviceView(
        serial: c.serial,
        identity: identity,
        state: c.state,
        recovery: c.recovery,
        availability: deriveModeAvailability(
          capabilities: c.state.capabilities,
          host: kHost,
          transport: c.state.transport,
        ),
        resolutions: resolutions,
      ),
    );
  }
  return views;
}
