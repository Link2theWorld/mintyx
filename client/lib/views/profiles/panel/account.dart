import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/login_key.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_account.dart';
import 'package:fl_clash/providers/panel_sign_in.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/account_forms.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/sign_in.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _busyIndicator = RepaintBoundary(child: ActivityIndicator(size: 20));

enum _SignInField { username, password, code }

typedef _SignInIssue = ({_SignInField? field, String message});

/// The panel admin's own account: signed in for as long as the page is open.
class PanelAccountView extends ConsumerStatefulWidget {
  const PanelAccountView({
    super.key,
    required this.serverId,
    this.withSignInMode = false,
  });

  final String serverId;

  /// Set on a desktop, which has no manage grid to pick the sign-in mode in.
  final bool withSignInMode;

  @override
  ConsumerState<PanelAccountView> createState() => _PanelAccountViewState();
}

class _PanelAccountViewState extends ConsumerState<PanelAccountView> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _passwordFocus = FocusNode();
  String? _challenge;
  var _busy = false;
  var _attempted = false;
  var _triedKey = false;

  /// Why the login key cannot sign in, leaving the password as the way back.
  Exception? _keyFailure;
  Object? _refused;

  String get _id => widget.serverId;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _code.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  _SignInIssue? _issue(AppLocalizations appLocalizations) {
    if (_challenge != null) {
      return isPanelTotpCode(_code.text)
          ? null
          : (
              field: _SignInField.code,
              message: appLocalizations.panelAccountCodeSixDigits,
            );
    }
    if (_username.text.trim().isEmpty) {
      return (
        field: _SignInField.username,
        message: appLocalizations.emptyTip(appLocalizations.username),
      );
    }
    if (_password.text.isEmpty) {
      return (
        field: _SignInField.password,
        message: appLocalizations.emptyTip(appLocalizations.password),
      );
    }
    return null;
  }

  _SignInIssue _refusalOf(AppLocalizations appLocalizations, Object error) =>
      switch (error) {
        PanelException(status: 401, field: 'code') => (
          field: _SignInField.code,
          message: appLocalizations.panelAccountWrongCode,
        ),
        PanelException(status: 401, field: 'challenge') => (
          field: null,
          message: appLocalizations.panelAccountSignInExpired,
        ),
        PanelException(status: 401) => (
          field: _SignInField.password,
          message: appLocalizations.panelAccountWrongLogin,
        ),
        PanelException(status: 429) => (
          field: null,
          message: appLocalizations.panelAccountLocked,
        ),
        _ => (field: null, message: panelErrorMessage(error)),
      };

  void _handleChanged(String _) {
    if (_attempted || _refused != null) {
      setState(() => _refused = null);
    }
  }

  Future<void> _signIn() async {
    if (_busy) {
      return;
    }
    if (_issue(context.appLocalizations) != null) {
      setState(() => _attempted = true);
      return;
    }
    setState(() {
      _busy = true;
      _refused = null;
    });
    final account = ref.read(panelAccountProvider(_id).notifier);
    final username = _username.text.trim();
    final password = _password.text;
    final challenge = _challenge;
    final keyFailed = _keyFailure != null;
    String? next;
    final error = await panelFormChange(() async {
      if (challenge == null) {
        next = await account.signIn(username, password);
      } else {
        await account.signInWithCode(
          username,
          challenge: challenge,
          code: panelTotpDigits(_code.text),
        );
      }
    });
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _refused = error;
      final restart =
          error is PanelException &&
          error.status == 401 &&
          error.field == 'challenge';
      if (error == null || restart) {
        _challenge = restart ? null : next;
        _attempted = false;
        _code.clear();
        if (_challenge == null && !restart) {
          _password.clear();
        }
      }
    });
    if (error == null && next == null && keyFailed) {
      await _leaveRefusedKeys(password);
    }
  }

  Future<void> _leaveRefusedKeys(String password) async {
    final actions = ref.read(panelSignInActionsProvider.notifier);
    final left = await panelRun(
      () => ref
          .read(panelAccountProvider(_id).notifier)
          .withSession(
            (api, session) =>
                actions.leaveRefusedKeys(_id, api, session, password: password),
          ),
    );
    if (!mounted) {
      return;
    }
    ref
      ..invalidate(panelTokensProvider(_id))
      ..invalidate(panelLoginKeysProvider(_id));
    if (left) {
      setState(() => _keyFailure = null);
      dialogs.showBanner(
        currentAppLocalizations.panelSignInChanged,
        level: BannerLevel.success,
      );
    }
  }

  Future<void> _signInWithKey() async {
    if (_busy) {
      return;
    }
    setState(() {
      _busy = true;
      _refused = null;
    });
    final error = await panelFormChange(
      () => ref.read(panelAccountProvider(_id).notifier).signInWithKey(),
    );
    if (!mounted) {
      return;
    }
    final keyFailure = switch (error) {
      final PanelKeyRejectedException e => e,
      final PanelKeyCannotSignException e => e,
      _ => null,
    };
    setState(() {
      _busy = false;
      _keyFailure = error == null ? null : keyFailure ?? _keyFailure;
      _refused = error is LoginKeyCancelledException || keyFailure != null
          ? null
          : error;
    });
  }

  Widget _buildKeySignIn(
    BuildContext context,
    PanelServer server, {
    required bool hardware,
    required bool expired,
    Widget? below,
  }) {
    final appLocalizations = context.appLocalizations;
    final refused = _refused;
    final message = switch (_keyFailure) {
      PanelKeyRejectedException() => appLocalizations.panelKeyRejected,
      Exception() => appLocalizations.panelKeyCannotSign,
      null when refused != null => panelErrorMessage(refused),
      null => expired ? appLocalizations.panelAccountSessionEnded : null,
    };
    final keySignIn = [
      ErrorBanner(message: message),
      generateSection(
        footer: hardware
            ? appLocalizations.panelAccountTouchIdSignInNote
            : appLocalizations.panelAccountKeySignInNote,
        items: [
          DecorationListItem(
            leading: const GlyphIcon(AppGlyphs.key),
            title: Text(
              hardware
                  ? appLocalizations.panelAccountTouchIdSignIn
                  : appLocalizations.panelAccountKeySignIn,
              style: TextStyle(color: context.colorScheme.primary),
            ),
            trailing: _busy ? _busyIndicator : null,
            onPressed: _busy ? null : _signInWithKey,
          ),
        ],
      ),
    ];
    if (_keyFailure != null) {
      return _buildSignIn(
        context,
        server,
        expired: false,
        above: keySignIn,
        below: below,
      );
    }
    return ListView(
      padding: context.listInsets.page().copyWith(
        top: context.sectionsTopPadding,
        bottom: 20 + context.bottomInset,
      ),
      children: [...keySignIn, ?below],
    );
  }

  void _back() {
    setState(() {
      _challenge = null;
      _attempted = false;
      _refused = null;
      _code.clear();
    });
  }

  void _refresh() {
    ref
      ..invalidate(panelTotpEnabledProvider(_id))
      ..invalidate(panelTokensProvider(_id));
  }

  void _signOut() {
    unawaited(ref.read(panelAccountProvider(_id).notifier).signOut());
  }

  Widget _buildSignIn(
    BuildContext context,
    PanelServer server, {
    required bool expired,
    List<Widget> above = const [],
    Widget? below,
  }) {
    final appLocalizations = context.appLocalizations;
    final refused = _refused;
    final issue =
        (_attempted ? _issue(appLocalizations) : null) ??
        (refused == null ? null : _refusalOf(appLocalizations, refused));
    final invalid = issue?.field;
    final message =
        issue?.message ??
        (expired ? appLocalizations.panelAccountSessionEnded : null);
    final footer = [
      appLocalizations.panelAccountSignInNote,
      if (server.isPlainHttp && isPublicBaseUrl(server.url))
        appLocalizations.panelAccountPlainHttpWarning,
    ].join('\n');
    return ListView(
      padding: context.listInsets.page().copyWith(
        top: context.sectionsTopPadding,
        bottom: 20 + context.bottomInset,
      ),
      children: [
        ...above,
        ErrorBanner(message: message),
        if (_challenge == null)
          generateSection(
            footer: footer,
            items: [
              FormRow(
                title: appLocalizations.username,
                invalid: invalid == _SignInField.username,
                trailing: FormRowTextField(
                  controller: _username,
                  hintText: appLocalizations.required,
                  textInputAction: TextInputAction.next,
                  autocorrect: false,
                  inputFormatters: TextInputLimits.limit(
                    TextInputLimits.userName,
                  ),
                  onChanged: _handleChanged,
                  onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
                ),
              ),
              FormRow(
                title: appLocalizations.password,
                invalid: invalid == _SignInField.password,
                trailing: FormRowSecretTextField(
                  controller: _password,
                  focusNode: _passwordFocus,
                  hintText: appLocalizations.required,
                  textInputAction: TextInputAction.done,
                  inputFormatters: TextInputLimits.limit(
                    TextInputLimits.password,
                  ),
                  onChanged: _handleChanged,
                  onFieldSubmitted: (_) => _signIn(),
                ),
              ),
            ],
          )
        else
          generateSection(
            footer: appLocalizations.panelAccountCodeNote,
            items: [
              FormRow(
                title: appLocalizations.panelAccountCode,
                invalid: invalid == _SignInField.code,
                trailing: FormRowTextField(
                  controller: _code,
                  autofocus: true,
                  hintText: appLocalizations.required,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  autocorrect: false,
                  inputFormatters: TextInputLimits.digitsOnly(6),
                  onChanged: _handleChanged,
                  onFieldSubmitted: (_) => _signIn(),
                ),
              ),
              DecorationListItem(
                title: Text(
                  appLocalizations.panelAccountPasswordAgain,
                  style: TextStyle(color: context.colorScheme.primary),
                ),
                onPressed: _busy ? null : _back,
              ),
            ],
          ),
        if (_challenge == null) ?below,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final server = ref.watch(panelServerProvider(_id));
    final account = ref.watch(panelAccountProvider(_id));
    final session = account.session;
    final signedIn = server != null && session != null;
    final mode = ref.watch(loginKeysProvider) == null
        ? PanelSignInMode.password
        : ref.watch(panelSignInProvider(_id)).value?.mode;
    final keyMode = mode != null && mode != PanelSignInMode.password;
    final signInMode =
        widget.withSignInMode &&
            server != null &&
            ref.watch(loginKeysProvider) != null
        ? PanelSignInSection(server: server)
        : null;
    final passwordForm =
        mode == PanelSignInMode.password || (keyMode && _keyFailure != null);
    if (keyMode && !signedIn && !_triedKey && !account.expired) {
      _triedKey = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_signInWithKey());
        }
      });
    }
    return PanelBackdrop(
      child: Scaffold(
        backgroundColor: SkyColors.of(context).clear,
        title: appLocalizations.panelAccount,
        iconActions: [
          if (signedIn)
            IconButtonData(
              glyph: AppGlyphs.refresh,
              tooltip: appLocalizations.refresh,
              onPressed: _refresh,
            ),
        ],
        menuItems: [
          if (signedIn && !keyMode)
            PopupMenuItem(
              glyph: AppGlyphs.lock,
              label: appLocalizations.panelAccountSignOut,
              onPressed: _signOut,
            ),
        ],
        confirmationAction: server == null || signedIn || !passwordForm
            ? null
            : IconButtonData(
                glyph: AppGlyphs.check,
                tooltip: appLocalizations.panelAccountSignIn,
                isLoading: _busy,
                onPressed: _busy ? null : _signIn,
              ),
        body: switch ((server, session)) {
          (null, _) => const SizedBox.shrink(),
          (final server?, final session?) => _AccountBody(
            server: server,
            session: session,
            viaKey: keyMode,
            signInMode: signInMode,
          ),
          (_, null) when mode == null => const SizedBox.shrink(),
          (final server?, null) when keyMode => _buildKeySignIn(
            context,
            server,
            hardware: mode == PanelSignInMode.hardware,
            expired: account.expired,
            below: signInMode,
          ),
          (final server?, null) => _buildSignIn(
            context,
            server,
            expired: account.expired,
            below: signInMode,
          ),
        },
      ),
    );
  }
}

class _AccountBody extends ConsumerStatefulWidget {
  const _AccountBody({
    required this.server,
    required this.session,
    required this.viaKey,
    this.signInMode,
  });

  final PanelServer server;
  final PanelSession session;
  final bool viaKey;
  final Widget? signInMode;

  @override
  ConsumerState<_AccountBody> createState() => _AccountBodyState();
}

class _AccountBodyState extends ConsumerState<_AccountBody> {
  var _preparingTotp = false;
  var _connecting = false;

  String get _id => widget.server.id;

  PanelAccount get _account => ref.read(panelAccountProvider(_id).notifier);

  Future<void> _turnOnTotp() async {
    final appLocalizations = context.appLocalizations;
    setState(() => _preparingTotp = true);
    final setup = await globalState.safeRun(() async {
      try {
        return await _account.setupTotp();
      } on PanelException catch (error) {
        if (error.status != 409) {
          rethrow;
        }
        dialogs.showBanner(appLocalizations.panelAccountTotpEnabled);
        return null;
      }
    });
    if (!mounted) {
      return;
    }
    setState(() => _preparingTotp = false);
    if (setup != null) {
      await showPanelTotpEnableForm(context, _id, setup);
    }
  }

  Future<void> _connect() async {
    final appLocalizations = context.appLocalizations;
    final password = await dialogs.showPasswordInput(
      title: appLocalizations.panelAccountConfirmPassword,
      allowEmpty: false,
    );
    if (password == null || !mounted) {
      return;
    }
    setState(() => _connecting = true);
    final code = await globalState.safeRun(() async {
      try {
        return await _account.connectDevice(widget.server, password: password);
      } on PanelException catch (error) {
        if (!isPanelTokenLimit(error)) {
          rethrow;
        }
        dialogs.showBanner(
          appLocalizations.panelAccountTokenLimit,
          level: BannerLevel.error,
        );
        return null;
      }
    });
    if (!mounted) {
      return;
    }
    setState(() => _connecting = false);
    if (code != null) {
      await showPanelConnectionCode(context, code);
    }
  }

  Widget _buildTotp(BuildContext context, AsyncValue<bool> totp) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final enabled = totp.value;
    return generateSection(
      title: appLocalizations.panelAccountTotp,
      footer: switch (enabled) {
        true => appLocalizations.panelAccountTotpOnNote,
        false => appLocalizations.panelAccountTotpOffNote,
        null => null,
      },
      items: [
        if (enabled == null)
          panelSectionNote(context, error: totp.error)
        else ...[
          DecorationListItem(
            leading: GlyphIcon(enabled ? AppGlyphs.lock : AppGlyphs.lockOpen),
            title: Text(appLocalizations.status),
            trailing: Text(
              enabled ? appLocalizations.enabled : appLocalizations.disabled,
              style: AppTextStyle.body.of(context).toLight,
            ),
          ),
          DecorationListItem(
            title: Text(
              enabled
                  ? appLocalizations.panelAccountTotpTurnOff
                  : appLocalizations.panelAccountTotpTurnOn,
              style: TextStyle(
                color: enabled ? colorScheme.error : colorScheme.primary,
              ),
            ),
            trailing: _preparingTotp ? _busyIndicator : null,
            onPressed: _preparingTotp
                ? null
                : enabled
                ? () => showPanelTotpDisableForm(context, _id)
                : _turnOnTotp,
          ),
        ],
      ],
    );
  }

  Widget _buildTokens(
    BuildContext context,
    AsyncValue<List<PanelToken>> value,
  ) {
    final appLocalizations = context.appLocalizations;
    final tokens = value.value;
    final title = appLocalizations.panelAccountTokens;
    final actions = [
      IconButtonData(
        glyph: AppGlyphs.add,
        tooltip: appLocalizations.panelAccountNewToken,
        onPressed: tokens == null
            ? null
            : () => showPanelTokenForm(context, _id, tokens),
      ),
    ];
    if (tokens == null || tokens.isEmpty) {
      return SliverToBoxAdapter(
        child: generateSection(
          title: title,
          actions: actions,
          items: [
            if (tokens == null)
              panelSectionNote(context, error: value.error)
            else
              DecorationListItem(
                title: Text(
                  appLocalizations.panelAccountNoTokens,
                  style: AppTextStyle.body.of(context).toLight,
                ),
              ),
          ],
        ),
      );
    }
    return generateSliverSection(
      title: title,
      actions: actions,
      footer: appLocalizations.panelAccountTokensNote,
      items: tokens,
      itemBuilder: (token) =>
          _TokenItem(key: ValueKey(token.id), serverId: _id, token: token),
    );
  }

  Widget _buildLoginKeys(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final value = ref.watch(panelLoginKeysProvider(_id));
    final own = ref.watch(panelSignInProvider(_id)).value?.keyIds ?? const {};
    final keys = value.value;
    final title = appLocalizations.panelAccountLoginKeys;
    if (keys == null || keys.isEmpty) {
      return SliverToBoxAdapter(
        child: generateSection(
          title: title,
          footer: keys == null
              ? null
              : appLocalizations.panelAccountLoginKeysNote,
          items: [
            if (keys == null)
              panelSectionNote(context, error: value.error)
            else
              DecorationListItem(
                title: Text(
                  appLocalizations.panelAccountNoLoginKeys,
                  style: AppTextStyle.body.of(context).toLight,
                ),
              ),
          ],
        ),
      );
    }
    return generateSliverSection(
      title: title,
      footer: appLocalizations.panelAccountLoginKeysNote,
      items: keys,
      itemBuilder: (key) => _LoginKeyItem(
        key: ValueKey(key.id),
        serverId: _id,
        loginKey: key,
        own: own.contains(key.id),
      ),
    );
  }

  Widget _buildConnect(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    if (widget.server.isSsh) {
      return generateSection(
        title: appLocalizations.panelAccountConnect,
        last: true,
        items: [
          DecorationListItem(
            leading: const GlyphIcon(AppGlyphs.lock),
            title: Text(
              appLocalizations.panelAccountSshOnly,
              style: AppTextStyle.body.of(context).toLight,
            ),
          ),
        ],
      );
    }
    return generateSection(
      title: appLocalizations.panelAccountConnect,
      footer: appLocalizations.panelAccountConnectNote,
      last: true,
      items: [
        if (!isPublicBaseUrl(widget.server.url))
          DecorationListItem(
            leading: GlyphIcon(
              AppGlyphs.warning,
              color: context.colorScheme.warning,
            ),
            title: Text(
              appLocalizations.panelAccountConnectLoopback(widget.server.host),
            ),
          ),
        DecorationListItem(
          leading: const GlyphIcon(AppGlyphs.qrCode),
          title: Text(
            appLocalizations.panelAccountCreateCode,
            style: TextStyle(color: context.colorScheme.primary),
          ),
          trailing: _connecting ? _busyIndicator : null,
          onPressed: _connecting ? null : _connect,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final totp = ref.watch(panelTotpEnabledProvider(_id));
    final tokens = ref.watch(panelTokensProvider(_id));
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: context.listInsets.page().copyWith(
            top: context.sectionsTopPadding,
            bottom: 16 + context.bottomInset,
          ),
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: generateSection(
                  atTop: true,
                  footer: widget.viaKey
                      ? appLocalizations.panelAccountKeySessionNote
                      : appLocalizations.panelAccountSessionNote,
                  items: [
                    DecorationListItem(
                      leading: const GlyphIcon(AppGlyphs.account),
                      title: Text(widget.session.username),
                      subtitle: Text(appLocalizations.panelAccountSignedIn),
                    ),
                  ],
                ),
              ),
              SliverToBoxAdapter(
                child: generateSection(
                  title: appLocalizations.password,
                  footer: appLocalizations.panelAccountPasswordNote,
                  items: [
                    DecorationListItem(
                      leading: const GlyphIcon(AppGlyphs.password),
                      title: Text(appLocalizations.panelAccountChangePassword),
                      onPressed: () => showPanelPasswordForm(context, _id),
                    ),
                  ],
                ),
              ),
              SliverToBoxAdapter(child: _buildTotp(context, totp)),
              _buildTokens(context, tokens),
              _buildLoginKeys(context),
              SliverToBoxAdapter(child: _buildConnect(context)),
              if (widget.signInMode case final signInMode?)
                SliverToBoxAdapter(child: signInMode),
            ],
          ),
        ),
      ],
    );
  }
}

class _TokenItem extends ConsumerWidget {
  const _TokenItem({super.key, required this.serverId, required this.token});

  final String serverId;
  final PanelToken token;

  String _dates(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final created = token.createdAt?.show ?? appLocalizations.unknown;
    final used = token.lastUsedAt;
    return used == null
        ? appLocalizations.panelAccountTokenUnused(created)
        : appLocalizations.panelAccountTokenUsed(
            created,
            used.getLastUpdateTimeDesc(context),
          );
  }

  Future<void> _revoke(WidgetRef ref) async {
    final appLocalizations = currentAppLocalizations;
    final confirmed = await dialogs.showMessage(
      title: appLocalizations.panelAccountRevoke,
      message: TextSpan(
        text: appLocalizations.panelAccountRevokeTip(token.name),
      ),
      confirmText: appLocalizations.panelAccountRevoke,
      destructive: true,
    );
    if (confirmed != true || !ref.context.mounted) {
      return;
    }
    final account = ref.read(panelAccountProvider(serverId).notifier);
    final revoked = await panelRun(() => account.deleteToken(token.id));
    if (revoked) {
      dialogs.showBanner(
        appLocalizations.panelAccountTokenRevoked(token.name),
        level: BannerLevel.success,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    return ContextMenuRegion(
      menuItems: [
        PopupMenuItem(
          danger: true,
          glyph: AppGlyphs.delete,
          label: appLocalizations.panelAccountRevoke,
          onPressed: () => _revoke(ref),
        ),
      ],
      child: DecorationListItem(
        leading: const GlyphIcon(AppGlyphs.key),
        title: Text(token.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(_dates(context)),
        trailing: Text(
          panelTokenScopeLabel(appLocalizations, token.scope),
          style: AppTextStyle.body.of(context).toLight,
        ),
      ),
    );
  }
}

class _LoginKeyItem extends ConsumerWidget {
  const _LoginKeyItem({
    super.key,
    required this.serverId,
    required this.loginKey,
    required this.own,
  });

  final String serverId;
  final PanelLoginKey loginKey;

  /// One of this device's own keys, which only the sign-in setting removes.
  final bool own;

  String _dates(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final created = loginKey.createdAt?.show ?? appLocalizations.unknown;
    final used = loginKey.lastUsedAt;
    final dates = used == null
        ? appLocalizations.panelAccountTokenUnused(created)
        : appLocalizations.panelAccountTokenUsed(
            created,
            used.getLastUpdateTimeDesc(context),
          );
    return own ? '${appLocalizations.panelAccountThisDevice} · $dates' : dates;
  }

  Future<void> _remove(WidgetRef ref) async {
    final appLocalizations = currentAppLocalizations;
    final confirmed = await dialogs.showMessage(
      title: appLocalizations.panelAccountRemoveLoginKey,
      message: TextSpan(
        text: appLocalizations.panelAccountRemoveLoginKeyTip(loginKey.name),
      ),
      confirmText: appLocalizations.remove,
      destructive: true,
    );
    if (confirmed != true || !ref.context.mounted) {
      return;
    }
    final account = ref.read(panelAccountProvider(serverId).notifier);
    final removed = await panelRun(() => account.deleteLoginKey(loginKey.id));
    if (removed) {
      dialogs.showBanner(
        appLocalizations.panelAccountLoginKeyRemoved(loginKey.name),
        level: BannerLevel.success,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final kind = loginKey.hardware
        ? appLocalizations.panelLoginKeyHardware
        : appLocalizations.panelLoginKeySoftware;
    final item = DecorationListItem(
      leading: GlyphIcon(loginKey.hardware ? AppGlyphs.lock : AppGlyphs.key),
      title: Text(loginKey.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(_dates(context)),
      trailing: Text(
        '$kind · ${panelTokenScopeLabel(appLocalizations, loginKey.scope)}',
        style: AppTextStyle.body.of(context).toLight,
      ),
    );
    if (own) {
      return item;
    }
    return ContextMenuRegion(
      menuItems: [
        PopupMenuItem(
          danger: true,
          glyph: AppGlyphs.delete,
          label: appLocalizations.panelAccountRemoveLoginKey,
          onPressed: () => _remove(ref),
        ),
      ],
      child: item,
    );
  }
}
