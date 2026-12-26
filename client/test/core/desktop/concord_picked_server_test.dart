import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/yaml.dart';
import 'package:fl_clash/core/desktop/concord_service.dart';
import 'package:fl_clash/core/desktop/concord_session_rpc.dart';
import 'package:fl_clash/core/desktop/lifecycle.dart';
import 'package:fl_clash/core/desktop/model.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;

import 'fake_concord_helper.dart';
import 'fakes.dart';

class _Lifecycle extends Mock implements DesktopCoreLifecycleController {}

const _stopped = CoreLifecycleResult(
  revision: 1,
  outcome: CoreLifecycleOutcome.applied,
);

/// Picks as Concord does: a group goes by its first member where its pick is
/// not among them, and a nested subscription loads after the apply.
final class _Core {
  _Core(this.home) {
    transport.onSend = _answer;
  }

  final String home;
  final transport = FakeDesktopCoreTransport.connected();
  final definitions = <String>[];
  final methods = <String>[];

  /// The way out from each apply on, before the app asks for anything more.
  final exits = <String>[];
  List<Map<String, Object?>> connections = const [];
  final closed = <Object?>[];

  /// What the next applies answer, instead of taking the profile.
  bool refuses = false;
  bool fellBack = false;

  String profile = '';
  Map<String, Object?> config = const {};
  Map<String, String> selections = {};

  /// What each nested subscription has loaded so far.
  Map<String, List<Map<String, Object?>>> lists = {};

  void load(String provider, String nodes) {
    lists[provider] = [
      for (final node in loadPlainYaml(nodes) as List) {...node as Map},
    ];
    _changed();
  }

  void _changed() {
    final watch = _watches['proxy.watch'];
    if (watch == null) return;
    transport.addJson({
      'jsonrpc': '2.0',
      'method': r'$/event',
      'params': {
        'sub': watch,
        'data': [const <String, Object?>{}],
      },
    });
  }

  final _watches = <String, int>{};

  void _answer(String raw) {
    final request = jsonDecode(raw) as ConcordJson;
    final id = request['id'] as int?;
    if (id == null) return;
    final method = request['method'] as String;
    final result = _serve(method, request['params'] as ConcordJson, id);
    transport.addJson({
      'jsonrpc': '2.0',
      'id': id,
      if (result == null)
        'error': {
          'code': -32000,
          'message': method,
          'data': {'kind': 'not_found'},
        }
      else
        'result': result,
    });
  }

  Map<String, Object?>? _serve(String method, ConcordJson params, int id) {
    methods.add(method);
    switch (method) {
      case 'core.hello':
        return {
          'protocol': 1,
          'methods': ['config.apply', 'engine.state'],
          'limits': {'maxMessage': 1 << 20},
        };
      case 'core.capabilities':
        return {
          'features': {'tun': true},
          'proxyTypes': ['ss'],
          'ruleTypes': ['MATCH'],
        };
      case 'config.validate':
        return {'issues': []};
      case 'validate.proxies':
        return {'issues': []};
      case 'connection.watch':
        return {
          'sub': 100 + id,
          'snapshot': {'connections': connections},
        };
      case 'connection.close':
        closed.addAll(params['ids'] as List? ?? const ['all']);
        return const {};
      case 'profile.preview':
        // The app looks at the groups again while it prepares the next profile.
        _changed();
        return {'document': profile};
      case 'config.apply' when refuses:
        return null;
      case 'config.apply':
        final whole = (params['source'] as Map)['whole'] as Map;
        config = {
          ...loadPlainYaml(File(p.join(home, 'config.yaml')).readAsStringSync())
              as Map,
        };
        selections = {...whole['selection'] as Map};
        exits.add(exit);
        _changed();
        return {'warnings': []};
      case 'config.general':
        return {
          'mixedPort': 7890,
          'fellBack': fellBack,
          'selections': selections,
        };
      case 'engine.state':
        return {
          'sub': id,
          'snapshot': {'state': 'running'},
        };
      case 'proxy.groups':
        return {
          'order': [for (final group in _groups) group['name']],
          'groups': [
            for (final group in _groups)
              {
                'name': group['name'],
                'type': group['type'] == 'select' ? 'Selector' : 'URLTest',
                'now': now(group),
                'all': _membersOf(group),
              },
          ],
          'nodes': [
            {'name': 'DIRECT', 'type': 'Direct'},
            {'name': 'REJECT', 'type': 'Reject'},
            for (final node in _nodesOf(config['proxies']))
              {'name': node['name'], 'type': node['type']},
            for (final MapEntry(:key, :value) in lists.entries)
              for (final node in value)
                {'name': node['name'], 'type': node['type'], 'provider': key},
          ],
        };
      case 'proxy.definition':
        final name = params['name'] as String;
        definitions.add(name);
        for (final node in lists.values.expand((nodes) => nodes)) {
          if (node['name'] == name) return {'proxy': node};
        }
        return null;
      case 'proxy.select':
        final group = _groups.firstWhere((g) => g['name'] == params['group']);
        if (!_membersOf(group).contains(params['proxy'])) return null;
        selections[params['group'] as String] = params['proxy'] as String;
        return {'changed': true};
    }
    if (method.endsWith('.watch')) _watches[method] = 100 + id;
    return method.endsWith('.watch') ? {'sub': 100 + id} : const {};
  }

  static List<Map<Object?, Object?>> _nodesOf(Object? items) =>
      (items as List? ?? const []).cast<Map<Object?, Object?>>();

  List<Map<Object?, Object?>> get _groups => _nodesOf(config['proxy-groups']);

  List<String> _membersOf(Map<Object?, Object?> group) {
    final members = [
      ...(group['proxies'] as List? ?? const []).cast<String>(),
      if (group['include-all-providers'] == true || group['use'] != null)
        for (final nodes in lists.values)
          for (final node in nodes) node['name'] as String,
    ];
    return members.isEmpty
        ? ['${group['empty-fallback'] ?? 'DIRECT'}']
        : members;
  }

  String now(Map<Object?, Object?> group) {
    final members = _membersOf(group);
    final pick = group['type'] == 'select' ? selections[group['name']] : null;
    return members.contains(pick) ? pick! : members.first;
  }

  /// The node what goes to [group] leaves by.
  String exitOf(String group) {
    for (final candidate in _groups) {
      if (candidate['name'] == group) return exitOf(now(candidate));
    }
    return group;
  }

  /// Where the rules send what nothing names.
  String get exit {
    final rules = (config['rules'] as List).cast<String>();
    final tcp = rules.firstWhere(
      (rule) => rule.startsWith('NETWORK,TCP,'),
      orElse: () => rules.last,
    );
    return exitOf(tcp.split(',').last);
  }
}

String _servers(List<String> nodes, [String rest = '']) =>
    'proxies:\n${[for (final node in nodes) '  - {$node}\n'].join()}$rest';

String _node(String name, {String host = '', int port = 443}) =>
    'name: $name, type: ss, server: ${host.isEmpty ? name : host}.test, '
    'port: $port, cipher: aes-128-gcm, password: secret';

void main() {
  late Directory home;
  late _Core core;
  late _Lifecycle lifecycle;
  late ConcordService service;
  late String path;

  setUp(() async {
    home = await Directory.systemTemp.createTemp('concord-picked-');
    path = p.join(home.path, 'profile.yaml');
    lifecycle = _Lifecycle();
    when(() => lifecycle.crashEvents).thenAnswer((_) => const Stream.empty());
    when(lifecycle.stop).thenAnswer((_) async => _stopped);
    when(lifecycle.close).thenAnswer((_) async => _stopped);
    core = _Core(home.path);
    service = ConcordService.test(lifecycle, core.transport);
    await service.initialize(home.path);
  });

  tearDown(() async {
    await service.close();
    await core.transport.close();
    await home.delete(recursive: true);
  });

  var picks = <String, String>{};

  /// Applies [profile] with what the app saved, and saves what the Core holds
  /// after, as the app does.
  Future<void> apply(
    String profile, {
    String overlay = 'mode: global\n',
  }) async {
    core.profile = profile;
    await service.setupConfig(
      SetupParams(
        selectedMap: picks,
        options: const CoreOptions(testUrl: 'https://example.test'),
        base: SetupBase(path: path, overlay: overlay),
      ),
    );
    picks = (await service.profileSelections(path))!;
  }

  Future<void> pick(String proxy, {String group = 'Myntra'}) async {
    await service.selectProfileProxy(
      path,
      ChangeProxyParams(groupName: group, proxyName: proxy),
    );
    picks = (await service.profileSelections(path))!;
  }

  Future<Map<String, Group>> shown() async {
    final data = ProxiesData.fromJson(
      (await service.invokeMethod(method: CoreMethod.proxyList))!
          as Map<String, dynamic>,
    );
    return {
      for (final name in data.all)
        name: Group.fromJson({
          ...data.proxies[name] as Map<String, dynamic>,
          'all': const <Object?>[],
        }),
    };
  }

  setUp(() => picks = {});

  final two = _servers([_node('A'), _node('B')]);
  final onlyA = _servers([_node('A')]);

  test('nobody who never picked is asked to', () async {
    await apply(two);
    expect(core.exit, 'A');
    await apply(_servers([_node('B')]));
    expect(core.exit, 'B');
    expect(picks, isEmpty);
  });

  test('a renamed server stays in use, and its pick is saved so', () async {
    await apply(two);
    await pick('B');
    await apply(_servers([_node('A'), _node('B new', host: 'B')]));
    expect(core.exit, 'B new');
    expect(picks, {'Myntra': 'B new'});
    await apply(_servers([_node('A'), _node('B again', host: 'B')]));
    expect(core.exit, 'B again');
  });

  test('a removed server lets nothing out until another is picked', () async {
    await apply(two);
    await pick('B');
    await apply(onlyA);
    expect(core.exit, 'REJECT');
    expect(core.exitOf('Myntra UDP'), 'REJECT');
    expect(picks, {'Myntra': 'B'});
    final groups = await shown();
    expect(groups.keys, ['Myntra']);
    expect(groups['Myntra']!.now, 'Myntra Blocked');

    await pick('A');
    expect(core.exit, 'A');
    await apply(two);
    expect(core.exit, 'A');
  });

  test('a server that comes back is used again, under any name', () async {
    await apply(two);
    await pick('B');
    await apply(onlyA);
    await apply(two);
    expect(core.exit, 'B');
    await apply(onlyA);
    await apply(_servers([_node('A'), _node('Back', host: 'B')]));
    expect(core.exit, 'Back');
  });

  test('what is known of a pick outlives the app', () async {
    await apply(two);
    await pick('B');
    final next = ConcordService.test(lifecycle, core.transport);
    addTearDown(next.close);
    await next.initialize(home.path);
    service = next;
    await apply(_servers([_node('A'), _node('B new', host: 'B')]));
    expect(core.exit, 'B new');
    expect(
      File(p.join(home.path, 'picked-servers.json')).readAsStringSync(),
      isNot(contains('secret')),
    );
  });

  test('a name kept is the server kept, whatever else changed', () async {
    await apply(two);
    await pick('B');
    await apply(_servers([_node('A'), _node('B', port: 8443)]));
    expect(core.exit, 'B');
    await apply(_servers([_node('A'), _node('B new', host: 'B', port: 8443)]));
    expect(core.exit, 'B new');
  });

  test('a new name and new details are another server', () async {
    await apply(two);
    await pick('B');
    await apply(_servers([_node('A'), _node('B new', host: 'B', port: 8443)]));
    expect(core.exit, 'REJECT');
    expect(picks, {'Myntra': 'B'});
  });

  test('of two alike, the one left carries on', () async {
    await apply(_servers([_node('A'), _node('B'), _node('Twin', host: 'B')]));
    await pick('B');
    await apply(_servers([_node('A'), _node('Twin', host: 'B')]));
    expect(core.exit, 'Twin');
  });

  test('names that moved on by one leave the server in use', () async {
    await apply(
      _servers([_node('HK 01', host: 'one'), _node('HK 02', host: 'two')]),
    );
    await pick('HK 01');
    final moved = _servers([
      _node('HK 01', host: 'zero'),
      _node('HK 02', host: 'one'),
      _node('HK 03', host: 'two'),
    ]);
    await apply(moved);
    expect(core.exit, 'HK 02');
    await pick('HK 01');
    expect(core.exit, 'HK 01');
    await apply(moved);
    expect(core.exit, 'HK 01');
  });

  group('a nested subscription', () {
    // The app lists these over the profile, under paths of its own.
    const overlay =
        'mode: global\n'
        'proxy-providers:\n'
        '  sub: {type: http, url: "https://sub.test", path: ./sub.yaml}\n';
    final loaded = '[{${_node('P1')}}, {${_node('P2')}}]';

    Future<void> pickP2() async {
      await apply(onlyA, overlay: overlay);
      core.load('sub', loaded);
      await pick('P2');
      core.lists.clear();
      await apply(onlyA, overlay: overlay);
    }

    test('lets nothing out by another server while it loads', () async {
      await pickP2();
      expect(core.exit, 'REJECT');
      expect(
        ((core.config['proxy-providers'] as Map)['sub'] as Map)['proxy'],
        'A',
      );
      core.load('sub', loaded);
      expect(core.exit, 'P2');
      expect(picks, {'Myntra': 'P2'});
    });

    test('keeps a server it renames', () async {
      await pickP2();
      core.load('sub', '[{${_node('P1')}}, {${_node('New', host: 'P2')}}]');
      await pumpEventQueue();
      expect(core.exit, 'New');
      picks = (await service.profileSelections(path))!;
      expect(picks, {'Myntra': 'New'});
      core.methods.clear();
      await apply(onlyA, overlay: overlay);
      expect(core.methods, isNot(contains('config.apply')));
      expect(core.exit, 'New');
    });

    test('that drops the server lets nothing out', () async {
      await pickP2();
      core.load('sub', loaded);
      await pumpEventQueue();
      core.definitions.clear();
      core.load('sub', '[{${_node('P1')}}]');
      await pumpEventQueue();
      expect(core.exit, 'REJECT');
      expect(core.definitions, ['P1']);
      core.load('sub', '[{${_node('P1')}}]');
      await pumpEventQueue();
      expect(core.definitions, ['P1']);
    });
  });

  group('the groups of a profile', () {
    const groups =
        'proxy-groups:\n'
        '  - {name: Auto, type: url-test, proxies: [A, B], url: "http://t.test"}\n'
        '  - {name: Video, type: select, proxies: [A, C]}\n'
        '  - {name: Proxy, type: select, proxies: [Auto, A, B]}\n'
        'rules:\n'
        '  - DOMAIN,video.test,Video\n'
        '  - MATCH,Proxy\n';
    const without =
        'proxy-groups:\n'
        '  - {name: Auto, type: url-test, proxies: [A], url: "http://t.test"}\n'
        '  - {name: Video, type: select, proxies: [A]}\n'
        '  - {name: Proxy, type: select, proxies: [Auto, A]}\n'
        'rules:\n'
        '  - DOMAIN,video.test,Video\n'
        '  - MATCH,Proxy\n';
    final all = _servers([_node('A'), _node('B'), _node('C')], groups);

    test('test and choose for themselves', () async {
      await apply(all);
      picks = {'Myntra': 'A', 'Auto': 'B'};
      await apply(_servers([_node('A')], without));
      expect(core.exitOf('Auto'), 'A');
    });

    test('go by the server picked on Home where theirs left', () async {
      picks = {'Myntra': 'B', 'Video': 'C'};
      await apply(all);
      expect((core.exit, core.exitOf('Video')), ('B', 'C'));
      await apply(
        _servers([_node('A'), _node('B')], groups.replaceAll('[A, C]', '[A]')),
      );
      expect((core.exit, core.exitOf('Video')), ('B', 'B'));
      expect(picks, {'Myntra': 'B', 'Video': 'C'});
      await apply(_servers([_node('A')], without));
      expect((core.exit, core.exitOf('Video')), ('REJECT', 'REJECT'));
    });

    test(
      'hold the one Home picks for in a profile that routes itself',
      () async {
        const own = 'mode: rule\n';
        picks = {'Proxy': 'B'};
        await apply(all, overlay: own);
        expect(core.exit, 'B');
        await apply(_servers([_node('A')], without), overlay: own);
        expect(core.exit, 'REJECT');
        expect((await shown())['Proxy']!.now, 'Myntra Blocked');
        await pick('Auto', group: 'Proxy');
        expect(core.exit, 'A');
      },
    );

    test('start over once picked where a pick inside them left', () async {
      const nested =
          'proxy-groups:\n'
          '  - {name: HK, type: select, proxies: [A, B]}\n'
          '  - {name: Proxy, type: select, proxies: [HK, A]}\n'
          'rules: ["MATCH,Proxy"]\n';
      const own = 'mode: rule\n';
      picks = {'Proxy': 'HK', 'HK': 'B'};
      await apply(two + nested, overlay: own);
      await apply(onlyA + nested.replaceAll('[A, B]', '[A]'), overlay: own);
      expect(core.exit, 'REJECT');
      await pick('HK', group: 'Proxy');
      expect(core.exit, 'A');
      expect(picks, {'Proxy': 'HK', 'HK': 'A'});
    });

    test('stay as they are where a server is dialled through them', () async {
      final front = _servers(
        [_node('A'), '${_node('S')}, dialer-proxy: Front'],
        'proxy-groups:\n'
        '  - {name: Front, type: select, proxies: [A]}\n',
      );
      picks = {'Myntra': 'S', 'Front': 'Gone'};
      await apply(front);
      expect((core.exit, core.exitOf('Front')), ('S', 'A'));
    });
  });

  group('a run that goes on through a change', () {
    Map<String, Object?> through(String server) => {
      'id': server,
      'start': 0,
      'chains': [server, 'Myntra'],
      'providerChains': ['', ''],
      'ruleIndex': 1,
    };

    setUp(() async {
      await apply(two);
      await pick('B');
      core
        ..connections = [through('A'), through('B')]
        ..methods.clear()
        ..exits.clear();
    });

    test('ends what went by a server that left, and moves nothing', () async {
      await apply(onlyA);
      expect(core.methods, isNot(contains('engine.stop')));
      expect(core.exits, ['REJECT']);
      expect(core.closed, ['A', 'B']);
      expect(core.exit, 'REJECT');
      expect(picks, {'Myntra': 'B'});
    });

    test(
      'takes no other server for it by what the last profile listed',
      () async {
        await apply(
          _servers([_node('A'), _node('B'), _node('Twin', host: 'B')]),
        );
        core.exits.clear();
        await apply(_servers([_node('A'), _node('Twin', host: 'C')]));
        await pumpEventQueue();
        expect(core.exits, ['REJECT']);
        expect(core.exit, 'REJECT');
      },
    );

    test('goes by the new name from the first moment', () async {
      await apply(_servers([_node('A'), _node('B new', host: 'B')]));
      expect(core.methods, isNot(contains('engine.stop')));
      expect(core.exits, ['B new']);
      core.exits.clear();
      await apply(
        _servers([_node('B new', host: 'A'), _node('Last', host: 'B')]),
      );
      expect(core.exits, ['Last']);
    });

    test('keeps what it knew where the next profile fails', () async {
      final renamed = _servers([_node('A'), _node('B new', host: 'B')]);
      Future<void> fail() async {
        core.profile = renamed;
        await expectLater(
          service.setupConfig(
            SetupParams(
              selectedMap: picks,
              options: const CoreOptions(testUrl: 'https://example.test'),
              base: SetupBase(path: path, overlay: 'mode: global\n'),
            ),
          ),
          throwsA(anything),
        );
        expect(await service.profileSelections(path), isNull);
      }

      core.refuses = true;
      await fail();
      core.refuses = false;
      await apply(two);
      expect(core.exit, 'B');
      expect(picks, {'Myntra': 'B'});

      core.fellBack = true;
      await fail();
      core.fellBack = false;
      await apply(two);
      expect(core.exit, 'B');
      expect(picks, {'Myntra': 'B'});

      core.refuses = true;
      await fail();
      core.refuses = false;
      await apply(renamed);
      expect(core.exit, 'B new');
      expect(picks, {'Myntra': 'B new'});
    });

    test('is not changed where nothing else is asked for', () async {
      Future<int> applies(String profile) async {
        core.methods.clear();
        await apply(profile);
        return core.methods.where((name) => name == 'config.apply').length;
      }

      expect(await applies(two), 0);
      expect(await applies(onlyA), 1);
      expect(await applies(onlyA), 0);
      expect(core.exit, 'REJECT');

      await pick('A');
      await applies(onlyA);
      expect(await applies(onlyA), 0);
      expect(core.exit, 'A');

      await applies(two);
      await pick('B');
      expect(await applies(two), 0);
      picks = {'Myntra': 'A'};
      expect(await applies(two), 1);
      expect(core.exit, 'A');
    });
  });

  test('a guarded run holds, and comes back, behind its block', () async {
    final helper = FakeConcordHelper();
    service = ConcordService.test(
      lifecycle,
      core.transport,
      guard: helper.client,
    );
    await service.initialize(home.path);
    const tun = 'mode: rule\ntun: {enable: true}\n';
    await apply(two, overlay: tun);
    await service.startListener();
    await pick('B');
    await apply(onlyA, overlay: tun);
    expect(core.exit, 'REJECT');
    expect(helper.state, 'protected');
    expect((await shown()).keys, ['Myntra']);
    expect(picks, {'Myntra': 'B'});
    await apply(two, overlay: tun);
    expect(core.exit, 'B');

    // A guarded run leaves the mesh out, and with it what that dials through.
    picks = {'Myntra': 'B', 'Video': 'Gone'};
    await apply(
      '$two'
      'proxy-groups:\n'
      '  - {name: Video, type: select, proxies: [A]}\n',
      overlay:
          '${tun}mesh: {m: {dialer-proxy: Video}}\n'
          'rules: ["DOMAIN,video.test,Video"]\n',
    );
    expect(core.config['rules'], contains('DOMAIN,video.test,Video'));
    expect(core.exitOf('Video'), 'B');
  });
}
