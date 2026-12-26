import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/software_name.dart';
import 'package:fl_clash/core/event.dart';
import 'package:fl_clash/database/usage.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/models/usage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'action.dart';
import 'app.dart';
import 'config.dart';
import 'core.dart';
import 'server_places.dart';
import 'state.dart';

part 'generated/usage.g.dart';

/// Keeps what the Core counts, while the setting is on. Its value counts the
/// times something was stored, for what reads the store to follow.
@Riverpod(keepAlive: true)
class UsageRecorder extends _$UsageRecorder with CoreEventListener {
  static const _storePace = Duration(seconds: 30);

  /// The Core holds what nobody took, so a hidden window asks seldom.
  static const _hiddenPace = Duration(minutes: 5);
  static const _lastTake = Duration(seconds: 1);

  final _counted = <UsageKey, UsageBytes>{};
  final _paths = <String, String>{};
  final _newPaths = <String, String>{};
  Future<void> _storing = Future.value();
  Timer? _storeTimer;
  Timer? _takeTimer;
  var _isWatching = false;
  int? _foldedOn;

  @override
  int build() => 0;

  bool get _isOn => ref.read(appSettingProvider).recordsUsage;

  bool get _isRunning =>
      ref.read(isStartProvider) &&
      ref.read(coreStatusProvider) == CoreStatus.connected;

  void watch() {
    if (_isWatching || !ref.read(coreHandlerProvider).isConcord) return;
    _isWatching = true;
    coreEventManager.addListener(this);
    ref.onDispose(() {
      coreEventManager.removeListener(this);
      _storeTimer?.cancel();
      _takeTimer?.cancel();
    });
    ref.listen(
      appSettingProvider.select((state) => state.recordsUsage),
      (_, isOn) => _follow(isOn),
      fireImmediately: true,
    );
    // The Core counts from the first take on, also under a hidden window.
    ref.listen(isStartProvider, (_, _) => unawaited(_take()));
  }

  void _follow(bool isOn) {
    _storeTimer?.cancel();
    _takeTimer?.cancel();
    if (!isOn) {
      unawaited(store());
      return;
    }
    ref.read(requestsProvider).list.forEach(onRequest);
    _storeTimer = Timer.periodic(_storePace, (_) => unawaited(store()));
    _takeTimer = Timer.periodic(_hiddenPace, (_) => unawaited(_take()));
    unawaited(_take());
  }

  Future<void> _take() async {
    if (_isOn && _isRunning) {
      await ref.read(commonActionProvider.notifier).updateTraffic();
    }
  }

  @override
  void onRequest(TrackerInfo connection) {
    if (!_isOn) return;
    final Metadata(:process, :processPath) = connection.metadata;
    if (process.isEmpty ||
        processPath.isEmpty ||
        _paths[process] == processPath) {
      return;
    }
    _paths[process] = processPath;
    _newPaths[process] = processPath;
  }

  @override
  void onUsage(List<UsageEntry> entries) {
    if (!_isOn) return;
    for (final entry in entries) {
      final bytes = (up: entry.up, down: entry.down);
      final key = (
        day: usageDayOf(entry.slot),
        hour: entry.slot.hour,
        app: entry.app,
        site: entry.site.toLowerCase(),
        node: entry.node,
      );
      _counted.update(key, (sum) => sum + bytes, ifAbsent: () => bytes);
    }
  }

  Future<void> store() => _storing = _storing.then((_) => _store());

  Future<void> _store() async {
    if (_counted.isEmpty) return;
    final counted = Map.of(_counted);
    final paths = Map.of(_newPaths);
    _counted.clear();
    _newPaths.clear();
    try {
      await usageDatabase.add(counted, paths: paths);
    } catch (error) {
      for (final MapEntry(:key, :value) in counted.entries) {
        _counted.update(key, (sum) => sum + value, ifAbsent: () => value);
      }
      _newPaths.addAll({...paths, ..._newPaths});
      commonPrint.log(
        'usage not stored: ${_reasonOf(error)}',
        logLevel: LogLevel.warning,
      );
      return;
    }
    if (ref.mounted) state++;
    await _fold();
  }

  Future<void> _fold() async {
    final now = DateTime.now();
    final today = usageDayOf(now);
    if (_foldedOn == today) return;
    _foldedOn = today;
    try {
      await usageDatabase.foldBefore(
        usageDayOf(
          DateTime(now.year, now.month, now.day - usageHourlyDays + 1),
        ),
      );
    } catch (error) {
      commonPrint.log(
        'old usage not folded: ${_reasonOf(error)}',
        logLevel: LogLevel.warning,
      );
    }
  }

  /// Takes and stores the last of a run, before the Core that holds it stops.
  Future<void> finish() async {
    if (!_isWatching || !_isOn) return;
    try {
      await _take().timeout(_lastTake);
      await store().timeout(_lastTake);
    } on TimeoutException {
      commonPrint.log('the last usage was not stored in time');
    }
  }

  Future<void> clear() async {
    await _storing;
    _counted.clear();
    _newPaths
      ..clear()
      ..addAll(_paths);
    await usageDatabase.clear();
    if (ref.mounted) state++;
  }
}

/// SQLite goes on with its statement and the sites in it, no part of a log.
String _reasonOf(Object error) => '$error'.split('\n').first;

/// One line of a list: every stored name it is made of came to [bytes].
typedef UsageLine = ({String name, UsageBytes bytes, String path});

/// The largest first; [isCut] where there are more than are listed.
typedef UsageLines = ({List<UsageLine> lines, bool isCut});

typedef UsageReport = ({
  UsageRange range,
  int? bar,
  UsageFilter filter,
  List<UsageBytes> bars,
  UsageBytes sum,
  Map<UsageDimension, UsageLines> lists,
  int? firstDay,
});

const _mostSites = 200;

/// All a page shows of [range], read together so that its parts agree.
@riverpod
Future<UsageReport> usageReport(
  Ref ref,
  UsageRange range,
  int? bar,
  UsageFilter filter,
  String search,
) async {
  ref.watch(usageRecorderProvider);
  final places = ref.watch(serverPlacesProvider);
  final names = await usageDatabase.names();
  final softwareOf = {
    for (final MapEntry(:key, :value) in names.apps.entries)
      key: softwareNameOf(key, value),
  };
  final serverOf = {
    for (final node in names.nodes) node: serverLabelOf(node, places),
  };
  final where = (
    apps: _namesUnder(softwareOf, filter.app),
    nodes: _namesUnder(serverOf, filter.server),
    site: filter.site,
  );
  final span = range.spanOf(bar);
  final query = SearchQuery(search);

  Future<UsageLines> gathered(
    UsageDimension dimension,
    Map<String, String> labels,
  ) async {
    final sums = <String, UsageBytes>{};
    final paths = <String, String>{};
    for (final (:name, :bytes) in await usageDatabase.ranking(
      dimension,
      span,
      where,
    )) {
      final label = labels[name] ?? name;
      if (!query.matches([label, name])) continue;
      sums.update(label, (sum) => sum + bytes, ifAbsent: () => bytes);
      if (dimension == UsageDimension.app && (paths[label] ?? '').isEmpty) {
        paths[label] = names.apps[name] ?? '';
      }
    }
    final lines = [
      for (final MapEntry(key: name, value: bytes) in sums.entries)
        (name: name, bytes: bytes, path: paths[name] ?? ''),
    ]..sort(_mostFirst);
    return (lines: lines, isCut: false);
  }

  Future<UsageLines> sites() async {
    final rows = await usageDatabase.ranking(
      UsageDimension.site,
      span,
      where,
      search: search,
      limit: _mostSites + 1,
    );
    return (
      lines: [
        for (final (:name, :bytes) in rows.take(_mostSites))
          (name: name, bytes: bytes, path: ''),
      ],
      isCut: rows.length > _mostSites,
    );
  }

  final (bars, firstDay, apps, servers, site) = await (
    usageDatabase.bars(range, where),
    usageDatabase.firstDay(),
    gathered(UsageDimension.app, softwareOf),
    gathered(UsageDimension.server, serverOf),
    sites(),
  ).wait;
  final shown = [
    for (var index = 0; index < range.barCount; index++) bars[index] ?? noUsage,
  ];
  return (
    range: range,
    bar: bar,
    filter: filter,
    bars: shown,
    sum: bar == null
        ? shown.fold(noUsage, (UsageBytes sum, bytes) => sum + bytes)
        : shown[bar],
    lists: {
      UsageDimension.app: apps,
      UsageDimension.server: servers,
      UsageDimension.site: site,
    },
    firstDay: firstDay,
  );
}

int _mostFirst(UsageLine a, UsageLine b) {
  if (a.name.isEmpty != b.name.isEmpty) return a.name.isEmpty ? 1 : -1;
  return b.bytes.total.compareTo(a.bytes.total);
}

/// Null for no filter. A name nothing is stored under lets nothing through.
List<String>? _namesUnder(Map<String, String> labels, String? label) =>
    label == null
    ? null
    : [
        for (final MapEntry(:key, :value) in labels.entries)
          if (value == label) key,
      ];

/// What the requests page is narrowed to, also from the usage page.
@Riverpod(keepAlive: true)
class RequestsFilter extends _$RequestsFilter {
  @override
  UsageFilter build() => const UsageFilter();

  void show(UsageFilter filter) => state = filter;
}
