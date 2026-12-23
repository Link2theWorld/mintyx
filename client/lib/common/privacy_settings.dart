import 'dart:math';

typedef InputMethod = ({String id, String name, String? language});

List<InputMethod>? inputMethodsOf(Object? answer) => answer is! List
    ? null
    : [
        for (final method in answer)
          if (method case {'id': final String id, 'name': final String name})
            (id: id, name: name, language: method['language'] as String?),
      ];

const _systemPrograms = ['/System/Library/', '/usr/libexec/'];

/// The apps let in by the location service, out of its list as `plutil` writes
/// it in XML, without the parts of the system that its settings leave out too.
List<String> parseLocationClients(String plist) {
  final entries = plist
      .replaceAll(RegExp(r'\r\n?'), '\n')
      .split('\n\t<key>')
      .skip(1);
  final names = <String>{};
  for (final entry in entries) {
    String? valueOf(String key) {
      final found = RegExp(
        '\n\t\t<key>$key</key>\n\t\t'
        r'<(?:(true)/>|string>([^<]*)<|integer>(\d+)<)',
      ).firstMatch(entry);
      return found?[1] ?? found?[2] ?? found?[3];
    }

    bool isSet(String key) => const {'true', '1'}.contains(valueOf(key));
    if (!isSet('Authorized') || isSet('Hide')) continue;
    final path = valueOf('BundlePath') ?? valueOf('Executable');
    if (path != null && _systemPrograms.any(path.startsWith)) continue;
    final name = path == null ? valueOf('BundleId') : _programName(path);
    if (name != null) names.add(_unescape(name));
  }
  return names.toList()..sort(_byName);
}

String _unescape(String text) => text
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&amp;', '&');

String _programName(String path) =>
    RegExp(r'([^/]+)\.app(?:/|$)').firstMatch(path)?[1] ??
    path.split('/').lastWhere((part) => part.isNotEmpty, orElse: () => path);

int _byName(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());

final _macName = RegExp(r'^[A-Za-z0-9](?:[A-Za-z0-9 -]{0,61}[A-Za-z0-9])?$');
final _windowsName = RegExp(
  r'^(?!\d+$)[A-Za-z0-9](?:[A-Za-z0-9-]{0,13}[A-Za-z0-9])?$',
);

bool isMacComputerName(String name) => _macName.hasMatch(name);

bool isWindowsComputerName(String name) => _windowsName.hasMatch(name);

String freshWindowsComputerName([Random? random]) {
  const letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  final dice = random ?? Random();
  return 'DESKTOP-${[for (var i = 0; i < 7; i++) letters[dice.nextInt(letters.length)]].join()}';
}

String macComputerNameShell(String name) {
  if (!isMacComputerName(name)) throw ArgumentError.value(name, 'name');
  const scutil = '/usr/sbin/scutil';
  final host = name.replaceAll(RegExp(' +'), '-');
  return "$scutil --set ComputerName '$name' && "
      '$scutil --set LocalHostName $host && '
      '{ [ -z "\$($scutil --get HostName 2>/dev/null)" ] || '
      '$scutil --set HostName $host; }';
}

const _commonNames = {
  'admin',
  'administrator',
  'apple',
  'book',
  'desktop',
  'guest',
  'home',
  'imac',
  'laptop',
  'mac',
  'macbook',
  'mini',
  'office',
  'owner',
  'studio',
  'test',
  'user',
  'windows',
  'work',
};

final _han = RegExp(r'[\u4e00-\u9fff]');
final _kana = RegExp(r'[\u3040-\u30ff]');

bool isNamedAfter(String computerName, Iterable<String> owners) {
  final name = computerName.toLowerCase();
  return owners
      .expand((owner) => [owner, ...owner.split(RegExp(r'[\s._-]+'))])
      .map((part) => part.trim().toLowerCase())
      .any(
        (part) =>
            part.length >= (_han.hasMatch(part) ? 2 : 3) &&
            !_commonNames.contains(part) &&
            name.contains(part),
      );
}

final _chineseBrand = RegExp(
  r'huawei|matebook|\bhonor\b|magicbook|xiaomi|redmi|lenovo|hasee|mechrevo',
  caseSensitive: false,
);

/// Japanese is written with the same characters, but rarely with them alone.
bool isChineseComputerName(String name) =>
    _chineseBrand.hasMatch(name) ||
    _han.hasMatch(name) && !_kana.hasMatch(name);

/// These look words up on their maker's servers while one types.
final _onlineInputMethod = RegExp(
  'sogou|搜狗|baidu|百度|iflytek|xunfei|讯飞|wetype|微信|qqinput|qqpinyin|'
  'qqwubi|qq ?拼音|qq ?五笔|qq ?输入|doubao|豆包|章鱼|手心|2345|360',
  caseSensitive: false,
);

/// Windows names one by a number that can hold any digits.
bool isOnlineInputMethod(InputMethod method) =>
    _onlineInputMethod.hasMatch(method.name) ||
    (!method.id.contains('{') && _onlineInputMethod.hasMatch(method.id));
