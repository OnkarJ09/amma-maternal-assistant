import 'package:flutter/material.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 92),
      children: [
        const Text(
          'Settings & About',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: Color(0xFF183A36),
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Current capabilities, clinical boundaries, and engineering roadmap.',
          style: TextStyle(fontSize: 13, color: Color(0xFF73827D)),
        ),
        const SizedBox(height: 16),
        _buildMedicalDisclaimerCard(),
        const SizedBox(height: 16),
        _buildCurrentCapabilitiesCard(),
        const SizedBox(height: 16),
        _buildProjectInfoCard(),
        const SizedBox(height: 16),
        _buildRoadmapCard(),
        const SizedBox(height: 16),
        _buildAppInfoCard(),
      ],
    );
  }

  Widget _buildMedicalDisclaimerCard() {
    return Card(
      color: const Color(0xFFFFF7ED),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFFFFEDD5)),
      ),
      child: const Padding(
        padding: EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Color(0xFFB77927), size: 24),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Important Clinical Disclaimer',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: Color(0xFF8B5E34),
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 12),
            Text(
              'AMMA (AI-Enabled Maternal Monitoring Assistant) is an engineering research prototype for wearable sensor telemetry and wellness tracking.\n\n'
              '• Candidate kick gating, posture/activity classifications, sleep health scores, and the on-device AMMA AI assistant are for research and self-tracking only—not clinical diagnosis.\n'
              '• Acceleration signals include maternal movement and Earth gravity; piezo spikes can reflect non-fetal abdominal vibrations.\n'
              '• This prototype does not measure maternal heart rate (BPM) or SpO2.\n'
              '• Never use this app to replace antenatal care or your own perception of fetal movement.\n\n'
              'If you notice reduced fetal movements or have any concern regarding your pregnancy, contact your obstetrician, midwife, or maternity emergency triage immediately.',
              style: TextStyle(
                fontSize: 12.5,
                color: Color(0xFF785329),
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentCapabilitiesCard() {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, color: Color(0xFF2F776B)),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Implemented Features (Proto 5)',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: Color(0xFF183A36),
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 12),
            _FeatureBullet(
              title: 'Dual-Channel ThingSpeak & BLE Telemetry',
              detail:
                  'Ingests raw piezo/IMU telemetry from Channel 3465279 and ESP32-S3 activity/event classifications from Channel 3604886, plus simulated 10 Hz BLE bench streaming.',
            ),
            SizedBox(height: 8),
            _FeatureBullet(
              title: 'Objective Kick Gating & Sandbox Calibration',
              detail:
                  'Bilateral piezo baseline filtering with maternal IMU motion rejection, 2s refractory window, Today/7d/30d Cardiff history, and tunable thresholds synced across screens.',
            ),
            SizedBox(height: 8),
            _FeatureBullet(
              title: 'Circadian Sleep Tracker & Persistent History',
              detail:
                  'Tracks Night Sleep (10 PM–7 AM) and Afternoon Nap (1 PM–3 PM) via LYING classifications (+ve points) and outside-hours sleep (-ve points), saved locally for Today, 1 Week, and 1 Month.',
            ),
            SizedBox(height: 8),
            _FeatureBullet(
              title: 'Observation PDF/CSV Export & On-Device AMMA AI',
              detail:
                  'Exports targeted observation sessions as shareable .pdf reports or CSV, plus an offline, session-scoped maternal wellness assistant accessible from any tab.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProjectInfoCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.school_rounded, color: Color(0xFF2F776B)),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Academic Attribution',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: Color(0xFF183A36),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _infoRow('Institution', 'Yeshwantrao Chavan College of Engineering (YCCE)'),
            _infoRow('Department', 'Electronics Engineering (VLSI Design & Technology)'),
            _infoRow('Project Guide', 'Dr. Prachi P. Palsodkar'),
            _infoRow(
              'Development Team',
              'Yash Izate (23071368)\nOnkar Joshi (23070031)\nShivam Salve (23070029)\nKanchan Gawande (23070974)\nOjas Deshpande (23070380)',
            ),
            _infoRow('Academic Year', '2026 – 2027'),
          ],
        ),
      ),
    );
  }

  Widget _buildRoadmapCard() {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.route_rounded, color: Color(0xFF2F776B)),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Development Roadmap',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: Color(0xFF183A36),
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 14),
            _RoadmapItem(
              status: 'Completed',
              isDone: true,
              title: 'Phase 1: Proto 5 Dual-Channel Sensing',
              description:
                  'ESP32-S3 + ADS1115 + MPU6050 + OLED local feedback with Channel 3465279 (sensors) and Channel 3604886 (activity & events).',
            ),
            SizedBox(height: 10),
            _RoadmapItem(
              status: 'Completed',
              isDone: true,
              title: 'Phase 2: Signal Gating, Sandbox & PDF Export',
              description:
                  'High-pass baseline tracking, maternal motion rejection, Today/7d/30d Cardiff kick history, and shareable PDF/CSV session reports.',
            ),
            SizedBox(height: 10),
            _RoadmapItem(
              status: 'Completed',
              isDone: true,
              title: 'Phase 3: Sleep History & On-Device AMMA AI',
              description:
                  'Circadian +/- sleep scoring (including outside-hours sleep), 31-day persistent sleep history, persistent log dropdowns, and offline AMMA AI chat.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppInfoCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.info_outline_rounded, color: Color(0xFF2F776B)),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'System Specifications',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: Color(0xFF183A36),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _infoRow('App Name', 'AMMA Companion (Proto 5)'),
            _infoRow('Version', 'v1.1.6'),
            _infoRow('Cloud Telemetry', 'ThingSpeak Ch 3465279 & 3604886'),
            _infoRow('Persistence', 'SharedPreferences (Sleep 31d & Log Limits)'),
            _infoRow('Exports & AI', 'PDF / CSV Reports · On-Device AMMA AI'),
            _infoRow('Framework', 'Flutter 3.x · Material 3'),
            _infoRow('Target Platform', 'Android (API 21+ / Tested API 37)'),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF73827D))),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF183A36),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeatureBullet extends StatelessWidget {
  const _FeatureBullet({
    required this.title,
    required this.detail,
  });

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(Icons.check_circle_outline_rounded, size: 16, color: Color(0xFF2F776B)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF183A36),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                detail,
                style: const TextStyle(fontSize: 11.5, color: Color(0xFF73827D), height: 1.35),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RoadmapItem extends StatelessWidget {
  const _RoadmapItem({
    required this.status,
    required this.isDone,
    required this.title,
    required this.description,
  });

  final String status;
  final bool isDone;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          isDone ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
          color: isDone ? const Color(0xFF2F776B) : const Color(0xFF73827D),
          size: 18,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: isDone ? const Color(0xFF183A36) : const Color(0xFF73827D),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: isDone ? const Color(0xFFE6F3EE) : const Color(0xFFF0F0F0),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      status,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: isDone ? const Color(0xFF2F776B) : const Color(0xFF73827D),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: const TextStyle(fontSize: 11, color: Color(0xFF73827D), height: 1.3),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
