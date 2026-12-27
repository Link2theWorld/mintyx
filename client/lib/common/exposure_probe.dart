import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:fl_clash/common/host_diagnostics.dart';
import 'package:flutter/foundation.dart';

typedef IpLocation = ({String countryCode, String? timeZone});

/// What one address family shows a site: [direct] to a program that ignores
/// the system proxy, [proxied] to one that follows it. Null is no way out.
typedef ExposedAddress = ({String? direct, String? proxied});

@immutable
class Exposure {
  const Exposure({
    required this.v4,
    required this.v6,
    this.resolver,
    this.resolverCountry,
    this.clockSkew,
  });

  final ExposedAddress v4;
  final ExposedAddress v6;

  /// The server that looked a name up for this machine's own resolver.
  final String? resolver;
  final String? resolverCountry;

  /// How far this machine's clock was from a server's as its answer came in.
  /// The server's time itself would seem to drift for as long as this is kept.
  final Duration? clockSkew;
}

const _v4Source = 'https://api4.ipify.org';
const _v6Source = 'https://api6.ipify.org';
const _timeout = Duration(seconds: 8);

/// A name nobody has looked up, so the answer cannot come from a cache.
String freshResolverProbe() {
  final random = Random.secure();
  final label = [
    for (var i = 0; i < 16; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
  return 'https://$label.edns.ip-api.com/json';
}

/// Leaves the app's own proxy out, as a program that never reads one does.
Dio directDio() => Dio()
  ..httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () =>
        _PlainHttpOverrides().createHttpClient(null)
          ..findProxy = (_) => 'DIRECT',
  );

class _PlainHttpOverrides extends HttpOverrides {}

Future<Exposure> probeExposure({
  required Dio direct,
  required Dio proxied,
  required CancelToken cancelToken,
  Duration timeout = _timeout,
}) async {
  Future<_ProbeReply> get(Dio dio, String url) =>
      _getReply(dio, url, cancelToken, timeout);
  final [v4, proxiedV4, v6, proxiedV6, resolver] = await Future.wait([
    get(direct, _v4Source),
    get(proxied, _v4Source),
    get(direct, _v6Source),
    get(proxied, _v6Source),
    get(direct, freshResolverProbe()),
  ]);
  final address = resolver.body == null ? null : parseResolver(resolver.body!);
  final location = address == null
      ? null
      : await locateIp(
          proxied,
          address,
          cancelToken: cancelToken,
          timeout: timeout,
        );
  final clockSkew =
      proxiedV4.clockSkew ??
      v4.clockSkew ??
      proxiedV6.clockSkew ??
      v6.clockSkew ??
      resolver.clockSkew;
  return Exposure(
    v4: (direct: _address(v4.body), proxied: _address(proxiedV4.body)),
    v6: (direct: _address(v6.body), proxied: _address(proxiedV6.body)),
    resolver: address,
    resolverCountry: location?.countryCode,
    clockSkew: clockSkew,
  );
}

/// Null when no source knows the address.
Future<IpLocation?> locateIp(
  Dio dio,
  String ip, {
  required CancelToken cancelToken,
  Duration timeout = _timeout,
}) async {
  for (final (url, parse) in [
    ('https://ipwho.is/$ip', _fromIpWhoIs),
    ('https://api.ipquery.io/$ip?format=json', _fromIpQuery),
  ]) {
    final body = await _getText(dio, url, cancelToken, timeout);
    final json = body == null ? null : _object(body);
    final location = json == null ? null : parse(json);
    if (location != null) return location;
  }
  return null;
}

String? parseResolver(String body) => switch (_object(body)) {
  {'dns': {'ip': final String ip}} => _address(ip),
  _ => null,
};

IpLocation? _fromIpWhoIs(Map<String, dynamic> json) => switch (json) {
  {'success': true, 'country_code': final String country} => (
    countryCode: country,
    timeZone: switch (json['timezone']) {
      {'id': final String id} => id,
      _ => null,
    },
  ),
  _ => null,
};

IpLocation? _fromIpQuery(Map<String, dynamic> json) => switch (json) {
  {'location': {'country_code': final String country}} => (
    countryCode: country,
    timeZone: switch (json['location']) {
      {'timezone': final String id} => id,
      _ => null,
    },
  ),
  _ => null,
};

Map<String, dynamic>? _object(String body) {
  try {
    final json = jsonDecode(body);
    return json is Map<String, dynamic> ? json : null;
  } on FormatException {
    return null;
  }
}

String? _address(String? text) =>
    text == null ? null : InternetAddress.tryParse(text.trim())?.address;

typedef _ProbeReply = ({String? body, Duration? clockSkew});

Future<String?> _getText(
  Dio dio,
  String url,
  CancelToken cancelToken,
  Duration timeout,
) async => (await _getReply(dio, url, cancelToken, timeout)).body;

DateTime? _parseServerDate(Headers headers) {
  final raw = headers.value(HttpHeaders.dateHeader);
  if (raw == null || raw.trim().isEmpty) return null;
  try {
    return HttpDate.parse(raw.trim()).toUtc();
  } on HttpException {
    return null;
  } on FormatException {
    return null;
  }
}

/// An address that cannot be reached is an answer here, not a failure.
Future<_ProbeReply> _getReply(
  Dio dio,
  String url,
  CancelToken cancelToken,
  Duration timeout,
) async {
  final attempt = CancelToken();
  unawaited(cancelToken.whenCancel.then((_) => attempt.cancel()));
  try {
    final response = await dio
        .get<String>(
          url,
          cancelToken: attempt,
          options: Options(responseType: ResponseType.plain),
        )
        .timeout(timeout);
    return (
      body: response.data,
      clockSkew: clockSkewOf(
        _parseServerDate(response.headers),
        DateTime.now(),
      ),
    );
  } on DioException {
    return (body: null, clockSkew: null);
  } on TimeoutException {
    attempt.cancel();
    return (body: null, clockSkew: null);
  }
}
