import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PanelEngineLogsView extends ConsumerStatefulWidget {
  const PanelEngineLogsView({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<PanelEngineLogsView> createState() =>
      _PanelEngineLogsViewState();
}

class _PanelEngineLogsViewState extends _LogsViewState<PanelEngineLogsView> {
  PanelEngineLogsProvider get _provider =>
      panelEngineLogsProvider(widget.serverId);

  @override
  String get title => context.appLocalizations.panelEngineLogs;

  @override
  AsyncValue<List<String>> watchLogs() => ref.watch(_provider);

  @override
  Future<List<String>> refreshLogs() => ref.refresh(_provider.future);
}

/// The newest lines of one Hermes Agent gateway service.
class PanelGatewayLogView extends ConsumerStatefulWidget {
  const PanelGatewayLogView({
    super.key,
    required this.serverId,
    required this.account,
    required this.unit,
  });

  final String serverId;
  final String account;
  final String unit;

  @override
  ConsumerState<PanelGatewayLogView> createState() =>
      _PanelGatewayLogViewState();
}

class _PanelGatewayLogViewState extends _LogsViewState<PanelGatewayLogView> {
  PanelGatewayLogProvider get _provider =>
      panelGatewayLogProvider(widget.serverId, widget.account, widget.unit);

  @override
  String get title => widget.unit;

  @override
  AsyncValue<List<String>> watchLogs() => ref.watch(_provider);

  @override
  Future<List<String>> refreshLogs() => ref.refresh(_provider.future);
}

abstract class _LogsViewState<T extends ConsumerStatefulWidget>
    extends ConsumerState<T> {
  var _refreshing = false;

  String get title;

  AsyncValue<List<String>> watchLogs();

  Future<List<String>> refreshLogs();

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    await refreshLogs().then<void>((_) {}, onError: (Object _) {});
    if (mounted) {
      setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final logs = watchLogs();
    final lines = logs.value ?? const <String>[];
    return PanelBackdrop(
      child: Scaffold(
        backgroundColor: SkyColors.of(context).clear,
        title: title,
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
        body: PanelLogPane(value: logs, onRefresh: refreshLogs, toolbar: false),
      ),
    );
  }
}
