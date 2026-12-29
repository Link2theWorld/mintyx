import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> openPanelRemoteLineEditor(
  BuildContext context, {
  required PanelServer server,
  required PanelVisitor visitor,
  PanelRemoteLine? line,
}) {
  return showFormSheet<void>(
    context: context,
    props: panelSheetProps(context),
    builder: (_) =>
        _RemoteLineForm(server: server, visitor: visitor, line: line),
  );
}

/// The visitor's lines on other servers, which its subscription lists after
/// this server's own.
List<Widget> panelRemoteLineSections(
  BuildContext context, {
  required PanelServer server,
  required PanelVisitor visitor,
  required AsyncValue<List<PanelRemoteLine>> remoteLines,
}) {
  final appLocalizations = context.appLocalizations;
  final title = appLocalizations.panelVisitorRemoteLines;
  final actions = [
    IconButtonData(
      glyph: AppGlyphs.add,
      tooltip: appLocalizations.panelVisitorRemoteAdd,
      onPressed: () =>
          openPanelRemoteLineEditor(context, server: server, visitor: visitor),
    ),
  ];
  final lines = remoteLines.value;
  if (lines == null || lines.isEmpty) {
    return [
      SliverToBoxAdapter(
        child: generateSection(
          title: title,
          actions: actions,
          footer: lines == null
              ? null
              : appLocalizations.panelVisitorRemoteHint,
          last: true,
          items: [
            if (lines == null)
              panelSectionNote(context, error: remoteLines.error)
            else
              DecorationListItem(
                title: Text(
                  appLocalizations.panelVisitorRemoteEmpty,
                  style: AppTextStyle.body.of(context).toLight,
                ),
              ),
          ],
        ),
      ),
    ];
  }
  return [
    generateSliverSection(
      title: title,
      actions: actions,
      footer: appLocalizations.panelVisitorRemoteBalanceHint,
      last: true,
      items: lines,
      itemBuilder: (line) => _RemoteLineItem(
        key: ValueKey(line.id),
        server: server,
        visitor: visitor,
        line: line,
      ),
    ),
  ];
}

String _summary(PanelExitSummary summary) {
  final kind = summary.protocol == PanelProtocols.hysteria2
      ? 'Hysteria2'
      : 'VLESS · ${summary.network == 'xhttp' ? 'XHTTP' : 'REALITY'}';
  final host = summary.host.contains(':') ? '[${summary.host}]' : summary.host;
  return '$kind · $host:${summary.port}';
}

class _RemoteLineItem extends ConsumerWidget {
  const _RemoteLineItem({
    super.key,
    required this.server,
    required this.visitor,
    required this.line,
  });

  final PanelServer server;
  final PanelVisitor visitor;
  final PanelRemoteLine line;

  void _edit(BuildContext context) {
    openPanelRemoteLineEditor(
      context,
      server: server,
      visitor: visitor,
      line: line,
    );
  }

  Future<void> _delete(WidgetRef ref) async {
    final appLocalizations = currentAppLocalizations;
    final admin = ref.read(panelAdminProvider.notifier);
    final confirmed = await dialogs.showMessage(
      message: TextSpan(
        text: appLocalizations.panelVisitorRemoteDeleteTip(line.name),
      ),
      confirmText: appLocalizations.delete,
      destructive: true,
    );
    if (confirmed != true) {
      return;
    }
    if (await panelRun(
      () => admin.deleteRemoteLine(server.id, visitor.id, line.id),
    )) {
      dialogs.showBanner(
        appLocalizations.panelVisitorRemoteDeleted,
        level: BannerLevel.success,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    return ContextMenuRegion(
      menuBuilder: (_) => [
        PopupMenuItem(
          glyph: AppGlyphs.edit,
          label: appLocalizations.edit,
          onPressed: () => _edit(context),
        ),
        PopupMenuItem(
          danger: true,
          glyph: AppGlyphs.delete,
          label: appLocalizations.delete,
          onPressed: () => _delete(ref),
        ),
      ],
      child: DecorationListItem(
        leading: GlyphIcon(ProtocolGlyphs.of(line.summary.protocol)),
        title: Text(line.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(_summary(line.summary)),
        onPressed: () => _edit(context),
      ),
    );
  }
}

enum _RemoteField { link, name }

/// Adds a line from another server's share link, or renames one or swaps
/// its link; an empty link keeps the one the panel has.
class _RemoteLineForm extends ConsumerStatefulWidget {
  const _RemoteLineForm({
    required this.server,
    required this.visitor,
    this.line,
  });

  final PanelServer server;
  final PanelVisitor visitor;
  final PanelRemoteLine? line;

  @override
  ConsumerState<_RemoteLineForm> createState() => _RemoteLineFormState();
}

class _RemoteLineFormState extends ConsumerState<_RemoteLineForm> {
  late final TextEditingController _link;
  late final TextEditingController _name;
  var _attempted = false;
  var _saving = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _link = TextEditingController();
    _name = TextEditingController(text: widget.line?.name ?? '');
  }

  @override
  void dispose() {
    _link.dispose();
    _name.dispose();
    super.dispose();
  }

  void _changed(String _) {
    if (_attempted || _error != null) {
      setState(() => _error = null);
    }
  }

  ({_RemoteField field, String message})? _issue(
    AppLocalizations appLocalizations,
  ) {
    if (widget.line == null && _link.text.trim().isEmpty) {
      return (
        field: _RemoteField.link,
        message: appLocalizations.panelVisitorRemoteLinkRequired,
      );
    }
    return null;
  }

  _RemoteField? _fieldOf(Object error) {
    final field = panelErrorField(error);
    if (field.startsWith('link')) {
      return _RemoteField.link;
    }
    return field.startsWith('name') ? _RemoteField.name : null;
  }

  Future<void> _submit() async {
    if (_saving) {
      return;
    }
    final appLocalizations = context.appLocalizations;
    if (_issue(appLocalizations) != null) {
      setState(() => _attempted = true);
      return;
    }
    final admin = ref.read(panelAdminProvider.notifier);
    final serverId = widget.server.id;
    final visitorId = widget.visitor.id;
    final line = widget.line;
    final name = _name.text.trim();
    final link = _link.text.trim();
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await panelFormChange(
      () => line == null
          ? admin.createRemoteLine(serverId, visitorId, name: name, link: link)
          : admin.updateRemoteLine(
              serverId,
              visitorId,
              line.id,
              name: name,
              link: link,
            ),
    );
    if (!mounted) {
      return;
    }
    if (error != null) {
      setState(() {
        _saving = false;
        _attempted = true;
        _error = error;
      });
      return;
    }
    dialogs.showBanner(
      line == null
          ? appLocalizations.panelVisitorRemoteAdded
          : appLocalizations.panelVisitorSaved,
      level: BannerLevel.success,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final adding = widget.line == null;
    final issue = _attempted ? _issue(appLocalizations) : null;
    final error = _error;
    final invalid = issue?.field ?? (error == null ? null : _fieldOf(error));
    return FormPage(
      title: adding
          ? appLocalizations.panelVisitorRemoteAdd
          : appLocalizations.panelVisitorRemoteEdit,
      saveLabel: adding ? appLocalizations.add : appLocalizations.save,
      onSave: _submit,
      saving: _saving,
      error:
          issue?.message ?? (error == null ? null : panelErrorMessage(error)),
      children: [
        generateSection(
          title: appLocalizations.panelVisitorRemoteLink,
          footer: appLocalizations.panelVisitorRemoteLinkHelp,
          items: [
            DecorationListItem(
              invalid: invalid == _RemoteField.link,
              title: TextField(
                controller: _link,
                autofocus: adding,
                minLines: 3,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                autocorrect: false,
                inputFormatters: TextInputLimits.limit(
                  TextInputLimits.shareLink,
                ),
                onChanged: _changed,
                decoration: InputDecoration.collapsed(
                  border: const NoInputBorder(),
                  hintText: adding
                      ? 'vless://… / hysteria2://…'
                      : appLocalizations.panelKeepCurrent,
                ),
              ),
            ),
          ],
        ),
        generateSection(
          footer: adding
              ? appLocalizations.panelVisitorRemoteNameHelp
              : appLocalizations.panelVisitorRemoteNameHelpEdit,
          last: true,
          items: [
            FormRow(
              title: appLocalizations.name,
              invalid: invalid == _RemoteField.name,
              trailing: FormRowTextField(
                controller: _name,
                hintText: appLocalizations.optional,
                textInputAction: TextInputAction.done,
                inputFormatters: TextInputLimits.limit(TextInputLimits.name),
                onChanged: _changed,
                onFieldSubmitted: (_) => _submit(),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
