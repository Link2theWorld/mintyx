import 'dart:typed_data';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';

Map<String, Group> indexGroupsByName(List<Group> groups) => {
  for (final group in groups) group.name: group,
};

String _firstValidUrl(String? first, String fallback) {
  final trimmed = first?.trim();
  return trimmed != null && trimmed.isNotEmpty ? trimmed : fallback;
}

int _delayPriority(int delay) {
  if (delay > 0) return 0;
  if (delay == 0) return 1;
  if (delay == delayTimedOutValue) return 2;
  return 3;
}

List<Group> computeSort({
  required List<Group> groups,
  required ProxiesSortType sortType,
  required DelayMap delayMap,
  required Map<String, String> selectedMap,
  required String defaultTestUrl,
}) {
  final trimmedDefaultUrl = defaultTestUrl.trim();
  final groupsByName = sortType == ProxiesSortType.delay
      ? indexGroupsByName(groups)
      : null;
  final realStates = sortType == ProxiesSortType.delay
      ? <String, SelectedProxyState>{}
      : null;

  List<Proxy> sortOfDelay({
    required List<Proxy> proxies,
    required String testUrl,
  }) {
    final count = proxies.length;
    if (count < 2) {
      return List.of(proxies);
    }
    final defaultDelays = delayMap[testUrl] ?? const <String, int?>{};
    final priorities = Int8List(count);
    final delays = Int32List(count);
    final isGroups = Uint8List(count);
    for (var i = 0; i < count; i++) {
      final name = proxies[i].name;
      final int delay;
      final bool isGroup;
      if (name.isEmpty) {
        delay = defaultDelays[name] ?? 0;
        isGroup = false;
      } else if (!groupsByName!.containsKey(name)) {
        delay = defaultDelays[name] ?? 0;
        isGroup = true;
      } else {
        final state = computeRealSelectedProxyState(
          name,
          groups: groups,
          selectedMap: selectedMap,
          groupsByName: groupsByName,
          cache: realStates,
        );
        final effectiveUrl = _firstValidUrl(state.testUrl, testUrl);
        final map = effectiveUrl == testUrl
            ? defaultDelays
            : (delayMap[effectiveUrl] ?? const <String, int?>{});
        delay = map[state.proxyName] ?? 0;
        isGroup = state.group;
      }
      priorities[i] = _delayPriority(delay);
      delays[i] = delay;
      isGroups[i] = isGroup ? 1 : 0;
    }
    final indices = List<int>.generate(count, (i) => i, growable: false)
      ..sort((a, b) {
        final p = priorities[a] - priorities[b];
        if (p != 0) return p;
        final d = delays[a] - delays[b];
        if (d != 0) return d;
        return isGroups[b] - isGroups[a];
      });
    return [for (final i in indices) proxies[i]];
  }

  List<Proxy> sortOfName(List<Proxy> proxies) {
    return List.of(proxies)..sort((a, b) => a.name.compareTo(b.name));
  }

  return groups.map((group) {
    final proxies = group.all;
    final newProxies = switch (sortType) {
      ProxiesSortType.none => proxies,
      ProxiesSortType.delay => sortOfDelay(
        proxies: proxies,
        testUrl: _firstValidUrl(group.testUrl, trimmedDefaultUrl),
      ),
      ProxiesSortType.name => sortOfName(proxies),
    };
    return group.copyWith(all: newProxies);
  }).toList();
}

/// Built-in adapters whose delay probe always fails, so a timeout says nothing.
const _unprobeableProxyTypes = {
  'Reject',
  'RejectDrop',
  'Pass',
  'PassRule',
  'Rematch',
  'Compatible',
  'Dns',
};

List<Group> computeHideTimeout({
  required List<Group> groups,
  required List<Group> allGroups,
  required DelayMap delayMap,
  required Map<String, String> selectedMap,
  required String defaultTestUrl,
}) {
  final trimmedDefaultUrl = defaultTestUrl.trim();
  final groupsByName = indexGroupsByName(allGroups);
  final proxyTypes = {
    for (final group in allGroups)
      for (final proxy in group.all) proxy.name: proxy.type,
  };
  return groups.map((group) {
    final groupTestUrl = _firstValidUrl(group.testUrl, trimmedDefaultUrl);
    final groupDelays = delayMap[groupTestUrl];
    final groupWithNow = groupsByName[group.name] ?? group;
    final selectedName = groupWithNow.getCurrentSelectedName(
      selectedMap[group.name] ?? '',
    );
    final visible = group.all.where((proxy) {
      // A group's delay is its pick's, and hiding it would take away the only
      // way to choose the group where the mode does not show it on its own.
      if (proxy.name == selectedName || groupsByName.containsKey(proxy.name)) {
        return true;
      }
      if (_unprobeableProxyTypes.contains(proxyTypes[proxy.name])) {
        return true;
      }
      final delay = groupDelays?[proxy.name];
      return delay == null || delay > 0;
    }).toList();
    return group.copyWith(all: visible.isEmpty ? group.all : visible);
  }).toList();
}

SelectedProxyState getRealSelectedProxyState(
  SelectedProxyState state, {
  required List<Group> groups,
  required Map<String, String> selectedMap,
  Map<String, Group>? groupsByName,
}) {
  if (state.proxyName.isEmpty) return state;
  final group = groupsByName != null
      ? groupsByName[state.proxyName]
      : groups.getGroup(state.proxyName);
  final newState = state.copyWith(group: true);
  if (group == null) return newState;
  final currentSelectedName = group.getCurrentSelectedName(
    selectedMap[newState.proxyName] ?? '',
  );
  if (currentSelectedName.isEmpty) {
    return newState;
  }
  return getRealSelectedProxyState(
    newState.copyWith(proxyName: currentSelectedName, testUrl: group.testUrl),
    groups: groups,
    selectedMap: selectedMap,
    groupsByName: groupsByName,
  );
}

SelectedProxyState computeRealSelectedProxyState(
  String proxyName, {
  required List<Group> groups,
  required Map<String, String> selectedMap,
  Map<String, Group>? groupsByName,
  Map<String, SelectedProxyState>? cache,
}) {
  if (cache != null) {
    final cached = cache[proxyName];
    if (cached != null) {
      return cached;
    }
  }
  final resolved = getRealSelectedProxyState(
    SelectedProxyState(proxyName: proxyName),
    groups: groups,
    selectedMap: selectedMap,
    groupsByName: groupsByName,
  );
  cache?[proxyName] = resolved;
  return resolved;
}

String delayTestKey(String testUrl, String proxyName) {
  return '$testUrl\u0000$proxyName';
}

DelayState computeProxyDelayState({
  required String proxyName,
  required String testUrl,
  required List<Group> groups,
  required Map<String, String> selectedMap,
  required DelayMap delayMap,
  Map<String, Group>? groupsByName,
  Map<String, SelectedProxyState>? realStates,
}) {
  final state = computeRealSelectedProxyState(
    proxyName,
    groups: groups,
    selectedMap: selectedMap,
    groupsByName: groupsByName,
    cache: realStates,
  );
  final effectiveUrl = _firstValidUrl(state.testUrl, testUrl.trim());
  final currentDelayMap = delayMap[effectiveUrl] ?? const <String, int?>{};
  final delay = currentDelayMap[state.proxyName];
  return DelayState(delay: delay ?? 0, group: state.group);
}
