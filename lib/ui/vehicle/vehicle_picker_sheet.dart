import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/core/vehicle/data/vehicle_catalog.dart';
import 'package:trip_pulse_ai/core/vehicle/models/vehicle.dart';

class VehiclePickerSheet extends StatefulWidget {
  final Vehicle? initialVehicle;

  const VehiclePickerSheet({super.key, this.initialVehicle});

  static Future<Vehicle?> show(
    BuildContext context, {
    Vehicle? initialVehicle,
  }) {
    return showModalBottomSheet<Vehicle>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => VehiclePickerSheet(initialVehicle: initialVehicle),
    );
  }

  @override
  State<VehiclePickerSheet> createState() => _VehiclePickerSheetState();
}

class _VehiclePickerSheetState extends State<VehiclePickerSheet> {
  late String _selectedMake;
  late String _selectedModel;
  late int _selectedYear;
  late String _selectedCategory;
  late String _selectedEmoji;

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _customModelController = TextEditingController();
  bool _isCustomModel = false;
  String _searchQuery = '';

  static const List<Map<String, String>> _categories = [
    {'name': 'Sports / Coupe', 'emoji': '🏎️'},
    {'name': 'Track / Performance', 'emoji': '🏁'},
    {'name': 'Sedan / Saloon', 'emoji': '🚗'},
    {'name': 'Hot Hatch', 'emoji': '🚀'},
    {'name': 'Muscle Car', 'emoji': '🐎'},
    {'name': 'Electric / EV', 'emoji': '⚡'},
    {'name': 'SUV / Crossover', 'emoji': '🚙'},
  ];

  @override
  void initState() {
    super.initState();
    final init = widget.initialVehicle ?? Vehicle.empty;
    _selectedMake = init.make.isNotEmpty ? init.make : 'BMW';
    _selectedModel = init.model.isNotEmpty ? init.model : 'M4 Competition';
    _selectedYear = init.year > 1900 ? init.year : DateTime.now().year;
    _selectedCategory = init.category.isNotEmpty
        ? init.category
        : 'Sports / Coupe';
    _selectedEmoji = init.emoji.isNotEmpty ? init.emoji : '🏎️';

    // If initial model is not in popular models of make, set custom model
    final makeInfo = VehicleCatalog.makes.firstWhere(
      (m) => m.make.toLowerCase() == _selectedMake.toLowerCase(),
      orElse: () => VehicleCatalog.makes.first,
    );
    if (!makeInfo.popularModels.contains(_selectedModel) &&
        _selectedModel.isNotEmpty) {
      _isCustomModel = true;
      _customModelController.text = _selectedModel;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _customModelController.dispose();
    super.dispose();
  }

  VehicleMakeInfo? get _currentMakeInfo {
    try {
      return VehicleCatalog.makes.firstWhere(
        (m) => m.make.toLowerCase() == _selectedMake.toLowerCase(),
      );
    } catch (_) {
      return null;
    }
  }

  List<VehicleMakeInfo> get _filteredMakes {
    if (_searchQuery.trim().isEmpty) {
      return VehicleCatalog.makes;
    }
    final q = _searchQuery.toLowerCase().trim();
    return VehicleCatalog.makes.where((m) {
      final matchMake = m.make.toLowerCase().contains(q);
      final matchModel = m.popularModels.any(
        (mod) => mod.toLowerCase().contains(q),
      );
      return matchMake || matchModel;
    }).toList();
  }

  List<String> get _availableModels {
    final info = _currentMakeInfo;
    if (info == null) return [];
    if (_searchQuery.trim().isEmpty) return info.popularModels;
    final q = _searchQuery.toLowerCase().trim();
    return info.popularModels
        .where((model) => model.toLowerCase().contains(q))
        .toList();
  }

  Vehicle get _previewVehicle {
    final modelName = _isCustomModel
        ? _customModelController.text.trim()
        : _selectedModel;
    return Vehicle(
      make: _selectedMake,
      model: modelName.isNotEmpty ? modelName : 'Custom Machine',
      year: _selectedYear,
      category: _selectedCategory,
      emoji: _selectedEmoji,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final currentCar = _previewVehicle;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFF0D0F14),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(top: BorderSide(color: Color(0xFF242C3D), width: 1.5)),
        boxShadow: [
          BoxShadow(color: Colors.black87, blurRadius: 40, spreadRadius: 10),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'GARAGE IDENTITY',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 2.5,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFFFFB800,
                            ).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: const Color(
                                0xFFFFB800,
                              ).withValues(alpha: 0.5),
                              width: 0.8,
                            ),
                          ),
                          child: const Text(
                            'NEW',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1,
                              color: Color(0xFFFFB800),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Select make, model & year for leaderboards & share cards',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.45),
                      ),
                    ),
                  ],
                ),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: Colors.white70,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const Divider(color: Color(0xFF1E2534), height: 16),

          // Scrollable Body
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.fromLTRB(20, 0, 20, bottomInset + 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Hero Preview Card ──
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          const Color(0xFF161C28),
                          const Color(0xFF0F131C),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFF384661),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF00B4D8).withValues(alpha: 0.1),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF2A364D)),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            currentCar.emoji,
                            style: const TextStyle(fontSize: 28),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${currentCar.year} ${currentCar.make.toUpperCase()}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 2,
                                  color: Color(0xFF4DB8FF),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                currentCar.model,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  letterSpacing: 0.5,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.08,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      currentCar.category,
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.8,
                                        color: Colors.white.withValues(
                                          alpha: 0.75,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Search Field
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF141923),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF232C3D)),
                    ),
                    child: TextField(
                      controller: _searchController,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      onChanged: (val) {
                        setState(() => _searchQuery = val);
                      },
                      decoration: InputDecoration(
                        hintText:
                            'Search brand or model (e.g. Porsche, M3, GT-R)...',
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.3),
                          fontSize: 12.5,
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: Color(0xFF4DB8FF),
                          size: 18,
                        ),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? GestureDetector(
                                onTap: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                                child: const Icon(
                                  Icons.cancel_rounded,
                                  color: Colors.white38,
                                  size: 18,
                                ),
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ── Step 1: Make / Brand Grid ──
                  _buildSectionHeader('1. SELECT MAKE / BRAND'),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 42,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: _filteredMakes.length + 1,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        if (index == _filteredMakes.length) {
                          // "Custom Make" button
                          final isSelected = _selectedMake == 'Custom';
                          return _buildMakeChip(
                            label: 'Custom Make',
                            emoji: '🔧',
                            isSelected: isSelected,
                            onTap: () {
                              setState(() {
                                _selectedMake = 'Custom';
                                _isCustomModel = true;
                              });
                            },
                          );
                        }

                        final item = _filteredMakes[index];
                        final isSelected =
                            _selectedMake.toLowerCase() ==
                            item.make.toLowerCase();
                        return _buildMakeChip(
                          label: item.make,
                          emoji: item.emoji,
                          isSelected: isSelected,
                          onTap: () {
                            setState(() {
                              _selectedMake = item.make;
                              if (item.popularModels.isNotEmpty &&
                                  !_isCustomModel) {
                                _selectedModel = item.popularModels.first;
                              }
                            });
                          },
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 22),

                  // ── Step 2: Model Selection ──
                  _buildSectionHeader('2. SELECT MODEL'),
                  const SizedBox(height: 10),

                  if (_availableModels.isNotEmpty && !_isCustomModel) ...[
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ..._availableModels.map((model) {
                          final isSelected =
                              _selectedModel.toLowerCase() ==
                              model.toLowerCase();
                          return GestureDetector(
                            onTap: () {
                              setState(() {
                                _selectedModel = model;
                                _isCustomModel = false;
                              });
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? const Color(
                                        0xFF4DB8FF,
                                      ).withValues(alpha: 0.15)
                                    : const Color(0xFF141923),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isSelected
                                      ? const Color(0xFF4DB8FF)
                                      : const Color(0xFF232C3D),
                                  width: isSelected ? 1.4 : 1,
                                ),
                              ),
                              child: Text(
                                model,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isSelected
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: isSelected
                                      ? const Color(0xFF4DB8FF)
                                      : Colors.white,
                                ),
                              ),
                            ),
                          );
                        }),
                        // "Custom" pill
                        GestureDetector(
                          onTap: () {
                            setState(() => _isCustomModel = true);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF141923),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xFF232C3D),
                                style: BorderStyle.solid,
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.edit_rounded,
                                  size: 12,
                                  color: Colors.white70,
                                ),
                                SizedBox(width: 5),
                                Text(
                                  'Other model...',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],

                  if (_isCustomModel || _availableModels.isEmpty) ...[
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF141923),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFF4DB8FF).withValues(alpha: 0.6),
                        ),
                      ),
                      child: TextField(
                        controller: _customModelController,
                        autofocus: _isCustomModel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                        onChanged: (val) {
                          setState(() => _selectedModel = val.trim());
                        },
                        decoration: InputDecoration(
                          hintText:
                              'Type exact model or trim (e.g. M3 Competition xDrive)',
                          hintStyle: TextStyle(
                            color: Colors.white.withValues(alpha: 0.3),
                            fontSize: 12,
                          ),
                          prefixIcon: const Icon(
                            Icons.directions_car_rounded,
                            color: Color(0xFF4DB8FF),
                            size: 18,
                          ),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                    if (_currentMakeInfo != null &&
                        _currentMakeInfo!.popularModels.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _isCustomModel = false;
                            _selectedModel =
                                _currentMakeInfo!.popularModels.first;
                          });
                        },
                        child: Text(
                          '← Choose from popular $_selectedMake models',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF4DB8FF),
                          ),
                        ),
                      ),
                    ],
                  ],

                  const SizedBox(height: 22),

                  // ── Step 3: Year Picker ──
                  _buildSectionHeader('3. SELECT YEAR ($_selectedYear)'),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: VehicleCatalog.recentYears.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (context, index) {
                        final yr = VehicleCatalog.recentYears[index];
                        final isSelected = yr == _selectedYear;
                        return GestureDetector(
                          onTap: () => setState(() => _selectedYear = yr),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFFFFB800)
                                  : const Color(0xFF141923),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFFFFB800)
                                    : const Color(0xFF232C3D),
                              ),
                            ),
                            child: Text(
                              '$yr',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isSelected
                                    ? FontWeight.w900
                                    : FontWeight.w600,
                                color: isSelected ? Colors.black : Colors.white,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 22),

                  // ── Step 4: Category & Emoji ──
                  _buildSectionHeader('4. VEHICLE CATEGORY'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _categories.map((cat) {
                      final isSelected = _selectedCategory == cat['name'];
                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            _selectedCategory = cat['name']!;
                            _selectedEmoji = cat['emoji']!;
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? const Color(0xFF232E42)
                                : const Color(0xFF141923),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isSelected
                                  ? const Color(0xFF4DB8FF)
                                  : const Color(0xFF232C3D),
                              width: isSelected ? 1.3 : 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                cat['emoji']!,
                                style: const TextStyle(fontSize: 14),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                cat['name']!,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: isSelected
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.white70,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 28),

                  // ── Action Buttons ──
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFFB800),
                        foregroundColor: Colors.black,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () {
                        final finalVehicle = _previewVehicle;
                        Navigator.pop(context, finalVehicle);
                      },
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.garage_rounded,
                            size: 20,
                            color: Colors.black,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'CONFIRM & SAVE TO GARAGE',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.5,
                              color: Colors.black,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  if (widget.initialVehicle != null &&
                      widget.initialVehicle!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Center(
                      child: TextButton(
                        onPressed: () {
                          Navigator.pop(context, Vehicle.empty);
                        },
                        child: Text(
                          'CLEAR VEHICLE FROM GARAGE',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
                            color: Colors.red.shade400,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w900,
        letterSpacing: 2,
        color: Color(0xFF8E9BAE),
      ),
    );
  }

  Widget _buildMakeChip({
    required String label,
    required String emoji,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF1B2A42) : const Color(0xFF141923),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF4DB8FF)
                : const Color(0xFF232C3D),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 14)),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected ? const Color(0xFF4DB8FF) : Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
