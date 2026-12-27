import 'dart:ffi';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/app_update.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/common/exception.dart';
import 'package:fl_clash/common/file.dart';
import 'package:fl_clash/common/macos_update.dart';
import 'package:fl_clash/common/print.dart';
import 'package:fl_clash/common/release_asset.dart';
import 'package:fl_clash/common/release_signature.dart';
import 'package:fl_clash/common/release_version.dart';
import 'package:fl_clash/common/request.dart';
import 'package:fl_clash/common/system.dart';
import 'package:fl_clash/core/desktop/helper_client.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

const _testFeed = String.fromEnvironment('CONCORD_UPDATE_TEST_FEED');
const _testKey = String.fromEnvironment('CONCORD_UPDATE_TEST_KEY');

String? newestConcordTag(
  Iterable<dynamic> releases, {
  required UpdateChannel channel,
  required SelfUpdateAsset asset,
}) {
  final tags = [
    for (final release in releases)
      if (release
          case {
            'draft': false,
            'prerelease': final bool prerelease,
            'tag_name': final String tag,
            'assets': final List<dynamic> files,
          }
          when isConcordReleaseTag(tag) &&
              ReleaseVersion.tryParse(tag)?.isPrerelease == prerelease &&
              (channel == UpdateChannel.pre || !prerelease))
        if ({
          for (final file in files)
            if (file case {'name': final String name}) name,
        }.containsAll([
          updateAssetName(tag, asset),
          updateChecksumsName(tag),
          updateSignatureName(tag),
        ]))
          tag,
  ];
  return releaseTagsNewestFirst(tags, ReleaseLine.concord).firstOrNull;
}

Future<bool> startConcordWindowsUpdate({
  required Future<VerifiedLaunchResult> Function() launch,
  required Future<void> Function() recordPrevious,
  Future<void> Function()? discardUnverified,
  String assetName = '',
}) async {
  switch (await launch()) {
    case VerifiedLaunchResult.launched:
      await recordPrevious();
      return true;
    case VerifiedLaunchResult.notVerified:
      await discardUnverified?.call();
      throw ReleaseNotVerifiedException(assetName);
    case VerifiedLaunchResult.failed:
      return false;
  }
}

class ConcordUpdates {
  ConcordUpdates(
    this.installedTag, {
    Request? client,
    Uri? testFeed,
    @visibleForTesting Abi? abi,
    @visibleForTesting Future<Directory> Function()? supportDirectory,
    @visibleForTesting HelperClient? helper,
    @visibleForTesting LinuxPackage? linuxPackage,
    @visibleForTesting bool? isInstalledWindows,
    @visibleForTesting
    Future<VerifiedLaunchResult> Function(
      String path,
      String arguments,
      String expectedSha256,
    )?
    launchWindowsVerified,
  }) : _request = client ?? Request(),
       _testFeedUri = testFeed,
       _abi = abi ?? Abi.current(),
       _linuxPackage = linuxPackage ?? installedLinuxPackage,
       _supportDirectory = supportDirectory ?? getApplicationSupportDirectory,
       _isInstalledWindows =
           isInstalledWindows ??
           (Platform.isWindows && isInstalledWindowsBuild),
       _launchWindowsVerified = launchWindowsVerified,
       _helper =
           helper ??
           ((Platform.isLinux || Platform.isWindows) && system.hasConcordHelper
               ? helperClient
               : null);

  static ConcordUpdates? forBuild() {
    final tag = builtReleaseTag;
    if (!const bool.fromEnvironment('CONCORD_RELEASE') ||
        tag == null ||
        !isConcordReleaseTag(tag)) {
      return null;
    }
    Uri? feed;
    if (_testFeed.isNotEmpty || _testKey.isNotEmpty) {
      feed = Uri.parse(_testFeed);
      if (!isConcordTestFeed(feed) || _testKey.isEmpty) {
        throw const FormatException('Invalid Concord update test settings');
      }
    }
    return ConcordUpdates(
      tag,
      client: Request(
        updatePublicKey: feed == null ? updateSigningPublicKey : _testKey,
      ),
      testFeed: feed,
    );
  }

  final String installedTag;
  final Request _request;
  final Uri? _testFeedUri;
  final Abi _abi;
  final LinuxPackage _linuxPackage;
  final Future<Directory> Function() _supportDirectory;
  final bool _isInstalledWindows;
  final Future<VerifiedLaunchResult> Function(
    String path,
    String arguments,
    String expectedSha256,
  )?
  _launchWindowsVerified;
  final HelperClient? _helper;
  bool _helperReady = false;
  final _macos = switch (macosAppUpdate) {
    final app? => MacosAppUpdate(app.bundle, expectedBundleId: concordBundleId),
    null => null,
  };

  bool get _isLinux => _abi == Abi.linuxX64;
  bool get _isWindows => _abi == Abi.windowsX64 || _abi == Abi.windowsArm64;

  bool get _usesLinuxHelper => _helper != null && _isLinux && _helperReady;
  bool get _usesWindowsHelper => _helper != null && _isWindows && _helperReady;
  bool get _usesHelper => _usesLinuxHelper || _usesWindowsHelper;

  SelfUpdateAsset? get _asset => _usesLinuxHelper
      ? concordReleaseAssetFor(_abi, linuxPackage: _linuxPackage)
      : selfUpdateAssetFor(
          _abi,
          replaceable: _isWindows
              ? _isInstalledWindows
              : _macos?.canReplace ?? false,
        );

  bool get canInstall => _asset != null;
  bool get canInstallUnattended =>
      canInstall && (_usesHelper || (_macos?.canReplace ?? false));

  Future<HelperUpdateStatus?> _helperStatus() async {
    final helper = _helper;
    if (helper == null || (!_isLinux && !_isWindows)) return null;
    final status = await helper.updateStatus();
    _helperReady = status != null && status.installed != null;
    return _helperReady ? status : null;
  }

  Future<Directory> get _root async {
    final data = await _supportDirectory();
    return Directory(
      p.join(data.path, 'concord-updates'),
    ).create(recursive: true);
  }

  Future<File> _file(String name) async =>
      File(p.join((await _root).path, name));

  Future<String> get _retain async =>
      p.join((await _root).path, 'previous-app');

  Future<String?> _read(String name) async {
    final file = await _file(name);
    return await file.exists() ? (await file.readAsString()).trim() : null;
  }

  Future<void> _write(String name, String value) async {
    await (await _file(name)).writeAsString(value, flush: true);
  }

  Future<(UpdateChannel, bool)> settings() async => (
    UpdateChannel.values.asNameMap()[await _read('channel')] ??
        (ReleaseVersion.tryParse(installedTag)!.isPrerelease
            ? UpdateChannel.pre
            : UpdateChannel.stable),
    await _read('auto') != 'off',
  );

  Future<void> saveSettings(UpdateChannel channel, bool auto) async {
    await _write('channel', channel.name);
    await _write('auto', auto ? 'on' : 'off');
  }

  Future<String?> check(
    UpdateChannel channel, {
    required bool automatic,
  }) async {
    final asset = concordReleaseAssetFor(_abi, linuxPackage: _linuxPackage);
    if (asset == null) return null;
    await _helperStatus();
    final installed = ReleaseVersion.tryParse(installedTag)!;
    final skipped = automatic
        ? ReleaseVersion.tryParse(await _read('skipped') ?? '')
        : null;
    final releases = <dynamic>[];
    for (var page = 1; page <= 5; page++) {
      final response = await _request.dio.getUri<List<dynamic>>(
        (_testFeedUri?.resolve('/releases.json') ??
                Uri.https('api.github.com', '/repos/$repository/releases'))
            .replace(queryParameters: {'per_page': '100', 'page': '$page'}),
        options: Options(
          responseType: ResponseType.json,
          receiveTimeout: const Duration(seconds: 20),
        ),
      );
      final list = response.data ?? [];
      releases.addAll(list);
      if (list.length < 100) break;
    }
    final tag = newestConcordTag(releases, channel: channel, asset: asset);
    final candidate = ReleaseVersion.tryParse(tag ?? '');
    return candidate != null &&
            candidate > installed &&
            (skipped == null || candidate > skipped)
        ? tag
        : null;
  }

  Uri _assetUri(String tag, String name) =>
      _testFeedUri?.resolve('/releases/download/$tag/$name') ??
      releaseAssetUri(tag, name);

  Future<UpdateReady> download(String tag) async {
    final asset = _asset;
    if (asset == null || !isConcordReleaseTag(tag)) {
      throw const FormatException('Not an installable Concord update');
    }
    final stage = Directory(p.join((await _root).path, 'stage'));
    if (await stage.exists()) await stage.delete(recursive: true);
    await stage.create();
    String? verifiedSha256;
    final path = await _request.downloadVerifiedRelease(
      tag: tag,
      name: updateAssetName(tag, asset),
      directory: stage.path,
      timeout: const Duration(minutes: 10),
      assetUri: _assetUri,
      keepSignedChecksums: _usesLinuxHelper || (_isWindows && _helper != null),
      onVerifiedSha256: (digest) => verifiedSha256 = digest,
    );
    final macos = _macos;
    return UpdateReady(
      tag,
      macos == null ? path : await macos.stage(path, stage.path),
      sha256: macos == null ? verifiedSha256 : null,
    );
  }

  Future<void> _fetchInstalledRelease(
    String source,
    HelperUpdateStatus status,
  ) async {
    final asset = _asset;
    if (asset == null ||
        releaseVersionOfTag(installedTag) != status.installed) {
      return;
    }
    try {
      await _request.downloadVerifiedRelease(
        tag: installedTag,
        name: updateAssetName(installedTag, asset),
        directory: source,
        timeout: installedReleaseTimeout,
        assetUri: _assetUri,
        keepSignedChecksums: true,
      );
    } catch (error) {
      commonPrint.log(
        'Keeping the installed release failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
    }
  }

  Future<String?> rollbackTag() async {
    if (_helper != null && _isLinux) {
      final previous = (await _helperStatus())?.previous;
      if (previous == null) return null;
      final tag = concordTagOfVersion(previous);
      if (!isConcordReleaseTag(tag)) return null;
      final version = ReleaseVersion.tryParse(tag);
      return version != null && version < ReleaseVersion.tryParse(installedTag)!
          ? tag
          : null;
    }
    if (!canInstall) return null;
    if (_helper != null && _isWindows) {
      final previous = (await _helperStatus())?.previous;
      if (previous != null) {
        final tag = concordTagOfVersion(previous);
        if (isConcordReleaseTag(tag)) {
          final version = ReleaseVersion.tryParse(tag);
          if (version != null &&
              version < ReleaseVersion.tryParse(installedTag)!) {
            return tag;
          }
        }
      }
    }
    final macos = _macos;
    final tag = macos == null
        ? await _read('previous')
        : (await retainedMacosApp(await _retain, macos.bundle))?.tag;
    if (tag == null || !isConcordReleaseTag(tag)) return null;
    final version = ReleaseVersion.tryParse(tag)!;
    return version < ReleaseVersion.tryParse(installedTag)! ? tag : null;
  }

  Future<UpdateReady> rollback(String tag) async {
    if (_usesLinuxHelper) {
      return UpdateReady(tag, '');
    }
    if (_isWindows && _helper != null) {
      final status = await _helperStatus();
      if (status?.previous == releaseVersionOfTag(tag)) {
        return UpdateReady(tag, '');
      }
    }
    final macos = _macos;
    if (macos == null) return download(tag);
    final kept = await retainedMacosApp(await _retain, macos.bundle);
    if (kept == null || kept.tag != tag) {
      throw const MacosUpdateException('no retained Concord app');
    }
    return UpdateReady(tag, kept.app);
  }

  Future<bool> install(UpdateReady update) async {
    if (!canInstall || !isConcordReleaseTag(update.tag)) return false;
    if (ReleaseVersion.tryParse(update.tag)! <
        ReleaseVersion.tryParse(installedTag)!) {
      await _write('skipped', installedTag);
    }
    if (_helper case final helper? when _usesLinuxHelper || _isWindows) {
      final status = await _helperStatus();
      if (status != null) {
        final source = update.path.isEmpty ? null : p.dirname(update.path);
        if (source != null && !status.installedRetained) {
          await _fetchInstalledRelease(source, status);
        }
        try {
          await helper.update(
            version: releaseVersionOfTag(update.tag),
            source: source,
            pid: pid,
          );
          return true;
        } on HelperException catch (error) {
          final unavailable =
              error.code == 'notFound' || error.code == 'updateUnavailable';
          if (unavailable) _helperReady = false;
          if (_isLinux || !unavailable || update.path.isEmpty) return false;
        }
      } else if (_isLinux) {
        return false;
      }
    }
    final macos = _macos;
    if (macos != null) {
      return macos.install(
        staged: update.path,
        tag: update.tag,
        marker: (await _file('install-failed')).path,
        retain: await _retain,
        installed: installedTag,
      );
    }
    if (update.path.isEmpty) return false;
    final assetName = p.basename(update.path);
    final verified = update.sha256;
    if (verified == null || verified.isEmpty) {
      await safeDeletePath(update.path);
      throw ReleaseNotVerifiedException(assetName);
    }
    final path = p.dirname(Platform.resolvedExecutable);
    final arguments = windowsUpdateArguments(
      pid,
      user: Platform.environment['USERNAME'] ?? '',
    );
    final launch =
        _launchWindowsVerified ??
        (filePath, args, expectedSha256) => Windows().runasVerified(
          filePath,
          args,
          expectedSha256: expectedSha256,
        );
    return startConcordWindowsUpdate(
      launch: () => launch(update.path, '$arguments "/DIR=$path"', verified),
      recordPrevious: () => _write('previous', installedTag),
      discardUnverified: () => safeDeletePath(update.path),
      assetName: assetName,
    );
  }

  Future<bool> takeFailure() async =>
      _macos != null &&
      await takeMacosInstallFailure((await _file('install-failed')).path) !=
          null;
}
