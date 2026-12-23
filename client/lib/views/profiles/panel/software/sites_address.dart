import 'dart:io';
import 'dart:math' as math;

import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/software/catalog.dart';

const panelSiteHttpPort = 80;
const panelSiteHttpsPort = 443;

/// For HTTPS where 443 went to a line.
const panelSiteSpareHttpsPort = 8443;

const _maxDomain = 200;
const _maxLabel = 63;
const _encodedPrefix = 'xn--';

const _base = 36;
const _maxThreshold = 26;
const _firstEncoded = 128;
const _initialBias = 72;

int _threshold(int position, int bias) =>
    (position - bias).clamp(1, _maxThreshold);

int _adapt(int delta, int count, {required bool first}) {
  var rest = first ? delta ~/ 700 : delta ~/ 2;
  rest += rest ~/ count;
  var bias = 0;
  while (rest > (_base - 1) * _maxThreshold ~/ 2) {
    rest ~/= _base - 1;
    bias += _base;
  }
  return bias + _base * rest ~/ (rest + 38);
}

int _digitOf(int value) => value < 26 ? 0x61 + value : 0x30 + value - 26;

/// RFC 3492, without the `xn--`.
String punycodeEncode(String label) {
  final runes = label.runes.toList();
  final basic = [
    for (final rune in runes)
      if (rune < _firstEncoded) rune,
  ];
  final out = [...basic, if (basic.isNotEmpty) 0x2D];
  var next = _firstEncoded;
  var delta = 0;
  var bias = _initialBias;
  var handled = basic.length;
  while (handled < runes.length) {
    final lowest = runes.where((rune) => rune >= next).reduce(math.min);
    delta += (lowest - next) * (handled + 1);
    next = lowest;
    for (final rune in runes) {
      if (rune < next) {
        delta++;
      }
      if (rune != next) {
        continue;
      }
      var rest = delta;
      for (var position = _base; ; position += _base) {
        final threshold = _threshold(position, bias);
        if (rest < threshold) {
          break;
        }
        rest -= threshold;
        out.add(_digitOf(threshold + rest % (_base - threshold)));
        rest ~/= _base - threshold;
      }
      out.add(_digitOf(rest));
      bias = _adapt(delta, handled + 1, first: handled == basic.length);
      delta = 0;
      handled++;
    }
    delta++;
    next++;
  }
  return String.fromCharCodes(out);
}

/// Null for a [code] that is no punycode.
String? punycodeDecode(String code) {
  final split = code.lastIndexOf('-');
  final runes = code.substring(0, math.max(split, 0)).runes.toList();
  final digits = [
    for (final unit in code.substring(split + 1).codeUnits)
      int.tryParse(String.fromCharCode(unit), radix: _base) ?? -1,
  ];
  var next = _firstEncoded;
  var index = 0;
  var bias = _initialBias;
  var at = 0;
  while (at < digits.length) {
    final before = index;
    var weight = 1;
    for (var position = _base; ; position += _base) {
      if (at == digits.length || digits[at] < 0 || index > 0x7FFFFFFF) {
        return null;
      }
      final value = (digits[at++] + 26) % _base;
      index += value * weight;
      final threshold = _threshold(position, bias);
      if (value < threshold) {
        break;
      }
      weight *= _base - threshold;
    }
    final count = runes.length + 1;
    bias = _adapt(index - before, count, first: before == 0);
    next += index ~/ count;
    if (next > 0x10FFFF || (next >= 0xD800 && next <= 0xDFFF)) {
      return null;
    }
    index %= count;
    runes.insert(index++, next);
  }
  return String.fromCharCodes(runes);
}

String _halfWidth(String text) => String.fromCharCodes([
  for (final rune in text.trim().runes)
    switch (rune) {
      0x3002 || 0xFF61 => 0x2E,
      >= 0xFF01 && <= 0xFF5E => rune - 0xFEE0,
      _ => rune,
    },
]);

final _scheme = RegExp('^https?://');
final _path = RegExp(r'[/?#].*$');
final _label = RegExp(r'^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?$');
final _writtenLabel = RegExp(r'^[\p{L}\p{M}\p{N}-]+$', unicode: true);
final _digits = RegExp(r'^\d+$');

bool _isIpv4(String text) =>
    InternetAddress.tryParse(text)?.type == InternetAddressType.IPv4;

/// The domain or IPv4 address in [text] as the panel takes one, with every
/// label in other letters in its `xn--` form; null when there is none.
String? parsePanelSiteDomain(String text) {
  final host = _halfWidth(text)
      .toLowerCase()
      .replaceFirst(_scheme, '')
      .replaceFirst(_path, '')
      .replaceFirst(RegExp(r'\.$'), '');
  final labels = <String>[];
  for (final written in host.split('.')) {
    if (!_writtenLabel.hasMatch(written)) {
      return null;
    }
    final label = written.runes.every((rune) => rune < _firstEncoded)
        ? written
        : '$_encodedPrefix${punycodeEncode(written)}';
    if (label.length > _maxLabel || !_label.hasMatch(label)) {
      return null;
    }
    labels.add(label);
  }
  final domain = labels.join('.');
  if (domain.length > _maxDomain ||
      (_digits.hasMatch(labels.last) && !_isIpv4(domain))) {
    return null;
  }
  return domain;
}

/// [domain] in the letters it was registered in.
String panelSiteDomainText(String domain) => [
  for (final label in domain.split('.'))
    label.startsWith(_encodedPrefix)
        ? punycodeDecode(label.substring(_encodedPrefix.length)) ?? label
        : label,
].join('.');

final _upstream = RegExp(
  r'^(?:(https?)://)?(\[[0-9a-f:.]+\]|[a-z0-9][a-z0-9._-]*)(?::(\d{1,5}))?/?$',
);

bool isPanelPort(int? port) => port != null && port >= 1 && port <= 65535;

/// The address of a service in full, from as little as its port; null when
/// [text] is neither.
String? parsePanelSiteUpstream(String text) {
  final value = _halfWidth(text).toLowerCase().replaceFirst(RegExp('^:'), '');
  if (_digits.hasMatch(value)) {
    final port = int.tryParse(value);
    return isPanelPort(port) ? 'http://127.0.0.1:$port' : null;
  }
  final match = _upstream.firstMatch(value);
  if (match == null) {
    return null;
  }
  final scheme = match[1] ?? 'http';
  final host = match[2]!;
  final port = match[3] == null
      ? (scheme == 'https' ? panelSiteHttpsPort : panelSiteHttpPort)
      : int.parse(match[3]!);
  final bracketed = host.startsWith('[');
  final valid = bracketed
      ? InternetAddress.tryParse(host.substring(1, host.length - 1))?.type ==
            InternetAddressType.IPv6
      : !_digits.hasMatch(host.split('.').last) || _isIpv4(host);
  return valid && isPanelPort(port) ? '$scheme://$host:$port' : null;
}

/// The port of an [upstream] on the server itself; null for one elsewhere.
int? panelSiteLocalPort(String upstream) {
  final uri = Uri.tryParse(upstream);
  if (uri == null || !uri.hasAuthority) {
    return null;
  }
  final host = uri.host;
  final address = InternetAddress.tryParse(host);
  final local =
      host == 'localhost' ||
      (address != null &&
          (address.isLoopback ||
              address == InternetAddress.anyIPv4 ||
              address == InternetAddress.anyIPv6));
  return local ? uri.port : null;
}

/// Null unless [text] is a path from the root.
String? parsePanelSiteFolder(String text) {
  final path = text.trim();
  if (!path.startsWith('/')) {
    return null;
  }
  final folders = path.split('/').where((folder) => folder.isNotEmpty);
  return '/${folders.join('/')}';
}

String panelSiteUrl(String domain, int port, {required bool https}) {
  final usual = https ? panelSiteHttpsPort : panelSiteHttpPort;
  final host = domain.contains(':') ? '[$domain]' : domain;
  return '${https ? 'https' : 'http'}://$host${port == usual ? '' : ':$port'}';
}

/// What visitors get, from [kind] and [target] as the panel lists them.
String? panelSiteSource(AppLocalizations l, String kind, String target) {
  switch (kind) {
    case 'proxy':
      final port = panelSiteLocalPort(target);
      if (port != null) {
        return l.panelSiteToPort(port);
      }
      final address = target.replaceFirst(_scheme, '');
      return l.panelSiteToAddress(
        address.startsWith('unix:') ? address : address.replaceFirst(_path, ''),
      );
    case 'static':
      return l.panelSiteFromFolder(target);
    default:
      return null;
  }
}

final _reachable = RegExp(r'^[a-z0-9][a-z0-9.:-]*$');

extension PanelSiteAddress on PanelSite {
  /// Empty for a site that answers to every name.
  List<String> get names => [
    for (final domain in domains)
      if (domain.isNotEmpty && domain != '_') domain,
  ];

  /// The port to open it at, of all it listens on.
  int get visitorPort {
    final usual = https ? panelSiteHttpsPort : panelSiteHttpPort;
    if (ports.isEmpty || ports.contains(usual)) {
      return usual;
    }
    return ports.firstWhere(
      (port) => port != panelSiteHttpPort,
      orElse: () => ports.first,
    );
  }

  /// Null for a name no browser can open, such as a wildcard. A site for every
  /// name opens at the server's own [host].
  Uri? urlOn(String host) {
    final name = names.firstOrNull ?? host;
    if (!_reachable.hasMatch(name) || name == 'localhost') {
      return null;
    }
    return Uri.tryParse(panelSiteUrl(name, visitorPort, https: https));
  }
}

final _heldByLine = RegExp(r'^port (\d+)/\w+ belongs to the line "(.*)"$');
final _heldByProgram = RegExp(
  r'^port (\d+)/\w+ is in use by (?!a program )(.+?)(?: \(.*\))?$',
);
final _heldByServer = RegExp(r'^(\w+) itself passes port (\d+)/');
final _heldOtherWay = RegExp(r' uses port (\d+) the other way');

String _sentences(AppLocalizations l, List<String> sentences) =>
    sentences.join(l.localeName.startsWith(RegExp('zh|ja')) ? '' : ' ');

/// Why a new site is offered [panelSiteSpareHttpsPort].
String panelSiteSpareNote(AppLocalizations l, String lineName) => _sentences(
  l,
  [l.panelSitePortLine(panelSiteHttpsPort, lineName), l.panelSitePort8443],
);

({int port, String name, bool isLine})? _holderIn(String message) {
  if (_heldByLine.firstMatch(message) case final match?) {
    return (
      port: int.parse(match[1]!),
      name: match[2]!.replaceAllMapped(
        RegExp(r'\\(["\\])'),
        (escaped) => escaped[1]!,
      ),
      isLine: true,
    );
  }
  if (_heldByProgram.firstMatch(message) case final match?) {
    final name = match[2]!;
    return (
      port: int.parse(match[1]!),
      name: panelAppName(name == 'docker-proxy' ? 'docker' : name),
      isLine: false,
    );
  }
  if (_heldByServer.firstMatch(message) case final match?) {
    return (
      port: int.parse(match[2]!),
      name: panelAppName(match[1]!),
      isLine: false,
    );
  }
  return null;
}

String _portConflict(AppLocalizations l, String message, PanelSiteInput site) {
  final mixed = _heldOtherWay.firstMatch(message);
  if (mixed != null) {
    return _sentences(l, [
      l.panelSitePortMixed(int.parse(mixed[1]!)),
      l.panelSitePortChange,
    ]);
  }
  final holder = _holderIn(message);
  if (holder == null) {
    return l.panelPortTaken;
  }
  if (site.https && holder.port != site.port) {
    return l.panelSiteHttpsNeeds80(holder.name);
  }
  return _sentences(l, [
    holder.isLine
        ? l.panelSitePortLine(holder.port, holder.name)
        : l.panelSitePortProgram(holder.port, holder.name),
    site.https && site.port == panelSiteHttpsPort
        ? l.panelSitePort8443
        : l.panelSitePortChange,
  ]);
}

String _folderIssue(AppLocalizations l, String message, String server) {
  if (message.endsWith('may not open this directory')) {
    return l.panelSiteFolderDenied(panelAppName(server));
  }
  if (message.contains('visitors must not see')) {
    return l.panelSiteFolderPrivate;
  }
  return message == 'no such directory' || message == 'not a directory'
      ? l.panelSiteFolderMissing
      : l.panelSiteTargetInvalid;
}

/// Why the panel refused [site].
String panelSiteRefusal(
  AppLocalizations l,
  Object error, {
  required String server,
  required PanelSiteInput site,
}) => switch (error) {
  PanelException(code: 'conflict', field: 'port', :final message) =>
    _portConflict(l, message, site),
  PanelException(code: 'invalid', field: 'target', :final message)
      when site.kind == 'static' =>
    _folderIssue(l, message, server),
  PanelException(code: 'invalid', field: 'target', :final message)
      when message.contains("this site's own port") =>
    l.panelSiteTargetSelf,
  _ => panelErrorMessage(error),
};

/// The visits among a web server's log lines, by how each was answered.
({int opened, int moved, int missing, int failed}) countPanelSiteVisits(
  List<String> log,
) {
  final visit = RegExp(r'" ([2-5])\d\d (?:\d+|-)(?: |$)');
  final counts = [0, 0, 0, 0];
  for (final line in log) {
    final kind = visit.firstMatch(line)?[1];
    if (kind != null) {
      counts[int.parse(kind) - 2]++;
    }
  }
  return (
    opened: counts[0],
    moved: counts[1],
    missing: counts[2],
    failed: counts[3],
  );
}
