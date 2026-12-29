import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum ProtectionTone { idle, busy, on, danger }

/// What the home button and its badge say about the machine right now.
@immutable
class HomeProtection {
  const HomeProtection._({
    required this.running,
    required this.starting,
    required this.localProxy,
    required this.tone,
    required this.badge,
    required this.badgeAlerts,
    required this.title,
    required this.detail,
    required this.note,
    required this.canReauthorize,
    required this.canAllowDirect,
    required this.canLockDown,
    required this.recovery,
    required this.canAbandon,
  });

  /// [status] is null until the Core first answers a run.
  factory HomeProtection.read(
    ProviderReader read,
    AppLocalizations appLocalizations,
    GuardStatus? status,
  ) {
    final running = read(isRunUpProvider);
    final starting =
        !running && (read(isStartProvider) || read(runStartingProvider));
    final core = read(coreHandlerProvider);
    final localProxy = !core.guardsTraffic;
    // Strict mode holds the block with no run, and the Core says so.
    final strictStopped = !running && read(strictHoldsProvider);
    final state = running
        ? status?.state ?? GuardState.off
        : strictStopped
        ? read(coreGuardStateProvider)
        : GuardState.off;
    final authorization = read(authorizedTunEnableProvider);
    final unprotected = read(unprotectedProvider);
    final unauthorized =
        authorization != TunAuthorizationState.authorized &&
        (unprotected && authorization != TunAuthorizationState.none ||
            state == GuardState.exposed &&
                system.isDesktop &&
                !read(safeModeProvider));
    final askAgain = unauthorized && authorization.canAskAgain;
    final refusal = unauthorized
        ? authorization.blocker(appLocalizations) ??
              (askAgain ? appLocalizations.coreNotAuthorized : null)
        : null;
    final recovery = running
        ? RecoveryPhase.none
        : read(runRecoveryProvider.select((state) => state.phase));
    final canLockDown =
        running &&
        status?.state == GuardState.off &&
        read(systemLockdownReadableProvider);
    final routerMode = read(routerModeProvider) == RouterModeState.on;
    final connecting = starting || running && !localProxy && status == null;
    final (
      tone,
      badge,
      alerts,
      title,
      detail,
      note,
    ) = recovery != RecoveryPhase.none
        ? _describeLostRun(
            appLocalizations,
            read(runRecoveryProvider),
            blocked: read(lostRunBlockedProvider),
            localProxy: localProxy,
          )
        : _describe(
            appLocalizations,
            state: state,
            running: running,
            connecting: connecting,
            localProxy: localProxy,
            routerMode: routerMode,
            hostOwnsTun: core.hostOwnsTun,
            canLockDown: canLockDown,
            opened: read(strictOpenedProvider),
            paused: read(
              appSettingProvider.select((state) => state.protectionPaused),
            ),
            unprotected: unprotected,
            serverGone: running && read(serverGoneProvider),
          );
    final restartNote = !connecting && read(restartUnguardedProvider)
        ? appLocalizations.restartUnguarded
        : null;
    return HomeProtection._(
      running: running,
      starting: starting,
      localProxy: localProxy,
      tone: tone,
      badge: badge,
      badgeAlerts: alerts,
      title: title,
      detail: detail,
      note: recovery == RecoveryPhase.none
          ? refusal ?? note ?? restartNote ?? (routerMode ? detail : null)
          : note,
      canReauthorize: askAgain,
      canAllowDirect: strictStopped && state == GuardState.blocked,
      canLockDown: canLockDown,
      recovery: recovery,
      canAbandon:
          recovery == RecoveryPhase.gaveUp &&
          !strictStopped &&
          read(lostRunBlockedProvider),
    );
  }

  static (ProtectionTone, Glyph, bool, String, String, String?)
  _describeLostRun(
    AppLocalizations l,
    RunRecoveryState recovery, {
    required bool blocked,
    required bool localProxy,
  }) {
    final gaveUp = recovery.phase == RecoveryPhase.gaveUp;
    return (
      gaveUp ? ProtectionTone.idle : ProtectionTone.busy,
      blocked ? AppGlyphs.lock : AppGlyphs.warning,
      gaveUp || !blocked,
      recovery.phase.label(l, blocked: blocked),
      blocked
          ? l.guardBlockedDesc
          : localProxy
          ? l.localProxyUnprotectedDesc
          : l.guardExposedDesc,
      recovery.phase.label(l, blocked: blocked, reason: recovery.reason),
    );
  }

  static (ProtectionTone, Glyph, bool, String, String, String?) _describe(
    AppLocalizations l, {
    required GuardState state,
    required bool running,
    required bool connecting,
    required bool localProxy,
    required bool routerMode,
    required bool hostOwnsTun,
    required bool canLockDown,
    required bool opened,
    required bool paused,
    required bool unprotected,
    required bool serverGone,
  }) {
    const idle = ProtectionTone.idle;
    const busy = ProtectionTone.busy;
    const on = ProtectionTone.on;
    const danger = ProtectionTone.danger;
    const lock = AppGlyphs.lock;
    const open = AppGlyphs.lockOpen;
    const warning = AppGlyphs.warning;
    final local = l.localProxyUnprotectedDesc;
    if (connecting) return (busy, lock, false, l.connecting, '', null);
    if (serverGone && state != GuardState.exposed) {
      final gone = l.serverGone;
      return (danger, warning, true, l.guardBlocked, gone, gone);
    }
    if (!running && routerMode) {
      return (idle, open, true, l.routerMode, l.routerModeActive, null);
    }
    if (localProxy) {
      return running
          ? (on, warning, true, l.connected, local, local)
          : (idle, open, false, l.guardOff, local, null);
    }
    return switch (state) {
      GuardState.protected => (
        on,
        lock,
        false,
        l.guardProtected,
        l.guardProtectedDesc,
        null,
      ),
      GuardState.blocked when !running => (
        idle,
        lock,
        false,
        l.guardHeld,
        l.guardHeldDesc,
        l.guardHeld,
      ),
      GuardState.blocked => (
        busy,
        lock,
        false,
        l.guardBlocked,
        l.guardBlockedDesc,
        l.guardBlocked,
      ),
      GuardState.exposed => (
        danger,
        warning,
        true,
        l.guardExposed,
        l.guardExposedDesc,
        l.guardExposed,
      ),
      GuardState.off when hostOwnsTun => (
        running ? on : idle,
        running ? lock : open,
        false,
        running ? l.connected : l.guardOff,
        l.guardTunnelDesc,
        canLockDown ? l.systemLockdownOff : null,
      ),
      GuardState.off when opened => (
        idle,
        open,
        true,
        l.guardAllowedUntilRestart,
        l.guardAllowedDesc,
        l.guardAllowedUntilRestart,
      ),
      GuardState.off when paused => (
        idle,
        open,
        true,
        l.protectionPaused,
        l.protectionPausedDesc,
        l.protectionPaused,
      ),
      GuardState.off when unprotected => (
        idle,
        open,
        true,
        l.guardOff,
        l.guardOffUnprotectedDesc,
        null,
      ),
      GuardState.off => (idle, open, false, l.guardOff, l.guardOffDesc, null),
    };
  }

  final bool running;
  final bool starting;
  final bool localProxy;
  final ProtectionTone tone;
  final Glyph badge;
  final bool badgeAlerts;
  final String title;
  final String detail;

  /// The one line the page spells out, for a state the user has to act on or
  /// did not ask for.
  final String? note;
  final bool canReauthorize;
  final bool canAllowDirect;

  /// The run has no kill switch, and Android's VPN settings can add one.
  final bool canLockDown;

  /// Where a run its Core lost stands, over anything else there is to say.
  final RecoveryPhase recovery;

  /// The block of a lost run holds, and a disconnect opens it.
  final bool canAbandon;

  String get spoken => detail.isEmpty ? title : '$title\n$detail';

  bool get repairs => running && canReauthorize;
}
