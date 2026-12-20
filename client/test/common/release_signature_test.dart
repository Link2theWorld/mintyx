import 'dart:convert';

import 'package:fl_clash/common/release_signature.dart';
import 'package:test/test.dart';

List<int> _hex(String hex) => [
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
];

void main() {
  final sums = utf8.encode('${'a' * 64}  Myntra-1.2.3-macos-arm64.dmg\n');
  late ({String privateKeySeed, String publicKey}) key;

  setUpAll(() async => key = await newReleaseSigningKey());

  test('the shipped public key is an Ed25519 key', () {
    expect(base64.decode(updateSigningPublicKey), hasLength(32));
  });

  test('accepts RFC 8032 test vector 1', () async {
    final publicKey = base64.encode(
      _hex('d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a'),
    );
    final signature = base64.encode(
      _hex(
        'e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555'
        'fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b',
      ),
    );

    expect(
      await verifyReleaseChecksums(const [], signature, publicKey: publicKey),
      isTrue,
    );
  });

  test('accepts what its own key signed', () async {
    final signature = await signReleaseChecksums(sums, key.privateKeySeed);

    expect(
      await verifyReleaseChecksums(sums, signature, publicKey: key.publicKey),
      isTrue,
    );
  });

  test('refuses a checksum file changed after signing', () async {
    final signature = await signReleaseChecksums(sums, key.privateKeySeed);

    expect(
      await verifyReleaseChecksums(
        [...sums, 0x0a],
        signature,
        publicKey: key.publicKey,
      ),
      isFalse,
    );
  });

  test('refuses a signature made by another key', () async {
    final other = await newReleaseSigningKey();
    final signature = await signReleaseChecksums(sums, other.privateKeySeed);

    expect(
      await verifyReleaseChecksums(sums, signature, publicKey: key.publicKey),
      isFalse,
    );
  });

  test('refuses a malformed signature instead of throwing', () async {
    for (final signature in [
      '',
      'not base64!',
      base64.encode([1, 2, 3]),
    ]) {
      expect(
        await verifyReleaseChecksums(sums, signature, publicKey: key.publicKey),
        isFalse,
      );
    }
  });

  test('names the signature after the checksum file of the tag', () {
    expect(
      updateSignatureName('v0.9.4-pre.1+2'),
      'Myntra-0.9.4-pre.1.2-SHA256SUMS.sig',
    );
  });
}
