import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

enum PanelLinkIssue { notPanelLink, url, token, fingerprint }

enum PanelSshIssue {
  connection,
  hostKeyMismatch,
  authFailed,
  channelFailed,
  invalidKey,
}

class PanelListSaveException implements Exception {
  const PanelListSaveException();

  @override
  String toString() => 'PanelListSaveException';
}

class PanelSshException implements Exception {
  const PanelSshException(this.issue, [this.detail = '']);

  final PanelSshIssue issue;
  final String detail;

  @override
  String toString() => 'PanelSshException(${issue.name})';
}

class PanelLinkException implements Exception {
  const PanelLinkException(this.issue);

  final PanelLinkIssue issue;

  @override
  String toString() => 'PanelLinkException(${issue.name})';
}

/// How Myntra signs in to a panel: its API token, a login key that does both
/// reads and changes, or that key for reads and a hardware key for changes.
enum PanelSignInMode { password, key, hardware }

/// A login key the panel knows by [id], with [privateKey] as `LoginKeys`
/// made it.
class PanelDeviceKey {
  const PanelDeviceKey({
    required this.id,
    required this.publicKey,
    required this.privateKey,
  });

  final int id;
  final String publicKey;
  final String privateKey;

  Map<String, Object> toJson() => {
    'id': id,
    'publicKey': publicKey,
    'privateKey': privateKey,
  };

  static PanelDeviceKey? fromJson(Object? value) {
    if (value is! Map) {
      return null;
    }
    final id = value['id'];
    final publicKey = value['publicKey'];
    final privateKey = value['privateKey'];
    if (id is! int ||
        publicKey is! String ||
        publicKey.isEmpty ||
        privateKey is! String ||
        privateKey.isEmpty) {
      return null;
    }
    return PanelDeviceKey(id: id, publicKey: publicKey, privateKey: privateKey);
  }
}

/// [token] is empty once it was traded for [loginKey]; [hardwareKey] comes
/// only with [loginKey], which then may only read.
class PanelSecrets {
  const PanelSecrets({
    this.token = '',
    this.privateKey = '',
    this.loginKey,
    this.hardwareKey,
    this.demotionPending = false,
  });

  final String token;
  final String privateKey;
  final PanelDeviceKey? loginKey;
  final PanelDeviceKey? hardwareKey;

  /// The panel has yet to confirm that [loginKey] may only read, so it is
  /// asked again over that key.
  final bool demotionPending;

  /// The token and the keys it is being traded for, until it is known whether
  /// the panel took the trade; the token signs in meanwhile.
  bool get exchangePending => token.isNotEmpty && loginKey != null;

  PanelSignInMode get signInMode => switch ((loginKey, hardwareKey)) {
    _ when exchangePending => PanelSignInMode.password,
    (null, _) => PanelSignInMode.password,
    (_, null) => PanelSignInMode.key,
    _ => PanelSignInMode.hardware,
  };

  String encode() {
    final loginKey = this.loginKey;
    final hardwareKey = this.hardwareKey;
    if (privateKey.isEmpty && loginKey == null) {
      return token;
    }
    return json.encode({
      'token': token,
      'privateKey': privateKey,
      'loginKey': ?loginKey?.toJson(),
      'hardwareKey': ?hardwareKey?.toJson(),
      if (demotionPending) 'demotionPending': true,
    });
  }

  static PanelSecrets? decode(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    if (!raw.startsWith('{')) {
      return PanelSecrets(token: raw);
    }
    try {
      final decoded = json.decode(raw);
      if (decoded is! Map) {
        return null;
      }
      final token = decoded['token'];
      final privateKey = decoded['privateKey'];
      final loginKey = PanelDeviceKey.fromJson(decoded['loginKey']);
      final hardwareKey = PanelDeviceKey.fromJson(decoded['hardwareKey']);
      if (token is! String || (token.isEmpty && loginKey == null)) {
        return null;
      }
      if (privateKey != null && privateKey is! String) {
        return null;
      }
      if (hardwareKey != null && loginKey == null) {
        return null;
      }
      return PanelSecrets(
        token: token,
        privateKey: privateKey ?? '',
        loginKey: loginKey,
        hardwareKey: hardwareKey,
        demotionPending:
            hardwareKey != null && decoded['demotionPending'] == true,
      );
    } on FormatException {
      return null;
    }
  }

  @override
  String toString() =>
      'PanelSecrets(hasKey: ${privateKey.isNotEmpty}, ${signInMode.name})';
}

class PanelAddress {
  const PanelAddress({required this.host, required this.port});

  final String host;
  final int port;

  bool get isIpv6 => host.contains(':');

  String get hostHeader => isIpv6 ? '[$host]:$port' : '$host:$port';

  static PanelAddress? tryParse(String raw) {
    final value = raw.trim();
    if (value.isEmpty ||
        value.contains(RegExp(r'[\s/\\?#\x00-\x1f\x7f]')) ||
        value.contains('://')) {
      return null;
    }
    final String hostPart;
    final String portPart;
    if (value.startsWith('[')) {
      final end = value.indexOf(']:');
      if (end <= 1) {
        return null;
      }
      hostPart = value.substring(1, end);
      portPart = value.substring(end + 2);
      final ip = InternetAddress.tryParse(hostPart);
      if (ip == null || ip.type != InternetAddressType.IPv6) {
        return null;
      }
    } else {
      final colon = value.indexOf(':');
      if (colon <= 0 || colon != value.lastIndexOf(':')) {
        return null;
      }
      hostPart = value.substring(0, colon);
      portPart = value.substring(colon + 1);
      if (!_isValidHostOrIpv4(hostPart)) {
        return null;
      }
    }
    final port = _parsePort(portPart);
    if (port == null) {
      return null;
    }
    return PanelAddress(host: hostPart, port: port);
  }
}

class PinnedHostKey {
  PinnedHostKey._({
    required this.type,
    required this.blob,
    required this.canonical,
    required this.sha256FingerprintBytes,
  });

  static const supportedTypes = {
    'ssh-ed25519',
    'ecdsa-sha2-nistp256',
    'ecdsa-sha2-nistp384',
    'ecdsa-sha2-nistp521',
    'ssh-rsa',
  };

  final String type;
  final Uint8List blob;
  final String canonical;
  final Uint8List sha256FingerprintBytes;

  List<String> get allowedNegotiatedTypes => switch (type) {
    'ssh-rsa' => const ['rsa-sha2-512', 'rsa-sha2-256'],
    _ => [type],
  };

  bool verifyFingerprint(String negotiatedType, Uint8List presented) =>
      allowedNegotiatedTypes.contains(negotiatedType) &&
      constantTimeBytesEqual(sha256FingerprintBytes, presented);

  bool matchesBlob(Uint8List presented) =>
      constantTimeBytesEqual(blob, presented);

  static PinnedHostKey? tryParse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.contains('\n') || trimmed.contains('\r')) {
      return null;
    }
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length < 2) {
      return null;
    }
    final type = parts[0];
    if (!supportedTypes.contains(type)) {
      return null;
    }
    final Uint8List blob;
    try {
      blob = base64.decode(parts[1]);
    } on FormatException {
      return null;
    }
    if (!_validHostKeyBlob(type, blob)) {
      return null;
    }
    final digest = sha256.convert(blob).bytes;
    final encodedDigest = base64.encode(digest).replaceAll('=', '');
    return PinnedHostKey._(
      type: type,
      blob: blob,
      canonical: '$type ${base64.encode(blob)}',
      sha256FingerprintBytes: Uint8List.fromList(
        utf8.encode('SHA256:$encodedDigest'),
      ),
    );
  }
}

bool constantTimeBytesEqual(List<int> a, List<int> b) {
  if (a.length != b.length) {
    return false;
  }
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

bool _validHostKeyBlob(String expectedType, Uint8List blob) {
  final view = ByteData.sublistView(blob);
  var offset = 0;

  Uint8List? readField() {
    if (offset + 4 > blob.length) {
      return null;
    }
    final length = view.getUint32(offset);
    offset += 4;
    if (length > blob.length - offset) {
      return null;
    }
    final field = Uint8List.sublistView(blob, offset, offset + length);
    offset += length;
    return field;
  }

  final typeBytes = readField();
  if (typeBytes == null) {
    return false;
  }
  final embeddedType = utf8.decode(typeBytes, allowMalformed: true);
  if (embeddedType != expectedType) {
    return false;
  }
  switch (expectedType) {
    case 'ssh-ed25519':
      final key = readField();
      return key != null && key.length == 32 && offset == blob.length;
    case 'ecdsa-sha2-nistp256':
    case 'ecdsa-sha2-nistp384':
    case 'ecdsa-sha2-nistp521':
      final curveBytes = readField();
      final point = readField();
      if (curveBytes == null || point == null || offset != blob.length) {
        return false;
      }
      final curve = utf8.decode(curveBytes, allowMalformed: true);
      final expectedCurve = expectedType.substring('ecdsa-sha2-'.length);
      final expectedPointLength = switch (expectedCurve) {
        'nistp256' => 65,
        'nistp384' => 97,
        'nistp521' => 133,
        _ => 0,
      };
      return curve == expectedCurve &&
          point.length == expectedPointLength &&
          point.first == 0x04;
    case 'ssh-rsa':
      final e = readField();
      final n = readField();
      return e != null &&
          e.isNotEmpty &&
          n != null &&
          n.length >= 64 &&
          offset == blob.length;
    default:
      return false;
  }
}

final _hostname = RegExp(
  r'^[A-Za-z0-9_](?:[A-Za-z0-9_-]{0,61}[A-Za-z0-9_])?(?:\.[A-Za-z0-9_](?:[A-Za-z0-9_-]{0,61}[A-Za-z0-9_])?)*$',
);

bool _isValidHostOrIpv4(String value) {
  if (value.isEmpty || value.length > 253) {
    return false;
  }
  final ip = InternetAddress.tryParse(value);
  if (ip != null) {
    return ip.type == InternetAddressType.IPv4;
  }
  return _hostname.hasMatch(value);
}

int? _parsePort(String value) {
  if (!RegExp(r'^[0-9]+$').hasMatch(value)) {
    return null;
  }
  final port = int.tryParse(value);
  return port != null && port >= 1 && port <= 65535 ? port : null;
}

/// No IPv6 zone: the deployer refuses one, and its text may be anything.
String? normalizeSshHost(String raw) {
  final value = raw.trim();
  if (value.isEmpty || value.contains(RegExp(r'[\s/\\?#@%\x00-\x1f\x7f]'))) {
    return null;
  }
  if (value.startsWith('[') && value.endsWith(']')) {
    final inner = value.substring(1, value.length - 1);
    final ip = InternetAddress.tryParse(inner);
    return ip != null && ip.type == InternetAddressType.IPv6
        ? inner.toLowerCase()
        : null;
  }
  final ip = InternetAddress.tryParse(value);
  if (ip != null) {
    return value.toLowerCase();
  }
  final normalized = value.endsWith('.')
      ? value.substring(0, value.length - 1)
      : value;
  if (normalized.isEmpty ||
      normalized.length > 253 ||
      !_hostname.hasMatch(normalized)) {
    return null;
  }
  return normalized.toLowerCase();
}

bool isPublicBaseUrl(String raw) {
  final base = normalizePanelUrl(raw);
  if (base == null) {
    return false;
  }
  final host = Uri.parse(base).host.toLowerCase();
  if (host == 'localhost' || host == '127.0.0.1' || host == '::1') {
    return false;
  }
  final ip = InternetAddress.tryParse(host);
  return ip == null || !ip.isLoopback;
}

/// Relative path and query (without leading slash) for fetching a visitor's
/// `format=myntra` subscription through an SSH panel tunnel.
String? panelSubscriptionPath(String shareUrl) {
  final trimmed = shareUrl.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.path.isEmpty) {
    return null;
  }
  if (uri.hasScheme && !(uri.isScheme('http') || uri.isScheme('https'))) {
    return null;
  }
  final path = uri.path.startsWith('/') ? uri.path.substring(1) : uri.path;
  if (path.isEmpty) {
    return null;
  }
  final query = Uri(
    queryParameters: {...uri.queryParameters, 'format': 'myntra'},
  ).query;
  return '$path?$query';
}

/// Resolves [shareUrl] onto a public [subscriptionBaseUrl] when the panel
/// advertises one, always requesting `format=myntra`.
String? panelPublicSubscriptionUrl(
  String subscriptionBaseUrl,
  String shareUrl,
) {
  final base = normalizePanelUrl(subscriptionBaseUrl);
  if (base == null || !isPublicBaseUrl(base)) {
    return null;
  }
  final baseUri = Uri.parse(base);
  final share = Uri.tryParse(shareUrl.trim());
  if (share == null || share.path.isEmpty) {
    return null;
  }
  if (share.hasScheme &&
      (share.isScheme('http') || share.isScheme('https')) &&
      share.host.isNotEmpty &&
      isPublicBaseUrl(share.origin)) {
    return panelSubscriptionUrl(base, share.toString());
  }
  final prefix = baseUri.path;
  final rawPath = share.path.startsWith('/') ? share.path : '/${share.path}';
  final fullPath = prefix.isNotEmpty && !rawPath.startsWith('$prefix/')
      ? '$prefix$rawPath'
      : rawPath;
  return baseUri
      .replace(
        path: fullPath,
        queryParameters: {...share.queryParameters, 'format': 'myntra'},
      )
      .toString();
}

/// What a `myntra://panel` connection code carries.
class PanelPairing {
  const PanelPairing({
    required this.url,
    required this.token,
    required this.name,
    this.fingerprint = '',
  });

  static const scheme = 'myntra';
  static const host = 'panel';

  final String url;
  final String token;
  final String name;
  final String fingerprint;

  bool get isPlainHttp => isPlainHttpUrl(url);

  static bool isPanelLink(String text) {
    final uri = Uri.tryParse(text.trim());
    return uri != null && uri.isScheme(scheme) && uri.host == host;
  }

  static PanelPairing? tryParse(String text) {
    try {
      return parse(text);
    } on PanelLinkException {
      return null;
    }
  }

  static PanelPairing parse(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null || !uri.isScheme(scheme) || uri.host != host) {
      throw const PanelLinkException(PanelLinkIssue.notPanelLink);
    }
    final Map<String, String> query;
    try {
      query = uri.queryParameters;
    } on FormatException {
      // An escape that is not UTF-8, as in a code cut off mid-character.
      // Its fingerprint may be missing too, so none of it is used.
      throw const PanelLinkException(PanelLinkIssue.notPanelLink);
    }
    return fromFields(
      url: query['url'] ?? '',
      token: query['token'] ?? '',
      name: query['name'] ?? '',
      fingerprint: query['fp'] ?? '',
    );
  }

  static PanelPairing fromFields({
    required String url,
    required String token,
    String name = '',
    String fingerprint = '',
  }) {
    final base = normalizePanelUrl(url);
    if (base == null) {
      throw const PanelLinkException(PanelLinkIssue.url);
    }
    final secret = token.trim();
    if (!isPanelToken(secret)) {
      throw const PanelLinkException(PanelLinkIssue.token);
    }
    final pin = fingerprint.trim().isEmpty
        ? ''
        : normalizeFingerprint(fingerprint);
    if (pin == null) {
      throw const PanelLinkException(PanelLinkIssue.fingerprint);
    }
    final label = name.trim();
    return PanelPairing(
      url: base,
      token: secret,
      name: label.isEmpty ? Uri.parse(base).host : label,
      fingerprint: Uri.parse(base).isScheme('https') ? pin : '',
    );
  }
}

final _token = RegExp(r'^mtx_[A-Za-z0-9_-]{16,}$');
final _fingerprint = RegExp(r'^[0-9a-f]{64}$');

bool isPanelToken(String value) => _token.hasMatch(value);

bool isPlainHttpUrl(String url) =>
    Uri.tryParse(url.trim())?.isScheme('http') ?? false;

/// The panel's base URL without a trailing slash, or null when it is not one.
String? normalizePanelUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null ||
      !(uri.isScheme('http') || uri.isScheme('https')) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }
  var path = uri.path;
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  return uri.replace(path: path).toString();
}

String? normalizeFingerprint(String raw) {
  final value = raw.trim().toLowerCase().replaceAll(RegExp(r'[\s:]'), '');
  return _fingerprint.hasMatch(value) ? value : null;
}

String certificateFingerprint(List<int> der) => sha256.convert(der).toString();

/// Same scheme, host and port as [panelUrl], and within its path.
bool panelCovers(String panelUrl, Uri uri) {
  final panel = Uri.tryParse(panelUrl);
  if (panel == null ||
      !uri.isScheme(panel.scheme) ||
      uri.host != panel.host ||
      uri.port != panel.port) {
    return false;
  }
  final prefix = panel.pathSegments.where((segment) => segment.isNotEmpty);
  final segments = uri.pathSegments;
  return prefix.length <= segments.length &&
      prefix.indexed.every((item) => segments[item.$1] == item.$2);
}

/// Pairs of hex digits joined by colons, as certificate viewers show them.
String formatFingerprint(String fingerprint) => [
  for (var i = 0; i + 2 <= fingerprint.length; i += 2)
    fingerprint.substring(i, i + 2),
].join(':').toUpperCase();

/// Whether to finish a handshake the system trust store refused.
bool panelAcceptsCertificate({
  required String pinned,
  required String presented,
}) => pinned.isNotEmpty && pinned == presented;

/// [shareUrl] as the panel names it, asking for the Myntra format. A panel
/// that infers its own address loses the path prefix it is served under.
String? panelSubscriptionUrl(String panelUrl, String shareUrl) {
  final panel = Uri.parse(panelUrl);
  var share = Uri.tryParse(shareUrl.trim());
  if (share == null ||
      !(share.isScheme('http') || share.isScheme('https')) ||
      share.host.isEmpty) {
    return null;
  }
  final prefix = panel.path;
  if (prefix.isNotEmpty &&
      share.origin == panel.origin &&
      !share.path.startsWith('$prefix/')) {
    share = share.replace(path: '$prefix${share.path}');
  }
  return share
      .replace(queryParameters: {...share.queryParameters, 'format': 'myntra'})
      .toString();
}
