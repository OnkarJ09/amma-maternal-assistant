import 'package:amma_app/models/activity_reading.dart';
import 'package:amma_app/services/maternal_sleep_service.dart';
import 'package:amma_app/services/sleep_history_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('SleepHistoryService', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('persists sleep history across restarts and aggregates Today / 1W / 1M', () async {
      final service1 = SleepHistoryService();
      const sleepSvc = MaternalSleepService();

      // Day 1 (5 days ago): 8h night + 1h outside-hours sleep
      final day1Night = DateTime(2026, 11, 26, 22, 30);
      final day1Outside = DateTime(2026, 11, 27, 16, 0);
      final reportDay1 = sleepSvc.calculateFromReadings(
        const [],
        activityReadings: [
          ...List.generate(
            8,
            (i) => ActivityReading(
              entryId: i + 1,
              timestamp: day1Night.add(Duration(hours: i)),
              activity: MaternalActivity.lying,
              maternalMotionFlag: false,
              leftEventFlag: false,
              rightEventFlag: false,
              combinedEventFlag: false,
              combinedEventCount: 0,
            ),
          ),
          ...List.generate(
            4,
            (i) => ActivityReading(
              entryId: 20 + i,
              timestamp: day1Outside.add(Duration(minutes: i * 20)),
              activity: MaternalActivity.lying,
              maternalMotionFlag: false,
              leftEventFlag: false,
              rightEventFlag: false,
              combinedEventFlag: false,
              combinedEventCount: 0,
            ),
          ),
        ],
        referenceTime: DateTime(2026, 11, 27, 18, 0),
      );
      await service1.recordReport(reportDay1, now: DateTime(2026, 11, 27, 18, 0));

      // Day 2 (20 days ago, outside 1W but inside 1M): 2h outside-hours only
      final oldDay = DateTime(2026, 11, 12, 9, 0);
      final reportOld = sleepSvc.calculateFromReadings(
        const [],
        activityReadings: List.generate(
          5,
          (i) => ActivityReading(
            entryId: 50 + i,
            timestamp: oldDay.add(Duration(minutes: i * 30)),
            activity: MaternalActivity.lying,
            maternalMotionFlag: false,
            leftEventFlag: false,
            rightEventFlag: false,
            combinedEventFlag: false,
            combinedEventCount: 0,
          ),
        ),
        referenceTime: DateTime(2026, 11, 12, 12, 0),
      );
      await service1.recordReport(reportOld, now: DateTime(2026, 11, 12, 12, 0));

      // Simulate app restart with a fresh SleepHistoryService instance
      final service2 = SleepHistoryService();
      await service2.load();

      expect(service2.allRecords.length, 2);

      final ref = DateTime(2026, 12, 1, 18, 0);
      final todayStats = service2.getStats(SleepHistoryPeriod.today, referenceTime: ref);
      final weekStats = service2.getStats(SleepHistoryPeriod.week, referenceTime: ref);
      final monthStats = service2.getStats(SleepHistoryPeriod.month, referenceTime: ref);

      expect(todayStats.daysLogged, 0);
      expect(weekStats.daysLogged, 1);
      expect(weekStats.inWindowHours, greaterThan(6.0));
      expect(weekStats.outsideHours, closeTo(1.0, 0.05));

      expect(monthStats.daysLogged, 2);
      expect(monthStats.outsideHours, closeTo(3.0, 0.1));
    });

    test('persists log entry limit preferences across restarts', () async {
      final service1 = SleepHistoryService();
      await service1.setLogLimit(SleepHistoryService.activityLogLimitKey, 30);
      await service1.setLogLimit(SleepHistoryService.sandboxLogLimitKey, 0);

      final service2 = SleepHistoryService();
      expect(
        await service2.getLogLimit(SleepHistoryService.activityLogLimitKey),
        30,
      );
      expect(
        await service2.getLogLimit(SleepHistoryService.sandboxLogLimitKey),
        0,
      );
    });
  });
}
