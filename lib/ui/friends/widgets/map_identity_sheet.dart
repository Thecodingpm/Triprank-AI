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
    '😎', '🏎️', '⚡', '👑', '🔥', '🚀', '🤠', '👾', '💎', '🏁', '🦇', '🦁',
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
      height: MediaQuery.of(context).size.height * 0.88,
      margin: EdgeInsets.only(bottom: bottomInset),
      decoration: BoxDecoration(
        color: const Color(0xFF11141A),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.1),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.8),
            blurRadius: 30,
            offset: const Offset(0, -10),
          ),
        ],
      ),
      child: Column(
        children: [
          // Drag Handle
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 40,
              height: 4.5,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Header Title
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Map Identity',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.4,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Customize how friends see you on the road',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ── Interactive Live Preview Box ──
          _buildLivePinPreview(),
          const SizedBox(height: 14),

          // Segmented Tabs
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFF1B1F27),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
              child: TabBar(
                controller: _tabController,
                indicator: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF007AFF), Color(0xFF0051C6)],
                  ),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white54,
                labelStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
                tabs: const [
                  Tab(text: '👤 Avatar'),
                  Tab(text: '🚗 Vehicle'),
                  Tab(text: '💬 Mood'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Tab Views
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: Color(0xFF007AFF),
                    ),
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
      height: 130,
      decoration: BoxDecoration(
        color: const Color(0xFF0D0F13),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFF007AFF).withValues(alpha: 0.25),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF007AFF).withValues(alpha: 0.12),
            blurRadius: 18,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Subtle road grid lines
          Positioned.fill(
            child: CustomPaint(
              painter: _GridBackgroundPainter(),
            ),
          ),

          // Forward Flashlight Beam
          Positioned(
            top: 14,
            child: CustomPaint(
              size: const Size(60, 40),
              painter: _PreviewBeamPainter(),
            ),
          ),

          // Floating Status Mood Pill
          Positioned(
            top: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4.5),
              decoration: BoxDecoration(
                color: const Color(0xFF181C24).withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFF007AFF).withValues(alpha: 0.4),
                  width: 0.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.5),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _pinStatus,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // The Center Location Puck / Avatar
          Positioned(
            bottom: 22,
            child: _buildPreviewPuck(),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewPuck() {
    Color ringColor = const Color(0xFF007AFF);
    if (_pinType == 'vehicle') {
      final skin = _vehicleSkins.firstWhere(
        (s) => s['id'] == _pinSkin,
        orElse: () => _vehicleSkins[0],
      );
      ringColor = Color(int.parse(skin['color']!));
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        // Outer pulsing glow
        Container(
          width: 58,
          height: 58,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: ringColor.withValues(alpha: 0.22),
          ),
        ),

        // Center Avatar / Vehicle
        if (_pinType == 'avatar')
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.2),
              boxShadow: [
                BoxShadow(
                  color: ringColor.withValues(alpha: 0.6),
                  blurRadius: 10,
                ),
              ],
            ),
            child: AvatarImage(
              avatarId: _avatarId,
              size: 44,
            ),
          )
        else if (_pinType == 'emoji')
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF1E222B),
              border: Border.all(color: Colors.white, width: 2.2),
              boxShadow: [
                BoxShadow(
                  color: ringColor.withValues(alpha: 0.6),
                  blurRadius: 10,
                ),
              ],
            ),
            child: Center(
              child: Text(
                _pinEmoji,
                style: const TextStyle(fontSize: 22),
              ),
            ),
          )
        else
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF181B22),
              border: Border.all(color: ringColor, width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: ringColor.withValues(alpha: 0.7),
                  blurRadius: 12,
                ),
              ],
            ),
            child: Center(
              child: Text(
                _getVehicleIcon(_pinSkin),
                style: const TextStyle(fontSize: 21),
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
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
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
            separatorBuilder: (_, _) => const SizedBox(width: 10),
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
                  duration: const Duration(milliseconds: 180),
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFF007AFF).withValues(alpha: 0.25)
                        : const Color(0xFF1C2028),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isSelected
                          ? const Color(0xFF007AFF)
                          : Colors.white.withValues(alpha: 0.08),
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      emoji,
                      style: const TextStyle(fontSize: 22),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 20),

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
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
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
                        color: isSelected
                            ? const Color(0xFF007AFF)
                            : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(2.0),
                      child: AvatarImage(
                        avatarId: id,
                        size: 52,
                      ),
                    ),
                  ),
                  if (isSelected)
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          color: Color(0xFF007AFF),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.check,
                          color: Colors.white,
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
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      itemCount: _vehicleSkins.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final skin = _vehicleSkins[index];
        final isSelected = _pinType == 'vehicle' && _pinSkin == skin['id'];
        final skinColor = Color(int.parse(skin['color']!));

        return GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() {
              _pinType = 'vehicle';
              _pinSkin = skin['id']!;
            });
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isSelected
                  ? skinColor.withValues(alpha: 0.12)
                  : const Color(0xFF171A21),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isSelected
                    ? skinColor
                    : Colors.white.withValues(alpha: 0.08),
                width: isSelected ? 1.8 : 1,
              ),
            ),
            child: Row(
              children: [
                // Vehicle Icon Badge
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: skinColor.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: skinColor.withValues(alpha: 0.4),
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
                    color: skinColor,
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
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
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
            color: const Color(0xFF171A21),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.12),
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.edit_note_rounded, color: Color(0xFF007AFF), size: 22),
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
                  child: const Icon(Icons.clear, color: Colors.white54, size: 18),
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
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF007AFF).withValues(alpha: 0.22)
                      : const Color(0xFF171A21),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFF007AFF)
                        : Colors.white.withValues(alpha: 0.08),
                    width: isSelected ? 1.5 : 1,
                  ),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    color: isSelected ? Colors.white : Colors.white70,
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
      child: GestureDetector(
        onTap: _save,
        child: Container(
          width: double.infinity,
          height: 52,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: const LinearGradient(
              colors: [Color(0xFF007AFF), Color(0xFF0051C6)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF007AFF).withValues(alpha: 0.45),
                blurRadius: 16,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Center(
            child: _isSaving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2.2,
                    ),
                  )
                : const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_rounded, color: Colors.white, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'SAVE MAP IDENTITY',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _PreviewBeamPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [
          const Color(0xFF007AFF).withValues(alpha: 0.45),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final path = Path()
      ..moveTo(size.width * 0.5, size.height)
      ..lineTo(0, 0)
      ..lineTo(size.width, 0)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GridBackgroundPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.04)
      ..strokeWidth = 1;

    for (double x = 0; x < size.width; x += 24) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), linePaint);
    }
    for (double y = 0; y < size.height; y += 24) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
