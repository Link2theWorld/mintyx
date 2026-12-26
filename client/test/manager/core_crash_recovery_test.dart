import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/app_localizations.dart';
import 'package:fl_clash/common/exception.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/desktop/concord_service.dart';
import 'package:fl_clash/core/desktop/concord_session_rpc.dart';
import 'package:fl_clash/core/desktop/launcher.dart';
import 'package:fl_clash/core/desktop/lifecycle.dart';
import 'package:fl_clash/core/desktop/model.dart';
import 'package:fl_clash/core/event.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/manager/core_manager.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../core/desktop/fake_concord_helper.dart';
import '../core/desktop/fakes.dart';
import '../helpers/app_paths.dart';
import '../helpers/preferences.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

const _failsToLaunch = ProcessException('concord', [], 'gone', 2);

/// Hands out Cores that connect as they launch, as the real ones do.
final class _Launcher implements CoreProcessLauncher {
  final FakeDesktopCoreTransport transport;
  int launches = 0;
  ProcessException? error;

  /// The launch whose Core dies as its engine starts.
  int? diesAt;

  _Launcher(this.transport);

  @override
  Future<CoreProcessLease> start({
    required String sessionId,
    required String address,
  }) async {
    final generation = ++launches;
    if (error case final error?) throw error;
    transport.connect(pid: generation, generation: generation);
    return _Lease(transport, sessionId, generation);
  }
}

final class _Lease implements CoreProcessLease {
  final FakeDesktopCoreTransport transport;

  @override
  final String sessionId;

  @override
  final int pid;

  const _Lease(this.transport, this.sessionId, this.pid);

  @override
  CoreProcessOwner get owner => CoreProcessOwner.helper;

  @override
  Future<CoreProcessStopResult> stop(Duration timeout) async {
    if (transport.connection?.generation == pid) transport.disconnect(pid);
    return const CoreProcessStopResult(stopped: true, exitConfirmed: true);
  }
}

/// Builds each profile as one with a TUN, without the database.
class _SetupAction extends SetupAction {
  final String home;
  final applied = <int?>[];
  int? refused;

  _SetupAction(this.home);

  @override
  Future<bool> coreStillAuthorized() async => true;

  @override
  Future<AuthorizeCode> authorizeCore() => fail('asked for an administrator');

  @override
  Future<bool> applyProfile({
    bool silence = false,
    bool force = false,
    Future<void> Function()? preloadInvoke,
  }) async {
    final id = ref.read(currentProfileIdProvider);
    applied.add(id);
    if (id == refused) throw const MessageException('refused');
    await ref
        .read(coreHandlerProvider)
        .setupConfig(
          params: SetupParams(
            selectedMap: const {},
            options: const CoreOptions(testUrl: ''),
            base: SetupBase(
              path: p.join(home, '$id.yaml'),
              overlay: 'tun: {enable: true}\n',
            ),
          ),
          preloadInvoke: preloadInvoke,
        );
    return true;
  }
}

class _SystemAction extends SystemAction {
  @override
  Future<bool> allowDirectAsAdministrator() async => true;
}

void main() {
  // Its events run where it was first read, so not on one test's clock.
  setUpAll(() => coreEventManager);

  late Directory home;
  late FakeDesktopCoreTransport transport;
  late _Launcher launcher;
  late FakeConcordHelper helper;
  late ConcordService service;
  late _SetupAction setup;
  late ProviderContainer container;

  setUp(() async {
    loadAppLocalizations(const Locale('en'));
    home = await Directory.systemTemp.createTemp('core_crash_recovery');
    addTearDown(() => home.delete(recursive: true));
    await useAppPaths(home);
    await mockPreferences();
    transport = FakeDesktopCoreTransport()..ready();
    launcher = _Launcher(transport);
    helper = FakeConcordHelper();
    service = ConcordService.test(
      DesktopCoreLifecycle(
        transport: transport,
        launcherResolver: MutableLauncherResolver(launcher),
      ),
      transport,
      guard: helper.client,
    );
    addTearDown(service.close);
    var engine = 'configured';
    transport.onSend = (raw) {
      final request = jsonDecode(raw) as ConcordJson;
      final id = request['id'];
      if (id == null) return;
      final method = request['method'] as String;
      if (method == 'core.init') engine = 'configured';
      if (method == 'engine.start') {
        if (launcher.launches == launcher.diesAt) {
          return transport.disconnect(launcher.launches);
        }
        engine = 'running';
      }
      if (method == 'engine.stop') engine = 'configured';
      transport.addJson({
        'jsonrpc': '2.0',
        'id': id,
        'result': switch (method) {
          'core.hello' => {
            'protocol': 1,
            'methods': ['config.apply', 'engine.state'],
            'limits': {'maxMessage': 4096},
          },
          'core.capabilities' => {
            'features': {'tun': true},
            'proxyTypes': ['ss'],
            'ruleTypes': ['MATCH'],
          },
          'config.general' => {'mixedPort': 0, 'fellBack': false},
          'engine.state' => {
            'sub': 1,
            'snapshot': {'state': engine},
          },
          'config.validate' => {'issues': <Object?>[]},
          'config.apply' => {'warnings': <Object?>[]},
          'profile.preview' => {'document': 'rules: [MATCH,REJECT]\n'},
          _ when method.endsWith('.watch') => {'sub': 100 + (id as int)},
          _ => <String, Object?>{},
        },
      });
    };
    setup = _SetupAction(home.path);
    container = ProviderContainer(
      overrides: [
        coreHandlerProvider.overrideWithValue(CoreController.scoped(service)),
        setupActionProvider.overrideWith(() => setup),
        systemActionProvider.overrideWith(_SystemAction.new),
        currentProfileIdProvider.overrideWithBuild((_, _) => 1),
        profilesProvider.overrideWith(TestProfiles.new),
        initProvider.overrideWithBuild((_, _) => true),
        authorizedTunEnableProvider.overrideWithBuild(
          (_, _) => TunAuthorizationState.authorized,
        ),
      ],
    );
    globalState.container = container;
    container.read(setupActionProvider);
  });

  Future<void> until(WidgetTester tester, bool Function() done) =>
      tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(seconds: 5));
        while (!done() && DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 5));
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        expect(done(), isTrue);
      });

  bool up() =>
      container.read(isStartProvider) &&
      container.read(coreStatusProvider) == CoreStatus.connected;

  Future<void> connect(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const HostApp(home: CoreManager(child: SizedBox())),
      ),
    );
    await tester.runAsync(() async {
      await container.read(coreActionProvider.notifier).startCore();
      await setup.setRunning(true, initialize: true);
    });
    expect(up(), isTrue);
    expect(helper.state, 'protected');
  }

  /// The TUN goes with the Core, and the block stays.
  void crash() {
    helper
      ..state = 'blocked'
      ..tunLate = 1;
    transport.disconnect(launcher.launches);
  }

  Future<void> disconnect(WidgetTester tester) =>
      tester.runAsync(() => setup.setRunning(false));

  /// Ends the timers a test left, ahead of the check for pending ones.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.pump(Duration.zero);
  }

  Future<void> pick(WidgetTester tester, int profileId) => tester.runAsync(
    () async =>
        container.read(currentProfileIdProvider.notifier).value = profileId,
  );

  /// Past the try that would come next.
  Future<void> wait(WidgetTester tester) => tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    await tester.pump(const Duration(milliseconds: 1500));
  });

  RecoveryPhase phase() => container.read(runRecoveryProvider).phase;

  testWidgets('a run whose Core dies comes back behind the block', (
    tester,
  ) async {
    await connect(tester);
    final seen = <(RecoveryPhase, bool)>[];
    container.listen(
      runRecoveryProvider,
      (_, next) =>
          seen.add((next.phase, container.read(lostRunBlockedProvider))),
    );

    crash();
    await until(tester, () => launcher.launches == 2 && up());

    expect(seen, [
      (RecoveryPhase.reconnecting, true),
      (RecoveryPhase.none, false),
    ]);
    expect(helper.state, 'protected');
    expect(helper.requests, isNot(contains('pause')));
    await finish(tester);
  });

  testWidgets('a disconnect after the crash opens the block and nothing comes '
      'back', (tester) async {
    await connect(tester);
    launcher.error = _failsToLaunch;
    crash();
    await until(tester, () => launcher.launches == 2);
    expect(phase(), RecoveryPhase.reconnecting);
    expect(helper.requests, isNot(contains('pause')));

    launcher.error = null;
    await disconnect(tester);
    await wait(tester);
    expect(phase(), RecoveryPhase.none);
    expect(container.read(isStartProvider), isFalse);
    expect(launcher.launches, 2);
    expect(helper.state, 'exposed');
    await finish(tester);
  });

  testWidgets('another subscription picked while reconnecting is the one that '
      'comes up, and a disconnect after it still wins', (tester) async {
    await connect(tester);
    launcher.error = _failsToLaunch;
    crash();
    await until(tester, () => launcher.launches == 2);
    setup.applied.clear();

    launcher.error = null;
    await pick(tester, 2);
    await until(tester, up);
    expect(setup.applied, isNotEmpty);
    expect(setup.applied, everyElement(2));
    expect(phase(), RecoveryPhase.none);
    expect(helper.state, 'protected');
    expect(helper.requests, isNot(contains('pause')));

    launcher.error = _failsToLaunch;
    crash();
    await until(tester, () => launcher.launches == 4);
    await pick(tester, 3);
    await until(tester, () => launcher.launches == 5);
    expect(helper.requests, isNot(contains('pause')));
    await disconnect(tester);
    launcher.error = null;
    await wait(tester);
    expect(phase(), RecoveryPhase.none);
    expect(container.read(isStartProvider), isFalse);
    expect(launcher.launches, 5);
    expect(helper.state, 'exposed');
    await finish(tester);
  });

  testWidgets('a subscription that will not start leaves the machine blocked, '
      'and picking one that does brings the run up', (tester) async {
    await connect(tester);
    setup.refused = 2;
    crash();
    await pick(tester, 2);
    await until(tester, () => setup.applied.where((id) => id == 2).length == 2);

    expect(container.read(isStartProvider), isFalse);
    expect(phase(), RecoveryPhase.reconnecting);
    expect(helper.state, 'blocked');
    expect(helper.requests, isNot(contains('pause')));

    await pick(tester, 3);
    await until(tester, up);
    expect(helper.state, 'protected');
    expect(helper.requests, isNot(contains('pause')));
    await finish(tester);
  });

  testWidgets('a Core that dies as it comes up opens no block', (tester) async {
    await connect(tester);
    crash();
    launcher.diesAt = 2;
    await until(tester, () => launcher.launches == 3 && up());

    expect(helper.state, 'protected');
    expect(helper.requests, isNot(contains('pause')));
    await finish(tester);
  });

  testWidgets('an administrator can let traffic out of the strict block a lost '
      'run left', (tester) async {
    await connect(tester);
    helper
      ..strictLan = const []
      ..allowance = true;
    launcher.error = _failsToLaunch;
    crash();
    await until(tester, () => launcher.launches == 2);

    final allowed = await tester.runAsync(
      () => container
          .read(systemActionProvider.notifier)
          .allowDirect(stopFirst: false),
    );
    expect(allowed, isTrue);
    expect(helper.requests.last, 'allow-direct');
    expect(phase(), RecoveryPhase.none);
    await finish(tester);
  });
}
