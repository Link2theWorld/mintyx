import 'dart:io';

import 'package:fl_clash/common/concord_home.dart';
import 'package:fl_clash/common/path.dart';

/// Resolves every directory [appPath] hands out to [root].
Future<void> useAppPaths(
  Directory root, {
  Future<void> Function(Directory)? protectHome,
}) {
  Future<Directory> resolve() async => root;
  AppPath.supportDirectory = resolve;
  AppPath.temporaryDirectory = resolve;
  AppPath.cacheDirectory = resolve;
  AppPath.downloadDirectory = resolve;
  AppPath.protectHome =
      protectHome ?? (Platform.isWindows ? _noopProtectHome : protectAppHome);
  return appPath.rebind();
}

Future<void> _noopProtectHome(Directory _) async {}
