import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/views/profiles/panel/desktop/desktop_apps.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

const _cellWidth = 92.0;
const _cellHeight = 104.0;
const _icon = 60.0;
const _edge = 16.0;
const _labelShadows = [
  Shadow(color: Color(0x99000000), blurRadius: 3, offset: Offset(0, 1)),
];
const _touches = {
  PointerDeviceKind.touch,
  PointerDeviceKind.stylus,
  PointerDeviceKind.invertedStylus,
};
const _clicks = {
  PointerDeviceKind.mouse,
  PointerDeviceKind.trackpad,
  PointerDeviceKind.unknown,
};

/// The apps on the desktop, in columns from its top right as macOS lays out
/// its icons. A click selects one and a double click opens it; a touch opens
/// it at once, with no wait for a second.
class PanelDesktopIcons extends StatefulWidget {
  const PanelDesktopIcons({
    super.key,
    required this.apps,
    required this.busy,
    required this.onOpen,
    required this.menuOf,
  });

  final List<PanelDesktopApp> apps;

  /// The apps the server is starting, stopping or removing right now.
  final Set<PanelDesktopApp> busy;
  final ValueChanged<PanelDesktopApp> onOpen;
  final List<PopupMenuItem> Function(PanelDesktopApp app) menuOf;

  @override
  State<PanelDesktopIcons> createState() => _PanelDesktopIconsState();
}

class _PanelDesktopIconsState extends State<PanelDesktopIcons> {
  PanelDesktopApp? _selected;

  void _select(PanelDesktopApp? app) {
    if (_selected != app) {
      setState(() => _selected = app);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final rows = math.max(
          1,
          ((constraints.maxHeight - _edge) / _cellHeight).floor(),
        );
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTapDown: (_) => _select(null),
              ),
            ),
            for (final (index, app) in widget.apps.indexed)
              Positioned(
                right: _edge + (index ~/ rows) * _cellWidth,
                top: _edge / 2 + (index % rows) * _cellHeight,
                width: _cellWidth,
                height: _cellHeight,
                child: ContextMenuRegion(
                  key: ValueKey(app),
                  menuBuilder: (_) => widget.menuOf(app),
                  child: _DesktopIcon(
                    app: app,
                    busy: widget.busy.contains(app),
                    selected: app == _selected,
                    onSelect: () => _select(app),
                    onOpen: () {
                      _select(app);
                      widget.onOpen(app);
                    },
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _DesktopIcon extends StatelessWidget {
  const _DesktopIcon({
    required this.app,
    required this.busy,
    required this.selected,
    required this.onSelect,
    required this.onOpen,
  });

  final PanelDesktopApp app;
  final bool busy;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final l = context.appLocalizations;
    final label = app.label(l);
    final (:title, :detail) = app.heading(l);
    final style = AppTextStyle.caption1
        .of(context)
        .copyWith(
          color: selected ? colorScheme.onPrimary : Colors.white,
          shadows: selected ? null : _labelShadows,
        );
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onOpen,
      excludeSemantics: true,
      child: Listener(
        onPointerDown: (_) => onSelect(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          supportedDevices: _touches,
          onTap: onOpen,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            supportedDevices: _clicks,
            onDoubleTap: onOpen,
            child: Column(
              spacing: 4,
              children: [
                DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: AppShape.sm,
                    color: selected
                        ? const Color(0x38000000)
                        : const Color(0x00000000),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: PanelDesktopAppIcon(
                      app: app,
                      size: _icon,
                      busy: busy,
                    ),
                  ),
                ),
                Flexible(
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: AppShape.xs,
                      color: selected
                          ? colorScheme.primary
                          : const Color(0x00000000),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: detail == null
                          ? Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: style,
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (final (line, style) in [
                                  (title, style),
                                  (detail, style.toLight),
                                ])
                                  Text(
                                    line,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: style,
                                  ),
                              ],
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
