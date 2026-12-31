// SH-04 done-when: the schema doc and the Dart side agree, and an unknown
// method is a typed error.
//
// INT-02 owns the guard that no platform logic reaches Dart; this file
// checks only that the two halves of the schema agree.
//
// The "schema doc" is the native header. This test parses it rather than
// trusting a comment, so the two halves cannot drift apart silently.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/authorisation.dart';
import 'package:tabbridge/domain/connection/device_capabilities.dart';
import 'package:tabbridge/domain/connection/host_capabilities.dart';
import 'package:tabbridge/domain/connection/reachability.dart';
import 'package:tabbridge/domain/connection/transport_session.dart';
import 'package:tabbridge/domain/connection/unavailability_reason.dart';
import 'package:tabbridge/platform/contract.dart';

/// Tests run with project/flutter as the working directory.
final _header = File(
  [
    '..',
    'native',
    'windows',
    'include',
    'tabbridge',
    'tabbridge_contract.h',
  ].join(Platform.pathSeparator),
);

/// `#define TABBRIDGE_<prefix>_SOMETHING  "wire.name"`
Set<String> _definedStrings(String source, String prefix) => RegExp(
  r'#define\s+TABBRIDGE_' + prefix + r'_\w+\s+"([^"]+)"',
).allMatches(source).map((m) => m.group(1)!).toSet();

void main() {
  late String source;

  setUpAll(() {
    expect(
      _header.existsSync(),
      isTrue,
      reason: 'the native half of the contract is missing at ${_header.path}',
    );
    source = _header.readAsStringSync();
  });

  group('the two halves agree', () {
    test('on the version', () {
      final match = RegExp(
        r'#define\s+TABBRIDGE_CONTRACT_VERSION\s+(\d+)',
      ).firstMatch(source);

      expect(match, isNotNull, reason: 'the header declares no version');
      expect(int.parse(match!.group(1)!), kContractVersion);
    });

    test('on every method name', () {
      expect(
        _definedStrings(source, 'METHOD'),
        ContractMethod.values.map((m) => m.wire).toSet(),
      );
    });

    test('on every event name', () {
      expect(
        _definedStrings(source, 'EVENT'),
        ContractEvent.values.map((e) => e.wire).toSet(),
      );
    });

    test('on the unknown-method error code', () {
      expect(_definedStrings(source, 'ERROR'), contains(kErrorUnknownMethod));
    });
  });

  group('method and event resolution', () {
    test('every declared name resolves back to its case', () {
      for (final m in ContractMethod.values) {
        expect(methodFromWire(m.wire), m);
      }
      for (final e in ContractEvent.values) {
        expect(eventFromWire(e.wire), e);
      }
    });

    test(
      'an unknown method is a typed error, not a null or a pass-through',
      () {
        expect(
          () => methodFromWire('devices.deleteEverything'),
          throwsA(
            isA<UnknownContractMethod>()
                .having((e) => e.wire, 'wire', 'devices.deleteEverything')
                .having(
                  (e) => e.message,
                  'message',
                  contains('unknown method'),
                ),
          ),
        );
      },
    );

    test('an unknown event is a typed error', () {
      expect(
        () => eventFromWire('something.else'),
        throwsA(isA<UnknownContractEvent>()),
      );
    });

    test('contract errors share one catchable base', () {
      // So a caller can guard the whole boundary in a single clause.
      for (final thrown in <void Function()>[
        () => methodFromWire('nope'),
        () => eventFromWire('nope'),
        () => enumFromWire(Authorisation.values, 'Authorisation', 'nope'),
        () => requireSupportedVersion(kContractVersion + 1),
      ]) {
        expect(thrown, throwsA(isA<ContractError>()));
      }
    });

    test('wire names are unique across methods and across events', () {
      expect(
        ContractMethod.values.map((m) => m.wire).toSet().length,
        ContractMethod.values.length,
      );
      expect(
        ContractEvent.values.map((e) => e.wire).toSet().length,
        ContractEvent.values.length,
      );
    });
  });

  group('domain enums cross the boundary', () {
    test('every accepted enum round-trips', () {
      void check<T extends Enum>(List<T> values, String type) {
        for (final v in values) {
          expect(enumFromWire(values, type, enumToWire(v)), v);
        }
      }

      check(Authorisation.values, 'Authorisation');
      check(Reachability.values, 'Reachability');
      check(TransportSession.values, 'TransportSession');
      check(UhidCapability.values, 'UhidCapability');
      check(AoaCapability.values, 'AoaCapability');
      check(RendererCapability.values, 'RendererCapability');
      check(DisplayDriverCapability.values, 'DisplayDriverCapability');
      check(InputCaptureMode.values, 'InputCaptureMode');
      check(UnavailabilityReason.values, 'UnavailabilityReason');
    });

    test('an unknown value names the type and what was expected', () {
      expect(
        () => enumFromWire(Reachability.values, 'Reachability', 'teleported'),
        throwsA(
          isA<UnknownContractValue>()
              .having((e) => e.type, 'type', 'Reachability')
              .having((e) => e.message, 'message', contains('unreachable')),
        ),
      );
    });
  });

  group('versioning', () {
    test('a matching version is accepted', () {
      expect(() => requireSupportedVersion(kContractVersion), returnsNormally);
    });

    test('a mismatch is a typed error naming both versions', () {
      expect(
        () => requireSupportedVersion(kContractVersion + 1),
        throwsA(
          isA<ContractVersionMismatch>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('v${kContractVersion + 1}'),
              contains('v$kContractVersion'),
            ),
          ),
        ),
      );
    });
  });
}
