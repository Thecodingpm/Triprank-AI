import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/maps/domain/car_marker_catalog.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/ui/car_marker/car_marker_picker_screen.dart';
import 'package:trip_pulse_ai/ui/widgets/avatune_avatar.dart';

enum MapIdentityTab { avatar, mapCar }

/// Shows the bottom sheet to pick the avatar and map car friends see for you.
Future<Map<String, String>?> showMapIdentitySheet(
  BuildContext context, {
  MapIdentityTab initialTab = MapIdentityTab.avatar,
}) {
  return showModalBottomSheet<Map<String, String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _MapIdentitySheet(initialTab: initialTab),
  );
}

class _MapIdentitySheet extends ConsumerStatefulWidget {
  final MapIdentityTab initialTab;

  const _MapIdentitySheet({this.initialTab = MapIdentityTab.avatar});

  @override
  ConsumerState<_MapIdentitySheet> createState() => _MapIdentitySheetState();
}

class _MapIdentitySheetState extends ConsumerState<_MapIdentitySheet> {
  late MapIdentityTab _tab = widget.initialTab;
  String _avatarId = 'img1';
  CarMarkerOption _carOption = CarMarkerOption.defaultOption;
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadIdentity();
  }

  Future<void> _loadIdentity() async {
    final service = ref.read(userProfileServiceProvider);
    final results = await Future.wait([
      service.getMapPinIdentity(),
      CarMarkerCatalog.getSelected(),
    ]);
    final data = results[0] as Map<String, String>;
    final car = results[1] as CarMarkerOption;
    if (mounted) {
      setState(() {
        _avatarId = data['avatarId'] ?? 'img1';
        _carOption = car;
        _isLoading = false;
      });
    }
  }

  Future<void> _save() async {
    if (_isSaving) return;
    HapticFeedback.mediumImpact();
    setState(() => _isSaving = true);

    final service = ref.read(userProfileServiceProvider);
    await service.saveMapPinIdentity(
      pinType: 'avatar',
      pinSkin: 'cyber_puck',
      pinEmoji: '😎',
      pinStatus: 'Cruising 🏎️',
      avatarId: _avatarId,
    );
    await CarMarkerCatalog.setSelected(_carOption);
    ref.invalidate(selectedCarMarkerProvider);
    unawaited(service.saveCarMarkerId(_carOption.id));

    if (mounted) {
      Navigator.of(context).pop({
        'pinType': 'avatar',
        'pinSkin': 'cyber_puck',
        'pinEmoji': '😎',
        'pinStatus': 'Cruising 🏎️',
        'avatarId': _avatarId,
        'carMarkerId': _carOption.id,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      margin: EdgeInsets.only(bottom: bottomInset),
      decoration: BoxDecoration(
        color: const Color(0xFF090909),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.55),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        children: [
          // Drag Handle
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
          const SizedBox(height: 18),

          // Header Title
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Map identity',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.6,
                        ),
                      ),
                      SizedBox(height: 5),
                      Text(
                        'Choose your avatar and map car.',
                        style: TextStyle(
                          color: Color(0xFF8E8E93),
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFF191919),
                    minimumSize: const Size(40, 40),
                  ),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: Color(0xFFB8B8BD),
                    size: 22,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // ── Segmented Toggle: Avatar | Map Car ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFF17191E),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _SheetTabButton(
                      label: 'Avatar',
                      selected: _tab == MapIdentityTab.avatar,
                      activeColor: Colors.white,
                      activeTextColor: Colors.black,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _tab = MapIdentityTab.avatar);
                      },
                    ),
                  ),
                  Expanded(
                    child: _SheetTabButton(
                      label: 'Map Car',
                      selected: _tab == MapIdentityTab.mapCar,
                      activeColor: Colors.white,
                      activeTextColor: Colors.black,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _tab = MapIdentityTab.mapCar);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  )
                : _tab == MapIdentityTab.avatar
                ? _buildAvatarTab()
                : _buildMapCarTab(),
          ),

          // Bottom Save Action
          _buildSaveButton(),
        ],
      ),
    );
  }

  Widget _buildAvatarTab() {
    return Column(
      children: [
        _buildLivePreview(),
        const SizedBox(height: 18),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'CHOOSE AVATAR',
              style: TextStyle(
                color: Colors.white54,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 5,
              mainAxisSpacing: 14,
              crossAxisSpacing: 10,
            ),
            itemCount: avatarIds.length,
            itemBuilder: (context, index) {
              final id = avatarIds[index];
              final isSelected = _avatarId == id;

              return GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _avatarId = id);
                },
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isSelected ? Colors.white : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(2.0),
                        child: AvatarImage(avatarId: id, size: 52),
                      ),
                    ),
                    if (isSelected)
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.check,
                            color: Colors.black,
                            size: 11,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMapCarTab() {
    final optionsAsync = ref.watch(carMarkerOptionsProvider);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: CarMarkerSpotlightPreview(option: _carOption, height: 158),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: optionsAsync.when(
            loading: () => const Center(
              child: CircularProgressIndicator(color: Colors.white54),
            ),
            error: (_, _) => Center(
              child: Text(
                'Could not load car markers.',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
              ),
            ),
            data: (options) => CarMarkerGridView(
              options: options,
              selectedId: _carOption.id,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              onSelect: (option) {
                HapticFeedback.selectionClick();
                setState(() => _carOption = option);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLivePreview() {
    const ringColor = Color(0xFF0A84FF);
    return Center(
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ringColor.withValues(alpha: 0.12),
            ),
          ),
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: AvatarImage(avatarId: _avatarId, size: 58),
          ),
        ],
      ),
    );
  }

  Widget _buildSaveButton() {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(20, 10, 20, 16),
      child: SizedBox(
        width: double.infinity,
        height: 54,
        child: FilledButton(
          onPressed: _isSaving ? null : _save,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            disabledBackgroundColor: const Color(0xFF2C2C2E),
            foregroundColor: Colors.black,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
          child: _isSaving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    color: Colors.black,
                    strokeWidth: 2.2,
                  ),
                )
              : const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_rounded, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Save',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _SheetTabButton extends StatelessWidget {
  final String label;
  final bool selected;
  final Color activeColor;
  final Color activeTextColor;
  final VoidCallback onTap;

  const _SheetTabButton({
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.activeTextColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? activeColor : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: selected ? activeTextColor : const Color(0xFF9A9AA0),
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
