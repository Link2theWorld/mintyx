import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/about.dart';
import 'package:fl_clash/views/dashboard/widgets/profile_detail.dart';
import 'package:fl_clash/views/profiles/profiles.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../helpers/app_paths.dart';
import '../helpers/fake_concord.dart';
import '../helpers/preferences.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

void main() {
  late ProviderContainer container;
  late LoopbackHttpOverrides network;
  final profiles = [
    for (final name in ['a', 'b'])
      Profile.normal(label: name, url: 'https://$name.example.com/token'),
  ];

  setUpAll(() async {
    final home = Directory.systemTemp.createTempSync('direct-access-view-');
    addTearDown(() => home.deleteSync(recursive: true));
    await useAppPaths(home);
  });

  setUp(() async {
    globalState.packageInfo = PackageInfo(
      appName: 'Myntra',
      packageName: 'com.follow.clash',
      version: '1.0.0',
      buildNumber: '1',
    );
    await mockPreferences();
  });

  Future<void> pumpStopped(WidgetTester tester, Widget view) async {
    const size = Size(1200, 1000);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = (await tester.runAsync(
      () => HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    ))!;
    addTearDown(() => server.close(force: true));
    server.listen((request) {
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'tag_name': 'v0.0.1'}))
        ..close();
    });
    final core = CoreController.concord('not-launched');
    addTearDown(core.close);
    container = ProviderContainer(
      overrides: [
        coreHandlerProvider.overrideWithValue(core),
        strictModeSupportedProvider.overrideWithValue(true),
        profilesProvider.overrideWith(() => TestProfiles(profiles)),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = size;
    network = LoopbackHttpOverrides(container, server.port)..install();
    request.attach(container.read);
    addTearDown(() => request.attach(null));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(locale: const Locale('zh'), child: view),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('an update check by hand says who will see the real IP', (
    tester,
  ) async {
    await pumpStopped(tester, const AboutView());
    final l = currentAppLocalizations;
    final button = find.text(l.checkUpdate);

    await tap(tester, button);
    expect(find.text('不连接就检查，GitHub 会看到你的真实 IP。'), findsOne);
    await tap(tester, find.text(l.cancel));
    expect(find.text(l.goDirectOnce), findsNothing);
    expect(network.connections, isEmpty);

    await tap(tester, button);
    await tap(tester, find.text(l.goDirectOnce));
    final current = find.text(l.checkUpdateError);
    for (var i = 0; i < 40 && current.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(current, findsOne);
    expect(network.connections, [(host: 'api.github.com', proxied: false)]);
  });

  testWidgets('strict mode is named, never the raw error', (tester) async {
    await pumpStopped(tester, const AboutView());
    container.read(strictModeProvider.notifier).value = true;

    await tap(tester, find.text(currentAppLocalizations.checkUpdate));

    expect(find.textContaining('严格模式拦住了网络'), findsOne);
    expect(find.textContaining('Exception'), findsNothing);
    expect(find.text(currentAppLocalizations.goDirectOnce), findsNothing);
    expect(network.connections, isEmpty);
  });

  testWidgets('refreshing every subscription asks a single time', (
    tester,
  ) async {
    await pumpStopped(tester, const ProfilesView());
    final l = currentAppLocalizations;
    final update = find.byTooltip(l.update);

    await tap(tester, update);
    expect(find.text('不连接就刷新，服务商会看到你的真实 IP。'), findsOne);
    await tap(tester, find.text(l.cancel));
    expect(find.text(l.goDirectOnce), findsNothing);
    expect(network.connections, isEmpty);

    await tap(tester, update);
    await tap(tester, find.text(l.goDirectOnce));
    bool refreshing() => container.read(updatingKeysProvider).isNotEmpty;
    expect(refreshing(), isTrue);
    for (var i = 0; i < 100 && refreshing(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(refreshing(), isFalse);
    expect(find.text(l.goDirectOnce), findsNothing);
    expect(
      {for (final to in network.connections) to.host},
      {'a.example.com', 'b.example.com'},
    );
  });

  testWidgets('strict mode stops a refresh of every subscription', (
    tester,
  ) async {
    await pumpStopped(tester, const ProfilesView());
    container.read(strictModeProvider.notifier).value = true;
    await tap(tester, find.byTooltip(currentAppLocalizations.update));
    expect(find.textContaining('严格模式拦住了网络'), findsOne);
    expect(find.text(currentAppLocalizations.goDirectOnce), findsNothing);
    expect(network.connections, isEmpty);
  });

  testWidgets('a second tap raises no second question', (tester) async {
    await pumpStopped(
      tester,
      Consumer(
        builder: (_, ref, _) => GestureDetector(
          onTap: () {
            syncProfile(ref, profiles[0]);
            syncProfile(ref, profiles[1]);
          },
          child: const Text('sync'),
        ),
      ),
    );

    await tap(tester, find.text('sync'));
    expect(find.text(currentAppLocalizations.goDirectOnce), findsOne);
    await tap(tester, find.text(currentAppLocalizations.cancel));
    expect(find.text(currentAppLocalizations.goDirectOnce), findsNothing);
    expect(network.connections, isEmpty);
  });
}
