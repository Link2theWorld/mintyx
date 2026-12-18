import 'package:fl_clash/common/color_seeds.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel = MethodChannel('io.material.plugins/dynamic_color');

void _answer(Future<Object?> Function(MethodCall call) handler) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_channel, handler);
  addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the seeds come from the system palette and accent color', () async {
    final palette = List.generate(13, (tone) => 0xFF000000 + tone);
    _answer(
      (call) async => switch (call.method) {
        'getCorePalette' => palette,
        'getAccentColor' => 0xFF123456,
        _ => null,
      },
    );

    final seeds = await readColorSeeds();

    expect(seeds.lightSeed, Color(palette[4]));
    expect(seeds.darkSeed, Color(palette[8]));
    expect(seeds.accentColor, const Color(0xFF123456));
  });

  test('a platform that answers neither leaves the app color', () async {
    _answer((call) async => null);

    final seeds = await readColorSeeds();

    expect(seeds.lightSeed, isNull);
    expect(seeds.darkSeed, isNull);
    expect(seeds.accentColor, const Color(defaultPrimaryColor));
  });

  test('a failing palette read still keeps the accent color', () async {
    _answer((call) async {
      if (call.method == 'getCorePalette') {
        throw PlatformException(code: 'unavailable');
      }
      return 0xFF654321;
    });

    final seeds = await readColorSeeds();

    expect(seeds.lightSeed, isNull);
    expect(seeds.darkSeed, isNull);
    expect(seeds.accentColor, const Color(0xFF654321));
  });

  test('a failing accent read falls back to the app color', () async {
    _answer((call) async {
      if (call.method == 'getAccentColor') {
        throw PlatformException(code: 'unavailable');
      }
      return null;
    });

    final seeds = await readColorSeeds();

    expect(seeds.accentColor, const Color(defaultPrimaryColor));
  });
}
