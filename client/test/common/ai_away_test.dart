import 'package:fl_clash/common/ai_away.dart';
import 'package:fl_clash/common/ai_software.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final start = DateTime(2026, 12, 24);
  late AwayWork work;
  late DateTime now;
  late Duration idle;

  setUp(() {
    work = AwayWork();
    now = start;
    idle = Duration.zero;
  });

  void pass(
    int minutes, {
    required bool away,
    List<AiVendor> working = const [AiVendor.claude],
  }) {
    for (var i = 0; i < minutes; i++) {
      now = now.add(const Duration(minutes: 1));
      idle = away ? idle + const Duration(minutes: 1) : Duration.zero;
      work.look(now: now, idle: idle, working: working);
    }
  }

  test('says nothing while the person is there', () {
    pass(300, away: false);
    expect(work.recent(now), isNull);
  });

  test('says nothing of a short break', () {
    pass(60, away: true);
    pass(5, away: false);
    expect(work.recent(now), isNull);
  });

  test('tells the hours, and still does once the person is back', () {
    pass(190, away: true);
    expect(work.recent(now)?.span.inHours, 3);
    pass(30, away: false);
    expect(work.recent(now), (
      vendor: AiVendor.claude,
      span: const Duration(minutes: 181),
    ));
    pass(24 * 60, away: false);
    expect(work.recent(now), isNull);
  });

  test('counts only the time something ran', () {
    pass(80, away: true);
    pass(400, away: true, working: const []);
    expect(work.recent(now)?.span.inHours, 1);
  });

  test('leaves out the hours the computer slept', () {
    pass(80, away: true);
    now = now.add(const Duration(hours: 8));
    idle += const Duration(hours: 8);
    pass(1, away: true);
    expect(work.recent(now)?.span.inHours, 1);
  });

  test('names the vendor that ran longest', () {
    pass(80, away: true);
    pass(100, away: true, working: const [AiVendor.claude, AiVendor.codex]);
    expect(work.recent(now)?.vendor, AiVendor.claude);
  });

  test('a later stretch takes over from a longer earlier one', () {
    pass(300, away: true);
    pass(30, away: false);
    pass(75, away: true, working: const [AiVendor.codex]);
    expect(work.recent(now)?.vendor, AiVendor.codex);
  });

  test('says nothing where the system keeps no idle time', () {
    for (var i = 0; i < 300; i++) {
      now = now.add(const Duration(minutes: 1));
      work.look(now: now, idle: null, working: const [AiVendor.claude]);
    }
    expect(work.recent(now), isNull);
  });

  group('LockedWork', () {
    late LockedWork locked;

    setUp(() {
      locked = LockedWork();
      now = start;
    });

    void step(
      int minutes, {
      required bool isLocked,
      List<AiVendor> working = const [AiVendor.claude],
    }) {
      for (var i = 0; i < minutes; i++) {
        now = now.add(const Duration(minutes: 1));
        locked.look(now: now, isScreenLocked: isLocked, working: working);
      }
    }

    test('says nothing while unlocked or locked for less than 10 minutes', () {
      step(30, isLocked: false);
      step(9, isLocked: true);
      expect(locked.recent(now), isNull);
    });

    test('reports work after 10 minutes locked and remembers after unlock', () {
      step(1, isLocked: false);
      step(12, isLocked: true);
      expect(locked.recent(now), (
        vendor: AiVendor.claude,
        span: const Duration(minutes: 12),
      ));

      step(30, isLocked: false);
      expect(locked.recent(now), (
        vendor: AiVendor.claude,
        span: const Duration(minutes: 12),
      ));

      now = now.add(const Duration(hours: 24));
      expect(locked.recent(now), isNull);
    });

    test('ignores sleep gaps beyond 3 minutes and picks longest vendor', () {
      step(1, isLocked: false);
      step(10, isLocked: true);
      now = now.add(const Duration(hours: 2));
      step(5, isLocked: true, working: const [AiVendor.claude, AiVendor.codex]);
      expect(locked.recent(now), (
        vendor: AiVendor.claude,
        span: const Duration(minutes: 14),
      ));
    });

    test('a newer locked stretch replaces an earlier one', () {
      step(1, isLocked: false);
      step(25, isLocked: true, working: const [AiVendor.claude]);
      step(5, isLocked: false);
      step(12, isLocked: true, working: const [AiVendor.codex]);
      expect(locked.recent(now)?.vendor, AiVendor.codex);
    });
  });
}
