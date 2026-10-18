import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:trip_pulse_ai/core/vehicle/data/vehicle_catalog.dart';
import 'package:trip_pulse_ai/core/vehicle/models/vehicle.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';

class AddVehicleScreen extends ConsumerStatefulWidget {
  final String vehicleType; // 'Car' or 'Motorbike'
  final Vehicle? initialVehicle;
  final VoidCallback? onCancel;
  final ValueChanged<Vehicle>? onVehicleAdded;
  final double progress; // Progress bar value (e.g. 0.4 - 0.5)

  const AddVehicleScreen({
    super.key,
    this.vehicleType = 'Motorbike',
    this.initialVehicle,
    this.onCancel,
    this.onVehicleAdded,
    this.progress = 0.45,
  });

  static Future<Vehicle?> push(
    BuildContext context, {
    String vehicleType = 'Motorbike',
    Vehicle? initialVehicle,
  }) {
    return Navigator.of(context).push<Vehicle>(
      MaterialPageRoute<Vehicle>(
        builder: (ctx) => AddVehicleScreen(
          vehicleType: vehicleType,
          initialVehicle: initialVehicle,
        ),
      ),
    );
  }

  @override
  ConsumerState<AddVehicleScreen> createState() => _AddVehicleScreenState();
}

class _AddVehicleScreenState extends ConsumerState<AddVehicleScreen> {
  late String _vehicleType;
  late int _selectedYear;
  late String _selectedMake;
  late final TextEditingController _modelController;
  late final TextEditingController _nicknameController;
  String? _photoPath;
  bool _photoChanged = false;
  bool _saving = false;

  bool get _isBike =>
      _vehicleType.toLowerCase() == 'motorbike' ||
      _vehicleType.toLowerCase() == 'bike' ||
      _vehicleType.toLowerCase() == 'motorcycle';

  List<VehicleMakeInfo> get _availableMakes =>
      VehicleCatalog.getMakesForType(_vehicleType);

  VehicleMakeInfo? get _currentMakeInfo {
    try {
      return _availableMakes.firstWhere(
        (m) => m.make.toLowerCase() == _selectedMake.toLowerCase(),
      );
    } catch (_) {
      return _availableMakes.isNotEmpty ? _availableMakes.first : null;
    }
  }

  List<String> get _popularModels =>
      _currentMakeInfo?.popularModels ?? const [];

  bool get _isValid =>
      _selectedMake.trim().isNotEmpty &&
      _modelController.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _vehicleType = widget.vehicleType;
    final init = widget.initialVehicle;

    final makes = _availableMakes;
    if (init != null && init.make.isNotEmpty) {
      _selectedMake = init.make;
      _selectedYear = init.year;
    } else {
      _selectedMake = _isBike
          ? 'Aprilia'
          : (makes.isNotEmpty ? makes.first.make : 'BMW');
      _selectedYear = DateTime.now().year;
    }

    _modelController = TextEditingController(text: init?.model ?? '');
    _nicknameController = TextEditingController(text: init?.nickname ?? '');

    _modelController.addListener(() => setState(() {}));
    _nicknameController.addListener(() => setState(() {}));
    _restorePhoto();
  }

  Future<void> _restorePhoto() async {
    final saved = await ref
        .read(userProfileServiceProvider)
        .getVehiclePhotoPath();
    if (!mounted || saved == null || !File(saved).existsSync()) return;
    setState(() => _photoPath = saved);
  }

  @override
  void dispose() {
    _modelController.dispose();
    _nicknameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_isValid || _saving) return;
    setState(() => _saving = true);

    final modelName = _modelController.text.trim();
    final nickname = _nicknameController.text.trim();
    final makeEmoji = _currentMakeInfo?.emoji ?? (_isBike ? '🏍️' : '🏎️');

    final vehicle = Vehicle(
      make: _selectedMake,
      model: modelName,
      year: _selectedYear,
      category: _isBike ? 'Motorbike' : 'Sports / Coupe',
      emoji: makeEmoji,
      nickname: nickname.isNotEmpty ? nickname : null,
    );

    try {
      final service = ref.read(userProfileServiceProvider);
      await service.saveVehicle(vehicle);
      if (_photoChanged) {
        if (_photoPath == null) {
          await service.saveVehiclePhotoPath(null);
        } else {
          final directory = await getApplicationDocumentsDirectory();
          final vehicleDirectory = Directory(
            path.join(directory.path, 'vehicle'),
          );
          await vehicleDirectory.create(recursive: true);
          final extension = path.extension(_photoPath!).toLowerCase();
          final savedPhoto = path.join(
            vehicleDirectory.path,
            'profile${extension.isEmpty ? '.jpg' : extension}',
          );
          await File(_photoPath!).copy(savedPhoto);
          await service.saveVehiclePhotoPath(savedPhoto);
        }
      }
    } catch (e) {
      debugPrint('[AddVehicleScreen] Save error: $e');
      if (mounted) setState(() => _saving = false);
      return;
    }

    if (widget.onVehicleAdded != null) {
      widget.onVehicleAdded!(vehicle);
    } else if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(vehicle);
    }
  }

  Future<void> _choosePhotoSource() async {
    HapticFeedback.selectionClick();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: const Color(0xFF171717),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(
                  Icons.photo_library_rounded,
                  color: Colors.white,
                ),
                title: const Text(
                  'Choose from library',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
              ListTile(
                leading: const Icon(
                  Icons.camera_alt_rounded,
                  color: Colors.white,
                ),
                title: const Text(
                  'Take a photo',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null) return;
    final photo = await ImagePicker().pickImage(
      source: source,
      imageQuality: 88,
      maxWidth: 1800,
    );
    if (!mounted || photo == null) return;
    setState(() {
      _photoPath = photo.path;
      _photoChanged = true;
    });
  }

  void _removePhoto() {
    setState(() {
      _photoPath = null;
      _photoChanged = true;
    });
  }

  void _handleCancel() {
    if (widget.onCancel != null) {
      widget.onCancel!();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _pickYear() async {
    HapticFeedback.selectionClick();
    final years = VehicleCatalog.recentYears;
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: const Color(0xFF14161B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Text(
                  'Select Year',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Divider(color: Color(0xFF22252E)),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: years.length,
                  itemBuilder: (context, index) {
                    final yr = years[index];
                    final isSel = yr == _selectedYear;
                    return ListTile(
                      title: Text(
                        '$yr',
                        style: TextStyle(
                          color: isSel ? Colors.white : const Color(0xFFB0B6C3),
                          fontWeight: isSel ? FontWeight.w700 : FontWeight.w400,
                          fontSize: 16,
                        ),
                      ),
                      trailing: isSel
                          ? const Icon(Icons.check_rounded, color: Colors.white)
                          : null,
                      onTap: () => Navigator.of(ctx).pop(yr),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );

    if (picked != null && mounted) {
      setState(() => _selectedYear = picked);
    }
  }

  Future<void> _pickMake() async {
    HapticFeedback.selectionClick();
    final makes = _availableMakes;
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF14161B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        String query = '';
        return StatefulBuilder(
          builder: (context, setModalState) {
            final filtered = query.trim().isEmpty
                ? makes
                : makes
                      .where(
                        (m) =>
                            m.make.toLowerCase().contains(
                              query.toLowerCase(),
                            ) ||
                            m.popularModels.any(
                              (mod) => mod.toLowerCase().contains(
                                query.toLowerCase(),
                              ),
                            ),
                      )
                      .toList();

            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.75,
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                      child: Row(
                        children: [
                          Text(
                            _isBike ? 'Select Bike Make' : 'Select Car Make',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: TextField(
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'Search make...',
                          hintStyle: const TextStyle(color: Color(0xFF6B7280)),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            color: Color(0xFF6B7280),
                          ),
                          filled: true,
                          fillColor: const Color(0xFF1E212A),
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onChanged: (val) => setModalState(() => query = val),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Divider(color: Color(0xFF22252E)),
                    Expanded(
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          final isSel = item.make == _selectedMake;
                          return ListTile(
                            leading: Container(
                              width: 36,
                              height: 36,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Color(0xFF1E212A),
                              ),
                              child: Icon(
                                _isBike
                                    ? Icons.two_wheeler_rounded
                                    : Icons.directions_car_rounded,
                                color: Colors.white70,
                                size: 18,
                              ),
                            ),
                            title: Text(
                              item.make,
                              style: TextStyle(
                                color: isSel
                                    ? Colors.white
                                    : const Color(0xFFD6DBE5),
                                fontWeight: isSel
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                fontSize: 16,
                              ),
                            ),
                            trailing: isSel
                                ? const Icon(
                                    Icons.check_rounded,
                                    color: Colors.white,
                                  )
                                : null,
                            onTap: () => Navigator.of(ctx).pop(item.make),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (picked != null && mounted) {
      setState(() {
        _selectedMake = picked;
        // If current model isn't in new make's popular models, leave or clear
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final vehicleWord = _isBike ? 'bike' : 'car';
    final vehicleWordCapitalized = _isBike ? 'Bike' : 'Car';

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0.72, -0.58),
                  radius: 1.15,
                  colors: [Color(0xFF242424), Color(0xFF101010), Colors.black],
                  stops: [0, 0.46, 1],
                ),
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // ── Top Navigation Bar ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(
                    children: [
                      // Back Button
                      InkWell(
                        onTap: _handleCancel,
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF14161C),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.08),
                              width: 1,
                            ),
                          ),
                          child: const Icon(
                            Icons.arrow_back_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),

                      // Progress Bar
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: widget.progress,
                            minHeight: 4,
                            color: Colors.white,
                            backgroundColor: const Color(0xFF252832),
                          ),
                        ),
                      ),
                      const SizedBox(width: 40),
                    ],
                  ),
                ),

                // ── Scrollable Form Body ──
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 18,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Page Title
                        const Text(
                          'Add your vehicle',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1.0,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Subtitle
                        Text(
                          'Add your $vehicleWord details to continue. Photo is optional.',
                          style: const TextStyle(
                            color: Color(0xFF8E92A0),
                            fontSize: 15,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 24),

                        // ── Live Vehicle Preview Card ──
                        _buildVehiclePreviewCard(),

                        // ── Photo Upload Box ──
                        _buildPhotoUploadCard(vehicleWord),
                        const SizedBox(height: 16),

                        // ── Year Dropdown Pill ──
                        _buildSelectorPill(
                          label: 'Year',
                          value: '$_selectedYear',
                          onTap: _pickYear,
                        ),
                        const SizedBox(height: 12),

                        // ── Make Dropdown Pill ──
                        _buildSelectorPill(
                          label: 'Make',
                          value: _selectedMake,
                          onTap: _pickMake,
                        ),
                        const SizedBox(height: 12),

                        // ── Model TextField Pill ──
                        _buildInputField(
                          controller: _modelController,
                          hint: _isBike
                              ? 'Model (e.g. Ninja 400, MT-07,...'
                              : 'Model (e.g. M4, 911, Civic,...',
                        ),
                        const SizedBox(height: 12),

                        // ── Nickname TextField Pill ──
                        _buildInputField(
                          controller: _nicknameController,
                          hint: 'Nickname (optional)',
                        ),
                        const SizedBox(height: 14),

                        // ── Quick Suggestion Chips ──
                        if (_popularModels.isNotEmpty) _buildPopularChips(),

                        const SizedBox(height: 16),

                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),

                // ── Bottom Action Row ──
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  decoration: const BoxDecoration(
                    color: Colors.black,
                    border: Border(
                      top: BorderSide(color: Color(0xFF171920), width: 1),
                    ),
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: _isValid
                            ? Colors.white
                            : const Color(0xFF292929),
                        foregroundColor: _isValid
                            ? Colors.black
                            : const Color(0xFF777777),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      onPressed: _isValid && !_saving ? _submit : null,
                      child: _saving
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.black,
                              ),
                            )
                          : Text(
                              'Continue with $vehicleWordCapitalized',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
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

  Widget _buildVehiclePreviewCard() {
    final model = _modelController.text.trim();
    final hasModel = model.isNotEmpty;
    final nickname = _nicknameController.text.trim();
    return AnimatedSize(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: !hasModel
          ? const SizedBox(width: double.infinity)
          : AnimatedOpacity(
              duration: const Duration(milliseconds: 220),
              opacity: hasModel ? 1 : 0,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF151515),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFF222222),
                        ),
                        child: Icon(
                          _isBike
                              ? Icons.two_wheeler_rounded
                              : Icons.directions_car_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$_selectedYear $_selectedMake $model',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (nickname.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                '"$nickname"',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF9A9A9A),
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildPhotoUploadCard(String vehicleWord) {
    final hasPhoto = _photoPath != null && File(_photoPath!).existsSync();
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Material(
        color: const Color(0xFF151515),
        child: InkWell(
          onTap: _choosePhotoSource,
          child: SizedBox(
            width: double.infinity,
            height: hasPhoto ? 156 : 104,
            child: hasPhoto
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.file(File(_photoPath!), fit: BoxFit.cover),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Color(0xB8000000)],
                          ),
                        ),
                      ),
                      const Positioned(
                        left: 16,
                        bottom: 14,
                        child: Text(
                          'Tap to replace photo',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 10,
                        top: 10,
                        child: IconButton.filled(
                          onPressed: _removePhoto,
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(0xB8000000),
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                      ),
                    ],
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: const BoxDecoration(
                            color: Color(0xFF252525),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.add_a_photo_outlined,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Add $vehicleWord photo',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Camera or photo library · Optional',
                                style: TextStyle(
                                  color: Color(0xFF969696),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: Color(0xFF969696),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildSelectorPill({
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: const Color(0xFF151515),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF303030), width: 1),
        ),
        child: Row(
          children: [
            Text(
              label,
              style: const TextStyle(color: Color(0xFF6B7280), fontSize: 15),
            ),
            const Spacer(),
            Text(
              value,
              style: const TextStyle(
                color: Color(0xFFE5E7EB),
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: Color(0xFF9CA3AF),
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String hint,
  }) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: const Color(0xFF151515),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF303030), width: 1),
      ),
      alignment: Alignment.centerLeft,
      child: TextField(
        controller: controller,
        style: const TextStyle(color: Colors.white, fontSize: 15),
        decoration: InputDecoration(
          isDense: true,
          hintText: hint,
          hintStyle: const TextStyle(color: Color(0xFF4B5563), fontSize: 15),
          border: InputBorder.none,
          contentPadding: EdgeInsets.zero,
        ),
      ),
    );
  }

  Widget _buildPopularChips() {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _popularModels.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final model = _popularModels[index];
          final isSelected =
              _modelController.text.trim().toLowerCase() == model.toLowerCase();

          return InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              _modelController.text = model;
            },
            borderRadius: BorderRadius.circular(19),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isSelected
                    ? Colors.white.withValues(alpha: 0.15)
                    : const Color(0xFF181B22),
                borderRadius: BorderRadius.circular(19),
                border: Border.all(
                  color: isSelected ? Colors.white : const Color(0xFF2A2E3B),
                  width: 1,
                ),
              ),
              child: Text(
                model,
                style: TextStyle(
                  color: isSelected ? Colors.white : const Color(0xFFD1D5DB),
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
