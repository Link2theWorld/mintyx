part of '../action.dart';

const _reconnectDelays = [
  Duration.zero,
  Duration(seconds: 1),
  Duration(seconds: 4),
  Duration(seconds: 10),
];

/// A run up this long is steady, so its next crash starts a new row.
const _steadyRun = Duration(minutes: 1);

/// Brings a Concord run back once its Core dies. It only asks for restarts:
/// `DesktopCoreLifecycle` owns the process.
@Riverpod(keepAlive: true)
class RecoveryAction extends _$RecoveryAction {
  Timer? _timer;
  Object? _round;
  var _tries = 0;
  var _reason = '';

  @override
  void build() {
    ref.onDispose(() => _timer?.cancel());
  }

  bool get active => ref.read(runRecoveryProvider).phase != RecoveryPhase.none;

  bool get reconnecting =>
      ref.read(runRecoveryProvider).phase == RecoveryPhase.reconnecting;

  bool get announcesCrash => _tries == 0;

  void onRunLost(String reason) {
    if (ref.read(systemActionProvider.notifier)._exit != null) return;
    _reason = reason;
    _next();
  }

  /// Only the user's own press may ask for an administrator.
  void reconnect({bool mayAsk = false}) {
    ref.read(setupActionProvider.notifier)._dropRunRequest();
    _tries = 0;
    _next(mayAsk: mayAsk);
  }

  void cancel() {
    if (active) ref.read(setupActionProvider.notifier)._dropRunRequest();
    _tries = 0;
    _settle();
  }

  void onRunUp() {
    if (_tries == 0) return;
    _settle();
    _timer = Timer(_steadyRun, () => _tries = 0);
  }

  void report(String message) {
    if (_reason.isEmpty) _reason = message;
  }

  void _settle() {
    _timer?.cancel();
    _timer = null;
    _round = null;
    _show(RecoveryPhase.none);
  }

  void _next({bool mayAsk = false}) {
    _timer?.cancel();
    final round = _round = Object();
    if (_tries == _reconnectDelays.length) {
      _show(RecoveryPhase.gaveUp, _reason);
      dialogs.showBanner(
        RecoveryPhase.gaveUp.label(
          currentAppLocalizations,
          blocked: ref.read(lostRunBlockedProvider),
          reason: _reason,
        ),
        level: BannerLevel.error,
      );
      return;
    }
    _show(RecoveryPhase.reconnecting);
    _timer = Timer(
      _reconnectDelays[_tries++],
      () => unawaited(_try(round, mayAsk: mayAsk)),
    );
  }

  Future<void> _try(Object round, {required bool mayAsk}) async {
    _reason = '';
    final setup = ref.read(setupActionProvider.notifier);
    try {
      if (mayAsk || await setup._restartsUnasked()) {
        if (!identical(round, _round)) return;
        final applied = await ref
            .read(coreActionProvider.notifier)
            .restartCore();
        // An excluded network parks a run, which then has nothing to bring up.
        if (applied && identical(round, _round) && ref.read(suspendProvider)) {
          setup._setLocalRunning(true);
        }
      } else {
        report(currentAppLocalizations.reconnectNeedsAdmin);
      }
    } catch (error) {
      if (identical(round, _round)) {
        report(userFacingErrorMessage(error, currentAppLocalizations));
      }
    }
    if (ref.mounted && identical(round, _round)) _next();
  }

  void _show(RecoveryPhase phase, [String reason = '']) {
    ref.read(runRecoveryProvider.notifier).value = (
      phase: phase,
      reason: reason,
    );
  }
}
