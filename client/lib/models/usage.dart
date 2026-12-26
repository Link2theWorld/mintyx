import 'package:fl_clash/enum/enum.dart';
import 'package:flutter/foundation.dart';

enum UsageDimension { app, server, site }

/// What one process moved to one site through one node in a quarter hour.
@immutable
class UsageEntry {
  const UsageEntry({
    required this.slot,
    required this.app,
    required this.site,
    required this.node,
    required this.up,
    required this.down,
  });

  factory UsageEntry.fromJson(Map<Object?, Object?> json) => UsageEntry(
    slot: DateTime.fromMillisecondsSinceEpoch((json['slot'] as num).toInt()),
    app: json['app'] as String? ?? '',
    site: json['domain'] as String? ?? '',
    node: json['direct'] == true ? 'DIRECT' : json['node'] as String? ?? '',
    up: (json['up'] as num? ?? 0).toInt(),
    down: (json['down'] as num? ?? 0).toInt(),
  );

  final DateTime slot;
  final String app;
  final String site;
  final String node;
  final int up;
  final int down;
}

typedef UsageBytes = ({int up, int down});

const noUsage = (up: 0, down: 0);

extension UsageBytesExt on UsageBytes {
  int get total => up + down;

  UsageBytes operator +(UsageBytes other) =>
      (up: up + other.up, down: down + other.down);
}

typedef UsageRank = ({String name, UsageBytes bytes});

/// A calendar day as `yyyymmdd`.
int usageDayOf(DateTime time) =>
    time.year * 10000 + time.month * 100 + time.day;

/// Whole days, or one [hour] of a single day.
typedef UsageSpan = ({int from, int to, int? hour});

/// The day, week, month or year [offset] periods before the one of today, and
/// the bars it is drawn as.
@immutable
class UsageRange {
  const UsageRange._(this.period, this.offset, this.first, this.last);

  /// Built from calendar fields, so a daylight saving day does not shift it.
  factory UsageRange(UsagePeriod period, int offset, DateTime today) {
    final DateTime(:year, :month, :day, :weekday) = today;
    final (first, last) = switch (period) {
      UsagePeriod.day => (
        DateTime(year, month, day - offset),
        DateTime(year, month, day - offset),
      ),
      UsagePeriod.week => (
        DateTime(year, month, day - weekday + 1 - 7 * offset),
        DateTime(year, month, day - weekday + 7 - 7 * offset),
      ),
      UsagePeriod.month => (
        DateTime(year, month - offset),
        DateTime(year, month - offset + 1, 0),
      ),
      UsagePeriod.year => (
        DateTime(year - offset),
        DateTime(year - offset, 12, 31),
      ),
    };
    return UsageRange._(period, offset, first, last);
  }

  final UsagePeriod period;
  final int offset;
  final DateTime first;
  final DateTime last;

  int get barCount => switch (period) {
    UsagePeriod.day => 24,
    UsagePeriod.week => 7,
    UsagePeriod.month => last.day,
    UsagePeriod.year => 12,
  };

  DateTime startOf(int bar) => switch (period) {
    UsagePeriod.day => DateTime(first.year, first.month, first.day, bar),
    UsagePeriod.week ||
    UsagePeriod.month => DateTime(first.year, first.month, first.day + bar),
    UsagePeriod.year => DateTime(first.year, first.month + bar),
  };

  UsageSpan spanOf(int? bar) {
    if (bar == null) {
      return (from: usageDayOf(first), to: usageDayOf(last), hour: null);
    }
    final start = startOf(bar);
    final day = usageDayOf(start);
    return switch (period) {
      UsagePeriod.day => (from: day, to: day, hour: bar),
      UsagePeriod.week || UsagePeriod.month => (from: day, to: day, hour: null),
      UsagePeriod.year => (
        from: day,
        to: usageDayOf(DateTime(start.year, start.month + 1, 0)),
        hour: null,
      ),
    };
  }

  @override
  bool operator ==(Object other) =>
      other is UsageRange && other.period == period && other.first == first;

  @override
  int get hashCode => Object.hash(period, first);
}

/// At most one software, one server and one site to look at, each by the name
/// it is shown under.
@immutable
class UsageFilter {
  const UsageFilter({this.app, this.server, this.site});

  final String? app;
  final String? server;
  final String? site;

  bool get isEmpty => app == null && server == null && site == null;

  String? operator [](UsageDimension dimension) => switch (dimension) {
    UsageDimension.app => app,
    UsageDimension.server => server,
    UsageDimension.site => site,
  };

  UsageFilter having(UsageDimension dimension, String? name) => UsageFilter(
    app: dimension == UsageDimension.app ? name : app,
    server: dimension == UsageDimension.server ? name : server,
    site: dimension == UsageDimension.site ? name : site,
  );

  @override
  bool operator ==(Object other) =>
      other is UsageFilter &&
      other.app == app &&
      other.server == server &&
      other.site == site;

  @override
  int get hashCode => Object.hash(app, server, site);
}
