import 'package:prism_ui/icons/glyph.dart';

/// One glyph per proxy protocol, picked from a node's `type` as mihomo
/// reports it (`Hysteria2`) or as a profile writes it (`hysteria2`, `hy2`).
abstract final class ProtocolGlyphs {
  static const naive = Glyph([
    GlyphPath(
      'M12 8C14.6 6.9 17.6 6.3 19.6 6.6C21.2 6.9 21.7 8.6 21.3 10.8'
      'C20.8 14.2 18.8 17.4 16.2 17.4C14.4 17.4 13.3 14 12 14'
      'C10.7 14 9.6 17.4 7.8 17.4C5.2 17.4 3.2 14.2 2.7 10.8'
      'C2.3 8.6 2.8 6.9 4.4 6.6C6.4 6.3 9.4 6.9 12 8Z',
    ),
    GlyphOval(5.6, 9.6, 9.8, 12.6, role: GlyphRole.detail),
    GlyphOval(14.2, 9.6, 18.4, 12.6, role: GlyphRole.detail),
  ]);

  static const hysteria2 = Glyph([
    GlyphPath(
      'M12 21.1C8.3 21.1 5.4 18.3 5.4 14.6C5.4 12 6.3 10 7.6 8.4'
      'C7.9 9.6 8.7 10.4 9.8 10.6C9.6 7.4 11 4.8 12.6 2.9'
      'C16 5.6 18.6 9.6 18.6 14.2C18.6 18.2 15.7 21.1 12 21.1Z',
    ),
    GlyphPath(
      'M12 17.8C10.8 17.8 9.9 16.9 9.9 15.7C9.9 14.4 11 13.6 12.4 12.2'
      'C12.9 13.4 14.1 14.4 14.1 15.7C14.1 16.9 13.2 17.8 12 17.8Z',
      role: GlyphRole.detail,
    ),
  ]);

  static const hysteria = Glyph([
    GlyphPath(
      'M12 12A2 2 0 0 1 16 12A4 4 0 0 1 8 12A6 6 0 0 1 20 12A8 8 0 0 1 4 12',
      role: GlyphRole.line,
    ),
  ]);

  static const tuic = Glyph([
    GlyphCircle(15.2, 12, 5.6),
    GlyphPolyline([
      GlyphVertex(4.4, 8.4),
      GlyphVertex(7.4, 8.4),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(2.9, 12),
      GlyphVertex(6.6, 12),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(4.4, 15.6),
      GlyphVertex(7.4, 15.6),
    ], role: GlyphRole.line),
  ]);

  static const vless = Glyph([
    GlyphPath('M6.4 17.6C5.6 11.8 10 5.6 19.8 4.2C19 13.4 13 18.4 6.4 17.6Z'),
    GlyphPolyline([
      GlyphVertex(6.4, 17.6),
      GlyphVertex(14.6, 9.4),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(3.2, 20.8),
      GlyphVertex(6.4, 17.6),
    ], role: GlyphRole.line),
  ]);

  static const vmess = Glyph([
    GlyphBox(3, 5.5, 21, 18.5, 2.5),
    GlyphPolyline([
      GlyphVertex(3.6, 7.2),
      GlyphVertex(12, 13, 1.2),
      GlyphVertex(20.4, 7.2),
    ], role: GlyphRole.detail),
  ]);

  static const trojan = Glyph([
    GlyphPath(
      'M5.4 20.8H18.6C18.6 19.4 18 18.6 16.8 18.4C17.6 14.6 18.4 9.2 15.8 6'
      'C15.1 5.2 14.2 4.6 13.2 4.2L12 2.6L10.8 5.2C8.6 6.2 6.4 8.4 5 10.8'
      'C4.4 11.8 4.6 13 5.6 13.2C7 13.5 8.4 13 9.6 12.2'
      'C9.8 14.6 8.6 16.8 7.2 18.4C6 18.6 5.4 19.4 5.4 20.8Z',
    ),
    GlyphCircle(10.6, 8.6, 0.9, role: GlyphRole.detail, solid: true),
  ]);

  static const shadowsocks = Glyph([
    GlyphPath(
      'M16.33 4.13L7.72 2.3L5.77 11.49C4.85 15.8 7.12 19.55 11.04 20.38'
      'L15.54 21.34C17.3 21.71 18.96 20.64 19.33 18.87'
      'C19.71 17.11 18.59 15.65 16.87 15.08'
      'C15.54 14.59 14.34 13.52 14.63 12.15Z',
    ),
    GlyphPolyline([
      GlyphVertex(15.43, 7.41),
      GlyphVertex(7.21, 5.67),
    ], role: GlyphRole.detail),
  ]);

  static const generic = Glyph([
    GlyphPolyline([
      GlyphVertex(12, 3, 2),
      GlyphVertex(19.8, 7.5, 2),
      GlyphVertex(19.8, 16.5, 2),
      GlyphVertex(12, 21, 2),
      GlyphVertex(4.2, 16.5, 2),
      GlyphVertex(4.2, 7.5, 2),
    ], closed: true),
    GlyphCircle(12, 12, 1.8, role: GlyphRole.detail, solid: true),
  ]);

  static Glyph of(String type) => switch (type.toLowerCase()) {
    'naive' => naive,
    'hysteria2' || 'hy2' => hysteria2,
    'hysteria' => hysteria,
    'tuic' => tuic,
    'vless' => vless,
    'vmess' => vmess,
    'trojan' => trojan,
    'ss' || 'shadowsocks' => shadowsocks,
    _ => generic,
  };
}
