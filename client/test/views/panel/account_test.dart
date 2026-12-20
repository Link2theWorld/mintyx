import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/login_key.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_account.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/profiles/panel/account.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_panel.dart';
import '../../helpers/preferences.dart';
import '../../helpers/test_app.dart';

const _tokyo = PanelServer(
  id: 'tokyo',
  name: 'Tokyo',
  url: 'https://tokyo.example.com/mintyx',
  fingerprint: fakePanelCertificate,
);

final _sshTokyo = PanelServer(
  id: 'ssh-tokyo',
  name: 'Tokyo SSH',
  transport: PanelTransport.ssh,
  sshHost: '203.0.113.7',
  sshPort: 22,
  sshUser: 'mintyx-link',
  sshHostKey: fakeSshHostKey,
  panelAddress: '127.0.0.1:8088',
);

Finder _field(String title) => find.descendant(
  of: find.ancestor(of: find.text(title), matching: find.byType(FormRow)),
  matching: find.byType(EditableText),
);

void main() {
  late FakeSecretStore store;
  late FakePanels panels;
  late ValueNotifier<bool> shown;

  setUp(() {
    store = FakeSecretStore()
      ..secrets.addAll({
        _tokyo.id: fakePanelToken,
        _sshTokyo.id: PanelSecrets(
          token: fakePanelToken,
          privateKey: fakeSshPrivateKey,
        ).encode(),
      });
    panels = FakePanels();
    shown = ValueNotifier(true);
  });

  tearDown(() => shown.dispose());

  Future<void> pumpAccount(
    WidgetTester tester, {
    PanelServer server = _tokyo,
  }) async {
    await mockPreferences({
      'panel_servers': json.encode([server]),
    });
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: panels.overrides(store));
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(900, 1600);
    container.read(panelServersProvider);
    await tester.runAsync(pumpEventQueue);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: HostApp(
          navigatorKey: globalState.navigatorKey,
          locale: const Locale('en'),
          builder: (context, child) => wrapAppScopes(
            context,
            BannerHost(stacked: false, topInset: 0, child: child!),
          ),
          home: ValueListenableBuilder(
            valueListenable: shown,
            builder: (_, show, _) => show
                ? PanelAccountView(serverId: server.id)
                : const SizedBox.shrink(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> signIn(
    WidgetTester tester, {
    String password = 'correct horse battery',
  }) async {
    final l = currentAppLocalizations;
    await tester.enterText(_field(l.username), 'admin');
    await tester.enterText(_field(l.password), password);
    await tester.tap(find.byTooltip(l.panelAccountSignIn));
    await tester.pumpAndSettle();
  }

  Future<void> confirmPassword(
    WidgetTester tester, {
    String password = 'correct horse battery',
  }) async {
    await tester.enterText(
      find.descendant(
        of: find.byType(InputDialog),
        matching: find.byType(EditableText),
      ),
      password,
    );
    await tester.tap(find.text(currentAppLocalizations.submit));
    await tester.pumpAndSettle();
  }

  /// This device in the panel's Touch ID mode, with the keys the panel knows.
  FakeLoginKeys holdKeys() {
    panels.account.loginKeys = [
      const PanelLoginKey(id: 1, publicKey: 'software-public'),
      const PanelLoginKey(
        id: 2,
        hardware: true,
        scope: PanelTokenScope.write,
        publicKey: 'hardware-public',
      ),
    ];
    store.secrets[_tokyo.id] = const PanelSecrets(
      loginKey: PanelDeviceKey(
        id: 1,
        publicKey: 'software-public',
        privateKey: 'software-private',
      ),
      hardwareKey: PanelDeviceKey(
        id: 2,
        publicKey: 'hardware-public',
        privateKey: 'hardware-private',
      ),
    ).encode();
    return panels.loginKeys = FakeLoginKeys();
  }

  Future<void> changePassword(WidgetTester tester, String next) async {
    final l = currentAppLocalizations;
    await tester.tap(find.text(l.panelAccountChangePassword));
    await tester.pumpAndSettle();
    await tester.enterText(
      _field(l.panelAccountCurrentPassword),
      panels.account.password,
    );
    await tester.enterText(_field(l.panelAccountNewPassword), next);
    await tester.enterText(_field(l.panelAccountRepeatPassword), next);
    await tester.tap(find.text(l.save));
    await tester.pumpAndSettle();
  }

  testWidgets('a password changed from a key session signs in with the key '
      'again', (tester) async {
    final l = currentAppLocalizations;
    holdKeys();
    await pumpAccount(tester);
    expect(find.text(l.panelAccountSignedIn), findsOneWidget);
    final prompts = panels.account.touchIdPrompts;

    await changePassword(tester, 'a longer passphrase');

    expect(panels.account.password, 'a longer passphrase');
    expect(find.text(l.panelAccountPasswordChanged), findsOneWidget);
    expect(panels.account.touchIdPrompts, prompts + 1);
    await tester.tap(find.byTooltip(l.refresh));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountSignedIn), findsOneWidget);
    expect(find.text(l.panelAccountSessionEnded), findsNothing);
  });

  testWidgets('a password change stands when the key cannot sign in again', (
    tester,
  ) async {
    final l = currentAppLocalizations;
    final keys = holdKeys();
    await pumpAccount(tester);
    keys.hardwareSignFailure = const LoginKeyCancelledException();

    await changePassword(tester, 'a longer passphrase');

    expect(panels.account.password, 'a longer passphrase');
    expect(find.text(l.panelAccountPasswordChanged), findsOneWidget);
    expect(find.text(l.panelAccountCurrentPassword), findsNothing);
    expect(find.text(l.panelAccountSignedIn), findsNothing);
    expect(find.text(l.panelAccountSessionEnded), findsNothing);
    expect(find.text(l.panelAccountTouchIdSignIn), findsOneWidget);
  });

  testWidgets('a hardware key this Mac cannot sign with leaves the password '
      'as a way back to the token', (tester) async {
    final l = currentAppLocalizations;
    final keys = holdKeys()
      ..hardwareSignFailure = const LoginKeyException('denied');
    await pumpAccount(tester);
    expect(find.text(l.loginKeyDenied), findsOneWidget);
    expect(find.text(l.username), findsNothing);

    keys.hardwareSignFailure = const LoginKeyException('failed', 'no blob');
    await tester.tap(find.text(l.panelAccountTouchIdSignIn));
    await tester.pumpAndSettle();
    expect(find.text(l.panelKeyCannotSign), findsOneWidget);
    expect(find.text(l.panelKeyRejected), findsNothing);

    await signIn(tester);

    final held = PanelSecrets.decode(store.secrets[_tokyo.id])!;
    expect(held.signInMode, PanelSignInMode.password);
    expect(panels.account.pairingTokens, contains(held.token));
    expect(panels.account.loginKeys, isEmpty);
    expect(find.text(l.panelSignInChanged), findsOneWidget);
  });

  testWidgets('a hardware key that signs again no longer offers the way back '
      'to the token', (tester) async {
    final l = currentAppLocalizations;
    final keys = holdKeys()
      ..hardwareSignFailure = const LoginKeyException('failed', 'busy');
    await pumpAccount(tester);
    expect(find.text(l.panelKeyCannotSign), findsOneWidget);

    keys.hardwareSignFailure = null;
    await tester.tap(find.text(l.panelAccountTouchIdSignIn));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountSignedIn), findsOneWidget);

    panels.account.sessions.clear();
    await tester.tap(find.byTooltip(l.refresh));
    await tester.pumpAndSettle();

    expect(find.text(l.panelAccountTouchIdSignIn), findsOneWidget);
    expect(find.text(l.panelKeyCannotSign), findsNothing);
    expect(find.text(l.username), findsNothing);
    final held = PanelSecrets.decode(store.secrets[_tokyo.id])!;
    expect(held.signInMode, PanelSignInMode.hardware);
  });

  testWidgets('a login key the panel refuses leaves the password as a way '
      'back to the token', (tester) async {
    final l = currentAppLocalizations;
    panels.loginKeys = FakeLoginKeys();
    store.secrets[_tokyo.id] = const PanelSecrets(
      loginKey: PanelDeviceKey(
        id: 9,
        publicKey: 'removed-public',
        privateKey: 'removed-private',
      ),
    ).encode();
    await pumpAccount(tester);

    expect(find.text(l.panelKeyRejected), findsOneWidget);
    await signIn(tester);

    final held = PanelSecrets.decode(store.secrets[_tokyo.id])!;
    expect(held.signInMode, PanelSignInMode.password);
    expect(panels.account.pairingTokens, contains(held.token));
    expect(panels.calls, contains('deleteLoginKey 9'));
    expect(find.text(l.panelSignInChanged), findsOneWidget);
    expect(find.text(l.panelAccountSignedIn), findsOneWidget);
  });

  testWidgets('signs in, loads the account, and signs out as the page goes', (
    tester,
  ) async {
    final l = currentAppLocalizations;
    panels.account.tokens = [
      PanelToken(
        id: 7,
        name: 'Myntra',
        scope: PanelTokenScope.write,
        createdAt: DateTime(2026, 12),
      ),
    ];
    await pumpAccount(tester);

    expect(find.text(l.panelAccountSignInNote), findsOneWidget);
    await tester.tap(find.byTooltip(l.panelAccountSignIn));
    await tester.pumpAndSettle();
    expect(find.text(l.emptyTip(l.username)), findsOneWidget);
    expect(panels.calls, isNot(contains('login')));

    await signIn(tester);

    expect(find.text('admin'), findsOneWidget);
    expect(find.text(l.panelAccountSignedIn), findsOneWidget);
    expect(find.text(l.panelAccountTotpTurnOn), findsOneWidget);
    expect(find.text('Myntra'), findsOneWidget);
    expect(find.text(l.panelAccountTokenWrite), findsOneWidget);
    expect(find.text(l.panelAccountTokenUnused('2026-12-01')), findsOneWidget);
    expect(panels.account.sessions, hasLength(1));

    shown.value = false;
    await tester.pumpAndSettle();
    await tester.runAsync(pumpEventQueue);
    await tester.pumpAndSettle();

    expect(panels.calls, contains('logout'));
    expect(panels.account.sessions, isEmpty);
  });

  testWidgets('asks for the code once two-step sign-in is on', (tester) async {
    final l = currentAppLocalizations;
    panels.account.totp = true;
    await pumpAccount(tester);

    await signIn(tester);
    expect(find.text(l.panelAccountCodeNote), findsOneWidget);
    expect(panels.account.sessions, isEmpty);

    await tester.tap(find.byTooltip(l.panelAccountSignIn));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountCodeSixDigits), findsOneWidget);

    await tester.enterText(_field(l.panelAccountCode), '000000');
    await tester.tap(find.byTooltip(l.panelAccountSignIn));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountWrongCode), findsOneWidget);

    await tester.enterText(_field(l.panelAccountCode), '123456');
    await tester.tap(find.byTooltip(l.panelAccountSignIn));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountSignedIn), findsOneWidget);
    expect(find.text(l.panelAccountTotpTurnOff), findsOneWidget);
    expect(panels.calls, containsAllInOrder(['login', 'loginTotp']));
  });

  testWidgets('an expired two-step challenge starts the sign-in over', (
    tester,
  ) async {
    final l = currentAppLocalizations;
    panels.account.totp = true;
    await pumpAccount(tester);
    await signIn(tester);
    expect(find.text(l.panelAccountCodeNote), findsOneWidget);

    panels.account.challenge = 'a newer challenge';
    await tester.enterText(_field(l.panelAccountCode), '123456');
    await tester.tap(find.byTooltip(l.panelAccountSignIn));
    await tester.pumpAndSettle();

    expect(find.text(l.panelAccountSignInExpired), findsOneWidget);
    expect(find.text(l.panelAccountCodeNote), findsNothing);
    expect(
      tester.widget<EditableText>(_field(l.password)).controller.text,
      'correct horse battery',
    );
    expect(panels.account.sessions, isEmpty);

    await tester.tap(find.byTooltip(l.panelAccountSignIn));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountCodeNote), findsOneWidget);
    expect(panels.calls.where((call) => call == 'login'), hasLength(2));
  });

  testWidgets('says why a sign-in fails', (tester) async {
    final l = currentAppLocalizations;
    await pumpAccount(tester);

    await signIn(tester, password: 'not the password');
    expect(find.text(l.panelAccountWrongLogin), findsOneWidget);

    panels.failures[_tokyo.name] = const PanelException(
      status: 429,
      code: 'rate_limited',
    );
    await tester.tap(find.byTooltip(l.panelAccountSignIn));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountLocked), findsOneWidget);
    expect(find.text(l.panelAccountSignedIn), findsNothing);
  });

  testWidgets('a plain HTTP panel warns that the password goes unencrypted', (
    tester,
  ) async {
    final l = currentAppLocalizations;
    const plain = PanelServer(
      id: 'plain',
      name: 'Plain',
      url: 'http://203.0.113.7:8088',
    );
    store.secrets[plain.id] = fakePanelToken;
    await pumpAccount(tester, server: plain);

    expect(
      find.text(
        '${l.panelAccountSignInNote}\n${l.panelAccountPlainHttpWarning}',
      ),
      findsOneWidget,
    );
  });

  for (final (label, server) in [
    ('HTTPS', _tokyo),
    ('SSH', _sshTokyo),
    (
      'local plain HTTP',
      const PanelServer(
        id: 'local-plain',
        name: 'Local',
        url: 'http://127.0.0.1:8088',
      ),
    ),
  ]) {
    testWidgets('a $label panel signs in without the plain HTTP warning', (
      tester,
    ) async {
      final l = currentAppLocalizations;
      store.secrets.putIfAbsent(server.id, () => fakePanelToken);
      await pumpAccount(tester, server: server);

      expect(find.text(l.panelAccountSignInNote), findsOneWidget);
      expect(find.textContaining(l.panelAccountPlainHttpWarning), findsNothing);
    });
  }

  testWidgets('changes the password', (tester) async {
    final l = currentAppLocalizations;
    await pumpAccount(tester);
    await signIn(tester);

    await tester.tap(find.text(l.panelAccountChangePassword));
    await tester.pumpAndSettle();
    await tester.enterText(_field(l.panelAccountCurrentPassword), 'wrong one');
    await tester.enterText(_field(l.panelAccountNewPassword), 'short');
    await tester.tap(find.text(l.save));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountPasswordShort), findsOneWidget);

    await tester.enterText(
      _field(l.panelAccountNewPassword),
      'a longer passphrase',
    );
    await tester.enterText(_field(l.panelAccountRepeatPassword), 'different');
    await tester.tap(find.text(l.save));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountPasswordMismatch), findsOneWidget);

    await tester.enterText(
      _field(l.panelAccountRepeatPassword),
      'a longer passphrase',
    );
    await tester.tap(find.text(l.save));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountWrongPassword), findsOneWidget);

    await tester.enterText(
      _field(l.panelAccountCurrentPassword),
      'correct horse battery',
    );
    await tester.tap(find.text(l.save));
    await tester.pumpAndSettle();

    expect(find.text(l.panelAccountPasswordChanged), findsOneWidget);
    expect(find.text(l.panelAccountCurrentPassword), findsNothing);
    expect(panels.account.password, 'a longer passphrase');
  });

  testWidgets('turns two-step sign-in on with the password and a code, '
      'then off', (tester) async {
    final l = currentAppLocalizations;
    await pumpAccount(tester);
    await signIn(tester);

    await tester.tap(find.text(l.panelAccountTotpTurnOn));
    await tester.pumpAndSettle();
    expect(find.byType(QrCodeView), findsOneWidget);
    expect(find.text(panels.account.totpSecret), findsOneWidget);

    await tester.enterText(_field(l.panelAccountCode), '123456');
    await tester.tap(find.text(l.turnOn));
    await tester.pumpAndSettle();
    expect(find.text(l.emptyTip(l.password)), findsOneWidget);
    expect(panels.calls, isNot(contains('enableTotp')));

    await tester.enterText(_field(l.password), 'not the password');
    await tester.tap(find.text(l.turnOn));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountWrongPassword), findsOneWidget);
    expect(panels.account.totp, isFalse);

    await tester.enterText(_field(l.password), 'correct horse battery');
    await tester.enterText(_field(l.panelAccountCode), '999999');
    await tester.tap(find.text(l.turnOn));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountWrongCode), findsOneWidget);
    expect(panels.account.totp, isFalse);

    await tester.enterText(_field(l.panelAccountCode), '123456');
    await tester.tap(find.text(l.turnOn));
    await tester.pumpAndSettle();
    expect(panels.bodies['enableTotp'], {
      'password': 'correct horse battery',
      'code': '123456',
    });
    expect(find.text(l.panelAccountTotpEnabled), findsOneWidget);
    expect(find.text(l.enabled), findsOneWidget);
    expect(panels.account.totp, isTrue);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();

    await tester.tap(find.text(l.panelAccountTotpTurnOff));
    await tester.pumpAndSettle();
    await tester.enterText(_field(l.password), 'not the password');
    await tester.enterText(_field(l.panelAccountCode), '123456');
    await tester.tap(find.text(l.turnOff));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountWrongPassword), findsOneWidget);

    await tester.enterText(_field(l.password), 'correct horse battery');
    await tester.enterText(_field(l.panelAccountCode), '654321');
    await tester.tap(find.text(l.turnOff));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountWrongCode), findsOneWidget);
    expect(panels.account.totp, isTrue);

    await tester.enterText(_field(l.panelAccountCode), '123456');
    await tester.tap(find.text(l.turnOff));
    await tester.pumpAndSettle();

    expect(panels.calls, contains('disableTotp'));
    expect(panels.account.totp, isFalse);
    expect(find.text(l.disabled), findsOneWidget);
    expect(find.text(l.panelAccountTotpDisabled), findsOneWidget);
  });

  testWidgets('creates a token, shows it once, and revokes it after a '
      'warning', (tester) async {
    final l = currentAppLocalizations;
    await pumpAccount(tester);
    await signIn(tester);
    expect(find.text(l.panelAccountNoTokens), findsOneWidget);

    await tester.tap(find.byTooltip(l.panelAccountNewToken));
    await tester.pumpAndSettle();
    await tester.enterText(_field(l.name), 'laptop');
    await tester.enterText(_field(l.password), 'correct horse battery');
    panels.nextChangeFailure = const PanelException(
      status: 409,
      code: 'conflict',
      field: 'name',
    );
    await tester.tap(find.text(l.create));
    await tester.pumpAndSettle();
    expect(find.text(l.panelNameTaken), findsOneWidget);

    await tester.tap(find.text(l.panelAccountTokenScope));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.panelAccountTokenWrite).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.create));
    await tester.pumpAndSettle();

    const secret = 'mtx_FakeNewToken100abcdefghijklmnop';
    expect(find.text(l.panelAccountTokenOnce), findsOneWidget);
    expect(find.text(secret), findsOneWidget);
    expect(panels.bodies['createToken laptop'], {
      'name': 'laptop',
      'scope': PanelTokenScope.write,
      'password': 'correct horse battery',
    });

    await tester.tap(find.text(l.done));
    await tester.pumpAndSettle();
    expect(find.text(secret), findsNothing);
    expect(find.text('laptop'), findsOneWidget);
    expect(find.text(l.panelAccountTokenWrite), findsOneWidget);

    await tester.longPress(find.text('laptop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.panelAccountRevoke));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountRevokeTip('laptop')), findsOneWidget);
    await tester.tap(find.text(l.cancel));
    await tester.pumpAndSettle();
    expect(
      panels.calls.where((call) => call.startsWith('deleteToken')),
      isEmpty,
    );

    await tester.longPress(find.text('laptop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.panelAccountRevoke));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.panelAccountRevoke).last);
    await tester.pumpAndSettle();

    expect(panels.calls, contains('deleteToken 100'));
    expect(find.text(l.panelAccountTokenRevoked('laptop')), findsOneWidget);
    expect(find.text(l.panelAccountNoTokens), findsOneWidget);
  });

  testWidgets('a new token takes the panel password', (tester) async {
    final l = currentAppLocalizations;
    await pumpAccount(tester);
    await signIn(tester);
    await tester.tap(find.byTooltip(l.panelAccountNewToken));
    await tester.pumpAndSettle();
    await tester.enterText(_field(l.name), 'laptop');

    await tester.tap(find.text(l.create));
    await tester.pumpAndSettle();
    expect(find.text(l.emptyTip(l.password)), findsOneWidget);
    expect(panels.calls, isNot(contains('createToken laptop')));

    await tester.enterText(_field(l.password), 'wrong');
    await tester.tap(find.text(l.create));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountWrongPassword), findsOneWidget);
    expect(panels.account.tokens, isEmpty);
  });

  testWidgets('a revoke confirmed after the session ended does nothing', (
    tester,
  ) async {
    final l = currentAppLocalizations;
    panels.account.tokens = [const PanelToken(id: 7, name: 'laptop')];
    await pumpAccount(tester);
    await signIn(tester);

    await tester.longPress(find.text('laptop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.panelAccountRevoke));
    await tester.pumpAndSettle();
    panels.account.sessions.clear();
    globalState.container.invalidate(panelTokensProvider(_tokyo.id));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountSignedIn), findsNothing);

    await tester.tap(find.text(l.panelAccountRevoke).last);
    await tester.pumpAndSettle();

    expect(panels.calls, isNot(contains('deleteToken 7')));
    expect(find.text(l.panelAccountSessionEnded), findsOneWidget);
    expect(find.textContaining('unmounted'), findsNothing);
  });

  testWidgets('a panel with 50 tokens takes no more', (tester) async {
    final l = currentAppLocalizations;
    panels.account.tokens = [
      for (var id = 1; id <= 50; id++) PanelToken(id: id, name: 'token $id'),
    ];
    await pumpAccount(tester);
    await signIn(tester);

    await tester.tap(find.byTooltip(l.panelAccountNewToken));
    await tester.pumpAndSettle();
    await tester.enterText(_field(l.name), 'laptop');
    await tester.tap(find.text(l.create));
    await tester.pumpAndSettle();

    expect(find.text(l.panelAccountTokenLimit), findsOneWidget);
    expect(panels.calls, isNot(contains('createToken laptop')));
  });

  testWidgets('makes a connection code for another device', (tester) async {
    final l = currentAppLocalizations;
    panels.settings = const PanelSettings(publicHost: 'vpn.example.com');
    panels.account.tokens = [const PanelToken(id: 1, name: 'Myntra')];
    await pumpAccount(tester);
    await signIn(tester);
    expect(find.text(l.panelAccountConnectLoopback(_tokyo.host)), findsNothing);

    panels.nextChangeFailure = const PanelException(
      status: 409,
      code: 'conflict',
      field: 'name',
    );
    await tester.tap(find.text(l.panelAccountCreateCode));
    await tester.pumpAndSettle();
    await confirmPassword(tester);

    expect(
      panels.calls.where((call) => call.startsWith('createToken')).toList(),
      ['createToken Myntra 2', 'createToken Myntra 2'],
    );
    expect(panels.calls, containsAll(['settings', 'tls']));
    final code = tester.widget<QrCodeView>(find.byType(QrCodeView)).data;
    final pairing = PanelPairing.parse(code);
    expect(pairing.url, _tokyo.url);
    expect(pairing.name, 'vpn.example.com');
    expect(pairing.fingerprint, fakePanelCertificate);
    expect(isPanelToken(pairing.token), isTrue);
    expect(
      find.textContaining(l.panelAccountConnectOnce('Myntra 2')),
      findsOneWidget,
    );
    expect(find.textContaining(l.panelAccountConnectPinned), findsOneWidget);
    expect(panels.bodies['createToken Myntra 2'], {
      'name': 'Myntra 2',
      'scope': PanelTokenScope.write,
      'pairing': true,
      'password': 'correct horse battery',
    });
  });

  testWidgets('a connection code takes the panel password', (tester) async {
    final l = currentAppLocalizations;
    await pumpAccount(tester);
    await signIn(tester);

    await tester.tap(find.text(l.panelAccountCreateCode));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountConfirmPassword), findsOneWidget);
    await tester.tap(find.text(l.cancel));
    await tester.pumpAndSettle();
    expect(panels.calls, isNot(contains('settings')));

    await tester.tap(find.text(l.panelAccountCreateCode));
    await tester.pumpAndSettle();
    await confirmPassword(tester, password: 'wrong');

    expect(find.text(l.panelAccountWrongPassword), findsOneWidget);
    expect(find.byType(QrCodeView), findsNothing);
    expect(panels.account.tokens, isEmpty);
  });

  testWidgets('a connection code says when the panel holds 50 tokens', (
    tester,
  ) async {
    final l = currentAppLocalizations;
    await pumpAccount(tester);
    await signIn(tester);

    panels.nextChangeFailure = const PanelException(
      status: 400,
      code: 'invalid',
      field: 'name',
      message: 'there are already 50 tokens; revoke some first',
    );
    await tester.tap(find.text(l.panelAccountCreateCode));
    await tester.pumpAndSettle();
    await confirmPassword(tester);

    expect(find.text(l.panelAccountTokenLimit), findsOneWidget);
    expect(find.byType(QrCodeView), findsNothing);
  });

  testWidgets('a code made after the page went makes no token', (tester) async {
    await mockPreferences({
      'panel_servers': json.encode([_tokyo]),
    });
    final container = ProviderContainer(overrides: panels.overrides(store));
    addTearDown(container.dispose);
    globalState.container = container;
    container
      ..read(panelServersProvider)
      ..listen(panelAccountProvider(_tokyo.id), (_, _) {});
    await tester.runAsync(pumpEventQueue);
    final account = container.read(panelAccountProvider(_tokyo.id).notifier);
    await tester.runAsync(
      () => account.signIn('admin', 'correct horse battery'),
    );

    final code = await tester.runAsync(() {
      final pending = account.connectDevice(
        _tokyo,
        password: 'correct horse battery',
      );
      container.dispose();
      return pending;
    });

    expect(code, isNull);
    expect(panels.calls, containsAll(['settings', 'tls']));
    expect(
      panels.calls.where((call) => call.startsWith('createToken')),
      isEmpty,
    );
  });

  testWidgets('a panel paired at a local address warns that its code works '
      'only here', (tester) async {
    final l = currentAppLocalizations;
    const local = PanelServer(
      id: 'local',
      name: 'Local',
      url: 'https://127.0.0.1:8443',
      fingerprint: fakePanelCertificate,
    );
    store.secrets[local.id] = fakePanelToken;
    await pumpAccount(tester, server: local);
    await signIn(tester);

    expect(
      find.text(l.panelAccountConnectLoopback('127.0.0.1')),
      findsOneWidget,
    );
    expect(find.text(l.panelAccountCreateCode), findsOneWidget);
  });

  testWidgets('an SSH panel explains why it has no connection code', (
    tester,
  ) async {
    final l = currentAppLocalizations;
    await pumpAccount(tester, server: _sshTokyo);
    await signIn(tester);

    expect(find.text(l.panelAccountSshOnly), findsOneWidget);
    expect(find.text(l.panelAccountCreateCode), findsNothing);
    expect(panels.calls, contains('login'));
  });

  testWidgets('a session the panel ended returns to the sign-in form', (
    tester,
  ) async {
    final l = currentAppLocalizations;
    await pumpAccount(tester);
    await signIn(tester);

    panels.account.sessions.clear();
    await tester.tap(find.byTooltip(l.refresh));
    await tester.pumpAndSettle();

    expect(find.text(l.panelAccountSessionEnded), findsOneWidget);
    expect(find.byTooltip(l.panelAccountSignIn), findsOneWidget);
    expect(find.text(l.panelAccountSignedIn), findsNothing);

    await tester.enterText(_field(l.password), 'correct horse battery');
    await tester.tap(find.byTooltip(l.panelAccountSignIn));
    await tester.pumpAndSettle();
    expect(find.text(l.panelAccountSignedIn), findsOneWidget);
  });

  testWidgets('a form whose session ends closes onto the sign-in form', (
    tester,
  ) async {
    final l = currentAppLocalizations;
    await pumpAccount(tester);
    await signIn(tester);

    await tester.tap(find.text(l.panelAccountChangePassword));
    await tester.pumpAndSettle();
    await tester.enterText(
      _field(l.panelAccountCurrentPassword),
      'correct horse battery',
    );
    await tester.enterText(_field(l.panelAccountNewPassword), 'new passphrase');
    await tester.enterText(
      _field(l.panelAccountRepeatPassword),
      'new passphrase',
    );
    panels.account.sessions.clear();
    await tester.tap(find.text(l.save));
    await tester.pumpAndSettle();

    expect(find.text(l.panelAccountCurrentPassword), findsNothing);
    expect(find.byTooltip(l.panelAccountSignIn), findsOneWidget);
    expect(panels.account.password, 'correct horse battery');
  });
}
