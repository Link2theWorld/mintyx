import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel_account.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _minPasswordRunes = 10;
const _maxPasswordBytes = 72;

Future<void> _showSheet(BuildContext context, Widget sheet) {
  return showFormSheet<void>(
    context: context,
    props: SheetProps(backgroundColor: SkyColors.of(context).paper),
    builder: (_) => sheet,
  );
}

Future<void> showPanelPasswordForm(BuildContext context, String serverId) =>
    _showSheet(context, _PasswordForm(serverId: serverId));

Future<void> showPanelTotpEnableForm(
  BuildContext context,
  String serverId,
  PanelTotpSetup setup,
) => _showSheet(context, _TotpEnableForm(serverId: serverId, setup: setup));

Future<void> showPanelTotpDisableForm(BuildContext context, String serverId) =>
    _showSheet(context, _TotpDisableForm(serverId: serverId));

Future<void> showPanelTokenForm(
  BuildContext context,
  String serverId,
  List<PanelToken> tokens,
) => _showSheet(context, _TokenForm(serverId: serverId, tokens: tokens));

Future<void> showPanelConnectionCode(
  BuildContext context,
  PanelConnectionCode code,
) => _showSheet(context, _ConnectionCodeSheet(code: code));

/// A sheet that acts through the session goes once the session does.
void _closeWhenSignedOut(WidgetRef ref, BuildContext context, String id) {
  ref.listen(panelAccountProvider(id).select((account) => account.session), (
    _,
    session,
  ) {
    final route = ModalRoute.of(context);
    if (session != null || route == null || !route.isActive) {
      return;
    }
    if (route.isCurrent) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).removeRoute(route);
    }
  });
}

PanelAccount _accountOf(WidgetRef ref, String id) =>
    ref.read(panelAccountProvider(id).notifier);

typedef _Refusal<T> = ({T? field, String message});

_Refusal<T> _refusal<T>(Object error, {T? field}) =>
    (field: field, message: panelErrorMessage(error));

Widget _codeRow(
  AppLocalizations appLocalizations, {
  required TextEditingController controller,
  required bool invalid,
  required ValueChanged<String> onChanged,
  required VoidCallback onSubmitted,
  FocusNode? focusNode,
  bool autofocus = false,
}) {
  return FormRow(
    title: appLocalizations.panelAccountCode,
    invalid: invalid,
    trailing: FormRowTextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      hintText: appLocalizations.required,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      autocorrect: false,
      inputFormatters: TextInputLimits.digitsOnly(6),
      onChanged: onChanged,
      onFieldSubmitted: (_) => onSubmitted(),
    ),
  );
}

enum _TotpField { password, code }

_Refusal<_TotpField>? _totpIssue(
  AppLocalizations appLocalizations, {
  required String password,
  required String code,
}) {
  if (password.isEmpty) {
    return (
      field: _TotpField.password,
      message: appLocalizations.emptyTip(appLocalizations.password),
    );
  }
  if (!isPanelTotpCode(code)) {
    return (
      field: _TotpField.code,
      message: appLocalizations.panelAccountCodeSixDigits,
    );
  }
  return null;
}

_Refusal<_TotpField> _totpRefusal(
  AppLocalizations appLocalizations,
  Object error,
) => switch (error) {
  PanelException(field: 'password') => (
    field: _TotpField.password,
    message: appLocalizations.panelAccountWrongPassword,
  ),
  PanelException(field: 'code') => (
    field: _TotpField.code,
    message: appLocalizations.panelAccountWrongCode,
  ),
  PanelException(status: 429) => (
    field: null,
    message: appLocalizations.panelAccountLocked,
  ),
  _ => _refusal(error),
};

Widget _passwordRow(
  AppLocalizations appLocalizations, {
  required TextEditingController controller,
  required bool invalid,
  required ValueChanged<String> onChanged,
  required VoidCallback onSubmitted,
  FocusNode? focusNode,
  TextInputAction textInputAction = TextInputAction.next,
}) {
  return FormRow(
    title: appLocalizations.password,
    invalid: invalid,
    trailing: FormRowSecretTextField(
      controller: controller,
      focusNode: focusNode,
      hintText: appLocalizations.required,
      textInputAction: textInputAction,
      inputFormatters: TextInputLimits.limit(TextInputLimits.password),
      onChanged: onChanged,
      onFieldSubmitted: (_) => onSubmitted(),
    ),
  );
}

class _SecretRow extends StatelessWidget {
  const _SecretRow({required this.title, required this.secret});

  final String title;
  final String secret;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    return DecorationListItem(
      title: Text(title),
      subtitle: Text(secret),
      trailing: DetailButton(
        glyph: AppGlyphs.copy,
        tooltip: appLocalizations.copy,
        onPressed: () => dialogs.copy(secret),
      ),
    );
  }
}

class _QrRow extends StatelessWidget {
  const _QrRow({required this.data});

  final String data;

  @override
  Widget build(BuildContext context) {
    return DecorationListItem(
      minVerticalPadding: 16,
      title: Center(child: QrCodeView(data: data, size: 200)),
    );
  }
}

enum _PasswordField { current, next, repeat }

class _PasswordForm extends ConsumerStatefulWidget {
  const _PasswordForm({required this.serverId});

  final String serverId;

  @override
  ConsumerState<_PasswordForm> createState() => _PasswordFormState();
}

class _PasswordFormState extends ConsumerState<_PasswordForm> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _repeat = TextEditingController();
  final _nextFocus = FocusNode();
  final _repeatFocus = FocusNode();
  var _attempted = false;
  var _saving = false;
  Object? _refused;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _repeat.dispose();
    _nextFocus.dispose();
    _repeatFocus.dispose();
    super.dispose();
  }

  _Refusal<_PasswordField>? _issue(AppLocalizations appLocalizations) {
    final next = _next.text;
    if (_current.text.isEmpty) {
      return (
        field: _PasswordField.current,
        message: appLocalizations.emptyTip(
          appLocalizations.panelAccountCurrentPassword,
        ),
      );
    }
    if (next.runes.length < _minPasswordRunes) {
      return (
        field: _PasswordField.next,
        message: appLocalizations.panelAccountPasswordShort,
      );
    }
    if (utf8.encode(next).length > _maxPasswordBytes) {
      return (
        field: _PasswordField.next,
        message: appLocalizations.panelAccountPasswordTooLong,
      );
    }
    if (_repeat.text != next) {
      return (
        field: _PasswordField.repeat,
        message: appLocalizations.panelAccountPasswordMismatch,
      );
    }
    return null;
  }

  _Refusal<_PasswordField> _refusalOf(
    AppLocalizations appLocalizations,
    Object error,
  ) => switch (error) {
    PanelException(code: 'invalid', field: 'current') => (
      field: _PasswordField.current,
      message: appLocalizations.panelAccountWrongPassword,
    ),
    PanelException(code: 'invalid', field: 'new') => _refusal(
      error,
      field: _PasswordField.next,
    ),
    _ => _refusal(error),
  };

  void _handleChanged(String _) {
    if (_attempted || _refused != null) {
      setState(() => _refused = null);
    }
  }

  Future<void> _save() async {
    final appLocalizations = context.appLocalizations;
    if (_saving) {
      return;
    }
    if (_issue(appLocalizations) != null) {
      setState(() => _attempted = true);
      return;
    }
    setState(() {
      _saving = true;
      _refused = null;
    });
    final error = await panelFormChange(
      () => _accountOf(
        ref,
        widget.serverId,
      ).changePassword(current: _current.text, next: _next.text),
    );
    if (!mounted || error is PanelSessionEndedException) {
      return;
    }
    if (error == null) {
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop();
      }
      dialogs.showBanner(
        appLocalizations.panelAccountPasswordChanged,
        level: BannerLevel.success,
      );
      return;
    }
    setState(() {
      _saving = false;
      _refused = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    _closeWhenSignedOut(ref, context, widget.serverId);
    final appLocalizations = context.appLocalizations;
    final refused = _refused;
    final issue =
        (_attempted ? _issue(appLocalizations) : null) ??
        (refused == null ? null : _refusalOf(appLocalizations, refused));
    final invalid = issue?.field;
    final limit = TextInputLimits.limit(TextInputLimits.password);
    return FormPage(
      title: appLocalizations.panelAccountChangePassword,
      onSave: _save,
      saving: _saving,
      error: issue?.message,
      children: [
        generateSection(
          footer: appLocalizations.panelAccountPasswordNote,
          items: [
            FormRow(
              title: appLocalizations.panelAccountCurrentPassword,
              invalid: invalid == _PasswordField.current,
              trailing: FormRowSecretTextField(
                controller: _current,
                hintText: appLocalizations.required,
                textInputAction: TextInputAction.next,
                inputFormatters: limit,
                onChanged: _handleChanged,
                onFieldSubmitted: (_) => _nextFocus.requestFocus(),
              ),
            ),
            FormRow(
              title: appLocalizations.panelAccountNewPassword,
              invalid: invalid == _PasswordField.next,
              trailing: FormRowSecretTextField(
                controller: _next,
                focusNode: _nextFocus,
                hintText: appLocalizations.panelAccountPasswordRule,
                textInputAction: TextInputAction.next,
                inputFormatters: limit,
                onChanged: _handleChanged,
                onFieldSubmitted: (_) => _repeatFocus.requestFocus(),
              ),
            ),
            FormRow(
              title: appLocalizations.panelAccountRepeatPassword,
              invalid: invalid == _PasswordField.repeat,
              trailing: FormRowSecretTextField(
                controller: _repeat,
                focusNode: _repeatFocus,
                hintText: appLocalizations.required,
                textInputAction: TextInputAction.done,
                inputFormatters: limit,
                onChanged: _handleChanged,
                onFieldSubmitted: (_) => _save(),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TotpEnableForm extends ConsumerStatefulWidget {
  const _TotpEnableForm({required this.serverId, required this.setup});

  final String serverId;
  final PanelTotpSetup setup;

  @override
  ConsumerState<_TotpEnableForm> createState() => _TotpEnableFormState();
}

class _TotpEnableFormState extends ConsumerState<_TotpEnableForm> {
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  var _attempted = false;
  var _saving = false;
  Object? _refused;

  @override
  void dispose() {
    _password.dispose();
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  _Refusal<_TotpField>? _issue(AppLocalizations appLocalizations) =>
      _totpIssue(appLocalizations, password: _password.text, code: _code.text);

  void _handleChanged(String _) {
    if (_attempted || _refused != null) {
      setState(() => _refused = null);
    }
  }

  Future<void> _save() async {
    final appLocalizations = context.appLocalizations;
    if (_saving) {
      return;
    }
    if (_issue(appLocalizations) != null) {
      setState(() => _attempted = true);
      return;
    }
    setState(() {
      _saving = true;
      _refused = null;
    });
    final error = await panelFormChange(
      () => _accountOf(
        ref,
        widget.serverId,
      ).enableTotp(password: _password.text, code: panelTotpDigits(_code.text)),
    );
    if (!mounted || error is PanelSessionEndedException) {
      return;
    }
    if (error == null || error is PanelException && error.status == 409) {
      Navigator.of(context).pop();
      dialogs.showBanner(
        error == null
            ? appLocalizations.panelAccountTotpEnabled
            : appLocalizations.panelAccountTotpSetupExpired,
        level: error == null ? BannerLevel.success : BannerLevel.warning,
      );
      return;
    }
    setState(() {
      _saving = false;
      _refused = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    _closeWhenSignedOut(ref, context, widget.serverId);
    final appLocalizations = context.appLocalizations;
    final refused = _refused;
    final issue =
        (_attempted ? _issue(appLocalizations) : null) ??
        (refused == null ? null : _totpRefusal(appLocalizations, refused));
    return FormPage(
      title: appLocalizations.panelAccountTotpTurnOn,
      saveLabel: appLocalizations.turnOn,
      onSave: _save,
      saving: _saving,
      error: issue?.message,
      children: [
        generateSection(
          footer: appLocalizations.panelAccountTotpScan,
          items: [_QrRow(data: widget.setup.uri)],
        ),
        generateSection(
          footer: appLocalizations.panelAccountTotpKeyNote,
          items: [
            _SecretRow(
              title: appLocalizations.panelAccountTotpKey,
              secret: widget.setup.secret,
            ),
          ],
        ),
        generateSection(
          footer: appLocalizations.panelAccountTotpConfirmNote,
          items: [
            _passwordRow(
              appLocalizations,
              controller: _password,
              invalid: issue?.field == _TotpField.password,
              onChanged: _handleChanged,
              onSubmitted: _codeFocus.requestFocus,
            ),
            _codeRow(
              appLocalizations,
              controller: _code,
              focusNode: _codeFocus,
              invalid: issue?.field == _TotpField.code,
              onChanged: _handleChanged,
              onSubmitted: _save,
            ),
          ],
        ),
      ],
    );
  }
}

class _TotpDisableForm extends ConsumerStatefulWidget {
  const _TotpDisableForm({required this.serverId});

  final String serverId;

  @override
  ConsumerState<_TotpDisableForm> createState() => _TotpDisableFormState();
}

class _TotpDisableFormState extends ConsumerState<_TotpDisableForm> {
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  var _attempted = false;
  var _saving = false;
  Object? _refused;

  @override
  void dispose() {
    _password.dispose();
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  _Refusal<_TotpField>? _issue(AppLocalizations appLocalizations) =>
      _totpIssue(appLocalizations, password: _password.text, code: _code.text);

  void _handleChanged(String _) {
    if (_attempted || _refused != null) {
      setState(() => _refused = null);
    }
  }

  Future<void> _save() async {
    final appLocalizations = context.appLocalizations;
    if (_saving) {
      return;
    }
    if (_issue(appLocalizations) != null) {
      setState(() => _attempted = true);
      return;
    }
    setState(() {
      _saving = true;
      _refused = null;
    });
    final error = await panelFormChange(
      () => _accountOf(ref, widget.serverId).disableTotp(
        password: _password.text,
        code: panelTotpDigits(_code.text),
      ),
    );
    if (!mounted || error is PanelSessionEndedException) {
      return;
    }
    if (error == null || error is PanelException && error.status == 409) {
      Navigator.of(context).pop();
      dialogs.showBanner(
        appLocalizations.panelAccountTotpDisabled,
        level: BannerLevel.success,
      );
      return;
    }
    setState(() {
      _saving = false;
      _refused = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    _closeWhenSignedOut(ref, context, widget.serverId);
    final appLocalizations = context.appLocalizations;
    final refused = _refused;
    final issue =
        (_attempted ? _issue(appLocalizations) : null) ??
        (refused == null ? null : _totpRefusal(appLocalizations, refused));
    return FormPage(
      title: appLocalizations.panelAccountTotpTurnOff,
      saveLabel: appLocalizations.turnOff,
      onSave: _save,
      saving: _saving,
      error: issue?.message,
      children: [
        generateSection(
          footer: appLocalizations.panelAccountTotpDisableNote,
          items: [
            _passwordRow(
              appLocalizations,
              controller: _password,
              invalid: issue?.field == _TotpField.password,
              onChanged: _handleChanged,
              onSubmitted: _codeFocus.requestFocus,
            ),
            _codeRow(
              appLocalizations,
              controller: _code,
              focusNode: _codeFocus,
              invalid: issue?.field == _TotpField.code,
              onChanged: _handleChanged,
              onSubmitted: _save,
            ),
          ],
        ),
      ],
    );
  }
}

class _TokenForm extends ConsumerStatefulWidget {
  const _TokenForm({required this.serverId, required this.tokens});

  final String serverId;
  final List<PanelToken> tokens;

  @override
  ConsumerState<_TokenForm> createState() => _TokenFormState();
}

enum _TokenField { name, password }

class _TokenFormState extends ConsumerState<_TokenForm> {
  final _name = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  var _scope = PanelTokenScope.read;
  var _attempted = false;
  var _saving = false;
  Object? _refused;
  PanelNewToken? _created;

  @override
  void dispose() {
    _name.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  _Refusal<_TokenField>? _issue(AppLocalizations appLocalizations) {
    final name = _name.text.trim();
    if (name.isEmpty) {
      return (
        field: _TokenField.name,
        message: appLocalizations.emptyTip(appLocalizations.name),
      );
    }
    if (widget.tokens.any((token) => token.name == name)) {
      return (
        field: _TokenField.name,
        message: appLocalizations.panelNameTaken,
      );
    }
    if (widget.tokens.length >= panelMaxTokens) {
      return (field: null, message: appLocalizations.panelAccountTokenLimit);
    }
    if (_password.text.isEmpty) {
      return (
        field: _TokenField.password,
        message: appLocalizations.emptyTip(appLocalizations.password),
      );
    }
    return null;
  }

  _Refusal<_TokenField> _refusalOf(
    AppLocalizations appLocalizations,
    Object error,
  ) => switch (error) {
    PanelException(code: 'conflict', field: 'name') => (
      field: _TokenField.name,
      message: appLocalizations.panelNameTaken,
    ),
    _ when isPanelTokenLimit(error) => (
      field: null,
      message: appLocalizations.panelAccountTokenLimit,
    ),
    PanelException(field: 'name') => _refusal(error, field: _TokenField.name),
    PanelException(field: 'password') => (
      field: _TokenField.password,
      message: appLocalizations.panelAccountWrongPassword,
    ),
    PanelException(status: 429) => (
      field: null,
      message: appLocalizations.panelAccountLocked,
    ),
    _ => _refusal(error),
  };

  void _handleChanged(String _) {
    if (_attempted || _refused != null) {
      setState(() => _refused = null);
    }
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    if (_issue(context.appLocalizations) != null) {
      setState(() => _attempted = true);
      return;
    }
    setState(() {
      _saving = true;
      _refused = null;
    });
    PanelNewToken? created;
    final error = await panelFormChange(() async {
      created = await _accountOf(ref, widget.serverId).createToken(
        name: _name.text.trim(),
        scope: _scope,
        password: _password.text,
      );
    });
    if (!mounted || error is PanelSessionEndedException) {
      return;
    }
    if (created != null) {
      _password.clear();
    }
    setState(() {
      _saving = false;
      _refused = error;
      _created = created;
    });
  }

  Widget _buildCreated(BuildContext context, PanelNewToken created) {
    final appLocalizations = context.appLocalizations;
    return Scaffold(
      title: appLocalizations.panelAccountTokenCreated,
      confirmationAction: IconButtonData(
        glyph: AppGlyphs.check,
        tooltip: appLocalizations.done,
        onPressed: () => Navigator.of(context).pop(),
      ),
      body: ListView(
        shrinkWrap: true,
        padding: context.listInsets.page().copyWith(
          top: context.sectionsTopPadding,
          bottom: 20 + context.bottomInset,
        ),
        children: [
          generateSection(
            atTop: true,
            footer: appLocalizations.panelAccountTokenOnce,
            items: [
              _SecretRow(title: created.token.name, secret: created.secret),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_created case final created?) {
      return _buildCreated(context, created);
    }
    _closeWhenSignedOut(ref, context, widget.serverId);
    final appLocalizations = context.appLocalizations;
    final refused = _refused;
    final issue =
        (_attempted ? _issue(appLocalizations) : null) ??
        (refused == null ? null : _refusalOf(appLocalizations, refused));
    return FormPage(
      title: appLocalizations.panelAccountNewToken,
      saveLabel: appLocalizations.create,
      onSave: _save,
      saving: _saving,
      error: issue?.message,
      children: [
        generateSection(
          footer: appLocalizations.panelAccountTokenNameNote,
          items: [
            FormRow(
              title: appLocalizations.name,
              invalid: issue?.field == _TokenField.name,
              trailing: FormRowTextField(
                controller: _name,
                autofocus: true,
                hintText: appLocalizations.required,
                textInputAction: TextInputAction.next,
                inputFormatters: TextInputLimits.limit(TextInputLimits.name),
                onChanged: _handleChanged,
                onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
              ),
            ),
          ],
        ),
        generateSection(
          footer: appLocalizations.panelAccountTokenScopeNote,
          items: [
            ListItem<String>.options(
              title: Text(appLocalizations.panelAccountTokenScope),
              options: PanelTokenScope.all,
              value: _scope,
              textBuilder: (scope) =>
                  panelTokenScopeLabel(appLocalizations, scope),
              onChanged: (scope) => setState(() => _scope = scope),
            ),
          ],
        ),
        generateSection(
          footer: appLocalizations.panelAccountTokenPasswordNote,
          items: [
            _passwordRow(
              appLocalizations,
              controller: _password,
              focusNode: _passwordFocus,
              textInputAction: TextInputAction.done,
              invalid: issue?.field == _TokenField.password,
              onChanged: _handleChanged,
              onSubmitted: _save,
            ),
          ],
        ),
      ],
    );
  }
}

String panelTokenScopeLabel(AppLocalizations appLocalizations, String scope) =>
    scope == PanelTokenScope.write
    ? appLocalizations.panelAccountTokenWrite
    : appLocalizations.panelAccountTokenRead;

class _ConnectionCodeSheet extends StatelessWidget {
  const _ConnectionCodeSheet({required this.code});

  final PanelConnectionCode code;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    return Scaffold(
      title: appLocalizations.panelAccountConnectionCode,
      confirmationAction: IconButtonData(
        glyph: AppGlyphs.check,
        tooltip: appLocalizations.done,
        onPressed: () => Navigator.of(context).pop(),
      ),
      body: ListView(
        shrinkWrap: true,
        padding: context.listInsets.page().copyWith(
          top: context.sectionsTopPadding,
          bottom: 20 + context.bottomInset,
        ),
        children: [
          generateSection(
            atTop: true,
            footer: [
              appLocalizations.panelAccountConnectOnce(code.tokenName),
              if (code.pinned) appLocalizations.panelAccountConnectPinned,
            ].join('\n'),
            items: [
              _QrRow(data: code.code),
              DecorationListItem(
                leading: const GlyphIcon(AppGlyphs.copy),
                title: Text(
                  appLocalizations.panelAccountCopyCode,
                  style: TextStyle(color: context.colorScheme.primary),
                ),
                onPressed: () => dialogs.copy(code.code),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
