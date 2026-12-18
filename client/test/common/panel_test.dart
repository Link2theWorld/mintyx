import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:fl_clash/common/diagnostics.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_panel.dart';

const _token = 'mtx_Q2hhbmdlTWVJbkNsZWFyVGV4dE5ldmVyX0V2ZXI';
const _fingerprint =
    '953b97fe2f80a558c7ef912af0fd44f1d9f87c43185b6c5f5ac11b9ebb180051';

String _code({
  String? url = 'https%3A%2F%2Fpanel.example.com%3A8443%2Fmintyx',
  String? token = _token,
  String? name = '%E4%B8%9C%E4%BA%AC',
  String? fp,
}) {
  final query = [
    if (url != null) 'url=$url',
    if (token != null) 'token=$token',
    if (name != null) 'name=$name',
    if (fp != null) 'fp=$fp',
  ].join('&');
  return 'myntra://panel?$query';
}

Matcher _issue(PanelLinkIssue issue) =>
    throwsA(isA<PanelLinkException>().having((e) => e.issue, 'issue', issue));

void main() {
  group('PanelPairing.parse', () {
    test('reads a full connection code', () {
      final pairing = PanelPairing.parse(_code(fp: _fingerprint));
      expect(pairing.url, 'https://panel.example.com:8443/mintyx');
      expect(pairing.token, _token);
      expect(pairing.name, '东京');
      expect(pairing.fingerprint, _fingerprint);
      expect(pairing.isPlainHttp, isFalse);
    });

    test('trims surrounding space and a trailing slash', () {
      final pairing = PanelPairing.parse(
        '  ${_code(url: 'https%3A%2F%2Fpanel.example.com%2Fmintyx%2F')}\n',
      );
      expect(pairing.url, 'https://panel.example.com/mintyx');
    });

    test('names the panel by its host when the code has no name', () {
      expect(PanelPairing.parse(_code(name: null)).name, 'panel.example.com');
      expect(PanelPairing.parse(_code(name: '%20')).name, 'panel.example.com');
    });

    test('takes a fingerprint written with colons in upper case', () {
      final colons = [
        for (var i = 0; i < 64; i += 2) _fingerprint.substring(i, i + 2),
      ].join(':').toUpperCase();
      expect(PanelPairing.parse(_code(fp: colons)).fingerprint, _fingerprint);
    });

    test('leaves a plain http panel unpinned', () {
      final pairing = PanelPairing.parse(
        _code(url: 'http%3A%2F%2F203.0.113.7%3A8080', fp: _fingerprint),
      );
      expect(pairing.isPlainHttp, isTrue);
      expect(pairing.fingerprint, isEmpty);
    });

    test('reads schemes in any case', () {
      final plain = PanelPairing.parse(
        _code(url: 'HTTP%3A%2F%2F203.0.113.7%3A8080', fp: _fingerprint),
      );
      expect(plain.url, 'http://203.0.113.7:8080');
      expect(plain.isPlainHttp, isTrue);
      expect(plain.fingerprint, isEmpty);

      final pinned = PanelPairing.parse(
        _code(
          url: 'HTTPS%3A%2F%2FPanel.Example.com',
          fp: _fingerprint,
        ).replaceFirst('myntra://panel', 'MYNTRA://PANEL'),
      );
      expect(pinned.url, 'https://panel.example.com');
      expect(pinned.isPlainHttp, isFalse);
      expect(pinned.fingerprint, _fingerprint);

      expect(isPlainHttpUrl(' HtTp://203.0.113.7 '), isTrue);
      expect(isPlainHttpUrl('https://203.0.113.7'), isFalse);
    });

    test('refuses a link that is not a panel code', () {
      expect(
        () => PanelPairing.parse('myntra://install-config?url=https://a.b'),
        _issue(PanelLinkIssue.notPanelLink),
      );
      expect(
        () => PanelPairing.parse('clash://panel?url=https://a.b'),
        _issue(PanelLinkIssue.notPanelLink),
      );
      expect(
        () => PanelPairing.parse('not a link'),
        _issue(PanelLinkIssue.notPanelLink),
      );
    });

    test('refuses a missing or unusable address', () {
      expect(
        () => PanelPairing.parse(_code(url: null)),
        _issue(PanelLinkIssue.url),
      );
      for (final url in [
        'ftp%3A%2F%2Fpanel.example.com',
        'panel.example.com',
        'https%3A%2F%2Fuser%3Apass%40panel.example.com',
        'https%3A%2F%2Fpanel.example.com%2F%3Fa%3Db',
      ]) {
        expect(
          () => PanelPairing.parse(_code(url: url)),
          _issue(PanelLinkIssue.url),
          reason: url,
        );
      }
    });

    test('refuses a missing or malformed token', () {
      expect(
        () => PanelPairing.parse(_code(token: null)),
        _issue(PanelLinkIssue.token),
      );
      for (final token in ['abc', 'mtx_', 'mtx_short', 'mtx_has%20space']) {
        expect(
          () => PanelPairing.parse(_code(token: token)),
          _issue(PanelLinkIssue.token),
          reason: token,
        );
      }
    });

    test('refuses a fingerprint that is not 64 hex digits', () {
      for (final fp in [
        _fingerprint.substring(1),
        '${_fingerprint}00',
        'z${_fingerprint.substring(1)}',
      ]) {
        expect(
          () => PanelPairing.parse(_code(fp: fp)),
          _issue(PanelLinkIssue.fingerprint),
          reason: fp,
        );
      }
    });

    test('refuses a code whose escapes are not UTF-8', () {
      for (final code in [
        _code(url: '%FF'),
        _code(name: '%E4%B8'),
        _code(fp: '%ED%A0%80'),
        '${_code()}&x=%C3',
      ]) {
        expect(
          () => PanelPairing.parse(code),
          _issue(PanelLinkIssue.notPanelLink),
          reason: code,
        );
        expect(PanelPairing.tryParse(code), isNull, reason: code);
      }
    });

    test('tryParse answers null instead of throwing', () {
      expect(PanelPairing.tryParse(_code(token: null)), isNull);
      expect(PanelPairing.tryParse(_code()), isNotNull);
    });

    test('never shows the token in its description', () {
      final pairing = PanelPairing.parse(_code());
      expect('$pairing', isNot(contains(_token)));
      expect(
        '${const PanelLinkException(PanelLinkIssue.token)}',
        isNot(contains('mtx_')),
      );
    });
  });

  group('fingerprints', () {
    test('hash the certificate DER as lowercase hex', () {
      expect(
        certificateFingerprint(const []),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
    });

    test('show as colon-separated pairs', () {
      expect(formatFingerprint(_fingerprint), startsWith('95:3B:97:FE:'));
      expect(formatFingerprint(_fingerprint).split(':'), hasLength(32));
    });
  });

  group('panelAcceptsCertificate', () {
    test('accepts only the pinned certificate', () {
      expect(
        panelAcceptsCertificate(pinned: _fingerprint, presented: _fingerprint),
        isTrue,
      );
      expect(
        panelAcceptsCertificate(pinned: _fingerprint, presented: 'a' * 64),
        isFalse,
      );
    });

    test('accepts nothing the system refused when nothing is pinned', () {
      expect(
        panelAcceptsCertificate(pinned: '', presented: _fingerprint),
        isFalse,
      );
      expect(panelAcceptsCertificate(pinned: '', presented: ''), isFalse);
    });
  });

  group('panelSubscriptionUrl', () {
    const panel = 'https://panel.example.com:8443/mintyx';

    test('asks for the Myntra format', () {
      expect(
        panelSubscriptionUrl(
          panel,
          'https://sub.example.com/sub/abc?format=mihomo',
        ),
        'https://sub.example.com/sub/abc?format=myntra',
      );
      expect(
        panelSubscriptionUrl(panel, 'https://sub.example.com/sub/abc'),
        'https://sub.example.com/sub/abc?format=myntra',
      );
    });

    test('restores the path prefix a panel lost inferring its address', () {
      expect(
        panelSubscriptionUrl(panel, 'https://panel.example.com:8443/sub/abc'),
        'https://panel.example.com:8443/mintyx/sub/abc?format=myntra',
      );
      expect(
        panelSubscriptionUrl(
          panel,
          'https://panel.example.com:8443/mintyx/sub/abc',
        ),
        'https://panel.example.com:8443/mintyx/sub/abc?format=myntra',
      );
    });

    test('refuses what is not a web address', () {
      expect(panelSubscriptionUrl(panel, 'vless://abc@host:443'), isNull);
      expect(panelSubscriptionUrl(panel, '/sub/abc'), isNull);
    });
  });

  group('token redaction', () {
    test('keeps only the prefix of a panel token', () {
      expect(
        redactPanelTokens('Authorization: Bearer $_token, then $_token.'),
        'Authorization: Bearer mtx_…, then mtx_….',
      );
      expect(redactPanelTokens('nothing here'), 'nothing here');
    });

    test('takes the token and private key out of logs and diagnostics', () {
      final redacted = redactDiagnostics(
        'pair ${_code(fp: _fingerprint)} failed\n'
        'header Bearer $_token\n'
        'key $fakeSshPrivateKey',
      );
      expect(redacted, isNot(contains(_token)));
      expect(redacted, isNot(contains(_token.substring(4))));
      expect(redacted, isNot(contains('OPENSSH PRIVATE KEY')));
      expect(redacted, isNot(contains('b3BlbnNzaC1rZXktdjE')));

      final partial = redactPanelTokens(
        'leak -----BEGIN OPENSSH PRIVATE KEY-----\nb3BlbnNzaC1rZXktdjE...',
      );
      expect(partial, isNot(contains('b3BlbnNzaC1rZXktdjE')));
    });
  });

  group('PanelSecrets', () {
    test('encodes direct tokens bare and SSH secrets as JSON', () {
      const direct = PanelSecrets(token: _token);
      expect(direct.encode(), _token);
      expect(PanelSecrets.decode(_token)?.token, _token);
      expect(PanelSecrets.decode(_token)?.privateKey, isEmpty);

      final ssh = PanelSecrets(token: _token, privateKey: fakeSshPrivateKey);
      final encoded = ssh.encode();
      final decoded = PanelSecrets.decode(encoded)!;
      expect(decoded.token, _token);
      expect(decoded.privateKey, fakeSshPrivateKey);
      expect('$ssh', isNot(contains(_token)));
      expect('$ssh', isNot(contains('PRIVATE KEY')));
      expect(PanelSecrets.decode('{bad'), isNull);
      expect(PanelSecrets.decode('{"token":""}'), isNull);
    });

    test('keeps login keys, and needs no token beside them', () {
      const loginKey = PanelDeviceKey(
        id: 3,
        publicKey: 'pub',
        privateKey: 'priv',
      );
      const hardwareKey = PanelDeviceKey(
        id: 4,
        publicKey: 'hw-pub',
        privateKey: 'hw-blob',
      );
      expect(
        const PanelSecrets(token: _token).signInMode,
        PanelSignInMode.password,
      );
      final key = PanelSecrets.decode(
        const PanelSecrets(loginKey: loginKey).encode(),
      )!;
      expect(key.token, isEmpty);
      expect(key.signInMode, PanelSignInMode.key);
      expect(key.loginKey?.id, 3);
      final hardware = PanelSecrets.decode(
        PanelSecrets(
          privateKey: fakeSshPrivateKey,
          loginKey: loginKey,
          hardwareKey: hardwareKey,
        ).encode(),
      )!;
      expect(hardware.signInMode, PanelSignInMode.hardware);
      expect(hardware.hardwareKey?.privateKey, 'hw-blob');
      expect(hardware.privateKey, fakeSshPrivateKey);
      expect('$hardware', isNot(contains('hw-blob')));
      expect(hardware.demotionPending, isFalse);
      final demoting = PanelSecrets.decode(
        const PanelSecrets(
          loginKey: loginKey,
          hardwareKey: hardwareKey,
          demotionPending: true,
        ).encode(),
      )!;
      expect(demoting.demotionPending, isTrue);
      expect(demoting.signInMode, PanelSignInMode.hardware);
      expect(
        PanelSecrets.decode(
          json.encode({
            'token': '',
            'loginKey': loginKey.toJson(),
            'demotionPending': true,
          }),
        )!.demotionPending,
        isFalse,
        reason: 'only an everyday key beside a hardware key is demoted',
      );
      expect(
        PanelSecrets.decode(
          json.encode({'token': '', 'hardwareKey': hardwareKey.toJson()}),
        ),
        isNull,
        reason: 'a hardware key comes only with the everyday key',
      );
    });
  });

  group('PanelAddress and SSH host helpers', () {
    test('parses IPv4, bracketed IPv6 and hostnames with ports', () {
      final v4 = PanelAddress.tryParse('127.0.0.1:8088')!;
      expect(v4.host, '127.0.0.1');
      expect(v4.port, 8088);
      expect(v4.hostHeader, '127.0.0.1:8088');

      final v6 = PanelAddress.tryParse('[::1]:8088')!;
      expect(v6.host, '::1');
      expect(v6.port, 8088);
      expect(v6.isIpv6, isTrue);
      expect(v6.hostHeader, '[::1]:8088');

      final named = PanelAddress.tryParse('LocalHost:9000')!;
      expect(named.host, 'LocalHost');
      expect(named.port, 9000);

      for (final bad in [
        '',
        '127.0.0.1',
        '::1:8088',
        'http://127.0.0.1:8088',
        '127.0.0.1:0',
        '127.0.0.1:65536',
        '127.0.0.1:8088/api',
        '[127.0.0.1]:8088',
      ]) {
        expect(PanelAddress.tryParse(bad), isNull, reason: bad);
      }
    });

    test('validates SSH hosts and public subscription base URLs', () {
      expect(normalizeSshHost('203.0.113.7'), '203.0.113.7');
      expect(normalizeSshHost('Example.COM.'), 'example.com');
      expect(normalizeSshHost('vps_1.example.com'), 'vps_1.example.com');
      expect(normalizeSshHost('[2001:db8::1]'), '2001:db8::1');
      expect(normalizeSshHost('2001:db8::1'), '2001:db8::1');
      expect(normalizeSshHost('user@host'), isNull);
      expect(normalizeSshHost('host/path'), isNull);
      expect(normalizeSshHost('fe80::1%eth0'), isNull);
      expect(normalizeSshHost('[fe80::1%a&calc]'), isNull);

      expect(isPublicBaseUrl('https://sub.example.com'), isTrue);
      expect(isPublicBaseUrl('http://127.0.0.1:8088'), isFalse);
      expect(isPublicBaseUrl('http://localhost:8088'), isFalse);
      expect(isPublicBaseUrl('http://[::1]:8088'), isFalse);
      expect(isPublicBaseUrl(''), isFalse);
    });

    test('builds tunnel subscription paths and public subscription URLs', () {
      expect(
        panelSubscriptionPath('http://127.0.0.1:8088/sub/tok?format=mihomo'),
        'sub/tok?format=myntra',
      );
      expect(panelSubscriptionPath('/sub/tok'), 'sub/tok?format=myntra');
      expect(panelSubscriptionPath('vless://a@b:443'), isNull);

      expect(
        panelPublicSubscriptionUrl(
          'https://sub.example.com/mintyx',
          'http://127.0.0.1:8088/sub/tok',
        ),
        'https://sub.example.com/mintyx/sub/tok?format=myntra',
      );
      expect(
        panelPublicSubscriptionUrl(
          'http://127.0.0.1:8088',
          'http://127.0.0.1:8088/sub/tok',
        ),
        isNull,
      );
    });
  });

  group('PinnedHostKey', () {
    Uint8List sshBlob(List<List<int>> fields) {
      final builder = BytesBuilder();
      for (final field in fields) {
        final len = ByteData(4)..setUint32(0, field.length);
        builder
          ..add(len.buffer.asUint8List())
          ..add(field);
      }
      return builder.toBytes();
    }

    Uint8List fpOf(Uint8List blob) {
      final encoded = base64
          .encode(sha256.convert(blob).bytes)
          .replaceAll('=', '');
      return Uint8List.fromList(utf8.encode('SHA256:$encoded'));
    }

    test('accepts ed25519, ecdsa-256/384/521 and rsa host keys', () {
      final ed = PinnedHostKey.tryParse('$fakeSshHostKey comment')!;
      expect(ed.type, 'ssh-ed25519');
      expect(ed.canonical, fakeSshHostKey);
      expect(ed.verifyFingerprint('ssh-ed25519', fpOf(ed.blob)), isTrue);
      expect(ed.verifyFingerprint('rsa-sha2-512', fpOf(ed.blob)), isFalse);
      expect(ed.verifyFingerprint('ssh-ed25519', Uint8List(50)), isFalse);

      for (final (curve, pointLen) in [
        ('nistp256', 65),
        ('nistp384', 97),
        ('nistp521', 133),
      ]) {
        final type = 'ecdsa-sha2-$curve';
        final blob = sshBlob([
          utf8.encode(type),
          utf8.encode(curve),
          [0x04, ...List<int>.filled(pointLen - 1, 1)],
        ]);
        final pinned = PinnedHostKey.tryParse('$type ${base64.encode(blob)}')!;
        expect(pinned.verifyFingerprint(type, fpOf(blob)), isTrue);
        expect(pinned.matchesBlob(blob), isTrue);
      }

      final rsaBlob = sshBlob([
        utf8.encode('ssh-rsa'),
        [0x01, 0x00, 0x01],
        List<int>.filled(256, 0x55),
      ]);
      final rsa = PinnedHostKey.tryParse('ssh-rsa ${base64.encode(rsaBlob)}')!;
      expect(rsa.verifyFingerprint('rsa-sha2-512', fpOf(rsaBlob)), isTrue);
      expect(rsa.verifyFingerprint('rsa-sha2-256', fpOf(rsaBlob)), isTrue);
      expect(rsa.verifyFingerprint('ssh-ed25519', fpOf(rsaBlob)), isFalse);
    });

    test('rejects malformed or mismatched host keys', () {
      expect(PinnedHostKey.tryParse(''), isNull);
      expect(PinnedHostKey.tryParse('ssh-dss AAAA'), isNull);
      expect(PinnedHostKey.tryParse('ssh-ed25519 not!base64'), isNull);
      expect(PinnedHostKey.tryParse('$fakeSshHostKey\nextra'), isNull);
      final wrongType = sshBlob([
        utf8.encode('ssh-ed25519'),
        List<int>.filled(32, 1),
      ]);
      expect(
        PinnedHostKey.tryParse('ssh-rsa ${base64.encode(wrongType)}'),
        isNull,
      );
    });
  });
}
