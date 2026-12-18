import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/editor/clash_schema.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final proxy = EditorSchema.proxy.root;

  test('no type list offers easytier or zerotier, and tailscale stays', () {
    for (final types in [
      customProxyTypes,
      proxy.fields['type']!.values,
      proxy.variants.keys,
    ]) {
      expect(types, contains('tailscale'));
      expect(types, isNot(contains('easytier')));
      expect(types, isNot(contains('zerotier')));
    }
  });

  test('hysteria offers no faketcp protocol', () {
    const hysteria = CustomProxy(id: 0, definition: {'type': 'hysteria'});
    expect(hysteria.choicesOf(ProxyField.protocol), ['udp', 'wechat-video']);
    expect(proxy.variants['hysteria']!['protocol']!.values, [
      'udp',
      'wechat-video',
    ]);
  });
}
