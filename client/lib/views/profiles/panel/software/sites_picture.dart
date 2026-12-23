import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';

Glyph panelSiteGlyph(String kind) => switch (kind) {
  'proxy' => AppGlyphs.dns,
  'static' => AppGlyphs.folder,
  _ => AppGlyphs.code,
};

/// A browser and what on the server it shows: a service or a folder.
class PanelSitePicture extends StatelessWidget {
  const PanelSitePicture({super.key, required this.kind});

  static const _tile = 52.0;

  final String kind;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return ExcludeSemantics(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            RepaintBoundary(
              child: CustomPaint(
                size: const Size(100, 72),
                painter: _BrowserPainter(
                  frame: SurfaceLevel.inset.colorOf(colorScheme),
                  page: SurfaceLevel.card.colorOf(colorScheme),
                  mark: colorScheme.onSurfaceVariant.withValues(alpha: 0.35),
                  accent: colorScheme.primary,
                ),
              ),
            ),
            GlyphIcon(
              AppGlyphs.chevronForward,
              size: 18,
              color: colorScheme.onSurfaceVariant,
            ),
            SizedBox.square(
              dimension: _tile,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: colorScheme.primary,
                  shape: AppShape.md,
                ),
                child: Center(
                  child: GlyphIcon(
                    panelSiteGlyph(kind),
                    size: 28,
                    fill: 1,
                    color: colorScheme.onPrimary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrowserPainter extends CustomPainter {
  const _BrowserPainter({
    required this.frame,
    required this.page,
    required this.mark,
    required this.accent,
  });

  static const _bar = 15.0;
  static const _inset = 4.0;

  final Color frame;
  final Color page;
  final Color mark;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = true;
    void block(Rect rect, double radius, Color color) {
      canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(rect, Radius.circular(radius)),
        paint..color = color,
      );
    }

    block(Offset.zero & size, 12, frame);
    for (var dot = 0; dot < 3; dot++) {
      canvas.drawCircle(
        Offset(11 + dot * 6, _bar / 2 + 1),
        1.8,
        paint..color = mark,
      );
    }
    block(Rect.fromLTRB(32, 5, size.width - 10, 11), 3, page);
    final sheet = Rect.fromLTRB(
      _inset,
      _bar + 1,
      size.width - _inset,
      size.height - _inset,
    );
    block(sheet, 8, page);
    block(Rect.fromLTWH(sheet.left + 8, sheet.top + 8, 30, 34), 6, accent);
    for (final (index, share) in const [1.0, 0.8, 0.9, 0.5].indexed) {
      final left = sheet.left + 45;
      block(
        Rect.fromLTWH(
          left,
          sheet.top + 9 + index * 9,
          (sheet.right - 8 - left) * share,
          4,
        ),
        2,
        mark,
      );
    }
  }

  @override
  bool shouldRepaint(_BrowserPainter old) =>
      frame != old.frame ||
      page != old.page ||
      mark != old.mark ||
      accent != old.accent;
}
