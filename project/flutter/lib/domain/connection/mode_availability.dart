import 'unavailability_reason.dart';

/// BE-08's answer: whether each mode can run, and why not (R-05, R-06).
///
/// ADR N3 makes availability **derived, never stored**. Nothing constructs one
/// of these from persistence and nothing caches it: it is recomputed from the
/// axes on every call, which is what lets the UI always state a reason.
///
/// [reasons] is a set because more than one can hold at once — a device can be
/// missing the renderer *and* have UHID denied — and choosing between them is
/// presentation, not derivation.
class ModeAvailability {
  const ModeAvailability({
    required this.mode1,
    required this.mode2,
    required this.reasons,
  });

  /// Mode 1, the second display, can run.
  final bool mode1;

  /// Mode 2, seamless input, can run.
  final bool mode2;

  /// Every reason that currently applies. Empty only when both modes are
  /// available.
  final Set<UnavailabilityReason> reasons;

  /// The reasons that explain Mode 1 specifically.
  Set<UnavailabilityReason> get mode1Reasons =>
      reasons.intersection(const <UnavailabilityReason>{
        UnavailabilityReason.noDisplayDriver,
        UnavailabilityReason.noRenderer,
        UnavailabilityReason.notConnected,
      });

  /// The reasons that explain Mode 2 specifically.
  Set<UnavailabilityReason> get mode2Reasons =>
      reasons.intersection(const <UnavailabilityReason>{
        UnavailabilityReason.uhidDeniedByPolicy,
        UnavailabilityReason.noHostUsbDriver,
        UnavailabilityReason.aoaUnsupported,
        UnavailabilityReason.usbRequired,
        UnavailabilityReason.capabilitiesUnknown,
        UnavailabilityReason.notConnected,
      });

  @override
  bool operator ==(Object other) =>
      other is ModeAvailability &&
      other.mode1 == mode1 &&
      other.mode2 == mode2 &&
      other.reasons.length == reasons.length &&
      other.reasons.containsAll(reasons);

  @override
  int get hashCode =>
      Object.hash(mode1, mode2, Object.hashAllUnordered(reasons));

  @override
  String toString() =>
      'ModeAvailability(mode1: $mode1, mode2: $mode2, '
      'reasons: ${reasons.map((r) => r.name).join(", ")})';
}
