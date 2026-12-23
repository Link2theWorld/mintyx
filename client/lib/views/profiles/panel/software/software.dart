import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/views/profiles/panel/hermes.dart';
import 'package:fl_clash/views/profiles/panel/software/agents.dart';
import 'package:fl_clash/views/profiles/panel/software/docker.dart';
import 'package:fl_clash/views/profiles/panel/software/fail2ban.dart';
import 'package:fl_clash/views/profiles/panel/software/iperf3.dart';
import 'package:fl_clash/views/profiles/panel/software/processes.dart';
import 'package:fl_clash/views/profiles/panel/software/sites.dart';
import 'package:fl_clash/views/profiles/panel/software/vnstat.dart';
import 'package:fl_clash/views/profiles/panel/software/window.dart';
import 'package:flutter/widgets.dart';

/// The page of one piece of software: its own where the app has one, else the
/// bare frame, which can still install, start and remove it.
class PanelAppView extends StatelessWidget {
  const PanelAppView({
    super.key,
    required this.serverId,
    required this.appId,
    this.onOpenTerminal,
  });

  final String serverId;
  final String appId;
  final ValueChanged<String>? onOpenTerminal;

  @override
  Widget build(BuildContext context) {
    return switch (appId) {
      'nginx' || 'caddy' => PanelSitesWindow(
        serverId: serverId,
        server: appId,
        onOpenTerminal: onOpenTerminal,
      ),
      'docker' => PanelDockerWindow(
        serverId: serverId,
        onOpenTerminal: onOpenTerminal,
      ),
      'vnstat' => PanelVnstatWindow(
        serverId: serverId,
        onOpenTerminal: onOpenTerminal,
      ),
      'iperf3' => PanelIperf3Window(
        serverId: serverId,
        onOpenTerminal: onOpenTerminal,
      ),
      'htop' => PanelProcessesWindow(
        serverId: serverId,
        onOpenTerminal: onOpenTerminal,
      ),
      'fail2ban' => PanelFail2banWindow(
        serverId: serverId,
        onOpenTerminal: onOpenTerminal,
      ),
      'claude-code' || 'codex' => PanelAgentWindow(
        serverId: serverId,
        appId: appId,
        onOpenTerminal: onOpenTerminal,
      ),
      panelHermesId => PanelHermesWindow(
        serverId: serverId,
        onOpenTerminal: onOpenTerminal,
      ),
      _ => PanelSoftwareWindow(
        serverId: serverId,
        appId: appId,
        onOpenTerminal: onOpenTerminal,
      ),
    };
  }
}
