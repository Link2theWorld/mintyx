import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/software/agent_sign_in.dart';
import 'package:fl_clash/views/profiles/panel/software/catalog.dart';
import 'package:fl_clash/views/profiles/panel/software/folder_picker.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/views/profiles/panel/software/window.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' show posix;

const _pollInterval = Duration(seconds: 5);
const _recentFolders = 6;

/// Where Claude Code and Codex are started from: they stay command-line
/// programs, and this puts what people do around them on buttons.
class PanelAgentWindow extends ConsumerWidget {
  const PanelAgentWindow({
    super.key,
    required this.serverId,
    required this.appId,
    this.onOpenTerminal,
  });

  final String serverId;

  /// `claude-code` or `codex`.
  final String appId;
  final ValueChanged<String>? onOpenTerminal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PanelSoftwareWindow(
      serverId: serverId,
      appId: appId,
      onOpenTerminal: onOpenTerminal,
      needsRunning: false,
      onRefresh: () => ref.invalidate(panelCodingAgentsProvider(serverId)),
      tabs: [
        (
          label: panelAppName(appId),
          builder: (_) => _LaunchPad(
            serverId: serverId,
            appId: appId,
            onOpenTerminal: onOpenTerminal,
          ),
        ),
      ],
    );
  }
}

/// What the user went to the terminal for, and how many looks at the server
/// it is worth before giving up on it.
enum _Errand {
  signIn(200),
  start(200),
  signOut(30),
  update(60);

  const _Errand(this.looks);

  final int looks;
}

class _LaunchPad extends ConsumerStatefulWidget {
  const _LaunchPad({
    required this.serverId,
    required this.appId,
    required this.onOpenTerminal,
  });

  final String serverId;
  final String appId;
  final ValueChanged<String>? onOpenTerminal;

  @override
  ConsumerState<_LaunchPad> createState() => _LaunchPadState();
}

class _LaunchPadState extends ConsumerState<_LaunchPad>
    with WidgetsBindingObserver, ActivePollingMixin<_LaunchPad> {
  _Errand? _errand;
  var _looks = 0;
  var _versionBefore = '';

  /// "" is the home folder.
  var _folder = '';
  var _folders = const <String>[];
  var _starting = false;
  String? _savingModel;

  late final _provider = panelCodingAgentsProvider(widget.serverId);

  PanelCodingAgent? _agentOf(PanelCodingAgents? agents) =>
      agents?.agents.where((agent) => agent.id == widget.appId).firstOrNull;

  @override
  void initState() {
    super.initState();
    ref.listenManual(_provider, (_, next) {
      if (!next.isLoading) {
        _settle(_agentOf(next.value));
      }
    });
    unawaited(_loadFolders());
  }

  @override
  Duration get pollInterval => _pollInterval;

  @override
  bool get canPoll => _errand != null && super.canPoll;

  @override
  Future<void> poll(PollGuard isCurrent) async {
    if (_looks == 0) {
      setState(() => _errand = null);
      return;
    }
    _looks--;
    ref.invalidate(_provider);
    await ref.read(_provider.future);
  }

  void _run(PanelCodingAgent agent, _Errand errand, String command) {
    if (errand != _Errand.start || agent.signedIn != true) {
      setState(() => _errand = errand);
      _looks = errand.looks;
      _versionBefore = agent.version;
      restartPolling();
    }
    openPanelTerminal(
      context,
      serverId: widget.serverId,
      title: panelAppName(widget.appId),
      command: command,
      onOpenTerminal: widget.onOpenTerminal,
    );
  }

  void _settle(PanelCodingAgent? agent) {
    final errand = _errand;
    if (agent == null || errand == null) {
      return;
    }
    final settled = switch (errand) {
      _Errand.signIn || _Errand.start => agent.signedIn ?? false,
      _Errand.signOut => agent.signedIn == false,
      _Errand.update => agent.version != _versionBefore,
    };
    if (!settled) {
      return;
    }
    setState(() => _errand = null);
    final l = context.appLocalizations;
    final name = panelAppName(widget.appId);
    final message = switch (errand) {
      _Errand.signIn || _Errand.start => l.panelAgentSignedInDone(name),
      _Errand.signOut => l.panelAgentSignedOutDone(name),
      _Errand.update => null,
    };
    if (message != null) {
      dialogs.showBanner(message, level: BannerLevel.success);
    }
  }

  Future<void> _loadFolders() async {
    final saved = await preferences.getPanelAgentFolders(widget.serverId);
    if (!mounted || saved.isEmpty) {
      return;
    }
    setState(() {
      _folder = saved.first;
      _folders = [...saved.where((folder) => folder.isNotEmpty)];
    });
  }

  Future<void> _remember(String folder, {bool forget = false}) async {
    final saved = await preferences.getPanelAgentFolders(widget.serverId);
    await preferences.savePanelAgentFolders(widget.serverId, [
      if (!forget) folder,
      ...saved.where((other) => other != folder).take(_recentFolders - 1),
    ]);
  }

  void _forget(String folder) {
    unawaited(_remember(folder, forget: true));
    setState(() {
      _folders = [..._folders.where((other) => other != folder)];
      if (_folder == folder) {
        _folder = '';
      }
    });
  }

  Future<void> _pickFolder() async {
    final picked = await showPanelFolderPicker(
      context,
      serverId: widget.serverId,
    );
    if (picked == null || !mounted) {
      return;
    }
    final folder = picked == panelHomeFolder ? '' : picked;
    setState(() {
      _folder = folder;
      if (folder.isNotEmpty && !_folders.contains(folder)) {
        _folders = [folder, ..._folders.take(_recentFolders - 2)];
      }
    });
  }

  /// Only an answer that says so counts: anything else is left for the
  /// terminal to report.
  Future<bool> _isGone(String folder) async {
    try {
      final api = await ref.read(panelApiProvider(widget.serverId).future);
      await api.folder(folder);
      return false;
    } on PanelException catch (error) {
      return error.status == 404 || error.status == 409;
    } on Exception {
      return false;
    }
  }

  Future<void> _start(PanelCodingAgent agent) async {
    if (_starting) {
      return;
    }
    final folder = _folder;
    if (folder.isNotEmpty) {
      setState(() => _starting = true);
      final gone = await _isGone(folder);
      if (!mounted) {
        return;
      }
      setState(() => _starting = false);
      if (gone) {
        _forget(folder);
        dialogs.showBanner(
          context.appLocalizations.panelAgentFolderGone,
          level: BannerLevel.error,
        );
        return;
      }
    }
    unawaited(_remember(folder));
    final open = agent.commands.open;
    _run(
      agent,
      _Errand.start,
      folder.isEmpty ? open : 'cd ${_shellQuoted(folder)} && $open',
    );
  }

  Future<void> _signOut(PanelCodingAgent agent) async {
    final l = context.appLocalizations;
    final confirmed = await dialogs.showMessage(
      title: l.panelAccountSignOut,
      message: TextSpan(
        text: l.panelAgentSignOutConfirm(panelAppName(widget.appId)),
      ),
      confirmText: l.panelAccountSignOut,
      destructive: true,
    );
    if (confirmed == true && mounted) {
      _run(agent, _Errand.signOut, agent.commands.signOut);
    }
  }

  Future<void> _setModel(PanelCodingAgent agent, String model) async {
    if (_savingModel != null || model == agent.model) {
      return;
    }
    final l = context.appLocalizations;
    setState(() => _savingModel = model);
    final saved = await panelRun(() async {
      try {
        await ref
            .read(panelDeskProvider.notifier)
            .setCodingAgentModel(widget.serverId, agent.id, model);
        await ref.read(_provider.future);
      } on PanelException catch (error) {
        throw error.conflictsOn('state')
            ? MessageException(l.panelAgentModelRefused)
            : error;
      }
    });
    if (!mounted) {
      return;
    }
    setState(() => _savingModel = null);
    if (saved) {
      dialogs.showBanner(
        l.panelAgentModelSaved(_modelName(l, model)),
        level: BannerLevel.success,
      );
    }
  }

  Widget _startCard(PanelCodingAgent agent, {required bool prominent}) {
    final l = context.appLocalizations;
    final onStart = _starting ? null : () => unawaited(_start(agent));
    return PanelBlock(
      title: l.panelAgentFolder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Chip(
                label: l.panelFilesHome,
                selected: _folder.isEmpty,
                onPressed: () => setState(() => _folder = ''),
              ),
              for (final folder in _folders)
                ContextMenuRegion(
                  key: ValueKey(folder),
                  menuItems: [
                    PopupMenuItem(
                      label: l.remove,
                      glyph: AppGlyphs.close,
                      onPressed: () => _forget(folder),
                    ),
                  ],
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 200),
                    child: Chip(
                      label: posix.basename(folder),
                      selected: _folder == folder,
                      onPressed: () => setState(() => _folder = folder),
                    ),
                  ),
                ),
              TonalButton(
                size: TonalButtonSize.section,
                glyph: AppGlyphs.folder,
                label: l.panelAgentPickFolder,
                onPressed: () => unawaited(_pickFolder()),
              ),
            ],
          ),
          if (_folder.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(_folder, style: DashboardText.label(context)),
          ],
          const SizedBox(height: 16),
          if (prominent)
            FilledButton.icon(
              style: ButtonStyle.from(minimumSize: const Size.fromHeight(52)),
              onPressed: onStart,
              icon: _starting
                  ? const ActivityIndicator(size: 18)
                  : const GlyphIcon(AppGlyphs.terminal, fill: 1),
              label: Text(l.panelAgentStart),
            )
          else
            TonalButton(
              size: TonalButtonSize.bar,
              glyph: AppGlyphs.terminal,
              label: l.panelAgentStart,
              onPressed: onStart,
            ),
        ],
      ),
    );
  }

  Widget _account(PanelCodingAgent agent) {
    final l = context.appLocalizations;
    final signedIn = agent.signedIn ?? false;
    final command = signedIn ? agent.commands.signOut : agent.commands.signIn;
    final plan = _planText(l, agent.plan);
    final title = signedIn
        ? (agent.account.isEmpty ? l.panelAgentSignedIn : agent.account)
        : l.panelAgentUnknown;
    return DecorationListItem(
      leading: GlyphIcon(
        AppGlyphs.account,
        color: signedIn ? context.colorScheme.success : null,
      ),
      title: Text(title),
      subtitle: signedIn && plan.isNotEmpty ? Text(plan) : null,
      trailing: command.isEmpty
          ? null
          : TonalButton(
              size: TonalButtonSize.compact,
              label: signedIn ? l.panelAccountSignOut : l.panelAccountSignIn,
              onPressed: () => signedIn
                  ? unawaited(_signOut(agent))
                  : _run(agent, _Errand.signIn, command),
            ),
    );
  }

  Widget _model(PanelCodingAgent agent) {
    final l = context.appLocalizations;
    final current = _savingModel ?? agent.model;
    final models = [
      '',
      ...agent.models,
      if (agent.model.isNotEmpty && !agent.models.contains(agent.model))
        agent.model,
    ];
    final color = context.colorScheme.onSurfaceVariant;
    PopupOpen? openMenu;
    return DecorationListItem(
      leading: const GlyphIcon(AppGlyphs.sparkle),
      title: Text(l.panelAgentModel),
      subtitle: Text(l.panelAgentModelTip),
      onPressed: _savingModel != null ? null : () => openMenu?.call(),
      trailing: PopupAnchor(
        targetBuilder: (open) {
          openMenu = open;
          return Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Flexible(
                child: Text(
                  _modelName(l, current),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.subheadline
                      .of(context)
                      .copyWith(color: color),
                ),
              ),
              if (_savingModel != null)
                const ActivityIndicator(size: 16)
              else
                GlyphIcon(AppGlyphs.picker, size: 16, color: color),
            ],
          );
        },
        popupBuilder: (_) => PopupMenu(
          items: [
            for (final model in models)
              PopupMenuItem(
                label: _modelName(l, model),
                subtitle: _modelHint(l, model),
                checked: model == agent.model,
                section: model == models.elementAtOrNull(1)
                    ? const PopupMenuSection()
                    : null,
                onPressed: () => unawaited(_setModel(agent, model)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _version(PanelCodingAgent agent) {
    final l = context.appLocalizations;
    final update = agent.commands.update;
    return DecorationListItem(
      leading: const GlyphIcon(AppGlyphs.info),
      title: Text(l.panelAppVersion),
      subtitle: agent.version.isEmpty ? null : Text(agent.version),
      trailing: update.isEmpty
          ? null
          : TonalButton(
              size: TonalButtonSize.compact,
              label: l.update,
              onPressed: () => _run(agent, _Errand.update, update),
            ),
    );
  }

  Widget _page(PanelCodingAgent agent) {
    final signIn = agent.commands.signIn;
    final signsIn = agent.signedIn == false && signIn.isNotEmpty;
    return PanelSoftwarePage(
      children: [
        if (signsIn)
          PanelAgentSignIn(
            agentId: agent.id,
            waiting: _errand == _Errand.signIn,
            onSignIn: () => _run(agent, _Errand.signIn, signIn),
          ),
        _startCard(agent, prominent: !signsIn),
        generateGroup([
          if (!signsIn) _account(agent),
          _model(agent),
          _version(agent),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PanelSoftwareContent(
      serverId: widget.serverId,
      value: ref.watch(_provider),
      onRetry: () => ref.invalidate(_provider),
      builder: (agents) {
        final l = context.appLocalizations;
        final agent = _agentOf(agents);
        if (agents.supported && agent != null) {
          return _page(agent);
        }
        return PanelEmptyState(
          title: l.panelAppUnsupported,
          message: agents.reason.isEmpty
              ? null
              : panelAppUnsupportedReason(l, agents.reason),
        );
      },
    );
  }
}

String _shellQuoted(String text) => "'${text.replaceAll("'", r"'\''")}'";

String _planText(AppLocalizations l, String plan) => switch (plan) {
  '' => '',
  'api' => l.panelAgentPlanApi,
  'chatgpt' => l.panelAgentPlanChatgpt,
  _ => l.panelAgentPlan(_capitalized(plan)),
};

String _capitalized(String word) =>
    word.isEmpty ? word : word[0].toUpperCase() + word.substring(1);

String _modelName(AppLocalizations l, String model) {
  if (model.isEmpty) {
    return l.defaultText;
  }
  if (model == 'opusplan') {
    return 'Opus + Sonnet';
  }
  if (!model.startsWith('gpt-')) {
    return model.contains('-') ? model : _capitalized(model);
  }
  final [_, ...words] = model.split('-');
  return ['GPT-${words.first}', ...words.skip(1).map(_capitalized)].join(' ');
}

String? _modelHint(AppLocalizations l, String model) =>
    switch (model.split('-').last) {
      'fable' => l.panelAgentModelHardest,
      'opus' || 'astra' => l.panelAgentModelCoding,
      'sonnet' || 'sol' => l.panelAgentModelDaily,
      'haiku' => l.panelAgentModelSimple,
      'opusplan' => l.panelAgentModelPlan,
      'terra' => l.panelAgentModelQuick,
      'luna' => l.panelAgentModelRepeat,
      _ => null,
    };
