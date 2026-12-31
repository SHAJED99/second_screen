import 'mode2_path.dart';
import 'unavailability_reason.dart';

/// BE-07's answer: the chosen path, or none with the reason (R-03).
///
/// The two fields are mutually exclusive by construction — a chosen path has
/// no reason, and no path always has one — so the UI cannot render a
/// contradiction.
class Mode2Selection {
  /// A usable path was found.
  const Mode2Selection.path(this.path) : reason = null;

  /// No path is usable, and this is the most actionable reason why.
  const Mode2Selection.unavailable(this.reason) : path = Mode2Path.none;

  final Mode2Path path;
  final UnavailabilityReason? reason;

  /// True when Mode 2 can run on this device right now.
  bool get isAvailable => path != Mode2Path.none;

  @override
  bool operator ==(Object other) =>
      other is Mode2Selection && other.path == path && other.reason == reason;

  @override
  int get hashCode => Object.hash(path, reason);

  @override
  String toString() => isAvailable
      ? 'Mode2Selection(${path.name})'
      : 'Mode2Selection(unavailable: ${reason?.name})';
}
