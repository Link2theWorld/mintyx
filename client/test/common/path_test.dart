import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/concord_home.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:yaml/yaml.dart';

import '../helpers/app_paths.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;

  setUpAll(() async {
    root = Directory.systemTemp.createTempSync('path_test');
    await useAppPaths(root);
  });

  tearDownAll(() {
    if (root.existsSync()) {
      root.deleteSync(recursive: true);
    }
  });

  test('provider directories match the paths handed to the core', () async {
    const proxiesUrl = 'https://example.com/a.yaml';
    const rulesUrl = 'https://example.com/b.yaml';
    final proxiesDir = await appPath.getProviderDirPath(
      7,
      proxiesProviderDirectoryName,
    );
    final rulesDir = await appPath.getProviderDirPath(
      7,
      rulesProviderDirectoryName,
    );

    final result = await makeRealProfileTask(
      MakeRealProfileState(
        profilesPath: await appPath.profilesPath,
        profileId: 7,
        rawConfig: {
          'proxy-providers': {
            'a': {'type': 'http', 'url': proxiesUrl},
          },
          'rule-providers': {
            'b': {'type': 'http', 'url': rulesUrl},
          },
        },
        realPatchConfig: const PatchClashConfig(),
        appendSystemDns: false,
        proxyGroups: const [],
        rules: const [],
        addedRules: const [],
        defaultUA: 'FlClash',
      ),
    );
    final config = loadYaml(result.yaml) as YamlMap;

    expect(
      config['proxy-providers']['a']['path'],
      join(proxiesDir, 'a@$proxiesUrl'.toMd5()),
    );
    expect(
      config['rule-providers']['b']['path'],
      join(rulesDir, 'b@$rulesUrl'.toMd5()),
    );
  });

  test('confines a provider path the profile tried to choose', () async {
    final proxiesDir = await appPath.getProviderDirPath(
      7,
      proxiesProviderDirectoryName,
    );
    final rulesDir = await appPath.getProviderDirPath(
      7,
      rulesProviderDirectoryName,
    );

    final result = await makeRealProfileTask(
      MakeRealProfileState(
        profilesPath: await appPath.profilesPath,
        profileId: 7,
        rawConfig: {
          'proxy-providers': {
            'escape': {'type': 'file', 'path': '../../../../config.yaml'},
            'urlless': {'type': 'http', 'path': 'cache.db'},
            'literal': {
              'type': 'inline',
              'payload': ['DIRECT'],
            },
          },
          'rule-providers': {
            'sneak': {'type': 'file', 'path': '/etc/hosts'},
          },
        },
        realPatchConfig: const PatchClashConfig(),
        appendSystemDns: false,
        proxyGroups: const [],
        rules: const [],
        addedRules: const [],
        defaultUA: 'FlClash',
      ),
    );
    final config = loadYaml(result.yaml) as YamlMap;

    expect(
      config['proxy-providers']['escape']['path'],
      join(proxiesDir, 'proxy-providers/escape'.toMd5()),
    );
    expect(
      config['proxy-providers']['urlless']['path'],
      join(proxiesDir, 'proxy-providers/urlless'.toMd5()),
    );
    expect(config['proxy-providers']['literal']['path'], isNull);
    expect(
      config['rule-providers']['sneak']['path'],
      join(rulesDir, 'rule-providers/sneak'.toMd5()),
    );
  });

  test('survives a provider section that is not a map', () async {
    final result = await makeRealProfileTask(
      MakeRealProfileState(
        profilesPath: await appPath.profilesPath,
        profileId: 7,
        rawConfig: {
          'proxy-providers': ['not-a-map'],
          'rule-providers': {
            'broken': ['also-not-a-map'],
          },
        },
        realPatchConfig: const PatchClashConfig(),
        appendSystemDns: false,
        proxyGroups: const [],
        rules: const [],
        addedRules: const [],
        defaultUA: 'FlClash',
      ),
    );

    expect(result.yaml, isNotEmpty);
  });

  test('ensureProviderDirs creates both provider directories', () async {
    await appPath.ensureProviderDirs(9);

    for (final type in const [
      proxiesProviderDirectoryName,
      rulesProviderDirectoryName,
    ]) {
      expect(
        Directory(await appPath.getProviderDirPath(9, type)).existsSync(),
        isTrue,
      );
    }

    await expectLater(appPath.ensureProviderDirs(9), completes);
  });

  group('desktop home directory protection', () {
    test(
      'protects standard support and cache directories on desktop',
      () async {
        final support = Directory(join(root.path, 'support-home'));
        final cache = Directory(join(root.path, 'cache-home'));
        final protected = <String>[];

        addTearDown(() async {
          await useAppPaths(root);
        });

        AppPath.supportDirectory = () async => support;
        AppPath.temporaryDirectory = () async => root;
        AppPath.cacheDirectory = () async => cache;
        AppPath.downloadDirectory = () async => root;
        AppPath.protectHome = (dir) async {
          protected.add(dir.path);
        };

        await appPath.rebind();
        expect(await appPath.homeDirPath, support.path);
        expect((await appPath.cacheDir).path, cache.path);

        if (system.isDesktop) {
          expect(protected, containsAll([support.path, cache.path]));
        }
      },
    );

    test('protects Concord root through AppPath.protectHome', () async {
      final concordRoot = Directory(join(root.path, 'concord-home'));
      final protected = <String>[];

      addTearDown(() async {
        await useAppPaths(root);
      });

      AppPath.protectHome = (dir) async {
        protected.add(dir.path);
      };

      final concordPath = AppPath.concord(concordRoot);
      expect(await concordPath.homeDirPath, concordRoot.path);
      expect(protected, [concordRoot.path]);
    });

    test(
      'protectAppHome enforces 0700 on home/profiles and 0600 on sensitive files',
      () async {
        final home = Directory.systemTemp.createTempSync('protect_app_home_');
        addTearDown(() => home.deleteSync(recursive: true));

        final profilesDir = Directory(join(home.path, 'profiles'))
          ..createSync();
        final profileYaml = File(join(profilesDir.path, '1.yaml'))
          ..writeAsStringSync('proxies: []');
        final sensitiveFiles = [
          for (final name in const [
            'database.sqlite',
            'database.sqlite-wal',
            'database.sqlite-shm',
            'shared_preferences.json',
            'config.yaml',
            'mintyx_known_hosts.json',
          ])
            File(join(home.path, name))..writeAsStringSync('secret'),
        ];

        await protectAppHome(home);

        expect(home.statSync().mode & 0x1ff, 0x1c0);
        expect(profilesDir.statSync().mode & 0x1ff, 0x1c0);
        expect(profileYaml.statSync().mode & 0x1ff, 0x180);
        for (final file in sensitiveFiles) {
          expect(
            file.statSync().mode & 0x1ff,
            0x180,
            reason: basename(file.path),
          );
        }

        final emptyHome = Directory.systemTemp.createTempSync(
          'protect_concord_alias_',
        );
        addTearDown(() => emptyHome.deleteSync(recursive: true));
        await protectConcordHome(emptyHome);
        expect(emptyHome.statSync().mode & 0x1ff, 0x1c0);
      },
      skip: Platform.isWindows || Platform.isAndroid || Platform.isIOS,
    );
  });
}
