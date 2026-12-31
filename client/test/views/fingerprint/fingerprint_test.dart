import 'dart:io';

import 'package:fl_clash/common/browser_fingerprint.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/exposure_probe.dart';
import 'package:fl_clash/common/fingerprint_report.dart';
import 'package:fl_clash/common/host_diagnostics.dart';
import 'package:fl_clash/common/root_certificates.dart';
import 'package:fl_clash/common/service_probe.dart';
import 'package:fl_clash/common/system_identity.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/fingerprint.dart';
import 'package:fl_clash/providers/ip_quality.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/routed_probe.dart';
import 'package:fl_clash/views/fingerprint/fingerprint.dart';
import 'package:fl_clash/views/fingerprint/tiles.dart';
import 'package:fl_clash/widgets/widgets.dart' show TextButton;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_identity.dart';
import '../../helpers/test_app.dart';

const _exitIp = '203.0.113.8';
const _ownIp = '198.51.100.4';

class _Ips extends OutboundIpProbe {
  @override
  RoutedProbeState<String, IpInfo> build() => const RoutedProbeState({
    routedOutbound: ProbeEntry(
      phase: ProbePhase.fresh,
      value: IpInfo(ip: _exitIp, countryCode: 'KR'),
    ),
  });

  @override
  void watch(String target) {}

  @override
  void unwatch(String target) {}
}

class _Leaks extends ExposureCheck {
  _Leaks(this.result);

  final Exposure? result;

  @override
  AsyncValue<Exposure?> build() => const AsyncData(null);

  @override
  Future<void> check() async => state = AsyncData(result);
}

class _Browser extends BrowserFingerprintCheck {
  _Browser({this.result, this.outcome = BrowserCheckOutcome.answered});

  final BrowserFingerprint? result;
  final BrowserCheckOutcome outcome;

  @override
  AsyncValue<BrowserFingerprint?> build() => const AsyncData(null);

  @override
  Future<BrowserCheckOutcome> check(
    BrowserCheckTexts texts, {
    Duration? timeout,
  }) async {
    state = AsyncData(result);
    return outcome;
  }
}

class _Proxies extends ProxiesAction {
  final picked = <String>[];

  @override
  void changeProxyDebounce(String groupName, String proxyName) =>
      picked.add(proxyName);
}

const _korea = FingerprintExpectation(
  countryCode: 'KR',
  timeZone: 'Asia/Seoul',
  countryTimeZones: ['Asia/Seoul'],
  language: 'ko-KR',
  offsetOf: _noClock,
);

Duration? _noClock(String zone, DateTime at) => null;

const _koreanMac = SystemIdentity(
  timeZone: 'Asia/Seoul',
  languages: ['ko-KR'],
  region: 'ko-KR',
  browsers: [chrome, safari],
  browserId: 'com.google.Chrome',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeIdentityHost host;
  late _Proxies proxies;

  setUp(() => host = FakeIdentityHost());

  Future<void> open(
    WidgetTester tester, {
    bool connected = true,
    bool hideIp = false,
    Size size = const Size(1200, 1600),
    Exposure? leaks,
    _Browser Function()? browser,
    IpType type = IpType.residential,
    FingerprintPersona? persona,
    List<String> nodes = const [],
    HostDiagnosticsReader? diagnosticsReader,
    bool localPortClosed = true,
    NetworkProps networkSetting = const NetworkProps(),
    Future<bool> Function(Uri uri)? openUri,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TestApp(
        locale: const Locale('en'),
        overrides: [
          isStartProvider.overrideWithValue(connected),
          systemVersionProvider.overrideWithValue('Version 99.0'),
          appSettingProvider.overrideWithBuild(
            (_, _) =>
                AppSettingProps(hideIp: hideIp, fingerprintPersona: persona),
          ),
          networkSettingProvider.overrideWithBuild((_, _) => networkSetting),
          localPortClosedProvider.overrideWithValue(localPortClosed),
          if (diagnosticsReader != null)
            hostDiagnosticsReaderProvider.overrideWithValue(diagnosticsReader),
          if (openUri != null)
            browserLauncherProvider.overrideWithValue(openUri),
          outboundIpProbeProvider.overrideWith(_Ips.new),
          ipQualityProvider(_exitIp).overrideWith(
            (_) => IpQuality(
              ip: _exitIp,
              source: IpQualitySource.values.first,
              type: type,
              organization: 'Example Telecom',
            ),
          ),
          ipLocationProvider(
            _exitIp,
          ).overrideWith((_) => (countryCode: 'KR', timeZone: 'Asia/Seoul')),
          icuProvider.overrideWithValue(null),
          if (connected && persona == null)
            fingerprintExpectationProvider.overrideWithValue(_korea),
          groupsProvider.overrideWithValue([
            Group(
              name: myntraGroup,
              type: GroupType.Selector,
              all: [
                for (final name in ['DIRECT', ...nodes])
                  Proxy(name: name, type: 'vless'),
              ],
            ),
          ]),
          selectedProxyNameProvider(
            myntraGroup,
          ).overrideWithValue(nodes.firstOrNull),
          proxiesActionProvider.overrideWith(() => proxies = _Proxies()),
          systemIdentityHostProvider.overrideWithValue(host),
          exposureCheckProvider.overrideWith(() => _Leaks(leaks)),
          browserFingerprintCheckProvider.overrideWith(browser ?? _Browser.new),
        ],
        child: const FingerprintView(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  AppLocalizations l() => currentAppLocalizations;

  Finder flag(String country, {Type inside = CheckTile}) => find.descendant(
    of: find.byType(inside),
    matching: find.byWidgetPredicate(
      (w) => w is CountryFlag && w.code == country,
    ),
  );

  /// Agrees to what the check says it reaches out to.
  Future<void> check(WidgetTester tester, Finder button) async {
    await tap(tester, button);
    await tap(tester, find.text(l().fingerprintRunCheck).last);
  }

  testWidgets('an exit in another country marks what does not fit it', (
    tester,
  ) async {
    await open(tester, type: IpType.hosting);

    expect(find.text(l().fingerprintNotice(4)), findsOneWidget);
    expect(find.text(_exitIp), findsOneWidget);
    expect(find.text('Example Telecom'), findsOneWidget);
    expect(find.text('Los Angeles'), findsOneWidget);
    expect(find.text('Seoul'), findsOneWidget);
    // What the language and the region would have to be.
    expect(flag('KR'), findsNWidgets(2));
    expect(flag('US'), findsNWidgets(2));
    expect(find.text(l().fingerprintMatch), findsOneWidget);
  });

  testWidgets('a tile tells the rest once pressed', (tester) async {
    await open(tester, type: IpType.hosting);
    expect(find.textContaining(l().fingerprintHostingTip), findsNothing);

    await tap(tester, find.text(l().ipTypeHosting));
    expect(find.textContaining(l().fingerprintHostingTip), findsOneWidget);
    await tap(tester, find.text(l().confirm));

    await tap(tester, find.text(l().fingerprintRegion));
    expect(find.textContaining(l().fingerprintRegionTip), findsOneWidget);
  });

  testWidgets('a computer that fits its exit has nothing to match', (
    tester,
  ) async {
    host.identity = _koreanMac;
    await open(tester);

    expect(find.text(l().fingerprintGood), findsOneWidget);
    expect(find.text(l().fingerprintMatch), findsNothing);
  });

  testWidgets('disconnected, the settings show and can still be changed', (
    tester,
  ) async {
    await open(tester, connected: false);

    expect(find.text(l().fingerprintOffline), findsOneWidget);
    expect(flag('KR'), findsNothing);
    expect(find.text('Los Angeles'), findsOneWidget);
    await tap(tester, find.text(l().fingerprintRunCheck).first);
    expect(find.textContaining('ipify.org'), findsNothing);

    await tap(tester, find.text(l().fingerprintDefaultBrowser));
    await tap(tester, find.text('Safari').last);
    expect(host.changes, ['browser Safari']);
  });

  testWidgets('what points to China is marked before anything is connected', (
    tester,
  ) async {
    host.identity = const SystemIdentity(
      timeZone: 'Asia/Shanghai',
      languages: ['en-US', 'zh-Hans-US'],
      region: 'en-US',
      browsers: [(id: 'com.360.browser', name: '360')],
      browserId: 'com.360.browser',
      salesCountry: 'CN',
    );
    await open(tester, connected: false);

    expect(find.text(l().fingerprintNotice(4)), findsOneWidget);
    expect(find.text(l().fingerprintOffline), findsOneWidget);
    await tap(tester, find.text(l().fingerprintChineseModel));
    expect(find.textContaining(l().fingerprintChineseModelTip), findsOneWidget);
  });

  testWidgets('a mark on what already fits leaves nothing to match', (
    tester,
  ) async {
    host.identity = SystemIdentity(
      timeZone: _koreanMac.timeZone,
      languages: [..._koreanMac.languages, 'zh-Hans-KR'],
      region: _koreanMac.region,
      browsers: _koreanMac.browsers,
      browserId: _koreanMac.browserId,
    );
    await open(tester);

    expect(find.text(l().fingerprintNotice(1)), findsOneWidget);
    expect(find.text(l().fingerprintMatched), findsOneWidget);
  });

  testWidgets('matching the exit changes both settings once agreed to', (
    tester,
  ) async {
    await open(tester);

    await tap(tester, find.text(l().fingerprintMatch));
    for (final change in [
      '${l().fingerprintTimeZone}: Seoul',
      '${l().language} + ${l().fingerprintRegion}: ko-KR',
    ]) {
      expect(find.textContaining(change), findsOneWidget);
    }
    await tap(tester, find.text(l().cancel));
    expect(host.changes, isEmpty);

    await tap(tester, find.text(l().fingerprintMatch));
    await tap(tester, find.text(l().confirm));
    expect(host.changes, ['time zone Asia/Seoul', 'language ko-KR']);
    expect(find.text(l().fingerprintGood), findsOneWidget);
  });

  testWidgets('a persona sets the computer up, then asks for its node', (
    tester,
  ) async {
    await open(
      tester,
      persona: FingerprintPersona.usEast,
      nodes: ['Seoul 01', 'Backbone', '🇯🇵 01', 'Japan 02'],
    );
    expect(flag('KR', inside: Wrap), findsOneWidget);
    expect(flag('US', inside: Wrap), findsOneWidget);

    await tap(tester, find.text(l().fingerprintPersonaTokyo));
    expect(flag('JP', inside: Wrap), findsOneWidget);
    await tap(tester, find.text(l().fingerprintMatch));
    await tap(tester, find.text(l().confirm));
    expect(host.changes, ['time zone Asia/Tokyo', 'language ja-JP']);

    expect(find.text(l().fingerprintPickNode), findsOneWidget);
    expect(find.text('DIRECT'), findsNothing);
    double top(String node) => tester.getTopLeft(find.text(node)).dy;
    expect(top('Japan 02'), lessThan(top('Backbone')));
    expect(top('🇯🇵 01'), lessThan(top('Backbone')));
    await tap(tester, find.text('Japan 02'));
    expect(proxies.picked, ['Japan 02']);
  });

  testWidgets('five presses in a row on any portrait find the hidden one', (
    tester,
  ) async {
    await open(tester);
    final hidden = find.text(l().fingerprintPersonaBeijing);
    final seoul = find.text(l().fingerprintPersonaSeoul);
    Future<void> press(int times) async {
      for (var i = 0; i < times; i++) {
        await tester.tap(seoul);
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    await press(4);
    await tester.pump(const Duration(seconds: 2));
    await press(2);
    await tester.tap(find.text(l().fingerprintPersonaTokyo));
    await press(4);
    expect(hidden, findsNothing);

    await press(1);
    await tester.pumpAndSettle();
    expect(hidden, findsOneWidget);
    expect(flag('CN', inside: PersonaTile), findsOneWidget);
    await tap(tester, seoul);
    expect(hidden, findsOneWidget);
  });

  testWidgets('a persona needs no connection', (tester) async {
    await open(tester, connected: false);
    expect(find.text(l().fingerprintOffline), findsOneWidget);

    await tap(tester, find.text(l().fingerprintPersonaSeoul));
    await tap(tester, find.text(l().fingerprintMatch));
    await tap(tester, find.text(l().confirm));

    expect(host.changes, ['time zone Asia/Seoul', 'language ko-KR']);
    expect(find.text(l().fingerprintMatched), findsOneWidget);
  });

  testWidgets('turning down the time zone leaves the language alone', (
    tester,
  ) async {
    host.answer = SystemChange.declined;
    await open(tester);

    await tap(tester, find.text(l().fingerprintMatch));
    await tap(tester, find.text(l().confirm));

    expect(host.changes, ['time zone Asia/Seoul']);
    expect(find.text(l().fingerprintUnchanged), findsOneWidget);
    expect(find.text(l().fingerprintNotice(3)), findsOneWidget);
  });

  testWidgets('a change that fails says so and frees the button', (
    tester,
  ) async {
    host.failure = const ProcessException('systemsetup', [], 'no');
    await open(tester);

    await tap(tester, find.text(l().fingerprintMatch));
    await tap(tester, find.text(l().confirm));

    expect(host.changes, ['time zone Asia/Seoul']);
    expect(find.text(l().fingerprintMatch), findsOneWidget);
    expect(find.text(l().fingerprintChangeFailed), findsOneWidget);
  });

  testWidgets('the time zones of the exit come first', (tester) async {
    await open(tester);

    await tap(tester, find.text(l().fingerprintTimeZone));
    expect(find.text(l().fingerprintCurrent), findsOneWidget);
    expect(find.text(l().fingerprintSuggested), findsOneWidget);
    await tap(tester, find.text('Asia/Seoul'));

    expect(host.changes, ['time zone Asia/Seoul']);
  });

  testWidgets('a language is changed only after a word about signing out', (
    tester,
  ) async {
    await open(tester);

    await tap(tester, find.text(l().language));
    await tap(tester, find.text('ko-KR'));
    expect(find.text(l().fingerprintLanguageMessage('ko-KR')), findsOneWidget);
    expect(host.changes, isEmpty);
    await tap(tester, find.text(l().confirm));

    expect(host.changes, ['language ko-KR']);
  });

  testWidgets('a leak is called out ahead of what does not fit', (
    tester,
  ) async {
    await open(
      tester,
      leaks: const Exposure(
        v4: (direct: _ownIp, proxied: _exitIp),
        v6: (direct: null, proxied: null),
      ),
    );

    await tap(tester, find.text(l().fingerprintRunCheck).first);
    expect(find.textContaining('ipify.org'), findsOneWidget);
    await tap(tester, find.text(l().cancel));
    expect(find.text(l().fingerprintRisk(1)), findsNothing);

    await check(tester, find.text(l().fingerprintRunCheck).first);
    expect(find.text(l().fingerprintRisk(1)), findsOneWidget);
    await tap(tester, find.text(_ownIp));
    expect(find.textContaining(l().fingerprintDirectTip), findsOneWidget);
    await tap(tester, find.text(l().confirm));

    await tap(tester, find.byTooltip(l().fingerprintCheckAgain));
    expect(find.textContaining('ipify.org'), findsNothing);
  });

  testWidgets('no address shows once addresses are hidden', (tester) async {
    await open(
      tester,
      hideIp: true,
      leaks: const Exposure(
        v4: (direct: _ownIp, proxied: _exitIp),
        v6: (direct: '2001:db8::4', proxied: null),
        resolver: '198.51.100.53',
        resolverCountry: 'US',
      ),
      browser: () => _Browser(
        result: const BrowserFingerprint(v4: _exitIp, webRtc: [_ownIp]),
      ),
    );
    await check(tester, find.text(l().fingerprintRunCheck).first);
    await check(tester, find.text(l().fingerprintRunCheck));

    expect(find.textContaining('198.51.100.'), findsNothing);
    expect(find.textContaining(_exitIp), findsNothing);
    expect(find.textContaining('2001:db8'), findsNothing);

    await tap(tester, find.text(l().fingerprintWebRtc));
    expect(find.textContaining(l().fingerprintWebRtcTip), findsOneWidget);
    expect(find.textContaining(_ownIp), findsNothing);
  });

  testWidgets('a browser that sends nothing back is reported', (tester) async {
    await open(
      tester,
      browser: () => _Browser(outcome: BrowserCheckOutcome.unanswered),
    );

    await check(tester, find.text(l().fingerprintRunCheck).last);

    expect(find.text(l().fingerprintBrowserNoAnswer), findsOneWidget);
  });

  testWidgets('coming back from the system settings reads them again', (
    tester,
  ) async {
    await open(tester);
    host.identity = _koreanMac;

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();

    expect(find.text(l().fingerprintGood), findsOneWidget);
  });

  group('privacy', () {
    setUp(
      () => host.identity = const SystemIdentity(
        timeZone: 'Asia/Seoul',
        languages: ['ko-KR'],
        region: 'ko-KR',
        isLocationOn: true,
        computerName: "Alex's Mac",
        ownerNames: ['Alex'],
        inputMethods: [(id: 'sogou', name: 'Sogou', language: 'zh-Hans')],
        hasPersonalizedAds: true,
      ),
    );

    testWidgets('the location shows its apps, then hands over', (tester) async {
      host.apps = ['Browser', 'Maps'];
      await open(tester);
      final button = find.widgetWithText(
        TextButton,
        l().fingerprintLocationApps,
      );

      await tap(tester, find.text(l().fingerprintLocation));
      expect(find.textContaining(l().fingerprintLocationTip), findsOneWidget);
      expect(find.textContaining('Maps'), findsNothing);
      await tap(tester, button);
      expect(find.text('Browser\nMaps'), findsOneWidget);
      await tap(tester, find.text(l().fingerprintOpenSettings));
      expect(host.changes, ['settings']);

      host.locksLocationApps = false;
      await tap(tester, find.text(l().fingerprintLocation));
      expect(find.textContaining('Browser\nMaps'), findsOneWidget);
      expect(button, findsNothing);
    });

    testWidgets('a list the system keeps to itself is told as such', (
      tester,
    ) async {
      await open(tester);
      Future<void> ask() async {
        await tap(tester, find.text(l().fingerprintLocation));
        await tap(tester, find.text(l().fingerprintLocationApps));
      }

      host.apps = null;
      await ask();
      expect(find.text(l().fingerprintOpenSettings), findsNothing);

      host.appsFailure = const ProcessException('osascript', [], 'denied');
      await ask();
      expect(find.text(l().fingerprintLocationAppsRefused), findsOneWidget);
    });

    testWidgets('the computer takes a name that says nothing', (tester) async {
      await open(tester);

      await tap(tester, find.text("Alex's Mac"));
      expect(
        find.textContaining(l().fingerprintComputerNameTip),
        findsOneWidget,
      );
      await tap(tester, find.text(l().fingerprintRename));
      await tester.enterText(find.byType(EditableText), "a'b");
      await tap(tester, find.text(l().submit));
      expect(find.text(l().fingerprintComputerNameInvalid), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'MacBook Pro');
      await tap(tester, find.text(l().submit));

      expect(host.changes, ['computer name MacBook Pro']);
      expect(find.text('MacBook Pro'), findsOneWidget);
    });

    testWidgets('personalized ads go off once agreed to', (tester) async {
      await open(tester);

      await tap(tester, find.text(l().fingerprintAdTracking));
      await tap(tester, find.text(l().turnOff));
      expect(host.changes, ['ads off']);

      await tap(tester, find.text(l().fingerprintAdTracking));
      expect(find.text(l().turnOff), findsNothing);
    });

    testWidgets('an input method tells who reads along', (tester) async {
      await open(tester);

      await tap(tester, find.text('Sogou'));
      expect(
        find.textContaining(l().fingerprintOnlineInputTip),
        findsOneWidget,
      );
      expect(
        find.textContaining(l().fingerprintChineseInputTip),
        findsOneWidget,
      );
    });

    testWidgets('an added root certificate is explained, then removed', (
      tester,
    ) async {
      const RootCertificate wifi = RootCertificate(
        id: '1',
        name: 'campus-wifi',
        isForWeb: false,
        isShared: false,
      );
      const RootCertificate channel = RootCertificate(
        id: '2',
        name: 'Scholar Root CA v1',
        isForWeb: true,
        isShared: true,
      );
      host.identity = const SystemIdentity(rootCertificates: [wifi, channel]);
      await open(tester);

      await tap(tester, find.text(l().fingerprintRootChannel));
      expect(find.text(l().fingerprintRootsForOther), findsOneWidget);
      await tap(tester, find.text(channel.name));
      expect(
        find.textContaining(l().fingerprintRootChannelTip),
        findsOneWidget,
      );
      await tap(tester, find.text(l().delete));
      expect(host.changes, ['root ${channel.name}']);

      await tap(tester, find.text(l().fingerprintRootsAdded(1)));
      expect(find.textContaining(l().fingerprintRootOtherTip), findsOneWidget);
      await tap(tester, find.text(l().cancel));
      expect(host.changes, hasLength(1));

      await tap(tester, find.text(l().fingerprintRootsAdded(1)));
      await tap(tester, find.text(l().delete));
      expect(find.text(l().fingerprintNotFound), findsOneWidget);
      await tap(tester, find.text(l().fingerprintRoots));
      expect(find.text(l().delete), findsNothing);
    });

    testWidgets('a certificate says whose it is and whether it fits', (
      tester,
    ) async {
      host.identity = SystemIdentity(
        rootCertificates: [
          RootCertificate(
            id: '1',
            name: 'Office Wi-Fi',
            isForWeb: false,
            isShared: false,
            organization: 'Example Inc.',
            countryCode: 'US',
            until: DateTime(2036, 10, 23),
          ),
          const RootCertificate(
            id: '2',
            name: 'campus-wifi',
            isForWeb: false,
            isShared: false,
            countryCode: 'KR',
          ),
        ],
      );
      await open(tester);
      expect(flag('US'), findsOneWidget);

      await tap(tester, find.text(l().fingerprintRootsAdded(2)));
      final facts = [
        'Example Inc.',
        'United States',
        l().fingerprintRootUntil('2036-10-23'),
      ].join(' · ');
      expect(find.text(facts), findsOneWidget);
      await tap(tester, find.text('Office Wi-Fi'));
      expect(
        find.textContaining(
          l().fingerprintRootForeignTip('United States', 'South Korea'),
        ),
        findsOneWidget,
      );
      await tap(tester, find.text(l().cancel));

      await tap(tester, find.text(l().fingerprintRootsAdded(2)));
      await tap(tester, find.text('campus-wifi'));
      expect(
        find.textContaining(l().fingerprintRootLocalTip('South Korea')),
        findsOneWidget,
      );
    });

    testWidgets('the browser of the academic channel is told of first', (
      tester,
    ) async {
      host.identity = const SystemIdentity(
        browsers: [(id: 'open', name: 'Open浏览器')],
        rootCertificates: [
          RootCertificate(
            id: '1',
            name: 'campus-wifi',
            isForWeb: false,
            isShared: false,
          ),
        ],
      );
      await open(tester);

      await tap(tester, find.text(l().fingerprintRootChannel));
      expect(find.text(l().fingerprintRootBrowserTip), findsOneWidget);
      expect(find.text('campus-wifi'), findsNothing);
      await tap(tester, find.widgetWithText(TextButton, l().fingerprintRoots));
      expect(find.text('campus-wifi'), findsOneWidget);
    });

    testWidgets('the computer name goes with the hidden addresses', (
      tester,
    ) async {
      await open(tester, hideIp: true);
      expect(find.textContaining('Alex'), findsNothing);
    });
  });

  testWidgets('every width fits the rows', (tester) async {
    for (final width in [360.0, 860.0, 1600.0]) {
      await open(tester, size: Size(width, 900), type: IpType.hosting);
      expect(tester.takeException(), isNull, reason: '$width');
    }
  });

  group('host diagnostics sections and actions', () {
    testWidgets('hides network and security sections when reader is null', (
      tester,
    ) async {
      await open(tester);
      expect(find.text(l().fingerprintGroupNetwork), findsNothing);
      expect(find.text(l().fingerprintGroupSecurity), findsNothing);
    });

    testWidgets('macOS/Linux shows network hosts & env and hides security', (
      tester,
    ) async {
      final launched = <Uri>[];
      final reader = _TestDiagnosticsReader(
        const HostDiagnostics(
          hostsOverrides: [
            HostOverride(domain: 'claude.ai', ip: '127.0.0.1', line: 4),
          ],
        ),
      );
      await open(
        tester,
        diagnosticsReader: reader,
        openUri: (uri) async {
          launched.add(uri);
          return true;
        },
      );

      expect(find.text(l().fingerprintGroupNetwork), findsOneWidget);
      expect(find.text(l().fingerprintGroupSecurity), findsNothing);
      expect(find.text(l().fingerprintHostsFile), findsOneWidget);
      expect(find.text(l().fingerprintProxyEnv), findsOneWidget);
      expect(find.text(l().fingerprintListeningPorts), findsNothing);

      await tap(tester, find.text('claude.ai'));
      expect(find.textContaining('claude.ai → 127.0.0.1 (L4)'), findsOneWidget);
      await tap(tester, find.text(l().fingerprintOpenFolder));
      expect(launched, [Uri.directory('/etc', windows: false)]);
    });

    const emulator = HostSoftware(
      id: 'mumu',
      name: 'MuMu Player',
      chineseName: '木木模拟器',
      kind: SoftwareKind.emulator,
      path: '/Applications/Games/MuMuPlayer.app',
    );
    const container = HostSoftware(
      id: 'orbstack',
      name: 'OrbStack',
      kind: SoftwareKind.devTool,
      isRunning: true,
    );

    testWidgets('a program shows its icon and leads to where it is removed', (
      tester,
    ) async {
      final launched = <Uri>[];
      Future<void> openWith(HostDiagnostics diagnostics) => open(
        tester,
        diagnosticsReader: _TestDiagnosticsReader(diagnostics),
        openUri: (uri) async {
          launched.add(uri);
          return true;
        },
      );

      await openWith(
        const HostDiagnostics(
          remoteAccess: RemoteAccessStatus(),
          software: [container, emulator],
        ),
      );
      expect(find.text(l().fingerprintGroupSoftware), findsOneWidget);
      expect(
        tester
            .widgetList<SoftwareIcon>(find.byType(SoftwareIcon))
            .map((icon) => icon.software.id),
        ['mumu', 'orbstack'],
      );

      await tap(tester, find.text('MuMu Player'));
      expect(
        find.textContaining(l().fingerprintSoftwareScopeTip),
        findsOneWidget,
      );
      await tap(tester, find.text(l().fingerprintSoftwareUninstall));
      expect(launched, [Uri.directory('/Applications/Games', windows: false)]);

      await tap(tester, find.text('OrbStack'));
      expect(find.text(l().fingerprintSoftwareUninstall), findsNothing);
    });

    testWidgets('Windows removes a program in its settings', (tester) async {
      final launched = <Uri>[];
      await open(
        tester,
        diagnosticsReader: _TestDiagnosticsReader(
          const HostDiagnostics(
            ntp: NtpStatus(serviceRunning: true),
            software: [emulator],
          ),
        ),
        openUri: (uri) async {
          launched.add(uri);
          return true;
        },
      );
      await tap(tester, find.text('MuMu Player'));
      await tap(tester, find.text(l().fingerprintSoftwareUninstall));
      expect(launched, [Uri.parse('ms-settings:appsfeatures')]);
    });

    testWidgets('a computer without any says so', (tester) async {
      await open(
        tester,
        diagnosticsReader: _TestDiagnosticsReader(
          const HostDiagnostics(software: []),
        ),
      );
      expect(find.text(l().fingerprintSoftware), findsOneWidget);
      expect(find.byType(SoftwareTile), findsNothing);
    });

    testWidgets('Windows renders all 12 checks and runs confirmed actions', (
      tester,
    ) async {
      final launched = <Uri>[];
      final reader = _TestDiagnosticsReader(
        const HostDiagnostics(
          hostsOverrides: [
            HostOverride(domain: 'api.anthropic.com', ip: '127.0.0.1', line: 9),
          ],
          envFlags: [
            EnvFlag(
              name: 'HTTP_PROXY',
              scope: EnvScope.user,
              category: EnvFlagCategory.proxy,
              redactedPreview: 'http://127.0.0.1:7890',
            ),
          ],
          chineseDnsServers: [
            AdapterDns(adapter: 'Wi-Fi', servers: ['114.114.114.114']),
          ],
          ntp: NtpStatus(
            serviceRunning: true,
            server: 'ntp.aliyun.com,0x9',
            isChineseNtp: true,
          ),
          remoteAccess: RemoteAccessStatus(rdpEnabled: true),
          security: WindowsSecurityPosture(
            testSigning: true,
            kmsHost: '127.0.0.1:1688',
            isLocalKms: true,
            developerMode: true,
            thirdPartyAv: [SecuritySuite(name: '360Safe', isChinese: true)],
            isBuiltinAdmin: true,
          ),
          hardware: WindowsHardwarePosture(
            vmIndicators: ['VMware'],
            tpmPresent: false,
            uptimeHours: 8,
            hasBattery: false,
          ),
        ),
      );

      await open(
        tester,
        size: const Size(1400, 2200),
        diagnosticsReader: reader,
        localPortClosed: false,
        networkSetting: const NetworkProps(localPort: true),
        openUri: (uri) async {
          launched.add(uri);
          return true;
        },
      );

      expect(find.text(l().fingerprintGroupNetwork), findsOneWidget);
      expect(find.text(l().fingerprintGroupSecurity), findsOneWidget);

      await tap(tester, find.text(l().fingerprintHostsFile));
      await tap(tester, find.text(l().fingerprintOpenFolder));
      expect(
        launched.last,
        Uri.directory(r'C:\Windows\System32\drivers\etc', windows: true),
      );

      await tap(tester, find.text(l().fingerprintListeningPorts));
      await tap(tester, find.text(l().fingerprintListeningPortsCloseOwn));
      expect(find.text(l().fingerprintChanged), findsOneWidget);

      await tap(tester, find.text(l().fingerprintProxyEnv));
      await tap(tester, find.text(l().fingerprintProxyEnvClear));
      expect(reader.removed, ['HTTP_PROXY']);

      await tap(tester, find.text(l().fingerprintNtp));
      await tap(tester, find.text(l().fingerprintOpenSettings));
      expect(launched.last, Uri.parse('ms-settings:dateandtime'));

      await tap(tester, find.text(l().fingerprintRemoteAccess));
      await tap(tester, find.text(l().fingerprintOpenSettings));
      expect(launched.last, Uri.parse('ms-settings:remotedesktop'));

      await tap(tester, find.text(l().fingerprintWindowsSecurity));
      await tap(tester, find.text(l().fingerprintOpenSettings));
      expect(launched.last, Uri.parse('windowsdefender://threatsettings'));

      await tap(tester, find.text(l().fingerprintWindowsLicense));
      await tap(tester, find.text(l().fingerprintOpenSettings));
      expect(launched.last, Uri.parse('ms-settings:activation'));

      await tap(tester, find.text(l().fingerprintWindowsDevInsider));
      await tap(tester, find.text(l().fingerprintOpenSettings));
      expect(launched.last, Uri.parse('ms-settings:developers'));

      final readsBeforeResume = reader.reads;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(reader.reads, greaterThan(readsBeforeResume));
    });
  });
}

class _TestDiagnosticsReader implements HostDiagnosticsReader {
  _TestDiagnosticsReader(this.diagnostics);

  HostDiagnostics diagnostics;
  int reads = 0;
  final removed = <String>[];

  @override
  Future<HostDiagnostics> readDiagnostics() async {
    reads++;
    return diagnostics;
  }

  @override
  Future<SessionActivity> readSessionActivity() async =>
      const SessionActivity();

  @override
  Future<List<String>> removeUserEnvVars(List<String> names) async {
    removed.addAll(names);
    diagnostics = HostDiagnostics(
      hostsOverrides: diagnostics.hostsOverrides,
      listeningPorts: diagnostics.listeningPorts,
      envFlags: const [],
      chineseDnsServers: diagnostics.chineseDnsServers,
      extraVirtualAdapters: diagnostics.extraVirtualAdapters,
      ntp: diagnostics.ntp,
      remoteAccess: diagnostics.remoteAccess,
      security: diagnostics.security,
      hardware: diagnostics.hardware,
      software: diagnostics.software,
    );
    return List<String>.of(names);
  }
}
