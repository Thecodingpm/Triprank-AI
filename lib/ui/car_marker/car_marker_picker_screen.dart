import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:trip_pulse_ai/features/maps/domain/car_marker_catalog.dart';
import 'package:trip_pulse_ai/features/maps/presentation/automotive_location_puck.dart';
import 'package:trip_pulse_ai/features/maps/presentation/car_showroom_preview.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';

/// Opens the car marker picker as a quick modal sheet. Returns the chosen option.
Future<CarMarkerOption?> showCarMarkerPickerSheet(BuildContext context) {
  return showModalBottomSheet<CarMarkerOption>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      height: MediaQuery.of(ctx).size.height * 0.78,
      decoration: BoxDecoration(
        color: const Color(0xFF0A0A0C),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.6),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Map Car',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFF191919),
                    minimumSize: const Size(38, 38),
                  ),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: Color(0xFFB8B8BD),
                    size: 20,
                  ),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Expanded(child: _CarMarkerPickerBody(closeOnSelect: true)),
        ],
      ),
    ),
  );
}

/// Spotlight card showing the active car in a clean 360° dark showroom stage.
class CarMarkerSpotlightPreview extends StatelessWidget {
  final CarMarkerOption option;
  final double height;

  const CarMarkerSpotlightPreview({
    super.key,
    required this.option,
    this.height = 176,
  });

  @override
  Widget build(BuildContext context) {
    return CarShowroomPreview(option: option, height: height);
  }
}

/// Reusable 3-column grid of [CarMarkerOption]s used by both
/// [CarMarkerPickerScreen] and the Map Identity sheet's Map Car tab.
class CarMarkerGridView extends StatelessWidget {
  final List<CarMarkerOption> options;
  final String selectedId;
  final ValueChanged<CarMarkerOption> onSelect;
  final EdgeInsetsGeometry padding;

  const CarMarkerGridView({
    super.key,
    required this.options,
    required this.selectedId,
    required this.onSelect,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: padding,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.88,
      ),
      itemCount: options.length,
      itemBuilder: (context, index) {
        final option = options[index];
        return CarMarkerTile(
          option: option,
          isSelected: option.id == selectedId,
          onTap: () => onSelect(option),
        );
      },
    );
  }
}

/// Clean minimal screen to pick the car shown on the live map, friends map, and replay.
class CarMarkerPickerScreen extends StatelessWidget {
  const CarMarkerPickerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Map Car',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: const _CarMarkerPickerBody(closeOnSelect: false),
    );
  }
}

class _CarMarkerPickerBody extends ConsumerWidget {
  final bool closeOnSelect;

  const _CarMarkerPickerBody({required this.closeOnSelect});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final optionsAsync = ref.watch(carMarkerOptionsProvider);
    final selectedAsync = ref.watch(selectedCarMarkerProvider);

    return optionsAsync.when(
      loading: () =>
          const Center(child: CircularProgressIndicator(color: Colors.white54)),
      error: (error, stackTrace) => Center(
        child: Text(
          'Could not load map cars.',
          style: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
        ),
      ),
      data: (options) {
        final selected =
            selectedAsync.asData?.value ?? CarMarkerOption.defaultOption;
        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CarMarkerSpotlightPreview(option: selected, height: 176),
              const SizedBox(height: 16),
              Expanded(
                child: CarMarkerGridView(
                  options: options,
                  selectedId: selected.id,
                  onSelect: (option) async {
                    HapticFeedback.selectionClick();
                    await CarMarkerCatalog.setSelected(option);
                    ref.invalidate(selectedCarMarkerProvider);
                    unawaited(
                      ref
                          .read(userProfileServiceProvider)
                          .saveCarMarkerId(option.id),
                    );
                    if (closeOnSelect && context.mounted) {
                      Navigator.of(context).pop(option);
                    }
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class CarMarkerTile extends StatelessWidget {
  final CarMarkerOption option;
  final bool isSelected;
  final VoidCallback onTap;

  const CarMarkerTile({
    super.key,
    required this.option,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF1A1C22) : const Color(0xFF101114),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected
                ? Colors.white.withValues(alpha: 0.9)
                : const Color(0xFF202228),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Expanded(
              child: Center(
                child: option.isDefault
                    ? const AutomotiveLocationPuck(size: 42)
                    : Image.asset(
                        option.assetPath!,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.directions_car_filled_rounded,
                          color: Colors.white70,
                          size: 30,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              option.displayName,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isSelected
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.68),
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
