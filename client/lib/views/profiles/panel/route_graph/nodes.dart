import 'dart:async';

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/exits.dart';
import 'package:fl_clash/views/profiles/panel/exits_form.dart';
import 'package:fl_clash/views/profiles/panel/lines.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _flaggedRegions = {'jp', 'kr', 'hk', 'tw', 'sg', 'us', 'eu'};
final _flag = RegExp(r'\p{RI}\p{RI}', unicode: true);

/// The flag [exit] goes by: the one in its name, or else its region's.
String? _exitFlag(PanelExit exit) =>
    _flag.stringMatch(exit.name) ??
    (_flaggedRegions.contains(exit.region) ? exit.region : null);

String routeExitName(PanelExit exit) {
  final bare = exit.name.replaceAll(_flag, '').trim();
  return bare.isEmpty ? exit.name.nodeFlags : bare;
}

PanelExitLatency? _latencyOf(PanelExitLatencies? latencies, int id) =>
    latencies?.exits.firstWhereOrNull((latency) => latency.id == id);

/// The round picture a node starts with.
class _NodeDisc extends StatelessWidget {
  const _NodeDisc({
    required this.glyph,
    this.flag,
    this.muted = false,
    this.size = 32,
  });

  final Glyph glyph;
  final String? flag;
  final bool muted;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final flag = this.flag;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: SurfaceLevel.inset.colorOf(colorScheme),
        shape: AppShape.circle,
      ),
      child: SizedBox.square(
        dimension: size,
        child: flag != null
            ? RoundFlag(country: flag, size: size)
            : Center(
                child: GlyphIcon(
                  glyph,
                  size: size * 0.56,
                  fill: 1,
                  color: muted
                      ? colorScheme.onSurfaceVariant.opacity60
                      : colorScheme.primary,
                ),
              ),
      ),
    );
  }
}

/// A node of the graph. It takes no presses itself: the graph around it tells
/// a tap from a drag, and [onPressed] is only for a screen reader.
class RouteNodeTile extends StatelessWidget {
  const RouteNodeTile._({
    required this.glyph,
    this.flag,
    required this.title,
    this.caption,
    this.muted = false,
    this.level = SurfaceLevel.card,
    this.hasPort = false,
    this.fits = false,
    required this.compact,
    this.onPressed,
  });

  factory RouteNodeTile.line(
    BuildContext context,
    PanelLine line, {
    required bool pending,
    required bool compact,
    VoidCallback? onPressed,
  }) => RouteNodeTile._(
    glyph: panelLineGlyph(line.protocol),
    title: line.name.nodeFlags,
    caption: pending
        ? _PendingCaption(style: _captionStyle(compact))
        : line.enabled
        ? null
        : _Caption(
            context.appLocalizations.disabled,
            style: _captionStyle(compact),
          ),
    muted: !line.enabled,
    level: SurfaceLevel.block,
    hasPort: !compact,
    compact: compact,
    onPressed: onPressed,
  );

  factory RouteNodeTile.exit(
    PanelExit exit, {
    required String serverId,
    required bool pending,
    required bool compact,
    VoidCallback? onPressed,
  }) => RouteNodeTile._(
    glyph: ProtocolGlyphs.of(exit.summary.protocol),
    flag: _exitFlag(exit),
    title: routeExitName(exit),
    caption: pending
        ? _PendingCaption(style: _captionStyle(compact))
        : RouteExitLatency(
            serverId: serverId,
            exitId: exit.id,
            style: _captionStyle(compact),
          ),
    hasPort: !compact,
    compact: compact,
    onPressed: onPressed,
  );

  factory RouteNodeTile.visitors(
    BuildContext context, {
    required int? count,
    required bool compact,
    VoidCallback? onPressed,
  }) => RouteNodeTile._(
    glyph: AppGlyphs.devices,
    title: context.appLocalizations.panelVisitors,
    caption: count == null
        ? null
        : _Caption('$count', style: _captionStyle(compact)),
    fits: true,
    compact: compact,
    onPressed: onPressed,
  );

  factory RouteNodeTile.internet(
    BuildContext context, {
    required bool compact,
    VoidCallback? onPressed,
  }) => RouteNodeTile._(
    glyph: AppGlyphs.proxies,
    title: context.appLocalizations.internet,
    fits: true,
    compact: compact,
    onPressed: onPressed,
  );

  final Glyph glyph;
  final String? flag;
  final String title;
  final Widget? caption;
  final bool muted;
  final SurfaceLevel level;

  /// Whether a wire can be drawn from its right side.
  final bool hasPort;

  /// Whether the title shrinks to its one line instead of being cut short.
  final bool fits;

  /// For the graph in columns, on a phone.
  final bool compact;
  final VoidCallback? onPressed;

  static const _portSize = 16.0;

  static AppTextStyle _captionStyle(bool compact) =>
      compact ? AppTextStyle.caption1 : AppTextStyle.footnote;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final fill = level.colorOf(colorScheme);
    final caption = this.caption;
    final titleStyle =
        (compact ? AppTextStyle.footnote : AppTextStyle.subheadline)
            .of(context, emphasized: true)
            .copyWith(
              color: muted
                  ? colorScheme.onSurfaceVariant
                  : colorScheme.onSurface,
            );
    return MergeSemantics(
      child: Semantics(
        button: onPressed != null,
        onTap: onPressed,
        child: Stack(
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: ShapeDecoration(color: fill, shape: AppShape.lg),
              child: Padding(
                padding: EdgeInsets.only(
                  left: compact ? 8 : 12,
                  right: hasPort ? 16 : 8,
                ),
                child: Row(
                  spacing: compact ? 8 : 10,
                  children: [
                    _NodeDisc(
                      glyph: glyph,
                      flag: flag,
                      muted: muted,
                      size: compact ? 28 : 34,
                    ),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (fits)
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(title, style: titleStyle),
                            )
                          else
                            EmojiText(
                              title,
                              maxLines: caption == null ? 2 : 1,
                              overflow: TextOverflow.ellipsis,
                              style: titleStyle,
                            ),
                          ?caption,
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (hasPort)
              Align(
                alignment: Alignment.centerRight,
                child: FractionalTranslation(
                  translation: const Offset(0.5, 0),
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      color: colorScheme.primary,
                      shape: CircleBorder(
                        side: BorderSide(color: fill, width: 3),
                      ),
                    ),
                    child: const SizedBox.square(dimension: _portSize),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption(this.text, {required this.style, this.color});

  final String text;
  final AppTextStyle style;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style
          .of(context)
          .copyWith(color: color ?? context.colorScheme.onSurfaceVariant),
    );
  }
}

class _PendingCaption extends StatelessWidget {
  const _PendingCaption({required this.style});

  final AppTextStyle style;

  @override
  Widget build(BuildContext context) {
    return _Caption(
      context.appLocalizations.panelExitRoutingPending,
      style: style,
      color: context.colorScheme.warning,
    );
  }
}

class RouteExitLatency extends ConsumerWidget {
  const RouteExitLatency({
    super.key,
    required this.serverId,
    required this.exitId,
    required this.style,
  });

  final String serverId;
  final int exitId;
  final AppTextStyle style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (refreshing, latency) = ref.watch(
      panelExitLatenciesProvider(serverId).select(
        (value) =>
            (value.value?.refreshing ?? false, _latencyOf(value.value, exitId)),
      ),
    );
    return PanelExitLatencyText(
      latency: latency,
      refreshing: refreshing,
      style: style,
    );
  }
}

/// Where the first line or exit goes once there is one.
class RouteGhostTile extends StatelessWidget {
  const RouteGhostTile({
    super.key,
    required this.label,
    required this.level,
    required this.onPressed,
  });

  final String label;
  final SurfaceLevel level;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return MergeSemantics(
      child: Semantics(
        button: true,
        onTap: onPressed,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: level.colorOf(colorScheme),
            shape: AppShape.lg,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 6,
              children: [
                GlyphIcon(AppGlyphs.add, size: 18, color: colorScheme.primary),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.footnote
                        .of(context, emphasized: true)
                        .copyWith(color: colorScheme.primary),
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

/// The head of the frame that holds the lines.
class RouteServerHeader extends StatelessWidget {
  const RouteServerHeader({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final color = context.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Row(
        spacing: 6,
        children: [
          GlyphIcon(AppGlyphs.dns, size: 16, color: color),
          Expanded(
            child: EmojiText(
              name.nodeFlags,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.footnote
                  .of(context, emphasized: true)
                  .copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// What a tapped line or exit says about itself, and what can be done to it.
class RouteNodeDetails extends ConsumerWidget {
  const RouteNodeDetails.line({
    super.key,
    required this.server,
    required PanelLine this.line,
    required this.onCut,
    required this.onClose,
  }) : exit = null;

  const RouteNodeDetails.exit({
    super.key,
    required this.server,
    required PanelExit this.exit,
    required this.onCut,
    required this.onClose,
  }) : line = null;

  final PanelServer server;
  final PanelLine? line;
  final PanelExit? exit;

  /// Null while its traffic already goes straight out.
  final VoidCallback? onCut;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final level = SurfaceLevel.floatingOf(colorScheme);
    final (line, exit) = (this.line, this.exit);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: level.colorOf(colorScheme),
        shape: AppShape.xl,
        shadows: dockShadows(colorScheme),
      ),
      child: SurfaceScope(
        level: level,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                spacing: 10,
                children: [
                  if (line != null)
                    _NodeDisc(glyph: panelLineGlyph(line.protocol))
                  else if (exit != null)
                    _NodeDisc(
                      glyph: ProtocolGlyphs.of(exit.summary.protocol),
                      flag: _exitFlag(exit),
                    ),
                  Expanded(
                    child: EmojiText(
                      line?.name.nodeFlags ?? routeExitName(exit!),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.headline.of(context),
                    ),
                  ),
                  IconButton(
                    tooltip: l.close,
                    onPressed: onClose,
                    icon: const GlyphIcon(AppGlyphs.close, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (line != null) ...[
                _Fact(
                  label: l.protocol,
                  value: Text(panelProtocolLabel(line.protocol, l)),
                ),
                _Fact(label: l.port, value: Text('${line.port}')),
                _LineSwitch(server: server, line: line),
              ] else if (exit != null) ...[
                _Fact(
                  label: l.address,
                  value: Text(panelExitAddress(l, exit.summary)),
                ),
                _Fact(
                  label: l.delay,
                  value: RouteExitLatency(
                    serverId: server.id,
                    exitId: exit.id,
                    style: AppTextStyle.subheadline,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                spacing: 8,
                children: [
                  if (onCut != null)
                    Expanded(
                      child: _CardButton(
                        glyph: AppGlyphs.cut,
                        label: l.disconnect,
                        onPressed: onCut,
                      ),
                    ),
                  Expanded(
                    child: _CardButton(
                      glyph: AppGlyphs.edit,
                      label: l.edit,
                      onPressed: () => unawaited(
                        line != null
                            ? openPanelLineEditor(context, server, line: line)
                            : openPanelExitEditor(
                                context,
                                server.id,
                                exit: exit,
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Takes the width it is given, and shrinks a label too long for it.
class _CardButton extends StatelessWidget {
  const _CardButton({
    required this.glyph,
    required this.label,
    required this.onPressed,
  });

  final Glyph glyph;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return WidthBuilder(
      builder: (_, width) => FittedBox(
        fit: BoxFit.scaleDown,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: width),
          child: TonalButton(glyph: glyph, label: label, onPressed: onPressed),
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final style = AppTextStyle.subheadline.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        spacing: 16,
        children: [
          Text(
            label,
            style: style.copyWith(color: colorScheme.onSurfaceVariant),
          ),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: DefaultTextStyle(
                style: style.toTabular.copyWith(color: colorScheme.onSurface),
                textAlign: TextAlign.end,
                child: value,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows the switch where the user put it while the panel takes the change.
class _LineSwitch extends ConsumerStatefulWidget {
  const _LineSwitch({required this.server, required this.line});

  final PanelServer server;
  final PanelLine line;

  @override
  ConsumerState<_LineSwitch> createState() => _LineSwitchState();
}

class _LineSwitchState extends ConsumerState<_LineSwitch> {
  bool _sending = false;

  Future<void> _toggle(bool enabled) async {
    await setPanelLineEnabled(
      ref,
      widget.server.id,
      widget.line,
      enabled,
      offTip: context.appLocalizations.panelRouteLineOffTip(widget.line.name),
      onSend: () {
        if (mounted) {
          setState(() {
            _sending = true;
          });
        }
      },
    );
    if (mounted) {
      setState(() {
        _sending = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return Row(
      spacing: 12,
      children: [
        Expanded(
          child: Text(
            l.panelLineEnabled,
            style: AppTextStyle.subheadline
                .of(context)
                .copyWith(color: context.colorScheme.onSurfaceVariant),
          ),
        ),
        if (_sending) const ActivityIndicator(size: 18),
        Switch(
          value: widget.line.enabled,
          semanticLabel: widget.line.name,
          onChanged: _sending ? null : (enabled) => unawaited(_toggle(enabled)),
        ),
      ],
    );
  }
}
