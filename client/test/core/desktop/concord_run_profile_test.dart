import 'package:fl_clash/core/concord/policy_builder.dart';
import 'package:fl_clash/core/desktop/concord_run_profile.dart';
import 'package:fl_clash/core/desktop/concord_session_rpc.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _server(String name, {String? dialer}) => {
  'name': name,
  'type': 'ss',
  'server': '${name.toLowerCase()}.example',
  'dialer-proxy': ?dialer,
};

Map<String, Object?> _group(
  String name,
  List<String> members, [
  String type = 'select',
]) => {
  'name': name,
  'type': type,
  'proxies': members,
  'empty-fallback': 'REJECT',
};

const _rules = [
  'DOMAIN,direct.example,DIRECT',
  'DOMAIN,own.example,Own',
  'NETWORK,TCP,Myntra',
  'MATCH,REJECT',
];

ConcordRunProfile _profile({
  List<Map<String, Object?>>? nodes,
  List<Map<String, Object?>>? groups,
  List<String> rules = _rules,
  Map<String, Object?> more = const {},
  Map<String, String> selection = const {'Myntra': 'A'},
  String yaml = '',
  String? tunDevice = 'utun9',
}) => ConcordRunProfile(
  path: 'profile.yaml',
  config: {
    'tun': {'enable': true},
    'proxies': nodes ?? [_server('A'), _server('B')],
    'proxy-groups':
        groups ??
        [
          _group('Myntra', ['A', 'B']),
          _group('Own', ['Auto', 'A']),
          _group('Auto', ['A', 'B'], 'url-test'),
        ],
    'rules': rules,
    ...more,
  },
  yaml: yaml,
  tunDevice: tunDevice,
  selection: selection,
  options: const {},
);

ConcordJson _connection(
  List<String> chains, {
  int? rule = 2,
  String provider = '',
}) => {
  'id': 1,
  'chains': chains,
  'providerChains': [provider, for (final _ in chains.skip(1)) ''],
  'ruleIndex': ?rule,
};

Map<String, ConcordJson> _groups({
  String myntra = 'A',
  List<String> auto = const ['A', 'B'],
}) => {
  'Myntra': {
    'type': 'Selector',
    'now': myntra,
    'all': ['A', 'B'],
  },
  'Own': {
    'type': 'Selector',
    'now': 'Auto',
    'all': ['Auto', 'A'],
  },
  'Auto': {'type': 'URLTest', 'now': 'A', 'all': auto},
};

void main() {
  bool keeps(
    ConcordRunProfile was,
    ConcordJson connection,
    ConcordRunProfile next,
    Map<String, ConcordJson> groups,
  ) => ConcordRunChange(was, next, groups).keeps(connection);

  final was = _profile();
  final byA = _connection(['A', 'Myntra']);
  final byB = _connection(['B', 'Myntra']);
  final byOwn = _connection(['B', 'Auto', 'Own'], rule: 1);
  final direct = _connection(['DIRECT'], rule: 0);

  test('nothing ends under a profile that says the same', () {
    for (final connection in [byA, byB, byOwn, direct]) {
      expect(keeps(was, connection, _profile(), _groups()), isTrue);
    }
    final unruled = _connection(['A', 'Myntra'], rule: null);
    expect(keeps(was, unruled, _profile(), _groups()), isTrue);
  });

  test('a connection ends with the server it goes by', () {
    final moved = _profile(
      nodes: [
        {..._server('A'), 'server': 'new.example'},
        _server('B'),
      ],
    );
    final gone = _profile(
      nodes: [_server('B')],
      groups: [
        _group('Myntra', ['B']),
        _group('Own', ['B']),
      ],
    );
    expect(keeps(was, byA, moved, _groups()), isFalse);
    expect(keeps(was, byB, moved, _groups()), isTrue);
    expect(keeps(was, byA, gone, _groups(myntra: 'B')), isFalse);
    expect(keeps(was, byOwn, gone, _groups()), isFalse);
  });

  test('a connection ends when its group goes by another member', () {
    final picked = _profile(selection: {'Myntra': 'B'});
    expect(keeps(was, byA, picked, _groups(myntra: 'B')), isFalse);
    expect(keeps(was, byB, picked, _groups(myntra: 'B')), isTrue);

    final thinned = _profile(
      groups: [
        _group('Myntra', ['A', 'B']),
        _group('Own', ['Auto', 'A']),
        _group('Auto', ['A'], 'url-test'),
      ],
    );
    final byAutoA = _connection(['A', 'Auto', 'Own'], rule: 1);
    expect(keeps(was, byOwn, thinned, _groups(auto: ['A'])), isFalse);
    expect(keeps(was, byAutoA, thinned, _groups(auto: ['A'])), isTrue);
  });

  test('the UDP carrier goes by what the app picked last', () {
    ConcordRunProfile carried() => _profile(
      groups: [
        _group('Myntra', ['A', 'B']),
        _group('Myntra UDP', ['REJECT', 'A', 'B']),
      ],
      rules: ['NETWORK,UDP,Myntra UDP'],
    );
    final udp = _connection(['A', 'Myntra UDP'], rule: 0);
    for (final (now, stays) in [('A', true), ('B', false)]) {
      final groups = {
        'Myntra UDP': {'type': 'Selector', 'now': now},
      };
      expect(keeps(carried(), udp, carried(), groups), stays);
    }
  });

  test('a server goes on under a rule that moved, not one that left', () {
    final added = _profile(rules: ['DOMAIN,new.example,REJECT', ..._rules]);
    final dropped = _profile(rules: [..._rules]..removeAt(1));
    expect(keeps(was, byA, added, _groups()), isTrue);
    expect(keeps(was, byOwn, added, _groups()), isTrue);
    expect(keeps(was, byA, dropped, _groups()), isTrue);
    expect(keeps(was, byOwn, dropped, _groups()), isFalse);
  });

  test('what leaves directly goes on only under the same rules', () {
    final added = _profile(rules: ['DOMAIN,new.example,REJECT', ..._rules]);
    final later = _profile(rules: [..._rules]..insert(1, 'DOMAIN,new,REJECT'));
    final set = _profile(
      more: {
        'rule-providers': {
          'list': {'type': 'http', 'url': 'https://list.example'},
        },
      },
    );
    final own = _profile(
      nodes: [
        _server('A'),
        {'name': 'home', 'type': 'direct'},
      ],
    );
    expect(keeps(was, direct, later, _groups()), isTrue);
    for (final next in [added, set, _profile(rules: _rules.sublist(1))]) {
      expect(keeps(was, direct, next, _groups()), isFalse);
    }
    expect(keeps(was, byA, set, _groups()), isTrue);
    expect(
      keeps(
        own,
        _connection(['home'], rule: 0),
        _profile(
          nodes: [
            _server('A'),
            {'name': 'home', 'type': 'direct'},
          ],
          rules: ['DOMAIN,new.example,REJECT', ..._rules],
        ),
        _groups(),
      ),
      isFalse,
    );
  });

  test('a list the user keeps in a file never vouches for a direct one', () {
    ConcordRunProfile listed(String name) => _profile(
      more: {
        'rule-providers': {
          name: {'type': 'file', 'path': 'list.mrs'},
        },
      },
    );
    expect(keeps(listed('own'), direct, listed('own'), _groups()), isFalse);
    expect(keeps(listed('own'), byA, listed('own'), _groups()), isTrue);
    expect(
      keeps(
        listed('myntra-cn-domain'),
        direct,
        listed('myntra-cn-domain'),
        _groups(),
      ),
      isTrue,
    );
  });

  test('a connection ends with the server its own is reached through', () {
    ConcordRunProfile chained(String relay, String dialer) => _profile(
      nodes: [
        _server('A', dialer: dialer),
        _server('B'),
        {..._server('Relay'), 'server': relay},
      ],
    );
    for (final dialer in ['Relay', 'Auto']) {
      final before = chained('one.example', dialer);
      expect(
        keeps(before, byA, chained('one.example', dialer), _groups()),
        isTrue,
      );
      expect(
        keeps(before, byA, chained('two.example', dialer), _groups()),
        isFalse,
      );
      expect(
        keeps(before, byB, chained('two.example', dialer), _groups()),
        isTrue,
      );
    }
  });

  test('a server from a provider goes on while its provider does', () {
    ConcordRunProfile provided(String url) => _profile(
      more: {
        'proxy-providers': {
          'sub': {'type': 'http', 'url': url},
        },
      },
    );
    final connection = _connection(['P', 'Myntra'], provider: 'sub');
    final before = provided('https://one.example');
    expect(
      keeps(before, connection, provided('https://one.example'), _groups()),
      isTrue,
    );
    expect(
      keeps(before, connection, provided('https://two.example'), _groups()),
      isFalse,
    );
  });

  test('a connection it knows nothing of ends', () {
    for (final connection in [
      _connection([]),
      _connection(['gone', 'Myntra']),
      _connection(['A', 'gone']),
    ]) {
      expect(keeps(was, connection, _profile(), _groups()), isFalse);
    }
    final added = _profile(rules: ['DOMAIN,new.example,REJECT', ..._rules]);
    for (final rule in [null, 9]) {
      expect(
        keeps(was, _connection(['A', 'Myntra'], rule: rule), added, _groups()),
        isFalse,
      );
    }
  });

  test('is the same only when nothing the Core reads can differ', () {
    expect(was.isSameAs(_profile()), isTrue);
    expect(was.isSameAs(_profile(yaml: 'other')), isFalse);
    expect(was.isSameAs(_profile(selection: {'Myntra': 'B'})), isFalse);
    for (final key in ['proxy-providers', 'rule-providers']) {
      final kept = _profile(
        more: {
          key: {
            'own': {'type': 'file', 'path': 'own.yaml'},
          },
        },
      );
      expect(kept.isSameAs(kept), isFalse);
    }
  });

  test('knows whether its last group can only go out by servers', () {
    expect(was.endsAtServers, isTrue);
    expect(_profile(tunDevice: null).endsAtServers, isFalse);
    for (final group in [
      _group('Myntra', ['A', 'DIRECT']),
      _group('Myntra', ['A', 'Own']),
      _group('Myntra', ['A'])..remove('empty-fallback'),
      _group('Other', ['A']),
    ]) {
      expect(_profile(groups: [group]).endsAtServers, isFalse);
    }
  });

  test('takes a group that refuses for a server that left as no way out', () {
    final held = _group('Myntra', [concordBlockedGroup, 'A']);
    expect(
      _profile(groups: [held, concordRefusingGroup]).endsAtServers,
      isTrue,
    );
    for (final members in [
      ['DIRECT'],
      ['REJECT', 'DIRECT'],
    ]) {
      final own = {...concordRefusingGroup, 'proxies': members};
      expect(_profile(groups: [held, own]).endsAtServers, isFalse);
    }
  });
}
