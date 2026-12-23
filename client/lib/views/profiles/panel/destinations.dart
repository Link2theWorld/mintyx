import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/account.dart';
import 'package:fl_clash/views/profiles/panel/apps.dart';
import 'package:fl_clash/views/profiles/panel/attacks.dart';
import 'package:fl_clash/views/profiles/panel/audit.dart';
import 'package:fl_clash/views/profiles/panel/exits.dart';
import 'package:fl_clash/views/profiles/panel/logs.dart';
import 'package:fl_clash/views/profiles/panel/reach.dart';
import 'package:fl_clash/views/profiles/panel/route_graph.dart';
import 'package:fl_clash/views/profiles/panel/rules.dart';
import 'package:fl_clash/views/profiles/panel/settings.dart';
import 'package:fl_clash/views/profiles/panel/software/files.dart';
import 'package:flutter/widgets.dart';

/// The panel's sections, which the dock on a phone switches between in order.
enum PanelDesktopTab {
  overview,
  lines,
  visitors,
  manage;

  Glyph get glyph => switch (this) {
    overview => AppGlyphs.dashboard,
    lines => AppGlyphs.nodeGroup,
    visitors => AppGlyphs.devices,
    manage => AppGlyphs.tools,
  };

  String label(AppLocalizations appLocalizations) => switch (this) {
    overview => appLocalizations.overview,
    lines => appLocalizations.panelLines,
    visitors => appLocalizations.panelVisitors,
    manage => appLocalizations.panelManage,
  };
}

/// The pages the manage section opens, in the order it lists them.
enum PanelManagePage {
  exits,
  rules,
  routeGraph,
  reach,
  attacks,
  apps,
  files,
  audit,
  logs,
  settings,
  account;

  Glyph get glyph => switch (this) {
    exits => AppGlyphs.split,
    rules => AppGlyphs.rules,
    routeGraph => AppGlyphs.routeGraph,
    reach => AppGlyphs.radar,
    attacks => AppGlyphs.block,
    apps => AppGlyphs.appsList,
    files => AppGlyphs.folder,
    audit => AppGlyphs.clock,
    logs => AppGlyphs.logs,
    settings => AppGlyphs.settings,
    account => AppGlyphs.account,
  };

  String label(AppLocalizations appLocalizations) => switch (this) {
    exits => appLocalizations.panelExitsAndRouting,
    rules => appLocalizations.panelRules,
    routeGraph => appLocalizations.panelRouteGraph,
    reach => appLocalizations.panelReach,
    attacks => appLocalizations.panelAttacks,
    apps => appLocalizations.panelAppCenter,
    files => appLocalizations.panelFiles,
    audit => appLocalizations.panelAudit,
    logs => appLocalizations.panelEngineLogs,
    settings => appLocalizations.panelSettingsTitle,
    account => appLocalizations.panelAccount,
  };

  Widget page(String serverId) => switch (this) {
    exits => PanelExitsView(serverId: serverId),
    rules => PanelRulesView(serverId: serverId),
    routeGraph => PanelRouteGraphView(serverId: serverId),
    reach => PanelReachView(serverId: serverId),
    attacks => PanelAttacksView(serverId: serverId),
    apps => PanelAppsView(serverId: serverId),
    files => PanelFilesView(serverId: serverId),
    audit => PanelAuditView(serverId: serverId),
    logs => PanelEngineLogsView(serverId: serverId),
    settings => PanelSettingsView(serverId: serverId),
    account => PanelAccountView(serverId: serverId),
  };
}
