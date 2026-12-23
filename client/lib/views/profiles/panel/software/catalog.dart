import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _jobPollInterval = Duration(seconds: 2);
const _idlePollInterval = Duration(seconds: 30);
final _portInMessage = RegExp(r'port (\d+)');

String panelAppName(String id) => switch (id) {
  'nginx' => 'Nginx',
  'caddy' => 'Caddy',
  'docker' => 'Docker',
  'vnstat' => 'vnStat',
  'iperf3' => 'iPerf3',
  'fail2ban' => 'Fail2Ban',
  'claude-code' => 'Claude Code',
  'hermes-agent' => 'Hermes Agent',
  'codex' => 'Codex',
  _ => id,
};

/// What the software is for, in a word or two; null for one this version of
/// the app has never heard of.
String? panelAppPurpose(AppLocalizations l, String id) => switch (id) {
  'nginx' || 'caddy' => l.panelAppPurposeWebsite,
  'docker' => l.panelAppPurposeDocker,
  'vnstat' => l.panelAppPurposeVnstat,
  'iperf3' => l.panelAppPurposeIperf3,
  'htop' => l.panelAppPurposeHtop,
  'fail2ban' => l.panelAppPurposeFail2ban,
  'claude-code' || 'codex' => l.panelAppPurposeCoding,
  'hermes-agent' => l.panelAppPurposeChat,
  _ => null,
};

/// The software's name and purpose on one line.
String panelAppLabel(AppLocalizations l, String id) {
  final name = panelAppName(id);
  final purpose = panelAppPurpose(l, id);
  return purpose == null ? name : l.panelAppLabel(name, purpose);
}

/// The two parts of [panelAppLabel] for two lines, the leading one first:
/// Chinese readers go by the purpose, others by the name.
({String title, String? detail}) panelAppHeading(
  AppLocalizations l,
  String id,
) {
  final name = panelAppName(id);
  final purpose = panelAppPurpose(l, id);
  if (purpose == null) {
    return (title: name, detail: null);
  }
  return l.localeName.startsWith('zh')
      ? (title: purpose, detail: name)
      : (title: name, detail: purpose);
}

String? panelAppDescription(AppLocalizations l, String id) => switch (id) {
  'nginx' => l.panelAppDescNginx,
  'caddy' => l.panelAppDescCaddy,
  'docker' => l.panelAppDescDocker,
  'vnstat' => l.panelAppDescVnstat,
  'iperf3' => l.panelAppDescIperf3,
  'htop' => l.panelAppDescHtop,
  'fail2ban' => l.panelAppDescFail2ban,
  'claude-code' => l.panelAppDescClaudeCode,
  'codex' => l.panelAppDescCodex,
  'hermes-agent' => l.panelAppDescHermesAgent,
  _ => null,
};

String panelAppUnsupportedReason(AppLocalizations l, String reason) =>
    switch (reason) {
      'os' => l.panelAppUnsupportedOs,
      'root' => l.panelAppUnsupportedRoot,
      'systemd' => l.panelAppUnsupportedSystemd,
      'apt' => l.panelAppUnsupportedApt,
      _ => reason,
    };

String panelAppActionLabel(AppLocalizations l, String action) =>
    switch (action) {
      'install' => l.panelAppInstall,
      'remove' => l.panelAppUninstall,
      'start' => l.panelAppStart,
      'stop' => l.panelAppStop,
      'restart' => l.restart,
      _ => action,
    };

Glyph panelAppActionGlyph(String action) => switch (action) {
  'install' => AppGlyphs.cloudDownload,
  'remove' => AppGlyphs.delete,
  'start' => AppGlyphs.play,
  'stop' => AppGlyphs.stopLarge,
  _ => AppGlyphs.reset,
};

String panelAppBusyText(AppLocalizations l, String action) => switch (action) {
  'install' => l.panelAppBusyInstall,
  'remove' => l.panelAppBusyRemove,
  'start' => l.panelAppBusyStart,
  'stop' => l.panelAppBusyStop,
  'restart' => l.panelAppBusyRestart,
  _ => action,
};

String panelAppDoneText(AppLocalizations l, PanelAppJob job) {
  final name = panelAppName(job.app);
  return switch (job.action) {
    'install' => l.panelAppDoneInstall(name),
    'remove' => l.panelAppDoneRemove(name),
    'start' => l.panelAppDoneStart(name),
    'stop' => l.panelAppDoneStop(name),
    _ => l.panelAppDoneRestart(name),
  };
}

String panelAppFailedText(AppLocalizations l, PanelAppJob job) {
  final name = panelAppName(job.app);
  return switch (job.action) {
    'install' => l.panelAppFailedInstall(name),
    'remove' => l.panelAppFailedRemove(name),
    'start' => l.panelAppFailedStart(name),
    'stop' => l.panelAppFailedStop(name),
    _ => l.panelAppFailedRestart(name),
  };
}

List<String> panelAppActionsOf(PanelApp app) => [
  if (!app.installed) 'install',
  if (app.installed && app.service)
    ...(app.status == 'running' ? ['restart', 'stop'] : ['start']),
  if (app.installed) 'remove',
];

/// What "open in terminal" runs in the server's shell; "" for the shell alone.
String panelAppTerminalCommand(PanelApp app) {
  final open = app.open;
  return open != null && open.kind == 'cli' ? open.command : '';
}

PanelSoftwareStatus panelAppStatus(AppLocalizations l, PanelApp app) {
  if (!app.installed) {
    return (
      text: app.others.isEmpty
          ? l.panelAppStatusNotInstalled
          : l.panelAppStatusOthers,
      tone: PanelTone.neutral,
    );
  }
  return switch (app.service ? app.status : '') {
    'running' => (text: l.running, tone: PanelTone.good),
    'stopped' => (text: l.panelAppStatusStopped, tone: PanelTone.neutral),
    'failed' => (text: l.panelAppStatusFailed, tone: PanelTone.bad),
    _ => (text: l.panelAppStatusInstalled, tone: PanelTone.neutral),
  };
}

String? _conflictMessage(
  AppLocalizations l,
  PanelException error,
  PanelApp app,
) {
  if (error.code != 'conflict') {
    return null;
  }
  return switch (error.field) {
    'port' => switch (int.tryParse(
          _portInMessage.firstMatch(error.message)?.group(1) ?? '',
        ) ??
        app.ports.firstOrNull) {
      final port? => l.panelAppPortTaken(port),
      null => l.panelPortTaken,
    },
    'job' => l.panelAppJobBusy,
    'state' => l.panelAppStateChanged,
    'host' => l.panelAppUnsupported,
    _ => null,
  };
}

/// Polls fast while a job runs, and tells how a job it saw running ended.
mixin PanelAppActions<T extends ConsumerStatefulWidget>
    on ConsumerState<T>, ActivePollingMixin<T> {
  String get serverId;

  String? sendingApp;
  ProviderSubscription<AsyncValue<PanelApps>>? _apps;

  bool get _jobRunning =>
      ref.read(panelAppsProvider(serverId)).value?.job?.isRunning ?? false;

  /// Whether this page tells how [job] ended.
  bool announces(PanelAppJob job);

  @override
  Duration get pollInterval =>
      _jobRunning ? _jobPollInterval : _idlePollInterval;

  @override
  bool get pollOnStart => false;

  @override
  Future<void> poll(PollGuard isCurrent) =>
      ref.refresh(panelAppsProvider(serverId).future);

  @override
  void initState() {
    super.initState();
    followApps();
  }

  /// To call again once [serverId] names another server.
  void followApps() {
    _apps?.close();
    _apps = ref.listenManual(
      panelAppsProvider(serverId),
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
        !announces(after) ||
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

  bool appsLocked(PanelApps apps) =>
      !apps.supported || sendingApp != null || (apps.job?.isRunning ?? false);

  void refreshApps() => ref
    ..invalidate(panelAppsProvider(serverId))
    ..invalidate(panelHermesProvider(serverId));

  /// What the context menu of [app]'s icon or row offers.
  List<PopupMenuItem> appMenuItems(
    PanelApps apps,
    PanelApp app, {
    required VoidCallback onOpen,
    required ValueChanged<String> onOpenTerminal,
  }) {
    final l = context.appLocalizations;
    final locked = appsLocked(apps);
    return [
      PopupMenuItem(
        glyph: AppGlyphs.openExternal,
        label: l.panelAppOpen,
        onPressed: onOpen,
      ),
      if (app.onServer)
        PopupMenuItem(
          glyph: AppGlyphs.terminal,
          label: l.panelOpenInTerminal,
          onPressed: () => onOpenTerminal(panelAppTerminalCommand(app)),
        ),
      if (apps.supported)
        for (final (index, action) in panelAppActionsOf(app).indexed)
          PopupMenuItem(
            section: index == 0 ? const PopupMenuSection() : null,
            glyph: panelAppActionGlyph(action),
            label: panelAppActionLabel(l, action),
            danger: action == 'remove',
            onPressed: locked
                ? null
                : () => unawaited(runAppAction(app, action)),
          ),
    ];
  }

  Future<void> runAppAction(PanelApp app, String action) async {
    final l = context.appLocalizations;
    final admin = ref.read(panelAdminProvider.notifier);
    final id = serverId;
    final name = panelAppName(app.id);
    final confirm = switch (action) {
      'stop' => l.panelAppStopConfirm(name),
      'remove' => l.panelAppRemoveConfirm(name),
      _ => null,
    };
    if (confirm != null) {
      final confirmed = await dialogs.showMessage(
        title: panelAppActionLabel(l, action),
        message: TextSpan(text: confirm),
        confirmText: panelAppActionLabel(l, action),
        destructive: true,
      );
      if (confirmed != true || !mounted) {
        return;
      }
    }
    setState(() => sendingApp = app.id);
    await panelRun(() async {
      try {
        await admin.runAppAction(id, app.id, action);
      } on PanelException catch (error) {
        final message = _conflictMessage(l, error, app);
        if (message == null) {
          rethrow;
        }
        throw MessageException(message);
      }
    });
    if (mounted) {
      setState(() => sendingApp = null);
    }
  }
}
