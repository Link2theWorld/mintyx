import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/software/files_model.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' show posix;

const _sidebarWidth = 136.0;
const _placeHeight = 36.0;

/// The one [path] is in, or under; the whole disk holds what no other does.
PanelFilePlace _placeOf(String path) => PanelFilePlace.values.firstWhere(
  (place) => path == place.path || posix.isWithin(place.path, path),
);

class PanelFileSidebar extends StatelessWidget {
  const PanelFileSidebar({super.key, required this.path, required this.onGo});

  final String path;
  final ValueChanged<String> onGo;

  @override
  Widget build(BuildContext context) {
    final current = _placeOf(path);
    return SizedBox(
      width: _sidebarWidth.ap(context),
      child: SingleChildScrollView(
        padding: EdgeInsets.only(top: 4, bottom: 12 + context.bottomInset),
        child: Column(
          spacing: 2,
          children: [
            for (final place in PanelFilePlace.values)
              _Place(
                place: place,
                selected: place == current,
                onPressed: () => onGo(place.path),
              ),
          ],
        ),
      ),
    );
  }
}

class _Place extends StatelessWidget {
  const _Place({
    required this.place,
    required this.selected,
    required this.onPressed,
    this.chip = false,
  });

  final PanelFilePlace place;
  final bool selected;
  final VoidCallback onPressed;

  /// One of a row, only as wide as its label.
  final bool chip;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final filled = chip && selected;
    final ink = filled ? colorScheme.onPrimary : colorScheme.onSurface;
    final label = Text(
      place.label(context.appLocalizations),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyle.subheadline.of(context).copyWith(color: ink),
    );
    return Semantics(
      selected: selected,
      child: PressSurface(
        fill: filled
            ? colorScheme.primary
            : chip
            ? context.raisedSurfaceLevel.colorOf(colorScheme)
            : selected
            ? SurfaceLevel.inset.colorOf(colorScheme)
            : Colors.transparent,
        shape: chip ? AppShape.full : AppShape.sm,
        inkColor: ink,
        onPressed: onPressed,
        padding: EdgeInsets.symmetric(horizontal: chip ? 14 : 10),
        child: SizedBox(
          height: _placeHeight.ap(context),
          child: Row(
            mainAxisSize: chip ? MainAxisSize.min : MainAxisSize.max,
            spacing: chip ? 6 : 10,
            children: [
              GlyphIcon(
                place.glyph,
                size: chip ? 18 : 20,
                fill: selected ? 1 : 0,
                color: filled ? ink : colorScheme.primary,
              ),
              chip ? label : Expanded(child: label),
            ],
          ),
        ),
      ),
    );
  }
}

/// Back, forward and up, then the way down to the folder, each step a press.
class PanelFilePathBar extends StatelessWidget {
  const PanelFilePathBar({
    super.key,
    required this.path,
    required this.narrow,
    required this.grid,
    required this.onBack,
    required this.onForward,
    required this.onUp,
    required this.onGo,
    required this.onGrid,
    required this.onNewFolder,
  });

  final String path;
  final bool narrow;
  final bool grid;
  final VoidCallback? onBack;
  final VoidCallback? onForward;
  final VoidCallback? onUp;
  final ValueChanged<String> onGo;
  final ValueChanged<bool> onGrid;
  final VoidCallback? onNewFolder;

  Widget _button(Glyph glyph, String tooltip, VoidCallback? onPressed) =>
      IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: GlyphIcon(glyph),
      );

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final margin = context.listInsets.margin;
    final row = Row(
      spacing: 8,
      children: [
        TonalButtonGroup(
          size: TonalButtonSize.section,
          children: [
            _button(AppGlyphs.chevronBack, l.panelFilesBackward, onBack),
            _button(AppGlyphs.chevronForward, l.panelFilesForward, onForward),
            _button(AppGlyphs.arrowUp, l.panelSiteFolderUp, onUp),
          ],
        ),
        Expanded(
          child: _Crumbs(path: path, onGo: onGo),
        ),
        if (!narrow) ...[
          TonalButtonGroup(
            size: TonalButtonSize.section,
            children: [
              _button(AppGlyphs.folderAdd, l.panelFilesNewFolder, onNewFolder),
            ],
          ),
          _ViewSwitch(grid: grid, onChanged: onGrid),
        ],
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: margin),
            child: row,
          ),
          if (narrow)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: margin),
              child: Row(
                spacing: 8,
                children: [
                  for (final place in PanelFilePlace.values)
                    _Place(
                      place: place,
                      chip: true,
                      selected: place == _placeOf(path),
                      onPressed: () => onGo(place.path),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A `SegmentedControl` of glyphs, which that one has no room for.
class _ViewSwitch extends StatelessWidget {
  const _ViewSwitch({required this.grid, required this.onChanged});

  final bool grid;
  final ValueChanged<bool> onChanged;

  static const _inset = 3.0;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final height = TonalButtonSize.section.button.ap(context) - 2 * _inset;
    Widget side(bool value, Glyph glyph, String label) {
      final selected = grid == value;
      return HoverTooltip(
        message: label,
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: PressSurface(
            fill: selected ? colorScheme.primary : Colors.transparent,
            shape: AppShape.full,
            inkColor: selected ? colorScheme.onPrimary : colorScheme.onSurface,
            onPressed: () => onChanged(value),
            child: SizedBox(
              width: height * 1.35,
              height: height,
              child: GlyphIcon(
                glyph,
                fill: 1,
                size: 18.ap(context),
                color: selected
                    ? colorScheme.onPrimary
                    : colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colorScheme),
        shape: AppShape.full,
      ),
      child: Padding(
        padding: const EdgeInsets.all(_inset),
        child: Row(
          children: [
            side(false, AppGlyphs.appsList, l.list),
            side(true, AppGlyphs.dashboard, l.icon),
          ],
        ),
      ),
    );
  }
}

class _Crumbs extends StatelessWidget {
  const _Crumbs({required this.path, required this.onGo});

  final String path;
  final ValueChanged<String> onGo;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final names = [
      for (final name in path.split('/'))
        if (name.isNotEmpty) name,
    ];
    final height = TonalButtonSize.section.button.ap(context);
    Widget crumb({
      required String to,
      required bool last,
      required Widget child,
    }) => PressSurface(
      fill: Colors.transparent,
      shape: AppShape.full,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      onPressed: last ? null : () => onGo(to),
      child: SizedBox(
        height: height,
        child: Center(child: child),
      ),
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colorScheme),
        shape: AppShape.full,
      ),
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(height / 2),
        child: Align(
          alignment: Alignment.centerLeft,
          heightFactor: 1,
          // Longer than the bar, it is the end of the way that shows.
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                crumb(
                  to: '/',
                  last: names.isEmpty,
                  child: HoverTooltip(
                    message: context.appLocalizations.panelFilesDisk,
                    child: GlyphIcon(
                      PanelFilePlace.disk.glyph,
                      size: 18,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                for (final (index, name) in names.indexed) ...[
                  GlyphIcon(
                    AppGlyphs.chevronForward,
                    size: 12,
                    color: colorScheme.outline,
                  ),
                  crumb(
                    to: '/${names.take(index + 1).join('/')}',
                    last: index == names.length - 1,
                    child: Text(
                      panelShownFileName(name),
                      maxLines: 1,
                      style: AppTextStyle.subheadline
                          .of(context)
                          .copyWith(
                            color: index == names.length - 1
                                ? colorScheme.onSurface
                                : colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
