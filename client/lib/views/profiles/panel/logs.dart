import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _lineExtent = 20.0;
const _pollInterval = Duration(seconds: 5);

class PanelEngineLogsView extends ConsumerStatefulWidget {
  const PanelEngineLogsView({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<PanelEngineLogsView> createState() =>
      _PanelEngineLogsViewState();
}

class _PanelEngineLogsViewState extends ConsumerState<PanelEngineLogsView>
    with WidgetsBindingObserver, ActivePollingMixin<PanelEngineLogsView> {
  late final ScrollController _scroll;
  var _refreshing = false;

  @override
  void initState() {
    super.initState();
    _scroll = sheetScrollController(context);
  }

  @override
  Duration get pollInterval => _pollInterval;

  @override
  bool get pollOnStart => false;

  /// Waits while a failed read is shown or the reader has scrolled back from
  /// the newest line, so the lines do not move under them.
  @override
  Future<void> poll(PollGuard isCurrent) {
    final provider = panelEngineLogsProvider(widget.serverId);
    final scrolledBack = _scroll.hasClients && _scroll.offset > _lineExtent;
    if (!ref.read(provider).hasValue || scrolledBack) {
      return Future.value();
    }
    return ref.refresh(provider.future);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    restartPolling();
    setState(() => _refreshing = true);
    await ref
        .refresh(panelEngineLogsProvider(widget.serverId).future)
        .then<void>((_) {}, onError: (Object _) {});
    if (mounted) {
      setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final logs = ref.watch(panelEngineLogsProvider(widget.serverId));
    final lines = logs.value ?? const <String>[];
    return PanelBackdrop(
      child: Scaffold(
        backgroundColor: SkyColors.of(context).clear,
        title: l.panelEngineLogs,
        iconActions: [
          IconButtonData(
            glyph: AppGlyphs.copy,
            tooltip: l.panelLogCopyAll,
            onPressed: lines.isEmpty
                ? null
                : () => dialogs.copy(lines.join('\n')),
          ),
          IconButtonData(
            glyph: AppGlyphs.refresh,
            tooltip: l.refresh,
            isLoading: _refreshing,
            onPressed: _refresh,
          ),
        ],
        body: PanelAsyncBody(
          value: logs,
          onRetry: _refresh,
          builder: (lines) => lines.isEmpty
              ? NullStatus(
                  illustration: NullStatusIllustration.logs,
                  label: l.panelLogEmpty,
                )
              : _LogLines(lines: lines, controller: _scroll),
        ),
      ),
    );
  }
}

class _LogLines extends StatelessWidget {
  const _LogLines({required this.lines, required this.controller});

  final List<String> lines;
  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyle.footnote.of(context).toJetBrainsMono;
    return Padding(
      padding: context.listInsets.page().copyWith(
        top: context.sectionsTopPadding,
        bottom: 16 + context.bottomInset,
      ),
      child: Card(
        radius: AppCorner.xl,
        padding: EdgeInsets.zero,
        child: SelectionArea(
          child: PrismListView(
            controller: controller,
            reverse: true,
            padding: const EdgeInsets.all(12),
            estimatedItemExtent: _lineExtent,
            itemCount: lines.length,
            itemBuilder: (_, index) =>
                Text(lines[lines.length - 1 - index], style: style),
          ),
        ),
      ),
    );
  }
}
