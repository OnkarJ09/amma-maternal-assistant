import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'maternal_sleep_service.dart';

enum SleepHistoryPeriod {
  today,
  week,
  month,
}

class DailySleepRecord {
  const DailySleepRecord({
    required this.cycleDateKey,
    required this.cycleStartIso,
    required this.nightHours,
    required this.napHours,
    required this.offScheduleHours,
    required this.actualSleepHours,
    required this.healthScore,
    required this.positivePoints,
    required this.negativePoints,
    required this.updatedAtIso,
  });

  final String cycleDateKey;
  final String cycleStartIso;
  final double nightHours;
  final double napHours;
  final double offScheduleHours;
  final double actualSleepHours;
  final int healthScore;
  final int positivePoints;
  final int negativePoints;
  final String updatedAtIso;

  double get inWindowHours => nightHours + napHours;
  DateTime get cycleStart =>
      DateTime.tryParse(cycleStartIso) ?? DateTime.fromMillisecondsSinceEpoch(0);

  Map<String, dynamic> toJson() => {
        'cycleDateKey': cycleDateKey,
        'cycleStartIso': cycleStartIso,
        'nightHours': nightHours,
        'napHours': napHours,
        'offScheduleHours': offScheduleHours,
        'actualSleepHours': actualSleepHours,
        'healthScore': healthScore,
        'positivePoints': positivePoints,
        'negativePoints': negativePoints,
        'updatedAtIso': updatedAtIso,
      };

  factory DailySleepRecord.fromJson(Map<String, dynamic> json) {
    return DailySleepRecord(
      cycleDateKey: '${json['cycleDateKey'] ?? ''}',
      cycleStartIso: '${json['cycleStartIso'] ?? ''}',
      nightHours: (json['nightHours'] as num?)?.toDouble() ?? 0.0,
      napHours: (json['napHours'] as num?)?.toDouble() ?? 0.0,
      offScheduleHours: (json['offScheduleHours'] as num?)?.toDouble() ?? 0.0,
      actualSleepHours: (json['actualSleepHours'] as num?)?.toDouble() ?? 0.0,
      healthScore: (json['healthScore'] as num?)?.toInt() ?? 0,
      positivePoints: (json['positivePoints'] as num?)?.toInt() ?? 0,
      negativePoints: (json['negativePoints'] as num?)?.toInt() ?? 0,
      updatedAtIso: '${json['updatedAtIso'] ?? ''}',
    );
  }
}

class SleepPeriodStats {
  const SleepPeriodStats({
    required this.inWindowHours,
    required this.outsideHours,
    required this.actualSleepHours,
    required this.averageScore,
    required this.daysLogged,
  });

  final double inWindowHours;
  final double outsideHours;
  final double actualSleepHours;
  final int? averageScore;
  final int daysLogged;
}

class SleepHistoryService {
  SleepHistoryService({SharedPreferences? prefs}) : _prefs = prefs;

  static final SleepHistoryService instance = SleepHistoryService();

  static const String _historyKey = 'amma_sleep_history_v1';
  static const String activityLogLimitKey = 'amma_activity_log_limit';
  static const String sandboxLogLimitKey = 'amma_sandbox_log_limit';

  SharedPreferences? _prefs;
  final Map<String, DailySleepRecord> _cache = {};
  bool _loaded = false;

  Future<SharedPreferences> _getPrefs() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  Future<void> load() async {
    if (_loaded) return;
    final prefs = await _getPrefs();
    final raw = prefs.getString(_historyKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          _cache.clear();
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              final rec = DailySleepRecord.fromJson(item);
              if (rec.cycleDateKey.isNotEmpty) {
                _cache[rec.cycleDateKey] = rec;
              }
            }
          }
        }
      } catch (_) {
        // Ignore corrupted cache and recover cleanly
      }
    }
    _loaded = true;
  }

  static String cycleKeyFor(DateTime cycleStart) {
    final y = cycleStart.year.toString().padLeft(4, '0');
    final m = cycleStart.month.toString().padLeft(2, '0');
    final d = cycleStart.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> recordReport(
    MaternalSleepReport report, {
    DateTime? now,
  }) async {
    if (!report.hasData || report.healthScore == null) return;
    await load();

    final key = cycleKeyFor(report.cycle.startTime);
    final record = DailySleepRecord(
      cycleDateKey: key,
      cycleStartIso: report.cycle.startTime.toIso8601String(),
      nightHours: report.nightSleepHours,
      napHours: report.napHours,
      offScheduleHours: report.offScheduleSleepHours,
      actualSleepHours: report.totalActualSleepHours,
      healthScore: report.healthScore!,
      positivePoints: report.positivePoints,
      negativePoints: report.negativePoints,
      updatedAtIso: (now ?? DateTime.now()).toIso8601String(),
    );

    _cache[key] = record;

    // Keep last 31 cycles
    final sortedKeys = _cache.keys.toList()..sort();
    while (sortedKeys.length > 31) {
      final oldest = sortedKeys.removeAt(0);
      _cache.remove(oldest);
    }

    final prefs = await _getPrefs();
    final encoded = jsonEncode(_cache.values.map((e) => e.toJson()).toList());
    await prefs.setString(_historyKey, encoded);
  }

  List<DailySleepRecord> get allRecords {
    final list = _cache.values.toList()
      ..sort((a, b) => a.cycleDateKey.compareTo(b.cycleDateKey));
    return list;
  }

  SleepPeriodStats getStats(
    SleepHistoryPeriod period, {
    DateTime? referenceTime,
  }) {
    final now = referenceTime ?? DateTime.now();
    final activeCycle = DailySleepCycle.forDateTime(now);
    final activeStart = activeCycle.startTime;

    final int windowDays = switch (period) {
      SleepHistoryPeriod.today => 0,
      SleepHistoryPeriod.week => 6,
      SleepHistoryPeriod.month => 29,
    };

    final cutoff = activeStart.subtract(Duration(days: windowDays));
    final matching = _cache.values.where((r) {
      return !r.cycleStart.isBefore(cutoff) &&
          !r.cycleStart.isAfter(activeStart.add(const Duration(hours: 1)));
    }).toList();

    if (matching.isEmpty) {
      return const SleepPeriodStats(
        inWindowHours: 0.0,
        outsideHours: 0.0,
        actualSleepHours: 0.0,
        averageScore: null,
        daysLogged: 0,
      );
    }

    double inWindow = 0.0;
    double outside = 0.0;
    double actual = 0.0;
    int scoreSum = 0;

    for (final rec in matching) {
      inWindow += rec.inWindowHours;
      outside += rec.offScheduleHours;
      actual += rec.actualSleepHours;
      scoreSum += rec.healthScore;
    }

    return SleepPeriodStats(
      inWindowHours: inWindow,
      outsideHours: outside,
      actualSleepHours: actual,
      averageScore: (scoreSum / matching.length).round(),
      daysLogged: matching.length,
    );
  }

  Future<int> getLogLimit(String key, {int defaultValue = 15}) async {
    final prefs = await _getPrefs();
    return prefs.getInt(key) ?? defaultValue;
  }

  Future<void> setLogLimit(String key, int value) async {
    final prefs = await _getPrefs();
    await prefs.setInt(key, value);
  }
}
