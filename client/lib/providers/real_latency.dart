import 'package:collection/collection.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/common/panel_pairing_issue.dart';
import 'package:fl_clash/core/concord/udp_pair.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'exit_hops.dart';
import 'panel.dart';
import 'panel_admin.dart';

part 'generated/real_latency.g.dart';

typedef RealLatencyFailure = ({PanelServer server, Object error});

enum RealLatencyState { unpaired, unreachable, outdated, off, half, on }

/// Two servers in a row: [relay] sends its visitors on through [exit], and
/// [landing] takes them in at [line] and out to the websites.
class RealLatencyPair {
  const RealLatencyPair({
    required this.relay,
    required this.exit,
    this.landing,
    this.line,
    this.relayEngine,
    this.landingEngine,
    this.failure,
  });

  final PanelServer relay;
  final PanelExit exit;

  /// Null while the server [exit] leads to is not paired with this app.
  final PanelServer? landing;
  final PanelLine? line;
  final PanelEngine? relayEngine;
  final PanelEngine? landingEngine;
  final RealLatencyFailure? failure;

  bool? get _sends => exit.sockopt.sendRtt;

  bool? get _matches => line?.shadowsocks?.matchRtt;

  /// The servers whose panel has no such switch.
  List<PanelServer> get outdated => [
    if (_matches == null || landingEngine?.rtt == null) ?landing,
    if (_sends == null || relayEngine?.rtt == null) relay,
  ];

  RealLatencyState get state {
    if (landing == null) return RealLatencyState.unpaired;
    if (failure != null) return RealLatencyState.unreachable;
    if (outdated.isNotEmpty) return RealLatencyState.outdated;
    return switch ((_matches, _sends)) {
      (true, true) => RealLatencyState.on,
      (false, false) when !_isAble => RealLatencyState.outdated,
      (false, false) => RealLatencyState.off,
      _ => RealLatencyState.half,
    };
  }

  bool get _isAble =>
      (relayEngine?.rtt?.xray ?? false) && (landingEngine?.rtt?.xray ?? false);
}

class RealLatency {
  const RealLatency({this.pairs = const [], this.unread = const []});

  final List<RealLatencyPair> pairs;

  /// The servers that would not say whether they are a relay.
  final List<PanelServer> unread;

  bool get isOn => toTurn(on: true).isEmpty && toTurn(on: false).isNotEmpty;

  List<RealLatencyPair> toTurn({required bool on}) => [
    for (final pair in pairs)
      if (switch (pair.state) {
        RealLatencyState.off => on,
        RealLatencyState.half => !on || pair._isAble,
        RealLatencyState.on => !on,
        _ => false,
      })
        pair,
  ];

  List<PanelServer> toRestart({required bool on}) {
    final pairs = toTurn(on: on);
    return {
      for (final pair in pairs)
        if (pair._matches != on) pair.landing!,
      for (final pair in pairs)
        if (pair._sends != on) pair.relay,
    }.toList();
  }
}

@riverpod
RealLatency realLatency(Ref ref) {
  final servers = ref.watch(panelServersProvider);
  final pairs = <RealLatencyPair>[];
  final unread = <PanelServer>[];
  for (final relay in servers) {
    final read = ref.watch(panelExitsProvider(relay.id));
    final exits = read.value;
    if (exits == null) {
      if (!read.isLoading) unread.add(relay);
      continue;
    }
    for (final exit in exits) {
      // The panel sends nothing through an exit that is part of a chain.
      if (!exit.summary.takesRtt ||
          exit.nextId != null ||
          exits.any((other) => other.nextId == exit.id)) {
        continue;
      }
      final landingId = ref.watch(
        panelServerAtProvider(normalizeServerHost(exit.summary.host)),
      );
      final landing = servers.firstWhereOrNull(
        (server) => server.id == landingId,
      );
      if (landing == null) {
        pairs.add(RealLatencyPair(relay: relay, exit: exit));
        continue;
      }
      if (landing.id == relay.id) continue;
      final lines = ref.watch(panelLineListProvider(landing.id));
      final near = ref.watch(panelOverviewProvider(relay.id));
      final far = ref.watch(panelOverviewProvider(landing.id));
      final line = lines.value?.lines.firstWhereOrNull(
        (line) =>
            line.enabled &&
            line.port == exit.summary.port &&
            line.protocol == PanelProtocols.shadowsocks &&
            (line.shadowsocks?.method.startsWith('2022-') ?? false),
      );
      final failure = [
        for (final (server, answer) in <(PanelServer, AsyncValue<Object?>)>[
          (relay, read),
          (landing, lines),
          (landing, far),
          (relay, near),
        ])
          if (answer case AsyncValue(isLoading: false, :final error?))
            (server: server, error: error),
      ].firstOrNull;
      if (failure == null &&
          (line == null || !near.hasValue || !far.hasValue)) {
        continue;
      }
      pairs.add(
        RealLatencyPair(
          relay: relay,
          exit: exit,
          landing: landing,
          line: line,
          relayEngine: near.value?.engine,
          landingEngine: far.value?.engine,
          failure: failure,
        ),
      );
    }
  }
  return RealLatency(pairs: pairs, unread: unread);
}

/// Null while nothing is being turned, and without a server once all are
/// changed and only being read again.
typedef RealLatencyTurn = ({bool on, PanelServer? server});

@Riverpod(keepAlive: true)
class RealLatencySwitch extends _$RealLatencySwitch {
  @override
  RealLatencyTurn? build() => null;

  /// Turns [pairs] on or off, one server after the other, and tells which of
  /// them did not take it. While it runs, another call does nothing.
  Future<List<RealLatencyFailure>> turn(
    List<RealLatencyPair> pairs, {
    required bool on,
  }) async {
    if (state != null) return const [];
    final failures = <String, RealLatencyFailure>{};
    Future<void> change(PanelServer server, Future<void> Function() ask) async {
      if (failures.containsKey(server.id)) return;
      state = (on: on, server: server);
      try {
        await ask();
      } catch (error) {
        failures[server.id] = (server: server, error: error);
      }
    }

    try {
      for (final (landing, line) in {
        for (final RealLatencyPair(:landing!, :line!) in pairs) (landing, line),
      }) {
        await change(landing, () => _turnLine(landing.id, line.id, on));
      }
      for (final RealLatencyPair(:relay, :exit, :landing!) in pairs) {
        // On, it does nothing by itself, so the relay is spared the restart.
        if (on && failures.containsKey(landing.id)) continue;
        await change(relay, () => _turnExit(relay.id, exit.id, on));
      }
      state = (on: on, server: null);
      await Future.wait([
        for (final id in {
          for (final RealLatencyPair(:relay, :landing!) in pairs) ...[
            landing.id,
            relay.id,
          ],
        })
          if (!failures.containsKey(id)) _readAgain(id),
      ]);
    } finally {
      if (ref.mounted) state = null;
    }
    return failures.values.toList();
  }

  Future<void> _turnLine(String id, int lineId, bool on) =>
      _reach(id, (api) async {
        final line = (await api.lines()).firstWhereOrNull(
          (line) => line.id == lineId,
        );
        if (line == null) throw _gone;
        final shadowsocks = line.shadowsocks;
        if (shadowsocks?.matchRtt == on) return;
        if (shadowsocks?.matchRtt == null) {
          throw const PanelException.outdated();
        }
        await ref
            .read(panelAdminProvider.notifier)
            .updateLine(
              id,
              lineId,
              line.toInput().copyWith(
                shadowsocks: shadowsocks!.copyWith(matchRtt: on),
              ),
            );
      });

  Future<void> _turnExit(String id, int exitId, bool on) =>
      _reach(id, (api) async {
        final exit = (await api.exits()).firstWhereOrNull(
          (exit) => exit.id == exitId,
        );
        if (exit == null) throw _gone;
        final PanelExit(:name, :region, :sockopt) = exit;
        if (sockopt.sendRtt == on) return;
        if (sockopt.sendRtt == null) throw const PanelException.outdated();
        await ref
            .read(panelAdminProvider.notifier)
            .updateExit(
              id,
              exitId,
              PanelExitInput(
                name: name,
                region: region,
                sockopt: sockopt.copyWith(sendRtt: on),
              ),
            );
      });

  static const _gone = PanelException(
    status: 404,
    code: 'not_found',
    message: 'not found',
  );

  Future<void> _readAgain(String id) async {
    final answers = <ProviderSubscription<Future<Object>>>[
      ref.listen(panelExitsProvider(id).future, (_, _) {}),
      ref.listen(panelLineListProvider(id).future, (_, _) {}),
      ref.listen(panelOverviewProvider(id).future, (_, _) {}),
    ];
    try {
      await _reach(id, (_) async {
        ref
          ..invalidate(panelExitsProvider(id))
          ..invalidate(panelLineListProvider(id))
          ..invalidate(panelOverviewProvider(id));
        await Future.wait([for (final answer in answers) answer.read()]);
      });
    } catch (_) {
      // It took the change; the pair itself says that it is out of reach.
    } finally {
      for (final answer in answers) {
        answer.close();
      }
    }
  }

  /// Repeats [ask] until the server is back. The connection to a panel can run
  /// through the very Xray a change restarts, and then the answer is lost and
  /// the change is made: [ask] reads before it changes anything.
  Future<void> _reach(
    String id,
    Future<void> Function(PanelApi api) ask,
  ) async {
    for (final delay in panelReconnectDelays) {
      try {
        return await ask(await ref.read(panelApiProvider(id).future));
      } catch (error) {
        if (!isPanelUnreachable(error)) rethrow;
      }
      await Future<void>.delayed(delay);
      ref.invalidate(panelApiProvider(id));
    }
    await ask(await ref.read(panelApiProvider(id).future));
  }
}
