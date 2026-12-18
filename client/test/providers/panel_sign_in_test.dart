import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/app_localizations.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/common/secret_store.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_sign_in.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_panel.dart';
import '../helpers/preferences.dart';

const _tokyo = PanelServer(
  id: 'tokyo',
  name: 'Tokyo',
  url: 'https://tokyo.example.com/mintyx',
  fingerprint: fakePanelCertificate,
);

DioException _connectionLost() => DioException(
  requestOptions: RequestOptions(path: 'api/login-keys/exchange'),
  type: DioExceptionType.connectionError,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSecretStore store;
  late FakePanels panels;
  late FakeLoginKeys keys;
  late ProviderContainer container;
  var passwordAsked = 0;

  setUp(() async {
    passwordAsked = 0;
    await mockPreferences({
      'panel_servers': json.encode([_tokyo]),
    });
    store = FakeSecretStore()..secrets[_tokyo.id] = fakePanelToken;
    keys = FakeLoginKeys();
    panels = FakePanels()..loginKeys = keys;
    container = ProviderContainer(overrides: panels.overrides(store));
    addTearDown(container.dispose);
    await container.read(panelServersProvider.notifier).ensureLoaded();
  });

  PanelSecrets secrets() => PanelSecrets.decode(store.secrets[_tokyo.id])!;

  Future<PanelSignInSwitch> setMode(PanelSignInMode mode, {String? password}) =>
      container
          .read(panelSignInActionsProvider.notifier)
          .setMode(
            _tokyo,
            mode,
            password: () async {
              passwordAsked++;
              return password ?? panels.account.password;
            },
          );

  Future<PanelSignInMode> derivedMode() async =>
      (await container.read(panelSignInProvider(_tokyo.id).future)).mode;

  final l = lookupAppLocalizations(const Locale('en'));

  Map<int, String> scopes() => {
    for (final key in panels.account.loginKeys) key.id: key.scope,
  };

  test(
    'the pairing token turns into an everyday key and a hardware key',
    () async {
      await setMode(PanelSignInMode.hardware);

      final held = secrets();
      expect(held.token, isEmpty);
      expect(held.signInMode, PanelSignInMode.hardware);
      expect(held.loginKey?.privateKey, 'software-private-1');
      expect(held.hardwareKey?.privateKey, 'hardware-private-2');
      expect(scopes(), {
        held.loginKey!.id: PanelTokenScope.read,
        held.hardwareKey!.id: PanelTokenScope.write,
      });
      expect(panels.account.revokedTokens, {fakePanelToken});
      expect(
        (await container.read(panelSignInProvider(_tokyo.id).future)).mode,
        PanelSignInMode.hardware,
      );
    },
  );

  test('turning Touch ID on and off moves the right to change', () async {
    await setMode(PanelSignInMode.key);
    final everyday = secrets().loginKey!.id;
    expect(scopes(), {everyday: PanelTokenScope.write});

    await setMode(PanelSignInMode.hardware);
    final hardware = secrets().hardwareKey!.id;
    expect(scopes(), {
      everyday: PanelTokenScope.read,
      hardware: PanelTokenScope.write,
    });

    final prompts = panels.account.touchIdPrompts;
    await setMode(PanelSignInMode.key);
    expect(panels.account.touchIdPrompts, greaterThan(prompts));
    expect(secrets().signInMode, PanelSignInMode.key);
    expect(scopes(), {everyday: PanelTokenScope.write});
  });

  test('back to the password gets a new token and drops the keys', () async {
    await setMode(PanelSignInMode.hardware);
    await setMode(PanelSignInMode.password);

    final held = secrets();
    expect(held.signInMode, PanelSignInMode.password);
    expect(held.token, startsWith('mtx_FakeNewToken'));
    expect(panels.account.tokens.map((token) => token.name), ['Myntra']);
    expect(panels.account.loginKeys, isEmpty);
    expect(
      panels.bodies['createToken Myntra'],
      containsPair('password', panels.account.password),
    );
  });

  test('only a switch that has the panel make a token or a key asks for the '
      'password', () async {
    await setMode(PanelSignInMode.key);
    expect(passwordAsked, 0);

    await setMode(PanelSignInMode.hardware);
    expect(passwordAsked, 1);
    await setMode(PanelSignInMode.key);
    expect(passwordAsked, 1);

    await setMode(PanelSignInMode.password);
    expect(passwordAsked, 2);
  });

  test('a switch without the password, or with a wrong one, changes '
      'nothing', () async {
    await setMode(PanelSignInMode.key);
    final everyday = secrets();
    final calls = panels.calls.length;

    expect(
      await container
          .read(panelSignInActionsProvider.notifier)
          .setMode(_tokyo, PanelSignInMode.hardware),
      PanelSignInSwitch.unchanged,
    );
    expect(
      await container
          .read(panelSignInActionsProvider.notifier)
          .setMode(
            _tokyo,
            PanelSignInMode.password,
            password: () async => null,
          ),
      PanelSignInSwitch.unchanged,
    );
    expect(panels.calls.skip(calls), isEmpty);

    for (final mode in [PanelSignInMode.hardware, PanelSignInMode.password]) {
      await expectLater(
        setMode(mode, password: 'wrong'),
        throwsA(
          isA<PanelException>().having((e) => e.field, 'field', 'password'),
        ),
      );
    }
    expect(secrets().encode(), everyday.encode());
    expect(panels.account.loginKeys, hasLength(1));
    expect(panels.account.tokens, isEmpty);
  });

  test('a panel too old for login keys leaves the token in place', () async {
    panels.nextChangeFailure = const PanelException(
      status: 404,
      code: 'not_found',
      message: 'no such endpoint',
    );
    final error = await setMode(
      PanelSignInMode.key,
    ).then<Object?>((_) => null, onError: (Object e) => e);
    expect(
      error,
      isA<PanelException>().having((e) => e.isOutdated, 'outdated', isTrue),
    );
    expect(userFacingErrorMessage(error!, l), l.panelFeatureOutdated);
    expect(store.secrets[_tokyo.id], fakePanelToken);
    expect(panels.account.loginKeys, isEmpty);
  });

  test('a trade the panel refuses keeps the token', () async {
    panels.nextChangeFailure = const PanelException(
      status: 400,
      code: 'invalid',
      field: 'publicKey',
      message: 'there are already 20 login keys; remove some first',
    );
    await expectLater(
      setMode(PanelSignInMode.hardware),
      throwsA(isA<PanelException>()),
    );
    expect(store.secrets[_tokyo.id], fakePanelToken);
    expect(panels.account.loginKeys, isEmpty);
    expect(await derivedMode(), PanelSignInMode.password);
  });

  test('a token not made for pairing is not traded, and says so', () async {
    panels.account.pairingTokens.clear();
    final error = await setMode(
      PanelSignInMode.key,
    ).then<Object?>((_) => null, onError: (Object e) => e);
    expect(
      error,
      isA<PanelException>()
          .having((e) => e.status, 'status', 403)
          .having((e) => e.field, 'field', 'pairing'),
    );
    expect(userFacingErrorMessage(error!, l), l.panelSignInNotPairingToken);
    expect(store.secrets[_tokyo.id], fakePanelToken);
  });

  test('a trade whose answer was lost is settled on the keys', () async {
    panels.nextAnswerLost = _connectionLost();

    expect(await setMode(PanelSignInMode.hardware), PanelSignInSwitch.switched);

    final held = secrets();
    expect(held.token, isEmpty);
    expect(held.signInMode, PanelSignInMode.hardware);
    expect(scopes(), {
      held.loginKey!.id: PanelTokenScope.read,
      held.hardwareKey!.id: PanelTokenScope.write,
    });
    expect(await derivedMode(), PanelSignInMode.hardware);
  });

  test('a trade lost on its way to the panel keeps the token', () async {
    panels.nextChangeFailure = _connectionLost();

    await expectLater(
      setMode(PanelSignInMode.key),
      throwsA(isA<DioException>()),
    );

    expect(store.secrets[_tokyo.id], fakePanelToken);
    expect(panels.account.loginKeys, isEmpty);
    expect(await derivedMode(), PanelSignInMode.password);
  });

  test('keys the keychain did not take are settled when next used', () async {
    store.writesBeforeFailure = 1;
    await expectLater(
      setMode(PanelSignInMode.key),
      throwsA(isA<SecretStoreException>()),
    );
    expect(secrets().exchangePending, isTrue);
    expect(await derivedMode(), PanelSignInMode.key);

    store
      ..writesBeforeFailure = null
      ..failWrites = false;
    await container.read(panelApiProvider(_tokyo.id).future);

    final held = secrets();
    expect(held.token, isEmpty);
    expect(held.loginKey!.id, panels.account.loginKeys.single.id);
    expect(await derivedMode(), PanelSignInMode.key);
  });

  test('keys are settled by their public keys, not their names', () async {
    store.writesBeforeFailure = 1;
    await expectLater(
      setMode(PanelSignInMode.key),
      throwsA(isA<SecretStoreException>()),
    );
    final own = panels.account.loginKeys.single;
    panels.account.loginKeys = [
      own.copyWith(name: 'Myntra · renamed'),
      own.copyWith(id: panels.nextId(), publicKey: 'another-mac-public'),
    ];

    store
      ..writesBeforeFailure = null
      ..failWrites = false;
    await container.read(panelApiProvider(_tokyo.id).future);

    expect(secrets().exchangePending, isFalse);
    expect(secrets().loginKey!.id, own.id);
  });

  test('keys the panel does not list stay unsettled', () async {
    store.writesBeforeFailure = 1;
    await expectLater(
      setMode(PanelSignInMode.key),
      throwsA(isA<SecretStoreException>()),
    );
    store
      ..writesBeforeFailure = null
      ..failWrites = false;
    panels.account.listsPublicKeys = false;

    await container.read(panelApiProvider(_tokyo.id).future);
    expect(secrets().exchangePending, isTrue);
    expect(secrets().loginKey!.id, 0);
    expect(await derivedMode(), PanelSignInMode.password);
  });

  test('a keychain that takes nothing settles each provider once', () async {
    store.writesBeforeFailure = 1;
    await expectLater(
      setMode(PanelSignInMode.key),
      throwsA(isA<SecretStoreException>()),
    );
    final asked = panels.calls.length;

    container
      ..listen(panelApiProvider(_tokyo.id), (_, _) {})
      ..listen(panelSignInProvider(_tokyo.id), (_, _) {});
    await Future<void>.delayed(const Duration(milliseconds: 200));

    final calls = panels.calls.skip(asked);
    expect(calls.where((call) => call == 'keySession'), hasLength(2));
    expect(calls.where((call) => call == 'loginKeys'), hasLength(2));
    expect(secrets().exchangePending, isTrue);
    expect(await derivedMode(), PanelSignInMode.key);
    final api = await container.read(panelApiProvider(_tokyo.id).future);
    expect((api as FakePanelApi).secrets.signInMode, PanelSignInMode.key);
  });

  test(
    'Touch ID stays off when the everyday key keeps its right to change',
    () async {
      await setMode(PanelSignInMode.key);
      final everyday = secrets().loginKey!.id;
      panels.changeFailures['setLoginKeyScope'] = _connectionLost();

      await expectLater(
        setMode(PanelSignInMode.hardware),
        throwsA(isA<DioException>()),
      );

      expect(panels.calls, contains('loginKeys'));
      expect(secrets().signInMode, PanelSignInMode.key);
      expect(scopes(), {everyday: PanelTokenScope.write});
      expect(await derivedMode(), PanelSignInMode.key);
    },
  );

  test('Touch ID is on once the panel says the everyday key may only read, '
      'though its answer was lost', () async {
    await setMode(PanelSignInMode.key);
    final everyday = secrets().loginKey!.id;
    panels.answersLost['setLoginKeyScope'] = _connectionLost();

    expect(await setMode(PanelSignInMode.hardware), PanelSignInSwitch.switched);

    final held = secrets();
    expect(held.signInMode, PanelSignInMode.hardware);
    expect(scopes(), {
      everyday: PanelTokenScope.read,
      held.hardwareKey!.id: PanelTokenScope.write,
    });
    expect(await derivedMode(), PanelSignInMode.hardware);
  });

  test('Touch ID stays on while the panel cannot say which key may change '
      'things', () async {
    await setMode(PanelSignInMode.key);
    final everyday = secrets().loginKey!.id;
    panels
      ..answersLost['setLoginKeyScope'] = _connectionLost()
      ..callFailures['loginKeys'] = _connectionLost();

    await expectLater(
      setMode(PanelSignInMode.hardware),
      throwsA(isA<DioException>()),
    );

    final held = secrets();
    expect(held.signInMode, PanelSignInMode.hardware);
    expect(held.demotionPending, isTrue);
    expect(scopes(), {
      everyday: PanelTokenScope.read,
      held.hardwareKey!.id: PanelTokenScope.write,
    });
    expect(await derivedMode(), PanelSignInMode.hardware);
    expect(secrets().demotionPending, isFalse);
    expect(scopes()[everyday], PanelTokenScope.read);
  });

  test('a demotion that neither reached the panel nor was confirmed is '
      'finished once the panel answers, without Touch ID', () async {
    await setMode(PanelSignInMode.key);
    final everyday = secrets().loginKey!.id;
    panels
      ..changeFailures['setLoginKeyScope'] = _connectionLost()
      ..callFailures['loginKeys'] = _connectionLost();

    await expectLater(
      setMode(PanelSignInMode.hardware),
      throwsA(isA<DioException>()),
    );
    final hardware = secrets().hardwareKey!.id;
    expect(secrets().demotionPending, isTrue);
    expect(scopes(), {
      everyday: PanelTokenScope.write,
      hardware: PanelTokenScope.write,
    });

    panels.callFailures['loginKeys'] = _connectionLost();
    expect(await derivedMode(), PanelSignInMode.hardware);
    expect(secrets().demotionPending, isTrue);
    expect(scopes()[everyday], PanelTokenScope.write);

    final prompts = panels.account.touchIdPrompts;
    container.invalidate(panelSignInProvider(_tokyo.id));
    expect(await derivedMode(), PanelSignInMode.hardware);

    expect(secrets().demotionPending, isFalse);
    expect(scopes(), {
      everyday: PanelTokenScope.read,
      hardware: PanelTokenScope.write,
    });
    expect(panels.account.touchIdPrompts, prompts);
  });

  test('a hardware key the keychain keeps after a refused demotion stays on '
      'the panel, and the demotion is tried again', () async {
    await setMode(PanelSignInMode.key);
    final everyday = secrets().loginKey!.id;
    panels.changeFailures['setLoginKeyScope'] = const PanelException(
      status: 503,
      code: 'unavailable',
    );
    store.writesBeforeFailure = 1;

    await expectLater(
      setMode(PanelSignInMode.hardware),
      throwsA(isA<PanelException>()),
    );
    final hardware = secrets().hardwareKey!.id;
    expect(secrets().demotionPending, isTrue);
    expect(scopes(), {
      everyday: PanelTokenScope.write,
      hardware: PanelTokenScope.write,
    });

    store
      ..writesBeforeFailure = null
      ..failWrites = false;
    expect(await derivedMode(), PanelSignInMode.hardware);
    expect(secrets().demotionPending, isFalse);
    expect(scopes(), {
      everyday: PanelTokenScope.read,
      hardware: PanelTokenScope.write,
    });
  });

  test('pairing again moves the sign-in back to the token', () async {
    await setMode(PanelSignInMode.key);
    expect(await derivedMode(), PanelSignInMode.key);

    await container
        .read(panelActionsProvider.notifier)
        .pair(
          PanelPairing(
            url: _tokyo.url,
            token: fakePanelToken,
            name: _tokyo.name,
            fingerprint: fakePanelCertificate,
          ),
          trustCertificate: (_) async => true,
        );

    expect(await derivedMode(), PanelSignInMode.password);
  });

  test('a switch while one runs waits for it and changes nothing', () async {
    final first = setMode(PanelSignInMode.key);
    final second = setMode(PanelSignInMode.hardware);

    expect(await first, PanelSignInSwitch.switched);
    expect(await second, PanelSignInSwitch.unchanged);
    expect(secrets().signInMode, PanelSignInMode.key);
    expect(panels.account.loginKeys, hasLength(1));
  });

  test('keys the panel keeps after a switch are reported', () async {
    await setMode(PanelSignInMode.hardware);
    final hardware = secrets().hardwareKey!.id;
    panels.changeFailures['deleteLoginKey'] = _connectionLost();

    expect(await setMode(PanelSignInMode.key), PanelSignInSwitch.oldKeysLeft);
    expect(secrets().signInMode, PanelSignInMode.key);
    expect(scopes()[hardware], PanelTokenScope.write);

    panels.changeFailures['deleteLoginKey'] = _connectionLost();
    expect(
      await setMode(PanelSignInMode.password),
      PanelSignInSwitch.oldKeysLeft,
    );
    expect(secrets().signInMode, PanelSignInMode.password);
    expect(secrets().token, startsWith('mtx_FakeNewToken'));
  });
}
