import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trips/domain/demo_trip_fixture.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/ui/dashboard/dashboard_overview.dart';

/// The stats dashboard only appears for accounts with at least one trip;
/// tests of that dashboard need one.
final withOneTrip = dashboardTripsProvider.overrideWith(
  (ref) async => [DemoTripFixture.sampleDrives.first.copyWith(id: 'trip-1')],
);

class _PremiumStore extends StateNotifier<RevenueCatState>
    implements RevenueCatService {
  _PremiumStore() : super(const RevenueCatState(status: RCStatus.premium));
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// DashboardScreen hard-gates non-premium users to the paywall on cold start
/// (see dashboard_screen.dart initState). Tests that exercise dashboard UI
/// rather than the paywall itself need a premium account so that gate never
/// fires and the widget tree under test actually renders.
final premiumUnlocked = revenueCatServiceProvider.overrideWith(
  (ref) => _PremiumStore(),
);
