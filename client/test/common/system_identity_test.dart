import 'dart:io';

import 'package:fl_clash/common/root_certificates.dart';
import 'package:fl_clash/common/system_identity.dart';
import 'package:flutter_test/flutter_test.dart';

ProcessResult _ok([String stdout = '']) => ProcessResult(1, 0, stdout, '');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a language tag splits into its language, script and region', () {
    expect(splitLanguageTag('zh-Hant-TW'), (
      language: 'zh',
      script: 'Hant',
      region: 'TW',
    ));
    expect(splitLanguageTag('en_kr@calendar=buddhist').region, 'KR');
    expect(splitLanguageTag('fr'), (
      language: 'fr',
      script: null,
      region: null,
    ));
  });

  group('macOS', () {
    late Directory home;
    late Link localTime;
    final commands = <List<String>>[];
    final answers = <String, String>{};

    Future<ProcessResult> run(String executable, List<String> arguments) async {
      commands.add([executable, ...arguments]);
      final answer = answers[arguments.last];
      return arguments.first == 'read' && answer == null
          ? ProcessResult(1, 1, '', 'does not exist')
          : _ok(answer ?? '');
    }

    setUp(() async {
      commands.clear();
      answers.clear();
      home = await Directory.systemTemp.createTemp('identity');
      localTime = Link('${home.path}/localtime');
      await localTime.create('/var/db/timezone/zoneinfo/Asia/Seoul');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            MacOSIdentityHost.channel,
            (call) async => switch (call.method) {
              'read' => {
                'browsers': [
                  {'id': 'com.apple.Safari', 'name': 'Safari'},
                  {'id': 'com.google.Chrome', 'name': 'Chrome'},
                ],
                'current': 'com.google.Chrome',
              },
              'set' => call.arguments == 'com.apple.Safari',
              _ => null,
            },
          );
    });

    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MacOSIdentityHost.channel, null);
      await home.delete(recursive: true);
    });

    test('reads what the system tells every app', () async {
      answers.addAll({
        'Active': '1\n',
        'AppleLanguages': '(\n    "en-KR",\n    "zh-Hans-KR"\n)\n',
        'AppleLocale': 'en_KR@calendar=gregorian\n',
      });

      final identity = await MacOSIdentityHost(
        run: run,
        localTime: localTime.path,
      ).read();

      expect(identity.timeZone, 'Asia/Seoul');
      expect(identity.automaticTimeZone, isTrue);
      expect(identity.languages, ['en-KR', 'zh-Hans-KR']);
      expect(identity.region, 'en-KR');
      expect(identity.browser?.name, 'Chrome');
      expect(identity.browsers, hasLength(2));
    });

    test('reads the privacy settings, and only those that are there', () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        MacOSIdentityHost.privacyChannel,
        (_) async => {
          'location': true,
          'inputMethods': [
            {'id': 'pinyin', 'name': 'Pinyin', 'language': 'zh-Hans'},
            {'id': 'bare', 'name': 'Bare'},
          ],
        },
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          MacOSIdentityHost.privacyChannel,
          null,
        ),
      );
      answers.addAll({
        'ComputerName': "Alex's Mac\n",
        '-F': 'Alex Kimura\n',
        'allowApplePersonalizedAdvertising': '0\n',
      });
      final host = MacOSIdentityHost(run: run, userName: 'alex');

      final identity = await host.read();
      expect(identity.isLocationOn, isTrue);
      expect(identity.computerName, "Alex's Mac");
      expect(identity.ownerNames, ['Alex Kimura', 'alex']);
      expect(identity.inputMethods, [
        (id: 'pinyin', name: 'Pinyin', language: 'zh-Hans'),
        (id: 'bare', name: 'Bare', language: null),
      ]);
      expect(identity.hasPersonalizedAds, isFalse);

      answers.clear();
      messenger.setMockMethodCallHandler(
        MacOSIdentityHost.privacyChannel,
        null,
      );
      final bare = await host.read();
      expect(bare.isLocationOn, isNull);
      expect(bare.computerName, isNull);
      expect(bare.inputMethods, isNull);
      expect(bare.hasPersonalizedAds, isNull);
    });

    test('a root certificate goes once the person agrees', () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final shared = 'B' * 64;
      final asked = <Object?>[];
      final commands = <String>[];
      Object? certificate = {'data': 'TUlJ', 'identity': false};
      var agrees = true;
      messenger.setMockMethodCallHandler(MacOSIdentityHost.rootsChannel, (
        call,
      ) async {
        if (call.method == 'read') {
          return [
            {'id': 'A', 'name': 'Wi-Fi', 'web': false, 'shared': false},
            {'id': shared, 'name': 'Proxy', 'web': true, 'shared': true},
          ];
        }
        asked.add((call.method, (call.arguments as Map)['id']));
        return call.method == 'shared' ? certificate : agrees;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          MacOSIdentityHost.rootsChannel,
          null,
        ),
      );
      final host = MacOSIdentityHost(
        run: run,
        readAsAdministrator: (command, prompt) async {
          final path = RegExp("-d '([^']+)'").firstMatch(command)![1]!;
          expect(File(path).readAsStringSync(), 'MII');
          commands.add(command);
          return agrees ? '' : null;
        },
      );
      Future<SystemChange> remove(RootCertificate root) =>
          host.removeRootCertificate(root, prompt: '');

      final roots = await host.rootCertificates();
      expect(roots, [
        const RootCertificate(
          id: 'A',
          name: 'Wi-Fi',
          isForWeb: false,
          isShared: false,
        ),
        RootCertificate(
          id: shared,
          name: 'Proxy',
          isForWeb: true,
          isShared: true,
        ),
      ]);
      expect((await host.read()).rootCertificates, roots);
      expect(await remove(roots!.first), SystemChange.done);
      expect(commands, isEmpty);
      expect(await remove(roots.last), SystemChange.done);
      expect(asked, [('remove', 'A'), ('shared', shared)]);
      expect(commands.single, contains('delete-certificate -Z $shared '));
      final path = RegExp("-d '([^']+)'").firstMatch(commands.single)![1]!;
      expect(File(path).parent.existsSync(), isFalse);

      certificate = {'data': 'TUlJ', 'identity': true};
      expect(await remove(roots.last), SystemChange.done);
      expect(commands.last, isNot(contains('delete-certificate')));

      agrees = false;
      expect(await remove(roots.first), SystemChange.declined);
      expect(await remove(roots.last), SystemChange.declined);
      certificate = null;
      expect(await remove(roots.last), SystemChange.done);
    });

    test('a computer name is reported only once the system holds it', () async {
      var agrees = true;
      final host = MacOSIdentityHost(
        run: run,
        runAsAdministrator: (_, _) async => agrees,
      );
      Future<SystemChange> rename() =>
          host.setComputerName('MacBook Pro', prompt: '');

      await expectLater(rename(), throwsA(isA<ProcessException>()));
      answers['ComputerName'] = 'MacBook Pro\n';
      expect(await rename(), SystemChange.done);
      agrees = false;
      expect(await rename(), SystemChange.declined);
    });

    test('a plain name is that of the model', () async {
      final host = MacOSIdentityHost(run: run);
      expect(await host.plainComputerName(), 'Mac');
      answers['SPHardwareDataType'] = '      Model Name: MacBook Air\n';
      expect(await host.plainComputerName(), 'MacBook Air');
    });

    test('personalized ads go off without a password', () async {
      await MacOSIdentityHost(run: run).turnOffPersonalizedAds();
      expect(commands.single.skip(1), [
        'write',
        'com.apple.AdLib',
        'allowApplePersonalizedAdvertising',
        '-bool',
        'false',
      ]);
    });

    test('the list of apps takes the password dialog', () async {
      String? clients;
      final opened = <Uri>[];
      final host = MacOSIdentityHost(
        run: run,
        readAsAdministrator: (_, _) async => clients,
        openSettings: (uri) async {
          opened.add(uri);
          return true;
        },
      );
      expect(host.locksLocationApps, isTrue);
      expect(await host.locationApps(prompt: ''), isNull);
      clients = '<dict/>';
      expect(await host.locationApps(prompt: ''), isEmpty);
      await host.openLocationSettings();
      expect(opened.single.query, 'Privacy_LocationServices');
    });

    test('the country it was made for ends its model number', () {
      String? of(String region) => MacOSIdentityHost.parseSalesCountry(
        '    "model" = <"Mac17,2">\n    "region-info" = <$region>\n',
      );

      expect(of('43482f4100000000'), 'CN');
      expect(of('"KH/A"'), 'KR');
      expect(of('"QQ/A"'), isNull);
      expect(MacOSIdentityHost.parseSalesCountry(''), isNull);
    });

    test('missing settings leave their fields empty', () async {
      final identity = await MacOSIdentityHost(
        run: run,
        localTime: '${home.path}/none',
      ).read();

      expect(identity.timeZone, isNull);
      expect(identity.automaticTimeZone, isFalse);
      expect(identity.languages, isEmpty);
      expect(identity.region, isNull);
    });

    test('a new language leads and takes the others to its region', () async {
      answers['AppleLanguages'] = '(\n    "en-KR",\n    "zh-Hans-KR"\n)\n';

      await MacOSIdentityHost(run: run).setLanguage('zh-Hant-TW');

      expect(commands.skip(1).map((command) => command.skip(3)), [
        ['AppleLanguages', '-array', 'zh-Hant-TW', 'en-TW', 'zh-Hans-TW'],
        ['AppleLocale', 'zh-Hant_TW'],
      ]);
      expect(MacOSIdentityHost.reorderLanguages(['en-KR', 'ko-KR'], 'en-US'), [
        'en-US',
        'ko-US',
      ]);
    });

    test('a time zone is reported only once the system holds it', () async {
      String? shell;
      var applies = true;
      final host = MacOSIdentityHost(
        run: run,
        localTime: localTime.path,
        runAsAdministrator: (command, _) async {
          shell = command;
          if (applies) {
            final zone = command.contains('Monaco') ? 'Rome' : 'Paris';
            await localTime.update('/var/db/timezone/zoneinfo/Europe/$zone');
          }
          return true;
        },
      );

      expect(
        await host.setTimeZone('Europe/Paris', prompt: ''),
        SystemChange.done,
      );
      expect(shell, contains('-settimezone Europe/Paris'));

      expect(
        await host.setTimeZone('Europe/Monaco', prompt: ''),
        SystemChange.done,
        reason: 'the system may keep another name of the place',
      );

      applies = false;
      await expectLater(
        host.setTimeZone('Asia/Tokyo', prompt: ''),
        throwsA(isA<ProcessException>()),
      );
    });

    test('turning the password dialog down changes nothing', () async {
      final host = MacOSIdentityHost(
        run: run,
        localTime: localTime.path,
        runAsAdministrator: (_, _) async => false,
      );

      expect(
        await host.setTimeZone('Europe/Paris', prompt: ''),
        SystemChange.declined,
      );
    });

    test('nothing but a zone name reaches the administrator shell', () {
      for (final zone in ['a; reboot', r'$(id)', "x'y", 'a b', '']) {
        expect(
          () => MacOSIdentityHost.timeZoneShell(zone),
          throwsArgumentError,
        );
      }
      expect(
        MacOSIdentityHost.timeZoneShell('America/Port-au-Prince'),
        contains('-settimezone America/Port-au-Prince; '),
      );
    });

    test('a zone the system tool passed over is linked by hand', () async {
      final seoul = File('${home.path}/Seoul')..writeAsStringSync('KST');
      final saigon = File('${home.path}/Saigon')..writeAsStringSync('ICT');
      final alias = '${home.path}/Ho_Chi_Minh';
      Process.runSync('/bin/ln', [saigon.path, alias]);
      Future<String> link(String file) async {
        final result = await Process.run('/bin/sh', [
          '-c',
          MacOSIdentityHost.linkShell(file, localTime.path),
        ]);
        expect(result.exitCode, 0, reason: '${result.stderr}');
        return localTime.target();
      }

      await localTime.update(seoul.path);
      expect(await link(saigon.path), saigon.path);
      expect(await link(alias), saigon.path, reason: 'the same clock already');
      expect(await link('${home.path}/Mars'), saigon.path);
    }, skip: Platform.isWindows);

    test('the system prompt decides whether the browser changes', () async {
      final host = MacOSIdentityHost(run: run);

      expect(
        await host.setBrowser((id: 'com.apple.Safari', name: 'Safari')),
        SystemChange.done,
      );
      expect(
        await host.setBrowser((id: 'org.mozilla.firefox', name: 'Firefox')),
        SystemChange.declined,
      );
    });
  });

  group('Windows', () {
    const answer =
        '{"timeZone":"Korea Standard Time","automatic":true,'
        '"languages":["ko","en-US"],"region":"ko-KR","browsers":['
        '{"id":"ChromeHTML","name":"Google Chrome","key":"Google Chrome",'
        '"machine":true},'
        '{"id":"FirefoxURL-1","name":"Firefox","key":"Firefox-1",'
        '"machine":false},'
        '{"id":"ChromeHTML","name":"Again","key":"Again","machine":true}]}';
    final scripts = <Map<String, String>>[];
    final tools = <List<String>>[];
    final opened = <Uri>[];

    WindowsIdentityHost host({ProcessResult? result}) => WindowsIdentityHost(
      run: (_, environment) async {
        scripts.add(environment);
        return result ?? _ok(answer);
      },
      runTool: (executable, arguments) async {
        tools.add([executable, ...arguments]);
        return _ok();
      },
      readBrowserId: () => 'ChromeHTML',
      ianaZoneOf: (zone) => zone == 'Korea Standard Time' ? 'Asia/Seoul' : null,
      windowsZoneOf: (zone) =>
          zone == 'Asia/Seoul' ? 'Korea Standard Time' : null,
      openSettings: (uri) async {
        opened.add(uri);
        return true;
      },
    );

    setUp(() {
      scripts.clear();
      tools.clear();
      opened.clear();
    });

    test('reads the answer once per browser', () async {
      final identity = await host().read();

      expect(identity.timeZone, 'Asia/Seoul');
      expect(identity.automaticTimeZone, isTrue);
      expect(identity.languages, ['ko', 'en-US']);
      expect(identity.region, 'ko-KR');
      expect(identity.browser?.name, 'Google Chrome');
      expect(identity.browsers.map((browser) => browser.name), [
        'Google Chrome',
        'Firefox',
      ]);
    });

    test('a failed script is an error, not an empty answer', () async {
      await expectLater(
        host(result: ProcessResult(1, 1, '', 'denied')).read(),
        throwsA(isA<ProcessException>()),
      );
    });

    test('a time zone goes by the name Windows gives it', () async {
      expect(
        await host().setTimeZone('Asia/Seoul', prompt: ''),
        SystemChange.done,
      );
      expect(tools, [
        ['tzutil', '/s', 'Korea Standard Time'],
      ]);
      await expectLater(
        host().setTimeZone('Mars/Base', prompt: ''),
        throwsA(isA<ProcessException>()),
      );
    });

    test('Chinese goes by the tag Windows formats dates with', () async {
      await host().setLanguage('zh-Hant-TW');
      await host().setLanguage('en-US');

      expect(scripts.map((environment) => environment['MYNTRA_LANGUAGE']), [
        'zh-TW',
        'en-US',
      ]);
    });

    test('a browser is picked on its own settings page', () async {
      final windows = host();
      final identity = await windows.read();
      for (final browser in identity.browsers) {
        expect(await windows.setBrowser(browser), SystemChange.handedOver);
      }
      await windows.setBrowser((id: 'gone', name: 'Gone'));

      expect(opened.map((uri) => uri.toString()), [
        'ms-settings:defaultapps?registeredAppMachine=Google%20Chrome',
        'ms-settings:defaultapps?registeredAppUser=Firefox-1',
        'ms-settings:defaultapps',
      ]);
    });
  });

  group('Windows privacy', () {
    test('reads the settings, and only those that are there', () async {
      Future<SystemIdentity> read(String answer) => WindowsIdentityHost(
        run: (_, _) async => _ok(answer),
        readBrowserId: () => null,
      ).read();

      final identity = await read(
        '{"location":false,"computerName":"DESKTOP-1","owners":["Alex"],'
        '"ads":true,"inputMethods":[{"id":"0804:{1}{2}","name":"Pinyin",'
        '"language":"zh-Hans-CN"}]}',
      );
      expect(identity.isLocationOn, isFalse);
      expect(identity.computerName, 'DESKTOP-1');
      expect(identity.ownerNames, ['Alex']);
      expect(identity.hasPersonalizedAds, isTrue);
      expect(identity.inputMethods?.single.language, 'zh-Hans-CN');

      final bare = await read('{"location":null,"ads":null}');
      expect(bare.isLocationOn, isNull);
      expect(bare.hasPersonalizedAds, isNull);
      expect(bare.inputMethods, isNull);
    });

    test('a new name waits for a restart', () async {
      int? code = 0;
      final arguments = <String>[];
      final host = WindowsIdentityHost(
        runAsAdministrator: (_, line) async {
          arguments.add(line);
          return code;
        },
      );
      Future<SystemChange> rename(String name) =>
          host.setComputerName(name, prompt: '');

      expect(await rename('DESKTOP-1'), SystemChange.doneAfterRestart);
      expect(arguments.single, contains("-NewName 'DESKTOP-1'"));
      code = null;
      expect(await rename('DESKTOP-1'), SystemChange.declined);
      code = 1;
      await expectLater(rename('PC-1'), throwsA(isA<ProcessException>()));
      await expectLater(rename("a'; b"), throwsArgumentError);
      expect(arguments, hasLength(3));
    });

    test('without the list of Microsoft only one root stands out', () async {
      const own = '{"id":"1","name":"Microsoft Root","web":true,"shared":true}';
      const channel =
          '{"id":"2","name":"Scholar Root CA v1","web":true,"shared":true}';
      Future<Iterable<String>?> names(
        String roots, {
        required bool hasList,
      }) async {
        final host = WindowsIdentityHost(
          run: (_, _) async => _ok('{"roots":[$roots],"hasRootList":$hasList}'),
          readBrowserId: () => null,
        );
        final found = await host.rootCertificates();
        expect((await host.read()).rootCertificates, found);
        return found?.map((root) => root.name);
      }

      expect(await names(own, hasList: true), ['Microsoft Root']);
      expect(await names(own, hasList: false), isNull);
      expect(await names('$own,$channel', hasList: false), [
        'Scholar Root CA v1',
      ]);
    });

    test('a root certificate counts as gone only once it is', () async {
      final id = 'A1' * 20;
      RootCertificate root({required bool isShared}) => RootCertificate(
        id: id,
        name: 'Proxy',
        isForWeb: true,
        isShared: isShared,
      );
      var left = '[]';
      int? code = 0;
      final lines = <String>[];
      final host = WindowsIdentityHost(
        run: (_, _) async => _ok('{"roots":$left}'),
        runTool: (executable, arguments) async {
          lines.add([executable, ...arguments].join(' '));
          return ProcessResult(1, code!, '', '');
        },
        runAsAdministrator: (program, line) async {
          lines.add('$program $line');
          return code;
        },
      );
      Future<SystemChange> remove({required bool isShared}) =>
          host.removeRootCertificate(root(isShared: isShared), prompt: '');

      expect(await remove(isShared: false), SystemChange.done);
      expect(await remove(isShared: true), SystemChange.done);
      expect(lines, [
        'certutil -user -delstore Root $id',
        'certutil.exe -delstore Root $id',
      ]);

      left = '[{"id":"$id","name":"Proxy","web":true,"shared":true}]';
      expect(await host.rootCertificates(), [root(isShared: true)]);
      await expectLater(
        remove(isShared: true),
        throwsA(isA<ProcessException>()),
      );
      left = 'null';
      await expectLater(
        remove(isShared: true),
        throwsA(isA<ProcessException>()),
      );

      code = null;
      expect(await remove(isShared: true), SystemChange.declined);
      code = -2147023673;
      expect(await remove(isShared: false), SystemChange.declined);
      await expectLater(
        host.removeRootCertificate(
          const RootCertificate(
            id: 'x & y',
            name: '',
            isForWeb: true,
            isShared: true,
          ),
          prompt: '',
        ),
        throwsArgumentError,
      );
    });

    test('the list of apps takes no password', () async {
      final opened = <Uri>[];
      final host = WindowsIdentityHost(
        run: (_, _) async => _ok('{"apps":["Chrome","Maps"]}'),
        openSettings: (uri) async {
          opened.add(uri);
          return true;
        },
      );
      expect(host.locksLocationApps, isFalse);
      expect(await host.locationApps(prompt: ''), ['Chrome', 'Maps']);
      await host.openLocationSettings();
      expect('${opened.single}', 'ms-settings:privacy-location');
    });
  });

  test('the machine running this answers for itself', () async {
    final host = systemIdentityHostOf(
      isMacOS: Platform.isMacOS,
      isWindows: Platform.isWindows,
    );
    final identity = await host!.read();

    expect(identity.timeZone, isNotEmpty);
    expect(identity.languages, isNotEmpty);
    expect(identity.computerName, isNotEmpty);
  }, skip: !Platform.isMacOS && !Platform.isWindows);
}
