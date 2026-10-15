import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

class PdfExportService {
  /// Generate a professional PDF report for a trip.
  /// Returns the PDF as bytes.
  Future<Uint8List> generateTripReport(Trip trip) async {
    final pdf = pw.Document();
    final analytics = trip.analytics;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        build: (context) => [
          // Header
          pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 20),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: PdfColors.grey300, width: 1),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'TRIPRANK AI',
                      style: pw.TextStyle(
                        fontSize: 22,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 3,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'Trip Report',
                      style: const pw.TextStyle(
                        fontSize: 12,
                        color: PdfColors.grey600,
                      ),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      _formatDate(trip.startTime),
                      style: const pw.TextStyle(
                        fontSize: 10,
                        color: PdfColors.grey600,
                      ),
                    ),
                    if (trip.startAddress != null)
                      pw.Text(
                        trip.startAddress!,
                        style: const pw.TextStyle(
                          fontSize: 9,
                          color: PdfColors.grey500,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 24),

          // Score section
          if (analytics != null) ...[
            pw.Center(
              child: pw.Container(
                padding: const pw.EdgeInsets.all(20),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey300),
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                child: pw.Column(
                  children: [
                    pw.Text(
                      'DRIVING SCORE',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 2,
                        color: PdfColors.grey600,
                      ),
                    ),
                    pw.SizedBox(height: 8),
                    pw.Text(
                      analytics.overallScore.toStringAsFixed(0),
                      style: pw.TextStyle(
                        fontSize: 48,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      'Grade: ${analytics.grade}',
                      style: pw.TextStyle(
                        fontSize: 14,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.grey600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            pw.SizedBox(height: 24),

            // Trip details table
            pw.Text(
              'TRIP DETAILS',
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 2,
                color: PdfColors.grey600,
              ),
            ),
            pw.SizedBox(height: 8),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300),
              children: [
                _tableRow(
                  'Distance',
                  '${analytics.totalDistanceKm.toStringAsFixed(2)} km',
                ),
                _tableRow('Duration', _formatDuration(analytics.totalDuration)),
                _tableRow(
                  'Max Speed',
                  '${analytics.maxSpeedKmh.toStringAsFixed(1)} km/h',
                ),
                _tableRow(
                  'Avg Speed',
                  '${analytics.avgSpeedKmh.toStringAsFixed(1)} km/h',
                ),
                _tableRow(
                  'Fuel Estimate',
                  '${analytics.fuelEfficiencyEstimate.toStringAsFixed(1)} L/100km',
                ),
              ],
            ),
            pw.SizedBox(height: 24),

            // Scores breakdown
            pw.Text(
              'SCORE BREAKDOWN',
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 2,
                color: PdfColors.grey600,
              ),
            ),
            pw.SizedBox(height: 8),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300),
              children: [
                _tableRow('Braking', analytics.brakingScore.toStringAsFixed(1)),
                _tableRow(
                  'Acceleration',
                  analytics.accelerationScore.toStringAsFixed(1),
                ),
                _tableRow(
                  'Cornering',
                  analytics.corneringScore.toStringAsFixed(1),
                ),
                _tableRow('Speed', analytics.speedScore.toStringAsFixed(1)),
                _tableRow('Focus', analytics.focusScore.toStringAsFixed(1)),
                _tableRow(
                  'Smoothness',
                  analytics.smoothnessScore.toStringAsFixed(1),
                ),
                _tableRow(
                  'Stability',
                  analytics.stabilityScore.toStringAsFixed(1),
                ),
              ],
            ),
            pw.SizedBox(height: 24),

            // Events summary
            pw.Text(
              'DRIVING EVENTS',
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 2,
                color: PdfColors.grey600,
              ),
            ),
            pw.SizedBox(height: 8),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300),
              children: [
                _tableRow('Harsh Braking', '${analytics.harshBrakingCount}'),
                _tableRow(
                  'Hard Acceleration',
                  '${analytics.harshAccelerationCount}',
                ),
                _tableRow('Sharp Turns', '${analytics.sharpTurnCount}'),
                _tableRow('Sudden Stops', '${analytics.suddenStopCount}'),
                _tableRow('High G-Force', '${analytics.highGForceCount}'),
                _tableRow('Speeding', '${analytics.speedingCount}'),
                _tableRow('Phone Usage', '${analytics.phoneUsageCount}'),
              ],
            ),
          ],

          pw.SizedBox(height: 40),
          pw.Center(
            child: pw.Text(
              'Generated by TripRank AI',
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey400),
            ),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  pw.TableRow _tableRow(String label, String value) {
    return pw.TableRow(
      children: [
        pw.Padding(
          padding: const pw.EdgeInsets.all(8),
          child: pw.Text(
            label,
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.all(8),
          child: pw.Text(
            value,
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
            textAlign: pw.TextAlign.right,
          ),
        ),
      ],
    );
  }

  String _formatDate(DateTime dt) {
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}, ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  String _formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    if (h > 0) return '${h}h ${m}m ${s}s';
    return '${m}m ${s}s';
  }
}
