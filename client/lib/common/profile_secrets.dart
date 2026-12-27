import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:fl_clash/common/exception.dart';
import 'package:fl_clash/common/print.dart';
import 'package:fl_clash/common/secret_store.dart';
import 'package:fl_clash/database/database.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

const profileSecretSentinel = 'secret://stored';

typedef _SecretPair = ({String url, String ageSecretKey});

/// The fields of a row that hold the sentinel while the state shows them empty.
typedef _Withheld = ({bool url, bool ageSecretKey});

enum _Miss { absent, failed, declined }

bool isProfileSecretSentinel(String value) => value == profileSecretSentinel;

bool hasProfileSecretSentinel(Profile profile) =>
    isProfileSecretSentinel(profile.url) ||
    isProfileSecretSentinel(profile.ageSecretKey);

String profileSecretAccount(int profileId) => 'profile_$profileId';

final class ProfileSecretBatch {
  const ProfileSecretBatch({required this.profiles, required this.rollback});

  final List<Profile> profiles;
  final Future<void> Function() rollback;
}

class ProfileSecrets {
  ProfileSecrets({SecretStore? store}) : _store = store;

  final SecretStore? _store;
  final _cache = <int, _SecretPair>{};
  final _persisted = <int, _SecretPair>{};

  /// A field in here is empty because its secret was not read, not because the
  /// user cleared it, so writing the row keeps the sentinel.
  final _withheld = <int, _Withheld>{};

  /// Reads that came back without a secret. Each could raise a system prompt,
  /// so only [recover] and [exposeSecrets] ask again.
  final _misses = <int, _Miss>{};

  var _exposed = false;

  bool get hasStore => _store != null;

  bool isWithheld(int profileId) => _withheld.containsKey(profileId);

  /// The user turned the system's prompt down, so nothing may raise it unasked.
  bool wasDeclined(int profileId) => _misses[profileId] == _Miss.declined;

  bool hasUncachedSentinel(List<Profile> rows) => rows.any(
    (row) =>
        hasProfileSecretSentinel(row) &&
        !_cache.containsKey(row.id) &&
        !_misses.containsKey(row.id),
  );

  List<Profile> hydrateSync(List<Profile> rows) => [
    for (final row in rows) _fill(row, _cache[row.id]),
  ];

  Future<List<Profile>> hydrate(List<Profile> rows) async {
    final result = <Profile>[];
    for (final row in rows) {
      result.add(await _hydrateRow(row));
    }
    return result;
  }

  /// Asks the store again for what [profile] is missing. Throws
  /// [ProfileSecretUnavailableException] when it still has no answer.
  Future<Profile> recover(Profile profile) async {
    final missing = _withheldIn(profile);
    if (missing == null) {
      return profile;
    }
    final recovered = _fill(
      _mask(profile, missing),
      await _lookup(profile.id, again: true),
    );
    if (_withheldIn(recovered) != null) {
      throw ProfileSecretUnavailableException(profile.label);
    }
    return recovered;
  }

  Future<List<Profile>> migrateAndHydrate(
    List<Profile> rawProfiles, {
    required Database database,
  }) async {
    final result = <Profile>[];
    for (final row in rawProfiles) {
      final sentinel = hasProfileSecretSentinel(row);
      final hydrated = _fill(row, sentinel ? await _lookup(row.id) : null);
      result.add(hydrated);

      final hasPlain =
          (row.url.isNotEmpty && !isProfileSecretSentinel(row.url)) ||
          (row.ageSecretKey.isNotEmpty &&
              !isProfileSecretSentinel(row.ageSecretKey));
      final store = _store;
      if (!hasPlain || store == null || _guardsUnreadEntry(hydrated)) {
        continue;
      }
      final pair = (url: hydrated.url, ageSecretKey: hydrated.ageSecretKey);
      _cache[row.id] = pair;
      try {
        await store.write(profileSecretAccount(row.id), _encodePair(pair));
        _persisted[row.id] = pair;
        final scrubbed = _scrubProfile(hydrated);
        await _writeRow(
          database,
          row.id,
          url: scrubbed.url,
          ageSecretKey: scrubbed.ageSecretKey,
        );
      } on SecretStoreException catch (error) {
        _persisted.remove(row.id);
        _warn('profile secret migration failed for ${row.id}', error);
      }
    }
    return result;
  }

  Future<Profile> prepareForDb(Profile profile) async {
    final resolved = hasProfileSecretSentinel(profile)
        ? await _hydrateRow(profile)
        : profile;
    final missing = _withheldIn(resolved);
    if (resolved.url.isEmpty && resolved.ageSecretKey.isEmpty) {
      if (missing != null) {
        return _mask(resolved, missing);
      }
      _withheld.remove(resolved.id);
      _cache.remove(resolved.id);
      final hadPersisted = _persisted.remove(resolved.id) != null;
      if (hadPersisted && _store != null) {
        await _deleteFromStore(resolved.id);
      }
      return resolved;
    }

    if (_exposed || _guardsUnreadEntry(resolved)) {
      return _mask(resolved, missing);
    }
    final pair = (url: resolved.url, ageSecretKey: resolved.ageSecretKey);
    _cache[resolved.id] = pair;
    final store = _store;
    if (store == null) {
      return _mask(resolved, missing);
    }
    if (_persisted[resolved.id] == pair) {
      return _scrubProfile(resolved);
    }
    try {
      await store.write(profileSecretAccount(resolved.id), _encodePair(pair));
      _persisted[resolved.id] = pair;
      _misses.remove(resolved.id);
      return _scrubProfile(resolved);
    } on SecretStoreException catch (error) {
      _persisted.remove(resolved.id);
      _warn('profile secret write failed for ${resolved.id}', error);
      return _mask(resolved, missing);
    }
  }

  /// A sentinel in a restored row stands for the secret this device already
  /// holds, or for none it can read; neither is a reason to drop the entry.
  Future<ProfileSecretBatch> persistAndScrubAll(List<Profile> profiles) async {
    final scrubbed = <Profile>[];
    final previousCache = {..._cache};
    final previousPersisted = {..._persisted};
    final previousWithheld = {..._withheld};
    final previousMisses = {..._misses};
    final changedStore = <int, String?>{};
    final store = _store;

    for (final raw in profiles) {
      final sentinel = hasProfileSecretSentinel(raw);
      final profile = _fill(raw, sentinel ? await _lookup(raw.id) : null);
      final missing = _withheldIn(profile);

      if (profile.url.isEmpty && profile.ageSecretKey.isEmpty) {
        if (missing != null) {
          scrubbed.add(raw);
          continue;
        }
        final hadPersisted = _persisted.containsKey(profile.id);
        _cache.remove(profile.id);
        _persisted.remove(profile.id);
        if (store != null && hadPersisted) {
          final (:readable, raw: previousRaw) = await _readRaw(profile.id);
          if (readable && await _deleteFromStore(profile.id)) {
            changedStore.putIfAbsent(profile.id, () => previousRaw);
          }
        }
        scrubbed.add(profile);
        continue;
      }

      if (_guardsUnreadEntry(profile)) {
        scrubbed.add(raw);
        continue;
      }
      final pair = (url: profile.url, ageSecretKey: profile.ageSecretKey);
      _cache[profile.id] = pair;
      if (store == null) {
        scrubbed.add(_mask(profile, missing));
        continue;
      }
      final (:readable, raw: previousRaw) = await _readRaw(profile.id);
      if (!readable) {
        _persisted.remove(profile.id);
        scrubbed.add(_mask(profile, missing));
        continue;
      }
      try {
        await store.write(profileSecretAccount(profile.id), _encodePair(pair));
        changedStore.putIfAbsent(profile.id, () => previousRaw);
        _persisted[profile.id] = pair;
        _misses.remove(profile.id);
        scrubbed.add(_scrubProfile(profile));
      } on SecretStoreException catch (error) {
        _persisted.remove(profile.id);
        _warn('profile restore secret write failed for ${profile.id}', error);
        scrubbed.add(_mask(profile, missing));
      }
    }

    Future<void> rollback() async {
      void putBack<T>(Map<int, T> target, Map<int, T> previous) => target
        ..clear()
        ..addAll(previous);
      putBack(_cache, previousCache);
      putBack(_persisted, previousPersisted);
      putBack(_withheld, previousWithheld);
      putBack(_misses, previousMisses);
      if (store == null) {
        return;
      }
      for (final MapEntry(:key, :value) in changedStore.entries) {
        try {
          if (value == null) {
            await store.delete(profileSecretAccount(key));
          } else {
            await store.write(profileSecretAccount(key), value);
          }
        } on SecretStoreException catch (error) {
          _warn('profile restore secret rollback failed for $key', error);
        }
      }
    }

    return ProfileSecretBatch(profiles: scrubbed, rollback: rollback);
  }

  /// Puts the secrets into a backup's copy of the database. A store that could
  /// not be read throws [ProfileSecretUnavailableException], since the archive
  /// would look complete and restore without its links; an entry that is gone
  /// leaves the sentinel, as no later backup could do better.
  Future<void> hydrateSnapshotDatabase(String snapshotPath) async {
    final snapshotDb = sqlite.sqlite3.open(snapshotPath);
    try {
      final rows = snapshotDb.select(
        'SELECT id, label, url, age_secret_key FROM profiles',
      );
      final updates = <(int, String, String?)>[];
      for (final row in rows) {
        final id = row['id'] as int;
        final url = row['url'] as String;
        final ageSecretKey = row['age_secret_key'] as String?;
        final urlSentinel = isProfileSecretSentinel(url);
        final ageSentinel = isProfileSecretSentinel(ageSecretKey ?? '');
        if (!urlSentinel && !ageSentinel) {
          continue;
        }
        final stored = await _lookup(
          id,
          again: _misses[id] != null && _misses[id] != _Miss.absent,
        );
        if (stored == null && _misses[id] != _Miss.absent) {
          throw ProfileSecretUnavailableException(row['label'] as String);
        }
        final storedUrl = stored?.url ?? '';
        final storedAge = stored?.ageSecretKey ?? '';
        updates.add((
          id,
          urlSentinel && storedUrl.isNotEmpty ? storedUrl : url,
          ageSentinel && storedAge.isNotEmpty ? storedAge : ageSecretKey,
        ));
      }
      if (updates.isEmpty) {
        return;
      }
      snapshotDb.execute('BEGIN IMMEDIATE');
      try {
        final stmt = snapshotDb.prepare(
          'UPDATE profiles SET url = ?, age_secret_key = ? WHERE id = ?',
        );
        try {
          for (final (id, url, ageSecretKey) in updates) {
            stmt.execute([url, ageSecretKey, id]);
          }
        } finally {
          stmt.close();
        }
        snapshotDb.execute('COMMIT');
      } catch (_) {
        snapshotDb.execute('ROLLBACK');
        rethrow;
      }
    } finally {
      snapshotDb.close();
    }
  }

  /// Puts every secret back into its row before an earlier release takes over:
  /// that release knows nothing of the store and would fetch the sentinel
  /// itself. Rows stay so until [concealSecrets] or the next start. Throws
  /// [ProfileSecretUnavailableException], with no row changed, when one cannot
  /// be read.
  Future<void> exposeSecrets(Database database) async {
    final filled = <Profile>[];
    for (final row in await database.profilesDao.query().get()) {
      if (!hasProfileSecretSentinel(row)) {
        continue;
      }
      final stored = await _lookup(
        row.id,
        again: _misses[row.id] != null && _misses[row.id] != _Miss.absent,
      );
      if (stored == null && _misses[row.id] != _Miss.absent) {
        throw ProfileSecretUnavailableException(row.label);
      }
      final profile = _fill(row, stored);
      filled.add(_mask(profile, _withheldIn(profile)));
    }
    await database.transaction(() async {
      for (final row in filled) {
        await _writeRow(
          database,
          row.id,
          url: row.url,
          ageSecretKey: row.ageSecretKey,
        );
      }
    });
    _exposed = true;
  }

  Future<void> concealSecrets(Database database) async {
    if (!_exposed) {
      return;
    }
    _exposed = false;
    await migrateAndHydrate(
      await database.profilesDao.query().get(),
      database: database,
    );
  }

  Future<void> delete(int profileId) async {
    _cache.remove(profileId);
    _persisted.remove(profileId);
    _withheld.remove(profileId);
    _misses.remove(profileId);
    if (_store == null) {
      return;
    }
    await _deleteFromStore(profileId);
  }

  Future<Profile> _hydrateRow(Profile row) async =>
      _fill(row, hasProfileSecretSentinel(row) ? await _lookup(row.id) : null);

  /// Puts [pair] where [row] holds the sentinel, and notes what stays empty.
  Profile _fill(Profile row, _SecretPair? pair) {
    if (!hasProfileSecretSentinel(row)) {
      _withheld.remove(row.id);
      if (row.url.isNotEmpty || row.ageSecretKey.isNotEmpty) {
        _cache[row.id] = (url: row.url, ageSecretKey: row.ageSecretKey);
      }
      return row;
    }
    final urlSentinel = isProfileSecretSentinel(row.url);
    final ageSentinel = isProfileSecretSentinel(row.ageSecretKey);
    final filled = row.copyWith(
      url: urlSentinel ? (pair?.url ?? '') : row.url,
      ageSecretKey: ageSentinel ? (pair?.ageSecretKey ?? '') : row.ageSecretKey,
    );
    final missing = (
      url: urlSentinel && filled.url.isEmpty,
      ageSecretKey: ageSentinel && filled.ageSecretKey.isEmpty,
    );
    if (missing.url || missing.ageSecretKey) {
      _withheld[row.id] = missing;
    } else {
      _withheld.remove(row.id);
    }
    return filled;
  }

  _Withheld? _withheldIn(Profile profile) {
    final withheld = _withheld[profile.id];
    if (withheld == null) {
      return null;
    }
    final missing = (
      url: withheld.url && profile.url.isEmpty,
      ageSecretKey: withheld.ageSecretKey && profile.ageSecretKey.isEmpty,
    );
    return missing.url || missing.ageSecretKey ? missing : null;
  }

  /// Writing the pair would replace an entry that is there but could not be
  /// read, and with it the field [profile] is missing.
  bool _guardsUnreadEntry(Profile profile) {
    final miss = _misses[profile.id];
    return _withheldIn(profile) != null && miss != null && miss != _Miss.absent;
  }

  Future<_SecretPair?> _lookup(int profileId, {bool again = false}) async {
    if (!again) {
      if (_cache[profileId] case final cached?) {
        return cached;
      }
      if (_misses.containsKey(profileId)) {
        return null;
      }
    }
    final store = _store;
    if (store == null) {
      _misses[profileId] = _Miss.absent;
      return null;
    }
    try {
      final pair = _decodePair(
        await store.read(profileSecretAccount(profileId)),
      );
      if (pair == null) {
        _misses[profileId] = _Miss.absent;
        return null;
      }
      _misses.remove(profileId);
      _cache[profileId] = pair;
      _persisted[profileId] = pair;
      return pair;
    } on SecretStoreException catch (error) {
      _misses[profileId] = error.declined ? _Miss.declined : _Miss.failed;
      _warn('profile secret read failed for $profileId', error);
      return null;
    }
  }

  Future<({bool readable, String? raw})> _readRaw(int profileId) async {
    try {
      return (
        readable: true,
        raw: await _store?.read(profileSecretAccount(profileId)),
      );
    } on SecretStoreException catch (error) {
      _warn('profile secret read failed for $profileId', error);
      return (readable: false, raw: null);
    }
  }

  Future<bool> _deleteFromStore(int profileId) async {
    final store = _store;
    if (store == null) {
      return false;
    }
    try {
      await store.delete(profileSecretAccount(profileId));
      return true;
    } on SecretStoreException catch (error) {
      _warn('profile secret delete failed for $profileId', error);
      return false;
    }
  }

  /// [profile] as its row holds it once the store has the rest.
  Profile _scrubProfile(Profile profile) => _mask(
    profile.copyWith(
      url: profile.url.isEmpty ? '' : profileSecretSentinel,
      ageSecretKey: profile.ageSecretKey.isEmpty ? '' : profileSecretSentinel,
    ),
    _withheldIn(profile),
  );

  static Profile _mask(Profile profile, _Withheld? missing) => missing == null
      ? profile
      : profile.copyWith(
          url: missing.url ? profileSecretSentinel : profile.url,
          ageSecretKey: missing.ageSecretKey
              ? profileSecretSentinel
              : profile.ageSecretKey,
        );

  static Future<void> _writeRow(
    Database database,
    int id, {
    required String url,
    required String ageSecretKey,
  }) async {
    await (database.update(
      database.profiles,
    )..where((t) => t.id.equals(id))).write(
      ProfilesCompanion(
        url: Value(url),
        ageSecretKey: Value(ageSecretKey.isEmpty ? null : ageSecretKey),
      ),
    );
  }

  static String _encodePair(_SecretPair pair) => jsonEncode({
    if (pair.url.isNotEmpty) 'url': pair.url,
    if (pair.ageSecretKey.isNotEmpty) 'ageSecretKey': pair.ageSecretKey,
  });

  static _SecretPair? _decodePair(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return null;
      }
      final rawUrl = decoded['url'];
      final rawAge = decoded['ageSecretKey'];
      final url = rawUrl is String && !isProfileSecretSentinel(rawUrl)
          ? rawUrl
          : '';
      final ageSecretKey = rawAge is String && !isProfileSecretSentinel(rawAge)
          ? rawAge
          : '';
      if (url.isEmpty && ageSecretKey.isEmpty) {
        return null;
      }
      return (url: url, ageSecretKey: ageSecretKey);
    } on FormatException {
      return null;
    }
  }

  static void _warn(String message, Object error) =>
      commonPrint.log('$message: $error', logLevel: LogLevel.warning);
}

final profileSecretsProvider = Provider<ProfileSecrets>((ref) {
  final store = Platform.environment.containsKey('FLUTTER_TEST')
      ? null
      : profilePlatformSecretStore();
  return ProfileSecrets(store: store);
});
