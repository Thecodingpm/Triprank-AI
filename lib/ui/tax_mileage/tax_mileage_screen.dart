import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/features/tax_mileage/viewmodel/tax_mileage_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/services/tax_mileage/tax_mileage_service.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Tax & Business Mileage Log Screen — TripRank AI Telematics Edition
// Dark telemetry cockpit styling: OLED Black, hairline borders, Cyan & Gold accents
// ─────────────────────────────────────────────────────────────────────────────

class TaxMileageScreen extends ConsumerWidget {
  const TaxMileageScreen({super.key});

  static const Color _bgDark = Color(0xFF000000);
  static const Color _cardBg = Color(0xFF0D0F14);
  static const Color _cardBorder = Color(0xFF1E222D);
  static const Color _cyanAccent = Color(0xFF00F0FF);
  static const Color _goldAccent = Color(0xFFFFB800);
  static const Color _emeraldAccent = Color(0xFF00E676);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(taxMileageProvider);
    final vm = ref.read(taxMileageProvider.notifier);
    final isPro = ref.watch(premiumServiceProvider).isPremium;

    return Scaffold(
      backgroundColor: _bgDark,
      body: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _TaxGridPainter())),
          SafeArea(
            child: Column(
              children: [
                _buildAppBar(context, state, vm),
                Expanded(
                  child: state.isLoading
                      ? const Center(
                          child: CircularProgressIndicator(
                            color: _cyanAccent,
                            strokeWidth: 2,
                          ),
                        )
                      : RefreshIndicator(
                          color: _cyanAccent,
                          backgroundColor: _cardBg,
                          onRefresh: () => vm.loadData(),
                          child: ListView(
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 6,
                            ),
                            children: [
                              _buildYearSelector(state, vm),
                              const SizedBox(height: 12),
                              _buildHeroTaxCard(context, ref, state, isPro),
                              const SizedBox(height: 14),
                              _buildStatsRow(state),
                              const SizedBox(height: 16),
                              _buildFilterTabs(state, vm),
                              const SizedBox(height: 12),
                              _buildTripsList(context, state, vm),
                              const SizedBox(height: 36),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppBar(
    BuildContext context,
    TaxMileageState state,
    TaxMileageViewModel vm,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go(AppRoutes.dashboard);
              }
            },
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: _cardBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _cardBorder),
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
                size: 15,
              ),
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'TAX MILEAGE',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2.0,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(width: 6),
                    Icon(Icons.verified_rounded, size: 14, color: _cyanAccent),
                  ],
                ),
                SizedBox(height: 2),
                Text(
                  'IRS & HMRC TELEMATICS EXPENSE LOG',
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                    color: Colors.white38,
                  ),
                ),
              ],
            ),
          ),
          // Country / Rate Selector Capsule
          GestureDetector(
            onTap: () => _showTaxRateSettingsDialog(context, state, vm),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF141722),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _cyanAccent.withValues(alpha: 0.35)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.tune_rounded, size: 13, color: _cyanAccent),
                  const SizedBox(width: 5),
                  Text(
                    '${state.currencySymbol}${state.ratePerMile.toStringAsFixed(2)}/mi',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: _cyanAccent,
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.arrow_drop_down_rounded,
                    size: 16,
                    color: _cyanAccent,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildYearSelector(TaxMileageState state, TaxMileageViewModel vm) {
    final currentYear = DateTime.now().year;
    final years = [currentYear, currentYear - 1, null];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: years.map((y) {
          final isSelected = state.selectedYear == y;
          final label = y != null ? '$y TAX YEAR' : 'ALL TIME';

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () => vm.setYear(y),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? _cyanAccent.withValues(alpha: 0.15)
                      : _cardBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected ? _cyanAccent : _cardBorder,
                    width: isSelected ? 1.2 : 1.0,
                  ),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                    color: isSelected ? _cyanAccent : Colors.white54,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildHeroTaxCard(
    BuildContext context,
    WidgetRef ref,
    TaxMileageState state,
    bool isPro,
  ) {
    final summary = state.summary;
    final totalDeduction = summary?.totalDeductionUsd ?? 0.0;
    final bizMiles = summary?.businessMiles ?? 0.0;
    final bizDrives = summary?.businessDrives ?? 0;
    final bizRatio = summary?.businessRatioPercent ?? 0.0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF131722), Color(0xFF0B0D13)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _cyanAccent.withValues(alpha: 0.25),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: _cyanAccent.withValues(alpha: 0.06),
            blurRadius: 24,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: _cyanAccent.withValues(alpha: 0.35),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.shield_outlined, size: 12, color: _cyanAccent),
                    SizedBox(width: 5),
                    Text(
                      'IRS PUB 463 & HMRC AUDIT-READY',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                        color: _cyanAccent,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1F2D),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '$bizDrives WORK DRIVES',
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                    color: Colors.white70,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'TOTAL ESTIMATED WRITE-OFF',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 2.2,
              color: Colors.white54,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${state.currencySymbol}${NumberFormat('#,##0.00').format(totalDeduction)}',
                style: const TextStyle(
                  fontSize: 38,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1.0,
                  color: _goldAccent,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _emeraldAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: _emeraldAccent.withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  '${bizMiles.toStringAsFixed(1)} mi logged',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _emeraldAccent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Visual Telemetry Progress Bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 6,
              child: Row(
                children: [
                  Expanded(
                    flex: (bizRatio * 10).round().clamp(1, 1000),
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [_cyanAccent, Color(0xFF0072FF)],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: ((100 - bizRatio) * 10).round().clamp(1, 1000),
                    child: Container(color: const Color(0xFF202532)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Work: ${bizRatio.toStringAsFixed(0)}% (${summary?.businessMiles.toStringAsFixed(1) ?? 0} mi)',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: _cyanAccent,
                ),
              ),
              Text(
                'Personal: ${(100 - bizRatio).toStringAsFixed(0)}% (${summary?.personalMiles.toStringAsFixed(1) ?? 0} mi)',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: Colors.white38,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Export Actions Row
          Row(
            children: [
              // PDF Export Button
              Expanded(
                flex: 3,
                child: GestureDetector(
                  onTap: () => _handlePdfExport(context, ref, state, isPro),
                  child: Container(
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFFC72C), Color(0xFFFF9900)],
                      ),
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(
                            0xFFFFB800,
                          ).withValues(alpha: 0.25),
                          blurRadius: 12,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.picture_as_pdf_rounded,
                            size: 16,
                            color: Colors.black,
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'EXPORT TAX PDF',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.0,
                              color: Colors.black,
                            ),
                          ),
                          if (!isPro) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'PRO',
                                style: TextStyle(
                                  fontSize: 8,
                                  fontWeight: FontWeight.w900,
                                  color: _goldAccent,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // CSV Export Button
              Expanded(
                flex: 2,
                child: GestureDetector(
                  onTap: () => _handleCsvExport(context, ref, state, isPro),
                  child: Container(
                    height: 46,
                    decoration: BoxDecoration(
                      color: const Color(0xFF141722),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _cardBorder),
                    ),
                    child: const Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.table_chart_rounded,
                            size: 14,
                            color: Colors.white70,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'CSV EXCEL',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatsRow(TaxMileageState state) {
    final s = state.summary;
    final totalKm = s?.totalKm ?? 0.0;
    final bizMiles = s?.businessMiles ?? 0.0;
    final bizDrives = s?.businessDrives ?? 0;
    final avgWriteOff = bizDrives > 0
        ? (s?.totalDeductionUsd ?? 0.0) / bizDrives
        : 0.0;

    return Row(
      children: [
        _buildStatTile(
          title: 'WORK MILES',
          value: '${bizMiles.toStringAsFixed(0)} mi',
          subtitle: '$bizDrives drives',
          accentColor: _cyanAccent,
          icon: Icons.work_outline_rounded,
        ),
        const SizedBox(width: 8),
        _buildStatTile(
          title: 'TOTAL LOGGED',
          value: '${(totalKm * 0.621371).toStringAsFixed(0)} mi',
          subtitle: '${s?.totalDrives ?? 0} total trips',
          accentColor: const Color(0xFF7C4DFF),
          icon: Icons.alt_route_rounded,
        ),
        const SizedBox(width: 8),
        _buildStatTile(
          title: 'AVG PER TRIP',
          value: '${state.currencySymbol}${avgWriteOff.toStringAsFixed(2)}',
          subtitle: 'tax saving',
          accentColor: _goldAccent,
          icon: Icons.savings_outlined,
        ),
      ],
    );
  }

  Widget _buildStatTile({
    required String title,
    required String value,
    required String subtitle,
    required Color accentColor,
    required IconData icon,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: _cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 12, color: accentColor),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: Colors.white38,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w500,
                color: Colors.white38,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterTabs(TaxMileageState state, TaxMileageViewModel vm) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _cardBorder),
      ),
      child: Row(
        children: [
          _buildFilterChip(
            'ALL (${state.trips.length})',
            TaxCategoryFilter.all,
            state.filter,
            vm,
          ),
          _buildFilterChip(
            'WORK (${state.summary?.businessDrives ?? 0})',
            TaxCategoryFilter.business,
            state.filter,
            vm,
          ),
          _buildFilterChip(
            'PERSONAL (${state.summary?.personalDrives ?? 0})',
            TaxCategoryFilter.personal,
            state.filter,
            vm,
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(
    String label,
    TaxCategoryFilter filter,
    TaxCategoryFilter current,
    TaxMileageViewModel vm,
  ) {
    final isSelected = filter == current;
    return Expanded(
      child: GestureDetector(
        onTap: () => vm.setFilter(filter),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF1E2435) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected
                  ? _cyanAccent.withValues(alpha: 0.5)
                  : Colors.transparent,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
                color: isSelected ? _cyanAccent : Colors.white38,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTripsList(
    BuildContext context,
    TaxMileageState state,
    TaxMileageViewModel vm,
  ) {
    final trips = state.filteredTrips;

    if (trips.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(36),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _cardBorder),
        ),
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: _cyanAccent.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.directions_car_filled_outlined,
                size: 26,
                color: _cyanAccent,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'AUTOMATIC DAILY TRACKING ACTIVE',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Every drive you complete is automatically logged here with exact mileage, GPS routes, and deductible write-off amounts.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.5,
                color: Colors.white54,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: trips
          .map((t) => _buildTripCard(context, t, state, vm))
          .toList(),
    );
  }

  Widget _buildTripCard(
    BuildContext context,
    Trip trip,
    TaxMileageState state,
    TaxMileageViewModel vm,
  ) {
    final isBiz = trip.isBusiness;
    final miles = (trip.distanceKm * 0.621371);
    final deduction = miles * state.ratePerMile;
    final formattedDate = DateFormat(
      'EEE, MMM d, yyyy • h:mm a',
    ).format(trip.startTime);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isBiz ? _cyanAccent.withValues(alpha: 0.35) : _cardBorder,
          width: isBiz ? 1.2 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Date + Work/Personal Pill Toggle
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                formattedDate,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: Colors.white54,
                ),
              ),
              // Category Toggle Switch
              GestureDetector(
                onTap: () => vm.toggleCategory(trip),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isBiz
                        ? _cyanAccent.withValues(alpha: 0.15)
                        : const Color(0xFF161922),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isBiz ? _cyanAccent : const Color(0xFF333846),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isBiz
                            ? Icons.business_center_rounded
                            : Icons.home_rounded,
                        size: 11,
                        color: isBiz ? _cyanAccent : Colors.white54,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isBiz ? 'WORK' : 'PERSONAL',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.0,
                          color: isBiz ? _cyanAccent : Colors.white54,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.swap_horiz_rounded,
                        size: 12,
                        color: isBiz ? _cyanAccent : Colors.white38,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Route: Origin to Destination with crisp markers
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Column(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: _cyanAccent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  Container(
                    width: 1.5,
                    height: 14,
                    color: const Color(0xFF262B3A),
                  ),
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: Color(0xFF7C4DFF),
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      trip.startAddress ?? 'Start Location',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      trip.endAddress ?? 'Destination',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white70,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Purpose Tag & Deduction Value
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              GestureDetector(
                onTap: isBiz
                    ? () => _showPurposeSelectorDialog(context, trip, vm)
                    : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: isBiz ? const Color(0xFF161B26) : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isBiz
                          ? const Color(0xFF2A3144)
                          : Colors.transparent,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isBiz
                            ? Icons.edit_note_rounded
                            : Icons.remove_circle_outline,
                        size: 13,
                        color: isBiz ? _cyanAccent : Colors.white24,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isBiz
                            ? (trip.purpose?.isNotEmpty == true
                                  ? trip.purpose!
                                  : 'Add Business Purpose +')
                            : 'Personal Drive (No deduction)',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: isBiz ? Colors.white : Colors.white38,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Distance & Write-off amount
              Row(
                children: [
                  Text(
                    '${miles.toStringAsFixed(1)} mi',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white54,
                    ),
                  ),
                  if (isBiz) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _goldAccent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: _goldAccent.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Text(
                        '+${state.currencySymbol}${deduction.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          color: _goldAccent,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showPurposeSelectorDialog(
    BuildContext context,
    Trip trip,
    TaxMileageViewModel vm,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F121A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'SELECT BUSINESS PURPOSE',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.5,
                        color: Colors.white,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.close,
                        color: Colors.white54,
                        size: 18,
                      ),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                const Text(
                  'Tax authorities require a business description for audit compliance.',
                  style: TextStyle(fontSize: 11.5, color: Colors.white54),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: TaxMileageService.defaultPurposeCategories.map((p) {
                    final isCurrent = trip.purpose == p;
                    return GestureDetector(
                      onTap: () {
                        vm.updatePurpose(trip, p);
                        Navigator.of(ctx).pop();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: isCurrent
                              ? _cyanAccent.withValues(alpha: 0.15)
                              : const Color(0xFF161924),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isCurrent ? _cyanAccent : _cardBorder,
                          ),
                        ),
                        child: Text(
                          p,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: isCurrent ? _cyanAccent : Colors.white70,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showTaxRateSettingsDialog(
    BuildContext context,
    TaxMileageState state,
    TaxMileageViewModel vm,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F121A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'TAX DEDUCTION STANDARD RATE',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.5,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Select your country standard mileage deduction rate:',
                  style: TextStyle(fontSize: 11.5, color: Colors.white54),
                ),
                const SizedBox(height: 16),
                _buildRateOption(
                  ctx,
                  vm,
                  TaxMileageService.usIrs2024,
                  state.ratePerMile,
                ),
                _buildRateOption(
                  ctx,
                  vm,
                  TaxMileageService.ukHmrc,
                  state.ratePerMile,
                ),
                _buildRateOption(
                  ctx,
                  vm,
                  TaxMileageService.canadaCra,
                  state.ratePerMile,
                ),
                _buildRateOption(
                  ctx,
                  vm,
                  TaxMileageService.ausAto,
                  state.ratePerMile,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildRateOption(
    BuildContext ctx,
    TaxMileageViewModel vm,
    TaxRateInfo info,
    double currentRate,
  ) {
    final isSelected = (currentRate - info.ratePerMile).abs() < 0.001;

    return GestureDetector(
      onTap: () {
        vm.updateRate(info.ratePerMile, info.currency);
        Navigator.of(ctx).pop();
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected
              ? _cyanAccent.withValues(alpha: 0.12)
              : const Color(0xFF161924),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? _cyanAccent : _cardBorder,
            width: isSelected ? 1.2 : 1.0,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  info.label,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${info.currency}${info.ratePerMile.toStringAsFixed(2)} / mile (${info.currency}${info.ratePerKm.toStringAsFixed(2)} / km)',
                  style: const TextStyle(fontSize: 10.5, color: Colors.white54),
                ),
              ],
            ),
            if (isSelected)
              const Icon(
                Icons.check_circle_rounded,
                size: 18,
                color: _cyanAccent,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _handlePdfExport(
    BuildContext context,
    WidgetRef ref,
    TaxMileageState state,
    bool isPro,
  ) async {
    if (!isPro) {
      _showUpgradePaywall(context);
      return;
    }

    try {
      final profile = ref.read(userProfileServiceProvider);
      final displayName = await profile.getDisplayName();
      final vehicle = await profile.getVehicle();
      final vehicleName = vehicle.isNotEmpty ? vehicle.fullName : null;
      final year = state.selectedYear ?? DateTime.now().year;

      final pdfBytes = await TaxMileageService.generateOfficialTaxPdf(
        trips: state.trips,
        driverName: displayName.isNotEmpty ? displayName : 'Driver',
        year: year,
        vehicleName: vehicleName,
        ratePerMile: state.ratePerMile,
        currencySymbol: state.currencySymbol,
      );

      await Printing.layoutPdf(
        name: 'TripRank_Tax_Mileage_Log_$year.pdf',
        onLayout: (_) async => pdfBytes,
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error generating PDF: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  Future<void> _handleCsvExport(
    BuildContext context,
    WidgetRef ref,
    TaxMileageState state,
    bool isPro,
  ) async {
    if (!isPro) {
      _showUpgradePaywall(context);
      return;
    }

    try {
      final box = context.findRenderObject() as RenderBox?;
      final origin =
          box != null &&
              box.hasSize &&
              box.size.width > 0 &&
              box.size.height > 0
          ? (box.localToGlobal(Offset.zero) & box.size)
          : Rect.fromLTWH(
              0,
              0,
              MediaQuery.sizeOf(context).width,
              MediaQuery.sizeOf(context).height / 2,
            );

      final csv = TaxMileageService.generateCsv(
        state.trips,
        ratePerMile: state.ratePerMile,
      );
      final year = state.selectedYear ?? DateTime.now().year;

      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/TripRank_Tax_Mileage_Log_$year.csv');
      await file.writeAsString(csv);

      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'text/csv')],
        subject: 'TripRank Tax Mileage Log ($year).csv',
        sharePositionOrigin: origin,
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error exporting CSV: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  void _showUpgradePaywall(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF0F121A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: _cardBorder),
        ),
        title: const Row(
          children: [
            Icon(Icons.workspace_premium_rounded, color: _goldAccent, size: 22),
            SizedBox(width: 8),
            Text(
              'TAX EXPORTER IS PRO',
              style: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5,
              ),
            ),
          ],
        ),
        content: const Text(
          'Unlock the official, audit-proof IRS Publication 463 PDF & CSV Exporter.\n\nSave hundreds or thousands of dollars on your annual income taxes with a single tap.',
          style: TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(
              'CANCEL',
              style: TextStyle(color: Colors.white38, fontSize: 11.5),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              context.push(AppRoutes.premium);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: _goldAccent,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text(
              'UPGRADE TO PRO',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 11.5,
                letterSpacing: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TaxGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.03)
      ..strokeWidth = 0.5;
    const step = 50.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
