import 'map_field.dart';

/// One offered Mode 1 resolution (R-15).
///
/// Only ever produced by the native generator (BE-12) from the device's own
/// [DisplayMetrics]. There is deliberately no path anywhere that builds one
/// from user-entered numbers: R-15 offers aspect-locked options only, and
/// R-16 leaves everything else to Windows Display Settings.
class Resolution {
  const Resolution({required this.width, required this.height})
    : assert(width > 0, 'width must be positive'),
      assert(height > 0, 'height must be positive');

  factory Resolution.fromMap(Map<String, Object?> map) => Resolution(
    width: readField<int>(map, 'Resolution', 'width'),
    height: readField<int>(map, 'Resolution', 'height'),
  );

  final int width;
  final int height;

  /// Width divided by height. Used to check an option against the device's
  /// native ratio.
  double get aspectRatio => width / height;

  Map<String, Object?> toMap() => <String, Object?>{
    'width': width,
    'height': height,
  };

  @override
  bool operator ==(Object other) =>
      other is Resolution && other.width == width && other.height == height;

  @override
  int get hashCode => Object.hash(width, height);

  @override
  String toString() => '${width}x$height';
}
