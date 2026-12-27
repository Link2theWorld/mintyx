import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;

import '../helpers/app_paths.dart';

class MockCoreHandlerInterface extends Mock implements CoreHandlerInterface {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = Directory.systemTemp.createTempSync('profile_save_test');
    await useAppPaths(tempDir);
  });

  tearDownAll(() {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  group('Profile.saveFile', () {
    // EditProfileView relies on this throwing rather than silently
    // succeeding, so a caller-level try/catch can surface the failure.
    test('rejects an invalid config without touching the saved file', () async {
      final profile = Profile.normal(label: 'p');
      final bytes = Uint8List.fromList(utf8.encode('bad: ['));
      late String stagingPath;

      await expectLater(
        profile.saveFile(
          bytes,
          validate: (path, _) async {
            stagingPath = path;
            return 'invalid config';
          },
        ),
        throwsA(
          isA<MessageException>().having(
            (e) => e.message,
            'message',
            'invalid config',
          ),
        ),
      );

      final savedFile = await profile.file;
      expect(await savedFile.length(), 0);
      expect(await File(stagingPath).exists(), isFalse);
    });

    test('removes the staging file when validation throws', () async {
      final profile = Profile.normal(label: 'p');
      final bytes = Uint8List.fromList(utf8.encode('proxies: []'));
      final error = StateError('validator unavailable');
      late String stagingPath;

      await expectLater(
        profile.saveFile(
          bytes,
          validate: (path, _) async {
            stagingPath = path;
            throw error;
          },
        ),
        throwsA(same(error)),
      );

      expect(await File(stagingPath).exists(), isFalse);
    });

    test('copies validated bytes and stamps the update time', () async {
      final profile = Profile.normal(label: 'p');
      final bytes = Uint8List.fromList(utf8.encode('proxies: []'));

      final saved = await profile.saveFile(
        bytes,
        validate: (_, _) async => null,
      );

      expect(saved.lastUpdateDate, isNotNull);
      final savedFile = await profile.file;
      expect(await savedFile.readAsString(), 'proxies: []');
    });

    test('keeps what it had when an update brings nothing usable', () async {
      final profile = await Profile.normal(label: 'p').saveFile(
        Uint8List.fromList(utf8.encode('proxies: []')),
        validate: (_, _) async => null,
      );
      final core = CoreController.test(MockCoreHandlerInterface());

      for (final content in ['', ' \n', '\uFEFF\n<!DOCTYPE html>']) {
        await expectLater(
          profile.saveFile(
            Uint8List.fromList(utf8.encode(content)),
            validate: core.validateProfile,
          ),
          throwsA(isA<ProfileContentException>()),
        );
        expect(await (await profile.file).readAsString(), 'proxies: []');
      }
    });

    test('validates with the profile age key', () async {
      final profile = Profile.normal(
        label: 'p',
      ).copyWith(ageSecretKey: 'AGE-SECRET-KEY-1A');
      final bytes = Uint8List.fromList(utf8.encode('proxies: []'));
      String? ageSecretKey;

      await profile.saveFile(
        bytes,
        validate: (_, key) async {
          ageSecretKey = key;
          return null;
        },
      );

      expect(ageSecretKey, 'AGE-SECRET-KEY-1A');
    });

    test('stages inside homeDir/tmp on desktop and cleans up', () async {
      final homeDir = Directory(p.join(tempDir.path, 'isolated_home'))
        ..createSync(recursive: true);
      final osTempDir = Directory(p.join(tempDir.path, 'isolated_os_tmp'))
        ..createSync(recursive: true);
      AppPath.supportDirectory = () async => homeDir;
      AppPath.temporaryDirectory = () async => osTempDir;
      AppPath.cacheDirectory = () async => osTempDir;
      AppPath.downloadDirectory = () async => osTempDir;
      await appPath.rebind();
      addTearDown(() => useAppPaths(tempDir));

      final profile = Profile.normal(label: 'desktop-stage');
      final bytes = Uint8List.fromList(utf8.encode('proxies: []'));
      final expectedTmpDir = p.join(homeDir.path, 'tmp');
      late String successStagingPath;

      await profile.saveFile(
        bytes,
        validate: (path, _) async {
          successStagingPath = path;
          expect(File(path).existsSync(), isTrue);
          return null;
        },
      );

      if (system.isDesktop) {
        expect(p.dirname(successStagingPath), expectedTmpDir);
        expect(p.isWithin(osTempDir.path, successStagingPath), isFalse);
      }
      expect(File(successStagingPath).existsSync(), isFalse);

      late String failedStagingPath;
      await expectLater(
        profile.saveFile(
          bytes,
          validate: (path, _) async {
            failedStagingPath = path;
            return 'rejected';
          },
        ),
        throwsA(isA<MessageException>()),
      );

      if (system.isDesktop) {
        expect(p.dirname(failedStagingPath), expectedTmpDir);
        expect(p.isWithin(osTempDir.path, failedStagingPath), isFalse);
      }
      expect(File(failedStagingPath).existsSync(), isFalse);
    });
  });
}
