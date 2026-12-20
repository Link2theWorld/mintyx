import 'package:freezed_annotation/freezed_annotation.dart';

part 'generated/panel_account.freezed.dart';
part 'generated/panel_account.g.dart';

abstract final class PanelTokenScope {
  static const read = 'read';
  static const write = 'write';

  static const all = [read, write];
}

@freezed
abstract class PanelToken with _$PanelToken {
  const factory PanelToken({
    required int id,
    @Default('') String name,
    @Default(PanelTokenScope.read) String scope,
    DateTime? createdAt,
    DateTime? lastUsedAt,
  }) = _PanelToken;

  factory PanelToken.fromJson(Map<String, Object?> json) =>
      _$PanelTokenFromJson(json);
}

/// A key the panel signs the admin in with; [hardware] is what the device
/// said when it added the key. [publicKey] is empty from a panel that does
/// not list it.
@freezed
abstract class PanelLoginKey with _$PanelLoginKey {
  const factory PanelLoginKey({
    required int id,
    @Default('') String name,
    @Default('') String algorithm,
    @Default(false) bool hardware,
    @Default(PanelTokenScope.read) String scope,
    @Default('') String publicKey,
    DateTime? createdAt,
    DateTime? lastUsedAt,
  }) = _PanelLoginKey;

  factory PanelLoginKey.fromJson(Map<String, Object?> json) =>
      _$PanelLoginKeyFromJson(json);
}

/// [cookie] is the panel's session cookie and is never written anywhere.
class PanelSession {
  const PanelSession({required this.username, required this.cookie});

  static const cookieName = 'mintyx_session';

  final String username;
  final String cookie;

  @override
  bool operator ==(Object other) =>
      other is PanelSession &&
      other.username == username &&
      other.cookie == cookie;

  @override
  int get hashCode => Object.hash(username, cookie);

  @override
  String toString() => 'PanelSession($username)';
}

sealed class PanelLogin {
  const PanelLogin();
}

final class PanelSignedIn extends PanelLogin {
  const PanelSignedIn(this.session);

  final PanelSession session;

  @override
  String toString() => 'PanelSignedIn(${session.username})';
}

final class PanelTotpRequired extends PanelLogin {
  const PanelTotpRequired(this.challenge);

  final String challenge;

  @override
  String toString() => 'PanelTotpRequired';
}

class PanelTotpSetup {
  const PanelTotpSetup({required this.secret, required this.uri});

  final String secret;
  final String uri;

  @override
  String toString() => 'PanelTotpSetup';
}

/// A token as it is made: the panel keeps only the hash of [secret].
class PanelNewToken {
  const PanelNewToken({required this.token, required this.secret});

  final PanelToken token;
  final String secret;

  @override
  String toString() => 'PanelNewToken(${token.name})';
}

/// A `myntra://panel` [code] carrying the new token [tokenName]; [pinned]
/// when it also carries the panel's certificate.
class PanelConnectionCode {
  const PanelConnectionCode({
    required this.tokenName,
    required this.code,
    required this.pinned,
  });

  final String tokenName;
  final String code;
  final bool pinned;

  @override
  String toString() => 'PanelConnectionCode($tokenName)';
}

@freezed
abstract class PanelAccountState with _$PanelAccountState {
  const factory PanelAccountState({
    PanelSession? session,
    @Default(false) bool expired,
  }) = _PanelAccountState;
}
