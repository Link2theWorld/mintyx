import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_backup.dart';
import 'package:fl_clash/common/panel_pairing_issue.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const backupPasswordMinLength = 8;

const _busyIndicator = RepaintBoundary(child: ActivityIndicator(size: 20));

/// Without a [password] the backup lists the servers and leaves out their
/// secrets.
final class BackupPairingsChoice {
  const BackupPairingsChoice([this.password]);

  final BackupPassword? password;
}

enum _PairingsField { password, repeat }

class BackupPairingsForm extends StatefulWidget {
  const BackupPairingsForm({super.key});

  @override
  State<BackupPairingsForm> createState() => _BackupPairingsFormState();
}

class _BackupPairingsFormState extends State<BackupPairingsForm> {
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  final _repeatFocus = FocusNode();
  var _include = false;
  var _attempted = false;

  @override
  void dispose() {
    _password.dispose();
    _repeat.dispose();
    _repeatFocus.dispose();
    super.dispose();
  }

  ({_PairingsField field, String message})? _issue(
    AppLocalizations appLocalizations,
  ) {
    if (!_include) {
      return null;
    }
    if (_password.text.runes.length < backupPasswordMinLength) {
      return (
        field: _PairingsField.password,
        message: appLocalizations.backupPasswordShort,
      );
    }
    if (_repeat.text != _password.text) {
      return (
        field: _PairingsField.repeat,
        message: appLocalizations.backupPasswordMismatch,
      );
    }
    return null;
  }

  void _setInclude(bool value) {
    setState(() {
      _include = value;
      _attempted = false;
    });
  }

  void _handleChanged(String _) {
    if (_attempted) {
      setState(() {});
    }
  }

  void _submit() {
    if (_issue(context.appLocalizations) != null) {
      setState(() => _attempted = true);
      return;
    }
    Navigator.of(context).pop(
      BackupPairingsChoice(_include ? BackupPassword(_password.text) : null),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final issue = _attempted ? _issue(appLocalizations) : null;
    final limit = TextInputLimits.limit(TextInputLimits.password);
    return FormPage(
      title: appLocalizations.backup,
      saveLabel: appLocalizations.backup,
      onSave: _submit,
      error: issue?.message,
      children: [
        generateSection(
          footer: appLocalizations.backupPanelPairingsDesc,
          items: [
            FormRow(
              title: appLocalizations.backupPanelPairings,
              onPressed: () => _setInclude(!_include),
              trailing: Switch(value: _include, onChanged: _setInclude),
            ),
          ],
        ),
        if (_include)
          generateSection(
            footer: appLocalizations.backupPasswordNote,
            items: [
              FormRow(
                title: appLocalizations.backupPassword,
                invalid: issue?.field == _PairingsField.password,
                trailing: FormRowSecretTextField(
                  controller: _password,
                  hintText: appLocalizations.backupPasswordRule,
                  textInputAction: TextInputAction.next,
                  inputFormatters: limit,
                  onChanged: _handleChanged,
                  onFieldSubmitted: (_) => _repeatFocus.requestFocus(),
                ),
              ),
              FormRow(
                title: appLocalizations.backupPasswordRepeat,
                invalid: issue?.field == _PairingsField.repeat,
                trailing: FormRowSecretTextField(
                  controller: _repeat,
                  focusNode: _repeatFocus,
                  hintText: appLocalizations.required,
                  textInputAction: TextInputAction.done,
                  inputFormatters: limit,
                  onChanged: _handleChanged,
                  onFieldSubmitted: (_) => _submit(),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// Pops the opened entries, an empty list to skip them, or null to cancel.
class PanelPairingsUnlockDialog extends StatefulWidget {
  const PanelPairingsUnlockDialog({super.key, required this.open});

  final PanelPairingsOpener open;

  @override
  State<PanelPairingsUnlockDialog> createState() =>
      _PanelPairingsUnlockDialogState();
}

class _PanelPairingsUnlockDialogState extends State<PanelPairingsUnlockDialog> {
  final _password = TextEditingController();
  var _opening = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    final appLocalizations = context.appLocalizations;
    if (_opening) {
      return;
    }
    if (_password.text.isEmpty) {
      setState(() {
        _error = appLocalizations.emptyTip(appLocalizations.backupPassword);
      });
      return;
    }
    setState(() {
      _opening = true;
      _error = null;
    });
    try {
      final entries = await widget.open(BackupPassword(_password.text));
      if (mounted) {
        Navigator.of(context).pop(entries);
      }
    } catch (e) {
      if (e is! BackupException) {
        commonPrint.log(
          'backup pairings not opened: ${compactError(e)}',
          logLevel: LogLevel.warning,
        );
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _opening = false;
        _error = switch (e) {
          BackupException(failure: BackupFailure.wrongPassword) =>
            appLocalizations.backupPasswordWrong,
          _ => appLocalizations.invalidBackupFile,
        };
      });
    }
  }

  void _close([List<PanelBackupEntry>? entries]) {
    Navigator.of(context).pop(entries);
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    return AlertDialog(
      title: appLocalizations.backupPassword,
      trailing: _opening ? _busyIndicator : null,
      hasFields: true,
      actions: [
        TextButton(
          onPressed: _opening ? null : _close,
          child: Text(appLocalizations.cancel),
        ),
        TextButton(
          onPressed: _opening ? null : () => _close(const []),
          child: Text(appLocalizations.restorePanelPairingsSkip),
        ),
        TextButton(
          onPressed: _opening ? null : _unlock,
          child: Text(appLocalizations.restore),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Text(appLocalizations.restorePanelPairingsDesc),
          SecretTextFormField(
            controller: _password,
            autofocus: true,
            decoration: InputDecoration(
              hintText: appLocalizations.backupPassword,
              errorText: _error,
            ),
            textInputAction: TextInputAction.done,
            inputFormatters: TextInputLimits.limit(TextInputLimits.password),
            onFieldSubmitted: (_) => _unlock(),
          ),
        ],
      ),
    );
  }
}

String restoreSummary(
  AppLocalizations appLocalizations,
  PanelRestoreReport report,
) {
  final counts = [
    if (report.added > 0) appLocalizations.panelRestoreAdded(report.added),
    if (report.refilled > 0)
      appLocalizations.panelRestoreRefilled(report.refilled),
    if (report.replaced > 0)
      appLocalizations.panelRestoreReplaced(report.replaced),
    if (report.working.isNotEmpty)
      appLocalizations.panelRestoreWorking(report.working.length),
    if (report.kept > 0) appLocalizations.panelRestoreKept(report.kept),
    for (final notice in PanelRestoreNotice.values)
      if (report.notices.contains(notice))
        switch (notice) {
          PanelRestoreNotice.newer => appLocalizations.panelRestoreNewer,
          PanelRestoreNotice.unreadable =>
            appLocalizations.panelRestoreUnreadable,
          PanelRestoreNotice.saveFailed => appLocalizations.panelListSaveFailed,
        },
  ];
  return [
    appLocalizations.restoreSuccess,
    if (counts.isNotEmpty) counts.join('\n'),
    for (final (:server, issue: _) in report.needsPairing)
      [
        '${_label(server)} · ${appLocalizations.panelNeedsPairing}',
        ..._repairLines(appLocalizations, server),
      ].join('\n'),
    if (report.unreachable.isNotEmpty)
      [
        for (final server in report.unreachable)
          '${_label(server)} · ${appLocalizations.panelUnreachable}',
      ].join('\n'),
  ].join('\n\n');
}

List<String> _repairLines(
  AppLocalizations appLocalizations,
  PanelServer server,
) {
  final (:text, :command) = panelRepairHint(appLocalizations, server);
  return [
    text,
    if (command != null) ...[appLocalizations.panelRepairTerminal, command],
  ];
}

String _label(PanelServer server) =>
    server.name.trim().isEmpty ? server.host : server.name;
