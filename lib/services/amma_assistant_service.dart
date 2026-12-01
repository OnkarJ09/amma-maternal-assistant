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

/// Purely on-device maternal wellness and telemetry assistant.
/// Uses no external LLM APIs; combines live belt telemetry, circadian timing,
/// and third-trimester maternal guidance.
class AmmaAssistantService {
  const AmmaAssistantService();

  static const List<String> quickPrompts = [
    "How are my baby's kicks today?",
    'What should I eat right now?',
    'Summarize my sleep & health score',
    'What is my current posture?',
    'When should I call my doctor?',
  ];

  Future<String> reply(
    String userMessage,
    AmmaContextSnapshot ctx, {
    DateTime? now,
  }) async {
    final trimmed = userMessage.trim();
    if (trimmed.isEmpty) {
      return 'Please type a question about your kicks, nutrition, sleep score, posture, or belt telemetry.';
    }
    return _localReply(trimmed, ctx, now ?? DateTime.now());
  }

  String _localReply(String message, AmmaContextSnapshot ctx, DateTime now) {
    final q = message.toLowerCase();

    // 1. Urgent / Red-flag symptoms always take highest priority
    if (_containsAny(q, [
      'bleed',
      'severe pain',
      'sharp pain',
      'fever',
      'dizzy',
      'vision',
      'blurry',
      'headache',
      'water broke',
      'fluid leak',
      'reduced',
      'stopped moving',
      'no movement',
      'emergency',
      'doctor',
      'hospital',
      'call',
    ])) {
      return 'If you notice a significant reduction or sudden stop in your baby\'s movements, vaginal bleeding, severe abdominal pain, fever, blurred vision, sudden facial/hand swelling, or fluid leakage, contact your obstetrician, midwife, or maternity emergency triage immediately.\n\n'
          'AMMA is a research prototype and should never replace clinical assessment or your own perception of fetal movement.';
    }

    // 2. Nutrition / Eating / Hydration (time-of-day aware)
    if (_containsAny(q, [
      'eat',
      'food',
      'snack',
      'meal',
      'hungry',
      'diet',
      'breakfast',
      'lunch',
      'dinner',
      'nutrition',
      'drink',
      'water',
      'hydrat',
      'coffee',
      'tea',
      'caffeine',
    ])) {
      return _nutritionReply(now, ctx);
    }

    // 3. Heartburn / Acid Reflux / Nausea
    if (_containsAny(q, ['heartburn', 'reflux', 'acidity', 'nausea', 'vomit', 'indigestion'])) {
      final lyingNote = ctx.latestActivity?.activity == MaternalActivity.lying
          ? 'Since you are currently lying down, propping your upper body slightly or resting on your left side can also ease reflux.\n\n'
          : '';
      return '${lyingNote}Third-Trimester Reflux & Nausea Tips:\n'
          '• Eat smaller, more frequent meals rather than large ones.\n'
          '• Stay upright for 30–45 minutes after eating before lying flat.\n'
          '• Favor bland, low-acid foods (oatmeal, banana, plain yogurt, crackers, ginger tea) and avoid spicy, fried, or citrus foods late in the evening.\n'
          '• Ask your obstetrician before taking any antacids.';
    }

    // 4. Back pain / Swelling / Leg cramps / Comfort
    if (_containsAny(q, ['back', 'cramp', 'swell', 'ache', 'tired', 'fatigue', 'comfort', 'pillow'])) {
      return 'Third-Trimester Comfort Tips:\n'
          '• Rest on your left side with a pillow between your knees and under your belly to relieve lower-back pressure.\n'
          '• Elevate your feet when sitting and stay hydrated to help reduce mild ankle swelling.\n'
          '• Gentle calf stretches before bed can help prevent leg cramps.\n\n'
          'Note: Sudden swelling in your face or hands, or severe one-sided leg pain, should be checked by your doctor right away.';
    }

    // 5. Contractions / Braxton Hicks
    if (_containsAny(q, ['contraction', 'braxton', 'tightening', 'labor'])) {
      return 'Braxton Hicks vs. True Labor:\n'
          '• Braxton Hicks are usually irregular, mild tightenings that often ease if you change position, rest, or drink water.\n'
          '• True labor contractions grow progressively stronger, closer together, and more regular over time.\n\n'
          'If contractions become regular (e.g., every 5–10 minutes), painful, or are accompanied by fluid leakage or bleeding, call your maternity team.';
    }

    // 6. Kick count / fetal movement queries
    if (_containsAny(q, ['kick', 'movement', 'fetal', 'baby', 'cardiff', 'count'])) {
      final k = ctx.kickSummary;
      return 'Fetal Movement Summary:\n'
          '• Today: ${k.todayKicks} candidate kicks\n'
          '• Past 7 days: ${k.weekKicks} kicks\n'
          '• Past 30 days: ${k.monthKicks} kicks\n'
          '• Mother resting: ${k.restingPercentage.toStringAsFixed(0)}%\n\n'
          'Clinical guide (Cardiff Count-to-Ten): 10 distinct movements within 2 hours during an active window is generally reassuring. If movements feel noticeably reduced, contact your doctor right away.';
    }

    // 7. Sleep & health score queries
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

    // 8. Posture / activity classification queries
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

    // 9. Hardware / sensor / connection queries
    if (_containsAny(q, ['sensor', 'belt', 'ble', 'thingspeak', 'channel', 'device', 'piezo'])) {
      final r = ctx.latestReading;
      return 'Telemetry Pipeline:\n'
          '• Mode: ${ctx.isBleMode ? "Direct BLE 5.0 (10 Hz)" : "ThingSpeak Cloud (Ch 3465279 & Ch 3604886)"}\n'
          '• Latest Piezo: PL = ${r?.plRaw?.toStringAsFixed(0) ?? "—"}, PR = ${r?.prRaw?.toStringAsFixed(0) ?? "—"} ADC\n'
          '• You can tune detection thresholds in the Sandbox tab or inspect live feeds in Trends.';
    }

    // Default helpful overview
    return 'Hi! I\'m AMMA Care Assistant (on-device). Here\'s your current snapshot:\n'
        '• Today\'s Kicks: ${ctx.kickSummary.todayKicks} (7d: ${ctx.kickSummary.weekKicks})\n'
        '• Sleep Health Score: ${ctx.sleepReport.scoreDisplay}\n'
        '• Activity: ${ctx.latestActivity?.activity.displayLabel ?? ctx.sleepReport.currentActivityState}\n\n'
        'You can ask me about your kick count, what to eat right now, sleep score, posture, heartburn/back comfort, or when to call your doctor.';
  }

  String _nutritionReply(DateTime now, AmmaContextSnapshot ctx) {
    final h = now.hour;
    final timeBucket = h >= 21 || h < 5
        ? 'late evening / bedtime'
        : (h < 11
            ? 'morning'
            : (h < 16 ? 'afternoon' : 'evening'));

    final suggestions = switch (timeBucket) {
      'late evening / bedtime' =>
        '• Light, reflux-friendly bedtime snacks: warm milk or plain yogurt with a few oats/almonds, a banana, whole-grain crackers with peanut butter, or a small bowl of oatmeal.\n'
            '• Avoid heavy, spicy, fried, or sugary foods and caffeine right before sleep so you don\'t trigger heartburn or disrupt your 10 PM – 7 AM sleep window.',
      'morning' =>
        '• Balanced breakfast ideas: oats or whole-grain toast with eggs or paneer/tofu, yogurt with berries/nuts, or idli/poha with veggies for steady energy and iron/folate.',
      'afternoon' =>
        '• Steady-energy lunch/snack ideas: dal/lentils, leafy greens, whole grains, grilled protein, curd/yogurt, and a handful of nuts or fresh fruit.',
      _ =>
        '• Light evening snack/dinner ideas: vegetable soup, roasted chickpeas, fruit with nuts, or a balanced plate with protein, fiber, and complex carbs.',
    };

    final postureTip = ctx.latestActivity?.activity == MaternalActivity.lying
        ? '\n• Since you are currently lying down, sit upright for 20–30 minutes after eating to help prevent acid reflux.'
        : '';

    return 'Nutrition Suggestion ($timeBucket):\n'
        '$suggestions$postureTip\n'
        '• Stay hydrated with small sips of water, and follow any personalized diet plan from your obstetrician (especially if managing gestational diabetes or anemia).';
  }

  static bool _containsAny(String text, List<String> keywords) {
    for (final k in keywords) {
      if (text.contains(k)) return true;
    }
    return false;
  }
}
