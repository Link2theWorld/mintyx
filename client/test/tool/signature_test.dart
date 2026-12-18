import 'dart:io';

import 'package:fl_clash/common/release_signature.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../tool/src/package/manifest.dart';
import '../../tool/src/package/signature.dart';
import '../../tool/src/package/steps.dart';

void main() {
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('signature'));
  tearDown(() => temp.deleteSync(recursive: true));

  void writeRelease() {
    File(
      p.join(temp.path, 'Myntra-1.2.3-SHA256SUMS'),
    ).writeAsStringSync('${'a' * 64}  Myntra-1.2.3-macos-arm64.dmg\n');
    File(p.join(temp.path, manifestName)).writeAsStringSync(
      '{"artifacts": [{"name": "Myntra-1.2.3-macos-arm64.dmg", '
      '"sha256": "${'a' * 64}", "size": 1, "line": "dev", '
      '"version": "1.2.3", "channel": "stable", "os": "macos", '
      '"arch": "arm64", "commit": "${'c' * 40}"}]}',
    );
  }

  test('refuses to sign with a key the app does not trust', () async {
    writeRelease();
    final signer = await newReleaseSigningKey();
    final trusted = await newReleaseSigningKey();

    await expectLater(
      signRelease(
        temp.path,
        signer.privateKeySeed,
        publicKey: trusted.publicKey,
      ),
      throwsA(isA<PackageError>()),
    );
    expect(
      File(p.join(temp.path, 'Myntra-1.2.3-SHA256SUMS.sig')).existsSync(),
      isFalse,
    );
  });

  test('writes a signature the trusted key accepts', () async {
    writeRelease();
    final key = await newReleaseSigningKey();

    final name = await signRelease(
      temp.path,
      key.privateKeySeed,
      publicKey: key.publicKey,
    );

    expect(name, 'Myntra-1.2.3-SHA256SUMS.sig');
    expect(
      await verifyReleaseChecksums(
        File(p.join(temp.path, 'Myntra-1.2.3-SHA256SUMS')).readAsBytesSync(),
        File(p.join(temp.path, name)).readAsStringSync(),
        publicKey: key.publicKey,
      ),
      isTrue,
    );
  });

  test('writes a new key whose seed signs for its public key', () async {
    final path = p.join(temp.path, 'keys', 'update.key');

    final publicKey = await writeSigningKey(path, root: Directory.current.path);

    final signature = await signReleaseChecksums(const [
      1,
    ], File(path).readAsStringSync());
    expect(
      await verifyReleaseChecksums(const [1], signature, publicKey: publicKey),
      isTrue,
    );
  });

  test('never replaces an existing key', () async {
    final path = p.join(temp.path, 'update.key');
    File(path).writeAsStringSync('old');

    await expectLater(
      writeSigningKey(path, root: Directory.current.path),
      throwsA(isA<PackageError>()),
    );
    expect(File(path).readAsStringSync(), 'old');
  });

  test('never writes a key into the checkout', () async {
    await expectLater(
      writeSigningKey(p.join(temp.path, 'update.key'), root: temp.path),
      throwsA(isA<PackageError>()),
    );
  });
}
