import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/destinations.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where quick open takes the panel desktop.
sealed class PanelQuickOpenTarget {
  const PanelQuickOpenTarget();

  Object get _value;

  @override
  bool operator ==(Object other) =>
      other is PanelQuickOpenTarget &&
      other.runtimeType == runtimeType &&
      other._value == _value;

  @override
  int get hashCode => Object.hash(runtimeType, _value);
}

final class PanelQuickOpenTab extends PanelQuickOpenTarget {
  const PanelQuickOpenTab(this.tab);

  final PanelDesktopTab tab;

  @override
  Object get _value => tab;
}

final class PanelQuickOpenPage extends PanelQuickOpenTarget {
  const PanelQuickOpenPage(this.page);

  final PanelManagePage page;

  @override
  Object get _value => page;
}

final class PanelQuickOpenLine extends PanelQuickOpenTarget {
  const PanelQuickOpenLine(this.lineId);

  final int lineId;

  @override
  Object get _value => lineId;
}

final class PanelQuickOpenVisitor extends PanelQuickOpenTarget {
  const PanelQuickOpenVisitor(this.visitorId);

  final int visitorId;

  @override
  Object get _value => visitorId;
}

/// Another server, whose desktop takes the place of this one.
final class PanelQuickOpenServer extends PanelQuickOpenTarget {
  const PanelQuickOpenServer(this.serverId);

  final String serverId;

  @override
  Object get _value => serverId;
}

/// Finds a section, management page, line, visitor or other server of the
/// panel desktop showing [serverId] by name, and returns the one picked.
Future<PanelQuickOpenTarget?> showPanelQuickOpen(
  BuildContext context, {
  required String serverId,
  List<PanelDesktopTab> sections = PanelDesktopTab.values,
}) {
  return showFormSheet<PanelQuickOpenTarget>(
    context: context,
    builder: (_) => _QuickOpen(serverId: serverId, sections: sections),
  );
}

// The field is a bar button's height, so this inset keeps its pill concentric
// with the form sheet's corner; the rows keep the popup menu's metrics.
const double _inset = 12;
const double _rowPadding = 12;
const double _glyphSize = 20;
const double _gap = 12;
const _headerPadding = EdgeInsets.fromLTRB(
  _inset + _rowPadding,
  8,
  _inset + _rowPadding,
  2,
);
final _rowShape = AppShape.all(AppCorner.md);
final _wordBreak = RegExp(r'[^\p{L}\p{N}]', unicode: true);

enum _Group { sections, pages, lines, visitors, servers }

typedef _Section = ({_Group group, List<_Entry> entries});

class _Entry {
  _Entry(this.target, this.glyph, this.label, [this.detail])
    : _label = label.toLowerCase(),
      _detail = detail?.toLowerCase(),
      _text = SearchQuery.textOf([label, detail]);

  final PanelQuickOpenTarget target;
  final Glyph glyph;
  final String label;
  final String? detail;
  final String _label;
  final String? _detail;
  final String _text;

  /// How closely [phrase], the terms of [query] rejoined, names this entry,
  /// best first, or null when [query] does not match it.
  int? rankOf(SearchQuery query, String phrase) {
    if (!query.matchesText(_text)) return null;
    if (_label == phrase) return 0;
    if (_label.startsWith(phrase)) return 1;
    if (_startsWord(phrase)) return 2;
    if (_label.contains(phrase)) return 3;
    if (_detail?.startsWith(phrase) ?? false) return 4;
    return 5;
  }

  bool _startsWord(String phrase) {
    for (
      var at = _label.indexOf(phrase, 1);
      at > 0;
      at = _label.indexOf(phrase, at + 1)
    ) {
      if (_wordBreak.hasMatch(_label[at - 1])) return true;
    }
    return false;
  }
}

class _QuickOpen extends ConsumerStatefulWidget {
  const _QuickOpen({required this.serverId, required this.sections});

  final String serverId;
  final List<PanelDesktopTab> sections;

  @override
  ConsumerState<_QuickOpen> createState() => _QuickOpenState();
}

class _QuickOpenState extends ConsumerState<_QuickOpen> {
  static final _composerKeys = {
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.escape,
  };

  final _query = TextEditingController();
  late final _field = FocusNode(onKeyEvent: _handleKey);
  late final ScrollController _scroll;
  final _highlight = ValueNotifier(0);

  /// What the highlight is on: rows that come in late leave it there.
  PanelQuickOpenTarget? _highlightedTarget;
  var _search = SearchQuery('');
  Object? _indexed;
  var _entries = const <_Group, List<_Entry>>{};
  var _sections = const <_Section>[];
  var _rows = const <_Entry>[];
  var _picked = false;

  @override
  void initState() {
    super.initState();
    _scroll = sheetScrollController(context);
    _highlight.addListener(
      () => _highlightedTarget = _targetAt(_highlight.value),
    );
  }

  @override
  void dispose() {
    _query.dispose();
    _field.dispose();
    _scroll.dispose();
    _highlight.dispose();
    super.dispose();
  }

  int get _highlighted => math.min(_highlight.value, _rows.length - 1);

  PanelQuickOpenTarget? _targetAt(int index) =>
      index >= 0 && index < _rows.length ? _rows[index].target : null;

  bool get _composing {
    final composing = _query.value.composing;
    return composing.isValid && !composing.isCollapsed;
  }

  double _rowExtentOf(BuildContext context) =>
      2 * _rowPadding +
      MediaQuery.textScalerOf(context).scale(AppTextStyle.subheadline.leading);

  double _headerExtentOf(BuildContext context) =>
      _headerPadding.vertical +
      MediaQuery.textScalerOf(context).scale(AppTextStyle.footnote.leading);

  void _index(
    AppLocalizations appLocalizations,
    List<PanelServer> servers,
    List<PanelLine>? lines,
    List<PanelVisitor>? visitors,
  ) {
    final source = (appLocalizations, servers, lines, visitors);
    if (source == _indexed) return;
    _indexed = source;
    _entries = {
      _Group.sections: [
        for (final tab in widget.sections)
          _Entry(
            PanelQuickOpenTab(tab),
            tab.glyph,
            tab.label(appLocalizations),
          ),
      ],
      _Group.pages: [
        for (final page in PanelManagePage.values)
          _Entry(
            PanelQuickOpenPage(page),
            page.glyph,
            page.label(appLocalizations),
          ),
      ],
      _Group.lines: [for (final line in lines ?? const []) _lineEntry(line)],
      _Group.visitors: [
        for (final visitor in visitors ?? const [])
          _Entry(
            PanelQuickOpenVisitor(visitor.id),
            AppGlyphs.account,
            visitor.name,
          ),
      ],
      _Group.servers: [
        for (final server in servers)
          if (server.id != widget.serverId)
            _Entry(
              PanelQuickOpenServer(server.id),
              AppGlyphs.swap,
              server.name,
            ),
      ],
    };
  }

  _Entry _lineEntry(PanelLine line) {
    final target = PanelQuickOpenLine(line.id);
    final glyph = ProtocolGlyphs.of(
      line.protocol.startsWith('vless') ? 'vless' : line.protocol,
    );
    final rule = '${line.port}/${line.network}';
    return line.name.isEmpty
        ? _Entry(target, glyph, rule)
        : _Entry(target, glyph, line.name, rule);
  }

  List<_Section> _matching() {
    if (_search.isEmpty) {
      return [
        for (final group in const [
          _Group.sections,
          _Group.pages,
          _Group.servers,
        ])
          if (_entries[group]!.isNotEmpty)
            (group: group, entries: _entries[group]!),
      ];
    }
    final phrase = _search.terms.join(' ');
    final ranked = <({int best, _Section section})>[];
    for (final group in _Group.values) {
      final hits = [
        for (final entry in _entries[group]!)
          if (entry.rankOf(_search, phrase) case final rank?) (rank, entry),
      ];
      if (hits.isEmpty) continue;
      mergeSort(hits, compare: (a, b) => a.$1 - b.$1);
      ranked.add((
        best: hits.first.$1,
        section: (
          group: group,
          entries: [for (final (_, entry) in hits) entry],
        ),
      ));
    }
    mergeSort(ranked, compare: (a, b) => a.best - b.best);
    return [for (final item in ranked) item.section];
  }

  void _handleChanged(String text) {
    final search = SearchQuery(text);
    if (listEquals(search.terms, _search.terms)) return;
    _highlight.value = 0;
    _highlightedTarget = null;
    if (_scroll.hasClients) {
      _scroll.jumpTo(0);
    }
    setState(() => _search = search);
  }

  KeyEventResult _handleKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    // While an input method composes, these keys are its to take.
    if (_composing && _composerKeys.contains(event.logicalKey)) {
      return KeyEventResult.skipRemainingHandlers;
    }
    if (controlSingleActivator(
      LogicalKeyboardKey.keyK,
    ).accepts(event, HardwareKeyboard.instance)) {
      unawaited(Navigator.of(context).maybePop());
      return KeyEventResult.handled;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        _move(1);
      case LogicalKeyboardKey.arrowUp:
        _move(-1);
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        _pickHighlighted();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _move(int step) {
    if (_rows.isEmpty) return;
    final index = (_highlighted + step).clamp(0, _rows.length - 1);
    _highlight.value = index;
    _reveal(index);
  }

  void _reveal(int index) {
    if (!_scroll.hasClients) return;
    final header = _headerExtentOf(context);
    final row = _rowExtentOf(context);
    var top = 0.0;
    var start = 0;
    for (final section in _sections) {
      top += header;
      final local = index - start;
      if (local < section.entries.length) {
        top += local * row;
        break;
      }
      top += section.entries.length * row;
      start += section.entries.length;
    }
    final position = _scroll.positions.last;
    final bottom = top + row;
    if (index == 0) {
      top = 0;
    } else if (index == start) {
      top -= header;
    }
    final target = math
        .max(
          math.min(position.pixels, top),
          bottom - position.viewportDimension,
        )
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    if (target != position.pixels) {
      position.jumpTo(target);
    }
  }

  void _pick(PanelQuickOpenTarget target) {
    if (_picked) return;
    _picked = true;
    Navigator.of(context).pop(target);
  }

  void _pickHighlighted() {
    if (_rows.isEmpty) return;
    _pick(_rows[_highlighted].target);
  }

  String _titleOf(_Group group, AppLocalizations appLocalizations) =>
      switch (group) {
        _Group.sections => appLocalizations.panelQuickOpenSections,
        _Group.pages => appLocalizations.panelQuickOpenManagement,
        _Group.lines => appLocalizations.panelLines,
        _Group.visitors => appLocalizations.panelVisitors,
        _Group.servers => appLocalizations.panelServers,
      };

  Widget _buildList(BuildContext context, AppLocalizations appLocalizations) {
    final header = _headerExtentOf(context);
    final row = _rowExtentOf(context);
    final count = _rows.length;
    var start = 0;
    final slivers = <Widget>[];
    for (final section in _sections) {
      final first = start;
      start += section.entries.length;
      slivers.addAll([
        SliverToBoxAdapter(
          child: _Header(
            title: _titleOf(section.group, appLocalizations),
            extent: header,
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: _inset),
          sliver: SliverPrismList(
            itemExtent: row,
            itemCount: section.entries.length,
            itemBuilder: (context, index) => _Row(
              entry: section.entries[index],
              index: first + index,
              count: count,
              highlight: _highlight,
              onHover: (index) => _highlight.value = index,
              onPick: _pick,
            ),
          ),
        ),
      ]);
    }
    return CustomScrollView(
      controller: _scroll,
      slivers: [
        ...slivers,
        SliverToBoxAdapter(
          child: SizedBox(height: _inset + context.bottomInset),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final id = widget.serverId;
    // The desktop loads lines and visitors only in their own sections, so
    // finding one by name loads them, for as long as this shows.
    _index(
      appLocalizations,
      ref.watch(panelServersProvider),
      ref.watch(panelLineListProvider(id)).value?.lines,
      ref.watch(panelVisitorsProvider(id)).value,
    );
    _sections = _matching();
    _rows = [for (final section in _sections) ...section.entries];
    if (_highlightedTarget case final target?) {
      final index = _rows.indexWhere((entry) => entry.target == target);
      _highlight.value = math.max(index, 0);
    }
    _highlightedTarget = _targetAt(_highlighted);
    return Semantics(
      namesRoute: true,
      label: appLocalizations.panelQuickOpen,
      explicitChildNodes: true,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(_inset, _inset, _inset, 4),
            child: SearchField(
              controller: _query,
              focusNode: _field,
              autofocus: true,
              fill: context.raisedSurfaceLevel.colorOf(context.colorScheme),
              hintText: appLocalizations.panelQuickOpenHint,
              onChanged: _handleChanged,
              onSubmitted: _pickHighlighted,
            ),
          ),
          Expanded(
            child: NullStatusSwitcher(
              isEmpty: _rows.isEmpty,
              isSearching: true,
              nullStatus: const NullStatus(illustration: Illustration.search),
              child: _buildList(context, appLocalizations),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.extent});

  final String title;
  final double extent;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: extent,
      child: Padding(
        padding: _headerPadding,
        child: Semantics(
          header: true,
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: context.colorScheme.onSurfaceVariant),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.entry,
    required this.index,
    required this.count,
    required this.highlight,
    required this.onHover,
    required this.onPick,
  });

  final _Entry entry;
  final int index;
  final int count;
  final ValueListenable<int> highlight;
  final ValueChanged<int> onHover;
  final ValueChanged<PanelQuickOpenTarget> onPick;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final detail = entry.detail;
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: _rowPadding),
      child: Row(
        children: [
          GlyphIcon(
            entry.glyph,
            size: _glyphSize,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: _gap),
          Expanded(
            child: Text(
              entry.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.subheadline
                  .of(context)
                  .copyWith(color: colorScheme.onSurface),
            ),
          ),
          if (detail != null) ...[
            const SizedBox(width: _gap),
            Text(
              detail,
              maxLines: 1,
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: colorScheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
    // Hover moves the highlight only when the pointer does, so a list the
    // keys scroll under a resting pointer keeps the row they chose.
    return MouseRegion(
      onHover: (_) => onHover(index),
      child: ValueListenableBuilder(
        valueListenable: highlight,
        builder: (context, value, child) {
          final lit = math.min(value, count - 1) == index;
          return Semantics(
            button: true,
            selected: lit,
            child: PressRegion(
              canRequestFocus: false,
              shape: _rowShape,
              fill: lit ? colorScheme.onSurface.opacity12 : null,
              overlay: PressRegion.pressOverlay,
              onTap: () => onPick(entry.target),
              child: child!,
            ),
          );
        },
        child: content,
      ),
    );
  }
}
