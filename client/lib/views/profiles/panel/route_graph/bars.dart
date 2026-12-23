import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';

typedef RouteShortcut = ({
  Glyph glyph,
  String label,

  /// A reading shown with the label, such as how many lines are on.
  String? value,
  bool busy,
  VoidCallback? onPressed,
});

/// What is used most, a tap away over the graph.
class RouteShortcuts extends StatelessWidget {
  const RouteShortcuts({
    super.key,
    required this.shortcuts,
    required this.narrow,
  });

  static double heightOf({required bool narrow}) => narrow ? 66 : 52;

  final List<RouteShortcut> shortcuts;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: heightOf(narrow: narrow),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            for (final shortcut in shortcuts)
              Expanded(
                child: _ShortcutTile(shortcut: shortcut, narrow: narrow),
              ),
          ],
        ),
      ),
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({required this.shortcut, required this.narrow});

  final RouteShortcut shortcut;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final (:glyph, :label, :value, :busy, :onPressed) = shortcut;
    final icon = SizedBox.square(
      dimension: 20,
      child: busy
          ? const ActivityIndicator(size: 18)
          : GlyphIcon(glyph, size: 20, color: colorScheme.primary),
    );
    final labelStyle = (narrow ? AppTextStyle.caption2 : AppTextStyle.footnote)
        .of(context)
        .copyWith(
          color: value == null
              ? colorScheme.onSurface
              : colorScheme.onSurfaceVariant,
        );
    final reading = value == null
        ? null
        : Text(
            value,
            style: (narrow ? AppTextStyle.footnote : AppTextStyle.subheadline)
                .of(context, emphasized: true)
                .toTabular
                .copyWith(color: colorScheme.onSurface),
          );
    return Card(
      inert: busy,
      onPressed: busy ? null : onPressed,
      radius: AppCorner.lg,
      padding: EdgeInsets.symmetric(horizontal: narrow ? 4 : 14),
      child: narrow
          ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 4,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(spacing: 4, children: [icon, ?reading]),
                ),
                if (reading == null)
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: labelStyle,
                  )
                else
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, style: labelStyle),
                  ),
              ],
            )
          : Row(
              spacing: 8,
              children: [
                icon,
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: labelStyle,
                  ),
                ),
                ?reading,
              ],
            ),
    );
  }
}

/// Says that wires were drawn but not applied, what applying them does, and
/// takes them back or sends them.
class RoutePendingBar extends StatelessWidget {
  const RoutePendingBar({
    super.key,
    required this.pending,
    required this.applying,
    required this.stacked,
    required this.onUndo,
    required this.onApply,
  });

  final int pending;
  final bool applying;
  final bool stacked;
  final VoidCallback onUndo;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final level = SurfaceLevel.floatingOf(colorScheme);
    final text = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.panelExitRoutingPending,
          style: AppTextStyle.subheadline
              .of(context, emphasized: true)
              .copyWith(color: colorScheme.warning),
        ),
        Text(
          l.panelExitRoutingApplyHint,
          style: AppTextStyle.caption1
              .of(context)
              .copyWith(color: colorScheme.onSurfaceVariant),
        ),
      ],
    );
    final undo = TonalButton(
      glyph: AppGlyphs.undo,
      label: l.undo,
      onPressed: applying ? null : onUndo,
    );
    final apply = FilledButton.icon(
      onPressed: onApply,
      icon: applying
          ? const ActivityIndicator(size: 18)
          : const GlyphIcon(AppGlyphs.check, fill: 1),
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(l.panelExitRoutingApply(pending)),
      ),
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: level.colorOf(colorScheme),
        shape: AppShape.xl,
        shadows: dockShadows(colorScheme),
      ),
      child: SurfaceScope(
        level: level,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: stacked
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    text,
                    Row(
                      spacing: 8,
                      children: [
                        undo,
                        Expanded(child: apply),
                      ],
                    ),
                  ],
                )
              : Row(
                  spacing: 8,
                  children: [
                    Expanded(child: text),
                    undo,
                    apply,
                  ],
                ),
        ),
      ),
    );
  }
}
