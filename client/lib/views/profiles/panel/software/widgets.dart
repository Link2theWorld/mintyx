import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const panelContentWidth = 960.0;

/// Content narrower than this is a phone's.
const panelNarrowWidth = 520.0;
const _wideWidth = 760.0;
const _cardGap = 12.0;
const _logPollInterval = Duration(seconds: 5);
const _logLineExtent = 20.0;

enum PanelTone {
  neutral,
  good,
  warn,
  bad;

  /// For how full a processor, a disk or memory is, from 0 to 1.
  static PanelTone ofLoad(double share) => switch (share) {
    >= 0.9 => bad,
    >= 0.75 => warn,
    _ => neutral,
  };

  /// Null for [neutral], which leaves a reading in its usual color.
  Color? colorOf(ColorScheme colorScheme) => switch (this) {
    neutral => null,
    good => colorScheme.success,
    warn => colorScheme.warning,
    bad => colorScheme.error,
  };

  ({Color fill, Color ink}) _containerOf(ColorScheme colorScheme) =>
      switch (this) {
        neutral => (
          fill: SurfaceLevel.inset.colorOf(colorScheme),
          ink: colorScheme.onSurfaceVariant,
        ),
        good => (
          fill: colorScheme.successContainer,
          ink: colorScheme.onSuccessContainer,
        ),
        warn => (
          fill: colorScheme.warningContainer,
          ink: colorScheme.onWarningContainer,
        ),
        bad => (
          fill: colorScheme.errorContainer,
          ink: colorScheme.onErrorContainer,
        ),
      };
}

typedef PanelSoftwareStatus = ({String text, PanelTone tone});

class PanelStatusPill extends StatelessWidget {
  const PanelStatusPill({super.key, required this.status, this.busy = false});

  final PanelSoftwareStatus status;

  /// Turns the dot into a spinner while the state is changing.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final (:fill, :ink) = status.tone._containerOf(colorScheme);
    return DecoratedBox(
      decoration: ShapeDecoration(color: fill, shape: AppShape.full),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            if (busy)
              const ActivityIndicator(size: 12)
            else
              SizedBox.square(
                dimension: 7,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: status.tone.colorOf(colorScheme) ?? ink,
                    shape: AppShape.circle,
                  ),
                ),
              ),
            Flexible(
              child: Text(
                status.text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.caption1
                    .of(context, emphasized: true)
                    .copyWith(color: ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A scrolling page of a software window: one column, no wider than reads
/// well, clear of what floats over its ends.
class PanelSoftwarePage extends StatelessWidget {
  const PanelSoftwarePage({super.key, this.gap = 16, required this.children});

  final double gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return WidthBuilder(
      builder: (context, width) {
        final side = math.max(
          context.listInsets.margin,
          (width - panelContentWidth) / 2,
        );
        return ListView(
          padding: EdgeInsets.fromLTRB(
            side,
            context.contentTopPadding,
            side,
            24 + context.bottomInset,
          ),
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: gap,
              children: children,
            ),
          ],
        );
      },
    );
  }
}

/// A card with a heading, for a chart or anything else worth a frame.
class PanelBlock extends StatelessWidget {
  const PanelBlock({
    super.key,
    required this.title,
    this.detail,
    this.trailing,
    required this.child,
  });

  final String title;
  final String? detail;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final detail = this.detail;
    return Card(
      inert: true,
      radius: AppCorner.lg,
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          title,
                          style: DashboardText.rowTitle(context),
                        ),
                      ),
                      if (detail != null)
                        Text(detail, style: DashboardText.label(context)),
                    ],
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

/// One reading on a card, with a bar under it when [share] is given.
class PanelStatCard extends StatelessWidget {
  const PanelStatCard({
    super.key,
    required this.glyph,
    required this.title,
    required this.value,
    this.unit = '',
    this.caption = '',
    this.color,
    this.share,
    this.onPressed,
  });

  final Glyph glyph;
  final String title;

  /// Null for a reading nobody could take.
  final String? value;
  final String unit;
  final String caption;

  /// The level color of a reading past its line.
  final Color? color;
  final ({int used, int total})? share;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final muted = colorScheme.onSurfaceVariant;
    final share = this.share;
    return Card(
      inert: onPressed == null,
      onPressed: onPressed,
      radius: AppCorner.lg,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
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
              if (onPressed != null)
                GlyphIcon(AppGlyphs.chevronForward, size: 14, color: muted),
            ],
          ),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: value ?? '—',
                  style: DashboardText.figure(
                    context,
                    AppTextStyle.title1,
                    color: value == null ? muted : color,
                  ),
                ),
                TextSpan(
                  text: unit,
                  style: DashboardText.unit(context, AppTextStyle.footnote),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const Spacer(),
          if (share != null) ...[
            const SizedBox(height: 10),
            ProportionBar(
              segments: [
                (value: share.used, color: color ?? colorScheme.primary),
                (
                  value: share.total - share.used,
                  color: SurfaceLevel.inset.colorOf(colorScheme),
                ),
              ],
            ),
          ],
          if (caption.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              caption,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: DashboardText.label(context),
            ),
          ],
        ],
      ),
    );
  }
}

/// Two on a phone; wider, three or four, whichever fills the last row more.
int _columnsFor(double width, int count) {
  if (width < panelNarrowWidth) {
    return 2;
  }
  if (width < _wideWidth) {
    return 3;
  }
  int empty(int columns) => (columns - count % columns) % columns;
  return empty(3) < empty(4) ? 3 : 4;
}

/// Rows of cards as tall as the tallest in them, as many across as fit. One
/// left over from pairs takes its whole row.
class PanelCardGrid extends StatelessWidget {
  const PanelCardGrid({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return WidthBuilder(
      builder: (context, width) {
        final columns = _columnsFor(width, children.length);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: _cardGap,
          children: [
            for (var start = 0; start < children.length; start += columns)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: _cardGap,
                  children: [
                    for (var index = start; index < start + columns; index++)
                      if (index < children.length)
                        Expanded(child: RepaintBoundary(child: children[index]))
                      else if (columns > 2)
                        const Spacer(),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A label and its reading over a bar [share] full, from 0 to 1.
class PanelMeter extends StatelessWidget {
  const PanelMeter({
    super.key,
    required this.label,
    required this.value,
    required this.share,
    this.detail,
    this.color,
    this.leading,
  });

  static const _steps = 10000;

  final String label;
  final String value;
  final double share;
  final String? detail;
  final Color? color;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final detail = this.detail;
    final used = (share.clamp(0.0, 1.0) * _steps).round();
    return MergeSemantics(
      child: Row(
        spacing: 12,
        children: [
          ?leading,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.subheadline.of(context),
                      ),
                    ),
                    Text(
                      value,
                      style: AppTextStyle.footnote
                          .of(context, emphasized: true)
                          .toTabular,
                    ),
                  ],
                ),
                ProportionBar(
                  segments: [
                    (value: used, color: color ?? colorScheme.primary),
                    (
                      value: _steps - used,
                      color: SurfaceLevel.inset.colorOf(colorScheme),
                    ),
                  ],
                ),
                if (detail != null)
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DashboardText.label(context),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What a page says in place of content it does not have: a picture, a line,
/// and the button that gets it going. Sits in a list or alone in the middle.
class PanelEmptyState extends StatelessWidget {
  const PanelEmptyState({
    super.key,
    this.glyph = AppGlyphs.resources,
    this.picture,
    required this.title,
    this.message,
    this.action,
  });

  final Glyph glyph;

  /// Stands in for the [glyph], such as the software's own icon.
  final Widget? picture;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final message = this.message;
    final action = this.action;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              picture ??
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: SurfaceLevel.inset.colorOf(colorScheme),
                      shape: AppShape.circle,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: GlyphIcon(
                        glyph,
                        size: 32,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: AppTextStyle.headline.of(context),
              ),
              if (message != null) ...[
                const SizedBox(height: 6),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: AppTextStyle.subheadline
                      .of(context)
                      .copyWith(color: colorScheme.onSurfaceVariant),
                ),
              ],
              if (action != null) ...[const SizedBox(height: 20), action],
            ],
          ),
        ),
      ),
    );
  }
}

/// A line about the whole page, over its content.
class PanelNotice extends StatelessWidget {
  const PanelNotice({
    super.key,
    this.tone = PanelTone.warn,
    required this.title,
    this.message,
    this.action,
    this.onDismiss,
  });

  final PanelTone tone;
  final String title;
  final String? message;
  final Widget? action;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final (:fill, :ink) = tone._containerOf(context.colorScheme);
    final message = this.message;
    final action = this.action;
    final onDismiss = this.onDismiss;
    return DecoratedBox(
      decoration: ShapeDecoration(color: fill, shape: AppShape.lg),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            GlyphIcon(
              switch (tone) {
                PanelTone.neutral => AppGlyphs.info,
                PanelTone.good => AppGlyphs.checkCircle,
                PanelTone.warn => AppGlyphs.warning,
                PanelTone.bad => AppGlyphs.error,
              },
              size: 20,
              color: ink,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: AppTextStyle.subheadline
                        .of(context, emphasized: true)
                        .copyWith(color: ink),
                  ),
                  if (message != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      message,
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(color: ink),
                    ),
                  ],
                  if (action != null) ...[const SizedBox(height: 10), action],
                ],
              ),
            ),
            if (onDismiss != null)
              IconButton(
                tooltip: context.appLocalizations.close,
                onPressed: onDismiss,
                icon: GlyphIcon(AppGlyphs.close, size: 18, color: ink),
              ),
          ],
        ),
      ),
    );
  }
}

/// A log's newest lines, read again every five seconds while in view, unless
/// the reader has scrolled back from the newest one. Fills its parent.
class PanelLogPane extends StatefulWidget {
  const PanelLogPane({
    super.key,
    required this.value,
    required this.onRefresh,
    this.toolbar = true,
    this.padding,
  });

  final AsyncValue<List<String>> value;
  final Future<void> Function() onRefresh;

  /// Off where the page's own bar copies and refreshes.
  final bool toolbar;

  /// Around the lines and the toolbar; the page's own margins if null.
  final EdgeInsets? padding;

  @override
  State<PanelLogPane> createState() => _PanelLogPaneState();
}

class _PanelLogPaneState extends State<PanelLogPane>
    with WidgetsBindingObserver, ActivePollingMixin<PanelLogPane> {
  late final ScrollController _scroll;
  var _refreshing = false;

  @override
  void initState() {
    super.initState();
    _scroll = sheetScrollController(context);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Duration get pollInterval => _logPollInterval;

  @override
  bool get pollOnStart => false;

  @override
  Future<void> poll(PollGuard isCurrent) {
    final scrolledBack = _scroll.hasClients && _scroll.offset > _logLineExtent;
    if (!widget.value.hasValue || scrolledBack) {
      return Future.value();
    }
    return widget.onRefresh();
  }

  Future<void> _refresh() async {
    restartPolling();
    setState(() => _refreshing = true);
    await widget.onRefresh().then<void>((_) {}, onError: (Object _) {});
    if (mounted) {
      setState(() => _refreshing = false);
    }
  }

  Widget _toolbar(List<String> lines) {
    final l = context.appLocalizations;
    return Row(
      children: [
        Expanded(
          child: Text(
            l.panelLogRecent(lines.length),
            style: DashboardText.label(context),
          ),
        ),
        IconButton(
          tooltip: l.panelLogCopyAll,
          onPressed: () => dialogs.copy(lines.join('\n')),
          icon: const GlyphIcon(AppGlyphs.copy, size: 20),
        ),
        IconButton(
          tooltip: l.refresh,
          onPressed: _refreshing ? null : _refresh,
          icon: const GlyphIcon(AppGlyphs.refresh, size: 20),
        ),
      ],
    );
  }

  /// A reversed list opens at the top it is read from, here the oldest line.
  void _openAtNewest() {
    if (_scroll.hasClients) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(0);
      }
    });
  }

  Widget _lines(List<String> lines) {
    _openAtNewest();
    final style = AppTextStyle.footnote.of(context).toJetBrainsMono;
    return Card(
      radius: AppCorner.xl,
      padding: EdgeInsets.zero,
      child: SelectionArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: PrismListView(
            controller: _scroll,
            reverse: true,
            shrinkWrap: true,
            padding: const EdgeInsets.all(12),
            estimatedItemExtent: _logLineExtent,
            itemCount: lines.length,
            itemBuilder: (_, index) =>
                Text(lines[lines.length - 1 - index], style: style),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PanelAsyncBody(
      value: widget.value,
      onRetry: () => unawaited(_refresh()),
      builder: (lines) => lines.isEmpty
          ? NullStatus(
              illustration: NullStatusIllustration.logs,
              label: context.appLocalizations.panelLogEmpty,
            )
          : Padding(
              padding:
                  widget.padding ??
                  context.listInsets.page().copyWith(
                    top: context.sectionsTopPadding,
                    bottom: 16 + context.bottomInset,
                  ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.toolbar) _toolbar(lines),
                  Expanded(child: _lines(lines)),
                ],
              ),
            ),
    );
  }
}
