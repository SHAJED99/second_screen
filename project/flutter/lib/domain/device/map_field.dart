/// Typed reads for the maps that cross the native boundary.
///
/// The native side is trusted but not infallible: a renamed key or a changed
/// type should fail at the boundary with a message naming the field, not
/// surface later as a null dereference somewhere in the UI.
library;

/// Thrown when a map from the native side does not match the expected shape.
class MapFieldError extends FormatException {
  MapFieldError(String type, String key, Object? actual)
    : super(
        '$type.$key: expected a value, got ${actual.runtimeType} ($actual)',
      );
}

/// Reads [key] from [map] as a [T], or throws [MapFieldError] naming [type].
T readField<T>(Map<String, Object?> map, String type, String key) {
  final value = map[key];
  if (value is T) return value;
  throw MapFieldError(type, key, value);
}
