import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/views/profiles/add_panel_server.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_panel.dart';
import '../helpers/preferences.dart';
import '../helpers/test_app.dart';

const _url = 'https://panel.example.com/mintyx';
const _code =
    'myntra://panel?url=https%3A%2F%2Fpanel.example.com%2Fmintyx'
    '&token=$fakePanelToken&name=Tokyo&fp=$fakePanelCertificate';

void main() {
  late FakeSecretStore store;
  late FakePanels panels;

  setUp(() async {
    store = FakeSecretStore();
    panels = FakePanels();
    await mockPreferences();
  });

  void desktop(WidgetTester tester) {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<ProviderContainer> open(
    WidgetTester tester, {
    bool expandManual = true,
  }) async {
    desktop(tester);
    await tester.pumpWidget(
      TestApp(
        locale: const Locale('en'),
        overrides: panels.overrides(store),
        child: Builder(
          builder: (context) => Center(
            child: SkyButton(
              label: 'open',
              onPressed: () => showAddPanelServerSheet(context),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    if (expandManual) {
      await tester.tap(find.text(currentAppLocalizations.panelManualConnect));
      await tester.pumpAndSettle();
    }
    return ProviderScope.containerOf(tester.element(find.text('open')));
  }

  String field(WidgetTester tester, int index) => tester
      .widget<TextField>(find.byType(TextField).at(index))
      .controller!
      .text;

  Future<void> enter(WidgetTester tester, int index, String text) async {
    await tester.enterText(find.byType(TextField).at(index), text);
    await tester.pump();
  }

  Future<void> add(WidgetTester tester, {bool settle = true}) async {
    await tester.tap(find.text(currentAppLocalizations.add));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }
  }

  testWidgets('leads with the one-step mintyx-deploy hint and keeps the manual '
      'direct form collapsed until expanded', (tester) async {
    await open(tester, expandManual: false);
    final l = currentAppLocalizations;

    expect(find.text(l.mintyxDeployHint), findsOneWidget);
    expect(find.text(l.panelManualConnect), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text(l.panelManualConnect));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNWidgets(3));
  });

  testWidgets('the clipboard is read only on paste, and a pasted code is '
      'added with its pin', (tester) async {
    var reads = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method != 'Clipboard.getData') return null;
        reads++;
        return <String, Object?>{'text': _code};
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final container = await open(tester);
    expect(reads, 0);

    await tester.tap(find.text(currentAppLocalizations.paste));
    await tester.pumpAndSettle();

    expect(reads, 1);
    expect(field(tester, 0), 'Tokyo');
    expect(field(tester, 1), _url);
    expect(field(tester, 2), fakePanelToken);
    expect(
      tester.widget<TextField>(find.byType(TextField).at(2)).obscureText,
      isTrue,
    );
    expect(find.textContaining('95:3B:97:FE'), findsOneWidget);

    await add(tester);

    expect(find.byType(AddPanelServerForm), findsNothing);
    final server = container.read(panelServersProvider).single;
    expect(server.url, _url);
    expect(server.fingerprint, fakePanelCertificate);
    expect(store.secrets, {server.id: fakePanelToken});
  });

  testWidgets('a code with a malformed token says so and stays open', (
    tester,
  ) async {
    final container = await open(tester);

    await enter(
      tester,
      1,
      'myntra://panel?url=https%3A%2F%2Fpanel.example.com&token=abc',
    );

    expect(
      find.text(currentAppLocalizations.panelLinkInvalidToken),
      findsOneWidget,
    );
    await add(tester);
    expect(find.byType(AddPanelServerForm), findsOneWidget);
    expect(container.read(panelServersProvider), isEmpty);
    expect(store.secrets, isEmpty);
  });

  testWidgets('a plain http address warns that the token goes in the clear', (
    tester,
  ) async {
    await open(tester);
    final warning = find.text(currentAppLocalizations.panelPlainHttpWarning);
    expect(warning, findsNothing);

    await enter(tester, 1, 'http://203.0.113.7:8080');

    expect(warning, findsOneWidget);

    await enter(tester, 1, 'https://203.0.113.7:8443');
    expect(warning, findsNothing);

    await enter(tester, 1, 'HTTP://203.0.113.7:8080');
    expect(warning, findsOneWidget);
  });

  testWidgets('a list that cannot be saved keeps the sheet open with the '
      'error, and no token', (tester) async {
    final saving = await mockRefusingPreferences();
    saving.refuse = true;
    final container = await open(tester);

    await enter(tester, 1, _code);
    await add(tester);

    expect(find.byType(AddPanelServerForm), findsOneWidget);
    expect(
      find.text(currentAppLocalizations.panelListSaveFailed),
      findsOneWidget,
    );
    expect(store.secrets, isEmpty);
    expect(container.read(panelServersProvider), isEmpty);
  });

  testWidgets('an untrusted certificate is shown before it is pinned', (
    tester,
  ) async {
    final container = await open(tester);
    await enter(tester, 1, _url);
    await enter(tester, 2, fakePanelToken);

    await add(tester, settle: false);

    final appLocalizations = currentAppLocalizations;
    expect(find.text(appLocalizations.panelTrustCertificate), findsOneWidget);
    expect(find.textContaining('95:3B:97:FE'), findsOneWidget);
    expect(store.secrets, isEmpty);

    await tester.tap(find.text(appLocalizations.trust));
    await tester.pumpAndSettle();

    expect(find.byType(AddPanelServerForm), findsNothing);
    expect(
      container.read(panelServersProvider).single.fingerprint,
      fakePanelCertificate,
    );
    expect(store.secrets.values, [fakePanelToken]);
  });

  testWidgets('a code for an added panel with another certificate shows both '
      'before replacing it', (tester) async {
    const ownToken = 'mtx_U2Vjb25kVG9rZW5Gb3JUaGVTYW1lUGFuZWxfX18';
    final container = await open(tester);
    final servers = container.read(panelServersProvider.notifier);
    await servers.ensureLoaded();
    final added = PanelServer(
      id: 'tokyo',
      name: 'Home',
      url: _url,
      fingerprint: 'a' * 64,
    );
    await servers.putPaired(added);
    await store.write(added.id, ownToken);
    await enter(tester, 1, _code);

    await add(tester, settle: false);

    final l = currentAppLocalizations;
    expect(find.text(l.panelReplaceCertificate), findsOneWidget);
    expect(find.textContaining('“Home”'), findsOneWidget);
    expect(find.textContaining('Now: AA:AA:AA'), findsOneWidget);
    expect(find.textContaining('New: 95:3B:97:FE'), findsOneWidget);
    await tester.tap(find.text(l.cancel));
    await tester.pumpAndSettle();

    expect(find.byType(AddPanelServerForm), findsOneWidget);
    expect(container.read(panelServersProvider), [added]);
    expect(store.secrets, {'tokyo': ownToken});

    await add(tester, settle: false);
    await tester.tap(find.text(l.replace));
    await tester.pumpAndSettle();

    expect(find.byType(AddPanelServerForm), findsNothing);
    expect(
      container.read(panelServersProvider).single.fingerprint,
      fakePanelCertificate,
    );
    expect(store.secrets, {'tokyo': fakePanelToken});
  });

  testWidgets('a panel link opens the sheet filled in, adding nothing yet', (
    tester,
  ) async {
    desktop(tester);
    await tester.pumpWidget(
      TestApp(
        locale: const Locale('en'),
        overrides: panels.overrides(store),
        child: Builder(
          builder: (context) => Center(
            child: SkyButton(
              label: 'link',
              onPressed: () => openPanelLink(context, _code),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('link'));
    await tester.pumpAndSettle();

    expect(find.byType(AddPanelServerForm), findsOneWidget);
    expect(field(tester, 1), _url);
    expect(store.secrets, isEmpty);
  });
}
