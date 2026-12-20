import 'dart:async';
import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/profiles/panel/rules.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/context_menu.dart';
import '../../helpers/fake_panel.dart';
import '../../helpers/preferences.dart';
import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

const _tokyo = PanelServer(
  id: 'tokyo',
  name: 'Tokyo',
  url: 'https://tokyo.example.com/mintyx',
  fingerprint: fakePanelCertificate,
);

const _ai = PanelRule(
  id: 1,
  name: 'AI',
  domains: ['geosite:openai', 'domain:claude.ai'],
  action: 'exit',
  exitId: 7,
);
const _phoneUdp = PanelRule(
  id: 2,
  clientIds: [3],
  network: 'udp',
  action: 'block',
);
const _old = PanelRule(
  id: 3,
  name: 'Old',
  clientIds: [],
  lineIds: [],
  ips: ['203.0.113.0/24'],
);

Finder _rich(String text) => find.textContaining(text, findRichText: true);

Finder _listField(String hint) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.hintText == hint,
);

FormPage _form(WidgetTester tester) =>
    tester.widget<FormPage>(find.byType(FormPage));

bool _rowInvalid(WidgetTester tester, String title) =>
    tester.widget<FormRow>(find.widgetWithText(FormRow, title)).invalid;

UiLocalizations _ui(WidgetTester tester) =>
    UiLocalizations.of(tester.element(find.byType(FormPage)));

double _top(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text)).dy;

void _move(WidgetTester tester, int from, int to) => tester
    .widget<SliverPrismReorderableList>(find.byType(SliverPrismReorderableList))
    .onReorderItem!(from, to);

/// Holds the first order sent until [release] completes.
class _HeldOrderApi extends Fake implements PanelApi {
  _HeldOrderApi(this._api, this.release, this.sent);

  final PanelApi _api;
  final Future<void> release;
  final List<List<int>> sent;

  @override
  String get url => _api.url;

  @override
  void close() => _api.close();

  @override
  Future<PanelRules> rules() => _api.rules();

  @override
  Future<List<PanelExit>> exits() => _api.exits();

  @override
  Future<List<PanelVisitor>> visitors() => _api.visitors();

  @override
  Future<PanelLineList> lineList() => _api.lineList();

  @override
  Future<PanelRules> reorderRules(List<int> ids) async {
    sent.add(ids);
    if (sent.length == 1) {
      await release;
    }
    return _api.reorderRules(ids);
  }
}

void main() {
  late FakeSecretStore store;
  late FakePanels panels;

  setUp(() {
    store = FakeSecretStore()..secrets.addAll({_tokyo.id: fakePanelToken});
    panels = FakePanels()
      ..visitors = const [
        PanelVisitor(id: 3, name: 'Phone'),
        PanelVisitor(id: 4, name: 'Laptop'),
      ]
      ..lines = const [
        PanelLine(id: 1, name: 'Reality', protocol: PanelProtocols.reality),
        PanelLine(id: 2, name: 'Relay', protocol: PanelProtocols.forward),
      ]
      ..exits = const [
        PanelExit(id: 7, name: 'Osaka'),
        PanelExit(id: 8, name: 'Seoul'),
      ]
      ..rules = const PanelRules(rules: [_ai, _phoneUdp, _old]);
  });

  Future<void> pumpRules(
    WidgetTester tester, {
    bool settle = true,
    PanelApi Function(PanelApi api)? wrap,
  }) async {
    await mockPreferences({
      'panel_servers': json.encode([_tokyo]),
    });
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles(const [])),
        currentProfileIdProvider.overrideWithBuild((_, _) => null),
        if (wrap == null)
          ...panels.overrides(store)
        else ...[
          secretStoreProvider.overrideWithValue(store),
          panelApiFactoryProvider.overrideWithValue(
            (server, secrets) => wrap(panels.create(server, secrets)),
          ),
        ],
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(900, 800);
    container.read(panelServersProvider);
    await tester.runAsync(pumpEventQueue);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: HostApp(
          navigatorKey: globalState.navigatorKey,
          locale: const Locale('en'),
          builder: (context, child) => wrapAppScopes(context, child!),
          home: PanelRulesView(serverId: _tokyo.id),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    }
  }

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    final form = find.byType(FormPage);
    final scrollable = find
        .descendant(
          of: form.evaluate().isEmpty ? find.byType(PanelRulesView) : form,
          matching: find.byType(Scrollable),
        )
        .first;
    if (finder.evaluate().isEmpty) {
      tester.state<ScrollableState>(scrollable).position.jumpTo(0);
      await tester.pump();
    }
    await tester.scrollUntilVisible(finder, 200, scrollable: scrollable);
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await reveal(tester, finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(
      find.widgetWithText(TextButton, currentAppLocalizations.save),
    );
    await tester.pumpAndSettle();
  }

  Future<void> closeSheet(WidgetTester tester) async {
    await tester.tap(find.byTooltip(_ui(tester).close).last);
    await tester.pumpAndSettle();
  }

  testWidgets('rules load, then show whom each matches and where it sends', (
    tester,
  ) async {
    await pumpRules(tester, settle: false);
    expect(find.byType(ActivityIndicator), findsWidgets);

    await tester.pumpAndSettle();
    final l = currentAppLocalizations;
    expect(find.text('AI'), findsOneWidget);
    expect(_rich('${l.panelRuleAnyVisitor}  geosite:openai'), findsOneWidget);
    expect(_rich('domain:claude.ai  → Exit Osaka'), findsOneWidget);
    expect(find.text('UDP'), findsOneWidget);
    expect(_rich('Phone  → ${l.panelRuleBlock}'), findsOneWidget);
    expect(find.text('Old'), findsOneWidget);
    expect(_rich(l.panelRuleVisitorsGone), findsOneWidget);
    expect(_rich(l.panelRuleLinesGone), findsOneWidget);
    expect(find.text(l.panelRuleOrderTip), findsOneWidget);
    expect(find.text(l.panelRuleFallbackDirect), findsOneWidget);
  });

  testWidgets('a reload rebuilds only the rows whose names changed', (
    tester,
  ) async {
    await pumpRules(tester);
    final l = currentAppLocalizations;
    DecorationListItem row(Finder text) => tester.widget(
      find.ancestor(of: text, matching: find.byType(DecorationListItem)).first,
    );
    Future<void> reload() async {
      await tester.tap(find.byTooltip(l.refresh));
      await tester.pumpAndSettle();
    }

    final ai = row(find.text('AI'));
    final phone = row(_rich('Phone  → ${l.panelRuleBlock}'));
    panels
      ..visitors = [...panels.visitors]
      ..lines = [...panels.lines]
      ..exits = [...panels.exits];
    await reload();
    expect(row(find.text('AI')), same(ai));
    expect(row(_rich('Phone  → ${l.panelRuleBlock}')), same(phone));

    panels.visitors = const [
      PanelVisitor(id: 3, name: 'Tablet'),
      PanelVisitor(id: 4, name: 'Laptop'),
    ];
    await reload();
    expect(row(find.text('AI')), same(ai));
    expect(_rich('Phone  → ${l.panelRuleBlock}'), findsNothing);
    expect(_rich('Tablet  → ${l.panelRuleBlock}'), findsOneWidget);
  });

  testWidgets('without rules the page says where traffic goes', (tester) async {
    panels.rules = const PanelRules();
    await pumpRules(tester);
    final l = currentAppLocalizations;

    expect(find.text(l.panelRuleEmpty), findsOneWidget);
    expect(find.text(l.panelRuleFallback), findsOneWidget);
  });

  testWidgets('a panel without rules says it needs updating', (tester) async {
    panels.failures[_tokyo.name] = const PanelException(
      status: 404,
      message: 'no such endpoint',
    );
    await pumpRules(tester);
    final l = currentAppLocalizations;

    expect(find.text(l.panelLoadFailed), findsOneWidget);
    expect(find.text(l.panelFeatureOutdated), findsOneWidget);
  });

  testWidgets('a switch turns a rule off by saving the whole rule', (
    tester,
  ) async {
    await pumpRules(tester);

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();

    expect(panels.bodies['updateRule 1'], {
      'name': 'AI',
      'enabled': false,
      'clientIds': null,
      'lineIds': null,
      'domains': ['geosite:openai', 'domain:claude.ai'],
      'ips': <String>[],
      'network': '',
      'protocols': <String>[],
      'sources': <String>[],
      'action': 'exit',
      'exitId': 7,
    });
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isFalse);
  });

  testWidgets('a refused switch says why', (tester) async {
    await pumpRules(tester);
    panels.nextChangeFailure = const PanelException(
      status: 500,
      code: 'internal',
    );

    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.text(currentAppLocalizations.panelInternalError),
      findsOneWidget,
    );
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isTrue);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  });

  testWidgets('a new rule asks for an exit, a condition and its visitors', (
    tester,
  ) async {
    await pumpRules(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.byTooltip(l.panelRuleAdd));
    await tester.pumpAndSettle();
    expect(find.text(l.panelRuleNew), findsOneWidget);
    expect(find.text(l.panelRuleNameTip), findsOneWidget);
    final paper = SkyColors.of(tester.element(find.byType(FormPage))).paper;
    expect(
      find.ancestor(
        of: find.byType(FormPage),
        matching: find.byWidgetPredicate(
          (widget) => widget is Surface && widget.color == paper,
        ),
      ),
      findsOneWidget,
    );

    await save(tester);
    expect(_form(tester).error, l.panelRulePickExit);
    await reveal(tester, find.text(l.panelRuleSendTo));
    expect(_rowInvalid(tester, l.panelRuleSendTo), isTrue);

    await tapVisible(tester, find.text(l.panelRuleSendTo));
    await tester.tap(find.text('Exit Seoul').last);
    await tester.pumpAndSettle();
    await reveal(tester, find.text(l.panelRuleChecked));
    expect(find.text(l.panelRuleChecked), findsOneWidget);
    expect(_form(tester).error, l.panelRuleNeedCondition);
    expect(_rowInvalid(tester, l.panelRuleSendTo), isFalse);

    await tapVisible(tester, find.text(l.panelRuleVisitors));
    await tester.tap(find.text(l.panelRuleChosen).last);
    await tester.pumpAndSettle();
    expect(_form(tester).error, l.panelRulePickVisitor);
    expect(_rowInvalid(tester, l.panelRuleChooseVisitors), isTrue);

    await tapVisible(tester, find.text(l.panelRuleChooseVisitors));
    await tester.tap(find.text('Phone'));
    await tester.pumpAndSettle();
    expect(_form(tester).error, isNull);
    await closeSheet(tester);
    expect(find.widgetWithText(FormRow, 'Phone'), findsOneWidget);
    expect(_rowInvalid(tester, l.panelRuleChooseVisitors), isFalse);
    await reveal(tester, _listField('geosite:openai'));
    await tester.enterText(
      _listField('geosite:openai'),
      ' geosite:netflix\n\n',
    );
    await tester.pump();

    await save(tester);
    expect(panels.bodies['createRule'], {
      'name': '',
      'enabled': true,
      'clientIds': [3],
      'lineIds': null,
      'domains': ['geosite:netflix'],
      'ips': <String>[],
      'network': '',
      'protocols': <String>[],
      'sources': <String>[],
      'action': 'exit',
      'exitId': 8,
    });
    expect(find.byType(FormPage), findsNothing);
    expect(find.text('geosite:netflix'), findsOneWidget);
  });

  testWidgets('the panel’s objection marks the field it names', (tester) async {
    await pumpRules(tester);
    final l = currentAppLocalizations;
    const message = '"claude" is not a plain domain name';

    await tester.tap(find.text('AI'));
    await tester.pumpAndSettle();
    expect(find.text(l.panelRuleEdit), findsOneWidget);
    panels.nextChangeFailure = const PanelException(
      status: 400,
      code: 'invalid',
      message: message,
      field: 'domains',
    );

    await save(tester);
    expect(_form(tester).error, l.panelInvalid(message));
    final domains = find.ancestor(
      of: _listField('geosite:openai'),
      matching: find.byType(DecorationListItem),
    );
    expect(tester.widget<DecorationListItem>(domains.first).invalid, isTrue);

    await tester.enterText(_listField('geosite:openai'), 'domain:claude.ai');
    await tester.pump();
    expect(_form(tester).error, isNull);
    expect(tester.widget<DecorationListItem>(domains.first).invalid, isFalse);

    await save(tester);
    expect(
      panels.bodies['updateRule 1'],
      containsPair('domains', ['domain:claude.ai']),
    );
    expect(find.byType(FormPage), findsNothing);
  });

  testWidgets('a rule whose visitors and lines are gone keeps them gone', (
    tester,
  ) async {
    await pumpRules(tester);

    await tester.tap(find.text('Old'));
    await tester.pumpAndSettle();
    await save(tester);

    expect(
      panels.bodies['updateRule 3'],
      allOf(
        containsPair('clientIds', <int>[]),
        containsPair('lineIds', <int>[]),
        containsPair('ips', ['203.0.113.0/24']),
        containsPair('action', 'direct'),
      ),
    );
  });

  testWidgets('deleting a rule asks first and names it', (tester) async {
    await pumpRules(tester);
    final l = currentAppLocalizations;

    await rightClick(tester, find.text('AI'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.delete).last);
    await tester.pumpAndSettle();
    expect(
      find.text(l.panelRuleDeleteTip('AI'), findRichText: true),
      findsOneWidget,
    );
    expect(panels.calls, isNot(contains('deleteRule 1')));

    await tester.tap(find.text(l.delete).last);
    await tester.pumpAndSettle();
    expect(panels.calls, contains('deleteRule 1'));
    expect(find.text('AI'), findsNothing);
  });

  testWidgets('the fallback exit is picked on the page', (tester) async {
    await pumpRules(tester);
    final l = currentAppLocalizations;

    await tapVisible(tester, find.text(l.panelRuleFallback));
    await tester.tap(find.text('Osaka').last);
    await tester.pumpAndSettle();

    expect(panels.bodies['setFallbackExit'], {'exitId': 7});
    expect(find.text(l.panelRuleFallbackDirect), findsNothing);
    expect(find.text('Osaka'), findsOneWidget);
  });

  testWidgets('moving a rule saves the new order', (tester) async {
    await pumpRules(tester);

    tester
        .widget<SliverPrismReorderableList>(
          find.byType(SliverPrismReorderableList),
        )
        .onReorderItem!(0, 2);
    await tester.pumpAndSettle();

    expect(panels.bodies['reorderRules'], {
      'ids': [2, 3, 1],
    });
    expect(
      tester.getTopLeft(find.text('AI')).dy,
      greaterThan(tester.getTopLeft(find.text('Old')).dy),
    );
  });

  testWidgets('rows are numbered, an unnamed rule goes by its number and an '
      'off rule is faded', (tester) async {
    panels.rules = PanelRules(
      rules: [_ai, _phoneUdp, _old.copyWith(enabled: false)],
    );
    await pumpRules(tester);
    final l = currentAppLocalizations;
    Color colorOf(String text) =>
        tester.widget<Text>(find.text(text)).style!.color!;

    for (final number in ['1', '2', '3']) {
      expect(find.text(number), findsOneWidget);
    }
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text('UDP'),
          matching: find.byType(DecorationListItem),
        ),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    expect(colorOf('Old').a, closeTo(colorOf('AI').a * 0.6, 0.01));
    expect(colorOf('3').a, closeTo(colorOf('2').a * 0.6, 0.01));

    await rightClick(tester, find.text('UDP'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.delete).last);
    await tester.pumpAndSettle();
    expect(
      find.text(l.panelRuleDeleteTip('#2'), findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('visitors are picked from a list that searches by name', (
    tester,
  ) async {
    panels
      ..visitors = [
        const PanelVisitor(id: 3, name: 'Phone'),
        const PanelVisitor(id: 4, name: 'Laptop'),
        for (var id = 10; id < 20; id++) PanelVisitor(id: id, name: 'Kid $id'),
      ]
      ..rules = const PanelRules(
        rules: [
          PanelRule(id: 2, clientIds: [3, 99], network: 'udp', action: 'block'),
        ],
      );
    await pumpRules(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.text('UDP'));
    await tester.pumpAndSettle();
    expect(find.text('Phone, #99'), findsOneWidget);

    await tapVisible(tester, find.text(l.panelRuleChooseVisitors));
    await tester.tap(find.byTooltip(_ui(tester).search));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(SearchField), 'lap');
    await tester.pumpAndSettle();
    expect(find.text('Kid 10'), findsNothing);
    await tester.tap(find.text('Laptop'));
    await tester.pumpAndSettle();
    expect(find.text('Phone, Laptop +1'), findsOneWidget);

    await tester.enterText(find.byType(SearchField), '99');
    await tester.pumpAndSettle();
    await tester.tap(find.text('#99'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(_ui(tester).cancel).last);
    await tester.pumpAndSettle();
    expect(find.text('Kid 10'), findsOneWidget);
    await closeSheet(tester);
    expect(find.text('Phone, Laptop'), findsOneWidget);

    await save(tester);
    expect(panels.bodies['updateRule 2'], containsPair('clientIds', [3, 4]));
  });

  testWidgets('moves made while an order saves go out as one', (tester) async {
    final release = Completer<void>();
    final sent = <List<int>>[];
    await pumpRules(
      tester,
      wrap: (api) => _HeldOrderApi(api, release.future, sent),
    );

    _move(tester, 0, 2);
    await tester.pump();
    _move(tester, 0, 1);
    await tester.pump();
    _move(tester, 2, 0);
    await tester.pump();
    expect(sent, [
      [2, 3, 1],
    ]);
    expect(_top(tester, 'AI'), lessThan(_top(tester, 'Old')));

    release.complete();
    await tester.pumpAndSettle();
    expect(sent, [
      [2, 3, 1],
      [1, 3, 2],
    ]);
    expect([for (final rule in panels.rules.rules) rule.id], [1, 3, 2]);
    expect(_top(tester, 'AI'), lessThan(_top(tester, 'Old')));
    expect(_top(tester, 'Old'), lessThan(_top(tester, 'UDP')));
  });

  testWidgets('a refused order puts the rules back and says why', (
    tester,
  ) async {
    await pumpRules(tester);
    panels.nextChangeFailure = const PanelException(
      status: 500,
      code: 'internal',
    );

    _move(tester, 0, 2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.text(currentAppLocalizations.panelInternalError),
      findsOneWidget,
    );
    expect([for (final rule in panels.rules.rules) rule.id], [1, 2, 3]);
    expect(_top(tester, 'AI'), lessThan(_top(tester, 'Old')));
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  });

  testWidgets('a refused delete keeps the rule and says why', (tester) async {
    await pumpRules(tester);
    final l = currentAppLocalizations;
    panels.nextChangeFailure = const PanelException(
      status: 500,
      code: 'internal',
    );

    await rightClick(tester, find.text('AI'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.delete).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.delete).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(panels.calls, contains('deleteRule 1'));
    expect(find.text(l.panelInternalError), findsOneWidget);
    expect(find.text('AI'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  });

  testWidgets('a refused fallback exit keeps the one before', (tester) async {
    await pumpRules(tester);
    final l = currentAppLocalizations;
    panels.nextChangeFailure = const PanelException(
      status: 500,
      code: 'internal',
    );

    await tapVisible(tester, find.text(l.panelRuleFallback));
    await tester.tap(find.text('Osaka').last);
    await tester.pumpAndSettle();

    expect(panels.bodies['setFallbackExit'], {'exitId': 7});
    expect(find.text(l.panelInternalError), findsOneWidget);
    expect(find.text(l.panelRuleFallbackDirect), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  });
}
