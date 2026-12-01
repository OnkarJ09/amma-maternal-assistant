import 'dart:math';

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

class _Intent {
  const _Intent({
    required this.id,
    required this.keywords,
    this.phrases = const [],
    this.priority = 1,
    required this.builder,
  });

  final String id;
  final List<String> keywords;
  final List<String> phrases;
  final int priority;
  final String Function(AmmaContextSnapshot ctx, DateTime now) builder;
}

/// Purely on-device maternal wellness and telemetry assistant.
/// Uses no external APIs; combines token/fuzzy matching, follow-up context,
/// circadian timing, and live belt telemetry.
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
    List<ChatMessage> history = const [],
  }) async {
    final trimmed = userMessage.trim();
    if (trimmed.isEmpty) {
      return 'Please type a question about pregnancy wellness, nutrition, kicks, sleep, posture, or belt telemetry.';
    }
    return _localReply(trimmed, ctx, now ?? DateTime.now(), history);
  }

  String _localReply(
    String message,
    AmmaContextSnapshot ctx,
    DateTime now,
    List<ChatMessage> history,
  ) {
    final normalized = message.toLowerCase().replaceAll(RegExp(r"[^\w\s']"), ' ');
    final tokens = normalized
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();

    // Handle follow-up queries ("why?", "tell me more", "what else?", "details")
    if (_isFollowUp(normalized, tokens) && history.isNotEmpty) {
      final lastUserMsg = _findPreviousUserQuestion(history, message);
      if (lastUserMsg != null) {
        final baseMatch = _scoreIntents(lastUserMsg.toLowerCase(), lastUserMsg.toLowerCase().split(RegExp(r'\s+')));
        if (baseMatch != null) {
          return _followUpFor(baseMatch.id, ctx, now);
        }
      }
    }

    final best = _scoreIntents(normalized, tokens);
    if (best != null) {
      return best.builder(ctx, now);
    }

    // Helpful fallback when question is outside maternal/AMMA topics
    return 'I\'m an offline, on-device maternal wellness & telemetry assistant (no external AI APIs), so I may not have an answer for "${message.trim()}".\n\n'
        'I can help you with:\n'
        '• Baby\'s kicks & Cardiff Count-to-Ten\n'
        '• Sleep score, naps & outside-hours tracking\n'
        '• What to eat/drink at any hour & foods to avoid\n'
        '• Heartburn, back pain, swelling, Braxton Hicks & stress\n'
        '• Posture, belt setup, Trends, Sandbox & PDF export\n\n'
        'Your current snapshot: ${ctx.kickSummary.todayKicks} kicks today • Sleep score: ${ctx.sleepReport.scoreDisplay}.';
  }

  _Intent? _scoreIntents(String normalized, List<String> tokens) {
    final intents = _buildIntents();
    _Intent? bestIntent;
    double bestScore = 0.0;

    for (final intent in intents) {
      double score = 0.0;

      for (final phrase in intent.phrases) {
        if (normalized.contains(phrase)) {
          score += 4.5 + intent.priority;
        }
      }

      for (final kw in intent.keywords) {
        if (kw.contains(' ')) {
          if (normalized.contains(kw)) score += 3.5;
          continue;
        }
        var matched = false;
        for (final token in tokens) {
          if (token == kw) {
            score += 3.0;
            matched = true;
            break;
          } else if (token.length >= 4 && kw.length >= 4 &&
              (token.startsWith(kw) || kw.startsWith(token))) {
            score += 2.2;
            matched = true;
            break;
          } else if (token.length >= 5 && kw.length >= 5 &&
              _editDistance(token, kw) <= 1) {
            score += 1.8;
            matched = true;
            break;
          }
        }
        if (matched && intent.priority > 1) {
          score += intent.priority * 0.5;
        }
      }

      if (score > bestScore) {
        bestScore = score;
        bestIntent = intent;
      }
    }

    return bestScore >= 1.8 ? bestIntent : null;
  }

  static bool _isFollowUp(String normalized, List<String> tokens) {
    if (tokens.length > 5) return false;
    const phrases = [
      'tell me more',
      'what else',
      'more details',
      'explain more',
      'why',
      'how',
      'more',
      'elaborate',
    ];
    return phrases.any((p) => normalized == p || normalized.startsWith('$p '));
  }

  static String? _findPreviousUserQuestion(
    List<ChatMessage> history,
    String currentMessage,
  ) {
    for (var i = history.length - 1; i >= 0; i--) {
      final msg = history[i];
      if (msg.isUser && msg.text.trim() != currentMessage.trim()) {
        return msg.text;
      }
    }
    return null;
  }

  static int _editDistance(String a, String b) {
    if ((a.length - b.length).abs() > 2) return 99;
    final dp = List.generate(
      a.length + 1,
      (i) => List<int>.filled(b.length + 1, 0),
    );
    for (var i = 0; i <= a.length; i++) {
      dp[i][0] = i;
    }
    for (var j = 0; j <= b.length; j++) {
      dp[0][j] = j;
    }
    for (var i = 1; i <= a.length; i++) {
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        dp[i][j] = min(
          min(dp[i - 1][j] + 1, dp[i][j - 1] + 1),
          dp[i - 1][j - 1] + cost,
        );
      }
    }
    return dp[a.length][b.length];
  }

  String _followUpFor(String intentId, AmmaContextSnapshot ctx, DateTime now) {
    switch (intentId) {
      case 'kicks':
        return 'More about fetal kick tracking:\n'
            '• Babies often move most after meals, cold drinks, or in the evening when you rest.\n'
            '• If your baby seems quiet, try drinking cool water, resting on your left side, and counting for 1–2 hours.\n'
            '• Remember: AMMA counts candidate piezo spikes when you are still; your own perception always comes first.';
      case 'sleep':
        return 'How AMMA calculates your Sleep Health Score:\n'
            '• Positive points (+): Sleeping during Night Sleep (10 PM – 7 AM) and Afternoon Nap (1 PM – 3 PM), plus stillness quality.\n'
            '• Negative points (-): Sleeping outside those hours (7 AM – 1 PM or 3 PM – 10 PM) deducts points so your circadian rhythm stays protected.\n'
            '• 1-Week Saved Total: ${ctx.weekSleepStats.inWindowHours.toStringAsFixed(1)}h in-window, ${ctx.weekSleepStats.outsideHours.toStringAsFixed(1)}h outside hours.';
      case 'nutrition':
        return 'Key Pregnancy Nutrition Nutrients:\n'
            '• Iron + Vitamin C (spinach, lentils, citrus) supports healthy blood volume.\n'
            '• Calcium + Vitamin D (milk, yogurt, ragi, paneer) supports fetal bones.\n'
            '• Folate & DHA (nuts, seeds, leafy greens) support brain & neural development.\n'
            '• Small, frequent meals help keep blood sugar steady and prevent heartburn.';
      default:
        return 'Would you like me to check your live telemetry (kicks, sleep score, posture) or give guidance on another pregnancy topic like nutrition, sleep position, or when to call your doctor?';
    }
  }

  List<_Intent> _buildIntents() {
    return [
      _Intent(
        id: 'urgent',
        priority: 3,
        phrases: [
          'stopped moving',
          'not moving',
          'no movement',
          'moving less',
          'reduced movement',
          'water broke',
          'fluid leak',
          'severe pain',
          'sharp pain',
          'blurred vision',
          'call doctor',
          'see a doctor',
          'go to hospital',
        ],
        keywords: [
          'bleeding',
          'bleed',
          'spotting',
          'fever',
          'dizzy',
          'faint',
          'vision',
          'blurry',
          'emergency',
          'hospital',
          'doctor',
          'triage',
          'urgent',
          'reduced',
        ],
        builder: (_, __) =>
            'If you notice a significant reduction or sudden stop in your baby\'s movements, vaginal bleeding/spotting, severe abdominal pain, fever, blurred vision, severe headache, sudden facial/hand swelling, or fluid leakage, contact your obstetrician, midwife, or maternity emergency triage immediately.\n\n'
            'AMMA is a research prototype and must never replace clinical assessment or your own perception of fetal movement.',
      ),
      _Intent(
        id: 'greeting',
        phrases: [
          'good morning',
          'good afternoon',
          'good evening',
          'good night',
          'how are you',
          'who are you',
          'what can you do',
          'help me',
        ],
        keywords: ['hi', 'hello', 'hey', 'namaste', 'thanks', 'thank', 'bye'],
        builder: (ctx, now) {
          final h = now.hour;
          final greeting = h < 12
              ? 'Good morning!'
              : (h < 17 ? 'Good afternoon!' : 'Good evening!');
          return '$greeting I\'m AMMA Care Assistant (100% on-device).\n\n'
              'Here is your live check-in:\n'
              '• Kicks today: ${ctx.kickSummary.todayKicks} (7d: ${ctx.kickSummary.weekKicks})\n'
              '• Sleep score: ${ctx.sleepReport.scoreDisplay}\n'
              '• Current activity: ${ctx.latestActivity?.activity.displayLabel ?? ctx.sleepReport.currentActivityState}\n\n'
              'You can ask me anything about pregnancy food/drinks, sleep, posture, symptoms, kicks, or how to use the app.';
        },
      ),
      _Intent(
        id: 'avoid_food',
        priority: 2,
        phrases: [
          'what not to eat',
          'foods to avoid',
          'can i drink coffee',
          'can i drink tea',
          'green tea',
          'eat sushi',
          'eat raw',
          'eat papaya',
          'eat pineapple',
          'safe to eat',
        ],
        keywords: [
          'avoid',
          'caffeine',
          'coffee',
          'alcohol',
          'wine',
          'sushi',
          'raw',
          'mercury',
          'papaya',
          'pineapple',
          'unpasteurized',
          'soft cheese',
          'smoking',
        ],
        builder: (_, __) =>
            'Pregnancy Food & Drink Safety:\n'
            '• Avoid raw or undercooked meat/eggs/fish (like raw sushi), unpasteurized dairy/juices, high-mercury fish (shark, swordfish, king mackerel), and alcohol.\n'
            '• Caffeine: Keep total caffeine under ~200 mg/day (roughly 1 small cup of coffee or 2 cups of mild tea); avoid caffeine in the evening so it doesn\'t disturb sleep.\n'
            '• Wash all fruits and vegetables thoroughly, and check with your doctor about any herbal teas or specific cultural food questions.',
      ),
      _Intent(
        id: 'nutrition',
        priority: 2,
        phrases: [
          'what should i eat',
          'what can i eat',
          'at this hour',
          'right now',
          'bedtime snack',
          'midnight snack',
          'healthy snack',
        ],
        keywords: [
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
          'craving',
          'fruit',
          'milk',
          'protein',
          'oats',
        ],
        builder: _nutritionReply,
      ),
      _Intent(
        id: 'hydration',
        phrases: ['how much water', 'coconut water'],
        keywords: ['water', 'drink', 'hydrat', 'hydration', 'thirsty', 'juice', 'electrolyte', 'dehydrated'],
        builder: (_, __) =>
            'Pregnancy Hydration Guide:\n'
            '• Aim for roughly 8–12 glasses (2–2.5 L) of fluids daily, sipping steadily rather than chugging all at once.\n'
            '• Good options: plain water, coconut water, buttermilk (chaas), lemon water, or clear soups.\n'
            '• Pale yellow urine is a good sign of hydration; dehydration can trigger Braxton Hicks tightenings and fatigue.',
      ),
      _Intent(
        id: 'supplements',
        phrases: ['can i take', 'which tablet', 'pain killer', 'folic acid'],
        keywords: [
          'vitamin',
          'prenatal',
          'folate',
          'folic',
          'iron',
          'calcium',
          'supplement',
          'medicine',
          'medication',
          'tablet',
          'pill',
          'paracetamol',
          'ibuprofen',
          'antibiotic',
          'dha',
          'omega',
        ],
        builder: (_, __) =>
            'Prenatal Supplements & Medications:\n'
            '• Standard prenatal care commonly includes folic acid, iron, calcium, and vitamin D as prescribed by your doctor.\n'
            '• Tip: Iron absorbs better with vitamin C (like orange/lemon) and shouldn\'t be taken at the exact same time as calcium or milk.\n'
            '• Medication safety: Always confirm with your obstetrician before taking any over-the-counter painkiller (avoid NSAIDs like ibuprofen unless specifically directed by your doctor).',
      ),
      _Intent(
        id: 'hiccups',
        phrases: ['baby hiccup', 'fetal hiccup', 'rhythmic movement'],
        keywords: ['hiccup', 'hiccups', 'rhythmic', 'twitch', 'pulsing'],
        builder: (_, __) =>
            'Fetal Hiccups:\n'
            '• Gentle, rhythmic, repetitive taps lasting a few minutes are very often fetal hiccups—a normal sign of your baby practicing breathing reflexes in the third trimester.\n'
            '• Hiccups are usually not counted as separate kicks in Cardiff counting, though your piezo sensors may still pick up the tiny rhythmic pulses.',
      ),
      _Intent(
        id: 'kicks',
        priority: 2,
        phrases: ['count to ten', 'fetal movement', 'baby movement', 'kick count', 'how many kicks'],
        keywords: ['kick', 'kicks', 'movement', 'fetal', 'baby', 'cardiff', 'count', 'flutter', 'roll'],
        builder: (ctx, _) {
          final k = ctx.kickSummary;
          return 'Fetal Movement Summary:\n'
              '• Today: ${k.todayKicks} candidate kicks\n'
              '• Past 7 days: ${k.weekKicks} kicks\n'
              '• Past 30 days: ${k.monthKicks} kicks\n'
              '• Mother resting: ${k.restingPercentage.toStringAsFixed(0)}%\n\n'
              'Clinical guide (Cardiff Count-to-Ten): 10 distinct movements within 2 hours during an active window is generally reassuring. If movements feel noticeably reduced, contact your doctor right away.';
        },
      ),
      _Intent(
        id: 'sleep_position',
        phrases: ['how should i sleep', 'sleep position', 'which side', 'sleep on my back', 'left side'],
        keywords: ['side', 'pillow', 'supine', 'position', 'sleeping position'],
        builder: (_, __) =>
            'Best Third-Trimester Sleep Position:\n'
            '• Sleeping on your side—especially your **left side**—improves blood flow to the placenta and kidneys and reduces pressure on major blood vessels.\n'
            '• Tuck a pillow between your knees and a small wedge under your bump or behind your back so you stay comfortable.\n'
            '• Avoid lying flat on your back for prolonged periods in late pregnancy; if you wake up on your back, simply roll back onto your side.',
      ),
      _Intent(
        id: 'sleep',
        priority: 2,
        phrases: ['sleep score', 'health score', 'outside hours', 'sleep history', 'can not sleep', "can't sleep"],
        keywords: [
          'sleep',
          'nap',
          'rest',
          'score',
          'health',
          'outside',
          'insomnia',
          'circadian',
          'negative',
          'points',
          'night',
        ],
        builder: (ctx, _) {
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
              'Tip: Sleeping in 10 PM–7 AM and 1 PM–3 PM earns positive points; sleeping outside those hours deducts points.';
        },
      ),
      _Intent(
        id: 'posture',
        phrases: ['current posture', 'what am i doing', 'activity log'],
        keywords: ['posture', 'activity', 'lying', 'sitting', 'standing', 'walking', 'moving', 'classification'],
        builder: (ctx, _) {
          final act = ctx.latestActivity;
          if (act != null) {
            return 'Latest ESP32-S3 Classification (Channel 3604886):\n'
                '• Activity: ${act.activity.displayLabel} (${act.activity.shortLabel})\n'
                '• Maternal Motion Flag: ${act.maternalMotionFlag ? "Active" : "Quiet"}\n'
                '• Combined Piezo Events: ${act.combinedEventCount}\n\n'
                'Lying Down classifications during sleep windows are logged automatically into your Sleep Tracker.';
          }
          return 'Current state: ${ctx.sleepReport.currentActivityState} (Posture: ${ctx.sleepReport.posture}). No recent Channel 3604886 classification feed is loaded yet.';
        },
      ),
      _Intent(
        id: 'exercise',
        phrases: ['is walking safe', 'can i exercise', 'prenatal yoga', 'climb stairs'],
        keywords: ['exercise', 'walk', 'yoga', 'workout', 'stretch', 'gym', 'stairs', 'lift', 'squat', 'fitness'],
        builder: (_, __) =>
            'Safe Movement & Exercise in Pregnancy:\n'
            '• Gentle walking, prenatal yoga, pelvic tilts, and light stretching are usually great for circulation, mood, and labor prep—unless your doctor has advised pelvic rest.\n'
            '• Use the "talk test": you should be able to hold a conversation comfortably while moving.\n'
            '• Avoid heavy lifting, high-impact sports, or exercises flat on your back, and stop immediately if you feel dizzy, breathless, or experience pain.',
      ),
      _Intent(
        id: 'reflux',
        keywords: ['heartburn', 'reflux', 'acidity', 'nausea', 'vomit', 'indigestion', 'gas', 'bloat'],
        builder: (ctx, _) {
          final lyingNote = ctx.latestActivity?.activity == MaternalActivity.lying
              ? 'Since you are currently lying down, propping your upper body slightly or resting on your left side can ease reflux.\n\n'
              : '';
          return '${lyingNote}Third-Trimester Reflux & Nausea Tips:\n'
              '• Eat smaller, more frequent meals rather than large heavy ones.\n'
              '• Stay upright for 30–45 minutes after eating before lying flat.\n'
              '• Choose bland, low-acid foods (oatmeal, banana, yogurt, crackers, ginger) and ask your doctor before using antacids.';
        },
      ),
      _Intent(
        id: 'comfort',
        keywords: ['back', 'pelvic', 'hip', 'sciatica', 'cramp', 'cramps', 'swell', 'swelling', 'edema', 'ache', 'rib', 'fatigue', 'tired'],
        builder: (_, __) =>
            'Third-Trimester Comfort & Swelling Tips:\n'
            '• Back/pelvic pain: Rest on your left side with a pillow between your knees, try gentle cat-cow stretches, or use a warm compress.\n'
            '• Leg cramps & mild ankle swelling: Stretch calves gently before bed, elevate your feet when seated, and stay hydrated.\n'
            '• Warning: Sudden swelling in your face or hands, severe headache, or one-sided calf swelling/pain needs urgent medical review.',
      ),
      _Intent(
        id: 'labor',
        phrases: ['braxton hicks', 'true labor', 'mucus plug', 'due date', 'third trimester'],
        keywords: ['contraction', 'contractions', 'braxton', 'tightening', 'labor', 'delivery', 'trimester', 'week', 'weeks'],
        builder: (_, __) =>
            'Braxton Hicks vs. True Labor:\n'
            '• Braxton Hicks are irregular, mild tightenings that often ease when you hydrate, empty your bladder, or change resting position.\n'
            '• True labor contractions get steadily stronger, longer, and closer together (regular intervals), and don\'t fade with rest.\n'
            '• Call your maternity team if contractions become regular (every 5–10 minutes), painful, or come with water breaking or bleeding.',
      ),
      _Intent(
        id: 'mental_health',
        keywords: ['stress', 'anxious', 'anxiety', 'worried', 'scared', 'nervous', 'mood', 'cry', 'depressed', 'overwhelmed', 'relax', 'calm'],
        builder: (_, __) =>
            'Emotional Wellbeing & Calm:\n'
            '• Feeling anxious or overwhelmed in pregnancy—especially in the third trimester—is very common.\n'
            '• Try 4-7-8 breathing (inhale 4s, hold 7s, exhale 8s), a short gentle walk, or resting quietly while focusing on your baby\'s movements.\n'
            '• Please share persistent sadness, panic, or overwhelm with your partner, family, or obstetrician—support is always available.',
      ),
      _Intent(
        id: 'travel',
        keywords: ['travel', 'flight', 'fly', 'car', 'drive', 'seatbelt', 'trip'],
        builder: (_, __) =>
            'Pregnancy Travel Tips:\n'
            '• In a car, always place the lap belt **under** your belly across your hips and the shoulder strap between your breasts.\n'
            '• On trips longer than 1–2 hours, take breaks to walk and stretch your legs to support healthy circulation.\n'
            '• For air travel in the third trimester (typically after 32–36 weeks), check airline policies and get clearance from your obstetrician.',
      ),
      _Intent(
        id: 'app_features',
        phrases: ['how to use', 'export pdf', 'copy csv', 'how does this work'],
        keywords: [
          'sensor',
          'belt',
          'ble',
          'bluetooth',
          'thingspeak',
          'channel',
          'device',
          'piezo',
          'sandbox',
          'threshold',
          'calibrat',
          'trend',
          'trends',
          'pdf',
          'csv',
          'export',
          'share',
          'session',
          'history',
          'offline',
          'stale',
        ],
        builder: (ctx, _) {
          final r = ctx.latestReading;
          return 'AMMA App & Belt Guide:\n'
              '• Pipeline: ${ctx.isBleMode ? "Direct BLE 5.0 (10 Hz)" : "ThingSpeak Cloud (Ch 3465279 Sensors + Ch 3604886 Activity)"}\n'
              '• Latest Piezo: PL = ${r?.plRaw?.toStringAsFixed(0) ?? "—"}, PR = ${r?.prRaw?.toStringAsFixed(0) ?? "—"} ADC\n'
              '• Overview: Tracks kicks (Today/1W/1M), Sleep Health (+ve/-ve points & saved history), and Maternal Observation Sessions (exportable as **PDF** or **CSV**).\n'
              '• Trends: Shows raw/filtered sensor charts & the Activity Classification Log.\n'
              '• Sandbox: Lets you tune piezo & maternal motion thresholds and apply them across the app.';
        },
      ),
    ];
  }

  String _nutritionReply(AmmaContextSnapshot ctx, DateTime now) {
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
}
