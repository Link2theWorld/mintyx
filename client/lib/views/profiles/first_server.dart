import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/add_server.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'add.dart';
import 'deploy_panel_server.dart';

/// Where a person with no server starts: by the link or code they were given,
/// or by setting one up.
class FirstServer extends ConsumerWidget {
  const FirstServer({super.key});

  static const _gap = 16.0;
  static const _choiceWidth = 264.0;
  static const _narrowWidth = 420.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final colors = SkyColors.of(context);
    final canDeploy = ref.watch(secretStoreProvider) != null;
    return WidthBuilder(
      builder: (context, width) {
        final side = math.max(20.0, context.listInsets.margin);
        final inColumns = width - side * 2 >= _choiceWidth * 2 + _gap;
        final choices = [
          _Choice(
            glyph: AppGlyphs.link,
            title: l.addServerHaveLink,
            hint: l.addServerHaveLinkHint,
            isLeading: true,
            isTall: inColumns,
            onPressed: () => showAddServerSheet(context),
          ),
          if (canDeploy)
            _Choice(
              glyph: AppGlyphs.sparkle,
              title: l.addServerOwn,
              hint: l.addServerOwnHint,
              isTall: inColumns,
              onPressed: () => showDeployPanelServerSheet(context),
            )
          else if (!system.isDesktop)
            _Choice(
              glyph: AppGlyphs.qrCode,
              title: l.addServerScan,
              hint: l.addServerScanHint,
              isTall: inColumns,
              onPressed: () => scanServerCode(context, ref),
            ),
        ];
        return Align(
          alignment: const Alignment(0, -0.2),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              side,
              context.contentTopPadding,
              side,
              24 + context.bottomInset,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l.addServerFirst,
                  textAlign: TextAlign.center,
                  style: AppTextStyle.title1
                      .of(context, emphasized: true)
                      .copyWith(color: colors.ink),
                ),
                const SizedBox(height: 28),
                if (inColumns)
                  IntrinsicHeight(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: _gap,
                      children: [
                        for (final choice in choices)
                          SizedBox(width: _choiceWidth, child: choice),
                      ],
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _narrowWidth),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: choices,
                    ),
                  ),
                const SizedBox(height: 20),
                AddProfileMenu(
                  onlyMore: true,
                  builder: (open) => SizedBox(
                    height: 38,
                    child: PressSurface(
                      fill: const Color(0x00000000),
                      shape: AppShape.full,
                      look: PressLook.tint,
                      foreground: colors.inkMuted,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      onPressed: open,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 6,
                        children: [
                          Text(
                            l.addServerMore,
                            style: AppTextStyle.subheadline
                                .of(context, emphasized: true)
                                .copyWith(color: colors.inkMuted),
                          ),
                          GlyphIcon(
                            AppGlyphs.chevronDown,
                            size: 14,
                            color: colors.inkMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.glyph,
    required this.title,
    required this.hint,
    this.isLeading = false,
    required this.isTall,
    required this.onPressed,
  });

  final Glyph glyph;
  final String title;
  final String hint;

  /// Carries the accent, as the one most people come for.
  final bool isLeading;
  final bool isTall;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = SkyColors.of(context);
    final size = isTall ? 72.0 : 52.0;
    final disc = DecoratedBox(
      decoration: ShapeDecoration(
        color: isLeading ? colors.accent : colors.accentSoft,
        shape: AppShape.circle,
      ),
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: GlyphIcon(
            glyph,
            size: size * 0.46,
            color: isLeading ? colors.onPrimary : colors.onAccentSoft,
          ),
        ),
      ),
    );
    final text = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: isTall
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(
          title,
          textAlign: isTall ? TextAlign.center : null,
          style: AppTextStyle.title3
              .of(context, emphasized: true)
              .copyWith(color: colors.ink),
        ),
        Text(
          hint,
          textAlign: isTall ? TextAlign.center : null,
          style: AppTextStyle.footnote
              .of(context)
              .copyWith(color: colors.inkMuted),
        ),
      ],
    );
    final shape = AppShape.all(SkyCard.radius);
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        shadows: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 32,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: PressSurface(
        fill: colors.paper,
        shape: shape,
        look: PressLook.tint,
        side: BorderSide(color: colors.cardEdge),
        padding: isTall
            ? const EdgeInsets.fromLTRB(20, 32, 20, 28)
            : const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        onPressed: onPressed,
        child: isTall
            ? Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 18,
                children: [disc, text],
              )
            : Row(
                spacing: 16,
                children: [
                  disc,
                  Expanded(child: text),
                  GlyphIcon(
                    AppGlyphs.chevronForward,
                    size: 16,
                    color: colors.inkMuted,
                  ),
                ],
              ),
      ),
    );
  }
}
