import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';

/// Optional destination for a solo (non Drive-Together) trip, set from the
/// "Set destination" choice when starting a trip from the dashboard.
///
/// Cleared whenever the trip ends (stopped or discarded) so the next trip
/// starts fresh.
final soloDestinationProvider = StateProvider<DriveTogetherDestination?>(
  (ref) => null,
);
