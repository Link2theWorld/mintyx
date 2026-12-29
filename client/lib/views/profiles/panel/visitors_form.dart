import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/visitors.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show NumberFormat;

enum _Field { name, quota, resetDay, expiry, exit, lines, secret, hy2Secret }

_Field? _fieldOf(String field) => switch (field) {
  'name' => _Field.name,
  'quotaBytes' => _Field.quota,
  'quotaResetDay' => _Field.resetDay,
  'expiresAt' => _Field.expiry,
  'exitId' => _Field.exit,
  'lineIds' => _Field.lines,
  'secret' => _Field.secret,
  'hy2Secret' => _Field.hy2Secret,
  _ => null,
};

/// A GB as proxy apps count it.
const _bytesPerGb = 1024 * 1024 * 1024;
const _maxQuotaGb = 1000000;
const _hy2SecretMaxLength = 128;
const _uuidLength = 36;

final _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);
final _noWhitespace = RegExp(r'^\S*$');
final _date = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
final _gbNumber = RegExp(r'^\d*(?:([.,])(\d*))?$');

/// A point or comma is the decimal mark, but one this language does not use
/// as such before three digits, as in "1,000" in English, is refused: it
/// may group thousands.
double? _parseGb(String text, String decimalMark) {
  if (text.isEmpty) {
    return 0;
  }
  final match = _gbNumber.firstMatch(text);
  if (match == null ||
      (match.group(1) != decimalMark && match.group(2)?.length == 3)) {
    return null;
  }
  final gb = double.tryParse(text.replaceAll(',', '.'));
  return gb == null || !gb.isFinite ? null : gb;
}

int _gbToBytes(double gb) => gb <= 0
    ? 0
    : math.max(1, (math.min(gb, _maxQuotaGb) * _bytesPerGb).round());

/// Two decimals, or two significant digits for a quota under 0.01 GB, so a
/// limit never reads as 0, which would mean none.
String _bytesToGb(int bytes) {
  if (bytes <= 0) {
    return '';
  }
  final gb = bytes / _bytesPerGb;
  final rounded = gb >= 0.01
      ? (gb * 100).round() / 100
      : double.parse(gb.toStringAsPrecision(2));
  return rounded == rounded.truncateToDouble()
      ? '${rounded.toInt()}'
      : '$rounded';
}

DateTime visitorExpiryIn30Days(DateTime now) =>
    DateTime(now.year, now.month, now.day + 30);

DateTime? _parseDate(String text) {
  final match = _date.firstMatch(text);
  if (match == null) {
    return null;
  }
  final [year, month, day] = [
    for (var group = 1; group <= 3; group++) int.parse(match.group(group)!),
  ];
  final date = DateTime(year, month, day);
  return date.year == year && date.month == month && date.day == day
      ? date
      : null;
}

/// Creates a visitor or replaces one: everything the panel's visitor form
/// sets, the credentials of a visitor moved from another panel included.
class PanelVisitorForm extends ConsumerStatefulWidget {
  const PanelVisitorForm({super.key, required this.server, this.visitor});

  final PanelServer server;
  final PanelVisitor? visitor;

  @override
  ConsumerState<PanelVisitorForm> createState() => _PanelVisitorFormState();
}

class _PanelVisitorFormState extends ConsumerState<PanelVisitorForm> {
  late final TextEditingController _name;
  late final TextEditingController _quota;
  late final TextEditingController _expiry;
  late final TextEditingController _secret;
  late final TextEditingController _hy2Secret;
  late final String _initialQuota;
  late final String _initialExpiry;
  late int _resetDay;
  int? _exitId;
  late bool _someLines;
  late List<int> _lineIds;
  var _removeHy2Secret = false;
  var _attempted = false;
  var _saving = false;
  Object? _error;

  bool get _linesGone => widget.visitor?.lineIds?.isEmpty ?? false;

  bool get _hasHy2Secret => widget.visitor?.hasHy2Secret ?? false;

  String get _decimalMark => NumberFormat.decimalPattern(
    context.appLocalizations.localeName,
  ).symbols.DECIMAL_SEP;

  @override
  void initState() {
    super.initState();
    final visitor = widget.visitor;
    _initialQuota = _bytesToGb(visitor?.quotaBytes ?? 0);
    _initialExpiry = visitor?.expiresAt?.show ?? '';
    _name = TextEditingController(text: visitor?.name ?? '');
    _quota = TextEditingController(text: _initialQuota);
    _expiry = TextEditingController(text: _initialExpiry);
    _secret = TextEditingController();
    _hy2Secret = TextEditingController();
    _resetDay = visitor?.quotaResetDay ?? 0;
    _exitId = visitor?.exitId;
    _someLines = visitor?.lineIds != null;
    _lineIds = [...?visitor?.lineIds];
  }

  @override
  void dispose() {
    _name.dispose();
    _quota.dispose();
    _expiry.dispose();
    _secret.dispose();
    _hy2Secret.dispose();
    super.dispose();
  }

  void _update(VoidCallback change) {
    setState(() {
      change();
      _error = null;
    });
  }

  void _changed(String _) => _update(() {});

  void _setExpiry(DateTime? date) =>
      _update(() => _expiry.text = date?.show ?? '');

  ({_Field field, String message})? _issue(AppLocalizations appLocalizations) {
    if (_name.text.trim().isEmpty) {
      return (
        field: _Field.name,
        message: appLocalizations.emptyTip(appLocalizations.name),
      );
    }
    final quota = _quota.text.trim();
    if (quota != _initialQuota && _parseGb(quota, _decimalMark) == null) {
      return (
        field: _Field.quota,
        message: appLocalizations.panelVisitorQuotaInvalid,
      );
    }
    final expiry = _expiry.text.trim();
    if (expiry.isNotEmpty && expiry != _initialExpiry) {
      final date = _parseDate(expiry);
      if (date == null) {
        return (
          field: _Field.expiry,
          message: appLocalizations.panelVisitorExpiryInvalid,
        );
      }
      final now = DateTime.now();
      if (date.isBefore(DateTime(now.year, now.month, now.day))) {
        return (
          field: _Field.expiry,
          message: appLocalizations.panelVisitorExpiryPast,
        );
      }
    }
    if (_someLines && _lineIds.isEmpty && !_linesGone) {
      return (
        field: _Field.lines,
        message: appLocalizations.panelVisitorPickLine,
      );
    }
    final secret = _secret.text.trim();
    if (secret.isNotEmpty && !_uuid.hasMatch(secret)) {
      return (
        field: _Field.secret,
        message: appLocalizations.panelVisitorSecretInvalid,
      );
    }
    if (!_removeHy2Secret && !_noWhitespace.hasMatch(_hy2Secret.text)) {
      return (
        field: _Field.hy2Secret,
        message: appLocalizations.panelVisitorHy2SecretInvalid,
      );
    }
    return null;
  }

  /// Whether saving changes what the visitor's subscription holds.
  bool _staleOnDevice(PanelVisitor visitor, PanelVisitorInput input) {
    final before = visitor.lineIds;
    final after = input.lineIds;
    return input.secret != null ||
        input.hy2Secret != null ||
        (before == null || after == null
            ? before != after
            : !const SetEquality<int>().equals(before.toSet(), after.toSet()));
  }

  /// A quota or end date left as shown keeps the visitor's own value, which
  /// the form only rounds to show it.
  PanelVisitorInput _input() {
    final visitor = widget.visitor;
    final quota = _quota.text.trim();
    final expiry = _expiry.text.trim();
    final date = _parseDate(expiry);
    final secret = _secret.text.trim();
    final hy2Secret = _hy2Secret.text;
    return PanelVisitorInput(
      name: _name.text.trim(),
      quotaBytes: visitor != null && quota == _initialQuota
          ? visitor.quotaBytes
          : _gbToBytes(_parseGb(quota, _decimalMark) ?? 0),
      expiresAt: visitor != null && expiry == _initialExpiry
          ? visitor.expiresAt
          : date == null
          ? null
          : DateTime(date.year, date.month, date.day, 23, 59, 59, 999),
      quotaResetDay: _resetDay,
      exitId: _exitId,
      lineIds: _someLines ? [..._lineIds] : null,
      secret: secret.isEmpty ? null : secret.toLowerCase(),
      hy2Secret: _removeHy2Secret
          ? ''
          : hy2Secret.isEmpty
          ? null
          : hy2Secret,
    );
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
    final visitor = widget.visitor;
    final input = _input();
    final commands = visitor != null && _staleOnDevice(visitor, input)
        ? PanelVisitorCommands(ref, widget.server, visitor)
        : null;
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await panelFormChange(() async {
      if (visitor == null) {
        await admin.createVisitor(serverId, input);
      } else {
        await admin.updateVisitor(serverId, visitor.id, input);
      }
    });
    if (error == null) {
      if (commands != null) {
        unawaited(commands.followEdit());
      } else {
        dialogs.showBanner(
          visitor == null
              ? appLocalizations.panelVisitorCreateDone
              : appLocalizations.panelVisitorSaved,
          level: BannerLevel.success,
        );
      }
    }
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
    Navigator.of(context).pop();
  }

  Widget _expiryField(AppLocalizations appLocalizations) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: FormRowTextField(
            controller: _expiry,
            hintText: appLocalizations.panelVisitorNever,
            keyboardType: TextInputType.datetime,
            autocorrect: false,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9-]')),
              LengthLimitingTextInputFormatter(10),
            ],
            onChanged: _changed,
          ),
        ),
        if (_expiry.text.isNotEmpty)
          MinIconButtonTheme(
            child: IconButton(
              tooltip: appLocalizations.panelVisitorClearExpiry,
              onPressed: () => _setExpiry(null),
              icon: const GlyphIcon(AppGlyphs.clearField),
            ),
          ),
        PopupAnchor(
          targetBuilder: (open) => MinIconButtonTheme(
            child: IconButton(
              tooltip: appLocalizations.panelVisitorQuickExpiry,
              onPressed: open,
              icon: const GlyphIcon(AppGlyphs.clock),
            ),
          ),
          popupBuilder: (_) => PopupMenu(
            items: [
              PopupMenuItem(
                label: appLocalizations.panelVisitorIn30Days,
                onPressed: () =>
                    _setExpiry(visitorExpiryIn30Days(DateTime.now())),
              ),
              PopupMenuItem(
                label: appLocalizations.panelVisitorIn1Year,
                onPressed: () {
                  final now = DateTime.now();
                  _setExpiry(DateTime(now.year + 1, now.month, now.day));
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _lineRows(
    BuildContext context,
    AsyncValue<List<PanelLine>> lines,
  ) {
    final choices = lines.value;
    if (choices == null) {
      return [panelSectionNote(context, error: lines.error)];
    }
    return [
      for (final line in choices)
        if (!line.isForward)
          ListItem.checkbox(
            key: ValueKey(line.id),
            title: Text(
              line.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            value: _lineIds.contains(line.id),
            onChanged: (checked) => _update(() {
              _lineIds = checked == true
                  ? [..._lineIds, line.id]
                  : [
                      for (final id in _lineIds)
                        if (id != line.id) id,
                    ];
            }),
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final visitor = widget.visitor;
    final issue = _attempted ? _issue(appLocalizations) : null;
    final error = _error;
    final invalid =
        issue?.field ??
        (error == null ? null : _fieldOf(panelErrorField(error)));
    final exits = ref.watch(panelExitsProvider(widget.server.id)).value;
    final lines = ref.watch(panelLinesProvider(widget.server.id));
    final hasVisitorLines =
        lines.value?.any((line) => !line.isForward) ?? false;
    final exitId = _exitId;
    final showExit =
        (exits?.isNotEmpty ?? false) ||
        exitId != null ||
        visitor?.exitId != null;
    final showLines = hasVisitorLines || _someLines || visitor?.lineIds != null;
    return FormPage(
      title: visitor == null
          ? appLocalizations.panelVisitorNew
          : appLocalizations.panelVisitorEdit,
      saveLabel: visitor == null ? appLocalizations.create : null,
      onSave: _submit,
      saving: _saving,
      error:
          issue?.message ?? (error == null ? null : panelErrorMessage(error)),
      children: [
        generateSection(
          footer: appLocalizations.panelVisitorQuotaHelp,
          items: [
            FormRow(
              title: appLocalizations.name,
              invalid: invalid == _Field.name,
              trailing: FormRowTextField(
                controller: _name,
                hintText: appLocalizations.panelVisitorNameHint,
                autofocus: visitor == null,
                textInputAction: TextInputAction.next,
                inputFormatters: TextInputLimits.limit(TextInputLimits.name),
                onChanged: _changed,
              ),
            ),
            FormRow(
              title: appLocalizations.panelVisitorQuotaGb,
              invalid: invalid == _Field.quota,
              trailing: FormRowTextField(
                controller: _quota,
                hintText: appLocalizations.panelVisitorUnlimited,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
                  LengthLimitingTextInputFormatter(TextInputLimits.number),
                ],
                onChanged: _changed,
              ),
            ),
          ],
        ),
        generateSection(
          footer: appLocalizations.panelVisitorResetDayHelp,
          items: [
            _PickerRow<int>(
              title: appLocalizations.panelVisitorResetDay,
              invalid: invalid == _Field.resetDay,
              value: _resetDay,
              options: [for (var day = 0; day <= 31; day++) day],
              labelOf: (day) => day == 0
                  ? appLocalizations.panelVisitorResetDayNever
                  : appLocalizations.panelVisitorResetDayOption(day),
              onChanged: (day) => _update(() => _resetDay = day),
            ),
          ],
        ),
        generateSection(
          footer: appLocalizations.panelVisitorExpiryHelp,
          items: [
            FormRow(
              title: appLocalizations.panelVisitorExpiry,
              invalid: invalid == _Field.expiry,
              trailing: _expiryField(appLocalizations),
            ),
          ],
        ),
        if (showExit)
          generateSection(
            footer: appLocalizations.panelVisitorExitHelp,
            items: [
              _PickerRow<int?>(
                title: appLocalizations.panelVisitorExit,
                invalid: invalid == _Field.exit,
                value: exitId,
                options: [
                  null,
                  ...?exits?.map((exit) => exit.id),
                  if (exitId != null &&
                      !(exits?.any((exit) => exit.id == exitId) ?? false))
                    exitId,
                ],
                labelOf: (id) => id == null
                    ? appLocalizations.panelVisitorExitLine
                    : exits?.firstWhereOrNull((exit) => exit.id == id)?.name ??
                          '#$id',
                onChanged: (id) => _update(() => _exitId = id),
              ),
            ],
          ),
        if (showLines)
          generateSection(
            footer: _linesGone
                ? appLocalizations.panelVisitorLinesGone
                : appLocalizations.panelVisitorLinesHelp,
            items: [
              _PickerRow<bool>(
                title: appLocalizations.panelVisitorLines,
                invalid: invalid == _Field.lines,
                value: _someLines,
                options: const [false, true],
                labelOf: (some) => some
                    ? appLocalizations.panelVisitorLinesSome
                    : appLocalizations.panelVisitorLinesAll,
                onChanged: (some) => _update(() => _someLines = some),
              ),
              if (_someLines) ..._lineRows(context, lines),
            ],
          ),
        generateSection(
          title: appLocalizations.panelVisitorCredentials,
          footer: [
            if (visitor == null)
              appLocalizations.panelVisitorSecretHelpNew
            else
              appLocalizations.panelVisitorSecretHelpEdit,
            if (_hasHy2Secret)
              appLocalizations.panelVisitorHy2SecretHelpSet
            else
              appLocalizations.panelVisitorHy2SecretHelp,
          ].join('\n'),
          last: true,
          items: [
            FormRow(
              title: 'UUID',
              invalid: invalid == _Field.secret,
              trailing: FormRowTextField(
                controller: _secret,
                hintText: visitor == null
                    ? appLocalizations.panelVisitorRandom
                    : appLocalizations.panelKeepCurrent,
                autocorrect: false,
                inputFormatters: TextInputLimits.limit(_uuidLength),
                onChanged: _changed,
              ),
            ),
            if (!_removeHy2Secret)
              FormRow(
                title: appLocalizations.panelVisitorHy2Secret,
                invalid: invalid == _Field.hy2Secret,
                trailing: FormRowSecretTextField(
                  controller: _hy2Secret,
                  hintText: _hasHy2Secret
                      ? appLocalizations.panelKeepCurrent
                      : null,
                  inputFormatters: TextInputLimits.limit(_hy2SecretMaxLength),
                  onChanged: _changed,
                ),
              ),
            if (_hasHy2Secret)
              FormRow(
                title: appLocalizations.panelVisitorHy2SecretRemove,
                onPressed: () =>
                    _update(() => _removeHy2Secret = !_removeHy2Secret),
                trailing: Switch(
                  value: _removeHy2Secret,
                  onChanged: (remove) =>
                      _update(() => _removeHy2Secret = remove),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// One value of a few, picked from a menu, in a row a refused save can mark.
class _PickerRow<T> extends StatelessWidget {
  const _PickerRow({
    required this.title,
    required this.value,
    required this.options,
    required this.labelOf,
    required this.onChanged,
    this.invalid = false,
  });

  final String title;
  final T value;
  final List<T> options;
  final String Function(T value) labelOf;
  final ValueChanged<T> onChanged;
  final bool invalid;

  @override
  Widget build(BuildContext context) {
    PopupOpen? openMenu;
    return FormRow(
      title: title,
      invalid: invalid,
      onPressed: () => openMenu?.call(),
      trailing: PopupAnchor(
        targetBuilder: (open) {
          openMenu = open;
          return Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Flexible(
                child: PopupValueText(
                  labelOf(value),
                  alignment: AlignmentDirectional.centerEnd,
                ),
              ),
              const GlyphIcon(AppGlyphs.picker),
            ],
          );
        },
        popupBuilder: (_) => PopupMenu(
          items: [
            for (final option in options)
              PopupMenuItem(
                label: labelOf(option),
                checked: option == value,
                onPressed: () => onChanged(option),
              ),
          ],
        ),
      ),
    );
  }
}
