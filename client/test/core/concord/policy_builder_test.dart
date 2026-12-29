import 'dart:collection';
import 'dart:math';

import 'package:fl_clash/common/task.dart';
import 'package:fl_clash/core/concord/concord.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

class _CountingMembers extends UnmodifiableListView<String> {
  _CountingMembers(super.source);

  int visits = 0;

  @override
  Iterator<String> get iterator {
    visits++;
    return super.iterator;
  }
}

const _profile = <String, dynamic>{
  'proxies': [
    {'name': 'Edge', 'type': 'naive', 'server': 'edge.test:443'},
    {'name': 'Edge UDP', 'type': 'hysteria2', 'server': 'edge.test'},
    {'name': 'Other', 'type': 'ss', 'server': 'other.test'},
    {'name': 'Plain', 'type': 'direct'},
  ],
  'proxy-groups': [
    {
      'name': 'Proxy',
      'type': 'select',
      'proxies': ['Other', 'DIRECT'],
    },
    {
      'name': 'Rest',
      'type': 'select',
      'proxies': ['DIRECT', 'Proxy'],
    },
  ],
  'sub-rules': {
    'x': ['MATCH,DIRECT'],
  },
  'rules': ['DOMAIN,video.test,Proxy', 'DOMAIN,home.test,DIRECT', 'MATCH,Rest'],
};

Map<String, dynamic> _groupOf(Map<String, dynamic> config, String name) =>
    (config['proxy-groups'] as List).cast<Map<String, dynamic>>().firstWhere(
      (group) => group['name'] == name,
    );

void main() {
  group('routeConcordProfile', () {
    test('global mode keeps only what a server carries', () {
      final routed = routeConcordProfile(
        {..._profile, 'mode': 'global'},
        lanRules: ['IP-CIDR,10.0.0.0/8,REJECT,no-resolve'],
      );
      expect(routed['mode'], 'rule');
      expect(routed['rules'], [
        'IP-CIDR,10.0.0.0/8,REJECT,no-resolve',
        'DOMAIN,video.test,Proxy',
        'NETWORK,UDP,Myntra UDP',
        'NETWORK,TCP,Myntra',
        'MATCH,REJECT',
      ]);
      expect(routed, isNot(contains('sub-rules')));
      expect(_groupOf(routed, 'Myntra')['proxies'], [
        'Edge',
        'Other',
        'Edge UDP',
      ]);
      expect(_groupOf(routed, 'Proxy')['proxies'], ['Other']);
      expect(_groupOf(routed, 'Myntra UDP')['proxies'], [
        'REJECT',
        'Edge',
        'Edge UDP',
        'Other',
      ]);
    });

    test('rule mode leaves a profile that routes itself alone', () {
      final routed = routeConcordProfile({..._profile, 'mode': 'rule'});
      expect(routed['rules'], _profile['rules']);
      expect(routed['sub-rules'], _profile['sub-rules']);
      expect(_groupOf(routed, 'Rest'), {
        'name': 'Rest',
        'type': 'select',
        'proxies': ['DIRECT', 'Proxy'],
      });
    });

    test('a guarded run keeps no direct route of the profile', () {
      final routed = routeConcordProfile({
        ..._profile,
        'mode': 'rule',
      }, guarded: true);
      expect(routed, isNot(contains('sub-rules')));
      expect(
        (routed['rules'] as List).where((rule) => '$rule'.contains('DIRECT')),
        everyElement(contains('RULE-SET,myntra-')),
      );
      expect((routed['rules'] as List).last, 'MATCH,REJECT');
    });

    test('a plain server list goes China-direct in rule mode', () {
      final routed = routeConcordProfile(
        {
          'mode': 'rule',
          'proxies': [
            {'name': 'Edge', 'type': 'ss', 'server': 'edge.test'},
            {'name': 'Other', 'type': 'ss', 'server': 'other.test'},
          ],
          'proxy-groups': [
            {
              'name': 'Myntra',
              'type': 'select',
              'proxies': ['Edge', 'Other'],
            },
          ],
          'rules': ['DOMAIN,added.test,Other', 'MATCH,Myntra'],
        },
        geodata: (cnDomainPath: 'a.mrs', cnIpPath: 'b.mrs'),
      );
      expect(routed['rules'], [
        ...buildChinaDirectRuleLines(
          hasCnDomain: true,
          hasCnIp: true,
        ).where((line) => line.startsWith('AND,')),
        'RULE-SET,myntra-cn-domain,DIRECT',
        'RULE-SET,myntra-cn-ip,DIRECT,no-resolve',
        'RULE-SET,myntra-as132203,DIRECT,no-resolve',
        'DOMAIN,added.test,Other',
        'NETWORK,UDP,Myntra UDP',
        'NETWORK,TCP,Myntra',
        'MATCH,REJECT',
      ]);
      expect(routed['proxy-groups'], hasLength(2));
    });

    group('the checks an identity page runs', () {
      const checks = ['fpcdn.io', 'fpjs.io', 'fptls.com', 'withpersona.com'];
      Map<String, dynamic> withRules(List<String> rules) => {
        ..._profile,
        'mode': 'rule',
        'proxy-groups': [
          ..._profile['proxy-groups'] as List,
          {
            'name': 'Ads',
            'type': 'select',
            'proxies': ['REJECT', 'DIRECT'],
          },
        ],
        'rules': rules,
      };
      List<String> to(String target) => [
        for (final domain in checks) 'DOMAIN-SUFFIX,$domain,$target',
      ];
      Iterable<String> firstOf(Map<String, dynamic> routed) =>
          (routed['rules'] as List).cast<String>().take(checks.length);

      for (final guarded in [true, false]) {
        final run = guarded ? 'a guarded run' : 'an open run';

        test('leave past the ad rules in $run', () {
          for (final refused in ['REJECT', 'REJECT-DROP', 'Ads']) {
            final routed = routeConcordProfile(
              withRules([...to(refused), 'MATCH,Proxy']),
              guarded: guarded,
            );
            expect(
              firstOf(routed),
              to(guarded ? 'Myntra' : 'Proxy'),
              reason: refused,
            );
          }
        });

        test('leave where claude.ai does in $run', () {
          for (final rule in [
            'DOMAIN,Claude.ai,Edge',
            'DOMAIN-SUFFIX,claude.ai,Edge',
            'DOMAIN-SUFFIX,ai,Edge',
            'DOMAIN-KEYWORD,claude,Edge',
          ]) {
            final routed = routeConcordProfile(
              withRules([...to('REJECT'), rule, 'MATCH,Proxy']),
              guarded: guarded,
            );
            expect(firstOf(routed), to('Edge'), reason: rule);
          }
        });

        test('never leave directly for want of a server rule in $run', () {
          final routed = routeConcordProfile(
            withRules([
              ...to('REJECT'),
              'DOMAIN-SUFFIX,claude.ai,REJECT',
              'MATCH,Rest',
            ]),
            guarded: guarded,
          );
          expect(firstOf(routed), to('Myntra'));
        });

        test('need no rule where the profile refuses nothing in $run', () {
          final routed = routeConcordProfile(
            withRules(['DOMAIN,video.test,Other', 'MATCH,Proxy']),
            guarded: guarded,
          );
          expect('${routed['rules']}', isNot(contains('fpjs.io')));
        });
      }
    });

    test('a profile without servers refuses everything in global mode', () {
      final routed = routeConcordProfile({
        'mode': 'global',
        'rules': ['MATCH,DIRECT'],
      });
      expect(_groupOf(routed, 'Myntra')['proxies'], ['REJECT']);
    });
  });

  group('a guarded run', () {
    Map<String, dynamic> route(
      Map<String, dynamic> profile, {
      bool guarded = true,
    }) => routeConcordProfile({
      ...profile,
      'proxies': [
        {'name': 'Edge', 'type': 'ss', 'server': 'edge.test'},
        {'name': 'Plain', 'type': 'direct'},
        ...?profile['proxies'] as List?,
      ],
    }, guarded: guarded);

    List<Object?> namesOf(Object? items) => [
      for (final item in items as List) (item as Map)['name'],
    ];

    test('leaves a group named like ours only its servers', () {
      final routed = route({
        'proxy-groups': [
          {
            'name': 'Myntra',
            'type': 'select',
            'proxies': ['DIRECT', 'Plain', 'Out', 'Auto', 'Edge'],
          },
          {
            'name': 'Out',
            'type': 'select',
            'proxies': ['DIRECT'],
          },
          {
            'name': 'Auto',
            'type': 'url-test',
            'proxies': ['DIRECT', 'Edge'],
          },
        ],
        'rules': ['MATCH,Myntra'],
      });
      expect(_groupOf(routed, 'Myntra')['proxies'], ['Auto', 'Edge']);
      expect(_groupOf(routed, 'Auto')['proxies'], ['Edge']);
    });

    test('puts our group where one named like it has no server', () {
      for (final profile in [
        {
          'proxy-groups': [
            {
              'name': 'Myntra',
              'type': 'select',
              'proxies': ['DIRECT', 'Plain'],
            },
          ],
          'rules': ['DOMAIN,a.test,Myntra', 'MATCH,DIRECT'],
        },
        {
          'proxies': [
            {'name': 'Myntra', 'type': 'direct'},
          ],
          'rules': ['DOMAIN,a.test,Myntra', 'MATCH,DIRECT'],
        },
      ]) {
        final routed = route(profile);
        expect(namesOf(routed['proxies']), ['Edge']);
        expect(namesOf(routed['proxy-groups']), [
          'Myntra',
          'Myntra UDP',
          concordRefusalGroup,
        ]);
        expect(_groupOf(routed, 'Myntra')['proxies'], ['Edge']);
        expect(routed['rules'], isNot(contains('DOMAIN,a.test,Myntra')));
      }
    });

    test('downloads through a server what our group would wait for', () {
      final routed = route({
        'proxy-groups': [
          {'name': 'Myntra', 'type': 'select', 'use': 'nested'},
        ],
        'proxy-providers': {
          'nested': {'type': 'http', 'url': 'https://nested.test'},
        },
        'rules': ['MATCH,Myntra'],
      });
      expect(_groupOf(routed, 'Myntra'), {
        'name': 'Myntra',
        'type': 'select',
        'use': 'nested',
        'proxies': <String>[],
        'exclude-type': contains('Direct'),
        'empty-fallback': 'REJECT',
      });
      expect(
        (routed['proxy-providers'] as Map)['nested'],
        containsPair('proxy', 'Edge'),
      );
    });

    test('leaves nothing direct for the Core to test', () {
      final routed = route({
        'proxies': [
          {'name': 'Blocked', 'type': 'reject'},
        ],
        'proxy-groups': [
          {
            'name': 'Idle',
            'type': 'fallback',
            'proxies': ['Edge', 'DIRECT', 'Plain'],
          },
        ],
        'rules': ['DOMAIN,a.test,Blocked', 'MATCH,Edge'],
      });
      expect(namesOf(routed['proxies']), ['Edge', 'Blocked']);
      expect(_groupOf(routed, 'Idle')['proxies'], ['Edge']);
      expect(routed['rules'], contains('DOMAIN,a.test,Blocked'));
    });

    test('is the only one to lose what leaves directly', () {
      final groups = [
        {
          'name': 'Myntra',
          'type': 'select',
          'proxies': ['DIRECT', 'Idle', 'Edge'],
        },
        {
          'name': 'Idle',
          'type': 'fallback',
          'proxies': ['Edge', 'DIRECT', 'Plain'],
        },
      ];
      final routed = route({
        'mode': 'global',
        'proxy-groups': groups,
        'proxy-providers': {
          'nested': {'type': 'http', 'url': 'https://nested.test'},
        },
        'rules': ['MATCH,DIRECT'],
      }, guarded: false);
      expect(namesOf(routed['proxies']), ['Edge', 'Plain']);
      expect((routed['proxy-groups'] as List).skip(1), groups);
      expect(
        (routed['proxy-providers'] as Map)['nested'],
        isNot(contains('exclude-type')),
      );
    });

    test('still dials a server directly', () {
      final front = {
        'name': 'Front',
        'type': 'select',
        'proxies': ['Plain', 'Edge'],
      };
      final routed = route({
        'proxies': [
          {
            'name': 'Far',
            'type': 'ss',
            'server': 'far.test',
            'dialer_proxy': 'Front',
          },
        ],
        'proxy-groups': [front],
        'rules': ['MATCH,Far'],
      });
      expect(_groupOf(routed, 'Front'), front);
      expect(namesOf(routed['proxies']), ['Edge', 'Plain', 'Far']);
    });

    test('lets a profile with no server fetch its first ones its own way', () {
      final front = {
        'name': 'Front',
        'type': 'select',
        'proxies': ['DIRECT'],
      };
      final routed = routeConcordProfile({
        'proxy-groups': [front],
        'proxy-providers': {
          'nested': {
            'type': 'http',
            'url': 'https://nested.test',
            'proxy': 'Front',
          },
        },
        'rules': ['MATCH,DIRECT'],
      }, guarded: true);
      expect(_groupOf(routed, 'Front'), front);
      expect(
        (routed['proxy-providers'] as Map)['nested'],
        containsPair('proxy', 'Front'),
      );
    });

    test('takes only servers from a nested subscription', () {
      final routed = route({
        'proxy-providers': {
          'plain': {'type': 'http', 'url': 'https://plain.test'},
          'picky': {
            'type': 'inline',
            'exclude-type': 'ssh',
            'payload': [
              {'name': 'Out', 'type': 'Direct'},
              {'name': 'Shell', 'type': 'ssh', 'server': 'shell.test'},
              {'name': 'Near', 'type': 'http', 'server': 'near.test'},
              {'name': 'Blocked', 'type': 'reject'},
            ],
          },
        },
        'rules': ['MATCH,Edge'],
      });
      final {'plain': Map plain, 'picky': Map picky} =
          routed['proxy-providers'] as Map;
      expect(plain['exclude-type'], startsWith('Direct|Compatible|'));
      expect(plain, isNot(contains('payload')));
      expect(picky['exclude-type'], startsWith('ssh|Direct|Compatible|'));
      expect(namesOf(picky['payload']), ['Near', 'Blocked']);
    });

    test('gives no nested node a name its rules end at', () {
      String named(String name, [Map<String, dynamic>? override]) {
        final routed = route({
          'proxy-providers': {
            'nested': {
              'type': 'http',
              'url': 'https://nested.test',
              'override': override,
            },
          },
          'rules': ['MATCH,Edge'],
        });
        final nested = (routed['proxy-providers'] as Map)['nested'] as Map;
        final taken = nested['override'] as Map;
        for (final rename in taken['proxy-name'] as List) {
          final {'pattern': String from, 'target': String to} = rename as Map;
          name = name.replaceAll(RegExp(from), to);
        }
        return '${taken['additional-prefix'] ?? ''}$name'
            '${taken['additional-suffix'] ?? ''}';
      }

      expect(named('Near'), 'Near');
      expect(named('Myntra'), 'Myntra [node]');
      expect(named('Myntra UDP'), 'Myntra UDP [node]');
      expect(
        named('Far', {
          'proxy-name': [
            {'pattern': 'Far', 'target': 'REJECT'},
          ],
        }),
        'REJECT [node]',
      );
      expect(
        named('UD', {'Additional-Prefix': 'Myntra ', 'additional-suffix': 'P'}),
        'Myntra UD [node]P',
      );
    });

    test('ends its rules at a group no nested node can be named like', () {
      final profile = {
        'proxies': [
          {'name': 'Edge', 'type': 'ss', 'server': 'edge.test'},
        ],
        'rules': ['MATCH,Edge'],
      };
      final routed = routeConcordProfile(
        profile,
        guarded: true,
        lanRules: buildLockdownLanRules(
          lanAllowList: ['10.0.0.0/8'],
          refusal: concordRefusalGroup,
        ),
      );
      final rules = (routed['rules'] as List).cast<String>();
      expect(concordRefusalGroup, matches(RegExp(r'^Myntra [0-9a-f]{32}$')));
      expect(_groupOf(routed, concordRefusalGroup), {
        'name': concordRefusalGroup,
        'type': 'select',
        'hidden': true,
        'proxies': ['REJECT'],
      });
      expect(rules.take(5), [
        'IP-CIDR6,::/0,$concordRefusalGroup,no-resolve',
        'IP-CIDR,10.0.0.0/8,DIRECT,no-resolve',
        'IP-CIDR,0.0.0.0/8,$concordRefusalGroup,no-resolve',
        'IP-CIDR,10.0.0.0/8,$concordRefusalGroup,no-resolve',
        'IP-CIDR,127.0.0.0/8,DIRECT,no-resolve',
      ]);
      expect(rules.sublist(rules.length - 5), [
        'NETWORK,UDP,Myntra UDP',
        'NETWORK,TCP,Myntra',
        'NETWORK,UDP,$concordRefusalGroup',
        'NETWORK,TCP,$concordRefusalGroup',
        'MATCH,REJECT',
      ]);

      final open = routeConcordProfile({...profile, 'mode': 'global'});
      expect('$open', isNot(contains(concordRefusalGroup)));
    });

    test('takes from hosts only what its servers are dialled at', () {
      const hosts = {
        'www.cn.test': '203.0.113.1',
        '+.open.test': ['127.0.0.1', '203.0.113.2'],
        'Edge.Test': ['203.0.113.3', '2001:db8::3'],
        '+.far.test': '203.0.113.4',
        '*.far.test': '203.0.113.5',
        'peer.test': 'alias.test',
        'alias.test': '203.0.113.6',
        'near.test': 'elsewhere.test',
        'lan.test': 'lan',
        'nested.test': '203.0.113.7',
        '+.x.test': '203.0.113.8',
        'x.test': '203.0.113.9',
      };
      Map<String, dynamic> profile(String mode) => {
        'mode': mode,
        'hosts': hosts,
        'proxies': [
          {'name': 'Far', 'type': 'ss', 'server': 'a.far.test'},
          {'name': 'Deep', 'type': 'ss', 'server': 'b.a.far.test'},
          {
            'name': 'Peers',
            'type': 'wireguard',
            'peers': [
              {'Server': 'peer.test'},
            ],
          },
          {'name': 'Near', 'type': 'ss', 'server': 'near.test'},
          {'name': 'Lan', 'type': 'ss', 'server': 'lan.test'},
          {'name': 'X', 'type': 'naive', 'server': 'X.test:443'},
          {'name': 'Odd', 'type': 'ss', 'server': 'a,b).open.test'},
          {'name': 'Number', 'type': 'ss', 'server': '203.0.113.10'},
        ],
        'proxy-providers': {
          'nested': {
            'type': 'inline',
            'payload': [
              {'name': 'Nested', 'type': 'ss', 'server': 'nested.test'},
            ],
          },
        },
        'rules': ['MATCH,Edge'],
      };
      final routed = route(profile('rule'));
      expect(routed['hosts'], {
        'edge.test': ['203.0.113.3', '2001:db8::3'],
        'a.far.test': ['203.0.113.5'],
        'b.a.far.test': ['203.0.113.4'],
        'peer.test': ['203.0.113.6'],
        'x.test': ['203.0.113.9'],
        'nested.test': ['203.0.113.7'],
      });
      expect((routed['rules'] as List).take(13), [
        for (final name in (routed['hosts'] as Map).keys) ...[
          'DOMAIN,$name,Myntra',
          'DOMAIN,$name,$concordRefusalGroup',
        ],
        contains('RULE-SET,myntra-'),
      ]);
      expect(route({'hosts': hosts, 'proxies': null})['hosts'], {
        'edge.test': ['203.0.113.3', '2001:db8::3'],
      });
      expect(
        route({
          'hosts': const {'www.cn.test': '203.0.113.1'},
        }),
        isNot(contains('hosts')),
      );
      for (final mode in ['rule', 'global']) {
        final open = route(profile(mode), guarded: false);
        expect(open['hosts'], hosts);
        expect(open['rules'], isNot(contains(startsWith('DOMAIN,'))));
      }
    });

    test('drops what asks a script the run leaves out', () {
      final profile = {
        'rules': [
          'SCRIPT,s,Edge2',
          'AND,((NETWORK,TCP),(OR,(( Script,s),(DST-PORT,1)))),Edge2',
          'DOMAIN,script.test,Edge2',
          'MATCH,Edge',
        ],
        'proxies': [
          {'name': 'Edge2', 'type': 'ss', 'server': 'edge.test'},
        ],
      };
      expect(
        (route(profile)['rules'] as List).where(
          (rule) => '$rule'.toLowerCase().contains('script'),
        ),
        ['DOMAIN,script.test,Edge2'],
      );
      expect(route(profile, guarded: false)['rules'], profile['rules']);
    });

    test('leaves nothing direct for a mesh it leaves out', () {
      final routed = route({
        'mesh': {
          'tailscale': {'enable': true, 'dialer-proxy': 'Front'},
        },
        'proxy-groups': [
          {
            'name': 'Front',
            'type': 'url-test',
            'proxies': ['DIRECT', 'Edge'],
          },
        ],
        'rules': ['MATCH,Edge'],
      });
      expect(_groupOf(routed, 'Front')['proxies'], ['Edge']);
    });

    test('finds a server through groups that share and repeat members', () {
      const leaves = ['Edge', 'Plain', 'DIRECT', 'REJECT', 'Gone'];
      final random = Random(206);
      // What a group can come to, by trying every way through it.
      int reach(
        String name,
        Map<String, List<String>> groups, [
        Set<String> above = const {},
      ]) => switch (groups[name]) {
        null => switch (name) {
          'Edge' => 2,
          'REJECT' => 1,
          _ => 0,
        },
        _ when above.contains(name) => 0,
        final members => [
          0,
          for (final member in members) reach(member, groups, {...above, name}),
        ].reduce(max),
      };

      for (var round = 0; round < 300; round++) {
        final names = [for (var i = 0; i < 6; i++) 'G$i'];
        final groups = {
          for (final name in names)
            name: [
              for (var i = random.nextInt(4); i >= 0; i--)
                random.nextBool()
                    ? names[random.nextInt(names.length)]
                    : leaves[random.nextInt(leaves.length)],
            ],
        };
        final routed = route({
          'proxy-groups': [
            for (final MapEntry(:key, :value) in groups.entries)
              {'name': key, 'type': 'url-test', 'proxies': value},
          ],
          'rules': [
            for (final name in names) 'DOMAIN,${name.toLowerCase()}.test,$name',
            'MATCH,G0',
          ],
        });
        for (final MapEntry(key: name, value: members) in groups.entries) {
          final kept = [
            for (final member in members)
              if (reach(member, groups) > 0) member,
          ];
          expect(
            _groupOf(routed, name)['proxies'],
            kept.isEmpty ? ['REJECT'] : kept,
            reason: '$groups',
          );
          final best = reach(name, groups);
          expect(
            (routed['rules'] as List).contains(
              'DOMAIN,${name.toLowerCase()}.test,$name',
            ),
            best == 1 || best == 2 && name != 'G0',
            reason: '$groups',
          );
        }
      }
    });

    test('rules sharing a default path do not keep walking its tail', () {
      int visits(int count) {
        final members = _CountingMembers(['Edge']);
        final routed = route({
          'proxy-groups': [
            {'name': 'Tail', 'type': 'select', 'proxies': members},
            for (var i = 0; i < count; i++)
              {
                'name': 'G$i',
                'type': 'select',
                'proxies': ['Tail'],
              },
          ],
          'rules': [
            for (var i = 0; i < count; i++) 'DOMAIN,g$i.test,G$i',
            'MATCH,DIRECT',
          ],
        });
        expect(routed['rules'], contains('DOMAIN,g0.test,G0'));
        return members.visits;
      }

      final one = visits(1);
      expect(one, isPositive);
      expect(visits(200), one);
    });

    test('takes groups nested deep, or wide at every level', () {
      Map<String, dynamic> group(String name, List<String> members) => {
        'name': name,
        'type': 'select',
        'proxies': members,
      };
      final routed = route({
        'proxy-groups': [
          for (var i = 0; i < 20000; i++)
            group('D$i', [i == 19999 ? 'Edge' : 'D${i + 1}']),
          for (var i = 0; i < 60; i++)
            for (final side in ['A', 'B'])
              group(
                '$side$i',
                i == 59 ? ['DIRECT'] : ['A${i + 1}', 'B${i + 1}'],
              ),
        ],
        'rules': [
          for (var i = 0; i < 20000; i++) 'DOMAIN,d$i.test,D$i',
          'DOMAIN,a.test,A0',
          'MATCH,DIRECT',
        ],
      });
      expect(routed['rules'], contains('DOMAIN,d0.test,D0'));
      expect(routed['rules'], contains('DOMAIN,d19999.test,D19999'));
      expect(routed['rules'], isNot(contains('DOMAIN,a.test,A0')));
      expect(_groupOf(routed, 'D0')['proxies'], ['D1']);
      expect(_groupOf(routed, 'A0')['proxies'], ['REJECT']);
    });

    test('reads the target of a rule where the Core does', () {
      final routed = route({
        'proxies': [
          {'name': 'Edge\t', 'type': 'direct'},
          {'name': 'Edge"', 'type': 'ss', 'server': 'edge.test'},
        ],
        'rules': [
          'PROCESS-NAME-REGEX,curl|x,Edge,DIRECT',
          'proce\u00DF-name-regex,curl|x,Edge,DIRECT',
          'USER-AGENT,"curl, Edge",DIRECT',
          'USER-AGENT, "curl, x" , Edge ',
          'PROCESS-PATH-REGEX,curl|x,Edge,DIRECT',
          'DOMAIN-REGEX,a|x,Edge,DIRECT',
          'DOMAIN-REGEX,^a{1,2}\$,Edge',
          'DOMAIN,a.test,Edge\t',
          'DOMAIN,a.test , Edge ',
          'MATCH,DIRECT',
        ],
      });
      expect(
        (routed['rules'] as List).where((rule) => '$rule'.contains('Edge')),
        [
          'USER-AGENT, "curl, x" , Edge ',
          'DOMAIN-REGEX,^a{1,2}\$,Edge',
          'DOMAIN,a.test , Edge ',
        ],
      );
    });

    test('reads keys in any case, as the Core does', () {
      final routed = route({
        'proxy-groups': [
          {
            'name': 'Spare',
            'type': 'select',
            'Proxies': ['DIRECT', 'Edge'],
            'proxies': ['Edge'],
            'Exclude-Type': 'ss',
            'Empty-Fallback': 'DIRECT',
          },
        ],
        'proxy-providers': {
          'nested': {
            'type': 'http',
            'url': 'https://nested.test',
            'Proxy': 'DIRECT',
          },
        },
        'rule-providers': {
          'list': {
            'Type': 'http',
            'behavior': 'domain',
            'url': 'https://list.test',
            'Proxy': 'DIRECT',
          },
        },
        'rules': ['RULE-SET,list,Spare', 'MATCH,DIRECT'],
      });
      expect(_groupOf(routed, 'Spare'), {
        'name': 'Spare',
        'type': 'select',
        'proxies': ['Edge'],
        'exclude-type': startsWith('ss|Direct|'),
        'empty-fallback': 'REJECT',
      });
      for (final (section, name) in [
        ('proxy-providers', 'nested'),
        ('rule-providers', 'list'),
      ]) {
        final provider = (routed[section] as Map)[name] as Map;
        expect(provider, containsPair('proxy', 'Myntra'));
        expect(provider, isNot(contains('Proxy')));
      }
    });
  });

  group('holdMissingPicks', () {
    Map<String, dynamic> hold(
      Map<String, dynamic> config,
      Map<String, String> picks, {
      bool global = false,
    }) => holdMissingPicks(
      routeConcordProfile({...config, if (global) 'mode': 'global'}),
      picks,
    );

    test('changes nothing where every pick is still there', () {
      final routed = routeConcordProfile(_profile);
      for (final picks in const [
        <String, String>{},
        {'Rest': ''},
        {'Rest': 'Proxy', 'Proxy': 'Other'},
        {'Rest': 'DIRECT', 'Proxy': 'REJECT'},
        {'Nobody': 'Gone'},
      ]) {
        expect(holdMissingPicks(routed, picks), same(routed), reason: '$picks');
      }
    });

    test('has what everything else goes by refuse, and the rest follow', () {
      final held = hold(_profile, const {'Rest': 'Gone', 'Myntra': 'Gone'});
      expect(_groupOf(held, 'Rest')['proxies'], [
        concordBlockedGroup,
        'DIRECT',
        'Proxy',
      ]);
      expect(_groupOf(held, 'Myntra')['proxies'], [
        'Rest',
        'Edge',
        'Other',
        'Edge UDP',
      ]);
      expect(_groupOf(held, 'Proxy')['proxies'], ['Other', 'DIRECT']);
      expect(_groupOf(held, concordBlockedGroup)['proxies'], ['REJECT']);

      final global = hold(_profile, const {
        'Myntra': 'Gone',
        'Proxy': 'Gone',
      }, global: true);
      expect(
        (_groupOf(global, 'Myntra')['proxies'] as List).first,
        concordBlockedGroup,
      );
      expect(_groupOf(global, 'Proxy')['proxies'], ['Myntra', 'Other']);
    });

    test('refuses inside the group picked', () {
      final held = hold(_profile, const {'Rest': 'Proxy', 'Proxy': 'Gone'});
      expect(_groupOf(held, 'Rest')['proxies'], ['DIRECT', 'Proxy']);
      expect(
        (_groupOf(held, 'Proxy')['proxies'] as List).first,
        concordBlockedGroup,
      );
    });

    test('leaves the name to the app', () {
      final held = hold(
        {
          ..._profile,
          'proxies': [
            ..._profile['proxies'] as List,
            {'name': concordBlockedGroup, 'type': 'direct'},
          ],
        },
        const {'Myntra': 'Gone'},
        global: true,
      );
      expect(
        (held['proxies'] as List).map((proxy) => (proxy as Map)['name']),
        isNot(contains(concordBlockedGroup)),
      );
      expect(_groupOf(held, concordBlockedGroup)['type'], 'select');
    });

    test('fetches a nested subscription through a server that is there', () {
      const nested = {
        'sub': {'type': 'http', 'url': 'https://sub.test'},
        'local': {'type': 'file', 'path': 'sub.yaml'},
      };
      final held = hold(
        {..._profile, 'proxy-providers': nested},
        const {'Myntra': 'Nested'},
        global: true,
      );
      final providers = held['proxy-providers'] as Map<String, dynamic>;
      expect(providers['sub'], containsPair('proxy', 'Edge'));
      expect(providers['local'], isNot(contains('proxy')));
    });

    test('leaves a group open that has to fetch its first servers', () {
      final routed = routeConcordProfile(const {
        'proxy-providers': {
          'sub': {'type': 'http', 'url': 'https://sub.test'},
        },
        'proxy-groups': [
          {
            'name': 'Proxy',
            'type': 'select',
            'use': ['sub'],
          },
        ],
        'rules': ['MATCH,Proxy'],
      });
      expect(holdMissingPicks(routed, const {'Proxy': 'Nested'}), same(routed));
    });
  });

  group('buildConcordPolicy', () {
    test('keeps a pick that left, and lets nothing out for it', () {
      ConcordBuiltPolicy build(Map<String, String> picks) =>
          buildConcordPolicy('''
proxies:
  - {name: NodeA, type: ss, server: a.example.com, port: 443, cipher: none, password: p}
''', ConcordPolicyOptions(mixedPort: 7890, selectedGroups: picks));

      final never = build(const {});
      expect(never.initialSelection[concordLockdownGroup], 'NodeA');
      expect(
        (_groupOf(never.config, concordLockdownGroup)['proxies'] as List).first,
        'NodeA',
      );

      final left = build(const {
        concordLockdownGroup: 'Gone',
        concordSafeguardGroup: 'Gone',
      });
      expect(left.initialSelection[concordLockdownGroup], 'Gone');
      expect(left.initialUdpCarrier, isNull);
      expect(
        (_groupOf(left.config, concordLockdownGroup)['proxies'] as List).first,
        concordBlockedGroup,
      );
      expect(
        (_groupOf(left.config, concordSafeguardGroup)['proxies'] as List).first,
        concordLockdownGroup,
      );
    });

    test(
      'builds lockdown groups, UDP pairing, Safeguard, and fail-closed rules',
      () {
        const yaml = '''
proxies:
  - {name: Edge Naive, type: naive, server: edge.example.com, port: 443, username: u, password: p}
  - {name: Edge HY2, type: hysteria2, server: edge.example.com, port: 443, password: p}
  - {name: Lonely HTTP, type: http, server: lonely.example.com, port: 8080}
''';

        final built = buildConcordPolicy(
          yaml,
          const ConcordPolicyOptions(mixedPort: 7890),
        );

        const listed = ['Edge Naive', 'Lonely HTTP', 'Edge HY2'];
        expect(built.selectableNodes, listed);
        expect(built.allNodes, ['Edge Naive', 'Edge HY2', 'Lonely HTTP']);
        expect(built.initialSelection[concordLockdownGroup], 'Edge Naive');
        expect(built.initialSelection[concordUdpCarrierGroup], 'Edge HY2');
        expect(built.initialUdpCarrier, 'Edge HY2');

        final groups = (built.config['proxy-groups'] as List)
            .cast<Map<String, dynamic>>();
        final myntra = groups.firstWhere(
          (g) => g['name'] == concordLockdownGroup,
        );
        final safeguard = groups.firstWhere(
          (g) => g['name'] == concordSafeguardGroup,
        );
        final udp = groups.firstWhere(
          (g) => g['name'] == concordUdpCarrierGroup,
        );

        expect(myntra['proxies'], listed);
        expect(myntra['empty-fallback'], 'REJECT');
        expect(safeguard['proxies'], ['Myntra', ...listed]);
        expect(safeguard['empty-fallback'], 'REJECT');
        expect(udp['hidden'], isTrue);
        expect(udp['proxies'], [
          'REJECT',
          'Edge Naive',
          'Edge HY2',
          'Lonely HTTP',
        ]);

        final rules = (built.config['rules'] as List).cast<String>();
        expect(rules.first, 'IP-CIDR6,::/0,REJECT,no-resolve');
        expect(rules, contains('DOMAIN-SUFFIX,anthropic.com,Safeguard'));
        expect(rules, contains('DOMAIN-SUFFIX,claude.ai,Safeguard'));
        expect(rules, contains('PROCESS-NAME-WILDCARD,claude*,Safeguard'));
        expect(rules.sublist(rules.length - 3), [
          'NETWORK,UDP,Myntra UDP',
          'NETWORK,TCP,Myntra',
          'MATCH,REJECT',
        ]);
      },
    );

    test('rejects UDP when selected node has no same-server UDP carrier', () {
      const yaml = '''
proxies:
  - {name: Lonely HTTP, type: http, server: lonely.example.com, port: 8080}
  - {name: Other HY2, type: hysteria2, server: other.example.com, port: 443, password: p}
''';

      final built = buildConcordPolicy(
        yaml,
        const ConcordPolicyOptions(
          mixedPort: 7890,
          selectedGroups: {concordLockdownGroup: 'Lonely HTTP'},
        ),
      );

      expect(built.initialUdpCarrier, isNull);
      expect(built.initialSelection[concordUdpCarrierGroup], 'REJECT');
    });

    test(
      'preserves pinned per-group rules and strips DIRECT/serverless escape paths',
      () {
        const yaml = '''
proxies:
  - {name: NodeA, type: http, server: a.example.com, port: 8080}
  - {name: NodeB, type: http, server: b.example.com, port: 8080}
proxy-groups:
  - {name: Main, type: select, proxies: [NodeA, NodeB]}
  - {name: Stream, type: select, proxies: [NodeB, DIRECT]}
  - {name: Auto, type: url-test, proxies: [NodeA, NodeB], url: http://cp.cloudflare.com, interval: 300}
rule-providers:
  used-set: {type: http, behavior: domain, url: https://example.com/used.yaml, path: ./used.yaml}
  unused-set: {type: http, behavior: domain, url: https://example.com/unused.yaml, path: ./unused.yaml}
rules:
  - DOMAIN-SUFFIX,stream.example.com,Stream
  - DOMAIN-SUFFIX,leak.example.com,DIRECT
  - DOMAIN-SUFFIX,blocked.example.com,REJECT
  - RULE-SET,used-set,Stream
  - GEOSITE,google,Stream
  - DOMAIN-SUFFIX,catchall.example.com,Main
  - MATCH,Main
''';

        final built = buildConcordPolicy(
          yaml,
          const ConcordPolicyOptions(mixedPort: 7890),
        );

        expect(built.pinnedRules, [
          'DOMAIN-SUFFIX,stream.example.com,Stream',
          'DOMAIN-SUFFIX,blocked.example.com,REJECT',
          'RULE-SET,used-set,Stream',
        ]);

        final groups = (built.config['proxy-groups'] as List)
            .cast<Map<String, dynamic>>();
        final stream = groups.firstWhere((g) => g['name'] == 'Stream');
        expect(stream['proxies'], ['NodeB']);
        expect(stream['empty-fallback'], 'REJECT');
        expect(stream['exclude-type'], contains('Direct'));

        final ruleProviders =
            built.config['rule-providers'] as Map<String, dynamic>;
        expect(ruleProviders.keys, ['used-set']);
        expect(
          (ruleProviders['used-set'] as Map)['proxy'],
          concordLockdownGroup,
        );
      },
    );

    test(
      'keeps rule-providers referenced inside compound rules and drops compound external GEOIP even with LAN',
      () {
        const yaml = '''
proxies:
  - {name: NodeA, type: http, server: a.example.com, port: 8080}
  - {name: NodeB, type: http, server: b.example.com, port: 8080}
proxy-groups:
  - {name: Main, type: select, proxies: [NodeA]}
  - {name: Stream, type: select, proxies: [NodeB]}
rule-providers:
  nested-set: {type: http, behavior: domain, url: https://example.com/nested.yaml, path: ./nested.yaml}
  unused-set: {type: http, behavior: domain, url: https://example.com/unused.yaml, path: ./unused.yaml}
rules:
  - AND,((RULE-SET,nested-set),(NETWORK,TCP)),Stream
  - AND,((GEOIP,LAN),(GEOIP,US)),Stream
  - AND,((GEOIP,LAN),(NETWORK,TCP)),Stream
  - MATCH,Main
''';

        final built = buildConcordPolicy(
          yaml,
          const ConcordPolicyOptions(mixedPort: 7890),
        );

        expect(built.pinnedRules, [
          'AND,((RULE-SET,nested-set),(NETWORK,TCP)),Stream',
          'AND,((GEOIP,LAN),(NETWORK,TCP)),Stream',
        ]);
        final ruleProviders =
            built.config['rule-providers'] as Map<String, dynamic>;
        expect(ruleProviders.keys, ['nested-set']);
      },
    );

    test(
      'preserves selected provider node across routing-mode rebuilds even when inline proxies exist',
      () {
        const yaml = '''
proxies:
  - {name: InlineA, type: http, server: a.example.com, port: 8080}
proxy-providers:
  sub:
    type: file
    path: ./sub.yaml
''';

        final built = buildConcordPolicy(
          yaml,
          const ConcordPolicyOptions(
            mixedPort: 7890,
            routingMode: ConcordRoutingMode.chinaDirect,
            selectedGroups: {concordLockdownGroup: 'ProviderNode1'},
          ),
        );

        expect(built.initialSelection[concordLockdownGroup], 'ProviderNode1');
      },
    );

    test(
      'does not force HTTP proxy-provider bootstrap through empty Myntra group',
      () {
        const yaml = '''
proxy-providers:
  remote-sub:
    type: http
    url: https://example.com/sub.yaml
    path: ./remote-sub.yaml
''';

        final built = buildConcordPolicy(
          yaml,
          const ConcordPolicyOptions(mixedPort: 7890),
        );

        final providers =
            built.config['proxy-providers'] as Map<String, dynamic>;
        expect((providers['remote-sub'] as Map).containsKey('proxy'), isFalse);
      },
    );

    test(
      'enables China-direct MRS and AS132203 rules without generic DIRECT catch-all',
      () {
        const yaml = '''
proxies:
  - {name: NodeA, type: http, server: a.example.com, port: 8080}
''';

        final built = buildConcordPolicy(
          yaml,
          const ConcordPolicyOptions(
            mixedPort: 7890,
            routingMode: ConcordRoutingMode.chinaDirect,
            cnDomainMrsPath: './geodata/cn_domain.mrs',
            cnIpMrsPath: './geodata/cn_ip.mrs',
          ),
        );

        final ruleProviders =
            built.config['rule-providers'] as Map<String, dynamic>;
        expect(
          ruleProviders.keys,
          containsAll([
            concordCnDomainProvider,
            concordCnIpProvider,
            concordAs132203Provider,
          ]),
        );

        final rules = (built.config['rules'] as List).cast<String>();
        final safeguardIdx = rules.indexOf(
          'PROCESS-NAME-WILDCARD,claude*,Safeguard',
        );
        final cnDomainIdx = rules.indexOf(
          'RULE-SET,$concordCnDomainProvider,DIRECT',
        );
        final cnIpIdx = rules.indexOf(
          'RULE-SET,$concordCnIpProvider,DIRECT,no-resolve',
        );
        final asIdx = rules.indexOf(
          'RULE-SET,$concordAs132203Provider,DIRECT,no-resolve',
        );
        final udpIdx = rules.indexOf('NETWORK,UDP,Myntra UDP');

        expect(cnDomainIdx, greaterThan(safeguardIdx));
        expect(cnIpIdx, greaterThan(cnDomainIdx));
        expect(asIdx, greaterThan(cnIpIdx));
        expect(udpIdx, greaterThan(asIdx));
        expect(rules, isNot(contains('MATCH,DIRECT')));
      },
    );

    test('keeps the checks a site runs on Safeguard past a profile that '
        'refuses them', () {
      const checks = ['fpjs.io', 'fpcdn.io', 'fptls.com', 'withpersona.com'];
      final built = buildConcordPolicy('''
proxies:
  - {name: NodeA, type: http, server: a.example.com, port: 8080}
rules:
${[for (final domain in checks) '  - DOMAIN-SUFFIX,$domain,REJECT'].join('\n')}
''', const ConcordPolicyOptions(mixedPort: 7890, enableDns: true));

      final rules = (built.config['rules'] as List).cast<String>();
      final dns = built.config['dns'] as Map<String, dynamic>;
      for (final domain in checks) {
        final kept = rules.indexOf('DOMAIN-SUFFIX,$domain,Safeguard');
        expect(kept, isNonNegative, reason: domain);
        expect(
          rules.indexOf('DOMAIN-SUFFIX,$domain,REJECT'),
          greaterThan(kept),
        );
        expect(
          dns['nameserver-policy'],
          containsPair('+.$domain', dns['nameserver']),
        );
      }
    });

    test(
      'safeguards telemetry/billing/challenge domains and filters NTP fake-ip',
      () {
        const expectedDomains = [
          'statsig.com',
          'statsigapi.net',
          'featureassets.org',
          'featuregates.org',
          'prodregistryv2.org',
          'beyondwickedmapping.org',
          'datadoghq.com',
          'datadoghq.eu',
          'browser-intake-datadoghq.com',
          'stripe.com',
          'stripe.network',
          'challenges.cloudflare.com',
        ];
        final built = buildConcordPolicy('''
proxies:
  - {name: NodeA, type: http, server: a.example.com, port: 8080}
''', const ConcordPolicyOptions(mixedPort: 7890, enableDns: true));

        final rules = (built.config['rules'] as List).cast<String>();
        final dns = built.config['dns'] as Map<String, dynamic>;
        for (final domain in expectedDomains) {
          expect(rules, contains('DOMAIN-SUFFIX,$domain,Safeguard'));
          expect(
            dns['nameserver-policy'],
            containsPair('+.$domain', dns['nameserver']),
          );
        }
        expect(
          dns['fake-ip-filter'],
          containsAll([
            '+.ntp.org',
            'time.windows.com',
            'time.apple.com',
            'time.cloudflare.com',
            'time.google.com',
            'time.nist.gov',
          ]),
        );
      },
    );

    test(
      'adapts Concord RPC groups, delays, and providers into Myntra models',
      () async {
        final proxiesData = concordGroupsToProxiesData(
          {
            'order': ['Myntra', 'Auto'],
            'groups': [
              {
                'name': 'Myntra',
                'type': 'select',
                'now': 'NodeA',
                'all': ['NodeA', 'Auto'],
                'test_url': 'http://www.gstatic.com/generate_204',
                'hidden': false,
                'icon': '',
              },
              {
                'name': 'Auto',
                'type': 'url-test',
                'now': 'NodeA',
                'all': ['NodeA'],
                'test_url': 'http://www.gstatic.com/generate_204',
                'hidden': false,
                'icon': '',
              },
            ],
            'nodes': [
              {'name': 'NodeA', 'type': 'hysteria2'},
            ],
          },
          statesResult: {
            'proxies': [
              {'name': 'NodeA', 'udp': true, 'alive': true},
            ],
          },
        );

        final groups = await buildGroups(
          ComputeGroupsState(
            proxiesData: proxiesData,
            sortType: ProxiesSortType.none,
            delayMap: const {},
            selectedMap: const {'Myntra': 'NodeA'},
            defaultTestUrl: 'http://www.gstatic.com/generate_204',
          ),
        );
        expect(groups.map((g) => g.name), ['Myntra', 'Auto']);
        expect(groups.first.type, GroupType.Selector);
        expect(groups.last.type, GroupType.URLTest);

        final delay = concordDelayToModel({
          'name': 'NodeA',
          'url': 'http://example.com',
          'value': 42,
        });
        expect(delay.value, 42);
        final failedDelay = concordDelayToModel({
          'name': 'NodeA',
          'url': 'http://example.com',
          'value': -2,
        });
        expect(failedDelay.value, -1);

        final providers = concordProviderListToModels({
          'providers': [
            {
              'name': 'sub1',
              'type': 'proxy',
              'vehicle_type': 'HTTP',
              'count': 5,
              'path': './sub1.yaml',
              'updated_at': 1700000000000,
            },
          ],
        });
        expect(providers, hasLength(1));
        expect(providers.single.name, 'sub1');
        expect(providers.single.type, 'Proxy');
        expect(providers.single.count, 5);
      },
    );
  });
}
