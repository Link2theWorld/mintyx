import 'package:fl_clash/common/browser_fingerprint.dart';
import 'package:fl_clash/common/exposure_probe.dart';
import 'package:fl_clash/common/fingerprint_marks.dart';
import 'package:fl_clash/common/fingerprint_report.dart';
import 'package:fl_clash/common/host_diagnostics.dart';
import 'package:fl_clash/common/root_certificates.dart';
import 'package:fl_clash/common/system_identity.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

const _exitIp = '203.0.113.8';
const _ownIp = '198.51.100.4';

const FingerprintExit _seoul = (
  info: IpInfo(ip: _exitIp, countryCode: 'kr'),
  quality: null,
  location: (countryCode: 'KR', timeZone: 'Asia/Seoul'),
);

/// Winter and summer hours from UTC.
const _clocks = {
  'Asia/Seoul': (9, 9),
  'Asia/Tokyo': (9, 9),
  'America/Los_Angeles': (-8, -7),
  'America/Vancouver': (-8, -7),
  'America/Phoenix': (-7, -7),
  'America/Denver': (-7, -6),
};

Duration? _offsetOf(String zone, DateTime at) => switch (_clocks[zone]) {
  (final winter, final summer) => Duration(
    hours: at.month == 7 ? summer : winter,
  ),
  null => null,
};

FingerprintExpectation _expect(
  String country, {
  String? zone,
  List<String> zones = const [],
  String? language,
}) => FingerprintExpectation(
  countryCode: country,
  timeZone: zone,
  countryTimeZones: zones,
  language: language,
  offsetOf: _offsetOf,
);

FingerprintExit _exitOf(IpQuality? quality) =>
    (info: _seoul.info, quality: quality, location: _seoul.location);

IpQuality _quality({
  IpType type = IpType.residential,
  bool proxy = false,
  bool vpn = false,
  bool tor = false,
  bool abuser = false,
}) => IpQuality(
  ip: _exitIp,
  source: IpQualitySource.values.first,
  type: type,
  organization: 'Example',
  isProxy: proxy,
  isVpn: vpn,
  isTor: tor,
  isAbuser: abuser,
);

void main() {
  group('a time zone', () {
    test('fits by its clock, not by its name', () {
      final seoul = _expect('KR', zone: 'Asia/Seoul');
      final losAngeles = _expect('US', zone: 'America/Los_Angeles');

      expect(seoul.timeZoneVerdict('Asia/Tokyo'), CheckVerdict.good);
      expect(
        losAngeles.timeZoneVerdict('America/Vancouver'),
        CheckVerdict.good,
      );
      expect(losAngeles.timeZoneVerdict('Asia/Seoul'), CheckVerdict.notice);
      expect(losAngeles.timeZoneVerdict('Mars/Base'), CheckVerdict.notice);
    });

    test('that agrees for half the year only does not fit', () {
      expect(
        _expect(
          'US',
          zone: 'America/Phoenix',
        ).timeZoneVerdict('America/Denver'),
        CheckVerdict.notice,
      );
    });

    test('passes for any of the country until the exit names its own', () {
      final country = _expect(
        'US',
        zones: ['America/Denver', 'America/Los_Angeles'],
      );

      expect(country.timeZoneVerdict('America/Los_Angeles'), CheckVerdict.good);
      expect(country.suggestedTimeZone, isNull);
      expect(
        _expect('KR', zones: ['Asia/Seoul']).suggestedTimeZone,
        'Asia/Seoul',
      );
    });

    test('is not judged without anything to go by', () {
      expect(_expect('KR').timeZoneVerdict('Asia/Seoul'), CheckVerdict.neutral);
      expect(
        _expect('KR', zone: 'Asia/Seoul').timeZoneVerdict(null),
        CheckVerdict.neutral,
      );
    });
  });

  test('a language fits by its own country, and English anywhere', () {
    final korea = _expect('KR', language: 'ko-KR');
    final taiwan = _expect('TW', language: 'zh-Hant-TW');

    for (final tag in ['ko-KR', 'ko', 'en', 'en-KR']) {
      expect(korea.languageVerdict(tag), CheckVerdict.good, reason: tag);
    }
    for (final tag in ['en-US', 'zh-Hans-KR', 'ko-US']) {
      expect(korea.languageVerdict(tag), CheckVerdict.notice, reason: tag);
    }
    expect(taiwan.languageVerdict('zh-Hans'), CheckVerdict.notice);
    expect(taiwan.languageVerdict('zh-TW'), CheckVerdict.good);
    expect(korea.languageVerdict(null), CheckVerdict.neutral);
    expect(korea.regionVerdict('en-US'), CheckVerdict.notice);
    expect(korea.regionVerdict('en_KR'), CheckVerdict.good);
    expect(korea.regionVerdict('en'), CheckVerdict.neutral);
  });

  test('an exit is marked for what sites hold against it', () {
    (CheckVerdict, CheckVerdict) of(IpQuality? quality) {
      final report = FingerprintReport.of(
        exit: _exitOf(quality),
        isMacOS: true,
      );
      return (
        report.verdictOf(FingerprintCheck.exitType),
        report.verdictOf(FingerprintCheck.exitReputation),
      );
    }

    expect(of(null), (CheckVerdict.neutral, CheckVerdict.neutral));
    expect(of(_quality()), (CheckVerdict.good, CheckVerdict.good));
    expect(of(_quality(type: IpType.hosting, vpn: true)), (
      CheckVerdict.notice,
      CheckVerdict.notice,
    ));
    expect(of(_quality(proxy: true, abuser: true)).$2, CheckVerdict.risk);
    expect(of(_quality(tor: true)).$2, CheckVerdict.risk);
  });

  group('leaks', () {
    FingerprintReport of(Exposure exposure) =>
        FingerprintReport.of(exit: _seoul, exposure: exposure, isMacOS: true);
    const closed = (direct: null, proxied: null);

    test('an address other than the exit gives this machine away', () {
      final report = of(
        const Exposure(
          v4: (direct: _ownIp, proxied: _exitIp),
          v6: (direct: '2001:db8::4', proxied: null),
        ),
      );

      expect(report.count(CheckVerdict.risk), 2);
      expect(report.of(FingerprintGroup.exposure).first.value, _ownIp);
    });

    test('traffic that all leaves by the exit gives nothing away', () {
      for (final direct in [_exitIp, null]) {
        final report = of(
          Exposure(v4: (direct: direct, proxied: _exitIp), v6: closed),
        );
        expect(report.verdictOf(FingerprintCheck.directV4), CheckVerdict.good);
        expect(report.verdictOf(FingerprintCheck.directV6), CheckVerdict.good);
      }
    });

    test('no answer from either side proves nothing', () {
      expect(
        of(
          const Exposure(v4: closed, v6: closed),
        ).verdictOf(FingerprintCheck.directV4),
        CheckVerdict.neutral,
      );
    });

    test('a resolver is held to the country of the exit', () {
      CheckVerdict of(String? country) => FingerprintReport.of(
        exit: _seoul,
        exposure: Exposure(
          v4: closed,
          v6: closed,
          resolver: '198.51.100.53',
          resolverCountry: country,
        ),
        isMacOS: true,
      ).verdictOf(FingerprintCheck.resolver);

      expect(of('KR'), CheckVerdict.good);
      expect(of('US'), CheckVerdict.risk);
      expect(of(null), CheckVerdict.neutral);
    });
  });

  group('the browser', () {
    FingerprintReport of(BrowserFingerprint browser, {bool isMacOS = true}) =>
        FingerprintReport.of(
          exit: _seoul,
          expectation: _expect('KR', zone: 'Asia/Seoul', language: 'ko-KR'),
          browser: browser,
          isMacOS: isMacOS,
          now: DateTime.utc(2026),
        );

    test('that fits the exit has nothing marked', () {
      final report = of(
        const BrowserFingerprint(
          userAgent:
              'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
              'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 '
              'Safari/537.36',
          languages: ['ko-KR', 'en'],
          timeZone: 'Asia/Seoul',
          gpu: 'Apple M4',
          v4: _exitIp,
          webRtc: [_exitIp],
        ),
      );

      expect(report.count(CheckVerdict.risk), 0);
      expect(report.count(CheckVerdict.notice), 0);
      expect(
        report.items
            .firstWhere((item) => item.check == FingerprintCheck.userAgent)
            .value,
        'Chrome 143 · macOS',
      );
    });

    test('that tells another story is marked where it does', () {
      final report = of(
        const BrowserFingerprint(
          userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)',
          languages: ['zh-CN'],
          timeZone: 'America/Los_Angeles',
          gpu: 'ANGLE (Google, Vulkan, SwiftShader driver)',
          automated: true,
          v4: '203.0.113.99',
          webRtc: ['203.0.113.99', _ownIp],
        ),
        isMacOS: false,
      );

      for (final check in [
        FingerprintCheck.browserAddress,
        FingerprintCheck.browserTimeZone,
        FingerprintCheck.browserLanguage,
        FingerprintCheck.userAgent,
        FingerprintCheck.gpu,
      ]) {
        expect(report.verdictOf(check), CheckVerdict.notice, reason: '$check');
      }
      expect(report.verdictOf(FingerprintCheck.webRtc), CheckVerdict.risk);
      expect(report.verdictOf(FingerprintCheck.automation), CheckVerdict.risk);
      expect(
        report.items
            .firstWhere((item) => item.check == FingerprintCheck.webRtc)
            .value,
        _ownIp,
      );
    });
  });

  group('a mark', () {
    final today = DateTime.utc(2026, 12, 22);
    const chinese = SystemIdentity(
      timeZone: 'Asia/Shanghai',
      languages: ['en-US', 'zh-Hans-US'],
      region: 'zh-CN',
      browsers: [(id: 'com.qihoo.browser', name: '360')],
      browserId: 'com.qihoo.browser',
      salesCountry: 'CN',
    );
    const traces = [
      FingerprintCheck.timeZone,
      FingerprintCheck.language,
      FingerprintCheck.region,
      FingerprintCheck.browser,
      FingerprintCheck.salesCountry,
    ];

    test('is on all that points to China, connected or not', () {
      final report = FingerprintReport.of(
        identity: chinese,
        isMacOS: true,
        now: today,
      );

      for (final check in traces) {
        expect(report.verdictOf(check), CheckVerdict.notice, reason: '$check');
      }
      expect(report.count(CheckVerdict.notice), traces.length);
    });

    test('is on an exit in China that everything else fits', () {
      final report = FingerprintReport.of(
        exit: (
          info: const IpInfo(ip: _exitIp, countryCode: 'cn'),
          quality: null,
          location: null,
        ),
        expectation: _expect('CN', zone: 'Asia/Shanghai', language: 'zh-CN'),
        identity: chinese,
        isMacOS: true,
        now: today,
      );
      final zone = report.items.firstWhere(
        (item) => item.check == FingerprintCheck.timeZone,
      );

      expect(
        report.verdictOf(FingerprintCheck.exitCountry),
        CheckVerdict.notice,
      );
      expect(zone.fit, CheckVerdict.good);
      expect(zone.verdict, CheckVerdict.notice);
    });

    test('of China is off for the one who asked to look Chinese', () {
      final report = FingerprintReport.of(
        expectation: FingerprintExpectation.ofPersona(
          FingerprintPersona.beijing,
        ),
        identity: chinese,
        isMacOS: true,
        now: today,
      );

      expect(report.items.expand((item) => item.marks), isEmpty);
      expect(report.verdictOf(FingerprintCheck.timeZone), CheckVerdict.good);
    });

    test('is on a system and a browser too old to be common', () {
      final report = FingerprintReport.of(
        identity: const SystemIdentity(),
        browser: const BrowserFingerprint(
          userAgent:
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/109.0.0.0 '
              'Safari/537.36',
        ),
        systemVersion: '"Windows 10 Home" 10.0 (Build 19045)',
        isMacOS: false,
        now: today,
      );

      for (final check in [
        FingerprintCheck.systemVersion,
        FingerprintCheck.userAgent,
      ]) {
        expect(report.verdictOf(check), CheckVerdict.notice, reason: '$check');
      }
    });

    test('is on each part of the browser that was altered', () {
      final report = FingerprintReport.of(
        browser: BrowserFingerprint(
          userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)',
          platform: 'Win32',
          gpu: 'ANGLE (NVIDIA, RTX 4090 Direct3D11 vs_5_0, D3D11)',
          fonts: 12,
          chinaFonts: 3,
          cores: 1,
          quirks: BrowserQuirk.values.toSet(),
        ),
        isMacOS: true,
        now: today,
      );

      for (final item in report.of(FingerprintGroup.browser).skip(3)) {
        expect(
          item.verdict,
          item.check == FingerprintCheck.automation
              ? CheckVerdict.risk
              : CheckVerdict.notice,
          reason: '${item.check}',
        );
      }
    });

    test('is on nothing in an untouched browser', () {
      final report = FingerprintReport.of(
        browser: const BrowserFingerprint(
          userAgent:
              'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
              'Chrome/159.0.0.0 Safari/537.36',
          platform: 'macOS',
          languages: ['en-US', 'en'],
          timeZone: 'America/Los_Angeles',
          gpu: 'ANGLE (Apple, ANGLE Metal Renderer: Apple M5, Unspecified)',
          screen: '1512×982 @2x',
          cores: 10,
          memory: 16,
          canvas: '0a1b2c3d4e5f',
          audio: '0a1b2c3d4e5f',
          fonts: 30,
          macFonts: 5,
        ),
        isMacOS: true,
        now: today,
      );

      expect(report.count(CheckVerdict.notice), 0);
      for (final check in [
        FingerprintCheck.screen,
        FingerprintCheck.hardware,
        FingerprintCheck.canvas,
        FingerprintCheck.audio,
        FingerprintCheck.fonts,
      ]) {
        expect(report.verdictOf(check), CheckVerdict.good, reason: '$check');
      }
    });
  });

  group('privacy', () {
    FingerprintReport of(
      SystemIdentity identity, {
      FingerprintPersona? as,
      FingerprintExpectation? against,
    }) => FingerprintReport.of(
      identity: identity,
      expectation: as == null ? against : FingerprintExpectation.ofPersona(as),
      isMacOS: true,
    );
    FingerprintItem? item(FingerprintReport report, FingerprintCheck check) =>
        report.items.where((item) => item.check == check).firstOrNull;

    test('is judged without anything to hold it against', () {
      final open = of(
        const SystemIdentity(
          isLocationOn: true,
          computerName: "Alex's Mac",
          ownerNames: ['Alex Kimura'],
          inputMethods: [
            (id: 'kotoeri', name: 'Hiragana', language: 'ja'),
            (id: 'pinyin', name: 'Pinyin', language: 'zh-Hans'),
            (id: 'sogou', name: 'Sogou', language: 'zh-Hans'),
          ],
          hasPersonalizedAds: true,
        ),
      );
      expect(open.of(FingerprintGroup.privacy), hasLength(4));
      expect(open.of(FingerprintGroup.privacy).map((item) => item.verdict), [
        CheckVerdict.notice,
        CheckVerdict.notice,
        CheckVerdict.risk,
        CheckVerdict.notice,
      ]);
      expect(item(open, FingerprintCheck.computerName)?.marks, {
        FingerprintMark.named,
      });
      final typing = item(open, FingerprintCheck.inputMethod);
      expect(typing?.value, 'Sogou\nPinyin\nHiragana');
      expect(typing?.marks, {FingerprintMark.china, FingerprintMark.online});

      final shut = of(
        const SystemIdentity(
          isLocationOn: false,
          computerName: 'MacBook Pro',
          ownerNames: ['Alex Kimura'],
          inputMethods: [],
          hasPersonalizedAds: false,
        ),
      );
      expect(shut.count(CheckVerdict.good), 4);
    });

    test('a Chinese input method that stays offline is no more than odd', () {
      final typing = item(
        of(
          const SystemIdentity(
            inputMethods: [
              (
                id: 'com.apple.inputmethod.SCIM.ITABC',
                name: 'Pinyin',
                language: 'zh-Hans',
              ),
            ],
          ),
        ),
        FingerprintCheck.inputMethod,
      );
      expect(typing?.verdict, CheckVerdict.notice);
    });

    test('an added root certificate is judged by what it lets happen', () {
      const wifi = RootCertificate(
        id: '1',
        name: 'Wi-Fi',
        isForWeb: false,
        isShared: false,
      );
      const blocker = RootCertificate(
        id: '2',
        name: 'Ad blocker',
        isForWeb: true,
        isShared: true,
      );
      const channel = RootCertificate(
        id: '3',
        name: 'Scholar Root CA v1',
        isForWeb: true,
        isShared: true,
      );
      FingerprintItem? roots(
        List<RootCertificate> roots, {
        List<Browser> browsers = const [],
      }) => item(
        of(SystemIdentity(rootCertificates: roots, browsers: browsers)),
        FingerprintCheck.rootCertificates,
      );

      expect(roots([])?.verdict, CheckVerdict.good);
      expect(roots([])?.value, isNull);
      expect(roots([wifi])?.verdict, CheckVerdict.notice);
      expect(roots([wifi])?.marks, {FingerprintMark.visited});
      expect(roots([wifi, blocker])?.verdict, CheckVerdict.notice);
      expect(roots([wifi, blocker])?.marks, {
        FingerprintMark.visited,
        FingerprintMark.vouching,
      });
      expect(roots([channel])?.verdict, CheckVerdict.risk);
      expect(roots([channel])?.marks, {FingerprintMark.intercepting});

      final browsing = roots([], browsers: [(id: 'a', name: 'Open浏览器')]);
      expect(browsing?.verdict, CheckVerdict.risk);
      expect(browsing?.marks, {FingerprintMark.intercepted});
      expect(browsing?.value, 'Open浏览器');
    });

    test('a root certificate is held against the country of the exit', () {
      RootCertificate root(String name, {String? country, String? of}) =>
          RootCertificate(
            id: name,
            name: name,
            isForWeb: false,
            isShared: false,
            organization: of,
            countryCode: country,
          );
      final school = root('campus', country: 'KR', of: 'School');
      final nowhere = root('gateway');
      FingerprintItem? roots(List<RootCertificate> roots, String? country) =>
          item(
            of(
              SystemIdentity(rootCertificates: roots),
              against: country == null ? null : _expect(country),
            ),
            FingerprintCheck.rootCertificates,
          );

      expect(roots([nowhere, school], 'US')?.fit, CheckVerdict.notice);
      expect(roots([nowhere, school], 'US')?.country, 'KR');
      expect(roots([nowhere, school], 'KR')?.fit, CheckVerdict.good);
      expect(roots([school], null)?.fit, CheckVerdict.good);
      expect(roots([school], null)?.country, 'KR');
      expect(roots([nowhere], 'US')?.fit, CheckVerdict.good);
      expect(roots([nowhere], 'US')?.country, isNull);

      final chinese = [root('bank', country: 'CN')];
      expect(roots(chinese, null)?.marks, contains(FingerprintMark.china));
      final asked = item(
        of(
          SystemIdentity(rootCertificates: chinese),
          as: FingerprintPersona.beijing,
        ),
        FingerprintCheck.rootCertificates,
      );
      expect(asked?.fit, CheckVerdict.good);
      expect(asked?.country, 'CN');
      expect(asked?.marks, {FingerprintMark.visited});
    });

    test('shows only what the system tells', () {
      expect(of(const SystemIdentity()).of(FingerprintGroup.privacy), isEmpty);
    });

    test('keeps the mark of a leak for one who asked to look Chinese', () {
      final typing = item(
        of(
          const SystemIdentity(
            inputMethods: [(id: 'sogou', name: 'Sogou', language: 'zh-Hans')],
          ),
          as: FingerprintPersona.beijing,
        ),
        FingerprintCheck.inputMethod,
      );
      expect(typing?.marks, {FingerprintMark.online});
      expect(typing?.verdict, CheckVerdict.risk);
    });
  });

  test('the language of the menus is judged apart from the list', () {
    FingerprintItem? of(String? tag) =>
        FingerprintReport.of(
              browser: BrowserFingerprint(
                languages: const ['en-US'],
                interfaceLanguage: tag,
              ),
              expectation: _expect('US', language: 'en-US'),
              isMacOS: true,
            ).items
            .where((item) => item.check == FingerprintCheck.browserInterface)
            .firstOrNull;

    expect(of('zh-CN')?.fit, CheckVerdict.notice);
    expect(of('zh-CN')?.marks, {FingerprintMark.china});
    expect(of('en-US')?.verdict, CheckVerdict.good);
    expect(of(null), isNull);
  });

  test('values show unjudged while disconnected', () {
    final report = FingerprintReport.of(
      identity: const SystemIdentity(
        timeZone: 'Asia/Seoul',
        languages: ['ko-KR'],
        region: 'ko-KR',
      ),
      systemVersion: 'Version 26',
      isMacOS: true,
    );

    expect(report.of(FingerprintGroup.exit), isEmpty);
    expect(report.items, hasLength(5));
    expect(
      report.items.map((item) => item.verdict),
      everyElement(CheckVerdict.neutral),
    );
  });

  test('a browser is named from its user agent', () {
    expect(
      describeUserAgent(
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0',
      ),
      'Edge 143 · Windows',
    );
    expect(
      describeUserAgent(
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
        'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.2 Safari/605.1.15',
      ),
      'Safari 26 · macOS',
    );
    expect(describeUserAgent('curl/8'), 'curl/8');
  });

  test('a system version goes by the name people know', () {
    expect(
      describeSystemVersion('Version 26.5.2 (Build 25F84)'),
      'macOS 26.5.2',
    );
    expect(
      describeSystemVersion('"Windows 11 Pro" 10.0 (Build 26100)'),
      'Windows 11 Pro (26100)',
    );
    expect(describeSystemVersion('Linux 6.12'), 'Linux 6.12');
  });

  test('a graphics card only a virtual machine has is marked', () {
    for (final (gpu, verdict) in [
      ('ANGLE (Apple, ANGLE Metal Renderer: Apple M5)', CheckVerdict.good),
      (
        'ANGLE (Apple, ANGLE Metal Renderer: Apple Paravirtual device)',
        CheckVerdict.notice,
      ),
    ]) {
      final report = FingerprintReport.of(
        browser: BrowserFingerprint(gpu: gpu),
        isMacOS: true,
      );
      expect(report.verdictOf(FingerprintCheck.gpu), verdict, reason: gpu);
    }
  });

  test('a graphics card goes by its model', () {
    for (final (gpu, name) in [
      (
        'ANGLE (Apple, ANGLE Metal Renderer: Apple M5, Unspecified Version)',
        'Apple M5',
      ),
      (
        'ANGLE (NVIDIA, NVIDIA GeForce RTX 3060 (0x00002504) Direct3D11 '
            'vs_5_0 ps_5_0, D3D11)',
        'NVIDIA GeForce RTX 3060',
      ),
      (
        'ANGLE (Intel, Intel(R) UHD Graphics 630 Direct3D11 vs_5_0 ps_5_0, '
            'D3D11)',
        'Intel(R) UHD Graphics 630',
      ),
      ('ANGLE (Apple, ANGLE Metal Renderer: Apple M1), or similar', 'Apple M1'),
      (
        'ANGLE (Microsoft, Microsoft Basic Render Driver (0x0000008C) '
            'Direct3D11 vs_5_0 ps_5_0), or similar',
        'Microsoft Basic Render Driver',
      ),
      ('Apple GPU', 'Apple GPU'),
    ]) {
      expect(describeGpu(gpu), name);
    }
  });

  group('a persona', () {
    FingerprintExpectation personaOf(FingerprintPersona persona) =>
        FingerprintExpectation(
          countryCode: persona.countryCode,
          timeZone: persona.timeZone,
          language: persona.language,
          isPersona: true,
          offsetOf: _offsetOf,
        );

    test('takes its own zone and language, not ones that pass', () {
      final tokyo = personaOf(FingerprintPersona.tokyo);
      expect(tokyo.timeZoneVerdict('Asia/Tokyo'), CheckVerdict.good);
      expect(tokyo.timeZoneVerdict('Asia/Seoul'), CheckVerdict.notice);
      expect(tokyo.languageVerdict('ja-JP'), CheckVerdict.good);
      expect(tokyo.languageVerdict('en'), CheckVerdict.notice);
    });

    test('is given away by an exit elsewhere', () {
      CheckVerdict verdictOf(
        FingerprintExpectation? expectation,
        String country,
        String? zone,
      ) => FingerprintReport.of(
        exit: (
          info: IpInfo(ip: _exitIp, countryCode: country),
          quality: null,
          location: (countryCode: country, timeZone: zone),
        ),
        expectation: expectation,
        isMacOS: true,
      ).verdictOf(FingerprintCheck.exitCountry);

      final west = personaOf(FingerprintPersona.usWest);
      expect(verdictOf(west, 'us', 'America/Los_Angeles'), CheckVerdict.good);
      expect(verdictOf(west, 'US', null), CheckVerdict.good);
      expect(verdictOf(west, 'US', 'America/Denver'), CheckVerdict.notice);
      expect(verdictOf(west, 'KR', 'Asia/Seoul'), CheckVerdict.notice);
      expect(
        verdictOf(_expect('US'), 'KR', 'Asia/Seoul'),
        CheckVerdict.neutral,
      );
    });
  });

  group('host diagnostics', () {
    final now = DateTime.utc(2026, 12, 27, 12, 0, 0);
    const cleanWindows = HostDiagnostics(
      ntp: NtpStatus(
        serviceRunning: true,
        syncType: 'NTP',
        server: 'time.windows.com,0x9',
      ),
      remoteAccess: RemoteAccessStatus(
        rdpEnabled: false,
        sshdRunning: false,
        domainJoin: DomainJoinStatus.workgroup,
      ),
      security: WindowsSecurityPosture(
        secureBoot: true,
        defenderRunning: true,
        defenderRtpEnabled: true,
        defenderTamperEnabled: true,
        defenderSigAgeDays: 1,
        codeIntegrityEnabled: true,
        isGenuine: true,
        developerMode: false,
      ),
      hardware: WindowsHardwarePosture(
        tpmPresent: true,
        tpmVersion: 2,
        activeDisplays: 1,
        uptimeHours: 6,
        hasBattery: true,
      ),
    );

    test('omits network and security groups when diagnostics are absent', () {
      final report = FingerprintReport.of(isMacOS: true, now: now);

      expect(report.of(FingerprintGroup.network), isEmpty);
      expect(report.of(FingerprintGroup.security), isEmpty);
    });

    test(
      'macOS/Linux shows only hostsFile and proxyEnv and hides security',
      () {
        final report = FingerprintReport.of(
          diagnostics: const HostDiagnostics(
            hostsOverrides: [
              HostOverride(domain: 'claude.ai', ip: '127.0.0.1', line: 7),
            ],
            envFlags: [
              EnvFlag(
                name: 'HTTPS_PROXY',
                scope: EnvScope.process,
                category: EnvFlagCategory.proxy,
                redactedPreview: 'http://127.0.0.1:7890',
              ),
            ],
          ),
          myntraLocalPortOpen: true,
          isMacOS: true,
          now: now,
        );

        expect(report.of(FingerprintGroup.network).map((item) => item.check), [
          FingerprintCheck.hostsFile,
          FingerprintCheck.proxyEnv,
        ]);
        expect(report.verdictOf(FingerprintCheck.hostsFile), CheckVerdict.risk);
        expect(
          report.verdictOf(FingerprintCheck.proxyEnv),
          CheckVerdict.notice,
        );
        expect(report.of(FingerprintGroup.security), isEmpty);
      },
    );

    test('clean Windows host reports all 12 checks as good', () {
      final report = FingerprintReport.of(
        diagnostics: cleanWindows,
        exposure: const Exposure(
          v4: (direct: null, proxied: _exitIp),
          v6: (direct: null, proxied: null),
          clockSkew: Duration(seconds: 5),
        ),
        isMacOS: false,
        now: now,
      );

      expect(report.of(FingerprintGroup.network), hasLength(6));
      expect(report.of(FingerprintGroup.security), hasLength(6));
      expect(report.count(CheckVerdict.good), 12);
      expect(report.count(CheckVerdict.notice), 0);
      expect(report.count(CheckVerdict.risk), 0);
    });

    test('evaluates all 6 network verdicts including clock skew', () {
      final skewed = FingerprintReport.of(
        diagnostics: const HostDiagnostics(
          hostsOverrides: [
            HostOverride(domain: 'api.anthropic.com', ip: '127.0.0.1', line: 3),
          ],
          listeningPorts: [
            ListeningPort(
              port: 9222,
              address: '127.0.0.1',
              pid: 100,
              processName: 'chrome.exe',
              category: ListeningPortCategory.debugAutomation,
            ),
          ],
          envFlags: [
            EnvFlag(
              name: 'NODE_TLS_REJECT_UNAUTHORIZED',
              scope: EnvScope.user,
              category: EnvFlagCategory.tlsOverride,
              redactedPreview: '0',
            ),
          ],
          chineseDnsServers: [
            AdapterDns(adapter: 'Ethernet', servers: ['223.5.5.5']),
          ],
          ntp: NtpStatus(
            serviceRunning: true,
            syncType: 'NTP',
            server: 'ntp.aliyun.com,0x9',
            isChineseNtp: true,
          ),
          remoteAccess: RemoteAccessStatus(isRemoteSession: true),
        ),
        exposure: const Exposure(
          v4: (direct: null, proxied: _exitIp),
          v6: (direct: null, proxied: null),
          clockSkew: Duration(seconds: 90),
        ),
        isMacOS: false,
        now: now,
      );

      expect(skewed.verdictOf(FingerprintCheck.hostsFile), CheckVerdict.risk);
      expect(
        skewed.verdictOf(FingerprintCheck.listeningPorts),
        CheckVerdict.risk,
      );
      expect(skewed.verdictOf(FingerprintCheck.proxyEnv), CheckVerdict.risk);
      expect(
        skewed.verdictOf(FingerprintCheck.adapterDns),
        CheckVerdict.notice,
      );
      expect(skewed.verdictOf(FingerprintCheck.ntp), CheckVerdict.notice);
      expect(
        skewed.items.firstWhere((i) => i.check == FingerprintCheck.ntp).marks,
        {FingerprintMark.china},
      );
      expect(
        skewed.items.firstWhere((i) => i.check == FingerprintCheck.ntp).value,
        contains('skew:90'),
      );
      expect(
        skewed.verdictOf(FingerprintCheck.remoteAccess),
        CheckVerdict.risk,
      );

      final noticeOnly = FingerprintReport.of(
        diagnostics: const HostDiagnostics(
          listeningPorts: [
            ListeningPort(
              port: 7890,
              address: '127.0.0.1',
              pid: 55,
              processName: 'clash.exe',
              category: ListeningPortCategory.proxyTunnel,
            ),
          ],
          extraVirtualAdapters: ['Clash'],
          ntp: NtpStatus(serviceRunning: false),
          remoteAccess: RemoteAccessStatus(
            rdpEnabled: true,
            domainJoin: DomainJoinStatus.entraId,
          ),
        ),
        isMacOS: false,
        now: now,
      );
      expect(
        noticeOnly.verdictOf(FingerprintCheck.listeningPorts),
        CheckVerdict.notice,
      );
      expect(
        noticeOnly.verdictOf(FingerprintCheck.adapterDns),
        CheckVerdict.notice,
      );
      expect(noticeOnly.verdictOf(FingerprintCheck.ntp), CheckVerdict.notice);
      expect(
        noticeOnly.verdictOf(FingerprintCheck.remoteAccess),
        CheckVerdict.notice,
      );

      final ownPortRisk = FingerprintReport.of(
        diagnostics: cleanWindows,
        myntraLocalPortOpen: true,
        isMacOS: false,
        now: now,
      );
      expect(
        ownPortRisk.verdictOf(FingerprintCheck.listeningPorts),
        CheckVerdict.risk,
      );
    });

    test('every program found is an item, the worst first', () {
      HostSoftware program(
        SoftwareKind kind, {
        bool isRunning = false,
        bool isPhoneEdition = false,
      }) => HostSoftware(
        id: kind.name,
        name: kind.name,
        kind: kind,
        isRunning: isRunning,
        isPhoneEdition: isPhoneEdition,
      );
      List<FingerprintItem> itemsOf(List<HostSoftware>? software) =>
          FingerprintReport.of(
            diagnostics: HostDiagnostics(software: software),
            isMacOS: true,
            now: now,
          ).of(FingerprintGroup.software).toList();

      final items = itemsOf([
        program(SoftwareKind.devTool, isRunning: true),
        program(SoftwareKind.proxy, isRunning: true),
        program(SoftwareKind.emulator),
      ]);
      expect(items.map((item) => (item.value, item.verdict)), [
        ('emulator', CheckVerdict.risk),
        ('proxy', CheckVerdict.notice),
        ('devTool', CheckVerdict.neutral),
      ]);

      for (final (isRunning, isPhoneEdition, verdict) in [
        (true, false, CheckVerdict.risk),
        (false, false, CheckVerdict.notice),
        (true, true, CheckVerdict.notice),
      ]) {
        expect(
          softwareVerdict(
            program(
              SoftwareKind.remoteControl,
              isRunning: isRunning,
              isPhoneEdition: isPhoneEdition,
            ),
          ),
          verdict,
          reason: 'running $isRunning, phone $isPhoneEdition',
        );
      }

      final none = itemsOf(const []).single;
      expect((none.value, none.verdict), (null, CheckVerdict.good));
      expect(itemsOf(null), isEmpty);
    });

    test('a Mac that lets others in is told by the way in', () {
      FingerprintItem itemOf(RemoteAccessStatus status) => FingerprintReport.of(
        diagnostics: HostDiagnostics(remoteAccess: status),
        isMacOS: true,
        now: now,
      ).items.firstWhere((i) => i.check == FingerprintCheck.remoteAccess);

      final open = itemOf(const RemoteAccessStatus(screenSharing: true));
      expect(
        (open.value, open.verdict),
        ('screen_sharing', CheckVerdict.notice),
      );
      final used = itemOf(
        const RemoteAccessStatus(screenSharing: true, isRemoteSession: true),
      );
      expect(used.verdict, CheckVerdict.risk);
    });

    test('surfaces severe clock skew even without host diagnostics', () {
      final report = FingerprintReport.of(
        exposure: const Exposure(
          v4: (direct: null, proxied: _exitIp),
          v6: (direct: null, proxied: null),
          clockSkew: Duration(seconds: 120),
        ),
        isMacOS: true,
        now: now,
      );

      expect(report.of(FingerprintGroup.network).map((i) => i.check), [
        FingerprintCheck.ntp,
      ]);
      expect(report.verdictOf(FingerprintCheck.ntp), CheckVerdict.notice);
    });

    test('evaluates all 6 Windows security and hardware verdicts', () {
      final risky = FingerprintReport.of(
        diagnostics: const HostDiagnostics(
          security: WindowsSecurityPosture(
            secureBoot: false,
            defenderRunning: false,
            defenderSigAgeDays: 20,
            testSigning: true,
            kmsHost: '127.0.0.1:1688',
            isLocalKms: true,
            developerMode: true,
            insiderRing: 'Dev',
            thirdPartyAv: [SecuritySuite(name: '360Safe', isChinese: true)],
            injectedHooks: ['AppInit_DLLs: hook.dll'],
            username: '张三',
            isBuiltinAdmin: true,
            uacDisabled: true,
            hasCjkUsername: true,
          ),
          hardware: WindowsHardwarePosture(
            vmIndicators: ['VMware'],
            tpmPresent: false,
            activeDisplays: 0,
            hasVirtualDisplayOnly: true,
            uptimeHours: 3,
            hasBattery: false,
          ),
        ),
        isMacOS: false,
        now: now,
      );

      expect(
        risky.verdictOf(FingerprintCheck.windowsSecurity),
        CheckVerdict.risk,
      );
      expect(
        risky.verdictOf(FingerprintCheck.windowsLicense),
        CheckVerdict.notice,
      );
      expect(
        risky.verdictOf(FingerprintCheck.windowsDevInsider),
        CheckVerdict.notice,
      );
      expect(
        risky.verdictOf(FingerprintCheck.securitySoftware),
        CheckVerdict.risk,
      );
      expect(
        risky.verdictOf(FingerprintCheck.accountSession),
        CheckVerdict.notice,
      );
      expect(
        risky.verdictOf(FingerprintCheck.hardwareProfile),
        CheckVerdict.notice,
      );

      final defenderWarn = FingerprintReport.of(
        diagnostics: const HostDiagnostics(
          security: WindowsSecurityPosture(
            secureBoot: false,
            defenderRunning: true,
            defenderRtpEnabled: false,
            thirdPartyAv: [SecuritySuite(name: 'Huorong', isChinese: true)],
            username: '李四',
            hasCjkUsername: true,
          ),
        ),
        isMacOS: false,
        now: now,
      );
      expect(
        defenderWarn.verdictOf(FingerprintCheck.windowsSecurity),
        CheckVerdict.notice,
      );
      expect(
        defenderWarn.verdictOf(FingerprintCheck.securitySoftware),
        CheckVerdict.notice,
      );
      expect(
        defenderWarn.verdictOf(FingerprintCheck.accountSession),
        CheckVerdict.notice,
      );
    });
  });
}
