import 'package:collection/collection.dart';

import '../concord/china_geodata.dart';
import '../concord/outbound_compat.dart';
import '../concord/policy_builder.dart';
import '../concord/udp_pair.dart';
import 'concord_session_rpc.dart';

const _same = DeepCollectionEquality();

typedef _Definition = Map<Object?, Object?>;

final class ConcordRunProfile {
  final String path;
  final Map<String, dynamic> config;
  final String yaml;
  final String? tunDevice;

  /// What is picked, also after this profile was applied.
  final Map<String, String> selection;
  final ConcordJson options;

  late final _nodes = _named('proxies');
  late final _groups = _named('proxy-groups');
  late final _providers = _keyed('proxy-providers');
  late final _ruleSets = _keyed('rule-providers');
  late final _rules = (config['rules'] as List? ?? const []).cast<String>();

  ConcordRunProfile({
    required this.path,
    required this.config,
    required this.yaml,
    required this.tunDevice,
    required this.selection,
    required this.options,
  });

  Iterable<Map<Object?, Object?>> get nodes => [
    ..._nodes.values,
    for (final provider in _providers.values)
      ...(provider['payload'] as List? ?? const []).whereType<Map>(),
  ];

  /// The group its rules end at goes out by servers or not at all.
  bool get endsAtServers {
    final group = _groups[concordLockdownGroup];
    return tunDevice != null &&
        group != null &&
        group['empty-fallback'] == 'REJECT' &&
        (group['proxies'] as List? ?? const []).every(
          (name) =>
              name == 'REJECT' ||
              _isServer(_nodes[name]) ||
              _same.equals(_groups[name], concordRefusingGroup),
        );
  }

  bool hasSameTun(ConcordRunProfile other) =>
      tunDevice == other.tunDevice &&
      _same.equals(config['tun'], other.config['tun']);

  bool isSameAs(ConcordRunProfile other) =>
      yaml == other.yaml &&
      _same.equals(selection, other.selection) &&
      _same.equals(options, other.options) &&
      !_readsFiles(_providers) &&
      !_readsFiles(_ruleSets);

  Map<Object?, _Definition> _named(String key) => {
    for (final item in (config[key] as List? ?? const []).whereType<Map>())
      item['name']: item,
  };

  Map<Object?, _Definition> _keyed(String key) => {
    for (final MapEntry(:key, :value)
        in (config[key] as Map? ?? const {}).entries)
      if (value is Map) key: value,
  };
}

/// Which connections go on when a run changes profile, with `proxy.groups` as
/// it stands under the next one. In doubt a connection does not.
final class ConcordRunChange {
  final ConcordRunProfile _was;
  final ConcordRunProfile _next;
  final Map<Object?, ConcordJson> _groups;
  final _sameGroups = <String, bool>{};

  late final _sameOutbounds = _same.equals(
    [_was._nodes, _was._groups, _was._providers, _was.selection],
    [_next._nodes, _next._groups, _next._providers, _next.selection],
  );
  late final _sameSets =
      _same.equals(_was._ruleSets, _next._ruleSets) &&
      !_readsFiles(_was._ruleSets);
  late final _sameRules =
      _same.equals(_was._rules, _next._rules) &&
      _same.equals(_was.config['sub-rules'], _next.config['sub-rules']);
  late final _nextRules = _next._rules.toSet();
  late final _sameRulesAtTop = IterableZip([
    _was._rules,
    _next._rules,
  ]).takeWhile((rules) => rules.first == rules.last).length;

  ConcordRunChange(this._was, this._next, this._groups);

  bool keeps(ConcordJson connection) {
    // The exit comes first and what the rule names last.
    final chain = (connection['chains'] as List? ?? const []).cast<String>();
    if (chain.isEmpty) return false;
    final provider = switch (connection['providerChains']) {
      [final String name, ...] when name.isNotEmpty => name,
      _ => null,
    };
    if (!_keepsNode(chain.first, provider)) return false;
    for (var hop = 1; hop < chain.length; hop++) {
      if (!_keepsHop(chain[hop], chain[hop - 1])) return false;
    }
    return _keepsRule(
      connection['ruleIndex'],
      direct: provider == null && !_isServer(_was._nodes[chain.first]),
    );
  }

  bool _keepsNode(Object name, String? provider, [int depth = 0]) {
    final (node, next) = provider == null
        ? (_was._nodes[name], _next._nodes[name])
        : (_was._providers[provider], _next._providers[provider]);
    if (node == null) return next == null && isConcordServerlessType('$name');
    if (!_same.equals(node, next)) return false;
    final dialer =
        node['dialer-proxy'] ?? (node['override'] as Map?)?['dialer-proxy'];
    if (dialer == null || dialer == '') return true;
    if (_was._groups.containsKey(dialer)) return _sameOutbounds;
    return depth < _was._nodes.length && _keepsNode(dialer, null, depth + 1);
  }

  bool _keepsHop(String name, String member) {
    final next = _next._groups[name];
    if (next == null) return false;
    // The app picks the carrier itself, by the server picked elsewhere.
    if (name != concordUdpCarrierGroup &&
        _was.selection[name] == _next.selection[name] &&
        (_sameGroups[name] ??= _same.equals(_was._groups[name], next))) {
      return true;
    }
    final group = _groups[name];
    return group?['type'] == 'Selector'
        ? group!['now'] == member
        : (group?['all'] as List? ?? const []).contains(member);
  }

  /// A server may go on under a rule that only moved. What leaves [direct]ly
  /// may not once the rules ahead of its own changed.
  bool _keepsRule(Object? index, {required bool direct}) {
    if (direct && !_sameSets) return false;
    if (_sameRules) return true;
    if (index is! int || index >= _was._rules.length) return false;
    return direct
        ? index < _sameRulesAtTop
        : _nextRules.contains(_was._rules[index]);
  }
}

/// A file the user keeps can change under a profile that reads the same.
bool _readsFiles(Map<Object?, _Definition> providers) => providers.entries.any(
  (provider) =>
      provider.value['type'] == 'file' &&
      provider.key != concordCnDomainProvider &&
      provider.key != concordCnIpProvider,
);

bool _isServer(_Definition? node) =>
    node != null && !isConcordServerlessType('${node['type']}');
