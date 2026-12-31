/// BE-12's Dart side: the aspect-locked resolution options (R-15).
///
/// The generation is native — ADR §4 puts aspect-locked resolutions in the
/// Display layer. This file only marshals the call, so no resolution logic
/// lives in Dart (D-08, R-17).
library;

import 'dart:ffi';

import '../domain/device/display_metrics.dart';
import '../domain/device/resolution.dart';
import 'native_library.dart';

/// Mirrors `TABBRIDGE_RESOLUTION_MAX_OPTIONS` in tabbridge_display.h.
const int kResolutionMaxOptions = 6;

/// Mirrors `TABBRIDGE_RESOLUTION_INVALID_METRICS`.
const int _invalidMetrics = -1;

typedef _CountNative = Int32 Function(Int32, Int32);
typedef _CountDart = int Function(int, int);

typedef _OptionNative = Int64 Function(Int32, Int32, Int32);
typedef _OptionDart = int Function(int, int, int);

_CountDart? _count;
_OptionDart? _option;

void _bind() {
  if (_count != null) return;
  final library = openNativeLibrary();
  _count = library.lookupFunction<_CountNative, _CountDart>(
    'tabbridge_resolution_option_count',
  );
  _option = library.lookupFunction<_OptionNative, _OptionDart>(
    'tabbridge_resolution_option',
  );
}

/// Thrown when the native generator rejects the call.
class ResolutionOptionsError implements Exception {
  ResolutionOptionsError(this.message);

  final String message;

  @override
  String toString() => 'ResolutionOptionsError: $message';
}

/// The options for [metrics], largest first; the device's own resolution is
/// always first.
///
/// Takes a [DisplayMetrics] and nothing else. There is no overload accepting a
/// free width and height anywhere in the app, which is what R-15 requires.
List<Resolution> resolutionOptions(DisplayMetrics metrics) {
  _bind();

  final count = _count!(metrics.width, metrics.height);
  if (count == _invalidMetrics) {
    throw ResolutionOptionsError(
      'native rejected ${metrics.width}x${metrics.height} as unusable',
    );
  }

  return <Resolution>[for (var i = 0; i < count; i++) _optionAt(metrics, i)];
}

Resolution _optionAt(DisplayMetrics metrics, int index) {
  final packed = _option!(metrics.width, metrics.height, index);
  if (packed == _invalidMetrics) {
    throw ResolutionOptionsError(
      'native reported an option count it then would not supply at $index',
    );
  }
  // Width in the high 32 bits, height in the low 32 — see tabbridge_display.h.
  return Resolution(
    width: (packed >> 32) & 0xFFFFFFFF,
    height: packed & 0xFFFFFFFF,
  );
}
