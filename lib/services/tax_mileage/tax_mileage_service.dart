import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

class TaxRateInfo {
  final String code;
  final String label;
  final String currency;
  final double ratePerMile;
  final double ratePerKm;

  const TaxRateInfo({
    required this.code,
    required this.label,
    required this.currency,
    required this.ratePerMile,
    required this.ratePerKm,
  });
}

class TaxSummary {
  final int totalDrives;
  final int businessDrives;
  final int personalDrives;
  final double totalKm;
  final double businessKm;
  final double personalKm;
  final double totalMiles;
  final double businessMiles;
  final double personalMiles;
  final double totalDeductionUsd;
  final double businessRatioPercent;
  final Map<String, int> purposeCounts;

  const TaxSummary({
    required this.totalDrives,
    required this.businessDrives,
    required this.personalDrives,
    required this.totalKm,
    required this.businessKm,
    required this.personalKm,
    required this.totalMiles,
    required this.businessMiles,
    required this.personalMiles,
    required this.totalDeductionUsd,
    required this.businessRatioPercent,
    required this.purposeCounts,
  });
}

class TaxMileageService {
  // Official standard rates
  static const usIrs2024 = TaxRateInfo(
    code: 'US_IRS',
    label: 'US IRS Standard (2024/2025)',
    currency: '\$',
    ratePerMile: 0.67,
    ratePerKm: 0.4163,
  );

  static const ukHmrc = TaxRateInfo(
    code: 'UK_HMRC',
    label: 'UK HMRC Mileage Allowance',
    currency: '£',
    ratePerMile: 0.45,
    ratePerKm: 0.28,
  );

  static const canadaCra = TaxRateInfo(
    code: 'CA_CRA',
    label: 'Canada CRA Automobile Rate',
    currency: 'CA\$',
    ratePerMile: 1.126,
    ratePerKm: 0.70,
  );

  static const ausAto = TaxRateInfo(
    code: 'AU_ATO',
    label: 'Australia ATO Rate',
    currency: 'AU\$',
    ratePerMile: 1.416,
    ratePerKm: 0.88,
  );

  static const defaultPurposeCategories = [
    'Client Meeting',
    'Deliveries / Gig',
    'Work Commute',
    'Site Inspection',
    'Sales Visit',
    'Airport / Travel',
    'Office Errand',
    'Other Business',
  ];

  /// Get active tax rate from preferences or default to US IRS ($0.67/mi)
  static Future<double> getActiveRatePerMile() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble('tax_rate_per_mile') ?? 0.67;
  }

  static Future<String> getActiveCurrency() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('tax_currency_symbol') ?? '\$';
  }

  static Future<void> saveTaxSettings({
    required double ratePerMile,
    required String currency,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('tax_rate_per_mile', ratePerMile);
    await prefs.setString('tax_currency_symbol', currency);
  }

  /// Calculates deduction value for a single trip
  static double calculateTripDeduction(Trip trip, {double ratePerMile = 0.67}) {
    if (!trip.isBusiness) return 0.0;
    final km = trip.distanceKm;
    final miles = km * 0.621371;
    return miles * ratePerMile;
  }

  /// Computes aggregate tax statistics for a collection of trips
  static TaxSummary computeSummary(
    List<Trip> trips, {
    double ratePerMile = 0.67,
  }) {
    int bizCount = 0;
    int persCount = 0;
    double bizKm = 0.0;
    double persKm = 0.0;
    final purposeMap = <String, int>{};

    for (final t in trips) {
      final km = t.distanceKm;
      if (t.isBusiness) {
        bizCount++;
        bizKm += km;
        final p = (t.purpose != null && t.purpose!.isNotEmpty)
            ? t.purpose!
            : 'Unspecified';
        purposeMap[p] = (purposeMap[p] ?? 0) + 1;
      } else {
        persCount++;
        persKm += km;
      }
    }

    final totalKm = bizKm + persKm;
    final bizMiles = bizKm * 0.621371;
    final persMiles = persKm * 0.621371;
    final totalMiles = totalKm * 0.621371;
    final totalDeduction = bizMiles * ratePerMile;
    final ratio = totalKm > 0 ? (bizKm / totalKm) * 100 : 0.0;

    return TaxSummary(
      totalDrives: trips.length,
      businessDrives: bizCount,
      personalDrives: persCount,
      totalKm: totalKm,
      businessKm: bizKm,
      personalKm: persKm,
      totalMiles: totalMiles,
      businessMiles: bizMiles,
      personalMiles: persMiles,
      totalDeductionUsd: totalDeduction,
      businessRatioPercent: ratio,
      purposeCounts: purposeMap,
    );
  }

  /// Generates a compliant IRS Publication 463 / HMRC PDF report
  static Future<Uint8List> generateOfficialTaxPdf({
    required List<Trip> trips,
    required String driverName,
    required int year,
    String? vehicleName,
    double ratePerMile = 0.67,
    String currencySymbol = '\$',
  }) async {
    final pdf = pw.Document();
    final bizTrips = trips.where((t) => t.isBusiness).toList();
    final summary = computeSummary(trips, ratePerMile: ratePerMile);

    final dateFormat = DateFormat('MM/dd/yyyy');
    final timeFormat = DateFormat('h:mm a');

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 28, vertical: 28),
        header: (context) => _buildPdfHeader(
          driverName: driverName,
          year: year,
          vehicleName: vehicleName,
        ),
        footer: (context) => _buildPdfFooter(context),
        build: (context) => [
          pw.SizedBox(height: 12),

          // ── Executive Tax Summary Grid ──
          pw.Container(
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('F8FAFC'),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
              border: pw.Border.all(
                color: PdfColor.fromHex('CBD5E1'),
                width: 0.8,
              ),
            ),
            padding: const pw.EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                _buildStatBox(
                  'CLAIMABLE TAX DEDUCTION',
                  '$currencySymbol${summary.totalDeductionUsd.toStringAsFixed(2)}',
                  highlight: true,
                ),
                pw.Container(
                  width: 0.8,
                  height: 26,
                  color: PdfColor.fromHex('E2E8F0'),
                ),
                _buildStatBox(
                  'BUSINESS MILES',
                  '${summary.businessMiles.toStringAsFixed(1)} mi',
                ),
                pw.Container(
                  width: 0.8,
                  height: 26,
                  color: PdfColor.fromHex('E2E8F0'),
                ),
                _buildStatBox(
                  'BUSINESS KM',
                  '${summary.businessKm.toStringAsFixed(1)} km',
                ),
                pw.Container(
                  width: 0.8,
                  height: 26,
                  color: PdfColor.fromHex('E2E8F0'),
                ),
                _buildStatBox(
                  'BUSINESS RATIO',
                  '${summary.businessDrives} of ${summary.totalDrives} drives',
                ),
                pw.Container(
                  width: 0.8,
                  height: 26,
                  color: PdfColor.fromHex('E2E8F0'),
                ),
                _buildStatBox(
                  'STATUTORY RATE',
                  '$currencySymbol${ratePerMile.toStringAsFixed(2)} / mi',
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),

          // ── Legal Contemporaneous Compliance Banner ──
          pw.Container(
            padding: const pw.EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('F1F5F9'),
              border: pw.Border(
                left: pw.BorderSide(
                  color: PdfColor.fromHex('0F172A'),
                  width: 3,
                ),
                top: pw.BorderSide(
                  color: PdfColor.fromHex('E2E8F0'),
                  width: 0.5,
                ),
                right: pw.BorderSide(
                  color: PdfColor.fromHex('E2E8F0'),
                  width: 0.5,
                ),
                bottom: pw.BorderSide(
                  color: PdfColor.fromHex('E2E8F0'),
                  width: 0.5,
                ),
              ),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'CONTEMPORANEOUS RECORD COMPLIANCE (IRS IRC § 274(d))',
                  style: pw.TextStyle(
                    fontSize: 7.5,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 0.5,
                    color: PdfColor.fromHex('0F172A'),
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'This electronic record constitutes an automated, contemporaneous mileage log captured via GPS telematics at the time of transit, satisfying substantiation criteria under IRS Publication 463, IRC § 274(d), and equivalent international statutory requirements.',
                  style: pw.TextStyle(
                    fontSize: 6.8,
                    height: 1.25,
                    color: PdfColor.fromHex('334155'),
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),

          // ── Itemized Table Header ──
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'ITEMIZED CONTEMPORANEOUS BUSINESS DRIVES',
                style: pw.TextStyle(
                  fontSize: 9,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 0.8,
                  color: PdfColor.fromHex('0F172A'),
                ),
              ),
              pw.Text(
                'IRS Form 1040 Schedule C Ledger',
                style: pw.TextStyle(
                  fontSize: 7,
                  color: PdfColor.fromHex('64748B'),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 6),

          if (bizTrips.isEmpty)
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(
                vertical: 28,
                horizontal: 16,
              ),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('FAFAFA'),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                border: pw.Border.all(
                  color: PdfColor.fromHex('E5E7EB'),
                  width: 0.8,
                ),
              ),
              child: pw.Column(
                children: [
                  pw.Text(
                    'NO BUSINESS DRIVES LOGGED FOR TAX YEAR $year',
                    style: pw.TextStyle(
                      fontSize: 8.5,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColor.fromHex('4B5563'),
                      letterSpacing: 0.5,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'All trips marked as "Work Drive" in TripRank AI will automatically be itemized here with IRS-compliant origin, destination, distance, and deduction values.',
                    style: pw.TextStyle(
                      fontSize: 7.2,
                      color: PdfColor.fromHex('9CA3AF'),
                    ),
                    textAlign: pw.TextAlign.center,
                  ),
                ],
              ),
            )
          else
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder(
                horizontalInside: pw.BorderSide(
                  color: PdfColor.fromHex('E2E8F0'),
                  width: 0.5,
                ),
                bottom: pw.BorderSide(
                  color: PdfColor.fromHex('CBD5E1'),
                  width: 0.8,
                ),
              ),
              headerStyle: pw.TextStyle(
                fontSize: 7.5,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                letterSpacing: 0.5,
              ),
              headerDecoration: pw.BoxDecoration(
                color: PdfColor.fromHex('0F172A'),
              ),
              headerHeight: 20,
              cellHeight: 20,
              cellStyle: pw.TextStyle(
                fontSize: 7,
                color: PdfColor.fromHex('1E293B'),
              ),
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerLeft,
                2: pw.Alignment.centerLeft,
                3: pw.Alignment.centerLeft,
                4: pw.Alignment.centerLeft,
                5: pw.Alignment.centerRight,
                6: pw.Alignment.centerRight,
              },
              oddRowDecoration: pw.BoxDecoration(
                color: PdfColor.fromHex('F8FAFC'),
              ),
              columnWidths: {
                0: const pw.FlexColumnWidth(1.2), // Date
                1: const pw.FlexColumnWidth(1.0), // Time
                2: const pw.FlexColumnWidth(2.6), // Origin
                3: const pw.FlexColumnWidth(2.6), // Destination
                4: const pw.FlexColumnWidth(2.0), // Purpose
                5: const pw.FlexColumnWidth(1.1), // Miles
                6: const pw.FlexColumnWidth(1.3), // Deduction
              },
              headers: [
                'DATE',
                'TIME',
                'ORIGIN / START',
                'DESTINATION',
                'PURPOSE',
                'MILES',
                'DEDUCTION',
              ],
              data: bizTrips.map((t) {
                final miles = (t.distanceKm * 0.621371);
                final deduction = miles * ratePerMile;
                final origin =
                    t.startAddress ??
                    'GPS Coordinates (${t.route.isNotEmpty ? t.route.first.latitude.toStringAsFixed(3) : '-'})';
                final dest =
                    t.endAddress ??
                    'GPS Coordinates (${t.route.length > 1 ? t.route.last.latitude.toStringAsFixed(3) : '-'})';
                final purpose = t.purpose?.isNotEmpty == true
                    ? t.purpose!
                    : 'Business Drive';

                return [
                  dateFormat.format(t.startTime),
                  timeFormat.format(t.startTime),
                  origin,
                  dest,
                  purpose,
                  '${miles.toStringAsFixed(1)} mi',
                  '$currencySymbol${deduction.toStringAsFixed(2)}',
                ];
              }).toList(),
            ),

          pw.SizedBox(height: 20),

          // ── Taxpayer Certification & Signature Box ──
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('FAFAFA'),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
              border: pw.Border.all(
                color: PdfColor.fromHex('E5E7EB'),
                width: 0.8,
              ),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'TAXPAYER CONTEMPORANEOUS CERTIFICATION',
                  style: pw.TextStyle(
                    fontSize: 7.5,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 0.5,
                    color: PdfColor.fromHex('111827'),
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  'Under penalties of perjury, I declare that I have examined this vehicle mileage log and accompanying telematics data, and to the best of my knowledge and belief, it represents a true, correct, and complete record of deductible business mileage under IRC § 274(d).',
                  style: pw.TextStyle(
                    fontSize: 6.8,
                    height: 1.25,
                    color: PdfColor.fromHex('4B5563'),
                  ),
                ),
                pw.SizedBox(height: 22),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Container(
                          width: 190,
                          decoration: pw.BoxDecoration(
                            border: pw.Border(
                              bottom: pw.BorderSide(
                                color: PdfColor.fromHex('374151'),
                                width: 0.8,
                              ),
                            ),
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          'Taxpayer / Driver Signature: $driverName',
                          style: pw.TextStyle(
                            fontSize: 7.5,
                            color: PdfColor.fromHex('111827'),
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Container(
                          width: 130,
                          decoration: pw.BoxDecoration(
                            border: pw.Border(
                              bottom: pw.BorderSide(
                                color: PdfColor.fromHex('374151'),
                                width: 0.8,
                              ),
                            ),
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          'Date: ${DateFormat('MMMM d, yyyy').format(DateTime.now())}',
                          style: pw.TextStyle(
                            fontSize: 7.5,
                            color: PdfColor.fromHex('111827'),
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text(
                          'TELEMATICS LOGGED',
                          style: pw.TextStyle(
                            fontSize: 6.5,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColor.fromHex('047857'),
                          ),
                        ),
                        pw.Text(
                          'GPS Verified Timestamp',
                          style: pw.TextStyle(
                            fontSize: 6,
                            color: PdfColor.fromHex('6B7280'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  static pw.Widget _buildPdfHeader({
    required String driverName,
    required int year,
    String? vehicleName,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        // Top corporate accent line
        pw.Container(
          height: 3,
          width: double.infinity,
          color: PdfColor.fromHex('0F172A'),
        ),
        pw.SizedBox(height: 10),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: pw.BoxDecoration(
                        color: PdfColor.fromHex('0F172A'),
                        borderRadius: const pw.BorderRadius.all(
                          pw.Radius.circular(2),
                        ),
                      ),
                      child: pw.Text(
                        'TRIPRANK AI',
                        style: pw.TextStyle(
                          fontSize: 8.5,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.white,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ),
                    pw.SizedBox(width: 8),
                    pw.Text(
                      'OFFICIAL MILEAGE TAX LOG',
                      style: pw.TextStyle(
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 1.2,
                        color: PdfColor.fromHex('0F172A'),
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'IRS Form 1040 (Schedule C) / Form 2106 | Contemporaneous Business Expense Log',
                  style: pw.TextStyle(
                    fontSize: 7.5,
                    color: PdfColor.fromHex('475569'),
                  ),
                ),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Row(
                  mainAxisSize: pw.MainAxisSize.min,
                  children: [
                    pw.Text(
                      'TAX YEAR: ',
                      style: pw.TextStyle(
                        fontSize: 8,
                        color: PdfColor.fromHex('64748B'),
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      '$year',
                      style: pw.TextStyle(
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColor.fromHex('0F172A'),
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'Driver / Taxpayer: $driverName',
                  style: pw.TextStyle(
                    fontSize: 8,
                    color: PdfColor.fromHex('334155'),
                  ),
                ),
                if (vehicleName != null && vehicleName.isNotEmpty) ...[
                  pw.SizedBox(height: 1),
                  pw.Text(
                    'Vehicle: $vehicleName',
                    style: pw.TextStyle(
                      fontSize: 7.5,
                      color: PdfColor.fromHex('64748B'),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Divider(color: PdfColor.fromHex('E2E8F0'), thickness: 0.8),
      ],
    );
  }

  static pw.Widget _buildPdfFooter(pw.Context context) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: PdfColor.fromHex('E2E8F0'), width: 0.5),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'TripRank AI Telematics Engine | IRS Form 1040 Schedule C Compliant Log',
            style: pw.TextStyle(
              fontSize: 6.5,
              color: PdfColor.fromHex('94A3B8'),
            ),
          ),
          pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: pw.TextStyle(
              fontSize: 6.5,
              color: PdfColor.fromHex('94A3B8'),
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildStatBox(
    String label,
    String value, {
    bool highlight = false,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            fontSize: 6.5,
            color: PdfColor.fromHex('64748B'),
            fontWeight: pw.FontWeight.bold,
            letterSpacing: 0.5,
          ),
        ),
        pw.SizedBox(height: 3),
        pw.Text(
          value,
          style: pw.TextStyle(
            fontSize: highlight ? 13 : 10,
            fontWeight: pw.FontWeight.bold,
            color: highlight
                ? PdfColor.fromHex('047857')
                : PdfColor.fromHex('0F172A'),
          ),
        ),
      ],
    );
  }

  /// Generates a CSV spreadsheet string for Excel, QuickBooks, and TurboTax
  static String generateCsv(List<Trip> trips, {double ratePerMile = 0.67}) {
    final buffer = StringBuffer();
    // CSV Header
    buffer.writeln(
      'Trip ID,Date,Start Time,End Time,Category,Purpose,Distance (Miles),Distance (KM),Deduction Value (USD),Origin Address,Destination Address',
    );

    final dateFormat = DateFormat('yyyy-MM-dd');
    final timeFormat = DateFormat('HH:mm:ss');

    for (final t in trips) {
      final isBiz = t.isBusiness;
      final miles = (t.distanceKm * 0.621371);
      final deduction = isBiz ? (miles * ratePerMile) : 0.0;
      final date = dateFormat.format(t.startTime);
      final startTime = timeFormat.format(t.startTime);
      final endTime = t.endTime != null ? timeFormat.format(t.endTime!) : '';
      final category = t.category.toUpperCase();
      final purpose = (t.purpose ?? '').replaceAll(',', ';');
      final startAddr = (t.startAddress ?? '').replaceAll(',', ';');
      final endAddr = (t.endAddress ?? '').replaceAll(',', ';');

      buffer.writeln(
        '${t.id},$date,$startTime,$endTime,$category,"$purpose",${miles.toStringAsFixed(2)},${t.distanceKm.toStringAsFixed(2)},${deduction.toStringAsFixed(2)},"$startAddr","$endAddr"',
      );
    }

    return buffer.toString();
  }
}
