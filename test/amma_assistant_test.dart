import 'dart:convert';

import 'package:amma_app/main.dart';
import 'package:amma_app/models/activity_reading.dart';
import 'package:amma_app/services/amma_assistant_service.dart';
import 'package:amma_app/services/kick_history_service.dart';
import 'package:amma_app/services/maternal_sleep_service.dart';
import 'package:amma_app/services/sleep_history_service.dart';
import 'package:amma_app/services/thingspeak_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('AmmaAssistantService', () {
    const assistant = AmmaAssistantService();
    final ctx = AmmaContextSnapshot(
      kickSummary: const KickHistorySummary(
        todayKicks: 6,
        weekKicks: 42,
        monthKicks: 150,
        dailyCounts7Days: [5, 6, 7, 4, 8, 6, 6],
        dayLabels7Days: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Today'],
        recentKicks: [],
        restingPercentage: 88.0,
        totalStreamKicks: 42,
      ),
      sleepReport: const MaternalSleepService().getClinicalSleepReport(),
      weekSleepStats: const SleepPeriodStats(
        inWindowHours: 48.0,
        outsideHours: 1.5,
        actualSleepHours: 44.0,
        averageScore: 86,
        daysLogged: 6,
      ),
      latestReading: null,
      latestActivity: ActivityReading(
        entryId: 1,
        timestamp: DateTime(2026, 12, 1, 22, 0),
        activity: MaternalActivity.lying,
        maternalMotionFlag: false,
        leftEventFlag: false,
        rightEventFlag: false,
        combinedEventFlag: false,
        combinedEventCount: 2,
      ),
      isBleMode: false,
    );

    test('answers kick, sleep, nutrition, posture, and urgent safety queries', () async {
      final kickReply = await assistant.reply("How are my baby's kicks today?", ctx);
      expect(kickReply, contains('Today: 6 candidate kicks'));
      expect(kickReply, contains('Past 7 days: 42 kicks'));

      final foodReply = await assistant.reply(
        'what should I eat at this hour?',
        ctx,
        now: DateTime(2026, 12, 1, 22, 54),
      );
      expect(foodReply, contains('late evening / bedtime'));
      expect(foodReply, contains('reflux-friendly'));

      final sleepReply = await assistant.reply('Summarize my sleep score', ctx);
      expect(sleepReply, contains('Health Score: 98'));
      expect(sleepReply, contains('+98 in-window'));

      final postureReply = await assistant.reply('What is my current posture?', ctx);
      expect(postureReply, contains('Lying Down (LYING)'));

      final urgentReply = await assistant.reply('Baby stopped moving, when to call doctor?', ctx);
      expect(urgentReply, contains('maternity emergency triage immediately'));

      final greetingReply = await assistant.reply('Hello!', ctx);
      expect(greetingReply, contains('100% on-device'));

      final avoidFoodReply = await assistant.reply('Can I drink coffee or eat raw sushi?', ctx);
      expect(avoidFoodReply, contains('Pregnancy Food & Drink Safety'));

      final exerciseReply = await assistant.reply('Is walking or prenatal yoga safe?', ctx);
      expect(exerciseReply, contains('Safe Movement & Exercise'));

      final sleepPosReply = await assistant.reply('Which side should I sleep on?', ctx);
      expect(sleepPosReply, contains('left side'));

      final hiccupReply = await assistant.reply('Why is my baby having rhythmic hiccups?', ctx);
      expect(hiccupReply, contains('Fetal Hiccups'));

      final appReply = await assistant.reply('How do I export pdf report?', ctx);
      expect(appReply, contains('AMMA App & Belt Guide'));

      final followUpReply = await assistant.reply(
        'tell me more',
        ctx,
        history: [
          ChatMessage(text: 'Summarize my sleep score', isUser: true, timestamp: DateTime(2026, 12, 1, 23, 0)),
        ],
      );
      expect(followUpReply, contains('How AMMA calculates your Sleep Health Score'));
    });
  });

  testWidgets('AMMA AI FAB opens AmmaChatSheet and responds to prompts',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final mockClient = MockClient(
      (_) async => http.Response(jsonEncode({'feeds': []}), 200),
    );
    final service = ThingSpeakService(client: mockClient);

    await tester.pumpWidget(AmmaApp(service: service));
    await tester.pumpAndSettle();

    expect(find.text('AMMA AI'), findsOneWidget);
    await tester.tap(find.text('AMMA AI'));
    await tester.pumpAndSettle();

    expect(find.text('AMMA Care Assistant'), findsOneWidget);

    await tester.tap(find.text("How are my baby's kicks today?"));
    await tester.pumpAndSettle();

    expect(find.textContaining('Fetal Movement Summary:'), findsOneWidget);

    // Close chat sheet and reopen: previous messages should still be there
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AMMA AI'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Fetal Movement Summary:'), findsOneWidget);
  });
}
