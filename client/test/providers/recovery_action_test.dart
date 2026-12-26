import 'dart:async';

import 'package:fl_clash/common/app_localizations.dart';
import 'package:fl_clash/common/exception.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/desktop/concord_service.dart';
import 'package:fl_clash/core/desktop/lifecycle.dart';
import 'package:fl_clash/core/desktop/model.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod/riverpod.dart';

import '../core/desktop/fakes.dart';
import '../helpers/test_profiles.dart';

/// Restarts at the times it is asked to, each ending the way [outcome] says.
class _CoreAction extends CoreAction {
  final DateTime Function() now;
  final restarts = <DateTime>[];

  /// What a restart fails with; null brings the run up.
  String? outcome = 'no core';
  Completer<void>? gate;

  _CoreAction(this.now);

  @override
  Future<bool> restartCore({bool relaunch = false}) async {
    restarts.add(now());
    await gate?.future;
    if (outcome case final message?) throw MessageException(message);
    ref.read(recoveryActionProvider.notifier).onRunUp();
    return true;
  }
}

class _SetupAction extends SetupAction {
  var stillAuthorized = true;

  @override
  Future<bool> coreStillAuthorized() async => stillAuthorized;

  @override
  Future<void> setCoreRunning(bool running) async {}

  @override
  void resetCoreTraffic() {}
}

void main() {
  late _CoreAction core;
  late _SetupAction setup;
  late ProviderContainer container;
  late RecoveryAction recovery;
  late DateTime lostAt;

  setUp(() => loadAppLocalizations(const Locale('en')));

  RecoveryPhase phase() => container.read(runRecoveryProvider).phase;

  /// Seconds after the last loss that the Core was asked to restart.
  List<int> tries() => [
    for (final at in core.restarts) at.difference(lostAt).inSeconds,
  ];

  void testRecovery(
    String description,
    Future<void> Function(WidgetTester) body,
  ) {
    testWidgets(description, (tester) async {
      final transport = FakeDesktopCoreTransport();
      final concord = ConcordService.test(
        DesktopCoreLifecycle(
          transport: transport,
          launcherResolver: MutableLauncherResolver(
            FakeLauncher(owner: CoreProcessOwner.direct, pid: 1),
          ),
        ),
        transport,
      );
      addTearDown(concord.close);
      core = _CoreAction(tester.binding.clock.now);
      setup = _SetupAction();
      container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(concord)),
          coreActionProvider.overrideWith(() => core),
          setupActionProvider.overrideWith(() => setup),
          profilesProvider.overrideWith(TestProfiles.new),
          authorizedTunEnableProvider.overrideWithBuild(
            (_, _) => TunAuthorizationState.authorized,
          ),
        ],
      );
      recovery = container.read(recoveryActionProvider.notifier);
      try {
        await body(tester);
      } finally {
        container.dispose();
      }
    });
  }

  void lose(WidgetTester tester, [String reason = 'gone']) {
    lostAt = tester.binding.clock.now();
    core.restarts.clear();
    recovery.onRunLost(reason);
  }

  testRecovery('a lost run is tried at once, then ever later, and given up on '
      'with the reason', (tester) async {
    lose(tester);
    expect(phase(), RecoveryPhase.reconnecting);

    await tester.pump(const Duration(seconds: 14));
    expect(tries(), [0, 1, 5]);
    expect(phase(), RecoveryPhase.reconnecting);

    await tester.pump(const Duration(minutes: 30));
    expect(tries(), [0, 1, 5, 15]);
    expect(container.read(runRecoveryProvider), (
      phase: RecoveryPhase.gaveUp,
      reason: 'no core',
    ));
  });

  testRecovery('a crash soon after coming back goes on counting, and one after '
      'a steady run starts over', (tester) async {
    core.outcome = null;
    lose(tester);
    await tester.pump(Duration.zero);
    expect(tries(), [0]);
    expect(phase(), RecoveryPhase.none);
    expect(recovery.announcesCrash, isFalse);

    await tester.pump(const Duration(seconds: 30));
    lose(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tries(), [1]);

    await tester.pump(const Duration(minutes: 1));
    expect(recovery.announcesCrash, isTrue);
    lose(tester);
    await tester.pump(Duration.zero);
    expect(tries(), [0]);
  });

  testRecovery('a Core that keeps crashing is given up on with what it last '
      'said', (tester) async {
    core.outcome = null;
    var crashes = 0;
    while (phase() != RecoveryPhase.gaveUp && crashes < 10) {
      lose(tester, 'crash ${++crashes}');
      await tester.pump(const Duration(seconds: 12));
    }

    expect(crashes, 5);
    expect(container.read(runRecoveryProvider).reason, 'crash 5');
    await tester.pump(const Duration(minutes: 30));
    expect(core.restarts, isEmpty);
  });

  testRecovery('a stop between two tries is the last word', (tester) async {
    lose(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tries(), [0, 1]);

    await setup.setRunning(false);
    expect(phase(), RecoveryPhase.none);
    expect(setup.wantsRunning, isFalse);
    await tester.pump(const Duration(minutes: 30));
    expect(tries(), [0, 1]);
  });

  testRecovery('a stop during a try outlives how the try ends', (tester) async {
    final gate = core.gate = Completer<void>();
    lose(tester);
    await tester.pump(Duration.zero);
    expect(tries(), [0]);

    await setup.setRunning(false);
    gate.complete();
    await tester.pump(const Duration(minutes: 30));
    expect(tries(), [0]);
    expect(phase(), RecoveryPhase.none);
  });

  testRecovery('another profile starts over at once, and what the old one '
      'still had coming changes nothing', (tester) async {
    lose(tester);
    await tester.pump(const Duration(seconds: 2));
    final gate = core.gate = Completer<void>();
    await tester.pump(const Duration(seconds: 4));
    expect(tries(), [0, 1, 5]);

    core.gate = null;
    core.outcome = 'new profile refused';
    recovery.reconnect();
    gate.complete();
    await tester.pump(const Duration(seconds: 2));
    expect(tries(), [0, 1, 5, 6, 7]);
    expect(phase(), RecoveryPhase.reconnecting);

    await tester.pump(const Duration(minutes: 30));
    expect(tries(), [0, 1, 5, 6, 7, 11, 21]);
    expect(container.read(runRecoveryProvider), (
      phase: RecoveryPhase.gaveUp,
      reason: 'new profile refused',
    ));

    core.outcome = null;
    recovery.reconnect();
    await tester.pump(Duration.zero);
    expect(phase(), RecoveryPhase.none);
  });

  testRecovery('only the user pressing for it asks an administrator', (
    tester,
  ) async {
    setup.stillAuthorized = false;
    lose(tester);
    await tester.pump(const Duration(minutes: 30));
    expect(core.restarts, isEmpty);
    expect(container.read(runRecoveryProvider), (
      phase: RecoveryPhase.gaveUp,
      reason: currentAppLocalizations.reconnectNeedsAdmin,
    ));

    core.outcome = null;
    recovery.reconnect(mayAsk: true);
    await tester.pump(Duration.zero);
    expect(core.restarts, hasLength(1));
    expect(phase(), RecoveryPhase.none);
  });
}
