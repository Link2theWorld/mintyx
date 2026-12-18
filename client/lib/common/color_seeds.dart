import 'package:dynamic_color/dynamic_color.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/common/print.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:flutter/painting.dart';

/// A seed the platform cannot give is left to the app's own color.
Future<({Color? lightSeed, Color? darkSeed, Color accentColor})>
readColorSeeds() async {
  final (systemSeeds, accentColor) = await (
    _readOrNull(DynamicColorPlugin.getSystemSeeds, 'core palette'),
    _readOrNull(DynamicColorPlugin.getAccentColor, 'accent color'),
  ).wait;
  return (
    lightSeed: systemSeeds?.light,
    darkSeed: systemSeeds?.dark,
    accentColor: accentColor ?? const Color(defaultPrimaryColor),
  );
}

Future<T?> _readOrNull<T>(Future<T?> Function() read, String name) async {
  try {
    return await read();
  } catch (error) {
    commonPrint.log('Failed to get $name: $error', logLevel: LogLevel.warning);
    return null;
  }
}
