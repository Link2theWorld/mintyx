import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/release_asset.dart';
import 'package:fl_clash/common/release_signature.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/desktop/helper_client.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show UncontrolledProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' show join;
import 'package:riverpod/misc.dart' show Override;
import 'package:riverpod/riverpod.dart';

import '../helpers/app_paths.dart';
import '../helpers/preferences.dart';
import '../helpers/test_app.dart';

class MockCoreHandlerInterface extends Mock implements CoreHandlerInterface {}

class _MockWindowPort extends Mock implements WindowPort {}

typedef _Install = ({String tag, bool relaunch, bool unattended});

class _RecordingCommonAction extends CommonAction {
  final installs = <_Install>[];

  @override
  Future<bool> startInstall(
    UpdateReady download, {
    required bool relaunch,
    required bool unattended,
  }) async {
    installs.add((
      tag: download.tag,
      relaunch: relaunch,
      unattended: unattended,
    ));
    return false;
  }
}

class _StrictSystemAction extends SystemAction {
  final allowCalls = <bool>[];

  @override
  Future<bool> allowDirect({required bool stopFirst}) async {
    allowCalls.add(stopFirst);
    return true;
  }
}

class _RecordingSetupAction extends SetupAction {
  final runs = <bool>[];
  var reauthorizations = 0;

  @override
  Future<bool> setRunning(bool running, {bool initialize = false}) async {
    runs.add(running);
    return true;
  }

  @override
  Future<void> reauthorizeCore() async => reauthorizations++;
}

class _RecordingRecoveryAction extends RecoveryAction {
  final reconnects = <bool>[];

  @override
  void reconnect({bool mayAsk = false}) => reconnects.add(mayAsk);
}

class _StrictCommonAction extends CommonAction {
  FutureOr<bool> offAllowed = false;
  bool? confirmed = true;
  StrictChoice? choice;
  int asked = 0;
  int confirmations = 0;

  @override
  Future<StrictChoice?> showStrictDisconnectChoice() async {
    asked++;
    return choice;
  }

  @override
  Future<bool> strictOffAsAdministrator() async => offAllowed;

  @override
  Future<bool?> confirmStrictMode(List<String> lan) async {
    confirmations++;
    return confirmed;
  }
}

class _HelperUpdateAdapter implements HttpClientAdapter {
  _HelperUpdateAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => handler(options);

  @override
  void close({bool force = false}) {}
}

class _LinuxConcordUpdateAction extends CommonAction {
  _LinuxConcordUpdateAction(this._helper);

  final HelperClient _helper;

  @override
  bool get usesLinuxConcordHelperUpdate => true;

  @override
  HelperClient get updateHelperClient => _helper;
}

class _WindowsHelperUpdateAction extends CommonAction {
  _WindowsHelperUpdateAction(
    this._helper, {
    bool concord = false,
    Request? requestClient,
  }) : _concord = concord,
       _requestClient = requestClient;

  final HelperClient _helper;
  final bool _concord;
  final Request? _requestClient;
  VerifiedLaunchResult launchResult = VerifiedLaunchResult.launched;
  final launches = <(String path, String arguments, String sha256)>[];
  final failures = <(String tag, String message)>[];

  @override
  bool get usesWindowsConcordHelperUpdate => _concord;

  @override
  bool get usesHelperUpdate => true;

  @override
  HelperClient get updateHelperClient => _helper;

  @override
  Request get updateRequest => _requestClient ?? super.updateRequest;

  @override
  Future<VerifiedLaunchResult> launchWindowsInstaller(
    String path,
    String arguments, {
    required String expectedSha256,
  }) async {
    launches.add((path, arguments, expectedSha256));
    return launchResult;
  }

  @override
  Future<void> showUpdateFailure(String tag, String message) async {
    failures.add((tag, message));
  }
}

class _WindowsFallbackUpdateAction extends CommonAction {
  _WindowsFallbackUpdateAction({Request? requestClient})
    : _requestClient = requestClient;

  final Request? _requestClient;
  VerifiedLaunchResult launchResult = VerifiedLaunchResult.launched;
  final launches = <(String path, String arguments, String sha256)>[];
  final failures = <(String tag, String message)>[];

  @override
  bool get usesHelperUpdate => false;

  @override
  Request get updateRequest => _requestClient ?? super.updateRequest;

  @override
  Future<VerifiedLaunchResult> launchWindowsInstaller(
    String path,
    String arguments, {
    required String expectedSha256,
  }) async {
    launches.add((path, arguments, expectedSha256));
    return launchResult;
  }

  @override
  Future<void> showUpdateFailure(String tag, String message) async {
    failures.add((tag, message));
  }
}

const runningVersion = '0.8.96';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockCoreHandlerInterface core;

  setUpAll(() {
    core = MockCoreHandlerInterface();
    globalState.packageInfo = PackageInfo(
      appName: 'FlClash',
      packageName: 'com.follow.clash',
      version: runningVersion,
      buildNumber: '1',
    );
  });

  setUp(() => reset(core));

  ProviderContainer buildContainer({List<Override> overrides = const []}) {
    final container = ProviderContainer(
      overrides: [
        coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        ...overrides,
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  group('CommonAction.updateMode', () {
    test('advances through every mode and wraps back to the first', () {
      final container = buildContainer();
      final action = container.read(commonActionProvider.notifier);
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.values.first));

      final seen = <Mode>[container.read(patchClashConfigProvider).mode];
      for (var i = 0; i < Mode.values.length; i++) {
        action.updateMode();
        seen.add(container.read(patchClashConfigProvider).mode);
      }

      expect(seen.sublist(0, Mode.values.length), Mode.values);
      expect(seen.last, Mode.values.first, reason: 'wraps after the last mode');
    });
  });

  group('CommonAction.updateSpeedStatistics', () {
    test('toggles the tray title flag both ways', () {
      final container = buildContainer();
      final action = container.read(commonActionProvider.notifier);
      final initial = container.read(appSettingProvider).showTrayTitle;

      action.updateSpeedStatistics();
      expect(container.read(appSettingProvider).showTrayTitle, !initial);

      action.updateSpeedStatistics();
      expect(container.read(appSettingProvider).showTrayTitle, initial);
    });
  });

  group('CommonAction.updateTraffic', () {
    test('records the sampled traffic and the running total', () async {
      final container = buildContainer();
      container
          .read(appSettingProvider.notifier)
          .update((state) => state.copyWith(onlyStatisticsProxy: true));
      when(
        () => core.getTraffic(true),
      ).thenAnswer((_) async => const Traffic(up: 10, down: 20));
      when(
        () => core.getTotalTraffic(true),
      ).thenAnswer((_) async => const Traffic(up: 100, down: 200));

      await container.read(commonActionProvider.notifier).updateTraffic();

      expect(container.read(trafficsProvider).list.last.up, 10);
      expect(container.read(trafficsProvider).list.last.down, 20);
      expect(
        container.read(totalTrafficProvider),
        const Traffic(up: 100, down: 200),
      );
      verify(() => core.getTraffic(true)).called(1);
      verify(() => core.getTotalTraffic(true)).called(1);
    });

    test('records each node rates and adds its bytes to what it carried '
        'before', () async {
      await mockPreferences({'node_usage': '{"Tokyo":{"up":1,"down":1}}'});
      final container = buildContainer();
      container.read(nodeUsageProvider);
      await pumpEventQueue();
      when(() => core.getNodeTraffic()).thenAnswer(
        (_) async => const {
          'Tokyo': NodeTraffic(up: 5, down: 7, upload: 50, download: 70),
          'Osaka': NodeTraffic(upload: 3),
        },
      );

      await container.read(commonActionProvider.notifier).updateTraffic();

      expect(container.read(nodeSpeedsProvider), const {
        'Tokyo': Traffic(up: 5, down: 7),
      });
      expect(container.read(nodeUsageProvider), const {
        'Tokyo': Traffic(up: 51, down: 71),
        'Osaka': Traffic(up: 3),
      });

      container.read(nodeUsageProvider.notifier).reset('Tokyo');
      await pumpEventQueue();
      expect(await preferences.getNodeUsage(), const {'Osaka': Traffic(up: 3)});
    });

    test('the first traffic sample counts before quotas are loaded', () async {
      await mockPreferences({
        'server_quotas': '{"a.example":{"resetDay":1,"limitGb":10}}',
      });
      final container = buildContainer();
      container.read(groupsProvider.notifier).value = const [
        Group(
          name: 'Myntra',
          type: GroupType.Selector,
          all: [Proxy(name: 'A', type: 'Naive', server: 'a.example')],
        ),
      ];
      when(() => core.getNodeTraffic()).thenAnswer(
        (_) async => const {'A': NodeTraffic(upload: 10, download: 20)},
      );

      await container.read(commonActionProvider.notifier).updateTraffic();
      await pumpEventQueue();
      final quota = container.read(serverQuotasProvider)['a.example'];
      expect(quota?.usedAt(DateTime.now()), 30);
    });

    test('reloading usage discards pending edits from the old state', () async {
      await mockPreferences({'node_usage': '{"A":{"up":1,"down":2}}'});
      final container = buildContainer();
      container.read(nodeUsageProvider.notifier).reset('A');
      container.invalidate(nodeUsageProvider);
      container.read(nodeUsageProvider);
      await pumpEventQueue();
      expect(container.read(nodeUsageProvider), const {
        'A': Traffic(up: 1, down: 2),
      });
    });

    test('a reset before restore keeps only later bytes', () async {
      await mockPreferences({
        'node_usage': '{"A":{"up":1,"down":2},"B":{"up":3,"down":4}}',
      });
      final container = buildContainer();
      final usage = container.read(nodeUsageProvider.notifier);
      usage.reset('A');
      usage.add(const {'A': Traffic(up: 5)});
      await pumpEventQueue();

      expect(container.read(nodeUsageProvider), const {
        'A': Traffic(up: 5),
        'B': Traffic(up: 3, down: 4),
      });
    });

    test(
      'quota edits made during restore keep saved usage and persist',
      () async {
        await mockPreferences({
          'server_quotas':
              '{"a":{"resetDay":1,"limitGb":10,"days":{"2026-01-01":5}},'
              '"b":{"resetDay":2,"limitGb":10}}',
        });
        final container = buildContainer();
        container.read(serverQuotasProvider.notifier)
          ..set('a', resetDay: 3, limitGb: 15)
          ..remove('b');
        await pumpEventQueue();

        final quotas = container.read(serverQuotasProvider);
        expect(quotas.keys, ['a']);
        expect(quotas['a']!.days, {'2026-01-01': 5});
        expect(quotas['a']!.limitGb, 15);
        expect(await preferences.getServerQuotas(), quotas);
      },
    );

    test('adds the bytes of every node of a server with a quota to that '
        'server on the day they moved, hidden carriers included', () async {
      String day(DateTime at) =>
          '${at.year}-${at.month.toString().padLeft(2, '0')}'
          '-${at.day.toString().padLeft(2, '0')}';
      final now = DateTime.now();
      final yesterday = DateTime(now.year, now.month, now.day - 1, 12);
      await mockPreferences({
        'server_quotas':
            '{"a.example":{"resetDay":1,"limitGb":10,'
            '"days":{"${day(now)}":5}}}',
      });
      final container = buildContainer();
      container.read(serverQuotasProvider);
      await pumpEventQueue();
      container.read(groupsProvider.notifier).value = const [
        Group(
          name: 'Myntra',
          type: GroupType.Selector,
          all: [
            Proxy(name: 'A naive', type: 'Naive', server: 'a.example'),
            Proxy(name: 'B naive', type: 'Naive', server: 'b.example'),
          ],
        ),
        Group(
          name: 'hidden',
          type: GroupType.Selector,
          hidden: true,
          all: [Proxy(name: 'A hy2', type: 'Hysteria2', server: 'a.example')],
        ),
      ];
      when(() => core.getNodeTraffic()).thenAnswer(
        (_) async => {
          'A naive': const NodeTraffic(upload: 10, download: 20),
          'A hy2': NodeTraffic(
            download: 40,
            quarterHours: {yesterday.millisecondsSinceEpoch ~/ 1000: 40},
          ),
          'B naive': const NodeTraffic(upload: 99),
        },
      );

      await container.read(commonActionProvider.notifier).updateTraffic();

      final quotas = container.read(serverQuotasProvider);
      expect(quotas.keys, ['a.example']);
      expect(quotas['a.example']!.days, {day(now): 35, day(yesterday): 40});
    });

    test('swallows a core failure and leaves the total untouched', () async {
      final container = buildContainer();
      final before = container.read(totalTrafficProvider);
      when(() => core.getTraffic(any())).thenThrow(StateError('core down'));

      await expectLater(
        container.read(commonActionProvider.notifier).updateTraffic(),
        completes,
      );
      expect(container.read(totalTrafficProvider), before);
    });

    test('does not record a total when only the total call fails', () async {
      final container = buildContainer();
      final before = container.read(totalTrafficProvider);
      when(
        () => core.getTraffic(any()),
      ).thenAnswer((_) async => const Traffic(up: 1, down: 2));
      when(() => core.getTotalTraffic(any())).thenThrow(StateError('boom'));

      await container.read(commonActionProvider.notifier).updateTraffic();

      expect(container.read(trafficsProvider).list.last.up, 1);
      expect(container.read(totalTrafficProvider), before);
    });

    test(
      'drops concurrent in-flight updates while one is in progress',
      () async {
        final container = buildContainer();
        final completer = Completer<Traffic>();
        when(() => core.getTraffic(any())).thenAnswer((_) => completer.future);
        when(
          () => core.getTotalTraffic(any()),
        ).thenAnswer((_) => completer.future);

        final first = container
            .read(commonActionProvider.notifier)
            .updateTraffic();
        final second = container
            .read(commonActionProvider.notifier)
            .updateTraffic();

        await expectLater(second, completes);
        completer.complete(const Traffic(up: 5, down: 10));
        await first;

        verify(() => core.getTraffic(any())).called(1);
        verify(() => core.getTotalTraffic(any())).called(1);
      },
    );
  });

  group('CommonAction.autoUpdate', () {
    test('returns without a network call when the setting is off', () async {
      final container = buildContainer();
      container
          .read(appSettingProvider.notifier)
          .update((state) => state.copyWith(autoUpdate: false));

      await expectLater(
        container.read(commonActionProvider.notifier).autoUpdate(),
        completion(isFalse),
      );
    });
  });

  group('CoreAction.syncProtectionPaused', () {
    Future<bool> syncRefused(GuardStatus status) async {
      final container = buildContainer();
      container
          .read(appSettingProvider.notifier)
          .update((state) => state.copyWith(protectionPaused: true));
      when(
        () => core.pauseGuard(true),
      ).thenAnswer((_) async => throw StateError('refused'));
      when(core.getGuardStatus).thenAnswer((_) async => status);

      await container.read(coreActionProvider.notifier).syncProtectionPaused();

      return container.read(appSettingProvider).protectionPaused;
    }

    test('drops a pause the Core refuses while the block holds', () async {
      expect(await syncRefused(const GuardStatus()), isFalse);
    });

    test('keeps a pause the Core already took', () async {
      expect(await syncRefused(const GuardStatus(paused: true)), isTrue);
    });
  });

  group('CommonAction strict mode', () {
    late _StrictSystemAction systemAction;
    late _RecordingSetupAction setupAction;

    ProviderContainer strictContainer({
      required bool running,
      bool strict = true,
      CommonAction? common,
      List<Override> extra = const [],
    }) {
      systemAction = _StrictSystemAction();
      setupAction = _RecordingSetupAction();
      return buildContainer(
        overrides: [
          systemActionProvider.overrideWith(() => systemAction),
          setupActionProvider.overrideWith(() => setupAction),
          isStartProvider.overrideWithValue(running),
          strictHoldsProvider.overrideWithValue(strict),
          strictModeSupportedProvider.overrideWithValue(true),
          if (common != null) commonActionProvider.overrideWith(() => common),
          ...extra,
        ],
      );
    }

    Future<_StrictCommonAction> disconnect(
      StrictChoice? choice, {
      bool strict = true,
    }) async {
      final common = _StrictCommonAction()..choice = choice;
      final container = strictContainer(
        running: true,
        strict: strict,
        common: common,
      );
      globalState.container = container;
      container.read(commonActionProvider.notifier).toggleRunning();
      await pumpEventQueue();
      return common;
    }

    test('a strict disconnect can keep the block without asking', () async {
      await disconnect(StrictChoice.keepBlocked);

      expect(setupAction.runs, [false]);
      expect(systemAction.allowCalls, isEmpty);
    });

    test(
      'a strict disconnect lets traffic out through the allowance',
      () async {
        await disconnect(StrictChoice.allowDirect);

        expect(systemAction.allowCalls, [true]);
        expect(setupAction.runs, isEmpty);
      },
    );

    test('a cancelled strict disconnect keeps the run', () async {
      final common = await disconnect(null);

      expect(common.asked, 1);
      expect(setupAction.runs, isEmpty);
      expect(systemAction.allowCalls, isEmpty);
    });

    test('outside strict mode a disconnect asks nobody', () async {
      final common = await disconnect(null, strict: false);

      expect(common.asked, 0);
      expect(setupAction.runs, [false]);
    });

    test('the switch ends a run being reconnected, strictly or not', () async {
      for (final strict in [false, true]) {
        final common = _StrictCommonAction()..choice = StrictChoice.keepBlocked;
        final container = strictContainer(
          running: false,
          strict: strict,
          common: common,
        );
        globalState.container = container;
        container.read(runRecoveryProvider.notifier).value = (
          phase: RecoveryPhase.reconnecting,
          reason: '',
        );
        container.read(commonActionProvider.notifier).toggleRunning();
        await pumpEventQueue();

        expect(common.asked, strict ? 1 : 0);
        expect(setupAction.runs, [false]);
      }
    });

    test('the switch tries again for a run that was given up on', () async {
      final recovery = _RecordingRecoveryAction();
      final container = strictContainer(
        running: false,
        extra: [recoveryActionProvider.overrideWith(() => recovery)],
      );
      container.read(runRecoveryProvider.notifier).value = (
        phase: RecoveryPhase.gaveUp,
        reason: 'gone',
      );
      container.read(commonActionProvider.notifier).toggleRunning();

      expect(recovery.reconnects, [true]);
      expect(setupAction.runs, isEmpty);
    });

    test('strict mode refuses a pause before asking anyone', () async {
      final container = strictContainer(running: false);

      await container
          .read(commonActionProvider.notifier)
          .setProtectionPaused(true);

      expect(container.read(appSettingProvider).protectionPaused, isFalse);
      verifyNever(() => core.pauseGuard(any()));
    });

    test('Concord pause does not change protection or connection', () async {
      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(
            CoreController.concord('unused'),
          ),
          setupActionProvider.overrideWith(() => _RecordingSetupAction()),
          isStartProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);
      final action = container.read(commonActionProvider.notifier);
      await action.setProtectionPaused(true);
      await action.setProtectionPaused(false);
      expect(container.read(appSettingProvider).protectionPaused, isFalse);
      expect(
        (container.read(setupActionProvider.notifier) as _RecordingSetupAction)
            .runs,
        isEmpty,
      );
    });

    test('strict mode turns off only through an administrator', () async {
      final common = _StrictCommonAction();
      final container = strictContainer(running: false, common: common);
      when(
        core.getGuardStatus,
      ).thenAnswer((_) async => const GuardStatus(strict: true));

      await container.read(commonActionProvider.notifier).setStrictMode(false);

      expect(container.read(strictModeProvider), isTrue);
      expect(setupAction.runs, isEmpty);
      verifyNever(() => core.setGuardStrict(any()));

      final prompt = Completer<bool>();
      common.offAllowed = prompt.future;
      when(() => core.setGuardStrict(false)).thenAnswer((_) async {
        when(core.getGuardStatus).thenAnswer((_) async => const GuardStatus());
      });
      final change = container
          .read(commonActionProvider.notifier)
          .setStrictMode(false);
      expect(container.read(strictModeSwitchProvider), (
        value: false,
        busy: true,
        enabled: false,
      ));
      prompt.complete(true);
      await change;

      expect(container.read(strictModeProvider), isFalse);
      expect(container.read(strictModeSwitchProvider), (
        value: false,
        busy: false,
        enabled: true,
      ));
      expect(setupAction.runs, [false]);
    });

    test('a strict mode on its way takes one request, and shows once it holds '
        'whatever is left to do', () async {
      final common = _StrictCommonAction();
      final container = strictContainer(running: true, common: common);
      final answer = Completer<void>();
      when(() => core.setLanAllowList(const [])).thenAnswer((_) async {});
      when(() => core.setGuardStrict(true)).thenAnswer((_) => answer.future);
      when(
        core.getGuardStatus,
      ).thenAnswer((_) async => const GuardStatus(strict: true));
      final reported = container.read(strictModeProvider.notifier)
        ..value = false;
      final action = container.read(commonActionProvider.notifier);
      ({bool value, bool busy, bool enabled}) shown() =>
          container.read(strictModeSwitchProvider);

      final change = action.setStrictMode(true);
      expect(shown(), (value: false, busy: false, enabled: true));
      unawaited(action.setStrictMode(true));
      await pumpEventQueue();
      expect(shown(), (value: true, busy: true, enabled: false));

      unawaited(action.setStrictMode(false));
      reported.value = false;
      expect(shown(), (value: true, busy: true, enabled: false));

      reported.value = true;
      expect(shown(), (value: true, busy: false, enabled: false));

      answer.complete();
      await change;
      expect(shown(), (value: true, busy: false, enabled: true));
      expect(common.confirmations, 1);
      verify(() => core.setGuardStrict(true)).called(1);
    });

    test('strict mode turns on over IPC once the user confirms', () async {
      final common = _StrictCommonAction()..confirmed = false;
      final container = strictContainer(running: false, common: common);
      when(() => core.setLanAllowList(const [])).thenAnswer((_) async {});
      when(() => core.setGuardStrict(true)).thenAnswer((_) async {});
      when(
        core.getGuardStatus,
      ).thenAnswer((_) async => const GuardStatus(strict: true));

      await container.read(commonActionProvider.notifier).setStrictMode(true);

      verifyNever(() => core.setGuardStrict(true));

      common.confirmed = true;
      container
          .read(appSettingProvider.notifier)
          .update((state) => state.copyWith(protectionPaused: true));
      await container.read(commonActionProvider.notifier).setStrictMode(true);

      verifyInOrder([
        () => core.setLanAllowList(const []),
        () => core.setGuardStrict(true),
      ]);
      expect(container.read(strictModeProvider), isTrue);
      expect(container.read(appSettingProvider).protectionPaused, isFalse);
    });

    void refuseStrict() {
      when(() => core.setLanAllowList(const [])).thenAnswer((_) async {});
      when(
        () => core.setGuardStrict(true),
      ).thenThrow(StateError('pfctl: /dev/pf: Permission denied'));
      when(core.getGuardStatus).thenAnswer((_) async => const GuardStatus());
    }

    List<String> recordBanners() {
      loadAppLocalizations(const Locale('en'));
      final banners = <String>[];
      final print = debugPrint;
      debugPrint = (message, {wrapWidth}) {
        const prefix = '[APP] banner: ';
        if (message != null && message.startsWith(prefix)) {
          banners.add(message.substring(prefix.length));
        }
      };
      addTearDown(() => debugPrint = print);
      return banners;
    }

    test('a strict mode that holds though its request failed is no '
        'failure', () async {
      final banners = recordBanners();
      refuseStrict();
      when(
        core.getGuardStatus,
      ).thenAnswer((_) async => const GuardStatus(strict: true));
      final container = strictContainer(
        running: false,
        common: _StrictCommonAction(),
      );

      await container.read(commonActionProvider.notifier).setStrictMode(true);

      expect(container.read(strictModeProvider), isTrue);
      expect(banners, isEmpty);
    });

    test('a strict mode the Core cannot hold says why', () async {
      final banners = recordBanners();
      refuseStrict();

      for (final (state, banner) in [
        (
          TunAuthorizationState.unauthorized,
          currentAppLocalizations.strictModeUnavailable,
        ),
        (
          TunAuthorizationState.notAdmin,
          currentAppLocalizations.coreNeedsAdminAccount,
        ),
      ]) {
        banners.clear();
        final container = strictContainer(
          running: false,
          common: _StrictCommonAction(),
        );
        container.read(authorizedTunEnableProvider.notifier).value = state;

        await container.read(commonActionProvider.notifier).setStrictMode(true);

        expect(banners, [banner], reason: '$state');
        expect(container.read(strictModeSwitchProvider), (
          value: false,
          busy: false,
          enabled: true,
        ));
      }
    });

    testWidgets('the strict mode banner authorizes the Core again', (
      tester,
    ) async {
      loadAppLocalizations(const Locale('en'));
      refuseStrict();
      final container = strictContainer(
        running: false,
        common: _StrictCommonAction(),
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(child: SizedBox.shrink()),
        ),
      );

      await container.read(commonActionProvider.notifier).setStrictMode(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(
        find.text(currentAppLocalizations.strictModeUnavailable),
      );

      expect(setupAction.reauthorizations, 1);
    });
  });

  group('CommonAction ready update', () {
    late _RecordingCommonAction action;
    late ProviderContainer container;

    setUp(() {
      action = _RecordingCommonAction();
      container = buildContainer(
        overrides: [commonActionProvider.overrideWith(() => action)],
      );
      container.read(commonActionProvider);
      container.read(updateDownloadStateProvider.notifier).value =
          const UpdateReady('v9.9.9', 'setup.exe');
    });

    void setAutoUpdate(bool enabled) => container
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(autoUpdate: enabled));

    test('a deferred update installs as the app quits', () async {
      action.deferUpdateToExit();
      await action.startDeferredUpdate();

      expect(action.installs, [
        (tag: 'v9.9.9', relaunch: false, unattended: true),
      ]);
    });

    test('a window that will not hide still lets the app quit', () async {
      final port = windowPort = _MockWindowPort();
      addTearDown(() => windowPort = null);
      when(port.hide).thenAnswer((_) async => throw StateError('refused'));
      action.deferUpdateToExit();

      await expectLater(action.startDeferredUpdate(), completes);
    });

    test('quitting installs nothing once automatic updates are off', () async {
      action.deferUpdateToExit();
      setAutoUpdate(false);
      await action.startDeferredUpdate();

      expect(action.installs, isEmpty);
    });

    test('turning automatic updates off cancels the deferral', () async {
      action.deferUpdateToExit();
      setAutoUpdate(false);
      setAutoUpdate(true);
      await action.startDeferredUpdate();

      expect(action.installs, isEmpty);
    });

    test('quitting installs nothing after the download is gone', () async {
      action.deferUpdateToExit();
      container.read(updateDownloadStateProvider.notifier).value = null;
      await action.startDeferredUpdate();

      expect(action.installs, isEmpty);
    });

    test('only an update that was installed moves the rollback on', () async {
      await mockPreferences();
      for (final (installed, previous) in [
        ('concord-v0.1.0', null),
        ('concord-v0.2.0', 'concord-v0.1.0'),
        ('concord-v0.2.0', 'concord-v0.1.0'),
        ('concord-v0.3.0', 'concord-v0.2.0'),
      ]) {
        await action.noteReplacedRelease(installed);
        expect(await preferences.getPreviousRelease(), previous);
      }
    });

    test('startInstall routes Windows fallback through verified launch and '
        'fails closed on missing or mismatched digests', () async {
      loadAppLocalizations(const Locale('en'));
      final directory = await Directory.systemTemp.createTemp('update-');
      addTearDown(() => directory.delete(recursive: true));
      await useAppPaths(directory);
      final installer = File(join(directory.path, 'setup.exe'));
      await installer.writeAsString('verified');
      final digest = await fileSha256(installer.path);

      final fallback = _WindowsFallbackUpdateAction();
      final container = buildContainer(
        overrides: [commonActionProvider.overrideWith(() => fallback)],
      );
      container.read(commonActionProvider);
      final download = UpdateReady('v9.9.9', installer.path, sha256: digest);
      container.read(updateDownloadStateProvider.notifier).value = download;

      expect(
        await fallback.startInstall(
          download,
          relaunch: true,
          unattended: false,
        ),
        isTrue,
      );
      expect(fallback.launches.single.$1, installer.path);
      expect(fallback.launches.single.$3, digest);
      expect(fallback.failures, isEmpty);

      fallback.launchResult = VerifiedLaunchResult.failed;
      expect(
        await fallback.startInstall(
          download,
          relaunch: true,
          unattended: false,
        ),
        isFalse,
      );
      expect(fallback.failures.last, (
        'v9.9.9',
        currentAppLocalizations.updateInstallFailed,
      ));
      expect(container.read(updateDownloadStateProvider), download);

      fallback.launchResult = VerifiedLaunchResult.notVerified;
      expect(
        await fallback.startInstall(
          download,
          relaunch: true,
          unattended: false,
        ),
        isFalse,
      );
      expect(fallback.failures.last, (
        'v9.9.9',
        currentAppLocalizations.updateNotVerified,
      ));
      expect(container.read(updateDownloadStateProvider), isNull);

      fallback.launches.clear();
      final missingDigest = UpdateReady('v9.9.9', installer.path);
      container.read(updateDownloadStateProvider.notifier).value =
          missingDigest;
      expect(
        await fallback.startInstall(
          missingDigest,
          relaunch: true,
          unattended: false,
        ),
        isFalse,
      );
      expect(fallback.launches, isEmpty);
      expect(fallback.failures.last, (
        'v9.9.9',
        currentAppLocalizations.updateNotVerified,
      ));
      expect(container.read(updateDownloadStateProvider), isNull);
    });

    test('reinstallConcord passes verified SHA-256 to verified launch and '
        'cleans rollback dir when unverified', () async {
      loadAppLocalizations(const Locale('en'));
      final directory = await Directory.systemTemp.createTemp('rollback-');
      addTearDown(() => directory.delete(recursive: true));
      await useAppPaths(directory);
      final previousAssetResolver = resolveSelfUpdateAsset;
      addTearDown(() => resolveSelfUpdateAsset = previousAssetResolver);
      const windowsAsset = (
        os: ReleaseOs.windows,
        arch: ReleaseArch.amd64,
        form: ReleaseForm.setup,
        extension: 'exe',
      );
      resolveSelfUpdateAsset = () => windowsAsset;

      const tag = 'concord-v4.4.4';
      final assetName = updateAssetName(tag, windowsAsset);
      final payload = utf8.encode('rollback-installer');
      final fixture = await File(
        join(directory.path, 'fixture'),
      ).writeAsBytes(payload);
      final digest = await fileSha256(fixture.path);
      final sums = utf8.encode('$digest  $assetName\n');
      final key = await newReleaseSigningKey();
      final signature = await signReleaseChecksums(sums, key.privateKeySeed);
      final client = Request(updatePublicKey: key.publicKey)
        ..releaseDio.httpClientAdapter = _HelperUpdateAdapter((options) {
          final file = options.uri.pathSegments.last;
          if (file == assetName) {
            return ResponseBody.fromBytes(payload, HttpStatus.ok);
          }
          if (file == updateChecksumsName(tag)) {
            return ResponseBody.fromBytes(sums, HttpStatus.ok);
          }
          if (file == updateSignatureName(tag)) {
            return ResponseBody.fromString(signature, HttpStatus.ok);
          }
          return ResponseBody.fromString('', HttpStatus.notFound);
        });

      final fallback = _WindowsFallbackUpdateAction(requestClient: client);
      final container = buildContainer(
        overrides: [commonActionProvider.overrideWith(() => fallback)],
      );
      container.read(commonActionProvider);

      expect(await fallback.reinstallConcord(tag), isTrue);
      expect(fallback.launches.single.$3, digest);

      fallback.launchResult = VerifiedLaunchResult.notVerified;
      expect(await fallback.reinstallConcord(tag), isFalse);
      expect(
        Directory(join(await appPath.updateDirPath, 'rollback')).existsSync(),
        isFalse,
      );
    });

    test('without automatic updates only the user installs', () async {
      setAutoUpdate(false);
      await action.installUpdate(unattended: true);
      expect(action.installs, isEmpty);

      await action.installUpdate();
      expect(action.installs, [
        (tag: 'v9.9.9', relaunch: true, unattended: false),
      ]);
    });
  });

  group('CommonAction Helper update', () {
    const helperPath = '/usr/libexec/myntra-concord/MyntraConcordHelper';
    late Future<bool> Function(Uri uri) previousLauncher;

    setUp(() {
      previousLauncher = launchReleasePage;
    });

    tearDown(() {
      launchReleasePage = previousLauncher;
    });

    HelperClient fakeHelper({
      required Map<String, Object?>? status,
      int postStatus = HttpStatus.ok,
      Map<String, Object?> postBody = const {
        'version': '0.2.0',
        'kind': 'upgrade',
      },
      List<Map<String, Object?>>? posts,
    }) {
      final dio = Dio()
        ..httpClientAdapter = _HelperUpdateAdapter((options) {
          if (options.path.endsWith('/ping')) {
            return ResponseBody.fromString(
              helperPath,
              HttpStatus.ok,
              headers: {
                helperProtocolVersionHeader: [helperProtocolVersion],
              },
            );
          }
          if (options.path.endsWith('/update') && options.method == 'GET') {
            if (status == null) {
              return ResponseBody.fromString('', HttpStatus.notFound);
            }
            return ResponseBody.fromString(
              jsonEncode(status),
              HttpStatus.ok,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }
          if (options.path.endsWith('/update') && options.method == 'POST') {
            posts?.add(Map<String, Object?>.from(options.data as Map));
            return ResponseBody.fromString(
              jsonEncode(postBody),
              postStatus,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }
          return ResponseBody.fromString('', HttpStatus.notFound);
        });
      return HelperClient(
        dio: dio,
        baseUrl: 'http://MyntraConcordHelper',
        expectedHelperPath: () => helperPath,
        readCoreSha256: () async => '0' * 64,
      );
    }

    test(
      'installs unattended only when Helper reports an installed RPM',
      () async {
        final readyContainer = buildContainer(
          overrides: [
            commonActionProvider.overrideWith(
              () => _LinuxConcordUpdateAction(
                fakeHelper(
                  status: {
                    'installed': '0.1.0',
                    'previous': null,
                    'installedRetained': true,
                  },
                ),
              ),
            ),
          ],
        );
        expect(
          await readyContainer
              .read(commonActionProvider.notifier)
              .installsUnattended(),
          isTrue,
        );

        final unpackagedContainer = buildContainer(
          overrides: [
            commonActionProvider.overrideWith(
              () => _LinuxConcordUpdateAction(
                fakeHelper(
                  status: {
                    'installed': null,
                    'previous': null,
                    'installedRetained': false,
                  },
                ),
              ),
            ),
          ],
        );
        expect(
          await unpackagedContainer
              .read(commonActionProvider.notifier)
              .installsUnattended(),
          isFalse,
        );
      },
    );

    test(
      'delegates install to Helper and falls back to release page when unavailable',
      () async {
        final posts = <Map<String, Object?>>[];
        final container = buildContainer(
          overrides: [
            commonActionProvider.overrideWith(
              () => _LinuxConcordUpdateAction(
                fakeHelper(
                  status: {
                    'installed': '0.1.0',
                    'previous': null,
                    'installedRetained': true,
                  },
                  posts: posts,
                ),
              ),
            ),
          ],
        );
        const ready = UpdateReady(
          'concord-v0.2.0',
          '/tmp/concord/Myntra-Concord-0.2.0-linux-amd64.rpm',
        );

        expect(
          await container
              .read(commonActionProvider.notifier)
              .startInstall(ready, relaunch: true, unattended: false),
          isTrue,
        );
        expect(posts, [
          {
            'version': '0.2.0',
            'pid': pid,
            'source': '/tmp/concord',
            'relaunch': true,
          },
        ]);

        final launched = <Uri>[];
        launchReleasePage = (uri) async {
          launched.add(uri);
          return true;
        };
        final fallbackContainer = buildContainer(
          overrides: [
            commonActionProvider.overrideWith(
              () => _LinuxConcordUpdateAction(
                fakeHelper(
                  status: {
                    'installed': '0.1.0',
                    'previous': null,
                    'installedRetained': true,
                  },
                  postStatus: HttpStatus.conflict,
                  postBody: {
                    'code': 'updateUnavailable',
                    'message': 'dnf unavailable',
                  },
                ),
              ),
            ),
          ],
        );
        fallbackContainer.read(updateDownloadStateProvider.notifier).value =
            ready;

        expect(
          await fallbackContainer
              .read(commonActionProvider.notifier)
              .startInstall(ready, relaunch: true, unattended: false),
          isFalse,
        );
        expect(launched, [
          Uri.https('github.com', '/$repository/releases/tag/concord-v0.2.0'),
        ]);
        expect(fallbackContainer.read(updateDownloadStateProvider), isNull);
      },
    );

    test(
      'discovers and executes rollback through Linux Concord Helper',
      () async {
        final posts = <Map<String, Object?>>[];
        final container = buildContainer(
          overrides: [
            commonActionProvider.overrideWith(
              () => _LinuxConcordUpdateAction(
                fakeHelper(
                  status: {
                    'installed': '0.2.0',
                    'previous': '0.1.0-pre.1.2',
                    'installedRetained': true,
                  },
                  postBody: {'version': '0.1.0-pre.1.2', 'kind': 'rollback'},
                  posts: posts,
                ),
              ),
            ),
          ],
        );
        final action = container.read(commonActionProvider.notifier);

        expect(await action.rollbackRelease(), 'concord-v0.1.0-pre.1+2');
        expect(
          await action.startRollback(
            'concord-v0.1.0-pre.1+2',
            'concord-v0.2.0',
          ),
          isTrue,
        );
        expect(posts, [
          {'version': '0.1.0-pre.1.2', 'pid': pid, 'relaunch': true},
        ]);
      },
    );

    test('Windows installsUnattended requires recorded installed version and '
        'blocks unattended elevated launch when null', () async {
      loadAppLocalizations(const Locale('en'));
      for (final concord in [false, true]) {
        final posts = <Map<String, Object?>>[];
        final unrecorded = _WindowsHelperUpdateAction(
          fakeHelper(
            status: {
              'installed': null,
              'previous': null,
              'installedRetained': false,
            },
            posts: posts,
          ),
          concord: concord,
        );
        final unrecordedContainer = buildContainer(
          overrides: [commonActionProvider.overrideWith(() => unrecorded)],
        );
        expect(
          await unrecordedContainer
              .read(commonActionProvider.notifier)
              .installsUnattended(),
          isFalse,
          reason: 'concord=$concord installed=null',
        );
        expect(
          await unrecordedContainer
              .read(commonActionProvider.notifier)
              .startInstall(
                const UpdateReady('concord-v0.2.0', 'setup.exe', sha256: 'a'),
                relaunch: true,
                unattended: true,
              ),
          isFalse,
        );
        expect(posts, isEmpty);
        expect(unrecorded.launches, isEmpty);

        final recorded = _WindowsHelperUpdateAction(
          fakeHelper(
            status: {
              'installed': '0.1.0',
              'previous': null,
              'installedRetained': true,
            },
          ),
          concord: concord,
        );
        final recordedContainer = buildContainer(
          overrides: [commonActionProvider.overrideWith(() => recorded)],
        );
        expect(
          await recordedContainer
              .read(commonActionProvider.notifier)
              .installsUnattended(),
          isTrue,
          reason: 'concord=$concord installed=0.1.0',
        );
      }
    });

    test(
      'Windows Concord prefers Helper rollback over stored preference',
      () async {
        await mockPreferences({'previous_release': 'concord-v0.0.9'});
        final posts = <Map<String, Object?>>[];
        final windowsConcord = _WindowsHelperUpdateAction(
          fakeHelper(
            status: {
              'installed': '0.2.0',
              'previous': '0.1.0-pre.1.2',
              'installedRetained': true,
            },
            postBody: {'version': '0.1.0-pre.1.2', 'kind': 'rollback'},
            posts: posts,
          ),
          concord: true,
        );
        final container = buildContainer(
          overrides: [commonActionProvider.overrideWith(() => windowsConcord)],
        );
        final action = container.read(commonActionProvider.notifier);

        expect(await action.rollbackRelease(), 'concord-v0.1.0-pre.1+2');
        expect(
          await action.startRollback(
            'concord-v0.1.0-pre.1+2',
            'concord-v0.2.0',
          ),
          isTrue,
        );
        expect(posts, [
          {'version': '0.1.0-pre.1.2', 'pid': pid, 'relaunch': true},
        ]);
        expect(windowsConcord.launches, isEmpty);
      },
    );

    test('Windows Concord falls back to preference and verified reinstall when '
        'Helper is unavailable or holds no retained release', () async {
      loadAppLocalizations(const Locale('en'));
      final directory = await Directory.systemTemp.createTemp(
        'win-concord-rollback-',
      );
      addTearDown(() => directory.delete(recursive: true));
      await useAppPaths(directory);
      final previousAssetResolver = resolveSelfUpdateAsset;
      addTearDown(() => resolveSelfUpdateAsset = previousAssetResolver);
      const windowsAsset = (
        os: ReleaseOs.windows,
        arch: ReleaseArch.amd64,
        form: ReleaseForm.setup,
        extension: 'exe',
      );
      resolveSelfUpdateAsset = () => windowsAsset;

      const tag = 'concord-v0.1.0';
      await mockPreferences({'previous_release': tag});
      final assetName = updateAssetName(tag, windowsAsset);
      final payload = utf8.encode('rollback-installer');
      final fixture = await File(
        join(directory.path, 'fixture'),
      ).writeAsBytes(payload);
      final digest = await fileSha256(fixture.path);
      final sums = utf8.encode('$digest  $assetName\n');
      final key = await newReleaseSigningKey();
      final signature = await signReleaseChecksums(sums, key.privateKeySeed);
      Request makeClient() =>
          Request(updatePublicKey: key.publicKey)
            ..releaseDio.httpClientAdapter = _HelperUpdateAdapter((options) {
              final file = options.uri.pathSegments.last;
              if (file == assetName) {
                return ResponseBody.fromBytes(payload, HttpStatus.ok);
              }
              if (file == updateChecksumsName(tag)) {
                return ResponseBody.fromBytes(sums, HttpStatus.ok);
              }
              if (file == updateSignatureName(tag)) {
                return ResponseBody.fromString(signature, HttpStatus.ok);
              }
              return ResponseBody.fromString('', HttpStatus.notFound);
            });

      for (final status in <Map<String, Object?>?>[
        null,
        {'installed': null, 'previous': null, 'installedRetained': false},
        {'installed': '0.2.0', 'previous': null, 'installedRetained': true},
      ]) {
        final posts = <Map<String, Object?>>[];
        final windowsConcord = _WindowsHelperUpdateAction(
          fakeHelper(status: status, posts: posts),
          concord: true,
          requestClient: makeClient(),
        );
        final container = buildContainer(
          overrides: [commonActionProvider.overrideWith(() => windowsConcord)],
        );
        final action = container.read(commonActionProvider.notifier);

        expect(await action.rollbackRelease(), tag);
        expect(await action.startRollback(tag, 'concord-v0.2.0'), isTrue);
        expect(posts, isEmpty);
        expect(windowsConcord.launches.single.$3, digest);
      }

      final unavailablePosts = <Map<String, Object?>>[];
      final unavailable = _WindowsHelperUpdateAction(
        fakeHelper(
          status: {
            'installed': '0.2.0',
            'previous': '0.1.0',
            'installedRetained': true,
          },
          postStatus: HttpStatus.conflict,
          postBody: {'code': 'updateUnavailable', 'message': 'store missing'},
          posts: unavailablePosts,
        ),
        concord: true,
        requestClient: makeClient(),
      );
      final unavailableContainer = buildContainer(
        overrides: [commonActionProvider.overrideWith(() => unavailable)],
      );
      expect(
        await unavailableContainer
            .read(commonActionProvider.notifier)
            .startRollback(tag, 'concord-v0.2.0'),
        isTrue,
      );
      expect(unavailablePosts, hasLength(1));
      expect(unavailable.launches.single.$3, digest);

      final failedPosts = <Map<String, Object?>>[];
      final failed = _WindowsHelperUpdateAction(
        fakeHelper(
          status: {
            'installed': '0.2.0',
            'previous': '0.1.0',
            'installedRetained': true,
          },
          postStatus: HttpStatus.internalServerError,
          postBody: {'code': 'updateFailed', 'message': 'launch error'},
          posts: failedPosts,
        ),
        concord: true,
        requestClient: makeClient(),
      );
      final failedContainer = buildContainer(
        overrides: [commonActionProvider.overrideWith(() => failed)],
      );
      expect(
        await failedContainer
            .read(commonActionProvider.notifier)
            .startRollback(tag, 'concord-v0.2.0'),
        isFalse,
      );
      expect(failedPosts, hasLength(1));
      expect(failed.launches, isEmpty);
    });
  });
}
