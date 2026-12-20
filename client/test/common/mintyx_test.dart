import 'package:fl_clash/common/mintyx.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Chinese opens the Chinese README at 开始用, percent-encoded', () {
    final uri = mintyxQuickStart('zh');

    expect(uri.path, '/Link2theWorld/mintyx/blob/main/README.zh-CN.md');
    expect(Uri.decodeComponent(uri.fragment), '开始用');
    expect(uri.toString(), isNot(contains('开始用')));
    expect(mintyxQuickStart('zh_CN'), uri);
  });

  test('every other language opens the English README at Quick Start', () {
    for (final locale in ['en', 'ja', 'ru', 'fr', 'es', 'ko']) {
      expect(
        mintyxQuickStart(locale).toString(),
        'https://github.com/Link2theWorld/mintyx#quick-start',
        reason: locale,
      );
    }
  });
}
