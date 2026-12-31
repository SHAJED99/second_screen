@TestOn('windows')
library;

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/platform/updates.dart';

void main() {
  late HttpServer server;
  late Updates updates;
  // SHA-256 of "installer".
  const good =
      '9c0d294c05fc1d88d698034609bb81c0c69196327594e4c69d2915c80fd9850c';
  String tag = '', digest = '', host = '';
  int status = 200;

  setUp(() async {
    tag = 'v99.0.0';
    digest = good;
    status = 200;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    host = 'http://127.0.0.1:${server.port}';
    final files = '$host/files/';
    server.listen((request) async {
      request.response.statusCode = status;
      final path = request.uri.path;
      if (path == '/latest') {
        if (status == 200) {
          request.response
            ..statusCode = 302
            ..headers.set('location', '$host/releases/tag/$tag');
        }
      } else if (path == '/files/$tag/SHA256SUMS.txt') {
        request.response.write('${'1' * 64} *Other.apk\n$digest *$setupName\n');
      } else if (path == '/files/$tag/$setupName') {
        request.response
          ..contentLength = 9
          ..write('installer');
      }
      await request.response.close();
    });
    updates = Updates(page: '$host/latest', files: files);
  });
  tearDown(() async {
    updates.dispose();
    await server.close(force: true);
  });

  test('Versions compare as numbers', () {
    expect(isNewer('0.19.10', '0.19.9'), isTrue);
    expect(isNewer('1.0.0', '0.99.9'), isTrue);
    expect(isNewer('0.19.0', '0.19.0'), isFalse);
    expect(isNewer('0.18.3', '0.19.0'), isFalse);
  });

  test('The installer and the app carry the same version', () {
    final setup = File('../packaging/windows/Setup.cs').readAsStringSync();
    expect(setup, contains('TabBridge-Setup/$appVersion'));
  });

  test('A newer release downloads and passes its checksum', () async {
    await updates.check();
    expect(updates.phase, UpdatePhase.available);
    expect(updates.latest, '99.0.0');
    final file = await updates.download();
    expect(file.readAsStringSync(), 'installer');
    expect(updates.progress, 1);
    file.parent.deleteSync(recursive: true);
  });

  test('The same version is reported as current', () async {
    tag = 'v$appVersion';
    await updates.check();
    expect(updates.phase, UpdatePhase.current);
    expect(updates.available, isFalse);
  });

  test('A damaged download is never started', () async {
    digest = '0' * 64;
    bool closed = false;
    updates.exitApp = () async => closed = true;
    await updates.check();
    await updates.install();
    expect(updates.phase, UpdatePhase.available);
    expect(updates.error, contains('damaged'));
    expect(closed, isFalse);
  });

  test('A failed download keeps the app open and can be retried', () async {
    await updates.check();
    status = 503;
    bool closed = false;
    updates.exitApp = () async => closed = true;
    await updates.install();
    expect(updates.phase, UpdatePhase.available);
    expect(updates.error, contains('Try again'));
    expect(closed, isFalse);
  });

  test('A release without a checksum or a version is refused', () async {
    digest = '';
    await updates.check();
    expect(updates.available, isFalse);
    expect(updates.error, isNotEmpty);
    tag = 'nightly';
    await updates.check();
    expect(updates.available, isFalse);
  });

  test('Only a manual check reports a failure, with its real reason', () async {
    status = 403;
    await updates.check(quiet: true);
    expect(updates.error, isEmpty);
    await updates.check();
    expect(updates.error, contains('Try again later'));
    final offline = Updates(page: 'http://127.0.0.1:1/latest');
    await offline.check();
    expect(offline.error, contains('Check your internet'));
    offline.dispose();
    // The dialog opens while the automatic check is still running.
    final automatic = updates.check(quiet: true);
    await updates.check();
    await automatic;
    expect(updates.error, isNotEmpty);
  });

  test('Cleanup removes only finished installer downloads', () async {
    final temp = Directory.systemTemp;
    final own = temp.createTempSync('tabbridge-update-');
    File('${own.path}\\$setupName').writeAsStringSync('x');
    final other = temp.createTempSync('tabbridge-update-');
    final kept = File('${other.path}\\notes.txt')..writeAsStringSync('x');
    updates.init();
    expect(own.existsSync(), isFalse);
    expect(kept.existsSync(), isTrue);
    other.deleteSync(recursive: true);
    while (updates.working) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  });
}
