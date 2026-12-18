import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'steps.dart';

const macosSigningIdentityVariable = 'MYNTRA_MACOS_SIGNING_IDENTITY';
const macosNotaryProfileVariable = 'MYNTRA_MACOS_NOTARY_PROFILE';
const macosKeychainVariable = 'MYNTRA_MACOS_KEYCHAIN';

/// The entitlements the app is signed with; `flutter build` signs it ad hoc
/// with `get-task-allow` added, which notarization refuses.
const macosEntitlementsPath = 'macos/Runner/Release.entitlements';

/// The Developer ID identity that signs the app and its disk image, and the
/// `notarytool store-credentials` profile that notarizes the image.
///
/// Without them the app keeps the ad hoc signature `flutter build` gives it,
/// and Gatekeeper refuses it once it is downloaded.
class MacosSigning {
  const MacosSigning({
    required this.identity,
    required this.notaryProfile,
    this.keychain,
  });

  /// A codesigning identity's name or SHA-1 hash.
  final String identity;

  final String notaryProfile;

  /// The keychain holding the identity and the profile; codesign and
  /// notarytool search their defaults without it.
  final String? keychain;

  /// Gatekeeper refuses a Developer ID app that is not notarized, and the
  /// notary service refuses one that is not signed, so it takes both or none.
  static MacosSigning? fromEnvironment(Map<String, String> environment) {
    String? read(String name) {
      final value = environment[name]?.trim();
      return value == null || value.isEmpty ? null : value;
    }

    final identity = read(macosSigningIdentityVariable);
    final profile = read(macosNotaryProfileVariable);
    if (identity == null && profile == null) return null;
    if (identity == null || profile == null) {
      throw PackageError(
        '${identity == null ? macosSigningIdentityVariable : macosNotaryProfileVariable} '
        'is not set: a Developer ID build needs $macosSigningIdentityVariable '
        'and $macosNotaryProfileVariable together',
      );
    }
    return MacosSigning(
      identity: identity,
      notaryProfile: profile,
      keychain: read(macosKeychainVariable),
    );
  }

  List<String> get _keychain => [
    if (keychain case final path?) ...['--keychain', path],
  ];

  List<String> get _profile => [
    '--keychain-profile',
    notaryProfile,
    ..._keychain,
  ];

  /// Notarization requires the secure timestamp, and the hardened runtime on
  /// all code; a disk image is not code.
  Command sign(
    String path, {
    bool hardenedRuntime = true,
    String? identifier,
    String? entitlements,
  }) {
    return Command('codesign', [
      '--force',
      '--timestamp',
      if (hardenedRuntime) ...['--options', 'runtime'],
      if (identifier != null) ...['--identifier', identifier],
      if (entitlements != null) ...['--entitlements', entitlements],
      ..._keychain,
      '--sign',
      identity,
      path,
    ]);
  }

  /// Signs the code inside [app] first, since the app's own signature seals
  /// theirs, then has codesign check the whole bundle.
  Future<void> signApp(String app, {required String entitlements}) async {
    final info = p.join(app, 'Contents', 'Info.plist');
    Future<String> read(String key) {
      return capture('plutil', ['-extract', key, 'raw', '-o', '-', info]);
    }

    final bundleId = await read('CFBundleIdentifier');
    final code = nestedCode(app, executable: await read('CFBundleExecutable'));
    for (final framework in code.frameworks) {
      await sign(framework).run(verbose: false);
    }
    // The Go linker's ad hoc signature names the Core after its hash, a new
    // identity each build.
    for (final program in code.programs) {
      await sign(
        program,
        identifier: '$bundleId.${p.basename(program)}',
      ).run(verbose: false);
    }
    await sign(app, entitlements: entitlements).run(verbose: false);
    await Command('codesign', [
      '--verify',
      '--deep',
      '--strict',
      '--verbose=2',
      app,
    ]).run(verbose: false);
  }

  /// Fails with the notary log when the service does not accept [path].
  Future<void> notarize(String path) async {
    final arguments = [
      'notarytool',
      'submit',
      path,
      ..._profile,
      '--wait',
      '--timeout',
      '1h',
      '--output-format',
      'json',
    ];
    stdout.writeln('\$ xcrun ${arguments.join(' ')}');
    final result = await Process.run('xcrun', arguments, stdoutEncoding: utf8);
    final output = (result.stdout as String).trim();
    stdout.writeln(output);
    final submission = notarySubmission(output);
    if (submission?.status == 'Accepted') return;
    if (submission?.id case final id?) {
      final log = await Process.run('xcrun', [
        'notarytool',
        'log',
        id,
        ..._profile,
      ]);
      stdout.writeln(log.stdout);
    }
    throw PackageError(
      'notarytool left ${p.basename(path)} '
      '${submission?.status ?? 'unsubmitted'} (exit ${result.exitCode}): '
      '${(result.stderr as String).trim()}',
    );
  }
}

/// The id and status of a `notarytool submit --output-format json` result.
({String? id, String? status})? notarySubmission(String output) {
  for (final line in output.split('\n').reversed) {
    final Object? json;
    try {
      json = jsonDecode(line.trim());
    } on FormatException {
      continue;
    }
    if (json is Map<String, dynamic>) {
      return (id: json['id'] as String?, status: json['status'] as String?);
    }
  }
  return null;
}

/// The code inside [app] its own signature seals: each framework and dylib
/// in `Contents/Frameworks`, and each program in `Contents/MacOS` but the main
/// one, the Core among them.
({List<String> frameworks, List<String> programs}) nestedCode(
  String app, {
  required String executable,
}) {
  List<String> sorted(String relative, bool Function(FileSystemEntity) keep) {
    final directory = Directory(p.join(app, relative));
    if (!directory.existsSync()) return const [];
    return directory.listSync().where(keep).map((e) => e.path).toList()..sort();
  }

  return (
    frameworks: sorted(
      'Contents/Frameworks',
      (entity) =>
          const {'.framework', '.dylib'}.contains(p.extension(entity.path)),
    ),
    programs: sorted(
      'Contents/MacOS',
      (entity) => entity is File && p.basename(entity.path) != executable,
    ),
  );
}
