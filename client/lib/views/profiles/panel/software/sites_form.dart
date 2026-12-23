import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/software/folder_picker.dart';
import 'package:fl_clash/views/profiles/panel/software/sites_address.dart';
import 'package:fl_clash/views/profiles/panel/software/sites_picture.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _exampleDomain = 'blog.example.com';
const _examplePort = '3000';
const _exampleFolder = '/var/www/blog';
const _usualFolder = '/var/www';

/// Changes [site], or takes a new one through its kind and then its form.
/// Completes with the site as the panel saved it.
Future<PanelSite?> showPanelSiteForm(
  BuildContext context, {
  required String serverId,
  required String server,
  PanelSite? site,
}) => showFormSheet<PanelSite>(
  context: context,
  props: nestedPagedSheetProps,
  builder: (_) => NestedPagedSheet(
    builder: (_) => site == null
        ? _KindPage(serverId: serverId, server: server)
        : _SiteForm(
            serverId: serverId,
            server: server,
            kind: site.kind,
            site: site,
          ),
  ),
);

class _KindPage extends StatelessWidget {
  const _KindPage({required this.serverId, required this.server});

  final String serverId;
  final String server;

  Widget _choice(
    BuildContext context, {
    required String kind,
    required String title,
    required String example,
  }) {
    return Card(
      radius: AppCorner.xl,
      padding: const EdgeInsets.fromLTRB(14, 22, 14, 18),
      onPressed: () => unawaited(
        pushNestedPage<void>(
          context,
          _SiteForm(serverId: serverId, server: server, kind: kind),
        ),
      ),
      child: Column(
        children: [
          PanelSitePicture(kind: kind),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTextStyle.headline.of(context),
          ),
          const SizedBox(height: 4),
          Text(
            example,
            textAlign: TextAlign.center,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: context.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return Scaffold(
      title: l.panelSiteAdd,
      body: ListView(
        shrinkWrap: true,
        padding: context.listInsets.page().copyWith(
          top: context.contentTopPadding,
          bottom: 20 + context.bottomInset,
        ),
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Expanded(
                  child: _choice(
                    context,
                    kind: 'proxy',
                    title: l.panelSiteKindProxy,
                    example: l.panelSiteKindProxyTip,
                  ),
                ),
                Expanded(
                  child: _choice(
                    context,
                    kind: 'static',
                    title: l.panelSiteKindStatic,
                    example: l.panelSiteKindStaticTip,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

typedef _Issue = ({String field, String message});

class _SiteForm extends ConsumerStatefulWidget {
  const _SiteForm({
    required this.serverId,
    required this.server,
    required this.kind,
    this.site,
  });

  final String serverId;

  /// `nginx` or `caddy`.
  final String server;

  /// `proxy` or `static`.
  final String kind;

  /// The site to change; null for a new one.
  final PanelSite? site;

  @override
  ConsumerState<_SiteForm> createState() => _SiteFormState();
}

class _SiteFormState extends ConsumerState<_SiteForm> {
  late final _domain = TextEditingController(text: _writtenDomain);
  late final _target = TextEditingController(text: _writtenTarget);
  late final _port = TextEditingController(
    text: widget.site?.visitorPort.toString(),
  );
  late var _https = widget.site?.https ?? false;
  var _attempted = false;
  var _saving = false;
  ({Object error, PanelSiteInput input})? _refused;

  bool get _isStatic => widget.kind == 'static';

  bool get _canEncrypt => widget.server == 'caddy';

  /// In its own letters, unless those would not be taken back, as an emoji's.
  String get _writtenDomain {
    final domain = widget.site?.domains.firstOrNull ?? '';
    final text = panelSiteDomainText(domain);
    return parsePanelSiteDomain(text) == domain ? text : domain;
  }

  /// As short as it can be typed: the port alone where that means the same.
  String get _writtenTarget => (widget.site?.target ?? '').replaceFirst(
    RegExp(r'^http://127\.0\.0\.1:(?=\d+$)'),
    '',
  );

  String? get _lineOn443 {
    if (!_canEncrypt || !_https) {
      return null;
    }
    final lines = ref.watch(panelLinesProvider(widget.serverId)).value;
    return lines
        ?.where((line) => line.port == panelSiteHttpsPort)
        .firstOrNull
        ?.name;
  }

  int get _usualPort => switch (_https) {
    false => panelSiteHttpPort,
    true when _lineOn443 != null => panelSiteSpareHttpsPort,
    true => panelSiteHttpsPort,
  };

  int? get _visitorPort =>
      _port.text.isEmpty ? _usualPort : int.tryParse(_port.text);

  @override
  void dispose() {
    _domain.dispose();
    _target.dispose();
    _port.dispose();
    super.dispose();
  }

  void _edited() => setState(() {
    _attempted = false;
    _refused = null;
  });

  void _setHttps(bool https) {
    const usual = {
      panelSiteHttpPort,
      panelSiteHttpsPort,
      panelSiteSpareHttpsPort,
    };
    if (usual.contains(int.tryParse(_port.text))) {
      _port.clear();
    }
    _https = https;
    _edited();
  }

  String get _exampleTarget =>
      _isStatic ? _exampleFolder : 'http://127.0.0.1:$_examplePort';

  String? get _parsedTarget => _isStatic
      ? parsePanelSiteFolder(_target.text)
      : parsePanelSiteUpstream(_target.text);

  /// Either what to send or the first thing wrong with it.
  (PanelSiteInput?, _Issue?) _read() {
    final l = context.appLocalizations;
    (PanelSiteInput?, _Issue?) wrong(String field, String message) =>
        (null, (field: field, message: message));
    final domain = parsePanelSiteDomain(_domain.text);
    if (domain == null) {
      return wrong('domain', l.panelDomainInvalid);
    }
    final target = _parsedTarget;
    if (target == null) {
      return wrong(
        'target',
        _isStatic ? l.panelSiteFolderTip : l.panelSiteTargetTip,
      );
    }
    final port = _visitorPort;
    if (port == null || !isPanelPort(port)) {
      return wrong('port', l.panelLinePortInvalid);
    }
    if (_https && port == panelSiteHttpPort) {
      return wrong('port', l.panelSitePort80);
    }
    if (!_https && port == panelSiteHttpsPort) {
      return wrong('port', l.panelSitePort443);
    }
    final local = _isStatic ? null : panelSiteLocalPort(target);
    if (local != null &&
        (local == port || _https && local == panelSiteHttpPort)) {
      return wrong('target', l.panelSiteTargetSelf);
    }
    return (
      PanelSiteInput(
        domain: domain,
        port: port,
        kind: widget.kind,
        target: target,
        https: _https,
      ),
      null,
    );
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    final (input, _) = _read();
    if (input == null) {
      setState(() => _attempted = true);
      return;
    }
    final l = context.appLocalizations;
    final desk = ref.read(panelDeskProvider.notifier);
    final site = widget.site;
    setState(() {
      _saving = true;
      _refused = null;
    });
    PanelSite? saved;
    final error = await panelFormChange(() async {
      saved = site == null
          ? await desk.createSite(widget.serverId, widget.server, input)
          : await desk.updateSite(
              widget.serverId,
              widget.server,
              site.id,
              input,
            );
    });
    if (saved != null) {
      dialogs.showBanner(l.panelVisitorSaved, level: BannerLevel.success);
    }
    if (!mounted) {
      return;
    }
    if (error == null) {
      context.safeNestedPop(saved);
      return;
    }
    setState(() {
      _saving = false;
      _refused = (error: error, input: input);
    });
  }

  Future<void> _browse() async {
    final folder = await showPanelFolderPicker(
      context,
      serverId: widget.serverId,
      start: parsePanelSiteFolder(_target.text) ?? _usualFolder,
    );
    if (folder != null && mounted) {
      _target.text = folder;
      _edited();
    }
  }

  _Issue? get _issue {
    final refused = _refused;
    if (refused != null) {
      return (
        field: panelErrorField(refused.error),
        message: panelSiteRefusal(
          context.appLocalizations,
          refused.error,
          server: widget.server,
          site: refused.input,
        ),
      );
    }
    return _attempted ? _read().$2 : null;
  }

  Widget _field(
    TextEditingController controller, {
    required String hint,
    int maxLength = TextInputLimits.hostValue,
    bool digits = false,
    bool autofocus = false,
  }) {
    return FormRowTextField(
      controller: controller,
      hintText: hint,
      autofocus: autofocus,
      autocorrect: false,
      keyboardType: digits ? TextInputType.number : TextInputType.url,
      textInputAction: TextInputAction.next,
      inputFormatters: digits
          ? TextInputLimits.digitsOnly(TextInputLimits.port)
          : TextInputLimits.limit(maxLength),
      onChanged: (_) => _edited(),
      onFieldSubmitted: (_) => unawaited(_save()),
    );
  }

  Widget _preview() {
    final l = context.appLocalizations;
    final target = _parsedTarget;
    final written = _domain.text.trim();
    final domain = parsePanelSiteDomain(written);
    final port = _visitorPort ?? _usualPort;
    return _SitePath(
      kind: widget.kind,
      https: _https,
      url: panelSiteUrl(
        written.isEmpty
            ? _exampleDomain
            : domain == null
            ? written
            : panelSiteDomainText(domain),
        port,
        https: _https,
      ),
      urlIsExample: written.isEmpty,
      source: panelSiteSource(l, widget.kind, target ?? _exampleTarget) ?? '',
      sourceIsExample: target == null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final issue = _issue;
    bool invalid(String field) => issue?.field == field;
    final lineOn443 = _lineOn443;
    final host = ref.watch(panelServerProvider(widget.serverId))?.host ?? '';
    return FormPage(
      title: widget.site == null ? l.panelSiteAdd : l.panelSiteEdit,
      onSave: () => unawaited(_save()),
      saving: _saving,
      error: issue?.message,
      children: [
        _preview(),
        const SizedBox(height: 16),
        generateSection(
          items: [
            FormRow(
              title: l.domain,
              invalid: invalid('domain'),
              trailing: _field(
                _domain,
                hint: _exampleDomain,
                maxLength: TextInputLimits.domain,
                autofocus: widget.site == null,
              ),
            ),
          ],
          footer: l.panelSiteDomainTip(host),
          atTop: true,
        ),
        generateSection(
          items: [
            FormRow(
              title: _isStatic ? l.panelSiteFolder : l.panelSiteTarget,
              invalid: invalid('target'),
              trailing: !_isStatic
                  ? _field(_target, hint: _examplePort)
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(child: _field(_target, hint: _exampleFolder)),
                        MinIconButtonTheme(
                          child: IconButton(
                            tooltip: l.panelSiteFolder,
                            onPressed: () => unawaited(_browse()),
                            icon: GlyphIcon(
                              AppGlyphs.folder,
                              color: context.colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
          footer: _isStatic ? null : l.panelSiteTargetTip,
        ),
        generateSection(
          items: [
            if (_canEncrypt)
              FormRow(
                title: l.panelSiteHttps,
                invalid: invalid('https'),
                onPressed: () => _setHttps(!_https),
                trailing: Switch(
                  value: _https,
                  semanticLabel: l.panelSiteHttps,
                  onChanged: _setHttps,
                ),
              ),
            FormRow(
              title: l.panelSiteVisitorPort,
              invalid: invalid('port'),
              trailing: _field(_port, hint: '$_usualPort', digits: true),
            ),
          ],
          footer: !_canEncrypt
              ? null
              : lineOn443 == null || _visitorPort != panelSiteSpareHttpsPort
              ? l.panelSiteHttpsTip
              : panelSiteSpareNote(l, lineOn443),
          last: true,
        ),
      ],
    );
  }
}

/// What a visitor types, over what that shows them.
class _SitePath extends StatelessWidget {
  const _SitePath({
    required this.kind,
    required this.https,
    required this.url,
    required this.urlIsExample,
    required this.source,
    required this.sourceIsExample,
  });

  static const _well = 36.0;

  final String kind;
  final bool https;
  final String url;
  final bool urlIsExample;
  final String source;
  final bool sourceIsExample;

  Widget _stop(BuildContext context, Glyph glyph, Widget text) {
    final colorScheme = context.colorScheme;
    return Row(
      spacing: 12,
      children: [
        SizedBox.square(
          dimension: _well,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: SurfaceLevel.inset.colorOf(colorScheme),
              shape: AppShape.circle,
            ),
            child: Center(
              child: GlyphIcon(
                glyph,
                size: 20,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        Expanded(child: text),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final muted = colorScheme.onSurfaceVariant;
    return Card(
      inert: true,
      radius: AppCorner.xl,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _stop(
            context,
            https ? AppGlyphs.lock : AppGlyphs.proxies,
            Text(
              url,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.headline
                  .of(context)
                  .copyWith(color: urlIsExample ? muted : null),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: _well / 2 - 8),
            child: SizedBox(
              height: 24,
              child: Center(
                widthFactor: 1,
                child: GlyphIcon(AppGlyphs.arrowDown, size: 16, color: muted),
              ),
            ),
          ),
          _stop(
            context,
            panelSiteGlyph(kind),
            Text(
              source,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: DashboardText.rowTitle(
                context,
              ).copyWith(color: sourceIsExample ? muted : null),
            ),
          ),
        ],
      ),
    );
  }
}
