import 'dart:math';

import 'package:fl_clash/common/privacy_settings.dart';
import 'package:flutter_test/flutter_test.dart';

String _client(String key, Map<String, String> values) => [
  '\t<key>$key</key>',
  '\t<dict>',
  for (final MapEntry(:key, :value) in values.entries) ...[
    '\t\t<key>$key</key>',
    '\t\t$value',
  ],
  '\t</dict>',
].join('\n');

String _list(List<String> clients) =>
    '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n<dict>\n'
    '${clients.join('\n')}\n</dict>\n</plist>\n';

void main() {
  test('only the apps let in are named, without what the system runs', () {
    final list = _list([
      _client('com.example.Browser', {
        'Authorized': '<true/>',
        'BundleId': '<string>com.example.Browser</string>',
        'BundlePath': '<string>/Applications/Web &amp; Mail.app</string>',
        'Hide': '<integer>0</integer>',
      }),
      _client('com.example.Refused', {
        'Authorized': '<false/>',
        'BundlePath': '<string>/Applications/Refused.app</string>',
      }),
      _client('com.example.Asked', {
        'BundlePath': '<string>/Applications/Asked.app</string>',
      }),
      _client('com.example.Hidden', {
        'Authorized': '<true/>',
        'BundlePath': '<string>/Applications/Hidden.app</string>',
        'Hide': '<integer>1</integer>',
      }),
      _client('com.example.Service', {
        'Authorized': '<true/>',
        'BundlePath': '<string>/System/Library/Service.bundle</string>',
      }),
      _client('com.example.Maps', {
        'Authorized': '<integer>1</integer>',
        'BundlePath': '<string>/System/Applications/Maps.app</string>',
      }),
      _client('com.example.tool', {
        'Authorized': '<true/>',
        'Executable': '<string>/usr/local/bin/tool</string>',
      }),
      _client('com.example.Bare', {
        'Authorized': '<true/>',
        'BundleId': '<string>com.example.Bare</string>',
      }),
    ]);

    const names = ['com.example.Bare', 'Maps', 'tool', 'Web & Mail'];
    expect(parseLocationClients(list), names);
    expect(
      parseLocationClients(list.replaceAll('\n', '\r')),
      names,
      reason: 'AppleScript ends its lines the old way',
    );
    expect(parseLocationClients(_list([])), isEmpty);
  });

  test('a computer named after its owner is told from a model name', () {
    const owners = ['Alex Kimura', 'akimura'];
    expect(isNamedAfter("Alex's MacBook Pro", owners), isTrue);
    expect(isNamedAfter('KIMURA-PC', owners), isTrue);
    expect(isNamedAfter('MacBook Pro', owners), isFalse);
    expect(isNamedAfter('MacBook Pro', ['Mac User', 'user']), isFalse);
    expect(isNamedAfter('小明的MacBook', ['小明']), isTrue);
    expect(isNamedAfter('MacBook Pro', ['', ' ']), isFalse);
  });

  test('a name points to China by its script or its brand', () {
    expect(isChineseComputerName('小明的MacBook'), isTrue);
    expect(isChineseComputerName('HUAWEI MATEBOOK PRO'), isTrue);
    expect(isChineseComputerName('田中のMacBook'), isFalse);
    expect(isChineseComputerName('MacBook'), isFalse);
    expect(isChineseComputerName('Honora-PC'), isFalse);
  });

  test('input methods that look words up online are known by name', () {
    bool online(String id, String name) =>
        isOnlineInputMethod((id: id, name: name, language: null));

    expect(online('com.sogou.inputmethod.sogou.pinyin', 'Pinyin'), isTrue);
    expect(online('com.baidu.inputmethod.BaiduIM', 'Pinyin'), isTrue);
    expect(online('0804:{12360000-0000}{0}', '百度输入法'), isTrue);
    expect(online('0804:{12360000-0000}{0}', '豆包输入法'), isTrue);
    expect(online('com.apple.inputmethod.SCIM.ITABC', 'Pinyin'), isFalse);
    expect(online('0804:{12360000-0000}{0}', '搜狗拼音输入法'), isTrue);
    expect(online('0804:{12360000-0000}{0}', '微软拼音'), isFalse);
  });

  test('nothing but a plain name reaches the administrator shell', () {
    for (final name in ["a'; reboot", r'$(id)', 'a"b', '', ' a', 'a\nb', 'é']) {
      expect(() => macComputerNameShell(name), throwsArgumentError);
    }
    final shell = macComputerNameShell('MacBook Pro');
    expect(shell, contains("--set ComputerName 'MacBook Pro'"));
    expect(shell, contains('--set LocalHostName MacBook-Pro '));
  });

  test('Windows takes short names that are more than a number', () {
    for (final name in ['12345', 'A' * 16, 'my pc', 'a_b', '-a', '']) {
      expect(isWindowsComputerName(name), isFalse, reason: name);
    }
    final fresh = freshWindowsComputerName(Random(1));
    expect(fresh, matches(r'^DESKTOP-[A-Z0-9]{7}$'));
    expect(isWindowsComputerName(fresh), isTrue);
  });
}
