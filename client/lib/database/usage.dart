import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/usage.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

part 'generated/usage.g.dart';

/// Days whose hours are kept, a month and the days a week may reach past it.
const usageHourlyDays = 35;

const _sitesPerOldDay = 300;
const _wholeDay = -1;

typedef UsageKey = ({int day, int hour, String app, String site, String node});

/// The processes, each with where it was last seen, and nodes ever counted.
typedef UsageNames = ({Map<String, String> apps, List<String> nodes});

/// The stored names a filter stands for; null lets everything through.
typedef UsageWhere = ({List<String>? apps, List<String>? nodes, String? site});

class UsageRecords extends Table {
  IntColumn get day => integer()();
  IntColumn get hour => integer()();
  TextColumn get app => text()();
  TextColumn get site => text()();
  TextColumn get node => text()();
  IntColumn get up => integer()();
  IntColumn get down => integer()();

  @override
  Set<Column> get primaryKey => {day, hour, app, site, node};

  @override
  bool get withoutRowId => true;
}

class UsageProcesses extends Table {
  TextColumn get name => text()();
  TextColumn get path => text()();

  @override
  Set<Column> get primaryKey => {name};
}

class UsageNodes extends Table {
  TextColumn get name => text()();

  @override
  Set<Column> get primaryKey => {name};
}

/// A file of its own, so a backup carries no browsing history and damage here
/// never reaches the user's servers.
@DriftDatabase(tables: [UsageRecords, UsageProcesses, UsageNodes])
class UsageDatabase extends _$UsageDatabase {
  UsageDatabase([QueryExecutor? executor])
    : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 1;

  static LazyDatabase _openConnection() => LazyDatabase(
    () async => NativeDatabase.createInBackground(
      File(await appPath.usageDatabasePath),
      setup: (raw) {
        raw.execute('PRAGMA journal_mode = WAL');
        raw.execute('PRAGMA busy_timeout = 5000');
        raw.execute('PRAGMA secure_delete = ON');
      },
    ),
  );

  Future<void> add(
    Map<UsageKey, UsageBytes> counted, {
    Map<String, String> paths = const {},
  }) => batch((batch) {
    for (final MapEntry(:key, :value) in counted.entries) {
      batch.customStatement(
        'INSERT INTO usage_records (day, hour, app, site, node, up, down) '
        'VALUES (?, ?, ?, ?, ?, ?, ?) '
        'ON CONFLICT (day, hour, app, site, node) '
        'DO UPDATE SET up = up + excluded.up, down = down + excluded.down',
        [key.day, key.hour, key.app, key.site, key.node, value.up, value.down],
      );
    }
    for (final app in {for (final key in counted.keys) key.app}) {
      batch.customStatement(
        "INSERT OR IGNORE INTO usage_processes (name, path) VALUES (?, '')",
        [app],
      );
    }
    for (final node in {for (final key in counted.keys) key.node}) {
      batch.customStatement(
        'INSERT OR IGNORE INTO usage_nodes (name) VALUES (?)',
        [node],
      );
    }
    for (final MapEntry(key: app, value: path) in paths.entries) {
      batch.customStatement(
        'INSERT INTO usage_processes (name, path) VALUES (?, ?) '
        'ON CONFLICT (name) DO UPDATE SET path = excluded.path',
        [app, path],
      );
    }
  });

  Future<UsageNames> names() async => (
    apps: {
      for (final row in await select(usageProcesses).get()) row.name: row.path,
    },
    nodes: [for (final row in await select(usageNodes).get()) row.name],
  );

  Future<int?> firstDay() async => (await customSelect(
    'SELECT MIN(day) AS day FROM usage_records',
  ).getSingle()).read<int?>('day');

  /// The bytes under each bar of [range] that has any.
  Future<Map<int, UsageBytes>> bars(UsageRange range, UsageWhere where) async {
    final (:from, :to, hour: _) = range.spanOf(null);
    final key = switch (range.period) {
      UsagePeriod.day => 'hour',
      UsagePeriod.week || UsagePeriod.month => 'day',
      UsagePeriod.year => 'day / 100 % 100 - 1',
    };
    final filter = _Filter((from: from, to: to, hour: null), where);
    final rows = await customSelect(
      'SELECT $key AS bar, SUM(up) AS up, SUM(down) AS down '
      'FROM usage_records WHERE ${filter.sql} GROUP BY bar',
      variables: filter.variables,
    ).get();
    final days = {
      for (var bar = 0; bar < range.barCount; bar++)
        usageDayOf(range.startOf(bar)): bar,
    };
    final byDay =
        range.period == UsagePeriod.week || range.period == UsagePeriod.month;
    return {
      for (final row in rows)
        if (byDay ? days[row.read<int>('bar')] : row.read<int>('bar')
            case final bar? when bar >= 0)
          bar: (up: row.read<int>('up'), down: row.read<int>('down')),
    };
  }

  /// Most first, by the stored names; [search] is looked for in them.
  Future<List<UsageRank>> ranking(
    UsageDimension dimension,
    UsageSpan span,
    UsageWhere where, {
    String search = '',
    int? limit,
  }) async {
    final column = _columnOf(dimension);
    final filter = _Filter(span, where, column: column, search: search);
    final rows = await customSelect(
      'SELECT $column AS name, SUM(up) AS up, SUM(down) AS down '
      'FROM usage_records WHERE ${filter.sql} GROUP BY $column '
      "ORDER BY $column = '', SUM(up) + SUM(down) DESC, $column "
      '${limit == null ? '' : 'LIMIT $limit'}',
      variables: filter.variables,
    ).get();
    return [
      for (final row in rows)
        (
          name: row.read<String>('name'),
          bytes: (up: row.read<int>('up'), down: row.read<int>('down')),
        ),
    ];
  }

  /// Leaves a day that is over [usageHourlyDays] old its sums alone, of its
  /// largest sites by name and the rest together.
  Future<void> foldBefore(int day, {int sites = _sitesPerOldDay}) =>
      transaction(() async {
        final days = await customSelect(
          'SELECT DISTINCT day FROM usage_records '
          'WHERE day < ? AND hour > $_wholeDay',
          variables: [Variable(day)],
        ).get();
        for (final row in days) {
          final variables = [Variable(row.read<int>('day')), Variable(sites)];
          await customInsert(
            'WITH kept AS (SELECT site FROM usage_records WHERE day = ?1 '
            'GROUP BY site ORDER BY SUM(up) + SUM(down) DESC LIMIT ?2) '
            'INSERT INTO usage_records (day, hour, app, site, node, up, down) '
            'SELECT day, $_wholeDay, app, '
            "CASE WHEN site IN (SELECT site FROM kept) THEN site ELSE '' END, "
            'node, SUM(up), SUM(down) FROM usage_records '
            'WHERE day = ?1 AND hour > $_wholeDay GROUP BY 1, 2, 3, 4, 5 '
            'ON CONFLICT (day, hour, app, site, node) '
            'DO UPDATE SET up = up + excluded.up, down = down + excluded.down',
            variables: variables,
          );
          await customUpdate(
            'DELETE FROM usage_records WHERE day = ?1 AND hour > $_wholeDay',
            variables: [variables.first],
          );
        }
      });

  Future<void> clear() async {
    await transaction(() async {
      await delete(usageRecords).go();
      await delete(usageProcesses).go();
      await delete(usageNodes).go();
    });
    await customStatement('VACUUM');
  }

  static String _columnOf(UsageDimension dimension) => switch (dimension) {
    UsageDimension.app => 'app',
    UsageDimension.server => 'node',
    UsageDimension.site => 'site',
  };
}

class _Filter {
  _Filter(
    UsageSpan span,
    UsageWhere where, {
    String column = '',
    String search = '',
  }) {
    _having('day BETWEEN ? AND ?', [span.from, span.to]);
    if (span.hour case final hour?) _having('hour = ?', [hour]);
    if (where.apps case final apps?) _among('app', apps);
    if (where.nodes case final nodes?) _among('node', nodes);
    if (where.site case final site?) _having('site = ?', [site]);
    for (final term in SearchQuery(search).terms) {
      final literal = term.replaceAllMapped(
        _wildcard,
        (match) => '\\${match[0]}',
      );
      _having("$column LIKE ? ESCAPE '\\'", ['%$literal%']);
    }
  }

  static final _wildcard = RegExp(r'[\\%_]');

  final _parts = <String>[];
  final variables = <Variable>[];

  String get sql => _parts.join(' AND ');

  void _having(String part, List<Object> values) {
    _parts.add(part);
    variables.addAll(values.map(Variable.new));
  }

  void _among(String column, List<String> names) => _having(
    '$column IN (${List.filled(names.length, '?').join(', ')})',
    names,
  );
}

UsageDatabase _usageDatabase = UsageDatabase();

UsageDatabase get usageDatabase => _usageDatabase;

@visibleForTesting
set usageDatabase(UsageDatabase value) => _usageDatabase = value;
