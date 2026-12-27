import 'package:fl_clash/common/ai_callers.dart';
import 'package:fl_clash/common/ai_talks.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/ai_activity.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/ai_activity/ai_activity.dart';
import 'package:fl_clash/views/ai_activity/capsule.dart';
import 'package:fl_clash/views/ai_activity/parts.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/glyph_finders.dart';
import '../helpers/test_app.dart';

AiCaller _caller(
  String name,
  AiCallKind kind, {
  int times = 1,
  Set<AiVendor> vendors = const {AiVendor.claude},
}) =>
    AiCaller(name: name, path: '', kind: kind, vendors: vendors, times: times);

const _calm = AiActivity(
  machine: AiMachine(
    talks: {
      AiVendor.claude: (talks: 2, subtasks: 9),
      AiVendor.codex: (talks: 0, subtasks: 0),
    },
  ),
);

final _hot = AiActivity(
  machine: const AiMachine(
    talks: {
      AiVendor.claude: (talks: 6, subtasks: 12),
      AiVendor.codex: (talks: 4, subtasks: 0),
    },
    accounts: {AiVendor.codex: 3},
  ),
  away: (vendor: AiVendor.claude, span: const Duration(minutes: 190)),
  callers: [
    _caller('Quotio', AiCallKind.relay, times: 20),
    _caller('CodexBar', AiCallKind.quota, times: 2),
    _caller('New Thing', AiCallKind.other),
  ],
);

Future<ProviderContainer> _pump(
  WidgetTester tester,
  AiActivity activity, {
  Widget child = const Align(child: AiActivityCapsule()),
  double width = 1000,
  bool isRunning = true,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    TestApp(
      wrapInProviderScope: true,
      locale: const Locale('zh'),
      overrides: [
        aiActivityStateProvider.overrideWithBuild((_, _) => activity),
        isRunUpProvider.overrideWithValue(isRunning),
        appSettingProvider.overrideWithBuild((_, _) => const AppSettingProps()),
      ],
      child: child,
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(
    tester.element(find.byWidget(child)),
    listen: false,
  );
}

Color? _colorOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style?.color;

void main() {
  testWidgets('no capsule for someone who uses none of it', (tester) async {
    await _pump(tester, const AiActivity());
    expect(find.byType(PressSurface), findsNothing);
  });

  testWidgets('an idle vendor is left out', (tester) async {
    await _pump(tester, _calm);
    expect(find.byType(AiVendorIcon), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.byGlyph(AppGlyphs.warning), findsNothing);
  });

  testWidgets('the capsule stays while everything is idle', (tester) async {
    await _pump(
      tester,
      const AiActivity(
        machine: AiMachine(talks: {AiVendor.claude: (talks: 0, subtasks: 0)}),
      ),
    );
    expect(find.byType(AiVendorIcon), findsNothing);
    expect(find.text('0'), findsOneWidget);
  });

  testWidgets('the capsule warns, and opens what it warns of', (tester) async {
    await _pump(tester, _hot);
    final context = tester.element(find.byType(AiActivityCapsule));
    expect(find.byGlyph(AppGlyphs.warning), findsOneWidget);
    expect(_colorOf(tester, '6'), aiLevelTone(context, AiLevel.danger));
    expect(_colorOf(tester, '4'), aiLevelTone(context, AiLevel.busy));
    expect(_colorOf(tester, '23'), aiRiskTone(context, AiRisk.danger));

    await tester.tap(find.byType(AiActivityCapsule));
    await tester.pumpAndSettle();
    expect(find.byType(AiActivityView), findsOneWidget);
  });

  testWidgets('subtasks alone raise no alarm', (tester) async {
    await _pump(
      tester,
      const AiActivity(
        machine: AiMachine(talks: {AiVendor.claude: (talks: 1, subtasks: 40)}),
      ),
    );
    expect(find.byGlyph(AppGlyphs.warning), findsNothing);
  });

  for (final width in [420.0, 760.0, 1280.0]) {
    testWidgets('details lay out at $width', (tester) async {
      await _pump(tester, _hot, child: const AiActivityView(), width: width);
      expect(tester.takeException(), isNull);
      expect(find.byType(AiVendorCard), findsNWidgets(2));
      expect(find.byType(AiCallerCard), findsNWidgets(3));
      expect(find.text('3 小时'), findsOneWidget);
      expect(find.text('3 个'), findsOneWidget);
    });
  }

  testWidgets('details say so when no other program connects', (tester) async {
    await _pump(tester, _calm, child: const AiActivityView());
    expect(find.byType(AiCallerCard), findsNothing);
    expect(find.byType(AiAwayNotice), findsNothing);
    expect(find.byType(AiAccountsNotice), findsNothing);
    expect(
      find.text(
        tester
            .element(find.byType(AiActivityView))
            .appLocalizations
            .aiBehindNone,
      ),
      findsOneWidget,
    );
  });

  testWidgets('details claim nothing about other programs while stopped', (
    tester,
  ) async {
    await _pump(tester, _calm, child: const AiActivityView(), isRunning: false);
    final l = tester.element(find.byType(AiActivityView)).appLocalizations;
    expect(find.text(l.aiBehind), findsNothing);
    expect(find.text(l.aiBehindNone), findsNothing);
  });

  testWidgets('raising the calm limit pushes the next one along', (
    tester,
  ) async {
    final container = await _pump(tester, _calm, child: const AiActivityView());
    await tester.tap(find.byGlyph(AppGlyphs.sliders));
    await tester.pumpAndSettle();
    final more = find.byGlyph(AppGlyphs.add);
    for (var i = 0; i < 3; i++) {
      await tester.tap(more.first);
      await tester.pump();
    }
    expect(container.read(aiLimitsProvider), (calm: 3, busy: 5));
    await tester.tap(find.byGlyph(AppGlyphs.check).last);
    await tester.pumpAndSettle();
    expect(container.read(aiLimitsProvider), (calm: 6, busy: 7));
  });

  testWidgets('renders locked-screen minutes and remote-session notices', (
    tester,
  ) async {
    const withMinutes = AiActivity(
      machine: AiMachine(talks: {AiVendor.claude: (talks: 1, subtasks: 0)}),
      locked: (vendor: AiVendor.claude, span: Duration(minutes: 25)),
      remoteSession: AiVendor.claude,
    );
    await _pump(tester, withMinutes, child: const AiActivityView());
    final l = tester.element(find.byType(AiActivityView)).appLocalizations;
    expect(find.byType(AiLockedWorkNotice), findsOneWidget);
    expect(find.byType(AiRemoteSessionNotice), findsOneWidget);
    expect(find.text(l.aiLockedWork), findsOneWidget);
    expect(find.text(l.aiMinutes(25)), findsOneWidget);
    expect(find.text(l.aiRemoteSessionWork), findsOneWidget);
    expect(find.text(l.fingerprintRemoteSession), findsOneWidget);
  });

  testWidgets('renders locked-screen hours notice without remote session', (
    tester,
  ) async {
    const withHours = AiActivity(
      machine: AiMachine(talks: {AiVendor.codex: (talks: 1, subtasks: 0)}),
      locked: (vendor: AiVendor.codex, span: Duration(minutes: 90)),
    );
    await _pump(tester, withHours, child: const AiActivityView());
    final l = tester.element(find.byType(AiActivityView)).appLocalizations;
    expect(find.byType(AiLockedWorkNotice), findsOneWidget);
    expect(find.byType(AiRemoteSessionNotice), findsNothing);
    expect(find.text(l.aiHours(1)), findsOneWidget);
  });
}
