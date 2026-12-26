import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';

import 'request_log.dart';
import 'usage.dart';

enum TrafficSegment { amount, log }

/// How much was used, and every request it went to.
class TrafficView extends StatefulWidget {
  const TrafficView({super.key});

  @override
  State<TrafficView> createState() => _TrafficViewState();
}

class _TrafficViewState extends State<TrafficView> {
  var _segment = TrafficSegment.amount;

  /// The log is not read before it is first asked for.
  var _hasLog = false;

  void _show(TrafficSegment segment) => setState(() {
    _segment = segment;
    _hasLog = _hasLog || segment == TrafficSegment.log;
  });

  Widget _kept(TrafficSegment segment, Widget child) {
    final shown = segment == _segment;
    return Offstage(
      key: ValueKey(segment),
      offstage: !shown,
      child: ExcludeFocus(
        excluding: !shown,
        child: TickerMode(enabled: shown, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final segments = SkySegmented<TrafficSegment>(
      values: TrafficSegment.values,
      selected: _segment,
      labelOf: (segment) => switch (segment) {
        TrafficSegment.amount => l.trafficAmount,
        TrafficSegment.log => l.trafficLog,
      },
      onChanged: _show,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        _kept(
          TrafficSegment.amount,
          UsageView(
            segments: segments,
            onRequests: () => _show(TrafficSegment.log),
          ),
        ),
        if (_hasLog)
          _kept(TrafficSegment.log, RequestLogView(segments: segments)),
      ],
    );
  }
}
