import 'package:drift/native.dart';
import 'package:fl_clash/database/usage.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/usage.dart';
import 'package:flutter_test/flutter_test.dart';

const UsageWhere _everything = (apps: null, nodes: null, site: null);
const _day = 20261226;

UsageKey _key({
  int day = _day,
  int hour = 9,
  String app = 'chrome',
  String site = 'example.com',
  String node = 'Tokyo',
}) => (day: day, hour: hour, app: app, site: site, node: node);

void main() {
  late UsageDatabase database;
  final today = DateTime(2026, 12, 26);

  setUp(() => database = UsageDatabase(NativeDatabase.memory()));
  tearDown(() => database.close());

  Future<Map<String, int>> ranked(
    UsageDimension dimension, {
    UsageWhere where = _everything,
    String search = '',
    UsagePeriod period = UsagePeriod.week,
    int? bar,
  }) async => {
    for (final (:name, :bytes) in await database.ranking(
      dimension,
      UsageRange(period, 0, today).spanOf(bar),
      where,
      search: search,
    ))
      name: bytes.total,
  };

  test('what is counted again under one key is added to it', () async {
    await database.add({_key(): (up: 1, down: 10)}, paths: {'chrome': '/old'});
    await database.add({_key(): (up: 2, down: 20)}, paths: {'chrome': '/new'});
    final bars = await database.bars(
      UsageRange(UsagePeriod.day, 0, today),
      _everything,
    );
    expect(bars, {9: (up: 3, down: 30)});
    final names = await database.names();
    expect(names.apps, {'chrome': '/new'});
    expect(names.nodes, ['Tokyo']);
    expect(await database.firstDay(), _day);
  });

  test('each period draws its own bars and leaves other days out', () async {
    await database.add({
      _key(): (up: 0, down: 1),
      _key(hour: 10): (up: 0, down: 2),
      _key(day: 20261221): (up: 0, down: 4),
      _key(day: 20261201): (up: 0, down: 8),
      _key(day: 20260115): (up: 0, down: 16),
      _key(day: 20251231): (up: 0, down: 32),
    });
    for (final (period, expected) in [
      (UsagePeriod.day, {9: 1, 10: 2}),
      (UsagePeriod.week, {0: 4, 5: 3}),
      (UsagePeriod.month, {0: 8, 20: 4, 25: 3}),
      (UsagePeriod.year, {0: 16, 11: 15}),
    ]) {
      final bars = await database.bars(
        UsageRange(period, 0, today),
        _everything,
      );
      expect(
        {for (final MapEntry(:key, :value) in bars.entries) key: value.total},
        expected,
        reason: '$period',
      );
    }
  });

  test('ranks most first within a software, a server or a site', () async {
    await database.add({
      _key(): (up: 0, down: 5),
      _key(app: 'curl', site: 'a_b.com', node: 'DIRECT'): (up: 0, down: 9),
      _key(app: 'curl', site: ''): (up: 0, down: 100),
    });
    expect((await ranked(UsageDimension.app)).keys, ['curl', 'chrome']);
    expect((await ranked(UsageDimension.site)).keys, [
      'a_b.com',
      'example.com',
      '',
    ], reason: 'the unnamed go last');
    expect(
      await ranked(
        UsageDimension.site,
        where: (apps: ['chrome'], nodes: ['Tokyo'], site: null),
      ),
      {'example.com': 5},
    );
    expect(
      await ranked(
        UsageDimension.app,
        where: (apps: null, nodes: null, site: 'a_b.com'),
      ),
      {'curl': 9},
    );
    expect(
      await ranked(
        UsageDimension.app,
        where: (apps: [], nodes: null, site: null),
      ),
      isEmpty,
    );
  });

  test('a search takes its wildcards literally', () async {
    await database.add({
      _key(site: 'a_b.com'): (up: 0, down: 1),
      _key(site: 'axb.com'): (up: 0, down: 1),
    });
    expect((await ranked(UsageDimension.site, search: 'a_b')).keys, [
      'a_b.com',
    ]);
    expect(await ranked(UsageDimension.site, search: '%'), isEmpty);
  });

  test('an old day keeps its sums and its largest sites alone', () async {
    const old = 20261101;
    await database.add({
      _key(day: old, hour: 1, site: 'big.com'): (up: 1, down: 100),
      _key(day: old, hour: 2, site: 'big.com'): (up: 1, down: 100),
      _key(day: old, hour: 2, site: 'small.com'): (up: 0, down: 3),
      _key(day: old, hour: 3, site: 'tiny.com'): (up: 0, down: 2),
      _key(): (up: 0, down: 7),
    });
    for (var times = 0; times < 2; times++) {
      await database.foldBefore(_day, sites: 1);
      expect(await ranked(UsageDimension.site, period: UsagePeriod.year), {
        'big.com': 202,
        'example.com': 7,
        '': 5,
      });
    }
    await database.add({
      _key(day: old, hour: 4, site: 'big.com'): (up: 0, down: 1),
    });
    await database.foldBefore(_day, sites: 1);
    expect(
      (await ranked(UsageDimension.site, period: UsagePeriod.year))['big.com'],
      203,
    );
    final folded = UsageRange(UsagePeriod.day, 0, DateTime(2026, 11));
    expect(await database.bars(folded, _everything), isEmpty);
    expect(await ranked(UsageDimension.site, period: UsagePeriod.day, bar: 9), {
      'example.com': 7,
    });
  });

  test('clearing leaves nothing behind', () async {
    await database.add({_key(): (up: 1, down: 1)}, paths: {'chrome': '/a'});
    await database.clear();
    final names = await database.names();
    expect([...names.apps.keys, ...names.nodes], isEmpty);
    expect(await database.firstDay(), isNull);
  });
}
