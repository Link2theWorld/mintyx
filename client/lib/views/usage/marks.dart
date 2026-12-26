import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/usage.dart';
import 'package:fl_clash/providers/node_exits.dart';
import 'package:fl_clash/providers/server_places.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/home_route.dart';
import 'package:fl_clash/views/home_servers.dart';
import 'package:fl_clash/views/node_region.dart';
import 'package:fl_clash/views/profiles/panel/desktop/app_icon.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _direct = 'DIRECT';

String usageNameOf(AppLocalizations l, UsageDimension dimension, String name) =>
    switch (name) {
      '' => dimension == UsageDimension.site ? l.other : l.unknown,
      _direct when dimension == UsageDimension.server => l.direct,
      _ => name,
    };

/// What tells one name of a list from the next at a glance.
class UsageMark extends StatelessWidget {
  const UsageMark({
    super.key,
    required this.dimension,
    required this.name,
    this.path = '',
    required this.size,
  });

  final UsageDimension dimension;
  final String name;

  /// Where a software runs from, which its icon is read from.
  final String path;
  final double size;

  @override
  Widget build(BuildContext context) => switch (dimension) {
    UsageDimension.app => SoftwareIcon(name: name, path: path, size: size),
    UsageDimension.server => ServerFlag(label: name, size: size),
    UsageDimension.site => _Letter(name: name, size: size),
  };
}

class SoftwareIcon extends StatelessWidget {
  const SoftwareIcon({
    super.key,
    required this.name,
    required this.path,
    required this.size,
  });

  final String name;
  final String path;
  final double size;

  /// Command line tools carry no icon of their own.
  static const _arts = {
    'claude code': PanelIconArt.claude,
    'claude': PanelIconArt.claude,
    'codex': PanelIconArt.chatgpt,
  };

  Widget _fitted(Widget Function(double size) builder) => SizedBox.square(
    dimension: size,
    child: Center(child: builder(size * hostAppIconBody)),
  );

  Widget _drawn() {
    if (_arts[name.toLowerCase()] case final art?) {
      return _fitted((size) => PanelAppIcon(art: art, size: size));
    }
    return _fitted((size) => _Letter(name: name, size: size));
  }

  @override
  Widget build(BuildContext context) {
    if (name == appName) {
      return _fitted(
        (size) => Image.asset(
          'assets/images/icon.png',
          width: size,
          height: size,
          excludeFromSemantics: true,
        ),
      );
    }
    return OwnPackageIcon(
      packageName: path,
      size: size,
      builder: (context, icon) => icon ?? _drawn(),
    );
  }
}

class ServerFlag extends ConsumerWidget {
  const ServerFlag({super.key, required this.label, required this.size});

  final String label;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (label == _direct) {
      final colors = SkyColors.of(context);
      return SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: colors.well,
            shape: AppShape.circle,
          ),
          child: Center(
            child: GlyphIcon(
              AppGlyphs.home,
              size: size * 0.55,
              color: colors.inkMuted,
            ),
          ),
        ),
      );
    }
    final places = ref.watch(serverPlacesProvider);
    final country = ref.watch(
      nodeExitsProvider.select((exits) {
        for (final place in places) {
          if (place.label == label) return placeCountry(place, exits);
        }
        return countryInName(label);
      }),
    );
    return FlagDisc(country: country, size: size);
  }
}

class _Letter extends StatelessWidget {
  const _Letter({required this.name, required this.size});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = SkyColors.of(context);
    final first = name.characters.firstOrNull?.toUpperCase();
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: colors.well,
          shape: AppShape.all(AppCorner.fit(size)),
        ),
        child: Center(
          child: first == null
              ? GlyphIcon(
                  AppGlyphs.more,
                  size: size * 0.6,
                  color: colors.inkMuted,
                )
              : Text(
                  first,
                  textScaler: TextScaler.noScaling,
                  style: AppTextStyle.custom(
                    context,
                    size: size * 0.48,
                    leading: size * 0.6,
                    weight: FontWeight.w600,
                  ).copyWith(color: colors.inkMuted),
                ),
        ),
      ),
    );
  }
}

/// A choice that narrows a page. With [onRemoved] it is one already made.
class UsageChip extends StatelessWidget {
  const UsageChip({
    super.key,
    this.mark,
    required this.label,
    this.selected = false,
    this.onPressed,
    this.onRemoved,
  });

  static const height = 38.0;
  static const markSize = 22.0;
  static const _longest = 220.0;

  final Widget? mark;
  final String label;
  final bool selected;
  final VoidCallback? onPressed;
  final VoidCallback? onRemoved;

  @override
  Widget build(BuildContext context) {
    final colors = SkyColors.of(context);
    final color = selected ? colors.onAccentSoft : colors.ink;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        height: height,
        child: PressSurface(
          fill: selected
              ? Color.alphaBlend(colors.accentSoft, colors.paper)
              : colors.card,
          shape: AppShape.full,
          side: BorderSide(color: colors.cardEdge),
          look: PressLook.tint,
          selected: selected,
          padding: EdgeInsets.only(
            left: mark == null ? 16 : 8,
            right: onRemoved == null ? 16 : 10,
          ),
          onPressed: onPressed ?? onRemoved,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 7,
            children: [
              ?mark,
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _longest),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.subheadline
                      .of(context, emphasized: selected)
                      .copyWith(color: color),
                ),
              ),
              if (onRemoved != null)
                GlyphIcon(AppGlyphs.close, size: 16, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

/// One line of chips that runs out of the page sideways. A plain mouse wheel
/// moves it too.
class ChipStrip extends StatefulWidget {
  const ChipStrip({super.key, required this.side, required this.children});

  final double side;
  final List<Widget> children;

  @override
  State<ChipStrip> createState() => _ChipStripState();
}

class _ChipStripState extends State<ChipStrip> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        event.scrollDelta.dx != 0 ||
        !_controller.hasClients) {
      return;
    }
    final position = _controller.position;
    final target = (position.pixels + event.scrollDelta.dy).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target == position.pixels) return;
    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (_) => position.jumpTo(target),
    );
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: _onSignal,
    child: SingleChildScrollView(
      controller: _controller,
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(horizontal: widget.side),
      child: Row(spacing: 8, children: widget.children),
    ),
  );
}
