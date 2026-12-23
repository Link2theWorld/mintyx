import 'dart:math' as math;

import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

const _gap = 2.0;

/// Steps of one hue, in an order that keeps neighbours far apart.
const _seriesStrengths = [1.0, 0.45, 0.72, 0.25];

/// The color of series [index] in a chart on a card.
Color panelSeriesColor(BuildContext context, int index) {
  final colorScheme = context.colorScheme;
  return Color.alphaBlend(
    colorScheme.primary.withValues(
      alpha: _seriesStrengths[index % _seriesStrengths.length],
    ),
    SurfaceLevel.card.colorOf(colorScheme),
  );
}

/// How full something is, from 0 to 1, with the reading inside the ring.
class PanelRing extends StatelessWidget {
  const PanelRing({
    super.key,
    required this.share,
    required this.value,
    this.label,
    this.color,
    this.size = 104,
  });

  final double share;
  final String value;
  final String? label;

  /// The level color of a reading past its line; see [PanelTone.ofLoad].
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final label = this.label;
    return MergeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: share.clamp(0.0, 1.0)),
          duration: context.motionDuration(commonDuration),
          curve: Easing.standard,
          builder: (_, share, child) => CustomPaint(
            painter: _RingPainter(
              track: SurfaceLevel.inset.colorOf(colorScheme),
              arcs: [(share, color ?? colorScheme.primary)],
              whole: false,
            ),
            child: child,
          ),
          child: _RingText(size: size, value: value, label: label),
        ),
      ),
    );
  }
}

class _RingText extends StatelessWidget {
  const _RingText({required this.size, required this.value, this.label});

  final double size;
  final String value;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final label = this.label;
    return Center(
      child: SizedBox(
        width: size * 0.66,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: DashboardText.figure(
                  context,
                  size >= 100 ? AppTextStyle.title3 : AppTextStyle.headline,
                ),
              ),
            ),
            if (label != null)
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: DashboardText.label(context),
              ),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.track,
    required this.arcs,
    required this.whole,
  });

  final Color track;

  /// Each a share of the ring, laid end to end from the top.
  final List<(double, Color)> arcs;

  /// Parts of a whole keep gaps between them; a reading has round ends.
  final bool whole;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.shortestSide * 0.09;
    final bounds = (Offset.zero & size).deflate(stroke / 2);
    final radius = bounds.width / 2;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    final shown = [
      for (final arc in arcs)
        if (arc.$1 > 0) arc,
    ];
    if (!whole || shown.isEmpty) {
      canvas.drawOval(bounds, pen);
    }
    final space = whole && shown.length > 1 ? _gap / radius : 0.0;
    var start = -math.pi / 2;
    for (final (share, color) in shown) {
      final sweep = 2 * math.pi * share;
      canvas.drawArc(
        bounds,
        start + space / 2,
        math.max(sweep - space, 0.01),
        false,
        pen
          ..color = color
          ..strokeCap = whole ? StrokeCap.butt : StrokeCap.round,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.track != track ||
      oldDelegate.whole != whole ||
      !listEquals(oldDelegate.arcs, arcs);
}

/// One part of a [PanelDonut]; [text] is its [value] as the list shows it.
typedef PanelShare = ({String label, num value, String text});

/// Parts of a whole as a ring, each named and read out beside it.
class PanelDonut extends StatelessWidget {
  const PanelDonut({
    super.key,
    required this.shares,
    required this.total,
    this.label,
    this.size = 132,
  });

  final List<PanelShare> shares;

  /// The whole, as the middle of the ring shows it.
  final String total;
  final String? label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final sum = shares.fold<num>(0, (sum, share) => sum + share.value);
    final ring = SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _RingPainter(
          track: SurfaceLevel.inset.colorOf(context.colorScheme),
          arcs: [
            for (final (index, share) in shares.indexed)
              (
                sum == 0 ? 0 : share.value / sum,
                panelSeriesColor(context, index),
              ),
          ],
          whole: true,
        ),
        child: _RingText(size: size, value: total, label: label),
      ),
    );
    final list = Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        for (final (index, share) in shares.indexed)
          MergeSemantics(
            child: Row(
              spacing: 8,
              children: [
                _SeriesMark(color: panelSeriesColor(context, index)),
                Expanded(
                  child: Text(
                    share.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.subheadline.of(context),
                  ),
                ),
                Text(
                  share.text,
                  style: AppTextStyle.footnote
                      .of(context, emphasized: true)
                      .toTabular,
                ),
              ],
            ),
          ),
      ],
    );
    return WidthBuilder(
      builder: (_, width) => width < size + 200
          ? Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 16,
              children: [ring, list],
            )
          : Row(
              spacing: 24,
              children: [
                ring,
                Expanded(child: list),
              ],
            ),
    );
  }
}

class _SeriesMark extends StatelessWidget {
  const _SeriesMark({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 10,
      child: DecoratedBox(
        decoration: ShapeDecoration(color: color, shape: AppShape.xs),
      ),
    );
  }
}

/// One bar of a [PanelBarChart], its [values] stacked in the series' order.
@immutable
class PanelBar {
  const PanelBar({required this.label, required this.values, this.title});

  /// Under the bar, where there is room for it.
  final String label;
  final List<num> values;

  /// Names the bar in full where it is read out; [label] if null.
  final String? title;

  num get total => values.fold(0, (sum, value) => sum + value);

  @override
  bool operator ==(Object other) =>
      other is PanelBar &&
      other.label == label &&
      other.title == title &&
      listEquals(other.values, values);

  @override
  int get hashCode => Object.hash(label, title, Object.hashAll(values));
}

/// Amounts by hour, day or month, oldest first. Pointing at a bar, or
/// touching it, reads it out.
class PanelBarChart extends StatefulWidget {
  const PanelBarChart({
    super.key,
    required this.bars,
    this.series = const [],
    required this.format,
    this.base = 1000,
    this.height = 200,
  });

  final List<PanelBar> bars;

  /// Names the values of every bar; needed from two of them on.
  final List<String> series;
  final String Function(num value) format;

  /// What [format] steps its units by, so the scale lands on round numbers:
  /// 1024 for bytes.
  final int base;
  final double height;

  @override
  State<PanelBarChart> createState() => _PanelBarChartState();
}

class _PanelBarChartState extends State<PanelBarChart> {
  int? _picked;

  @override
  void didUpdateWidget(PanelBarChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bars.length != widget.bars.length) {
      _picked = null;
    }
  }

  void _pick(int? index) {
    if (index != _picked) {
      setState(() => _picked = index);
    }
  }

  Widget _callout(PanelBar bar) {
    final series = widget.series;
    final style = AppTextStyle.footnote.of(context, emphasized: true).toTabular;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: SurfaceLevel.floatingOf(
          context.colorScheme,
        ).colorOf(context.colorScheme),
        shape: AppShape.all(12),
        shadows: DashboardShadows.e1(context),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Text(bar.title ?? bar.label, style: DashboardText.label(context)),
            if (series.length < 2)
              Text(widget.format(bar.total), style: style)
            else
              for (final (index, name) in series.indexed)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    _SeriesMark(color: panelSeriesColor(context, index)),
                    Text(name, style: AppTextStyle.footnote.of(context)),
                    Text(
                      widget.format(bar.values.elementAtOrNull(index) ?? 0),
                      style: style,
                    ),
                  ],
                ),
          ],
        ),
      ),
    );
  }

  String _spoken(PanelBar bar) => [
    bar.title ?? bar.label,
    if (widget.series.length < 2)
      widget.format(bar.total)
    else
      for (final (index, name) in widget.series.indexed)
        '$name ${widget.format(bar.values.elementAtOrNull(index) ?? 0)}',
  ].join(', ');

  Widget _plot(double width) {
    final bars = widget.bars;
    final style = DashboardText.label(context);
    final scaler = MediaQuery.textScalerOf(context);
    final layout = _BarLayout(
      bars: bars,
      size: Size(width, widget.height),
      format: widget.format,
      base: widget.base,
      style: style,
      scaler: scaler,
      direction: Directionality.of(context),
    );
    final picked = _picked;
    final plot = layout.plot;
    return MouseRegion(
      onHover: (event) => _pick(layout.barAt(event.localPosition.dx)),
      onExit: (_) => _pick(null),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTapDown: (details) => _pick(layout.barAt(details.localPosition.dx)),
        onHorizontalDragUpdate: (details) =>
            _pick(layout.barAt(details.localPosition.dx)),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            CustomPaint(
              size: Size(width, widget.height),
              painter: _BarsPainter(
                layout: layout,
                picked: picked,
                colors: [
                  for (var index = 0; index < _seriesStrengths.length; index++)
                    panelSeriesColor(context, index),
                ],
                grid: context.colorScheme.outlineVariant.withValues(alpha: 0.5),
                band: SurfaceLevel.inset
                    .colorOf(context.colorScheme)
                    .withValues(alpha: 0.6),
              ),
            ),
            Positioned.fromRect(
              rect: plot,
              child: Row(
                children: [
                  for (final bar in bars)
                    Expanded(
                      child: Semantics(
                        label: _spoken(bar),
                        child: const SizedBox.expand(),
                      ),
                    ),
                ],
              ),
            ),
            if (picked != null && picked < bars.length)
              Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: CustomSingleChildLayout(
                      delegate: _BesideBar(
                        left: layout.slotLeft(picked),
                        right: layout.slotLeft(picked + 1),
                      ),
                      child: _callout(bars[picked]),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final series = widget.series;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        if (series.length > 1)
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              for (final (index, name) in series.indexed)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    _SeriesMark(color: panelSeriesColor(context, index)),
                    Text(name, style: DashboardText.label(context)),
                  ],
                ),
            ],
          ),
        WidthBuilder(builder: (_, width) => _plot(width)),
      ],
    );
  }
}

/// Beside the bar at the plot's top, where it covers none of it.
class _BesideBar extends SingleChildLayoutDelegate {
  const _BesideBar({required this.left, required this.right});

  static const _space = 6.0;

  final double left;
  final double right;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final after = right + _space;
    if (after + childSize.width <= size.width) {
      return Offset(after, 0);
    }
    return Offset(math.max(0, left - _space - childSize.width), 0);
  }

  @override
  bool shouldRelayout(_BesideBar oldDelegate) =>
      oldDelegate.left != left || oldDelegate.right != right;
}

/// A round step that takes at most four of them to pass [peak].
double _stepFor(num peak, int base, {required bool whole}) {
  if (peak <= 0) {
    return 1;
  }
  final rough = peak / 4;
  var unit = 1.0;
  while (rough >= unit * base) {
    unit *= base;
  }
  final scaled = rough / unit;
  final magnitude = math
      .pow(10, (math.log(scaled) / math.ln10).floor())
      .toDouble();
  final wholeUnits = whole && unit == 1;
  final step = [
    for (final step in const [1.0, 2.0, 2.5, 5.0, 10.0])
      if (step * magnitude >= scaled &&
          (!wholeUnits || (step * magnitude) % 1 == 0))
        step * magnitude,
  ].firstOrNull;
  return (step ?? 1) * unit;
}

class _BarLayout {
  factory _BarLayout({
    required List<PanelBar> bars,
    required Size size,
    required String Function(num value) format,
    required int base,
    required TextStyle style,
    required TextScaler scaler,
    required TextDirection direction,
  }) {
    TextPainter text(String text) => TextPainter(
      text: TextSpan(text: text, style: style),
      textScaler: scaler,
      textDirection: direction,
      maxLines: 1,
    )..layout();
    final peak = bars.fold<num>(0, (peak, bar) => math.max(peak, bar.total));
    final step = _stepFor(
      peak,
      base,
      whole: bars.every((bar) => bar.values.every((value) => value is int)),
    );
    final steps = math.max(1, (peak / step).ceil());
    final ticks = [
      for (var index = 0; index <= steps; index++) text(format(step * index)),
    ];
    final labels = [for (final bar in bars) text(bar.label)];
    double widest(List<TextPainter> texts) =>
        texts.fold(0, (widest, text) => math.max(widest, text.width));
    final line = ticks.first.height;
    return _BarLayout._(
      bars: bars,
      plot: Rect.fromLTRB(
        0,
        line / 2,
        math.max(1, size.width - widest(ticks) - 8),
        math.max(line, size.height - line - 6),
      ),
      top: step * steps,
      ticks: ticks,
      labels: labels,
      widestLabel: widest(labels),
    );
  }

  const _BarLayout._({
    required this.bars,
    required this.plot,
    required this.top,
    required this.ticks,
    required this.labels,
    required this.widestLabel,
  });

  final List<PanelBar> bars;
  final Rect plot;
  final double top;
  final List<TextPainter> ticks;
  final List<TextPainter> labels;
  final double widestLabel;

  double get slot => plot.width / math.max(1, bars.length);

  double slotLeft(int index) => plot.left + slot * index;

  /// Every bar's label when they fit, else every second, third and so on,
  /// counted back from the newest.
  int get labelEvery => math.max(1, ((widestLabel + 10) / slot).ceil());

  int? barAt(double x) {
    if (bars.isEmpty || x < plot.left || x > plot.right) {
      return null;
    }
    return math.min(bars.length - 1, (x - plot.left) ~/ slot);
  }
}

class _BarsPainter extends CustomPainter {
  const _BarsPainter({
    required this.layout,
    required this.picked,
    required this.colors,
    required this.grid,
    required this.band,
  });

  static const _maxBar = 24.0;
  static const _corner = 4.0;

  final _BarLayout layout;
  final int? picked;
  final List<Color> colors;
  final Color grid;
  final Color band;

  @override
  void paint(Canvas canvas, Size size) {
    final _BarLayout(:plot, :slot, :top, :ticks, :labels, :bars) = layout;
    final rule = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final (index, tick) in ticks.indexed) {
      final y = plot.bottom - plot.height * index / (ticks.length - 1);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), rule);
      tick.paint(canvas, Offset(size.width - tick.width, y - tick.height / 2));
    }
    final picked = this.picked;
    if (picked != null && picked < bars.length) {
      canvas.drawRSuperellipse(
        RSuperellipse.fromLTRBR(
          layout.slotLeft(picked),
          plot.top,
          layout.slotLeft(picked + 1),
          plot.bottom,
          const Radius.circular(_corner),
        ),
        Paint()..color = band,
      );
    }
    final width = (slot * 0.64).clamp(1.0, _maxBar);
    for (final (index, bar) in bars.indexed) {
      final left = layout.slotLeft(index) + (slot - width) / 2;
      final last = bar.values.lastIndexWhere((value) => value > 0);
      var bottom = plot.bottom;
      for (final (series, value) in bar.values.indexed) {
        if (value <= 0) {
          continue;
        }
        final height = math.max(1.5, plot.height * value / top);
        final corner = series == last
            ? Radius.circular(math.min(_corner, math.min(width / 2, height)))
            : Radius.zero;
        final inset = series == last || height <= _gap * 2 ? 0.0 : _gap;
        canvas.drawRSuperellipse(
          RSuperellipse.fromRectAndCorners(
            Rect.fromLTRB(left, bottom - height + inset, left + width, bottom),
            topLeft: corner,
            topRight: corner,
          ),
          Paint()..color = colors[series % colors.length],
        );
        bottom -= height;
      }
    }
    final every = layout.labelEvery;
    for (final (index, label) in labels.indexed) {
      if ((labels.length - 1 - index) % every != 0) {
        continue;
      }
      final center = layout.slotLeft(index) + slot / 2;
      final left = math.max(
        0.0,
        math.min(center - label.width / 2, size.width - label.width),
      );
      label.paint(canvas, Offset(left, plot.bottom + 6));
    }
  }

  @override
  bool shouldRepaint(_BarsPainter oldDelegate) => true;
}
