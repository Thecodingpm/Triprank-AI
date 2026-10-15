import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/ui/widgets/avatune_avatar.dart';

/// Shows the bottom sheet to customize the user's map identity:
/// PFP avatar, vehicle skin, and live status mood bubble.
Future<Map<String, String>?> showMapIdentitySheet(BuildContext context) {
  return showModalBottomSheet<Map<String, String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => const _MapIdentitySheet(),
  );
}

class _MapIdentitySheet extends ConsumerStatefulWidget {
  const _MapIdentitySheet();

  @override
  ConsumerState<_MapIdentitySheet> createState() => _MapIdentitySheetState();
}

class _MapIdentitySheetState extends ConsumerState<_MapIdentitySheet>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _customStatusController = TextEditingController();

  String _pinType = 'avatar'; // 'avatar' | 'emoji' | 'vehicle'
  String _avatarId = 'img1';
  String _pinEmoji = '😎';
  String _pinSkin = 'cyber_puck';
  String _pinStatus = 'Cruising 🏎️';
  bool _isLoading = true;
  bool _isSaving = false;

  static const List<String> _quickEmojis = [
    '😎',
    '🏎️',
    '⚡',
    '👑',
    '🔥',
    '🚀',
    '🤠',
    '👾',
    '💎',
    '🏁',
    '🦇',
    '🦁',
  ];

  static const List<String> _presetStatuses = [
    'Cruising 🏎️',
    'Pit stop ☕',
    'Refueling ⛽',
    'In traffic 🚦',
    'Top speed 💨',
    'Chilling 🎵',
    'Night drive 🌙',
    'Low battery 🪫',
  ];

  static const List<Map<String, String>> _vehicleSkins = [
    {
      'id': 'cyber_puck',
      'name': 'Cyber Beacon',
      'subtitle': 'Minimalist electric blue glow puck',
      'icon': '⚡',
      'color': '0xFF007AFF',
    },
    {
      'id': 'sports_coupe',
      'name': 'Neon GT Coupe',
      'subtitle': 'Low-slung supercar with flame aura',
      'icon': '🏎️',
      'color': '0xFFFF3B30',
    },
    {
      'id': 'cyber_truck',
      'name': 'Cybertruck Titan',
      'subtitle': 'Angular brushed titanium silhouette',
      'icon': '📐',
      'color': '0xFF8E8E93',
    },
    {
      'id': 'stealth_ghost',
      'name': 'Ghost Stealth',
      'subtitle': 'Matte blackout night drifter',
      'icon': '🕶️',
      'color': '0xFF30D158',
    },
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadIdentity();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _customStatusController.dispose();
    super.dispose();
  }

  Future<void> _loadIdentity() async {
    final service = ref.read(userProfileServiceProvider);
    final data = await service.getMapPinIdentity();
    if (mounted) {
      setState(() {
        _pinType = data['pinType'] ?? 'avatar';
        _pinSkin = data['pinSkin'] ?? 'cyber_puck';
        _pinEmoji = data['pinEmoji'] ?? '😎';
        _pinStatus = data['pinStatus'] ?? 'Cruising 🏎️';
        _avatarId = data['avatarId'] ?? 'img1';
        _customStatusController.text = _pinStatus;
        _isLoading = false;
      });
    }
  }

  Future<void> _save() async {
    if (_isSaving) return;
    HapticFeedback.mediumImpact();
    setState(() => _isSaving = true);

    final finalStatus = _customStatusController.text.trim().isNotEmpty
        ? _customStatusController.text.trim()
        : _pinStatus;

    final service = ref.read(userProfileServiceProvider);
    await service.saveMapPinIdentity(
      pinType: _pinType,
      pinSkin: _pinSkin,
      pinEmoji: _pinEmoji,
      pinStatus: finalStatus,
      avatarId: _avatarId,
    );

    if (mounted) {
      Navigator.of(context).pop({
        'pinType': _pinType,
        'pinSkin': _pinSkin,
        'pinEmoji': _pinEmoji,
        'pinStatus': finalStatus,
        'avatarId': _avatarId,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      height: MediaQuery.of(context).size.height * 0.90,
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
                        'Choose how friends see you on the map.',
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

          // ── Interactive Live Preview Box ──
          _buildLivePinPreview(),
          const SizedBox(height: 16),

          // Segmented Tabs
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              height: 46,
              decoration: BoxDecoration(
                color: const Color(0xFF151515),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
              ),
              child: TabBar(
                controller: _tabController,
                indicator: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: Colors.white,
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelColor: Colors.black,
                unselectedLabelColor: const Color(0xFF8E8E93),
                labelStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
                tabs: const [
                  Tab(text: '👤 Avatar'),
                  Tab(text: '🚗 Vehicle'),
                  Tab(text: '💬 Mood'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Tab Views
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  )
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _buildAvatarTab(),
                      _buildVehicleTab(),
                      _buildMoodTab(),
                    ],
                  ),
          ),

          // Bottom Save Action
          _buildSaveButton(),
        ],
      ),
    );
  }

  Widget _buildLivePinPreview() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      height: 118,
      decoration: BoxDecoration(
        color: const Color(0xFF141414),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
          width: 1,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: 14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF202020),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
              ),
              child: Text(
                _pinStatus,
                style: const TextStyle(
                  color: Color(0xFFE5E5EA),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          Positioned(bottom: 12, child: _buildPreviewPuck()),
        ],
      ),
    );
  }

  Widget _buildPreviewPuck() {
    const ringColor = Color(0xFF0A84FF);

    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: ringColor.withValues(alpha: 0.12),
          ),
        ),
        if (_pinType == 'avatar')
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: AvatarImage(avatarId: _avatarId, size: 42),
          )
        else if (_pinType == 'emoji')
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF202020),
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: Center(
              child: Text(_pinEmoji, style: const TextStyle(fontSize: 21)),
            ),
          )
        else
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF202020),
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: Center(
              child: Text(
                _getVehicleIcon(_pinSkin),
                style: const TextStyle(fontSize: 20),
              ),
            ),
          ),
      ],
    );
  }

  String _getVehicleIcon(String skinId) {
    for (final skin in _vehicleSkins) {
      if (skin['id'] == skinId) return skin['icon']!;
    }
    return '⚡';
  }

  // ── Tab 1: Avatar (Photo & Emojis) ──
  Widget _buildAvatarTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
      children: [
        // Section: Emojis
        const Text(
          'EXPRESS WITH EMOJI',
          style: TextStyle(
            color: Colors.white54,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 48,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _quickEmojis.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final emoji = _quickEmojis[index];
              final isSelected = _pinType == 'emoji' && _pinEmoji == emoji;
              return GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _pinType = 'emoji';
                    _pinEmoji = emoji;
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: isSelected ? Colors.white : const Color(0xFF171717),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSelected
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Center(
                    child: Opacity(
                      opacity: isSelected ? 1 : 0.82,
                      child: Text(emoji, style: const TextStyle(fontSize: 22)),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 22),

        // Section: Profile Photos
        const Text(
          'PROFILE PORTRAITS',
          style: TextStyle(
            color: Colors.white54,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 5,
            mainAxisSpacing: 14,
            crossAxisSpacing: 10,
          ),
          itemCount: avatarIds.length,
          itemBuilder: (context, index) {
            final id = avatarIds[index];
            final isSelected = _pinType == 'avatar' && _avatarId == id;

            return GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _pinType = 'avatar';
                  _avatarId = id;
                });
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
      ],
    );
  }

  // ── Tab 2: Vehicle Skin ──
  Widget _buildVehicleTab() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
      itemCount: _vehicleSkins.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final skin = _vehicleSkins[index];
        final isSelected = _pinType == 'vehicle' && _pinSkin == skin['id'];
        return GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() {
              _pinType = 'vehicle';
              _pinSkin = skin['id']!;
            });
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isSelected
                  ? const Color(0xFF202020)
                  : const Color(0xFF141414),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.08),
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                // Vehicle Icon Badge
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: const Color(0xFF202020),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Center(
                    child: Text(
                      skin['icon']!,
                      style: const TextStyle(fontSize: 24),
                    ),
                  ),
                ),
                const SizedBox(width: 16),

                // Name & Subtitle
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        skin['name']!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        skin['subtitle']!,
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),

                // Checkmark
                if (isSelected)
                  Icon(
                    Icons.check_circle_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── Tab 3: Status Mood ──
  Widget _buildMoodTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
      children: [
        // Custom Input Field
        const Text(
          'CUSTOM STATUS',
          style: TextStyle(
            color: Colors.white54,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: const Color(0xFF141414),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.edit_note_rounded,
                color: Color(0xFFB8B8BD),
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _customStatusController,
                  maxLength: 24,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: const InputDecoration(
                    hintText: 'e.g. Heading to track 🏁',
                    hintStyle: TextStyle(color: Colors.white30, fontSize: 13),
                    border: InputBorder.none,
                    counterText: '',
                  ),
                  onChanged: (text) {
                    setState(() {
                      _pinStatus = text.isNotEmpty ? text : 'Cruising 🏎️';
                    });
                  },
                ),
              ),
              if (_customStatusController.text.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    _customStatusController.clear();
                    setState(() => _pinStatus = 'Cruising 🏎️');
                  },
                  child: const Icon(
                    Icons.clear,
                    color: Colors.white54,
                    size: 18,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Quick Preset Chips
        const Text(
          'QUICK MOOD PRESETS',
          style: TextStyle(
            color: Colors.white54,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 10,
          children: _presetStatuses.map((status) {
            final isSelected = _pinStatus == status;
            return GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                _customStatusController.text = status;
                setState(() => _pinStatus = status);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white : const Color(0xFF141414),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isSelected
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.08),
                  ),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    color: isSelected ? Colors.black : Colors.white70,
                    fontSize: 12.5,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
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
