import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_ssh.dart';
import 'package:fl_clash/common/panel_tunnel.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' show posix;

typedef PanelProxyResolver = String Function(Uri uri);

/// Signs this device in to a panel with its login keys instead of a token.
abstract interface class PanelKeyLogin {
  /// The key that signs in for a change when [write], otherwise for a read;
  /// one key may do both.
  String publicKey({required bool write});

  /// Signs [message] with that key; a hardware key asks its owner first.
  Future<String> sign(String message, {required bool write});
}

/// A login key as it is offered to the panel.
typedef PanelNewLoginKey = ({
  String name,
  bool hardware,
  String scope,
  String publicKey,
});

class PanelException implements Exception {
  const PanelException({
    this.status = 0,
    this.code = '',
    this.message = '',
    this.field = '',
  });

  const PanelException.notPanel() : this(code: notPanelCode);

  const PanelException.outdated()
    : this(status: 404, code: 'not_found', message: _outdatedMessage);

  static const notPanelCode = 'not_panel';

  static const _outdatedMessage = 'no such endpoint';

  final int status;
  final String code;
  final String message;

  /// The request field the panel blames, such as `port` or `reality.target`.
  final String field;

  bool get isNotPanel => code == notPanelCode;

  /// Saved, but Xray did not take the new configuration.
  bool get isNotApplied => status == 502 && code == 'engine';

  /// The panel is older than the endpoint.
  bool get isOutdated => status == 404 && message == _outdatedMessage;

  /// Whether [field] is what stands in the way, such as `exists` for a name
  /// already taken or `notEmpty` for a folder that still holds files.
  bool conflictsOn(String field) => code == 'conflict' && this.field == field;

  PanelException _blaming(String field) => PanelException(
    status: status,
    code: code,
    message: message,
    field: field,
  );

  @override
  String toString() => 'PanelException(HTTP $status, $code)';
}

enum PanelLineIssue { outdated, missing, refused }

class PanelLineException implements Exception {
  const PanelLineException(this.issue, [this.message = '']);

  final PanelLineIssue issue;
  final String message;

  @override
  String toString() => 'PanelLineException(${issue.name})';
}

/// The panel no longer knows this device's login key.
class PanelKeyRejectedException implements Exception {
  const PanelKeyRejectedException();

  @override
  String toString() => 'PanelKeyRejectedException';
}

/// This device holds a login key it cannot sign with, such as a Touch ID key
/// restored from another Mac's backup: only that Mac's Secure Enclave can.
class PanelKeyCannotSignException implements Exception {
  const PanelKeyCannotSignException();

  @override
  String toString() => 'PanelKeyCannotSignException';
}

class PanelTokenMissingException implements Exception {
  const PanelTokenMissingException();

  @override
  String toString() => 'PanelTokenMissingException';
}

/// The panel presented [presented] instead of the certificate it was paired
/// with, or, with nothing pinned, one the system does not trust.
class PanelCertificateException implements Exception {
  const PanelCertificateException({required this.presented, this.pinned = ''});

  final String presented;
  final String pinned;

  bool get changed => pinned.isNotEmpty;

  @override
  String toString() => 'PanelCertificateException(changed: $changed)';
}

enum PanelLocalFileIssue { read, write, full }

/// A transfer stopped at the file on this device, not at the server.
class PanelLocalFileException implements Exception {
  const PanelLocalFileException(this.issue);

  final PanelLocalFileIssue issue;

  @override
  String toString() => 'PanelLocalFileException(${issue.name})';
}

/// Bytes moved so far out of [total], which is -1 when the panel did not say.
typedef PanelTransferProgress = void Function(int done, int total);

/// What the panel takes in one file, `hostfiles.MaxUpload` in Mintyx.
const panelMaxUploadBytes = 2 << 30;

/// Calls off the file transfer it was given to.
typedef PanelTransferCancel = CancelToken;

/// Pinned, it trusts no root, so only that certificate completes a handshake.
HttpClient panelHttpClient(
  String fingerprint, {
  void Function(String presented)? onRejected,
}) {
  final pinned = fingerprint.isNotEmpty;
  return HttpClient(
      context: pinned ? SecurityContext(withTrustedRoots: false) : null,
    )
    ..badCertificateCallback = (certificate, _, _) {
      final presented = certificateFingerprint(certificate.der);
      if (panelAcceptsCertificate(pinned: fingerprint, presented: presented)) {
        return true;
      }
      onRejected?.call(presented);
      return false;
    };
}

bool certificateMatchesPin(X509Certificate? certificate, String fingerprint) =>
    certificate != null &&
    certificateFingerprint(certificate.der) == fingerprint;

String panelPinFor(Iterable<PanelServer> servers, Uri uri) {
  PanelServer? covering;
  for (final server in servers) {
    if (server.isSsh) {
      continue;
    }
    if (panelCovers(server.url, uri) &&
        server.url.length > (covering?.url.length ?? -1)) {
      covering = server;
    }
  }
  return covering?.fingerprint ?? '';
}

/// [firewall] is `ufw`, `firewalld`, or "" when neither runs on the server.
typedef PanelLineList = ({List<PanelLine> lines, String firewall});

typedef PanelSubscriptionPayload = ({
  Uint8List bytes,
  String? subscriptionUserInfo,
});

/// One Mintyx panel's HTTP API, reached directly or over an SSH tunnel.
class PanelApi {
  PanelApi({
    required this.url,
    required String token,
    required PanelProxyResolver findProxy,
    this.fingerprint = '',
    PanelKeyLogin? keyLogin,
    HttpClientAdapter? adapter,
  }) : _findProxy = findProxy,
       _keyLogin = keyLogin,
       _token = token,
       _viaToken = token.isNotEmpty,
       _sshSession = null,
       _panelAddress = null {
    _dio = _createDio('$url/', token);
    _dio.httpClientAdapter = adapter ?? _createAdapter();
  }

  factory PanelApi.ssh({
    required String host,
    required int port,
    required String user,
    required String hostKey,
    required String privateKey,
    required String panelAddress,
    required String token,
    required PanelProxyResolver findProxy,
    PanelKeyLogin? keyLogin,
    PanelSshSession? session,
    HttpClientAdapter? adapter,
  }) {
    final address =
        PanelAddress.tryParse(panelAddress) ??
        (throw const PanelSshException(PanelSshIssue.invalidKey));
    final ownedSession =
        session ??
        (adapter == null
            ? PanelSshSession(
                host: host,
                port: port,
                user: user,
                hostKey: hostKey,
                privateKey: privateKey,
                findProxy: findProxy,
              )
            : null);
    final httpAdapter =
        adapter ??
        SshHttpClientAdapter(
          panelAddress: address,
          serverHost: normalizeSshHost(host) ?? host,
          session: ownedSession,
        );
    return PanelApi._ssh(
      url: 'http://${address.hostHeader}',
      token: token,
      findProxy: findProxy,
      keyLogin: keyLogin,
      panelAddress: address,
      sshSession: ownedSession,
      adapter: httpAdapter,
    );
  }

  PanelApi._ssh({
    required this.url,
    required String token,
    required PanelProxyResolver findProxy,
    required PanelKeyLogin? keyLogin,
    required PanelAddress panelAddress,
    required PanelSshSession? sshSession,
    required HttpClientAdapter adapter,
  }) : fingerprint = '',
       _findProxy = findProxy,
       _keyLogin = keyLogin,
       _token = token,
       _viaToken = token.isNotEmpty,
       _panelAddress = panelAddress,
       _sshSession = sshSession {
    _dio = _createDio('$url/', token);
    _dio.httpClientAdapter = adapter;
  }

  final String url;
  final String fingerprint;
  final PanelProxyResolver _findProxy;
  final PanelKeyLogin? _keyLogin;
  final String _token;

  /// The token signs in until the panel refuses it, as once traded for keys.
  bool _viaToken;
  var _closed = false;

  /// Shared by every client, by public key, so a new one keeps the sessions.
  static final _keySessions = <String, _KeySession>{};
  static final _keySigningIn =
      <String, ({PanelApi client, Future<_KeySession> session})>{};
  static final _rejectedKeys = <String>{};

  @visibleForTesting
  static void resetKeySessions() {
    _keySessions.clear();
    _keySigningIn.clear();
    _rejectedKeys.clear();
  }

  final PanelAddress? _panelAddress;
  final PanelSshSession? _sshSession;
  final _appForwards = <String, PanelTunnelForward>{};
  late final Dio _dio;
  String? _rejected;

  static Dio _createDio(String baseUrl, String token) => Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 10),
      sendTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      followRedirects: false,
      validateStatus: (status) =>
          status != null && status >= 200 && status < 300,
      headers: {
        if (token.isNotEmpty) HttpHeaders.authorizationHeader: 'Bearer $token',
        HttpHeaders.acceptHeader: 'application/json',
      },
    ),
  );

  HttpClient _createHttpClient() => panelHttpClient(
    fingerprint,
    onRejected: (presented) {
      _rejected = presented;
    },
  )..findProxy = _findProxy;

  HttpClientAdapter _createAdapter() => IOHttpClientAdapter(
    createHttpClient: _createHttpClient,
    validateCertificate: fingerprint.isEmpty ? null : _matchesPin,
  );

  bool _matchesPin(X509Certificate? certificate, String _, int _) =>
      certificateMatchesPin(certificate, fingerprint);

  Future<PanelStatus> status() async {
    final data = await _request('GET', 'api/status');
    return _parse(() => PanelStatus.fromJson(_object(data)));
  }

  Future<PanelEngine> engine() async {
    final data = await _request('GET', 'api/engine');
    return _parse(() => PanelEngine.fromJson(_object(data)));
  }

  Future<void> restartEngine() => _request('POST', 'api/engine/restart');

  Future<List<PanelLine>> lines() async => (await lineList()).lines;

  /// Every Mintyx answers a route it lacks through a catch-all whose message
  /// is the only thing telling it from a missing line.
  Future<void> setLineEnabled(int id, bool enabled) async {
    try {
      await _request('POST', 'api/lines/$id/${enabled ? 'enable' : 'disable'}');
    } on PanelException catch (e) {
      throw switch (e) {
        PanelException(isNotPanel: true) => e,
        PanelException(status: 404, message: 'no such endpoint') =>
          const PanelLineException(PanelLineIssue.outdated),
        PanelException(status: 404) => const PanelLineException(
          PanelLineIssue.missing,
        ),
        PanelException(status: 400 || 409) => PanelLineException(
          PanelLineIssue.refused,
          e.message,
        ),
        _ => e,
      };
    }
  }

  Future<List<PanelVisitor>> visitors() async {
    final data = _object(await _request('GET', 'api/clients'));
    return _parse(
      () => [
        for (final client in _list(data['clients']))
          PanelVisitor.fromJson(_object(client)),
      ],
    );
  }

  Future<void> setVisitorEnabled(int id, bool enabled) =>
      _request('POST', 'api/clients/$id/${enabled ? 'enable' : 'disable'}');

  Future<PanelSettings> settings() async {
    final data = await _request('GET', 'api/settings');
    return _parse(() => PanelSettings.fromJson(_object(data)));
  }

  Future<PanelSettings> updateSettings(PanelSettings settings) async {
    final data = await _request('PUT', 'api/settings', data: settings.toJson());
    return _parse(() => PanelSettings.fromJson(_object(data)));
  }

  Future<PanelTrafficPolicy> trafficPolicy() async {
    final data = await _request('GET', 'api/settings/traffic');
    return _parse(() => PanelTrafficPolicy.fromJson(_object(data)));
  }

  Future<PanelTrafficPolicy> updateTrafficPolicy(
    PanelTrafficPolicy policy,
  ) async {
    final data = await _request(
      'PUT',
      'api/settings/traffic',
      data: policy.toJson(),
    );
    return _parse(() => PanelTrafficPolicy.fromJson(_object(data)));
  }

  Future<PanelConnectionPolicy> connectionPolicy() async {
    final data = await _request('GET', 'api/settings/connection');
    return _parse(() => PanelConnectionPolicy.fromJson(_object(data)));
  }

  Future<PanelConnectionPolicy> updateConnectionPolicy(
    PanelConnectionPolicy policy,
  ) async {
    final data = await _request(
      'PUT',
      'api/settings/connection',
      data: policy.toJson(),
    );
    return _parse(() => PanelConnectionPolicy.fromJson(_object(data)));
  }

  Future<List<String>> engineLogs() async {
    final data = _object(await _request('GET', 'api/engine/logs'));
    return _parse(
      () => [for (final line in _list(data['lines'])) line! as String],
    );
  }

  /// `on`, `off` or `unknown`: whether the server's sshd takes passwords.
  Future<String> sshPasswordLogin() async {
    final data = _object(await _request('GET', 'api/host/ssh'));
    return _parse(() => data['passwordLogin']! as String);
  }

  Future<PanelHostHealth> hostHealth() async {
    final data = _object(await _request('GET', 'api/host/health'));
    return _parse(() => PanelHostHealth.fromJson(data));
  }

  Future<PanelLineList> lineList() async {
    final data = _object(await _request('GET', 'api/lines'));
    return _parse(
      () => (
        lines: [
          for (final line in _list(data['lines']))
            PanelLine.fromJson(_object(line)),
        ],
        firewall: data['firewall'] as String? ?? '',
      ),
    );
  }

  /// The panel picks the port and, for REALITY, a cover site near [region];
  /// that can take it tens of seconds.
  Future<PanelLineInput> draftLine(String protocol, {String? region}) async {
    final data = await _request(
      'POST',
      'api/lines/draft',
      data: {'protocol': protocol, 'region': ?region},
      receiveTimeout: _slowReceiveTimeout,
    );
    return _parse(() => PanelLineInput.fromJson(_object(data)));
  }

  Future<PanelLineSaved> createLine(PanelLineInput line) =>
      _saveLine('POST', 'api/lines', line);

  Future<PanelLineSaved> updateLine(int id, PanelLineInput line) =>
      _saveLine('PUT', 'api/lines/$id', line);

  Future<PanelLineSaved> _saveLine(
    String method,
    String path,
    PanelLineInput line,
  ) async {
    final data = _object(
      await _request(
        method,
        path,
        data: line.onlyOwnBlock.toJson(),
        receiveTimeout: _slowReceiveTimeout,
      ),
    );
    return _parse(
      () => PanelLineSaved(
        line: PanelLine.fromJson(data),
        coverCdn: data['coverCdn'] as String?,
      ),
    );
  }

  Future<void> deleteLine(int id) => _request('DELETE', 'api/lines/$id');

  Future<PanelVisitor?> createVisitor(PanelVisitorInput visitor) async {
    final data = await _request('POST', 'api/clients', data: visitor.toJson());
    return data is Map
        ? _parse(() => PanelVisitor.fromJson(_object(data)))
        : null;
  }

  Future<void> updateVisitor(int id, PanelVisitorInput visitor) =>
      _request('PUT', 'api/clients/$id', data: visitor.toJson());

  Future<void> deleteVisitor(int id) => _request('DELETE', 'api/clients/$id');

  Future<void> resetVisitorTraffic(int id) =>
      _request('POST', 'api/clients/$id/reset-traffic');

  /// New secret and subscription token; the old links stop working at once.
  Future<void> rotateVisitor(int id) =>
      _request('POST', 'api/clients/$id/rotate');

  Future<PanelShare> share(int visitorId) async {
    final data = await _request('GET', 'api/clients/$visitorId/share');
    return _parse(() => PanelShare.fromJson(_object(data)));
  }

  Future<List<PanelRemoteLine>> remoteLines(int visitorId) async {
    final data = _object(
      await _request('GET', 'api/clients/$visitorId/remote-lines'),
    );
    return _parse(
      () => [
        for (final line in _list(data['remoteLines']))
          PanelRemoteLine.fromJson(_object(line)),
      ],
    );
  }

  Future<void> createRemoteLine(
    int visitorId, {
    required String name,
    required String link,
  }) => _request(
    'POST',
    'api/clients/$visitorId/remote-lines',
    data: {'name': name, 'link': link},
  );

  /// An empty [link] keeps the stored one.
  Future<void> updateRemoteLine(
    int visitorId,
    int remoteLineId, {
    required String name,
    String link = '',
  }) => _request(
    'PUT',
    'api/clients/$visitorId/remote-lines/$remoteLineId',
    data: {'name': name, 'link': link},
  );

  Future<void> deleteRemoteLine(int visitorId, int remoteLineId) =>
      _request('DELETE', 'api/clients/$visitorId/remote-lines/$remoteLineId');

  Future<List<PanelExit>> exits() async {
    final data = _object(await _request('GET', 'api/exits'));
    return _parse(
      () => [
        for (final exit in _list(data['exits']))
          PanelExit.fromJson(_object(exit)),
      ],
    );
  }

  Future<PanelExitPreview> parseExit(String link) async {
    final data = await _request(
      'POST',
      'api/exits/parse',
      data: {'link': link},
    );
    return _parse(() => PanelExitPreview.fromJson(_object(data)));
  }

  Future<void> createExit(PanelExitInput exit) =>
      _request('POST', 'api/exits', data: exit.toJson());

  Future<void> updateExit(int id, PanelExitInput exit) =>
      _request('PUT', 'api/exits/$id', data: exit.toJson());

  Future<PanelExit> copyExit(int id) async {
    final data = await _request('POST', 'api/exits/$id/copy');
    return _parse(() => PanelExit.fromJson(_object(data)));
  }

  /// Without [unlink] the panel refuses, with 409 `conflict` naming them, an
  /// exit that lines, exits, visitors, rules or the fallback still use.
  Future<void> deleteExit(int id, {bool unlink = false}) => _request(
    'DELETE',
    'api/exits/$id',
    query: unlink ? const {'unlink': '1'} : null,
  );

  Future<PanelRouting> routing() async {
    final data = await _request('GET', 'api/routing');
    return _parse(() => PanelRouting.fromJson(_object(data)));
  }

  /// Sends only the routes in [changes]; answers with every route.
  Future<PanelRouting> updateRouting(PanelRouting changes) async {
    final data = await _request('PUT', 'api/routing', data: changes.toJson());
    return _parse(() => PanelRouting.fromJson(_object(data)));
  }

  /// [measure] times the exits again; the panel allows that every 30 seconds.
  Future<PanelExitLatencies> exitLatencies({bool measure = false}) async {
    final data = await _request(
      measure ? 'POST' : 'GET',
      'api/exits/latency',
      receiveTimeout: measure ? _slowReceiveTimeout : null,
    );
    return _parse(() => PanelExitLatencies.fromJson(_object(data)));
  }

  Future<PanelRules> rules() async {
    final data = await _request('GET', 'api/rules');
    return _parse(() => PanelRules.fromJson(_object(data)));
  }

  Future<void> createRule(PanelRuleInput rule) =>
      _request('POST', 'api/rules', data: rule.toJson());

  Future<void> updateRule(int id, PanelRuleInput rule) =>
      _request('PUT', 'api/rules/$id', data: rule.toJson());

  Future<void> deleteRule(int id) => _request('DELETE', 'api/rules/$id');

  Future<PanelRules> reorderRules(List<int> ids) async {
    final data = await _request('PUT', 'api/rules/order', data: {'ids': ids});
    return _parse(() => PanelRules.fromJson(_object(data)));
  }

  /// Null sends what nothing else claims straight out.
  Future<PanelRules> setFallbackExit(int? exitId) async {
    final data = await _request(
      'PUT',
      'api/rules/fallback',
      data: {'exitId': exitId},
    );
    return _parse(() => PanelRules.fromJson(_object(data)));
  }

  Future<PanelReachConfig> reachConfig() async {
    final data = await _request('GET', 'api/reach/config');
    return _parse(() => PanelReachConfig.fromJson(_object(data)));
  }

  Future<PanelReachConfig> updateReachConfig(PanelReachConfig config) async {
    final data = await _request(
      'PUT',
      'api/reach/config',
      data: config.toJson(),
    );
    return _parse(() => PanelReachConfig.fromJson(_object(data)));
  }

  Future<PanelReachStatus> reachStatus() async {
    final data = await _request('GET', 'api/reach/status');
    return _parse(() => PanelReachStatus.fromJson(_object(data)));
  }

  /// Runs one round from the probes in mainland China, which takes up to
  /// tens of seconds.
  Future<PanelReachStatus> checkReach() async {
    final data = await _request(
      'POST',
      'api/reach/check',
      receiveTimeout: _reachCheckTimeout,
    );
    return _parse(() => PanelReachStatus.fromJson(_object(data)));
  }

  Future<PanelTestEmail> sendReachTestEmail(PanelSmtp smtp) async {
    final data = await _request(
      'POST',
      'api/reach/test-email',
      data: smtp.toJson(),
      receiveTimeout: _slowReceiveTimeout,
    );
    return _parse(() => PanelTestEmail.fromJson(_object(data)));
  }

  Future<PanelAttackSummary> attackSummary() async {
    final data = await _request('GET', 'api/attacks/summary');
    return _parse(() => PanelAttackSummary.fromJson(_object(data)));
  }

  Future<PanelAttackers> attackers({
    String kind = '',
    String country = '',
    int limit = 50,
    int offset = 0,
  }) async {
    final data = await _request(
      'GET',
      'api/attacks',
      query: {
        if (kind.isNotEmpty) 'kind': kind,
        if (country.isNotEmpty) 'country': country,
        'limit': '$limit',
        'offset': '$offset',
      },
    );
    return _parse(() => PanelAttackers.fromJson(_object(data)));
  }

  Future<PanelAttackReport> attackReport(String ip) async {
    final data = await _request(
      'GET',
      'api/attacks/${Uri.encodeComponent(ip)}/report',
    );
    return _parse(() => PanelAttackReport.fromJson(_object(data)));
  }

  Future<void> clearAttacks() => _request('DELETE', 'api/attacks');

  /// Whether the panel looks up who each attacking address is registered to.
  Future<bool> setAttackLookup(bool lookup) async {
    final data = _object(
      await _request('PUT', 'api/attacks/config', data: {'lookup': lookup}),
    );
    return _parse(() => data['lookup']! as bool);
  }

  /// Newest first; [before] is the id of the oldest entry already shown.
  Future<List<PanelAuditEntry>> audit({int limit = 50, int? before}) async {
    final data = _object(
      await _request(
        'GET',
        'api/audit',
        query: {'limit': '$limit', if (before != null) 'before': '$before'},
      ),
    );
    return _parse(
      () => [
        for (final entry in _list(data['entries']))
          PanelAuditEntry.fromJson(_object(entry)),
      ],
    );
  }

  Future<PanelApps> apps() async {
    final data = await _request('GET', 'api/apps');
    return _parse(() => PanelApps.fromJson(_object(data)));
  }

  /// Accepted at once; the job's progress comes from [apps].
  Future<void> runAppAction(String appId, String action) => _request(
    'POST',
    'api/apps/${Uri.encodeComponent(appId)}/${Uri.encodeComponent(action)}',
  );

  Future<PanelHermes> hermes() async {
    final data = await _request('GET', 'api/hermes');
    return _parse(() => PanelHermes.fromJson(_object(data)));
  }

  String _hermesPath(String account) =>
      'api/hermes/${Uri.encodeComponent(account)}';

  Future<PanelHermesAgent> _hermesChange(
    String method,
    String path, [
    Object? body,
  ]) async {
    final data = await _request(
      method,
      path,
      data: body,
      receiveTimeout: _slowReceiveTimeout,
    );
    return _parse(() => PanelHermesAgent.fromJson(_object(data)));
  }

  Future<PanelHermesAgent> pauseHermes(String account, String reason) =>
      _hermesChange('POST', '${_hermesPath(account)}/pause', {
        'reason': reason,
      });

  Future<PanelHermesAgent> resumeHermes(String account) =>
      _hermesChange('POST', '${_hermesPath(account)}/resume');

  Future<PanelHermesAgent> setHermesModel(String account, String model) =>
      _hermesChange('PUT', '${_hermesPath(account)}/model', {'model': model});

  Future<PanelHermesSoul> hermesSoul(String account) async {
    final data = await _request('GET', '${_hermesPath(account)}/soul');
    return _parse(() => PanelHermesSoul.fromJson(_object(data)));
  }

  Future<void> setHermesSoul(String account, String text) =>
      _request('PUT', '${_hermesPath(account)}/soul', data: {'text': text});

  String _gatewayPath(String account, String unit) =>
      '${_hermesPath(account)}/gateways/${Uri.encodeComponent(unit)}';

  Future<void> runGatewayAction(String account, String unit, String action) =>
      _request(
        'POST',
        '${_gatewayPath(account, unit)}/${Uri.encodeComponent(action)}',
      );

  /// It holds what people sent the agent, so only a key that may write reads it.
  Future<List<String>> gatewayLog(String account, String unit) =>
      _privateLog('${_gatewayPath(account, unit)}/log');

  Future<List<String>> _privateLog(String path) async {
    final data = _object(await _request('GET', path, writeKey: true));
    return _parse(
      () => [for (final line in _list(data['lines'])) line! as String],
    );
  }

  Future<PanelDocker> docker() async {
    final data = await _request('GET', 'api/docker');
    return _parse(() => PanelDocker.fromJson(_object(data)));
  }

  /// Running containers only; Docker samples them for about two seconds.
  Future<List<PanelDockerStats>> dockerStats() async {
    final data = _object(await _request('GET', 'api/docker/stats'));
    return _parse(
      () => [
        for (final container in _list(data['containers']))
          PanelDockerStats.fromJson(_object(container)),
      ],
    );
  }

  String _containerPath(String containerId) =>
      'api/docker/containers/${Uri.encodeComponent(containerId)}';

  Future<List<String>> dockerLog(String containerId) =>
      _privateLog('${_containerPath(containerId)}/log');

  Future<void> runDockerAction(String containerId, String action) => _request(
    'POST',
    '${_containerPath(containerId)}/${Uri.encodeComponent(action)}',
    receiveTimeout: _slowReceiveTimeout,
  );

  Future<void> removeDockerContainer(String containerId) => _request(
    'DELETE',
    _containerPath(containerId),
    receiveTimeout: _slowReceiveTimeout,
  );

  Future<void> removeDockerImage(String imageId) => _request(
    'DELETE',
    'api/docker/images/${Uri.encodeComponent(imageId)}',
    receiveTimeout: _slowReceiveTimeout,
  );

  /// The bytes freed.
  Future<int> pruneDocker() async {
    final data = _object(
      await _request(
        'POST',
        'api/docker/prune',
        receiveTimeout: _slowReceiveTimeout,
      ),
    );
    return _parse(() => (data['freed']! as num).toInt());
  }

  String _sitesPath(String server) =>
      'api/sites/${Uri.encodeComponent(server)}';

  Future<PanelSites> sites(String server) async {
    final data = await _request('GET', _sitesPath(server));
    return _parse(() => PanelSites.fromJson(_object(data)));
  }

  Future<PanelSite> createSite(String server, PanelSiteInput site) =>
      _saveSite('POST', _sitesPath(server), site);

  Future<PanelSite> updateSite(
    String server,
    String siteId,
    PanelSiteInput site,
  ) => _saveSite(
    'PUT',
    '${_sitesPath(server)}/${Uri.encodeComponent(siteId)}',
    site,
  );

  Future<PanelSite> _saveSite(
    String method,
    String path,
    PanelSiteInput site,
  ) async {
    final data = await _request(
      method,
      path,
      data: site.toJson(),
      receiveTimeout: _slowReceiveTimeout,
    );
    return _parse(() => PanelSite.fromJson(_object(data)));
  }

  Future<void> deleteSite(String server, String siteId) => _request(
    'DELETE',
    '${_sitesPath(server)}/${Uri.encodeComponent(siteId)}',
    receiveTimeout: _slowReceiveTimeout,
  );

  Future<void> reloadSites(String server) => _request(
    'POST',
    '${_sitesPath(server)}/reload',
    receiveTimeout: _slowReceiveTimeout,
  );

  Future<List<String>> siteLog(String server) =>
      _privateLog('${_sitesPath(server)}/log');

  Future<PanelFolder> folder(String path) async {
    final data = await _request(
      'GET',
      'api/files',
      query: {'path': path},
      writeKey: true,
    );
    return _parse(() => PanelFolder.fromJson(_object(data)));
  }

  Future<PanelTextFile> textFile(String path) async {
    final data = await _request(
      'GET',
      'api/files/text',
      query: {'path': path},
      writeKey: true,
    );
    return _parse(() => PanelTextFile.fromJson(_object(data)));
  }

  /// Answers with the revision to save the next change against. An empty
  /// [revision] makes a new file.
  Future<String> saveTextFile(
    String path, {
    required String text,
    String revision = '',
  }) async {
    try {
      final data = _object(
        await _request(
          'PUT',
          'api/files/text',
          data: {'path': path, 'text': text, 'revision': revision},
          receiveTimeout: _slowReceiveTimeout,
        ),
      );
      return _parse<String>(() => data['revision']! as String);
    } on PanelException catch (e) {
      throw revision.isEmpty && e.conflictsOn('revision')
          ? e._blaming('exists')
          : e;
    }
  }

  Future<void> createFolder(String path) =>
      _request('POST', 'api/files/folder', data: {'path': path});

  /// Onto another disk the panel copies all of it before it answers, and goes
  /// on when nobody waits any more.
  Future<void> moveFile(String from, String to) => _request(
    'POST',
    'api/files/move',
    data: {'from': from, 'to': to},
    receiveTimeout: const Duration(minutes: 30),
  );

  /// A folder that is not empty goes only with [recursive].
  Future<void> deleteFile(String path, {bool recursive = false}) => _request(
    'DELETE',
    'api/files',
    query: {'path': path, if (recursive) 'recursive': '1'},
    receiveTimeout: _slowReceiveTimeout,
  );

  /// [target] appears once the whole file is here; one already there stays
  /// as it was until then.
  Future<void> downloadFile(
    String path,
    File target, {
    PanelTransferProgress? onProgress,
    PanelTransferCancel? cancel,
  }) async {
    await _request('GET', 'api/status', writeKey: true);
    final part = File(
      '${target.path}.${DateTime.now().microsecondsSinceEpoch}.part',
    );
    var saved = false;
    try {
      await _transfer((dio, headers) async {
        final response = await dio.get<ResponseBody>(
          _fileContentPath,
          queryParameters: {'path': path},
          cancelToken: cancel,
          options: Options(
            responseType: ResponseType.stream,
            receiveTimeout: _stalledTransfer,
            validateStatus: (_) => true,
            headers: {
              ...headers,
              HttpHeaders.acceptHeader: '*/*',
              HttpHeaders.acceptEncodingHeader: 'identity',
            },
          ),
        );
        final body = response.data!;
        if (body.statusCode != HttpStatus.ok) {
          throw _refusal(body.statusCode, await _tryReadJson(body.stream));
        }
        final file = await part.open(mode: FileMode.writeOnly);
        var done = 0;
        try {
          await for (final chunk in body.stream) {
            await file.writeFrom(chunk);
            done += chunk.length;
            onProgress?.call(done, body.contentLength);
          }
        } finally {
          await file.close();
        }
        if (body.contentLength >= 0 && done != body.contentLength) {
          throw HttpException('$done of ${body.contentLength} bytes came');
        }
      });
      await part.rename(target.path);
      saved = true;
    } on FileSystemException catch (e) {
      throw PanelLocalFileException(
        _diskFullCodes.contains(e.osError?.errorCode)
            ? PanelLocalFileIssue.full
            : PanelLocalFileIssue.write,
      );
    } finally {
      if (!saved) {
        await _deleteIfThere(part);
      }
    }
  }

  /// A panel that refuses an upload hangs up on the rest of it, and its answer
  /// is lost with the connection. So what it would refuse is looked for first,
  /// and again after a transfer cut short.
  Future<void> uploadFile(
    File source,
    String path, {
    bool overwrite = false,
    PanelTransferProgress? onProgress,
    PanelTransferCancel? cancel,
  }) async {
    final folder = await this.folder(posix.dirname(path));
    final name = posix.basename(path);
    if (!overwrite && folder.entries.any((entry) => entry.name == name)) {
      throw const PanelException(
        status: HttpStatus.conflict,
        code: 'conflict',
        field: 'exists',
      );
    }
    await _refuseUnwritable(path, taken: overwrite);
    final stop = CancelToken();
    unawaited(cancel?.whenCancel.then((_) => stop.cancel()));
    var stalled = false;
    Timer? watchdog;
    void watch() {
      watchdog?.cancel();
      watchdog = Timer(_stalledTransfer, () {
        stalled = true;
        stop.cancel();
      });
    }

    var length = 0;
    try {
      length = await source.length();
      if (length > panelMaxUploadBytes) {
        throw const PanelException(
          status: HttpStatus.badRequest,
          code: 'invalid',
          field: 'size',
        );
      }
      _refuseFullDisk(folder, length);
      watch();
      await _transfer(
        (dio, headers) => dio.put<Object?>(
          _fileContentPath,
          queryParameters: {'path': path, if (overwrite) 'overwrite': '1'},
          data: source.openRead(0, length),
          cancelToken: stop,
          onSendProgress: (done, total) {
            if (done < total) {
              watch();
            } else {
              watchdog?.cancel();
            }
            onProgress?.call(done, total);
          },
          options: Options(
            sendTimeout: Duration.zero,
            receiveTimeout: _slowReceiveTimeout,
            contentType: 'application/octet-stream',
            headers: {...headers, HttpHeaders.contentLengthHeader: length},
          ),
        ),
      );
    } on FileSystemException {
      throw const PanelLocalFileException(PanelLocalFileIssue.read);
    } on DioException catch (e) {
      if (stalled) {
        throw DioException.sendTimeout(
          timeout: _stalledTransfer,
          requestOptions: e.requestOptions,
        );
      }
      if (e.error is FileSystemException) {
        throw const PanelLocalFileException(PanelLocalFileIssue.read);
      }
      if (e.type != DioExceptionType.cancel) {
        await _explainLostUpload(path, length);
      }
      rethrow;
    } finally {
      watchdog?.cancel();
    }
  }

  static const _fileContentPath = 'api/files/content';

  static const _stalledTransfer = Duration(seconds: 60);

  /// ENOSPC, and ERROR_HANDLE_DISK_FULL and ERROR_DISK_FULL on Windows.
  static const _diskFullCodes = {28, 39, 112};

  /// Offers a revision no file has: the panel judges the place, then turns it
  /// down without writing. A file already there is refused unless it may be
  /// [taken]; a long folder lists only part of what it holds.
  Future<void> _refuseUnwritable(String path, {bool taken = true}) async {
    try {
      await _request(
        'PUT',
        'api/files/text',
        data: {'path': path, 'text': '', 'revision': '-'},
      );
    } on PanelException catch (e) {
      if (e.conflictsOn('revision')) {
        if (!taken) {
          throw e._blaming('exists');
        }
      } else if (e.status != HttpStatus.notFound) {
        rethrow;
      }
    }
  }

  /// Only writing tells a disk the system keeps read-only from one that is
  /// not.
  Future<void> _refuseReadOnly(String folder) async {
    final probe = posix.join(
      folder,
      '.myntra-${DateTime.now().microsecondsSinceEpoch}',
    );
    await saveTextFile(probe, text: '');
    await deleteFile(probe);
  }

  static void _refuseFullDisk(PanelFolder folder, int length) {
    if (folder.free case final free? when free < length) {
      throw const PanelException(
        status: HttpStatus.conflict,
        code: 'conflict',
        field: 'space',
      );
    }
  }

  Future<void> _explainLostUpload(String path, int length) async {
    try {
      final parent = posix.dirname(path);
      await _refuseUnwritable(path);
      _refuseFullDisk(await folder(parent), length);
      await _refuseReadOnly(parent);
    } on PanelException catch (e) {
      const refusals = {
        HttpStatus.forbidden,
        HttpStatus.notFound,
        HttpStatus.conflict,
      };
      if (refusals.contains(e.status) && !e.isNotPanel) {
        rethrow;
      }
    } on Exception {
      return;
    }
  }

  /// Sends a file on the sign-in the call before it settled, over a connection
  /// of its own: anything asked meanwhile would wait behind the file until it
  /// gave up on the connection, and [close] ends what goes over the others.
  /// The SSH adapter holds whole bodies in memory, so there it takes a loopback
  /// forward.
  Future<void> _transfer(
    Future<void> Function(Dio dio, Map<String, Object?> headers) send,
  ) async {
    final headers = {
      if (_keyLogin case final login? when !_viaToken) ...{
        HttpHeaders.authorizationHeader: null,
        'X-Mintyx': '1',
        HttpHeaders.cookieHeader:
            '${PanelSession.cookieName}=${await _keyCookie(login, write: true)}',
      },
    };
    final tunnel = switch (_sshSession) {
      final session? => PanelSshSession.like(session),
      null => null,
    };
    Dio? dio;
    _rejected = null;
    try {
      dio = tunnel == null
          ? (_createDio('$url/', _token)..httpClientAdapter = _createAdapter())
          : (_createDio(
                '${await tunnel.openBrowserForward(_panelAddress!)}',
                _token,
              )
              ..httpClientAdapter = IOHttpClientAdapter(
                createHttpClient: () =>
                    HttpClient()..findProxy = (_) => 'DIRECT',
              ));
      await send(dio, headers);
    } on DioException catch (e) {
      final error = _translate(e);
      throw _viaToken ? _ofToken(error) : error;
    } on IOException catch (e) {
      if (e is FileSystemException) {
        rethrow;
      }
      throw DioException.connectionError(
        requestOptions: RequestOptions(path: _fileContentPath),
        reason: '',
        error: e,
      );
    } finally {
      dio?.close(force: true);
      tunnel?.close();
    }
  }

  static Future<Object?> _tryReadJson(Stream<List<int>> body) async {
    try {
      return await json.fuse(utf8).decoder.bind(body).first;
    } on Exception {
      return null;
    }
  }

  static Future<void> _deleteIfThere(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      return;
    }
  }

  Future<PanelFail2ban> fail2ban() async {
    final data = await _request('GET', 'api/fail2ban');
    return _parse(() => PanelFail2ban.fromJson(_object(data)));
  }

  Future<void> unbanAddress(String ip) =>
      _request('POST', 'api/fail2ban/unban', data: {'ip': ip});

  Future<PanelFail2ban> updateFail2ban(PanelFail2banSettings settings) async {
    final data = await _request(
      'PUT',
      'api/fail2ban/settings',
      data: settings.toJson(),
      receiveTimeout: _slowReceiveTimeout,
    );
    return _parse(() => PanelFail2ban.fromJson(_object(data)));
  }

  Future<PanelVnstat> vnstat() async {
    final data = await _request('GET', 'api/vnstat');
    return _parse(() => PanelVnstat.fromJson(_object(data)));
  }

  Future<PanelIperf3> iperf3() async {
    final data = await _request('GET', 'api/iperf3');
    return _parse(() => PanelIperf3.fromJson(_object(data)));
  }

  /// Waits up to a minute for the one test another machine starts.
  Future<PanelIperf3Listener> listenIperf3() async {
    final data = await _request('POST', 'api/iperf3/listen');
    return _parse(() => PanelIperf3Listener.fromJson(_object(data)));
  }

  Future<void> stopIperf3() => _request('DELETE', 'api/iperf3/listen');

  /// Ten seconds of sending to [host], or of receiving from it in [reverse].
  Future<PanelIperf3Result> runIperf3(
    String host,
    int port, {
    bool reverse = false,
  }) async {
    final data = await _request(
      'POST',
      'api/iperf3/run',
      data: {'host': host, 'port': port, 'reverse': reverse},
      receiveTimeout: _slowReceiveTimeout,
    );
    return _parse(() => PanelIperf3Result.fromJson(_object(data)));
  }

  Future<List<PanelHostProcess>> processes() async {
    final data = _object(
      await _request('GET', 'api/host/processes', writeKey: true),
    );
    return _parse(
      () => [
        for (final process in _list(data['processes']))
          PanelHostProcess.fromJson(_object(process)),
      ],
    );
  }

  /// Asks the process to quit, or kills it with [force].
  Future<void> endProcess(PanelHostProcess process, {bool force = false}) =>
      _request(
        'POST',
        'api/host/processes/${process.pid}/end',
        data: {'started': process.started, 'force': force},
      );

  Future<PanelHostNetwork> hostNetwork() async {
    final data = await _request('GET', 'api/host/network');
    return _parse(() => PanelHostNetwork.fromJson(_object(data)));
  }

  /// [proto] is `tcp`, `udp` or "" for both.
  Future<void> openPort(int port, String proto) => _request(
    'POST',
    'api/host/firewall',
    data: {'port': port, 'proto': proto},
  );

  /// A port something still needs fails on `lockedPort`, unlike the `port` of
  /// one that is taken.
  Future<void> closePort(PanelFirewallPort port) async {
    final proto = port.proto.isEmpty ? 'any' : port.proto;
    final ports = port.to > port.from
        ? '${port.from}-${port.to}'
        : '${port.from}';
    try {
      await _request('DELETE', 'api/host/firewall/$proto/$ports');
    } on PanelException catch (e) {
      throw e.conflictsOn('port') ? e._blaming('lockedPort') : e;
    }
  }

  /// Fails on `boost` where something outside the panel sets this too.
  Future<PanelNetworkBoost> setNetworkBoost(bool on) async {
    try {
      final data = await _request('PUT', 'api/host/boost', data: {'on': on});
      return _parse<PanelNetworkBoost>(
        () => PanelNetworkBoost.fromJson(_object(data)),
      );
    } on PanelException catch (e) {
      throw e.conflictsOn('state') ? e._blaming('boost') : e;
    }
  }

  /// Slow the first time: each agent is asked whether it is signed in.
  Future<PanelCodingAgents> codingAgents() async {
    final data = await _request(
      'GET',
      'api/agents',
      receiveTimeout: _slowReceiveTimeout,
    );
    return _parse(() => PanelCodingAgents.fromJson(_object(data)));
  }

  /// An empty [model] goes back to the agent's own choice.
  Future<void> setCodingAgentModel(String agentId, String model) => _request(
    'PUT',
    'api/agents/${Uri.encodeComponent(agentId)}/model',
    data: {'model': model},
  );

  Future<PanelGraphLayout> graphLayout() async {
    final data = await _request('GET', 'api/graph/layout');
    return _parse(() => PanelGraphLayout.fromJson(_object(data)));
  }

  /// Replaces every position: a node left out goes back to its default place.
  Future<void> saveGraphLayout(PanelGraphLayout layout) =>
      _request('PUT', 'api/graph/layout', data: layout.toJson());

  Future<String> rawShareSubscriptionUrl(int visitorId) async {
    final data = _object(await _request('GET', 'api/clients/$visitorId/share'));
    final subscriptions = [
      for (final item in _list(data['subscriptions'])) _object(item),
    ];
    final chosen = subscriptions.firstWhere(
      (item) => item['format'] == 'myntra',
      orElse: () => subscriptions.isEmpty
          ? throw const PanelException.notPanel()
          : subscriptions.first,
    );
    final raw = '${chosen['url'] ?? ''}'.trim();
    if (raw.isEmpty) {
      throw const PanelException.notPanel();
    }
    return raw;
  }

  Future<String> subscriptionUrl(int visitorId) async {
    final raw = await rawShareSubscriptionUrl(visitorId);
    final shareUrl = panelSubscriptionUrl(url, raw);
    if (shareUrl == null) {
      throw const PanelException.notPanel();
    }
    return shareUrl;
  }

  Future<PanelSubscriptionPayload> fetchSubscription(
    String pathAndQuery,
  ) async {
    _rejected = null;
    try {
      final response = await _dio.get<List<int>>(
        pathAndQuery,
        options: Options(
          responseType: ResponseType.bytes,
          headers: {
            HttpHeaders.authorizationHeader: null,
            HttpHeaders.acceptHeader: '*/*',
          },
        ),
      );
      final bytes = response.data;
      return (
        bytes: bytes is Uint8List
            ? bytes
            : Uint8List.fromList(bytes ?? const []),
        subscriptionUserInfo: response.headers.value('subscription-userinfo'),
      );
    } on DioException catch (e) {
      throw _translate(e);
    }
  }

  /// Pairing accounts may forward to the panel alone, so apps ride its tunnel.
  Future<Uri> openApp(String appId) async {
    final existing = _appForwards[appId];
    if (existing != null && !existing.isClosed) {
      existing.touch();
      return existing.uri;
    }
    final probe = await appTunnel(appId);
    unawaited(probe.close());
    late final PanelTunnelForward forward;
    forward = await PanelTunnelForward.start(
      connect: () => appTunnel(appId),
      onClosed: () {
        if (identical(_appForwards[appId], forward)) {
          _appForwards.remove(appId);
        }
      },
    );
    if (_closed) {
      await forward.close();
      throw StateError('the panel client is closed');
    }
    _appForwards[appId] = forward;
    return forward.uri;
  }

  Future<WebSocket> appTunnel(String appId) =>
      _socket('api/apps/${Uri.encodeComponent(appId)}/tunnel');

  Future<Uri> openBrowserUrl() {
    if (_sshSession case final session?) {
      return session.openBrowserForward(_panelAddress!);
    }
    return Future.value(Uri.parse(url));
  }

  /// Opens a shell through the panel's terminal WebSocket. An SSH panel first
  /// gets its loopback forward, so the socket still reuses the one SSH login.
  Future<WebSocket> terminal({
    String command = '',
    int cols = 80,
    int rows = 24,
  }) async {
    // A cheap authenticated call settles whether the pairing token still works
    // or this client has fallen back to its login key before the upgrade.
    await _request('GET', 'api/status');
    return _socket('api/terminal', {
      if (command.isNotEmpty) 'command': command,
      'cols': '$cols',
      'rows': '$rows',
    });
  }

  Future<WebSocket> _socket(String path, [Map<String, String>? query]) async {
    final base = await openBrowserUrl();
    final prefix = base.path.endsWith('/')
        ? base.path.substring(0, base.path.length - 1)
        : base.path;
    final uri = base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      path: '$prefix/$path',
      queryParameters: query == null || query.isEmpty ? null : query,
    );
    final headers = <String, Object>{};
    if (_viaToken) {
      headers[HttpHeaders.authorizationHeader] = 'Bearer $_token';
    } else if (_keyLogin case final login?) {
      final cookie = await _keyCookie(login, write: true);
      headers[HttpHeaders.cookieHeader] = '${PanelSession.cookieName}=$cookie';
    }
    HttpClient? client;
    if (_sshSession == null) {
      client = panelHttpClient(
        fingerprint,
        onRejected: (presented) => _rejected = presented,
      )..findProxy = _findProxy;
    }
    try {
      final socket = await WebSocket.connect(
        uri.toString(),
        headers: headers,
        customClient: client,
      );
      if (client != null) {
        unawaited(socket.done.whenComplete(client.close));
      }
      return socket;
    } on WebSocketException catch (error) {
      client?.close();
      await _explainRefusedUpgrade(path, error);
      rethrow;
    } catch (_) {
      client?.close();
      rethrow;
    }
  }

  /// A refused upgrade keeps only its status, so [path] is asked again as plain
  /// HTTP for why. Mintyx v0.9.0 refused every token's upgrade with a 501.
  Future<void> _explainRefusedUpgrade(
    String path,
    WebSocketException error,
  ) async {
    try {
      await _request('GET', path);
    } on PanelException catch (e) {
      if (e.code != PanelException.notPanelCode) {
        rethrow;
      }
    } on Exception {
      return;
    }
    if (error.httpStatusCode == HttpStatus.notImplemented) {
      throw const PanelException.outdated();
    }
  }

  Future<PanelLogin> login(String username, String password) async {
    final response = await _sessionRequest(
      'POST',
      'api/login',
      data: {'username': username, 'password': password},
    );
    final data = response.data;
    if (data is Map && data['totpRequired'] == true) {
      return PanelTotpRequired(_parse(() => data['challenge']! as String));
    }
    return PanelSignedIn(_sessionOf(response, username));
  }

  /// A wrong code fails with field `code`; a challenge that expired or took
  /// three wrong codes with field `challenge`, and the password is due again.
  Future<PanelSession> loginTotp(
    String username, {
    required String challenge,
    required String code,
  }) async {
    final response = await _sessionRequest(
      'POST',
      'api/login/totp',
      data: {'challenge': challenge, 'code': code},
    );
    return _sessionOf(response, username);
  }

  Future<void> logout(PanelSession session) =>
      _sessionRequest('POST', 'api/logout', session: session);

  Future<void> changePassword(
    PanelSession session, {
    required String current,
    required String next,
  }) => _sessionRequest(
    'PUT',
    'api/password',
    session: session,
    data: {'current': current, 'new': next},
  );

  Future<bool> totpEnabled(PanelSession session) async {
    final data = _object(
      (await _sessionRequest('GET', 'api/totp', session: session)).data,
    );
    return _parse(() => data['enabled']! as bool);
  }

  Future<PanelTotpSetup> setupTotp(PanelSession session) async {
    final data = _object(
      (await _sessionRequest('POST', 'api/totp/setup', session: session)).data,
    );
    return _parse(
      () => PanelTotpSetup(
        secret: data['secret']! as String,
        uri: data['uri']! as String,
      ),
    );
  }

  Future<void> enableTotp(
    PanelSession session, {
    required String password,
    required String code,
  }) => _sessionRequest(
    'POST',
    'api/totp/enable',
    session: session,
    data: {'password': password, 'code': code},
  );

  Future<void> disableTotp(
    PanelSession session, {
    required String password,
    required String code,
  }) => _sessionRequest(
    'POST',
    'api/totp/disable',
    session: session,
    data: {'password': password, 'code': code},
  );

  Future<List<PanelToken>> tokens(PanelSession session) async {
    final data = (await _sessionRequest(
      'GET',
      'api/tokens',
      session: session,
    )).data;
    return _parse(
      () => [
        for (final token in _list(data)) PanelToken.fromJson(_object(token)),
      ],
    );
  }

  /// [password] is the admin's: a token lasts, so the panel will not make one
  /// for a session alone.
  Future<PanelNewToken> createToken(
    PanelSession session, {
    required String name,
    required String scope,
    required String password,
    bool pairing = false,
  }) async {
    final data = _object(
      (await _sessionRequest(
        'POST',
        'api/tokens',
        session: session,
        data: {
          'name': name,
          'scope': scope,
          'pairing': pairing,
          'password': password,
        },
      )).data,
    );
    return _parse(
      () => PanelNewToken(
        token: PanelToken.fromJson(data),
        secret: data['token']! as String,
      ),
    );
  }

  Future<void> deleteToken(PanelSession session, int id) =>
      _sessionRequest('DELETE', 'api/tokens/$id', session: session);

  /// Null unless the panel serves TLS itself and this request reached it
  /// with no proxy in between.
  Future<String?> tlsFingerprint() async {
    final data = _object(await _request('GET', 'api/tls'));
    return _parse(() => data['fingerprint'] as String?);
  }

  /// The panel reads a request that carries a token by the token alone, and
  /// takes a change from a cookie only with `X-Mintyx`.
  Future<Response<Object?>> _sessionRequest(
    String method,
    String path, {
    PanelSession? session,
    Object? data,
  }) async {
    _rejected = null;
    try {
      return await _dio.request<Object?>(
        path,
        data: data,
        options: Options(
          method: method,
          headers: {
            HttpHeaders.authorizationHeader: null,
            if (method != 'GET') 'X-Mintyx': '1',
            if (session != null)
              HttpHeaders.cookieHeader:
                  '${PanelSession.cookieName}=${session.cookie}',
          },
        ),
      );
    } on DioException catch (e) {
      final error = _translate(e);
      if (session != null &&
          error is PanelException &&
          error.status == HttpStatus.unauthorized) {
        throw const PanelSessionEndedException();
      }
      throw error;
    }
  }

  static PanelSession _sessionOf(Response<Object?> response, String username) {
    for (final header in response.headers[HttpHeaders.setCookieHeader] ?? []) {
      final pair = header.split(';').first;
      final equals = pair.indexOf('=');
      if (equals > 0 &&
          pair.substring(0, equals).trim() == PanelSession.cookieName) {
        final cookie = pair.substring(equals + 1).trim();
        if (cookie.isNotEmpty) {
          return PanelSession(username: username, cookie: cookie);
        }
      }
    }
    throw const PanelException.notPanel();
  }

  static const loginKeyMessage = 'mintyx login key\n';

  /// A read goes with the key that may read, a change with the one that may
  /// change; a session the panel ended is signed in again once.
  Future<Object?> _keyRequest(
    PanelKeyLogin login,
    String method,
    String path, {
    Object? data,
    Map<String, String>? query,
    Duration? receiveTimeout,
    bool writeKey = false,
  }) async {
    final write = writeKey || (method != 'GET' && method != 'HEAD');
    for (var attempt = 1; ; attempt++) {
      final cookie = await _keyCookie(login, write: write);
      _rejected = null;
      try {
        final response = await _dio.request<Object?>(
          path,
          data: data,
          queryParameters: query,
          options: Options(
            method: method,
            sendTimeout: receiveTimeout,
            receiveTimeout: receiveTimeout,
            headers: {
              HttpHeaders.authorizationHeader: null,
              if (write) 'X-Mintyx': '1',
              HttpHeaders.cookieHeader: '${PanelSession.cookieName}=$cookie',
            },
          ),
        );
        return response.data;
      } on DioException catch (e) {
        final error = _translate(e);
        if (attempt == 1 &&
            error is PanelException &&
            error.status == HttpStatus.unauthorized) {
          _forgetKeySession(login.publicKey(write: write), cookie);
          continue;
        }
        throw error;
      }
    }
  }

  /// A refused key fails here, sparing the panel's per-address sign-in limit.
  /// A sign-in another client began goes over that client's connection, so
  /// one that failed after the client closed is begun again here.
  Future<String> _keyCookie(PanelKeyLogin login, {required bool write}) async {
    final publicKey = login.publicKey(write: write);
    for (var attempt = 1; ; attempt++) {
      if (_rejectedKeys.contains(publicKey)) {
        throw const PanelKeyRejectedException();
      }
      final current = _keySessions[publicKey];
      if (current != null &&
          DateTime.now().isBefore(
            current.expiresAt.subtract(_keySessionMargin),
          )) {
        return current.cookie;
      }
      final signingIn = _keySigningIn[publicKey] ??= (
        client: this,
        session: _signInWithKey(
          login,
          publicKey,
          write: write,
        ).whenComplete(() => _keySigningIn.remove(publicKey)),
      );
      try {
        return (await signingIn.session).cookie;
      } on Exception {
        final client = signingIn.client;
        if (attempt > 1 || identical(client, this) || !client._closed) {
          rethrow;
        }
      }
    }
  }

  static const _keySessionMargin = Duration(seconds: 10);

  void _forgetKeySession(String publicKey, String cookie) {
    if (_keySessions[publicKey]?.cookie == cookie) {
      _keySessions.remove(publicKey);
    }
  }

  Future<_KeySession> _signInWithKey(
    PanelKeyLogin login,
    String publicKey, {
    required bool write,
  }) async {
    for (var attempt = 1; ; attempt++) {
      final challengeData = _object(
        (await _sessionRequest('POST', 'api/login/key/challenge')).data,
      );
      final challenge = _parse(() => challengeData['challenge']! as String);
      final signature = await login.sign(
        '$loginKeyMessage$challenge',
        write: write,
      );
      try {
        return _keySessionOf(
          publicKey,
          await _sessionRequest(
            'POST',
            'api/login/key',
            data: {
              'publicKey': publicKey,
              'challenge': challenge,
              'signature': signature,
            },
          ),
        );
      } on PanelException catch (e) {
        if (e.status != HttpStatus.unauthorized || e.isNotPanel) {
          rethrow;
        }
        if (e.field != 'challenge') {
          _rejectedKeys.add(publicKey);
          throw const PanelKeyRejectedException();
        }
        if (attempt > 1) {
          rethrow;
        }
      }
    }
  }

  static _KeySession _keySessionOf(
    String publicKey,
    Response<Object?> response,
  ) {
    final data = _object(response.data);
    final expiresAt = _parse(
      () => DateTime.parse(data['expiresAt']! as String),
    );
    final sent = response.headers.value(HttpHeaders.dateHeader);
    final panelNow = sent == null ? null : _tryParseHttpDate(sent);
    final session = (
      cookie: _sessionOf(response, '').cookie,
      expiresAt: DateTime.now().add(
        expiresAt.difference(panelNow ?? DateTime.now()),
      ),
    );
    _keySessions[publicKey] = session;
    return session;
  }

  static DateTime? _tryParseHttpDate(String value) {
    try {
      return HttpDate.parse(value);
    } on HttpException {
      return null;
    }
  }

  /// A session of the key that may change things, for the admin's own pages.
  Future<PanelSession> keySession({bool write = true}) async {
    final login = _keyLogin ?? (throw const PanelTokenMissingException());
    for (var attempt = 1; ; attempt++) {
      final cookie = await _keyCookie(login, write: write);
      final probe = PanelSession(username: '', cookie: cookie);
      final data = _object(
        (await _sessionRequest('GET', 'api/session', session: probe)).data,
      );
      final username = data['username'];
      if (username is String) {
        return PanelSession(username: username, cookie: cookie);
      }
      _forgetKeySession(login.publicKey(write: write), cookie);
      if (attempt > 1) {
        throw const PanelSessionEndedException();
      }
    }
  }

  static Map<String, Object> _loginKeyJson(PanelNewLoginKey key) => {
    'name': key.name,
    'algorithm': key.hardware ? 'p256' : 'ed25519',
    'hardware': key.hardware,
    'scope': key.scope,
    'publicKey': key.publicKey,
  };

  /// Trades the token this client signs in with for [keys]; the panel takes
  /// the token back once it holds them.
  Future<List<PanelLoginKey>> exchangeToken(List<PanelNewLoginKey> keys) async {
    final data = await _request(
      'POST',
      'api/login-keys/exchange',
      data: {
        'keys': [for (final key in keys) _loginKeyJson(key)],
      },
    );
    return _parse(
      () => [
        for (final key in _list(data)) PanelLoginKey.fromJson(_object(key)),
      ],
    );
  }

  Future<List<PanelLoginKey>> loginKeys(PanelSession session) async {
    final data = (await _sessionRequest(
      'GET',
      'api/login-keys',
      session: session,
    )).data;
    return _parse(
      () => [
        for (final key in _list(data)) PanelLoginKey.fromJson(_object(key)),
      ],
    );
  }

  /// [password] is the admin's, as for [createToken].
  Future<PanelLoginKey> addLoginKey(
    PanelSession session,
    PanelNewLoginKey key, {
    required String password,
  }) async {
    final data = _object(
      (await _sessionRequest(
        'POST',
        'api/login-keys',
        session: session,
        data: {..._loginKeyJson(key), 'password': password},
      )).data,
    );
    return _parse(() => PanelLoginKey.fromJson(data));
  }

  Future<void> setLoginKeyScope(PanelSession session, int id, String scope) =>
      _sessionRequest(
        'PUT',
        'api/login-keys/$id',
        session: session,
        data: {'scope': scope},
      );

  Future<void> deleteLoginKey(PanelSession session, int id) =>
      _sessionRequest('DELETE', 'api/login-keys/$id', session: session);

  void close() {
    _closed = true;
    _dio.close(force: true);
    for (final forward in List.of(_appForwards.values)) {
      unawaited(forward.close());
    }
    _appForwards.clear();
    _sshSession?.close();
  }

  static const _slowReceiveTimeout = Duration(seconds: 120);

  /// The panel gives a round three minutes, then up to half a minute to mail
  /// the alerts it found.
  static const _reachCheckTimeout = Duration(minutes: 4);

  Future<Object?> _request(
    String method,
    String path, {
    Object? data,
    Map<String, String>? query,
    Duration? receiveTimeout,
    bool writeKey = false,
  }) async {
    final login = _keyLogin;
    Future<Object?> viaKey(PanelKeyLogin login) => _keyRequest(
      login,
      method,
      path,
      data: data,
      query: query,
      receiveTimeout: receiveTimeout,
      writeKey: writeKey,
    );
    if (login != null && !_viaToken) {
      return viaKey(login);
    }
    _rejected = null;
    try {
      final response = await _dio.request<Object?>(
        path,
        data: data,
        queryParameters: query,
        options: Options(
          method: method,
          sendTimeout: receiveTimeout,
          receiveTimeout: receiveTimeout,
        ),
      );
      return response.data;
    } on DioException catch (e) {
      final error = _ofToken(_translate(e));
      if (login == null || !_refusesToken(error)) {
        throw error;
      }
      _viaToken = false;
      try {
        return await viaKey(login);
      } on PanelKeyRejectedException {
        _viaToken = true;
        throw error;
      }
    }
  }

  /// A panel that wants a stronger sign-in; a token has none.
  static Exception _ofToken(Exception error) =>
      error is PanelException && error.field == 'scope'
      ? error._blaming('')
      : error;

  static bool _refusesToken(Exception error) =>
      error is PanelException &&
      error.status == HttpStatus.unauthorized &&
      error.field != 'challenge' &&
      !error.isNotPanel;

  Exception _translate(DioException e) {
    if (e.error case final PanelSshException ssh) {
      return ssh;
    }
    final rejected = _rejected;
    if (rejected != null) {
      return PanelCertificateException(
        presented: rejected,
        pinned: fingerprint,
      );
    }
    if (e.type == DioExceptionType.badCertificate) {
      return PanelCertificateException(presented: '', pinned: fingerprint);
    }
    final response = e.response;
    if (response == null) {
      return e;
    }
    return _refusal(response.statusCode ?? 0, response.data);
  }

  static PanelException _refusal(int status, Object? body) {
    final error = body is Map ? body['error'] : null;
    if (error is! Map) {
      return PanelException(status: status, code: PanelException.notPanelCode);
    }
    return PanelException(
      status: status,
      code: '${error['code'] ?? ''}',
      message: '${error['message'] ?? ''}',
      field: '${error['field'] ?? ''}',
    );
  }

  static T _parse<T>(T Function() parse) {
    try {
      return parse();
    } on TypeError {
      throw const PanelException.notPanel();
    } on FormatException {
      throw const PanelException.notPanel();
    }
  }

  static Map<String, Object?> _object(Object? value) {
    if (value is Map) {
      return value.cast<String, Object?>();
    }
    throw const PanelException.notPanel();
  }

  static List<Object?> _list(Object? value) {
    if (value is List) {
      return value;
    }
    throw const PanelException.notPanel();
  }
}

typedef _KeySession = ({String cookie, DateTime expiresAt});

/// The panel no longer knows the session a request carried: it expired, the
/// panel restarted, or the password changed elsewhere.
class PanelSessionEndedException implements Exception {
  const PanelSessionEndedException();

  @override
  String toString() => 'PanelSessionEndedException';
}
