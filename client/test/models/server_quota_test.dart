import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const gb = 1024 * 1024 * 1024;

  group('ServerQuota', () {
    test('a period runs from the reset day to the same day next month', () {
      const quota = ServerQuota(resetDay: 15, limitGb: 500);
      final now = DateTime(2026, 3, 20, 9);

      expect(quota.periodStart(now), DateTime(2026, 3, 15));
      expect(quota.nextReset(now), DateTime(2026, 4, 15));
      expect(quota.daysToReset(now), 26);
    });

    test('before the reset day the period began last month', () {
      const quota = ServerQuota(resetDay: 15, limitGb: 500);
      final now = DateTime(2026, 1, 10);

      expect(quota.periodStart(now), DateTime(2025, 12, 15));
      expect(quota.nextReset(now), DateTime(2026, 1, 15));
    });

    test('a month without the reset day resets on its last day', () {
      const quota = ServerQuota(resetDay: 31, limitGb: 500);

      expect(quota.periodStart(DateTime(2026, 3, 1)), DateTime(2026, 2, 28));
      expect(quota.nextReset(DateTime(2026, 3, 1)), DateTime(2026, 3, 31));
      expect(quota.nextReset(DateTime(2026, 4, 1)), DateTime(2026, 4, 30));
      expect(quota.periodStart(DateTime(2028, 3, 1)), DateTime(2028, 2, 29));
    });

    test('the reset day itself starts the new period', () {
      const quota = ServerQuota(resetDay: 5, limitGb: 10);

      expect(quota.periodStart(DateTime(2026, 6, 5)), DateTime(2026, 6, 5));
      expect(quota.daysToReset(DateTime(2026, 7, 4, 23)), 1);
    });

    test('counts calendar days across a daylight saving transition', () {
      const quota = ServerQuota(resetDay: 9, limitGb: 10);

      expect(quota.daysToReset(DateTime(2026, 3, 8, 12)), 1);
    });

    test('bytes count on the day they moved, even when read after the '
        'reset', () {
      final quota = const ServerQuota(resetDay: 1, limitGb: 10).add({
        DateTime(2026, 5, 31, 23, 45): 9 * gb,
        DateTime(2026, 6, 1, 0, 15): 100,
      });

      expect(quota.usedAt(DateTime(2026, 5, 31, 23, 59)), 9 * gb);
      expect(quota.shareAt(DateTime(2026, 5, 31, 23, 59)), closeTo(0.9, 1e-9));
      expect(quota.usedAt(DateTime(2026, 6, 2)), 100);
      expect(
        quota.add({DateTime(2026, 6, 3): 50}).usedAt(DateTime(2026, 6, 3)),
        150,
      );
    });

    test('a new reset day keeps the bytes from after it', () {
      final quota = const ServerQuota(
        resetDay: 1,
        limitGb: 10,
      ).add({DateTime(2026, 5, 10): 2 * gb, DateTime(2026, 5, 18): 3 * gb});
      final now = DateTime(2026, 5, 20);

      expect(quota.usedAt(now), 5 * gb);
      expect(quota.copyWith(resetDay: 15).usedAt(now), 3 * gb);
    });

    test('drops days older than two months', () {
      final quota = const ServerQuota(
        resetDay: 1,
        limitGb: 10,
      ).add({DateTime(2026, 1, 5): 7}).add({DateTime(2026, 4, 1): 8});

      expect(quota.days, {'2026-04-01': 8});
    });

    test('the share stops at the whole allowance', () {
      final quota = const ServerQuota(
        resetDay: 1,
        limitGb: 1,
      ).add({DateTime(2026, 5, 1): 3 * gb});

      expect(quota.shareAt(DateTime(2026, 5, 2)), 1);
      expect(quota.usedGbAt(DateTime(2026, 5, 2)), 3);
    });

    test('survives a round trip through JSON', () {
      final quota = const ServerQuota(
        resetDay: 9,
        limitGb: 2.5,
      ).add({DateTime(2026, 5, 9, 8, 30): 42});

      expect(ServerQuota.fromJson(quota.toJson()), quota);
    });
  });
}
