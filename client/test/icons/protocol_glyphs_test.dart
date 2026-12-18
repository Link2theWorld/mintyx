import 'package:fl_clash/ui/icons/icons.dart';
import 'package:flutter_test/flutter_test.dart';

const _protocols = {
  ProtocolGlyphs.naive: ['Naive', 'naive'],
  ProtocolGlyphs.hysteria2: ['Hysteria2', 'hysteria2', 'hy2'],
  ProtocolGlyphs.hysteria: ['Hysteria', 'hysteria'],
  ProtocolGlyphs.tuic: ['Tuic', 'tuic'],
  ProtocolGlyphs.vless: ['Vless', 'vless'],
  ProtocolGlyphs.vmess: ['Vmess', 'vmess'],
  ProtocolGlyphs.trojan: ['Trojan', 'trojan'],
  ProtocolGlyphs.shadowsocks: ['Shadowsocks', 'ss'],
};

void main() {
  for (final MapEntry(key: glyph, value: types) in _protocols.entries) {
    test('${types.first} takes its own glyph however its type is spelled', () {
      for (final type in types) {
        expect(ProtocolGlyphs.of(type), same(glyph), reason: type);
      }
    });
  }

  test('a type without a glyph of its own takes the generic one', () {
    for (final type in ['Socks5', 'ShadowsocksR', 'ssr', 'WireGuard', '']) {
      expect(
        ProtocolGlyphs.of(type),
        same(ProtocolGlyphs.generic),
        reason: type,
      );
    }
  });
}
