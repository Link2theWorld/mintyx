import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:fl_clash/common/concord_home.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/common/icu.dart';
import 'package:fl_clash/common/privacy_settings.dart';
import 'package:fl_clash/common/root_certificates.dart';
import 'package:fl_clash/common/system.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// [id] is what the system names it by: a bundle identifier on macOS, the
/// program identifier its links open through on Windows.
typedef Browser = ({String id, String name});

enum SystemChange {
  done,

  /// Windows takes a new computer name only as it starts.
  doneAfterRestart,

  /// The person turned down the system's own prompt.
  declined,

  /// Windows lets no program pick the browser, so its settings page is open.
  handedOver,
}

/// What this machine tells every program that asks.
@immutable
class SystemIdentity {
  const SystemIdentity({
    this.timeZone,
    this.automaticTimeZone = false,
    this.languages = const [],
    this.region,
    this.browsers = const [],
    this.browserId,
    this.salesCountry,
    this.isLocationOn,
    this.computerName,
    this.ownerNames = const [],
    this.inputMethods,
    this.hasPersonalizedAds,
    this.rootCertificates,
  });

  final String? timeZone;
  final bool automaticTimeZone;

  /// Language tags, the preferred one first.
  final List<String> languages;

  /// The locale that formats dates and numbers.
  final String? region;
  final List<Browser> browsers;
  final String? browserId;

  /// The country this computer, or its Windows, was made to be sold in. No
  /// site can read it; every program installed here can.
  final String? salesCountry;

  /// Null, as the ones below, where the system does not say.
  final bool? isLocationOn;
  final String? computerName;

  /// What the account in use is called, in full and in short.
  final List<String> ownerNames;
  final List<InputMethod>? inputMethods;
  final bool? hasPersonalizedAds;
  final List<RootCertificate>? rootCertificates;

  Browser? get browser =>
      browsers.where((browser) => browser.id == browserId).firstOrNull;
}

abstract interface class SystemIdentityHost {
  Future<SystemIdentity> read();

  /// [prompt] explains the administrator's password dialog macOS shows.
  Future<SystemChange> setTimeZone(String zone, {required String prompt});

  Future<SystemChange> setLanguage(String tag);

  Future<SystemChange> setBrowser(Browser browser);

  bool isComputerName(String name);

  /// A name that says nothing about the owner.
  Future<String> plainComputerName();

  Future<SystemChange> setComputerName(String name, {required String prompt});

  Future<SystemChange> turnOffPersonalizedAds();

  /// Those the system did not come with; null where it does not say.
  Future<List<RootCertificate>?> rootCertificates();

  /// The system asks for a password or a yes of its own first.
  Future<SystemChange> removeRootCertificate(
    RootCertificate root, {
    required String prompt,
  });

  /// Whether [locationApps] costs the person a password.
  bool get locksLocationApps;

  /// The names of the apps that may read where this computer is; null when the
  /// person turns the password dialog down.
  Future<List<String>?> locationApps({required String prompt});

  /// No program may switch the location off, so its settings page opens.
  Future<void> openLocationSettings();
}

SystemIdentityHost? systemIdentityHostOf({
  required bool isMacOS,
  required bool isWindows,
}) => isMacOS
    ? MacOSIdentityHost()
    : isWindows
    ? WindowsIdentityHost()
    : null;

/// `zh-Hant-TW` as (`zh`, `Hant`, `TW`); a missing part is null.
({String language, String? script, String? region}) splitLanguageTag(
  String tag,
) {
  final parts = tag.split(RegExp('[-_@]'));
  String? partOf(RegExp pattern) =>
      parts.skip(1).where(pattern.hasMatch).firstOrNull;
  return (
    language: parts.first.toLowerCase(),
    script: partOf(RegExp(r'^[A-Za-z]{4}$')),
    region: partOf(RegExp(r'^([A-Za-z]{2}|\d{3})$'))?.toUpperCase(),
  );
}

class MacOSIdentityHost implements SystemIdentityHost {
  MacOSIdentityHost({
    this.run = Process.run,
    this.localTime = _localTime,
    this.runAsAdministrator,
    this.readAsAdministrator,
    this.openSettings = launchUrl,
    String? userName,
  }) : userName = userName ?? Platform.environment['USER'];

  final ProcessRunner run;
  final String localTime;
  final Future<bool> Function(String shell, String prompt)? runAsAdministrator;
  final Future<String?> Function(String shell, String prompt)?
  readAsAdministrator;
  final Future<bool> Function(Uri uri) openSettings;
  final String? userName;

  @visibleForTesting
  static const channel = MethodChannel('$packageName/default_browser');
  @visibleForTesting
  static const privacyChannel = MethodChannel('$packageName/privacy');
  @visibleForTesting
  static const rootsChannel = MethodChannel('$packageName/root_certificates');
  static const _systemKeychain = '/Library/Keychains/System.keychain';

  static const _localTime = '/etc/localtime';
  static const _zoneFiles = '/var/db/timezone/zoneinfo';
  static const _automaticTimeZone =
      '/Library/Preferences/com.apple.timezone.auto';
  static const _personalizedAds = [
    'com.apple.AdLib',
    'allowApplePersonalizedAdvertising',
  ];
  static const _locationClients = '/var/db/locationd/clients.plist';

  @override
  Future<SystemIdentity> read() async {
    final (
      (zone, automatic, languages, region, browsers, sold),
      (privacy, computerName, fullName, ads, roots),
    ) = await (
      (
        _timeZone(),
        _defaults([_automaticTimeZone, 'Active']),
        _defaults(['-g', 'AppleLanguages']),
        _defaults(['-g', 'AppleLocale']),
        _browsers(),
        _salesCountry(),
      ).wait,
      (
        _privacy(),
        _computerName(),
        _output('/usr/bin/id', ['-F']),
        _defaults(_personalizedAds),
        rootCertificates(),
      ).wait,
    ).wait;
    return SystemIdentity(
      timeZone: zone,
      automaticTimeZone: automatic == '1',
      languages: parseLanguages(languages ?? ''),
      region: region?.split('@').first.replaceAll('_', '-'),
      browsers: browsers.all,
      browserId: browsers.current,
      salesCountry: sold,
      isLocationOn: privacy.location,
      computerName: computerName,
      ownerNames: [?fullName, ?userName],
      inputMethods: privacy.inputMethods,
      hasPersonalizedAds: switch (ads) {
        '1' => true,
        '0' => false,
        _ => null,
      },
      rootCertificates: roots,
    );
  }

  Future<String?> _computerName() =>
      _output('/usr/sbin/scutil', ['--get', 'ComputerName']);

  Future<({bool? location, List<InputMethod>? inputMethods})> _privacy() async {
    final Map<String, Object?>? answer;
    try {
      answer = await privacyChannel.invokeMapMethod<String, Object?>('read');
    } on MissingPluginException {
      return (location: null, inputMethods: null);
    }
    return (
      location: answer?['location'] as bool?,
      inputMethods: inputMethodsOf(answer?['inputMethods']),
    );
  }

  Future<String?> _salesCountry() async {
    final result = await run('/usr/sbin/ioreg', [
      '-rd1',
      '-c',
      'IOPlatformExpertDevice',
    ]);
    return result.exitCode == 0
        ? parseSalesCountry(result.stdout.toString())
        : null;
  }

  static const _salesCodes = {
    'AM': 'US',
    'B': 'GB',
    'CH': 'CN',
    'D': 'DE',
    'FN': 'FR',
    'HN': 'IN',
    'J': 'JP',
    'KH': 'KR',
    'LL': 'US',
    'T': 'IT',
    'TA': 'TW',
    'X': 'AU',
    'Y': 'ES',
    'ZP': 'HK',
  };

  /// `KH/A`, which ends the model number of a Mac made for Korea, comes as
  /// text or as the hex of its bytes. Intel Macs do not tell.
  @visibleForTesting
  static String? parseSalesCountry(String output) {
    final found = RegExp(
      '"region-info" = <(?:"([^"]*)"|([0-9a-f]*))>',
    ).firstMatch(output);
    final hex = found?[2] ?? '';
    final code =
        found?[1] ??
        String.fromCharCodes([
          for (var i = 0; i + 1 < hex.length; i += 2)
            int.parse(hex.substring(i, i + 2), radix: 16),
        ]);
    return _salesCodes[code.split('/').first];
  }

  /// Reads the property list `defaults` prints, one quoted tag a line.
  @visibleForTesting
  static List<String> parseLanguages(String output) => [
    for (final match in RegExp('[A-Za-z][A-Za-z0-9-]+').allMatches(output))
      match[0]!,
  ];

  Future<String?> _timeZone() async {
    try {
      final target = await Link(localTime).target();
      final at = target.lastIndexOf('zoneinfo/');
      return at < 0 ? null : target.substring(at + 'zoneinfo/'.length);
    } on FileSystemException {
      return null;
    }
  }

  Future<String?> _defaults(List<String> key) =>
      _output('/usr/bin/defaults', ['read', ...key]);

  Future<String?> _output(String executable, List<String> arguments) async {
    final result = await run(executable, arguments);
    final output = result.stdout.toString().trim();
    return result.exitCode == 0 && output.isNotEmpty ? output : null;
  }

  Future<({List<Browser> all, String? current})> _browsers() async {
    final Map<String, Object?>? answer;
    try {
      answer = await channel.invokeMapMethod<String, Object?>('read');
    } on MissingPluginException {
      return (all: const <Browser>[], current: null);
    }
    return (
      all: [
        for (final entry in (answer?['browsers'] as List? ?? const []))
          if (entry case {'id': final String id, 'name': final String name})
            (id: id, name: name),
      ],
      current: answer?['current'] as String?,
    );
  }

  @override
  Future<SystemChange> setTimeZone(
    String zone, {
    required String prompt,
  }) async {
    final elevate = runAsAdministrator ?? system.runShellAsMacOSAdministrator;
    final before = await _timeZone();
    if (!await elevate(timeZoneShell(zone), prompt)) {
      return SystemChange.declined;
    }
    // The system may keep the zone under an older name of the same place.
    final after = await _timeZone();
    if (after != zone && after == before) {
      throw ProcessException('systemsetup', [zone], 'time zone unchanged');
    }
    return SystemChange.done;
  }

  /// The location service would soon undo a zone picked by hand, so it goes
  /// off. `systemsetup` answers 0 for a zone it refuses, as it does for one of
  /// the two names India and Vietnam go by; the link is what it would write.
  @visibleForTesting
  static String timeZoneShell(String zone) {
    if (!RegExp(r'^[A-Za-z0-9_+-]+(/[A-Za-z0-9_+-]+)*$').hasMatch(zone)) {
      throw ArgumentError.value(zone, 'zone');
    }
    final file = '$_zoneFiles/$zone';
    return '/usr/bin/defaults write $_automaticTimeZone Active -bool false; '
        '/usr/sbin/systemsetup -settimezone $zone; '
        '${linkShell(file, _localTime)}';
  }

  @visibleForTesting
  static String linkShell(String file, String localTime) =>
      '[ ! -f $file ] || [ $file -ef $localTime ] || '
      '/bin/ln -sfn $file $localTime';

  @override
  Future<SystemChange> setLanguage(String tag) async {
    final wanted = splitLanguageTag(tag);
    final current = parseLanguages(
      await _defaults(['-g', 'AppleLanguages']) ?? '',
    );
    await _write([
      '-g',
      'AppleLanguages',
      '-array',
      ...reorderLanguages(current, tag),
    ]);
    await _write([
      '-g',
      'AppleLocale',
      [
        wanted.language,
        if (wanted.script case final script?) '-$script',
        if (wanted.region case final region?) '_$region',
      ].join(),
    ]);
    return SystemChange.done;
  }

  /// [tag] first, then the languages already there, moved to its region as
  /// macOS moves them when the region changes.
  @visibleForTesting
  static List<String> reorderLanguages(List<String> current, String tag) {
    final wanted = splitLanguageTag(tag);
    final seen = {(wanted.language, wanted.script)};
    return [
      tag,
      for (final other in current)
        if (splitLanguageTag(other) case final parts
            when seen.add((parts.language, parts.script)))
          [
            parts.language,
            ?parts.script,
            ?wanted.region ?? parts.region,
          ].join('-'),
    ];
  }

  Future<void> _write(List<String> arguments) async {
    final result = await run('/usr/bin/defaults', ['write', ...arguments]);
    if (result.exitCode != 0) {
      throw ProcessException(
        'defaults',
        arguments,
        result.stderr.toString().trim(),
        result.exitCode,
      );
    }
  }

  @override
  Future<SystemChange> setBrowser(Browser browser) async {
    final changed = await channel.invokeMethod<bool>('set', browser.id);
    return changed == true ? SystemChange.done : SystemChange.declined;
  }

  @override
  bool isComputerName(String name) => isMacComputerName(name);

  @override
  Future<String> plainComputerName() async {
    final model = await _output('/usr/sbin/system_profiler', [
      'SPHardwareDataType',
    ]);
    final name = RegExp(r'Model Name: (.+)').firstMatch(model ?? '')?[1];
    return name != null && isComputerName(name) ? name : 'Mac';
  }

  @override
  Future<SystemChange> setComputerName(
    String name, {
    required String prompt,
  }) async {
    final elevate = runAsAdministrator ?? system.runShellAsMacOSAdministrator;
    if (!await elevate(macComputerNameShell(name), prompt)) {
      return SystemChange.declined;
    }
    if (await _computerName() != name) {
      throw ProcessException('scutil', [name], 'computer name unchanged');
    }
    return SystemChange.done;
  }

  @override
  Future<SystemChange> turnOffPersonalizedAds() async {
    await _write([..._personalizedAds, '-bool', 'false']);
    return SystemChange.done;
  }

  @override
  Future<List<RootCertificate>?> rootCertificates() async {
    try {
      return rootCertificatesOf(
        await rootsChannel.invokeMethod<Object>('read'),
      );
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<SystemChange> removeRootCertificate(
    RootCertificate root, {
    required String prompt,
  }) async {
    final id = {'id': root.id};
    if (!root.isShared) {
      final removed = await rootsChannel.invokeMethod<bool>('remove', id);
      return removed == true ? SystemChange.done : SystemChange.declined;
    }
    final shared = await rootsChannel.invokeMapMethod<String, Object>(
      'shared',
      id,
    );
    if (shared == null) return SystemChange.done;
    final folder = await Directory.systemTemp.createTemp('root-certificate');
    try {
      final file = File('${folder.path}/root.cer');
      await file.writeAsBytes(base64Decode(shared['data']! as String));
      final read = readAsAdministrator ?? system.readShellAsMacOSAdministrator;
      final output = await read(
        sharedRootRemoval(
          root.id,
          file.path,
          isIdentity: shared['identity']! as bool,
        ),
        prompt,
      );
      return output == null ? SystemChange.declined : SystemChange.done;
    } finally {
      await folder.delete(recursive: true);
    }
  }

  /// Withdraws the trust in the certificate of [path] and takes it out of the
  /// system's keychain, behind one password.
  @visibleForTesting
  static String sharedRootRemoval(
    String id,
    String path, {
    required bool isIdentity,
  }) {
    if (!RegExp(r'^[0-9A-F]{64}$').hasMatch(id)) {
      throw ArgumentError.value(id, 'id');
    }
    return [
      "/usr/bin/security remove-trusted-cert -d '$path' || exit 1",
      if (!isIdentity)
        '/usr/bin/security delete-certificate -Z $id $_systemKeychain',
      'exit 0',
    ].join('; ');
  }

  @override
  bool get locksLocationApps => true;

  @override
  Future<List<String>?> locationApps({required String prompt}) async {
    final read = readAsAdministrator ?? system.readShellAsMacOSAdministrator;
    final clients = await read(
      '/usr/bin/plutil -convert xml1 -o - $_locationClients',
      prompt,
    );
    return clients == null ? null : parseLocationClients(clients);
  }

  @override
  Future<void> openLocationSettings() => openSettings(
    Uri.parse(
      'x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension'
      '?Privacy_LocationServices',
    ),
  );
}

class WindowsIdentityHost implements SystemIdentityHost {
  WindowsIdentityHost({
    this.run = _runPowerShell,
    this.runTool = Process.run,
    String? Function()? readBrowserId,
    this.ianaZoneOf,
    this.windowsZoneOf,
    this.openSettings = launchUrl,
    this.runAsAdministrator,
  }) : readBrowserId = readBrowserId ?? _associatedProgram;

  final Future<ProcessResult> Function(
    String script,
    Map<String, String> environment,
  )
  run;
  final ProcessRunner runTool;
  final String? Function() readBrowserId;
  final String? Function(String windowsZone)? ianaZoneOf;
  final String? Function(String zone)? windowsZoneOf;
  final Future<bool> Function(Uri uri) openSettings;

  /// The exit code, or null when the person turns the prompt down.
  final Future<int?> Function(String program, String arguments)?
  runAsAdministrator;

  /// `ERROR_CANCELLED` as an HRESULT.
  static const _cancelled = -2147023673;

  /// Windows 11 opens on the browser this names; Windows 10 ignores it and
  /// opens its list of defaults.
  final _settingsQueries = <String, (String, String)>{};

  /// Microsoft's own list, by which Windows fetches the roots of its program as
  /// they are met, tells those from the ones somebody added. Expired ones, the
  /// early roots of Windows among them, vouch for nothing. The list leaves out
  /// four that Microsoft develops and tests Windows with.
  static const _listRoots = r'''
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$listed = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\SystemCertificates\AuthRoot\AutoUpdate' -ErrorAction SilentlyContinue).EncodedCtl
$hasList = !!$listed
$listed = if ($listed) { [BitConverter]::ToString($listed).Replace('-', '') } else { '' }
$listed += ' F8DB7E1C16F1FFD4AAAD4AAD8DFF0F2445184AEB 6CA22E5501CC80885FF281DD8B3338E89398EE18'
$listed += ' A4B37F4F6DE956922273D5CB8E7E0AAFB7033B90 8A334AA8052DD244A647306A76B8178FA215F344'
$met = @{}
$roots = $null
try { $roots = @(foreach ($place in @('AuthRoot', 'LocalMachine'), @('Root', 'LocalMachine'), @('Root', 'CurrentUser')) {
  $store = [System.Security.Cryptography.X509Certificates.X509Store]::new([string]$place[0], $place[1])
  $store.Open('ReadOnly')
  foreach ($root in $store.Certificates) {
    $id = $root.Thumbprint
    if ($met[$id]) { continue }
    $met[$id] = $true
    if ($place[0] -eq 'AuthRoot' -or $root.NotAfter -lt (Get-Date) -or $listed.Contains($id)) { continue }
    $name = $root.GetNameInfo('SimpleName', $false)
    if (!$name) { $name = $root.Subject }
    $subject = @{}
    foreach ($part in $root.SubjectName.Format($true) -split '\r?\n') {
      $key, $value = $part -split '=', 2
      if ($value -and !$subject[$key]) { $subject[$key] = $value.Trim('"') }
    }
    [pscustomobject]@{
      id = $id
      name = $name
      web = $true
      shared = $place[1] -eq 'LocalMachine'
      organization = $subject['O']
      country = $subject['C']
      until = $root.NotAfter.ToUniversalTime().ToString('yyyy-MM-dd')
    }
  }
  $store.Close()
}) } catch {}
''';

  static const _rootsScript =
      _listRoots +
      r'''
[pscustomobject]@{ roots = $roots; hasRootList = $hasList } | ConvertTo-Json -Depth 4 -Compress
''';

  static const _readScript =
      _listRoots +
      r'''
$browsers = @(foreach ($root in 'HKCU', 'HKLM') {
  foreach ($key in Get-ChildItem "${root}:\Software\Clients\StartMenuInternet" -ErrorAction SilentlyContinue) {
    $capabilities = $key.OpenSubKey('Capabilities')
    if (!$capabilities) { continue }
    $urls = $capabilities.OpenSubKey('URLAssociations')
    if (!$urls -or !$urls.GetValue('https')) { continue }
    $name = [string]$key.GetValue('')
    if (!$name) { $name = $key.PSChildName }
    [pscustomobject]@{
      id = [string]$urls.GetValue('https')
      name = $name
      key = $key.PSChildName
      machine = $root -eq 'HKLM'
    }
  }
})
$languages = Get-WinUserLanguageList
$inputMethods = @(foreach ($language in $languages) {
  foreach ($tip in $language.InputMethodTips) {
    if ($tip -notmatch '^([0-9A-F]{4}):(\{[0-9A-F-]+\})(\{[0-9A-F-]+\})$') { continue }
    $key = "HKLM:\SOFTWARE\Microsoft\CTF\TIP\$($Matches[2])\LanguageProfile\0x0000$($Matches[1])\$($Matches[3])"
    $name = (Get-ItemProperty $key -ErrorAction SilentlyContinue).Description
    if (!$name) { $name = $language.LocalizedName }
    [pscustomobject]@{ id = $tip; name = $name; language = $language.LanguageTag }
  }
})
$location = @(foreach ($root in 'HKLM', 'HKCU') {
  (Get-ItemProperty "${root}:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location" -ErrorAction SilentlyContinue).Value
}) | Where-Object { $_ }
$ads = (Get-ItemProperty 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\AdvertisingInfo' -ErrorAction SilentlyContinue).Enabled
$fullName = try { (Get-LocalUser $env:USERNAME).FullName } catch { $null }
$auto = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\tzautoupdate' -ErrorAction SilentlyContinue
[pscustomobject]@{
  timeZone = [System.TimeZoneInfo]::Local.Id
  automatic = $auto.Start -eq 3
  languages = @($languages | ForEach-Object { $_.LanguageTag })
  region = (Get-ItemProperty 'HKCU:\Control Panel\International').LocaleName
  edition = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').EditionID
  browsers = $browsers
  location = if ($location) { $location -notcontains 'Deny' } else { $null }
  computerName = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName').ComputerName
  owners = @($fullName, $env:USERNAME | Where-Object { $_ })
  inputMethods = $inputMethods
  ads = if ($null -ne $ads) { $ads -ne 0 } else { $null }
  roots = $roots
  hasRootList = $hasList
} | ConvertTo-Json -Depth 4 -Compress
''';

  /// The languages kept are the objects read, with their input methods.
  static const _languageScript = r'''
$ErrorActionPreference = 'Stop'
$current = Get-WinUserLanguageList
$list = New-WinUserLanguageList $env:MYNTRA_LANGUAGE
$tag = $list[0].LanguageTag
$kept = $current | Where-Object { $_.LanguageTag -eq $tag } | Select-Object -First 1
if ($kept) { $list[0] = $kept }
foreach ($language in $current) {
  if ($language.LanguageTag -ne $tag) { $list.Add($language) }
}
Set-WinUserLanguageList $list -Force
Set-Culture $env:MYNTRA_LANGUAGE
''';

  /// A desktop app is listed by its path, which names it, and carries an answer
  /// of its own only once it was asked about.
  static const _locationAppsScript = r'''
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$store = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location'
$titles = @{}
try {
  foreach ($app in Get-StartApps) { $titles[($app.AppID -split '!')[0]] = $app.Name }
} catch {}
$apps = @(
  foreach ($key in Get-ChildItem $store -ErrorAction SilentlyContinue) {
    if ($key.PSChildName -eq 'NonPackaged' -or $key.GetValue('Value') -ne 'Allow') { continue }
    $title = $titles[$key.PSChildName]
    if ($title) { $title } else { ($key.PSChildName -split '_')[0] }
  }
  $desktop = Get-Item "$store\NonPackaged" -ErrorAction SilentlyContinue
  if ($desktop -and $desktop.GetValue('Value') -eq 'Allow') {
    foreach ($key in Get-ChildItem "$store\NonPackaged") {
      if ($key.GetValue('Value') -eq 'Deny') { continue }
      $path = $key.PSChildName.Replace('#', '\')
      $title = (Get-Item -LiteralPath $path -ErrorAction SilentlyContinue).VersionInfo.FileDescription
      if ($title) { $title } else { [System.IO.Path]::GetFileNameWithoutExtension($path) }
    }
  }
)
[pscustomobject]@{ apps = @($apps | Sort-Object -Unique) } | ConvertTo-Json -Compress
''';

  static Future<ProcessResult> _runPowerShell(
    String script,
    Map<String, String> environment,
  ) {
    final root = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    return Process.run(
      concordPowerShellPath(root),
      ['-NoProfile', '-NonInteractive', '-Command', script],
      // PowerShell 7 hands its own modules on, which 5.1 cannot load.
      environment: {
        'PSModulePath': '$root\\System32\\WindowsPowerShell\\v1.0\\Modules',
        ...environment,
      },
      stdoutEncoding: utf8,
    );
  }

  /// The program https links open with, read past the hashed `UserChoice` keys
  /// that move between Windows releases.
  static String? _associatedProgram() => using((arena) {
    const programId = 20;
    const capacity = 512;
    final query = DynamicLibrary.open('shlwapi.dll')
        .lookupFunction<
          Int32 Function(
            Uint32,
            Uint32,
            Pointer<Utf16>,
            Pointer<Utf16>,
            Pointer<Utf16>,
            Pointer<Uint32>,
          ),
          int Function(
            int,
            int,
            Pointer<Utf16>,
            Pointer<Utf16>,
            Pointer<Utf16>,
            Pointer<Uint32>,
          )
        >('AssocQueryStringW');
    final out = arena<Uint16>(capacity).cast<Utf16>();
    final length = arena<Uint32>()..value = capacity;
    final result = query(
      0,
      programId,
      'https'.toNativeUtf16(allocator: arena),
      nullptr,
      out,
      length,
    );
    return result == 0 ? out.toDartString() : null;
  });

  Future<Map<String, dynamic>> _ask(String script) async {
    final result = await run(script, const {});
    if (result.exitCode != 0) {
      throw ProcessException(
        'powershell',
        const [],
        result.stderr.toString().trim(),
        result.exitCode,
      );
    }
    return jsonDecode(result.stdout.toString()) as Map<String, dynamic>;
  }

  @override
  Future<SystemIdentity> read() async {
    final json = await _ask(_readScript);
    final browsers = <Browser>[];
    _settingsQueries.clear();
    for (final entry in json['browsers'] as List? ?? const []) {
      if (entry case {
        'id': final String id,
        'name': final String name,
        'key': final String key,
        'machine': final bool machine,
      } when !_settingsQueries.containsKey(id)) {
        browsers.add((id: id, name: name));
        _settingsQueries[id] = (
          machine ? 'registeredAppMachine' : 'registeredAppUser',
          key,
        );
      }
    }
    final zone = json['timeZone'] as String?;
    return SystemIdentity(
      timeZone: zone == null
          ? null
          : (ianaZoneOf ?? Icu.instance?.timeZoneOfWindows)?.call(zone),
      automaticTimeZone: json['automatic'] == true,
      languages: [
        for (final tag in json['languages'] as List? ?? const [])
          if (tag is String) tag,
      ],
      region: json['region'] as String?,
      browsers: browsers,
      browserId: readBrowserId(),
      salesCountry: switch (json['edition']) {
        'CoreCountrySpecific' => 'CN',
        _ => null,
      },
      isLocationOn: json['location'] as bool?,
      computerName: json['computerName'] as String?,
      ownerNames: [
        for (final name in json['owners'] as List? ?? const [])
          if (name is String) name,
      ],
      inputMethods: inputMethodsOf(json['inputMethods']),
      hasPersonalizedAds: json['ads'] as bool?,
      rootCertificates: _addedRoots(json),
    );
  }

  @override
  Future<SystemChange> setTimeZone(
    String zone, {
    required String prompt,
  }) async {
    final windowsZone = (windowsZoneOf ?? Icu.instance?.windowsTimeZoneOf)
        ?.call(zone);
    if (windowsZone == null) {
      throw ProcessException('tzutil', [zone], 'unknown time zone');
    }
    await _use('tzutil', ['/s', windowsZone]);
    return SystemChange.done;
  }

  Future<void> _use(String tool, List<String> arguments) async {
    final result = await runTool(tool, arguments);
    if (result.exitCode != 0) {
      throw ProcessException(
        tool,
        arguments,
        result.stderr.toString().trim(),
        result.exitCode,
      );
    }
  }

  @override
  Future<SystemChange> setLanguage(String tag) async {
    final parts = splitLanguageTag(tag);
    final result = await run(_languageScript, {
      'MYNTRA_LANGUAGE': [parts.language, ?parts.region].join('-'),
    });
    if (result.exitCode != 0) {
      throw ProcessException(
        'Set-WinUserLanguageList',
        [tag],
        result.stderr.toString().trim(),
        result.exitCode,
      );
    }
    return SystemChange.done;
  }

  @override
  Future<SystemChange> setBrowser(Browser browser) async {
    await openSettings(
      Uri.parse(switch (_settingsQueries[browser.id]) {
        null => 'ms-settings:defaultapps',
        (final name, final value) =>
          'ms-settings:defaultapps?$name=${Uri.encodeComponent(value)}',
      }),
    );
    return SystemChange.handedOver;
  }

  @override
  bool isComputerName(String name) => isWindowsComputerName(name);

  @override
  Future<String> plainComputerName() async => freshWindowsComputerName();

  @override
  Future<SystemChange> setComputerName(
    String name, {
    required String prompt,
  }) async {
    if (!isComputerName(name)) throw ArgumentError.value(name, 'name');
    final elevate = runAsAdministrator ?? windows?.runasAndWait;
    final code = await elevate?.call(
      concordPowerShellPath(Platform.environment['SystemRoot']),
      '-NoProfile -NonInteractive -Command '
      '"\$ErrorActionPreference = \'Stop\'; '
      'Rename-Computer -NewName \'$name\' -Force"',
    );
    if (code == null) return SystemChange.declined;
    if (code != 0) {
      throw ProcessException('Rename-Computer', [name], '', code);
    }
    return SystemChange.doneAfterRestart;
  }

  @override
  Future<SystemChange> turnOffPersonalizedAds() async {
    await _use('reg', [
      'add',
      r'HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\AdvertisingInfo',
      '/v',
      'Enabled',
      '/t',
      'REG_DWORD',
      '/d',
      '0',
      '/f',
    ]);
    return SystemChange.done;
  }

  @override
  Future<List<RootCertificate>?> rootCertificates() async =>
      _addedRoots(await _ask(_rootsScript));

  /// Without Microsoft's list, which a computer kept from updating it lacks,
  /// those Windows came with look added. The academic channel's stands out
  /// even so.
  static List<RootCertificate>? _addedRoots(Map<String, dynamic> json) {
    final roots = rootCertificatesOf(json['roots']);
    if (json['hasRootList'] != false) return roots;
    final channel = roots?.where(isAcademicChannelRoot).toList();
    return channel == null || channel.isEmpty ? null : channel;
  }

  /// Windows asks for a yes of its own before it takes one from the account.
  @override
  Future<SystemChange> removeRootCertificate(
    RootCertificate root, {
    required String prompt,
  }) async {
    if (!RegExp(r'^[0-9A-F]{40}$').hasMatch(root.id)) {
      throw ArgumentError.value(root.id, 'root');
    }
    final int? code;
    if (root.isShared) {
      final elevate = runAsAdministrator ?? windows?.runasAndWait;
      code = await elevate?.call('certutil.exe', '-delstore Root ${root.id}');
    } else {
      final result = await runTool('certutil', [
        '-user',
        '-delstore',
        'Root',
        root.id,
      ]);
      code = result.exitCode == _cancelled ? null : result.exitCode;
    }
    if (code == null) return SystemChange.declined;
    // certutil answers 0 for one it did not find in the store it looked in.
    final left = rootCertificatesOf((await _ask(_rootsScript))['roots']);
    if (code != 0 || left == null || left.any((other) => other.id == root.id)) {
      throw ProcessException('certutil', [root.id], 'still trusted', code);
    }
    return SystemChange.done;
  }

  @override
  bool get locksLocationApps => false;

  @override
  Future<List<String>?> locationApps({required String prompt}) async {
    final json = await _ask(_locationAppsScript);
    return [
      for (final name in json['apps'] as List? ?? const [])
        if (name is String) name,
    ];
  }

  @override
  Future<void> openLocationSettings() =>
      openSettings(Uri.parse('ms-settings:privacy-location'));
}
