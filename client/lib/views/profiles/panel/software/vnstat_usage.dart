import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart';

const _gigabyte = 1 << 30;
const _keptDays = 30;

/// Too short a while to foresee the rest of the month from.
const _leastSpan = Duration(days: 1);

enum PanelNicKind { internet, docker, tunnel, virtual, other }

final _nicKinds = [
  (RegExp(r'^(docker|br-[0-9a-f]{6,}|veth)'), PanelNicKind.docker),
  (
    RegExp(
      r'^(tun|tap|wg|warp|cloudflarewarp|tailscale|zt|ppp|sit|gre|ip6tnl)',
    ),
    PanelNicKind.tunnel,
  ),
  (RegExp(r'^(virbr|vmbr|vnet|lxc|lxd|incus)'), PanelNicKind.virtual),
  (RegExp(r'^(eth|en[ospx]|venet|wl|bond|br\d)'), PanelNicKind.internet),
];

PanelNicKind panelNicKind(String name) {
  final lower = name.toLowerCase();
  return _nicKinds.firstWhereOrNull((kind) => kind.$1.hasMatch(lower))?.$2 ??
      PanelNicKind.other;
}

typedef PanelTrafficPeriod = ({DateTime start, DateTime end});

/// What the server's provider sells a month, as the user entered it.
@immutable
class PanelTrafficPlan {
  const PanelTrafficPlan({
    required this.limitGb,
    this.resetDay = 1,
    this.uploadOnly = false,
  });

  static PanelTrafficPlan? fromJson(Map<String, Object?>? json) =>
      switch (json) {
        {'limitGb': final num limitGb, 'resetDay': final int resetDay}
            when limitGb > 0 && resetDay >= 1 && resetDay <= 31 =>
          PanelTrafficPlan(
            limitGb: limitGb.toDouble(),
            resetDay: resetDay,
            uploadOnly: json['uploadOnly'] == true,
          ),
        _ => null,
      };

  final double limitGb;

  /// A month shorter than this resets on its last day.
  final int resetDay;
  final bool uploadOnly;

  Map<String, Object?> toJson() => {
    'limitGb': limitGb,
    'resetDay': resetDay,
    'uploadOnly': uploadOnly,
  };

  int get limitBytes => (limitGb * _gigabyte).round();

  DateTime _resetIn(int year, int month) => DateTime.utc(
    year,
    month,
    math.min(resetDay, DateTime.utc(year, month + 1, 0).day),
  );

  PanelTrafficPeriod periodAt(DateTime now) {
    final reset = _resetIn(now.year, now.month);
    return reset.isAfter(now)
        ? (start: _resetIn(now.year, now.month - 1), end: reset)
        : (start: reset, end: _resetIn(now.year, now.month + 1));
  }
}

/// How a plan stands: [runsOut] is when it is used up at the present pace, if
/// that comes before [resetsAt]; [since] is when counting began, if only
/// after the period did; [guessed] is whether [used] has a day in it that the
/// server no longer lists.
typedef PanelTrafficPlanUse = ({
  int used,
  bool guessed,
  int limit,
  DateTime resetsAt,
  DateTime? runsOut,
  DateTime? since,
});

typedef PanelTrafficBar = ({DateTime at, int rx, int tx});

DateTime _hourOf(DateTime at) =>
    DateTime.utc(at.year, at.month, at.day, at.hour);

DateTime _dayOf(DateTime at) => DateTime.utc(at.year, at.month, at.day);

DateTime _monthOf(DateTime at) => DateTime.utc(at.year, at.month);

/// What one network interface carried. Every time is as the server's own
/// clock shows it, written as UTC.
class PanelTraffic {
  PanelTraffic(this.source, DateTime now) : now = _serverNow(source, now);

  final PanelTrafficInterface source;
  final DateTime now;

  static DateTime _serverNow(PanelTrafficInterface source, DateTime now) {
    final latest =
        source.hours.lastOrNull ??
        source.days.lastOrNull ??
        source.months.lastOrNull;
    if (latest == null) {
      return now.toUtc();
    }
    final here = now.toUtc().add(
      latest.serverTime.difference(latest.at.toUtc()),
    );
    // This device's clock can be behind the server's.
    return here.isBefore(latest.serverTime) ? latest.serverTime : here;
  }

  List<PanelTrafficBar> _fill(
    List<PanelTrafficSlot> slots,
    DateTime Function(DateTime at) startOf,
    List<DateTime> starts,
  ) {
    final sums = <DateTime, ({int rx, int tx})>{};
    for (final slot in slots) {
      final at = startOf(slot.serverTime);
      final sum = sums[at] ?? (rx: 0, tx: 0);
      sums[at] = (rx: sum.rx + slot.rx, tx: sum.tx + slot.tx);
    }
    return [
      for (final at in starts)
        (at: at, rx: sums[at]?.rx ?? 0, tx: sums[at]?.tx ?? 0),
    ];
  }

  late final hours = _fill(source.hours, _hourOf, [
    for (var i = 23; i >= 0; i--)
      DateTime.utc(now.year, now.month, now.day, now.hour - i),
  ]);

  late final days = _fill(source.days, _dayOf, [
    for (var i = _keptDays - 1; i >= 0; i--)
      DateTime.utc(now.year, now.month, now.day - i),
  ]);

  late final months = _fill(source.months, _monthOf, [
    for (var i = 11; i >= 0; i--) DateTime.utc(now.year, now.month - i),
  ]);

  PanelTrafficBar get today => days.last;

  PanelTrafficBar get month => months.last;

  /// The day counting began, if that was after [start].
  DateTime? _countedSince(DateTime start) {
    final first = source.days.firstOrNull?.serverTime;
    if (first == null ||
        !first.isAfter(start) ||
        source.days.length >= _keptDays ||
        source.months.any(
          (slot) => slot.serverTime.isBefore(_monthOf(first)),
        )) {
      return null;
    }
    return _dayOf(first);
  }

  /// Bytes a second since [start], null until a day of it is known.
  double? _pace(int used, DateTime start) {
    final elapsed = now.difference(_countedSince(start) ?? start);
    return elapsed < _leastSpan ? null : used / elapsed.inSeconds;
  }

  /// What this calendar month comes to at its pace so far.
  int? get monthForecast {
    final used = month.rx + month.tx;
    final pace = _pace(used, month.at);
    if (pace == null || used == 0) {
      return null;
    }
    final left = DateTime.utc(now.year, now.month + 1).difference(now);
    return used + (pace * left.inSeconds).round();
  }

  /// The day a period of 31 began on, once the server lists only the 30 after
  /// it: an even share of what those leave of its month.
  PanelTrafficBar? _unlistedDay(DateTime start) {
    if (start.day == 1 ||
        !start.isBefore(days.first.at) ||
        _countedSince(start) != null ||
        source.days.any((slot) => _dayOf(slot.serverTime) == start)) {
      return null;
    }
    final month = _monthOf(start);
    final total = months.firstWhere((bar) => bar.at == month);
    final listed = days.where((day) => _monthOf(day.at) == month);
    int share(int Function(PanelTrafficBar bar) of) =>
        math.max(0, of(total) - listed.map(of).sum) ~/ start.day;
    return (at: start, rx: share((bar) => bar.rx), tx: share((bar) => bar.tx));
  }

  PanelTrafficPlanUse useOf(PanelTrafficPlan plan) {
    final (:start, :end) = plan.periodAt(now);
    final unlisted = _unlistedDay(start);
    final parts = start.day == 1
        ? [month]
        : [
            ?unlisted,
            for (final slot in source.days)
              if (!_dayOf(slot.serverTime).isBefore(start))
                (at: slot.serverTime, rx: slot.rx, tx: slot.tx),
          ];
    final used = parts.fold(
      0,
      (sum, part) => sum + (plan.uploadOnly ? 0 : part.rx) + part.tx,
    );
    final left = plan.limitBytes - used;
    final pace = _pace(used, start);
    final lasts = pace == null || pace <= 0 || left <= 0
        ? double.infinity
        : left / pace;
    return (
      used: used,
      guessed: unlisted != null,
      limit: plan.limitBytes,
      resetsAt: end,
      runsOut: lasts < end.difference(now).inSeconds
          ? now.add(Duration(seconds: lasts.round()))
          : null,
      since: _countedSince(start),
    );
  }
}
