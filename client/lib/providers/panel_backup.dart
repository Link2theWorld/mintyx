import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_backup.dart';
import 'package:fl_clash/common/panel_pairing_issue.dart';
import 'package:fl_clash/common/secret_store.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'generated/panel_backup.g.dart';

const _recheckConcurrency = 4;
const _recheckTimeout = Duration(seconds: 20);
final _serverId = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

@Riverpod(keepAlive: true)
PanelPairingsKdf panelPairingsKdf(Ref ref) => PanelPairingsKdf.standard;

/// Panel checks go through the core's mixed port while it runs, and a restored
/// port takes effect only after `SetupAction.updateConfigDebounce`.
@Riverpod(keepAlive: true)
Duration panelRestoreRetryDelay(Ref ref) => const Duration(seconds: 3);

/// Backs up and restores paired servers. A restore changes no server here, and
/// sets a server's secret only where the stored one is gone or turned away.
@Riverpod(keepAlive: true)
class PanelBackup extends _$PanelBackup {
  @override
  void build() {}

  Future<Map<String, String>> documents({BackupPassword? password}) async {
    final servers = await ref
        .read(panelServersProvider.notifier)
        .ensureLoaded();
    final store = ref.read(secretStoreProvider);
    final entries = <PanelBackupEntry>[];
    if (password != null && store != null) {
      for (final server in servers) {
        final secret = await store.read(server.id);
        if (secret != null && secret.isNotEmpty) {
          entries.add(PanelBackupEntry(server: server, secret: secret));
        }
      }
    }
    return buildPanelBackupDocuments(
      servers: servers,
      entries: entries,
      password: password,
      kdf: ref.read(panelPairingsKdfProvider),
    );
  }

  Future<PanelBackupContents> read(String stagingDirPath) async {
    if (ref.read(secretStoreProvider) == null) {
      return PanelBackupContents.empty;
    }
    try {
      return await readPanelBackup(stagingDirPath);
    } catch (e) {
      _warn('panel backup unreadable', e);
      return const PanelBackupContents(
        notices: {PanelRestoreNotice.unreadable},
      );
    }
  }

  Future<PanelRestoreReport> restore(
    PanelBackupContents contents,
    List<PanelBackupEntry> entries,
  ) async {
    final store = ref.read(secretStoreProvider);
    final candidates = _candidates(contents.servers, entries);
    if (store == null || candidates.isEmpty) {
      return PanelRestoreReport(notices: contents.notices);
    }
    final notifier = ref.read(panelServersProvider.notifier);
    final local = await notifier.ensureLoaded();
    final byId = {for (final server in local) server.id: server};
    final byEndpoint = <String, PanelServer>{};
    for (final server in local) {
      byEndpoint.putIfAbsent(_endpoint(server), () => server);
    }
    final usedIds = {
      ...byId.keys,
      ...await preferences.getUnreadPanelServerIds(),
    };
    final matched = <String>{};
    final offers = <String, _Candidate>{};
    final addedEndpoints = <String>{};
    final additions = <_Candidate>[];
    for (final candidate in candidates) {
      final endpoint = _endpoint(candidate.server);
      if (byId[candidate.server.id] ?? byEndpoint[endpoint] case final mine?) {
        matched.add(mine.id);
        if (candidate.secret != null && _endpoint(mine) == endpoint) {
          offers.putIfAbsent(mine.id, () => _Candidate(mine, candidate.secret));
        }
        continue;
      }
      if (!addedEndpoints.add(endpoint)) {
        continue;
      }
      final id = candidate.server.id;
      additions.add(
        _Candidate(
          _serverId.hasMatch(id) && usedIds.add(id)
              ? candidate.server
              : candidate.server.copyWith(id: _freshId(usedIds)),
          candidate.secret,
        ),
      );
    }
    final checks = _Checks(_SecretChanges(store));
    for (final offer in offers.values) {
      final secret = offer.secret!;
      switch (await checks.changes.offer(offer.server, secret)) {
        case _Offer.filled:
          checks.refilled.add(offer.server);
        case _Offer.failed:
          checks.unfilled.add(offer.server);
        case _Offer.differs:
          checks.contested[offer.server] = secret;
        case _Offer.same:
          break;
      }
    }
    for (final addition in additions) {
      checks.added.add(
        await checks.changes.place(addition.server, addition.secret, usedIds),
      );
    }
    if (checks.added.isNotEmpty) {
      try {
        await notifier.addAll(checks.added);
      } catch (e) {
        _warn('panel restore not saved', e);
        await checks.changes.undo();
        return PanelRestoreReport(
          kept: matched.length,
          notices: {...contents.notices, PanelRestoreNotice.saveFailed},
        );
      }
    }
    return _recheck(checks, matched: matched.length, notices: contents.notices);
  }

  /// A sealed record is authenticated, so it wins over the listed one.
  List<_Candidate> _candidates(
    List<PanelServer> servers,
    List<PanelBackupEntry> entries,
  ) {
    final sealed = <String, PanelBackupEntry>{};
    for (final entry in entries) {
      sealed.putIfAbsent(entry.server.id, () => entry);
    }
    final candidates = <_Candidate>[];
    for (final server in servers) {
      final entry = sealed.remove(server.id);
      candidates.add(
        entry == null
            ? _Candidate(server, null)
            : _Candidate(entry.server, entry.secret),
      );
    }
    for (final entry in sealed.values) {
      candidates.add(_Candidate(entry.server, entry.secret));
    }
    return candidates;
  }

  Future<PanelRestoreReport> _recheck(
    _Checks checks, {
    required int matched,
    required Set<PanelRestoreNotice> notices,
  }) async {
    final servers = [
      ...checks.refilled,
      ...checks.added,
      ...checks.unfilled,
      ...checks.contested.keys,
    ];
    final failures = await _checkReachable(servers);
    final replaced = await _replaceTurnedAway(checks, {
      for (final (index, server) in servers.indexed)
        if (checks.contested.containsKey(server) &&
            _sealedMayHelp(failures[index]))
          server,
    });
    final working = <PanelServer>[];
    final needsPairing = <PanelNeedsPairing>[];
    final unreachable = <PanelServer>[];
    for (final (index, server) in servers.indexed) {
      final failure = replaced.contains(server) ? null : failures[index];
      if (failure == null) {
        if (replaced.contains(server) || !checks.isLocal(server)) {
          working.add(server);
        }
      } else if (panelPairingIssueOf(failure) case final issue?) {
        needsPairing.add((server: server, issue: issue));
      } else {
        unreachable.add(server);
      }
    }
    return PanelRestoreReport(
      added: checks.added.length,
      refilled: checks.refilled.length,
      replaced: replaced.length,
      kept: matched - checks.refilled.length - replaced.length,
      working: working,
      needsPairing: needsPairing,
      unreachable: unreachable,
      notices: notices,
    );
  }

  /// A server that could not be reached is tried once more, since the first
  /// check can run before the core takes the restored settings.
  Future<List<Object?>> _checkReachable(List<PanelServer> servers) async {
    final clock = Stopwatch()..start();
    final failures = await _checkAll(servers);
    final again = [
      for (final (index, failure) in failures.indexed)
        if (failure != null && panelPairingIssueOf(failure) == null) index,
    ];
    if (again.isEmpty) {
      return failures;
    }
    final wait = ref.read(panelRestoreRetryDelayProvider) - clock.elapsed;
    if (wait > Duration.zero) {
      await Future<void>.delayed(wait);
    }
    final retried = await _checkAll([for (final i in again) servers[i]]);
    for (final (index, failure) in retried.indexed) {
      failures[again[index]] = failure;
    }
    return failures;
  }

  Future<Set<PanelServer>> _replaceTurnedAway(
    _Checks checks,
    Set<PanelServer> turnedAway,
  ) async {
    final tried = <PanelServer>[];
    for (final server in turnedAway) {
      if (await checks.changes.replace(server, checks.contested[server]!)) {
        tried.add(server);
      }
    }
    final failures = await _checkAll(tried);
    final refused = [
      for (final (index, server) in tried.indexed)
        if (failures[index] != null) server,
    ];
    await checks.changes.undo([for (final server in refused) server.id]);
    refused.forEach(_forget);
    return {...tried}..removeAll(refused);
  }

  Future<List<Object?>> _checkAll(List<PanelServer> servers) {
    servers.forEach(_forget);
    final pool = TaskPool(_recheckConcurrency);
    return Future.wait([
      for (final server in servers) pool.run(() => _check(server.id)),
    ]);
  }

  void _forget(PanelServer server) {
    ref
      ..invalidate(panelApiProvider(server.id))
      ..invalidate(panelOverviewProvider(server.id))
      ..invalidate(panelLineListProvider(server.id))
      ..invalidate(panelVisitorsProvider(server.id));
  }

  Future<Object?> _check(String id) async {
    try {
      await _status(id).timeout(_recheckTimeout);
      return null;
    } catch (e) {
      return e;
    }
  }

  Future<void> _status(String id) async {
    final api = await ref.read(panelApiProvider(id).future);
    await api.status();
  }
}

bool _sealedMayHelp(Object? failure) =>
    failure != null &&
    switch (panelPairingIssueOf(failure)) {
      PanelPairingIssue.missing || PanelPairingIssue.rejected => true,
      PanelPairingIssue.hostKeyChanged || null => false,
    };

final class _Candidate {
  const _Candidate(this.server, this.secret);

  final PanelServer server;
  final String? secret;

  @override
  String toString() => '_Candidate(${server.id})';
}

final class _Checks {
  _Checks(this.changes);

  final _SecretChanges changes;
  final added = <PanelServer>[];
  final refilled = <PanelServer>[];
  final unfilled = <PanelServer>[];
  final contested = <PanelServer, String>{};

  bool isLocal(PanelServer server) =>
      unfilled.contains(server) || contested.containsKey(server);
}

enum _Offer { same, differs, filled, failed }

final class _SecretChanges {
  _SecretChanges(this._store);

  final SecretStore _store;
  final _previous = <String, String?>{};

  Future<_Offer> offer(PanelServer server, String secret) async {
    try {
      final previous = await _store.read(server.id);
      if (PanelSecrets.decode(previous) != null) {
        return previous == secret ? _Offer.same : _Offer.differs;
      }
      await _write(server.id, secret, previous);
      return _Offer.filled;
    } on Exception catch (e) {
      _warn('panel restore secret not stored', e);
      return _Offer.failed;
    }
  }

  Future<bool> replace(PanelServer server, String secret) async {
    try {
      await _write(server.id, secret, await _store.read(server.id));
      return true;
    } on Exception catch (e) {
      _warn('panel restore secret not stored', e);
      return false;
    }
  }

  /// A listed record is unauthenticated, so nothing left under its id may pair
  /// with it; a store that keeps such an entry moves the server to a fresh id.
  Future<PanelServer> place(
    PanelServer server,
    String? secret,
    Set<String> usedIds,
  ) async {
    var placed = server;
    try {
      final previous = await _store.read(server.id);
      if (previous != null) {
        await _store.delete(server.id);
      }
      _previous.putIfAbsent(server.id, () => previous);
    } on Exception catch (e) {
      _warn('panel restore old secret not cleared', e);
      placed = server.copyWith(id: _freshId(usedIds));
      _previous.putIfAbsent(placed.id, () => null);
    }
    if (secret != null) {
      try {
        await _store.write(placed.id, secret);
      } on Exception catch (e) {
        _warn('panel restore secret not stored', e);
      }
    }
    return placed;
  }

  Future<void> _write(String id, String secret, String? previous) async {
    _previous.putIfAbsent(id, () => previous);
    await _store.write(id, secret);
  }

  Future<void> undo([Iterable<String>? ids]) async {
    for (final id in [...ids ?? _previous.keys]) {
      if (!_previous.containsKey(id)) {
        continue;
      }
      final previous = _previous.remove(id);
      try {
        if (previous == null) {
          await _store.delete(id);
        } else {
          await _store.write(id, previous);
        }
      } on Exception catch (e) {
        _warn('panel restore secret rollback failed', e);
      }
    }
  }
}

void _warn(String message, Object error) => commonPrint.log(
  '$message: ${compactError(error)}',
  logLevel: LogLevel.warning,
);

String _endpoint(PanelServer server) => server.isSsh
    ? 'ssh ${server.sshHost.toLowerCase()} ${server.sshPort}'
    : 'direct ${normalizePanelUrl(server.url) ?? server.url}';

String _freshId(Set<String> used) {
  while (true) {
    final id = uniqueId;
    if (used.add(id)) {
      return id;
    }
  }
}
