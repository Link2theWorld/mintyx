import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/models/usage.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

const _plotHeight = 168.0;
const _axisWidth = 58.0;
const _mostLines = 4;

/// The names of days and months are not loaded by the localizations in use.
final _loadDates = initializeDateFormatting();

DateFormat _dates(DateFormat Function() format) {
  _loadDates;
  return format();
}

/// What [range] covers, or its bar alone, in words.
String usageSpanLabel(UsageRange range, int? bar) {
  String day(DateTime date) => _dates(DateFormat.MMMd).format(date);
  if (bar == null) {
    return switch (range.period) {
      UsagePeriod.day => _dates(DateFormat.yMMMEd).format(range.first),
      UsagePeriod.week => '${day(range.first)} – ${day(range.last)}',
      UsagePeriod.month => _dates(DateFormat.yMMMM).format(range.first),
      UsagePeriod.year => _dates(DateFormat.y).format(range.first),
    };
  }
  final start = range.startOf(bar);
  return switch (range.period) {
    UsagePeriod.day => '${day(start)} ${_hourOf(bar)} – ${_hourOf(bar + 1)}',
    UsagePeriod.week ||
    UsagePeriod.month => _dates(DateFormat.MMMEd).format(start),
    UsagePeriod.year => _dates(DateFormat.yMMMM).format(start),
  };
}

String _hourOf(int hour) => '$hour:00';

/// The smallest step that reaches [most] in [_mostLines] or fewer. Doubling
/// keeps the labels round, as a unit is 1024 of the one below.
@visibleForTesting
int usageStepOf(int most) {
  var step = 1;
  while (step * _mostLines < most) {
    step *= 2;
  }
  return step;
}

/// Both ways of [bytes], as a tooltip adds them to a total.
String usageWays(AppLocalizations l, UsageBytes bytes) =>
    '${l.download} ${bytes.down.traffic.show}\n'
    '${l.upload} ${bytes.up.traffic.show}';

/// What was used hour by hour, day by day or month by month.
class UsageChart extends StatelessWidget {
  const UsageChart({
    super.key,
    required this.range,
    required this.bars,
    required this.selected,
    required this.onSelected,
  });

  static const _grow = Duration(milliseconds: 320);

  final UsageRange range;
  final List<UsageBytes> bars;
  final int? selected;
  final ValueChanged<int?> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = SkyColors.of(context);
    final most = bars.fold(0, (most, bar) => math.max(most, bar.total));
    final step = usageStepOf(most);
    final lines = math.max(1, (most / step).ceil());
    final style = AppTextStyle.caption2
        .of(context)
        .toTabular
        .copyWith(color: colors.inkMuted);
    final lineHeight = MediaQuery.textScalerOf(context).scale(13);
    final now = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        SizedBox(
          height: _plotHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: _axisWidth,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (most > 0)
                      for (var line = 1; line <= lines; line++)
                        PositionedDirectional(
                          end: 8,
                          top:
                              _plotHeight * (1 - line / lines) - lineHeight / 2,
                          child: Text(
                            (step * line).traffic.show,
                            maxLines: 1,
                            style: style,
                          ),
                        ),
                  ],
                ),
              ),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RepaintBoundary(
                      child: TweenAnimationBuilder<List<double>>(
                        tween: _HeightsTween([
                          for (final bar in bars) bar.total / (step * lines),
                        ]),
                        duration: context.motionDuration(_grow),
                        curve: Curves.easeOutCubic,
                        builder: (context, heights, _) => CustomPaint(
                          painter: _BarsPainter(
                            heights: heights,
                            lines: most > 0 ? lines : 0,
                            selected: selected,
                            accent: colors.accent,
                            rule: colors.inkMuted,
                          ),
                        ),
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (index, bar) in bars.indexed)
                          Expanded(
                            child: range.startOf(index).isAfter(now)
                                ? const SizedBox.expand()
                                : _BarTarget(
                                    label: usageSpanLabel(range, index),
                                    bytes: bar,
                                    selected: index == selected,
                                    onPressed: bar.total == 0
                                        ? null
                                        : () => onSelected(
                                            index == selected ? null : index,
                                          ),
                                  ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: _axisWidth),
            child: SizedBox(
              height: lineHeight,
              child: Row(
                children: [
                  for (var index = 0; index < bars.length; index++)
                    Expanded(
                      child: OverflowBox(
                        minWidth: 0,
                        maxWidth: double.infinity,
                        child: Text(_tickOf(index), maxLines: 1, style: style),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _tickOf(int bar) {
    final start = range.startOf(bar);
    return switch (range.period) {
      UsagePeriod.day => bar % 6 == 0 ? _hourOf(bar) : '',
      UsagePeriod.week => _dates(DateFormat.E).format(start),
      UsagePeriod.month =>
        start.day == 1 || start.day % 5 == 0 ? '${start.day}' : '',
      UsagePeriod.year => _dates(DateFormat.LLL).format(start),
    };
  }
}

class _BarTarget extends StatelessWidget {
  const _BarTarget({
    required this.label,
    required this.bytes,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final UsageBytes bytes;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final total = bytes.total.traffic.show;
    return Tooltip(
      message: [
        '$label  $total',
        if (bytes.total > 0) usageWays(context.appLocalizations, bytes),
      ].join('\n'),
      excludeFromSemantics: true,
      child: Semantics(
        button: onPressed != null,
        selected: selected,
        label: '$label $total',
        onTap: onPressed,
        child: MouseRegion(
          cursor: onPressed == null
              ? MouseCursor.defer
              : SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: onPressed,
          ),
        ),
      ),
    );
  }
}

class _HeightsTween extends Tween<List<double>> {
  _HeightsTween(List<double> end) : super(end: end);

  @override
  List<double> lerp(double t) {
    final end = this.end!;
    final begin = this.begin;
    final from = begin != null && begin.length == end.length ? begin : null;
    return [
      for (final (index, height) in end.indexed)
        lerpDouble(from?[index] ?? 0, height, t)!,
    ];
  }
}

class _BarsPainter extends CustomPainter {
  const _BarsPainter({
    required this.heights,
    required this.lines,
    required this.selected,
    required this.accent,
    required this.rule,
  });

  static const _widest = 40.0;
  static const _corner = Radius.circular(AppCorner.xs);

  /// Any use at all is seen beside a day that used far more.
  static const _lowest = 2.0;

  final List<double> heights;
  final int lines;
  final int? selected;
  final Color accent;
  final Color rule;

  @override
  void paint(Canvas canvas, Size size) {
    for (var line = 0; line <= lines; line++) {
      final y = lines == 0 ? size.height : size.height * (1 - line / lines);
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()..color = rule.withValues(alpha: line == 0 ? 0.35 : 0.13),
      );
    }
    final cell = size.width / heights.length;
    final width = math.min(_widest, cell * 0.72);
    for (final (index, height) in heights.indexed) {
      if (height <= 0) continue;
      final left = cell * index + (cell - width) / 2;
      final faded = selected != null && selected != index;
      canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndCorners(
          Rect.fromLTRB(
            left,
            size.height - math.max(_lowest, size.height * height),
            left + width,
            size.height,
          ),
          topLeft: _corner,
          topRight: _corner,
        ),
        Paint()..color = faded ? accent.withValues(alpha: 0.35) : accent,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter oldDelegate) =>
      !listEquals(oldDelegate.heights, heights) ||
      oldDelegate.lines != lines ||
      oldDelegate.selected != selected ||
      oldDelegate.accent != accent ||
      oldDelegate.rule != rule;
}
