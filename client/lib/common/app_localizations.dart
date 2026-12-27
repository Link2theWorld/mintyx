import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/common/exception.dart';
import 'package:fl_clash/common/login_key.dart';
import 'package:fl_clash/common/network_error.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/common/profile_content.dart';
import 'package:fl_clash/common/secret_store.dart';
import 'package:fl_clash/core/desktop/launch_policy.dart';
import 'package:fl_clash/core/desktop/model.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:prism_ui/l10n.dart';

var _currentLocale = const Locale('en');

AppLocalizations get currentAppLocalizations =>
    lookupAppLocalizations(_currentLocale);

AppLocalizations loadAppLocalizations(Locale locale) {
  _currentLocale = AppLocalizations.delegate.isSupported(locale)
      ? locale
      : const Locale('en');
  Intl.defaultLocale = Intl.canonicalizedLocale(_currentLocale.toString());
  return lookupAppLocalizations(_currentLocale);
}

// AppLocalizations.delegate would not move currentAppLocalizations along.
const LocalizationsDelegate<AppLocalizations> appLocalizationsDelegate =
    _AppLocalizationsDelegate();

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      AppLocalizations.delegate.isSupported(locale);

  @override
  Future<AppLocalizations> load(Locale locale) =>
      SynchronousFuture(loadAppLocalizations(locale));

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

class AppUiLocalizations implements UiLocalizations {
  const AppUiLocalizations(this._localizations);

  static const LocalizationsDelegate<UiLocalizations> delegate =
      _AppUiLocalizationsDelegate();

  final AppLocalizations _localizations;

  @override
  String get back => _localizations.back;

  @override
  String get cancel => _localizations.cancel;

  @override
  String get clearSearch => _localizations.clearSearch;

  @override
  String get close => _localizations.close;

  @override
  String get copy => _localizations.copy;

  @override
  String get cut => _localizations.cut;

  @override
  String get hidePassword => _localizations.hidePassword;

  @override
  String get dialog => _localizations.dialog;

  @override
  String get more => _localizations.more;

  @override
  String get noSearchResults => _localizations.noSearchResults;

  @override
  String get paste => _localizations.paste;

  @override
  String get reset => _localizations.reset;

  @override
  String get search => _localizations.search;

  @override
  String get select => _localizations.select;

  @override
  String get selectAll => _localizations.selectAll;

  @override
  String get showLess => _localizations.showLess;

  @override
  String get showMore => _localizations.showMore;

  @override
  String get showPassword => _localizations.showPassword;

  @override
  String get sort => _localizations.sort;

  @override
  String get submit => _localizations.submit;
}

class _AppUiLocalizationsDelegate
    extends LocalizationsDelegate<UiLocalizations> {
  const _AppUiLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      AppLocalizations.delegate.isSupported(locale);

  @override
  Future<UiLocalizations> load(Locale locale) =>
      SynchronousFuture(AppUiLocalizations(lookupAppLocalizations(locale)));

  @override
  bool shouldReload(_AppUiLocalizationsDelegate old) => false;
}

String? coreLaunchBlockedMessage(
  Object error,
  AppLocalizations appLocalizations,
) {
  if (!isPolicyBlockedLaunch(error)) {
    return null;
  }
  return switch (smartAppControlStateReader()) {
    SmartAppControlState.on || SmartAppControlState.evaluation =>
      appLocalizations.coreBlockedBySmartAppControlTip,
    _ => appLocalizations.coreBlockedByPolicyTip(launchOsError(error)!),
  };
}

/// The port another program holds, from Docker's or a service's own words. The
/// first address in them is the server's, the container's comes after it.
String? _busyPort(String message) {
  final busy = RegExp(
    'address already in use|port is already allocated',
    caseSensitive: false,
  );
  return busy.hasMatch(message)
      ? RegExp(r'(?:\d\.\d+|\]):(\d+)').firstMatch(message)?.group(1)
      : null;
}

String userFacingErrorMessage(Object error, AppLocalizations appLocalizations) {
  return networkErrorMessage(error, appLocalizations) ??
      coreLaunchBlockedMessage(error, appLocalizations) ??
      switch (error) {
        AgeSecretKeyRequiredException() =>
          appLocalizations.ageSecretKeyRequiredTip,
        ProfileContentException(issue: ProfileContentIssue.empty) =>
          appLocalizations.profileContentEmpty,
        ProfileContentException(issue: ProfileContentIssue.webPage) =>
          appLocalizations.profileContentWebPage,
        ReleaseNotVerifiedException() => appLocalizations.updateNotVerified,
        SystemDownloadException() => appLocalizations.updateDownloadFailed,
        CoreMethodException(code: 'rule_set_empty') =>
          appLocalizations.ruleSetEmptyTip,
        CoreMethodException(code: 'rule_set_mixed') =>
          appLocalizations.ruleSetMixedTip,
        CoreMethodException(code: 'rule_set_invalid') =>
          appLocalizations.ruleSetInvalidTip,
        CoreMethodException(code: 'no_supported_nodes') =>
          appLocalizations.noSupportedNodes,
        CoreMethodException(:final message) ||
        DesktopCoreFailure(
          cause: CoreMethodException(:final message),
        ) => message,
        PanelCertificateException(changed: true) =>
          appLocalizations.panelCertificateChanged,
        PanelCertificateException() =>
          appLocalizations.panelCertificateUntrusted,
        PanelException(isNotPanel: true) => appLocalizations.panelNotMintyx,
        PanelException(status: 401) => appLocalizations.panelUnauthorized,
        PanelException(status: 403, field: 'scope') =>
          appLocalizations.panelSignInReadOnly,
        PanelException(status: 403, field: 'pairing') =>
          appLocalizations.panelSignInNotPairingToken,
        PanelException(status: 403, field: 'path') =>
          appLocalizations.panelProtectedPath,
        PanelException(status: 403, field: 'denied') =>
          appLocalizations.panelFileDenied,
        PanelException(status: 403, field: 'pid') =>
          appLocalizations.panelProtectedProcess,
        PanelException(status: 403) => appLocalizations.panelReadOnly,
        PanelException(status: 400, field: 'password') =>
          appLocalizations.panelAccountWrongPassword,
        PanelException(status: 429) => appLocalizations.panelRateLimited,
        PanelException(isOutdated: true) =>
          appLocalizations.panelFeatureOutdated,
        PanelException(isNotApplied: true, :final message) =>
          appLocalizations.panelNotApplied(message),
        PanelException(code: 'conflict', field: 'port') =>
          appLocalizations.panelPortTaken,
        PanelException(code: 'conflict', field: 'name') =>
          appLocalizations.panelNameTaken,
        PanelException(code: 'conflict', field: 'secret') =>
          appLocalizations.panelSecretTaken,
        PanelException(code: 'conflict', field: 'hy2Secret') =>
          appLocalizations.panelHy2SecretTaken,
        PanelException(code: 'conflict', field: 'subToken') =>
          appLocalizations.panelSubTokenTaken,
        PanelException(code: 'conflict', field: 'protocol') =>
          appLocalizations.panelNoCaddy,
        PanelException(code: 'conflict', field: 'lockedPort') =>
          appLocalizations.panelPortLocked,
        PanelException(code: 'conflict', field: 'boost') =>
          appLocalizations.panelBoostElsewhere,
        PanelException(code: 'conflict', field: 'domain') =>
          appLocalizations.panelSiteExists,
        PanelException(code: 'conflict', field: 'revision') =>
          appLocalizations.panelFileChangedElsewhere,
        PanelException(code: 'conflict', field: 'exists') =>
          appLocalizations.panelFileExists,
        PanelException(code: 'conflict', field: 'notEmpty') =>
          appLocalizations.panelFolderNotEmpty,
        PanelException(code: 'conflict', field: 'space') =>
          appLocalizations.panelServerDiskFull,
        PanelException(code: 'conflict', field: 'job') =>
          appLocalizations.panelAppJobBusy,
        PanelException(code: 'conflict', field: 'host') =>
          appLocalizations.panelAppUnsupported,
        PanelException(code: 'conflict', field: 'state') =>
          appLocalizations.panelStateRefused,
        PanelException(code: 'certificate', field: 'no_address') =>
          appLocalizations.panelCertNoAddress,
        PanelException(code: 'certificate', field: 'elsewhere') =>
          appLocalizations.panelCertElsewhere,
        PanelException(code: 'certificate', field: 'port80_busy') =>
          appLocalizations.panelCertPort80Busy,
        PanelException(code: 'certificate', field: 'unreachable') =>
          appLocalizations.panelCertUnreachable,
        PanelException(code: 'certificate', field: 'wrong_answer') =>
          appLocalizations.panelCertWrongAnswer,
        PanelException(code: 'certificate', field: 'rate_limited') =>
          appLocalizations.panelCertRateLimited,
        PanelException(code: 'certificate', field: 'ca_unreachable') =>
          appLocalizations.panelCertCaUnreachable,
        PanelException(
          code: 'certificate',
          field: 'ca_refused',
          :final message,
        ) =>
          appLocalizations.panelCertCaRefused(message),
        PanelException(code: 'invalid', field: 'config', :final message) =>
          appLocalizations.panelSiteConfigRejected(message),
        PanelException(code: 'invalid', field: 'size') =>
          appLocalizations.panelFileTooLarge,
        PanelException(code: 'invalid', field: 'domain') =>
          appLocalizations.panelDomainInvalid,
        PanelException(code: 'invalid', field: 'https') =>
          appLocalizations.panelSiteHttpsNeedsDomain,
        PanelException(code: 'invalid', field: 'target') =>
          appLocalizations.panelSiteTargetInvalid,
        PanelException(code: 'invalid', :final message)
            when message.isNotEmpty =>
          appLocalizations.panelInvalid(message),
        PanelException(code: 'not_found', message: 'not found') =>
          appLocalizations.panelNotFound,
        PanelException(code: 'internal') => appLocalizations.panelInternalError,
        PanelException(status: 502, code: 'agent', :final message) =>
          appLocalizations.panelHermesCommandFailed(message),
        PanelException(code: 'tool', message: '') =>
          appLocalizations.panelToolFailedSilently,
        PanelException(code: 'tool', :final message) => switch (_busyPort(
          message,
        )) {
          final port? => appLocalizations.panelServerPortBusy(port),
          _ => appLocalizations.panelToolFailed(message),
        },
        PanelException(:final message) when message.isNotEmpty => message,
        PanelException(:final status) => appLocalizations.panelRequestFailed(
          status,
        ),
        PanelLocalFileException(issue: PanelLocalFileIssue.read) =>
          appLocalizations.panelLocalFileUnreadable,
        PanelLocalFileException(issue: PanelLocalFileIssue.write) =>
          appLocalizations.panelLocalFileUnwritable,
        PanelLocalFileException(issue: PanelLocalFileIssue.full) =>
          appLocalizations.panelLocalDiskFull,
        PanelLineException(issue: PanelLineIssue.outdated) =>
          appLocalizations.panelOutdated,
        PanelLineException(issue: PanelLineIssue.missing) =>
          appLocalizations.panelLineMissing,
        PanelLineException(issue: PanelLineIssue.refused, :final message) =>
          appLocalizations.panelLineRefused(message),
        PanelTokenMissingException() => appLocalizations.panelTokenMissing,
        PanelKeyRejectedException() => appLocalizations.panelKeyRejected,
        PanelKeyCannotSignException() => appLocalizations.panelKeyCannotSign,
        PanelSessionEndedException() =>
          appLocalizations.panelAccountSessionEnded,
        PanelListSaveException() => appLocalizations.panelListSaveFailed,
        PanelSshException(issue: PanelSshIssue.hostKeyMismatch) =>
          appLocalizations.panelSshHostKeyChanged,
        PanelSshException(issue: PanelSshIssue.authFailed) =>
          appLocalizations.panelSshAuthFailed,
        PanelSshException(issue: PanelSshIssue.channelFailed) =>
          appLocalizations.panelSshChannelFailed,
        PanelSshException(issue: PanelSshIssue.invalidKey) =>
          appLocalizations.panelSshKeyInvalid,
        PanelSshException() => appLocalizations.panelSshConnectFailed,
        SecretStoreException() => appLocalizations.panelSecretStoreFailed,
        ProfileSecretUnavailableException(:final label) =>
          appLocalizations.profileSecretUnavailable(label),
        LoginKeyCancelledException() => appLocalizations.loginKeyCancelled,
        LoginKeyException(code: 'denied') => appLocalizations.loginKeyDenied,
        LoginKeyException(:final message) => appLocalizations.loginKeyFailed(
          message,
        ),
        _ => error.toString(),
      };
}

String coreSessionLostMessage(
  Object? cause,
  AppLocalizations appLocalizations,
) {
  final reason = cause == null
      ? ''
      : userFacingErrorMessage(cause, appLocalizations);
  return reason.isEmpty
      ? appLocalizations.coreStoppedDesc
      : appLocalizations.coreStoppedWithReason(reason);
}

String delayFailureText(int delay, AppLocalizations appLocalizations) {
  return delay == delayTimedOutValue
      ? appLocalizations.timeout
      : appLocalizations.delayFailed;
}

Locale? getLocaleForString(String? localString) {
  if (localString == null) return null;
  final localSplit = localString.split('_');
  if (localSplit.length == 1) {
    return Locale(localSplit[0]);
  }
  if (localSplit.length == 2) {
    return Locale(localSplit[0], localSplit[1]);
  }
  if (localSplit.length == 3) {
    return Locale.fromSubtags(
      languageCode: localSplit[0],
      scriptCode: localSplit[1],
      countryCode: localSplit[2],
    );
  }
  return null;
}
