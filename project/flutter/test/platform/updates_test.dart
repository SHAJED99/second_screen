@TestOn('windows')
library;

import 'dart:convert';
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
    digest = 'sha256:$good';
    status = 200;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    host = 'http://127.0.0.1:${server.port}';
    final files = '$host/files/';
    server.listen((request) async {
      request.response.statusCode = status;
      if (request.uri.path == '/latest') {
        request.response.write(
          jsonEncode({
            'tag_name': tag,
            'assets': [
              {
                'name': setupName,
                'digest': digest,
                'browser_download_url': '$files$setupName',
              },
            ],
          }),
        );
      } else {
        request.response
          ..contentLength = 9
          ..write('installer');
      }
      await request.response.close();
    });
    updates = Updates(api: '$host/latest', files: files);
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
    digest = 'sha256:${'0' * 64}';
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

  test(
    'Files from another address or without a checksum are refused',
    () async {
      final strict = Updates(api: '$host/latest');
      await strict.check();
      expect(strict.available, isFalse);
      expect(strict.error, isNotEmpty);
      strict.dispose();
      digest = '';
      await updates.check();
      expect(updates.available, isFalse);
    },
  );

  test('Only a manual check reports that the internet is down', () async {
    status = 500;
    await updates.check(quiet: true);
    expect(updates.error, isEmpty);
    await updates.check();
    expect(updates.error, isNotEmpty);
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
