import 'dart:async';
import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/destinations.dart';
import 'package:fl_clash/views/profiles/panel/visitors_detail.dart';
import 'package:fl_clash/views/profiles/panel/visitors_form.dart';
import 'package:fl_clash/views/profiles/panel_server.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/context_menu.dart';
import '../../helpers/fake_panel.dart';
import '../../helpers/glyph_finders.dart';
import '../../helpers/preferences.dart';
import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';
import 'ops_harness.dart';

const _gb = 1024 * 1024 * 1024;

const _tokyo = PanelServer(
  id: 'tokyo',
  name: 'Tokyo',
  url: 'https://tokyo.example.com/mintyx',
  fingerprint: fakePanelCertificate,
);

PanelServer _sshTokyo(Map<int, int> visitorProfiles) => PanelServer(
  id: 'ssh-tokyo',
  name: 'Tokyo SSH',
  transport: PanelTransport.ssh,
  sshHost: '203.0.113.7',
  sshPort: 22,
  sshUser: 'mintyx-link',
  sshHostKey: fakeSshHostKey,
  panelAddress: '127.0.0.1:8088',
  visitorProfiles: visitorProfiles,
);

/// Records what the panel asks of the profiles and makes no request.
class _RecordingProfilesAction extends ProfilesAction {
  final updated = <Profile>[];
  final deleted = <int>[];
  final refetched = <int?>[];

  @override
  Future<void> updateProfile(
    Profile profile, {
    bool showLoading = false,
    bool direct = false,
  }) async {
    ref.read(profilesProvider.notifier).put(profile);
    updated.add(profile);
  }

  @override
  Future<void> deleteProfile(int id) async {
    deleted.add(id);
    await ref.read(profilesProvider.notifier).del(id);
  }

  @override
  Future<Profile> saveLocalProfileBytes(
    Uint8List bytes, {
    required String label,
    int? existingId,
    SubscriptionInfo? subscriptionInfo,
  }) async {
    refetched.add(existingId);
    return ref.read(profilesProvider).getProfile(existingId ?? -1) ??
        Profile.normal(label: label);
  }
}

/// Holds a visitor's deletion until [release] completes.
class _HeldDeleteApi extends Fake implements PanelApi {
  _HeldDeleteApi(this._api, this.release);

  final PanelApi _api;
  final Future<void> release;

  @override
  String get url => _api.url;

  @override
  void close() => _api.close();

  @override
  Future<PanelStatus> status() => _api.status();

  @override
  Future<PanelEngine> engine() => _api.engine();

  @override
  Future<PanelLineList> lineList() => _api.lineList();

  @override
  Future<List<PanelVisitor>> visitors() => _api.visitors();

  @override
  Future<List<PanelExit>> exits() => _api.exits();

  @override
  Future<PanelShare> share(int visitorId) => _api.share(visitorId);

  @override
  Future<List<PanelRemoteLine>> remoteLines(int visitorId) =>
      _api.remoteLines(visitorId);

  @override
  Future<String> rawShareSubscriptionUrl(int visitorId) =>
      _api.rawShareSubscriptionUrl(visitorId);

  @override
  Future<void> deleteVisitor(int id) async {
    await release;
    return _api.deleteVisitor(id);
  }
}

const _lines = [
  PanelLine(id: 1, name: 'Tokyo REALITY', protocol: 'vless-reality', port: 443),
  PanelLine(id: 2, name: 'Tokyo Naive', protocol: 'naive', port: 443),
];

const _exits = [PanelExit(id: 7, name: 'Home exit')];

const _alice = PanelVisitor(
  id: 3,
  name: 'Alice',
  quotaBytes: 10 * _gb,
  usedUp: _gb,
  quotaResetDay: 5,
  exitId: 7,
  lineIds: [1],
);

const _subscription = 'https://tokyo.example.com/sub/alice?format=links';

const _share = PanelShare(
  subscriptions: [
    PanelShareSubscription(format: 'links', url: _subscription),
    PanelShareSubscription(
      format: 'mihomo',
      url: 'https://tokyo.example.com/sub/alice?format=mihomo',
      omitted: [
        PanelOmittedLine(
          lineId: 2,
          lineName: 'Tokyo Naive',
          reason: 'mihomo cannot dial Naive',
        ),
      ],
    ),
  ],
  links: [
    PanelShareLink(
      lineId: 1,
      lineName: 'Tokyo REALITY',
      uri: 'vless://alice@tokyo.example.com:443#Tokyo',
    ),
  ],
);

Finder _inForm(Finder finder) =>
    find.descendant(of: find.byType(FormPage), matching: finder);

Finder get _formScrollable => _inForm(find.byType(Scrollable)).first;

/// Scrolls the form back to its top, where the error banner sits: a sheet
/// builds only the rows near its viewport.
Future<void> _toTop(WidgetTester tester) async {
  tester.state<ScrollableState>(_formScrollable).position.jumpTo(0);
  await tester.pumpAndSettle();
}

Future<Finder> _row(WidgetTester tester, String title) async {
  final row = _inForm(
    find.ancestor(of: find.text(title), matching: find.byType(FormRow)),
  );
  await _toTop(tester);
  await tester.scrollUntilVisible(row, 100, scrollable: _formScrollable);
  await Scrollable.ensureVisible(tester.element(row), alignment: 0.5);
  await tester.pumpAndSettle();
  return row;
}

Future<void> _enter(WidgetTester tester, String title, String text) async {
  await tester.enterText(await _row(tester, title), text);
  await tester.pumpAndSettle();
}

bool _invalid(WidgetTester tester, String title) => tester
    .widget<FormRow>(_inForm(find.widgetWithText(FormRow, title)))
    .invalid;

Future<void> _save(WidgetTester tester, String label) async {
  await tester.tap(_inForm(find.widgetWithText(TextButton, label)));
  await tester.pumpAndSettle();
}

Future<void> _openBarMenu(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(AppBar).last,
      matching: find.byGlyph(AppGlyphs.more),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester, String row, String option) async {
  await tester.tap(await _row(tester, row));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

void main() {
  late FakeSecretStore store;
  late FakePanels panels;
  late _RecordingProfilesAction profilesAction;
  late ProviderContainer container;

  setUp(() {
    store = FakeSecretStore()
      ..secrets[_tokyo.id] = fakePanelToken
      ..secrets['ssh-tokyo'] = PanelSecrets(
        token: fakePanelToken,
        privateKey: fakeSshPrivateKey,
      ).encode();
    panels = FakePanels()
      ..lines = _lines
      ..exits = _exits
      ..visitors = const [
        _alice,
        PanelVisitor(id: 4, name: 'Bob', disabled: 'quota'),
      ]
      ..shares = {_alice.id: _share};
    profilesAction = _RecordingProfilesAction();
  });

  Future<void> pump(
    WidgetTester tester, {
    Widget? home,
    List<PanelServer> servers = const [_tokyo],
    List<Profile> profiles = const [],
    PanelApi Function(PanelApi api)? wrap,
    Locale locale = const Locale('en'),
    bool settle = true,
  }) async {
    final page = home ?? PanelServerView(serverId: 'tokyo');
    await mockPreferences({'panel_servers': json.encode(servers)});
    const size = Size(900, 2400);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles(profiles)),
        currentProfileIdProvider.overrideWithBuild((_, _) => null),
        profilesActionProvider.overrideWith(() => profilesAction),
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
    container.read(viewSizeProvider.notifier).value = size;
    container.read(panelServersProvider);
    await tester.runAsync(pumpEventQueue);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: HostApp(
          navigatorKey: globalState.navigatorKey,
          locale: locale,
          builder: (context, child) => wrapAppScopes(context, child!),
          home: page,
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
      if (page is PanelServerView) {
        await openPanelTab(tester, PanelDesktopTab.visitors);
      }
    }
  }

  Future<void> openAlice(WidgetTester tester) async {
    await pump(tester);
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    expect(find.byType(PanelVisitorView), findsOneWidget);
  }

  testWidgets('the page waits for the visitors, then shows the visitor', (
    tester,
  ) async {
    await pump(
      tester,
      home: const PanelVisitorView(serverId: 'tokyo', visitorId: 3),
      settle: false,
    );
    final l = currentAppLocalizations;

    expect(find.byType(ActivityIndicator), findsWidgets);
    expect(find.text(l.panelVisitorOn), findsNothing);

    await tester.pumpAndSettle();

    expect(find.text(l.panelVisitorOn), findsOneWidget);
    expect(find.text(l.panelVisitorFormatLinks), findsOneWidget);
  });

  testWidgets('a visitor that fails to load says why and retries', (
    tester,
  ) async {
    panels.failures[_tokyo.name] = const PanelException(
      status: 401,
      code: 'unauthorized',
    );
    await pump(
      tester,
      home: const PanelVisitorView(serverId: 'tokyo', visitorId: 3),
    );
    final l = currentAppLocalizations;

    expect(find.text(l.panelLoadFailed), findsOneWidget);
    expect(find.text(l.panelUnauthorized), findsOneWidget);

    panels.failures.clear();
    await tester.tap(find.text(l.retry));
    await tester.pumpAndSettle();

    expect(find.text(l.panelLoadFailed), findsNothing);
    expect(find.text(l.panelVisitorOn), findsOneWidget);
  });

  testWidgets('a row opens the visitor: usage, access, every subscription, '
      'the lines each leaves out, and per-line links to copy or scan', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await openAlice(tester);
    final l = currentAppLocalizations;

    expect(find.text(l.panelVisitorActive), findsOneWidget);
    expect(find.text(l.panelVisitorResetDayOption(5)), findsOneWidget);
    expect(find.text(l.panelVisitorNever), findsOneWidget);
    expect(find.text('Home exit'), findsOneWidget);
    expect(find.text(l.importAsProfile), findsOneWidget);
    expect(find.text(l.panelVisitorFormatLinks), findsOneWidget);
    expect(find.text('Clash Meta / mihomo'), findsOneWidget);
    expect(
      find.text(
        l.panelVisitorOmitted('Tokyo Naive', 'mihomo cannot dial Naive'),
      ),
      findsOneWidget,
    );
    expect(find.text('Tokyo REALITY'), findsNWidgets(2));
    expect(find.text(l.panelVisitorRemoteEmpty), findsOneWidget);

    await tester.tap(find.text(l.panelVisitorFormatLinks));
    await tester.pumpAndSettle();
    expect(copied, _subscription);

    await tester.tap(find.byGlyph(AppGlyphs.qrCode).first);
    await tester.pumpAndSettle();
    expect(find.byType(QrCodeView), findsOneWidget);
  });

  testWidgets('a visitor paused for its quota cannot be switched on and says '
      'how it resumes', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Bob'));
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;

    final toggle = tester.widget<Switch>(
      find.descendant(
        of: find.ancestor(
          of: find.text(l.panelVisitorOn),
          matching: find.byType(ListItem),
        ),
        matching: find.byType(Switch),
      ),
    );
    expect(toggle.value, isFalse);
    expect(toggle.onChanged, isNull);
    expect(find.text(l.visitorQuotaReached), findsOneWidget);
    expect(find.text(l.panelVisitorEnableHint), findsOneWidget);
  });

  test('the 30-day shortcut counts calendar days across clock changes', () {
    expect(
      visitorExpiryIn30Days(DateTime(2026, 3, 1, 23, 30)),
      DateTime(2026, 3, 31),
    );
    expect(
      visitorExpiryIn30Days(DateTime(2026, 10, 15, 0, 30)),
      DateTime(2026, 11, 14),
    );
  });

  testWidgets('creating a visitor sends every field the form sets', (
    tester,
  ) async {
    await pump(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.byTooltip(l.panelAddVisitor));
    await tester.pumpAndSettle();
    expect(find.text(l.panelVisitorNew), findsOneWidget);

    await _enter(tester, l.name, 'Carol');
    await _enter(tester, l.panelVisitorQuotaGb, '2.5');
    await _enter(tester, l.panelVisitorExpiry, '2099-12-31');
    await _pick(
      tester,
      l.panelVisitorResetDay,
      l.panelVisitorResetDayOption(3),
    );
    await _pick(tester, l.panelVisitorExit, 'Home exit');
    await _pick(tester, l.panelVisitorLines, l.panelVisitorLinesSome);
    await tester.tap(find.text('Tokyo REALITY').last);
    await tester.pumpAndSettle();
    await _enter(tester, 'UUID', 'B831381D-6324-4D53-AD4F-8CDA48B30811');
    await _save(tester, l.create);

    expect(panels.bodies['createVisitor'], {
      'name': 'Carol',
      'quotaBytes': (2.5 * _gb).round(),
      'expiresAt': panelTimeToJson(DateTime(2099, 12, 31, 23, 59, 59, 999)),
      'quotaResetDay': 3,
      'exitId': 7,
      'lineIds': [1],
      'secret': 'b831381d-6324-4d53-ad4f-8cda48b30811',
    });
    expect(find.text(l.panelVisitorNew), findsNothing);
    expect(find.text(l.panelVisitorCreateDone), findsOneWidget);
    expect(find.text('Carol'), findsOneWidget);
  });

  testWidgets('the form refuses a missing name or a bad end date without '
      'asking the panel', (tester) async {
    await pump(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.byTooltip(l.panelAddVisitor));
    await tester.pumpAndSettle();
    await _save(tester, l.create);

    expect(find.text(l.emptyTip(l.name)), findsOneWidget);
    expect(_invalid(tester, l.name), isTrue);

    await _enter(tester, l.name, 'Carol');
    await _enter(tester, l.panelVisitorExpiry, '2001-01-01');

    expect(_invalid(tester, l.panelVisitorExpiry), isTrue);
    await _toTop(tester);
    expect(find.text(l.panelVisitorExpiryPast), findsOneWidget);
    expect(_invalid(tester, l.name), isFalse);

    await _enter(tester, l.panelVisitorExpiry, '2099-02-30');
    await _toTop(tester);

    expect(find.text(l.panelVisitorExpiryInvalid), findsOneWidget);
    expect(panels.calls, isNot(contains('createVisitor')));
  });

  testWidgets('a tiny existing quota does not block a rename', (tester) async {
    panels.visitors = [_alice.copyWith(quotaBytes: 100)];
    await openAlice(tester);
    final l = currentAppLocalizations;
    await tester.tap(find.byTooltip(l.edit));
    await tester.pumpAndSettle();
    await _enter(tester, l.name, 'Alicia');
    await _save(tester, l.save);

    expect(find.text(l.panelVisitorEdit), findsNothing);
    expect(panels.bodies['updateVisitor 3'], containsPair('quotaBytes', 100));
  });

  testWidgets('editing keeps the quota and end date it only rounds, and a '
      'UUID the panel refuses marks its row', (tester) async {
    final expiresAt = DateTime.utc(2099, 6, 1, 12);
    panels.visitors = [
      _alice.copyWith(quotaBytes: 1500000000, expiresAt: expiresAt),
    ];
    await openAlice(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.byTooltip(l.edit));
    await tester.pumpAndSettle();
    expect(find.text(l.panelVisitorEdit), findsOneWidget);
    expect(find.text('1.4'), findsOneWidget);

    await _enter(tester, l.name, 'Alicia');
    await _enter(tester, 'UUID', 'b831381d-6324-4d53-ad4f-8cda48b30811');
    panels.nextChangeFailure = const PanelException(
      status: 409,
      code: 'conflict',
      field: 'secret',
    );
    await _save(tester, l.save);

    expect(_invalid(tester, 'UUID'), isTrue);
    await _toTop(tester);
    expect(find.text(l.panelSecretTaken), findsOneWidget);
    expect(_invalid(tester, l.name), isFalse);

    await _enter(tester, 'UUID', '');
    await _save(tester, l.save);

    expect(panels.bodies['updateVisitor 3'], {
      'name': 'Alicia',
      'quotaBytes': 1500000000,
      'expiresAt': panelTimeToJson(expiresAt),
      'quotaResetDay': 5,
      'exitId': 7,
      'lineIds': [1],
    });
    expect(find.text(l.panelVisitorEdit), findsNothing);
    expect(find.text(l.panelVisitorSaved), findsOneWidget);
  });

  testWidgets('reset traffic and replace keys ask first, and delete asks '
      'then leaves the page', (tester) async {
    await openAlice(tester);
    final l = currentAppLocalizations;

    await _openBarMenu(tester);
    await tester.tap(find.text(l.panelVisitorResetTraffic));
    await tester.pumpAndSettle();
    expect(find.text(l.panelVisitorResetTip('Alice')), findsOneWidget);
    await tester.tap(find.text(l.reset));
    await tester.pumpAndSettle();
    expect(panels.calls, contains('resetVisitorTraffic 3'));
    expect(find.text(l.panelVisitorResetDone), findsOneWidget);

    await _openBarMenu(tester);
    await tester.tap(find.text(l.panelVisitorRotate));
    await tester.pumpAndSettle();
    expect(find.text(l.panelVisitorRotateTitle('Alice')), findsOneWidget);
    expect(find.text(l.panelVisitorRotateTip), findsOneWidget);
    await tester.tap(find.text(l.cancel));
    await tester.pumpAndSettle();
    expect(panels.calls, isNot(contains('rotateVisitor 3')));

    await _openBarMenu(tester);
    await tester.tap(find.text(l.panelVisitorRotate));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.panelVisitorRotate).last);
    await tester.pumpAndSettle();
    expect(panels.calls, contains('rotateVisitor 3'));
    expect(find.text(l.panelVisitorRotateDone), findsOneWidget);

    await _openBarMenu(tester);
    await tester.tap(find.text(l.delete));
    await tester.pumpAndSettle();
    expect(find.text(l.panelVisitorDeleteTip('Alice')), findsOneWidget);
    await tester.tap(find.text(l.delete).last);
    await tester.pumpAndSettle();

    expect(panels.calls, contains('deleteVisitor 3'));
    expect(find.byType(PanelVisitorView), findsNothing);
    expect(find.byType(PanelServerView), findsOneWidget);
    expect(find.text('Alice'), findsNothing);
  });

  testWidgets('keeps long share links intact on remote lines', (tester) async {
    await openAlice(tester);
    final l = currentAppLocalizations;
    final link = 'vless://alice@osaka.example.com:443?path=${'a' * 2100}#Osaka';
    await tester.tap(find.byTooltip(l.panelVisitorRemoteAdd));
    await tester.pumpAndSettle();
    await tester.enterText(_inForm(find.byType(TextField)).first, link);
    await _enter(tester, l.name, 'Osaka');
    await _save(tester, l.add);

    expect(panels.bodies['createRemoteLine 3'], containsPair('link', link));
  });

  testWidgets('lines on other servers are added from a link, renamed and '
      'removed', (tester) async {
    await openAlice(tester);
    final l = currentAppLocalizations;
    const link = 'vless://alice@osaka.example.com:443#Osaka';

    await tester.tap(find.byTooltip(l.panelVisitorRemoteAdd));
    await tester.pumpAndSettle();
    expect(find.text(l.panelVisitorRemoteNameHelp), findsOneWidget);
    await _save(tester, l.add);
    expect(find.text(l.panelVisitorRemoteLinkRequired), findsOneWidget);
    expect(panels.calls, isNot(contains('createRemoteLine 3')));

    await tester.enterText(_inForm(find.byType(TextField)).first, link);
    await _enter(tester, l.name, 'Osaka');
    panels.nextChangeFailure = const PanelException(
      status: 400,
      code: 'invalid',
      field: 'link',
    );
    await _save(tester, l.add);
    expect(
      tester
          .widget<DecorationListItem>(
            find
                .ancestor(
                  of: _inForm(find.byType(TextField)).first,
                  matching: find.byType(DecorationListItem),
                )
                .first,
          )
          .invalid,
      isTrue,
    );

    await _save(tester, l.add);
    expect(panels.bodies['createRemoteLine 3'], {
      'name': 'Osaka',
      'link': link,
    });
    expect(find.text(l.panelVisitorRemoteAdded), findsOneWidget);
    expect(find.text('Osaka'), findsOneWidget);

    await tester.tap(find.text('Osaka'));
    await tester.pumpAndSettle();
    expect(find.text(l.panelVisitorRemoteEdit), findsOneWidget);
    expect(find.text(l.panelVisitorRemoteNameHelpEdit), findsOneWidget);
    await _enter(tester, l.name, 'Osaka 2');
    await _save(tester, l.save);
    expect(panels.bodies['updateRemoteLine 3 100'], {
      'name': 'Osaka 2',
      'link': '',
    });

    await rightClick(tester, find.text('Osaka 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.delete));
    await tester.pumpAndSettle();
    expect(find.text(l.panelVisitorRemoteDeleteTip('Osaka 2')), findsOneWidget);
    await tester.tap(find.text(l.delete).last);
    await tester.pumpAndSettle();

    expect(panels.calls, contains('deleteRemoteLine 3 100'));
    expect(find.text('Osaka 2'), findsNothing);
    expect(find.text(l.panelVisitorRemoteEmpty), findsOneWidget);
  });

  testWidgets('each visitor row says how close it is to its limits, when it '
      'ends and resets, its exit, and the lines it may use', (tester) async {
    panels.visitors = [
      _alice.copyWith(nextResetAt: DateTime(2099, 1, 5, 12)),
      PanelVisitor(
        id: 5,
        name: 'Dave',
        quotaBytes: 10 * _gb,
        usedDown: 9 * _gb + _gb ~/ 2,
        expiresAt: DateTime.now().add(const Duration(days: 2)),
      ),
      PanelVisitor(
        id: 6,
        name: 'Eve',
        disabled: 'expired',
        expiresAt: DateTime(2001, 1, 1, 12),
      ),
      const PanelVisitor(id: 8, name: 'Frank', lineIds: []),
    ];
    await pump(tester);
    final l = currentAppLocalizations;

    expect(find.text(l.panelVisitorNextReset('2099-01-05')), findsOneWidget);
    expect(find.text(l.panelVisitorExitNote('Home exit')), findsOneWidget);
    expect(find.text(l.panelVisitorLinesNote('Tokyo REALITY')), findsOneWidget);
    expect(find.text(l.profileDaysLeft(2)), findsOneWidget);
    expect(find.textContaining(l.panelVisitorNearQuota), findsOneWidget);
    expect(find.textContaining(l.panelVisitorNearExpiry), findsOneWidget);
    expect(find.textContaining(l.visitorExpired), findsOneWidget);
    expect(find.text(l.panelVisitorEndedOn('2001-01-01')), findsOneWidget);
    expect(find.text(l.panelVisitorNoLines), findsOneWidget);
  });

  testWidgets('the share says which app to install on each kind of device', (
    tester,
  ) async {
    await openAlice(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.text('iPhone / iPad'));
    await tester.pumpAndSettle();
    expect(find.text('Shadowrocket'), findsOneWidget);
    expect(find.text('Streisand'), findsOneWidget);
    expect(
      find.text(l.panelVisitorAppsUse(l.panelVisitorFormatLinks)),
      findsNWidgets(2),
    );

    await tester.tap(find.text(l.panelVisitorAppsAndroid));
    await tester.pumpAndSettle();
    expect(find.text('Shadowrocket'), findsNothing);
    expect(find.text('v2rayNG'), findsOneWidget);
    expect(find.text('FlClash'), findsOneWidget);
    expect(
      find.text(l.panelVisitorAppsUse('Clash Meta / mihomo')),
      findsOneWidget,
    );
    expect(find.text(l.panelVisitorAppsGuide), findsOneWidget);
  });

  testWidgets('replacing keys moves the profile this device imported from the '
      'visitor to its new subscription', (tester) async {
    final imported = Profile.normal(
      label: 'Tokyo · Alice',
      url: 'https://tokyo.example.com/mintyx/sub/t3?format=myntra',
    );
    final other = Profile.normal(
      label: 'Elsewhere',
      url: 'https://other.example.com/sub/t3x',
    );
    await pump(tester, profiles: [imported, other]);
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;

    await _openBarMenu(tester);
    await tester.tap(find.text(l.panelVisitorRotate));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.panelVisitorRotate).last);
    await tester.pumpAndSettle();

    expect(
      panels.calls,
      containsAllInOrder(['rawShare 3', 'rotateVisitor 3', 'rawShare 3']),
    );
    const moved = 'https://tokyo.example.com/mintyx/sub/t3r?format=myntra';
    expect(profilesAction.updated.map((profile) => profile.url), [moved]);
    final profiles = container.read(profilesProvider);
    expect(profiles.getProfile(imported.id)?.url, moved);
    expect(profiles.getProfile(other.id)?.url, other.url);
    expect(find.text(l.panelVisitorRotateDoneHere), findsOneWidget);
  });

  testWidgets('deleting a visitor offers to delete the profile this device '
      'imported from it', (tester) async {
    final imported = Profile.normal(
      label: 'Tokyo · Alice',
      url: 'https://tokyo.example.com/mintyx/sub/t3?format=myntra',
    );
    await pump(tester, profiles: [imported]);
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;

    await _openBarMenu(tester);
    await tester.tap(find.text(l.delete));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.delete).last);
    await tester.pumpAndSettle();

    expect(panels.calls, contains('deleteVisitor 3'));
    expect(find.byType(PanelVisitorView), findsNothing);
    expect(
      find.text(l.panelVisitorDeleteProfilesTip('Tokyo · Alice')),
      findsOneWidget,
    );
    await tester.tap(find.text(l.delete).last);
    await tester.pumpAndSettle();

    expect(profilesAction.deleted, [imported.id]);
    expect(container.read(profilesProvider), isEmpty);
  });

  testWidgets('an SSH panel forgets the local profile of a deleted visitor, '
      'and refreshing skips visitors the panel no longer has', (tester) async {
    final alice = Profile.normal(label: 'Tokyo SSH · Alice');
    final bob = Profile.normal(label: 'Tokyo SSH · Bob');
    final gone = Profile.normal(label: 'Tokyo SSH · Gone');
    panels.deletedVisitors.add(9);
    await pump(
      tester,
      home: PanelServerView(serverId: 'ssh-tokyo'),
      servers: [
        _sshTokyo({_alice.id: alice.id, 4: bob.id, 9: gone.id}),
      ],
      profiles: [alice, bob, gone],
    );
    final l = currentAppLocalizations;
    Map<int, int> visitorProfiles() =>
        container.read(panelServerProvider('ssh-tokyo'))!.visitorProfiles;

    await openPanelMenu(tester, 'Tokyo SSH');
    await tester.tap(find.text(l.refreshSubscriptions));
    await tester.pumpAndSettle();

    expect(profilesAction.refetched, [alice.id, bob.id]);
    expect(visitorProfiles(), {_alice.id: alice.id, 4: bob.id});
    expect(find.text(l.subscriptionRefreshed), findsOneWidget);

    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    await _openBarMenu(tester);
    await tester.tap(find.text(l.delete));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.delete).last);
    await tester.pumpAndSettle();

    expect(
      find.text(l.panelVisitorDeleteProfilesTip('Tokyo SSH · Alice')),
      findsOneWidget,
    );
    await tester.tap(find.text(l.cancel));
    await tester.pumpAndSettle();

    expect(profilesAction.deleted, isEmpty);
    expect(visitorProfiles(), {4: bob.id});
  });

  testWidgets('a separate Hysteria2 password is kept when left empty, set when '
      'typed and dropped on request', (tester) async {
    panels.visitors = [_alice.copyWith(hasHy2Secret: true)];
    await openAlice(tester);
    final l = currentAppLocalizations;

    Future<void> edit() async {
      await tester.tap(find.byTooltip(l.edit));
      await tester.pumpAndSettle();
    }

    await edit();
    await _save(tester, l.save);
    expect(panels.bodies['updateVisitor 3'], isNot(contains('hy2Secret')));

    await edit();
    await _enter(tester, l.panelVisitorHy2Secret, 'own-password');
    await _save(tester, l.save);
    expect(
      panels.bodies['updateVisitor 3'],
      containsPair('hy2Secret', 'own-password'),
    );

    await edit();
    await tester.tap(await _row(tester, l.panelVisitorHy2SecretRemove));
    await tester.pumpAndSettle();
    expect(_inForm(find.text(l.panelVisitorHy2Secret)), findsNothing);
    await _save(tester, l.save);
    expect(panels.bodies['updateVisitor 3'], containsPair('hy2Secret', ''));
  });

  testWidgets('a visitor whose lines were all deleted saves as it is', (
    tester,
  ) async {
    panels.visitors = [_alice.copyWith(lineIds: const [])];
    await openAlice(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.byTooltip(l.edit));
    await tester.pumpAndSettle();
    await _save(tester, l.save);

    expect(find.text(l.panelVisitorPickLine), findsNothing);
    expect(panels.bodies['updateVisitor 3'], containsPair('lineIds', <int>[]));
    expect(find.text(l.panelVisitorSaved), findsOneWidget);
  });

  testWidgets('a data limit that may group thousands is refused, a decimal '
      'one is kept', (tester) async {
    await pump(tester);
    final l = currentAppLocalizations;

    await tester.tap(find.byTooltip(l.panelAddVisitor));
    await tester.pumpAndSettle();
    await _enter(tester, l.name, 'Carol');
    await _enter(tester, l.panelVisitorQuotaGb, '1,000');
    await _save(tester, l.create);

    expect(_invalid(tester, l.panelVisitorQuotaGb), isTrue);
    await _toTop(tester);
    expect(find.text(l.panelVisitorQuotaInvalid), findsOneWidget);
    expect(panels.calls, isNot(contains('createVisitor')));

    await _enter(tester, l.panelVisitorQuotaGb, '1,5');
    await _save(tester, l.create);

    expect(
      panels.bodies['createVisitor'],
      containsPair('quotaBytes', (1.5 * _gb).round()),
    );
  });

  testWidgets('saving new keys or lines fetches this device\'s profiles of '
      'the visitor again, and says when that failed', (tester) async {
    final local = Profile.normal(label: 'Tokyo SSH · Alice');
    final linked = Profile.normal(
      label: 'Alice on mihomo',
      url: 'https://tokyo.example.com/mintyx/sub/t3?format=mihomo',
    );
    await pump(
      tester,
      home: PanelServerView(serverId: 'ssh-tokyo'),
      servers: [
        _sshTokyo({_alice.id: local.id}),
      ],
      profiles: [local, linked],
    );
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;

    Future<void> edit() async {
      await tester.tap(find.byTooltip(l.edit));
      await tester.pumpAndSettle();
    }

    await edit();
    await _enter(tester, l.name, 'Alicia');
    await _save(tester, l.save);

    expect(profilesAction.refetched, isEmpty);
    expect(profilesAction.updated, isEmpty);
    expect(find.text(l.panelVisitorSaved), findsOneWidget);

    await edit();
    await _enter(tester, 'UUID', 'b831381d-6324-4d53-ad4f-8cda48b30811');
    await _save(tester, l.save);

    expect(profilesAction.refetched, [local.id]);
    expect(profilesAction.updated.map((profile) => profile.id), [linked.id]);
    expect(find.text(l.panelVisitorSavedHere), findsOneWidget);

    panels.deletedVisitors.add(_alice.id);
    await edit();
    await _pick(tester, l.panelVisitorLines, l.panelVisitorLinesAll);
    await _save(tester, l.save);

    expect(profilesAction.refetched, [local.id]);
    expect(find.text(l.panelVisitorSavedStale), findsOneWidget);
  });

  testWidgets('a visitor deleted after the user left its page leaves the '
      'page they went to open', (tester) async {
    final release = Completer<void>();
    await pump(
      tester,
      home: const Text('Servers'),
      wrap: (api) => _HeldDeleteApi(api, release.future),
    );
    unawaited(
      BaseNavigator.push(
        tester.element(find.text('Servers')),
        PanelServerView(serverId: 'tokyo'),
      ),
    );
    await tester.pumpAndSettle();
    await openPanelTab(tester, PanelDesktopTab.visitors);
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;

    await _openBarMenu(tester);
    await tester.tap(find.text(l.delete));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.delete).last);
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(PanelVisitorView))).pop();
    await tester.pumpAndSettle();
    release.complete();
    await tester.pumpAndSettle();

    expect(panels.calls, contains('deleteVisitor 3'));
    expect(find.text(l.panelVisitorDeleted), findsOneWidget);
    expect(find.byType(PanelServerView), findsOneWidget);
    expect(find.byType(PanelVisitorView), findsNothing);
  });

  testWidgets('a visitor deleted under a sheet takes only its own page away', (
    tester,
  ) async {
    final release = Completer<void>();
    await pump(tester, wrap: (api) => _HeldDeleteApi(api, release.future));
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    final l = currentAppLocalizations;

    await _openBarMenu(tester);
    await tester.tap(find.text(l.delete));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.delete).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(l.edit));
    await tester.pumpAndSettle();
    release.complete();
    await tester.pumpAndSettle();

    expect(find.byType(FormPage), findsOneWidget);
    expect(find.byType(PanelVisitorView, skipOffstage: false), findsNothing);
    expect(find.byType(PanelServerView, skipOffstage: false), findsOneWidget);
  });

  testWidgets('names listed together take the language\'s separator', (
    tester,
  ) async {
    final myntra = Profile.normal(
      label: 'Tokyo · Alice',
      url: 'https://tokyo.example.com/mintyx/sub/t3?format=myntra',
    );
    final mihomo = Profile.normal(
      label: 'Tokyo · Alice mihomo',
      url: 'https://tokyo.example.com/mintyx/sub/t3?format=mihomo',
    );
    panels.visitors = [
      _alice.copyWith(lineIds: const [1, 2]),
    ];
    await pump(tester, profiles: [myntra, mihomo], locale: const Locale('zh'));
    final l = currentAppLocalizations;

    expect(
      find.text(l.panelVisitorLinesNote('Tokyo REALITY、Tokyo Naive')),
      findsOneWidget,
    );

    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    await _openBarMenu(tester);
    await tester.tap(find.text(l.delete));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.delete).last);
    await tester.pumpAndSettle();

    expect(
      find.text(
        l.panelVisitorDeleteProfilesTipMany(
          '「Tokyo · Alice」、「Tokyo · Alice mihomo」',
        ),
      ),
      findsOneWidget,
    );
  });
}
