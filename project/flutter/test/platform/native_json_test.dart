// INT-01 — the structured-data boundary (ADR D-11).
//
// The ownership rule cannot be checked by reading code, so
// tabbridge_sample_json exists only to exercise it: native allocates, Dart
// copies and frees, repeatedly, including multi-byte UTF-8.
//
// The samples take an index rather than a string, so the test never has to
// allocate native memory and the two sides never mix allocators.

@TestOn('windows')
library;

import 'dart:ffi';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/platform/native_json.dart';
import 'package:tabbridge/platform/native_library.dart';

typedef _SampleNative = Pointer<Uint8> Function(Int32);
typedef _SampleDart = Pointer<Uint8> Function(int);

final _SampleDart _sample = openNativeLibrary()
    .lookupFunction<_SampleNative, _SampleDart>('tabbridge_sample_json');

/// Indices as documented in tabbridge_json.h.
const int _emptyList = 0;
const int _emptyObject = 1;
const int _listOfObjects = 2;
const int _multiByte = 3;
const int _malformed = 4;
const int _listOfScalars = 5;
const int _objectNotList = 6;
const int _unknown = 99;

void main() {
  group('ADR D-11 — ownership and encoding', () {
    test('a payload crosses and is released', () {
      final text = consumeNativeString(_sample(_emptyList), context: 'sample');

      expect(text, '[]');
    });

    test('UTF-8 survives the crossing', () {
      // Explicitly part of the rule, and the case a byte-per-character
      // implementation would corrupt.
      final decoded =
          consumeNativeJson(_sample(_multiByte), context: 'sample')
              as Map<String, Object?>;
      final model = decoded['model']! as String;

      expect(model, contains('Grüße'));
      expect(model, contains('设备'));
      expect(model, contains('\u{1F50C}'));
      expect(
        model,
        contains('"quoted"'),
        reason: 'escaped quotes must survive as quotes, not as escapes',
      );
      expect(model, contains(r'back\slash'));
    });

    test('an empty result is [] or {}, never NULL', () {
      expect(consumeNativeString(_sample(_emptyList), context: 's'), '[]');
      expect(consumeNativeString(_sample(_emptyObject), context: 's'), '{}');
    });

    test('NULL is reported as failure', () {
      // The native side returns NULL for an unknown index, which is the
      // failure convention rather than an empty payload.
      expect(_sample(_unknown), nullptr);

      expect(
        () => consumeNativeString(_sample(_unknown), context: 'listDevices'),
        throwsA(
          isA<NativeJsonError>().having(
            (e) => e.message,
            'message',
            allOf(contains('listDevices'), contains('NULL')),
          ),
        ),
      );
    });

    test('repeated crossings allocate and free cleanly', () {
      // A missed free would show as growth. This at least drives the
      // allocate/copy/free cycle hard enough to catch a broken pairing.
      for (var i = 0; i < 2000; i++) {
        expect(
          consumeNativeString(_sample(_listOfObjects), context: 'sample'),
          '[{"serial":"a"},{"serial":"b"}]',
        );
      }
    });
  });

  group('decoding', () {
    test('an array of objects decodes to maps', () {
      final list = consumeNativeJsonList(
        _sample(_listOfObjects),
        context: 'sample',
      );

      expect(list, hasLength(2));
      expect(list.first['serial'], 'a');
      expect(list.last['serial'], 'b');
    });

    test('an empty array decodes to an empty list', () {
      expect(
        consumeNativeJsonList(_sample(_emptyList), context: 'sample'),
        isEmpty,
      );
    });

    test('malformed JSON names the call that produced it', () {
      // A bad payload is a native bug, and the context is the only clue
      // about which call emitted it.
      expect(
        () => consumeNativeJson(_sample(_malformed), context: 'listDevices'),
        throwsA(
          isA<NativeJsonError>().having(
            (e) => e.message,
            'message',
            allOf(contains('listDevices'), contains('invalid JSON')),
          ),
        ),
      );
    });

    test('an array of scalars is rejected, not coerced', () {
      expect(
        () => consumeNativeJsonList(_sample(_listOfScalars), context: 'sample'),
        throwsA(
          isA<NativeJsonError>().having(
            (e) => e.message,
            'message',
            contains('not objects'),
          ),
        ),
      );
    });

    test('an object where a list was expected is rejected', () {
      expect(
        () => consumeNativeJsonList(_sample(_objectNotList), context: 'sample'),
        throwsA(
          isA<NativeJsonError>().having(
            (e) => e.message,
            'message',
            contains('expected a JSON array'),
          ),
        ),
      );
    });
  });
}
