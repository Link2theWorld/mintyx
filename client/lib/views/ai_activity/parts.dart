import 'dart:io';
import 'dart:math' as math;

import 'package:fl_clash/common/ai_away.dart';
import 'package:fl_clash/common/ai_callers.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/providers/ai_activity.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/desktop/app_icon.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

String aiVendorName(AiVendor vendor) => switch (vendor) {
  AiVendor.claude => 'Claude',
  AiVendor.codex => 'Codex',
  AiVendor.antigravity => 'Antigravity',
};

String aiLevelName(AppLocalizations l, AiLevel level) => switch (level) {
  AiLevel.calm => l.aiLevelCalm,
  AiLevel.busy => l.aiLevelBusy,
  AiLevel.danger => l.aiLevelDanger,
};

Color aiLevelTone(BuildContext context, AiLevel level) => switch (level) {
  AiLevel.calm => context.colorScheme.success,
  AiLevel.busy => context.colorScheme.warning,
  AiLevel.danger => SkyColors.of(context).danger,
};

Color? aiRiskTone(BuildContext context, AiRisk risk) => switch (risk) {
  AiRisk.none => null,
  AiRisk.caution => context.colorScheme.warning,
  AiRisk.danger => SkyColors.of(context).danger,
};

class AiVendorIcon extends StatelessWidget {
  const AiVendorIcon(this.vendor, {super.key, required this.size});

  final AiVendor vendor;
  final double size;

  /// Google's program carries its own icon; the app ships none of it.
  static final _antigravity = system.isWindows
      ? '${Platform.environment['LOCALAPPDATA']}'
            r'\Programs\Antigravity\Antigravity.exe'
      : '/Applications/Antigravity.app/Contents/MacOS/Antigravity';

  @override
  Widget build(BuildContext context) => switch (vendor) {
    AiVendor.claude => PanelAppIcon(art: PanelIconArt.claude, size: size),
    AiVendor.codex => PanelAppIcon(art: PanelIconArt.chatgpt, size: size),
    AiVendor.antigravity => OwnPackageIcon(
      packageName: _antigravity,
      size: size,
      builder: (context, icon) => SizedBox.square(
        dimension: size,
        child:
            icon ??
            Center(
              child: SvgPicture.asset(
                'assets/images/services/gemini.svg',
                width: size * 0.7,
                height: size * 0.7,
                excludeFromSemantics: true,
                theme: SvgTheme(currentColor: SkyColors.of(context).ink),
              ),
            ),
      ),
    ),
  };
}

/// One arc for each conversation, colored by the level it takes it to.
class _SlotsPainter extends CustomPainter {
  const _SlotsPainter({
    required this.count,
    required this.limits,
    required this.track,
    required this.tones,
  });

  static const _stroke = 8.0;

  /// Past this the arcs would be dots.
  static const _mostSlots = 24;

  final int count;
  final AiLimits limits;
  final Color track;
  final List<Color> tones;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = (Offset.zero & size).deflate(_stroke / 2);
    final slots = math.min(_mostSlots, math.max(count, limits.busy));
    final step = 2 * math.pi / slots;
    // The round caps reach half a stroke past each end.
    final gap = math.min(step * 0.7, _stroke * 1.45 / (bounds.width / 2));
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < slots; i++) {
      canvas.drawArc(
        bounds,
        -math.pi / 2 + i * step + gap / 2,
        step - gap,
        false,
        pen..color = i < count ? tones[limits.levelOf(i + 1).index] : track,
      );
    }
  }

  @override
  bool shouldRepaint(_SlotsPainter oldDelegate) =>
      oldDelegate.count != count ||
      oldDelegate.limits != limits ||
      oldDelegate.track != track ||
      oldDelegate.tones != tones;
}

class AiVendorCard extends StatelessWidget {
  const AiVendorCard({
    super.key,
    required this.vendor,
    required this.talks,
    required this.subtasks,
    required this.limits,
  });

  final AiVendor vendor;
  final int talks;
  final int subtasks;
  final AiLimits limits;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final colors = SkyColors.of(context);
    final level = limits.levelOf(talks);
    final tone = aiLevelTone(context, level);
    final isCalm = level == AiLevel.calm;
    return SkyCard(
      child: Row(
        spacing: 18,
        children: [
          SizedBox.square(
            dimension: 104,
            child: CustomPaint(
              painter: _SlotsPainter(
                count: talks,
                limits: limits,
                track: colors.inkMuted.withValues(alpha: 0.18),
                tones: [
                  for (final level in AiLevel.values)
                    aiLevelTone(context, level),
                ],
              ),
              child: Center(
                child: AiVendorIcon(
                  vendor,
                  size: vendor == AiVendor.antigravity ? 64 : 68,
                ),
              ),
            ),
          ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  aiVendorName(vendor),
                  maxLines: 1,
                  style: AppTextStyle.subheadline
                      .of(context)
                      .copyWith(color: colors.inkMuted),
                ),
                Text(
                  l.aiTalkCount(talks),
                  maxLines: 1,
                  style: AppTextStyle.custom(
                    context,
                    size: 30,
                    leading: 38,
                    weight: FontWeight.w700,
                  ).copyWith(color: isCalm ? colors.ink : tone),
                ),
                Wrap(
                  spacing: 14,
                  runSpacing: 2,
                  children: [
                    _Mark(
                      glyph: isCalm ? AppGlyphs.check : AppGlyphs.warning,
                      text: aiLevelName(l, level),
                      color: tone,
                      emphasized: true,
                    ),
                    if (subtasks > 0)
                      _Mark(
                        glyph: AppGlyphs.split,
                        text: l.aiSubtasks(subtasks),
                        color: colors.inkMuted,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark({
    required this.glyph,
    required this.text,
    required this.color,
    this.emphasized = false,
  });

  final Glyph glyph;
  final String text;
  final Color color;
  final bool emphasized;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 5,
    children: [
      GlyphIcon(glyph, size: 16, color: color),
      Flexible(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.footnote
              .of(context, emphasized: emphasized)
              .copyWith(color: color),
        ),
      ),
    ],
  );
}

/// What the three colors stand for.
class AiScale extends StatelessWidget {
  const AiScale({super.key, required this.limits, required this.onAdjust});

  final AiLimits limits;
  final VoidCallback onAdjust;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final colors = SkyColors.of(context);
    final AiLimits(:calm, :busy) = limits;
    String range(int from, int to) =>
        from == to ? l.aiTalkCount(to) : l.aiTalkRange(from, to);
    Widget zone(AiLevel level, String count) {
      final tone = aiLevelTone(context, level);
      return Expanded(
        child: Column(
          spacing: 8,
          children: [
            DecoratedBox(
              decoration: ShapeDecoration(color: tone, shape: AppShape.full),
              child: const SizedBox(height: 8, width: double.infinity),
            ),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$count  ',
                    style: AppTextStyle.headline
                        .of(context)
                        .copyWith(color: colors.ink),
                  ),
                  TextSpan(
                    text: aiLevelName(l, level),
                    style: AppTextStyle.footnote
                        .of(context, emphasized: true)
                        .copyWith(color: tone),
                  ),
                ],
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return SkyCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 16, 12),
      child: Row(
        spacing: 6,
        children: [
          zone(AiLevel.calm, range(1, calm)),
          zone(AiLevel.busy, range(calm + 1, busy)),
          zone(AiLevel.danger, l.aiTalksFrom(busy + 1)),
          const SizedBox(width: 6),
          SkyIconButton(
            glyph: AppGlyphs.sliders,
            label: l.aiLimits,
            onPressed: onAdjust,
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.glyph,
    required this.title,
    required this.vendor,
    required this.value,
  });

  final Glyph glyph;
  final String title;
  final AiVendor vendor;
  final String value;

  @override
  Widget build(BuildContext context) {
    final warning = context.colorScheme.warning;
    return SkyCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        children: [
          GlyphIcon(glyph, size: 22, color: warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: AppTextStyle.headline
                  .of(context)
                  .copyWith(color: SkyColors.of(context).ink),
            ),
          ),
          const SizedBox(width: 10),
          AiVendorIcon(vendor, size: 32),
          const SizedBox(width: 6),
          Text(
            value,
            semanticsLabel: '${aiVendorName(vendor)} $value',
            style: AppTextStyle.headline.of(context).copyWith(color: warning),
          ),
        ],
      ),
    );
  }
}

class AiAwayNotice extends StatelessWidget {
  const AiAwayNotice(this.away, {super.key});

  final AiAway away;

  @override
  Widget build(BuildContext context) => _Notice(
    glyph: AppGlyphs.eyeOff,
    title: context.appLocalizations.aiAwayWork,
    vendor: away.vendor,
    value: context.appLocalizations.aiHours(away.span.inHours),
  );
}

class AiLockedWorkNotice extends StatelessWidget {
  const AiLockedWorkNotice(this.locked, {super.key});

  final AiAway locked;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return _Notice(
      glyph: AppGlyphs.lock,
      title: l.aiLockedWork,
      vendor: locked.vendor,
      value: locked.span.inHours >= 1
          ? l.aiHours(locked.span.inHours)
          : l.aiMinutes(locked.span.inMinutes),
    );
  }
}

class AiRemoteSessionNotice extends StatelessWidget {
  const AiRemoteSessionNotice(this.vendor, {super.key});

  final AiVendor vendor;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return _Notice(
      glyph: AppGlyphs.openExternal,
      title: l.aiRemoteSessionWork,
      vendor: vendor,
      value: l.fingerprintRemoteSession,
    );
  }
}

class AiAccountsNotice extends StatelessWidget {
  const AiAccountsNotice({
    super.key,
    required this.vendor,
    required this.count,
  });

  final AiVendor vendor;
  final int count;

  @override
  Widget build(BuildContext context) => _Notice(
    glyph: AppGlyphs.account,
    title: context.appLocalizations.aiManyAccounts,
    vendor: vendor,
    value: context.appLocalizations.aiAccountCount(count),
  );
}

class AiCallerCard extends StatelessWidget {
  const AiCallerCard(this.caller, {super.key});

  static const _iconSize = 40.0;

  final AiCaller caller;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final colors = SkyColors.of(context);
    final risk = caller.risk;
    final tone = aiRiskTone(context, risk);
    final isDanger = risk == AiRisk.danger;
    final (glyph, what) = switch (caller.kind) {
      AiCallKind.relay => (AppGlyphs.warning, l.aiCallRelay),
      AiCallKind.quota => (AppGlyphs.speed, l.aiCallQuota),
      AiCallKind.coding => (AppGlyphs.terminal, l.aiCallCoding),
      AiCallKind.script => (AppGlyphs.code, l.aiCallScript),
      AiCallKind.other => (AppGlyphs.appsList, l.aiCallOther),
    };
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: ShapeDecoration(
        shape: AppShape.all(SkyCard.radius).copyWith(
          side: isDanger ? BorderSide(color: tone!, width: 2) : BorderSide.none,
        ),
      ),
      child: SkyCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Row(
              spacing: 8,
              children: [
                OwnPackageIcon(
                  packageName: caller.path,
                  size: _iconSize,
                  builder: (_, icon) =>
                      icon ??
                      PanelAppIcon(monogram: caller.name, size: _iconSize),
                ),
                Expanded(
                  child: Text(
                    caller.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.headline
                        .of(context)
                        .copyWith(color: colors.ink),
                  ),
                ),
                Text(
                  l.aiCallCount(caller.times),
                  maxLines: 1,
                  style: AppTextStyle.title3
                      .of(context, emphasized: true)
                      .copyWith(color: tone ?? colors.ink),
                ),
              ],
            ),
            Row(
              spacing: 8,
              children: [
                GlyphIcon(glyph, size: 18, color: tone ?? colors.inkMuted),
                Expanded(
                  child: Text(
                    what,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.footnote
                        .of(context, emphasized: isDanger)
                        .copyWith(color: tone ?? colors.ink),
                  ),
                ),
                for (final vendor in AiVendor.values)
                  if (caller.vendors.contains(vendor))
                    Semantics(
                      label: aiVendorName(vendor),
                      child: AiVendorIcon(vendor, size: 24),
                    ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
