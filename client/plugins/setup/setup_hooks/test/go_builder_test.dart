import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:setup_hooks/src/go_builder.dart';
import 'package:setup_hooks/src/target.dart';
import 'package:test/test.dart';

void main() {
  group('goEnvironment', () {
    test('points cgo at the macOS SDK for a darwin target', () {
      for (final target in [Target.macosArm64, Target.macosAmd64]) {
        expect(goEnvironment(target, macosSdkPath: () => '/sdk'), {
          'GOOS': 'darwin',
          'GOARCH': target.goarch,
          'CGO_ENABLED': '1',
          'SDKROOT': '/sdk',
        });
      }
    });

    test('leaves SDKROOT unset when no macOS SDK is found', () {
      expect(goEnvironment(Target.macosArm64, macosSdkPath: () => null), {
        'GOOS': 'darwin',
        'GOARCH': 'arm64',
        'CGO_ENABLED': '1',
      });
    });

    test('looks for no macOS SDK outside darwin', () {
      for (final target in [Target.windowsAmd64, Target.linuxArm64]) {
        expect(
          goEnvironment(
            target,
            macosSdkPath: () => fail('looked for a macOS SDK for $target'),
          ),
          {'GOOS': target.goos, 'GOARCH': target.goarch, 'CGO_ENABLED': '0'},
        );
      }
    });
  });

  group('xcrunMacosSdkPath', () {
    test('finds the C headers cgo includes', () {
      final sdk = xcrunMacosSdkPath();

      expect(sdk, isNotNull);
      expect(
        File(p.join(sdk!, 'usr', 'include', 'stdlib.h')).existsSync(),
        isTrue,
      );
    }, testOn: 'mac-os');

    test('is null off macOS', () {
      expect(xcrunMacosSdkPath(), isNull);
    }, testOn: '!mac-os');
  });
}
