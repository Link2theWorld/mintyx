import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/software/files_drop.dart';
import 'package:fl_clash/views/profiles/panel/software/files_icon.dart';
import 'package:fl_clash/views/profiles/panel/software/files_model.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const _rowHeight = 38.0;
const _twoLineRowHeight = 60.0;
const _cellHeight = 124.0;
const _cellWidth = 106.0;
const _cellIcon = 58.0;
const _timeWidth = 138.0;
const _sizeWidth = 76.0;
const _inset = 10.0;

/// The columns' names over the rows; a press sorts by one, and turns the order
/// round when it already does.
class PanelFileHeader extends StatelessWidget {
  const PanelFileHeader({super.key, required this.sort, required this.onSort});

  final PanelFileSort sort;
  final ValueChanged<PanelFileOrder> onSort;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final style = AppTextStyle.footnote
        .of(context)
        .copyWith(color: context.colorScheme.onSurfaceVariant);
    Widget cell(PanelFileOrder order) => RecordHeaderCell(
      label: order.label(l),
      end: order == PanelFileOrder.size,
      style: style,
      inset: _inset,
      descending: sort.order == order ? sort.descending : null,
      onTap: () => onSort(order),
    );
    return SizedBox(
      height: 28.ap(context),
      child: Row(
        children: [
          Expanded(child: cell(PanelFileOrder.name)),
          SizedBox(
            width: _timeWidth.ap(context),
            child: cell(PanelFileOrder.time),
          ),
          SizedBox(
            width: _sizeWidth.ap(context),
            child: cell(PanelFileOrder.size),
          ),
        ],
      ),
    );
  }
}

/// What a folder holds, as rows or as icons. A mouse picks with one click and
/// opens with two; a finger opens at once and holds for the menu.
class PanelFileEntries extends StatefulWidget {
  const PanelFileEntries({
    super.key,
    required this.entries,
    required this.selected,
    required this.isBusy,
    required this.grid,
    required this.compact,
    required this.offset,
    required this.onScrolled,
    required this.onSelect,
    required this.onOpen,
    required this.onRename,
    required this.onDelete,
    required this.menuOf,
    this.dropInto,
    this.footer,
  });

  final List<PanelFileEntry> entries;

  /// The name of the one picked.
  final String? selected;

  /// The folder files are held over, which looks picked in its place.
  final String? dropInto;
  final bool Function(PanelFileEntry entry) isBusy;
  final bool grid;

  /// Two lines and a button for the menu, for a page too narrow for columns.
  final bool compact;
  final double offset;
  final ValueChanged<double> onScrolled;
  final ValueChanged<PanelFileEntry> onSelect;
  final ValueChanged<PanelFileEntry> onOpen;
  final ValueChanged<PanelFileEntry> onRename;
  final ValueChanged<PanelFileEntry> onDelete;
  final List<PopupMenuItem> Function(PanelFileEntry entry) menuOf;
  final String? footer;

  @override
  State<PanelFileEntries> createState() => _PanelFileEntriesState();
}

class _PanelFileEntriesState extends State<PanelFileEntries> {
  late final ScrollController _scroll;
  final _keys = FocusNode(debugLabel: 'panel files');
  var _columns = 1;
  String? _pickedHere;

  @override
  void initState() {
    super.initState();
    _scroll = sheetScrollController(
      context,
      initialScrollOffset: widget.offset,
    );
    _revealPicked();
  }

  @override
  void didUpdateWidget(PanelFileEntries oldWidget) {
    super.didUpdateWidget(oldWidget);
    final selected = widget.selected;
    if (selected != oldWidget.selected && selected != _pickedHere ||
        !identical(widget.entries, oldWidget.entries) &&
            !oldWidget.entries.any((entry) => entry.name == selected)) {
      _revealPicked();
    }
  }

  void _revealPicked() {
    if (_picked case final at when at >= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(at));
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _keys.dispose();
    super.dispose();
  }

  double _extentOf(BuildContext context) => switch (widget) {
    PanelFileEntries(grid: true) => _cellHeight,
    PanelFileEntries(compact: true) => _twoLineRowHeight,
    _ => _rowHeight,
  }.ap(context);

  int get _picked =>
      widget.entries.indexWhere((entry) => entry.name == widget.selected);

  void _select(PanelFileEntry entry) {
    _keys.requestFocus();
    _pickedHere = entry.name;
    widget.onSelect(entry);
  }

  void _moveTo(int index) {
    if (widget.entries.isEmpty) {
      return;
    }
    final target = index.clamp(0, widget.entries.length - 1);
    widget.onSelect(widget.entries[target]);
    _reveal(target);
  }

  void _reveal(int index) {
    if (!mounted || !_scroll.hasClients) {
      return;
    }
    final extent = _extentOf(context);
    final top = index ~/ _columns * extent;
    final position = _scroll.position;
    final shown = position.viewportDimension - context.bottomInset;
    if (top < position.pixels) {
      _scroll.jumpTo(top);
    } else if (top + extent > position.pixels + shown) {
      _scroll.jumpTo(math.min(top + extent - shown, position.maxScrollExtent));
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is KeyUpEvent ||
        keyboard.isAltPressed ||
        keyboard.isControlPressed) {
      return KeyEventResult.ignored;
    }
    final at = _picked;
    final entry = at < 0 ? null : widget.entries[at];
    final key = event.logicalKey;
    if (keyboard.isMetaPressed) {
      if (key == LogicalKeyboardKey.backspace && entry != null) {
        widget.onDelete(entry);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    switch (key) {
      case LogicalKeyboardKey.arrowDown:
        _moveTo(at < 0 ? 0 : at + _columns);
      case LogicalKeyboardKey.arrowUp:
        _moveTo(at < 0 ? 0 : at - _columns);
      case LogicalKeyboardKey.arrowRight when widget.grid:
        _moveTo(at + 1);
      case LogicalKeyboardKey.arrowLeft when widget.grid:
        _moveTo(at < 0 ? 0 : at - 1);
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter
          when entry != null:
        widget.onOpen(entry);
      case LogicalKeyboardKey.f2 when entry != null:
        widget.onRename(entry);
      case LogicalKeyboardKey.delete when entry != null:
        widget.onDelete(entry);
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Widget _entry(int index) {
    final entry = widget.entries[index];
    final busy = widget.isBusy(entry);
    final child = _Entry(
      key: ValueKey(entry.name),
      entry: entry,
      grid: widget.grid,
      compact: widget.compact,
      striped: !widget.grid && index.isEven,
      selected: entry.name == (widget.dropInto ?? widget.selected),
      busy: busy,
      onSelect: () => _select(entry),
      onOpen: () => widget.onOpen(entry),
      menuOf: () => widget.menuOf(entry),
    );
    return entry.isFolder
        ? PanelDropFolder(name: entry.name, child: child)
        : child;
  }

  Widget _row(int row) {
    final entries = widget.entries;
    final start = row * _columns;
    if (start >= entries.length) {
      return Center(
        child: Text(
          widget.footer!,
          textAlign: TextAlign.center,
          maxLines: 2,
          style: AppTextStyle.footnote
              .of(context)
              .copyWith(color: context.colorScheme.onSurfaceVariant),
        ),
      );
    }
    if (!widget.grid) {
      return _entry(start);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = start; i < start + _columns; i++)
          Expanded(
            child: i < entries.length ? _entry(i) : const SizedBox.shrink(),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final margin = widget.compact ? context.listInsets.margin - 8 : 0.0;
    return Focus(
      focusNode: _keys,
      autofocus: true,
      onKeyEvent: _onKey,
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (notification) {
          widget.onScrolled(notification.metrics.pixels);
          return false;
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            _columns = widget.grid
                ? math.max(
                    1,
                    (constraints.maxWidth - 2 * margin) ~/
                        _cellWidth.ap(context),
                  )
                : 1;
            final rows = (widget.entries.length / _columns).ceil();
            return Scrollbar(
              controller: _scroll,
              child: PrismListView(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(
                  margin,
                  4,
                  margin,
                  12 + context.bottomInset,
                ),
                itemExtent: _extentOf(context),
                itemCount: rows + (widget.footer == null ? 0 : 1),
                itemBuilder: (_, row) => _row(row),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Entry extends StatefulWidget {
  const _Entry({
    super.key,
    required this.entry,
    required this.grid,
    required this.compact,
    required this.striped,
    required this.selected,
    required this.busy,
    required this.onSelect,
    required this.onOpen,
    required this.menuOf,
  });

  final PanelFileEntry entry;
  final bool grid;
  final bool compact;
  final bool striped;
  final bool selected;
  final bool busy;
  final VoidCallback onSelect;
  final VoidCallback onOpen;
  final List<PopupMenuItem> Function() menuOf;

  @override
  State<_Entry> createState() => _EntryState();
}

class _EntryState extends State<_Entry> {
  Duration? _lastClick;
  var _clicked = false;
  var _twice = false;

  void _onPointerDown(PointerDownEvent event) {
    _clicked =
        event.kind == PointerDeviceKind.mouse ||
        event.kind == PointerDeviceKind.trackpad;
    if (!_clicked || widget.busy) {
      return;
    }
    widget.onSelect();
    if (event.buttons != kPrimaryButton) {
      _lastClick = null;
      return;
    }
    final last = _lastClick;
    _twice = last != null && event.timeStamp - last <= kDoubleTapTimeout;
    _lastClick = _twice ? null : event.timeStamp;
  }

  void _onPressed() {
    final opens = !_clicked || _twice;
    _clicked = false;
    _twice = false;
    if (opens) {
      widget.onOpen();
    }
  }

  List<PopupMenuItem> _openMenu(BuildContext context) {
    if (widget.busy) {
      return const [];
    }
    widget.onSelect();
    return widget.menuOf();
  }

  Widget _icon(double size) => SizedBox.square(
    dimension: size,
    child: widget.busy
        ? Center(child: ActivityIndicator(size: math.min(size, 24)))
        : PanelFileIcon(
            type: PanelFileType.of(widget.entry),
            size: size,
            isLink: widget.entry.isLink,
            faded: widget.entry.isHidden,
          ),
  );

  String get _time => widget.entry.modifiedAt?.showMinute ?? '';

  String get _size => widget.entry.isFolder || widget.entry.isLink
      ? ''
      : widget.entry.size.traffic.show;

  Widget _buildCell(BuildContext context) {
    final colorScheme = context.colorScheme;
    final selected = widget.selected;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 2),
      child: Column(
        spacing: 4,
        children: [
          DecoratedBox(
            decoration: ShapeDecoration(
              color: selected
                  ? SurfaceLevel.inset.colorOf(colorScheme)
                  : Colors.transparent,
              shape: AppShape.md,
            ),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: _icon(_cellIcon),
            ),
          ),
          DecoratedBox(
            decoration: ShapeDecoration(
              color: selected ? colorScheme.primary : Colors.transparent,
              shape: AppShape.xs,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                widget.entry.shownName,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(
                      height: 1.25,
                      color: selected
                          ? colorScheme.onPrimary
                          : colorScheme.onSurface,
                    ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(BuildContext context, {required Color ink}) {
    final name = Text(
      widget.entry.shownName,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyle.subheadline.of(context).copyWith(color: ink),
    );
    final detail = AppTextStyle.footnote
        .of(context)
        .copyWith(
          color: widget.selected ? ink : context.colorScheme.onSurfaceVariant,
          fontFeatures: const [FontFeature.tabularFigures()],
        );
    if (widget.compact) {
      return Row(
        spacing: 12,
        children: [
          _icon(36),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 1,
              children: [
                name,
                Text(
                  [_time, _size].where((part) => part.isNotEmpty).join('  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: detail,
                ),
              ],
            ),
          ),
          PopupAnchor(
            bare: true,
            targetBuilder: (open) => IconButton(
              tooltip: context.appLocalizations.more,
              onPressed: widget.busy ? null : open,
              icon: GlyphIcon(AppGlyphs.more, size: 20, color: ink),
            ),
            popupBuilder: (_) => PopupMenu(items: widget.menuOf()),
          ),
        ],
      );
    }
    return Row(
      children: [
        _icon(24),
        const SizedBox(width: 10),
        Expanded(child: name),
        SizedBox(
          width: _timeWidth.ap(context) - _inset,
          child: Text(_time, maxLines: 1, style: detail),
        ),
        SizedBox(
          width: _sizeWidth.ap(context) - _inset,
          child: Text(
            _size,
            maxLines: 1,
            textAlign: TextAlign.end,
            style: detail,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final filled = widget.selected && !widget.grid;
    final ink = filled ? colorScheme.onPrimary : colorScheme.onSurface;
    return ContextMenuRegion(
      menuBuilder: _openMenu,
      child: Listener(
        onPointerDown: _onPointerDown,
        child: Semantics(
          selected: widget.selected,
          child: PressSurface(
            fill: filled
                ? colorScheme.primary
                : widget.striped
                ? context.raisedSurfaceLevel.colorOf(colorScheme)
                : Colors.transparent,
            shape: widget.compact ? AppShape.md : AppShape.sm,
            inkColor: ink,
            childFills: true,
            onPressed: widget.busy ? null : _onPressed,
            child: SizedBox.expand(
              child: widget.grid
                  ? _buildCell(context)
                  : Padding(
                      padding: EdgeInsets.only(
                        left: _inset,
                        right: widget.compact ? 0 : _inset,
                      ),
                      child: _buildRow(context, ink: ink),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
