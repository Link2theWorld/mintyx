import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:fl_clash/common/ai_away.dart';
import 'package:fl_clash/common/ai_callers.dart';
import 'package:fl_clash/common/ai_talks.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/host_diagnostics.dart';
import 'package:fl_clash/common/user_idle.dart';
import 'package:fl_clash/core/event.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'app.dart';
import 'config.dart';
import 'fingerprint.dart';

part 'generated/ai_activity.g.dart';

enum AiLevel { calm, busy, danger }

/// The most conversations at once that still count as calm, then as busy.
typedef AiLimits = ({int calm, int busy});

extension AiLimitsLevel on AiLimits {
  AiLevel levelOf(int talks) => talks > busy
      ? AiLevel.danger
      : talks > calm
      ? AiLevel.busy
      : AiLevel.calm;
}

@riverpod
AiLimits aiLimits(Ref ref) => ref.watch(
  appSettingProvider.select((state) {
    final calm = math.max(1, state.aiCalmTalks);
    return (calm: calm, busy: math.max(calm + 1, state.aiBusyTalks));
  }),
);

@immutable
class AiActivity {
  const AiActivity({
    this.machine = const AiMachine(),
    this.callers = const [],
    this.away,
    this.locked,
    this.remoteSession,
  });

  final AiMachine machine;
  final List<AiCaller> callers;
  final AiAway? away;
  final AiAway? locked;
  final AiVendor? remoteSession;

  /// Nobody here uses any of this, so nothing of it need show.
  bool get isAbsent => machine.talks.isEmpty && callers.isEmpty;

  /// The most conversations any one vendor has at work.
  int get most => machine.talks.values.map((it) => it.talks).maxOrNull ?? 0;

  int get calls => callers.map((caller) => caller.times).sum;

  AiRisk get risk => callers.firstOrNull?.risk ?? AiRisk.none;

  /// The vendor with several accounts here, the strictest about it first.
  ({AiVendor vendor, int count})? get manyAccounts {
    for (final vendor in const [
      AiVendor.antigravity,
      AiVendor.claude,
      AiVendor.codex,
    ]) {
      final count = machine.accounts[vendor] ?? 0;
      if (count > 1) return (vendor: vendor, count: count);
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is AiActivity &&
      other.machine == machine &&
      other.away == away &&
      other.locked == locked &&
      other.remoteSession == remoteSession &&
      listEquals(other.callers, callers);

  @override
  int get hashCode => Object.hash(
    machine,
    away,
    locked,
    remoteSession,
    Object.hashAll(callers),
  );
}

/// Null where no coding agent runs beside the app.
@Riverpod(keepAlive: true)
Future<AiMachine> Function()? aiMachineReader(Ref ref) =>
    system.isDesktop ? _readMachine : null;

Future<AiMachine> _readMachine() => Isolate.run(
  () async => await AiMachineReader.ofHost()?.read() ?? const AiMachine(),
);

@Riverpod(keepAlive: true)
Duration? Function() userIdleReader(Ref ref) => readUserIdle;

@Riverpod(keepAlive: true)
Future<SessionActivity> Function()? sessionActivityReader(Ref ref) {
  final reader = ref.watch(hostDiagnosticsReaderProvider);
  return reader?.readSessionActivity;
}

/// Watches from the start of the app on, since the work it warns of is the
/// kind nobody is looking at.
@Riverpod(keepAlive: true)
class AiActivityState extends _$AiActivityState with CoreEventListener {
  static const _shownPace = Duration(seconds: 5);
  static const _hiddenPace = Duration(minutes: 1);

  final _meter = AiCallMeter();
  final _awayWork = AwayWork();
  final _lockedWork = LockedWork();
  AiVendor? _remoteSession;
  Timer? _timer;
  var _isWatching = false;
  var _isLooking = false;

  @override
  AiActivity build() => const AiActivity();

  void watch() {
    if (_isWatching || ref.read(aiMachineReaderProvider) == null) return;
    _isWatching = true;
    coreEventManager.addListener(this);
    ref.onDispose(() {
      coreEventManager.removeListener(this);
      _timer?.cancel();
    });
    ref.listen(appVisibleProvider, (_, isShown) {
      if (isShown) unawaited(look());
    });
    ref.listen(coreStatusProvider, (_, status) {
      if (status != CoreStatus.connected) _meter.closedAll();
    });
    unawaited(look());
  }

  Future<void> look() async {
    final read = ref.read(aiMachineReaderProvider);
    if (read == null || _isLooking) return;
    _isLooking = true;
    _timer?.cancel();
    var machine = state.machine;
    var session = const SessionActivity();
    try {
      machine = await read();
    } catch (error) {
      commonPrint.log(
        'AI activity: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
    }
    try {
      final readSession = ref.read(sessionActivityReaderProvider);
      if (readSession != null) {
        session = await readSession();
      }
    } catch (error) {
      commonPrint.log(
        'Session activity: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
    } finally {
      _isLooking = false;
    }
    if (!ref.mounted) return;
    final now = DateTime.now();
    final working = [
      for (final MapEntry(key: vendor, value: it) in machine.talks.entries)
        if (it.talks > 0) vendor,
    ];
    _awayWork.look(
      now: now,
      idle: ref.read(userIdleReaderProvider)() ?? session.idle,
      working: working,
    );
    _lockedWork.look(
      now: now,
      isScreenLocked: session.isScreenLocked,
      working: working,
    );
    _remoteSession = session.isRemoteSession ? _busiestVendor(machine) : null;
    _publish(machine, now);
    _timer = Timer(
      ref.read(appVisibleProvider) ? _shownPace : _hiddenPace,
      look,
    );
  }

  AiVendor? _busiestVendor(AiMachine machine) {
    AiVendor? chosen;
    var best = 0;
    for (final vendor in AiVendor.values) {
      final count = machine.talks[vendor]?.talks ?? 0;
      if (count > best) {
        best = count;
        chosen = vendor;
      }
    }
    return chosen;
  }

  void _publish(AiMachine machine, DateTime now) {
    final next = AiActivity(
      machine: machine,
      callers: _meter.recent(now),
      away: _awayWork.recent(now),
      locked: _lockedWork.recent(now),
      remoteSession: _remoteSession,
    );
    if (next != state) state = next;
  }

  @override
  void onRequest(TrackerInfo connection) {
    final now = DateTime.now();
    if (_meter.opened(connection, now)) _publish(state.machine, now);
  }

  @override
  void onRequestTraffic(Map<String, RequestTraffic> traffic) {
    final now = DateTime.now();
    var hasCall = false;
    for (final MapEntry(key: id, value: moved) in traffic.entries) {
      hasCall = _meter.moved(id, moved, now) || hasCall;
    }
    if (hasCall) _publish(state.machine, now);
  }

  @override
  void onRequestsClosed(Set<String> ids) => ids.forEach(_meter.closed);
}
