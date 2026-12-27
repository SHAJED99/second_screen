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

/// Dark desktop session controls and monitor illustration.
abstract final class UsbTheme {
  static const mint = Color(0xff68e6cb),
      ink = Color(0xff0b1019),
      panel = Color(0xff141d2b),
      muted = Color(0xffa3b3c8),
      border = Color(0xff29364a);
  static const white = Colors.white, clear = Colors.transparent;
  static const text = TextStyle(fontFamily: 'Segoe UI');
  static const warning = Color(0xffffa89e);
  static const selected = Color(0xff203c43);
  static const halo = Color(0x3231cfae);
  static const fade = Color(0x00141d2b);
  static const stand = Color(0xff526982);
  static const base = Color(0xff71859b);
  static const bezel = Color(0xff688198);
  static const plum = Color(0xff393472);
  static const pink = Color(0xffec9afa);
  static const blue = Color(0xff144866);
  static const green = Color(0xff54ddbf);
  static const sun = Color(0xffffe5ad);
  static const purpleHill = Color(0xff8463af);
  static const tealHill = Color(0xff217b87);
  static const middleHill = Color(0xff164359);
  static const nearHill = Color(0xff10253a);
  static ThemeData dark() => ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: ink,
    colorScheme: ColorScheme.fromSeed(
      seedColor: mint,
      brightness: Brightness.dark,
      primary: mint,
      onPrimary: ink,
      surface: panel,
    ),
    fontFamily: 'Segoe UI',
    useMaterial3: true,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(100, 49),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(
          fontFamily: "Segoe UI",
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}
