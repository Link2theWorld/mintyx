import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/reach_form.dart';
import 'package:fl_clash/views/profiles/panel/settings.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _reachPollInterval = Duration(seconds: 30);

enum _ReachState { off, noHost, noLines, list }

_ReachState _stateOf(PanelReachStatus status) {
  if (!status.enabled) {
    return _ReachState.off;
  }
  if (!status.configured) {
    return _ReachState.noHost;
  }
  if (status.targets.isEmpty) {
    return _ReachState.noLines;
  }
  return _ReachState.list;
}

String _verdictLabel(AppLocalizations appLocalizations, String verdict) {
  return switch (verdict) {
    'ok' => appLocalizations.panelReachVerdictOk,
    'port_blocked' => appLocalizations.panelReachVerdictPortBlocked,
    'ip_blocked' => appLocalizations.panelReachVerdictIpBlocked,
    'down' => appLocalizations.panelReachVerdictDown,
    _ => appLocalizations.panelReachVerdictUnknown,
  };
}

/// What the line answered to, as the probes dial it.
String _targetAddress(PanelReachTarget target) {
  if (target.ipOnly) {
    return target.host;
  }
  final host = target.host.contains(':') ? '[${target.host}]' : target.host;
  return '$host:${target.port}';
}

String? _adviceOf(AppLocalizations appLocalizations, PanelReachTarget target) {
  return switch (target.verdict) {
    'ok' => null,
    'unknown' when target.lastResult.isEmpty =>
      appLocalizations.panelReachNotChecked,
    'port_blocked' => appLocalizations.panelReachAdvicePortBlocked,
    'ip_blocked' => appLocalizations.panelReachAdviceIpBlocked,
    'down' => appLocalizations.panelReachAdviceDown,
    _ => appLocalizations.panelReachAdviceUnknown,
  };
}

/// The latest round's result while later rounds have yet to confirm it.
String? _pendingOf(PanelReachTarget target) {
  final result = target.lastResult;
  if (result.isEmpty || result == 'unknown' || result == target.verdict) {
    return null;
  }
  return result;
}

String? _roundErrorOf(AppLocalizations appLocalizations, String code) {
  return switch (code) {
    '' => null,
    'rate_limited' => appLocalizations.panelReachErrorRateLimited,
    'too_many_lines' => appLocalizations.panelReachErrorTooManyLines,
    _ => appLocalizations.panelReachErrorProbeFailed,
  };
}

class PanelReachView extends ConsumerStatefulWidget {
  const PanelReachView({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<PanelReachView> createState() => _PanelReachViewState();
}

class _PanelReachViewState extends ConsumerState<PanelReachView>
    with WidgetsBindingObserver, ActivePollingMixin<PanelReachView> {
  var _checking = false;

  String get _id => widget.serverId;

  @override
  Duration get pollInterval => _reachPollInterval;

  @override
  bool get pollOnStart => false;

  @override
  Future<void> poll(PollGuard isCurrent) async {
    ref.invalidate(panelReachStatusProvider(_id));
  }

  void _refresh() {
    if (ref.read(panelApiProvider(_id)).hasError) {
      ref.invalidate(panelApiProvider(_id));
    }
    ref
      ..invalidate(panelReachStatusProvider(_id))
      ..invalidate(panelReachConfigProvider(_id));
  }

  Future<void> _check() async {
    if (_checking) {
      return;
    }
    final appLocalizations = context.appLocalizations;
    setState(() {
      _checking = true;
    });
    final checked = await panelRun(() async {
      try {
        await ref.read(panelAdminProvider.notifier).checkReach(_id);
      } on PanelException catch (error) {
        final message = switch (error) {
          PanelException(status: 429) || PanelException(code: 'rate_limited') =>
            appLocalizations.panelReachCheckTooSoon,
          PanelException(status: 409) || PanelException(code: 'conflict') =>
            appLocalizations.panelReachCheckBusy,
          PanelException(isOutdated: true) =>
            appLocalizations.panelFeatureOutdated,
          _ => null,
        };
        if (message == null) {
          rethrow;
        }
        throw MessageException(message);
      }
    });
    if (!mounted) {
      return;
    }
    setState(() {
      _checking = false;
    });
    if (checked) {
      dialogs.showBanner(
        appLocalizations.panelReachChecked,
        level: BannerLevel.success,
      );
    }
  }

  void _openSettings(PanelReachConfig config) {
    unawaited(
      showFormSheet<void>(
        context: context,
        props: SheetProps(backgroundColor: SkyColors.of(context).paper),
        builder: (_) => PanelReachForm(serverId: _id, config: config),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final status = ref.watch(panelReachStatusProvider(_id));
    final current = status.value;
    final busy = _checking || (current?.running ?? false);
    return PanelBackdrop(
      child: Scaffold(
        backgroundColor: SkyColors.of(context).clear,
        title: appLocalizations.panelReach,
        primaryAction: current != null && _stateOf(current) == _ReachState.list
            ? IconButtonData(
                glyph: AppGlyphs.radar,
                tooltip: appLocalizations.panelReachCheckNow,
                isLoading: busy,
                onPressed: busy ? null : _check,
              )
            : null,
        iconActions: [
          IconButtonData(
            glyph: AppGlyphs.refresh,
            tooltip: appLocalizations.refresh,
            isLoading: status.isLoading,
            onPressed: _refresh,
          ),
        ],
        body: PanelAsyncBody(
          value: status,
          onRetry: _refresh,
          builder: (status) => _buildBody(context, status, busy: busy),
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    PanelReachStatus status, {
    required bool busy,
  }) {
    final appLocalizations = context.appLocalizations;
    final config = ref.watch(panelReachConfigProvider(_id));
    final state = _stateOf(status);
    final notes = _notes(context, status, state, busy: busy);
    final lastCheckAt = status.lastCheckAt;
    final nextCheckAt = status.nextCheckAt;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: context.listInsets.page().copyWith(
            top: context.sectionsTopPadding,
            bottom: 16 + context.bottomInset,
          ),
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: generateSection(atTop: true, items: notes),
              ),
              if (state == _ReachState.list)
                generateSliverSection<PanelReachTarget>(
                  title: appLocalizations.panelLines,
                  atTop: notes.isEmpty,
                  items: status.targets,
                  itemBuilder: (target) => _ReachTargetItem(
                    key: ValueKey(target.lineId),
                    target: target,
                  ),
                ),
              SliverToBoxAdapter(
                child: generateSection(
                  items: [
                    if (state == _ReachState.list) ...[
                      _ReachTimeItem(
                        title: appLocalizations.panelReachLastCheck,
                        value: lastCheckAt == null
                            ? appLocalizations.panelReachNever
                            : lastCheckAt.showMinute,
                      ),
                      if (nextCheckAt != null)
                        _ReachTimeItem(
                          title: appLocalizations.panelReachNextCheck,
                          value: nextCheckAt.showMinute,
                        ),
                    ],
                    if (config.value case final config?)
                      DecorationListItem(
                        leading: const GlyphIcon(AppGlyphs.settings),
                        title: Text(appLocalizations.panelReachSettings),
                        subtitle: Text(
                          config.enabled
                              ? appLocalizations.panelReachEvery(
                                  config.intervalMinutes,
                                )
                              : appLocalizations.panelReachScheduleOff,
                        ),
                        trailing: const DisclosureIndicator(),
                        onPressed: () => _openSettings(config),
                      )
                    else
                      panelSectionNote(context, error: config.error),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _notes(
    BuildContext context,
    PanelReachStatus status,
    _ReachState state, {
    required bool busy,
  }) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final light = AppTextStyle.body.of(context).toLight;
    Widget warning(String title, String detail) => DecorationListItem(
      alignment: ListRowAlignment.top,
      leading: GlyphIcon(AppGlyphs.warning, color: colorScheme.warning),
      title: Text(title),
      subtitle: detail.isEmpty ? null : Text(detail),
    );
    switch (state) {
      case _ReachState.off:
        return [
          DecorationListItem(
            title: Text(appLocalizations.panelReachOff, style: light),
          ),
        ];
      case _ReachState.noHost:
        return [
          DecorationListItem(
            alignment: ListRowAlignment.top,
            leading: GlyphIcon(AppGlyphs.warning, color: colorScheme.warning),
            title: Text(appLocalizations.panelReachNoHost),
            trailing: const DisclosureIndicator(),
            onPressed: () => unawaited(
              BaseNavigator.push(context, PanelSettingsView(serverId: _id)),
            ),
          ),
        ];
      case _ReachState.noLines:
        return [
          DecorationListItem(
            title: Text(appLocalizations.panelReachNoLines, style: light),
          ),
        ];
      case _ReachState.list:
        final roundError = _roundErrorOf(appLocalizations, status.lastError);
        return [
          if (busy)
            DecorationListItem(
              leading: const ActivityIndicator(size: 20),
              title: Text(appLocalizations.panelReachChecking),
            ),
          if (roundError != null) warning(roundError, status.lastErrorDetail),
          if (status.alertError.isNotEmpty)
            warning(appLocalizations.panelReachAlertError, status.alertError),
        ];
    }
  }
}

class _ReachTimeItem extends StatelessWidget {
  const _ReachTimeItem({required this.title, required this.value});

  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return DecorationListItem(
      title: Text(title),
      trailing: Text(value, style: context.listSubtitleStyle.toTabular),
    );
  }
}

class _ReachTargetItem extends StatelessWidget {
  const _ReachTargetItem({super.key, required this.target});

  final PanelReachTarget target;

  Color _verdictColor(BuildContext context) {
    final colorScheme = context.colorScheme;
    return switch (target.verdict) {
      'ok' => colorScheme.success,
      'port_blocked' || 'ip_blocked' => colorScheme.error,
      'down' => colorScheme.warning,
      _ => colorScheme.onSurfaceVariant,
    };
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final advice = _adviceOf(appLocalizations, target);
    final pending = _pendingOf(target);
    final since = target.since;
    final probed = target.chinaAnswered + target.controlAnswered > 0;
    return DecorationListItem(
      alignment: ListRowAlignment.top,
      leading: GlyphIcon(ProtocolGlyphs.of(target.protocol)),
      title: Text(
        target.lineName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Text(
            [
              _targetAddress(target),
              if (target.ipOnly) appLocalizations.panelReachIpOnly,
            ].join(' · '),
          ),
          if (advice != null)
            Text(
              advice,
              style: TextStyle(color: context.colorScheme.onSurface),
            ),
          if (pending != null)
            Text(
              appLocalizations.panelReachPending(
                _verdictLabel(appLocalizations, pending),
              ),
              style: TextStyle(color: context.colorScheme.warning),
            ),
          if (target.ipOnly) Text(appLocalizations.panelReachIpOnlyHint),
          if (probed)
            Text(
              [
                appLocalizations.panelReachProbes(
                  target.chinaReached,
                  target.chinaAnswered,
                  target.controlReached,
                  target.controlAnswered,
                ),
                if (since != null && target.verdict != 'unknown')
                  appLocalizations.panelReachSince(since.showMinute),
              ].join(' · '),
              style: context.listCaptionStyle,
            ),
        ],
      ),
      trailing: Text(
        _verdictLabel(appLocalizations, target.verdict),
        style: AppTextStyle.subheadline
            .of(context, emphasized: true)
            .copyWith(color: _verdictColor(context)),
      ),
    );
  }
}
