import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/monitoring_session.dart';

class SessionPdfExporter {
  const SessionPdfExporter();

  static String _formatDuration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    final seconds = d.inSeconds.remainder(60);
    if (hours > 0) return '${hours}h ${minutes}m ${seconds}s';
    if (minutes > 0) return '${minutes}m ${seconds}s';
    return '${seconds}s';
  }

  static Future<Uint8List> buildSessionPdf(MonitoringSession session) async {
    final pdf = pw.Document();
    final timeFormat = DateFormat('yyyy-MM-dd HH:mm:ss');
    final headerTeal = PdfColor.fromHex('#2F776B');
    final ink = PdfColor.fromHex('#183A36');
    final muted = PdfColor.fromHex('#73827D');
    final softBg = PdfColor.fromHex('#F7F8F4');
    final warnBg = PdfColor.fromHex('#FFF7ED');

    final peakPl = session.peakPlRaw;
    final peakPr = session.peakPrRaw;
    final peakMl = session.peakMlMagnitude;
    final peakMr = session.peakMrMagnitude;

    final tableRows = session.readings.take(60).map((r) {
      final accel = r.accelMagnitude ?? r.mlMagnitude;
      return [
        '${r.entryId}',
        timeFormat.format(r.timestamp),
        r.plRaw?.toStringAsFixed(0) ?? '-',
        r.prRaw?.toStringAsFixed(0) ?? '-',
        accel?.toStringAsFixed(2) ?? '-',
        r.activity?.shortLabel ?? '-',
      ];
    }).toList();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: headerTeal,
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'AMMA — Maternal Observation Report',
                      style: const pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 16,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      'Session ID: ${session.id}',
                      style: const pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
                pw.Text(
                  'Generated ${DateFormat('MMM d, yyyy').format(DateTime.now())}',
                  style: const pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 9.5,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: softBg,
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Session Details',
                  style: pw.TextStyle(
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                    color: ink,
                  ),
                ),
                pw.SizedBox(height: 6),
                _kvRow('Start Time', timeFormat.format(session.startTime), ink, muted),
                _kvRow(
                  'End Time',
                  session.endTime == null
                      ? 'In Progress'
                      : timeFormat.format(session.endTime!),
                  ink,
                  muted,
                ),
                _kvRow('Duration', _formatDuration(session.duration), ink, muted),
                _kvRow('Total Samples', '${session.sampleCount} records', ink, muted),
                _kvRow(
                  'Left Piezo (PL) Peak',
                  peakPl != null
                      ? '${peakPl.toStringAsFixed(0)} ADC (${(peakPl * 0.000125).toStringAsFixed(3)} V)'
                      : '-',
                  ink,
                  muted,
                ),
                _kvRow(
                  'Right Piezo (PR) Peak',
                  peakPr != null
                      ? '${peakPr.toStringAsFixed(0)} ADC (${(peakPr * 0.000125).toStringAsFixed(3)} V)'
                      : '-',
                  ink,
                  muted,
                ),
                _kvRow(
                  'Max Movement (ML / MR)',
                  '${peakMl != null ? peakMl.toStringAsFixed(2) : "-"} / ${peakMr != null ? peakMr.toStringAsFixed(2) : "-"} m/s²',
                  ink,
                  muted,
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Text(
            'Recorded Telemetry Samples${session.readings.length > 60 ? " (First 60 of ${session.readings.length})" : ""}',
            style: pw.TextStyle(
              fontSize: 12,
              fontWeight: pw.FontWeight.bold,
              color: ink,
            ),
          ),
          pw.SizedBox(height: 6),
          if (tableRows.isEmpty)
            pw.Text(
              'No sensor samples were recorded in this session.',
              style: pw.TextStyle(fontSize: 10, color: muted),
            )
          else
            pw.TableHelper.fromTextArray(
              headers: const ['ID', 'Timestamp', 'PL (ADC)', 'PR (ADC)', 'Accel (m/s²)', 'Activity'],
              data: tableRows,
              headerStyle: const pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 9,
                color: PdfColors.white,
              ),
              headerDecoration: pw.BoxDecoration(color: headerTeal),
              cellStyle: pw.TextStyle(fontSize: 8.5, color: ink),
              cellAlignment: pw.Alignment.centerLeft,
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            ),
          pw.SizedBox(height: 14),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: warnBg,
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Text(
              'Clinical Review Notice: AMMA is an engineering research prototype. '
              'Telemetry reflects abdominal mechanical/motion sensors and must be '
              'reviewed by a qualified clinician.',
              style: pw.TextStyle(fontSize: 8.5, color: ink),
            ),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  static pw.Widget _kvRow(
    String label,
    String value,
    PdfColor ink,
    PdfColor muted,
  ) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: pw.TextStyle(fontSize: 10, color: muted)),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: ink,
            ),
          ),
        ],
      ),
    );
  }
}
