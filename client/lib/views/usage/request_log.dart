import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/software_name.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/features.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/models/usage.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/server_places.dart';
import 'package:fl_clash/providers/usage.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/connection/connection_poller.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'marks.dart';

const _pageWidth = 860.0;
const _choicesPace = Duration(seconds: 1);

typedef _Software = ({String name, String path});

/// Every request since the app opened, newest first, narrowed by a tap on a
/// software or a server.
class RequestLogView extends ConsumerStatefulWidget {
  const RequestLogView({super.key, @visibleForTesting this.connectionsReader});

  final Future<List<TrackerInfo>> Function()? connectionsReader;

  @override
  ConsumerState<RequestLogView> createState() => _RequestLogViewState();
}

class _RequestLogViewState extends ConsumerState<RequestLogView>
    with
        WidgetsBindingObserver,
        ActivePollingMixin<RequestLogView>,
        RouteMotionHoldMixin<RequestLogView> {
  final _rows = ConnectionRows();
  final _poller = ConnectionPoller();
  late final _controller = sheetScrollController(context);
  final _softwareNames = <(String, String), String>{};
  final _serverNames = <String, String>{};
  var _software = const <_Software>[];
  var _servers = const <String>[];
  var _status = ConnectionStatus.all;
  var _query = '';
  late final _actions = TrackerMenuActions(
    close: _closeConnection,
    onlyApp: (request) =>
        _narrow(UsageDimension.app, _softwareOf(request.metadata)),
  );

  late final _refreshTag = (FunctionTag.requests, this);
  late final _choicesTag = (_refreshTag, 'choices');

  CoreController get _core => ref.read(coreHandlerProvider);

  UsageFilter get _filter => ref.read(requestsFilterProvider);

  @override
  void initState() {
    super.initState();
    _rows
      ..addListener(_scheduleChoices)
      ..follow(ref.read(requestsProvider));
    _showWhere();
    _offerChoices();
    ref.listenManual(requestsFilterProvider, (_, _) => setState(_showWhere));
    ref.listenManual(serverPlacesProvider, (_, _) {
      _serverNames.clear();
      setState(() {
        _showWhere();
        _servers = const [];
        _offerChoices();
      });
    });
    ref.listenManual(
      requestsProvider.select((state) => state.revision),
      (_, _) => _scheduleRefresh(),
    );
  }

  @override
  void dispose() {
    throttler
      ..cancel(_refreshTag)
      ..cancel(_choicesTag);
    _rows.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Duration get pollInterval => const Duration(seconds: 1);

  @override
  Future<void> poll(PollGuard isCurrent) => _readConnections();

  Future<void> _readConnections() => _poller.read(
    ref,
    reader: widget.connectionsReader,
    mounted: () => mounted,
  );

  void _scheduleRefresh() {
    throttler.call(_refreshTag, () {
      if (!mounted) return;
      updateWhenRouteSettled(() => _rows.update(ref.read(requestsProvider)));
    }, duration: renderThrottleDuration);
  }

  void _scheduleChoices() {
    throttler.call(_choicesTag, () {
      if (mounted) setState(_offerChoices);
    }, duration: _choicesPace);
  }

  String _softwareOf(Metadata metadata) {
    final Metadata(:process, :processPath) = metadata;
    return _softwareNames[(process, processPath)] ??= softwareNameOf(
      process,
      processPath,
    );
  }

  String _serverOf(TrackerInfo request) {
    final node = request.chains.firstOrNull ?? '';
    return _serverNames[node] ??= node.isEmpty
        ? ''
        : serverLabelOf(node, ref.read(serverPlacesProvider));
  }

  /// Those already shown keep their places, so that none moves away from
  /// under a pointer; the first time the busiest lead.
  void _offerChoices() {
    final software = <String, ({int count, String path})>{};
    final servers = <String, int>{};
    for (final request in _rows.held) {
      final name = _softwareOf(request.metadata);
      if (name.isNotEmpty) {
        software.update(
          name,
          (seen) => (count: seen.count + 1, path: seen.path),
          ifAbsent: () => (count: 1, path: appIconIdOf(request.metadata)),
        );
      }
      final server = _serverOf(request);
      if (server.isNotEmpty) {
        servers.update(server, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    final UsageFilter(:app, :server) = _filter;
    if (app != null) software.putIfAbsent(app, () => (count: 0, path: ''));
    if (server != null) servers.putIfAbsent(server, () => 0);
    _software = [
      for (final (:name, path: _) in _software)
        if (software.remove(name) case final seen?)
          (name: name, path: seen.path),
      for (final MapEntry(key: name, value: seen)
          in software.entries.sortedBy<num>((entry) => -entry.value.count))
        (name: name, path: seen.path),
    ];
    _servers = [
      for (final name in _servers)
        if (servers.remove(name) != null) name,
      for (final entry in servers.entries.sortedBy<num>((it) => -it.value))
        entry.key,
    ];
  }

  void _showWhere() {
    final UsageFilter(:app, :server, :site) = _filter;
    final status = _status;
    final searched = trackerInfoQueryMatcher(_query);
    final named = SearchQuery(_query);
    _rows.showWhere((request) {
      if (!status.holds(request)) return false;
      if (app != null && _softwareOf(request.metadata) != app) return false;
      if (server != null && _serverOf(request) != server) return false;
      if (site != null && !_isUnder(site, request.title)) return false;
      return searched == null ||
          searched(request) ||
          named.matches([_softwareOf(request.metadata), _serverOf(request)]);
    });
  }

  static bool _isUnder(String site, String host) {
    final name = host.toLowerCase();
    return name == site || site.isNotEmpty && name.endsWith('.$site');
  }

  void _narrow(UsageDimension dimension, String? name) => ref
      .read(requestsFilterProvider.notifier)
      .show(_filter.having(dimension, name));

  Future<void> _close(Future<void> Function() close) async {
    await globalState.safeRun(close, title: 'close connections');
    if (mounted) await _readConnections();
    if (mounted) _scheduleRefresh();
  }

  Future<void> _closeConnection(TrackerInfo request) =>
      _close(() => _core.closeConnection(request.id));

  Future<void> _closeActive() async {
    final count = ref.read(requestsProvider).activeCount;
    if (count == 0) return;
    final l = context.appLocalizations;
    final confirmed = await dialogs.showMessage(
      title: l.closeActiveConnections,
      message: TextSpan(text: l.closeActiveConnectionsTip(count)),
      confirmText: l.close,
      destructive: true,
    );
    if (confirmed == true && mounted) await _close(_core.closeConnections);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final hasActive = ref.watch(
      requestsProvider.select((log) => log.activeCount > 0),
    );
    return TrackerMenuScope(
      actions: _actions,
      child: Stack(
        children: [
          const Positioned.fill(child: SkyBackdrop()),
          WidthBuilder(
            builder: (context, width) {
              final margin = context.listInsets.margin;
              final side = math.max(margin, (width - _pageWidth) / 2);
              return Scaffold(
                backgroundColor: SkyColors.of(context).clear,
                title: l.requests,
                searchState: AppBarSearchState(
                  onSearch: (query) {
                    _query = query;
                    setState(_showWhere);
                  },
                ),
                menuItems: [
                  PopupMenuItem(
                    label: l.closeActiveConnections,
                    danger: true,
                    onPressed: hasActive ? _closeActive : null,
                  ),
                ],
                header: _buildHeader(l, side),
                body: Padding(
                  padding: EdgeInsets.symmetric(horizontal: side - margin),
                  child: _SkyList(
                    child: ListenableBuilder(
                      listenable: _rows,
                      builder: (context, _) => _buildList(l),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(AppLocalizations l, double side) {
    final filter = _filter;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: side),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 280),
                  child: SkySegmented<ConnectionStatus>(
                    values: ConnectionStatus.values,
                    selected: _status,
                    labelOf: (status) => status == ConnectionStatus.active
                        ? l.requestsOngoing
                        : status.label,
                    onChanged: (status) => setState(() {
                      _status = status;
                      _showWhere();
                    }),
                  ),
                ),
                if (filter.site case final site?)
                  UsageChip(
                    mark: UsageMark(
                      dimension: UsageDimension.site,
                      name: site,
                      size: UsageChip.markSize,
                    ),
                    label: usageNameOf(l, UsageDimension.site, site),
                    selected: true,
                    onRemoved: () => _narrow(UsageDimension.site, null),
                  ),
              ],
            ),
          ),
          if (_software.isNotEmpty)
            _choices(
              side: side,
              dimension: UsageDimension.app,
              all: l.requestsAllSoftware,
              choices: _software,
            ),
          if (_servers.isNotEmpty)
            _choices(
              side: side,
              dimension: UsageDimension.server,
              all: l.requestsAllServers,
              choices: [for (final name in _servers) (name: name, path: '')],
            ),
        ],
      ),
    );
  }

  Widget _choices({
    required double side,
    required UsageDimension dimension,
    required String all,
    required List<_Software> choices,
  }) {
    final chosen = _filter[dimension];
    return ChipStrip(
      side: side,
      children: [
        UsageChip(
          label: all,
          selected: chosen == null,
          onPressed: () => _narrow(dimension, null),
        ),
        for (final (:name, :path) in choices)
          UsageChip(
            key: ValueKey(name),
            mark: UsageMark(
              dimension: dimension,
              name: name,
              path: path,
              size: UsageChip.markSize,
            ),
            label: usageNameOf(context.appLocalizations, dimension, name),
            selected: name == chosen,
            onPressed: () => _narrow(dimension, name == chosen ? null : name),
          ),
      ],
    );
  }

  Widget _buildList(AppLocalizations l) => RecordFeedView<String>(
    rows: _rows,
    isEmpty: _rows.shownCount == 0,
    isSearching: SearchQuery(_query).isNotEmpty || !_filter.isEmpty,
    nullStatus: NullStatus(
      label: _status.emptyLabel(l),
      description: _status == ConnectionStatus.all ? l.requestsEmpty : null,
      illustration: NullStatusIllustration.requests,
    ),
    controller: _controller,
    timeAt: (fraction) => _rows.atFraction(fraction)?.start,
    following: _rows.following,
    onStopFollowing: () => _rows.following = false,
    onFollow: () => _rows.follow(ref.read(requestsProvider)),
    onHover: (hovered) => _rows.hovered = hovered,
    itemBuilder: trackerInfoRows(
      _rows,
      detailTitle: l.details(l.connection),
      builder: (request, {required latest, required traffic}) => _RequestRow(
        key: ValueKey(request.id),
        request: request,
        latest: latest,
        traffic: traffic,
        software: _softwareOf(request.metadata),
        server: _serverOf(request),
        detailTitle: l.details(l.connection),
      ),
    ),
    addAutomaticKeepAlives: false,
  );
}

/// Draws the cards of a list in the sky's own colors.
class _SkyList extends StatelessWidget {
  const _SkyList({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = SkyColors.of(context);
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(
          surfaceBright: colors.paper,
          surfaceContainer: colors.paper,
          onSurface: colors.ink,
          onSurfaceVariant: colors.inkMuted,
        ),
      ),
      child: child,
    );
  }
}

/// Which software asked for which site, and over which server.
class _RequestRow extends StatelessWidget {
  const _RequestRow({
    super.key,
    required this.request,
    required this.latest,
    required this.traffic,
    required this.software,
    required this.server,
    required this.detailTitle,
  });

  static const _iconSize = 40.0;
  static const _flagSize = 16.0;

  final TrackerInfo request;
  final ValueGetter<TrackerInfo> latest;
  final Listenable traffic;
  final String software;
  final String server;
  final String detailTitle;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final muted = AppTextStyle.footnote
        .of(context)
        .copyWith(color: colorScheme.onSurfaceVariant);
    return ContextMenuRegion(
      menuBuilder: (context) => trackerInfoMenuItems(context, latest()),
      child: DecorationListItem(
        leading: _RequestIcon(
          name: software,
          path: appIconIdOf(request.metadata),
          isActive: request.isActive,
          size: _iconSize,
        ),
        title: Text(
          request.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.subheadline.of(context),
        ),
        subtitle: Text.rich(
          TextSpan(
            children: [
              if (request.failure case final failure?)
                TextSpan(
                  text: '${failure.kind.label}  ',
                  style: TextStyle(color: colorScheme.error),
                ),
              TextSpan(text: usageNameOf(l, UsageDimension.app, software)),
              if (server.isNotEmpty) ...[
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: ServerFlag(label: server, size: _flagSize),
                  ),
                ),
                TextSpan(text: usageNameOf(l, UsageDimension.server, server)),
              ],
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: muted,
        ),
        trailing: request.failure != null
            ? null
            : ListenableBuilder(
                listenable: traffic,
                builder: (context, _) => TrackerTraffic(trackerInfo: latest()),
              ),
        onPressed: () => showTrackerInfoDetail(context, latest(), detailTitle),
      ),
    );
  }
}

class _RequestIcon extends StatelessWidget {
  const _RequestIcon({
    required this.name,
    required this.path,
    required this.isActive,
    required this.size,
  });

  static const _dot = 10.0;

  final String name;
  final String path;
  final bool isActive;
  final double size;

  @override
  Widget build(BuildContext context) {
    final icon = SoftwareIcon(name: name, path: path, size: size);
    if (!isActive) return icon;
    final colorScheme = context.colorScheme;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        icon,
        PositionedDirectional(
          end: 2,
          bottom: 2,
          child: Semantics(
            label: context.appLocalizations.connectionsActive,
            child: SizedBox.square(
              dimension: _dot,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: colorScheme.success,
                  shape: CircleBorder(
                    side: BorderSide(
                      color: context.raisedSurfaceLevel.colorOf(colorScheme),
                      width: 2,
                      strokeAlign: BorderSide.strokeAlignOutside,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
