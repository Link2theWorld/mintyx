import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:fl_clash/common/concord_edition.dart';
import 'package:fl_clash/common/exception.dart';
import 'package:fl_clash/common/profile_secrets.dart';
import 'package:fl_clash/common/secret_store.dart';
import 'package:fl_clash/database/database.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_panel.dart';

class _TrackingSecretStore extends FakeSecretStore {
  final writes = <String>[];
  final deletes = <String>[];

  @override
  Future<void> write(String account, String secret) async {
    writes.add(account);
    await super.write(account, secret);
  }

  @override
  Future<void> delete(String account) async {
    deletes.add(account);
    await super.delete(account);
  }
}

Profile _profile(
  int id, {
  ProfileType type = ProfileType.url,
  String label = 'Sub',
  String url = '',
  String ageSecretKey = '',
}) => Profile(
  id: id,
  type: type,
  label: label,
  url: url,
  ageSecretKey: ageSecretKey,
  autoUpdateDuration: Duration.zero,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Database testDatabase;

  setUp(() {
    testDatabase = Database(NativeDatabase.memory());
  });

  tearDown(() async {
    resetConcordEditionForTest();
    await testDatabase.close();
  });

  group('profile secret store namespaces and platform limits', () {
    test('separates profile service names from panel service names', () {
      resetConcordEditionForTest(false);
      expect(profileSecretStoreServiceName(), 'Myntra profile');
      expect(secretStoreServiceName(), 'Myntra panel');
      expect(const LinuxLibsecretStore().effectiveService, 'Myntra profile');

      enableConcordEdition();
      expect(profileSecretStoreServiceName(), 'Myntra Concord profile');
      expect(secretStoreServiceName(), 'Myntra Concord panel');
      expect(
        const LinuxLibsecretStore().effectiveService,
        'Myntra Concord profile',
      );
      expect(
        const LinuxLibsecretStore(service: 'Custom').effectiveService,
        'Custom',
      );
    });

    test('profilePlatformSecretStore selects the platform service', () {
      resetConcordEditionForTest(false);
      final store = profilePlatformSecretStore();
      if (Platform.isMacOS) {
        expect(
          store,
          isA<MacosKeychainStore>().having(
            (s) => s.effectiveService,
            'effectiveService',
            'Myntra profile',
          ),
        );
      } else if (Platform.isWindows) {
        expect(
          store,
          isA<WindowsCredentialStore>().having(
            (s) => s.effectiveService,
            'effectiveService',
            'Myntra profile',
          ),
        );
      } else if (Platform.isLinux) {
        expect(
          store,
          anyOf(
            isNull,
            isA<LinuxLibsecretStore>().having(
              (s) => s.effectiveService,
              'effectiveService',
              'Myntra profile',
            ),
          ),
        );
      } else {
        expect(store, isNull);
      }
    });

    test('rejects Windows credential payloads over 2560 UTF-8 bytes', () async {
      const store = WindowsCredentialStore(service: 'Myntra profile');

      await expectLater(
        store.write('profile_1', 'a' * (windowsCredentialMaxBlobSize + 1)),
        throwsA(
          isA<SecretStoreException>()
              .having((e) => e.operation, 'operation', 'CredWrite')
              .having((e) => e.status, 'status', 1783),
        ),
      );
      await expectLater(
        store.write('profile_1', '€' * 854),
        throwsA(isA<SecretStoreException>()),
      );
    });

    test('falls back cleanly when Windows blob limit is exceeded', () async {
      const store = WindowsCredentialStore(service: 'Myntra profile');
      final secrets = ProfileSecrets(store: store);
      final oversizedUrl = 'https://example.com/${'a' * 2600}';
      final raw = _profile(1, url: oversizedUrl);
      await testDatabase.profiles.put(raw.toCompanion());

      final hydrated = await secrets.migrateAndHydrate([
        raw,
      ], database: testDatabase);

      expect(hydrated.single.url, oversizedUrl);
      final dbRow = (await testDatabase.profilesDao.query().get()).single;
      expect(dbRow.url, oversizedUrl);
    });

    test(
      'LinuxLibsecretStore degrades cleanly when libsecret is absent',
      () async {
        expect(LinuxLibsecretStore.tryOpen(), isNull);
        await expectLater(
          const LinuxLibsecretStore().read('profile_1'),
          throwsA(
            isA<SecretStoreException>().having(
              (e) => e.operation,
              'operation',
              'libsecret',
            ),
          ),
        );
      },
      skip: Platform.isLinux,
    );
  });

  group('ProfileSecrets migration and hydration', () {
    test('migrates plaintext url and ageSecretKey atomically', () async {
      final store = _TrackingSecretStore();
      final secrets = ProfileSecrets(store: store);
      final raw = _profile(
        10,
        url: 'https://sub.example.com/token-abc',
        ageSecretKey: 'AGE-SECRET-KEY-1EXAMPLEKEY',
      );
      await testDatabase.profiles.put(raw.toCompanion());

      final hydrated = await secrets.migrateAndHydrate([
        raw,
      ], database: testDatabase);

      expect(hydrated.single.url, raw.url);
      expect(hydrated.single.ageSecretKey, raw.ageSecretKey);

      final dbRow = (await testDatabase.profilesDao.query().get()).single;
      expect(dbRow.url, profileSecretSentinel);
      expect(dbRow.ageSecretKey, profileSecretSentinel);

      final stored = jsonDecode(store.secrets['profile_10']!) as Map;
      expect(stored, {'url': raw.url, 'ageSecretKey': raw.ageSecretKey});

      final coldSecrets = ProfileSecrets(store: store);
      final reloaded = await coldSecrets.migrateAndHydrate([
        dbRow,
      ], database: testDatabase);
      expect(reloaded.single.url, raw.url);
      expect(reloaded.single.ageSecretKey, raw.ageSecretKey);
    });

    test(
      'is idempotent after a crash between store write and DB scrub',
      () async {
        final store = _TrackingSecretStore();
        const url = 'https://sub.example.com/idempotent';
        const ageKey = 'AGE-SECRET-KEY-1CRASHSAFE';
        store.secrets['profile_11'] = jsonEncode({
          'url': url,
          'ageSecretKey': ageKey,
        });
        final raw = _profile(11, url: url, ageSecretKey: ageKey);
        await testDatabase.profiles.put(raw.toCompanion());

        final secrets = ProfileSecrets(store: store);
        final hydrated = await secrets.migrateAndHydrate([
          raw,
        ], database: testDatabase);

        expect(hydrated.single.url, url);
        expect(hydrated.single.ageSecretKey, ageKey);
        final dbRow = (await testDatabase.profilesDao.query().get()).single;
        expect(dbRow.url, profileSecretSentinel);
        expect(dbRow.ageSecretKey, profileSecretSentinel);
      },
    );

    test('preserves already-scrubbed field during partial migration', () async {
      final store = _TrackingSecretStore();
      const url = 'https://sub.example.com/partial';
      const ageKey = 'AGE-SECRET-KEY-1PARTIAL';
      store.secrets['profile_12'] = jsonEncode({'url': url});
      final raw = _profile(
        12,
        url: profileSecretSentinel,
        ageSecretKey: ageKey,
      );
      await testDatabase.profiles.put(raw.toCompanion());

      final secrets = ProfileSecrets(store: store);
      final hydrated = await secrets.migrateAndHydrate([
        raw,
      ], database: testDatabase);

      expect(hydrated.single.url, url);
      expect(hydrated.single.ageSecretKey, ageKey);
      final stored = jsonDecode(store.secrets['profile_12']!) as Map;
      expect(stored, {'url': url, 'ageSecretKey': ageKey});
      final dbRow = (await testDatabase.profilesDao.query().get()).single;
      expect(dbRow.url, profileSecretSentinel);
      expect(dbRow.ageSecretKey, profileSecretSentinel);
    });

    test('leaves SQLite untouched when store writes fail', () async {
      final store = _TrackingSecretStore()..failWrites = true;
      final secrets = ProfileSecrets(store: store);
      final raw = _profile(
        13,
        url: 'https://sub.example.com/keep-safe',
        ageSecretKey: 'AGE-SECRET-KEY-1KEEPSAFE',
      );
      await testDatabase.profiles.put(raw.toCompanion());

      final hydrated = await secrets.migrateAndHydrate([
        raw,
      ], database: testDatabase);

      expect(hydrated.single.url, raw.url);
      expect(hydrated.single.ageSecretKey, raw.ageSecretKey);
      final dbRow = (await testDatabase.profilesDao.query().get()).single;
      expect(dbRow.url, raw.url);
      expect(dbRow.ageSecretKey, raw.ageSecretKey);
      expect(store.secrets, isEmpty);
    });

    test(
      'never leaks sentinel when store entry is missing or unreadable',
      () async {
        final store = _TrackingSecretStore()..declined.add('profile_14');
        final secrets = ProfileSecrets(store: store);
        final missing = _profile(
          15,
          url: profileSecretSentinel,
          ageSecretKey: profileSecretSentinel,
        );
        final declined = _profile(
          14,
          url: profileSecretSentinel,
          ageSecretKey: profileSecretSentinel,
        );
        store.secrets['profile_16'] = jsonEncode({
          'url': profileSecretSentinel,
          'ageSecretKey': profileSecretSentinel,
        });
        final poisoned = _profile(
          16,
          url: profileSecretSentinel,
          ageSecretKey: profileSecretSentinel,
        );

        final hydrated = await secrets.migrateAndHydrate([
          declined,
          missing,
          poisoned,
        ], database: testDatabase);

        for (final profile in hydrated) {
          expect(profile.url, isEmpty);
          expect(profile.ageSecretKey, isEmpty);
        }
      },
    );

    test(
      'keeps plaintext intact with null store and never touches store',
      () async {
        final secrets = ProfileSecrets();
        final plain = _profile(
          20,
          url: 'https://sub.example.com/android',
          ageSecretKey: 'AGE-SECRET-KEY-1ANDROID',
        );
        final straySentinel = _profile(
          21,
          url: profileSecretSentinel,
          ageSecretKey: profileSecretSentinel,
        );
        await testDatabase.profilesDao.putAll([
          plain.toCompanion(),
          straySentinel.toCompanion(),
        ]);

        final hydrated = await secrets.migrateAndHydrate([
          plain,
          straySentinel,
        ], database: testDatabase);

        expect(hydrated[0].url, plain.url);
        expect(hydrated[0].ageSecretKey, plain.ageSecretKey);
        expect(hydrated[1].url, isEmpty);
        expect(hydrated[1].ageSecretKey, isEmpty);
        final rows = await testDatabase.profilesDao.query().get();
        expect(rows[0].url, plain.url);
      },
    );

    test(
      'skips empty file and custom profiles without touching store',
      () async {
        final store = _TrackingSecretStore();
        final secrets = ProfileSecrets(store: store);
        final fileProfile = _profile(
          30,
          type: ProfileType.file,
          label: 'Local',
        );
        final customProfile = _profile(
          31,
          type: ProfileType.custom,
          label: 'Custom',
        );

        final migrated = await secrets.migrateAndHydrate([
          fileProfile,
          customProfile,
        ], database: testDatabase);
        expect(migrated, [fileProfile, customProfile]);

        final preparedFile = await secrets.prepareForDb(fileProfile);
        final preparedCustom = await secrets.prepareForDb(customProfile);
        expect(preparedFile, fileProfile);
        expect(preparedCustom, customProfile);
        expect(store.reads, isEmpty);
        expect(store.writes, isEmpty);
        expect(store.deletes, isEmpty);
      },
    );

    test(
      'prepareForDb scrubs, deduplicates writes, and deletes on clear',
      () async {
        final store = _TrackingSecretStore();
        final secrets = ProfileSecrets(store: store);
        final urlProfile = _profile(40, url: 'https://sub.example.com/one');

        final first = await secrets.prepareForDb(urlProfile);
        expect(first.url, profileSecretSentinel);
        expect(first.ageSecretKey, isEmpty);
        expect(store.writes, ['profile_40']);

        final second = await secrets.prepareForDb(
          urlProfile.copyWith(selectedMap: const {'Proxy': 'HK'}),
        );
        expect(second.url, profileSecretSentinel);
        expect(store.writes, ['profile_40']);

        final cleared = await secrets.prepareForDb(
          urlProfile.copyWith(url: ''),
        );
        expect(cleared.url, isEmpty);
        expect(store.deletes, ['profile_40']);
        expect(store.secrets, isEmpty);
      },
    );

    test('delete removes the account from store and cache', () async {
      final store = _TrackingSecretStore();
      final secrets = ProfileSecrets(store: store);
      final raw = _profile(50, url: 'https://sub.example.com/delete-me');

      await secrets.prepareForDb(raw);
      expect(store.secrets.containsKey('profile_50'), isTrue);

      await secrets.delete(50);
      expect(store.secrets.containsKey('profile_50'), isFalse);
      expect(
        secrets
            .hydrateSync([raw.copyWith(url: profileSecretSentinel)])
            .single
            .url,
        isEmpty,
      );
    });

    test('a failed read never blanks the row on the next write', () async {
      final store = _TrackingSecretStore()
        ..secrets['profile_70'] = jsonEncode({
          'url': 'https://sub.example.com/kept',
          'ageSecretKey': 'AGE-SECRET-KEY-1KEPT',
        })
        ..declined.add('profile_70');
      final row = _profile(
        70,
        url: profileSecretSentinel,
        ageSecretKey: profileSecretSentinel,
      );
      final secrets = ProfileSecrets(store: store);

      final shown = (await secrets.migrateAndHydrate([
        row,
      ], database: testDatabase)).single;
      expect(shown.url, isEmpty);
      expect(secrets.isWithheld(70), isTrue);
      expect(secrets.wasDeclined(70), isTrue);
      expect(secrets.hasUncachedSentinel([row]), isFalse);

      final written = await secrets.prepareForDb(
        shown.copyWith(selectedMap: const {'Proxy': 'HK'}),
      );
      expect(written.url, profileSecretSentinel);
      expect(written.ageSecretKey, profileSecretSentinel);
      expect(store.reads, ['profile_70'], reason: 'one prompt a launch');
      expect(store.deletes, isEmpty);

      await expectLater(
        secrets.recover(shown),
        throwsA(isA<ProfileSecretUnavailableException>()),
      );
      store.declined.clear();
      final recovered = await secrets.recover(shown);
      expect(recovered.url, 'https://sub.example.com/kept');
      expect(recovered.ageSecretKey, 'AGE-SECRET-KEY-1KEPT');
      expect(secrets.isWithheld(70), isFalse);
      expect(secrets.wasDeclined(70), isFalse);
    });

    test('a write before the first read keeps the sentinel', () async {
      final store = _TrackingSecretStore()
        ..secrets['profile_71'] = jsonEncode({
          'url': 'https://sub.example.com/early',
        });
      final secrets = ProfileSecrets(store: store);
      final shown = secrets.hydrateSync([
        _profile(71, url: profileSecretSentinel),
      ]).single;

      final written = await secrets.prepareForDb(shown);

      expect(written.url, profileSecretSentinel);
      expect(written.ageSecretKey, isEmpty);
      expect(store.secrets, contains('profile_71'));
    });

    test('a new link does not cost the key that could not be read', () async {
      final store = _TrackingSecretStore()
        ..secrets['profile_72'] = jsonEncode({
          'url': 'https://sub.example.com/old',
          'ageSecretKey': 'AGE-SECRET-KEY-1OLD',
        })
        ..declined.add('profile_72');
      final row = _profile(
        72,
        url: profileSecretSentinel,
        ageSecretKey: profileSecretSentinel,
      );
      final secrets = ProfileSecrets(store: store);
      final shown = (await secrets.hydrate([row])).single;

      final written = await secrets.prepareForDb(
        shown.copyWith(url: 'https://sub.example.com/new'),
      );
      expect(written.url, 'https://sub.example.com/new');
      expect(written.ageSecretKey, profileSecretSentinel);
      expect(store.writes, isEmpty);

      await testDatabase.profiles.put(written.toCompanion());
      store.declined.clear();
      final next = ProfileSecrets(store: store);
      final loaded = (await next.migrateAndHydrate([
        written,
      ], database: testDatabase)).single;
      expect(loaded.url, 'https://sub.example.com/new');
      expect(loaded.ageSecretKey, 'AGE-SECRET-KEY-1OLD');
      expect(jsonDecode(store.secrets['profile_72']!), {
        'url': 'https://sub.example.com/new',
        'ageSecretKey': 'AGE-SECRET-KEY-1OLD',
      });
    });

    test('restoring a sentinel keeps the entry this device holds', () async {
      final payload = jsonEncode({'url': 'https://sub.example.com/local'});
      final store = _TrackingSecretStore()
        ..secrets['profile_73'] = payload
        ..secrets['profile_74'] = payload
        ..declined.add('profile_74');
      final secrets = ProfileSecrets(store: store);
      await secrets.hydrate([_profile(73, url: profileSecretSentinel)]);

      final batch = await secrets.persistAndScrubAll([
        _profile(73, url: profileSecretSentinel),
        _profile(74, url: profileSecretSentinel),
        _profile(75, url: profileSecretSentinel),
      ]);

      expect(
        [for (final item in batch.profiles) item.url],
        [profileSecretSentinel, profileSecretSentinel, profileSecretSentinel],
      );
      expect(jsonDecode(store.secrets['profile_73']!), jsonDecode(payload));
      expect(store.secrets['profile_74'], payload);
      expect(store.deletes, isEmpty);
    });

    test('a restore leaves an entry it could not read alone', () async {
      final payload = jsonEncode({'url': 'https://sub.example.com/local'});
      final store = _TrackingSecretStore()
        ..secrets['profile_76'] = payload
        ..declined.add('profile_76');
      final secrets = ProfileSecrets(store: store);

      final batch = await secrets.persistAndScrubAll([
        _profile(76, url: 'https://sub.example.com/restored'),
      ]);
      expect(batch.profiles.single.url, 'https://sub.example.com/restored');

      await batch.rollback();
      expect(store.secrets['profile_76'], payload);
      expect(store.deletes, isEmpty);
    });

    test('puts the secrets back for an earlier release', () async {
      const url = 'https://sub.example.com/rollback';
      const ageKey = 'AGE-SECRET-KEY-1ROLLBACK';
      final store = _TrackingSecretStore()
        ..secrets['profile_77'] = jsonEncode({
          'url': url,
          'ageSecretKey': ageKey,
        });
      final row = _profile(
        77,
        url: profileSecretSentinel,
        ageSecretKey: profileSecretSentinel,
      );
      await testDatabase.profiles.put(row.toCompanion());
      final secrets = ProfileSecrets(store: store);
      Future<Profile> stored() async =>
          (await testDatabase.profilesDao.query().get()).single;

      await secrets.exposeSecrets(testDatabase);
      expect((await stored()).url, url);
      expect((await stored()).ageSecretKey, ageKey);
      final written = await secrets.prepareForDb(
        row.copyWith(url: url, ageSecretKey: ageKey),
      );
      expect(written.url, url, reason: 'nothing scrubs it before the exit');

      await secrets.concealSecrets(testDatabase);
      expect((await stored()).url, profileSecretSentinel);
      expect((await stored()).ageSecretKey, profileSecretSentinel);
      expect(jsonDecode(store.secrets['profile_77']!), {
        'url': url,
        'ageSecretKey': ageKey,
      });
    });

    test('an unreadable secret stops a rollback with no row changed', () async {
      final store = _TrackingSecretStore()
        ..secrets['profile_78'] = jsonEncode({'url': 'https://a.example.com'})
        ..secrets['profile_79'] = jsonEncode({'url': 'https://b.example.com'})
        ..declined.add('profile_79');
      await testDatabase.profilesDao.putAll([
        _profile(78, url: profileSecretSentinel).toCompanion(),
        _profile(79, url: profileSecretSentinel).toCompanion(),
      ]);

      await expectLater(
        ProfileSecrets(store: store).exposeSecrets(testDatabase),
        throwsA(isA<ProfileSecretUnavailableException>()),
      );

      final rows = await testDatabase.profilesDao.query().get();
      expect(
        [for (final row in rows) row.url],
        [profileSecretSentinel, profileSecretSentinel],
      );
    });

    test(
      'persistAndScrubAll rolls back added and modified store entries',
      () async {
        final store = _TrackingSecretStore();
        final originalPayload = jsonEncode({'url': 'https://old.example.com'});
        store.secrets['profile_60'] = originalPayload;
        final secrets = ProfileSecrets(store: store);

        final batch = await secrets.persistAndScrubAll([
          _profile(60, url: 'https://replaced.example.com'),
          _profile(61, url: 'https://added.example.com'),
        ]);

        expect(batch.profiles[0].url, profileSecretSentinel);
        expect(batch.profiles[1].url, profileSecretSentinel);
        expect(store.secrets['profile_60'], contains('replaced.example.com'));
        expect(store.secrets['profile_61'], contains('added.example.com'));

        await batch.rollback();

        expect(store.secrets['profile_60'], originalPayload);
        expect(store.secrets.containsKey('profile_61'), isFalse);
      },
    );
  });
}
