part of '../action.dart';

enum RouterModeState { hidden, unavailable, off, switching, on }

@Riverpod(keepAlive: true)
class RouterMode extends _$RouterMode {
  @override
  RouterModeState build() {
    final core = ref.watch(coreHandlerProvider);
    if (!system.isDesktop || core.hostOwnsTun || ref.watch(safeModeProvider)) {
      return RouterModeState.hidden;
    }
    if (!ref.watch(initProvider) ||
        ref.watch(coreStatusProvider) != CoreStatus.connected ||
        ref.watch(runStartingProvider) ||
        ref.watch(runRecoveryProvider).phase != RecoveryPhase.none ||
        ref.watch(appSettingProvider.select((s) => s.protectionPaused)) ||
        ref.watch(strictModeSupportedProvider) &&
            (ref.watch(strictModeProvider) != false ||
                ref.watch(strictModeTargetProvider) != null)) {
      return RouterModeState.unavailable;
    }
    ref.listen(isStartProvider, (_, started) {
      if (started) state = RouterModeState.off;
    });
    ref.listen(coreGuardStateProvider, (_, guard) {
      if (guard != GuardState.off && state == RouterModeState.on) {
        state = RouterModeState.off;
      }
    });
    return RouterModeState.off;
  }

  Future<void> setEnabled(bool enabled) async {
    if (!enabled) {
      if (state == RouterModeState.on) state = RouterModeState.off;
      return;
    }
    if (state != RouterModeState.off) return;
    final session = ref;
    bool current() => session.mounted && state == RouterModeState.switching;
    final l = currentAppLocalizations;
    final core = ref.read(coreHandlerProvider);
    final running = ref.read(isStartProvider);
    state = RouterModeState.switching;
    try {
      final confirmed = await dialogs.showMessage(
        title: l.routerMode,
        message: TextSpan(text: l.routerModeConfirm),
        confirmText: l.turnOn,
      );
      if (confirmed != true || !current()) return;
      if (core.guardsTraffic) {
        final status = await core.getGuardStatus();
        if (!current()) return;
        if (status.strict ||
            status.paused ||
            status.state != GuardState.off &&
                !(running && status.state == GuardState.protected)) {
          dialogs.showBanner(
            l.routerModeUnavailable,
            level: BannerLevel.warning,
          );
          return;
        }
      }
      if (running != ref.read(isStartProvider)) return;
      if (running) {
        final stopped = await ref
            .read(setupActionProvider.notifier)
            .setRunning(false);
        if (!current()) return;
        if (!stopped || ref.read(isStartProvider)) {
          throw MessageException(l.routerModeFailed);
        }
        if (core.guardsTraffic) {
          final status = await core.getGuardStatus();
          if (status.strict || status.state != GuardState.off) {
            throw MessageException(l.routerModeFailed);
          }
        }
      }
      if (current()) state = RouterModeState.on;
    } catch (error) {
      if (current()) {
        commonPrint.log(
          'Router mode: ${compactError(error)}',
          logLevel: LogLevel.warning,
        );
        dialogs.showBanner(l.routerModeFailed, level: BannerLevel.error);
      }
    } finally {
      if (current()) state = RouterModeState.off;
    }
  }
}
