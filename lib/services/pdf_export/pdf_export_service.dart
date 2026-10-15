import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

class PdfExportService {
  static final _dateFormat = DateFormat('MMM d, yyyy h:mm a');
  static final _shortDateFormat = DateFormat('MMM d, yyyy');

  /// Generates a text report file (simulates PDF) and returns the file path.
  /// In production, use a PDF library like `pdf` for proper PDF generation.
  Future<String> exportTripReport(Trip trip) async {
    final analytics = trip.analytics;
    if (analytics == null) {
      throw Exception('Trip has no analytics data');
    }

    final buffer = StringBuffer();
    _writeHeader(buffer, 'TRIP REPORT');
    buffer.writeln();
    buffer.writeln('Trip: ${trip.name ?? "Unnamed Trip"}');
    buffer.writeln('Start: ${_dateFormat.format(trip.startTime)}');
    if (trip.endTime != null) {
      buffer.writeln('End: ${_dateFormat.format(trip.endTime!)}');
    }
    if (trip.startAddress != null) {
      buffer.writeln('From: ${trip.startAddress}');
    }
    if (trip.endAddress != null) {
      buffer.writeln('To: ${trip.endAddress}');
    }
    buffer.writeln();

    _writeSection(buffer, 'SUMMARY');
    buffer.writeln(
      'Distance:       ${analytics.totalDistanceKm.toStringAsFixed(1)} km',
    );
    buffer.writeln(
      'Duration:       ${_formatDuration(analytics.totalDuration)}',
    );
    buffer.writeln(
      'Avg Speed:      ${analytics.avgSpeedKmh.toStringAsFixed(1)} km/h',
    );
    buffer.writeln(
      'Max Speed:      ${analytics.maxSpeedKmh.toStringAsFixed(1)} km/h',
    );
    buffer.writeln(
      'Fuel Est:       ${analytics.fuelEfficiencyEstimate.toStringAsFixed(1)} L/100km',
    );
    buffer.writeln();

    _writeSection(buffer, 'DRIVING SCORES');
    buffer.writeln(
      'Overall:        ${analytics.overallScore.toStringAsFixed(0)}/100 (${analytics.grade})',
    );
    buffer.writeln(
      'Braking:        ${analytics.brakingScore.toStringAsFixed(0)}/100',
    );
    buffer.writeln(
      'Acceleration:   ${analytics.accelerationScore.toStringAsFixed(0)}/100',
    );
    buffer.writeln(
      'Cornering:      ${analytics.corneringScore.toStringAsFixed(0)}/100',
    );
    buffer.writeln(
      'Speed:          ${analytics.speedScore.toStringAsFixed(0)}/100',
    );
    buffer.writeln(
      'Smoothness:     ${analytics.smoothnessScore.toStringAsFixed(0)}/100',
    );
    buffer.writeln(
      'Focus:          ${analytics.focusScore.toStringAsFixed(0)}/100',
    );
    buffer.writeln(
      'Stability:      ${analytics.stabilityScore.toStringAsFixed(0)}/100',
    );
    buffer.writeln();

    _writeSection(buffer, 'DRIVING EVENTS');
    buffer.writeln('Harsh Braking:       ${analytics.harshBrakingCount}');
    buffer.writeln('Harsh Acceleration:  ${analytics.harshAccelerationCount}');
    buffer.writeln('Sharp Turns:         ${analytics.sharpTurnCount}');
    buffer.writeln('Sudden Stops:        ${analytics.suddenStopCount}');
    buffer.writeln('High G-Force:        ${analytics.highGForceCount}');
    buffer.writeln('Speeding:            ${analytics.speedingCount}');
    buffer.writeln('Phone Usage:         ${analytics.phoneUsageCount}');
    buffer.writeln();

    if (trip.events.isNotEmpty) {
      _writeSection(buffer, 'EVENT TIMELINE');
      final timeFormat = DateFormat('h:mm:ss a');
      for (final event in trip.events) {
        if (event.isNegative) {
          buffer.writeln(
            '  ${timeFormat.format(event.timestamp)} - ${_eventName(event.type)} '
            '(intensity: ${(event.intensity * 100).toStringAsFixed(0)}%)',
          );
        }
      }
      buffer.writeln();
    }

    _writeFooter(buffer);

    return _saveReport(buffer.toString(), 'trip_${trip.id}');
  }

  /// Generates a weekly summary report file.
  Future<String> exportWeeklySummary(
    List<Trip> trips,
    DateTime weekStart,
    DateTime weekEnd,
  ) async {
    final completed = trips
        .where((t) => t.status == TripStatus.completed && t.analytics != null)
        .toList();

    final buffer = StringBuffer();
    _writeHeader(buffer, 'WEEKLY DRIVING REPORT');
    buffer.writeln();
    buffer.writeln(
      'Period: ${_shortDateFormat.format(weekStart)} - ${_shortDateFormat.format(weekEnd)}',
    );
    buffer.writeln('Total Trips: ${completed.length}');
    buffer.writeln();

    if (completed.isEmpty) {
      buffer.writeln('No completed trips this week.');
      _writeFooter(buffer);
      return _saveReport(
        buffer.toString(),
        'weekly_${_shortDateFormat.format(weekStart).replaceAll(' ', '_')}',
      );
    }

    final analyticsList = completed.map((t) => t.analytics!).toList();
    final avgScore =
        analyticsList.map((a) => a.overallScore).reduce((a, b) => a + b) /
        analyticsList.length;
    final totalDist = analyticsList.fold<double>(
      0,
      (s, a) => s + a.totalDistanceKm,
    );
    final totalDurMs = analyticsList.fold<int>(
      0,
      (s, a) => s + a.totalDuration.inMilliseconds,
    );

    _writeSection(buffer, 'SUMMARY');
    buffer.writeln('Average Score:   ${avgScore.toStringAsFixed(0)}/100');
    buffer.writeln('Total Distance:  ${totalDist.toStringAsFixed(1)} km');
    buffer.writeln(
      'Total Duration:  ${_formatDuration(Duration(milliseconds: totalDurMs))}',
    );
    buffer.writeln();

    _writeSection(buffer, 'TRIP BREAKDOWN');
    for (final trip in completed) {
      final a = trip.analytics!;
      buffer.writeln(
        '  ${_shortDateFormat.format(trip.startTime)} | ${trip.name ?? "Unnamed"} | '
        '${a.totalDistanceKm.toStringAsFixed(1)} km | '
        'Score: ${a.overallScore.toStringAsFixed(0)} (${a.grade})',
      );
    }
    buffer.writeln();

    _writeSection(buffer, 'EVENT TOTALS');
    final harshBraking = analyticsList.fold<int>(
      0,
      (s, a) => s + a.harshBrakingCount,
    );
    final harshAccel = analyticsList.fold<int>(
      0,
      (s, a) => s + a.harshAccelerationCount,
    );
    final sharpTurns = analyticsList.fold<int>(
      0,
      (s, a) => s + a.sharpTurnCount,
    );
    final speeding = analyticsList.fold<int>(0, (s, a) => s + a.speedingCount);
    buffer.writeln('Harsh Braking:       $harshBraking');
    buffer.writeln('Harsh Acceleration:  $harshAccel');
    buffer.writeln('Sharp Turns:         $sharpTurns');
    buffer.writeln('Speeding:            $speeding');
    buffer.writeln();

    _writeFooter(buffer);

    return _saveReport(
      buffer.toString(),
      'weekly_${_shortDateFormat.format(weekStart).replaceAll(' ', '_')}',
    );
  }

  /// Generates a monthly summary report file.
  Future<String> exportMonthlySummary(
    List<Trip> trips,
    DateTime monthStart,
    DateTime monthEnd,
  ) async {
    final completed = trips
        .where((t) => t.status == TripStatus.completed && t.analytics != null)
        .toList();

    final buffer = StringBuffer();
    _writeHeader(buffer, 'MONTHLY DRIVING REPORT');
    buffer.writeln();
    buffer.writeln('Period: ${DateFormat('MMMM yyyy').format(monthStart)}');
    buffer.writeln('Total Trips: ${completed.length}');
    buffer.writeln();

    if (completed.isEmpty) {
      buffer.writeln('No completed trips this month.');
      _writeFooter(buffer);
      return _saveReport(
        buffer.toString(),
        'monthly_${DateFormat('yyyy_MM').format(monthStart)}',
      );
    }

    final analyticsList = completed.map((t) => t.analytics!).toList();
    final scores = analyticsList.map((a) => a.overallScore).toList()..sort();
    final avgScore = scores.reduce((a, b) => a + b) / scores.length;
    final totalDist = analyticsList.fold<double>(
      0,
      (s, a) => s + a.totalDistanceKm,
    );
    final totalDurMs = analyticsList.fold<int>(
      0,
      (s, a) => s + a.totalDuration.inMilliseconds,
    );

    _writeSection(buffer, 'MONTHLY SUMMARY');
    buffer.writeln('Average Score:   ${avgScore.toStringAsFixed(0)}/100');
    buffer.writeln('Best Score:      ${scores.last.toStringAsFixed(0)}/100');
    buffer.writeln('Worst Score:     ${scores.first.toStringAsFixed(0)}/100');
    buffer.writeln('Total Distance:  ${totalDist.toStringAsFixed(1)} km');
    buffer.writeln(
      'Total Duration:  ${_formatDuration(Duration(milliseconds: totalDurMs))}',
    );
    buffer.writeln();

    // Weekly breakdown within the month
    _writeSection(buffer, 'WEEKLY BREAKDOWN');
    for (int week = 0; week < 5; week++) {
      final wStart = monthStart.add(Duration(days: week * 7));
      if (wStart.isAfter(monthEnd)) break;
      final wEnd = wStart.add(const Duration(days: 7));

      final weekTrips = completed.where(
        (t) =>
            t.startTime.isAfter(wStart) &&
            t.startTime.isBefore(wEnd.isBefore(monthEnd) ? wEnd : monthEnd),
      );
      final weekAnalytics = weekTrips
          .where((t) => t.analytics != null)
          .map((t) => t.analytics!)
          .toList();

      if (weekAnalytics.isNotEmpty) {
        final wAvg =
            weekAnalytics.map((a) => a.overallScore).reduce((a, b) => a + b) /
            weekAnalytics.length;
        buffer.writeln(
          '  Week ${week + 1}: ${weekAnalytics.length} trips, Avg ${wAvg.toStringAsFixed(0)}/100',
        );
      } else {
        buffer.writeln('  Week ${week + 1}: No trips');
      }
    }
    buffer.writeln();

    _writeFooter(buffer);

    return _saveReport(
      buffer.toString(),
      'monthly_${DateFormat('yyyy_MM').format(monthStart)}',
    );
  }

  void _writeHeader(StringBuffer buffer, String title) {
    buffer.writeln('╔══════════════════════════════════════════╗');
    buffer.writeln('║     TripPulse AI — $title');
    buffer.writeln('╚══════════════════════════════════════════╝');
  }

  void _writeSection(StringBuffer buffer, String title) {
    buffer.writeln('── $title ${"─" * (36 - title.length)}');
  }

  void _writeFooter(StringBuffer buffer) {
    buffer.writeln('══════════════════════════════════════════');
    buffer.writeln('  Generated by TripPulse AI');
    buffer.writeln('  ${_dateFormat.format(DateTime.now())}');
    buffer.writeln('══════════════════════════════════════════');
  }

  Future<String> _saveReport(String content, String name) async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/reports/${name}_report.txt');
    await file.parent.create(recursive: true);
    await file.writeAsString(content);
    return file.path;
  }

  String _formatDuration(Duration duration) {
    final hrs = duration.inHours;
    final mins = duration.inMinutes % 60;
    if (hrs > 0) return '${hrs}h ${mins}m';
    return '${mins}m';
  }

  String _eventName(dynamic type) {
    final name = type.toString().split('.').last;
    return name
        .replaceAllMapped(RegExp(r'[A-Z]'), (m) => ' ${m.group(0)}')
        .trim();
  }
}

final pdfExportServiceProvider = Provider<PdfExportService>((ref) {
  return PdfExportService();
});
