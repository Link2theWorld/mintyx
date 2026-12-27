import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/common/ai_callers.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/providers/ai_activity.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'limits.dart';
import 'parts.dart';

const _gap = 12.0;
const _columnWidth = 1120.0;

/// Narrower than this a card no longer holds its line.
const _cardWidth = 280.0;

/// Conversations at work, vendor by vendor, and what other programs send
/// beside them.
class AiActivityView extends ConsumerWidget {
  const AiActivityView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final colors = SkyColors.of(context);
    final activity = ref.watch(aiActivityStateProvider);
    final limits = ref.watch(aiLimitsProvider);
    final talks = activity.machine.talks;
    final callers = activity.callers;
    // Nothing is seen of other programs until traffic goes through the core.
    final showsCallers = callers.isNotEmpty || ref.watch(isRunUpProvider);
    final notices = [
      if (activity.away case final away?) AiAwayNotice(away),
      if (activity.locked case final locked?) AiLockedWorkNotice(locked),
      if (activity.remoteSession case final vendor?)
        AiRemoteSessionNotice(vendor),
      if (activity.manyAccounts case final it?)
        AiAccountsNotice(vendor: it.vendor, count: it.count),
    ];
    return Stack(
      children: [
        const Positioned.fill(child: SkyBackdrop()),
        Scaffold(
          backgroundColor: colors.clear,
          title: l.aiTalks,
          body: WidthBuilder(
            builder: (context, width) {
              final side = math.max(20.0, (width - _columnWidth) / 2);
              final columns = ((width - side * 2 + _gap) ~/ (_cardWidth + _gap))
                  .clamp(1, 3);
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  side,
                  context.contentTopPadding,
                  side,
                  24 + context.bottomInset,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: _gap,
                  children: [
                    if (talks.isNotEmpty)
                      _Cards(
                        columns: columns,
                        children: [
                          for (final vendor in AiVendor.values)
                            if (talks[vendor] case final it?)
                              AiVendorCard(
                                vendor: vendor,
                                talks: it.talks,
                                subtasks: it.subtasks,
                                limits: limits,
                              ),
                        ],
                      ),
                    AiScale(
                      limits: limits,
                      onAdjust: () => unawaited(showAiLimits(context)),
                    ),
                    if (notices.isNotEmpty)
                      _Cards(columns: math.min(columns, 2), children: notices),
                    if (showsCallers)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(6, _gap, 6, 0),
                        child: Row(
                          spacing: 5,
                          children: [
                            Expanded(
                              child: Text(
                                l.aiBehind,
                                style: AppTextStyle.subheadline
                                    .of(context, emphasized: true)
                                    .copyWith(color: colors.ink),
                              ),
                            ),
                            GlyphIcon(
                              AppGlyphs.clock,
                              size: 16,
                              color: colors.inkMuted,
                            ),
                            Text(
                              l.aiBehindWindow,
                              style: AppTextStyle.footnote
                                  .of(context)
                                  .copyWith(color: colors.inkMuted),
                            ),
                          ],
                        ),
                      ),
                    if (showsCallers && callers.isEmpty)
                      SkyCard(
                        child: Row(
                          spacing: 10,
                          children: [
                            GlyphIcon(
                              AppGlyphs.check,
                              size: 20,
                              color: context.colorScheme.success,
                            ),
                            Expanded(
                              child: Text(
                                l.aiBehindNone,
                                style: AppTextStyle.callout
                                    .of(context)
                                    .copyWith(color: colors.ink),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      _Cards(
                        columns: columns,
                        keepsColumns: true,
                        children: [
                          for (final caller in callers)
                            AiCallerCard(caller, key: ValueKey(caller.name)),
                        ],
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Rows of equal cards, each row as tall as its tallest.
class _Cards extends StatelessWidget {
  const _Cards({
    required this.columns,
    this.keepsColumns = false,
    required this.children,
  });

  final int columns;

  /// Leaves the last row's gaps open instead of widening its cards.
  final bool keepsColumns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      spacing: _gap,
      children: [
        for (var start = 0; start < children.length; start += columns)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: _gap,
              children: [
                for (var i = start; i < start + columns; i++)
                  if (i < children.length)
                    Expanded(child: children[i])
                  else if (keepsColumns)
                    const Spacer(),
              ],
            ),
          ),
      ],
    );
  }
}
