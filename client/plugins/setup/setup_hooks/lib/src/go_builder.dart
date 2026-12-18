import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

import 'build_cache.dart';
import 'error.dart';
import 'fingerprint.dart';
import 'options.dart';
import 'target.dart';
import 'util.dart';

final _log = Logger('go_builder');

class GoBuilder {
  GoBuilder({
    required this.rootDir,
    required this.config,
    required this.cache,
    required this.notice,
    this.harnessInputs = const [],
  });

  final String rootDir;
  final BuildConfig config;
  final BuildCache cache;
  final BuildNotice notice;
  final List<String> harnessInputs;

  static const _mainPackage = './cmd/core';
  static const cronetLibraryName = 'libcronet.dll';
  static const _cronetDigestSymbol = 'core/naive.libcronetSHA256';

  final Map<Target, Future<_CronetLibrary?>> _cronetLibraries = {};

  String get _corePath => p.join(rootDir, config.coreDir);
  String get _outputPath => p.join(rootDir, config.outputDir);

  Future<BuildExecution> build(Target target) async {
    final outDir = p.join(_outputPath, target.platformDir);
    ensureDir(outDir);

    final fileName = '${config.coreName}${target.executableExtension}';
    final outFile = p.join(outDir, fileName);

    return cache.run(
      key: '${target.platformDir}-${target.goarch}-core',
      fingerprint: () => _calculateFingerprint(target),
      primaryOutput: outFile,
      notice: notice,
      build: () async {
        final env = _buildEnvironment(target);
        final cronet = await _cronetLibrary(target);
        _log.info('Building Go core: $target');

        // A failed build must not destroy the previous artifacts.
        final stagingDir = Directory(
          p.join(outDir, '.staging-${target.goarch}-$pid'),
        );
        final staged = p.join(stagingDir.path, fileName);
        try {
          await runCommandStream(
            'go',
            _buildArguments(target, cronet: cronet, outFile: staged),
            workingDirectory: _corePath,
            environment: env,
          );
          replaceFile(staged, outFile);

          _log.info('Built: $outFile');
          if (cronet == null) return [outFile];
          // Written, not copied: a copy keeps the module cache's read-only bit.
          final stagedLibrary = p.join(stagingDir.path, cronetLibraryName);
          File(
            stagedLibrary,
          ).writeAsBytesSync(File(cronet.path).readAsBytesSync());
          final library = p.join(outDir, cronetLibraryName);
          replaceFile(stagedLibrary, library);
          return [outFile, library];
        } finally {
          if (stagingDir.existsSync()) {
            stagingDir.deleteSync(recursive: true);
          }
        }
      },
    );
  }

  Map<String, String> _buildEnvironment(Target target) => goEnvironment(target);

  // Package-level vars in mihomo copy constant.Version during init, so only the
  // linker can set it for every reader.
  static const _versionSymbol = 'github.com/metacubex/mihomo/constant.Version';

  String _ldflags(_CronetLibrary? cronet) => [
    config.goLdflags,
    if (config.coreVersion.isNotEmpty)
      '-X $_versionSymbol=${config.coreVersion}',
    if (cronet != null) '-X $_cronetDigestSymbol=${cronet.sha256}',
  ].join(' ');

  String _tags(Target target) => [
    ...config.tags.split(','),
    ...target.goTags,
  ].map((tag) => tag.trim()).where((tag) => tag.isNotEmpty).join(',');

  List<String> _buildArguments(
    Target target, {
    _CronetLibrary? cronet,
    String? outFile,
  }) => [
    'build',
    '-trimpath',
    '-ldflags=${_ldflags(cronet)}',
    '-tags=${_tags(target)}',
    if (outFile != null) ...['-o', outFile],
    _mainPackage,
  ];

  Future<_CronetLibrary?> _cronetLibrary(Target target) {
    if (!target.shipsCronetLibrary) return Future.value();
    return _cronetLibraries[target] ??= _downloadCronetLibrary(target);
  }

  /// The Core checks the library against this digest before loading it.
  Future<_CronetLibrary> _downloadCronetLibrary(Target target) async {
    final result = runCommand(
      'go',
      ['mod', 'download', '-json', target.cronetModule],
      workingDirectory: _corePath,
      environment: _buildEnvironment(target),
    );
    final module = jsonDecode(result.stdout as String) as Map<String, dynamic>;
    final dir = module['Dir'] as String?;
    if (dir == null || dir.isEmpty) {
      throw BuildException(
        'go mod download gave no directory for ${target.cronetModule}',
      );
    }
    final path = p.join(dir, cronetLibraryName);
    return _CronetLibrary(path: path, sha256: await calcSha256(path));
  }

  Future<Fingerprint> _calculateFingerprint(Target target) async {
    final env = _buildEnvironment(target);
    final cronet = await _cronetLibrary(target);
    final builder = FingerprintBuilder(rootDir: rootDir)
      ..addValue('cache_schema', BuildCache.schemaVersion)
      ..addValue('kind', 'go-core')
      ..addValue('target', {'goos': target.goos, 'goarch': target.goarch})
      ..addValue('config', config.toFingerprintMap())
      ..addValue('environment', env)
      ..addValue('arguments', _buildArguments(target, cronet: cronet));

    final goEnvResult = runCommand(
      'go',
      [
        'env',
        '-json',
        'GOVERSION',
        'GOTOOLCHAIN',
        'GOFLAGS',
        'GOEXPERIMENT',
        'GOAMD64',
        'GOARM',
        'GO386',
        'GOMIPS',
        'GOMIPS64',
        'CGO_CFLAGS',
        'CGO_CPPFLAGS',
        'CGO_CXXFLAGS',
        'CGO_LDFLAGS',
        'GOWORK',
        'GOENV',
      ],
      workingDirectory: _corePath,
      environment: env,
    );
    final goEnv = jsonDecode((goEnvResult.stdout as String).trim());
    builder.addValue('go_env', goEnv);

    final inputs = _resolveGoInputs(target, env);
    final goWork = (goEnv as Map<String, dynamic>)['GOWORK'];
    if (goWork is String && goWork.isNotEmpty && goWork != 'off') {
      inputs.add(goWork);
      final goWorkSum = p.join(p.dirname(goWork), 'go.work.sum');
      if (File(goWorkSum).existsSync()) inputs.add(goWorkSum);
    }
    inputs.addAll(harnessInputs);

    builder.addFiles(inputs);
    return builder.finishWithInputs();
  }

  Set<String> _resolveGoInputs(Target target, Map<String, String> environment) {
    const template =
        r'''{{range .GoFiles}}{{$.Dir}}/{{.}}{{"\n"}}{{end}}{{range .CgoFiles}}{{$.Dir}}/{{.}}{{"\n"}}{{end}}{{range .CFiles}}{{$.Dir}}/{{.}}{{"\n"}}{{end}}{{range .CXXFiles}}{{$.Dir}}/{{.}}{{"\n"}}{{end}}{{range .MFiles}}{{$.Dir}}/{{.}}{{"\n"}}{{end}}{{range .HFiles}}{{$.Dir}}/{{.}}{{"\n"}}{{end}}{{range .FFiles}}{{$.Dir}}/{{.}}{{"\n"}}{{end}}{{range .SFiles}}{{$.Dir}}/{{.}}{{"\n"}}{{end}}{{range .SwigFiles}}{{$.Dir}}/{{.}}{{"\n"}}{{end}}{{range .SwigCXXFiles}}{{$.Dir}}/{{.}}{{"\n"}}{{end}}{{range .SysoFiles}}{{$.Dir}}/{{.}}{{"\n"}}{{end}}{{range .EmbedFiles}}{{$.Dir}}/{{.}}{{"\n"}}{{end}}{{with .Module}}{{if .GoMod}}{{.GoMod}}{{"\n"}}{{end}}{{end}}''';
    final result = runCommand(
      'go',
      ['list', '-deps', '-tags=${_tags(target)}', '-f', template, _mainPackage],
      workingDirectory: _corePath,
      environment: environment,
    );
    final corePath = p.normalize(p.absolute(_corePath));
    final inputs = <String>{};
    for (final line in (result.stdout as String).split('\n')) {
      final value = line.trim();
      if (value.isEmpty) continue;
      final filePath = p.normalize(
        p.absolute(p.isAbsolute(value) ? value : p.join(_corePath, value)),
      );
      if (!p.isWithin(corePath, filePath) && !p.equals(corePath, filePath)) {
        continue;
      }
      if (!File(filePath).existsSync()) continue;
      inputs.add(filePath);
      if (p.basename(filePath) == 'go.mod') {
        final goSum = p.join(p.dirname(filePath), 'go.sum');
        if (File(goSum).existsSync()) inputs.add(goSum);
      }
    }

    for (final name in const ['go.mod', 'go.sum']) {
      final filePath = p.join(_corePath, name);
      if (File(filePath).existsSync()) inputs.add(filePath);
    }
    return inputs;
  }
}

Map<String, String> goEnvironment(
  Target target, {
  String? Function() macosSdkPath = xcrunMacosSdkPath,
}) => {
  'GOOS': target.goos,
  'GOARCH': target.goarch,
  'CGO_ENABLED': target.usesCgo ? '1' : '0',
  if (target.goos == 'darwin') 'SDKROOT': ?macosSdkPath(),
};

/// hooks_runner drops SDKROOT, without which cgo's clang finds no C headers.
String? xcrunMacosSdkPath() {
  if (!Platform.isMacOS) return null;
  try {
    final result = runCommand('xcrun', ['--sdk', 'macosx', '--show-sdk-path']);
    final path = (result.stdout as String).trim();
    if (path.isNotEmpty) return path;
    _log.warning('xcrun gave no macOS SDK path');
  } on CommandFailedException catch (error) {
    _log.warning('No macOS SDK from xcrun: $error');
  } on ProcessException catch (error) {
    _log.warning('Cannot run xcrun: ${error.message}');
  }
  return null;
}

final class _CronetLibrary {
  const _CronetLibrary({required this.path, required this.sha256});

  final String path;
  final String sha256;
}
