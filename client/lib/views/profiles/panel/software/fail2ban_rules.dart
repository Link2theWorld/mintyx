import 'dart:io';

import 'package:collection/collection.dart';
import 'package:fl_clash/common/cidr.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';

const _minute = 60;
const _hour = 60 * _minute;
const _day = 24 * _hour;

/// The ban time that never runs out.
const panelBanForever = -1;
const panelBanPresets = [10 * _minute, _hour, _day, panelBanForever];

/// Where "custom" starts from while a block has no end to start from.
const panelBanCustomStart = 7 * _day;
const panelBanMaxAllowed = 100;

/// Mintyx takes at most this many port numbers, both ends of a range counting.
const _maxPorts = 15;

const panelBanTimeStops = [
  _minute,
  2 * _minute,
  5 * _minute,
  10 * _minute,
  15 * _minute,
  30 * _minute,
  _hour,
  2 * _hour,
  3 * _hour,
  6 * _hour,
  12 * _hour,
  _day,
  2 * _day,
  3 * _day,
  7 * _day,
  14 * _day,
  30 * _day,
  90 * _day,
  365 * _day,
];
const panelBanWindowStops = [
  _minute,
  2 * _minute,
  5 * _minute,
  10 * _minute,
  15 * _minute,
  30 * _minute,
  _hour,
  2 * _hour,
  6 * _hour,
  12 * _hour,
  _day,
];

/// [stops] with [current] among them, so a slider can stand where the server
/// is, whatever was set there by hand.
List<int> panelBanStopsWith(List<int> stops, int current) =>
    stops.contains(current) ? stops : ([...stops, current]..sort());

String panelSpan(AppLocalizations l, int seconds) {
  for (final (unit, text) in [
    (_day, l.panelSpanDays),
    (_hour, l.panelSpanHours),
    (_minute, l.panelSpanMinutes),
  ]) {
    if (seconds >= unit && seconds % unit == 0) {
      return text(seconds ~/ unit);
    }
  }
  return l.secondsCount(seconds);
}

String panelBanRuleText(AppLocalizations l, PanelFail2banSettings settings) {
  final window = panelSpan(l, settings.findTimeSec);
  return settings.banTimeSec == panelBanForever
      ? l.panelBanRuleForever(settings.maxRetry, window)
      : l.panelBanRule(
          settings.maxRetry,
          window,
          panelSpan(l, settings.banTimeSec),
        );
}

/// Whether both ask the same of the server: its list comes back in an order
/// of its own, and the port is set apart from the rest.
bool isSamePanelBanRule(PanelFail2banSettings a, PanelFail2banSettings b) =>
    a.maxRetry == b.maxRetry &&
    a.findTimeSec == b.findTimeSec &&
    a.banTimeSec == b.banTimeSec &&
    const SetEquality<String>().equals({...a.ignore}, {...b.ignore});

String? _blockOf(String entry) {
  if (isCidr(entry)) {
    return entry;
  }
  final address = entry.contains('%') ? null : InternetAddress.tryParse(entry);
  return address == null
      ? null
      : '${address.address}/${address.rawAddress.length * 8}';
}

bool isPanelBanAddress(String entry) => _blockOf(entry) != null;

bool panelBanAllows(List<String> allowed, String entry) {
  final block = _blockOf(entry);
  return block != null &&
      allowed.map(_blockOf).nonNulls.any((whole) => cidrWithin(block, whole));
}

({int from, int to})? _portsOf(String entry) {
  final ends = entry.split(':').map((end) => int.tryParse(end.trim())).toList();
  return switch (ends) {
    [final port?] => (from: port, to: port),
    [final from?, final to?] => (from: from, to: to),
    _ => null,
  };
}

/// The ports SSH listens on, as the server names them; [paired] only where it
/// names none, since a forwarded port outside differs from the one inside.
Set<int> panelSshPorts(PanelHostNetwork? network, int? paired) {
  final named = {
    for (final port in network?.firewall.ports ?? const <PanelFirewallPort>[])
      if (port.lockedBy == 'ssh') port.from,
  };
  return named.isEmpty ? {?paired} : named;
}

/// What of [ssh] the [guarded] list leaves open. An empty list is one the
/// panel could not read, which says nothing.
Set<int> panelUnguardedPorts(String guarded, Set<int> ssh) {
  if (guarded.trim().isEmpty) {
    return const {};
  }
  final ranges = guarded.split(',').map(_portsOf).nonNulls.toList();
  return {
    for (final port in ssh)
      if (!ranges.any((range) => range.from <= port && port <= range.to)) port,
  };
}

/// [guarded] with [missing] added, or [missing] alone where the whole would be
/// more than Mintyx takes.
String panelGuardedPortsWith(String guarded, Set<int> missing) {
  final kept = [
    for (final entry in guarded.split(','))
      if (_portsOf(entry) case final range? when range.from > 0)
        range.from == range.to ? '${range.from}' : '${range.from}:${range.to}',
  ];
  final added = [for (final port in missing) '$port'];
  final all = [...kept, ...added];
  final numbers = all.fold(0, (sum, entry) => sum + entry.split(':').length);
  return (numbers > _maxPorts ? added.take(_maxPorts) : all).join(',');
}
