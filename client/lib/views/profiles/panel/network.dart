import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _maxPort = 65535;
const _webPorts = {80, 443};
const _protos = ['', 'tcp', 'udp'];

String _protoLabel(AppLocalizations l, String proto) =>
    proto.isEmpty ? l.panelRuleNetworkBoth : proto.toUpperCase();

String _portText(PanelFirewallPort port) =>
    port.to > port.from ? '${port.from}–${port.to}' : '${port.from}';

/// What the port is for, and with it why it cannot be closed; null where the
/// server cannot tell.
({Glyph glyph, String? text}) _purposeOf(
  AppLocalizations l,
  PanelFirewallPort port,
) => switch (port.lockedBy) {
  'ssh' => (glyph: AppGlyphs.terminal, text: l.panelPortForSsh),
  'panel' => (glyph: AppGlyphs.dashboard, text: l.panelPortForPanel),
  'certificate' => (
    glyph: AppGlyphs.certificate,
    text: l.panelPortForCertificate,
  ),
  'rule' => (glyph: AppGlyphs.gavel, text: l.panelPortForRule),
  'line' => (glyph: AppGlyphs.nodeGroup, text: l.panelPortForLine(port.line)),
  _ when port.line.isNotEmpty => (
    glyph: AppGlyphs.nodeGroup,
    text: l.panelPortForStoppedLine(port.line),
  ),
  _ when port.from == port.to && _webPorts.contains(port.from) => (
    glyph: AppGlyphs.proxies,
    text: l.panelAppPurposeWebsite,
  ),
  _ => (glyph: AppGlyphs.lockOpen, text: null),
};

/// Which ports the server lets in, and its network acceleration.
class PanelNetworkSection extends ConsumerStatefulWidget {
  const PanelNetworkSection({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<PanelNetworkSection> createState() =>
      _PanelNetworkSectionState();
}

class _PanelNetworkSectionState extends ConsumerState<PanelNetworkSection> {
  final _closing = <PanelFirewallPort>{};

  /// What the switch was just moved to, until the server answers.
  bool? _boost;

  PanelHostNetworkProvider get _provider =>
      panelHostNetworkProvider(widget.serverId);

  Future<void> _settled() =>
      ref.read(_provider.future).then<void>((_) {}, onError: (Object _) {});

  Future<void> _close(PanelFirewallPort port) async {
    final l = context.appLocalizations;
    final confirmed = await dialogs.showMessage(
      title: l.panelPortClose,
      message: TextSpan(text: l.panelPortCloseConfirm(_portText(port))),
      confirmText: l.panelPortClose,
      destructive: true,
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final desk = ref.read(panelDeskProvider.notifier);
    setState(() => _closing.add(port));
    if (await panelRun(() => desk.closePort(widget.serverId, port)) &&
        mounted) {
      await _settled();
    }
    if (mounted) {
      setState(() => _closing.remove(port));
    }
  }

  Future<void> _setBoost(bool on) async {
    final desk = ref.read(panelDeskProvider.notifier);
    setState(() => _boost = on);
    if (await panelRun(() => desk.setNetworkBoost(widget.serverId, on)) &&
        mounted) {
      await _settled();
    }
    if (mounted) {
      setState(() => _boost = null);
    }
  }

  void _add() {
    unawaited(
      showFormSheet<void>(
        context: context,
        props: panelSheetProps(context),
        builder: (_) => _OpenPortForm(serverId: widget.serverId),
      ),
    );
  }

  Widget _port(PanelFirewallPort port) {
    final l = context.appLocalizations;
    final (:glyph, :text) = _purposeOf(l, port);
    return DecorationListItem(
      leading: GlyphIcon(glyph),
      title: Text.rich(
        TextSpan(
          text: _portText(port),
          children: [
            TextSpan(
              text: '  ${_protoLabel(l, port.proto)}',
              style: DashboardText.label(context),
            ),
          ],
        ),
      ),
      subtitle: text == null ? null : Text(text),
      trailing: _closing.contains(port)
          ? const Padding(
              padding: EdgeInsets.all(10),
              child: ActivityIndicator(size: 20),
            )
          : port.locked
          ? Tooltip(
              message: text ?? '',
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: GlyphIcon(
                  AppGlyphs.lock,
                  size: 18,
                  color: context.colorScheme.onSurfaceVariant.opacity60,
                ),
              ),
            )
          : IconButton(
              tooltip: l.panelPortClose,
              onPressed: () => unawaited(_close(port)),
              icon: const GlyphIcon(AppGlyphs.close, size: 20),
            ),
    );
  }

  Widget _ports(PanelFirewall firewall) {
    final l = context.appLocalizations;
    if (firewall.backend.isEmpty) {
      return generateSection(
        title: l.panelPortsOpen,
        items: [
          DecorationListItem(
            leading: const GlyphIcon(AppGlyphs.lockOpen),
            title: Text(l.panelPortsAllOpen),
          ),
        ],
        footer: l.panelPortsAllOpenTip,
      );
    }
    return generateSection(
      title: l.panelPortsOpen,
      actions: [
        IconButtonData(
          glyph: AppGlyphs.add,
          tooltip: l.panelPortOpen,
          onPressed: _add,
        ),
      ],
      items: firewall.ports.isEmpty
          ? [
              DecorationListItem(
                leading: const GlyphIcon(AppGlyphs.lock),
                title: Text(l.panelPortsNone),
              ),
            ]
          : firewall.ports.map(_port),
      footer: l.panelPortsTip,
    );
  }

  Widget _acceleration(PanelNetworkBoost boost) {
    final l = context.appLocalizations;
    final on = _boost ?? boost.on;
    return generateSection(
      items: [
        DecorationListItem(
          leading: const GlyphIcon(AppGlyphs.speed),
          title: Text(l.panelBoost),
          trailing: Switch(
            value: on,
            semanticLabel: l.panelBoost,
            onChanged: boost.supported && _boost == null ? _setBoost : null,
          ),
        ),
      ],
      footer: boost.supported ? l.panelBoostTip : l.panelBoostUnsupported,
    );
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(_provider);
    final network = value.value;
    if (network == null) {
      return generateSection(
        title: context.appLocalizations.panelPortsOpen,
        items: [panelSectionNote(context, error: value.error)],
      );
    }
    return Column(
      children: [_ports(network.firewall), _acceleration(network.boost)],
    );
  }
}

class _OpenPortForm extends ConsumerStatefulWidget {
  const _OpenPortForm({required this.serverId});

  final String serverId;

  @override
  ConsumerState<_OpenPortForm> createState() => _OpenPortFormState();
}

class _OpenPortFormState extends ConsumerState<_OpenPortForm> {
  final _port = TextEditingController();
  var _proto = _protos.first;
  var _attempted = false;
  var _saving = false;
  Object? _error;

  int? get _number => switch (int.tryParse(_port.text)) {
    final port? when port >= 1 && port <= _maxPort => port,
    _ => null,
  };

  @override
  void dispose() {
    _port.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final port = _number;
    if (_saving) {
      return;
    }
    if (port == null) {
      setState(() => _attempted = true);
      return;
    }
    final desk = ref.read(panelDeskProvider.notifier);
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await panelFormChange(
      () => desk.openPort(widget.serverId, port, _proto),
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _saving = false;
      _error = error;
    });
    if (error == null && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final invalid = _attempted && _number == null;
    final error = _error;
    return FormPage(
      title: l.panelPortOpen,
      saveLabel: l.add,
      onSave: _save,
      saving: _saving,
      error: invalid
          ? l.panelLinePortInvalid
          : error == null
          ? null
          : panelErrorMessage(error),
      children: [
        generateSection(
          items: [
            FormRow(
              title: l.port,
              invalid: invalid,
              trailing: FormRowTextField(
                controller: _port,
                hintText: '8080',
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: TextInputLimits.digitsOnly(
                  TextInputLimits.port,
                ),
                onChanged: (_) => setState(() => _error = null),
                onFieldSubmitted: (_) => _save(),
              ),
            ),
            ListItem<String>.options(
              title: Text(l.contentKind),
              options: _protos,
              value: _proto,
              textBuilder: (proto) => _protoLabel(l, proto),
              onChanged: (proto) => setState(() => _proto = proto),
            ),
          ],
          footer: l.panelPortKindTip,
        ),
      ],
    );
  }
}
