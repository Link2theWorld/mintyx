part of '../action.dart';

@Riverpod(keepAlive: true)
class CommonAction extends _$CommonAction {
  CoreController get _core => ref.read(coreHandlerProvider);
  bool _isUpdatingTraffic = false;
  CancelToken? _updateCancelToken;
  Timer? _autoUpdateTimer;
  bool _installOnExit = false;
  bool _countingDown = false;
  bool _installing = false;
  Future<void>? _disconnecting;
  Future<void>? _settingStrictMode;
  bool _askingDirect = false;

  @override
  void build() {
    ref.listen(appSettingProvider.select((state) => state.autoUpdate), (
      _,
      enabled,
    ) {
      if (!enabled) _installOnExit = false;
    });
  }

  bool get _autoUpdateOn => ref.read(appSettingProvider).autoUpdate;

  void toggleRunning() {
    final recovery = ref.read(recoveryActionProvider.notifier);
    if (recovery.active && !recovery.reconnecting) {
      recovery.reconnect(mayAsk: true);
      return;
    }
    final running = !ref.read(isStartProvider) && !recovery.reconnecting;
    if (!running && ref.read(strictHoldsProvider)) {
      unawaited(globalState.safeRun(disconnectInStrictMode));
      return;
    }
    if (running && ref.read(coreStatusProvider) == CoreStatus.disconnected) {
      ref.read(setupActionProvider.notifier).resumeOnRestart();
      unawaited(
        globalState.safeRun(ref.read(coreActionProvider.notifier).restartCore),
      );
      return;
    }
    unawaited(
      globalState.safeRun(
        () => ref
            .read(setupActionProvider.notifier)
            .setRunning(
              running,
              initialize: running && !ref.read(initProvider),
            ),
      ),
    );
  }

  /// Opens the block of a run that did not come back.
  void abandonRun() => unawaited(
    globalState.safeRun(
      () => ref.read(setupActionProvider.notifier).setRunning(false),
    ),
  );

  void updateSpeedStatistics() {
    ref
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(showTrayTitle: !state.showTrayTitle));
  }

  void updateMonochromeTrayIcon() {
    ref
        .read(appSettingProvider.notifier)
        .update(
          (state) =>
              state.copyWith(monochromeTrayIcon: !state.monochromeTrayIcon),
        );
  }

  void updateMode() {
    ref.read(patchClashConfigProvider.notifier).update((state) {
      final index = Mode.values.indexWhere((item) => item == state.mode);
      if (index == -1) return state;
      final nextIndex = index + 1 > Mode.values.length - 1 ? 0 : index + 1;
      return state.copyWith(mode: Mode.values[nextIndex]);
    });
  }

  Future<void> updateTraffic() async {
    if (_isUpdatingTraffic) {
      return;
    }
    _isUpdatingTraffic = true;
    try {
      final onlyStatisticsProxy = ref.read(
        appSettingProvider.select((state) => state.onlyStatisticsProxy),
      );
      final (traffic, totalTraffic, _) = await (
        _readTraffic(() => _core.getTraffic(onlyStatisticsProxy)),
        _readTraffic(() => _core.getTotalTraffic(onlyStatisticsProxy)),
        _updateNodeTraffic(),
      ).wait;
      if (traffic != null) {
        ref.read(trafficsProvider.notifier).addTraffic(traffic);
      }
      if (totalTraffic != null) {
        ref.read(totalTrafficProvider.notifier).value = totalTraffic;
      }
    } finally {
      _isUpdatingTraffic = false;
    }
  }

  Future<void> _updateNodeTraffic() async {
    final Map<String, NodeTraffic> nodes;
    try {
      nodes = await _core.getNodeTraffic();
    } catch (error) {
      commonPrint.log(
        'updateNodeTraffic error: $error',
        logLevel: coreFailureLogLevel(error),
      );
      return;
    }
    if (!ref.mounted) return;
    ref.read(nodeSpeedsProvider.notifier).value = {
      for (final MapEntry(:key, :value) in nodes.entries)
        if (value.up > 0 || value.down > 0)
          key: Traffic(up: value.up, down: value.down),
    };
    ref.read(nodeUsageProvider.notifier).add({
      for (final MapEntry(:key, :value) in nodes.entries)
        if (value.upload > 0 || value.download > 0)
          key: Traffic(up: value.upload, down: value.download),
    });
    final quotas = ref.read(serverQuotasProvider.notifier);
    if (!quotas.needsTraffic) return;
    final servers = ref.read(nodeServersProvider);
    final now = DateTime.now();
    final bytesByHost = <String, Map<DateTime, int>>{};
    for (final MapEntry(:key, :value) in nodes.entries) {
      final host = servers[key];
      if (host == null) continue;
      final bytesAt = bytesByHost[host] ??= {};
      final moved = value.quarterHours.isEmpty
          ? {now: value.upload + value.download}
          : {
              for (final MapEntry(:key, :value) in value.quarterHours.entries)
                DateTime.fromMillisecondsSinceEpoch(key * 1000): value,
            };
      for (final MapEntry(key: at, value: bytes) in moved.entries) {
        if (bytes > 0) {
          bytesAt.update(at, (sum) => sum + bytes, ifAbsent: () => bytes);
        }
      }
    }
    quotas.add(bytesByHost);
  }

  Future<Traffic?> _readTraffic(Future<Traffic> Function() request) async {
    try {
      return await request();
    } catch (error) {
      commonPrint.log(
        'updateTraffic error: $error',
        logLevel: coreFailureLogLevel(error),
      );
      return null;
    }
  }

  void allowDirect() {
    unawaited(
      globalState.safeRun(
        () => ref
            .read(systemActionProvider.notifier)
            .allowDirect(stopFirst: false),
      ),
    );
  }

  /// A strict disconnect holds the block unless an administrator lets traffic
  /// out with it.
  Future<void> disconnectInStrictMode() {
    return _disconnecting ??= _disconnectInStrictMode().whenComplete(
      () => _disconnecting = null,
    );
  }

  Future<void> _disconnectInStrictMode() async {
    switch (await showStrictDisconnectChoice()) {
      case StrictChoice.keepBlocked:
        await ref.read(setupActionProvider.notifier).setRunning(false);
      case StrictChoice.allowDirect:
        await ref
            .read(systemActionProvider.notifier)
            .allowDirect(stopFirst: true);
      case null:
    }
  }

  @protected
  Future<StrictChoice?> showStrictDisconnectChoice() async {
    await windowPort?.show();
    return dialogs.showChoices(
      title: currentAppLocalizations.strictDisconnectTitle,
      message: TextSpan(text: currentAppLocalizations.strictDisconnectMessage),
      choices: [
        (
          StrictChoice.allowDirect,
          currentAppLocalizations.strictDisconnectAllow,
        ),
        (
          StrictChoice.keepBlocked,
          currentAppLocalizations.strictDisconnectKeepBlocked,
        ),
      ],
    );
  }

  Future<void> setStrictMode(bool on) {
    return _settingStrictMode ??= _setStrictMode(on).whenComplete(() {
      _settingStrictMode = null;
      if (ref.mounted) ref.read(strictModeTargetProvider.notifier).value = null;
    });
  }

  Future<void> _setStrictMode(bool on) async {
    if (!ref.read(strictModeSupportedProvider)) return;
    final target = ref.read(strictModeTargetProvider.notifier);
    if (on) {
      final lan = ref
          .read(networkSettingProvider)
          .lanAllowList
          .map(lanAllowCidr)
          .nonNulls
          .toList();
      if (await confirmStrictMode(lan) != true) return;
      target.value = true;
      try {
        // The Core keeps the list it holds as the cap, so it gets the one shown.
        await _core.setLanAllowList(lan);
        await _core.setGuardStrict(true);
        ref.read(strictModeProvider.notifier).value = true;
      } catch (error) {
        commonPrint.log(
          'Turning strict mode on failed: ${compactError(error)}',
          logLevel: LogLevel.warning,
        );
      }
    } else {
      target.value = false;
      if (await strictOffAsAdministrator()) {
        await _confirmStrictOff();
      } else {
        dialogs.showBanner(
          currentAppLocalizations.strictNeedsAdmin,
          level: BannerLevel.warning,
        );
      }
    }
    await readStrictMode();
    final strict = ref.read(strictModeProvider);
    if (on) {
      if (strict != true) {
        _explainStrictFailure();
      } else if (ref.read(appSettingProvider).protectionPaused) {
        ref
            .read(appSettingProvider.notifier)
            .update((state) => state.copyWith(protectionPaused: false));
      }
      return;
    }
    // Off, a stopped run lets traffic out again as any disconnect does.
    if (strict == false &&
        !ref.read(isStartProvider) &&
        !ref.read(recoveryActionProvider.notifier).active) {
      await ref.read(setupActionProvider.notifier).setRunning(false);
    }
  }

  void _explainStrictFailure() {
    final authorization = ref.read(authorizedTunEnableProvider);
    dialogs.showBanner(
      authorization.blocker(currentAppLocalizations) ??
          currentAppLocalizations.strictModeUnavailable,
      level: BannerLevel.error,
      onTap: authorization.canAskAgain
          ? () => unawaited(
              ref.read(setupActionProvider.notifier).reauthorizeCore(),
            )
          : null,
    );
  }

  /// The administrator changed the record behind the Core's back, and Concord
  /// answers a status it read a moment ago; this has it look again.
  Future<void> _confirmStrictOff() async {
    try {
      await _core.setGuardStrict(false);
    } catch (error) {
      commonPrint.log(
        'Turning strict mode off failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
    }
  }

  @protected
  Future<bool> strictOffAsAdministrator() => system.runCoreAsAdministrator(
    strictOffFlag,
    currentAppLocalizations.strictModeOffAdminPrompt,
  );

  /// The LAN list goes into strict mode as the most it may ever reach.
  @protected
  Future<bool?> confirmStrictMode(List<String> lan) async {
    await windowPort?.show();
    return dialogs.showMessage(
      title: currentAppLocalizations.strictModeTitle,
      message: TextSpan(
        text: currentAppLocalizations.strictModeConfirm(
          lan.isEmpty
              ? currentAppLocalizations.strictModeNoLan
              : lan.join(', '),
        ),
      ),
      confirmText: currentAppLocalizations.turnOn,
    );
  }

  Future<void> readStrictMode() async {
    try {
      final status = await _core.getGuardStatus();
      ref.read(strictModeProvider.notifier).value = status.strict;
    } catch (error) {
      commonPrint.log(
        'Reading strict mode failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
    }
  }

  /// For the user's own tap: true once agreed, false needs no asking, null no.
  Future<bool?> confirmDirect(String message) async {
    if (FlClashHttpOverrides.noRouteFor(ref.read) == null) return false;
    await _tightenGuard();
    switch (FlClashHttpOverrides.noRouteFor(ref.read)) {
      case null:
        return false;
      case NoRoute.stopped:
        if (_askingDirect) return null;
        _askingDirect = true;
        try {
          return await showDirectConfirmation(message) == true ? true : null;
        } finally {
          _askingDirect = false;
        }
      case final reason:
        throw NoRouteException(reason);
    }
  }

  @protected
  Future<bool?> showDirectConfirmation(String message) async {
    await windowPort?.show();
    return dialogs.showMessage(
      title: currentAppLocalizations.guardOff,
      message: TextSpan(text: message),
      confirmText: currentAppLocalizations.goDirectOnce,
    );
  }

  /// A guard that does not answer reads as off, so only a block counts.
  Future<void> _tightenGuard() async {
    if (!_core.guardsTraffic) return;
    try {
      final status = await _core.getGuardStatus();
      if (status.strict) ref.read(strictModeProvider.notifier).value = true;
      if (status.state != GuardState.off) {
        ref.read(coreGuardStateProvider.notifier).value = status.state;
      }
    } catch (error) {
      commonPrint.log(
        'Reading the guard failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
    }
  }

  Future<void> setProtectionPaused(bool paused) async {
    if (!_core.guardsTraffic) return;
    if (!paused) {
      await ref.read(setupActionProvider.notifier).resumeProtection();
      if (!ref.read(isStartProvider)) toggleRunning();
      return;
    }
    if (ref.read(appSettingProvider).protectionPaused) return;
    if (ref.read(strictHoldsProvider)) {
      dialogs.showBanner(
        currentAppLocalizations.strictPauseBlocked,
        level: BannerLevel.warning,
      );
      return;
    }
    await windowPort?.show();
    final confirmed = await dialogs.showMessage(
      title: currentAppLocalizations.pauseProtectionTitle,
      message: TextSpan(text: currentAppLocalizations.pauseProtectionConfirm),
      confirmText: currentAppLocalizations.pauseProtection,
    );
    if (confirmed != true) return;
    if (!await _releaseAsAdministrator()) {
      await _engageAgain();
      dialogs.showBanner(
        currentAppLocalizations.pauseProtectionNeedsAdmin,
        level: BannerLevel.error,
      );
      return;
    }
    if (!await _pauseProtection()) {
      dialogs.showBanner(
        currentAppLocalizations.pauseProtectionFailed,
        level: BannerLevel.error,
      );
    }
  }

  Future<bool> _pauseProtection() async {
    final connected = ref.read(coreStatusProvider) == CoreStatus.connected;
    if (connected &&
        !await _pauseGuard() &&
        !(await _releaseAsAdministrator() && await _pauseGuard())) {
      await _engageAgain();
      return false;
    }
    ref
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(protectionPaused: true));
    try {
      if (ref.read(isStartProvider) ||
          ref.read(recoveryActionProvider.notifier).active) {
        await ref.read(setupActionProvider.notifier).setRunning(false);
      }
      if (!connected ||
          (await _core.getGuardStatus()).state == GuardState.off) {
        return true;
      }
    } catch (error) {
      commonPrint.log(
        'Pausing protection failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
    }
    return _releaseAsAdministrator();
  }

  Future<bool> _pauseGuard() async {
    try {
      await _core.pauseGuard(true);
      return true;
    } catch (error) {
      commonPrint.log(
        'pauseGuard failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
      return false;
    }
  }

  Future<bool> _releaseAsAdministrator() {
    return system.runCoreAsAdministrator(
      releaseKillSwitchFlag,
      currentAppLocalizations.pauseProtectionAdminPrompt,
    );
  }

  /// A failed release may have lifted the block under a running Core.
  Future<void> _engageAgain() =>
      ref.read(coreActionProvider.notifier).syncLanAllowList();

  Future<bool> exportDiagnostics() async {
    final logs = ref
        .read(logsProvider)
        .list
        .map((log) => '${log.dateTime} [${log.logLevel.name}] ${log.payload}')
        .join('\n');
    final archive = await compute(diagnosticsArchive, (
      summary: await _diagnosticsSummary(),
      logs: logs,
      home: Platform.environment[system.isWindows ? 'USERPROFILE' : 'HOME'],
    ));
    final name = '${appName}_diagnostics_${DateTime.now().show}.zip';
    return await picker.saveFile(name, archive) != null;
  }

  Future<String> _diagnosticsSummary() async {
    final coreStatus = ref.read(coreStatusProvider);
    final config = ref.read(patchClashConfigProvider);
    GuardStatus? guard;
    if (coreStatus == CoreStatus.connected) {
      try {
        guard = await _core.getGuardStatus();
      } catch (error) {
        commonPrint.log(
          'getGuardStatus error: $error',
          logLevel: coreFailureLogLevel(error),
        );
      }
    }
    return [
      '$appName ${installedVersionLabel(globalState.packageInfo.version)}',
      'os: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
      'abi: ${Abi.current()}',
      'core: ${coreStatus.name}',
      'running: ${ref.read(isStartProvider)}',
      'guard: ${guard?.state.name ?? ref.read(coreGuardStateProvider).name}',
      if (guard != null && guard.message.isNotEmpty)
        'guard message: ${guard.message}',
      if (guard != null && guard.udp.isNotEmpty) 'guard udp: ${guard.udp}',
      'mode: ${config.mode.name}',
      'tun: ${config.tun.enable}',
      'safe mode: ${ref.read(safeModeProvider)}',
      'stop reason: ${ref.read(coreStopReasonProvider) ?? '-'}',
      'exported: ${DateTime.now().toUtc().toIso8601String()}',
    ].join('\n');
  }

  void startAutoUpdate() {
    _autoUpdateTimer?.cancel();
    _autoUpdateTimer = Timer.periodic(
      autoUpdateInterval,
      (_) => unawaited(autoUpdate()),
    );
    unawaited(autoUpdate());
  }

  /// True when a newer release was found.
  Future<bool> autoUpdate() async {
    final setting = ref.read(appSettingProvider);
    if (ref.read(updateDownloadStateProvider) != null) return false;
    final asset = setting.autoUpdate ? selfUpdateAsset : null;
    final step = autoUpdateStep(
      enabled: setting.autoUpdate,
      selfUpdatable: asset != null,
    );
    if (step == AutoUpdateStep.none ||
        FlClashHttpOverrides.noRouteFor(ref.read) != null) {
      return false;
    }
    final Map<String, dynamic>? release;
    try {
      release = await request.checkForUpdate(setting.updateChannel);
    } catch (error) {
      commonPrint.log(
        'checkForUpdate failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
      return false;
    }
    if (release == null) return false;
    final tag = release['tag_name'] as String;
    if (asset == null) {
      await checkUpdateResultHandle(data: release);
      return true;
    }
    final skipped = await preferences.getSkippedUpdate();
    final version = ReleaseVersion.tryParse(tag);
    if (version == null ||
        skipsRelease(version, ReleaseVersion.tryParse(skipped ?? ''))) {
      return true;
    }
    await _downloadUpdate(tag, updateAssetName(tag, asset), unattended: true);
    return true;
  }

  TextSpan _releaseSpan(BuildContext context, String tagName, String? body) {
    final version = parseReleaseChangelog(body);
    return TextSpan(
      text: '$tagName \n',
      style: AppTextStyle.title2.of(context),
      children: version == null
          ? [
              TextSpan(text: '\n', style: AppTextStyle.subheadline.of(context)),
              for (final submit in parseReleaseBody(body))
                TextSpan(
                  text: '- $submit \n',
                  style: AppTextStyle.subheadline.of(context),
                ),
            ]
          : _changelogSpans(context, version),
    );
  }

  List<TextSpan> _changelogSpans(
    BuildContext context,
    ChangelogVersion version,
  ) {
    return [
      for (final group in version.visibleGroups) ...[
        TextSpan(
          text:
              '\n${changelogGroupTitle(currentAppLocalizations, group.type)}\n',
          style: AppTextStyle.subheadline
              .of(context, emphasized: true)
              .copyWith(
                color: group.type == ChangelogType.breaking
                    ? context.colorScheme.error
                    : context.colorScheme.primary,
              ),
        ),
        for (final entry in group.entries)
          TextSpan(
            text: '• ${entry.text}\n',
            style: AppTextStyle.subheadline.of(context),
          ),
      ],
    ];
  }

  Future<void> checkUpdateResultHandle({
    Map<String, dynamic>? data,
    bool isUser = false,
  }) async {
    if (data != null) {
      final context = globalState.navigatorKey.currentContext!;
      final tag = data['tag_name'] as String;
      final asset = selfUpdateAsset;
      final res = await dialogs.showMessage(
        title: currentAppLocalizations.discoverNewVersion,
        message: _releaseSpan(context, tag, data['body'] as String?),
        confirmText: asset == null
            ? currentAppLocalizations.goDownload
            : currentAppLocalizations.update,
        cancelText: isUser ? null : currentAppLocalizations.noLongerRemind,
      );
      if (res == true) {
        if (asset == null) {
          _openReleasePage(tag);
        } else {
          unawaited(_acceptUpdate(tag, updateAssetName(tag, asset)));
        }
      } else if (!isUser && res == false) {
        ref
            .read(appSettingProvider.notifier)
            .update((state) => state.copyWith(autoUpdate: false));
      }
    } else if (isUser) {
      unawaited(
        dialogs.showAlert(
          title: currentAppLocalizations.checkUpdate,
          message: TextSpan(text: currentAppLocalizations.checkUpdateError),
        ),
      );
    }
  }

  void _openReleasePage(String tag) {
    unawaited(openReleasePage(tag));
  }

  Future<void> _acceptUpdate(String tag, String name) async {
    switch (ref.read(updateDownloadStateProvider)) {
      case final UpdateReady ready when ready.tag == tag:
        await installUpdate();
      case UpdateReady():
        await discardUpdate();
        await _downloadUpdate(tag, name);
      case _:
        await _downloadUpdate(tag, name);
    }
  }

  /// Downloads the latest release for this build even when it is not newer.
  Future<void> testUpdateDownload() async {
    final asset = selfUpdateAsset;
    if (asset == null || ref.read(updateDownloadStateProvider) != null) {
      return;
    }
    final channel = ref.read(appSettingProvider).updateChannel;
    final release = await globalState.loadingRun(
      () => request.newestRelease(channel),
      title: currentAppLocalizations.updateDownloadTest,
      tag: LoadingTag.checkUpdate,
    );
    if (release == null) return;
    final tag = release['tag_name'] as String;
    await _downloadUpdate(tag, updateAssetName(tag, asset));
  }

  @protected
  bool get usesLinuxConcordHelperUpdate =>
      system.isLinux && appPath.isConcord && system.hasConcordHelper;

  @protected
  bool get usesWindowsConcordHelperUpdate =>
      system.isWindows && appPath.isConcord;

  @protected
  bool get usesHelperUpdate =>
      system.isWindows ||
      usesLinuxConcordHelperUpdate ||
      usesWindowsConcordHelperUpdate;

  @protected
  HelperClient get updateHelperClient => helperClient;

  @protected
  Request get updateRequest => request;

  @visibleForTesting
  @protected
  Future<VerifiedLaunchResult> launchWindowsInstaller(
    String path,
    String arguments, {
    required String expectedSha256,
  }) async {
    return await windows?.runasVerified(
          path,
          arguments,
          expectedSha256: expectedSha256,
        ) ??
        VerifiedLaunchResult.failed;
  }

  /// [unattended] downloads without a word and installs on its own where
  /// that needs nobody, failing only into the log.
  Future<void> _downloadUpdate(
    String tag,
    String name, {
    bool unattended = false,
  }) async {
    final download = ref.read(updateDownloadStateProvider.notifier);
    if (download.value != null) return;
    final cancelToken = CancelToken();
    _updateCancelToken = cancelToken;
    download.value = UpdateDownloading(tag);
    if (!unattended) {
      dialogs.showBanner(currentAppLocalizations.updateDownloadStarted);
    }
    try {
      final directory = await appPath.updateDirPath;
      await clearUpdateDownloads();
      await Directory(directory).create(recursive: true);
      var shown = 0;
      String? verifiedSha256;
      final path = await updateRequest.downloadVerifiedRelease(
        tag: tag,
        name: name,
        directory: directory,
        cancelToken: cancelToken,
        keepSignedChecksums: usesHelperUpdate,
        onVerifiedSha256: (digest) => verifiedSha256 = digest,
        onReceiveProgress: (received, total) {
          // Every chunk would otherwise rebuild the status on its own frame.
          final step = total > 0 ? total / 100 : 1 << 20;
          if (received - shown < step && received != total) return;
          shown = received;
          download.value = UpdateDownloading(
            tag,
            received: received,
            total: total,
          );
        },
      );
      final ready = switch (macosAppUpdate) {
        final macos? => await macos.stage(path, directory),
        null => path,
      };
      if (cancelToken.cancelError case final cancelled?) throw cancelled;
      download.value = UpdateReady(
        tag,
        ready,
        sha256: usesHelperUpdate ? verifiedSha256 : null,
      );
      if (unattended) {
        unawaited(_settleUnattendedUpdate(tag));
      } else {
        _showUpdateReady();
      }
    } catch (error) {
      download.value = null;
      await clearUpdateDownloads();
      if (error is DioException && CancelToken.isCancel(error)) {
        return;
      }
      if (unattended) {
        commonPrint.log(
          'Automatic update download failed: ${compactError(error)}',
          logLevel: LogLevel.warning,
        );
        return;
      }
      if (error is ReleaseFileMissingException) {
        _openReleasePage(tag);
        dialogs.showBanner(currentAppLocalizations.updateFileMissing);
        return;
      }
      commonPrint.log(
        'Update download failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
      await showUpdateFailure(
        tag,
        userFacingErrorMessage(error, currentAppLocalizations),
      );
    } finally {
      if (identical(_updateCancelToken, cancelToken)) {
        _updateCancelToken = null;
      }
    }
  }

  void _showUpdateReady() {
    dialogs.showBanner(
      currentAppLocalizations.updateReadyTip,
      level: BannerLevel.success,
      onTap: () => unawaited(installUpdate()),
    );
  }

  /// The next start of an updated macOS Concord edition asks an administrator to
  /// install its Helper again, with the block up until one does.
  @visibleForTesting
  Future<bool> installsUnattended() async {
    if (macosAppUpdate != null) return !appPath.isConcord;
    if (!usesHelperUpdate) return false;
    final status = await updateHelperClient.updateStatus();
    return status != null && status.installed != null;
  }

  Future<void> _settleUnattendedUpdate(String tag) async {
    final step = readyUpdateStep(
      unattended: await installsUnattended(),
      windowVisible: ref.read(appVisibleProvider),
      deferred: _installOnExit,
    );
    switch (step) {
      case ReadyUpdateStep.ask:
        _showUpdateReady();
      case ReadyUpdateStep.installNow:
        await installUpdate(unattended: true);
      case ReadyUpdateStep.countDown:
        await _countDownToInstall(tag);
      case ReadyUpdateStep.onExit:
        return;
    }
  }

  /// A banner holds a few seconds, so it is posted again until the time is up.
  Future<void> _countDownToInstall(String tag) async {
    if (_countingDown) return;
    _countingDown = true;
    try {
      final text = currentAppLocalizations.updateRestartCountdown(tag);
      for (
        var waited = Duration.zero;
        waited < autoInstallCountdown;
        waited += autoInstallReminder
      ) {
        if (_installOnExit || !_autoUpdateOn) return;
        dialogs.showBanner(text, onTap: deferUpdateToExit);
        await Future<void>.delayed(autoInstallReminder);
      }
      if (_installOnExit) return;
      await installUpdate(unattended: true);
    } finally {
      _countingDown = false;
    }
  }

  void deferUpdateToExit() {
    if (_installOnExit || !_autoUpdateOn) return;
    _installOnExit = true;
    dialogs.showBanner(currentAppLocalizations.updateOnExitTip);
  }

  /// Runs as the user quits: the update installs and the app stays closed.
  Future<void> startDeferredUpdate() async {
    if (!_installOnExit) return;
    _installOnExit = false;
    final download = ref.read(updateDownloadStateProvider);
    if (download is! UpdateReady || !_autoUpdateOn) return;
    try {
      await windowPort?.hide();
      await startInstall(download, relaunch: false, unattended: true);
    } catch (error) {
      commonPrint.log(
        'Update on quit failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
    }
  }

  void cancelUpdateDownload() {
    _updateCancelToken?.cancel();
  }

  Future<void> discardUpdate() async {
    if (ref.read(updateDownloadStateProvider) is! UpdateReady) return;
    _installOnExit = false;
    ref.read(updateDownloadStateProvider.notifier).value = null;
    await clearUpdateDownloads();
  }

  Future<void> installUpdate({bool unattended = false}) async {
    final download = ref.read(updateDownloadStateProvider);
    if (download is! UpdateReady || _installing) return;
    if (unattended && !_autoUpdateOn) return;
    if (system.isAndroid) {
      ref.read(updateDownloadStateProvider.notifier).value = null;
      final status = await app?.installPackage(download.path);
      await clearUpdateDownloads();
      if (status != null && packageInstallFailed(status)) {
        await showUpdateFailure(
          download.tag,
          currentAppLocalizations.updateInstallFailed,
        );
      }
      return;
    }
    final hidden = !ref.read(appVisibleProvider);
    _installing = true;
    final bool started;
    try {
      started = await startInstall(
        download,
        relaunch: true,
        unattended: unattended,
      );
    } finally {
      _installing = false;
    }
    if (started) {
      await ref
          .read(systemActionProvider.notifier)
          .exitForUpdate(hidden: hidden);
    }
  }

  /// An unattended install that cannot go ahead without the user waits for
  /// their tap instead of asking for elevation.
  @visibleForTesting
  @protected
  Future<bool> startInstall(
    UpdateReady download, {
    required bool relaunch,
    required bool unattended,
  }) async {
    if (macosAppUpdate case final macos?) {
      return _startMacosInstall(macos, download, relaunch: relaunch);
    }
    if (await _startHelperInstall(download, relaunch: relaunch)
        case final started?) {
      if (!started && !unattended) {
        await showUpdateFailure(
          download.tag,
          currentAppLocalizations.updateInstallFailed,
        );
      }
      return started;
    }
    if (unattended) {
      if (relaunch) _showUpdateReady();
      return false;
    }
    if (usesLinuxConcordHelperUpdate) {
      await discardUpdate();
      _openReleasePage(download.tag);
      return false;
    }
    final verified = download.sha256;
    if (verified == null || verified.isEmpty) {
      await discardUpdate();
      await showUpdateFailure(
        download.tag,
        currentAppLocalizations.updateNotVerified,
      );
      return false;
    }
    final outcome = await launchWindowsInstaller(
      download.path,
      windowsUpdateArguments(pid, user: Platform.environment['USERNAME'] ?? ''),
      expectedSha256: verified,
    );
    switch (outcome) {
      case VerifiedLaunchResult.launched:
        return true;
      case VerifiedLaunchResult.notVerified:
        await discardUpdate();
        await showUpdateFailure(
          download.tag,
          currentAppLocalizations.updateNotVerified,
        );
        return false;
      case VerifiedLaunchResult.failed:
        await showUpdateFailure(
          download.tag,
          currentAppLocalizations.updateInstallFailed,
        );
        return false;
    }
  }

  /// Null where no Helper can install, which leaves the elevated installer.
  Future<bool?> _startHelperInstall(
    UpdateReady download, {
    required bool relaunch,
  }) async {
    if (!usesHelperUpdate) return null;
    final status = await updateHelperClient.updateStatus();
    if (status == null || status.installed == null) {
      return null;
    }
    final source = dirname(download.path);
    if (!status.installedRetained) {
      await _fetchInstalledRelease(source, status);
    }
    try {
      await updateHelperClient.update(
        version: releaseVersionOfTag(download.tag),
        source: source,
        pid: pid,
        relaunch: relaunch,
      );
      return true;
    } on HelperException catch (error) {
      commonPrint.log(
        'Helper update failed: ${error.code} ${error.message}',
        logLevel: LogLevel.warning,
      );
      return switch (error.code) {
        'notFound' || 'updateUnavailable' => null,
        _ => false,
      };
    }
  }

  Future<void> _fetchInstalledRelease(
    String source,
    HelperUpdateStatus status,
  ) async {
    final tag = builtReleaseTag;
    final asset = selfUpdateAsset;
    if (tag == null ||
        asset == null ||
        releaseVersionOfTag(tag) != status.installed) {
      return;
    }
    try {
      await request.downloadVerifiedRelease(
        tag: tag,
        name: updateAssetName(tag, asset),
        directory: source,
        timeout: installedReleaseTimeout,
        keepSignedChecksums: true,
      );
    } catch (error) {
      commonPrint.log(
        'Keeping the installed release failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
    }
  }

  Future<bool> _startMacosInstall(
    MacosAppUpdate macos,
    UpdateReady download, {
    required bool relaunch,
  }) async {
    try {
      return await macos.install(
        staged: download.path,
        tag: download.tag,
        marker: await macosInstallFailurePath,
        retain: await macosPreviousAppPath,
        installed: installedVersionLabel(globalState.packageInfo.version),
        reopen: relaunch,
      );
    } catch (error) {
      commonPrint.log(
        'Update install failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
      if (relaunch) {
        await showUpdateFailure(
          download.tag,
          currentAppLocalizations.updateInstallFailed,
        );
      }
      return false;
    }
  }

  String? _concordHelperRollbackTag(HelperUpdateStatus? status) {
    final installedVersion = status?.installed;
    final previous = status?.previous;
    if (installedVersion == null || previous == null) return null;
    final tag = concordTagOfVersion(previous);
    final target = rollbackTarget(
      installed:
          ReleaseVersion.tryParse(concordTagOfVersion(installedVersion)) ??
          installedReleaseVersion(globalState.packageInfo.version),
      retained: isConcordReleaseTag(tag) ? ReleaseVersion.tryParse(tag) : null,
    );
    return target == null ? null : tag;
  }

  Future<String?> rollbackRelease() async {
    final installed = installedVersionLabel(globalState.packageInfo.version);
    if (macosAppUpdate case final macos?) {
      final kept = await retainedMacosApp(
        await macosPreviousAppPath,
        macos.bundle,
      );
      final target = rollbackTarget(
        installed: installedReleaseVersion(globalState.packageInfo.version),
        retained: ReleaseVersion.tryParse(kept?.tag ?? ''),
      );
      return target == null ? null : kept!.tag;
    }
    if (usesLinuxConcordHelperUpdate) {
      return _concordHelperRollbackTag(await updateHelperClient.updateStatus());
    }
    if (usesWindowsConcordHelperUpdate) {
      final helperTag = _concordHelperRollbackTag(
        await updateHelperClient.updateStatus(),
      );
      if (helperTag != null) return helperTag;
      final previous = await preferences.getPreviousRelease() ?? '';
      final target = rollbackTarget(
        installed: installedReleaseVersion(globalState.packageInfo.version),
        retained: isConcordReleaseTag(previous)
            ? ReleaseVersion.tryParse(previous)
            : null,
      );
      return target == null || selfUpdateAsset == null ? null : previous;
    }
    if (!system.isWindows) return null;
    final previous = (await updateHelperClient.updateStatus())?.previous;
    final target = rollbackTarget(
      installed:
          ReleaseVersion.tryParse(releaseVersionOfTag(installed)) ??
          const ReleaseVersion(0, 0, 0),
      retained: ReleaseVersion.tryParse(previous ?? ''),
    );
    return target == null ? null : 'v$previous';
  }

  Future<void> rollback(String tag) async {
    final confirmed = await dialogs.showMessage(
      title: currentAppLocalizations.rollbackTo(tag),
      message: TextSpan(text: currentAppLocalizations.rollbackConfirm(tag)),
      confirmText: currentAppLocalizations.rollback,
    );
    if (confirmed != true) return;
    final leaving = installedVersionLabel(globalState.packageInfo.version);
    final profiles = ref.read(profilesProvider.notifier);
    try {
      await profiles.exposeSecrets();
    } catch (error) {
      commonPrint.log(
        'Rollback stopped before it began: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
      dialogs.showBanner(
        userFacingErrorMessage(error, currentAppLocalizations),
        level: BannerLevel.error,
      );
      return;
    }
    if (!await startRollback(tag, leaving)) {
      await profiles.concealSecrets();
      dialogs.showBanner(
        currentAppLocalizations.rollbackFailed,
        level: BannerLevel.error,
      );
      return;
    }
    await preferences.saveSkippedUpdate(leaving);
    await ref.read(systemActionProvider.notifier).exitForUpdate();
  }

  @visibleForTesting
  Future<bool> startRollback(String tag, String leaving) async {
    try {
      if (macosAppUpdate case final macos?) {
        final retain = await macosPreviousAppPath;
        final kept = await retainedMacosApp(retain, macos.bundle);
        if (kept == null || kept.tag != tag) return false;
        return await macos.install(
          staged: kept.app,
          tag: tag,
          marker: await macosInstallFailurePath,
          retain: retain,
          installed: leaving,
        );
      }
      if (usesWindowsConcordHelperUpdate) {
        final status = await updateHelperClient.updateStatus();
        final targetVersion = releaseVersionOfTag(tag);
        if (status != null &&
            status.installed != null &&
            status.previous == targetVersion) {
          try {
            await updateHelperClient.update(version: targetVersion, pid: pid);
            return true;
          } on HelperException catch (error) {
            if (error.code != 'notFound' && error.code != 'updateUnavailable') {
              rethrow;
            }
          }
        }
        return await _reinstallConcord(tag);
      }
      if (appPath.isConcord && !usesLinuxConcordHelperUpdate) {
        return await _reinstallConcord(tag);
      }
      await updateHelperClient.update(
        version: releaseVersionOfTag(tag),
        pid: pid,
      );
      return true;
    } catch (error) {
      commonPrint.log(
        'Rollback failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
      return false;
    }
  }

  @visibleForTesting
  Future<bool> reinstallConcord(String tag) => _reinstallConcord(tag);

  Future<bool> _reinstallConcord(String tag) async {
    final asset = selfUpdateAsset;
    if (asset == null) return false;
    final directory = join(await appPath.updateDirPath, 'rollback');
    await Directory(directory).create(recursive: true);
    dialogs.showBanner(currentAppLocalizations.updateDownloadStarted);
    String? verifiedSha256;
    final installer = await updateRequest.downloadVerifiedRelease(
      tag: tag,
      name: updateAssetName(tag, asset),
      directory: directory,
      timeout: const Duration(minutes: 10),
      onVerifiedSha256: (digest) => verifiedSha256 = digest,
    );
    final verified = verifiedSha256;
    if (verified == null || verified.isEmpty) {
      await safeDeletePath(directory);
      return false;
    }
    final outcome = await launchWindowsInstaller(
      installer,
      windowsUpdateArguments(pid, user: Platform.environment['USERNAME'] ?? ''),
      expectedSha256: verified,
    );
    if (outcome == VerifiedLaunchResult.notVerified) {
      await safeDeletePath(directory);
    }
    return outcome == VerifiedLaunchResult.launched;
  }

  /// Noted at the launch after an update, so one that was cancelled keeps the
  /// release there was to go back to.
  @visibleForTesting
  Future<void> noteReplacedRelease(String installed) async {
    final last = await preferences.getInstalledRelease();
    if (last == installed) return;
    await preferences.saveInstalledRelease(installed);
    if (last != null) await preferences.savePreviousRelease(last);
  }

  /// Clears what an earlier update left behind and reports a macOS install
  /// that could not finish after the app quit.
  Future<void> settleUpdateDownloads() async {
    if (system.isWindows && appPath.isConcord) {
      await noteReplacedRelease(
        installedVersionLabel(globalState.packageInfo.version),
      );
    }
    final failure = system.isMacOS
        ? await takeMacosInstallFailure(await macosInstallFailurePath)
        : null;
    if (macosAppUpdate case final macos? when !appPath.isConcord) {
      try {
        await dropRetainedAppBefore(
          rollbackFloor,
          await macosPreviousAppPath,
          macos.bundle,
        );
      } catch (error) {
        commonPrint.log(
          'Removing the kept app failed: ${compactError(error)}',
          logLevel: LogLevel.warning,
        );
      }
    }
    await clearUpdateDownloads();
    if (failure == null) return;
    commonPrint.log(
      'Update install failed: ${failure.reason}',
      logLevel: LogLevel.warning,
    );
    await showUpdateFailure(
      failure.tag,
      currentAppLocalizations.updateInstallFailed,
    );
  }

  @visibleForTesting
  @protected
  Future<void> showUpdateFailure(String tag, String message) async {
    final res = await dialogs.showMessage(
      title: currentAppLocalizations.updateFailed,
      message: TextSpan(text: message),
      confirmText: currentAppLocalizations.goDownload,
    );
    if (res == true) {
      _openReleasePage(tag);
    }
  }
}

/// The release About offers to roll back to, read again each time it opens.
@riverpod
Future<String?> rollbackRelease(Ref ref) {
  return ref.read(commonActionProvider.notifier).rollbackRelease();
}
