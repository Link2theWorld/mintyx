import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/desktop/app_icon.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the apps were installed from, the largest first.
class PanelDockerImages extends ConsumerStatefulWidget {
  const PanelDockerImages({
    super.key,
    required this.serverId,
    required this.images,
  });

  final String serverId;
  final List<PanelDockerImage> images;

  @override
  ConsumerState<PanelDockerImages> createState() => _PanelDockerImagesState();
}

class _PanelDockerImagesState extends ConsumerState<PanelDockerImages> {
  final _removing = <String>{};

  String _nameOf(PanelDockerImage image) => image.name.isEmpty
      ? context.appLocalizations.panelDockerImageUnnamed
      : image.name;

  Future<void> _remove(PanelDockerImage image) async {
    final l = context.appLocalizations;
    final confirmed = await dialogs.showMessage(
      title: l.delete,
      message: TextSpan(text: l.panelDockerImageDeleteConfirm(_nameOf(image))),
      confirmText: l.delete,
      destructive: true,
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final desk = ref.read(panelDeskProvider.notifier);
    setState(() => _removing.add(image.id));
    await panelRun(() async {
      try {
        await desk.removeDockerImage(widget.serverId, image.id);
      } on PanelException catch (error) {
        throw error.conflictsOn('state')
            ? MessageException(l.panelDockerImageNeeded)
            : error;
      }
    });
    if (mounted) {
      await ref
          .read(panelDockerProvider(widget.serverId).future)
          .then<void>((_) {}, onError: (Object _) {});
    }
    if (mounted) {
      setState(() => _removing.remove(image.id));
    }
  }

  Widget _row(PanelDockerImage image, int largest) {
    final l = context.appLocalizations;
    final name = _nameOf(image);
    final used = image.containers > 0;
    return DecorationListItem(
      key: ValueKey(image.id),
      title: PanelMeter(
        leading: PanelAppIcon(monogram: name.split('/').last, size: 36),
        label: name,
        value: image.size.traffic.show,
        share: largest == 0 ? 0 : image.size / largest,
        detail: used
            ? l.panelDockerImageUsedBy(image.containers)
            : l.panelDockerImageUnused,
      ),
      trailing: _removing.contains(image.id)
          ? const Padding(
              padding: EdgeInsets.all(10),
              child: ActivityIndicator(size: 20),
            )
          : IconButton(
              tooltip: used ? l.panelDockerImageInUse : l.delete,
              onPressed: used ? null : () => unawaited(_remove(image)),
              icon: GlyphIcon(
                AppGlyphs.delete,
                size: 20,
                color: used ? context.colorScheme.onSurface.opacity38 : null,
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    if (widget.images.isEmpty) {
      return PanelEmptyState(
        glyph: AppGlyphs.layers,
        title: l.panelDockerImagesEmpty,
      );
    }
    final images = widget.images.sorted((a, b) => b.size.compareTo(a.size));
    return WidthBuilder(
      builder: (context, width) => CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              math.max(
                context.listInsets.margin,
                (width - panelContentWidth) / 2,
              ),
              context.contentTopPadding,
              math.max(
                context.listInsets.margin,
                (width - panelContentWidth) / 2,
              ),
              16 + context.bottomInset,
            ),
            sliver: generateSliverSection(
              title: l.panelDockerImagesHeading,
              atTop: true,
              items: images,
              itemBuilder: (image) => _row(image, images.first.size),
            ),
          ),
        ],
      ),
    );
  }
}
