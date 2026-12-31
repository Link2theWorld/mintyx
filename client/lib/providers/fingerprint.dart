import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/browser_fingerprint.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/exposure_probe.dart';
import 'package:fl_clash/common/fingerprint_report.dart';
import 'package:fl_clash/common/host_diagnostics.dart';
import 'package:fl_clash/common/icu.dart';
import 'package:fl_clash/common/root_certificates.dart';
import 'package:fl_clash/common/service_probe.dart';
import 'package:fl_clash/common/system_identity.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:rust_api/rust_api.dart' as rust_api;
import 'package:url_launcher/url_launcher.dart';

import 'app.dart';
import 'config.dart';
import 'ip_quality.dart';
import 'outbound_ip.dart';
import 'state.dart';

part 'generated/fingerprint.g.dart';

const _browserTimeout = Duration(seconds: 45);

@Riverpod(keepAlive: true)
SystemIdentityHost? systemIdentityHost(Ref ref) =>
    systemIdentityHostOf(isMacOS: system.isMacOS, isWindows: system.isWindows);

@Riverpod(keepAlive: true)
HostDiagnosticsReader? hostDiagnosticsReader(Ref ref) {
  if (!system.isDesktop || Platform.environment.containsKey('FLUTTER_TEST')) {
    return null;
  }
  return const _RustHostDiagnosticsReader();
}

@Riverpod(keepAlive: true)
Icu? icu(Ref ref) => Icu.instance;

@Riverpod(keepAlive: true)
Future<bool> Function(Uri uri) browserLauncher(Ref ref) =>
    (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);

@Riverpod(keepAlive: true)
Dio exposureDirectDio(Ref ref) => directDio();

@Riverpod(keepAlive: true)
Dio exposureProxiedDio(Ref ref) => request.dio;

@riverpod
class SystemIdentityState extends _$SystemIdentityState {
  @override
  Future<SystemIdentity> build() async =>
      await ref.watch(systemIdentityHostProvider)?.read() ??
      const SystemIdentity();

  /// Keeps what is shown until the answer lands: this runs each time the
  /// person comes back from a settings page.
  Future<void> refresh() async {
    final host = ref.read(systemIdentityHostProvider);
    if (host == null) return;
    final next = await AsyncValue.guard(host.read);
    if (ref.mounted && (next.hasValue || !state.hasValue)) state = next;
  }

  Future<SystemChange> setTimeZone(String zone, {required String prompt}) =>
      _change((host) => host.setTimeZone(zone, prompt: prompt));

  Future<SystemChange> setLanguage(String tag) =>
      _change((host) => host.setLanguage(tag));

  Future<SystemChange> setBrowser(Browser browser) =>
      _change((host) => host.setBrowser(browser));

  Future<SystemChange> setComputerName(String name, {required String prompt}) =>
      _change((host) => host.setComputerName(name, prompt: prompt));

  Future<SystemChange> turnOffPersonalizedAds() =>
      _change((host) => host.turnOffPersonalizedAds());

  Future<SystemChange> removeRootCertificate(
    RootCertificate root, {
    required String prompt,
  }) => _change((host) => host.removeRootCertificate(root, prompt: prompt));

  Future<SystemChange> _change(
    Future<SystemChange> Function(SystemIdentityHost host) change,
  ) async {
    final host = ref.read(systemIdentityHostProvider);
    if (host == null || ref.read(safeModeProvider)) {
      return SystemChange.declined;
    }
    final link = ref.keepAlive();
    try {
      return await change(host);
    } finally {
      await refresh();
      link.close();
    }
  }
}

/// Null while disconnected or before the first answer.
@riverpod
IpInfo? fingerprintExitInfo(Ref ref) => ref.watch(isRunUpProvider)
    ? ref.watch(
        outboundIpProbeProvider.select(
          (state) => state.valueOf(routedOutbound),
        ),
      )
    : null;

@riverpod
Future<IpLocation?> ipLocation(Ref ref, String ip) async {
  final cancelToken = CancelToken();
  ref.onDispose(cancelToken.cancel);
  final location = await locateIp(
    ref.watch(exposureProxiedDioProvider),
    ip,
    cancelToken: cancelToken,
  );
  if (location != null && ref.mounted) ref.keepAlive();
  return location;
}

@riverpod
FingerprintExit? fingerprintExit(Ref ref) {
  final info = ref.watch(fingerprintExitInfoProvider);
  if (info == null) return null;
  return (
    info: info,
    quality: ref.watch(ipQualityProvider(info.ip)).value,
    location: ref.watch(ipLocationProvider(info.ip)).value,
  );
}

/// The persona the person picked, else what goes with the exit.
@riverpod
FingerprintExpectation? fingerprintExpectation(Ref ref) {
  final persona = ref.watch(
    appSettingProvider.select((state) => state.fingerprintPersona),
  );
  if (persona != null) {
    return FingerprintExpectation.ofPersona(
      persona,
      icu: ref.watch(icuProvider),
    );
  }
  final exit = ref.watch(fingerprintExitProvider);
  return exit == null
      ? null
      : FingerprintExpectation.of(exit, icu: ref.watch(icuProvider));
}

/// Empty until asked, and again once the traffic leaves elsewhere.
@Riverpod(keepAlive: true)
class ExposureCheck extends _$ExposureCheck {
  @override
  AsyncValue<Exposure?> build() {
    ref.watch(fingerprintExitInfoProvider);
    return const AsyncData(null);
  }

  Future<void> check() async {
    if (state.isLoading) return;
    final exit = ref.read(fingerprintExitInfoProvider);
    state = const AsyncLoading();
    final cancelToken = CancelToken();
    ref.onDispose(cancelToken.cancel);
    final next = await AsyncValue.guard<Exposure?>(
      () => probeExposure(
        direct: ref.read(exposureDirectDioProvider),
        proxied: ref.read(exposureProxiedDioProvider),
        cancelToken: cancelToken,
      ),
    );
    if (!cancelToken.isCancelled &&
        exit == ref.read(fingerprintExitInfoProvider)) {
      state = next;
    }
  }
}

enum BrowserCheckOutcome {
  answered,
  unanswered,

  /// Another check or another exit took over, so there is nothing to report.
  superseded,
}

@Riverpod(keepAlive: true)
class BrowserFingerprintCheck extends _$BrowserFingerprintCheck {
  BrowserCheck? _running;
  var _run = 0;

  @override
  AsyncValue<BrowserFingerprint?> build() {
    ref.watch(fingerprintExitInfoProvider);
    ref.onDispose(cancel);
    return const AsyncData(null);
  }

  Future<BrowserCheckOutcome> check(
    BrowserCheckTexts texts, {
    Duration timeout = _browserTimeout,
  }) async {
    cancel();
    final run = _run;
    state = const AsyncLoading();
    BrowserFingerprint? found;
    try {
      found = await _ask(texts, timeout, run);
    } finally {
      if (run == _run) {
        _running = null;
        state = AsyncData(found);
      }
    }
    return run != _run
        ? BrowserCheckOutcome.superseded
        : found == null
        ? BrowserCheckOutcome.unanswered
        : BrowserCheckOutcome.answered;
  }

  Future<BrowserFingerprint?> _ask(
    BrowserCheckTexts texts,
    Duration timeout,
    int run,
  ) async {
    final check = await BrowserCheck.start(texts);
    final timer = Timer(timeout, () => unawaited(check.close()));
    try {
      if (run != _run) return null;
      _running = check;
      return await ref.read(browserLauncherProvider)(check.address)
          ? await check.result
          : null;
    } finally {
      timer.cancel();
      unawaited(check.close());
    }
  }

  void cancel() {
    _run++;
    final running = _running;
    _running = null;
    if (running != null) unawaited(running.close());
  }
}

@riverpod
class HostDiagnosticsState extends _$HostDiagnosticsState {
  @override
  Future<HostDiagnostics?> build() async {
    final reader = ref.watch(hostDiagnosticsReaderProvider);
    if (reader == null) return null;
    try {
      return await reader.readDiagnostics();
    } on Object catch (error) {
      commonPrint.log(
        'Host diagnostics: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
      return null;
    }
  }

  Future<void> refresh() async {
    final reader = ref.read(hostDiagnosticsReaderProvider);
    if (reader == null) return;
    final next = await AsyncValue.guard<HostDiagnostics?>(
      reader.readDiagnostics,
    );
    if (ref.mounted && (next.hasValue || !state.hasValue)) state = next;
  }

  Future<List<String>> removeUserEnvVars(List<String> names) async {
    final reader = ref.read(hostDiagnosticsReaderProvider);
    if (reader == null || ref.read(safeModeProvider) || names.isEmpty) {
      return const [];
    }
    final link = ref.keepAlive();
    try {
      return await reader.removeUserEnvVars(names);
    } finally {
      await refresh();
      link.close();
    }
  }
}

@riverpod
String systemVersion(Ref ref) => Platform.operatingSystemVersion;

@riverpod
FingerprintReport fingerprintReport(Ref ref) {
  final browser = ref.watch(browserFingerprintCheckProvider).value;
  final resolver = browser?.resolver;
  return FingerprintReport.of(
    exit: ref.watch(fingerprintExitProvider),
    expectation: ref.watch(fingerprintExpectationProvider),
    identity: ref.watch(systemIdentityStateProvider).value,
    exposure: ref.watch(exposureCheckProvider).value,
    browser: browser,
    browserResolverCountry: resolver == null
        ? null
        : ref.watch(ipLocationProvider(resolver)).value?.countryCode,
    diagnostics: ref.watch(hostDiagnosticsStateProvider).value,
    myntraLocalPortOpen: !ref.watch(localPortClosedProvider),
    systemVersion: ref.watch(systemVersionProvider),
    isMacOS: system.isMacOS,
  );
}

class _RustHostDiagnosticsReader implements HostDiagnosticsReader {
  const _RustHostDiagnosticsReader();

  @override
  Future<HostDiagnostics> readDiagnostics() async {
    if (!rust_api.isRustLibInitialized) return const HostDiagnostics();
    final raw = await rust_api.readHostDiagnostics();
    return HostDiagnostics(
      hostsOverrides: [
        for (final entry in raw.hostsOverrides)
          HostOverride(domain: entry.domain, ip: entry.ip, line: entry.line),
      ],
      listeningPorts: [
        for (final port in raw.listeningPorts)
          ListeningPort(
            port: port.port,
            address: port.address,
            pid: port.pid,
            processName: port.processName,
            category: switch (port.category) {
              rust_api.ListeningPortCategory.proxyTunnel =>
                ListeningPortCategory.proxyTunnel,
              rust_api.ListeningPortCategory.debugAutomation =>
                ListeningPortCategory.debugAutomation,
              rust_api.ListeningPortCategory.remoteAccess =>
                ListeningPortCategory.remoteAccess,
            },
          ),
      ],
      envFlags: [
        for (final flag in raw.envFlags)
          EnvFlag(
            name: flag.name,
            scope: switch (flag.scope) {
              rust_api.EnvScope.user => EnvScope.user,
              rust_api.EnvScope.machine => EnvScope.machine,
              rust_api.EnvScope.process => EnvScope.process,
            },
            category: switch (flag.category) {
              rust_api.EnvFlagCategory.proxy => EnvFlagCategory.proxy,
              rust_api.EnvFlagCategory.tlsOverride =>
                EnvFlagCategory.tlsOverride,
              rust_api.EnvFlagCategory.aiRelay => EnvFlagCategory.aiRelay,
              rust_api.EnvFlagCategory.nodeElectron =>
                EnvFlagCategory.nodeElectron,
            },
            redactedPreview: flag.redactedPreview,
          ),
      ],
      chineseDnsServers: [
        for (final dns in raw.chineseDnsServers)
          AdapterDns(adapter: dns.adapter, servers: dns.servers),
      ],
      extraVirtualAdapters: raw.extraVirtualAdapters,
      ntp: switch (raw.ntp) {
        final ntp? => NtpStatus(
          serviceRunning: ntp.serviceRunning,
          syncType: ntp.syncType,
          server: ntp.server,
          isChineseNtp: ntp.isChineseNtp,
        ),
        null => null,
      },
      remoteAccess: switch (raw.remoteAccess) {
        final remote? => RemoteAccessStatus(
          isRemoteSession: remote.isRemoteSession,
          wtsProtocol: remote.wtsProtocol,
          rdpEnabled: remote.rdpEnabled,
          sshdRunning: remote.sshdRunning,
          screenSharing: remote.screenSharing,
          domainJoin: switch (remote.domainJoin) {
            rust_api.DomainJoinStatus.workgroup => DomainJoinStatus.workgroup,
            rust_api.DomainJoinStatus.activeDirectory =>
              DomainJoinStatus.activeDirectory,
            rust_api.DomainJoinStatus.entraId => DomainJoinStatus.entraId,
            rust_api.DomainJoinStatus.hybrid => DomainJoinStatus.hybrid,
            rust_api.DomainJoinStatus.unknown => DomainJoinStatus.unknown,
          },
        ),
        null => null,
      },
      security: switch (raw.security) {
        final sec? => WindowsSecurityPosture(
          secureBoot: sec.secureBoot,
          defenderRunning: sec.defenderRunning,
          defenderRtpEnabled: sec.defenderRtpEnabled,
          defenderTamperEnabled: sec.defenderTamperEnabled,
          defenderSigAgeDays: sec.defenderSigAgeDays,
          codeIntegrityEnabled: sec.codeIntegrityEnabled,
          testSigning: sec.testSigning,
          kernelDebug: sec.kernelDebug,
          hvciEnabled: sec.hvciEnabled,
          kmsHost: sec.kmsHost,
          isLocalKms: sec.isLocalKms,
          isGenuine: sec.isGenuine,
          developerMode: sec.developerMode,
          insiderRing: sec.insiderRing,
          bitlockerEnabled: sec.bitlockerEnabled,
          thirdPartyAv: [
            for (final av in sec.thirdPartyAv)
              SecuritySuite(name: av.name, isChinese: av.isChinese),
          ],
          injectedHooks: sec.injectedHooks,
          username: sec.username,
          isBuiltinAdmin: sec.isBuiltinAdmin,
          uacDisabled: sec.uacDisabled,
          hasCjkUsername: sec.hasCjkUsername,
        ),
        null => null,
      },
      hardware: switch (raw.hardware) {
        final hw? => WindowsHardwarePosture(
          vmIndicators: hw.vmIndicators,
          tpmPresent: hw.tpmPresent,
          tpmVersion: hw.tpmVersion,
          activeDisplays: hw.activeDisplays,
          hasVirtualDisplayOnly: hw.hasVirtualDisplayOnly,
          uptimeHours: hw.uptimeHours.toInt(),
          hasBattery: hw.hasBattery,
        ),
        null => null,
      },
      software: switch (raw.software) {
        final software? => [
          for (final item in software)
            HostSoftware(
              id: item.id,
              name: item.name,
              chineseName: item.chineseName,
              kind: SoftwareKind.values.byName(item.kind.name),
              path: item.path,
              isRunning: item.isRunning,
              isPhoneEdition: item.isPhoneEdition,
            ),
        ],
        null => null,
      },
    );
  }

  @override
  Future<SessionActivity> readSessionActivity() async {
    if (!rust_api.isRustLibInitialized) return const SessionActivity();
    final raw = await rust_api.readSessionActivity();
    return SessionActivity(
      idle: raw.idleMs == null
          ? null
          : Duration(milliseconds: raw.idleMs!.toInt()),
      uptime: raw.uptimeMs == null
          ? null
          : Duration(milliseconds: raw.uptimeMs!.toInt()),
      isScreenLocked: raw.isScreenLocked,
      isRemoteSession: raw.isRemoteSession,
      onBattery: raw.onBattery,
    );
  }

  @override
  Future<List<String>> removeUserEnvVars(List<String> names) async {
    if (!rust_api.isRustLibInitialized) return const [];
    return rust_api.removeUserEnvVars(names: names);
  }
}
