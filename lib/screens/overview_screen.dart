import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/activity_reading.dart';
import '../models/monitoring_session.dart';
import '../models/sensor_reading.dart';
import '../services/calibration_service.dart';
import '../services/kick_history_service.dart';
import '../services/maternal_sleep_service.dart';
import '../services/sleep_history_service.dart';

class OverviewScreen extends StatefulWidget {
  const OverviewScreen({
    super.key,
    required this.readings,
    required this.isLoading,
    required this.error,
    required this.lastFetched,
    required this.onRefresh,
    this.activityReadings = const [],
    this.staleThresholdMinutes = 2,
    this.activeSession,
    this.onStartSession,
    this.onStopSession,
    this.onViewSessionSummary,
    this.onNavigateToSandbox,
    this.calibrationService,
  });

  final List<SensorReading> readings;
  final List<ActivityReading> activityReadings;
  final bool isLoading;
  final String? error;
  final DateTime? lastFetched;
  final Future<void> Function() onRefresh;
  final int staleThresholdMinutes;
  final MonitoringSession? activeSession;
  final VoidCallback? onStartSession;
  final VoidCallback? onStopSession;
  final VoidCallback? onViewSessionSummary;
  final VoidCallback? onNavigateToSandbox;
  final CalibrationService? calibrationService;

  @override
  State<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends State<OverviewScreen> {
  final KickHistoryService _historyService = KickHistoryService();
  KickHistoryPeriod _selectedPeriod = KickHistoryPeriod.day;
  SleepHistoryPeriod _selectedSleepPeriod = SleepHistoryPeriod.today;

  CalibrationService get _calibration =>
      widget.calibrationService ?? CalibrationService.instance;

  @override
  void initState() {
    super.initState();
    _calibration.addListener(_onCalibrationChanged);
    SleepHistoryService.instance.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _calibration.removeListener(_onCalibrationChanged);
    super.dispose();
  }

  void _onCalibrationChanged() {
    if (mounted) setState(() {});
  }

  SensorReading? get _latest => widget.readings.isEmpty ? null : widget.readings.last;

  bool get _isStale {
    final reading = _latest;
    if (reading == null) return true;
    return DateTime.now().difference(reading.timestamp) >
        Duration(minutes: widget.staleThresholdMinutes);
  }

  String _formatStaleDuration(DateTime timestamp) {
    final diff = DateTime.now().difference(timestamp);
    if (diff.inDays > 0) {
      return '${diff.inDays}d ago';
    } else if (diff.inHours > 0) {
      return '${diff.inHours}h ago';
    } else if (diff.inMinutes > 0) {
      return '${diff.inMinutes}m ago';
    } else {
      return '${diff.inSeconds}s ago';
    }
  }

  String _formatVal(double? val, {int decimals = 2}) {
    if (val == null) return '—';
    return val.toStringAsFixed(decimals);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reading = _latest;
    final summary = _historyService.calculateSummary(
      widget.readings,
      piezoThreshold: _calibration.piezoThreshold,
      maternalMotionThreshold: _calibration.motionThreshold,
      enableFiltering: _calibration.enableFiltering,
      enablePiezoGate: _calibration.enablePiezoGate,
      enableMotionGate: _calibration.enableMotionGate,
    );

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      color: const Color(0xFF2F776B),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
        children: [
          _buildHeroHeader(theme),
          const SizedBox(height: 16),
          _buildConnectionBanner(context),
          const SizedBox(height: 12),
          _buildSessionControlCard(context),
          if (widget.error != null) ...[
            const SizedBox(height: 12),
            _buildErrorNotice(context),
          ],
          const SizedBox(height: 16),
          _buildMaternalSleepHealthCard(),
          const SizedBox(height: 16),
          _buildKickActivityCard(summary),
          const SizedBox(height: 20),
          _buildSectionTitle('Live Sensor Readings', 'Spatial arrangement across abdomen'),
          const SizedBox(height: 12),
          _buildMetricsGrid(reading),
          const SizedBox(height: 18),
          _buildDirectionalCard(reading),
          const SizedBox(height: 18),
          _buildMiniTrendCard(),
          const SizedBox(height: 22),
          _buildSafetyNotice(),
          const SizedBox(height: 14),
          Center(
            child: Text(
              widget.lastFetched == null
                  ? 'Connecting to ThingSpeak...'
                  : 'Sync checked at ${DateFormat('h:mm:ss a').format(widget.lastFetched!)}',
              style: const TextStyle(
                color: Color(0xFF73827D),
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKickActivityCard(KickHistorySummary summary) {
    const teal = Color(0xFF2F776B);
    const ink = Color(0xFF183A36);
    const muted = Color(0xFF73827D);
    const mint = Color(0xFFE6F3EE);
    const coral = Color(0xFFC87565);

    int activeCount;
    String periodSubtitle;
    String clinicalBenchmark;
    bool isTargetMet;
    Color indicatorBg;
    Color indicatorColor;
    IconData indicatorIcon;

    final lastTime = summary.lastRecordedTimestamp;
    final int daysSinceLast = lastTime != null
        ? DateTime.now().difference(lastTime).inDays
        : 999;
    final isDeviceOffline = daysSinceLast > 1;

    switch (_selectedPeriod) {
      case KickHistoryPeriod.day:
        activeCount = summary.todayKicks;
        if (activeCount == 0 && isDeviceOffline) {
          periodSubtitle = summary.totalStreamKicks > 0
              ? 'No kicks today (${summary.totalStreamKicks} in stream)'
              : 'No kicks recorded today (Device offline)';
          clinicalBenchmark = summary.totalStreamKicks > 0
              ? 'Wearable inactive today (last logged session had ${summary.totalStreamKicks} kicks under ${_calibration.piezoThreshold.toStringAsFixed(0)} ADC threshold). Switch to Past Week tab to view.'
              : 'Wearable inactive for past ${daysSinceLast}d. Reconnect belt to record today\'s session.';
          isTargetMet = false;
          indicatorBg = const Color(0xFFFFF3E0);
          indicatorColor = const Color(0xFFB77927);
          indicatorIcon = summary.totalStreamKicks > 0
              ? Icons.history_rounded
              : Icons.sensors_off_rounded;
        } else {
          periodSubtitle = 'kicks recorded today';
          isTargetMet = activeCount >= 10;
          clinicalBenchmark = isTargetMet
              ? 'Meets Sadovsky count-to-ten standard (≥ 10 kicks / 2h session)'
              : 'Fewer than 10 kicks today. Continue counting in resting position.';
          indicatorBg = isTargetMet ? mint : const Color(0xFFFFF4E5);
          indicatorColor = isTargetMet ? teal : const Color(0xFFE67E22);
          indicatorIcon = isTargetMet ? Icons.check_circle_rounded : Icons.info_outline_rounded;
        }
        break;
      case KickHistoryPeriod.week:
        activeCount = summary.weekKicks;
        if (activeCount == 0 && isDeviceOffline) {
          periodSubtitle = '0 kicks over past 7 days (Offline)';
          clinicalBenchmark =
              'No wearable sessions logged in the last 7 days. Belt was last active ${daysSinceLast}d ago.';
          isTargetMet = false;
          indicatorBg = const Color(0xFFFFF3E0);
          indicatorColor = const Color(0xFFB77927);
          indicatorIcon = Icons.history_rounded;
        } else {
          periodSubtitle = 'kicks over past 7 days';
          isTargetMet = summary.weekKicks >= 60;
          final avg = (summary.weekKicks / 7).toStringAsFixed(1);
          clinicalBenchmark = 'Weekly daily average: $avg kicks/day • Steady maternal pattern';
          indicatorBg = isTargetMet ? mint : const Color(0xFFFFF4E5);
          indicatorColor = isTargetMet ? teal : const Color(0xFFE67E22);
          indicatorIcon = isTargetMet ? Icons.check_circle_rounded : Icons.info_outline_rounded;
        }
        break;
      case KickHistoryPeriod.month:
        activeCount = summary.monthKicks;
        periodSubtitle = 'kicks over past 30 days';
        isTargetMet = summary.monthKicks >= 20;
        final avg = (summary.monthKicks / 30).toStringAsFixed(1);
        clinicalBenchmark = activeCount > 0
            ? '30-day cumulative count: $activeCount kicks ($avg/day) • Logged ${daysSinceLast}d ago'
            : 'No kicks recorded within the last 30 days.';
        indicatorBg = isTargetMet ? mint : const Color(0xFFF0F4F2);
        indicatorColor = isTargetMet ? teal : muted;
        indicatorIcon = isTargetMet ? Icons.check_circle_rounded : Icons.history_rounded;
        break;
    }

    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFE6EBE8), width: 1.2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Row
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: mint,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.favorite_rounded, color: teal, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Fetal Movement Activity',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: ink,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _calibration.isDualGated
                            ? 'Dual-sensor gated (max(PL, PR) + IMU)'
                            : (_calibration.isPiezoOnly
                                ? 'Piezo-only gated (Motion gate bypassed)'
                                : 'Motion-only gated (Piezo threshold bypassed)'),
                        style: const TextStyle(fontSize: 11.5, color: muted),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _calibration.isDualGated
                        ? (_calibration.isCustomized
                            ? const Color(0xFFE0F2FE)
                            : const Color(0xFFE8F5E9))
                        : (_calibration.isPiezoOnly
                            ? const Color(0xFFFFF7ED)
                            : const Color(0xFFF3E8FF)),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _calibration.isDualGated
                          ? (_calibration.isCustomized
                              ? const Color(0xFFBAE6FD)
                              : const Color(0xFFC8E6C9))
                          : (_calibration.isPiezoOnly
                              ? const Color(0xFFFFEDD5)
                              : const Color(0xFFE9D5FF)),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _calibration.isDualGated
                            ? (_calibration.isCustomized
                                ? Icons.tune_rounded
                                : Icons.verified_outlined)
                            : (_calibration.isPiezoOnly
                                ? Icons.graphic_eq_rounded
                                : Icons.directions_run_rounded),
                        size: 12,
                        color: _calibration.isDualGated
                            ? (_calibration.isCustomized
                                ? const Color(0xFF0369A1)
                                : const Color(0xFF2E7D32))
                            : (_calibration.isPiezoOnly
                                ? const Color(0xFFC2410C)
                                : const Color(0xFF7E22CE)),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _calibration.isDualGated
                            ? (_calibration.isCustomized ? 'Tuned Dual Gate' : 'Calibrated')
                            : (_calibration.isPiezoOnly ? 'Piezo Only' : 'Motion Only'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _calibration.isDualGated
                              ? (_calibration.isCustomized
                                  ? const Color(0xFF0369A1)
                                  : const Color(0xFF2E7D32))
                              : (_calibration.isPiezoOnly
                                  ? const Color(0xFFC2410C)
                                  : const Color(0xFF7E22CE)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Segmented Period Switcher (Day / Week / Month)
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F3),
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.all(3),
              child: Row(
                children: [
                  _buildPeriodTab('Today', KickHistoryPeriod.day, summary.todayKicks),
                  _buildPeriodTab('Past Week', KickHistoryPeriod.week, summary.weekKicks),
                  _buildPeriodTab('Past Month', KickHistoryPeriod.month, summary.monthKicks),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Hero Metric Row
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '$activeCount',
                  style: const TextStyle(
                    fontSize: 44,
                    fontWeight: FontWeight.w900,
                    color: ink,
                    letterSpacing: -1.0,
                    height: 1.0,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        periodSubtitle,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: teal,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        clinicalBenchmark,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: muted,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: indicatorBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    indicatorIcon,
                    color: indicatorColor,
                    size: 20,
                  ),
                ),
              ],
            ),
            if (_selectedPeriod == KickHistoryPeriod.day &&
                activeCount == 0 &&
                summary.totalStreamKicks > 0) ...[
              const SizedBox(height: 12),
              InkWell(
                onTap: () => setState(() => _selectedPeriod = KickHistoryPeriod.week),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFBBF7D0)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.history_rounded, size: 15, color: Color(0xFF16A34A)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Latest session has ${summary.totalStreamKicks} kicks under ${_calibration.piezoThreshold.toStringAsFixed(0)} ADC threshold (${summary.weekKicks} past 7d). Tap to view Past Week.',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF15803D),
                          ),
                        ),
                      ),
                      const Icon(Icons.arrow_forward_ios_rounded, size: 11, color: Color(0xFF16A34A)),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),

            // 7-Day Activity Distribution Bar Chart
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '7-Day Activity Distribution',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                ),
                if (!summary.hasActivityInPast7Days)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F5F4),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'Offline · 0 sessions this week',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: muted),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            const Text(
              'Dashed red line indicates Cardiff/Sadovsky 10-kick reference mark.',
              style: TextStyle(fontSize: 11, color: muted),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 110,
              child: BarChart(
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  maxY: (summary.dailyCounts7Days.reduce(max) * 1.25).clamp(16.0, 40.0),
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (val, meta) {
                          final idx = val.toInt();
                          if (idx >= 0 && idx < summary.dayLabels7Days.length) {
                            final isToday = idx == summary.dayLabels7Days.length - 1;
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                summary.dayLabels7Days[idx],
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                                  color: isToday ? teal : muted,
                                ),
                              ),
                            );
                          }
                          return const SizedBox.shrink();
                        },
                      ),
                    ),
                  ),
                  extraLinesData: ExtraLinesData(
                    horizontalLines: [
                      HorizontalLine(
                        y: 10.0,
                        color: coral.withValues(alpha: 0.6),
                        strokeWidth: 1.2,
                        dashArray: [4, 4],
                      ),
                    ],
                  ),
                  barGroups: List.generate(summary.dailyCounts7Days.length, (idx) {
                    final count = summary.dailyCounts7Days[idx];
                    final isToday = idx == summary.dailyCounts7Days.length - 1;
                    return BarChartGroupData(
                      x: idx,
                      barRods: [
                        BarChartRodData(
                          toY: count.toDouble(),
                          color: isToday ? teal : const Color(0xFF9FC2B4),
                          width: 16,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                        ),
                      ],
                    );
                  }),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Calibration & Gating Status Footer
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF7FAF8),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE6ECE9)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.filter_alt_outlined, size: 14, color: teal),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _calibration.isDualGated
                          ? 'Gate: Dual-Sensor • Δa < ${_calibration.motionThreshold.toStringAsFixed(2)} m/s² • max(PL,PR) > ${_calibration.piezoThreshold.toStringAsFixed(0)} ADC'
                          : (_calibration.isPiezoOnly
                              ? 'Gate: Piezo Only • max(PL,PR) > ${_calibration.piezoThreshold.toStringAsFixed(0)} ADC (Motion rejection OFF)'
                              : 'Gate: Motion Only • Δa deviation > ${_calibration.motionThreshold.toStringAsFixed(2)} m/s² (Piezo threshold OFF)'),
                      style: const TextStyle(
                        fontSize: 11,
                        color: muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (widget.onNavigateToSandbox != null)
                    InkWell(
                      onTap: widget.onNavigateToSandbox,
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Tune in Sandbox',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: teal,
                            ),
                          ),
                          Icon(Icons.arrow_forward_rounded, size: 12, color: teal),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPeriodTab(String label, KickHistoryPeriod period, int count) {
    final isSelected = _selectedPeriod == period;
    const teal = Color(0xFF2F776B);
    const ink = Color(0xFF183A36);
    const muted = Color(0xFF73827D);

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _selectedPeriod = period),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected ? teal : muted,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? ink : muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMaternalSleepHealthCard() {
    const teal = Color(0xFF2F776B);
    const ink = Color(0xFF183A36);
    const muted = Color(0xFF73827D);
    const mint = Color(0xFFE6F3EE);

    final report = MaternalSleepService.instance.calculateFromReadings(
      widget.readings,
      activityReadings: widget.activityReadings,
    );

    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFE6EBE8), width: 1.2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Row
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF2FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.bedtime_rounded, color: Color(0xFF4F46E5), size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Maternal Rest & Sleep Health',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: ink,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text(
                            'Channels 3465279 & 3604886',
                            style: TextStyle(fontSize: 11.5, color: muted),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: report.isStale
                                  ? const Color(0xFFFEF3C7)
                                  : const Color(0xFFF0FDF4),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: report.isStale
                                    ? const Color(0xFFFDE68A)
                                    : const Color(0xFFBBF7D0),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  report.isStale
                                      ? Icons.cloud_off_rounded
                                      : Icons.cloud_done_rounded,
                                  size: 11,
                                  color: report.isStale
                                      ? const Color(0xFFD97706)
                                      : const Color(0xFF16A34A),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  report.sourceLabel,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: report.isStale
                                        ? const Color(0xFFB45309)
                                        : const Color(0xFF15803D),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Daily 10 PM -> 10 PM Tracking Cycle Window
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.history_toggle_off_rounded, size: 15, color: Color(0xFF475569)),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Cycle: ${report.cycle.formattedCycleRange}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF334155),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'Resets 10 PM',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Health Score Hero Row (Gauge + Rating + +/- Points)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAF9),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE6EBE8)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 82,
                    height: 82,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 82,
                          height: 82,
                          child: CircularProgressIndicator(
                            value: report.hasData && report.healthScore != null
                                ? (report.healthScore! / 100.0).clamp(0.0, 1.0)
                                : 0.0,
                            strokeWidth: 8,
                            backgroundColor: const Color(0xFFE2E8F0),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              !report.hasData
                                  ? const Color(0xFF94A3B8)
                                  : ((report.healthScore ?? 0) < 0
                                      ? const Color(0xFFC87565)
                                      : const Color(0xFF2F776B)),
                            ),
                            strokeCap: StrokeCap.round,
                          ),
                        ),
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              report.scoreDisplay,
                              style: TextStyle(
                                fontSize: report.hasData ? 24 : 20,
                                fontWeight: FontWeight.w900,
                                color: !report.hasData
                                    ? const Color(0xFF64748B)
                                    : ((report.healthScore ?? 0) < 0
                                        ? const Color(0xFFC87565)
                                        : ink),
                                height: 1.0,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              report.hasData ? 'HEALTH' : 'NO DATA',
                              style: const TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.w700,
                                color: muted,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: !report.hasData
                                ? const Color(0xFFFEF3C7)
                                : ((report.healthScore ?? 0) < 0
                                    ? const Color(0xFFFEE2E2)
                                    : mint),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            report.clinicalRating,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: !report.hasData
                                  ? const Color(0xFFB45309)
                                  : ((report.healthScore ?? 0) < 0
                                      ? const Color(0xFFC87565)
                                      : teal),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (report.hasData)
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE6F3EE),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '+${report.positivePoints} in-window',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: teal,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: report.negativePoints < 0
                                      ? const Color(0xFFFEE2E2)
                                      : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  report.negativePoints < 0
                                      ? '${report.negativePoints} off-hours'
                                      : '0 off-hours',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: report.negativePoints < 0
                                        ? const Color(0xFFC87565)
                                        : muted,
                                  ),
                                ),
                              ),
                            ],
                          )
                        else
                          const Text(
                            'Wearable offline or no sleep data in current cycle.',
                            style: TextStyle(fontSize: 11, color: muted),
                          ),
                        if (report.hasData) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Stillness: ${report.gyroStillnessPercent.toStringAsFixed(1)}% • ${report.currentActivityState}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Full-width Sleep Episodes & Posture Breakdown
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFEDF1EE)),
              ),
              child: Column(
                children: [
                  _buildSleepEpisodeRow(
                    icon: Icons.bedtime_rounded,
                    title: 'Night Sleep',
                    fromTime: report.nightEpisode.fromTime,
                    toTime: report.nightEpisode.toTime,
                    inBedDuration: report.nightEpisode.formattedInBedDuration,
                    actualDuration: report.nightEpisode.formattedActualSleepDuration,
                    isActuallySleeping: report.nightEpisode.isActuallySleeping,
                    gyroStillness: report.nightEpisode.gyroStillnessPercent,
                    hasData: report.nightEpisode.hasRecordedData,
                    statusBadge: report.nightEpisode.statusLabel,
                  ),
                  const Divider(height: 12, color: Color(0xFFEDF1EE)),
                  _buildSleepEpisodeRow(
                    icon: Icons.wb_sunny_rounded,
                    title: 'Afternoon Nap',
                    fromTime: report.napEpisode.fromTime,
                    toTime: report.napEpisode.toTime,
                    inBedDuration: report.napEpisode.formattedInBedDuration,
                    actualDuration: report.napEpisode.formattedActualSleepDuration,
                    isActuallySleeping: report.napEpisode.isActuallySleeping,
                    gyroStillness: report.napEpisode.gyroStillnessPercent,
                    hasData: report.napEpisode.hasRecordedData,
                    statusBadge: report.napEpisode.statusLabel,
                  ),
                  const Divider(height: 12, color: Color(0xFFEDF1EE)),
                  _buildSleepDetailRow(
                    Icons.schedule_rounded,
                    'Outside Hours',
                    report.offScheduleEpisode != null &&
                            report.offScheduleEpisode!.hasRecordedData
                        ? '${report.offScheduleEpisode!.formattedInBedDuration} (${report.offScheduleEpisode!.formattedWindow})'
                        : (report.lateSleepHours > 0
                            ? '${report.lateSleepHours.toStringAsFixed(1)}h'
                            : (report.hasData ? 'None' : 'None Logged')),
                    report.negativePoints < 0 ? '${report.negativePoints} pts' : '+0 pts',
                  ),
                  const SizedBox(height: 6),
                  _buildSleepDetailRow(
                    Icons.airline_seat_flat_rounded,
                    'Rest Posture',
                    report.hasData ? report.posture : 'Offline',
                    report.hasData
                        ? 'Az = ${report.postureAz.toStringAsFixed(1)} m/s²'
                        : 'No Signal',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Circadian Schedule Distribution Bar
            Text(
              report.hasData
                  ? 'CIRCADIAN REST DISTRIBUTION (${report.formattedTotalDuration} IN BED • ${report.formattedTotalActualDuration} ACTUAL SLEEP)'
                  : 'CIRCADIAN REST DISTRIBUTION (AWAITING SLEEP TELEMETRY)',
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: muted,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: SizedBox(
                height: 8,
                child: report.hasData &&
                        (report.nightSleepHours > 0 ||
                            report.napHours > 0 ||
                            report.offScheduleSleepHours > 0)
                    ? Row(
                        children: [
                          if (report.nightSleepHours > 0)
                            Expanded(
                              flex: max(1, (report.nightSleepHours * 10).round()),
                              child: Container(color: teal),
                            ),
                          if (report.nightSleepHours > 0 &&
                              (report.napHours > 0 || report.offScheduleSleepHours > 0))
                            const SizedBox(width: 2),
                          if (report.napHours > 0)
                            Expanded(
                              flex: max(1, (report.napHours * 10).round()),
                              child: Container(color: const Color(0xFF68B0A3)),
                            ),
                          if (report.napHours > 0 && report.offScheduleSleepHours > 0)
                            const SizedBox(width: 2),
                          if (report.offScheduleSleepHours > 0)
                            Expanded(
                              flex: max(1, (report.offScheduleSleepHours * 10).round()),
                              child: Container(color: const Color(0xFFC87565)),
                            ),
                        ],
                      )
                    : Container(color: const Color(0xFFE2E8F0)),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  report.hasData
                      ? '● Night: ${report.nightEpisode.formattedWindow} (${report.nightEpisode.formattedInBedDuration})'
                      : '● Night: 10 PM–7 AM (0h logged)',
                  style: const TextStyle(fontSize: 10, color: muted),
                ),
                Text(
                  report.hasData
                      ? '● Nap: ${report.napEpisode.formattedWindow} (${report.napEpisode.formattedInBedDuration})'
                      : '● Nap: 1 PM–3 PM (Pending)',
                  style: const TextStyle(fontSize: 10, color: muted),
                ),
                Text(
                  '● Outside Hours: ${report.offScheduleSleepHours > 0 ? "${report.offScheduleSleepHours.toStringAsFixed(1)}h (${report.negativePoints} pts)" : "None"}',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: report.negativePoints < 0
                        ? const Color(0xFFC87565)
                        : const Color(0xFF2E7D32),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _buildSleepHistorySection(teal, ink, muted),
            const SizedBox(height: 12),

            // Explanatory / Stale Telemetry Warning Note
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: report.isStale ? const Color(0xFFFFFBEB) : const Color(0xFFF8FAF9),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: report.isStale ? const Color(0xFFFDE68A) : const Color(0xFFE6EBE8),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    report.isStale ? Icons.warning_amber_rounded : Icons.info_outline_rounded,
                    size: 14,
                    color: report.isStale ? const Color(0xFFD97706) : teal,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      report.clinicalNotes,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: report.isStale ? const Color(0xFF92400E) : muted,
                        height: 1.25,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSleepHistorySection(Color teal, Color ink, Color muted) {
    final stats = SleepHistoryService.instance.getStats(_selectedSleepPeriod);
    String fmtHours(double hrs) {
      final h = hrs.floor();
      final m = ((hrs - h) * 60).round();
      return '${h}h ${m}m';
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAF9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE6EBE8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.calendar_month_rounded, size: 15, color: Color(0xFF475569)),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Sleep History (Saved)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF183A36),
                  ),
                ),
              ),
              Text(
                '${stats.daysLogged} ${stats.daysLogged == 1 ? 'day' : 'days'}',
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<SleepHistoryPeriod>(
              segments: const [
                ButtonSegment(value: SleepHistoryPeriod.today, label: Text('Today', style: TextStyle(fontSize: 11))),
                ButtonSegment(value: SleepHistoryPeriod.week, label: Text('1 Week', style: TextStyle(fontSize: 11))),
                ButtonSegment(value: SleepHistoryPeriod.month, label: Text('1 Month', style: TextStyle(fontSize: 11))),
              ],
              selected: {_selectedSleepPeriod},
              onSelectionChanged: (sel) {
                setState(() => _selectedSleepPeriod = sel.first);
              },
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildHistoryStatTile(
                  label: 'In-Window',
                  value: fmtHours(stats.inWindowHours),
                  color: teal,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildHistoryStatTile(
                  label: 'Outside Hours',
                  value: fmtHours(stats.outsideHours),
                  color: stats.outsideHours > 0 ? const Color(0xFFC87565) : muted,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildHistoryStatTile(
                  label: 'Avg Score',
                  value: stats.averageScore != null ? '${stats.averageScore}' : '--',
                  color: stats.averageScore != null && stats.averageScore! < 0
                      ? const Color(0xFFC87565)
                      : ink,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryStatTile({
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFEDF1EE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 9.5, color: Color(0xFF73827D), fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildSleepEpisodeRow({
    required IconData icon,
    required String title,
    required String fromTime,
    required String toTime,
    required String inBedDuration,
    required String actualDuration,
    required bool isActuallySleeping,
    required double gyroStillness,
    bool hasData = true,
    String? statusBadge,
  }) {
    const ink = Color(0xFF183A36);
    const muted = Color(0xFF73827D);
    const teal = Color(0xFF2F776B);

    final badgeText = statusBadge ??
        (isActuallySleeping ? 'Asleep ✓' : (hasData ? 'Awake' : 'No Data'));
    final isPositive = isActuallySleeping;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 12.5, color: teal),
                const SizedBox(width: 4),
                Text(
                  title,
                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: ink),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
              decoration: BoxDecoration(
                color: isPositive
                    ? const Color(0xFFDCFCE7)
                    : (hasData ? const Color(0xFFFEF3C7) : const Color(0xFFF1F5F9)),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                badgeText,
                style: TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                  color: isPositive
                      ? const Color(0xFF166534)
                      : (hasData ? const Color(0xFF92400E) : const Color(0xFF64748B)),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 1),
        Padding(
          padding: const EdgeInsets.only(left: 16.5),
          child: Text(
            hasData
                ? '$fromTime – $toTime ($inBedDuration bed • $actualDuration actual sleep)'
                : 'Window: $fromTime – $toTime (0h recorded • Wearable offline)',
            style: const TextStyle(fontSize: 9.5, color: muted, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }

  Widget _buildSleepDetailRow(IconData icon, String label, String value, String sub) {
    const ink = Color(0xFF183A36);
    const muted = Color(0xFF73827D);
    const teal = Color(0xFF2F776B);

    return Row(
      children: [
        Icon(icon, size: 13, color: teal),
        const SizedBox(width: 6),
        Expanded(
          child: RichText(
            overflow: TextOverflow.ellipsis,
            text: TextSpan(
              style: const TextStyle(fontSize: 11, color: muted),
              children: [
                TextSpan(text: '$label: '),
                TextSpan(
                  text: value,
                  style: const TextStyle(fontWeight: FontWeight.w700, color: ink),
                ),
                TextSpan(
                  text: ' ($sub)',
                  style: const TextStyle(fontSize: 10, color: muted),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeroHeader(ThemeData theme) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Maternal Telemetry',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: Color(0xFF183A36),
            letterSpacing: -0.3,
          ),
        ),
        SizedBox(height: 4),
        Text(
          'Continuous objective sensing from the AMMA wearable belt.',
          style: TextStyle(
            fontSize: 13,
            color: Color(0xFF73827D),
            height: 1.35,
          ),
        ),
      ],
    );
  }

  Widget _buildConnectionBanner(BuildContext context) {
    final hasData = _latest != null;
    final stale = _isStale;

    Color badgeColor;
    IconData badgeIcon;
    String statusTitle;
    String statusSubtitle;

    if (!hasData) {
      badgeColor = widget.isLoading ? const Color(0xFF2F776B) : const Color(0xFFC87565);
      badgeIcon = widget.isLoading ? Icons.sync_rounded : Icons.cloud_off_rounded;
      statusTitle = widget.isLoading ? 'Connecting to Wearable Channel' : 'No Readings Available';
      statusSubtitle = 'ThingSpeak Channel 3465279';
    } else if (stale) {
      badgeColor = const Color(0xFFB77927);
      badgeIcon = Icons.history_rounded;
      statusTitle = 'Wearable Inactive or Offline';
      statusSubtitle = 'Last logged ${_formatStaleDuration(_latest!.timestamp)} · Channel 3465279';
    } else {
      badgeColor = const Color(0xFF2F776B);
      badgeIcon = Icons.check_circle_rounded;
      statusTitle = 'Live Telemetry Active';
      statusSubtitle = 'Updated ${_formatStaleDuration(_latest!.timestamp)} · Channel 3465279';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFE6F3EE),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFD4E7DF)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: widget.isLoading
                ? const Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Color(0xFF2F776B),
                      ),
                    ),
                  )
                : Icon(badgeIcon, color: badgeColor, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  statusTitle,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: Color(0xFF183A36),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  statusSubtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF73827D),
                  ),
                ),
              ],
            ),
          ),
          if (stale && hasData)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3E0),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFFE0B2)),
              ),
              child: const Text(
                'STALE',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFB77927),
                  letterSpacing: 0.5,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSessionControlCard(BuildContext context) {
    const teal = Color(0xFF2F776B);
    const ink = Color(0xFF183A36);
    const muted = Color(0xFF73827D);
    final isRecording = widget.activeSession != null;

    return Card(
      color: isRecording ? const Color(0xFFEBF5F1) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isRecording ? teal : const Color(0xFFE9EEEA),
          width: isRecording ? 1.5 : 1.0,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: isRecording ? teal : const Color(0xFFE6F3EE),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isRecording ? Icons.fiber_manual_record : Icons.play_arrow_rounded,
                    color: isRecording ? Colors.white : teal,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isRecording
                            ? 'Monitoring Session Active'
                            : 'Maternal Observation Session',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isRecording
                            ? '${widget.activeSession!.sampleCount} feeds recorded · In progress'
                            : 'Record targeted 1–2 hr sessions with PDF & CSV export',
                        style: const TextStyle(fontSize: 11.5, color: muted),
                      ),
                    ],
                  ),
                ),
                if (!isRecording)
                  FilledButton.icon(
                    onPressed: widget.onStartSession,
                    icon: const Icon(Icons.fiber_manual_record, size: 14, color: Colors.white),
                    label: const Text('Start'),
                    style: FilledButton.styleFrom(
                      backgroundColor: teal,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  )
                else
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'View Summary & Export',
                        onPressed: widget.onViewSessionSummary,
                        icon: const Icon(Icons.assessment_outlined, color: teal),
                      ),
                      IconButton(
                        tooltip: 'Stop Session',
                        onPressed: widget.onStopSession,
                        icon: const Icon(Icons.stop_circle_outlined, color: Color(0xFFC87565)),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorNotice(BuildContext context) {
    return Card(
      color: const Color(0xFFFDF2F0),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFF7D7D4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.error_outline_rounded, color: Color(0xFFC87565), size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Network Sync Warning',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF183A36),
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    widget.error ?? 'Unable to refresh cloud readings.',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF73827D),
                      height: 1.35,
                    ),
                  ),
                  if (widget.readings.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    const Text(
                      'Retaining previously loaded entries for continuity.',
                      style: TextStyle(
                        fontSize: 11,
                        color: Color(0xFF2F776B),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: Color(0xFF183A36),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: const TextStyle(
            fontSize: 12,
            color: Color(0xFF73827D),
          ),
        ),
      ],
    );
  }

  Widget _buildMetricsGrid(SensorReading? r) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _MetricTile(
                title: 'Left Piezo (PL)',
                subtitle: 'ADS1115 Pin A1',
                mainValue: _formatVal(r?.plRaw, decimals: 0),
                mainUnit: 'raw ADC',
                subValue: r?.plVoltage != null
                    ? '${_formatVal(r!.plVoltage, decimals: 3)} V'
                    : null,
                icon: Icons.graphic_eq_rounded,
                accentColor: const Color(0xFF2F776B),
                backgroundColor: const Color(0xFFE6F3EE),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _MetricTile(
                title: 'Right Piezo (PR)',
                subtitle: 'ADS1115 Pin A0',
                mainValue: _formatVal(r?.prRaw, decimals: 0),
                mainUnit: 'raw ADC',
                subValue: r?.prVoltage != null
                    ? '${_formatVal(r!.prVoltage, decimals: 3)} V'
                    : null,
                icon: Icons.graphic_eq_rounded,
                accentColor: const Color(0xFFC87565),
                backgroundColor: const Color(0xFFFFEEEA),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _MetricTile(
                title: 'Left Accel (ML)',
                subtitle: 'MPU6050 0x69',
                mainValue: _formatVal(r?.mlMagnitude),
                mainUnit: 'm/s² magnitude',
                subValue: 'Includes 1g gravity',
                icon: Icons.vibration_rounded,
                accentColor: const Color(0xFF3B6899),
                backgroundColor: const Color(0xFFEAF1F8),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _MetricTile(
                title: 'Right Accel (MR)',
                subtitle: 'MPU6050 0x68',
                mainValue: _formatVal(r?.mrMagnitude),
                mainUnit: 'm/s² magnitude',
                subValue: 'Includes 1g gravity',
                icon: Icons.vibration_rounded,
                accentColor: const Color(0xFF755191),
                backgroundColor: const Color(0xFFF3EDF9),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDirectionalCard(SensorReading? r) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _CardHeader(
              title: 'Multi-Axis Accelerations',
              subtitle: 'Planar abdominal motion components',
            ),
            const SizedBox(height: 14),
            _dataRow('Left X Acceleration (ML X)', '${_formatVal(r?.mlX)} m/s²'),
            _dataRow('Left Y Acceleration (ML Y)', '${_formatVal(r?.mlY)} m/s²'),
            const Divider(height: 18),
            _dataRow('Right X Acceleration (MR X)', '${_formatVal(r?.mrX)} m/s²'),
            _dataRow('Right Y Acceleration (MR Y)', '${_formatVal(r?.mrY)} m/s²'),
            const Divider(height: 18),
            _dataRow(
              'Observation Time',
              r == null ? '—' : DateFormat('d MMM yyyy, h:mm:ss a').format(r.timestamp),
            ),
            _dataRow('ThingSpeak Entry ID', r == null ? '—' : '#${r.entryId}'),
          ],
        ),
      ),
    );
  }

  Widget _dataRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: Color(0xFF73827D),
                fontSize: 13,
              ),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: Color(0xFF183A36),
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniTrendCard() {
    final spotsLeft = <FlSpot>[];
    final spotsRight = <FlSpot>[];

    final recent = widget.readings.length > 20
        ? widget.readings.sublist(widget.readings.length - 20)
        : widget.readings;

    for (var i = 0; i < recent.length; i++) {
      if (recent[i].mlMagnitude != null) {
        spotsLeft.add(FlSpot(i.toDouble(), recent[i].mlMagnitude!));
      }
      if (recent[i].mrMagnitude != null) {
        spotsRight.add(FlSpot(i.toDouble(), recent[i].mrMagnitude!));
      }
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _CardHeader(
              title: 'Recent Movement Overview',
              subtitle: 'Acceleration magnitude (m/s²) over last 20 cloud uploads',
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 140,
              child: spotsLeft.isEmpty && spotsRight.isEmpty
                  ? const Center(
                      child: Text(
                        'Awaiting cloud history...',
                        style: TextStyle(color: Color(0xFF73827D), fontSize: 13),
                      ),
                    )
                  : LineChart(
                      LineChartData(
                        minX: 0,
                        maxX: (recent.length - 1).clamp(1, 100).toDouble(),
                        gridData: const FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          horizontalInterval: 2,
                        ),
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 32,
                              getTitlesWidget: (v, m) => Text(
                                v.toStringAsFixed(0),
                                style: const TextStyle(
                                  color: Color(0xFF73827D),
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          ),
                          bottomTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        ),
                        lineTouchData: const LineTouchData(enabled: true),
                        lineBarsData: [
                          LineChartBarData(
                            spots: spotsLeft,
                            isCurved: true,
                            color: const Color(0xFF2F776B),
                            barWidth: 2.2,
                            dotData: const FlDotData(show: false),
                          ),
                          LineChartBarData(
                            spots: spotsRight,
                            isCurved: true,
                            color: const Color(0xFFC87565),
                            barWidth: 2.2,
                            dotData: const FlDotData(show: false),
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 10),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _LegendDot(color: Color(0xFF2F776B), label: 'Left (ML)'),
                SizedBox(width: 24),
                _LegendDot(color: Color(0xFFC87565), label: 'Right (MR)'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSafetyNotice() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFEDD5)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, color: Color(0xFFB77927), size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Research Prototype Notice: AMMA displays raw sensor telemetry for engineering validation. It does not calculate fetal kick counts or clinical scores. Always contact your doctor if you perceive reduced movement.',
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF8B5E34),
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.title,
    required this.subtitle,
    required this.mainValue,
    required this.mainUnit,
    this.subValue,
    required this.icon,
    required this.accentColor,
    required this.backgroundColor,
  });

  final String title;
  final String subtitle;
  final String mainValue;
  final String mainUnit;
  final String? subValue;
  final IconData icon;
  final Color accentColor;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: backgroundColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: accentColor, size: 18),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF73827D),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF73827D),
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                mainValue,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF183A36),
                  letterSpacing: -0.5,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              mainUnit,
              style: const TextStyle(
                fontSize: 11,
                color: Color(0xFF73827D),
              ),
            ),
            if (subValue != null) ...[
              const SizedBox(height: 4),
              Text(
                subValue!,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: accentColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CardHeader extends StatelessWidget {
  const _CardHeader({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: Color(0xFF183A36),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: const TextStyle(fontSize: 12, color: Color(0xFF73827D)),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(color: Color(0xFF73827D), fontSize: 12),
        ),
      ],
    );
  }
}
