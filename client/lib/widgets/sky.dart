import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/widgets.dart';

/// Flover Sky's palette: the day sky in light mode, its night stage in dark.
@immutable
class SkyColors {
  const SkyColors._({
    required this.gradient,
    required this.clouds,
    required this.stars,
    required this.card,
    required this.cardEdge,
    required this.paper,
    required this.well,
    required this.ink,
    required this.inkMuted,
    required this.accent,
    required this.accentSoft,
    required this.onAccentSoft,
    required this.danger,
    required this.primary,
    required this.onPrimary,
    required this.shadow,
  });

  factory SkyColors.of(BuildContext context) =>
      context.colorScheme.brightness == Brightness.dark ? dark : light;

  static const light = SkyColors._(
    gradient: [
      Color(0xFFB7CDE6),
      Color(0xFFCFDFF0),
      Color(0xFFE6EFF8),
      Color(0xFFF3E9F0),
    ],
    clouds: [Color(0x99FFFFFF), Color(0x80F8FBFE), Color(0x8CFBE3EE)],
    stars: [],
    card: Color(0xBFF8FBFE),
    cardEdge: Color(0x99FFFFFF),
    paper: Color(0xFFF8FBFE),
    well: Color(0xFFE6EFF8),
    ink: Color(0xFF1B2738),
    inkMuted: Color(0xFF40516A),
    accent: Color(0xFFB83A73),
    accentSoft: Color(0xFFF6D3E2),
    onAccentSoft: Color(0xFF7A2149),
    danger: Color(0xFFC0393B),
    primary: Color(0xFF1B2738),
    onPrimary: Color(0xFFFFFFFF),
    shadow: Color(0x141B2738),
  );

  static const dark = SkyColors._(
    gradient: [
      Color(0xFF0F1622),
      Color(0xFF111927),
      Color(0xFF141D2B),
      Color(0xFF1A1A28),
    ],
    clouds: [Color(0x3326344A), Color(0x2E3A4C66), Color(0x335B3350)],
    stars: [Color(0xFF3A4C66), Color(0xFF5B3350)],
    card: Color(0xE618212E),
    cardEdge: Color(0xFF26344A),
    paper: Color(0xFF18212E),
    well: Color(0xFF0F1622),
    ink: Color(0xFFE8EFF8),
    inkMuted: Color(0xFFC0CDDD),
    accent: Color(0xFFF08BB6),
    accentSoft: Color(0x33F08BB6),
    onAccentSoft: Color(0xFFF08BB6),
    danger: Color(0xFFFFB4AB),
    primary: Color(0xFFE8EFF8),
    onPrimary: Color(0xFF0F1622),
    shadow: Color(0x00000000),
  );

  final List<Color> gradient;
  final List<Color> clouds;
  final List<Color> stars;
  final Color card;
  final Color cardEdge;
  final Color paper;
  final Color well;
  final Color ink;
  final Color inkMuted;
  final Color accent;
  final Color accentSoft;
  final Color onAccentSoft;
  final Color danger;
  final Color primary;
  final Color onPrimary;
  final Color shadow;

  /// A page fill that lets the sky through; a bar's scrim takes its hue, so
  /// it fades into the sky instead of into black.
  Color get clear => gradient.first.withValues(alpha: 0);
}

/// The still sky behind a page, painted once: no backdrop blur, so the cards
/// over it cost nothing per frame.
class SkyBackdrop extends StatelessWidget {
  const SkyBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _SkyPainter(SkyColors.of(context)),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _SkyPainter extends CustomPainter {
  const _SkyPainter(this.colors);

  final SkyColors colors;

  static const _clouds = [
    (Rect.fromLTWH(-0.15, 0.08, 0.75, 0.14), 0),
    (Rect.fromLTWH(0.45, 0.22, 0.7, 0.13), 1),
    (Rect.fromLTWH(-0.1, 0.42, 0.85, 0.16), 0),
    (Rect.fromLTWH(0.3, 0.64, 0.8, 0.18), 2),
    (Rect.fromLTWH(-0.2, 0.82, 0.9, 0.16), 1),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors.gradient,
          stops: const [0, 0.3, 0.62, 1],
        ).createShader(bounds),
    );
    final blur = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 34);
    for (final (rect, tone) in _clouds) {
      canvas.drawOval(
        Rect.fromLTWH(
          rect.left * size.width,
          rect.top * size.height,
          rect.width * size.width,
          rect.height * size.height,
        ),
        blur..color = colors.clouds[tone],
      );
    }
    for (final (index, color) in colors.stars.indexed) {
      final step = index == 0 ? 46.0 : 78.0;
      final shift = index == 0 ? Offset.zero : const Offset(23, 31);
      final dot = Paint()..color = color;
      for (var y = shift.dy; y < size.height; y += step) {
        for (var x = shift.dx; x < size.width; x += step) {
          canvas.drawCircle(Offset(x, y), index == 0 ? 1 : 1.4, dot);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_SkyPainter oldDelegate) => oldDelegate.colors != colors;
}

/// A sheet of frosted paper over the sky.
class SkyCard extends StatelessWidget {
  const SkyCard({
    super.key,
    this.padding = const EdgeInsets.all(20),
    this.semanticLabel,
    required this.child,
  });

  static const radius = 26.0;

  final EdgeInsetsGeometry padding;
  final String? semanticLabel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = SkyColors.of(context);
    return Semantics(
      container: true,
      label: semanticLabel,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: colors.card,
          shape: AppShape.all(
            radius,
          ).copyWith(side: BorderSide(color: colors.cardEdge)),
          shadows: [
            BoxShadow(
              color: colors.shadow,
              blurRadius: 32,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// The one ink capsule a screen is for.
class SkyButton extends StatelessWidget {
  const SkyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = SkyColors.of(context);
    final enabled = onPressed != null;
    final fill = enabled ? colors.primary : colors.well;
    final foreground = enabled ? colors.onPrimary : colors.inkMuted;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        height: 46,
        child: PressSurface(
          fill: fill,
          shape: AppShape.full,
          look: PressLook.tint,
          foreground: foreground,
          padding: const EdgeInsets.symmetric(horizontal: 28),
          onPressed: loading ? null : onPressed,
          child: Center(
            widthFactor: 1,
            child: loading
                ? ActivityIndicator(size: 18, color: foreground)
                : Text(
                    label,
                    maxLines: 1,
                    style: AppTextStyle.callout
                        .of(context, emphasized: true)
                        .copyWith(color: foreground),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Two or three choices on a frosted track; the chosen one takes the
/// blossom pill.
class SkySegmented<T> extends StatelessWidget {
  const SkySegmented({
    super.key,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = SkyColors.of(context);
    final style = AppTextStyle.subheadline.of(context, emphasized: true);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colors.card,
        shape: AppShape.full.copyWith(side: BorderSide(color: colors.cardEdge)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          spacing: 4,
          children: [
            for (final value in values)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: value == selected,
                  label: labelOf(value),
                  excludeSemantics: true,
                  child: SizedBox(
                    height: 40,
                    child: PressSurface(
                      fill: value == selected
                          ? colors.accentSoft
                          : const Color(0x00000000),
                      shape: AppShape.full,
                      look: PressLook.tint,
                      selected: value == selected,
                      onPressed: value == selected
                          ? null
                          : () => onChanged(value),
                      child: Center(
                        child: Text(
                          labelOf(value),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: style.copyWith(
                            color: value == selected
                                ? colors.onAccentSoft
                                : colors.inkMuted,
                          ),
                        ),
                      ),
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
