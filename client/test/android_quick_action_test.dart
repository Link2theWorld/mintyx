import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _component = RegExp(
  r'<(activity-alias|activity|receiver|service|provider)\b([^>]*?)(/>|>(.*?)</\1>)',
  dotAll: true,
);

final _proxyControl = RegExp(r'\.action\.(START|STOP|TOGGLE)"');

String? _attribute(String tag, String name) =>
    RegExp('android:$name="([^"]*)"').firstMatch(tag)?.group(1);

bool _reachableByOtherApps(String tag) =>
    _attribute(tag, 'exported') == 'true' &&
    _attribute(tag, 'enabled') != 'false' &&
    _attribute(tag, 'permission') == null;

List<RegExpMatch> _components() => _component
    .allMatches(
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
    )
    .toList();

void main() {
  test('only Myntra itself opens the activity that starts and stops the '
      'proxy', () {
    final quickAction = _components().singleWhere(
      (match) => _attribute(match.group(2)!, 'name') == '.QuickActionActivity',
    );

    expect(_attribute(quickAction.group(2)!, 'exported'), 'false');
  });

  test('no component other apps can reach starts or stops the proxy', () {
    final reachable = [
      for (final match in _components())
        if (_reachableByOtherApps(match.group(2)!) &&
            _proxyControl.hasMatch(match.group(4) ?? ''))
          _attribute(match.group(2)!, 'name'),
    ];

    expect(reachable, isEmpty);
  });
}
