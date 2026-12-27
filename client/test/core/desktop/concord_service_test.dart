import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/http.dart';
import 'package:fl_clash/common/yaml.dart';
import 'package:fl_clash/core/concord/policy_builder.dart'
    show concordRefusalGroup;
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/desktop/concord_session_rpc.dart';
import 'package:fl_clash/core/desktop/concord_service.dart';
import 'package:fl_clash/core/desktop/concord_transport.dart';
import 'package:fl_clash/core/desktop/lifecycle.dart';
import 'package:fl_clash/core/desktop/model.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:riverpod/riverpod.dart';

import 'fake_concord_helper.dart';
import 'fakes.dart';
import 'ipc_peer.dart';

class _Lifecycle extends Mock implements DesktopCoreLifecycleController {}

const _options = CoreOptions(testUrl: 'https://example.test');
const _setup = SetupParams(selectedMap: {'choice': 'one'}, options: _options);
const _update = UpdateParams(
  tun: Tun(),
  mixedPort: 7890,
  allowLan: false,
  findProcessMode: FindProcessMode.strict,
  mode: Mode.rule,
  logLevel: LogLevel.info,
  externalController: ExternalControllerStatus.close,
  ipv6: true,
  tcpConcurrent: true,
  unifiedDelay: true,
  options: _options,
);
const _faulty = {
  'state': 'failed',
  'faults': [
    {'service': 'mixed', 'reason': 'bind', 'message': 'port unavailable'},
  ],
};

Matcher _failure(String code) =>
    isA<CoreMethodException>().having((error) => error.code, 'code', code);

void main() {
  late FakeDesktopCoreTransport transport;
  late _Lifecycle lifecycle;
  late ConcordService service;
  late Map<String, ConcordJson> results;
  late Map<String, ConcordJson> errors;
  late List<ConcordJson> requests;

  setUp(() {
    transport = FakeDesktopCoreTransport.connected();
    lifecycle = _Lifecycle();
    when(() => lifecycle.crashEvents).thenAnswer((_) => const Stream.empty());
    const stopped = CoreLifecycleResult(
      revision: 1,
      outcome: CoreLifecycleOutcome.applied,
    );
    when(lifecycle.stop).thenAnswer((_) async => stopped);
    when(lifecycle.close).thenAnswer((_) async => stopped);
    service = ConcordService.test(lifecycle, transport);
    requests = [];
    errors = {};
    results = {
      'core.hello': {
        'protocol': 1,
        'methods': ['config.apply', 'engine.state'],
        'limits': {'maxMessage': 4096},
      },
      'core.capabilities': {
        'features': {'tun': false},
        'proxyTypes': ['ss'],
        'ruleTypes': ['MATCH'],
      },
      'config.general': {'mixedPort': 7890, 'fellBack': false},
      'engine.state': {
        'sub': 1,
        'snapshot': {'state': 'running'},
      },
      'config.validate': {'issues': []},
      'config.apply': {'warnings': []},
    };
    transport.onSend = (raw) {
      final request = jsonDecode(raw) as ConcordJson;
      final id = request['id'];
      if (id == null) return;
      requests.add(request);
      final method = request['method'] as String;
      transport.addJson({
        'jsonrpc': '2.0',
        'id': id,
        if (errors[method] case final error?)
          'error': error
        else
          'result':
              results[method] ??
              (method.endsWith('.watch')
                  ? {'sub': 100 + (id as int)}
                  : <String, Object?>{}),
      });
    };
  });

  tearDown(() async {
    await service.close();
    await transport.close();
  });

  ConcordJson params(String method) =>
      requests.lastWhere((request) => request['method'] == method)['params']
          as ConcordJson;

  test('negotiates, configures and waits for real engine readiness', () async {
    expect(service.capabilities, isNull);
    await expectLater(
      service.startEngine(),
      throwsA(_failure('config_not_applied')),
    );
    await service.init(const InitParams(homeDir: 'concord-home', version: 1));
    expect(await service.isInit, isTrue);
    expect(params('core.init'), {'home': 'concord-home'});
    expect(service.capabilities?.methods, {'config.apply', 'engine.state'});
    expect(service.capabilities?.core.proxyTypes, {'ss'});

    await service.setupConfig(_setup);
    final whole =
        (params('config.apply')['source']! as ConcordJson)['whole']!
            as ConcordJson;
    expect(whole['path'], p.join('concord-home', 'config.yaml'));
    expect(whole['selection'], {'choice': 'one'});
    expect(whole['options'], containsPair('testUrl', _options.testUrl));
    await service.startListener();
    await service.updateConfig(_update);
    expect(params('config.patch'), containsPair('mixedPort', 7890));
    expect(params('config.patch'), containsPair('allowLan', false));
    expect(params('config.patch'), containsPair('ipv6', true));
    await service.stopListener();
    expect(requests.last['method'], 'engine.stop');
  });

  group('with a Helper', () {
    late FakeConcordHelper helper;
    late ConcordService guarded;
    late SetupParams setup;
    late String home;

    setUp(() async {
      helper = FakeConcordHelper();
      guarded = ConcordService.test(lifecycle, transport, guard: helper.client);
      final directory = await Directory.systemTemp.createTemp('concord-tun-');
      addTearDown(() async {
        await guarded.close();
        await directory.delete(recursive: true);
      });
      home = directory.path;
      setup = _setup.copyWith(
        base: SetupBase(
          path: p.join(home, 'profile.yaml'),
          overlay:
              'tun: {enable: true}\n'
              'listeners: [{name: open, type: mixed, port: 1}]\n',
        ),
      );
      results['profile.preview'] = {'document': 'rules: [MATCH,REJECT]\n'};
      void enter(String state) => results['engine.state'] = {
        'sub': 1,
        'snapshot': {'state': state},
      };
      enter('configured');
      final answer = transport.onSend!;
      transport.onSend = (raw) {
        answer(raw);
        final method = (jsonDecode(raw) as ConcordJson)['method'];
        if (method == 'engine.start') enter('running');
        if (method == 'engine.stop') enter('configured');
      };
      await guarded.initialize(home);
    });

    String route() {
      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(guarded)),
        ],
      );
      addTearDown(container.dispose);
      container.read(runTimeProvider.notifier).value = 1;
      return FlClashHttpOverrides.findProxyFor(
        container,
        Uri.parse('https://example.com'),
      );
    }

    Map<Object?, Object?> applied() =>
        loadPlainYaml(File(p.join(home, 'config.yaml')).readAsStringSync())
            as Map;

    test('a run opens the locked TUN, then the block around it', () async {
      await guarded.setLanAllowList(['192.168.1.0/24']);
      await guarded.setupConfig(setup);
      final config = applied();
      final tun = config['tun'] as Map;
      expect(config, isNot(contains('listeners')));
      expect(config['ipv6'], isFalse);
      expect(
        config['rules'],
        contains('IP-CIDR,192.168.1.0/24,DIRECT,no-resolve'),
      );
      expect(
        config['rules'],
        contains('IP-CIDR,192.168.0.0/16,$concordRefusalGroup,no-resolve'),
      );
      expect(helper.requests, isEmpty);

      await guarded.startListener();
      expect(helper.interface, tun['device']);
      final status = await guarded.getGuardStatus();
      expect(status.state, GuardState.protected);

      await guarded.updateConfig(_update);
      expect(params('config.patch'), isNot(contains('tun')));
      await guarded.stopListener();
      expect((await guarded.getGuardStatus()).state, GuardState.off);
    });

    test('a run with its port closed is up once its block stands', () async {
      results['config.general'] = {'mixedPort': 0, 'fellBack': false};
      await guarded.setupConfig(setup);
      expect(guarded.running, isFalse);
      await guarded.startListener();
      expect(guarded.running, isTrue);
      expect(guarded.readyMixedPort, isNull);
      expect(guarded.tunnelsTraffic, isTrue);
      expect(route(), 'DIRECT');

      await guarded.updateConfig(_update.copyWith(mixedPort: 0));
      expect(params('config.patch'), containsPair('mixedPort', 0));
      expect(guarded.tunnelsTraffic, isTrue);

      helper.reachable = false;
      await guarded.failRun();
      expect(guarded.running, isFalse);
      expect(guarded.tunnelsTraffic, isFalse);
      expect(route, throwsA(isA<HttpException>()));
    });

    test('the app sends nothing out while the block is not up', () async {
      results['config.general'] = {'mixedPort': 0, 'fellBack': false};
      helper.engageError = 'guardFailed';
      await guarded.setupConfig(setup);
      await guarded.startListener();
      expect(guarded.running, isTrue);
      expect(route, throwsA(isA<HttpException>()));
    });

    test('the app takes an open port over the tunnel', () async {
      await guarded.setupConfig(setup);
      await guarded.startListener();
      expect(route(), 'PROXY 127.0.0.1:7890');
    });

    test('a profile that breaks a run leaves the machine blocked', () async {
      await guarded.setupConfig(setup);
      await guarded.startListener();
      errors['profile.preview'] = {'code': -32000, 'message': 'broken'};
      await expectLater(guarded.setupConfig(setup), throwsA(isA<Object>()));
      expect(guarded.readyMixedPort, isNull);
      expect(guarded.holdsRun, isTrue);
      expect(helper.state, 'blocked');

      errors.clear();
      await guarded.setupConfig(setup);
      expect(helper.state, 'protected');
      await guarded.failRun();
      expect(helper.state, 'blocked');
      await guarded.stopListener();
      expect(guarded.holdsRun, isFalse);
      expect(helper.paused, isTrue);
    });

    List<Object?> methods() => [for (final r in requests) r['method']];

    void serve(List<String> servers, {String rule = 'DOMAIN,ad.test,REJECT'}) {
      results['profile.preview'] = {
        'document': [
          'proxies:',
          for (final name in servers)
            '  - {name: $name, type: ss, server: $name.test, port: 1}',
          'rules: ["$rule", "MATCH,Myntra"]',
          '',
        ].join('\n'),
      };
      results['proxy.groups'] = {
        'nodes': <Object?>[],
        'groups': [
          {
            'name': 'Myntra',
            'type': 'Selector',
            'now': servers.first,
            'all': servers,
          },
        ],
      };
    }

    SetupParams picking(String server) =>
        setup.copyWith(selectedMap: {'Myntra': server});

    ConcordJson connection(int id, String exit, [ConcordJson more = const {}]) {
      final rules = applied()['rules']! as List;
      return {
        'id': id,
        'chains': [exit, 'Myntra'],
        'ruleIndex': rules.indexOf('NETWORK,TCP,Myntra'),
        ...more,
      };
    }

    Future<void> runOn(String server) async {
      await guarded.setupConfig(picking(server));
      await guarded.startListener();
      requests.clear();
      helper.requests.clear();
    }

    test('a run goes on under its next profile', () async {
      serve(['A', 'B']);
      await runOn('A');
      final device = helper.interface;
      results['connection.watch'] = {
        'sub': 40,
        'snapshot': {
          'connections': [connection(1, 'A'), connection(2, 'B')],
        },
      };

      serve(['A', 'C'], rule: 'DOMAIN,new.test,REJECT');
      await guarded.setupConfig(picking('A'));
      expect(methods(), contains('config.apply'));
      expect(methods(), isNot(contains('engine.stop')));
      expect(methods(), isNot(contains('engine.start')));
      expect((applied()['tun']! as Map)['device'], device);
      expect(helper.requests, ['engage']);
      expect((helper.state, helper.interface), ('protected', device));
      expect(guarded.running, isTrue);
      expect(params('connection.close'), {
        'ids': [2],
      });

      requests.clear();
      ConcordJson late(int id, String exit, DateTime routed) => connection(
        id,
        exit,
        {
          'timing': {'accepted': routed.millisecondsSinceEpoch, 'routed': 900},
        },
      );
      final now = DateTime.now();
      transport.addJson({
        'jsonrpc': '2.0',
        'method': r'$/event',
        'params': {
          'sub': 40,
          'seq': 1,
          'data': [
            {
              'opened': [
                late(3, 'B', now.subtract(const Duration(minutes: 1))),
                late(4, 'C', now.add(const Duration(minutes: 1))),
              ],
            },
          ],
        },
      });
      await pumpEventQueue();
      expect(params('connection.close'), {
        'ids': [3],
      });
    });

    test('a run whose connections cannot be told ends them all', () async {
      serve(['A']);
      await runOn('A');
      serve(['A', 'B']);
      await guarded.setupConfig(picking('A'));
      expect(params('connection.close'), {'all': true});
      expect(guarded.running, isTrue);
    });

    test('a run is not handed the profile it already has', () async {
      serve(['A', 'B']);
      await runOn('A');
      final path = setup.base!.path;
      await guarded.setupConfig(picking('A'));
      expect(methods(), isNot(contains('config.apply')));
      expect(helper.requests, isEmpty);

      results['proxy.select'] = {'changed': true};
      await guarded.selectProfileProxy(
        path,
        const ChangeProxyParams(groupName: 'Myntra', proxyName: 'B'),
      );
      await guarded.setupConfig(picking('B'));
      expect(methods(), isNot(contains('config.apply')));
      await guarded.setupConfig(picking('A'));
      expect(methods(), contains('config.apply'));

      requests.clear();
      await guarded.updateConfig(_update);
      await guarded.setupConfig(picking('A'));
      expect(methods(), contains('config.apply'));
      expect(methods(), isNot(contains('engine.stop')));
    });

    test('a run that has to stop does so with its next one ready', () async {
      const steps = [
        'config.validate',
        'engine.stop',
        'config.apply',
        'engine.start',
      ];
      Iterable<Object?> taken() => methods().where(steps.contains);
      serve(['A']);
      await runOn('A');
      final device = helper.interface;
      results['engine.state'] = {
        'sub': 1,
        'snapshot': {..._faulty, 'state': 'running'},
      };
      await guarded.setupConfig(picking('A'));
      expect(taken(), steps);
      expect((applied()['tun']! as Map)['device'], device);
      expect(helper.requests, ['engage']);

      requests.clear();
      await guarded.setupConfig(
        setup.copyWith(
          base: SetupBase(path: p.join(home, 'profile.yaml'), overlay: ''),
        ),
      );
      expect(taken(), steps);
      expect(helper.requests, ['engage', 'pause']);
    });

    test('a run refused its next profile leaves the machine blocked', () async {
      serve(['A']);
      await runOn('A');
      results['config.validate'] = {
        'issues': [
          {'message': 'broken'},
        ],
      };
      await expectLater(
        guarded.setupConfig(picking('A')),
        throwsA(_failure('invalid_profile')),
      );
      expect(methods(), isNot(contains('config.apply')));
      expect(methods().last, 'engine.stop');
      expect(helper.requests, ['hold']);

      results['config.validate'] = {'issues': <Object?>[]};
      await runOn('A');
      serve(['A', 'B']);
      results['config.apply'] = {
        'warnings': [
          {'level': 'warning', 'code': 'unsupported_key', 'path': 'x'},
        ],
      };
      await expectLater(
        guarded.setupConfig(picking('A')),
        throwsA(_failure('unsupported_profile')),
      );
      expect(methods().last, 'engine.stop');
      expect(helper.requests, ['hold']);
      expect((guarded.running, helper.state), (false, 'blocked'));
    });

    test('without the TUN a profile the Core trims waits for a stop', () async {
      Future<List<Object?>> change(List<String> servers) async {
        requests.clear();
        serve(servers);
        await guarded.setupConfig(
          picking('A').copyWith(
            base: SetupBase(path: p.join(home, 'profile.yaml'), overlay: ''),
          ),
        );
        return methods();
      }

      await change(['A']);
      await guarded.startListener();
      results['validate.proxies'] = {'issues': <Object?>[]};
      expect(await change(['A', 'B']), isNot(contains('engine.stop')));
      results['validate.proxies'] = {
        'issues': [
          {'index': 1, 'message': 'not supported'},
        ],
      };
      expect(await change(['A', 'C']), contains('engine.stop'));
      errors['validate.proxies'] = {'code': -32000, 'message': 'too large'};
      expect(await change(['A', 'D']), contains('engine.stop'));
      expect(guarded.running, isTrue);
    });

    ConcordJson warning(String code, String path, [String? node]) => {
      'level': 'warning',
      'code': code,
      'path': path,
      'message': 'whatever the Core says',
      if (node != null) 'subject': {'kind': 'node', 'name': node},
    };

    void mixProfile({List<String> servers = const ['A']}) {
      results['profile.preview'] = {
        'document':
            '''
proxies:
${[for (final name in servers) '  - {name: $name, type: ss, server: 192.0.2.1, port: 1, cipher: none, password: p}'].join('\n')}
  - {name: k, type: vmess, server: 192.0.2.2, port: 1, uuid: u, network: kcp}
  - {name: t, type: trusttunnel, server: 192.0.2.3, port: 1}
proxy-groups:
  - {name: Own, type: select, proxies: [k, DIRECT]}
rules: ['DOMAIN,own.example,Own', 'MATCH,Own']
''',
      };
      results['config.apply'] = {
        'warnings': [
          warning('proxy_quarantined', 'proxies.k', 'k'),
          warning('proxy_quarantined', 'proxies.t', 't'),
          warning('group_members_dropped', 'proxy-groups.Myntra'),
          warning('group_members_dropped', 'proxy-groups.Own'),
          warning('group_refused', 'proxy-groups.Only'),
          warning('group_default_ignored', 'proxy-groups.Default'),
          {'level': 'info', 'code': 'whatever', 'path': 'x', 'message': 'y'},
        ],
      };
    }

    SetupParams unguardedSetup([Map<String, String> selected = const {}]) =>
        setup.copyWith(
          selectedMap: selected,
          base: SetupBase(path: p.join(home, 'profile.yaml'), overlay: ''),
        );

    test('skips the nodes the Core cannot run and starts the rest', () async {
      mixProfile();
      await guarded.setupConfig(setup);
      expect(guarded.skippedNodes, ['k', 't']);
      await guarded.startListener();
      expect(helper.state, 'protected');

      mixProfile(servers: ['A', 'B']);
      results['config.apply'] = {'warnings': <Object?>[]};
      await guarded.setupConfig(setup);
      expect(guarded.skippedNodes, isEmpty);
    });

    test('refuses a profile over anything but a skipped node', () async {
      for (final code in [
        'provider_emptied',
        'rule_unknown_script',
        'not_applied',
        'dhcp_as_system',
        'unsupported_key',
        'listener_skipped',
        'a_code_of_a_later_core',
        null,
      ]) {
        mixProfile();
        (results['config.apply']!['warnings']! as List).add({
          ...warning('', 'tun.exclude-uid-range')..remove('code'),
          'code': ?code,
        });
        requests.clear();
        await expectLater(
          guarded.setupConfig(setup),
          throwsA(_failure('unsupported_profile')),
          reason: code,
        );
        expect(
          requests.map((request) => request['method']),
          isNot(contains('engine.start')),
        );
      }
    });

    test('refuses a profile of nothing but nodes it cannot run', () async {
      mixProfile();
      await guarded.setupConfig(setup);
      await guarded.startListener();

      mixProfile(servers: const []);
      await expectLater(
        guarded.setupConfig(setup),
        throwsA(_failure('no_supported_nodes')),
      );
      expect(guarded.running, isFalse);
      expect(helper.state, 'blocked');

      mixProfile();
      await guarded.setupConfig(setup);
      expect(guarded.running, isTrue);
      expect(helper.state, 'protected');
    });

    test('leaves a profile whose servers come from a provider alone', () async {
      mixProfile(servers: const []);
      await guarded.setupConfig(
        setup.copyWith(
          base: SetupBase(
            path: p.join(home, 'profile.yaml'),
            overlay:
                'tun: {enable: true}\n'
                'proxy-providers: {sub: {type: file, path: sub.yaml}}\n',
          ),
        ),
      );
      expect(guarded.skippedNodes, ['k', 't']);
    });

    ConcordJson groupsLeaving(String group, String? now, List<String> all) => {
      'order': [group],
      'nodes': [
        {'name': 'A', 'type': 'Shadowsocks'},
        {'name': 'DIRECT', 'type': 'Direct'},
        {'name': 'COMPATIBLE', 'type': 'Compatible'},
      ],
      'groups': [
        {'name': group, 'type': 'Selector', 'now': ?now, 'all': all},
      ],
    };

    test('never lets what a skipped node carried leave directly', () async {
      for (final (now, all) in [
        ('DIRECT', ['DIRECT']),
        ('DIRECT', ['DIRECT', 'A']),
        ('COMPATIBLE', ['COMPATIBLE']),
        (null, ['COMPATIBLE']),
      ]) {
        mixProfile();
        results['proxy.groups'] = groupsLeaving('Own', now, all);
        await expectLater(
          guarded.setupConfig(unguardedSetup()),
          throwsA(_failure('unsupported_profile')),
          reason: '$now of $all',
        );
      }
      final nested = groupsLeaving('Own', 'Inner', ['Inner']);
      (nested['groups']! as List).add({
        'name': 'Inner',
        'type': 'Selector',
        'now': 'DIRECT',
        'all': ['DIRECT'],
      });
      mixProfile();
      results['proxy.groups'] = nested;
      await expectLater(
        guarded.setupConfig(unguardedSetup()),
        throwsA(_failure('unsupported_profile')),
      );

      results['proxy.groups'] = groupsLeaving('Own', 'A', ['A', 'DIRECT']);
      await guarded.setupConfig(unguardedSetup());
      results['proxy.groups'] = groupsLeaving('Own', 'DIRECT', ['DIRECT']);
      final general = results['config.general']!;
      results['config.general'] = {
        ...general,
        'selections': {'Own': 'DIRECT'},
      };
      await guarded.setupConfig(unguardedSetup({'Own': 'DIRECT'}));
      results['config.general'] = general;

      // A guarded run reaches no such group, unless the profile made its own
      // of the one it leaves by.
      await guarded.setupConfig(setup);
      results['proxy.groups'] = groupsLeaving('Myntra', 'COMPATIBLE', const [
        'COMPATIBLE',
      ]);
      await expectLater(
        guarded.setupConfig(setup),
        throwsA(_failure('unsupported_profile')),
      );
    });

    test('a stop opens the block of a run whose Core is gone', () async {
      await guarded.setupConfig(setup);
      await guarded.startListener();
      helper
        ..state = 'blocked'
        ..tunLate = 1;
      transport.disconnect(transport.connection!.generation);
      expect(guarded.running, isFalse);
      expect(guarded.holdsRun, isTrue);

      await guarded.stopListener();
      expect(helper.requests, ['engage', 'engage', 'pause']);
      expect(guarded.holdsRun, isFalse);
    });

    test('a run without the TUN is exposed', () async {
      await guarded.setupConfig(
        setup.copyWith(
          base: SetupBase(path: p.join(home, 'profile.yaml'), overlay: ''),
        ),
      );
      expect((await guarded.getGuardStatus()).state, GuardState.off);
      await guarded.startListener();
      expect(helper.requests, isEmpty);
      expect((await guarded.getGuardStatus()).state, GuardState.exposed);
      expect(guarded.readyMixedPort, 7890);
      expect(guarded.tunnelsTraffic, isFalse);
      expect(applied(), isNot(contains('tun')));
    });
  });

  test(
    'probes carry the route they ran under, and only while running',
    () async {
      results['route.watch'] = {
        'sub': 9,
        'snapshot': {'epoch': 3, 'version': 4, 'running': true},
      };
      results['probe.outboundIp'] = {
        'url': 'https://ip.test',
        'body': '{}',
        'delay': 5,
        'chains': ['one'],
        'epoch': 3,
        'version': 4,
      };
      results['probe.services'] = {
        'items': [
          {
            'name': 'github',
            'status': 'available',
            'checkedAt': 7,
            'epoch': 3,
            'version': 4,
          },
        ],
      };
      const ip = OutboundIpParams(urls: ['https://ip.test'], timeout: 1000);
      const services = ServiceCheckParams(names: ['github'], timeout: 1000);
      await service.initialize('concord-home');
      await service.watchRoute(true);
      expect((await service.outboundIp(ip)).error, 'failed');
      expect(await service.serviceCheck(services), isEmpty);
      expect(
        requests.map((r) => r['method']),
        isNot(contains('probe.outboundIp')),
      );

      await service.setupConfig(_setup);
      await service.startListener();
      final answer = await service.outboundIp(ip);
      expect((answer.coreEpoch, answer.routeVersion), (3, 4));
      expect(answer.chains, ['one']);
      expect(params('probe.outboundIp')['proxy'], '');
      final item = (await service.serviceCheck(services)).single;
      expect((item.checkedAt, item.coreEpoch, item.routeVersion), (7, 3, 4));
      final check = await service.checkRoutes(
        const CheckRoutesParams(routes: [[]]),
      );
      expect(check.routeVersion, 4);
      expect(check.held, [false]);
    },
  );

  test('a route watch given up before its first stamp still answers', () async {
    results['route.watch'] = {
      'sub': 9,
      'snapshot': {'epoch': 3, 'version': 4, 'running': true},
    };
    await service.initialize('concord-home');
    final answers = transport.onSend;
    transport.onSend = (raw) {
      if (!raw.contains('route.watch')) answers?.call(raw);
    };
    final asked = expectLater(
      service.watchRoute(true).timeout(const Duration(seconds: 1)),
      throwsA(isA<CoreMethodException>()),
    );
    await pumpEventQueue();
    await service.watchRoute(false);
    transport.onSend = answers;
    await asked;
    expect((await service.watchRoute(true)).routeVersion, 4);
  });

  test('nodes carry REALITY, server and warning for Home', () async {
    final home = await Directory.systemTemp.createTemp('concord-nodes-');
    addTearDown(() => home.delete(recursive: true));
    await service.initialize(home.path);
    results['profile.preview'] = {
      'document': '''
proxies:
  - {name: R, type: vless, server: One.Example., port: 443, reality-opts: {public-key: k}, myntra-warning: ' Netflix '}
  - {name: T, type: vless, server: one.example, tls: true}
  - {name: H, type: hysteria2, server: one.example}
rules: [MATCH,REJECT]
''',
    };
    await service.setupConfig(
      _setup.copyWith(
        base: SetupBase(path: p.join(home.path, 'profile.yaml'), overlay: ''),
      ),
    );
    results['proxy.groups'] = {
      'order': ['Myntra', concordRefusalGroup],
      'nodes': [
        {'name': 'R', 'type': 'Vless'},
        {'name': 'T', 'type': 'Vless'},
        {'name': 'H', 'type': 'Hysteria2'},
        {'name': 'P', 'type': 'Vless', 'provider': 'sub'},
        {'name': 'DIRECT', 'type': 'Direct'},
      ],
      'groups': [
        {
          'name': 'Myntra',
          'type': 'Selector',
          'now': 'R',
          'all': ['R', 'T', 'H', 'P'],
        },
        {
          'name': concordRefusalGroup,
          'type': 'Selector',
          'now': 'REJECT',
          'all': ['REJECT'],
        },
      ],
    };
    results['proxy.definition'] = {
      'proxy': {
        'name': 'P',
        'type': 'vless',
        'server': 'two.example',
        'port': '8443',
        'reality-opts': {'public-key': 'k'},
      },
    };

    Future<Map<String, Proxy>> listed() async {
      final data = ProxiesData.fromJson(
        (await service.invokeMethod(method: CoreMethod.proxyList))!
            as Map<String, dynamic>,
      );
      expect(data.all, ['Myntra']);
      expect(data.proxies, isNot(contains(concordRefusalGroup)));
      return {
        for (final name in ['R', 'T', 'H', 'P'])
          name: Proxy.fromJson(data.proxies[name] as Map<String, dynamic>),
      };
    }

    final nodes = await listed();
    expect(nodes.map((name, node) => MapEntry(name, node.reality)), {
      'R': true,
      'T': false,
      'H': false,
      'P': true,
    });
    expect(nodes['R']!.server, 'one.example');
    expect(nodes['R']!.warning, 'Netflix');
    expect(nodes['P']!.server, 'two.example');
    expect((nodes['R']!.port, nodes['P']!.port), (443, 8443));
    await listed();
    expect(
      requests
          .where((request) => request['method'] == 'proxy.definition')
          .map((request) => (request['params'] as ConcordJson)['name']),
      ['P'],
    );
  });

  test('refuse-all apply is rejected and listeners are stopped', () async {
    await service.initialize('concord-home');
    results['config.general'] = {'fellBack': true};
    await expectLater(service.apply(), throwsA(_failure('config_rejected')));
    expect(requests.last['method'], 'engine.stop');
    await expectLater(
      service.startEngine(),
      throwsA(_failure('config_not_applied')),
    );
  });

  test('a mode reaches Concord as rules, never as a live patch', () async {
    final home = await Directory.systemTemp.createTemp('concord-mode-');
    addTearDown(() => home.delete(recursive: true));
    await service.initialize(home.path);
    await service.setupConfig(_setup);
    await service.updateConfig(_update.copyWith(mode: Mode.direct));
    expect(params('config.patch'), isNot(contains('mode')));

    results['profile.preview'] = {
      'document': 'mode: direct\nrules: [MATCH,REJECT]\n',
    };
    await service.setupConfig(
      _setup.copyWith(
        base: SetupBase(
          path: p.join(home.path, 'profile.yaml'),
          overlay: 'mode: global',
        ),
      ),
    );
    expect(params('profile.preview'), {
      'compose': {
        'source': {'path': p.join(home.path, 'profile.yaml')},
      },
      'document': true,
    });
    await service.updateConfig(
      _update.copyWith(mode: Mode.direct, logLevel: LogLevel.warning),
    );
    expect(params('config.patch'), isNot(contains('mode')));
    final applied = loadPlainYaml(
      await File(p.join(home.path, 'config.yaml')).readAsString(),
    );
    expect(applied, containsPair('mode', 'rule'));
    expect((applied! as Map)['rules'], [
      'NETWORK,UDP,Myntra UDP',
      'NETWORK,TCP,Myntra',
      'MATCH,REJECT',
    ]);
    expect(params('config.patch')['findProcessMode'], 'always');
    expect(params('config.patch')['logLevel'], 'warning');
  });

  test(
    'a generated profile builds from its own text and leaves no copy',
    () async {
      final home = await Directory.systemTemp.createTemp('concord-generated-');
      addTearDown(() => home.delete(recursive: true));
      await service.initialize(home.path);
      results['profile.preview'] = {'document': 'rules: ["MATCH,REJECT"]\n'};
      final yaml = await service.buildProfile(
        SetupBase(
          path: p.join(home.path, 'missing.yaml'),
          overlay: 'mode: rule\nrules: ["MATCH,DIRECT"]\n',
          generated: true,
        ),
      );
      expect((loadPlainYaml(yaml)! as Map)['rules'], ['MATCH,REJECT']);
      expect(
        (params('profile.preview')['compose']! as ConcordJson)['source'],
        params('profile.inspect')['profile'],
      );
      expect(home.listSync(), isEmpty);
    },
  );

  test(
    'telemetry answers the shared pages and ends with its session',
    () async {
      const sample = {'up': 1, 'down': 2, 'totalUp': 3, 'totalDown': 4};
      results['traffic.watch'] = {'sub': 7, 'snapshot': sample};
      results['connection.watch'] = {
        'sub': 8,
        'snapshot': {
          'connections': [
            {'id': 5, 'start': 1700000000000, 'host': 'example.test'},
          ],
        },
      };
      results['rule.list'] = {
        'rules': [
          {'type': 'MATCH', 'payload': '', 'target': 'REJECT'},
        ],
      };
      results['route.watch'] = {
        'sub': 9,
        'snapshot': {'epoch': 3, 'version': 4, 'running': true},
      };
      await service.initialize('concord-home');
      expect(await service.getTraffic(true), const Traffic(up: 1, down: 2));
      expect(
        await service.getTotalTraffic(false),
        const Traffic(up: 3, down: 4),
      );
      expect(await service.getConnectionCount(), 1);
      expect(
        await service.getConnectionsWith((items) => items.single.metadata.host),
        'example.test',
      );
      expect((await service.getRules()).length, 1);
      expect((await service.watchRoute(true)).routeVersion, 4);
      await service.watchRoute(false);
      final watch = requests.lastWhere((r) => r['method'] == 'route.watch');
      expect(
        transport.sentMessages.map(jsonDecode),
        contains(
          allOf(
            containsPair('method', r'$/cancel'),
            containsPair('params', {'id': watch['id']}),
          ),
        ),
      );
      transport.disconnect(1);
      await expectLater(
        service.getTraffic(true),
        throwsA(_failure('transport_disconnected')),
      );
    },
  );

  test('providers keep the shape the shared pages read', () async {
    await service.initialize('concord-home');
    expect(await service.getExternalProviders(), isEmpty);
    await service.setupConfig(_setup);
    final provider = {
      'name': 'rules',
      'type': 'rule',
      'vehicleType': 'HTTP',
      'count': 3,
      'updatedAt': 1700000000000,
    };
    results['provider.list'] = {
      'providers': [provider],
    };
    results['provider.get'] = provider;
    final listed = (await service.getExternalProviders()).single;
    expect((listed.name, listed.type, listed.count), ('rules', 'Rule', 3));
    expect(await service.getExternalProvider('rules'), listed);
    errors['provider.get'] = {
      'code': -32000,
      'data': {'kind': 'not_found'},
    };
    expect(await service.getExternalProvider('gone'), isNull);
  });

  test('delay probes use the Concord API and preserve the result', () async {
    const url = 'https://example.test/check';
    results['delay.test'] = {'name': 'node', 'url': url, 'value': -1};
    expect(
      await service.testDelay(
        const TestDelayParams(proxyName: 'node', testUrl: url, timeout: 1250),
      ),
      const Delay(name: 'node', url: url, value: -1),
    );
    expect(params('delay.test'), {
      'proxy': 'node',
      'url': url,
      'timeout': 1250,
    });
  });

  test('start and live patch surface typed service faults', () async {
    await service.initialize('concord-home');
    await service.setupConfig(_setup);
    results['engine.state'] = {'sub': 1, 'snapshot': _faulty};
    final failure = _failure('concord_service_fault');
    await expectLater(
      service.startEngine(),
      throwsA(
        allOf(
          failure,
          isA<CoreMethodException>().having(
            (error) =>
                (error.details as ConcordEngineStatus).faults.single.reason,
            'service fault',
            'bind',
          ),
        ),
      ),
    );
    expect(requests.last['method'], 'engine.stop');
    errors['engine.stop'] = {'code': -32000};
    await expectLater(service.updateConfig(_update), throwsA(failure));
    verify(lifecycle.stop).called(1);
  });

  test('returns validation diagnostics and rejects Go-only methods', () async {
    expect(
      await service.invokeMethod(
        method: CoreMethod.configValidate,
        arguments: {'path': 'profile.yaml'},
      ),
      isNull,
    );
    expect(params('config.validate'), {
      'profile': {'path': 'profile.yaml'},
    });
    results['config.validate'] = {
      'issues': [
        {'message': 'invalid rule'},
        {'message': 'invalid proxy'},
      ],
    };
    expect(
      await service.validate('profile.yaml'),
      'invalid rule\ninvalid proxy',
    );
    await expectLater(
      service.invokeMethod(method: CoreMethod.coreGuardPause),
      throwsA(_failure('unsupported')),
    );
  });

  test('a different transport generation invalidates initialization', () async {
    await service.initialize('concord-home');
    await service.setupConfig(_setup);
    transport.disconnect(1);
    transport.connect(generation: 2);
    await Future<void>.delayed(Duration.zero);
    expect(service.capabilities, isNull);
    expect(await service.isInit, isFalse);
    await expectLater(
      service.startEngine(),
      throwsA(_failure('config_not_applied')),
    );
  });

  test('a profile gives its outbounds and rules, the overlay the rest', () {
    final merged = mergeConcordOverlay(
      {
        'mode': 'global',
        'dns': {'enable': false},
        'proxies': [
          {'name': 'a'},
        ],
        'proxy-groups': [
          {'name': 'g'},
        ],
        'sub-rules': {
          's': ['MATCH,DIRECT'],
        },
        'rules': ['MATCH,g'],
      },
      {
        'mode': 'rule',
        'proxies': [
          {'name': 'b'},
        ],
        'rules': ['DOMAIN,x.test,DIRECT'],
      },
    );
    expect(merged, {
      'mode': 'rule',
      'proxies': [
        {'name': 'a'},
      ],
      'proxy-groups': [
        {'name': 'g'},
      ],
      'sub-rules': {
        's': ['MATCH,DIRECT'],
      },
      'rules': ['DOMAIN,x.test,DIRECT', 'MATCH,g'],
    });
    expect(mergeConcordOverlay({'mode': 'rule'}, {}), isEmpty);
  });

  test(
    'ConcordTransport enforces L6 peer PID gating inside DesktopCoreLifecycle',
    () async {
      final servers = <FakeIpcServer>[];
      final concordTransport = ConcordTransport(
        addressFactory: () =>
            r'\\.\pipe\MyntraConcord_0123456789abcdef0123456789abcdef',
        bind: (_) async {
          final server = FakeIpcServer();
          servers.add(server);
          return server;
        },
      );
      final rawLauncher = FakeLauncher(
        owner: CoreProcessOwner.helper,
        pid: 5511,
      );
      final lifecycleWithPid = DesktopCoreLifecycle(
        transport: concordTransport,
        launcherResolver: MutableLauncherResolver(
          ConcordHelperLauncher(rawLauncher, concordTransport),
        ),
        sessionIdFactory: () => '0123456789abcdef0123456789abcdef',
        verifyPeerPid: true,
      );
      addTearDown(lifecycleWithPid.close);

      final start = lifecycleWithPid.start();
      await rawLauncher.started;
      await pumpEventQueue();

      final server = servers.single;
      expect(server.expectPeerPidPendingCount, 1);
      expect(server.expectedPids, [5511]);

      final peer = CoreHandshakePeer('0123456789abcdef0123456789abcdef');
      server.connect(5511);
      server.message(peer.opening());
      await pumpEventQueue();
      server.message(peer.answer(server.sent.single));

      final result = await start;
      expect(result.session?.pid, 5511);
      expect(concordTransport.connection?.pid, 5511);
    },
  );
}
