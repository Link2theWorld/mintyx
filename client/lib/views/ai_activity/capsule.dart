import 'dart:async';

import 'package:fl_clash/common/ai_callers.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/providers/ai_activity.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ai_activity.dart';
import 'parts.dart';

/// How many conversations are at work, on the home page's bar. A press tells
/// more.
class AiActivityCapsule extends ConsumerWidget {
  const AiActivityCapsule({super.key});

  static const _height = 44.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activity = ref.watch(aiActivityStateProvider);
    if (activity.isAbsent) return const SizedBox.shrink();
    final l = context.appLocalizations;
    final colors = SkyColors.of(context);
    final limits = ref.watch(aiLimitsProvider);
    final talks = activity.machine.talks;
    final level = limits.levelOf(activity.most);
    final isAlert = level != AiLevel.calm;
    final risk = activity.risk;
    final edge = isAlert
        ? aiLevelTone(context, level)
        : aiRiskTone(context, risk);
    final counts = [
      for (final vendor in AiVendor.values)
        if (talks[vendor]?.talks case final count? when count > 0)
          _Count(
            icon: AiVendorIcon(
              vendor,
              size: vendor == AiVendor.antigravity ? 28 : 32,
            ),
            value: count,
            label: aiVendorName(vendor),
            color: switch (limits.levelOf(count)) {
              AiLevel.calm => colors.ink,
              final level => aiLevelTone(context, level),
            },
          ),
    ];
    final callsTone = aiRiskTone(context, risk) ?? colors.inkMuted;
    final calls = activity.calls;
    return Tooltip(
      message: l.aiTalks,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        child: SizedBox(
          height: _height,
          child: PressSurface(
            fill: colors.paper.withValues(alpha: 0.85),
            shape: AppShape.full,
            look: PressLook.tint,
            side: edge == null
                ? BorderSide(color: colors.cardEdge)
                : BorderSide(color: edge, width: 2),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            onPressed: () => unawaited(
              BaseNavigator.push<void>(context, const AiActivityView()),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                if (isAlert)
                  Semantics(
                    label: aiLevelName(l, level),
                    child: GlyphIcon(AppGlyphs.warning, size: 20, color: edge),
                  ),
                if (counts.isEmpty)
                  _Count(
                    icon: GlyphIcon(
                      AppGlyphs.sparkle,
                      size: 20,
                      color: colors.inkMuted,
                    ),
                    value: 0,
                    label: l.aiTalks,
                    color: colors.inkMuted,
                  )
                else
                  ...counts,
                if (calls > 0) ...[
                  ColoredBox(
                    color: colors.inkMuted.withValues(alpha: 0.25),
                    child: const SizedBox(width: 1, height: 20),
                  ),
                  _Count(
                    icon: GlyphIcon(AppGlyphs.sync, size: 20, color: callsTone),
                    value: calls,
                    label: l.aiBehind,
                    color: callsTone,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  final Widget icon;
  final int value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 4,
    children: [
      icon,
      Text(
        '$value',
        semanticsLabel: '$label $value',
        style: AppTextStyle.headline.of(context).copyWith(color: color),
      ),
    ],
  );
}
