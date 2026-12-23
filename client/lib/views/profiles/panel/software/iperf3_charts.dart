import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/profiles/panel/software/charts.dart';
import 'package:fl_clash/views/profiles/panel/software/iperf3_gauge.dart';
import 'package:fl_clash/views/profiles/panel/software/iperf3_tester.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

const _flowTime = Duration(milliseconds: 1400);
const _drawTime = Duration(milliseconds: 900);
const _flowDots = 4;

/// The two directions between two machines, each with its speed once known.
/// Dots run along the one under test, the way its data does.
class PanelSpeedLink extends StatefulWidget {
  const PanelSpeedLink({
    super.key,
    required this.record,
    required this.testing,
  });

  final PanelSpeedRecord? record;
  final PanelSpeedWay? testing;

  @override
  State<PanelSpeedLink> createState() => _PanelSpeedLinkState();
}

class _PanelSpeedLinkState extends State<PanelSpeedLink>
    with SingleTickerProviderStateMixin {
  late final _flow = AnimationController(vsync: this, duration: _flowTime);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateFlow();
  }

  @override
  void didUpdateWidget(PanelSpeedLink oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateFlow();
  }

  void _updateFlow() {
    final flows = widget.testing != null && !context.disableAnimations;
    if (flows && !_flow.isAnimating) {
      unawaited(_flow.repeat());
    } else if (!flows && _flow.isAnimating) {
      _flow.stop();
    }
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  Widget _reading(PanelSpeedWay way) {
    final l = context.appLocalizations;
    final result = widget.record?.of(way);
    final active = widget.testing == way;
    final muted = context.colorScheme.onSurfaceVariant;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        spacing: 5,
        children: [
          Text(
            way == PanelSpeedWay.down ? l.download : l.upload,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: active ? context.colorScheme.primary : muted),
          ),
          if (result != null)
            Text(
              panelSpeedLabel(result.bitsPerSecond),
              style: AppTextStyle.footnote
                  .of(context, emphasized: true)
                  .toTabular,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 3,
      children: [
        _reading(PanelSpeedWay.down),
        RepaintBoundary(
          child: CustomPaint(
            size: const Size(double.infinity, 22),
            painter: _LinkPainter(
              flow: _flow,
              testing: widget.testing,
              known: [
                for (final way in PanelSpeedWay.values)
                  widget.record?.of(way) != null,
              ],
              idle: context.colorScheme.outlineVariant,
              colors: [
                for (final way in PanelSpeedWay.values)
                  panelSeriesColor(context, way.index),
              ],
            ),
          ),
        ),
        _reading(PanelSpeedWay.up),
      ],
    );
  }
}

class _LinkPainter extends CustomPainter {
  _LinkPainter({
    required this.flow,
    required this.testing,
    required this.known,
    required this.idle,
    required this.colors,
  }) : super(repaint: flow);

  final Animation<double> flow;
  final PanelSpeedWay? testing;
  final List<bool> known;
  final Color idle;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    for (final way in PanelSpeedWay.values) {
      final y = way == PanelSpeedWay.down ? 5.0 : size.height - 5;
      final from = way == PanelSpeedWay.down ? size.width - 4 : 4.0;
      final to = way == PanelSpeedWay.down ? 4.0 : size.width - 4;
      final step = to > from ? 1 : -1;
      final color = colors[way.index];
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = known[way.index] ? color : idle;
      canvas
        ..drawLine(Offset(from, y), Offset(to, y), line)
        ..drawPath(
          Path()
            ..moveTo(to - step * 5, y - 4.5)
            ..lineTo(to, y)
            ..lineTo(to - step * 5, y + 4.5),
          line,
        );
      if (testing != way) {
        continue;
      }
      for (var dot = 0; dot < _flowDots; dot++) {
        final along = (flow.value + dot / _flowDots) % 1;
        canvas.drawCircle(
          Offset(from + (to - from - step * 8) * along, y),
          3.5,
          Paint()
            ..color = colors.first.withValues(
              alpha: math.sin(math.pi * along).clamp(0.0, 1.0),
            ),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_LinkPainter oldDelegate) =>
      oldDelegate.testing != testing ||
      oldDelegate.idle != idle ||
      !listEquals(oldDelegate.known, known) ||
      !listEquals(oldDelegate.colors, colors);
}

/// How the speed held up over each second of a test, both ways.
class PanelSpeedLines extends StatefulWidget {
  const PanelSpeedLines({super.key, required this.record});

  final PanelSpeedRecord record;

  @override
  State<PanelSpeedLines> createState() => _PanelSpeedLinesState();
}

class _PanelSpeedLinesState extends State<PanelSpeedLines>
    with SingleTickerProviderStateMixin {
  late final _drawn = AnimationController(vsync: this);
  late final _eased = CurvedAnimation(parent: _drawn, curve: Easing.standard);
  var _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _draw();
    }
  }

  @override
  void didUpdateWidget(PanelSpeedLines oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.record.at != widget.record.at) {
      _draw();
    }
  }

  void _draw() {
    _drawn.value = 0;
    unawaited(_drawn.animateTo(1, duration: context.motionDuration(_drawTime)));
  }

  @override
  void dispose() {
    _eased.dispose();
    _drawn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final record = widget.record;
    final colorScheme = context.colorScheme;
    final lines = [
      for (final way in PanelSpeedWay.values)
        [...?record.of(way)?.samples.map((sample) => sample.bitsPerSecond)],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Row(
          spacing: 16,
          children: [
            for (final (index, name) in [l.download, l.upload].indexed)
              if (lines[index].isNotEmpty)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    SizedBox.square(
                      dimension: 10,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: panelSeriesColor(context, index),
                          shape: AppShape.xs,
                        ),
                      ),
                    ),
                    Text(name, style: DashboardText.label(context)),
                  ],
                ),
          ],
        ),
        RepaintBoundary(
          child: CustomPaint(
            size: const Size(double.infinity, 150),
            painter: _LinesPainter(
              lines: lines,
              colors: [
                for (final way in PanelSpeedWay.values)
                  panelSeriesColor(context, way.index),
              ],
              grid: colorScheme.outlineVariant.withValues(alpha: 0.6),
              style: DashboardText.label(context).toTabular,
              scaler: MediaQuery.textScalerOf(context),
              seconds: l.secondsCount,
              drawn: _eased,
            ),
          ),
        ),
      ],
    );
  }
}

class _LinesPainter extends CustomPainter {
  _LinesPainter({
    required this.lines,
    required this.colors,
    required this.grid,
    required this.style,
    required this.scaler,
    required this.seconds,
    required this.drawn,
  }) : super(repaint: drawn);

  static const _rows = 3;
  static final _trailingZeros = RegExp(r'\.0+(?= )|(?<=\.\d)0+(?= )');

  final List<List<double>> lines;
  final List<Color> colors;
  final Color grid;
  final TextStyle style;
  final TextScaler scaler;
  final String Function(int count) seconds;
  final Animation<double> drawn;

  /// The least round number at or above [value], so every row is one too.
  static double _roof(double value) {
    if (value <= 0) {
      return 1e6;
    }
    final row = value / _rows;
    final unit = math.pow(10, (math.log(row) / math.ln10).floor()).toDouble();
    final steps = [1, 2, 2.5, 5, 10].firstWhere((step) => step * unit >= row);
    return steps * unit * _rows;
  }

  static String _mark(double bitsPerSecond) =>
      panelSpeedLabel(bitsPerSecond).replaceFirst(_trailingZeros, '');

  TextPainter _text(String text) => TextPainter(
    text: TextSpan(text: text, style: style),
    textScaler: scaler,
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final top = _roof(lines.expand((line) => line).fold(0, math.max));
    final labels = [
      for (var row = 0; row <= _rows; row++)
        _text(row == 0 ? '0' : _mark(top * row / _rows)),
    ];
    final line = labels.first.height;
    final plot = Rect.fromLTRB(
      0,
      line / 2,
      size.width - labels.map((label) => label.width).reduce(math.max) - 10,
      size.height - line - 6,
    );
    final rule = Paint()
      ..strokeWidth = 1
      ..color = grid;
    for (final (row, label) in labels.indexed) {
      final y = plot.bottom - plot.height * row / _rows;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), rule);
      label
        ..paint(canvas, Offset(size.width - label.width, y - label.height / 2))
        ..dispose();
    }
    final count = lines.map((line) => line.length).fold(0, math.max);
    if (count == 0) {
      return;
    }
    final step = count < 2 ? 0.0 : (plot.width - 6) / (count - 1);
    for (final second in {1, (count + 1) ~/ 2, count}) {
      final text = _text(second == count ? seconds(second) : '$second');
      final x = plot.left + 3 + step * (second - 1);
      text
        ..paint(
          canvas,
          Offset(
            (x - text.width / 2).clamp(0.0, size.width - text.width),
            size.height - text.height,
          ),
        )
        ..dispose();
    }
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTRB(
          plot.left - 4,
          -4,
          plot.left + (plot.width + 4) * drawn.value,
          plot.bottom + 4,
        ),
      );
    for (final (index, values) in lines.indexed.toList().reversed) {
      if (values.isEmpty) {
        continue;
      }
      final points = [
        for (final (second, value) in values.indexed)
          Offset(
            plot.left + 3 + step * second,
            plot.bottom - plot.height * value / top,
          ),
      ];
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (final point in points.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = colors[index],
      );
      final dot = Paint()..color = colors[index];
      for (final point in points) {
        canvas.drawCircle(point, 3, dot);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LinesPainter oldDelegate) =>
      !const ListEquality(
        ListEquality<double>(),
      ).equals(oldDelegate.lines, lines) ||
      !listEquals(oldDelegate.colors, colors) ||
      oldDelegate.grid != grid ||
      oldDelegate.style != style ||
      oldDelegate.scaler != scaler;
}
