import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/vehicle/data/vehicle_catalog.dart';
import 'package:trip_pulse_ai/core/vehicle/models/vehicle.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/ui/onboarding/vehicle_card.dart';

class AddVehicleScreen extends ConsumerStatefulWidget {
  final String vehicleType; // 'Car' or 'Motorbike'
  final Vehicle? initialVehicle;
  final VoidCallback? onCancel;
  final ValueChanged<Vehicle>? onVehicleAdded;
  final double progress; // Progress bar value, 0-1
  final String stepLabel; // e.g. '02 / 11', matching the caller's own header

  const AddVehicleScreen({
    super.key,
    this.vehicleType = 'Motorbike',
    this.initialVehicle,
    this.onCancel,
    this.onVehicleAdded,
    this.progress = 0.1,
    this.stepLabel = '01 / 11',
  });

  static Future<Vehicle?> push(
    BuildContext context, {
    String vehicleType = 'Motorbike',
    Vehicle? initialVehicle,
    double progress = 0.1,
    String stepLabel = '01 / 11',
  }) {
    return Navigator.of(context).push<Vehicle>(
      PageRouteBuilder<Vehicle>(
        // A plain cross-fade, matching the fade already used to move
        // between every other onboarding step — not the platform's native
        // slide-in-from-the-right. That slide reverses on pop, so tapping
        // Continue here (which pops, with the finished vehicle, to return
        // to the flow) played the exact same animation as hitting the OS
        // back button: sliding away to the right. A fade has no direction,
        // so Continue no longer reads as "going backward".
        transitionDuration: const Duration(milliseconds: 320),
        reverseTransitionDuration: const Duration(milliseconds: 280),
        pageBuilder: (context, animation, secondaryAnimation) =>
            AddVehicleScreen(
              vehicleType: vehicleType,
              initialVehicle: initialVehicle,
              progress: progress,
              stepLabel: stepLabel,
            ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
            child: child,
          );
        },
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
  bool _saving = false;
  // Make and year both start pre-filled with a sensible default, so
  // "picked" alone can't tell the preview card what the user has actually
  // confirmed yet — these track that explicitly, for its staged reveal.
  late bool _makeConfirmed;
  late bool _yearConfirmed;

  bool get _isBike =>
      _vehicleType.toLowerCase() == 'motorbike' ||
      _vehicleType.toLowerCase() == 'bike' ||
      _vehicleType.toLowerCase() == 'motorcycle';

  List<VehicleMakeInfo> get _availableMakes =>
      VehicleCatalog.getMakesForType(_vehicleType);

  // Null, not the first catalog entry, when the make isn't in the curated
  // list — e.g. a brand the user typed in by hand — so a make we don't
  // recognize never silently inherits some other brand's popular models.
  VehicleMakeInfo? get _currentMakeInfo {
    for (final m in _availableMakes) {
      if (m.make.toLowerCase() == _selectedMake.toLowerCase()) return m;
    }
    return null;
  }

  List<String> get _popularModels =>
      _currentMakeInfo?.popularModels ?? const [];

  // Make and year both start pre-filled with a default, so checking that
  // they're merely non-empty would let Continue enable without the user
  // ever touching them — require they were actually opened and confirmed,
  // same as Model already effectively requires by starting blank.
  bool get _isValid => _makeConfirmed && _modelHasValue && _yearConfirmed;

  bool get _modelHasValue => _modelController.text.trim().isNotEmpty;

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
    // Editing an already-saved vehicle: every field was already confirmed
    // on a previous visit, so skip the reveal and show it fully lit.
    _makeConfirmed = init != null;
    _yearConfirmed = init != null;

    _modelController = TextEditingController(text: init?.model ?? '');
    _modelController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _modelController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_isValid || _saving) return;
    setState(() => _saving = true);

    final modelName = _modelController.text.trim();
    final makeEmoji = _currentMakeInfo?.emoji ?? (_isBike ? '🏍️' : '🏎️');

    final vehicle = Vehicle(
      make: _selectedMake,
      model: modelName,
      year: _selectedYear,
      category: _isBike ? 'Motorbike' : 'Sports / Coupe',
      emoji: makeEmoji,
      // Photo and nickname live on the following personalization step. Keep
      // existing data intact when editing this vehicle.
      nickname: widget.initialVehicle?.nickname,
    );

    try {
      final service = ref.read(userProfileServiceProvider);
      await service.saveVehicle(vehicle);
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
      backgroundColor: const Color(0xFF141414),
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
              const Divider(color: Color(0xFF262626)),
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
      setState(() {
        _selectedYear = picked;
        _yearConfirmed = true;
      });
    }
  }

  Future<void> _pickMake() async {
    HapticFeedback.selectionClick();
    final makes = _availableMakes;
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141414),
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
            // The curated list only covers the most common brands — anyone
            // whose make isn't on it can still type it in and continue,
            // the same way an unlisted model already can below.
            final canUseCustom =
                query.trim().isNotEmpty &&
                !makes.any(
                  (m) => m.make.toLowerCase() == query.trim().toLowerCase(),
                );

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
                        cursorColor: Colors.white,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'Search or enter make',
                          hintStyle: const TextStyle(color: Color(0xFF777777)),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            color: Color(0xFF8A8A8A),
                          ),
                          filled: true,
                          fillColor: const Color(0xFF202020),
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onChanged: (val) => setModalState(() => query = val),
                        onSubmitted: (value) {
                          if (value.trim().isNotEmpty) {
                            Navigator.of(ctx).pop(value.trim());
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Divider(color: Color(0xFF262626)),
                    Expanded(
                      child: ListView.builder(
                        itemCount: filtered.length + (canUseCustom ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (canUseCustom && index == 0) {
                            return ListTile(
                              leading: const CircleAvatar(
                                backgroundColor: Color(0xFFF3F3F1),
                                child: Icon(
                                  Icons.add_rounded,
                                  color: Colors.black,
                                ),
                              ),
                              title: Text(
                                'Use "${query.trim()}"',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              onTap: () => Navigator.of(ctx).pop(query.trim()),
                            );
                          }
                          final item = filtered[index - (canUseCustom ? 1 : 0)];
                          final isSel = item.make == _selectedMake;
                          return ListTile(
                            leading: Container(
                              width: 36,
                              height: 36,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Color(0xFF1D1D1D),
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
                                    : const Color(0xFFE8E8E6),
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
        if (_selectedMake != picked) _modelController.clear();
        _selectedMake = picked;
        _makeConfirmed = true;
      });
    }
  }

  Future<void> _pickModel() async {
    HapticFeedback.selectionClick();
    final models = _popularModels;
    final customController = TextEditingController();
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141414),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        String query = '';
        return StatefulBuilder(
          builder: (context, setModalState) {
            final filtered = query.trim().isEmpty
                ? models
                : models
                      .where(
                        (model) => model.toLowerCase().contains(
                          query.trim().toLowerCase(),
                        ),
                      )
                      .toList();
            final canUseCustom =
                query.trim().isNotEmpty &&
                !models.any(
                  (model) => model.toLowerCase() == query.trim().toLowerCase(),
                );
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.68,
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Select $_selectedMake model',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: TextField(
                        controller: customController,
                        autofocus: models.isEmpty,
                        textCapitalization: TextCapitalization.words,
                        cursorColor: Colors.white,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'Search or enter model',
                          hintStyle: const TextStyle(color: Color(0xFF777777)),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            color: Color(0xFF8A8A8A),
                          ),
                          filled: true,
                          fillColor: const Color(0xFF202020),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onChanged: (value) =>
                            setModalState(() => query = value),
                        onSubmitted: (value) {
                          if (value.trim().isNotEmpty) {
                            Navigator.of(ctx).pop(value.trim());
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                        children: [
                          if (canUseCustom)
                            ListTile(
                              leading: const CircleAvatar(
                                backgroundColor: Color(0xFFF3F3F1),
                                child: Icon(
                                  Icons.add_rounded,
                                  color: Colors.black,
                                ),
                              ),
                              title: Text(
                                'Use “${query.trim()}”',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              onTap: () => Navigator.of(ctx).pop(query.trim()),
                            ),
                          for (final model in filtered)
                            ListTile(
                              title: Text(
                                model,
                                style: const TextStyle(
                                  color: Color(0xFFE8E8E6),
                                  fontSize: 16,
                                ),
                              ),
                              trailing: _modelController.text == model
                                  ? const Icon(
                                      Icons.check_rounded,
                                      color: Colors.white,
                                    )
                                  : null,
                              onTap: () => Navigator.of(ctx).pop(model),
                            ),
                          if (filtered.isEmpty && !canUseCustom)
                            const Padding(
                              padding: EdgeInsets.all(28),
                              child: Text(
                                'Start typing to add your model.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Color(0xFF8A8A8A)),
                              ),
                            ),
                        ],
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
    customController.dispose();
    if (picked != null && mounted) {
      _modelController.text = picked;
    }
  }

  @override
  Widget build(BuildContext context) {
    final vehicleWord = _isBike ? 'bike' : 'car';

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
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(
                    children: [
                      InkWell(
                        onTap: _handleCancel,
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF1D1D1D),
                            border: Border.all(color: const Color(0xFF333333)),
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
                            backgroundColor: const Color(0xFF292929),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Text(
                        widget.stepLabel,
                        style: const TextStyle(
                          color: Color(0xFF9A9A9A),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.8,
                        ),
                      ),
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
                        Text(
                          'Tell us about your $vehicleWord',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1.1,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'We’ll personalize your stats and comparisons.',
                          style: TextStyle(
                            color: Color(0xFF929292),
                            fontSize: 15,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 24),
                        _buildVehiclePreviewCard(),
                        const SizedBox(height: 22),
                        const Text(
                          'YOUR VEHICLE',
                          style: TextStyle(
                            color: Color(0xFF858585),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 2.2,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _buildSelectorPill(
                          label: 'Make',
                          value: _makeConfirmed ? _selectedMake : 'Select make',
                          onTap: _pickMake,
                          hasValue: _makeConfirmed,
                          confirmed: _makeConfirmed,
                        ),
                        const SizedBox(height: 10),
                        _buildSelectorPill(
                          label: 'Model',
                          value: _modelController.text.trim().isEmpty
                              ? 'Select model'
                              : _modelController.text.trim(),
                          onTap: _pickModel,
                          hasValue: _modelController.text.trim().isNotEmpty,
                          confirmed: _modelController.text.trim().isNotEmpty,
                        ),
                        const SizedBox(height: 10),
                        _buildSelectorPill(
                          label: 'Year',
                          value: _yearConfirmed
                              ? '$_selectedYear'
                              : 'Select year',
                          onTap: _pickYear,
                          hasValue: _yearConfirmed,
                          confirmed: _yearConfirmed,
                        ),
                        const SizedBox(height: 24),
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
                          : const Text(
                              'Continue',
                              style: TextStyle(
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
    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      width: double.infinity,
      height: 184,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF171717),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF242424), Color(0xFF0E0E0E)],
                ),
              ),
            ),
          ),
          Positioned(
            right: 8,
            top: 16,
            bottom: 8,
            width: 230,
            child: ReactiveVehiclePreview(
              isCar: !_isBike,
              makeDone: _makeConfirmed,
              modelDone: _modelController.text.trim().isNotEmpty,
              yearDone: _yearConfirmed,
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Color(0xF2000000),
                    Color(0xB8000000),
                    Color(0x12000000),
                  ],
                  stops: [0, 0.42, 0.82],
                ),
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: Text(
                    _makeConfirmed
                        ? _selectedMake
                        : (_isBike ? 'Your bike' : 'Your car'),
                    key: ValueKey(_makeConfirmed ? _selectedMake : ''),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    _isBike ? 'Motorbike' : 'Car',
                    if (model.isNotEmpty) model,
                    if (_yearConfirmed) '$_selectedYear',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFB1B1B1),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectorPill({
    required String label,
    required String value,
    required VoidCallback onTap,
    required bool confirmed,
    bool hasValue = true,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: const Color(0xFF151515),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: confirmed
                ? const Color(0xFF4A4A4A)
                : const Color(0xFF303030),
            width: 1,
          ),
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
              style: TextStyle(
                color: hasValue
                    ? const Color(0xFFF1F1EF)
                    : const Color(0xFF777777),
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 8),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, anim) => ScaleTransition(
                scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
                child: FadeTransition(opacity: anim, child: child),
              ),
              child: confirmed
                  ? const Icon(
                      Icons.check_circle_rounded,
                      key: ValueKey('done'),
                      color: Colors.white,
                      size: 20,
                    )
                  : const Icon(
                      Icons.chevron_right_rounded,
                      key: ValueKey('chevron'),
                      color: Color(0xFF9CA3AF),
                      size: 22,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
