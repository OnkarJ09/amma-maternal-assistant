import 'package:amma_app/models/activity_reading.dart';
import 'package:amma_app/screens/trends_screen.dart';
import 'package:amma_app/services/sleep_history_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('TrendsScreen renders Activity Classification Log and persists entry dropdown',
      (tester) async {
    SharedPreferences.setMockInitialValues({});

    final activities = List.generate(
      18,
      (i) => ActivityReading(
        entryId: i + 1,
        timestamp: DateTime(2026, 12, 1, 14, 0, 0).add(Duration(seconds: i * 20)),
        activity: i == 17 ? MaternalActivity.lying : MaternalActivity.sitting,
        maternalMotionFlag: false,
        leftEventFlag: i == 17,
        rightEventFlag: false,
        combinedEventFlag: i == 17,
        combinedEventCount: i == 17 ? 3 : 0,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TrendsScreen(
            readings: const [],
            activityReadings: activities,
            onRefresh: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Activity Classification Log'),
      300,
    );

    expect(find.text('Activity Classification Log'), findsOneWidget);
    expect(find.text('LYING'), findsWidgets);
    expect(find.textContaining('CE#3'), findsOneWidget);

    // Change dropdown from default 15 to 10 and verify persistence
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10').last);
    await tester.pumpAndSettle();

    final savedLimit = await SleepHistoryService.instance.getLogLimit(
      SleepHistoryService.activityLogLimitKey,
    );
    expect(savedLimit, 10);
  });
}
