import 'dart:math' as math;

import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';

/// [PanelSoftwarePage] for long lists, whose rows build as they come in view.
class PanelSoftwareSlivers extends StatelessWidget {
  const PanelSoftwareSlivers({super.key, required this.slivers});

  final List<Widget> slivers;

  @override
  Widget build(BuildContext context) {
    return WidthBuilder(
      builder: (context, width) {
        final side = math.max(
          context.listInsets.margin,
          (width - panelContentWidth) / 2,
        );
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                side,
                context.contentTopPadding,
                side,
                24 + context.bottomInset,
              ),
              sliver: SliverMainAxisGroup(slivers: slivers),
            ),
          ],
        );
      },
    );
  }
}
