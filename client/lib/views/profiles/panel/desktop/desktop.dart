import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/desktop/desktop_apps.dart';
import 'package:fl_clash/views/profiles/panel/desktop/desktop_icons.dart';
import 'package:fl_clash/views/profiles/panel/desktop/desktop_windows.dart';
import 'package:fl_clash/views/profiles/panel/desktop/dock.dart';
import 'package:fl_clash/views/profiles/panel/desktop/menu_bar.dart';
import 'package:fl_clash/views/profiles/panel/desktop/wallpaper.dart';
import 'package:fl_clash/views/profiles/panel/desktop/window_frame.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _alertWidth = 420.0;

/// A section the mobile layout shows in a tab, as a window's page.
class PanelSectionPage extends StatelessWidget {
  const PanelSectionPage({
    super.key,
    required this.title,
    this.iconActions = const [],
    required this.child,
  });

  final String title;
  final List<IconButtonData> iconActions;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SkyColors.of(context).clear,
      title: title,
      iconActions: iconActions,
      body: child,
    );
  }
}

/// A server's panel as a macOS desktop: KYUU's sea behind every app's icon,
/// a dock of the ones kept at hand and the running ones, windows that move,
/// stack and minimize, and a menu bar with the server and its health.
class PanelDesktop extends ConsumerStatefulWidget {
  const PanelDesktop({
    super.key,
    required this.server,
    required this.windows,
    required this.answered,
    required this.loading,
    required this.refreshing,
    required this.serverMenu,
    required this.unreachable,
    required this.pageOf,
    required this.onRefresh,
    required this.onQuickOpen,
  });

  final PanelServer server;
  final PanelWindows windows;

  /// Whether the panel has answered, which brings the icons, dock and
  /// windows out; until then the desktop waits or says why.
  final bool answered;
  final bool loading;
  final bool refreshing;
  final List<PopupMenuItem> Function() serverMenu;

  /// What a panel that never answered says, in place of the icons.
  final Widget unreachable;

  /// The first page of [app]'s window, built in the window.
  final Widget Function(BuildContext context, PanelDesktopApp app) pageOf;
  final VoidCallback onRefresh;
  final VoidCallback onQuickOpen;

  @override
  ConsumerState<PanelDesktop> createState() => _PanelDesktopState();
}

class _PanelDesktopState extends ConsumerState<PanelDesktop> {
  final _layerKey = GlobalKey();
  final _anchors = <PanelDesktopApp, GlobalKey>{};

  PanelWindows get _windows => widget.windows;

  @override
  void initState() {
    super.initState();
    _windows.addListener(_onWindows);
  }

  @override
  void didUpdateWidget(PanelDesktop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.windows, widget.windows)) {
      oldWidget.windows.removeListener(_onWindows);
      widget.windows.addListener(_onWindows);
    }
  }

  @override
  void dispose() {
    _windows.removeListener(_onWindows);
    super.dispose();
  }

  void _onWindows() => setState(() {});

  GlobalKey _anchorOf(PanelDesktopApp app) =>
      _anchors.putIfAbsent(app, GlobalKey.new);

  Rect? _dockRectOf(PanelDesktopApp app) {
    final box = _anchors[app]?.currentContext?.findRenderObject();
    final layer = _layerKey.currentContext?.findRenderObject();
    if (box is! RenderBox || layer is! RenderBox || !box.attached) {
      return null;
    }
    return MatrixUtils.transformRect(
      box.getTransformTo(layer),
      Offset.zero & box.size,
    );
  }

  List<PanelSoftwareApp> _software() {
    final apps = ref.watch(panelAppsProvider(widget.server.id)).value;
    return [
      for (final app in apps?.apps ?? const <PanelApp>[])
        if (app.installed) PanelSoftwareApp(app.id),
    ];
  }

  List<PanelDesktopApp?> _dockEntries(List<PanelSoftwareApp> software) {
    final kept = <PanelDesktopApp>[
      for (final function in panelDockFunctions) PanelFunctionApp(function),
    ];
    final trailing = [
      for (final function in panelDockTrailingFunctions)
        PanelFunctionApp(function),
    ];
    final running = [
      for (final app in _windows.openApps)
        if (app is PanelFunctionApp &&
            !kept.contains(app) &&
            !trailing.contains(app))
          app,
    ];
    final runningSoftware = [
      for (final app in _windows.openApps)
        if (app is PanelSoftwareApp && !software.contains(app)) app,
    ];
    return [
      ...kept,
      ...running,
      if (software.isNotEmpty || runningSoftware.isNotEmpty) null,
      ...software,
      ...runningSoftware,
      null,
      ...trailing,
    ];
  }

  List<PopupMenuItem> _windowMenu(AppLocalizations appLocalizations) {
    final focused = _windows.focused;
    final open = _windows.windows.where((window) => !window.isClosing);
    final shortcut = system.isMacOS ? '⌘' : 'Ctrl+';
    return [
      PopupMenuItem(
        label: appLocalizations.minimize,
        detail: '${shortcut}M',
        onPressed: focused == null ? null : () => _windows.minimize(focused),
      ),
      PopupMenuItem(
        label: appLocalizations.panelDesktopZoom,
        onPressed: focused == null ? null : () => _windows.toggleZoom(focused),
      ),
      PopupMenuItem(
        label: appLocalizations.close,
        detail: '${shortcut}W',
        onPressed: focused == null || focused.hasSheet
            ? null
            : () => _windows.close(focused),
      ),
      for (final (index, window) in open.indexed)
        PopupMenuItem(
          section: index == 0 ? const PopupMenuSection() : null,
          label: window.app.label(appLocalizations),
          checked: identical(window, focused),
          onPressed: () => _windows.focus(window),
        ),
    ];
  }

  Widget _buildMenuBar(AppLocalizations appLocalizations) {
    final server = widget.server;
    return PanelMenuBar(
      leading: [
        PanelMenuBarItem(
          label: appLocalizations.back,
          glyphOnly: true,
          onPressed: () => Navigator.maybePop(context),
          child: const GlyphIcon(AppGlyphs.chevronBack, size: 16),
        ),
        PanelMenuBarItem(
          label: server.name,
          menu: widget.serverMenu,
          child: Text(
            server.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.emphasis,
          ),
        ),
        if (widget.answered)
          PanelMenuBarItem(
            label: appLocalizations.panelDesktopWindow,
            menu: () => _windowMenu(appLocalizations),
            child: Text(appLocalizations.panelDesktopWindow),
          ),
      ],
      trailing: [
        if (widget.answered)
          _HealthItem(
            serverId: server.id,
            onPressed: () =>
                _windows.open(const PanelFunctionApp(PanelFunction.overview)),
          ),
        if (widget.answered)
          PanelMenuBarItem(
            label: appLocalizations.panelQuickOpen,
            glyphOnly: true,
            onPressed: widget.onQuickOpen,
            child: const GlyphIcon(AppGlyphs.search, size: 16),
          ),
        PanelMenuBarItem(
          label: appLocalizations.refresh,
          glyphOnly: true,
          onPressed: widget.refreshing || widget.loading
              ? null
              : widget.onRefresh,
          child: widget.refreshing || widget.loading
              ? const ActivityIndicator(size: 14)
              : const GlyphIcon(AppGlyphs.refresh, size: 16),
        ),
        const PanelMenuBarClock(),
      ],
    );
  }

  List<Widget> _buildWindows(AppLocalizations appLocalizations) {
    final focused = _windows.focused;
    final pageActive = widget.answered && PageActivityScope.isActiveOf(context);
    return [
      for (final window in _windows.windows)
        PanelWindowView(
          key: ObjectKey(window),
          window: window,
          windows: _windows,
          serverId: widget.server.id,
          focused: identical(window, focused),
          pageActive: pageActive,
          title: window.app.label(appLocalizations),
          pageBuilder: (context) => widget.pageOf(context, window.app),
          dockTargetOf: () => _dockRectOf(window.app),
        ),
    ];
  }

  Widget _buildWaiting(BuildContext context) {
    if (widget.loading) {
      return const Center(child: ActivityIndicator());
    }
    final colorScheme = context.colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _alertWidth),
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: SurfaceLevel.floatingOf(colorScheme).colorOf(colorScheme),
            shape: AppShape.all(AppCorner.alert),
            shadows: menuShadows(colorScheme, 2),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: widget.unreachable,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final answered = widget.answered;
    final software = answered ? _software() : const <PanelSoftwareApp>[];
    final menuBarHeight = PanelMenuBar.heightOf(context);
    final icons = [
      for (final function in PanelFunction.values) PanelFunctionApp(function),
      ...software,
    ];
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: RepaintBoundary(child: PanelWallpaper()),
          ),
          Positioned.fill(
            top: menuBarHeight,
            bottom: panelDockExtent,
            child: answered
                ? PanelDesktopIcons(apps: icons, onOpen: _windows.open)
                : _buildWaiting(context),
          ),
          Positioned.fill(
            top: menuBarHeight,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = constraints.biggest;
                _windows.layOut(
                  bounds: Offset.zero & size,
                  zoomArea: Rect.fromLTRB(
                    0,
                    0,
                    size.width,
                    size.height - panelDockExtent - 6,
                  ),
                );
                return Offstage(
                  offstage: !answered,
                  child: TickerMode(
                    enabled: answered,
                    child: Stack(
                      key: _layerKey,
                      clipBehavior: Clip.none,
                      children: _buildWindows(appLocalizations),
                    ),
                  ),
                );
              },
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: _buildMenuBar(appLocalizations),
          ),
          if (answered)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: PanelDock(
                entries: _dockEntries(software),
                running: _windows.openApps.toSet(),
                onOpen: _windows.open,
                anchorKeyOf: _anchorOf,
              ),
            ),
        ],
      ),
    );
  }
}

/// Xray's state and the visitors online, as a menu bar extra that opens the
/// overview.
class _HealthItem extends ConsumerWidget {
  const _HealthItem({required this.serverId, required this.onPressed});

  final String serverId;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final overview = ref.watch(panelOverviewProvider(serverId)).value;
    final running = overview?.engine.running;
    final online = overview?.status.activeClientCount;
    final light = switch (running) {
      true => colorScheme.success,
      false => colorScheme.error,
      null => colorScheme.onSurface.withValues(alpha: 0.3),
    };
    final state = switch (running) {
      true => appLocalizations.running,
      false => appLocalizations.notRunning,
      null => appLocalizations.unknown,
    };
    return PanelMenuBarItem(
      label: 'Xray $state',
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          DecoratedBox(
            decoration: ShapeDecoration(
              shape: const CircleBorder(),
              color: light,
            ),
            child: const SizedBox.square(dimension: 7),
          ),
          const Text('Xray'),
          if (online != null) ...[
            const SizedBox(width: 4),
            const GlyphIcon(AppGlyphs.devices, size: 14),
            Text('$online'),
          ],
        ],
      ),
    );
  }
}
