import 'map_field.dart';

/// The device's native display geometry (R-15).
///
/// Source of the aspect ratio that every offered Mode 1 resolution must
/// preserve. BE-12 generates those options from this; nothing here computes
/// them, and no free width/height path exists anywhere (R-15, R-16).
class DisplayMetrics {
  const DisplayMetrics({
    required this.width,
    required this.height,
    required this.density,
  }) : assert(width > 0, 'width must be positive'),
       assert(height > 0, 'height must be positive'),
       assert(density > 0, 'density must be positive');

  /// Rebuilds metrics from a native-side map. Throws [MapFieldError] if a
  /// field is missing or the wrong type.
  factory DisplayMetrics.fromMap(Map<String, Object?> map) => DisplayMetrics(
    width: readField<int>(map, 'DisplayMetrics', 'width'),
    height: readField<int>(map, 'DisplayMetrics', 'height'),
    density: readField<int>(map, 'DisplayMetrics', 'density'),
  );

  /// Native width in pixels, as reported by `wm size`.
  final int width;

  /// Native height in pixels, as reported by `wm size`.
  final int height;

  /// Physical density in dpi, as reported by `wm density` — an integer there,
  /// so an integer here.
  final int density;

  Map<String, Object?> toMap() => <String, Object?>{
    'width': width,
    'height': height,
    'density': density,
  };

  @override
  bool operator ==(Object other) =>
      other is DisplayMetrics &&
      other.width == width &&
      other.height == height &&
      other.density == density;

  @override
  int get hashCode => Object.hash(width, height, density);

  @override
  String toString() => 'DisplayMetrics(${width}x$height @ ${density}dpi)';
}
