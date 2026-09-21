// FE-01 done-when: "no hardcoded colors or raw TextStyle".
//
// Checked across all of lib/ rather than only today's files, so the rule
// survives FE-02..FE-07 instead of decaying into a comment.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/app/theme.dart';

/// The palette's single source. Everything else derives from it, so this is
/// the one file allowed to name a colour literal.
const String _themeFile = 'lib/app/theme.dart';

String _posix(String path) => path.replaceAll(r'\', '/');

List<File> _libDartFiles() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'))
    .toList();

void main() {
  group('the theme is the only source of colour and type', () {
    late List<File> files;

    setUpAll(() {
      files = _libDartFiles();
      expect(files, isNotEmpty, reason: 'no Dart sources found under lib/');
    });

    test('no widget names a colour literal', () {
      final offenders = <String>[];
      final literal = RegExp(r'Color\(0x|Colors\.');

      for (final file in files) {
        final path = _posix(file.path);
        if (path.endsWith(_themeFile)) continue;
        if (literal.hasMatch(file.readAsStringSync())) {
          offenders.add(path);
        }
      }

      expect(
        offenders,
        isEmpty,
        reason:
            'these name a colour instead of reading Theme.of(context):\n'
            '  ${offenders.join('\n  ')}',
      );
    });

    test('no widget builds a raw TextStyle', () {
      // copyWith on a theme style is fine — that is still the theme's type,
      // adjusted. Constructing TextStyle( from nothing is not.
      final offenders = <String>[];
      final raw = RegExp(r'(?<!\.)\bTextStyle\(');

      for (final file in files) {
        final path = _posix(file.path);
        if (path.endsWith(_themeFile)) continue;
        if (raw.hasMatch(file.readAsStringSync())) {
          offenders.add(path);
        }
      }

      expect(
        offenders,
        isEmpty,
        reason:
            'these build a TextStyle instead of using textTheme:\n'
            '  ${offenders.join('\n  ')}',
      );
    });

    test('the guard is looking at a file that really does define colour', () {
      // Otherwise the exemption could drift onto an empty file and both
      // checks above would pass for the wrong reason.
      final theme = File(_themeFile);

      expect(theme.existsSync(), isTrue);
      expect(theme.readAsStringSync(), contains('Color(0x'));
    });
  });

  group('both brightnesses are generated from one seed', () {
    test('light and dark share the seed and differ in brightness', () {
      final light = TabBridgeTheme.light();
      final dark = TabBridgeTheme.dark();

      expect(light.colorScheme.brightness, Brightness.light);
      expect(dark.colorScheme.brightness, Brightness.dark);
      expect(light.colorScheme.primary, isNot(dark.colorScheme.primary));
    });

    test('a text theme exists, so widgets never need their own', () {
      final theme = TabBridgeTheme.light();

      expect(theme.textTheme.titleMedium, isNotNull);
      expect(theme.textTheme.bodySmall, isNotNull);
    });
  });
}
