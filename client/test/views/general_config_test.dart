import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/desktop/concord_service.dart';
import 'package:fl_clash/core/desktop/lifecycle.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:fl_clash/views/config/general.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../core/desktop/fake_concord_helper.dart';
import '../core/desktop/fakes.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

class _Lifecycle extends Mock implements DesktopCoreLifecycleController {}

class _ConfirmedCommonAction extends CommonAction {
  @override
  Future<bool?> confirmStrictMode(List<String> lan) async => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: [profilesProvider.overrideWith(TestProfiles.new)],
    );
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(1000, 3000);
  });

  tearDown(() => container.dispose());

  Future<void> pumpGeneralView(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(child: GeneralView()),
      ),
    );
    await tester.pumpAndSettle();
  }

  PatchClashConfig config() => container.read(patchClashConfigProvider);

  testWidgets('keeps the update settings off the requests group', (
    tester,
  ) async {
    await pumpGeneralView(tester);
    final l = currentAppLocalizations;

    expect(find.widgetWithText(ListHeader, l.requests), findsOneWidget);
    expect(find.text(l.userAgent), findsOneWidget);
    expect(find.text(l.checkCertificate), findsOneWidget);
    expect(find.text(l.checkCertificateDesc), findsOneWidget);
    expect(find.text(l.autoUpdate), findsNothing);
    expect(find.text(l.updateChannel), findsNothing);
  });

  testWidgets('says when a restart comes up unblocked', (tester) async {
    await pumpGeneralView(tester);
    final l = currentAppLocalizations;
    expect(find.text(l.restartUnguarded), findsNothing);

    container.read(noBootGuardProvider.notifier).value = true;
    await tester.pumpAndSettle();
    expect(find.text(l.restartUnguarded), findsOneWidget);
    expect(find.text(l.restartUnguardedDesc), findsOneWidget);

    container
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(protectionPaused: true));
    await tester.pumpAndSettle();
    expect(find.text(l.restartUnguarded), findsNothing);
  });

  testWidgets('lists no override until one is added', (tester) async {
    await pumpGeneralView(tester);
    final l = currentAppLocalizations;

    expect(find.text(l.tcpConcurrent), findsNothing);
    expect(find.text(l.testUrl), findsNothing);
    expect(find.textContaining(l.generalOverrideDesc), findsOneWidget);

    await tester.tap(find.text(l.addOverrideEntry));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.tcpConcurrent));
    await tester.pumpAndSettle();
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    expect(config().generalOverrideKeys, {GeneralOverrideKey.tcpConcurrent});
    expect(config().tcpConcurrent, defaultClashConfig.tcpConcurrent);
    expect(find.text(l.tcpConcurrent), findsOneWidget);
  });

  testWidgets('removing an override resets its value', (tester) async {
    container
        .read(patchClashConfigProvider.notifier)
        .update(
          (state) => state.copyWith(
            tcpConcurrent: !defaultClashConfig.tcpConcurrent,
            generalOverrideKeys: {GeneralOverrideKey.tcpConcurrent},
          ),
        );
    await pumpGeneralView(tester);
    final l = currentAppLocalizations;
    expect(find.text(l.tcpConcurrent), findsOneWidget);

    await tester.tap(find.byTooltip(l.remove));
    await tester.pumpAndSettle();

    expect(config().generalOverrideKeys, isEmpty);
    expect(config().tcpConcurrent, defaultClashConfig.tcpConcurrent);
    expect(find.text(l.tcpConcurrent), findsNothing);
  });

  void guard({FakeConcordHelper? helper, List<Override> extra = const []}) {
    final lifecycle = _Lifecycle();
    when(() => lifecycle.crashEvents).thenAnswer((_) => const Stream.empty());
    final core = CoreController.scoped(
      ConcordService.test(
        lifecycle,
        FakeDesktopCoreTransport.connected(),
        guard: (helper ?? FakeConcordHelper()).client,
      ),
    );
    container.dispose();
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        coreHandlerProvider.overrideWithValue(core),
        ...extra,
      ],
    );
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(1000, 3000);
  }

  testWidgets('strict mode moves at once while the Helper is slow, wherever '
      'it was pressed, and goes back when the Helper fails', (tester) async {
    final helper = FakeConcordHelper();
    guard(
      helper: helper,
      extra: [
        commonActionProvider.overrideWith(_ConfirmedCommonAction.new),
        strictModeSupportedProvider.overrideWithValue(true),
        strictModeProvider.overrideWithBuild((_, _) => false),
      ],
    );
    await pumpGeneralView(tester);
    final row = find.widgetWithText(
      ListItem<dynamic>,
      currentAppLocalizations.strictMode,
    );
    final spinner = find.descendant(
      of: row,
      matching: find.byType(ActivityIndicator),
    );
    void shows({required bool on, required bool busy}) {
      final toggle = find.descendant(of: row, matching: find.byType(Switch));
      expect(tester.widget<Switch>(toggle).value, on);
      expect(spinner, busy ? findsOneWidget : findsNothing);
    }

    for (final error in ['guardFailed', null]) {
      final answer = Completer<void>();
      helper
        ..requests.clear()
        ..strictDelay = answer.future
        ..strictRefusal = error;
      shows(on: false, busy: false);
      unawaited(
        container.read(commonActionProvider.notifier).setStrictMode(true),
      );
      await tester.pump();
      await tester.pump();
      shows(on: true, busy: true);
      await tester.tap(row, warnIfMissed: false);
      await tester.pump();
      answer.complete();
      await tester.pumpAndSettle();
      expect(helper.requests, ['strict']);
      shows(on: error == null, busy: false);
    }
  });

  group('the local port', () {
    testWidgets('has no switch in safe mode or when unguarded', (tester) async {
      container.dispose();
      container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(TestProfiles.new),
          safeModeProvider.overrideWithValue(true),
        ],
      );
      globalState.container = container;
      container.read(viewSizeProvider.notifier).value = const Size(1000, 3000);

      await pumpGeneralView(tester);
      final l = currentAppLocalizations;
      expect(find.text(l.localPort), findsNothing);
      expect(find.text(l.port), findsOneWidget);
      expect(container.read(updateParamsProvider).mixedPort, defaultMixedPort);
    });

    testWidgets('is closed on standard desktop until it is turned on', (
      tester,
    ) async {
      await pumpGeneralView(tester);
      final l = currentAppLocalizations;
      if (!system.isDesktop) {
        expect(find.text(l.localPort), findsNothing);
        expect(find.text(l.port), findsOneWidget);
        return;
      }
      expect(find.text(l.localPort), findsOneWidget);
      expect(find.text(l.port), findsNothing);
      expect(container.read(updateParamsProvider).mixedPort, 0);

      await tester.tap(find.text(l.localPort));
      await tester.pumpAndSettle();
      expect(container.read(networkSettingProvider).localPort, isTrue);
      expect(find.text(l.port), findsOneWidget);
      expect(container.read(updateParamsProvider).mixedPort, defaultMixedPort);
    });

    testWidgets('is closed on guarded Concord until it is turned on', (
      tester,
    ) async {
      guard();
      await pumpGeneralView(tester);
      final l = currentAppLocalizations;
      expect(find.text(l.port), findsNothing);
      expect(container.read(updateParamsProvider).mixedPort, 0);

      await tester.tap(find.text(l.localPort));
      await tester.pumpAndSettle();
      expect(container.read(networkSettingProvider).localPort, isTrue);
      expect(find.text(l.port), findsOneWidget);
      expect(container.read(updateParamsProvider).mixedPort, defaultMixedPort);
    });

    testWidgets('stays open for the system proxy', (tester) async {
      guard();
      container
          .read(networkSettingProvider.notifier)
          .update((state) => state.copyWith(systemProxy: true));
      await pumpGeneralView(tester);
      final l = currentAppLocalizations;
      expect(find.text(l.localPortSystemProxy), findsOneWidget);
      expect(find.text(l.port), findsOneWidget);

      await tester.tap(find.text(l.localPort));
      await tester.pumpAndSettle();
      expect(container.read(networkSettingProvider).localPort, isFalse);
      expect(container.read(updateParamsProvider).mixedPort, defaultMixedPort);
    });
  });

  testWidgets('keeps the external controller off this page', (tester) async {
    await pumpGeneralView(tester);

    expect(find.text('External controller'), findsNothing);
    expect(find.text('External controller secret'), findsNothing);
  });

  testWidgets('IPv6 is not offered as an override', (tester) async {
    await pumpGeneralView(tester);

    await tester.tap(find.text(currentAppLocalizations.addOverrideEntry));
    await tester.pumpAndSettle();

    expect(find.text(currentAppLocalizations.tcpConcurrent), findsOneWidget);
    expect(find.text('IPv6'), findsNothing);
  });

  testWidgets('the test URL takes only a URL', (tester) async {
    container
        .read(patchClashConfigProvider.notifier)
        .update(
          (state) =>
              state.copyWith(generalOverrideKeys: {GeneralOverrideKey.testUrl}),
        );
    await pumpGeneralView(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.text(l.testUrl));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'not a url');
    await tester.tap(find.text(l.submit));
    await tester.pumpAndSettle();
    expect(find.text(l.urlTip(l.testUrl)), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'https://probe.test/204');
    await tester.tap(find.text(l.submit));
    await tester.pumpAndSettle();
    expect(config().testUrl, 'https://probe.test/204');
  });
}
