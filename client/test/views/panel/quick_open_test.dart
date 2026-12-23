import 'dart:async';
import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/profiles/panel/destinations.dart';
import 'package:fl_clash/views/profiles/panel/quick_open.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_panel.dart';
import '../../helpers/preferences.dart';
import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

PanelServer _server(String id, String name) => PanelServer(
  id: id,
  name: name,
  url: 'https://$id.example.com/mintyx',
  fingerprint: fakePanelCertificate,
);

final _servers = [
  _server('tokyo', 'Tokyo'),
  _server('osaka', 'Osaka'),
  _server('fresno', 'Fresno'),
];

const _lines = [
  PanelLine(
    id: 1,
    name: 'Tokyo REALITY',
    protocol: PanelProtocols.reality,
    port: 443,
  ),
  PanelLine(
    id: 2,
    name: 'Backup',
    protocol: PanelProtocols.hysteria2,
    port: 8443,
  ),
];

const _visitors = [
  PanelVisitor(id: 1, name: 'Kimi'),
  PanelVisitor(id: 2, name: 'Jo Mitchell'),
  PanelVisitor(id: 3, name: 'Mia'),
  PanelVisitor(id: 4, name: 'MI'),
  PanelVisitor(id: 5, name: 'Ross'),
];

const _home = Key('home');

void main() {
  late FakePanels panels;
  late FakeSecretStore store;

  setUp(() async {
    store = FakeSecretStore()..secrets['tokyo'] = fakePanelToken;
    panels = FakePanels()
      ..lines = _lines
      ..visitors = _visitors;
    await mockPreferences({'panel_servers': json.encode(_servers)});
  });

  Future<ProviderContainer> pumpHost(
    WidgetTester tester, {
    Size size = const Size(1000, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles(const [])),
        currentProfileIdProvider.overrideWithBuild((_, _) => null),
        ...panels.overrides(store),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = size;
    container.read(panelServersProvider);
    await tester.runAsync(pumpEventQueue);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: HostApp(
          navigatorKey: globalState.navigatorKey,
          locale: const Locale('en'),
          builder: (context, child) => wrapAppScopes(context, child!),
          home: const SizedBox.expand(key: _home),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  /// Loads the lines and visitors as the desktop's tabs would.
  Future<List<ProviderSubscription<Object?>>> holdLoaded(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    final holds = [
      container.listen(panelLinesProvider('tokyo'), (_, _) {}),
      container.listen(panelVisitorsProvider('tokyo'), (_, _) {}),
    ];
    await tester.pumpAndSettle();
    expect(container.read(panelLinesProvider('tokyo')).value, _lines);
    expect(container.read(panelVisitorsProvider('tokyo')).value, _visitors);
    return holds;
  }

  Future<PanelQuickOpenTarget?> open(WidgetTester tester) =>
      showPanelQuickOpen(tester.element(find.byKey(_home)), serverId: 'tokyo');

  Finder list() => find.byType(CustomScrollView);

  List<String> shown(WidgetTester tester) => [
    for (final text in tester.widgetList<Text>(
      find.descendant(
        of: list(),
        matching: find.byType(Text),
        skipOffstage: false,
      ),
    ))
      text.data!,
  ];

  String? highlighted(WidgetTester tester) {
    final lit = find.descendant(
      of: list(),
      matching: find.byWidgetPredicate(
        (widget) => widget is PressRegion && widget.fill != null,
      ),
    );
    if (lit.evaluate().isEmpty) return null;
    return tester
        .widget<Text>(find.descendant(of: lit, matching: find.byType(Text)))
        .data;
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(EditableText), text);
    await tester.pump();
  }

  Future<void> press(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    int times = 1,
  }) async {
    for (var i = 0; i < times; i++) {
      await tester.sendKeyEvent(key);
    }
    await tester.pump();
  }

  testWidgets(
    'opens with the field focused on the sections, management pages and '
    'other servers',
    (tester) async {
      final container = await pumpHost(tester);
      await holdLoaded(tester, container);
      final appLocalizations = tester
          .element(find.byKey(_home))
          .appLocalizations;
      final result = open(tester);
      await tester.pumpAndSettle();

      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.focusNode.hasPrimaryFocus, isTrue);
      expect(
        shown(tester).take(16).toList(),
        [
          'Sections',
          for (final tab in PanelDesktopTab.values) tab.label(appLocalizations),
          'Management',
          for (final page in PanelManagePage.values)
            page.label(appLocalizations),
        ].take(16).toList(),
      );
      expect(highlighted(tester), 'Overview');

      await press(tester, LogicalKeyboardKey.arrowDown, times: 16);
      expect(highlighted(tester), 'Fresno');
      final end = shown(tester);
      expect(end.sublist(end.length - 3), ['Servers', 'Osaka', 'Fresno']);
      expect(find.text('Tokyo REALITY', skipOffstage: false), findsNothing);
      expect(find.text('Ross', skipOffstage: false), findsNothing);

      await press(tester, LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(await result, isNull);
      expect(find.byType(SearchField), findsNothing);
    },
  );

  testWidgets(
    'matches every group by name, a line by its port and network too, best '
    'match first',
    (tester) async {
      final container = await pumpHost(tester);
      await holdLoaded(tester, container);
      final result = open(tester);
      await tester.pumpAndSettle();

      await type(tester, 'mi');
      expect(shown(tester), ['Visitors', 'MI', 'Mia', 'Jo Mitchell', 'Kimi']);

      await type(tester, 'os');
      expect(shown(tester), ['Servers', 'Osaka', 'Visitors', 'Ross']);

      await type(tester, 'TOKYO');
      expect(shown(tester), ['Lines', 'Tokyo REALITY', '443/tcp']);

      await type(tester, '443');
      expect(shown(tester), [
        'Lines',
        'Tokyo REALITY',
        '443/tcp',
        'Backup',
        '8443/udp',
      ]);

      await type(tester, 'udp');
      expect(shown(tester), ['Lines', 'Backup', '8443/udp']);

      await type(tester, 'activity');
      expect(shown(tester), ['Management', 'Activity']);
      expect(highlighted(tester), 'Activity');

      await press(tester, LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(await result, isNull);
    },
  );

  testWidgets('lines that come in while it shows leave the highlight on the '
      'entry it was on', (tester) async {
    panels.lines = const [
      PanelLine(
        id: 9,
        name: 'Osaka relay',
        protocol: PanelProtocols.reality,
        port: 443,
      ),
    ];
    final lines = panels.gates['Tokyo lines'] = Completer<void>();
    await pumpHost(tester);
    final result = open(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await type(tester, 'osa');
    expect(highlighted(tester), 'Osaka');

    lines.complete();
    await tester.pumpAndSettle();
    expect(shown(tester), containsAllInOrder(['Osaka relay', 'Osaka']));
    expect(highlighted(tester), 'Osaka');

    await press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(await result, const PanelQuickOpenServer('osaka'));
  });

  testWidgets('arrows move the highlight and Enter picks it', (tester) async {
    await pumpHost(tester);
    final result = open(tester);
    await tester.pumpAndSettle();

    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(highlighted(tester), 'Overview');
    await press(tester, LogicalKeyboardKey.arrowDown, times: 2);
    expect(highlighted(tester), 'Visitors');
    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(highlighted(tester), 'Lines');

    await press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(await result, const PanelQuickOpenTab(PanelDesktopTab.lines));
    expect(find.byType(SearchField), findsNothing);
  });

  testWidgets(
    'keeps the highlight in view, and a resting pointer does not take it as '
    'the rows scroll under it',
    (tester) async {
      await pumpHost(tester, size: const Size(1000, 600));
      final result = open(tester);
      await tester.pumpAndSettle();

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.text('Lines')));
      await tester.pump();
      expect(highlighted(tester), 'Lines');

      await press(tester, LogicalKeyboardKey.arrowDown, times: 15);
      expect(highlighted(tester), 'Fresno');
      final viewport = tester.getRect(list());
      final last = tester.getRect(find.text('Fresno'));
      expect(last.top, greaterThanOrEqualTo(viewport.top));
      expect(last.bottom, lessThanOrEqualTo(viewport.bottom));

      await press(tester, LogicalKeyboardKey.arrowUp, times: 16);
      expect(highlighted(tester), 'Overview');
      expect(
        tester.getRect(find.text('Sections')).top,
        greaterThanOrEqualTo(viewport.top),
      );

      await press(tester, LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(await result, const PanelQuickOpenTab(PanelDesktopTab.overview));
    },
  );

  testWidgets('the pointer moves the highlight and a click picks', (
    tester,
  ) async {
    await pumpHost(tester);
    final result = open(tester);
    await tester.pumpAndSettle();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('App Center')));
    await tester.pump();
    expect(highlighted(tester), 'App Center');

    await tester.tap(find.text('Attacks'), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(await result, const PanelQuickOpenPage(PanelManagePage.attacks));
  });

  testWidgets('returns every kind of target', (tester) async {
    final container = await pumpHost(tester);
    await holdLoaded(tester, container);

    Future<PanelQuickOpenTarget?> pick(String query) async {
      final result = open(tester);
      await tester.pumpAndSettle();
      await type(tester, query);
      await press(tester, LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      return result;
    }

    expect(
      await pick('visitors'),
      const PanelQuickOpenTab(PanelDesktopTab.visitors),
    );
    expect(
      await pick('activity'),
      const PanelQuickOpenPage(PanelManagePage.audit),
    );
    expect(await pick('backup'), const PanelQuickOpenLine(2));
    expect(await pick('ross'), const PanelQuickOpenVisitor(5));
    expect(await pick('fresno'), const PanelQuickOpenServer('fresno'));
  });

  testWidgets('says when nothing matches, and Enter then picks nothing', (
    tester,
  ) async {
    await pumpHost(tester);
    final result = open(tester);
    await tester.pumpAndSettle();

    await type(tester, 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No matching results'), findsOneWidget);
    expect(highlighted(tester), isNull);

    await press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(SearchField), findsOneWidget);

    await type(tester, 'osa');
    await tester.pumpAndSettle();
    expect(find.text('No matching results'), findsNothing);
    expect(highlighted(tester), 'Osaka');

    await press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(await result, isNull);
  });

  testWidgets(
    'leaves arrows, Enter and Escape to an input method while it composes',
    (tester) async {
      await pumpHost(tester);
      final result = open(tester);
      await tester.pumpAndSettle();

      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'ma',
          selection: TextSelection.collapsed(offset: 2),
          composing: TextRange(start: 0, end: 2),
        ),
      );
      await tester.pump();
      expect(highlighted(tester), 'Manage');
      await press(tester, LogicalKeyboardKey.arrowDown);
      await press(tester, LogicalKeyboardKey.enter);
      await press(tester, LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(highlighted(tester), 'Manage');
      expect(find.byType(SearchField), findsOneWidget);

      final shortcut = controlSingleActivator(LogicalKeyboardKey.keyK);
      final modifier = shortcut.meta
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft;
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'ma',
          selection: TextSelection.collapsed(offset: 2),
        ),
      );
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(modifier);
      await tester.pumpAndSettle();
      expect(await result, isNull);
      expect(find.byType(SearchField), findsNothing);
    },
  );

  testWidgets(
    'loads lines and visitors once while it shows, asks nothing of those '
    'loaded, and keeps neither after it closes',
    (tester) async {
      final container = await pumpHost(tester);
      var result = open(tester);
      await tester.pumpAndSettle();
      await type(tester, 'ross');
      await tester.pumpAndSettle();
      expect(shown(tester), ['Visitors', 'Ross']);
      expect(
        panels.requests,
        unorderedEquals(['Tokyo lines', 'Tokyo visitors']),
      );
      await press(tester, LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(await result, isNull);
      expect(container.exists(panelLineListProvider('tokyo')), isFalse);
      expect(container.exists(panelVisitorsProvider('tokyo')), isFalse);

      final holds = await holdLoaded(tester, container);
      final requests = List.of(panels.requests);
      result = open(tester);
      await tester.pumpAndSettle();
      await type(tester, 'ross');
      expect(shown(tester), ['Visitors', 'Ross']);
      await press(tester, LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(await result, isNull);
      for (final hold in holds) {
        hold.close();
      }
      await tester.pumpAndSettle();
      expect(container.exists(panelLineListProvider('tokyo')), isFalse);
      expect(container.exists(panelVisitorsProvider('tokyo')), isFalse);
      expect(panels.requests, requests);
    },
  );

  testWidgets('opens as a bottom sheet in the mobile layout', (tester) async {
    await pumpHost(tester, size: const Size(400, 800));
    final result = open(tester);
    await tester.pumpAndSettle();

    await type(tester, 'osaka');
    await tester.tap(find.text('Osaka'));
    await tester.pumpAndSettle();
    expect(await result, const PanelQuickOpenServer('osaka'));
  });
}
