import 'package:fl_clash/common/auto_update.dart';
import 'package:fl_clash/common/release_version.dart';
import 'package:flutter_test/flutter_test.dart';

ReleaseVersion _v(String tag) => ReleaseVersion.tryParse(tag)!;

void main() {
  group('autoUpdateStep', () {
    test('does nothing on its own when turned off', () {
      for (final selfUpdatable in [true, false]) {
        expect(
          autoUpdateStep(enabled: false, selfUpdatable: selfUpdatable),
          AutoUpdateStep.none,
        );
      }
    });

    test('downloads for a build it can replace', () {
      expect(
        autoUpdateStep(enabled: true, selfUpdatable: true),
        AutoUpdateStep.download,
      );
    });

    test('a portable build keeps the prompt to the release page', () {
      expect(
        autoUpdateStep(enabled: true, selfUpdatable: false),
        AutoUpdateStep.notify,
      );
    });
  });

  group('readyUpdateStep', () {
    test('installs at once while the window is hidden', () {
      expect(
        readyUpdateStep(
          unattended: true,
          windowVisible: false,
          deferred: false,
        ),
        ReadyUpdateStep.installNow,
      );
    });

    test('counts down while the window is in view', () {
      expect(
        readyUpdateStep(unattended: true, windowVisible: true, deferred: false),
        ReadyUpdateStep.countDown,
      );
    });

    test('waits for the quit once deferred', () {
      for (final visible in [true, false]) {
        expect(
          readyUpdateStep(
            unattended: true,
            windowVisible: visible,
            deferred: true,
          ),
          ReadyUpdateStep.onExit,
        );
      }
    });

    test('asks where installing needs the user', () {
      for (final visible in [true, false]) {
        for (final deferred in [true, false]) {
          expect(
            readyUpdateStep(
              unattended: false,
              windowVisible: visible,
              deferred: deferred,
            ),
            ReadyUpdateStep.ask,
          );
        }
      }
    });
  });

  test('a rollback skips the release it left until a newer one', () {
    final skipped = _v('v1.0.1');

    expect(skipsRelease(_v('v1.0.1'), skipped), isTrue);
    expect(skipsRelease(_v('v1.0.0'), skipped), isTrue);
    expect(skipsRelease(_v('v1.0.2'), skipped), isFalse);
    expect(skipsRelease(_v('v1.0.1+2'), skipped), isFalse);
    expect(skipsRelease(_v('v1.0.1'), null), isFalse);
  });

  group('rollbackTarget', () {
    test('offers the kept release older than the installed one', () {
      final kept = _v('v1.0.0');

      expect(rollbackTarget(installed: _v('v1.0.1'), retained: kept), kept);
    });

    test('offers nothing newer, equal or missing', () {
      final installed = _v('v1.0.1');

      expect(rollbackTarget(installed: installed, retained: null), isNull);
      expect(
        rollbackTarget(installed: installed, retained: _v('v1.0.1')),
        isNull,
      );
      expect(
        rollbackTarget(installed: installed, retained: _v('v1.0.2')),
        isNull,
      );
    });

    test('offers nothing from before the floor', () {
      final installed = _v('v1.0.1');

      for (final tag in ['v0.9.8', 'v0.9.9-pre.1']) {
        expect(
          rollbackTarget(installed: installed, retained: _v(tag)),
          isNull,
          reason: tag,
        );
      }
      expect(
        rollbackTarget(installed: installed, retained: rollbackFloor),
        rollbackFloor,
      );
    });
  });
}
