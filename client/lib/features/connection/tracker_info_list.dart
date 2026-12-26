import 'package:fl_clash/models/models.dart';
import 'package:flutter/widgets.dart';

import 'connection_rows.dart';
import 'tracker_info_item.dart';

typedef TrackerRowBuilder =
    Widget Function(
      TrackerInfo trackerInfo, {
      required ValueGetter<TrackerInfo> latest,
      required Listenable traffic,
    });

/// A connection's row in [rows], built again only when its details change.
Widget Function(String id) trackerInfoRows(
  ConnectionRows rows, {
  required String detailTitle,
  ValueChanged<TrackerInfo>? onClose,
  TrackerRowBuilder? builder,
}) =>
    (id) => _TrackerInfoRow(
      rows: rows,
      id: id,
      details: rows.detailsOf(id),
      detailTitle: detailTitle,
      onClose: onClose,
      builder: builder,
    );

class _TrackerInfoRow extends StatefulWidget {
  final ConnectionRows rows;
  final String id;
  final TrackerInfo details;
  final String detailTitle;
  final ValueChanged<TrackerInfo>? onClose;
  final TrackerRowBuilder? builder;

  const _TrackerInfoRow({
    required this.rows,
    required this.id,
    required this.details,
    required this.detailTitle,
    required this.onClose,
    required this.builder,
  });

  @override
  State<_TrackerInfoRow> createState() => _TrackerInfoRowState();
}

class _TrackerInfoRowState extends State<_TrackerInfoRow> {
  late var _details = widget.details;
  var _due = false;
  Widget? _built;

  @override
  void didUpdateWidget(_TrackerInfoRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.detailTitle != oldWidget.detailTitle) {
      _take();
    } else if (identical(widget.details, _details)) {
      return;
    } else if (!widget.rows.staggersDetails) {
      _take();
    } else if (!_due) {
      _due = true;
      widget.rows.later(_takeLater);
    }
  }

  void _take() {
    _details = widget.details;
    _built = null;
  }

  void _takeLater() {
    _due = false;
    if (mounted && !identical(widget.details, _details)) {
      setState(_take);
    }
  }

  TrackerInfo _latest() => widget.rows.heldInfoOf(widget.id) ?? _details;

  @override
  Widget build(BuildContext context) => _built ??=
      widget.builder?.call(
        _details,
        latest: _latest,
        traffic: widget.rows.traffic,
      ) ??
      TrackerInfoItem(
        key: ValueKey(widget.id),
        trackerInfo: _details,
        onClose: widget.onClose,
        detailTitle: widget.detailTitle,
        latest: _latest,
        traffic: widget.rows.traffic,
      );
}
