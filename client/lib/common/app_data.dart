import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/database/database.dart';
import 'package:fl_clash/database/usage.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:path/path.dart' show equals;

Future<void> clearAppData() async {
  await preferences.clearPreferences();
  for (final close in [database.close, usageDatabase.close]) {
    try {
      await close();
    } catch (error) {
      // Drift rethrows a failed open from close; that file still has to go.
      commonPrint.log(
        'close database failed: $error',
        logLevel: LogLevel.warning,
      );
    }
  }
  if (appPath.isConcord) {
    await clearConcordData(appPath);
    return;
  }
  for (final path in [
    await appPath.databasePath,
    await appPath.usageDatabasePath,
  ]) {
    await File(path).safeDelete(recursive: true);
    await File('$path-wal').safeDelete(recursive: true);
    await File('$path-shm').safeDelete(recursive: true);
  }
  await Directory(await appPath.profilesPath).safeDelete(recursive: true);
}

Future<void> clearConcordData(AppPath paths) async {
  if (!paths.isConcord) {
    throw ArgumentError('Expected Concord application paths');
  }
  final lock = await paths.lockFilePath;
  final root = Directory(await paths.homeDirPath);
  await for (final entry in root.list(followLinks: false)) {
    if (!equals(entry.path, lock)) await entry.safeDelete(recursive: true);
  }
}
