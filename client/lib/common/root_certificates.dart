import 'package:fl_clash/common/world_map.dart';
import 'package:flutter/foundation.dart';

/// What sort of program adds certificates of this name. The same program is
/// used everywhere, so its maker's country tells nothing about the person.
enum RootMaker {
  adBlocker('adguard|adlock'),
  developer(
    'charles proxy|do_not_trust_fiddler|fiddler root|mitmproxy|proxyman|'
    'portswigger|http toolkit|mkcert|caddy local authority|^localhost\\b|'
    'reqable|surge generated|quantumult|shadowrocket',
  ),
  antivirus('kaspersky|eset ssl filter|avast|avg web|bitdefender|dr\\.?web'),
  workplace(
    'zscaler|netskope|goskope|cisco umbrella|fortinet|fortigate|palo alto networks|'
    'globalprotect|gateway ca - cloudflare|cloudflare for teams',
  );

  const RootMaker(this._names);

  final String _names;

  static RootMaker? of(String text) => values
      .where(
        (maker) => RegExp(maker._names, caseSensitive: false).hasMatch(text),
      )
      .firstOrNull;
}

/// A certificate somebody added to this computer as trusted.
@immutable
class RootCertificate {
  const RootCertificate({
    required this.id,
    required this.name,
    required this.isForWeb,
    required this.isShared,
    this.organization,
    this.countryCode,
    this.until,
  });

  /// What its store finds it by.
  final String id;
  final String name;

  /// Whether it can vouch for a website, rather than a Wi-Fi network alone.
  final bool isForWeb;

  /// Whether it counts for every account.
  final bool isShared;
  final String? organization;

  /// As it is written there, which can be anything.
  final String? countryCode;
  final DateTime? until;

  RootMaker? get maker => RootMaker.of(name);

  /// The country it ties the person to; null when it does not tell. Whoever
  /// signed it is no clue: a Korean school buys from a British company.
  String? get home {
    if (maker != null || organization == _unnamed) return null;
    final code = countryCode?.toUpperCase();
    if (code != null && countrySpot(code) != null) return code;
    return _countryOfDomain(name);
  }

  /// What `openssl` fills in, Australia with it, for whoever leaves it blank.
  static const _unnamed = 'Internet Widgits Pty Ltd';

  /// Those sold for what they spell.
  static const _worldwide = {
    'ai', 'cc', 'co', 'fm', 'gg', 'im', 'io', 'la', 'ly', 'me', 'sh', 'so', //
    'to', 'tv', 'vc', 'ws',
  };

  static String? _countryOfDomain(String name) {
    final domain = RegExp(
      r'^(?:\*\.)?(?:[a-z0-9-]+\.)+([a-z]{2})$',
      caseSensitive: false,
    ).firstMatch(name.trim())?.group(1)?.toLowerCase();
    if (domain == null || _worldwide.contains(domain)) return null;
    final code = domain == 'uk' ? 'GB' : domain.toUpperCase();
    return countrySpot(code) == null ? null : code;
  }

  @override
  bool operator ==(Object other) =>
      other is RootCertificate &&
      other.id == id &&
      other.name == name &&
      other.isForWeb == isForWeb &&
      other.isShared == isShared &&
      other.organization == organization &&
      other.countryCode == countryCode &&
      other.until == until;

  @override
  int get hashCode => Object.hash(id, isShared);

  @override
  String toString() =>
      'RootCertificate($name, $organization, $countryCode, $until, '
      'web: $isForWeb, shared: $isShared)';
}

List<RootCertificate>? rootCertificatesOf(Object? answer) => answer is! List
    ? null
    : [
        for (final entry in answer)
          if (entry case {
            'id': final String id,
            'name': final String name,
            'web': final bool isForWeb,
            'shared': final bool isShared,
          })
            RootCertificate(
              id: id,
              name: name,
              isForWeb: isForWeb,
              isShared: isShared,
              organization: _filled(entry['organization']),
              countryCode: _filled(entry['country']),
              until: DateTime.tryParse(_filled(entry['until']) ?? ''),
            ),
      ];

String? _filled(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

final _academicChannel = RegExp(
  r'^Scholar (?:Root CA|Service)\b',
  caseSensitive: false,
);

/// The proxy of scholar.edu.cn opens every page under these, which its browsers
/// carry and its `scholartools` adds to the system.
bool isAcademicChannelRoot(RootCertificate root) =>
    root.isForWeb && _academicChannel.hasMatch(root.name);

/// Its other browser is a build of Quark, which has nothing to tell it by.
bool isAcademicChannelBrowser(String name) =>
    const {'open浏览器', '学术浏览器'}.contains(name.replaceAll(' ', '').toLowerCase());
