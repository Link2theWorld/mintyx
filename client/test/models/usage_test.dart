import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/usage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  UsageSpan spanOf(
    UsagePeriod period,
    int offset,
    DateTime today, [
    int? bar,
  ]) => UsageRange(period, offset, today).spanOf(bar);

  test('a period covers whole days, weeks from Monday on', () {
    final today = DateTime(2026, 12, 26, 15);
    for (final (period, offset, from, to, bars) in [
      (UsagePeriod.day, 0, 20261226, 20261226, 24),
      (UsagePeriod.day, 26, 20261130, 20261130, 24),
      (UsagePeriod.week, 0, 20261221, 20261227, 7),
      (UsagePeriod.week, 3, 20261130, 20261206, 7),
      (UsagePeriod.month, 0, 20261201, 20261231, 31),
      (UsagePeriod.month, 10, 20260201, 20260228, 28),
      (UsagePeriod.month, 12, 20251201, 20251231, 31),
      (UsagePeriod.year, 1, 20250101, 20251231, 12),
    ]) {
      final range = UsageRange(period, offset, today);
      expect(range.spanOf(null), (from: from, to: to, hour: null));
      expect(range.barCount, bars);
    }
    expect(spanOf(UsagePeriod.week, 0, DateTime(2026, 12, 27)).from, 20261221);
  });

  test('a bar covers its own hour, day or month', () {
    final today = DateTime(2026, 3, 9);
    for (final (period, bar, span) in [
      (UsagePeriod.day, 5, (from: 20260309, to: 20260309, hour: 5)),
      (UsagePeriod.week, 6, (from: 20260315, to: 20260315, hour: null)),
      (UsagePeriod.month, 30, (from: 20260331, to: 20260331, hour: null)),
      (UsagePeriod.year, 1, (from: 20260201, to: 20260228, hour: null)),
    ]) {
      expect(spanOf(period, 0, today, bar), span);
    }
  });

  test('an entry of the Core reads as counted, a direct one by its way', () {
    final slot = DateTime(2026, 12, 26, 7, 15);
    final entry = UsageEntry.fromJson({
      'slot': slot.millisecondsSinceEpoch,
      'app': 'curl',
      'domain': 'example.com',
      'host': 'www.example.com',
      'node': 'Tokyo',
      'direct': true,
      'up': 1,
      'down': 2,
    });
    expect(entry.slot, slot);
    expect(
      (entry.app, entry.site, entry.node),
      ('curl', 'example.com', 'DIRECT'),
    );
    expect((entry.up, entry.down), (1, 2));
    expect(UsageEntry.fromJson({'slot': 0}).node, '');
  });
}
