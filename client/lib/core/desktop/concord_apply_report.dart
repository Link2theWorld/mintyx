import '../concord/outbound_compat.dart';
import '../concord/policy_builder.dart';
import '../method.dart';
import 'concord_session_rpc.dart';

/// The Core takes a node it cannot run out of every group and refuses what
/// still names it. `code` is stable across its releases, unlike the message.
const _skippedNode = 'proxy_quarantined';
const _groupCodes = {
  'group_members_dropped',
  'group_refused',
  'group_default_ignored',
};

const _providerSources = {'http', 'file'};

final class ConcordApplyReport {
  final List<String> skippedNodes;

  final Set<String> thinnedGroups;

  const ConcordApplyReport._(this.skippedNodes, this.thinnedGroups);

  factory ConcordApplyReport.read(ConcordJson result) {
    final skipped = <String>[];
    final thinned = <String>{};
    final refused = <String>[];
    for (final warning in (result['warnings'] as List).cast<ConcordJson>()) {
      if (warning['level'] != 'warning') continue;
      final path = '${warning['path']}';
      final code = warning['code'];
      if (code == _skippedNode) {
        skipped.add(switch (warning['subject']) {
          {'name': final String name} => name,
          _ => path,
        });
      } else if (_groupCodes.contains(code)) {
        thinned.add(path.replaceFirst('proxy-groups.', ''));
      } else {
        refused.add('$path: ${warning['message']}');
      }
    }
    if (refused.isNotEmpty) throw _unsupported(refused.join('\n'));
    return ConcordApplyReport._(
      List.unmodifiable(skipped),
      Set.unmodifiable(thinned),
    );
  }

  void requireServer(Map<String, dynamic> config) {
    if (skippedNodes.isEmpty) return;
    final providers = config['proxy-providers'] as Map? ?? const {};
    final servers = [
      for (final nodes in [
        config['proxies'],
        for (final provider in providers.values)
          if (provider is Map) provider['payload'],
      ])
        for (final node in (nodes as List? ?? const []).whereType<Map>())
          if (!isConcordServerlessType('${node['type']}')) '${node['name']}',
    ];
    if (servers.any((name) => !skippedNodes.contains(name)) ||
        providers.values.any(
          (provider) =>
              provider is Map && _providerSources.contains(provider['type']),
        )) {
      return;
    }
    throw const CoreMethodException(
      code: 'no_supported_nodes',
      message: 'The Core supports none of the nodes this profile lists',
    );
  }

  /// The Core sends a group it emptied out directly, unless told otherwise. In
  /// a [guarded] run every group but the one the rules end at was told to refuse.
  void requireNoDirect(
    ConcordJson snapshot,
    Map<String, String> selection, {
    required bool guarded,
  }) {
    final types = {
      for (final node in (snapshot['nodes'] as List? ?? const []).cast<Map>())
        node['name']: '${node['type']}',
    };
    final groups = {
      for (final group in (snapshot['groups'] as List? ?? const []).cast<Map>())
        group['name']: group,
    };
    Object? endOf(Object? name) {
      final seen = <Object?>{};
      var end = name;
      while (seen.add(end)) {
        end = groups[end]?['now'] ?? end;
      }
      return end;
    }

    bool direct(Object? name) {
      final end = endOf(name);
      final type = types[end] ?? '$end';
      return isConcordServerlessType(type) &&
          !type.toLowerCase().startsWith('reject');
    }

    for (final group in groups.values) {
      final name = group['name'];
      if (!thinnedGroups.contains(name) ||
          guarded && name != concordLockdownGroup) {
        continue;
      }
      final now = group['now'];
      final all = group['all'] as List? ?? const [];
      if (now == null
          ? all.isNotEmpty && all.every(direct)
          : direct(now) && selection[name] != now) {
        throw _unsupported(
          'proxy-groups.$name: goes out directly without its unsupported nodes',
        );
      }
    }
  }
}

CoreMethodException _unsupported(String message) =>
    CoreMethodException(code: 'unsupported_profile', message: message);
