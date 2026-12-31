import 'package:fl_clash/common/host_diagnostics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'clock skew flags differences beyond 30 seconds in either direction',
    () {
      final now = DateTime.utc(2026, 12, 27, 12, 0, 0);

      expect(clockSkewOf(null, now), isNull);
      expect(
        clockSkewOf(now.subtract(const Duration(seconds: 60)), now),
        const Duration(seconds: 60),
      );
      expect(
        clockSkewOf(now.add(const Duration(seconds: 45)), now),
        const Duration(seconds: 45),
      );
      expect(isClockSkewed(null), isFalse);
      expect(isClockSkewed(const Duration(seconds: 30)), isFalse);
      expect(isClockSkewed(const Duration(seconds: 31)), isTrue);
    },
  );

  test('EnvFlag distinguishes high-risk TLS/AI overrides from proxy vars', () {
    const tlsZero = EnvFlag(
      name: 'node_tls_reject_unauthorized',
      scope: EnvScope.user,
      category: EnvFlagCategory.tlsOverride,
      redactedPreview: '0',
    );
    const tlsOne = EnvFlag(
      name: 'NODE_TLS_REJECT_UNAUTHORIZED',
      scope: EnvScope.user,
      category: EnvFlagCategory.tlsOverride,
      redactedPreview: '1',
    );
    const relay = EnvFlag(
      name: 'ANTHROPIC_BASE_URL',
      scope: EnvScope.process,
      category: EnvFlagCategory.aiRelay,
      redactedPreview: 'http://127.0.0.1:8080',
    );
    const proxy = EnvFlag(
      name: 'HTTPS_PROXY',
      scope: EnvScope.user,
      category: EnvFlagCategory.proxy,
      redactedPreview: 'http://127.0.0.1:7890',
    );

    expect(tlsZero.isHighRisk, isTrue);
    expect(tlsOne.isHighRisk, isFalse);
    expect(relay.isHighRisk, isTrue);
    expect(proxy.isHighRisk, isFalse);
  });

  test('HostDiagnostics filters deduplicated user-scoped proxy variables', () {
    const diagnostics = HostDiagnostics(
      envFlags: [
        EnvFlag(
          name: 'HTTP_PROXY',
          scope: EnvScope.user,
          category: EnvFlagCategory.proxy,
          redactedPreview: 'http://127.0.0.1:7890',
        ),
        EnvFlag(
          name: 'http_proxy',
          scope: EnvScope.user,
          category: EnvFlagCategory.proxy,
          redactedPreview: 'http://127.0.0.1:7890',
        ),
        EnvFlag(
          name: 'HTTPS_PROXY',
          scope: EnvScope.machine,
          category: EnvFlagCategory.proxy,
          redactedPreview: 'http://127.0.0.1:7890',
        ),
        EnvFlag(
          name: 'ANTHROPIC_BASE_URL',
          scope: EnvScope.user,
          category: EnvFlagCategory.aiRelay,
          redactedPreview: 'http://127.0.0.1:8080',
        ),
        EnvFlag(
          name: 'ALL_PROXY',
          scope: EnvScope.user,
          category: EnvFlagCategory.proxy,
          redactedPreview: 'socks5://127.0.0.1:7890',
        ),
      ],
    );

    expect(diagnostics.removableUserProxyVars, ['HTTP_PROXY', 'ALL_PROXY']);
    expect(diagnostics.hasWindowsNetwork, isFalse);
    expect(
      const HostDiagnostics(
        remoteAccess: RemoteAccessStatus(),
        software: [],
      ).hasWindowsNetwork,
      isFalse,
    );
  });

  test('NtpStatus parses displayServer and stopped/NoSync states', () {
    const normal = NtpStatus(
      serviceRunning: true,
      syncType: 'NTP',
      server: 'time.windows.com,0x9 time.nist.gov,0x8',
    );
    const noSync = NtpStatus(
      serviceRunning: true,
      syncType: 'NoSync',
      server: '  ',
    );
    const stopped = NtpStatus(serviceRunning: false, syncType: 'NTP');

    expect(normal.displayServer, 'time.windows.com');
    expect(normal.isStoppedOrNoSync, isFalse);
    expect(noSync.displayServer, isNull);
    expect(noSync.isStoppedOrNoSync, isTrue);
    expect(stopped.isStoppedOrNoSync, isTrue);
  });

  test('model value equality covers nested lists and posture fields', () {
    const a = HostDiagnostics(
      hostsOverrides: [
        HostOverride(domain: 'api.anthropic.com', ip: '127.0.0.1', line: 12),
      ],
      listeningPorts: [
        ListeningPort(
          port: 7890,
          address: '127.0.0.1',
          pid: 42,
          processName: 'clash.exe',
          category: ListeningPortCategory.proxyTunnel,
        ),
      ],
      chineseDnsServers: [
        AdapterDns(adapter: 'Wi-Fi', servers: ['114.114.114.114']),
      ],
      extraVirtualAdapters: ['Tailscale'],
      ntp: NtpStatus(
        serviceRunning: true,
        syncType: 'NTP',
        server: 'time.windows.com',
      ),
      remoteAccess: RemoteAccessStatus(
        domainJoin: DomainJoinStatus.entraId,
        screenSharing: true,
      ),
      security: WindowsSecurityPosture(
        secureBoot: true,
        defenderSigAgeDays: 15,
        thirdPartyAv: [SecuritySuite(name: '360Safe', isChinese: true)],
        injectedHooks: ['hook.dll'],
      ),
      hardware: WindowsHardwarePosture(
        vmIndicators: ['VMware'],
        tpmPresent: true,
        tpmVersion: 1,
        activeDisplays: 0,
        uptimeHours: 10,
        hasBattery: false,
      ),
      software: [
        HostSoftware(
          id: 'todesk',
          name: 'ToDesk',
          kind: SoftwareKind.remoteControl,
          isRunning: true,
        ),
      ],
    );
    const b = HostDiagnostics(
      hostsOverrides: [
        HostOverride(domain: 'api.anthropic.com', ip: '127.0.0.1', line: 12),
      ],
      listeningPorts: [
        ListeningPort(
          port: 7890,
          address: '127.0.0.1',
          pid: 42,
          processName: 'clash.exe',
          category: ListeningPortCategory.proxyTunnel,
        ),
      ],
      chineseDnsServers: [
        AdapterDns(adapter: 'Wi-Fi', servers: ['114.114.114.114']),
      ],
      extraVirtualAdapters: ['Tailscale'],
      ntp: NtpStatus(
        serviceRunning: true,
        syncType: 'NTP',
        server: 'time.windows.com',
      ),
      remoteAccess: RemoteAccessStatus(
        domainJoin: DomainJoinStatus.entraId,
        screenSharing: true,
      ),
      security: WindowsSecurityPosture(
        secureBoot: true,
        defenderSigAgeDays: 15,
        thirdPartyAv: [SecuritySuite(name: '360Safe', isChinese: true)],
        injectedHooks: ['hook.dll'],
      ),
      hardware: WindowsHardwarePosture(
        vmIndicators: ['VMware'],
        tpmPresent: true,
        tpmVersion: 1,
        activeDisplays: 0,
        uptimeHours: 10,
        hasBattery: false,
      ),
      software: [
        HostSoftware(
          id: 'todesk',
          name: 'ToDesk',
          kind: SoftwareKind.remoteControl,
          isRunning: true,
        ),
      ],
    );

    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a.hasWindowsNetwork, isTrue);
    expect(a.remoteAccess!.isDomainJoined, isTrue);
    expect(a.security!.hasStaleDefenderSignatures, isTrue);
    expect(a.hardware!.isTpmMissingOrOld, isTrue);
    expect(a.hardware!.hasVirtualOrNoDisplay, isTrue);
    expect(
      const SessionActivity(
        idle: Duration(minutes: 5),
        uptime: Duration(hours: 2),
        isScreenLocked: true,
        isRemoteSession: true,
        onBattery: true,
      ),
      const SessionActivity(
        idle: Duration(minutes: 5),
        uptime: Duration(hours: 2),
        isScreenLocked: true,
        isRemoteSession: true,
        onBattery: true,
      ),
    );
  });
}
