import 'dart:async';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/login_key.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/common/secret_store.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_account.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'generated/panel_sign_in.g.dart';

/// How this device signs in to a panel, and the ids of the login keys it
/// holds there.
typedef PanelSignInState = ({PanelSignInMode mode, Set<int> keyIds});

/// [oldKeysLeft] switched, but the panel still holds this device's old keys.
enum PanelSignInSwitch { unchanged, switched, oldKeysLeft }

/// The panel's admin password, or null when the user would rather not.
typedef PanelPasswordPrompt = Future<String?> Function();

Future<String?> _noPassword() async => null;

@Riverpod(keepAlive: true)
Future<PanelSignInState> panelSignIn(Ref ref, String id) async {
  final store = ref.watch(secretStoreProvider);
  var secrets = store == null
      ? null
      : PanelSecrets.decode(await store.read(id));
  final server = ref.read(panelServerProvider(id));
  if (store != null && server != null && (secrets?.exchangePending ?? false)) {
    final settled = await settlePanelExchange(
      store,
      ref.read(panelApiFactoryProvider),
      server,
    );
    secrets = settled.secrets;
    if (settled.saved) {
      ref.invalidate(panelApiProvider(id));
    }
  }
  if (store != null && server != null && (secrets?.demotionPending ?? false)) {
    await _settleDemotion(store, ref.read(panelApiFactoryProvider), server);
  }
  return (
    mode: secrets?.signInMode ?? PanelSignInMode.password,
    keyIds: {?secrets?.loginKey?.id, ?secrets?.hardwareKey?.id},
  );
}

@Riverpod(keepAlive: true)
Future<bool> loginHardwareAvailable(Ref ref) async =>
    await ref.watch(loginKeysProvider)?.hardwareAvailable() ?? false;

/// What this device calls itself in a panel's list of login keys.
String panelLoginKeyName() {
  var host = Platform.localHostname.trim();
  if (host.endsWith('.local')) {
    host = host.substring(0, host.length - '.local'.length);
  }
  final name = host.isEmpty ? 'Myntra' : 'Myntra · $host';
  final runes = name.runes.toList();
  return runes.length <= 64 ? name : String.fromCharCodes(runes.take(64));
}

final _signInWork = <String, Completer<void>>{};

/// Runs [work] once nothing else changes how this device signs in to [id].
Future<T> _exclusive<T>(String id, Future<T> Function() work) async {
  for (
    var running = _signInWork[id];
    running != null;
    running = _signInWork[id]
  ) {
    await running.future;
  }
  final idle = _signInWork[id] = Completer<void>();
  try {
    return await work();
  } finally {
    _signInWork.remove(id);
    idle.complete();
  }
}

Future<bool> _bestEffort(String step, Future<void> Function() run) async {
  try {
    await run();
    return true;
  } on Exception catch (e) {
    commonPrint.log('panel $step failed: $e', logLevel: LogLevel.warning);
    return false;
  }
}

/// Unsaved, settled secrets still serve until a settling saves them.
typedef PanelSettled<T extends PanelSecrets?> = ({T secrets, bool saved});

/// [server]'s secrets once a trade of its token for keys is settled; while
/// the panel cannot say whether it took it, the token signs in.
Future<PanelSettled<PanelSecrets?>> settlePanelExchange(
  SecretStore store,
  PanelApiFactory create,
  PanelServer server,
) => _exclusive(server.id, () async {
  final secrets = PanelSecrets.decode(await store.read(server.id));
  if (secrets == null || !secrets.exchangePending) {
    return (secrets: secrets, saved: false);
  }
  try {
    return await _settle(store, create, server, secrets);
  } on Exception catch (e) {
    commonPrint.log(
      'panel key exchange unsettled: $e',
      logLevel: LogLevel.warning,
    );
    return (secrets: secrets, saved: false);
  }
});

/// Keys the panel signs in were traded for the token; keys it refuses were
/// not, and the token stays. Throws when the panel does not answer.
Future<PanelSettled<PanelSecrets>> _settle(
  SecretStore store,
  PanelApiFactory create,
  PanelServer server,
  PanelSecrets pending,
) async {
  final keys = PanelSecrets(
    privateKey: pending.privateKey,
    loginKey: pending.loginKey,
    hardwareKey: pending.hardwareKey,
  );
  final api = create(server, keys);
  final PanelSecrets settled;
  try {
    final known = await api.loginKeys(await api.keySession(write: false));
    settled = PanelSecrets(
      privateKey: keys.privateKey,
      loginKey: _listed(keys.loginKey!, known),
      hardwareKey: switch (keys.hardwareKey) {
        final key? => _listed(key, known),
        null => null,
      },
    );
  } on PanelKeyRejectedException {
    return _saved(
      store,
      server.id,
      PanelSecrets(token: pending.token, privateKey: pending.privateKey),
    );
  } finally {
    api.close();
  }
  return _saved(store, server.id, settled);
}

PanelDeviceKey _listed(PanelDeviceKey key, List<PanelLoginKey> known) {
  final listed =
      known.firstWhereOrNull((k) => k.publicKey == key.publicKey) ??
      (throw const PanelException.notPanel());
  return PanelDeviceKey(
    id: listed.id,
    publicKey: key.publicKey,
    privateKey: key.privateKey,
  );
}

Future<PanelSettled<PanelSecrets>> _saved(
  SecretStore store,
  String id,
  PanelSecrets secrets,
) async => (
  secrets: secrets,
  saved: await _bestEffort(
    'secret save',
    () => store.write(id, secrets.encode()),
  ),
);

/// Finishes taking the right to change things from the everyday key once
/// the panel answers, over that key's own session so without Touch ID.
Future<void> _settleDemotion(
  SecretStore store,
  PanelApiFactory create,
  PanelServer server,
) => _exclusive(server.id, () async {
  final pending = PanelSecrets.decode(await store.read(server.id));
  if (pending == null || !pending.demotionPending) {
    return;
  }
  final everyday = pending.loginKey!;
  final api = create(
    server,
    PanelSecrets(privateKey: pending.privateKey, loginKey: everyday),
  );
  try {
    final readOnly = await _readOnly(api, everyday);
    if (readOnly == null) {
      return;
    }
    if (!readOnly) {
      await api.setLoginKeyScope(
        await api.keySession(),
        everyday.id,
        PanelTokenScope.read,
      );
    }
    await _saved(
      store,
      server.id,
      PanelSecrets(
        privateKey: pending.privateKey,
        loginKey: everyday,
        hardwareKey: pending.hardwareKey,
      ),
    );
  } on Exception catch (e) {
    commonPrint.log(
      'panel login key demotion unsettled: $e',
      logLevel: LogLevel.warning,
    );
  } finally {
    api.close();
  }
});

Future<bool?> _readOnly(PanelApi api, PanelDeviceKey everyday) async {
  try {
    final known = await api.loginKeys(await api.keySession(write: false));
    return switch (known.firstWhereOrNull((k) => k.id == everyday.id)) {
      final key? => key.scope == PanelTokenScope.read,
      null => null,
    };
  } on Exception catch (e) {
    commonPrint.log(
      'panel login key check failed: $e',
      logLevel: LogLevel.warning,
    );
    return null;
  }
}

/// The panel answered, so it undid what the request began.
bool _panelAnswered(Object error) =>
    error is PanelException && error.status > 0 && !error.isNotPanel;

@Riverpod(keepAlive: true)
class PanelSignInActions extends _$PanelSignInActions {
  final _switching = <String, Completer<void>>{};

  @override
  void build() {}

  SecretStore get _store =>
      ref.read(secretStoreProvider) ??
      (throw const SecretStoreException('unavailable', 0));

  LoginKeys get _keys =>
      ref.read(loginKeysProvider) ??
      (throw const LoginKeyException('failed', 'no login keys here'));

  /// Moves [server] to [mode]. The panel learns of a new key before this
  /// device relies on it, and forgets an old one only after.
  Future<PanelSignInSwitch> setMode(
    PanelServer server,
    PanelSignInMode mode, {
    PanelPasswordPrompt password = _noPassword,
  }) async {
    if (_switching[server.id] case final running?) {
      await running.future;
      return PanelSignInSwitch.unchanged;
    }
    final idle = _switching[server.id] = Completer<void>();
    try {
      return await _exclusive(server.id, () => _switch(server, mode, password));
    } finally {
      _switching.remove(server.id);
      idle.complete();
    }
  }

  Future<PanelSignInSwitch> _switch(
    PanelServer given,
    PanelSignInMode mode,
    PanelPasswordPrompt password,
  ) async {
    final server = ref.read(panelServerProvider(given.id)) ?? given;
    final store = _store;
    final create = ref.read(panelApiFactoryProvider);
    final saved =
        PanelSecrets.decode(await store.read(server.id)) ??
        (throw const PanelTokenMissingException());
    if (!saved.exchangePending && saved.signInMode == mode) {
      return PanelSignInSwitch.unchanged;
    }
    try {
      final secrets = saved.exchangePending
          ? (await _settle(store, create, server, saved)).secrets
          : saved;
      final from = secrets.signInMode;
      if (from == mode) {
        return PanelSignInSwitch.unchanged;
      }
      final api = create(server, secrets);
      try {
        return switch ((from, mode)) {
          (PanelSignInMode.password, _) => await _fromToken(
            store,
            create,
            server,
            api,
            secrets,
            hardware: mode == PanelSignInMode.hardware,
          ),
          (_, PanelSignInMode.password) => await _backToToken(
            store,
            server.id,
            api,
            secrets,
            password,
          ),
          (PanelSignInMode.key, PanelSignInMode.hardware) => await _addHardware(
            store,
            server.id,
            api,
            secrets,
            password,
          ),
          _ => await _dropHardware(store, server.id, api, secrets),
        };
      } finally {
        api.close();
      }
    } finally {
      ref
        ..invalidate(panelApiProvider(server.id))
        ..invalidate(panelSignInProvider(server.id));
    }
  }

  /// Back to a pairing token, made with the password [session], when the
  /// panel refuses this device's login keys or this device cannot sign.
  Future<void> leaveRefusedKeys(
    String id,
    PanelApi api,
    PanelSession session, {
    required String password,
  }) async {
    await _exclusive(id, () async {
      final store = _store;
      final secrets = PanelSecrets.decode(await store.read(id));
      if (secrets == null || secrets.loginKey == null) {
        return;
      }
      await _useToken(store, id, api, session, secrets, password);
      await _removeKeys(api, session, secrets);
    });
    ref
      ..invalidate(panelApiProvider(id))
      ..invalidate(panelSignInProvider(id));
  }

  /// The keys and the token are saved together first, so that a trade whose
  /// answer is lost can be settled by signing in with the keys.
  Future<PanelSignInSwitch> _fromToken(
    SecretStore store,
    PanelApiFactory create,
    PanelServer server,
    PanelApi api,
    PanelSecrets secrets, {
    required bool hardware,
  }) async {
    final name = panelLoginKeyName();
    final software = await _keys.create(hardware: false);
    final hard = hardware ? await _keys.create(hardware: true) : null;
    PanelSecrets traded({String token = '', int id = 0, int hardwareId = 0}) =>
        PanelSecrets(
          token: token,
          privateKey: secrets.privateKey,
          loginKey: _deviceKey(id, software),
          hardwareKey: hard == null ? null : _deviceKey(hardwareId, hard),
        );
    final pending = traded(token: secrets.token);
    await store.write(server.id, pending.encode());
    final List<PanelLoginKey> added;
    try {
      added = await api.exchangeToken([
        (
          name: name,
          hardware: false,
          scope: hardware ? PanelTokenScope.read : PanelTokenScope.write,
          publicKey: software.publicKey,
        ),
        if (hard != null)
          (
            name: name,
            hardware: true,
            scope: PanelTokenScope.write,
            publicKey: hard.publicKey,
          ),
      ]);
      if (added.length != (hard == null ? 1 : 2)) {
        throw const PanelException.notPanel();
      }
    } on Exception catch (error, stack) {
      if (_panelAnswered(error)) {
        await _saved(store, server.id, secrets);
      } else {
        try {
          final settled = await _settle(store, create, server, pending);
          if (settled.secrets.loginKey != null) {
            return PanelSignInSwitch.switched;
          }
        } on Exception catch (e) {
          commonPrint.log(
            'panel key exchange unsettled: $e',
            logLevel: LogLevel.warning,
          );
        }
      }
      Error.throwWithStackTrace(error, stack);
    }
    await store.write(
      server.id,
      traded(id: added.first.id, hardwareId: added.last.id).encode(),
    );
    return PanelSignInSwitch.switched;
  }

  /// The demotion stays pending until the panel confirms it; if the everyday
  /// key keeps its right, a hardware key the keychain dropped goes again.
  Future<PanelSignInSwitch> _addHardware(
    SecretStore store,
    String id,
    PanelApi api,
    PanelSecrets secrets,
    PanelPasswordPrompt password,
  ) async {
    final typed = await password();
    if (typed == null) {
      return PanelSignInSwitch.unchanged;
    }
    final everyday = secrets.loginKey!;
    final session = await api.keySession();
    final hard = await _keys.create(hardware: true);
    final added = await api.addLoginKey(session, (
      name: panelLoginKeyName(),
      hardware: true,
      scope: PanelTokenScope.write,
      publicKey: hard.publicKey,
    ), password: typed);
    Future<bool> dropAdded() => _bestEffort(
      'hardware key removal',
      () => api.deleteLoginKey(session, added.id),
    );
    PanelSecrets held({bool demotionPending = false}) => PanelSecrets(
      privateKey: secrets.privateKey,
      loginKey: everyday,
      hardwareKey: _deviceKey(added.id, hard),
      demotionPending: demotionPending,
    );
    try {
      await store.write(id, held(demotionPending: true).encode());
    } on Exception {
      await dropAdded();
      rethrow;
    }
    try {
      await api.setLoginKeyScope(session, everyday.id, PanelTokenScope.read);
    } on Exception catch (error, stack) {
      final readOnly = _panelAnswered(error)
          ? false
          : await _readOnly(api, everyday);
      if (readOnly == false &&
          await _bestEffort(
            'secret rollback',
            () => store.write(id, secrets.encode()),
          )) {
        await dropAdded();
      }
      if (readOnly != true) {
        Error.throwWithStackTrace(error, stack);
      }
    }
    await _saved(store, id, held());
    return PanelSignInSwitch.switched;
  }

  Future<PanelSignInSwitch> _dropHardware(
    SecretStore store,
    String id,
    PanelApi api,
    PanelSecrets secrets,
  ) async {
    final everyday = secrets.loginKey!;
    final session = await api.keySession();
    await api.setLoginKeyScope(session, everyday.id, PanelTokenScope.write);
    try {
      await store.write(
        id,
        PanelSecrets(
          privateKey: secrets.privateKey,
          loginKey: everyday,
        ).encode(),
      );
    } on Exception {
      await _bestEffort(
        'everyday key rollback',
        () => api.setLoginKeyScope(session, everyday.id, PanelTokenScope.read),
      );
      rethrow;
    }
    return _removeKeys(
      api,
      session,
      PanelSecrets(hardwareKey: secrets.hardwareKey),
    );
  }

  Future<PanelSignInSwitch> _backToToken(
    SecretStore store,
    String id,
    PanelApi api,
    PanelSecrets secrets,
    PanelPasswordPrompt password,
  ) async {
    final typed = await password();
    if (typed == null) {
      return PanelSignInSwitch.unchanged;
    }
    final session = await api.keySession();
    await _useToken(store, id, api, session, secrets, typed);
    return _removeKeys(api, session, secrets);
  }

  Future<void> _useToken(
    SecretStore store,
    String id,
    PanelApi api,
    PanelSession session,
    PanelSecrets secrets,
    String password,
  ) async {
    final created = await createPanelMyntraToken(
      api,
      session,
      password: password,
    );
    try {
      await store.write(
        id,
        PanelSecrets(
          token: created.secret,
          privateKey: secrets.privateKey,
        ).encode(),
      );
    } on Exception {
      await _bestEffort(
        'token removal',
        () => api.deleteToken(session, created.token.id),
      );
      rethrow;
    }
  }

  /// A key left on the panel signs nothing in once its private half is gone,
  /// and the account page can still remove it.
  Future<PanelSignInSwitch> _removeKeys(
    PanelApi api,
    PanelSession session,
    PanelSecrets secrets,
  ) async {
    var removed = true;
    for (final key in [secrets.loginKey, secrets.hardwareKey].nonNulls) {
      removed &= await _bestEffort(
        'login key removal',
        () => api.deleteLoginKey(session, key.id),
      );
    }
    return removed ? PanelSignInSwitch.switched : PanelSignInSwitch.oldKeysLeft;
  }

  static PanelDeviceKey _deviceKey(int id, LoginKeyPair pair) => PanelDeviceKey(
    id: id,
    publicKey: pair.publicKey,
    privateKey: pair.privateKey,
  );
}
