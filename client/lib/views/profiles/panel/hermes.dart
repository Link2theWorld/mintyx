import 'dart:async';
import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/logs.dart';
import 'package:fl_clash/views/profiles/panel/software/catalog.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/views/profiles/panel/software/window.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _jobPollInterval = Duration(seconds: 2);
const _idlePollInterval = Duration(seconds: 30);
const _setupCommand = 'hermes setup';
const _connectCommand = 'hermes gateway setup';
const _providerCommand = 'hermes model';
const _updateCommand = 'hermes update';

/// The account the terminal runs as: only its own agent takes commands there.
const _terminalAccount = 'root';
const _maxModel = 128;
const _maxPauseReason = 200;
const panelHermesMaxSoulBytes = 48 << 10;
final _modelName = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:/@+-]*$');

PanelSoftwareStatus _gatewayStatus(
  AppLocalizations l,
  PanelHermesGateway gateway,
) => switch (gateway.status) {
  'running' => (text: l.running, tone: PanelTone.good),
  'failed' => (text: l.panelAppStatusFailed, tone: PanelTone.bad),
  _ => (text: l.panelAppStatusStopped, tone: PanelTone.neutral),
};

/// Hermes Agent's window: a tab for every account that runs one.
class PanelHermesWindow extends ConsumerWidget {
  const PanelHermesWindow({
    super.key,
    required this.serverId,
    this.onOpenTerminal,
  });

  final String serverId;
  final ValueChanged<String>? onOpenTerminal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final hermes = ref.watch(panelHermesProvider(serverId));
    void refresh() => ref.invalidate(panelHermesProvider(serverId));
    final agents = hermes.value?.agents ?? const <PanelHermesAgent>[];
    return PanelSoftwareWindow(
      serverId: serverId,
      appId: panelHermesId,
      onOpenTerminal: onOpenTerminal,
      servesCopies: true,
      onRefresh: refresh,
      tabs: agents.isEmpty
          ? [
              (
                label: '',
                builder: (context) => PanelSoftwareContent(
                  serverId: serverId,
                  value: hermes,
                  onRetry: refresh,
                  builder: (_) => PanelSoftwarePage(
                    children: [
                      PanelEmptyState(
                        glyph: AppGlyphs.sparkle,
                        title: l.panelHermesSetup,
                        message: l.panelHermesSetupTip,
                        action: FilledButton.icon(
                          onPressed: () {
                            openPanelTerminal(
                              context,
                              serverId: serverId,
                              title: panelAppName(panelHermesId),
                              command: _setupCommand,
                              onOpenTerminal: onOpenTerminal,
                            );
                            // By now the panel lists the new agent, whose tab
                            // keeps up with what the setup changes.
                            refresh();
                          },
                          icon: const GlyphIcon(AppGlyphs.terminal, fill: 1),
                          label: Text(l.panelHermesSetupStart),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ]
          : [
              for (final agent in agents)
                (
                  label: agent.account,
                  builder: (_) => PanelHermesAgentPane(
                    key: ValueKey(agent.account),
                    serverId: serverId,
                    account: agent.account,
                    onOpenTerminal: onOpenTerminal,
                  ),
                ),
            ],
    );
  }
}

/// One account's agent: its model, its emergency stop and its gateways.
class PanelHermesAgentPane extends ConsumerStatefulWidget {
  const PanelHermesAgentPane({
    super.key,
    required this.serverId,
    required this.account,
    this.onOpenTerminal,
  });

  final String serverId;
  final String account;
  final ValueChanged<String>? onOpenTerminal;

  @override
  ConsumerState<PanelHermesAgentPane> createState() =>
      _PanelHermesAgentPaneState();
}

class _PanelHermesAgentPaneState extends ConsumerState<PanelHermesAgentPane>
    with WidgetsBindingObserver, ActivePollingMixin<PanelHermesAgentPane> {
  /// The gateway or `pause` a request is out for.
  String? _sending;
  var _loadingSoul = false;

  String get _serverId => widget.serverId;

  bool get _jobRunning =>
      ref.read(panelHermesProvider(_serverId)).value?.job?.isRunning ?? false;

  @override
  Duration get pollInterval =>
      _jobRunning ? _jobPollInterval : _idlePollInterval;

  @override
  bool get pollOnStart => false;

  @override
  Future<void> poll(PollGuard isCurrent) =>
      ref.refresh(panelHermesProvider(_serverId).future);

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      panelHermesProvider(_serverId),
      (previous, next) => _jobChanged(previous?.value?.job, next.value?.job),
    );
  }

  void _jobChanged(PanelAppJob? before, PanelAppJob? after) {
    final wasRunning = before?.isRunning ?? false;
    if (wasRunning == (after?.isRunning ?? false)) {
      return;
    }
    restartPolling();
    if (!wasRunning ||
        after == null ||
        after.startedAt != before?.startedAt ||
        after.target.isEmpty ||
        !canPoll) {
      return;
    }
    final l = context.appLocalizations;
    switch (after.state) {
      case 'done':
        dialogs.showBanner(
          panelAppDoneText(l, after),
          level: BannerLevel.success,
        );
      case 'failed':
        dialogs.showBanner(
          panelAppFailedText(l, after),
          level: BannerLevel.error,
        );
    }
  }

  void _refresh() => ref.invalidate(panelHermesProvider(_serverId));

  bool _locked(PanelHermes hermes) =>
      !hermes.supported || _sending != null || (hermes.job?.isRunning ?? false);

  bool get _takesCommands => widget.account == _terminalAccount;

  void _openTerminal(String command) => openPanelTerminal(
    context,
    serverId: _serverId,
    title: panelAppName(panelHermesId),
    command: command,
    onOpenTerminal: widget.onOpenTerminal,
  );

  void _openForm(Widget form) {
    unawaited(
      showFormSheet<void>(
        context: context,
        props: panelSheetProps(context),
        builder: (_) => form,
      ),
    );
  }

  Future<void> _resume() async {
    setState(() => _sending = 'pause');
    await panelRun(
      () => ref
          .read(panelAdminProvider.notifier)
          .resumeHermes(_serverId, widget.account),
    );
    if (mounted) {
      setState(() => _sending = null);
    }
  }

  Future<void> _editSoul() async {
    setState(() => _loadingSoul = true);
    final soul = await globalState.safeRun(
      () => ref.refresh(
        panelHermesSoulProvider(_serverId, widget.account).future,
      ),
    );
    if (!mounted) {
      return;
    }
    setState(() => _loadingSoul = false);
    if (soul != null) {
      _openForm(
        PanelHermesSoulForm(
          serverId: _serverId,
          account: widget.account,
          text: soul.text,
        ),
      );
    }
  }

  Future<void> _runGateway(PanelHermesGateway gateway, String action) async {
    final l = context.appLocalizations;
    if (action == 'stop') {
      final confirmed = await dialogs.showMessage(
        title: panelAppActionLabel(l, action),
        message: TextSpan(text: l.panelHermesGatewayStopConfirm),
        confirmText: panelAppActionLabel(l, action),
        destructive: true,
      );
      if (confirmed != true || !mounted) {
        return;
      }
    }
    final admin = ref.read(panelAdminProvider.notifier);
    setState(() => _sending = gateway.unit);
    await panelRun(() async {
      try {
        await admin.runGatewayAction(
          _serverId,
          widget.account,
          gateway.unit,
          action,
        );
      } on PanelException catch (error) {
        final message = switch (error) {
          PanelException(code: 'conflict', field: 'job') => l.panelAppJobBusy,
          PanelException(code: 'conflict', field: 'host') =>
            l.panelAppUnsupported,
          _ => null,
        };
        if (message == null) {
          rethrow;
        }
        throw MessageException(message);
      }
    });
    if (mounted) {
      setState(() => _sending = null);
    }
  }

  Widget _paused(PanelHermesAgent agent, bool locked) {
    final l = context.appLocalizations;
    return PanelNotice(
      title: l.panelHermesPaused,
      message: agent.pauseReason.isEmpty ? null : agent.pauseReason,
      action: FilledButton.icon(
        onPressed: locked ? null : () => unawaited(_resume()),
        icon: _sending == 'pause'
            ? const ActivityIndicator(size: 18)
            : const GlyphIcon(AppGlyphs.play, fill: 1),
        label: Text(l.panelHermesResume),
      ),
    );
  }

  Widget _gateway(
    PanelHermes hermes,
    PanelHermesGateway gateway, {
    required bool locked,
    required bool named,
  }) {
    final l = context.appLocalizations;
    final job = hermes.job;
    final ownJob =
        job != null && job.app == panelHermesId && job.target == gateway.unit;
    final failed = ownJob && !job.isRunning && job.state == 'failed';
    VoidCallback? run(String action) =>
        locked ? null : () => unawaited(_runGateway(gateway, action));
    return PanelBlock(
      title: l.panelHermesGateways,
      detail: named ? gateway.unit : null,
      trailing: PanelStatusPill(
        status: _gatewayStatus(l, gateway),
        busy: _sending == gateway.unit || (ownJob && job.isRunning),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          if (failed)
            PanelNotice(
              tone: PanelTone.bad,
              title: panelAppFailedText(l, job),
              message: job.error.isEmpty ? null : job.error,
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (gateway.status == 'running')
                for (final action in const ['restart', 'stop'])
                  TonalButton(
                    size: TonalButtonSize.compact,
                    glyph: panelAppActionGlyph(action),
                    label: panelAppActionLabel(l, action),
                    onPressed: run(action),
                  )
              else
                FilledButton.icon(
                  onPressed: run('start'),
                  icon: const GlyphIcon(AppGlyphs.play, fill: 1),
                  label: Text(l.panelAppStart),
                ),
              TonalButton(
                size: TonalButtonSize.compact,
                glyph: AppGlyphs.profiles,
                label: l.panelHermesGatewayLog,
                onPressed: () => unawaited(
                  BaseNavigator.push(
                    context,
                    PanelGatewayLogView(
                      serverId: _serverId,
                      account: widget.account,
                      unit: gateway.unit,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _noGateway() {
    final l = context.appLocalizations;
    return PanelNotice(
      tone: PanelTone.neutral,
      title: l.panelHermesGatewayMissing,
      message: _takesCommands
          ? l.panelHermesGatewayNone
          : l.panelHermesGatewayElsewhere(widget.account),
      action: _takesCommands
          ? FilledButton.icon(
              onPressed: () => _openTerminal(_connectCommand),
              icon: const GlyphIcon(AppGlyphs.terminal, fill: 1),
              label: Text(l.panelHermesGatewayConnect),
            )
          : null,
    );
  }

  Widget _settings(PanelHermesAgent agent) {
    final l = context.appLocalizations;
    return generateSection(
      atTop: true,
      items: [
        DecorationListItem(
          leading: const GlyphIcon(AppGlyphs.sparkle),
          title: Text(l.panelHermesModel),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Flexible(
                child: Text(
                  agent.model.isEmpty ? l.unknown : agent.model,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const DisclosureIndicator(),
            ],
          ),
          onPressed: () => _openForm(
            PanelHermesModelForm(serverId: _serverId, agent: agent),
          ),
        ),
        if (agent.provider.isNotEmpty)
          DecorationListItem(
            leading: const GlyphIcon(AppGlyphs.key),
            title: Text(l.panelHermesProvider),
            subtitle: Text(agent.provider),
            trailing: _takesCommands
                ? TonalButton(
                    size: TonalButtonSize.compact,
                    label: l.panelHermesProviderChange,
                    onPressed: () => _openTerminal(_providerCommand),
                  )
                : null,
          ),
        DecorationListItem(
          leading: const GlyphIcon(AppGlyphs.account),
          title: Text(l.panelHermesSoul),
          subtitle: Text(l.panelHermesSoulHint),
          trailing: _loadingSoul
              ? const ActivityIndicator(size: 20)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    if (!agent.soul) Text(l.panelSettingsNotSet),
                    const DisclosureIndicator(),
                  ],
                ),
          onPressed: _loadingSoul ? null : () => unawaited(_editSoul()),
        ),
        if (agent.version.isNotEmpty)
          DecorationListItem(
            leading: const GlyphIcon(AppGlyphs.info),
            title: Text(l.panelAppVersion),
            subtitle: Text(agent.version),
            trailing: _takesCommands
                ? TonalButton(
                    size: TonalButtonSize.compact,
                    label: l.update,
                    onPressed: () => _openTerminal(_updateCommand),
                  )
                : null,
          ),
      ],
      footer: l.panelHermesApplyTip,
      last: true,
    );
  }

  Widget _pause(bool locked) {
    final l = context.appLocalizations;
    final colors = context.colorScheme;
    final color = locked ? colors.onSurface.opacity38 : colors.error;
    return generateGroup([
      DecorationListItem(
        leading: GlyphIcon(AppGlyphs.block, color: color),
        title: Text(l.panelHermesPause, style: TextStyle(color: color)),
        subtitle: Text(l.panelHermesPauseTip),
        onPressed: locked
            ? null
            : () => _openForm(
                PanelHermesPauseForm(
                  serverId: _serverId,
                  account: widget.account,
                ),
              ),
      ),
    ]);
  }

  Widget _page(PanelHermes hermes) {
    final agent = hermes.agents
        .where((agent) => agent.account == widget.account)
        .firstOrNull;
    if (agent == null) {
      return const SizedBox.shrink();
    }
    final locked = _locked(hermes);
    return PanelSoftwarePage(
      children: [
        if (agent.paused) _paused(agent, locked),
        if (agent.gateways.isEmpty) _noGateway(),
        for (final gateway in agent.gateways)
          _gateway(
            hermes,
            gateway,
            locked: locked,
            named: agent.gateways.length > 1,
          ),
        _settings(agent),
        if (!agent.paused) _pause(locked),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PanelSoftwareContent(
      serverId: _serverId,
      value: ref.watch(panelHermesProvider(_serverId)),
      onRetry: _refresh,
      builder: _page,
    );
  }
}

/// Saves through [change] and closes once the panel took it; [issue] is this
/// form's own objection, [refusal] its words for what the panel refused.
mixin _HermesForm<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  var _attempted = false;
  var _saving = false;
  Object? _serverError;

  String? issue();

  String? refusal(PanelException error);

  Future<void> change(PanelAdmin admin);

  String? get shownError {
    final own = _attempted ? issue() : null;
    if (own != null) {
      return own;
    }
    final error = _serverError;
    if (error == null) {
      return null;
    }
    return (error is PanelException ? refusal(error) : null) ??
        panelErrorMessage(error);
  }

  void edited() {
    if (_attempted || _serverError != null) {
      setState(() {
        _attempted = false;
        _serverError = null;
      });
    }
  }

  Future<void> save() async {
    if (_saving) {
      return;
    }
    if (issue() != null) {
      setState(() => _attempted = true);
      return;
    }
    final admin = ref.read(panelAdminProvider.notifier);
    setState(() {
      _saving = true;
      _serverError = null;
    });
    final error = await panelFormChange(() => change(admin));
    if (!mounted) {
      return;
    }
    setState(() {
      _saving = false;
      _attempted = true;
      _serverError = error;
    });
    if (error == null && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop();
    }
  }
}

class PanelHermesModelForm extends ConsumerStatefulWidget {
  const PanelHermesModelForm({
    super.key,
    required this.serverId,
    required this.agent,
  });

  final String serverId;
  final PanelHermesAgent agent;

  @override
  ConsumerState<PanelHermesModelForm> createState() =>
      _PanelHermesModelFormState();
}

class _PanelHermesModelFormState extends ConsumerState<PanelHermesModelForm>
    with _HermesForm<PanelHermesModelForm> {
  late final _model = TextEditingController(text: widget.agent.model);

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  @override
  String? issue() {
    final model = _model.text.trim();
    return model.length > _maxModel || !_modelName.hasMatch(model)
        ? context.appLocalizations.panelHermesModelInvalid
        : null;
  }

  @override
  String? refusal(PanelException error) => error.code == 'invalid'
      ? context.appLocalizations.panelHermesModelInvalid
      : null;

  @override
  Future<void> change(PanelAdmin admin) => admin.setHermesModel(
    widget.serverId,
    widget.agent.account,
    _model.text.trim(),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final error = shownError;
    return FormPage(
      title: l.panelHermesModel,
      onSave: save,
      saving: _saving,
      error: error,
      children: [
        generateSection(
          items: [
            FormRow(
              title: l.panelHermesModel,
              invalid: error != null,
              trailing: FormRowTextField(
                controller: _model,
                hintText: 'grok-4',
                autocorrect: false,
                inputFormatters: TextInputLimits.limit(_maxModel),
                onChanged: (_) => edited(),
                onFieldSubmitted: (_) => save(),
              ),
            ),
            if (widget.agent.provider.isNotEmpty)
              FormRow(
                title: l.panelHermesProvider,
                trailing: Text(widget.agent.provider),
              ),
          ],
          footer: widget.agent.account == _terminalAccount
              ? l.panelHermesModelTip
              : l.panelHermesModelElsewhere(widget.agent.account),
          last: true,
        ),
      ],
    );
  }
}

class PanelHermesPauseForm extends ConsumerStatefulWidget {
  const PanelHermesPauseForm({
    super.key,
    required this.serverId,
    required this.account,
  });

  final String serverId;
  final String account;

  @override
  ConsumerState<PanelHermesPauseForm> createState() =>
      _PanelHermesPauseFormState();
}

class _PanelHermesPauseFormState extends ConsumerState<PanelHermesPauseForm>
    with _HermesForm<PanelHermesPauseForm> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  String? issue() => _reason.text.trim().runes.length > _maxPauseReason
      ? context.appLocalizations.panelHermesPauseReasonInvalid
      : null;

  @override
  String? refusal(PanelException error) => error.code == 'invalid'
      ? context.appLocalizations.panelHermesPauseReasonInvalid
      : null;

  @override
  Future<void> change(PanelAdmin admin) =>
      admin.pauseHermes(widget.serverId, widget.account, _reason.text.trim());

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final error = shownError;
    return FormPage(
      title: l.panelHermesPause,
      saveLabel: l.panelHermesPause,
      onSave: save,
      saving: _saving,
      error: error,
      children: [
        generateSection(
          items: [
            FormRow(
              title: l.panelHermesPauseReason,
              invalid: error != null,
              trailing: FormRowTextField(
                controller: _reason,
                hintText: l.panelHermesPauseReasonHint,
                inputFormatters: TextInputLimits.limit(_maxPauseReason),
                onChanged: (_) => edited(),
                onFieldSubmitted: (_) => save(),
              ),
            ),
          ],
          footer: l.panelHermesPauseTip,
          last: true,
        ),
      ],
    );
  }
}

class PanelHermesSoulForm extends ConsumerStatefulWidget {
  const PanelHermesSoulForm({
    super.key,
    required this.serverId,
    required this.account,
    required this.text,
  });

  final String serverId;
  final String account;
  final String text;

  @override
  ConsumerState<PanelHermesSoulForm> createState() =>
      _PanelHermesSoulFormState();
}

class _PanelHermesSoulFormState extends ConsumerState<PanelHermesSoulForm>
    with _HermesForm<PanelHermesSoulForm> {
  late final _text = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  String? issue() {
    final text = _text.text;
    return utf8.encode(text).length > panelHermesMaxSoulBytes ||
            text.contains('\u0000')
        ? context.appLocalizations.panelHermesSoulTooLong
        : null;
  }

  @override
  String? refusal(PanelException error) => switch (error) {
    PanelException(code: 'invalid') =>
      context.appLocalizations.panelHermesSoulTooLong,
    PanelException(code: 'conflict', field: 'state') =>
      context.appLocalizations.panelHermesSoulRefused,
    _ => null,
  };

  @override
  Future<void> change(PanelAdmin admin) =>
      admin.setHermesSoul(widget.serverId, widget.account, _text.text);

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final error = shownError;
    return FormPage(
      title: l.panelHermesSoul,
      onSave: save,
      saving: _saving,
      error: error,
      children: [
        generateSection(
          items: [
            DecorationListItem(
              invalid: error != null,
              title: TextField(
                controller: _text,
                minLines: 12,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                style: AppTextStyle.footnote.of(context).toJetBrainsMono,
                onChanged: (_) => edited(),
                decoration: InputDecoration.collapsed(
                  border: const NoInputBorder(),
                  hintText: l.panelHermesSoulHint,
                ),
              ),
            ),
          ],
          footer: l.panelHermesSoulTip,
          last: true,
        ),
      ],
    );
  }
}
