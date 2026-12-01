import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/activity_reading.dart';
import '../models/sensor_reading.dart';
import 'kick_history_service.dart';
import 'maternal_sleep_service.dart';
import 'sleep_history_service.dart';

class ChatMessage {
  const ChatMessage({
    required this.text,
    required this.isUser,
    required this.timestamp,
  });

  final String text;
  final bool isUser;
  final DateTime timestamp;
}

class AmmaContextSnapshot {
  const AmmaContextSnapshot({
    required this.kickSummary,
    required this.sleepReport,
    required this.weekSleepStats,
    required this.latestReading,
    required this.latestActivity,
    required this.isBleMode,
  });

  final KickHistorySummary kickSummary;
  final MaternalSleepReport sleepReport;
  final SleepPeriodStats weekSleepStats;
  final SensorReading? latestReading;
  final ActivityReading? latestActivity;
  final bool isBleMode;
}

class AmmaAssistantService {
  AmmaAssistantService({
    http.Client? client,
    this.geminiApiKey = const String.fromEnvironment('GEMINI_API_KEY'),
  }) : _client = client;

  final http.Client? _client;
  final String geminiApiKey;

  static const List<String> quickPrompts = [
    "How are my baby's kicks today?",
    'Summarize my sleep & health score',
    'What is my current posture?',
    'When should I call my doctor?',
  ];

  Future<String> reply(
    String userMessage,
    AmmaContextSnapshot ctx,
  ) async {
    final trimmed = userMessage.trim();
    if (trimmed.isEmpty) {
      return 'Please type a question about your kicks, sleep score, posture, or belt telemetry.';
    }

    if (geminiApiKey.isNotEmpty) {
      try {
        final cloudReply = await _queryGemini(trimmed, ctx);
        if (cloudReply != null && cloudReply.isNotEmpty) {
          return cloudReply;
        }
      } catch (_) {
        // Fall back gracefully to local context-aware assistant
      }
    }

    return _localReply(trimmed, ctx);
  }

  Future<String?> _queryGemini(
    String question,
    AmmaContextSnapshot ctx,
  ) async {
    final client = _client ?? http.Client();
    final shouldClose = _client == null;
    try {
      final uri = Uri.https(
        'generativelanguage.googleapis.com',
        '/v1beta/models/gemini-2.5-flash:generateContent',
        {'key': geminiApiKey},
      );

      final systemContext =
          'You are AMMA Care Assistant, a concise, reassuring maternal wellness '
          'assistant for an engineering research prototype. Never diagnose; remind '
          'users to contact their obstetrician/maternity triage for reduced fetal '
          'movement or urgent symptoms.\n'
          'Current telemetry:\n'
          '- Kicks today: ${ctx.kickSummary.todayKicks}, Past 7d: ${ctx.kickSummary.weekKicks}\n'
          '- Sleep score: ${ctx.sleepReport.scoreDisplay} (${ctx.sleepReport.clinicalRating})\n'
          '- In-window points: +${ctx.sleepReport.positivePoints}, Off-hours points: ${ctx.sleepReport.negativePoints}\n'
          '- Outside-hours sleep: ${ctx.sleepReport.offScheduleSleepHours.toStringAsFixed(1)}h\n'
          '- Latest posture/activity: ${ctx.latestActivity?.activity.displayLabel ?? ctx.sleepReport.currentActivityState}';

      final response = await client
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': '$systemContext\n\nUser question: $question'},
                  ],
                },
              ],
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      final candidates = decoded['candidates'] as List?;
      final text = candidates?.first?['content']?['parts']?.first?['text'];
      return text is String ? text.trim() : null;
    } finally {
      if (shouldClose) client.close();
    }
  }

  String _localReply(String message, AmmaContextSnapshot ctx) {
    final q = message.toLowerCase();

    // 1. Urgent / Red-flag symptoms always take highest priority
    if (_containsAny(q, [
      'bleed',
      'pain',
      'cramp',
      'fever',
      'dizzy',
      'reduced',
      'stopped moving',
      'no movement',
      'emergency',
      'doctor',
      'hospital',
      'call',
    ])) {
      return 'If you notice a significant reduction or sudden stop in your baby\'s movements, vaginal bleeding, severe abdominal pain, fever, or fluid leakage, contact your obstetrician, midwife, or maternity emergency triage immediately.\n\n'
          'AMMA is a research prototype and should never replace clinical assessment or your own perception of fetal movement.';
    }

    // 2. Kick count / fetal movement queries
    if (_containsAny(q, ['kick', 'movement', 'fetal', 'baby', 'cardiff', 'count'])) {
      final k = ctx.kickSummary;
      return 'Fetal Movement Summary:\n'
          '• Today: ${k.todayKicks} candidate kicks\n'
          '• Past 7 days: ${k.weekKicks} kicks\n'
          '• Past 30 days: ${k.monthKicks} kicks\n'
          '• Mother resting: ${k.restingPercentage.toStringAsFixed(0)}%\n\n'
          'Clinical guide (Cardiff Count-to-Ten): 10 distinct movements within 2 hours during an active window is generally reassuring. If movements feel noticeably reduced, contact your doctor right away.';
    }

    // 3. Sleep & health score queries
    if (_containsAny(q, ['sleep', 'nap', 'rest', 'score', 'health', 'outside', 'night'])) {
      final s = ctx.sleepReport;
      if (!s.hasData) {
        return 'No sleep telemetry has been logged in the current 10 PM – 10 PM cycle yet (belt may be offline).\n\n'
            'Saved 1-Week History (${ctx.weekSleepStats.daysLogged} days): '
            '${ctx.weekSleepStats.inWindowHours.toStringAsFixed(1)}h in-window, '
            '${ctx.weekSleepStats.outsideHours.toStringAsFixed(1)}h outside hours.';
      }
      return 'Sleep & Health Summary:\n'
          '• Health Score: ${s.scoreDisplay} (${s.clinicalRating})\n'
          '• Points: +${s.positivePoints} in-window, ${s.negativePoints} off-hours\n'
          '• Night Sleep (10 PM–7 AM): ${s.nightEpisode.formattedInBedDuration} (${s.nightEpisode.formattedWindow})\n'
          '• Afternoon Nap (1 PM–3 PM): ${s.napEpisode.formattedInBedDuration}\n'
          '• Outside Hours: ${s.offScheduleSleepHours.toStringAsFixed(1)}h\n\n'
          'Tip: Sleeping within 10 PM – 7 AM and 1 PM – 3 PM earns positive points, while sleeping outside those hours deducts points.';
    }

    // 4. Posture / activity classification queries
    if (_containsAny(q, ['posture', 'activity', 'lying', 'sitting', 'standing', 'walking', 'moving'])) {
      final act = ctx.latestActivity;
      if (act != null) {
        return 'Latest ESP32-S3 Classification (Channel 3604886):\n'
            '• Activity: ${act.activity.displayLabel} (${act.activity.shortLabel})\n'
            '• Maternal Motion Flag: ${act.maternalMotionFlag ? "Active" : "Quiet"}\n'
            '• Combined Piezo Events: ${act.combinedEventCount}\n\n'
            'Lying Down classifications during sleep windows are automatically logged into your Sleep Tracker.';
      }
      return 'Current state: ${ctx.sleepReport.currentActivityState} (Posture: ${ctx.sleepReport.posture}). No recent Channel 3604886 classification feed is loaded yet.';
    }

    // 5. Hardware / sensor / connection queries
    if (_containsAny(q, ['sensor', 'belt', 'ble', 'thingspeak', 'channel', 'device', 'piezo'])) {
      final r = ctx.latestReading;
      return 'Telemetry Pipeline:\n'
          '• Mode: ${ctx.isBleMode ? "Direct BLE 5.0 (10 Hz)" : "ThingSpeak Cloud (Ch 3465279 & Ch 3604886)"}\n'
          '• Latest Piezo: PL = ${r?.plRaw?.toStringAsFixed(0) ?? "—"}, PR = ${r?.prRaw?.toStringAsFixed(0) ?? "—"} ADC\n'
          '• You can tune detection thresholds in the Sandbox tab or inspect live feeds in Trends.';
    }

    // Default helpful overview
    return 'Hi! I\'m AMMA Care Assistant. Here\'s your current snapshot:\n'
        '• Today\'s Kicks: ${ctx.kickSummary.todayKicks} (7d: ${ctx.kickSummary.weekKicks})\n'
        '• Sleep Health Score: ${ctx.sleepReport.scoreDisplay}\n'
        '• Activity: ${ctx.latestActivity?.activity.displayLabel ?? ctx.sleepReport.currentActivityState}\n\n'
        'Ask me about your kick count, sleep score, outside-hours sleep, posture, or when to contact your doctor.';
  }

  static bool _containsAny(String text, List<String> keywords) {
    for (final k in keywords) {
      if (text.contains(k)) return true;
    }
    return false;
  }
}
