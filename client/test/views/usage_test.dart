import 'package:drift/native.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/database/usage.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/models/usage.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/server_places.dart';
import 'package:fl_clash/providers/usage.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/usage/chart.dart';
import 'package:fl_clash/views/usage/lists.dart';
import 'package:fl_clash/views/usage/marks.dart';
import 'package:fl_clash/views/usage/request_log.dart';
import 'package:fl_clash/views/usage/traffic.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/glyph_finders.dart';
import '../helpers/preferences.dart';
import '../helpers/test_app.dart';

class _Core extends Mock implements CoreHandlerInterface {}

TrackerInfo _request(
  String id, {
  required String host,
  required String app,
  String node = 'HTokyo',
  bool isOpen = false,
  bool failed = false,
}) => TrackerInfo(
  id: id,
  start: DateTime(2026, 12, 26, 9, int.parse(id)),
  closedAt: isOpen ? null : DateTime(2026, 12, 26, 10),
  failure: failed
      ? const ConnectionFailure(
          kind: ConnectionFailureKind.timeout,
          message: 'i/o timeout',
        )
      : null,
  metadata: Metadata(host: host, process: app),
  chains: [node, 'Myntra'],
  rule: 'MATCH',
  rulePayload: '',
);

void main() {
  late UsageDatabase database;
  late ProviderContainer container;

  setUp(() async {
    await mockPreferences();
    usageDatabase = database = UsageDatabase(NativeDatabase.memory());
  });

  tearDown(() => database.close());

  Future<void> settle(WidgetTester tester) async {
    for (var times = 0; times < 3; times++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  Future<void> pump(
    WidgetTester tester,
    Widget view, {
    bool records = true,
  }) async {
    const size = Size(1200, 1000);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container = ProviderContainer(
      overrides: [
        coreHandlerProvider.overrideWithValue(CoreController.scoped(_Core())),
        serverPlacesProvider.overrideWithValue([
          ServerPlace(
            label: 'Tokyo',
            nodes: const [Proxy(name: 'HTokyo', type: 'Hysteria2')],
          ),
        ]),
        appSettingProvider.overrideWithBuild(
          (_, _) => AppSettingProps(recordsUsage: records),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = size;
    if (view is RequestLogView) {
      final requests = container.read(requestsProvider.notifier);
      [
        _request('1', host: 'a.example.com', app: 'curl', isOpen: true),
        _request('2', host: 'example.com', app: 'Chrome', node: 'DIRECT'),
        _request('3', host: 'other.com', app: 'Chrome', failed: true),
      ].forEach(requests.addRequest);
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(child: view),
      ),
    );
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Finder chip(String label) => find.widgetWithText(UsageChip, label);

  test('the scale is round and reaches the most in four lines', () {
    const mega = 1024 * 1024;
    for (final (most, step) in [
      (0, 1),
      (4, 1),
      (5, 2),
      (100 * mega, 32 * mega),
      (2048 * mega, 512 * mega),
      (2049 * mega, 1024 * mega),
    ]) {
      expect(usageStepOf(most), step, reason: '$most');
    }
  });

  group('usage', () {
    final today = usageDayOf(DateTime.now());

    Future<void> count(WidgetTester tester) => tester.runAsync(
      () => database.add({
        (day: today, hour: 3, app: 'curl', site: 'a.com', node: 'HTokyo'): (
          up: 0,
          down: 1024,
        ),
        (day: today, hour: 4, app: 'Chrome', site: 'b.com', node: 'DIRECT'): (
          up: 1024,
          down: 2048,
        ),
      }),
    );

    Finder line(String name) => find.descendant(
      of: find.byType(UsageListCard),
      matching: find.text(name),
    );

    testWidgets('keeps nothing until asked to', (tester) async {
      await pump(tester, const TrafficView(), records: false);
      expect(find.byType(UsageChart), findsNothing);
      await tap(tester, find.text('Start counting'));
      expect(container.read(appSettingProvider).recordsUsage, isTrue);
      expect(find.text('Counting. Check back in a while.'), findsOneWidget);
    });

    testWidgets('narrows by a tap, also the requests page', (tester) async {
      await count(tester);
      await pump(tester, const TrafficView());
      expect(find.text('4 KB', findRichText: true), findsOneWidget);
      expect(find.byType(UsageListCard), findsNWidgets(3));

      await tap(tester, line('Tokyo'));
      expect(find.text('1 KB', findRichText: true), findsOneWidget);
      expect(line('curl'), findsOneWidget);
      expect(line('Chrome'), findsNothing);

      await tap(tester, chip('See network log'));
      expect(
        container.read(requestsFilterProvider),
        const UsageFilter(server: 'Tokyo'),
      );
      expect(find.byType(RequestLogView), findsOneWidget);
      expect(chip('Tokyo'), findsOneWidget);
      await tap(tester, find.text('Usage'));

      await tap(tester, chip('Tokyo'));
      expect(line('Chrome'), findsOneWidget);
    });

    testWidgets('a bar tells its own part of the day', (tester) async {
      await count(tester);
      await pump(tester, const TrafficView());
      await tap(tester, find.text('Day'));
      final chart = tester.widget<UsageChart>(find.byType(UsageChart));
      expect(chart.bars[4].total, 3072);
      chart.onSelected(4);
      await settle(tester);
      expect(find.text('3 KB', findRichText: true), findsOneWidget);
      expect(line('curl'), findsNothing);
      expect(container.read(appSettingProvider).usagePeriod, UsagePeriod.day);
    });

    testWidgets('clears after asking', (tester) async {
      await count(tester);
      await pump(tester, const TrafficView(), records: false);
      expect(
        find.text('Not counting now. This is what was kept before.'),
        findsOneWidget,
      );
      await tap(tester, find.byGlyph(AppGlyphs.more));
      await tester.tap(find.text('Clear record'));
      await tester.pumpAndSettle();
      expect(await tester.runAsync(database.firstDay), today);
      await tap(tester, find.text('Clear record').last);
      expect(find.byType(UsageChart), findsNothing);
      expect(await tester.runAsync(database.firstDay), isNull);
    });
  });

  group('requests', () {
    Future<void> open(WidgetTester tester) => pump(
      tester,
      RequestLogView(
        segments: const SizedBox(),
        connectionsReader: () async => const [],
      ),
    );

    void expectShown(List<String> hosts) {
      for (final host in ['a.example.com', 'example.com', 'other.com']) {
        expect(
          find.descendant(
            of: find.byType(DecorationListItem),
            matching: find.text(host),
          ),
          hosts.contains(host) ? findsOneWidget : findsNothing,
          reason: host,
        );
      }
    }

    testWidgets('narrow by software and by server', (tester) async {
      await open(tester);
      expectShown(['a.example.com', 'example.com', 'other.com']);
      await tap(tester, chip('Chrome'));
      expectShown(['example.com', 'other.com']);
      await tap(tester, chip('Tokyo'));
      expectShown(['other.com']);
      await tap(tester, chip('All apps'));
      expectShown(['a.example.com', 'other.com']);
      await tap(tester, chip('Tokyo'));
      expectShown(['a.example.com', 'example.com', 'other.com']);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('narrow by state and to a site picked elsewhere', (
      tester,
    ) async {
      await open(tester);
      await tap(tester, find.text('Failed'));
      expectShown(['other.com']);
      await tap(tester, find.text('All'));
      container
          .read(requestsFilterProvider.notifier)
          .show(const UsageFilter(site: 'example.com'));
      await settle(tester);
      expectShown(['a.example.com', 'example.com']);
      await tap(tester, chip('example.com'));
      expect(container.read(requestsFilterProvider).isEmpty, isTrue);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('are searched by site, software and server', (tester) async {
      await open(tester);
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).last);
      for (final (query, hosts) in [
        ('other', ['other.com']),
        ('curl', ['a.example.com']),
        ('tokyo', ['a.example.com', 'other.com']),
        ('', ['a.example.com', 'example.com', 'other.com']),
      ]) {
        scaffold.searchState!.onSearch(query);
        await settle(tester);
        expectShown(hosts);
      }
      await tester.pumpWidget(const SizedBox());
    });
  });
}
