import 'dart:async';

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> _openRuleEditor(
  BuildContext context,
  String serverId, {
  PanelRule? rule,
}) => showFormSheet<void>(
  context: context,
  props: SheetProps(backgroundColor: SkyColors.of(context).paper),
  builder: (_) => _RuleForm(serverId: serverId, rule: rule),
);

/// The ordered rules, then where traffic none of them claims goes.
class PanelRulesView extends ConsumerStatefulWidget {
  const PanelRulesView({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<PanelRulesView> createState() => _PanelRulesViewState();
}

class _PanelRulesViewState extends ConsumerState<PanelRulesView> {
  /// The order shown until the panel has saved it and the rules reloaded.
  List<int>? _order;
  var _ordering = false;

  String get _serverId => widget.serverId;

  void _refresh() {
    ref
      ..invalidate(panelRulesProvider(_serverId))
      ..invalidate(panelExitsProvider(_serverId))
      ..invalidate(panelVisitorsProvider(_serverId))
      ..invalidate(panelLineListProvider(_serverId));
  }

  List<PanelRule> _ordered(List<PanelRule> rules) {
    final order = _order;
    if (order == null) {
      return rules;
    }
    final byId = {for (final rule in rules) rule.id: rule};
    return [for (final id in order) ?byId.remove(id), ...byId.values];
  }

  void _reorder(List<PanelRule> rules, int from, int to) {
    setState(() {
      _order = [for (final rule in rules.copyAndReorder(from, to)) rule.id];
    });
    if (!_ordering) {
      unawaited(_saveOrder());
    }
  }

  /// One order is in flight at a time; moves made meanwhile go out as one.
  Future<void> _saveOrder() async {
    _ordering = true;
    final admin = ref.read(panelAdminProvider.notifier);
    var saved = true;
    List<int>? sent;
    while (saved && mounted && _order != null && !identical(_order, sent)) {
      final ids = sent = _order!;
      saved = await panelRun(() => admin.reorderRules(_serverId, ids));
    }
    _ordering = false;
    if (mounted &&
        (!saved || !ref.read(panelRulesProvider(_serverId)).isLoading)) {
      setState(() => _order = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    ref.listen(panelRulesProvider(_serverId), (_, next) {
      if (_order != null && !_ordering && !next.isLoading) {
        setState(() => _order = null);
      }
    });
    final rules = ref.watch(panelRulesProvider(_serverId));
    return PanelBackdrop(
      child: Scaffold(
        backgroundColor: SkyColors.of(context).clear,
        title: appLocalizations.panelRules,
        canSort: (rules.value?.rules.length ?? 0) > 1,
        iconActions: [
          IconButtonData(
            glyph: AppGlyphs.add,
            tooltip: appLocalizations.panelRuleAdd,
            onPressed: rules.hasValue
                ? () => _openRuleEditor(context, _serverId)
                : null,
          ),
          IconButtonData(
            glyph: AppGlyphs.refresh,
            tooltip: appLocalizations.refresh,
            isLoading: rules.isLoading,
            onPressed: _refresh,
          ),
        ],
        body: PanelAsyncBody(
          value: rules,
          onRetry: _refresh,
          builder: (data) {
            final ordered = _ordered(data.rules);
            return _RulesBody(
              serverId: _serverId,
              rules: ordered,
              fallbackExitId: data.fallbackExitId,
              onReorder: (from, to) => _reorder(ordered, from, to),
            );
          },
        ),
      ),
    );
  }
}

/// Text, not lists, so a reload that renames nothing keeps the rule's row.
typedef _RuleNames = ({String visitors, String lines, String exit});

class _RulesBody extends ConsumerWidget {
  const _RulesBody({
    required this.serverId,
    required this.rules,
    required this.fallbackExitId,
    required this.onReorder,
  });

  final String serverId;
  final List<PanelRule> rules;
  final int? fallbackExitId;
  final void Function(int from, int to) onReorder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final visitors =
        ref.watch(panelVisitorsProvider(serverId)).value ?? const [];
    final lines = ref.watch(panelLinesProvider(serverId)).value ?? const [];
    final exits = ref.watch(panelExitsProvider(serverId)).value ?? const [];
    final visitorNames = {
      for (final visitor in visitors) visitor.id: visitor.name,
    };
    final lineNames = {for (final line in lines) line.id: line.name};
    final exitNames = {for (final exit in exits) exit.id: exit.name};
    final separator = appLocalizations.panelRuleListSeparator;
    String named(Map<int, String> names, List<int>? ids) =>
        (ids ?? const []).map((id) => names[id] ?? '#$id').join(separator);
    Widget rowAt(int index) {
      final rule = rules[index];
      final _RuleNames names = (
        visitors: named(visitorNames, rule.clientIds),
        lines: named(lineNames, rule.lineIds),
        exit: switch (rule.exitId) {
          null => '?',
          final id => exitNames[id] ?? '#$id',
        },
      );
      return MemoBuilder(
        key: ValueKey(rule.id),
        inputs: [appLocalizations, rule, index, rules.length, names],
        builder: (_) => _RuleRow(
          serverId: serverId,
          rule: rule,
          index: index,
          count: rules.length,
          names: names,
        ),
      );
    }

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: context.listInsets.page().copyWith(
            top: context.sectionsTopPadding,
            bottom: 16 + context.bottomInset,
          ),
          sliver: SliverMainAxisGroup(
            slivers: [
              if (rules.isEmpty)
                SliverToBoxAdapter(
                  child: generateSection(
                    atTop: true,
                    items: [
                      DecorationListItem(
                        title: Text(
                          appLocalizations.panelRuleEmpty,
                          style: AppTextStyle.body.of(context).toLight,
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                SliverPrismReorderableList(
                  itemCount: rules.length,
                  itemBuilder: (_, index) => rowAt(index),
                  proxyDecorator: (_, index, animation) =>
                      commonProxyDecorator(rowAt(index), index, animation),
                  onReorderItem: onReorder,
                ),
                SliverToBoxAdapter(
                  child: ListFooter(text: appLocalizations.panelRuleOrderTip),
                ),
              ],
              SliverToBoxAdapter(
                child: _Fallback(
                  serverId: serverId,
                  fallbackExitId: fallbackExitId,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// As wide as a tabular digit, so the row numbers line up.
const _figureSpace = '\u2007';

String _few(List<String> items, {int shown = 3, String separator = ' '}) =>
    items.length > shown
    ? '${items.take(shown).join(separator)} +${items.length - shown}'
    : items.join(separator);

String _conditions(PanelRule rule, AppLocalizations appLocalizations) => [
  if (rule.domains.isNotEmpty) _few(rule.domains),
  if (rule.ips.isNotEmpty) _few(rule.ips),
  if (rule.network.isNotEmpty) rule.network.toUpperCase().replaceAll(',', '+'),
  if (rule.protocols.isNotEmpty) rule.protocols.join(' '),
  if (rule.sources.isNotEmpty)
    appLocalizations.panelRuleFrom(_few(rule.sources, shown: 2)),
].join('  ');

class _RuleRow extends ConsumerWidget {
  const _RuleRow({
    required this.serverId,
    required this.rule,
    required this.index,
    required this.count,
    required this.names,
  });

  final String serverId;
  final PanelRule rule;
  final int index;
  final int count;
  final _RuleNames names;

  String get _label => rule.name.isNotEmpty ? rule.name : '#${index + 1}';

  Color _tone(Color color) =>
      rule.enabled ? color : color.withValues(alpha: color.a * 0.6);

  void _toggle(WidgetRef ref, bool enabled) {
    final admin = ref.read(panelAdminProvider.notifier);
    final input = rule.toInput().copyWith(enabled: enabled);
    unawaited(panelRun(() => admin.updateRule(serverId, rule.id, input)));
  }

  Future<void> _delete(WidgetRef ref) async {
    final appLocalizations = currentAppLocalizations;
    final admin = ref.read(panelAdminProvider.notifier);
    final confirmed = await dialogs.showMessage(
      message: TextSpan(text: appLocalizations.panelRuleDeleteTip(_label)),
      confirmText: appLocalizations.delete,
      destructive: true,
    );
    if (confirmed != true) {
      return;
    }
    await panelRun(() => admin.deleteRule(serverId, rule.id));
  }

  List<InlineSpan> _summary(
    BuildContext context,
    AppLocalizations appLocalizations, {
    required bool withConditions,
  }) {
    final error = TextStyle(color: _tone(context.colorScheme.error));
    final conditions = withConditions
        ? _conditions(rule, appLocalizations)
        : '';
    final target = switch (rule) {
      PanelRule(action: 'block') => TextSpan(
        text: appLocalizations.panelRuleBlock,
        style: error,
      ),
      PanelRule(action: 'exit') => TextSpan(
        text: appLocalizations.panelRuleToExit(names.exit),
        style: TextStyle(color: _tone(context.colorScheme.primary)),
      ),
      _ => TextSpan(text: appLocalizations.panelRuleDirect),
    };
    final parts = <InlineSpan>[
      switch (rule.clientIds) {
        null => TextSpan(text: appLocalizations.panelRuleAnyVisitor),
        [] => TextSpan(
          text: appLocalizations.panelRuleVisitorsGone,
          style: error,
        ),
        _ => TextSpan(text: names.visitors),
      },
      if (rule.lineIds case final ids?)
        ids.isEmpty
            ? TextSpan(text: appLocalizations.panelRuleLinesGone, style: error)
            : TextSpan(text: appLocalizations.panelRuleViaLines(names.lines)),
      if (conditions.isNotEmpty) TextSpan(text: conditions),
      TextSpan(
        children: [
          const TextSpan(text: '→ '),
          target,
        ],
      ),
    ];
    return [
      for (final (index, part) in parts.indexed) ...[
        if (index > 0) const TextSpan(text: '  '),
        part,
      ],
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final conditions = _conditions(rule, appLocalizations);
    final title = rule.name.isNotEmpty ? rule.name : conditions;
    final summary = _summary(
      context,
      appLocalizations,
      withConditions: rule.name.isNotEmpty || conditions.isEmpty,
    );
    final titleStyle = TextStyle(color: _tone(colorScheme.onSurface));
    final subtitleStyle = TextStyle(color: _tone(colorScheme.onSurfaceVariant));
    return SortableItem(
      index: index,
      child: ContextMenuRegion(
        menuItems: [
          PopupMenuItem(
            glyph: AppGlyphs.edit,
            label: appLocalizations.edit,
            onPressed: () => _openRuleEditor(context, serverId, rule: rule),
          ),
          PopupMenuItem(
            danger: true,
            glyph: AppGlyphs.delete,
            label: appLocalizations.delete,
            onPressed: () => _delete(ref),
          ),
        ],
        child: ItemPositionProvider(
          position: ItemPosition.get(index, count),
          child: DecorationListItem(
            contentPadding: EdgeInsetsDirectional.only(
              start: context.listInsets.leading,
              end: context.listInsets.trailing - Switch.edgeInset,
            ),
            leading: Text(
              '${index + 1}'.padLeft('$count'.length, _figureSpace),
              style: subtitleStyle.toTabular,
            ),
            title: title.isEmpty
                ? Text.rich(
                    TextSpan(children: summary),
                    style: titleStyle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  )
                : Text(
                    title,
                    style: titleStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
            subtitle: title.isEmpty
                ? null
                : Text.rich(
                    TextSpan(children: summary),
                    style: subtitleStyle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
            trailing: Switch(
              value: rule.enabled,
              semanticLabel: _label,
              onChanged: (enabled) => _toggle(ref, enabled),
            ),
            onPressed: () => _openRuleEditor(context, serverId, rule: rule),
          ),
        ),
      ),
    );
  }
}

class _Fallback extends ConsumerWidget {
  const _Fallback({required this.serverId, required this.fallbackExitId});

  final String serverId;
  final int? fallbackExitId;

  void _select(WidgetRef ref, int? exitId) {
    if (exitId == fallbackExitId) {
      return;
    }
    final admin = ref.read(panelAdminProvider.notifier);
    unawaited(panelRun(() => admin.setFallbackExit(serverId, exitId)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final exits = ref.watch(panelExitsProvider(serverId));
    final names = {
      for (final exit in exits.value ?? const []) exit.id: exit.name,
    };
    final fallback = fallbackExitId;
    return generateSection(
      title: appLocalizations.panelRuleFallbackTitle,
      footer: appLocalizations.panelRuleFallbackTip,
      items: [
        ListItem<int?>.options(
          title: Text(appLocalizations.panelRuleFallback),
          options: [
            null,
            ...names.keys,
            if (fallback != null && !names.containsKey(fallback)) fallback,
          ],
          value: fallback,
          sectionStarts: {?names.keys.firstOrNull},
          textBuilder: (id) => id == null
              ? appLocalizations.panelRuleFallbackDirect
              : names[id] ?? '#$id',
          onChanged: (id) => _select(ref, id),
        ),
        if (!exits.hasValue && exits.hasError)
          panelSectionNote(context, error: exits.error),
      ],
    );
  }
}

typedef _Target = ({String action, int? exitId});

const _Target _direct = (action: 'direct', exitId: null);
const _Target _block = (action: 'block', exitId: null);

enum _RuleField {
  name,
  visitors,
  lines,
  domains,
  ips,
  network,
  protocols,
  sources,
  target,
}

_RuleField? _ruleFieldOf(String field) => switch (field) {
  'name' => _RuleField.name,
  'clientIds' => _RuleField.visitors,
  'lineIds' => _RuleField.lines,
  'domains' => _RuleField.domains,
  'ips' => _RuleField.ips,
  'network' => _RuleField.network,
  'protocols' => _RuleField.protocols,
  'sources' => _RuleField.sources,
  'action' || 'exitId' => _RuleField.target,
  _ => null,
};

typedef _Issue = ({_RuleField? field, String message});

const _protocolLabels = {
  'http': 'HTTP',
  'tls': 'TLS (HTTPS)',
  'quic': 'QUIC',
  'bittorrent': 'BitTorrent',
};

const _networks = ['', 'tcp', 'udp', 'tcp,udp'];

List<String> _entries(String text) => [
  for (final line in text.split('\n'))
    if (line.trim() case final entry when entry.isNotEmpty) entry,
];

typedef _Choice = ({int id, String name});

typedef _ChoicesOf = AsyncValue<List<_Choice>> Function(WidgetRef ref);

AsyncValue<List<_Choice>> _visitorChoices(WidgetRef ref, String serverId) => ref
    .watch(panelVisitorsProvider(serverId))
    .whenData(
      (visitors) => [
        for (final visitor in visitors) (id: visitor.id, name: visitor.name),
      ],
    );

AsyncValue<List<_Choice>> _lineChoices(WidgetRef ref, String serverId) => ref
    .watch(panelLinesProvider(serverId))
    .whenData(
      (lines) => [
        for (final line in lines)
          if (!line.isForward) (id: line.id, name: line.name),
      ],
    );

/// Every choice, then the chosen ids the panel no longer has.
List<_Choice> _withUnknown(List<_Choice> choices, Iterable<int> selected) {
  final known = {for (final choice in choices) choice.id};
  return [
    ...choices,
    for (final id in selected)
      if (!known.contains(id)) (id: id, name: '#$id'),
  ];
}

class _RuleForm extends ConsumerStatefulWidget {
  const _RuleForm({required this.serverId, this.rule});

  final String serverId;
  final PanelRule? rule;

  @override
  ConsumerState<_RuleForm> createState() => _RuleFormState();
}

class _RuleFormState extends ConsumerState<_RuleForm> {
  late final TextEditingController _name;
  late final TextEditingController _domains;
  late final TextEditingController _ips;
  late final TextEditingController _sources;
  late bool _enabled;
  late bool _anyVisitor;
  late final Set<int> _visitorIds;
  late bool _anyLine;
  late final Set<int> _lineIds;
  late String _network;
  late final Set<String> _protocols;
  late _Target _target;
  var _attempted = false;
  var _saving = false;
  Object? _error;

  /// A rule whose visitors were all deleted saves back as matching no one,
  /// which the panel takes only from a rule that already did.
  bool get _keepsNoVisitors => widget.rule?.clientIds?.isEmpty ?? false;

  bool get _keepsNoLines => widget.rule?.lineIds?.isEmpty ?? false;

  @override
  void initState() {
    super.initState();
    final rule = widget.rule;
    _name = TextEditingController(text: rule?.name);
    _domains = TextEditingController(text: rule?.domains.join('\n'));
    _ips = TextEditingController(text: rule?.ips.join('\n'));
    _sources = TextEditingController(text: rule?.sources.join('\n'));
    _enabled = rule?.enabled ?? true;
    _anyVisitor = rule?.clientIds == null;
    _visitorIds = {...?rule?.clientIds};
    _anyLine = rule?.lineIds == null;
    _lineIds = {...?rule?.lineIds};
    _network = rule?.network ?? '';
    _protocols = {...?rule?.protocols};
    _target = switch (rule) {
      null => (action: 'exit', exitId: null),
      PanelRule(action: 'exit', :final exitId) => (
        action: 'exit',
        exitId: exitId,
      ),
      PanelRule(:final action) => (action: action, exitId: null),
    };
  }

  @override
  void dispose() {
    _name.dispose();
    _domains.dispose();
    _ips.dispose();
    _sources.dispose();
    super.dispose();
  }

  PanelRuleInput get _input => PanelRuleInput(
    name: _name.text.trim(),
    enabled: _enabled,
    clientIds: _anyVisitor ? null : (_visitorIds.toList()..sort()),
    lineIds: _anyLine ? null : (_lineIds.toList()..sort()),
    domains: _entries(_domains.text),
    ips: _entries(_ips.text),
    network: _network,
    protocols: [
      for (final protocol in panelRuleProtocols)
        if (_protocols.contains(protocol)) protocol,
    ],
    sources: _entries(_sources.text),
    action: _target.action,
    exitId: _target.exitId,
  );

  _Issue? _draftIssue(AppLocalizations appLocalizations) {
    if (!_anyVisitor && _visitorIds.isEmpty && !_keepsNoVisitors) {
      return (
        field: _RuleField.visitors,
        message: appLocalizations.panelRulePickVisitor,
      );
    }
    if (!_anyLine && _lineIds.isEmpty && !_keepsNoLines) {
      return (
        field: _RuleField.lines,
        message: appLocalizations.panelRulePickLine,
      );
    }
    if (_target.action == 'exit' && _target.exitId == null) {
      return (
        field: _RuleField.target,
        message: appLocalizations.panelRulePickExit,
      );
    }
    final input = _input;
    if (input.clientIds == null &&
        input.lineIds == null &&
        input.domains.isEmpty &&
        input.ips.isEmpty &&
        input.network.isEmpty &&
        input.protocols.isEmpty &&
        input.sources.isEmpty) {
      return (field: null, message: appLocalizations.panelRuleNeedCondition);
    }
    return null;
  }

  _Issue? _issue(AppLocalizations appLocalizations) {
    if (_error case final error?) {
      return (
        field: _ruleFieldOf(panelErrorField(error)),
        message: panelErrorMessage(error),
      );
    }
    return _attempted ? _draftIssue(appLocalizations) : null;
  }

  void _update(VoidCallback change) {
    setState(() {
      change();
      _error = null;
    });
  }

  void _textChanged(String _) {
    if (_attempted || _error != null) {
      setState(() => _error = null);
    }
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    if (_draftIssue(context.appLocalizations) != null) {
      setState(() {
        _attempted = true;
        _error = null;
      });
      return;
    }
    final input = _input;
    final admin = ref.read(panelAdminProvider.notifier);
    final serverId = widget.serverId;
    final rule = widget.rule;
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await panelFormChange(
      () => rule == null
          ? admin.createRule(serverId, input)
          : admin.updateRule(serverId, rule.id, input),
    );
    if (!mounted) {
      return;
    }
    if (error == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _saving = false;
      _attempted = true;
      _error = error;
    });
  }

  Widget _picker<T>({
    required String title,
    required bool invalid,
    required List<T> options,
    required T value,
    required String Function(T option) label,
    required ValueChanged<T> onChanged,
    Set<T> sectionStarts = const {},
  }) {
    PopupOpen? openMenu;
    return FormRow(
      title: title,
      invalid: invalid,
      onPressed: () => openMenu?.call(),
      trailing: PopupAnchor(
        targetBuilder: (open) {
          openMenu = open;
          return Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Flexible(
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: context.colorScheme.onSurfaceVariant),
                  child: PopupValueText(
                    label(value),
                    alignment: AlignmentDirectional.centerEnd,
                  ),
                ),
              ),
              const GlyphIcon(AppGlyphs.picker),
            ],
          );
        },
        popupBuilder: (_) => PopupMenu(
          items: [
            for (final option in options)
              PopupMenuItem(
                label: label(option),
                checked: option == value,
                section: sectionStarts.contains(option)
                    ? const PopupMenuSection()
                    : null,
                onPressed: () => onChanged(option),
              ),
          ],
        ),
      ),
    );
  }

  void _choose({
    required String title,
    required _ChoicesOf choicesOf,
    required void Function(WidgetRef ref) onRetry,
    required Set<int> selected,
  }) {
    unawaited(
      showNestedSheet<void>(
        context,
        builder: (_) => _ChoiceSheet(
          title: title,
          choicesOf: choicesOf,
          onRetry: onRetry,
          selected: {...selected},
          onChanged: (id, chosen) {
            if (mounted) {
              _update(() => chosen ? selected.add(id) : selected.remove(id));
            }
          },
        ),
      ),
    );
  }

  Widget _chosenRow({
    required String title,
    required bool invalid,
    required List<_Choice>? choices,
    required Set<int> selected,
    required VoidCallback onPressed,
  }) {
    final names = [
      for (final choice in _withUnknown(choices ?? const [], selected))
        if (selected.contains(choice.id)) choice.name,
    ];
    return FormRow(
      title: title,
      invalid: invalid,
      onPressed: onPressed,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Flexible(
            child: Text(
              _few(
                names,
                shown: 2,
                separator: context.appLocalizations.panelRuleListSeparator,
              ),
              style: TextStyle(color: context.colorScheme.onSurfaceVariant),
            ),
          ),
          const GlyphIcon(AppGlyphs.chevronForward),
        ],
      ),
    );
  }

  Widget _list({
    required String title,
    required String footer,
    required TextEditingController controller,
    required String hint,
    required bool invalid,
  }) {
    return generateSection(
      title: title,
      footer: footer,
      items: [
        DecorationListItem(
          invalid: invalid,
          title: TextField(
            controller: controller,
            minLines: 2,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            autocorrect: false,
            style: AppTextStyle.body.of(context).toJetBrainsMono,
            onChanged: _textChanged,
            decoration: InputDecoration.collapsed(
              border: const NoInputBorder(),
              hintText: hint,
            ),
          ),
        ),
      ],
    );
  }

  String _targetLabel(
    AppLocalizations appLocalizations,
    Map<int, String> exits,
    _Target target,
  ) => switch (target) {
    (action: 'direct', exitId: _) => appLocalizations.panelRuleDirect,
    (action: 'block', exitId: _) => appLocalizations.panelRuleBlock,
    (action: _, exitId: null) => appLocalizations.panelRuleChooseExit,
    (action: _, exitId: final int id) => appLocalizations.panelRuleToExit(
      exits[id] ?? '#$id',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final issue = _issue(appLocalizations);
    final field = issue?.field;
    final serverId = widget.serverId;
    final visitors = _visitorChoices(ref, serverId).value;
    final lines = _lineChoices(ref, serverId).value;
    final exits = ref.watch(panelExitsProvider(serverId));
    final exitNames = {
      for (final exit in exits.value ?? const <PanelExit>[]) exit.id: exit.name,
    };
    final exitTargets = [
      for (final id in exitNames.keys) (action: 'exit', exitId: id),
    ];
    final current = _target;
    return FormPage(
      title: widget.rule == null
          ? appLocalizations.panelRuleNew
          : appLocalizations.panelRuleEdit,
      onSave: _save,
      saving: _saving,
      error: issue?.message,
      children: [
        generateSection(
          footer: appLocalizations.panelRuleNameTip,
          items: [
            FormRow(
              title: appLocalizations.name,
              invalid: field == _RuleField.name,
              trailing: FormRowTextField(
                controller: _name,
                hintText: appLocalizations.optional,
                textInputAction: TextInputAction.next,
                inputFormatters: [
                  FilteringTextInputFormatter.singleLineFormatter,
                  ...TextInputLimits.limit(TextInputLimits.name),
                ],
                onChanged: _textChanged,
              ),
            ),
          ],
        ),
        generateSection(
          footer: !_anyVisitor && _visitorIds.isEmpty && _keepsNoVisitors
              ? appLocalizations.panelRuleVisitorsGone
              : null,
          items: [
            _picker<bool>(
              title: appLocalizations.panelRuleVisitors,
              invalid: _anyVisitor && field == _RuleField.visitors,
              options: const [true, false],
              value: _anyVisitor,
              label: (any) => any
                  ? appLocalizations.panelRuleAnyVisitor
                  : appLocalizations.panelRuleChosen,
              onChanged: (any) => _update(() => _anyVisitor = any),
            ),
            if (!_anyVisitor)
              _chosenRow(
                title: appLocalizations.panelRuleChooseVisitors,
                invalid: field == _RuleField.visitors,
                choices: visitors,
                selected: _visitorIds,
                onPressed: () => _choose(
                  title: appLocalizations.panelRuleChooseVisitors,
                  choicesOf: (ref) => _visitorChoices(ref, serverId),
                  onRetry: (ref) =>
                      ref.invalidate(panelVisitorsProvider(serverId)),
                  selected: _visitorIds,
                ),
              ),
          ],
        ),
        generateSection(
          footer: !_anyLine && _lineIds.isEmpty && _keepsNoLines
              ? appLocalizations.panelRuleLinesGone
              : null,
          items: [
            _picker<bool>(
              title: appLocalizations.panelRuleLines,
              invalid: _anyLine && field == _RuleField.lines,
              options: const [true, false],
              value: _anyLine,
              label: (any) => any
                  ? appLocalizations.panelRuleAnyLine
                  : appLocalizations.panelRuleChosen,
              onChanged: (any) => _update(() => _anyLine = any),
            ),
            if (!_anyLine)
              _chosenRow(
                title: appLocalizations.panelRuleChooseLines,
                invalid: field == _RuleField.lines,
                choices: lines,
                selected: _lineIds,
                onPressed: () => _choose(
                  title: appLocalizations.panelRuleChooseLines,
                  choicesOf: (ref) => _lineChoices(ref, serverId),
                  onRetry: (ref) =>
                      ref.invalidate(panelLineListProvider(serverId)),
                  selected: _lineIds,
                ),
              ),
          ],
        ),
        _list(
          title: appLocalizations.panelRuleDomains,
          footer: appLocalizations.panelRuleDomainsTip,
          controller: _domains,
          hint: 'geosite:openai',
          invalid: field == _RuleField.domains,
        ),
        _list(
          title: appLocalizations.panelRuleIps,
          footer: appLocalizations.panelRuleIpsTip,
          controller: _ips,
          hint: '203.0.113.0/24',
          invalid: field == _RuleField.ips,
        ),
        generateSection(
          items: [
            _picker<String>(
              title: appLocalizations.panelRuleNetwork,
              invalid: field == _RuleField.network,
              options: [
                ..._networks,
                if (!_networks.contains(_network)) _network,
              ],
              value: _network,
              label: (network) => switch (network) {
                '' => appLocalizations.panelRuleNetworkAny,
                'tcp,udp' => appLocalizations.panelRuleNetworkBoth,
                _ => network.toUpperCase(),
              },
              onChanged: (network) => _update(() => _network = network),
            ),
          ],
        ),
        generateSection(
          title: appLocalizations.panelRuleProtocols,
          footer: appLocalizations.panelRuleProtocolsTip,
          items: [
            for (final protocol in panelRuleProtocols)
              ListItem.checkbox(
                title: Text(_protocolLabels[protocol] ?? protocol),
                value: _protocols.contains(protocol),
                onChanged: (checked) => _update(
                  () => checked == true
                      ? _protocols.add(protocol)
                      : _protocols.remove(protocol),
                ),
              ),
          ],
        ),
        _list(
          title: appLocalizations.panelRuleSources,
          footer: appLocalizations.panelRuleSourcesTip,
          controller: _sources,
          hint: '198.51.100.7',
          invalid: field == _RuleField.sources,
        ),
        generateSection(
          footer:
              exits.hasValue && exitNames.isEmpty && current.action == 'exit'
              ? appLocalizations.panelRuleNoExits
              : null,
          items: [
            _picker<_Target>(
              title: appLocalizations.panelRuleSendTo,
              invalid: field == _RuleField.target,
              options: [
                _direct,
                _block,
                ...exitTargets,
                if (current.exitId case final id?
                    when !exitNames.containsKey(id))
                  current,
              ],
              value: current,
              label: (target) =>
                  _targetLabel(appLocalizations, exitNames, target),
              sectionStarts: {?exitTargets.firstOrNull},
              onChanged: (target) => _update(() => _target = target),
            ),
            if (!exits.hasValue) panelSectionNote(context, error: exits.error),
          ],
        ),
        generateSection(
          footer: appLocalizations.panelRuleChecked,
          items: [
            FormRow(
              title: appLocalizations.panelRuleEnabled,
              onPressed: () => _update(() => _enabled = !_enabled),
              trailing: Switch(
                value: _enabled,
                onChanged: (enabled) => _update(() => _enabled = enabled),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ChoiceSheet extends ConsumerStatefulWidget {
  const _ChoiceSheet({
    required this.title,
    required this.choicesOf,
    required this.onRetry,
    required this.selected,
    required this.onChanged,
  });

  final String title;
  final _ChoicesOf choicesOf;
  final void Function(WidgetRef ref) onRetry;
  final Set<int> selected;
  final void Function(int id, bool chosen) onChanged;

  @override
  ConsumerState<_ChoiceSheet> createState() => _ChoiceSheetState();
}

class _ChoiceSheetState extends ConsumerState<_ChoiceSheet> {
  late final _selected = {...widget.selected};
  var _query = SearchQuery('');

  void _toggle(int id) {
    final chosen = !_selected.contains(id);
    setState(() => chosen ? _selected.add(id) : _selected.remove(id));
    widget.onChanged(id, chosen);
  }

  Widget _row(_Choice choice) {
    final isSelected = _selected.contains(choice.id);
    return MemoBuilder(
      inputs: [choice, isSelected],
      builder: (_) => DecorationListItem(
        isSelected: isSelected,
        onPressed: () => _toggle(choice.id),
        title: TooltipText(
          text: Text(choice.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        trailing: isSelected ? const SelectionCheck() : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final value = widget.choicesOf(ref);
    final all = _withUnknown(value.value ?? const [], widget.selected);
    final shown = all.whereMatches(_query, (choice) => [choice.name]).toList();
    return Scaffold(
      title: widget.title,
      searchState: _query.isNotEmpty || all.length >= sheetSearchMinItemCount
          ? AppBarSearchState(
              onSearch: (query) => setState(() => _query = SearchQuery(query)),
            )
          : null,
      body: Builder(
        builder: (context) => PanelAsyncBody(
          value: value,
          onRetry: () => widget.onRetry(ref),
          builder: (_) => NullStatusSwitcher(
            isEmpty: shown.isEmpty,
            isSearching: _query.isNotEmpty,
            nullStatus: NullStatus(
              label: appLocalizations.noData,
              illustration: NullStatusIllustration.data,
            ),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: context.listInsets.page().copyWith(
                    top: context.sectionsTopPadding,
                    bottom: 20 + context.bottomInset,
                  ),
                  sliver: generateSliverSection(
                    atTop: true,
                    items: shown,
                    itemBuilder: _row,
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
