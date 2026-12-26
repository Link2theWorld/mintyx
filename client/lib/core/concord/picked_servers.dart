import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:crypto/crypto.dart' show sha256;
import 'package:fl_clash/common/file.dart';
import 'package:path/path.dart' as p;

import 'policy_builder.dart' show concordBlockedGroup;
import 'udp_carrier.dart' show ConcordCall;

/// All a server is defined by but its name, hashed as that holds credentials.
String serverPrint(Map<Object?, Object?> server) {
  final unnamed = {
    for (final MapEntry(:key, :value) in server.entries)
      if ('$key'.toLowerCase() != 'name') key: value,
  };
  return '${sha256.convert(utf8.encode(jsonEncode(_plain(unnamed))))}';
}

Object? _plain(Object? value) => switch (value) {
  final Map<Object?, Object?> map => {
    for (final entry in map.entries.sortedBy((entry) => '${entry.key}'))
      '${entry.key}': _plain(entry.value),
  },
  final List<Object?> items => [for (final item in items) _plain(item)],
  _ => '$value',
};

/// Follows picked servers by what they are, since subscriptions rename them.
final class ConcordPickedServers {
  ConcordPickedServers(this._call);

  static const _fileName = 'picked-servers.json';

  final ConcordCall _call;
  File? _file;
  String _saved = '';
  String _profile = '';

  /// Prints by profile path, then by server name.
  Map<String, Map<String, String>> _known = {};
  Map<String, String> _picks = {};

  Map<String, String> _listed = const {};
  final _looked = <String, List<String>>{};
  void Function() _take = () {};

  Map<String, String> get _prints => _known[_profile] ??= {};

  /// Answers [picks] under the names those servers have in [config]. The map is
  /// kept up from [take] on; until then the profile in use is followed.
  Future<Map<String, String>> prepare(
    String home,
    String profile, {
    required Map<String, dynamic> config,
    required Map<String, String> picks,
  }) async {
    final file = File(p.join(home, _fileName));
    if (file.path != _file?.path) {
      _known = await _read(file);
      _file = file;
    }
    final prints = _known[profile] ?? const {};
    final listed = {
      for (final server in _mapsOf(config['proxies']))
        '${server['name']}': serverPrint(server),
    };
    final named = {...picks};
    final renamed = <String, String>{};
    for (final group in _mapsOf(config['proxy-groups'])) {
      final name = '${group['name']}';
      final pick = picks[name];
      final known = prints[pick];
      if (group['type'] != 'select' || pick == null || known == null) continue;
      final members = [
        ..._namesOf(group['proxies']),
        if (group['include-all'] == true ||
            group['include-all-proxies'] == true)
          ...listed.keys,
      ];
      if (listed[pick] == known && members.contains(pick)) continue;
      final same = members.firstWhereOrNull((name) => listed[name] == known);
      if (same == null) continue;
      named[name] = same;
      renamed[same] = known;
    }
    _take = () {
      _profile = profile;
      _listed = listed;
      _picks = named;
      _prints.addAll(renamed);
      _looked.clear();
    };
    return named;
  }

  /// Follows the profile last [prepare]d, which the Core now runs.
  void take() => _take();

  /// Learns what is picked, and looks for a server that left among those the
  /// nested subscriptions have loaded since.
  Future<void> settle() async {
    if (_picks.isEmpty) return;
    final snapshot = await _call('proxy.groups', const {});
    final nested = {
      for (final node in _mapsOf(snapshot['nodes']))
        if (node['provider'] != null) '${node['name']}',
    };
    Future<String?> printOf(String name) async =>
        nested.contains(name) ? await _definedAs(name) : _listed[name];
    for (final group in _mapsOf(snapshot['groups'])) {
      final name = '${group['name']}';
      final members = _namesOf(group['all']);
      final pick = _picks[name];
      if (pick == null ||
          group['type'] != 'Selector' ||
          const ListEquality<String>().equals(_looked[name], members)) {
        continue;
      }
      _looked[name] = members;
      final known = _prints[pick];
      final own = members.contains(pick) ? await printOf(pick) : null;
      if (known != null && own != known) {
        final same = await _firstWhere(
          members,
          (member) async => member != pick && await printOf(member) == known,
        );
        if (same != null) {
          await _select(name, same);
          _prints[same] = known;
          continue;
        }
      }
      if (own != null) _prints[pick] = own;
    }
    await _save();
  }

  /// Picks [proxy] in [group] for the person. Home has no list for a group
  /// picked there, so one that holds for a server that left starts over.
  Future<Map<String, dynamic>> pick(String group, String proxy) async {
    final result = await _select(group, proxy);
    final snapshot = await _call('proxy.groups', const {});
    final groups = {
      for (final group in _mapsOf(snapshot['groups']))
        '${group['name']}': group,
    };
    final seen = <String>{};
    var inner = proxy;
    while (seen.add(inner)) {
      final opened = groups[inner];
      if (opened == null) break;
      var next = '${opened['now']}';
      if (next == concordBlockedGroup) {
        final first = _namesOf(
          opened['all'],
        ).firstWhereOrNull((name) => name != concordBlockedGroup);
        if (first == null) break;
        next = first;
        await _select(inner, next);
      }
      inner = next;
    }
    _prints.removeWhere(
      (name, _) => name == proxy || !_picks.containsValue(name),
    );
    _looked.clear();
    return result;
  }

  Future<Map<String, dynamic>> _select(String group, String proxy) async {
    final result = await _call('proxy.select', {
      'group': group,
      'proxy': proxy,
    });
    _picks[group] = proxy;
    return result;
  }

  Future<String?> _definedAs(String name) async {
    try {
      final result = await _call('proxy.definition', {'name': name});
      return switch (result['proxy']) {
        final Map<Object?, Object?> server => serverPrint(server),
        _ => null,
      };
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, Map<String, String>>> _read(File file) async {
    try {
      _saved = await file.readAsString();
      return {
        for (final MapEntry(:key, :value)
            in (jsonDecode(_saved) as Map).entries)
          key as String: Map<String, String>.from(value as Map),
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> _save() async {
    _known.removeWhere(
      (profile, prints) =>
          prints.isEmpty || profile != _profile && !File(profile).existsSync(),
    );
    final text = jsonEncode(_known);
    if (text == _saved) return;
    await _file?.writeAsStringAtomically(text);
    _saved = text;
  }
}

Future<String?> _firstWhere(
  List<String> names,
  Future<bool> Function(String name) test,
) async {
  for (final name in names) {
    if (await test(name)) return name;
  }
  return null;
}

List<Map<Object?, Object?>> _mapsOf(Object? items) => items is List
    ? items.whereType<Map<Object?, Object?>>().toList()
    : const [];

List<String> _namesOf(Object? items) =>
    items is List ? items.whereType<String>().toList() : const [];
