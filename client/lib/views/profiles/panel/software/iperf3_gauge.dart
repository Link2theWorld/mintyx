import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';

/// What the dial's marks stand for, in Mbps, evenly spaced along it so that
/// slow and fast servers both read well.
const _marks = [0, 10, 50, 100, 250, 500, 1000, 2500, 10000];
const _dialStart = math.pi * 5 / 6;
const _dialSweep = math.pi * 4 / 3;
const _dialWidth = 14.0;

/// Room for the round end before the dial's start, where a gradient would
/// wrap to its last color.
const _capAngle = 0.1;
const _sweepTime = Duration(milliseconds: 1100);
const _searchTime = Duration(milliseconds: 1800);

/// Half the width between the marks at either end.
const _captionReach = 66.0;

/// Clears the needle where it rests.
const _captionDrop = 34.0;

/// How much of the dial the light that passes over it while waiting covers.
const _searchShare = 0.22;

/// Where [bitsPerSecond] falls on the dial, from 0 to 1.
double panelSpeedShare(double bitsPerSecond) {
  final mbps = bitsPerSecond / 1e6;
  for (var i = 1; i < _marks.length; i++) {
    if (mbps < _marks[i]) {
      final within = (mbps - _marks[i - 1]) / (_marks[i] - _marks[i - 1]);
      return (i - 1 + within.clamp(0.0, 1.0)) / (_marks.length - 1);
    }
  }
  return 1;
}

({String value, String unit}) panelSpeedText(double bitsPerSecond) {
  final mbps = bitsPerSecond / 1e6;
  return switch (mbps) {
    >= 1000 => (value: (mbps / 1000).toStringAsFixed(2), unit: 'Gbps'),
    >= 10 => (value: mbps.round().toString(), unit: 'Mbps'),
    _ => (value: mbps.toStringAsFixed(1), unit: 'Mbps'),
  };
}

String panelSpeedLabel(double bitsPerSecond) {
  final (:value, :unit) = panelSpeedText(bitsPerSecond);
  return '$value $unit';
}

/// A speed test's dial. The panel only answers once a test is over, so until
/// then a light passes over the dial and the needle rests; [reading] sends it
/// to what was measured.
class PanelSpeedGauge extends StatefulWidget {
  const PanelSpeedGauge({
    super.key,
    required this.reading,
    required this.waiting,
    required this.caption,
    required this.size,
  });

  /// In bits a second; null while there is none.
  final double? reading;
  final bool waiting;

  /// Under the reading, or in its place without one.
  final Widget caption;
  final double size;

  @override
  State<PanelSpeedGauge> createState() => _PanelSpeedGaugeState();
}

class _PanelSpeedGaugeState extends State<PanelSpeedGauge>
    with TickerProviderStateMixin {
  late final _needle = AnimationController(vsync: this);
  late final _search = AnimationController(vsync: this, duration: _searchTime);
  late final _eased = CurvedAnimation(
    parent: _needle,
    curve: Curves.easeOutCubic,
  );

  @override
  void initState() {
    super.initState();
    _needle.value = widget.reading == null ? 0 : 1;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateSearch();
  }

  @override
  void didUpdateWidget(PanelSpeedGauge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reading != widget.reading) {
      _needle.value = 0;
      if (widget.reading != null) {
        unawaited(
          _needle.animateTo(1, duration: context.motionDuration(_sweepTime)),
        );
      }
    }
    _updateSearch();
  }

  void _updateSearch() {
    final searches = widget.waiting && !context.disableAnimations;
    if (searches && !_search.isAnimating) {
      unawaited(_search.repeat());
    } else if (!searches && _search.isAnimating) {
      _search
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _eased.dispose();
    _needle.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final size = widget.size;
    final reading = widget.reading;
    final radius = size / 2;
    return SizedBox(
      width: size,
      height: radius * 1.72,
      child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _DialPainter(
                  track: SurfaceLevel.inset.colorOf(colorScheme),
                  tick: colorScheme.outlineVariant,
                  style: AppTextStyle.caption2
                      .of(context)
                      .copyWith(color: colorScheme.onSurfaceVariant),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _NeedlePainter(
                  share: reading == null ? 0 : panelSpeedShare(reading),
                  moved: _eased,
                  searched: widget.waiting ? _search : null,
                  color: colorScheme.primary,
                  needle: reading == null
                      ? colorScheme.outlineVariant
                      : colorScheme.onSurface,
                  hub: SurfaceLevel.card.colorOf(colorScheme),
                ),
              ),
            ),
          ),
          Positioned(
            left: radius - _captionReach,
            right: radius - _captionReach,
            top: radius + _captionDrop,
            bottom: 0,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topCenter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (reading == null)
                    const SizedBox(height: 4)
                  else
                    _Readout(reading: reading, moved: _eased),
                  widget.caption,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Readout extends StatelessWidget {
  const _Readout({required this.reading, required this.moved});

  final double reading;
  final Animation<double> moved;

  @override
  Widget build(BuildContext context) {
    final figure = DashboardText.figure(context, AppTextStyle.title1);
    final unit = DashboardText.unit(context, AppTextStyle.footnote);
    return Semantics(
      label: panelSpeedLabel(reading),
      excludeSemantics: true,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: moved,
          builder: (_, _) {
            final text = panelSpeedText(reading * moved.value);
            return Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: text.value, style: figure),
                  TextSpan(text: ' ${text.unit}', style: unit),
                ],
              ),
              maxLines: 1,
            );
          },
        ),
      ),
    );
  }
}

Offset _onDial(Offset center, double radius, double share) =>
    center + Offset.fromDirection(_dialStart + _dialSweep * share, radius);

class _DialPainter extends CustomPainter {
  const _DialPainter({
    required this.track,
    required this.tick,
    required this.style,
  });

  final Color track;
  final Color tick;
  final TextStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.width / 2;
    final center = Offset(radius, radius);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius - _dialWidth / 2),
      _dialStart,
      _dialSweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = _dialWidth
        ..color = track,
    );
    final ticks = Paint()
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..color = tick;
    for (final (index, mark) in _marks.indexed) {
      final share = index / (_marks.length - 1);
      canvas.drawLine(
        _onDial(center, radius - _dialWidth - 5, share),
        _onDial(center, radius - _dialWidth - 10, share),
        ticks,
      );
      final text = TextPainter(
        text: TextSpan(
          text: mark < 1000
              ? '$mark'
              : '${mark / 1000}G'.replaceAll('.0G', 'G'),
          style: style,
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text
        ..paint(
          canvas,
          _onDial(center, radius - _dialWidth - 27, share) -
              text.size.center(Offset.zero),
        )
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(_DialPainter oldDelegate) =>
      oldDelegate.track != track ||
      oldDelegate.tick != tick ||
      oldDelegate.style != style;
}

class _NeedlePainter extends CustomPainter {
  _NeedlePainter({
    required this.share,
    required this.moved,
    required this.searched,
    required this.color,
    required this.needle,
    required this.hub,
  }) : super(repaint: Listenable.merge([moved, searched]));

  final double share;
  final Animation<double> moved;
  final Animation<double>? searched;
  final Color color;
  final Color needle;
  final Color hub;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.width / 2;
    final center = Offset(radius, radius);
    final ring = Rect.fromCircle(
      center: center,
      radius: radius - _dialWidth / 2,
    );
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = _dialWidth;
    if (searched case final searched?) {
      final head = searched.value * (1 + _searchShare);
      final from = math.max(head - _searchShare, 0.0);
      final to = math.min(head, 1.0);
      if (to > from) {
        final edge = math.sin(math.pi * searched.value);
        canvas.drawArc(
          ring,
          _dialStart + _dialSweep * from,
          _dialSweep * (to - from),
          false,
          stroke..color = color.withValues(alpha: 0.55 * edge),
        );
      }
    }
    final at = share * moved.value;
    if (at > 0) {
      canvas.drawArc(
        ring,
        _dialStart,
        _dialSweep * at,
        false,
        stroke
          ..shader = ui.Gradient.sweep(
            center,
            [color.withValues(alpha: 0.45), color],
            const [0, 1],
            TileMode.clamp,
            0,
            _dialSweep + _capAngle,
            (Matrix4.translationValues(center.dx, center.dy, 0)
                  ..rotateZ(_dialStart - _capAngle)
                  ..translateByDouble(-center.dx, -center.dy, 0, 1))
                .storage,
          ),
      );
    }
    final direction = _dialStart + _dialSweep * at;
    final along = Offset.fromDirection(direction);
    final across = Offset.fromDirection(direction + math.pi / 2);
    final tip = center + along * (radius - _dialWidth - 42);
    final paint = Paint()..color = needle;
    canvas
      ..drawPath(
        Path()
          ..moveTo(center.dx + across.dx * 5, center.dy + across.dy * 5)
          ..lineTo(tip.dx + across.dx * 1.2, tip.dy + across.dy * 1.2)
          ..arcToPoint(
            tip - across * 1.2,
            radius: const Radius.circular(1.2),
            clockwise: false,
          )
          ..lineTo(center.dx - across.dx * 5, center.dy - across.dy * 5)
          ..close(),
        paint,
      )
      ..drawCircle(center, 9, paint)
      ..drawCircle(center, 3.5, Paint()..color = hub);
  }

  @override
  bool shouldRepaint(_NeedlePainter oldDelegate) =>
      oldDelegate.share != share ||
      oldDelegate.moved != moved ||
      oldDelegate.searched != searched ||
      oldDelegate.color != color ||
      oldDelegate.needle != needle ||
      oldDelegate.hub != hub;
}
