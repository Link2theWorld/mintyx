import 'dart:async';

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/software/charts.dart';
import 'package:fl_clash/views/profiles/panel/software/vnstat_plan.dart';
import 'package:fl_clash/views/profiles/panel/software/vnstat_usage.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/views/profiles/panel/software/window.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _pollInterval = Duration(minutes: 1);

/// A plan with less than this share left is about to run out.
const _lowShare = 0.1;

class PanelVnstatWindow extends ConsumerWidget {
  const PanelVnstatWindow({
    super.key,
    required this.serverId,
    this.onOpenTerminal,
  });

  final String serverId;
  final ValueChanged<String>? onOpenTerminal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PanelSoftwareWindow(
      serverId: serverId,
      appId: 'vnstat',
      onOpenTerminal: onOpenTerminal,
      needsRunning: false,
      onRefresh: () => ref.invalidate(panelVnstatProvider(serverId)),
      tabs: [(label: '', builder: (_) => _TrafficPage(serverId: serverId))],
    );
  }
}

enum _Span { hours, days, months }

String _dayText(AppLocalizations l, DateTime at) =>
    l.panelDayOfMonth('${at.month}', at.day);

class _TrafficPage extends ConsumerStatefulWidget {
  const _TrafficPage({required this.serverId});

  final String serverId;

  @override
  ConsumerState<_TrafficPage> createState() => _TrafficPageState();
}

class _TrafficPageState extends ConsumerState<_TrafficPage>
    with WidgetsBindingObserver, ActivePollingMixin<_TrafficPage> {
  String? _nic;
  var _span = _Span.days;
  PanelTrafficPlan? _plan;

  @override
  Duration get pollInterval => _pollInterval;

  @override
  bool get pollOnStart => false;

  @override
  Future<void> poll(PollGuard isCurrent) =>
      ref.refresh(panelVnstatProvider(widget.serverId).future);

  @override
  void initState() {
    super.initState();
    unawaited(_loadPlan());
  }

  Future<void> _loadPlan() async {
    final saved = await preferences.getPanelTrafficPlan(widget.serverId);
    if (mounted) {
      setState(() => _plan = PanelTrafficPlan.fromJson(saved));
    }
  }

  Future<void> _editPlan() async {
    await showFormSheet<void>(
      context: context,
      props: panelSheetProps(context),
      builder: (_) =>
          PanelTrafficPlanForm(serverId: widget.serverId, plan: _plan),
    );
    if (mounted) {
      await _loadPlan();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = panelVnstatProvider(widget.serverId);
    return PanelSoftwareContent(
      serverId: widget.serverId,
      value: ref.watch(provider),
      onRetry: () => ref.invalidate(provider),
      builder: _page,
    );
  }

  Widget _page(PanelVnstat vnstat) {
    final l = context.appLocalizations;
    final nics = vnstat.interfaces;
    final paused = !vnstat.running;
    final internet = nics.firstWhereOrNull(
      (nic) => panelNicKind(nic.name) == PanelNicKind.internet,
    );
    final nic =
        nics.firstWhereOrNull((nic) => nic.name == _nic) ??
        internet ??
        nics.firstOrNull;
    if (nic == null) {
      return PanelSoftwarePage(
        children: [
          PanelEmptyState(
            glyph: AppGlyphs.dataUsage,
            title: paused ? l.panelTrafficPaused : l.panelTrafficEmpty,
            message: paused ? null : l.panelTrafficEmptyTip,
          ),
        ],
      );
    }
    final traffic = PanelTraffic(nic, DateTime.now());
    final plan = _plan;
    final carriesPlan =
        internet == null || panelNicKind(nic.name) == PanelNicKind.internet;
    return PanelSoftwarePage(
      children: [
        if (paused) PanelNotice(title: l.panelTrafficPaused),
        if (nics.length > 1)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _NicPicker(
              nics: nics,
              value: nic,
              onChanged: (name) => setState(() => _nic = name),
            ),
          ),
        _Totals(traffic: traffic),
        if (carriesPlan)
          plan == null
              ? _PlanInvite(onPressed: _editPlan)
              : _PlanCard(use: traffic.useOf(plan), onEdit: _editPlan),
        _History(
          traffic: traffic,
          span: _span,
          onSpan: (span) => setState(() => _span = span),
        ),
      ],
    );
  }
}

class _NicPicker extends StatelessWidget {
  const _NicPicker({
    required this.nics,
    required this.value,
    required this.onChanged,
  });

  final List<PanelTrafficInterface> nics;
  final PanelTrafficInterface value;
  final ValueChanged<String> onChanged;

  static String _use(AppLocalizations l, String name) =>
      switch (panelNicKind(name)) {
        PanelNicKind.internet => l.panelTrafficNicInternet,
        PanelNicKind.docker => l.panelTrafficNicDocker,
        PanelNicKind.tunnel => l.panelTrafficNicTunnel,
        PanelNicKind.virtual => l.panelTrafficNicVirtual,
        PanelNicKind.other => l.panelTrafficNicOther,
      };

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final secondary = context.colorScheme.onSurfaceVariant;
    return PopupAnchor(
      placement: PopupPlacement.overAnchorStart,
      targetBuilder: (open) => SizedBox(
        height: TonalButtonSize.section.button,
        child: Card(
          shape: AppShape.full,
          padding: const EdgeInsetsDirectional.only(
            start: 14,
            end: 10,
          ).resolve(Directionality.of(context)),
          onPressed: open,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Text(
                _use(l, value.name),
                style: AppTextStyle.subheadline.of(context, emphasized: true),
              ),
              Flexible(
                child: Text(
                  value.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.subheadline
                      .of(context)
                      .copyWith(color: secondary),
                ),
              ),
              GlyphIcon(AppGlyphs.picker, size: 16, color: secondary),
            ],
          ),
        ),
      ),
      popupBuilder: (_) => PopupMenu(
        items: [
          for (final nic in nics)
            PopupMenuItem(
              label: _use(l, nic.name),
              detail: nic.name,
              subtitle: (nic.rx + nic.tx).traffic.show,
              checked: nic.name == value.name,
              onPressed: () => onChanged(nic.name),
            ),
        ],
      ),
    );
  }
}

/// Today, this month and all time: three across, or on a phone the last one
/// under the other two.
class _Totals extends StatelessWidget {
  const _Totals({required this.traffic});

  final PanelTraffic traffic;

  static Widget _row(List<Widget> cards) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [for (final card in cards) Expanded(child: card)],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final PanelTraffic(:today, :month, :source, :monthForecast) = traffic;
    final todayCard = _TotalCard(
      glyph: AppGlyphs.clock,
      title: l.panelTrafficToday,
      rx: today.rx,
      tx: today.tx,
    );
    final monthCard = _TotalCard(
      glyph: AppGlyphs.dataUsage,
      title: l.panelTrafficMonth,
      rx: month.rx,
      tx: month.tx,
      note: monthForecast == null
          ? null
          : l.panelTrafficForecast(monthForecast.traffic.show),
    );
    return WidthBuilder(
      builder: (_, width) {
        final narrow = width < panelNarrowWidth;
        final totalCard = _TotalCard(
          glyph: AppGlyphs.layers,
          title: l.panelTrafficTotal,
          rx: source.rx,
          tx: source.tx,
          wide: narrow,
        );
        return narrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  _row([todayCard, monthCard]),
                  totalCard,
                ],
              )
            : _row([todayCard, monthCard, totalCard]);
      },
    );
  }
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({
    required this.glyph,
    required this.title,
    required this.rx,
    required this.tx,
    this.note,
    this.wide = false,
  });

  final Glyph glyph;
  final String title;
  final int rx;
  final int tx;
  final String? note;

  /// Puts the two directions beside the sum instead of under it.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final muted = context.colorScheme.onSurfaceVariant;
    final note = this.note;
    final sum = (rx + tx).traffic;
    final figure = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: sum.value,
            style: DashboardText.figure(context, AppTextStyle.title1),
          ),
          TextSpan(
            text: ' ${sum.unit}',
            style: DashboardText.unit(context, AppTextStyle.footnote),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    Widget direction(Glyph glyph, String label, int bytes) => Row(
      spacing: 6,
      children: [
        GlyphIcon(glyph, size: 14, color: muted),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: DashboardText.label(context),
          ),
        ),
        Text(
          bytes.traffic.show,
          style: AppTextStyle.footnote.of(context, emphasized: true).toTabular,
        ),
      ],
    );
    final directions = Column(
      spacing: 4,
      children: [
        direction(AppGlyphs.arrowDown, l.download, rx),
        direction(AppGlyphs.arrowUp, l.upload, tx),
      ],
    );
    return Card(
      inert: true,
      radius: AppCorner.lg,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 6,
            children: [
              GlyphIcon(glyph, size: 16, color: muted),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DashboardText.cardTitle(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (wide)
            Row(
              spacing: 16,
              children: [
                Expanded(child: figure),
                Expanded(child: directions),
              ],
            )
          else ...[
            figure,
            const SizedBox(height: 10),
            directions,
          ],
          if (note != null) ...[
            const SizedBox(height: 10),
            Text(note, style: DashboardText.label(context)),
          ],
        ],
      ),
    );
  }
}

class _PlanInvite extends StatelessWidget {
  const _PlanInvite({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return Card(
      inert: true,
      radius: AppCorner.lg,
      padding: const EdgeInsets.all(16),
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  l.panelTrafficPlan,
                  style: DashboardText.rowTitle(context),
                ),
                Text(
                  l.panelTrafficPlanTip,
                  style: DashboardText.label(context),
                ),
              ],
            ),
          ),
          TonalButton(
            glyph: AppGlyphs.edit,
            label: l.panelTrafficPlanSet,
            onPressed: onPressed,
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.use, required this.onEdit});

  final PanelTrafficPlanUse use;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final (:used, :guessed, :limit, :resetsAt, :runsOut, :since) = use;
    final left = limit - used;
    final tone = left < limit * _lowShare
        ? PanelTone.bad
        : runsOut != null
        ? PanelTone.warn
        : PanelTone.good;
    final color = tone.colorOf(colorScheme);
    Widget line(Glyph glyph, String text, {Color? color}) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: GlyphIcon(
            glyph,
            size: 16,
            color: color ?? colorScheme.onSurfaceVariant,
          ),
        ),
        Expanded(
          child: Text(
            text,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: color ?? colorScheme.onSurfaceVariant),
          ),
        ),
      ],
    );
    return PanelBlock(
      title: l.panelTrafficPlan,
      trailing: MinIconButtonTheme(
        child: IconButton(
          tooltip: l.edit,
          onPressed: onEdit,
          icon: GlyphIcon(
            AppGlyphs.edit,
            size: 20,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      child: Row(
        spacing: 20,
        children: [
          PanelRing(
            size: 112,
            share: left <= 0 ? 1 : left / limit,
            value: left.abs().traffic.show,
            label: left < 0 ? l.panelTrafficPlanOver : l.panelTrafficPlanLeft,
            color: color,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Text(
                  guessed
                      ? l.panelUsageAbout(used.traffic.show, limit.traffic.show)
                      : l.panelUsage(used.traffic.show, limit.traffic.show),
                  style: AppTextStyle.headline.of(context).toTabular,
                ),
                line(
                  AppGlyphs.reset,
                  l.panelVisitorNextReset(_dayText(l, resetsAt)),
                ),
                if (left <= 0)
                  line(AppGlyphs.error, l.panelTrafficPlanGone, color: color)
                else if (runsOut != null)
                  line(
                    AppGlyphs.warning,
                    l.panelTrafficPlanRunsOut(_dayText(l, runsOut)),
                    color: color,
                  )
                else
                  line(
                    AppGlyphs.checkCircle,
                    l.panelTrafficPlanEnough,
                    color: color,
                  ),
                if (since != null)
                  line(
                    AppGlyphs.info,
                    l.panelTrafficPlanSince(_dayText(l, since)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _History extends StatelessWidget {
  const _History({
    required this.traffic,
    required this.span,
    required this.onSpan,
  });

  final PanelTraffic traffic;
  final _Span span;
  final ValueChanged<_Span> onSpan;

  static String _hour(int hour) => '${hour % 24}:00';

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final slots = switch (span) {
      _Span.hours => traffic.hours,
      _Span.days => traffic.days,
      _Span.months => traffic.months,
    };
    PanelBar bar(PanelTrafficBar slot) {
      final (:at, :rx, :tx) = slot;
      final month = '${at.month}';
      final (label, title) = switch (span) {
        _Span.hours => (
          _hour(at.hour),
          '${_dayText(l, at)} ${_hour(at.hour)}–${_hour(at.hour + 1)}',
        ),
        _Span.days => ('${at.day}', _dayText(l, at)),
        _Span.months => (
          l.panelMonthName(month),
          l.panelMonthOfYear(month, at.year),
        ),
      };
      return PanelBar(label: label, title: title, values: [rx, tx]);
    }

    final sum = slots.fold(0, (sum, slot) => sum + slot.rx + slot.tx);
    return WidthBuilder(
      builder: (context, width) {
        final narrow = width < panelNarrowWidth;
        final picker = SegmentedControl<_Span>(
          size: TonalButtonSize.compact,
          stretches: narrow,
          segments: [
            (_Span.hours, l.panelTraffic24Hours),
            (_Span.days, l.panelTraffic30Days),
            (_Span.months, l.panelTraffic12Months),
          ],
          value: span,
          onChanged: onSpan,
        );
        return PanelBlock(
          title: l.panelTrafficUsed,
          detail: l.panelTrafficSum(sum.traffic.show),
          trailing: narrow ? null : picker,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              if (narrow) picker,
              PanelBarChart(
                base: 1024,
                format: (value) => value.traffic.show,
                series: [l.download, l.upload],
                bars: [for (final slot in slots) bar(slot)],
              ),
            ],
          ),
        );
      },
    );
  }
}
