import 'package:flutter/material.dart';

/// The one place colours and text styles are defined (FE-01).
///
/// Widgets read `Theme.of(context)` and never name a colour or build a raw
/// `TextStyle`; `test/app/theme_test.dart` enforces that across `lib/`, so a
/// later screen cannot quietly hardcode one.
abstract final class TabBridgeTheme {
  /// Everything derives from this, so the palette stays coherent and dark mode
  /// is generated rather than hand-maintained.
  static const Color seed = Color(0xFF2E6F9E);

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
    );

    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      // A desktop controller, so the denser desktop metrics are right.
      visualDensity: VisualDensity.compact,
    );
  }
}
