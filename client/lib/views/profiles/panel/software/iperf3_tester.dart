import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/views/profiles/panel/software/catalog.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How long the panel's own test sends for.
const panelSpeedRunTime = Duration(seconds: 10);

/// Leaves the needle on the first reading before the second test clears it.
const _readingPause = Duration(milliseconds: 1600);
const _installPoll = Duration(seconds: 2);
const _keptRecords = 6;

/// As seen from the server the window belongs to.
enum PanelSpeedWay { down, up }

/// The machine at the other end: another paired server, by [serverId], or
/// whatever answers at [host] and [port].
@immutable
class PanelSpeedTarget {
  const PanelSpeedTarget.server(String this.serverId, this.name)
    : host = '',
      port = 0;

  const PanelSpeedTarget.address(this.host, this.port)
    : serverId = null,
      name = host;

  final String? serverId;
  final String name;
  final String host;
  final int port;
}

@immutable
class PanelSpeedRecord {
  const PanelSpeedRecord({
    required this.target,
    required this.at,
    this.down,
    this.up,
  });

  final PanelSpeedTarget target;
  final DateTime at;
  final PanelIperf3Result? down;
  final PanelIperf3Result? up;

  PanelIperf3Result? of(PanelSpeedWay way) => switch (way) {
    PanelSpeedWay.down => down,
    PanelSpeedWay.up => up,
  };

  /// What the test sent, going by the speeds it found.
  int get bytes => PanelSpeedWay.values.fold(
    0,
    (sum, way) =>
        sum + (of(way)?.bitsPerSecond ?? 0) * panelSpeedRunTime.inSeconds ~/ 8,
  );

  PanelSpeedRecord _with(PanelSpeedWay way, PanelIperf3Result result) =>
      PanelSpeedRecord(
        target: target,
        at: at,
        down: way == PanelSpeedWay.down ? result : down,
        up: way == PanelSpeedWay.up ? result : up,
      );
}

/// The other server's panel refused, or could not be reached, before any
/// test began.
class PanelSpeedPeerException implements Exception {
  const PanelSpeedPeerException(this.cause);

  final Object cause;

  @override
  String toString() => '$cause';
}

enum PanelSpeedPhase { idle, preparing, testing, reading, installing }

@immutable
class PanelSpeedState {
  const PanelSpeedState({
    this.phase = PanelSpeedPhase.idle,
    this.way = PanelSpeedWay.down,
    this.since,
    this.record,
    this.error,
    this.history = const [],
  });

  final PanelSpeedPhase phase;

  /// The way being tested, or last tested.
  final PanelSpeedWay way;

  /// When [way] began to be tested, while it is.
  final DateTime? since;

  /// What the test on show has measured so far.
  final PanelSpeedRecord? record;
  final Object? error;

  /// Finished tests, newest first, for as long as the app runs.
  final List<PanelSpeedRecord> history;

  bool get isBusy => phase != PanelSpeedPhase.idle;

  bool get isInstalling => phase == PanelSpeedPhase.installing;
}

final panelSpeedTesterProvider =
    NotifierProvider.family<PanelSpeedTester, PanelSpeedState, String>(
      PanelSpeedTester.new,
    );

/// Runs the speed tests of one server. It outlives the window, so closing
/// that neither loses a result nor leaves the other server waiting.
class PanelSpeedTester extends Notifier<PanelSpeedState> {
  PanelSpeedTester(this.serverId);

  final String serverId;

  /// Which run may still report; a cancelled one no longer does.
  Object? _run;

  /// Settles once the panel is done with the last test, cancelled or not: it
  /// takes one at a time.
  Future<void> _last = Future.value();

  @override
  PanelSpeedState build() => const PanelSpeedState();

  PanelDesk get _desk => ref.read(panelDeskProvider.notifier);

  void _show(
    PanelSpeedPhase phase, {
    PanelSpeedWay? way,
    PanelSpeedRecord? record,
    Object? error,
    List<PanelSpeedRecord>? history,
  }) => state = PanelSpeedState(
    phase: phase,
    way: way ?? state.way,
    since: phase == PanelSpeedPhase.testing ? DateTime.now() : null,
    record: record,
    error: error,
    history: history ?? state.history,
  );

  bool _isCurrent(Object run) => ref.mounted && identical(_run, run);

  Future<void> start(PanelSpeedTarget target) async {
    if (state.isBusy) {
      return;
    }
    final run = _run = Object();
    var record = PanelSpeedRecord(target: target, at: DateTime.now());
    Object? failure;
    _show(PanelSpeedPhase.preparing, way: PanelSpeedWay.down, record: record);
    await _last;
    try {
      for (final way in PanelSpeedWay.values) {
        if (!_isCurrent(run)) {
          return;
        }
        _show(PanelSpeedPhase.preparing, way: way, record: record);
        final measured = _measure(target, way, run, record);
        _last = measured.then<void>((_) {}, onError: (Object _) {});
        final result = await measured;
        if (result == null || !_isCurrent(run)) {
          return;
        }
        record = record._with(way, result);
        if (way != PanelSpeedWay.values.last) {
          _show(PanelSpeedPhase.reading, way: way, record: record);
          await Future<void>.delayed(_readingPause);
        }
      }
    } catch (error) {
      failure = error;
    }
    if (!_isCurrent(run)) {
      return;
    }
    _show(
      PanelSpeedPhase.idle,
      record: record,
      error: failure,
      history: record.down == null
          ? null
          : [record, ...state.history.take(_keptRecords - 1)],
    );
  }

  /// Null once cancelled. Another server is asked to wait anew for each way,
  /// since it serves one test and stops.
  Future<PanelIperf3Result?> _measure(
    PanelSpeedTarget target,
    PanelSpeedWay way,
    Object run,
    PanelSpeedRecord record,
  ) async {
    final desk = _desk;
    final peer = target.serverId;
    try {
      final PanelIperf3Listener(:host, :port) = peer == null
          ? PanelIperf3Listener(host: target.host, port: target.port)
          : await _listen(desk, peer);
      if (!_isCurrent(run)) {
        return null;
      }
      _show(PanelSpeedPhase.testing, way: way, record: record);
      return await desk.runIperf3(
        serverId,
        host,
        port,
        reverse: way == PanelSpeedWay.down,
      );
    } finally {
      if (peer != null) {
        await _release(desk, peer);
      }
    }
  }

  Future<PanelIperf3Listener> _listen(PanelDesk desk, String peer) async {
    try {
      return await desk.listenIperf3(peer);
    } catch (error) {
      throw PanelSpeedPeerException(error);
    }
  }

  /// Best effort: left alone, the other server stops waiting in a minute.
  Future<void> _release(PanelDesk desk, String peer) =>
      desk.stopIperf3(peer).then<void>((_) {}, onError: (Object _) {});

  void cancel() {
    final peer = state.record?.target.serverId;
    _run = null;
    _show(PanelSpeedPhase.idle);
    if (peer != null) {
      _last = Future.wait([_last, _release(_desk, peer)]);
    }
  }

  /// Clears what is on show, as when another machine is picked.
  void forget() {
    if (!state.isBusy) {
      _show(PanelSpeedPhase.idle);
    }
  }

  /// Installs iPerf3 on another server and waits until it is there.
  Future<void> installOn(PanelSpeedTarget target) async {
    final peer = target.serverId;
    if (state.isBusy || peer == null) {
      return;
    }
    final run = _run = Object();
    final admin = ref.read(panelAdminProvider.notifier);
    _show(
      PanelSpeedPhase.installing,
      record: PanelSpeedRecord(target: target, at: DateTime.now()),
    );
    try {
      await admin.runAppAction(peer, 'iperf3', 'install');
      final api = await ref.read(panelApiProvider(peer).future);
      PanelAppJob? job;
      do {
        await Future<void>.delayed(_installPoll);
        job = (await api.apps()).job;
      } while (job != null && job.isRunning);
      if (job != null && job.state == 'failed') {
        throw MessageException(
          panelAppFailedText(currentAppLocalizations, job),
        );
      }
    } finally {
      if (_isCurrent(run)) {
        ref
          ..invalidate(panelIperf3Provider(peer))
          ..invalidate(panelAppsProvider(peer));
        _show(PanelSpeedPhase.idle, record: state.record);
      }
    }
  }
}
