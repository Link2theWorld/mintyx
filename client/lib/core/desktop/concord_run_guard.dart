import 'dart:async';

import 'package:fl_clash/common/cidr.dart';
import 'package:fl_clash/common/function.dart';
import 'package:fl_clash/common/print.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';

import '../method.dart';
import 'concord_guard.dart';
import 'helper_client.dart';

const _tunRetry = Duration(milliseconds: 100);
const _statusLifetime = Duration(seconds: 5);

/// `core/guard.go` for Concord, whose block the Helper keeps. A run that fails
/// holds the block, and only a stop opens it.
final class ConcordRunGuard {
  final ConcordGuardClient _client;
  final void Function(GuardStatus status) _publish;
  final Duration _tunWait;
  final Duration _recheckInterval;
  final _commands = SerialTaskScheduler();
  List<String> _lan = const [];
  List<int> _sshPorts = const [22];
  Set<int> _nodePorts = const {};
  String? _interface;
  bool _left = false;
  bool _paused = false;
  bool _unanswered = false;
  Timer? _recheck;
  GuardStatus _status = const GuardStatus();
  final _sinceRead = Stopwatch();

  ConcordRunGuard(
    this._client, {
    required void Function(GuardStatus status) publish,
    Duration tunWait = const Duration(seconds: 2),
    Duration recheckInterval = const Duration(seconds: 5),
  }) : _publish = publish,
       _tunWait = tunWait,
       _recheckInterval = recheckInterval;

  bool get engaged => _interface != null;

  /// Whether a run's block stands and lets out only its TUN.
  bool get protects => engaged && _status.state == GuardState.protected;

  /// Whether a block stands that only a stop opens: a run's, a failed one's, or
  /// one an earlier run left behind.
  bool get holdsRun => engaged || _left;

  List<String> get lan => _lan;

  /// Blocking a port a node listens on would cut the Core off from it.
  set nodePorts(Set<int> ports) => _nodePorts = Set.unmodifiable(ports);

  List<int> get _guardedSshPorts => [
    for (final port in _sshPorts)
      if (!_nodePorts.contains(port)) port,
  ];

  /// A new Core begins with no run; the old one's block stays until a stop.
  void forget() {
    _interface = null;
    _left = false;
    _recheck?.cancel();
    _recheck = null;
  }

  /// The standard edition can lift the block they share, so it is read again
  /// while it holds a run, whatever is on screen.
  void _keepReading() {
    _recheck ??= Timer.periodic(_recheckInterval, (_) {
      if (_readWithin(_recheckInterval)) return;
      unawaited(status(cached: false));
    });
  }

  Future<void> engage(String interface) => _commands.run(() async {
    _interface = interface;
    _left = false;
    _keepReading();
    await _engage();
  });

  bool _readWithin(Duration age) =>
      _sinceRead.isRunning && _sinceRead.elapsed < age;

  /// For a run whose Core died: it reads where the block stands and leaves it.
  /// The next Core waits for the answer.
  Future<void> lost() async {
    engaged ? await status(cached: false, wsl: false) : await hold();
  }

  /// For a run that ends or fails to start without a stop.
  Future<void> hold() => _commands.run(() async {
    if (engaged) {
      await _hold();
      return;
    }
    try {
      final current = await _client.checkLan(_lan);
      _left =
          current.state == GuardState.blocked &&
          !current.strict &&
          !current.foreign;
      if (_left) _keepReading();
      _show(current);
    } on HelperException catch (_) {}
  });

  /// It leaves a block that guards the standard edition's run.
  Future<void> open() => _commands.run(() async {
    final ownRun = holdsRun;
    forget();
    try {
      final current = await _client.status();
      if (current.foreign ||
          !ownRun && current.state == GuardState.protected ||
          !current.installed) {
        _show(current);
      } else if (current.strict) {
        await _hold();
      } else if (_paused) {
        _set(GuardStatus(state: GuardState.blocked, paused: _paused));
      } else {
        _show(await _client.pause());
      }
    } on HelperException catch (error) {
      if (ownRun) {
        _fail(GuardState.blocked, error);
      } else {
        _set(_unknown);
      }
    }
  });

  Future<GuardStatus> status({bool cached = true, bool wsl = true}) =>
      _commands.run(() async {
        if (cached && _readWithin(_statusLifetime)) return _status;
        try {
          var current = await (wsl ? _client.status() : _client.checkLan(_lan));
          if (engaged && current.state != GuardState.protected) {
            current = await _reengaged() ?? current;
          }
          _show(current);
        } on HelperException catch (error) {
          if (!holdsRun) {
            _set(_unknown);
          } else if (_unanswered || _status.state == GuardState.off) {
            _fail(GuardState.exposed, error);
          }
          _unanswered = true;
        }
        return _status;
      });

  /// The app keeps the pause where the user can write, so a held block
  /// refuses it.
  Future<void> setPaused(bool paused) => _commands.run(() async {
    ConcordGuardStatus? current;
    try {
      current = await _client.checkLan(_lan);
    } on HelperException catch (_) {}
    final strict = current?.strict ?? false;
    if (paused && strict) {
      throw const CoreMethodException(
        code: 'strict_pause_refused',
        message: 'strict mode cannot be paused',
      );
    }
    if (paused && (current?.installed ?? false)) {
      throw const CoreMethodException(
        code: 'guard_held',
        message:
            'the block is still in place: pausing takes the '
            "administrator's release first",
      );
    }
    _paused = paused;
    if (engaged) return;
    if (strict) {
      current!.foreign ? _show(current) : await _hold();
    } else if (paused) {
      _set(current == null ? _unknown : const GuardStatus(paused: true));
    }
  });

  Future<void> setStrict(bool on) => _commands.run(() async {
    if (!on) {
      final current = await _client.status();
      _show(current);
      if (current.strict) {
        throw const CoreMethodException(
          code: 'strict_needs_admin',
          message: 'turning strict mode off takes an administrator',
        );
      }
      return;
    }
    final ConcordGuardStatus current;
    try {
      current = await _client.strict(_lan);
    } on HelperException catch (_) {
      // The record is written before the last steps that can fail.
      _sinceRead.stop();
      rethrow;
    }
    _paused = false;
    _show(current);
    if (!_stands(current)) await (engaged ? _engage() : _hold());
  });

  Future<void> allowDirect() => _commands.run(() async {
    if (!(await _client.status()).strict) {
      throw const CoreMethodException(
        code: 'strict_off',
        message: 'strict mode is off',
      );
    }
    if (engaged) {
      throw const CoreMethodException(
        code: 'strict_running',
        message: 'direct access waits for the run to stop',
      );
    }
    try {
      _show(await _client.allowDirect());
    } on HelperException catch (error) {
      if (error.code == 'guardRefused') {
        throw CoreMethodException(
          code: 'strict_no_allowance',
          message: error.message,
        );
      }
      _fail(GuardState.blocked, error);
      rethrow;
    }
  });

  /// Strict mode holds SSH on these ports to the tunnel and the LAN.
  Future<void> setSshPorts(List<int> ports) => _commands.run(() async {
    _sshPorts = List.unmodifiable(ports);
    if (engaged) await _engage();
  });

  /// The refused entries go back as the app wrote them, so it can drop them.
  Future<void> setLan(List<String> entries) => _commands.run(() async {
    _lan = List.unmodifiable(entries);
    final List<String> refused;
    try {
      final current = await _client.checkLan(_lan);
      refused = [
        for (final entry in entries)
          if (current.refused.any((cidr) => isSameCidr(cidr, entry))) entry,
      ];
      _lan = List.unmodifiable(entries.where((e) => !refused.contains(e)));
      if (engaged) {
        await _engage();
      } else if (current.strict && !current.paused && !current.foreign) {
        await _hold();
      }
    } on HelperException catch (_) {
      return;
    }
    if (refused.isEmpty) return;
    throw CoreMethodException(
      code: 'strict_lan_refused',
      message: 'strict mode keeps to the local networks it was turned on with',
      details: refused,
    );
  });

  /// Whether an engage, or a hold with no run, would change nothing.
  bool _stands(ConcordGuardStatus status) =>
      status.state == (engaged ? GuardState.protected : GuardState.blocked) &&
      !status.paused &&
      !status.foreign &&
      status.lan.length == _lan.length &&
      _lan.every((entry) => status.lan.any((cidr) => isSameCidr(cidr, entry)));

  /// The TUN can come up a moment after its Core says so. Without one the
  /// block closes, so the gap blocks rather than leaks.
  Future<void> _engage() async {
    final waited = Stopwatch()..start();
    while (true) {
      try {
        final status = await _client.engage(
          tunInterface: _interface!,
          lan: _lan,
          strict: false,
          sshPorts: _guardedSshPorts,
        );
        return _show(status);
      } on HelperException catch (error) {
        if (error.code != 'invalidRequest') {
          return _fail(GuardState.exposed, error);
        }
        if (waited.elapsed >= _tunWait) return _hold(message: error.message);
        await Future<void>.delayed(_tunRetry);
      }
    }
  }

  Future<ConcordGuardStatus?> _reengaged() async {
    try {
      return await _client.engage(
        tunInterface: _interface!,
        lan: _lan,
        strict: false,
        sshPorts: _guardedSshPorts,
      );
    } on HelperException catch (_) {
      return null;
    }
  }

  Future<void> _hold({String message = ''}) async {
    try {
      _show(await _client.hold(_lan), message: message);
    } on HelperException catch (error) {
      _fail(GuardState.exposed, error);
    }
  }

  /// With no answer from the Helper, strict mode is as it was last seen.
  GuardStatus get _unknown =>
      GuardStatus(paused: _paused, strict: _status.strict);

  void _show(ConcordGuardStatus status, {String message = ''}) {
    _unanswered = false;
    final state = status.paused ? GuardState.off : status.state;
    _set(
      GuardStatus(
        state: holdsRun && state == GuardState.off ? GuardState.exposed : state,
        message: message,
        paused: _paused,
        wsl: status.wsl ?? (status.installed ? _status.wsl : ''),
        wslPinnedAt: switch (status.wsl) {
          null when status.installed => _status.wslPinnedAt,
          _ => status.wslPinnedAt ?? 0,
        },
        strict: status.strict,
      ),
    );
  }

  void _fail(GuardState state, HelperException error) {
    commonPrint.log(
      'Concord guard: ${error.code}: ${error.message}',
      logLevel: LogLevel.error,
    );
    _set(_status.copyWith(state: state, message: error.message));
  }

  void _set(GuardStatus status) {
    _sinceRead
      ..reset()
      ..start();
    if (status == _status) return;
    _status = status;
    _publish(status);
  }
}
