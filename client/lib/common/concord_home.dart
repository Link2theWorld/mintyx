import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

String concordPowerShellPath(String? systemRoot) => p.windows.join(
  systemRoot != null && RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(systemRoot)
      ? systemRoot
      : r'C:\Windows',
  'System32',
  'WindowsPowerShell',
  'v1.0',
  'powershell.exe',
);

final _libc = DynamicLibrary.process();
final _chmod = Platform.isMacOS || Platform.isIOS
    ? _libc.lookupFunction<
        Int Function(Pointer<Utf8>, Uint16),
        int Function(Pointer<Utf8>, int)
      >('chmod')
    : _libc.lookupFunction<
        Int Function(Pointer<Utf8>, Uint32),
        int Function(Pointer<Utf8>, int)
      >('chmod');

const _sensitiveHomeFiles = [
  'database.sqlite',
  'database.sqlite-wal',
  'database.sqlite-shm',
  'database.sqlite-journal',
  'shared_preferences.json',
  'config.yaml',
  'mintyx_known_hosts.json',
];

void _chmodBestEffort(String path, int mode, FileSystemEntityType expected) {
  if (FileSystemEntity.typeSync(path, followLinks: false) != expected) {
    return;
  }
  using((arena) => _chmod(path.toNativeUtf8(allocator: arena), mode));
}

void _tightenUnixHomeEntries(Directory home) {
  final profilesDir = p.join(home.path, 'profiles');
  if (FileSystemEntity.typeSync(profilesDir, followLinks: false) ==
      FileSystemEntityType.directory) {
    _chmodBestEffort(profilesDir, 0x1c0, FileSystemEntityType.directory);
    try {
      for (final entity in Directory(
        profilesDir,
      ).listSync(followLinks: false)) {
        if (entity is File && entity.path.endsWith('.yaml')) {
          using(
            (arena) =>
                _chmod(entity.path.toNativeUtf8(allocator: arena), 0x180),
          );
        }
      }
    } on FileSystemException {
      // Directory itself is already 0700.
    }
  }
  for (final name in _sensitiveHomeFiles) {
    _chmodBestEffort(p.join(home.path, name), 0x180, FileSystemEntityType.file);
  }
}

/// The Helper runs the Core as SYSTEM on Windows, so that account gets in too.
/// `Set-Acl` would not load in a session started from PowerShell 7, which
/// passes its own module path on.
Future<void> protectAppHome(Directory home) async {
  if (Platform.isAndroid || Platform.isIOS) {
    return;
  }
  if (Platform.isWindows) {
    final exitCode = (await Process.run(
      concordPowerShellPath(Platform.environment['SystemRoot']),
      [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        r'''
$ErrorActionPreference = 'Stop'
$acl = [System.Security.AccessControl.DirectorySecurity]::new()
$acl.SetAccessRuleProtection($true, $false)
$user = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
$system = [System.Security.Principal.SecurityIdentifier]::new('S-1-5-18')
foreach ($sid in $user, $system) {
  $acl.AddAccessRule([System.Security.AccessControl.FileSystemAccessRule]::new(
    $sid, 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow'))
}
[System.IO.Directory]::SetAccessControl($env:MYNTRA_CONCORD_SESSION_HOME, $acl)
''',
      ],
      environment: {'MYNTRA_CONCORD_SESSION_HOME': home.path},
    )).exitCode;
    if (exitCode != 0) {
      throw const FileSystemException('Could not protect app home');
    }
    return;
  }
  final exitCode = using(
    (arena) => _chmod(home.path.toNativeUtf8(allocator: arena), 0x1c0),
  );
  if (exitCode != 0) {
    throw const FileSystemException('Could not protect app home');
  }
  _tightenUnixHomeEntries(home);
}

Future<void> protectConcordHome(Directory home) => protectAppHome(home);
