part of 'lines.dart';

String _protocolDescription(
  String protocol,
  AppLocalizations appLocalizations,
) => switch (protocol) {
  PanelProtocols.reality => appLocalizations.panelLineRealityDesc,
  PanelProtocols.xhttp => appLocalizations.panelLineXhttpDesc,
  PanelProtocols.hysteria2 => appLocalizations.panelLineHysteria2Desc,
  PanelProtocols.naive => appLocalizations.panelLineNaiveDesc,
  _ => appLocalizations.panelLineForwardDesc,
};

/// Fetches a REALITY draft for [region], "" standing for automatic, and
/// remembers the region once the panel answered for it.
Future<PanelLineInput> _draftReality(
  PanelAdmin admin,
  String serverId,
  String region,
) async {
  final draft = await admin.draftLine(
    serverId,
    PanelProtocols.reality,
    region: region.isEmpty ? null : region,
  );
  unawaited(preferences.savePanelLineRegion(serverId, region));
  return draft;
}

/// Asks the panel for a new line's defaults, then moves on to its form; the
/// row asked from spins meanwhile, since a REALITY draft takes a while.
mixin _LineDrafting<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  String? _pending;

  PanelServer get _server;

  Future<void> _draft(String row, String protocol, {String? region}) async {
    if (_pending != null) {
      return;
    }
    final admin = ref.read(panelAdminProvider.notifier);
    setState(() {
      _pending = row;
    });
    PanelLineInput? draft;
    try {
      draft = region == null
          ? await admin.draftLine(_server.id, protocol)
          : await _draftReality(admin, _server.id, region);
    } catch (error) {
      dialogs.showBanner(panelErrorMessage(error), level: BannerLevel.error);
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _pending = null;
    });
    if (draft != null) {
      unawaited(
        pushNestedPage<void>(
          context,
          _LineEditor(server: _server, initial: draft, region: region),
        ),
      );
    }
  }

  Widget _choice({
    required String row,
    required String title,
    Glyph? glyph,
    String? subtitle,
    TextStyle? subtitleStyle,
    bool busy = false,
    bool opensPage = true,
    VoidCallback? onPressed,
  }) {
    return DecorationListItem(
      leading: glyph == null ? null : GlyphIcon(glyph),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle, style: subtitleStyle),
      trailing: busy || _pending == row
          ? const ActivityIndicator(size: 20)
          : onPressed == null || !opensPage
          ? null
          : const DisclosureIndicator(),
      onPressed: _pending == null && !busy ? onPressed : null,
    );
  }

  Widget _page({required String title, required Widget section}) {
    return Scaffold(
      title: title,
      body: ListView(
        shrinkWrap: true,
        padding: context.listInsets.page().copyWith(
          top: context.sectionsTopPadding,
          bottom: 20 + context.bottomInset,
        ),
        children: [section],
      ),
    );
  }
}

class _NewLinePage extends ConsumerStatefulWidget {
  const _NewLinePage({required this.server});

  final PanelServer server;

  @override
  ConsumerState<_NewLinePage> createState() => _NewLinePageState();
}

class _NewLinePageState extends ConsumerState<_NewLinePage> with _LineDrafting {
  @override
  PanelServer get _server => widget.server;

  Future<void> _pick(String protocol) async {
    if (protocol != PanelProtocols.reality) {
      return _draft(protocol, protocol);
    }
    final region = await preferences.getPanelLineRegion(_server.id);
    if (!mounted) {
      return;
    }
    if (region == null) {
      unawaited(pushNestedPage<void>(context, _RegionPage(server: _server)));
      return;
    }
    return _draft(protocol, protocol, region: region);
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final overview = ref.watch(panelOverviewProvider(_server.id));
    final engine = overview.value?.engine;
    final noCaddy = engine != null && !engine.canServeNaive;
    return _page(
      title: appLocalizations.panelLineNew,
      section: generateSection(
        title: appLocalizations.panelLineType,
        atTop: true,
        last: true,
        items: [
          for (final protocol in PanelProtocols.all)
            if (protocol == PanelProtocols.naive && noCaddy)
              _choice(
                row: protocol,
                glyph: _protocolGlyph(protocol),
                title: panelProtocolLabel(protocol, appLocalizations),
                subtitle:
                    '${appLocalizations.panelNoCaddy}\n'
                    '${appLocalizations.panelLineNaiveRecheck}',
                subtitleStyle: TextStyle(color: context.colorScheme.warning),
                busy: overview.isLoading,
                opensPage: false,
                onPressed: () =>
                    ref.invalidate(panelOverviewProvider(_server.id)),
              )
            else
              _choice(
                row: protocol,
                glyph: _protocolGlyph(protocol),
                title: panelProtocolLabel(protocol, appLocalizations),
                subtitle: _protocolDescription(protocol, appLocalizations),
                onPressed: () => unawaited(_pick(protocol)),
              ),
        ],
      ),
    );
  }
}

class _RegionPage extends ConsumerStatefulWidget {
  const _RegionPage({required this.server});

  final PanelServer server;

  @override
  ConsumerState<_RegionPage> createState() => _RegionPageState();
}

class _RegionPageState extends ConsumerState<_RegionPage> with _LineDrafting {
  @override
  PanelServer get _server => widget.server;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    return _page(
      title: appLocalizations.panelLineRegion,
      section: generateSection(
        footer: appLocalizations.panelLineRegionHelp,
        atTop: true,
        last: true,
        items: [
          for (final region in ['', ...panelRegions])
            _choice(
              row: region,
              title: panelRegionLabel(appLocalizations, region),
              onPressed: () => unawaited(
                _draft(region, PanelProtocols.reality, region: region),
              ),
            ),
        ],
      ),
    );
  }
}
