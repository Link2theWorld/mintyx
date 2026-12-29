import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:fl_clash/common/diagnostics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('redactDiagnostics', () {
    test('takes the path and credentials out of a subscription link', () {
      expect(
        redactDiagnostics(
          'fetch https://user:pass@sub.example.com/api/v1/client?token=abc',
        ),
        'fetch https://sub.example.com/…',
      );
    });

    test('keeps a link without a path as it is', () {
      expect(
        redactDiagnostics('dial https://example.com'),
        'dial https://example.com',
      );
    });

    test('hides secrets written as YAML, JSON or key=value', () {
      expect(redactDiagnostics('password: hunter2'), 'password: <redacted>');
      expect(
        redactDiagnostics('{"uuid":"x","auth-str": "y"}'),
        '{"uuid":<redacted>,"auth-str": <redacted>}',
      );
      expect(redactDiagnostics('psk=secret123 ok'), 'psk=<redacted> ok');
    });

    test('hides a bare UUID', () {
      expect(
        redactDiagnostics('id 0b5e2d4c-1f3a-4c5e-9d8f-7a6b5c4d3e2f done'),
        'id <uuid> done',
      );
    });

    test('hides public addresses and keeps local and fake-IP ones', () {
      expect(
        redactDiagnostics(
          '203.0.113.7:443 127.0.0.1:7890 10.117.0.5 198.18.0.5 10.0.0.5 '
          '0.0.0.0 2001:db8::1 ::1',
        ),
        '<ip>:443 127.0.0.1:7890 10.117.0.5 198.18.0.5 <ip> 0.0.0.0 <ip> ::1',
      );
    });

    test('leaves version numbers and times alone', () {
      expect(
        redactDiagnostics('v1.19.2 at 12:30:45 build 999.1.2.3'),
        'v1.19.2 at 12:30:45 build 999.1.2.3',
      );
    });

    test('replaces the home directory in either slash style', () {
      expect(
        redactDiagnostics(
          r'C:\Users\Someone\AppData and c:/users/someone/x',
          home: r'C:\Users\Someone',
        ),
        r'~\AppData and ~/x',
      );
    });

    test('keeps domains', () {
      expect(
        redactDiagnostics('[TCP] 198.18.0.1:5000 --> www.example.org:443'),
        '[TCP] 198.18.0.1:5000 --> www.example.org:443',
      );
    });
  });

  test('diagnosticsArchive packs both files redacted', () {
    final bytes = diagnosticsArchive((
      summary: 'Myntra v1.0.0 server 203.0.113.7',
      logs: r'loaded C:\Users\Someone\config.yaml',
      home: r'C:\Users\Someone',
    ));
    final archive = ZipDecoder().decodeBytes(bytes);
    String read(String name) => utf8.decode(archive.findFile(name)!.content);
    expect(read(diagnosticsSummaryName), 'Myntra v1.0.0 server <ip>');
    expect(read(diagnosticsLogsName), r'loaded ~\config.yaml');
  });
}
