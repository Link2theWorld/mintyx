import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/software/files_model.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';

/// A folder, or a sheet of paper in the color of what the file is, with a
/// corner mark on a shortcut.
class PanelFileIcon extends StatelessWidget {
  const PanelFileIcon({
    super.key,
    required this.type,
    required this.size,
    this.isLink = false,
    this.faded = false,
  });

  final PanelFileType type;
  final double size;
  final bool isLink;

  /// For a file kept out of sight unless it is asked for.
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final glyph = type.glyph;
    final icon = SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: type == PanelFileType.folder
            ? const _FolderPainter()
            : _PagePainter(type.color),
        child: Stack(
          children: [
            if (glyph != null)
              Align(
                alignment: const Alignment(0, 0.3),
                child: GlyphIcon(
                  glyph,
                  fill: 1,
                  size: size * 0.46,
                  color: Colors.white,
                ),
              ),
            if (isLink)
              Align(
                alignment: Alignment.bottomLeft,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: context.colorScheme.onSurface,
                    shape: AppShape.circle,
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(size * 0.04),
                    child: GlyphIcon(
                      AppGlyphs.redo,
                      size: size * 0.32,
                      color: context.colorScheme.surface,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    return faded ? Opacity(opacity: 0.55, child: icon) : icon;
  }
}

class _FolderPainter extends CustomPainter {
  const _FolderPainter();

  static const _back = [Color(0xFF2E97E8), Color(0xFF0F6FC9)];
  static const _front = [Color(0xFF7CCBFF), Color(0xFF2F9DF4)];

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.width;
    final radius = Radius.circular(side * 0.09);
    Rect at(double left, double top, double right, double bottom) =>
        Rect.fromLTRB(left * side, top * side, right * side, bottom * side);
    Paint fill(List<Color> colors, Rect rect) => Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors,
      ).createShader(rect);

    RSuperellipse rounded(Rect rect) =>
        RSuperellipse.fromRectAndRadius(rect, radius);

    final back = fill(_back, at(0.02, 0.12, 0.98, 0.8));
    final front = at(0.02, 0.34, 0.98, 0.88);
    canvas
      ..drawRSuperellipse(rounded(at(0.02, 0.12, 0.48, 0.5)), back)
      ..drawRSuperellipse(rounded(at(0.02, 0.22, 0.98, 0.8)), back)
      ..drawRSuperellipse(rounded(front), fill(_front, front));
  }

  @override
  bool shouldRepaint(_FolderPainter oldDelegate) => false;
}

class _PagePainter extends CustomPainter {
  const _PagePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.width;
    final page = Rect.fromLTRB(
      side * 0.12,
      side * 0.03,
      side * 0.88,
      side * 0.97,
    );
    final fold = side * 0.25;
    final corner = side * 0.12;
    final soft = side * 0.04;
    final cut = Path()
      ..moveTo(page.left, page.top)
      ..lineTo(page.right - fold, page.top)
      ..lineTo(page.right, page.top + fold)
      ..lineTo(page.right, page.bottom)
      ..lineTo(page.left, page.bottom)
      ..close();
    final flap = Path()
      ..moveTo(page.right - fold, page.top)
      ..lineTo(page.right, page.top + fold)
      ..lineTo(page.right - fold + soft, page.top + fold)
      ..quadraticBezierTo(
        page.right - fold,
        page.top + fold,
        page.right - fold,
        page.top + fold - soft,
      )
      ..close();
    canvas
      ..save()
      ..clipPath(cut)
      ..drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(page, Radius.circular(corner)),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(color, Colors.white, 0.2)!, color],
          ).createShader(page),
      )
      ..restore()
      ..drawPath(flap, Paint()..color = Color.lerp(color, Colors.white, 0.62)!);
  }

  @override
  bool shouldRepaint(_PagePainter oldDelegate) => color != oldDelegate.color;
}
