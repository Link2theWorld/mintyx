import 'dart:async';

import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'generated/panel_account.g.dart';

Duration? _noRetry(int retryCount, Object error) => null;

const panelMyntraTokenName = 'Myntra';

const panelMaxTokens = 50;

bool isPanelTokenLimit(Object error) => switch (error) {
  PanelException(code: 'invalid', field: 'name', :final message) =>
    message.contains('$panelMaxTokens'),
  _ => false,
};

/// Each value percent-encoded as `encodeURIComponent` does, so a space is
/// `%20` and never `+`.
String panelConnectionCode({
  required String url,
  required String token,
  required String name,
  String? fingerprint,
}) {
  final fields = [
    ('url', url),
    ('token', token),
    ('name', name),
    if (fingerprint != null && fingerprint.isNotEmpty) ('fp', fingerprint),
  ];
  final query = [
    for (final (key, value) in fields) '$key=${Uri.encodeComponent(value)}',
  ].join('&');
  return '${PanelPairing.scheme}://${PanelPairing.host}?$query';
}

/// [base], or "[base] 2", "[base] 3"… when [taken] has it.
String panelFreeTokenName(String base, Set<String> taken) {
  if (!taken.contains(base)) {
    return base;
  }
  var n = 2;
  while (taken.contains('$base $n')) {
    n++;
  }
  return '$base $n';
}

bool isPanelTotpCode(String text) =>
    RegExp(r'^\d{6}$').hasMatch(panelTotpDigits(text));

String panelTotpDigits(String text) => text.replaceAll(RegExp(r'\s'), '');

/// The panel admin signed in from this device. The session lives in memory
/// only and signs out once nothing watches it, as when its page closes.
@riverpod
class PanelAccount extends _$PanelAccount {
  PanelApi? _api;
  PanelSession? _session;

  /// A login key's session belongs to the client, which keeps using it.
  var _viaKey = false;

  @override
  PanelAccountState build(String id) {
    _session = null;
    _viaKey = false;
    ref.onDispose(() => unawaited(_logout(_api, _viaKey ? null : _session)));
    return const PanelAccountState();
  }

  static Future<void> _logout(PanelApi? api, PanelSession? session) async {
    if (api == null || session == null) {
      return;
    }
    await api.logout(session).catchError((Object _) {});
  }

  Future<PanelApi> _client() async {
    final api = await ref.read(panelApiProvider(id).future);
    _api = api;
    return api;
  }

  void _signedIn(PanelApi api, PanelSession session, {bool viaKey = false}) {
    if (!ref.mounted) {
      if (!viaKey) {
        unawaited(_logout(api, session));
      }
      return;
    }
    _session = session;
    _viaKey = viaKey;
    state = PanelAccountState(session: session);
    _totpChanged();
    _tokensChanged();
    _loginKeysChanged();
  }

  /// Signs in with this device's login key; a hardware key asks for Touch ID.
  Future<void> signInWithKey() async {
    final api = await _client();
    _signedIn(api, await api.keySession(), viaKey: true);
  }

  /// Null once signed in; otherwise the challenge [signInWithCode] answers.
  Future<String?> signIn(String username, String password) async {
    final api = await _client();
    switch (await api.login(username, password)) {
      case PanelSignedIn(:final session):
        _signedIn(api, session);
        return null;
      case PanelTotpRequired(:final challenge):
        return challenge;
    }
  }

  Future<void> signInWithCode(
    String username, {
    required String challenge,
    required String code,
  }) async {
    final api = await _client();
    _signedIn(
      api,
      await api.loginTotp(username, challenge: challenge, code: code),
    );
  }

  Future<void> signOut() async {
    final session = _viaKey ? null : _session;
    _session = null;
    state = const PanelAccountState();
    await _logout(_api, session);
  }

  /// Runs [call] with the session; a session the panel ended signs out.
  Future<T> withSession<T>(
    Future<T> Function(PanelApi api, PanelSession session) call,
  ) async {
    final session = _session;
    if (session == null) {
      throw const PanelSessionEndedException();
    }
    final api = await _client();
    try {
      return await call(api, session);
    } on PanelSessionEndedException {
      if (ref.mounted && _session == session) {
        _session = null;
        state = const PanelAccountState(expired: true);
      }
      rethrow;
    }
  }

  Future<T> _change<T>(
    Future<T> Function(PanelApi api, PanelSession session) change,
    void Function() reload,
  ) async {
    try {
      return await withSession(change);
    } finally {
      if (ref.mounted) {
        reload();
      }
    }
  }

  void _totpChanged() => ref.invalidate(panelTotpEnabledProvider(id));

  void _tokensChanged() => ref.invalidate(panelTokensProvider(id));

  void _loginKeysChanged() => ref.invalidate(panelLoginKeysProvider(id));

  Future<void> deleteLoginKey(int keyId) => _change(
    (api, session) => api.deleteLoginKey(session, keyId),
    _loginKeysChanged,
  );

  /// A key session that changes the password ends, so the key signs in again.
  Future<void> changePassword({
    required String current,
    required String next,
  }) async {
    final viaKey = _viaKey;
    final session = await withSession((api, session) async {
      await api.changePassword(session, current: current, next: next);
      return session;
    });
    if (!viaKey || !ref.mounted || _session != session) {
      return;
    }
    try {
      await signInWithKey();
    } on Exception {
      if (ref.mounted && _session == session) {
        _session = null;
        state = const PanelAccountState();
      }
    }
  }

  Future<PanelTotpSetup> setupTotp() =>
      _change((api, session) => api.setupTotp(session), _totpChanged);

  Future<void> enableTotp({required String password, required String code}) =>
      _change(
        (api, session) =>
            api.enableTotp(session, password: password, code: code),
        _totpChanged,
      );

  Future<void> disableTotp({required String password, required String code}) =>
      _change(
        (api, session) =>
            api.disableTotp(session, password: password, code: code),
        _totpChanged,
      );

  Future<PanelNewToken> createToken({
    required String name,
    required String scope,
    required String password,
  }) => _change(
    (api, session) =>
        api.createToken(session, name: name, scope: scope, password: password),
    _tokensChanged,
  );

  Future<void> deleteToken(int tokenId) => _change(
    (api, session) => api.deleteToken(session, tokenId),
    _tokensChanged,
  );

  /// A read-write token for another Myntra and the code that carries it, or
  /// null when the page went first. The settings and the certificate are read
  /// first, so a failure leaves no token behind.
  Future<PanelConnectionCode?> connectDevice(
    PanelServer server, {
    required String password,
  }) async {
    if (server.isSsh) {
      throw ArgumentError.value(server.id, 'server', 'reachable over SSH only');
    }
    final api = await _client();
    final [settings, fingerprint] = await Future.wait<Object?>([
      api.settings(),
      api.tlsFingerprint(),
    ]);
    if (!ref.mounted) {
      return null;
    }
    final publicHost = (settings! as PanelSettings).publicHost.trim();
    final pin = fingerprint as String?;
    final created = await _change(
      (api, session) =>
          createPanelMyntraToken(api, session, password: password),
      _tokensChanged,
    );
    return PanelConnectionCode(
      tokenName: created.token.name,
      code: panelConnectionCode(
        url: server.url,
        token: created.secret,
        name: publicHost.isEmpty ? server.host : publicHost,
        fingerprint: pin,
      ),
      pinned: pin != null && pin.isNotEmpty,
    );
  }
}

/// A new read-write token named "Myntra", or "Myntra 2"… when that is taken,
/// made for pairing so that the device holding it may trade it for keys.
Future<PanelNewToken> createPanelMyntraToken(
  PanelApi api,
  PanelSession session, {
  required String password,
}) async {
  for (var attempt = 1; ; attempt++) {
    final taken = {for (final token in await api.tokens(session)) token.name};
    try {
      return await api.createToken(
        session,
        name: panelFreeTokenName(panelMyntraTokenName, taken),
        scope: PanelTokenScope.write,
        password: password,
        pairing: true,
      );
    } on PanelException catch (error) {
      final nameTaken = error.code == 'conflict' && error.field == 'name';
      if (!nameTaken || attempt >= 3) {
        rethrow;
      }
    }
  }
}

/// The account's data reads the session without depending on it, so that
/// the account can reload it after a change.
@Riverpod(retry: _noRetry)
Future<bool> panelTotpEnabled(Ref ref, String id) => ref
    .read(panelAccountProvider(id).notifier)
    .withSession((api, session) => api.totpEnabled(session));

@Riverpod(retry: _noRetry)
Future<List<PanelToken>> panelTokens(Ref ref, String id) => ref
    .read(panelAccountProvider(id).notifier)
    .withSession((api, session) => api.tokens(session));

@Riverpod(retry: _noRetry)
Future<List<PanelLoginKey>> panelLoginKeys(Ref ref, String id) => ref
    .read(panelAccountProvider(id).notifier)
    .withSession((api, session) => api.loginKeys(session));
