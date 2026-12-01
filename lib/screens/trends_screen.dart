import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models/activity_reading.dart';
import '../models/monitoring_session.dart';
import '../models/sensor_reading.dart';
import '../services/calibration_service.dart';
import '../services/signal_processor.dart';
import '../services/sleep_history_service.dart';

class TrendsScreen extends StatefulWidget {
  const TrendsScreen({
    super.key,
    required this.readings,
    required this.onRefresh,
    this.activityReadings = const [],
    this.calibrationService,
  });

  final List<SensorReading> readings;
  final List<ActivityReading> activityReadings;
  final Future<void> Function() onRefresh;
  final CalibrationService? calibrationService;

  @override
  State<TrendsScreen> createState() => _TrendsScreenState();
}

class _TrendsScreenState extends State<TrendsScreen> {
  int _sampleCount = 30;
  bool _showFilteredPiezo = true;
  int _activityLogLimit = 15; // 0 = All

  CalibrationService get _calibration =>
      widget.calibrationService ?? CalibrationService.instance;

  @override
  void initState() {
    super.initState();
    _calibration.addListener(_onCalibrationChanged);
    SleepHistoryService.instance
        .getLogLimit(SleepHistoryService.activityLogLimitKey, defaultValue: 15)
        .then((val) {
      if (mounted) setState(() => _activityLogLimit = val);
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

  List<SensorReading> get _filteredReadings {
    if (widget.readings.length <= _sampleCount) {
      return widget.readings;
    }
    return widget.readings.sublist(widget.readings.length - _sampleCount);
  }

  @override
  Widget build(BuildContext context) {
    final data = _filteredReadings;

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      color: const Color(0xFF2F776B),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
        children: [
          const Text(
            'Sensor Trends',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: Color(0xFF183A36),
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Longitudinal data from ThingSpeak channel 3465279.',
            style: TextStyle(fontSize: 13, color: Color(0xFF73827D)),
          ),
          const SizedBox(height: 16),
          _buildDepthSelector(data),
          const SizedBox(height: 16),
          if (data.isEmpty)
            _buildEmptyCard()
          else ...[
            _buildChartCard(
              title: 'Acceleration Magnitude',
              unit: 'm/s²',
              subtitle:
                  'Composite Euclidean magnitude √(X²+Y²+Z²). Includes ~9.8 m/s² gravity vector.',
              chart: _buildMagnitudeChart(data),
              legendLeft: 'Left MPU (ML)',
              legendRight: 'Right MPU (MR)',
              leftColor: const Color(0xFF2F776B),
              rightColor: const Color(0xFFC87565),
            ),
            const SizedBox(height: 16),
            _buildChartCard(
              title: 'Piezoelectric Transducers',
              unit: _showFilteredPiezo ? 'Transient Δ ADC' : 'Raw ADC Counts',
              subtitle: _showFilteredPiezo
                  ? (_calibration.enablePiezoGate
                      ? 'High-pass filtered transients (Δ ADC). Red dashed line: active kick threshold (${_calibration.piezoThreshold.toStringAsFixed(0)} ADC).'
                      : 'High-pass filtered transients (Δ ADC). (Piezo threshold gate disabled in active calibration).')
                  : 'Raw ADS1115 analog counts (A1: PL, A0: PR). Resting baseline: PL ~4050, PR ~5150 ADC.',
              headerAction: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Filtered (Δ ADC)')),
                  ButtonSegment(value: false, label: Text('Raw Counts')),
                ],
                selected: {_showFilteredPiezo},
                onSelectionChanged: (val) => setState(() => _showFilteredPiezo = val.first),
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              chart: _buildPiezoChart(data),
              legendLeft: 'Left Piezo (PL)',
              legendRight: 'Right Piezo (PR)',
              leftColor: const Color(0xFF2F776B),
              rightColor: const Color(0xFFC87565),
            ),
            const SizedBox(height: 16),
            _buildChartCard(
              title: 'Directional Acceleration Components',
              unit: 'm/s²',
              subtitle:
                  'X-axis (lateral) and Y-axis (longitudinal) motion trends from ML and MR sensors.',
              chart: _buildAxesChart(data),
              legendLeft: 'Left X (ML X)',
              legendRight: 'Right X (MR X)',
              leftColor: const Color(0xFF3B6899),
              rightColor: const Color(0xFF755191),
            ),
            const SizedBox(height: 16),
            _buildSummaryStatsCard(data),
          ],
          const SizedBox(height: 16),
          _buildActivityClassificationLogCard(),
        ],
      ),
    );
  }

  Widget _buildDepthSelector(List<SensorReading> data) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 15, label: Text('15')),
                ButtonSegment(value: 30, label: Text('30')),
                ButtonSegment(value: 60, label: Text('60')),
              ],
              selected: {_sampleCount},
              onSelectionChanged: (newSelection) {
                setState(() => _sampleCount = newSelection.first);
              },
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            OutlinedButton.icon(
              onPressed: data.isEmpty
                  ? null
                  : () {
                      final session = MonitoringSession(
                        id: 'TRENDS-${DateTime.now().millisecondsSinceEpoch}',
                        startTime: data.first.timestamp,
                        endTime: data.last.timestamp,
                        initialReadings: data,
                      );
                      final csv = session.toCsv();
                      Clipboard.setData(ClipboardData(text: csv));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Exported ${data.length} entries to CSV!'),
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
              icon: const Icon(Icons.file_download_outlined, size: 16),
              label: const Text('Export CSV'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF2F776B),
                side: const BorderSide(color: Color(0xFF2F776B)),
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyCard() {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Center(
          child: Column(
            children: [
              Icon(Icons.query_stats_rounded, size: 40, color: Color(0xFF73827D)),
              SizedBox(height: 10),
              Text(
                'No Historical Entries Found',
                style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF183A36)),
              ),
              SizedBox(height: 4),
              Text(
                'Tap refresh or verify network access to load channel data.',
                style: TextStyle(fontSize: 12, color: Color(0xFF73827D)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChartCard({
    required String title,
    required String unit,
    required String subtitle,
    required Widget chart,
    required String legendLeft,
    required String legendRight,
    required Color leftColor,
    required Color rightColor,
    Widget? headerAction,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF183A36),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE6F3EE),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    unit,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF2F776B),
                    ),
                  ),
                ),
              ],
            ),
            if (headerAction != null) ...[
              const SizedBox(height: 10),
              headerAction,
            ],
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 12, color: Color(0xFF73827D), height: 1.3),
            ),
            const SizedBox(height: 18),
            SizedBox(height: 190, child: chart),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _LegendDot(color: leftColor, label: legendLeft),
                const SizedBox(width: 24),
                _LegendDot(color: rightColor, label: legendRight),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMagnitudeChart(List<SensorReading> data) {
    final left = <FlSpot>[];
    final right = <FlSpot>[];

    for (var i = 0; i < data.length; i++) {
      if (data[i].mlMagnitude != null) left.add(FlSpot(i.toDouble(), data[i].mlMagnitude!));
      if (data[i].mrMagnitude != null) right.add(FlSpot(i.toDouble(), data[i].mrMagnitude!));
    }

    return _renderLineChart(
      spotsA: left,
      spotsB: right,
      colorA: const Color(0xFF2F776B),
      colorB: const Color(0xFFC87565),
      maxX: (data.length - 1).clamp(1, 100).toDouble(),
      valueFormatter: (v) => v.toStringAsFixed(1),
    );
  }

  Widget _buildPiezoChart(List<SensorReading> data) {
    if (_showFilteredPiezo) {
      final report = const SignalProcessor().analyzeReadings(
        data,
        piezoThreshold: _calibration.piezoThreshold,
        maternalMotionThreshold: _calibration.motionThreshold,
        enableFiltering: _calibration.enableFiltering,
        enablePiezoGate: _calibration.enablePiezoGate,
        enableMotionGate: _calibration.enableMotionGate,
      );

      final left = <FlSpot>[];
      final right = <FlSpot>[];
      for (final p in report.points) {
        left.add(FlSpot(p.index.toDouble(), p.filteredPl));
        right.add(FlSpot(p.index.toDouble(), p.filteredPr));
      }

      return _renderLineChart(
        spotsA: left,
        spotsB: right,
        colorA: const Color(0xFF2F776B),
        colorB: const Color(0xFFC87565),
        maxX: (data.length - 1).clamp(1, 100).toDouble(),
        thresholdY: _calibration.enablePiezoGate ? _calibration.piezoThreshold : null,
        valueFormatter: (v) => v.toStringAsFixed(0),
      );
    }

    final left = <FlSpot>[];
    final right = <FlSpot>[];

    for (var i = 0; i < data.length; i++) {
      if (data[i].plRaw != null) left.add(FlSpot(i.toDouble(), data[i].plRaw!));
      if (data[i].prRaw != null) right.add(FlSpot(i.toDouble(), data[i].prRaw!));
    }

    return _renderLineChart(
      spotsA: left,
      spotsB: right,
      colorA: const Color(0xFF2F776B),
      colorB: const Color(0xFFC87565),
      maxX: (data.length - 1).clamp(1, 100).toDouble(),
      thresholdY: (!_calibration.enableFiltering && _calibration.enablePiezoGate)
          ? _calibration.piezoThreshold
          : null,
      valueFormatter: (v) {
        if (v.abs() >= 1000) {
          return '${(v / 1000).toStringAsFixed(1)}k';
        }
        return v.toStringAsFixed(0);
      },
    );
  }

  Widget _buildAxesChart(List<SensorReading> data) {
    final mlXSpots = <FlSpot>[];
    final mrXSpots = <FlSpot>[];

    for (var i = 0; i < data.length; i++) {
      if (data[i].mlX != null) mlXSpots.add(FlSpot(i.toDouble(), data[i].mlX!));
      if (data[i].mrX != null) mrXSpots.add(FlSpot(i.toDouble(), data[i].mrX!));
    }

    return _renderLineChart(
      spotsA: mlXSpots,
      spotsB: mrXSpots,
      colorA: const Color(0xFF3B6899),
      colorB: const Color(0xFF755191),
      maxX: (data.length - 1).clamp(1, 100).toDouble(),
      valueFormatter: (v) => v.toStringAsFixed(1),
    );
  }

  Widget _renderLineChart({
    required List<FlSpot> spotsA,
    required List<FlSpot> spotsB,
    required Color colorA,
    required Color colorB,
    required double maxX,
    required String Function(double) valueFormatter,
    double? thresholdY,
  }) {
    if (spotsA.isEmpty && spotsB.isEmpty) {
      return const Center(
        child: Text('Awaiting valid data points', style: TextStyle(color: Color(0xFF73827D))),
      );
    }

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: maxX,
        gridData: const FlGridData(
          show: true,
          drawVerticalLine: false,
        ),
        borderData: FlBorderData(show: false),
        extraLinesData: thresholdY != null
            ? ExtraLinesData(
                horizontalLines: [
                  HorizontalLine(
                    y: thresholdY,
                    color: const Color(0xFFC87565).withValues(alpha: 0.75),
                    strokeWidth: 1.5,
                    dashArray: [5, 5],
                  ),
                ],
              )
            : const ExtraLinesData(),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 42,
              getTitlesWidget: (val, meta) => Text(
                valueFormatter(val),
                style: const TextStyle(color: Color(0xFF73827D), fontSize: 10),
              ),
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                return LineTooltipItem(
                  spot.y.toStringAsFixed(2),
                  TextStyle(
                    color: spot.bar.color ?? Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                );
              }).toList();
            },
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spotsA,
            isCurved: true,
            color: colorA,
            barWidth: 2.2,
            dotData: const FlDotData(show: false),
          ),
          LineChartBarData(
            spots: spotsB,
            isCurved: true,
            color: colorB,
            barWidth: 2.2,
            dotData: const FlDotData(show: false),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryStatsCard(List<SensorReading> data) {
    double minMag = double.infinity;
    double maxMag = -double.infinity;
    double sumMag = 0;
    int countMag = 0;

    for (final r in data) {
      if (r.mlMagnitude != null) {
        minMag = min(minMag, r.mlMagnitude!);
        maxMag = max(maxMag, r.mlMagnitude!);
        sumMag += r.mlMagnitude!;
        countMag++;
      }
    }

    final avgMag = countMag > 0 ? (sumMag / countMag) : null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Observation Statistics (Window)',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: Color(0xFF183A36),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _StatMiniTile(
                    label: 'Min Mag',
                    value: minMag.isFinite ? '${minMag.toStringAsFixed(2)} m/s²' : '—',
                  ),
                ),
                Expanded(
                  child: _StatMiniTile(
                    label: 'Avg Mag',
                    value: avgMag != null ? '${avgMag.toStringAsFixed(2)} m/s²' : '—',
                  ),
                ),
                Expanded(
                  child: _StatMiniTile(
                    label: 'Max Mag',
                    value: maxMag.isFinite ? '${maxMag.toStringAsFixed(2)} m/s²' : '—',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
  Widget _buildActivityClassificationLogCard() {
    const teal = Color(0xFF2F776B);
    const coral = Color(0xFFC87565);
    const muted = Color(0xFF73827D);
    final logs = widget.activityReadings.reversed.toList();
    final latest = logs.isNotEmpty ? logs.first : null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Activity Classification Log',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: Color(0xFF183A36),
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'ESP32-S3 classifier telemetry (Channel 3604886)',
                        style: TextStyle(fontSize: 11, color: Color(0xFF73827D)),
                      ),
                    ],
                  ),
                ),
                if (latest != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: latest.activity == MaternalActivity.lying
                          ? const Color(0xFFEEF2FF)
                          : const Color(0xFFE6F3EE),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      latest.activity.shortLabel,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: latest.activity == MaternalActivity.lying
                            ? const Color(0xFF4F46E5)
                            : teal,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                DropdownButton<int>(
                  value: const [10, 15, 30, 50, 0].contains(_activityLogLimit)
                      ? _activityLogLimit
                      : 15,
                  isDense: true,
                  underline: const SizedBox.shrink(),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF183A36),
                  ),
                  items: const [
                    DropdownMenuItem(value: 10, child: Text('10')),
                    DropdownMenuItem(value: 15, child: Text('15')),
                    DropdownMenuItem(value: 30, child: Text('30')),
                    DropdownMenuItem(value: 50, child: Text('50')),
                    DropdownMenuItem(value: 0, child: Text('All')),
                  ],
                  onChanged: (val) {
                    if (val == null) return;
                    setState(() => _activityLogLimit = val);
                    SleepHistoryService.instance.setLogLimit(
                      SleepHistoryService.activityLogLimitKey,
                      val,
                    );
                  },
                ),
              ],
            ),
            const Divider(height: 20),
            if (logs.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text(
                    'No activity classification feeds received from Channel 3604886.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF73827D)),
                  ),
                ),
              )
            else
              ...(_activityLogLimit == 0
                      ? logs
                      : logs.take(_activityLogLimit))
                  .map((entry) {
                final time = DateFormat('MMM d, h:mm:ss a').format(entry.timestamp);
                final isLying = entry.activity == MaternalActivity.lying;
                final isMotion = entry.maternalMotionFlag || entry.activity.isActiveMotion;
                final badgeColor = isLying
                    ? const Color(0xFF4F46E5)
                    : (isMotion ? coral : teal);
                final icon = isLying
                    ? Icons.bedtime_rounded
                    : (isMotion
                        ? Icons.directions_walk_rounded
                        : Icons.accessibility_new_rounded);

                final eventTags = <String>[
                  if (entry.leftEventFlag) 'LE',
                  if (entry.rightEventFlag) 'RE',
                  if (entry.combinedEventFlag) 'CE#${entry.combinedEventCount}',
                ];

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Icon(icon, color: badgeColor, size: 16),
                      const SizedBox(width: 8),
                      Text(
                        time,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF183A36),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          entry.activity.shortLabel,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: badgeColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          [
                            if (entry.maternalMotionFlag) 'Motion',
                            if (eventTags.isNotEmpty) eventTags.join(' '),
                            if (!entry.maternalMotionFlag && eventTags.isEmpty)
                              entry.activity.displayLabel,
                          ].join(' • '),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, color: muted),
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _StatMiniTile extends StatelessWidget {
  const _StatMiniTile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: Color(0xFF73827D)),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: Color(0xFF183A36),
          ),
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
