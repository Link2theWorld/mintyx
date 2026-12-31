import 'package:fl_clash/common/fingerprint_marks.dart';
import 'package:fl_clash/common/fingerprint_report.dart';
import 'package:fl_clash/common/host_diagnostics.dart';
import 'package:fl_clash/common/icu.dart';
import 'package:fl_clash/common/root_certificates.dart';
import 'package:fl_clash/common/string.dart';
import 'package:fl_clash/common/system_identity.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/attacks_regions.dart';

const _hiddenAddress = '*****';

String countryNameOf(AppLocalizations l, String code) =>
    attackRegionName(code, l.localeName) ?? code;

String languageNameOf(AppLocalizations l, Icu? icu, String tag) =>
    icu?.displayNameOf(tag, inLanguage: l.localeName) ?? tag;

String cityNameOf(AppLocalizations l, Icu? icu, String zone) =>
    icu?.cityOf(zone, inLanguage: l.localeName) ??
    zone.split('/').last.replaceAll('_', ' ');

/// What a tile has room for: a country, shown as its flag, or a few words.
typedef FingerprintFace = ({String? country, String? text});

extension FingerprintPersonaLabel on FingerprintPersona {
  String label(AppLocalizations l) => switch (this) {
    FingerprintPersona.usEast => l.fingerprintPersonaUsEast,
    FingerprintPersona.usWest => l.fingerprintPersonaUsWest,
    FingerprintPersona.usDesigner => l.fingerprintPersonaUsDesigner,
    FingerprintPersona.tokyo => l.fingerprintPersonaTokyo,
    FingerprintPersona.seoul => l.fingerprintPersonaSeoul,
    FingerprintPersona.singapore => l.fingerprintPersonaSingapore,
    FingerprintPersona.beijing => l.fingerprintPersonaBeijing,
  };

  String get portrait => 'assets/images/personas/$name.webp';
}

/// Whether a node's name says it leaves from [code]; nothing else does.
bool namesCountry(String name, String code) {
  final lower = name.toLowerCase();
  return name.contains(code.countryFlagEmoji) ||
      AppLocalizations.supportedLocales.any(
        (locale) => switch (attackRegionName(code, locale.languageCode)) {
          final country? => lower.contains(country.toLowerCase()),
          null => false,
        },
      );
}

extension FingerprintGroupLabel on FingerprintGroup {
  String label(AppLocalizations l) => switch (this) {
    FingerprintGroup.exit => l.fingerprintGroupExit,
    FingerprintGroup.exposure => l.fingerprintGroupExposure,
    FingerprintGroup.system => l.fingerprintGroupSystem,
    FingerprintGroup.privacy => l.fingerprintGroupPrivacy,
    FingerprintGroup.software => l.fingerprintGroupSoftware,
    FingerprintGroup.network => l.fingerprintGroupNetwork,
    FingerprintGroup.security => l.fingerprintGroupSecurity,
    FingerprintGroup.browser => l.fingerprintGroupBrowser,
  };
}

extension FingerprintCheckLabel on FingerprintCheck {
  String label(AppLocalizations l) => switch (this) {
    FingerprintCheck.exitAddress ||
    FingerprintCheck.browserAddress => l.fingerprintAddress,
    FingerprintCheck.exitCountry => l.fingerprintCountry,
    FingerprintCheck.exitOperator => l.fingerprintOperator,
    FingerprintCheck.exitType => l.fingerprintIpType,
    FingerprintCheck.exitReputation => l.fingerprintReputation,
    FingerprintCheck.directV4 => l.fingerprintDirectV4,
    FingerprintCheck.directV6 => l.fingerprintDirectV6,
    FingerprintCheck.resolver ||
    FingerprintCheck.browserResolver => l.fingerprintResolver,
    FingerprintCheck.timeZone ||
    FingerprintCheck.browserTimeZone => l.fingerprintTimeZone,
    FingerprintCheck.language || FingerprintCheck.browserLanguage => l.language,
    FingerprintCheck.region => l.fingerprintRegion,
    FingerprintCheck.browser => l.fingerprintDefaultBrowser,
    FingerprintCheck.systemVersion => l.fingerprintSystemVersion,
    FingerprintCheck.salesCountry => l.fingerprintSalesCountry,
    FingerprintCheck.location => l.fingerprintLocation,
    FingerprintCheck.computerName => l.fingerprintComputerName,
    FingerprintCheck.inputMethod => l.fingerprintInputMethod,
    FingerprintCheck.adTracking => l.fingerprintAdTracking,
    FingerprintCheck.rootCertificates => l.fingerprintRoots,
    FingerprintCheck.software => l.fingerprintSoftware,
    FingerprintCheck.hostsFile => l.fingerprintHostsFile,
    FingerprintCheck.listeningPorts => l.fingerprintListeningPorts,
    FingerprintCheck.proxyEnv => l.fingerprintProxyEnv,
    FingerprintCheck.adapterDns => l.fingerprintAdapterDns,
    FingerprintCheck.ntp => l.fingerprintNtp,
    FingerprintCheck.remoteAccess => l.fingerprintRemoteAccess,
    FingerprintCheck.windowsSecurity => l.fingerprintWindowsSecurity,
    FingerprintCheck.windowsLicense => l.fingerprintWindowsLicense,
    FingerprintCheck.windowsDevInsider => l.fingerprintWindowsDevInsider,
    FingerprintCheck.securitySoftware => l.fingerprintSecuritySoftware,
    FingerprintCheck.accountSession => l.fingerprintAccountSession,
    FingerprintCheck.hardwareProfile => l.fingerprintHardwareProfile,
    FingerprintCheck.browserInterface => l.fingerprintInterfaceLanguage,
    FingerprintCheck.webRtc => l.fingerprintWebRtc,
    FingerprintCheck.userAgent => l.fingerprintUserAgent,
    FingerprintCheck.automation => l.fingerprintAutomation,
    FingerprintCheck.gpu => l.fingerprintGpu,
    FingerprintCheck.screen => l.fingerprintScreen,
    FingerprintCheck.hardware => l.fingerprintHardware,
    FingerprintCheck.canvas => l.fingerprintCanvas,
    FingerprintCheck.audio => l.fingerprintAudio,
    FingerprintCheck.fonts => l.fingerprintFonts,
  };

  Glyph get glyph => switch (this) {
    FingerprintCheck.exitAddress ||
    FingerprintCheck.exitCountry => AppGlyphs.locate,
    FingerprintCheck.exitOperator => AppGlyphs.nodeGroup,
    FingerprintCheck.exitType => AppGlyphs.layers,
    FingerprintCheck.exitReputation => AppGlyphs.verified,
    FingerprintCheck.directV4 => AppGlyphs.bolt,
    FingerprintCheck.directV6 => AppGlyphs.split,
    FingerprintCheck.resolver ||
    FingerprintCheck.browserResolver => AppGlyphs.dns,
    FingerprintCheck.timeZone ||
    FingerprintCheck.browserTimeZone => AppGlyphs.clock,
    FingerprintCheck.language ||
    FingerprintCheck.browserLanguage => AppGlyphs.language,
    FingerprintCheck.region => AppGlyphs.locate,
    FingerprintCheck.browser || FingerprintCheck.userAgent => AppGlyphs.target,
    FingerprintCheck.systemVersion => AppGlyphs.settings,
    FingerprintCheck.salesCountry => AppGlyphs.devices,
    FingerprintCheck.location => AppGlyphs.locate,
    FingerprintCheck.computerName => AppGlyphs.account,
    FingerprintCheck.inputMethod => AppGlyphs.keyboard,
    FingerprintCheck.adTracking => AppGlyphs.eye,
    FingerprintCheck.rootCertificates => AppGlyphs.certificate,
    FingerprintCheck.software => AppGlyphs.appsList,
    FingerprintCheck.hostsFile => AppGlyphs.profiles,
    FingerprintCheck.listeningPorts => AppGlyphs.connections,
    FingerprintCheck.proxyEnv => AppGlyphs.terminal,
    FingerprintCheck.adapterDns => AppGlyphs.routeGraph,
    FingerprintCheck.ntp => AppGlyphs.autoCheckUpdate,
    FingerprintCheck.remoteAccess => AppGlyphs.openExternal,
    FingerprintCheck.windowsSecurity => AppGlyphs.lock,
    FingerprintCheck.windowsLicense => AppGlyphs.key,
    FingerprintCheck.windowsDevInsider => AppGlyphs.code,
    FingerprintCheck.securitySoftware => AppGlyphs.puzzle,
    FingerprintCheck.accountSession => AppGlyphs.account,
    FingerprintCheck.hardwareProfile => AppGlyphs.cpu,
    FingerprintCheck.browserInterface => AppGlyphs.appsList,
    FingerprintCheck.browserAddress => AppGlyphs.eye,
    FingerprintCheck.webRtc => AppGlyphs.camera,
    FingerprintCheck.automation => AppGlyphs.wrench,
    FingerprintCheck.gpu => AppGlyphs.memory,
    FingerprintCheck.screen => AppGlyphs.devices,
    FingerprintCheck.hardware => AppGlyphs.cpu,
    FingerprintCheck.canvas => AppGlyphs.paintbrush,
    FingerprintCheck.audio => AppGlyphs.status,
    FingerprintCheck.fonts => AppGlyphs.font,
  };

  bool get _namesPerson => switch (this) {
    FingerprintCheck.exitAddress ||
    FingerprintCheck.directV4 ||
    FingerprintCheck.directV6 ||
    FingerprintCheck.resolver ||
    FingerprintCheck.browserAddress ||
    FingerprintCheck.webRtc ||
    FingerprintCheck.computerName ||
    FingerprintCheck.rootCertificates ||
    FingerprintCheck.browserResolver => true,
    _ => false,
  };
}

extension SoftwareKindLabel on SoftwareKind {
  String label(AppLocalizations l) => switch (this) {
    SoftwareKind.emulator => l.fingerprintSoftwareEmulator,
    SoftwareKind.multiAccount => l.fingerprintSoftwareMultiAccount,
    SoftwareKind.cloneTool => l.fingerprintSoftwareCloneTool,
    SoftwareKind.macro => l.fingerprintSoftwareMacro,
    SoftwareKind.cheat => l.fingerprintSoftwareCheat,
    SoftwareKind.remoteControl => l.fingerprintSoftwareRemoteControl,
    SoftwareKind.virtualMachine => l.fingerprintSoftwareVirtualMachine,
    SoftwareKind.proxy => l.fingerprintSoftwareProxy,
    SoftwareKind.privateNetwork => l.fingerprintSoftwarePrivateNetwork,
    SoftwareKind.gameBooster => l.fingerprintSoftwareGameBooster,
    SoftwareKind.workplaceAccess => l.fingerprintSoftwareWorkplaceAccess,
    SoftwareKind.packetCapture => l.fingerprintSoftwarePacketCapture,
    SoftwareKind.devTool => l.fingerprintSoftwareDevTool,
  };

  String tip(AppLocalizations l) => switch (this) {
    SoftwareKind.emulator => l.fingerprintSoftwareEmulatorTip,
    SoftwareKind.multiAccount => l.fingerprintSoftwareMultiAccountTip,
    SoftwareKind.cloneTool => l.fingerprintSoftwareCloneToolTip,
    SoftwareKind.macro => l.fingerprintSoftwareMacroTip,
    SoftwareKind.cheat => l.fingerprintSoftwareCheatTip,
    SoftwareKind.remoteControl => l.fingerprintSoftwareRemoteControlTip,
    SoftwareKind.virtualMachine => l.fingerprintSoftwareVirtualMachineTip,
    SoftwareKind.proxy => l.fingerprintSoftwareProxyTip,
    SoftwareKind.privateNetwork => l.fingerprintSoftwarePrivateNetworkTip,
    SoftwareKind.gameBooster => l.fingerprintSoftwareGameBoosterTip,
    SoftwareKind.workplaceAccess => l.fingerprintSoftwareWorkplaceAccessTip,
    SoftwareKind.packetCapture => l.fingerprintSoftwarePacketCaptureTip,
    SoftwareKind.devTool => l.fingerprintSoftwareDevToolTip,
  };

  Glyph get glyph => switch (this) {
    SoftwareKind.emulator => AppGlyphs.devices,
    SoftwareKind.multiAccount => AppGlyphs.account,
    SoftwareKind.cloneTool => AppGlyphs.layers,
    SoftwareKind.macro => AppGlyphs.target,
    SoftwareKind.cheat => AppGlyphs.wrench,
    SoftwareKind.remoteControl => AppGlyphs.openExternal,
    SoftwareKind.virtualMachine => AppGlyphs.memory,
    SoftwareKind.proxy => AppGlyphs.routeGraph,
    SoftwareKind.privateNetwork => AppGlyphs.nodeGroup,
    SoftwareKind.gameBooster => AppGlyphs.bolt,
    SoftwareKind.workplaceAccess => AppGlyphs.key,
    SoftwareKind.packetCapture => AppGlyphs.eye,
    SoftwareKind.devTool => AppGlyphs.code,
  };
}

extension HostSoftwareLabel on HostSoftware {
  String label(AppLocalizations l) =>
      l.localeName.startsWith('zh') ? chineseName ?? name : name;

  /// What there is to say about it next to its icon and its name.
  String detail(AppLocalizations l) => isPhoneEdition
      ? l.fingerprintSoftwarePhone
      : isRunning
      ? l.fingerprintSoftwareRunning
      : kind.label(l);

  String tip(AppLocalizations l) => [
    if (kind == SoftwareKind.remoteControl && !isRunning)
      l.fingerprintSoftwareRemoteControlIdleTip
    else
      kind.tip(l),
    if (isPhoneEdition) l.fingerprintSoftwarePhoneTip,
    if (kind != SoftwareKind.devTool) l.fingerprintSoftwareScopeTip,
  ].join('\n\n');
}

/// Writes out the items of a report in the app's language.
class FingerprintWording {
  const FingerprintWording(
    this.l, {
    required this.hideAddresses,
    this.icu,
    this.expectation,
    this.exitCountry,
  });

  static const _hashLength = 8;

  final AppLocalizations l;
  final bool hideAddresses;
  final Icu? icu;
  final FingerprintExpectation? expectation;
  final String? exitCountry;

  /// The whole of it.
  String valueOf(FingerprintItem item) {
    final FingerprintItem(:check, :verdict, :value, :software) = item;
    if (software != null) {
      return {software.kind.label(l), software.detail(l)}.join(' · ');
    }
    if (value == null) return _absent(check, verdict);
    if (hideAddresses && check._namesPerson) return _hiddenAddress;
    return switch (check) {
      FingerprintCheck.exitCountry => switch (value.split(' · ')) {
        [final country, final zone] =>
          '${countryNameOf(l, country)} · ${cityNameOf(l, icu, zone)}',
        _ => countryNameOf(l, value),
      },
      FingerprintCheck.exitType => _ipType(value),
      FingerprintCheck.timeZone || FingerprintCheck.browserTimeZone =>
        '${cityNameOf(l, icu, value)} ($value)',
      FingerprintCheck.language ||
      FingerprintCheck.browserLanguage ||
      FingerprintCheck.browserInterface ||
      FingerprintCheck.region =>
        value.split(', ').map((tag) => languageNameOf(l, icu, tag)).join(', '),
      FingerprintCheck.salesCountry => countryNameOf(l, value),
      FingerprintCheck.ntp => _mapLines(value, _formatNtpLine),
      FingerprintCheck.remoteAccess => _mapLines(value, _formatRemoteLine),
      FingerprintCheck.windowsSecurity => _mapLines(value, _formatSecurityLine),
      FingerprintCheck.windowsLicense => _mapLines(value, _formatLicenseLine),
      FingerprintCheck.windowsDevInsider => _mapLines(value, _formatDevLine),
      FingerprintCheck.accountSession => _mapLines(value, _formatAccountLine),
      FingerprintCheck.hardwareProfile => _mapLines(value, _formatHardwareLine),
      _ => value,
    };
  }

  String _mapLines(String raw, String Function(String line) format) =>
      raw.split('\n').map(format).join('\n');

  String _formatNtpLine(String line) {
    if (line.startsWith('skew:')) {
      final seconds = int.tryParse(line.substring(5)) ?? 0;
      return l.fingerprintClockSkew(seconds);
    }
    return line;
  }

  String _formatRemoteLine(String line) => switch (line) {
    'remote_session' => l.fingerprintRemoteSession,
    'screen_sharing' => l.fingerprintScreenSharing,
    _ => line,
  };

  String _formatSecurityLine(String line) {
    if (line.startsWith('defender_sig_stale:')) {
      final days = int.tryParse(line.substring(19)) ?? 0;
      return l.fingerprintDefenderSigStale(days);
    }
    return switch (line) {
      'test_signing' => l.fingerprintTestSigning,
      'kernel_debug' => l.fingerprintKernelDebug,
      'code_integrity_off' => l.fingerprintCodeIntegrityOff,
      'secure_boot_off' => l.fingerprintSecureBootOff,
      'defender_off' => l.fingerprintDefenderOff,
      'defender_rtp_off' => l.fingerprintDefenderRtpOff,
      'defender_tamper_off' => l.fingerprintDefenderTamperOff,
      _ => line,
    };
  }

  String _formatLicenseLine(String line) {
    if (line.startsWith('kms:')) {
      return '${l.fingerprintKmsDetected} (${line.substring(4)})';
    }
    return line == 'unactivated' ? l.fingerprintWindowsUnactivated : line;
  }

  String _formatDevLine(String line) {
    if (line.startsWith('insider:')) {
      return '${l.fingerprintInsider} (${line.substring(8)})';
    }
    return line == 'dev_mode' ? l.fingerprintDevMode : line;
  }

  String _formatAccountLine(String line) {
    if (line.startsWith('user:')) {
      return hideAddresses ? _hiddenAddress : line.substring(5);
    }
    return switch (line) {
      'builtin_admin' => l.fingerprintBuiltinAdmin,
      'uac_disabled' => l.fingerprintUacDisabled,
      _ => line,
    };
  }

  String _formatHardwareLine(String line) {
    if (line.startsWith('vm:')) {
      return '${l.fingerprintVmDetected}: ${line.substring(3)}';
    }
    if (line.startsWith('uptime:')) {
      final hours = int.tryParse(line.substring(7)) ?? 0;
      return l.fingerprintUptimeHours(hours);
    }
    return switch (line) {
      'tpm_missing' => l.fingerprintTpmMissing,
      'virtual_display' => l.fingerprintVirtualDisplay,
      'power:battery' => l.fingerprintPowerBattery,
      'power:ac' => l.fingerprintPowerAc,
      _ => line,
    };
  }

  FingerprintFace faceOf(FingerprintItem item) {
    final FingerprintItem(:check, :fit, :value) = item;
    if (value == null) return (country: null, text: valueOf(item));
    final good = fit == CheckVerdict.good;
    return switch (check) {
      FingerprintCheck.exitCountry => switch (value.split(' · ')) {
        // The right country, at another of its clocks.
        [final country, final zone]
            when fit == CheckVerdict.notice &&
                country == expectation?.countryCode =>
          (country: null, text: cityNameOf(l, icu, zone)),
        final parts => _country(parts.first),
      },
      FingerprintCheck.timeZone || FingerprintCheck.browserTimeZone => (
        country: null,
        text: cityNameOf(l, icu, value),
      ),
      FingerprintCheck.language ||
      FingerprintCheck.browserLanguage ||
      FingerprintCheck.browserInterface => _language(
        value.split(',').first,
        against: fit == CheckVerdict.notice ? expectation?.language : null,
      ),
      FingerprintCheck.region => switch (splitLanguageTag(value).region) {
        final region? => _country(region),
        null => (country: null, text: valueOf(item)),
      },
      FingerprintCheck.resolver ||
      FingerprintCheck.browserResolver => switch (value.split(' · ')) {
        [_, final country] => _country(country),
        _ => (country: null, text: valueOf(item)),
      },
      FingerprintCheck.browserAddress when good && exitCountry != null =>
        _country(exitCountry!),
      FingerprintCheck.directV4 || FingerprintCheck.directV6 when good => (
        country: null,
        text: l.fingerprintNotExposed,
      ),
      FingerprintCheck.salesCountry => (
        country: value,
        text: item.marks.isEmpty ? null : l.fingerprintChineseModel,
      ),
      FingerprintCheck.inputMethod => (
        country: null,
        text: value.split('\n').first,
      ),
      FingerprintCheck.rootCertificates => (
        country: fit == CheckVerdict.risk ? null : item.country,
        text: fit == CheckVerdict.risk
            ? l.fingerprintRootChannel
            : l.fingerprintRootsAdded(value.split('\n').length),
      ),
      FingerprintCheck.hostsFile => (
        country: null,
        text: value.split('\n').first.split(' → ').first,
      ),
      FingerprintCheck.listeningPorts ||
      FingerprintCheck.adapterDns ||
      FingerprintCheck.securitySoftware => (
        country: null,
        text: value.split('\n').first,
      ),
      FingerprintCheck.proxyEnv => (
        country: null,
        text: value.split('\n').first.split(' ').first,
      ),
      FingerprintCheck.ntp => (
        country: null,
        text: _formatNtpLine(value.split('\n').first),
      ),
      FingerprintCheck.remoteAccess => (
        country: null,
        text: _formatRemoteLine(value.split('\n').first),
      ),
      FingerprintCheck.windowsSecurity => (
        country: null,
        text: _formatSecurityLine(value.split('\n').first),
      ),
      FingerprintCheck.windowsLicense => (
        country: null,
        text: value.split('\n').first.startsWith('kms:')
            ? l.fingerprintKmsDetected
            : _formatLicenseLine(value.split('\n').first),
      ),
      FingerprintCheck.windowsDevInsider => (
        country: null,
        text: value.split('\n').first.startsWith('insider:')
            ? l.fingerprintInsider
            : _formatDevLine(value.split('\n').first),
      ),
      FingerprintCheck.accountSession => (
        country: null,
        text: _formatAccountLine(value.split('\n').first),
      ),
      FingerprintCheck.hardwareProfile => (
        country: null,
        text: good
            ? l.fingerprintClean
            : value.split('\n').first.startsWith('vm:')
            ? l.fingerprintVmDetected
            : _formatHardwareLine(value.split('\n').first),
      ),
      FingerprintCheck.userAgent => (
        country: null,
        text: value.split(' · ').first,
      ),
      FingerprintCheck.gpu => (country: null, text: describeGpu(value)),
      FingerprintCheck.screen => (country: null, text: value.split(' ').first),
      FingerprintCheck.canvas || FingerprintCheck.audio => (
        country: null,
        text: value.length > _hashLength
            ? value.substring(0, _hashLength)
            : value,
      ),
      _ => (country: null, text: valueOf(item)),
    };
  }

  /// What would fit the exit, for an item that does not.
  FingerprintFace? targetOf(FingerprintItem item) {
    if (item.fit != CheckVerdict.notice) return null;
    final zone = expectation?.suggestedTimeZone;
    final city = zone == null
        ? null
        : (country: null, text: cityNameOf(l, icu, zone));
    return switch (item.check) {
      FingerprintCheck.exitCountry =>
        faceOf(item).country == null
            ? city
            : _country(expectation!.countryCode),
      FingerprintCheck.timeZone || FingerprintCheck.browserTimeZone => city,
      FingerprintCheck.language ||
      FingerprintCheck.browserLanguage ||
      FingerprintCheck.browserInterface => switch (expectation?.language) {
        final tag? => _language(tag, against: item.value?.split(',').first),
        null => null,
      },
      FingerprintCheck.region => switch (expectation?.countryCode) {
        final code? => _country(code),
        null => null,
      },
      _ => null,
    };
  }

  FingerprintFace _country(String code) => (country: code, text: null);

  /// Next to what it should be, only the part that differs has room.
  FingerprintFace _language(String tag, {String? against}) {
    final (:language, script: _, :region) = splitLanguageTag(tag);
    final other = against == null ? null : splitLanguageTag(against).region;
    final byFlag = region != null && other != null && region != other;
    return (
      country: against == null || byFlag ? region : null,
      text: byFlag ? null : languageNameOf(l, icu, language),
    );
  }

  String _absent(FingerprintCheck check, CheckVerdict verdict) =>
      switch (check) {
        FingerprintCheck.exitReputation => switch (verdict) {
          CheckVerdict.good => l.fingerprintReputationClean,
          CheckVerdict.notice => l.fingerprintReputationProxy,
          CheckVerdict.risk => l.fingerprintReputationAbuse,
          CheckVerdict.neutral => l.fingerprintUnknown,
        },
        FingerprintCheck.directV4 ||
        FingerprintCheck.directV6 ||
        FingerprintCheck.webRtc when verdict == CheckVerdict.good =>
          l.fingerprintNotExposed,
        FingerprintCheck.automation =>
          verdict == CheckVerdict.risk
              ? l.fingerprintFound
              : l.fingerprintNotFound,
        FingerprintCheck.location || FingerprintCheck.adTracking =>
          verdict == CheckVerdict.good ? l.disabled : l.enabled,
        FingerprintCheck.inputMethod ||
        FingerprintCheck.software ||
        FingerprintCheck.rootCertificates => l.fingerprintNotFound,
        FingerprintCheck.hostsFile ||
        FingerprintCheck.proxyEnv ||
        FingerprintCheck.adapterDns ||
        FingerprintCheck.remoteAccess ||
        FingerprintCheck.windowsSecurity ||
        FingerprintCheck.windowsLicense ||
        FingerprintCheck.windowsDevInsider ||
        FingerprintCheck.securitySoftware ||
        FingerprintCheck.accountSession ||
        FingerprintCheck.hardwareProfile when verdict == CheckVerdict.good =>
          l.fingerprintClean,
        FingerprintCheck.listeningPorts => switch (verdict) {
          CheckVerdict.good => l.fingerprintClean,
          CheckVerdict.risk => l.fingerprintLocalPortOpen,
          _ => l.fingerprintUnknown,
        },
        FingerprintCheck.ntp => switch (verdict) {
          CheckVerdict.good => l.fingerprintClean,
          CheckVerdict.notice => l.fingerprintNtpOff,
          _ => l.fingerprintUnknown,
        },
        _ => l.fingerprintUnknown,
      };

  String _ipType(String name) => switch (IpType.values.byName(name)) {
    IpType.residential => l.ipTypeResidential,
    IpType.mobile => l.ipTypeMobile,
    IpType.business => l.ipTypeBusiness,
    IpType.hosting => l.ipTypeHosting,
  };

  /// Why an item is marked; null for one that is fine.
  String? tipOf(FingerprintItem item) {
    final tips = [
      ?item.software?.tip(l),
      ?_misfitTip(item),
      for (final mark in item.marks)
        ?switch (mark) {
          FingerprintMark.china => switch (item.check) {
            FingerprintCheck.salesCountry => l.fingerprintChineseModelTip,
            FingerprintCheck.browser ||
            FingerprintCheck.userAgent => l.fingerprintChineseBrowserTip,
            FingerprintCheck.language => l.fingerprintChineseLanguageTip,
            FingerprintCheck.inputMethod => l.fingerprintChineseInputTip,
            FingerprintCheck.ntp => l.fingerprintNtpChinaTip,
            FingerprintCheck.adapterDns =>
              item.fit == CheckVerdict.notice
                  ? null
                  : l.fingerprintAdapterDnsTip,
            FingerprintCheck.securitySoftware =>
              item.fit == CheckVerdict.notice || item.fit == CheckVerdict.risk
                  ? null
                  : l.fingerprintSecuritySoftwareTip,
            FingerprintCheck.accountSession =>
              item.fit == CheckVerdict.notice
                  ? null
                  : l.fingerprintAccountSessionTip,
            _ => l.fingerprintChinaTip,
          },
          FingerprintMark.outdated => l.fingerprintOutdatedTip,
          FingerprintMark.altered => l.fingerprintAlteredTip,
          FingerprintMark.named => l.fingerprintComputerNameTip,
          FingerprintMark.online => l.fingerprintOnlineInputTip,
          FingerprintMark.intercepting => l.fingerprintRootChannelTip,
          FingerprintMark.intercepted => l.fingerprintRootBrowserTip,
          FingerprintMark.vouching => l.fingerprintRootWebTip,
          FingerprintMark.visited => l.fingerprintRootOtherTip,
        },
      if (item.check == FingerprintCheck.browserLanguage &&
          item.verdict == CheckVerdict.notice)
        l.fingerprintBrowserLanguageTip,
      if (item.check == FingerprintCheck.browserInterface &&
          item.verdict == CheckVerdict.notice)
        l.fingerprintInterfaceLanguageTip,
    ];
    return tips.isEmpty ? null : tips.join('\n');
  }

  /// Whose a certificate is, from where, and until when.
  String rootFactsOf(RootCertificate root) => [
    ?switch (root.maker) {
      RootMaker.adBlocker => l.fingerprintRootAdBlocker,
      RootMaker.developer => l.fingerprintRootDeveloper,
      RootMaker.antivirus => l.fingerprintRootAntivirus,
      RootMaker.workplace => l.fingerprintRootWorkplace,
      null => root.organization,
    },
    if (root.home case final home?) countryNameOf(l, home),
    if (root.until case final until?)
      l.fingerprintRootUntil(until.toIso8601String().split('T').first),
  ].join(' · ');

  String rootTipOf(RootCertificate root) {
    if (isAcademicChannelRoot(root)) return l.fingerprintRootChannelTip;
    final expected = expectation;
    return [
      if (expected != null)
        switch ((root.home, expected.rootVerdict(root))) {
          (final home?, CheckVerdict.good) => l.fingerprintRootLocalTip(
            countryNameOf(l, home),
          ),
          (final home?, _) => _foreignRootTip(home, expected),
          _ => l.fingerprintRootUnplacedTip,
        },
      root.isForWeb ? l.fingerprintRootWebTip : l.fingerprintRootOtherTip,
    ].join('\n\n');
  }

  String _foreignRootTip(String home, FingerprintExpectation expected) =>
      l.fingerprintRootForeignTip(
        countryNameOf(l, home),
        countryNameOf(l, expected.countryCode),
      );

  String? _misfitTip(FingerprintItem item) {
    if (item.fit != CheckVerdict.notice && item.fit != CheckVerdict.risk) {
      return null;
    }
    return switch (item.check) {
      FingerprintCheck.timeZone || FingerprintCheck.browserTimeZone =>
        switch (expectation?.suggestedTimeZone) {
          final zone? => l.fingerprintTimeZoneTip(cityNameOf(l, icu, zone)),
          null => null,
        },
      FingerprintCheck.language ||
      FingerprintCheck.browserLanguage ||
      FingerprintCheck.browserInterface => switch (expectation?.language) {
        final tag? => l.fingerprintLanguageTip(languageNameOf(l, icu, tag)),
        null => null,
      },
      FingerprintCheck.region => l.fingerprintRegionTip,
      FingerprintCheck.location => l.fingerprintLocationTip,
      FingerprintCheck.adTracking => l.fingerprintAdTrackingTip,
      FingerprintCheck.rootCertificates => switch ((
        item.country,
        expectation,
      )) {
        (final home?, final expected?) when item.fit == CheckVerdict.notice =>
          _foreignRootTip(home, expected),
        _ => null,
      },
      FingerprintCheck.exitCountry => l.fingerprintExitTip,
      FingerprintCheck.exitType => l.fingerprintHostingTip,
      FingerprintCheck.exitReputation => l.fingerprintReputationTip,
      FingerprintCheck.directV4 ||
      FingerprintCheck.directV6 => l.fingerprintDirectTip,
      FingerprintCheck.resolver ||
      FingerprintCheck.browserResolver => l.fingerprintResolverTip,
      FingerprintCheck.browserAddress => l.fingerprintBrowserAddressTip,
      FingerprintCheck.webRtc => l.fingerprintWebRtcTip,
      FingerprintCheck.userAgent => l.fingerprintUserAgentTip,
      FingerprintCheck.automation => l.fingerprintAutomationTip,
      FingerprintCheck.hostsFile => l.fingerprintHostsTip,
      FingerprintCheck.listeningPorts => l.fingerprintListeningPortsTip,
      FingerprintCheck.proxyEnv => l.fingerprintProxyEnvTip,
      FingerprintCheck.adapterDns => l.fingerprintAdapterDnsTip,
      FingerprintCheck.ntp => l.fingerprintNtpOffTip,
      FingerprintCheck.remoteAccess =>
        item.fit == CheckVerdict.risk
            ? l.fingerprintRemoteSessionTip
            : l.fingerprintRemoteAccessTip,
      FingerprintCheck.windowsSecurity => l.fingerprintWindowsSecurityTip,
      FingerprintCheck.windowsLicense => l.fingerprintWindowsLicenseTip,
      FingerprintCheck.windowsDevInsider => l.fingerprintWindowsDevInsiderTip,
      FingerprintCheck.securitySoftware => l.fingerprintSecuritySoftwareTip,
      FingerprintCheck.accountSession => l.fingerprintAccountSessionTip,
      FingerprintCheck.hardwareProfile => l.fingerprintHardwareProfileTip,
      FingerprintCheck.gpu => l.fingerprintGpuTip,
      _ => null,
    };
  }
}
