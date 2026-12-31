import 'package:fl_clash/common/browser_fingerprint.dart';
import 'package:fl_clash/common/exposure_probe.dart';
import 'package:fl_clash/common/fingerprint_marks.dart';
import 'package:fl_clash/common/host_diagnostics.dart';
import 'package:fl_clash/common/icu.dart';
import 'package:fl_clash/common/privacy_settings.dart';
import 'package:fl_clash/common/root_certificates.dart';
import 'package:fl_clash/common/system_identity.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart';

enum CheckVerdict {
  /// Nothing to hold the value against.
  neutral,
  good,

  /// Tells a story that does not fit the exit, or is odd in itself.
  notice,

  /// Shows where this machine really is, that a program drives it, or hands
  /// on what is typed.
  risk,
}

enum FingerprintGroup {
  exit,
  exposure,
  system,
  privacy,
  software,
  network,
  security,
  browser,
}

enum FingerprintCheck {
  exitAddress(FingerprintGroup.exit),
  exitCountry(FingerprintGroup.exit),
  exitOperator(FingerprintGroup.exit),
  exitType(FingerprintGroup.exit),
  exitReputation(FingerprintGroup.exit),
  directV4(FingerprintGroup.exposure),
  directV6(FingerprintGroup.exposure),
  resolver(FingerprintGroup.exposure),
  timeZone(FingerprintGroup.system),
  language(FingerprintGroup.system),
  region(FingerprintGroup.system),
  browser(FingerprintGroup.system),
  systemVersion(FingerprintGroup.system),
  salesCountry(FingerprintGroup.system),
  location(FingerprintGroup.privacy),
  computerName(FingerprintGroup.privacy),
  inputMethod(FingerprintGroup.privacy),
  adTracking(FingerprintGroup.privacy),
  rootCertificates(FingerprintGroup.privacy),
  software(FingerprintGroup.software),
  hostsFile(FingerprintGroup.network),
  listeningPorts(FingerprintGroup.network),
  proxyEnv(FingerprintGroup.network),
  adapterDns(FingerprintGroup.network),
  ntp(FingerprintGroup.network),
  remoteAccess(FingerprintGroup.network),
  windowsSecurity(FingerprintGroup.security),
  windowsLicense(FingerprintGroup.security),
  windowsDevInsider(FingerprintGroup.security),
  securitySoftware(FingerprintGroup.security),
  accountSession(FingerprintGroup.security),
  hardwareProfile(FingerprintGroup.security),
  browserAddress(FingerprintGroup.browser),
  webRtc(FingerprintGroup.browser),
  browserResolver(FingerprintGroup.browser),
  browserTimeZone(FingerprintGroup.browser),
  browserLanguage(FingerprintGroup.browser),
  browserInterface(FingerprintGroup.browser),
  userAgent(FingerprintGroup.browser),
  automation(FingerprintGroup.browser),
  gpu(FingerprintGroup.browser),
  screen(FingerprintGroup.browser),
  hardware(FingerprintGroup.browser),
  canvas(FingerprintGroup.browser),
  audio(FingerprintGroup.browser),
  fonts(FingerprintGroup.browser);

  const FingerprintCheck(this.group);

  final FingerprintGroup group;
}

@immutable
class FingerprintItem {
  const FingerprintItem({
    required this.check,
    this.fit = CheckVerdict.neutral,
    this.value,
    this.country,
    this.marks = const {},
    this.software,
  });

  final FingerprintCheck check;

  /// How it holds up against the exit or the persona.
  final CheckVerdict fit;

  /// Null when the check found nothing to show, which can be the good answer.
  final String? value;

  /// Where the value points to, when it takes more than the value to tell.
  final String? country;
  final Set<FingerprintMark> marks;

  /// The program it is about; each one found is an item of its own.
  final HostSoftware? software;

  CheckVerdict get verdict =>
      marks.isEmpty || fit == CheckVerdict.risk ? fit : CheckVerdict.notice;
}

/// Where the proxied traffic comes out, as far as it is known yet.
typedef FingerprintExit = ({
  IpInfo info,
  IpQuality? quality,
  IpLocation? location,
});

/// What everything is held against: the exit's country, or a persona.
class FingerprintExpectation {
  const FingerprintExpectation({
    required this.countryCode,
    this.timeZone,
    this.countryTimeZones = const [],
    this.language,
    this.isPersona = false,
    required this.offsetOf,
  });

  factory FingerprintExpectation.of(FingerprintExit exit, {Icu? icu}) {
    final country = exit.info.countryCode.toUpperCase();
    return FingerprintExpectation(
      countryCode: country,
      timeZone: exit.location?.timeZone,
      countryTimeZones: icu?.timeZonesOf(country) ?? const [],
      language: icu?.languageOf(country),
      offsetOf: (zone, at) => icu?.offsetOf(zone, at),
    );
  }

  factory FingerprintExpectation.ofPersona(
    FingerprintPersona persona, {
    Icu? icu,
  }) => FingerprintExpectation(
    countryCode: persona.countryCode,
    timeZone: persona.timeZone,
    language: persona.language,
    isPersona: true,
    offsetOf: (zone, at) => icu?.offsetOf(zone, at),
  );

  final String countryCode;
  final String? timeZone;
  final List<String> countryTimeZones;
  final String? language;

  /// Asked for by the person, so the exit too can be the one that is off.
  final bool isPersona;
  final Duration? Function(String zone, DateTime at) offsetOf;

  /// The zone to move this machine to; null when the country alone leaves
  /// several to pick from.
  String? get suggestedTimeZone =>
      timeZone ??
      (countryTimeZones.length == 1 ? countryTimeZones.single : null);

  /// Sites compare clocks, not names, so Vancouver passes for Los Angeles. A
  /// persona takes the zone itself: Seoul's clock is not enough for Tokyo.
  CheckVerdict timeZoneVerdict(String? zone) {
    final expected = timeZone == null ? countryTimeZones : [timeZone!];
    if (zone == null || expected.isEmpty) return CheckVerdict.neutral;
    return expected.any(
          (other) => isPersona ? zone == other : _sameClock(zone, other),
        )
        ? CheckVerdict.good
        : CheckVerdict.notice;
  }

  bool _sameClock(String a, String b) {
    if (a == b) return true;
    final year = DateTime.now().year;
    return [DateTime.utc(year), DateTime.utc(year, 7)].every((at) {
      final offset = offsetOf(a, at);
      return offset != null && offset == offsetOf(b, at);
    });
  }

  /// A certificate a school or a company left ties the person to its country.
  CheckVerdict rootVerdict(RootCertificate root) => switch (root.home) {
    null => CheckVerdict.neutral,
    final home when home == countryCode => CheckVerdict.good,
    _ => CheckVerdict.notice,
  };

  /// English is at home everywhere, unless its region names another country or
  /// the persona reads something else.
  CheckVerdict languageVerdict(String? tag) {
    final expected = language;
    if (tag == null || expected == null) return CheckVerdict.neutral;
    final parts = splitLanguageTag(tag);
    final wanted = splitLanguageTag(expected);
    final fits =
        (parts.language == wanted.language ||
            (parts.language == 'en' && !isPersona)) &&
        (parts.script == null ||
            wanted.script == null ||
            parts.script == wanted.script) &&
        (parts.region == null || parts.region == countryCode);
    return fits ? CheckVerdict.good : CheckVerdict.notice;
  }

  /// An address on the other coast gives the persona away as well.
  CheckVerdict exitVerdict(FingerprintExit exit) {
    if (!isPersona) return CheckVerdict.neutral;
    final zone = exit.location?.timeZone;
    final expected = timeZone;
    return exit.info.countryCode.toUpperCase() == countryCode &&
            (zone == null || expected == null || _sameClock(zone, expected))
        ? CheckVerdict.good
        : CheckVerdict.notice;
  }

  CheckVerdict regionVerdict(String? locale) {
    final region = locale == null ? null : splitLanguageTag(locale).region;
    if (region == null) return CheckVerdict.neutral;
    return region == countryCode ? CheckVerdict.good : CheckVerdict.notice;
  }
}

final _browserNames = [
  ('Edge', RegExp(r'Edg/(\d+)')),
  ('Opera', RegExp(r'OPR/(\d+)')),
  ('Firefox', RegExp(r'Firefox/(\d+)')),
  ('Chrome', RegExp(r'Chrome/(\d+)')),
  ('Safari', RegExp(r'Version/(\d+)[\d.]* Safari/')),
];

/// `Chrome 143 · macOS`; the whole string where it names no browser known here.
String describeUserAgent(String userAgent) {
  for (final (name, pattern) in _browserNames) {
    if (pattern.firstMatch(userAgent)?[1] case final version?) {
      final system = userAgent.contains('Mac OS X')
          ? 'macOS'
          : userAgent.contains('Windows NT')
          ? 'Windows'
          : userAgent.contains('Linux')
          ? 'Linux'
          : null;
      return ['$name $version', ?system].join(' · ');
    }
  }
  return userAgent;
}

/// `Apple M5` out of
/// `ANGLE (Apple, ANGLE Metal Renderer: Apple M5, Unspecified Version)`, which
/// Firefox cuts to `ANGLE (Apple, ANGLE Metal Renderer: Apple M1), or similar`.
String describeGpu(String gpu) {
  final plain = gpu.replaceFirst(RegExp(r', or similar$'), '');
  final renderer = RegExp(
    r'^ANGLE \([^,]+, (.+?)(?:, [^,]+)?\)$',
  ).firstMatch(plain)?[1];
  return (renderer ?? plain)
      .replaceFirst(RegExp(r'^ANGLE Metal Renderer: '), '')
      .replaceFirst(RegExp(r' (\(0x|Direct3D).*$'), '');
}

/// Dart's `Version 26.5 (Build 25F84)` or `"Windows 11 Pro" 10.0 (Build 26100)`
/// by the name people know it.
String describeSystemVersion(String version) {
  if (RegExp(r'^Version (\S+)').firstMatch(version)?[1] case final number?) {
    return 'macOS $number';
  }
  final windows = RegExp(r'^"([^"]+)".*Build (\d+)').firstMatch(version);
  return windows == null ? version : '${windows[1]} (${windows[2]})';
}

/// How much a program gives away by being here, or by running.
CheckVerdict softwareVerdict(HostSoftware software) => switch (software.kind) {
  SoftwareKind.emulator ||
  SoftwareKind.multiAccount ||
  SoftwareKind.cloneTool ||
  SoftwareKind.macro ||
  SoftwareKind.cheat => CheckVerdict.risk,
  SoftwareKind.remoteControl =>
    software.isRunning && !software.isPhoneEdition
        ? CheckVerdict.risk
        : CheckVerdict.notice,
  SoftwareKind.virtualMachine ||
  SoftwareKind.proxy ||
  SoftwareKind.privateNetwork ||
  SoftwareKind.gameBooster ||
  SoftwareKind.workplaceAccess ||
  SoftwareKind.packetCapture => CheckVerdict.notice,
  SoftwareKind.devTool => CheckVerdict.neutral,
};

@immutable
class FingerprintReport {
  const FingerprintReport(this.items);

  /// Without an [expectation] the values still show, held against nothing.
  factory FingerprintReport.of({
    FingerprintExit? exit,
    FingerprintExpectation? expectation,
    SystemIdentity? identity,
    Exposure? exposure,
    BrowserFingerprint? browser,
    String? browserResolverCountry,
    HostDiagnostics? diagnostics,
    bool myntraLocalPortOpen = false,
    String? systemVersion,
    required bool isMacOS,
    DateTime? now,
  }) {
    final today = now ?? DateTime.now();
    final items = [
      if (exit != null) ..._exitItems(exit, expectation),
      if (exit != null && exposure != null) ..._exposureItems(exit, exposure),
      if (identity != null)
        ..._systemItems(identity, expectation, systemVersion, today),
      if (identity != null) ..._privacyItems(identity, expectation),
      if (diagnostics?.software case final software?)
        ..._softwareItems(software),
      ..._networkItems(
        diagnostics,
        exposure?.clockSkew,
        myntraLocalPortOpen: myntraLocalPortOpen,
      ),
      if (diagnostics != null) ..._securityItems(diagnostics),
      if (browser != null)
        ..._browserItems(
          browser,
          exit,
          expectation,
          browserResolverCountry,
          today,
          isMacOS: isMacOS,
        ),
    ];
    // Only somebody who asked to look Chinese is not given away by it.
    final asked =
        expectation != null &&
        expectation.isPersona &&
        expectation.countryCode == _china;
    return FingerprintReport([
      for (final item in items)
        asked && item.marks.contains(FingerprintMark.china)
            ? FingerprintItem(
                check: item.check,
                fit: item.fit,
                value: item.value,
                country: item.country,
                marks: item.marks.difference(const {FingerprintMark.china}),
              )
            : item,
    ]);
  }

  static const _china = 'CN';

  static Set<FingerprintMark> _marks({
    bool china = false,
    bool outdated = false,
    bool altered = false,
    bool named = false,
    bool online = false,
    bool intercepting = false,
    bool intercepted = false,
    bool vouching = false,
    bool visited = false,
  }) => {
    if (china) FingerprintMark.china,
    if (outdated) FingerprintMark.outdated,
    if (altered) FingerprintMark.altered,
    if (named) FingerprintMark.named,
    if (online) FingerprintMark.online,
    if (intercepting) FingerprintMark.intercepting,
    if (intercepted) FingerprintMark.intercepted,
    if (vouching) FingerprintMark.vouching,
    if (visited) FingerprintMark.visited,
  };

  final List<FingerprintItem> items;

  Iterable<FingerprintItem> of(FingerprintGroup group) =>
      items.where((item) => item.check.group == group);

  int count(CheckVerdict verdict) =>
      items.where((item) => item.verdict == verdict).length;

  CheckVerdict verdictOf(FingerprintCheck check) =>
      items.where((item) => item.check == check).firstOrNull?.verdict ??
      CheckVerdict.neutral;

  static List<FingerprintItem> _exitItems(
    FingerprintExit exit,
    FingerprintExpectation? expectation,
  ) {
    final quality = exit.quality;
    return [
      FingerprintItem(check: FingerprintCheck.exitAddress, value: exit.info.ip),
      FingerprintItem(
        check: FingerprintCheck.exitCountry,
        fit: expectation?.exitVerdict(exit) ?? CheckVerdict.neutral,
        value: [
          exit.info.countryCode.toUpperCase(),
          ?exit.location?.timeZone,
        ].join(' · '),
        marks: _marks(china: exit.info.countryCode.toUpperCase() == _china),
      ),
      FingerprintItem(
        check: FingerprintCheck.exitOperator,
        value: quality?.organization,
        marks: _marks(china: isChineseOperator(quality?.organization)),
      ),
      FingerprintItem(
        check: FingerprintCheck.exitType,
        fit: switch (quality?.type) {
          null => CheckVerdict.neutral,
          IpType.hosting => CheckVerdict.notice,
          _ => CheckVerdict.good,
        },
        value: quality?.type.name,
      ),
      FingerprintItem(
        check: FingerprintCheck.exitReputation,
        fit: switch (quality) {
          null => CheckVerdict.neutral,
          IpQuality(isTor: true) ||
          IpQuality(isAbuser: true) => CheckVerdict.risk,
          IpQuality(isProxy: true) ||
          IpQuality(isVpn: true) => CheckVerdict.notice,
          _ => CheckVerdict.good,
        },
        value: null,
      ),
    ];
  }

  static List<FingerprintItem> _exposureItems(
    FingerprintExit exit,
    Exposure exposure,
  ) {
    CheckVerdict addressVerdict(ExposedAddress address) {
      final direct = address.direct;
      if (direct == null) {
        return address == exposure.v4 && address.proxied == null
            ? CheckVerdict.neutral
            : CheckVerdict.good;
      }
      return direct == address.proxied || direct == exit.info.ip
          ? CheckVerdict.good
          : CheckVerdict.risk;
    }

    return [
      FingerprintItem(
        check: FingerprintCheck.directV4,
        fit: addressVerdict(exposure.v4),
        value: exposure.v4.direct,
      ),
      FingerprintItem(
        check: FingerprintCheck.directV6,
        fit: exposure.v6.direct == null
            ? CheckVerdict.good
            : addressVerdict(exposure.v6),
        value: exposure.v6.direct,
      ),
      _resolverItem(
        FingerprintCheck.resolver,
        exit,
        exposure.resolver,
        exposure.resolverCountry,
      ),
    ];
  }

  static FingerprintItem _resolverItem(
    FingerprintCheck check,
    FingerprintExit? exit,
    String? resolver,
    String? country,
  ) => FingerprintItem(
    check: check,
    fit: exit == null || country == null
        ? CheckVerdict.neutral
        : country.toUpperCase() == exit.info.countryCode.toUpperCase()
        ? CheckVerdict.good
        : CheckVerdict.risk,
    value: resolver == null
        ? null
        : country == null
        ? resolver
        : '$resolver · $country',
    marks: _marks(china: country?.toUpperCase() == _china),
  );

  static List<FingerprintItem> _systemItems(
    SystemIdentity identity,
    FingerprintExpectation? expectation,
    String? systemVersion,
    DateTime now,
  ) {
    final languages = identity.languages;
    return [
      FingerprintItem(
        check: FingerprintCheck.timeZone,
        fit:
            expectation?.timeZoneVerdict(identity.timeZone) ??
            CheckVerdict.neutral,
        value: identity.timeZone,
        marks: _marks(china: isChineseTimeZone(identity.timeZone)),
      ),
      FingerprintItem(
        check: FingerprintCheck.language,
        fit:
            expectation?.languageVerdict(languages.firstOrNull) ??
            CheckVerdict.neutral,
        value: languages.isEmpty ? null : languages.join(', '),
        marks: _marks(china: languages.any(isChineseLocale)),
      ),
      FingerprintItem(
        check: FingerprintCheck.region,
        fit:
            expectation?.regionVerdict(identity.region) ?? CheckVerdict.neutral,
        value: identity.region,
        marks: _marks(china: isChineseLocale(identity.region)),
      ),
      FingerprintItem(
        check: FingerprintCheck.browser,
        value: identity.browser?.name,
        marks: _marks(china: isChineseBrowser(identity.browser)),
      ),
      FingerprintItem(
        check: FingerprintCheck.systemVersion,
        value: systemVersion == null
            ? null
            : describeSystemVersion(systemVersion),
        marks: _marks(
          outdated:
              systemVersion != null && isOutdatedSystem(systemVersion, now),
        ),
      ),
      if (identity.salesCountry case final country?)
        FingerprintItem(
          check: FingerprintCheck.salesCountry,
          value: country,
          marks: _marks(china: country == _china),
        ),
    ];
  }

  static List<FingerprintItem> _privacyItems(
    SystemIdentity identity,
    FingerprintExpectation? expectation,
  ) {
    bool isChinese(InputMethod method) => isChineseLocale(method.language);
    FingerprintItem toggle(FingerprintCheck check, bool isOn) =>
        FingerprintItem(
          check: check,
          fit: isOn ? CheckVerdict.notice : CheckVerdict.good,
        );
    return [
      if (identity.isLocationOn case final isOn?)
        toggle(FingerprintCheck.location, isOn),
      if (identity.computerName case final name?)
        FingerprintItem(
          check: FingerprintCheck.computerName,
          fit: CheckVerdict.good,
          value: name,
          marks: _marks(
            china: isChineseComputerName(name),
            named: isNamedAfter(name, identity.ownerNames),
          ),
        ),
      if (identity.inputMethods case final methods?)
        FingerprintItem(
          check: FingerprintCheck.inputMethod,
          fit: methods.any(isOnlineInputMethod)
              ? CheckVerdict.risk
              : CheckVerdict.good,
          value: methods.isEmpty
              ? null
              : {
                  for (final method in [
                    ...methods.where(isOnlineInputMethod),
                    ...methods.where(isChinese),
                    ...methods,
                  ])
                    method.name,
                }.join('\n'),
          marks: _marks(
            china: methods.any(isChinese),
            online: methods.any(isOnlineInputMethod),
          ),
        ),
      if (identity.hasPersonalizedAds case final isOn?)
        toggle(FingerprintCheck.adTracking, isOn),
      if (identity.rootCertificates case final roots?)
        _rootsItem(roots, expectation, [
          for (final browser in identity.browsers)
            if (isAcademicChannelBrowser(browser.name)) browser.name,
        ]),
    ];
  }

  static FingerprintItem _rootsItem(
    List<RootCertificate> roots,
    FingerprintExpectation? expectation,
    List<String> channelBrowsers,
  ) {
    final fits = [
      for (final root in roots)
        expectation?.rootVerdict(root) ?? CheckVerdict.neutral,
    ];
    final stray = fits.indexOf(CheckVerdict.notice);
    final homes = roots.map((root) => root.home).nonNulls.toSet();
    final isOpen = roots.any(isAcademicChannelRoot);
    final names = [...channelBrowsers, for (final root in roots) root.name];
    return FingerprintItem(
      check: FingerprintCheck.rootCertificates,
      fit: isOpen || channelBrowsers.isNotEmpty
          ? CheckVerdict.risk
          : stray != -1
          ? CheckVerdict.notice
          : CheckVerdict.good,
      value: names.isEmpty ? null : names.join('\n'),
      country: stray != -1
          ? roots[stray].home
          : homes.length == 1
          ? homes.single
          : null,
      marks: _marks(
        china: homes.contains(_china),
        intercepting: isOpen,
        intercepted: channelBrowsers.isNotEmpty,
        vouching: roots.any(
          (root) => root.isForWeb && !isAcademicChannelRoot(root),
        ),
        visited: roots.any((root) => !root.isForWeb),
      ),
    );
  }

  static List<FingerprintItem> _softwareItems(List<HostSoftware> software) {
    if (software.isEmpty) {
      return const [
        FingerprintItem(
          check: FingerprintCheck.software,
          fit: CheckVerdict.good,
        ),
      ];
    }
    final items = [
      for (final program in software)
        FingerprintItem(
          check: FingerprintCheck.software,
          fit: softwareVerdict(program),
          value: program.name,
          software: program,
        ),
    ];
    return [
      for (final verdict in const [
        CheckVerdict.risk,
        CheckVerdict.notice,
        CheckVerdict.neutral,
      ])
        ...items.where((item) => item.fit == verdict),
    ];
  }

  static List<FingerprintItem> _networkItems(
    HostDiagnostics? diagnostics,
    Duration? skew, {
    required bool myntraLocalPortOpen,
  }) {
    final skewed = isClockSkewed(skew);
    if (diagnostics == null) {
      return [
        if (skewed)
          FingerprintItem(
            check: FingerprintCheck.ntp,
            fit: CheckVerdict.notice,
            value: 'skew:${skew!.inSeconds}',
          ),
      ];
    }
    final isWindowsNetwork = diagnostics.hasWindowsNetwork;
    final hasAutomationPort = diagnostics.listeningPorts.any(
      (port) => port.category == ListeningPortCategory.debugAutomation,
    );
    final portLines = [
      for (final port in diagnostics.listeningPorts)
        port.processName == null
            ? '${port.address}:${port.port}'
            : '${port.address}:${port.port} (${port.processName})',
    ];
    final orderedEnv = [
      ...diagnostics.envFlags.where((flag) => flag.isHighRisk),
      ...diagnostics.envFlags.where((flag) => !flag.isHighRisk),
    ];
    final envLines = [
      for (final flag in orderedEnv)
        flag.redactedPreview.isEmpty
            ? '${flag.name} [${flag.scope.name}]'
            : '${flag.name} [${flag.scope.name}] = ${flag.redactedPreview}',
    ];
    final adapterLines = [
      for (final dns in diagnostics.chineseDnsServers)
        '${dns.adapter}: ${dns.servers.join(', ')}',
      ...diagnostics.extraVirtualAdapters,
    ];
    final ntp = diagnostics.ntp;
    final ntpLines = [
      ?ntp?.displayServer,
      if (skewed) 'skew:${skew!.inSeconds}',
    ];
    final remote = diagnostics.remoteAccess;
    final remoteLines = remote == null
        ? const <String>[]
        : [
            if (remote.isRemoteSession) 'remote_session',
            if (remote.rdpEnabled == true) 'RDP',
            if (remote.screenSharing == true) 'screen_sharing',
            if (remote.sshdRunning == true) 'OpenSSH (sshd)',
            if (remote.domainJoin == DomainJoinStatus.activeDirectory)
              'Active Directory',
            if (remote.domainJoin == DomainJoinStatus.entraId) 'Entra ID',
            if (remote.domainJoin == DomainJoinStatus.hybrid)
              'Active Directory · Entra ID',
          ];
    return [
      FingerprintItem(
        check: FingerprintCheck.hostsFile,
        fit: diagnostics.hostsOverrides.isEmpty
            ? CheckVerdict.good
            : CheckVerdict.risk,
        value: diagnostics.hostsOverrides.isEmpty
            ? null
            : [
                for (final entry in diagnostics.hostsOverrides)
                  '${entry.domain} → ${entry.ip} (L${entry.line})',
              ].join('\n'),
      ),
      if (isWindowsNetwork || diagnostics.listeningPorts.isNotEmpty)
        FingerprintItem(
          check: FingerprintCheck.listeningPorts,
          fit: hasAutomationPort || (isWindowsNetwork && myntraLocalPortOpen)
              ? CheckVerdict.risk
              : diagnostics.listeningPorts.isNotEmpty
              ? CheckVerdict.notice
              : CheckVerdict.good,
          value: portLines.isEmpty ? null : portLines.join('\n'),
        ),
      FingerprintItem(
        check: FingerprintCheck.proxyEnv,
        fit: diagnostics.envFlags.any((flag) => flag.isHighRisk)
            ? CheckVerdict.risk
            : diagnostics.envFlags.isNotEmpty
            ? CheckVerdict.notice
            : CheckVerdict.good,
        value: envLines.isEmpty ? null : envLines.join('\n'),
      ),
      if (isWindowsNetwork ||
          diagnostics.chineseDnsServers.isNotEmpty ||
          diagnostics.extraVirtualAdapters.isNotEmpty)
        FingerprintItem(
          check: FingerprintCheck.adapterDns,
          fit: diagnostics.extraVirtualAdapters.isNotEmpty
              ? CheckVerdict.notice
              : CheckVerdict.good,
          value: adapterLines.isEmpty ? null : adapterLines.join('\n'),
          marks: _marks(china: diagnostics.chineseDnsServers.isNotEmpty),
        ),
      if (ntp != null || skewed)
        FingerprintItem(
          check: FingerprintCheck.ntp,
          fit: (ntp?.isStoppedOrNoSync ?? false) || skewed
              ? CheckVerdict.notice
              : CheckVerdict.good,
          value: ntpLines.isEmpty ? null : ntpLines.join('\n'),
          marks: _marks(china: ntp?.isChineseNtp ?? false),
        ),
      if (remote != null)
        FingerprintItem(
          check: FingerprintCheck.remoteAccess,
          fit: remote.isRemoteSession
              ? CheckVerdict.risk
              : remote.rdpEnabled == true ||
                    remote.screenSharing == true ||
                    remote.sshdRunning == true ||
                    remote.isDomainJoined
              ? CheckVerdict.notice
              : CheckVerdict.good,
          value: remoteLines.isEmpty ? null : remoteLines.join('\n'),
        ),
    ];
  }

  static List<FingerprintItem> _securityItems(HostDiagnostics diagnostics) {
    final security = diagnostics.security;
    final hardware = diagnostics.hardware;
    return [
      if (security != null) ..._windowsSecurityItems(security),
      if (hardware != null) _hardwareProfileItem(hardware),
    ];
  }

  static List<FingerprintItem> _windowsSecurityItems(
    WindowsSecurityPosture security,
  ) {
    final secLines = [
      if (security.testSigning) 'test_signing',
      if (security.kernelDebug) 'kernel_debug',
      if (security.codeIntegrityEnabled == false) 'code_integrity_off',
      if (security.secureBoot == false) 'secure_boot_off',
      if (security.defenderRunning == false) 'defender_off',
      if (security.defenderRtpEnabled == false) 'defender_rtp_off',
      if (security.defenderTamperEnabled == false) 'defender_tamper_off',
      if (security.hasStaleDefenderSignatures)
        'defender_sig_stale:${security.defenderSigAgeDays}',
    ];
    final kmsHost = security.kmsHost?.trim();
    final hasKms =
        security.isLocalKms || (kmsHost != null && kmsHost.isNotEmpty);
    final licenseLines = [
      if (hasKms)
        'kms:${kmsHost == null || kmsHost.isEmpty ? 'localhost' : kmsHost}',
      if (security.isGenuine == false) 'unactivated',
    ];
    final insiderRing = security.insiderRing?.trim();
    final hasInsider = insiderRing != null && insiderRing.isNotEmpty;
    final devLines = [
      if (security.developerMode == true) 'dev_mode',
      if (hasInsider) 'insider:$insiderRing',
    ];
    final hasHooks = security.injectedHooks.isNotEmpty;
    final hasChineseAv = security.thirdPartyAv.any((suite) => suite.isChinese);
    final hasNonChineseAv = security.thirdPartyAv.any(
      (suite) => !suite.isChinese,
    );
    final softwareLines = [
      ...security.injectedHooks,
      for (final suite in security.thirdPartyAv.where((s) => s.isChinese))
        suite.name,
      for (final suite in security.thirdPartyAv.where((s) => !s.isChinese))
        suite.name,
    ];
    final accountLines = [
      if (security.isBuiltinAdmin) 'builtin_admin',
      if (security.uacDisabled) 'uac_disabled',
      if (security.hasCjkUsername && security.username != null)
        'user:${security.username}',
    ];
    return [
      FingerprintItem(
        check: FingerprintCheck.windowsSecurity,
        fit: security.hasCriticalIntegrityRisk
            ? CheckVerdict.risk
            : security.hasSecurityWarning
            ? CheckVerdict.notice
            : CheckVerdict.good,
        value: secLines.isEmpty ? null : secLines.join('\n'),
      ),
      FingerprintItem(
        check: FingerprintCheck.windowsLicense,
        fit: hasKms || security.isGenuine == false
            ? CheckVerdict.notice
            : CheckVerdict.good,
        value: licenseLines.isEmpty ? null : licenseLines.join('\n'),
      ),
      FingerprintItem(
        check: FingerprintCheck.windowsDevInsider,
        fit: security.developerMode == true || hasInsider
            ? CheckVerdict.notice
            : CheckVerdict.good,
        value: devLines.isEmpty ? null : devLines.join('\n'),
      ),
      FingerprintItem(
        check: FingerprintCheck.securitySoftware,
        fit: hasHooks
            ? CheckVerdict.risk
            : hasNonChineseAv
            ? CheckVerdict.notice
            : CheckVerdict.good,
        value: softwareLines.isEmpty ? null : softwareLines.join('\n'),
        marks: _marks(china: hasChineseAv),
      ),
      FingerprintItem(
        check: FingerprintCheck.accountSession,
        fit: security.isBuiltinAdmin || security.uacDisabled
            ? CheckVerdict.notice
            : CheckVerdict.good,
        value: accountLines.isEmpty ? null : accountLines.join('\n'),
        marks: _marks(china: security.hasCjkUsername),
      ),
    ];
  }

  static FingerprintItem _hardwareProfileItem(WindowsHardwarePosture hardware) {
    final hasVm = hardware.vmIndicators.isNotEmpty;
    final tpmBad = hardware.isTpmMissingOrOld;
    final virtualDisplay = hardware.hasVirtualOrNoDisplay;
    final lines = [
      if (hasVm) 'vm:${hardware.vmIndicators.join(', ')}',
      if (tpmBad) 'tpm_missing',
      if (virtualDisplay) 'virtual_display',
      if (hardware.uptimeHours > 0) 'uptime:${hardware.uptimeHours}',
      if (hardware.hasBattery case final battery?)
        battery ? 'power:battery' : 'power:ac',
    ];
    return FingerprintItem(
      check: FingerprintCheck.hardwareProfile,
      fit: hasVm || tpmBad || virtualDisplay
          ? CheckVerdict.notice
          : CheckVerdict.good,
      value: lines.isEmpty ? null : lines.join('\n'),
    );
  }

  static final _virtualGpu = RegExp(
    'swiftshader|llvmpipe|basic render|vmware|virtualbox|parallels|virtio|'
    'paravirtual',
    caseSensitive: false,
  );

  static List<FingerprintItem> _browserItems(
    BrowserFingerprint browser,
    FingerprintExit? exit,
    FingerprintExpectation? expectation,
    String? resolverCountry,
    DateTime now, {
    required bool isMacOS,
  }) {
    final known = {?browser.v4, ?browser.v6, ?exit?.info.ip};
    final leaked = [
      for (final address in browser.webRtc)
        if (!known.contains(address)) address,
    ];
    final language = browser.languages.firstOrNull;
    final address = browser.v4 ?? browser.v6;
    final gpu = browser.gpu;
    final agent = browser.userAgent;
    final hardware = [
      if (browser.cores case final cores?) '$cores',
      if (browser.memory case final memory?) '$memory GB',
    ];
    bool isOdd(BrowserQuirk quirk) => browser.quirks.contains(quirk);
    CheckVerdict seen(Object? value) =>
        value == null ? CheckVerdict.neutral : CheckVerdict.good;
    final namesSystem =
        agent != null &&
        agent.contains(isMacOS ? 'Mac OS X' : 'Windows NT') &&
        (browser.platform?.toLowerCase().startsWith(isMacOS ? 'mac' : 'win') ??
            true);
    final ownFonts = agent == null
        ? null
        : agent.contains('Mac OS X')
        ? browser.macFonts
        : agent.contains('Windows NT')
        ? browser.windowsFonts
        : null;
    return [
      FingerprintItem(
        check: FingerprintCheck.browserAddress,
        fit: exit == null || browser.v4 == null
            ? CheckVerdict.neutral
            : browser.v4 == exit.info.ip
            ? CheckVerdict.good
            : CheckVerdict.notice,
        value: address,
      ),
      FingerprintItem(
        check: FingerprintCheck.webRtc,
        fit: known.isEmpty
            ? CheckVerdict.neutral
            : leaked.isEmpty
            ? CheckVerdict.good
            : CheckVerdict.risk,
        value: leaked.isEmpty ? null : leaked.join('\n'),
      ),
      _resolverItem(
        FingerprintCheck.browserResolver,
        exit,
        browser.resolver,
        resolverCountry,
      ),
      FingerprintItem(
        check: FingerprintCheck.browserTimeZone,
        fit:
            expectation?.timeZoneVerdict(browser.timeZone) ??
            CheckVerdict.neutral,
        value: browser.timeZone,
        marks: _marks(
          china: isChineseTimeZone(browser.timeZone),
          altered: isOdd(BrowserQuirk.timeZone),
        ),
      ),
      FingerprintItem(
        check: FingerprintCheck.browserLanguage,
        fit: expectation?.languageVerdict(language) ?? CheckVerdict.neutral,
        value: browser.languages.isEmpty ? null : browser.languages.join(', '),
        marks: _marks(
          china: browser.languages.any(isChineseLocale),
          altered: isOdd(BrowserQuirk.language),
        ),
      ),
      if (browser.interfaceLanguage case final tag?)
        FingerprintItem(
          check: FingerprintCheck.browserInterface,
          fit: expectation?.languageVerdict(tag) ?? CheckVerdict.neutral,
          value: tag,
          marks: _marks(china: isChineseLocale(tag)),
        ),
      FingerprintItem(
        check: FingerprintCheck.userAgent,
        fit: agent == null
            ? CheckVerdict.neutral
            : namesSystem
            ? CheckVerdict.good
            : CheckVerdict.notice,
        value: agent == null ? null : describeUserAgent(agent),
        marks: _marks(
          china: isChineseUserAgent(agent),
          outdated: isOutdatedBrowser(agent, now),
          altered: isOdd(BrowserQuirk.userAgent),
        ),
      ),
      FingerprintItem(
        check: FingerprintCheck.automation,
        fit: browser.automated || isOdd(BrowserQuirk.automation)
            ? CheckVerdict.risk
            : CheckVerdict.good,
        value: null,
      ),
      FingerprintItem(
        check: FingerprintCheck.gpu,
        fit: gpu == null
            ? CheckVerdict.neutral
            : _virtualGpu.hasMatch(gpu)
            ? CheckVerdict.notice
            : CheckVerdict.good,
        value: gpu,
        marks: _marks(
          altered:
              isOdd(BrowserQuirk.gpu) ||
              (gpu?.contains(RegExp(isMacOS ? 'Direct3D' : 'Apple|Metal')) ??
                  false),
        ),
      ),
      FingerprintItem(
        check: FingerprintCheck.screen,
        fit: seen(browser.screen),
        value: browser.screen,
        marks: _marks(altered: isOdd(BrowserQuirk.screen)),
      ),
      FingerprintItem(
        check: FingerprintCheck.hardware,
        fit: seen(hardware.firstOrNull),
        value: hardware.isEmpty ? null : hardware.join(' · '),
        marks: _marks(
          altered: isOdd(BrowserQuirk.hardware) || browser.cores == 1,
        ),
      ),
      FingerprintItem(
        check: FingerprintCheck.canvas,
        fit: seen(browser.canvas),
        value: browser.canvas,
        marks: _marks(altered: isOdd(BrowserQuirk.canvas)),
      ),
      FingerprintItem(
        check: FingerprintCheck.audio,
        fit: seen(browser.audio),
        value: browser.audio,
        marks: _marks(altered: isOdd(BrowserQuirk.audio)),
      ),
      FingerprintItem(
        check: FingerprintCheck.fonts,
        fit: seen(browser.fonts),
        value: browser.fonts?.toString(),
        marks: _marks(
          china: browser.chinaFonts > 1,
          altered: browser.fonts != null && ownFonts == 0,
        ),
      ),
    ];
  }
}
