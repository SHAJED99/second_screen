import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/authorisation.dart';

/// Exhaustive and without a `default`, so adding or renaming a value fails
/// `fvm flutter analyze` — which verify.ps1 runs before the tests.
bool _isAuthorised(Authorisation a) => switch (a) {
  Authorisation.authUsb ||
  Authorisation.authWifi ||
  Authorisation.authBoth => true,
  Authorisation.unknown ||
  Authorisation.unauthorised ||
  Authorisation.revoked => false,
};

void main() {
  group('Authorisation', () {
    test('has exactly the six ADR §5 values', () {
      expect(Authorisation.values.map((v) => v.name), <String>[
        'unknown',
        'unauthorised',
        'authUsb',
        'authWifi',
        'authBoth',
        'revoked',
      ]);
    });

    test('the authorised values are the three AUTH_* ones', () {
      expect(Authorisation.values.where(_isAuthorised), <Authorisation>[
        Authorisation.authUsb,
        Authorisation.authWifi,
        Authorisation.authBoth,
      ]);
    });
  });
}
