import 'package:amma_app/models/activity_reading.dart';
import 'package:amma_app/screens/sandbox_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('SandboxScreen renders Activity Classification Log with timestamps',
      (tester) async {
    final activities = [
      ActivityReading(
        entryId: 1,
        timestamp: DateTime(2026, 12, 1, 14, 5, 10),
        activity: MaternalActivity.sitting,
        maternalMotionFlag: false,
        leftEventFlag: false,
        rightEventFlag: false,
        combinedEventFlag: false,
        combinedEventCount: 0,
      ),
      ActivityReading(
        entryId: 2,
        timestamp: DateTime(2026, 12, 1, 14, 5, 30),
        activity: MaternalActivity.lying,
        maternalMotionFlag: false,
        leftEventFlag: true,
        rightEventFlag: false,
        combinedEventFlag: true,
        combinedEventCount: 3,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SandboxScreen(
            readings: const [],
            activityReadings: activities,
            onRefresh: () async {},
          ),
        ),
      ),
    );

    await tester.scrollUntilVisible(
      find.text('Activity Classification Log'),
      300,
    );

    expect(find.text('Activity Classification Log'), findsOneWidget);
    expect(find.text('SITTING'), findsOneWidget);
    expect(find.text('LYING'), findsWidgets);
    expect(find.textContaining('2:05:10 PM'), findsOneWidget);
    expect(find.textContaining('2:05:30 PM'), findsOneWidget);
    expect(find.textContaining('CE#3'), findsOneWidget);
  });
}
