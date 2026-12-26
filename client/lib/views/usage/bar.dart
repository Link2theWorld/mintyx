import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';

/// Shared, so that nothing jumps sideways between the two halves.
const trafficPageWidth = 960.0;

class TrafficBar extends StatelessWidget {
  const TrafficBar({super.key, required this.segments, this.own});

  static const _gap = 12.0;
  static const _segmentsWidth = 280.0;
  static const _ownWidth = 300.0;

  final Widget segments;
  final Widget? own;

  @override
  Widget build(BuildContext context) => WidthBuilder(
    builder: (context, width) {
      if (width < _segmentsWidth + _ownWidth + _gap) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: _gap,
          children: [segments, ?own],
        );
      }
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          SizedBox(width: _segmentsWidth, child: segments),
          if (own case final own?) SizedBox(width: _ownWidth, child: own),
        ],
      );
    },
  );
}
