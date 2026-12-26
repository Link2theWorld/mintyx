import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/models/usage.dart';
import 'package:fl_clash/providers/usage.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';

import 'chart.dart';
import 'marks.dart';

String usageDimensionLabel(AppLocalizations l, UsageDimension dimension) =>
    switch (dimension) {
      UsageDimension.app => l.usageSoftware,
      UsageDimension.server => l.usageServers,
      UsageDimension.site => l.usageSites,
    };

/// What used the most, of one kind, each a tap away from being looked at alone.
class UsageListCard extends StatefulWidget {
  const UsageListCard({
    super.key,
    required this.dimension,
    required this.lines,
    required this.onPicked,
  });

  static const _few = 6;

  final UsageDimension dimension;
  final UsageLines lines;
  final ValueChanged<UsageLine> onPicked;

  @override
  State<UsageListCard> createState() => _UsageListCardState();
}

class _UsageListCardState extends State<UsageListCard> {
  var _showsAll = false;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final colors = SkyColors.of(context);
    final (:lines, :isCut) = widget.lines;
    final shown = _showsAll ? lines : lines.take(UsageListCard._few);
    final most = lines.fold(
      1,
      (most, line) => line.bytes.total > most ? line.bytes.total : most,
    );
    return SkyCard(
      padding: const EdgeInsets.fromLTRB(10, 16, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            child: Semantics(
              header: true,
              child: Text(
                usageDimensionLabel(l, widget.dimension),
                style: AppTextStyle.headline
                    .of(context)
                    .copyWith(color: colors.ink),
              ),
            ),
          ),
          for (final line in shown)
            _LineRow(
              dimension: widget.dimension,
              line: line,
              share: line.bytes.total / most,
              onPressed: () => widget.onPicked(line),
            ),
          if (lines.length > UsageListCard._few)
            _MoreRow(
              label: _showsAll
                  ? l.showLess
                  : isCut
                  ? l.usageTop(lines.length)
                  : l.usageAll(lines.length),
              onPressed: () => setState(() => _showsAll = !_showsAll),
            ),
        ],
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({
    required this.dimension,
    required this.line,
    required this.share,
    required this.onPressed,
  });

  final UsageDimension dimension;
  final UsageLine line;
  final double share;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final colors = SkyColors.of(context);
    final name = usageNameOf(l, dimension, line.name);
    final total = line.bytes.total.traffic.show;
    return Tooltip(
      message: '$name\n${usageWays(l, line.bytes)}',
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: '$name $total',
        excludeSemantics: true,
        child: PressSurface(
          fill: colors.card.withValues(alpha: 0),
          shape: AppShape.md,
          look: PressLook.tint,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          onPressed: onPressed,
          child: Row(
            spacing: 12,
            children: [
              UsageMark(
                dimension: dimension,
                name: line.name,
                path: line.path,
                size: 32,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 6,
                  children: [
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.subheadline
                                .of(context)
                                .copyWith(color: colors.ink),
                          ),
                        ),
                        Text(
                          total,
                          maxLines: 1,
                          style: AppTextStyle.subheadline
                              .of(context)
                              .toTabular
                              .copyWith(color: colors.inkMuted),
                        ),
                      ],
                    ),
                    _Share(share),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Share extends StatelessWidget {
  const _Share(this.share);

  static const _height = 4.0;

  final double share;

  @override
  Widget build(BuildContext context) {
    final colors = SkyColors.of(context);
    return DecoratedBox(
      decoration: ShapeDecoration(color: colors.well, shape: AppShape.full),
      child: SizedBox(
        height: _height,
        child: FractionallySizedBox(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: share.clamp(0.012, 1),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: colors.accent,
              shape: AppShape.full,
            ),
          ),
        ),
      ),
    );
  }
}

class _MoreRow extends StatelessWidget {
  const _MoreRow({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = SkyColors.of(context);
    return Semantics(
      button: true,
      child: SizedBox(
        height: 40,
        child: PressSurface(
          fill: colors.card.withValues(alpha: 0),
          shape: AppShape.md,
          look: PressLook.tint,
          onPressed: onPressed,
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              style: AppTextStyle.subheadline
                  .of(context)
                  .copyWith(color: colors.accent),
            ),
          ),
        ),
      ),
    );
  }
}
