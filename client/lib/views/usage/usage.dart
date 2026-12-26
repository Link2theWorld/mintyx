import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/database/usage.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/models/usage.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/usage.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar.dart';
import 'chart.dart';
import 'lists.dart';
import 'marks.dart';

const _gap = 16.0;

/// Narrower than this a list no longer holds its names.
const _listWidth = 300.0;

/// What was used by day, week, month or year, and what of it by each software,
/// server and site.
class UsageView extends ConsumerStatefulWidget {
  const UsageView({
    super.key,
    required this.segments,
    required this.onRequests,
  });

  final Widget segments;

  /// Shows the log, narrowed to what this page is narrowed to.
  final VoidCallback onRequests;

  @override
  ConsumerState<UsageView> createState() => _UsageViewState();
}

class _UsageViewState extends ConsumerState<UsageView>
    with WidgetsBindingObserver, ActivePollingMixin<UsageView> {
  var _offset = 0;
  int? _bar;
  var _filter = const UsageFilter();
  var _search = '';

  /// Where the software in [_filter] runs from.
  var _path = '';

  /// Stands while the next is read, so that the page does not blink.
  UsageReport? _shown;

  @override
  Duration get pollInterval => const Duration(seconds: 5);

  /// What was counted a moment ago shows as it is stored.
  @override
  Future<void> poll(PollGuard isCurrent) =>
      ref.read(usageRecorderProvider.notifier).store();

  void _setPeriod(UsagePeriod period) {
    ref
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(usagePeriod: period));
    setState(() {
      _offset = 0;
      _bar = null;
    });
  }

  void _move(int by) => setState(() {
    _offset += by;
    _bar = null;
  });

  void _pick(UsageDimension dimension, UsageLine line) => setState(() {
    _filter = _filter.having(dimension, line.name);
    if (dimension == UsageDimension.app) _path = line.path;
  });

  void _record(bool records) => ref
      .read(appSettingProvider.notifier)
      .update((state) => state.copyWith(recordsUsage: records));

  Future<void> _clear() async {
    final l = context.appLocalizations;
    final confirmed = await dialogs.showMessage(
      title: l.usageClear,
      message: TextSpan(text: l.usageClearTip),
      confirmText: l.usageClear,
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    await globalState.safeRun(
      ref.read(usageRecorderProvider.notifier).clear,
      title: l.usageClear,
    );
    if (!mounted) return;
    setState(() {
      _offset = 0;
      _bar = null;
      _filter = const UsageFilter();
    });
  }

  void _showRequests() {
    ref.read(requestsFilterProvider.notifier).show(_filter);
    widget.onRequests();
  }

  bool _hasEarlier(UsageRange range, int? firstDay) =>
      firstDay != null &&
      usageDayOf(range.first) > firstDay &&
      (range.period != UsagePeriod.day || _offset < usageHourlyDays - 1);

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final (records, period) = ref.watch(
      appSettingProvider.select(
        (state) => (state.recordsUsage, state.usagePeriod),
      ),
    );
    final range = UsageRange(period, _offset, DateTime.now());
    final read = ref.watch(usageReportProvider(range, _bar, _filter, _search));
    final report = _shown = read.value ?? _shown;
    final hasAny = report?.firstDay != null;
    return Stack(
      children: [
        const Positioned.fill(child: SkyBackdrop()),
        WidthBuilder(
          builder: (context, width) {
            final side = math.max(20.0, (width - trafficPageWidth) / 2);
            return Scaffold(
              backgroundColor: SkyColors.of(context).clear,
              title: l.traffic,
              searchState: hasAny
                  ? AppBarSearchState(
                      onSearch: (query) => setState(() => _search = query),
                    )
                  : null,
              menuItems: [
                if (records)
                  PopupMenuItem(
                    glyph: AppGlyphs.stop,
                    label: l.usageStop,
                    onPressed: () => _record(false),
                  )
                else
                  PopupMenuItem(
                    glyph: AppGlyphs.play,
                    label: l.usageStart,
                    onPressed: () => _record(true),
                  ),
                if (hasAny)
                  PopupMenuItem(
                    glyph: AppGlyphs.clearAll,
                    label: l.usageClear,
                    danger: true,
                    onPressed: _clear,
                  ),
              ],
              header: Padding(
                padding: EdgeInsets.fromLTRB(side, 4, side, 10),
                child: TrafficBar(
                  segments: widget.segments,
                  own: hasAny
                      ? SkySegmented<UsagePeriod>(
                          values: UsagePeriod.values,
                          selected: period,
                          labelOf: (period) => switch (period) {
                            UsagePeriod.day => l.usageDay,
                            UsagePeriod.week => l.usageWeek,
                            UsagePeriod.month => l.usageMonth,
                            UsagePeriod.year => l.usageYear,
                          },
                          onChanged: _setPeriod,
                        )
                      : null,
                ),
              ),
              body: Builder(
                builder: (context) => SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    side,
                    context.contentTopPadding,
                    side,
                    24 + context.bottomInset,
                  ),
                  child: report == null
                      ? const SizedBox.shrink()
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: _gap,
                          children: [
                            if (!records)
                              _Intro(
                                isPaused: hasAny,
                                onStart: () => _record(true),
                              ),
                            if (hasAny)
                              ..._content(report, width - side * 2)
                            else if (records)
                              const _Waiting(),
                          ],
                        ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  List<Widget> _content(UsageReport report, double width) {
    final earlier = _hasEarlier(report.range, report.firstDay);
    final shown = [
      for (final dimension in UsageDimension.values)
        if (_filter[dimension] == null &&
            report.lists[dimension]!.lines.isNotEmpty)
          dimension,
    ];
    return [
      if (!_filter.isEmpty)
        _Filters(
          filter: _filter,
          path: _path,
          onRemoved: (dimension) =>
              setState(() => _filter = _filter.having(dimension, null)),
          onRequests: _showRequests,
        ),
      _Summary(
        report: report,
        onEarlier: earlier ? () => _move(1) : null,
        onLater: _offset > 0 ? () => _move(-1) : null,
        onBar: (bar) => setState(() => _bar = bar),
      ),
      _Columns(
        width: width,
        children: [
          for (final dimension in shown)
            UsageListCard(
              key: ValueKey(dimension),
              dimension: dimension,
              lines: report.lists[dimension]!,
              onPicked: (line) => _pick(dimension, line),
            ),
        ],
      ),
    ];
  }
}

/// Set side by side where they fit.
class _Columns extends StatelessWidget {
  const _Columns({required this.width, required this.children});

  final double width;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final columns = ((width + _gap) ~/ (_listWidth + _gap)).clamp(1, 3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: _gap,
      children: [
        for (var from = 0; from < children.length; from += columns)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: _gap,
            children: [
              for (final child in children.skip(from).take(columns))
                Expanded(child: child),
            ],
          ),
      ],
    );
  }
}

class _Filters extends StatelessWidget {
  const _Filters({
    required this.filter,
    required this.path,
    required this.onRemoved,
    required this.onRequests,
  });

  final UsageFilter filter;
  final String path;
  final ValueChanged<UsageDimension> onRemoved;
  final VoidCallback onRequests;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final dimension in UsageDimension.values)
          if (filter[dimension] case final name?)
            UsageChip(
              mark: UsageMark(
                dimension: dimension,
                name: name,
                path: path,
                size: UsageChip.markSize,
              ),
              label: usageNameOf(l, dimension, name),
              selected: true,
              onRemoved: () => onRemoved(dimension),
            ),
        UsageChip(
          mark: const Padding(
            padding: EdgeInsetsDirectional.only(start: 6),
            child: GlyphIcon(AppGlyphs.requests, size: 18),
          ),
          label: l.usageSeeRequests,
          onPressed: onRequests,
        ),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.report,
    required this.onEarlier,
    required this.onLater,
    required this.onBar,
  });

  final UsageReport report;
  final VoidCallback? onEarlier;
  final VoidCallback? onLater;
  final ValueChanged<int?> onBar;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final colors = SkyColors.of(context);
    final (:range, :bar, :bars, :sum, filter: _, lists: _, firstDay: _) =
        report;
    final total = sum.total.traffic;
    final muted = AppTextStyle.subheadline
        .of(context)
        .toTabular
        .copyWith(color: colors.inkMuted);
    return SkyCard(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: l.usagePrevious,
                onPressed: onEarlier,
                icon: const GlyphIcon(AppGlyphs.chevronBack),
              ),
              Expanded(
                child: Text(
                  usageSpanLabel(range, bar),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.headline
                      .of(context)
                      .toTabular
                      .copyWith(color: colors.ink),
                ),
              ),
              IconButton(
                tooltip: l.usageNext,
                onPressed: onLater,
                icon: const GlyphIcon(AppGlyphs.chevronForward),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 24,
            runSpacing: 6,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.usageTotal, style: muted),
                  Text.rich(
                    TextSpan(
                      text: total.value,
                      children: [
                        TextSpan(
                          text: ' ${total.unit}',
                          style: AppTextStyle.title3
                              .of(context, emphasized: true)
                              .copyWith(color: colors.inkMuted),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    style: AppTextStyle.display
                        .of(context, emphasized: true)
                        .toTabular
                        .copyWith(color: colors.ink),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 16,
                  children: [
                    _Way(
                      glyph: AppGlyphs.arrowDown,
                      label: l.download,
                      bytes: sum.down,
                      style: muted,
                    ),
                    _Way(
                      glyph: AppGlyphs.arrowUp,
                      label: l.upload,
                      bytes: sum.up,
                      style: muted,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Stack(
            alignment: Alignment.center,
            children: [
              UsageChart(
                range: range,
                bars: bars,
                selected: bar,
                onSelected: onBar,
              ),
              if (sum.total == 0) Text(l.usageEmpty, style: muted),
            ],
          ),
        ],
      ),
    );
  }
}

class _Way extends StatelessWidget {
  const _Way({
    required this.glyph,
    required this.label,
    required this.bytes,
    required this.style,
  });

  final Glyph glyph;
  final String label;
  final int bytes;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 4,
    children: [
      GlyphIcon(glyph, size: 16, color: style.color),
      Text('$label ${bytes.traffic.show}', style: style),
    ],
  );
}

/// Asks before anything is kept, since what is kept tells where a person went.
class _Intro extends StatelessWidget {
  const _Intro({required this.isPaused, required this.onStart});

  static const _textWidth = 460.0;

  final bool isPaused;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final colors = SkyColors.of(context);
    final text = AppTextStyle.callout
        .of(context)
        .copyWith(color: colors.inkMuted);
    if (isPaused) {
      return SkyCard(
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 20,
          runSpacing: 12,
          children: [
            Text(l.usagePaused, style: text),
            SkyButton(label: l.usageStart, onPressed: onStart),
          ],
        ),
      );
    }
    return SkyCard(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 44),
      child: Column(
        children: [
          GlyphIcon(AppGlyphs.dataUsage, size: 44, color: colors.accent),
          const SizedBox(height: 16),
          Text(
            l.usageIntroTitle,
            textAlign: TextAlign.center,
            style: AppTextStyle.title2
                .of(context, emphasized: true)
                .copyWith(color: colors.ink),
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _textWidth),
            child: Text(l.usageIntro, textAlign: TextAlign.center, style: text),
          ),
          const SizedBox(height: 24),
          SkyButton(label: l.usageStart, onPressed: onStart),
        ],
      ),
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) {
    final colors = SkyColors.of(context);
    return SkyCard(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 44),
      child: Column(
        spacing: 16,
        children: [
          ActivityIndicator(size: 28, color: colors.accent),
          Text(
            context.appLocalizations.usageWaiting,
            textAlign: TextAlign.center,
            style: AppTextStyle.callout
                .of(context)
                .copyWith(color: colors.inkMuted),
          ),
        ],
      ),
    );
  }
}
