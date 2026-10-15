import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/services/location_region/location_region_service.dart';
import 'package:trip_pulse_ai/ui/widgets/avatune_avatar.dart';
import 'package:trip_pulse_ai/features/trip_recording/repository/trip_repository.dart';

class ProfileSetupPage extends StatefulWidget {
  final VoidCallback onComplete;
  final bool isReplay;

  const ProfileSetupPage({
    super.key,
    required this.onComplete,
    this.isReplay = false,
  });

  @override
  State<ProfileSetupPage> createState() => _ProfileSetupPageState();
}

class _ProfileSetupPageState extends State<ProfileSetupPage> {
  final _nameController = TextEditingController();
  final _profileService = UserProfileService();
  final _locationService = LocationRegionService();

  bool _isLoading = false;
  bool _isLinkingGoogle = false;
  bool _isDetectingLocation = true;
  bool _isCheckingName = false;
  bool _isCheckingExisting =
      true; // true while we probe Firestore for a returning user
  bool? _isNameAvailable;
  Timer? _nameCheckDebounce;
  LocationData? _locationData;
  String? _errorMessage;
  String? _authErrorMessage;
  String _selectedAvatarId = avatarIds[0];

  @override
  void initState() {
    super.initState();
    _detectLocation();
    _prePopulateFromExistingAccount();
  }

  @override
  void dispose() {
    _nameCheckDebounce?.cancel();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _detectLocation() async {
    setState(() => _isDetectingLocation = true);
    final data = await _locationService.detectLocation();
    if (mounted) {
      setState(() {
        _locationData = data;
        _isDetectingLocation = false;
      });
    }
  }

  /// For returning users: fetch their Firestore profile and either:
  /// - skip setup entirely if they already completed it, or
  /// - pre-fill the name/avatar fields.
  ///
  /// IMPORTANT: We only look up Firestore if Firebase Auth already has an
  /// existing session. We never create a new anonymous user here — that would
  /// give us a fresh UID with no profile, making returning users look like
  /// new users.
  Future<void> _prePopulateFromExistingAccount() async {
    try {
      // Only restore if Firebase already has a persisted session.
      // Do NOT create a new anonymous user here.
      final currentUser = _profileService.currentUserId;
      if (currentUser == null) {
        // No existing session — show the form for a truly new user.
        if (mounted) setState(() => _isCheckingExisting = false);
        return;
      }

      final profile = await _profileService.fetchProfileFromFirestore();

      if (!mounted) return;

      final setupDone = profile['setupDone'] as bool? ?? false;
      final existingName = profile['displayName'] as String?;
      final existingAvatar = profile['avatarId'] as String?;

      if (setupDone && existingName != null && !widget.isReplay) {
        // Returning user — persist locally and skip setup.
        final localName = await _profileService.getDisplayName();
        if (localName == 'Driver' || localName.isEmpty) {
          await _profileService.saveDisplayName(existingName);
          if (existingAvatar != null) {
            await _profileService.saveAvatarId(existingAvatar);
          }
        }
        await _profileService.markSetupDone();
        await TripRepository().restoreTripsFromCloud();
        if (mounted) widget.onComplete();
        return;
      }

      // Partial profile — pre-fill what we have.
      setState(() {
        if (existingName != null) {
          _nameController.text = existingName;
          _isNameAvailable = true; // it's their own name
        }
        if (existingAvatar != null && avatarIds.contains(existingAvatar)) {
          _selectedAvatarId = existingAvatar;
        }
        _isCheckingExisting = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isCheckingExisting = false);
    }
  }

  void _showAvatarPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0E0E0E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.75,
            ),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const SizedBox(width: 28),
                      const Text(
                        'CHOOSE AVATAR',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 3,
                          color: Colors.white70,
                        ),
                      ),
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.06),
                          ),
                          child: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: Colors.white.withValues(alpha: 0.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: GridView.builder(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 16),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                        ),
                    itemCount: avatarIds.length,
                    itemBuilder: (context, index) {
                      final id = avatarIds[index];
                      final isSelected = id == _selectedAvatarId;
                      return GestureDetector(
                        onTap: () {
                          setState(() => _selectedAvatarId = id);
                          Navigator.pop(context);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            color: isSelected
                                ? Colors.white.withValues(alpha: 0.12)
                                : const Color(0xFF141414),
                            border: Border.all(
                              color: isSelected
                                  ? Colors.white
                                  : const Color(0xFF242424),
                              width: isSelected ? 2 : 1,
                            ),
                          ),
                          padding: const EdgeInsets.all(4),
                          child: AvatarImage(avatarId: id, size: 60),
                        ),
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
  }

  Future<void> _checkNameAvailability(String name) async {
    final trimmed = name.trim();
    if (UserProfileService.nameValidationError(trimmed) != null) {
      setState(() {
        _isCheckingName = false;
        _isNameAvailable = null;
      });
      return;
    }
    setState(() => _isCheckingName = true);
    bool available;
    try {
      available = await _profileService.isNameAvailable(trimmed);
    } catch (_) {
      if (mounted && _nameController.text.trim() == trimmed) {
        setState(() {
          _isCheckingName = false;
          _isNameAvailable = null;
          _errorMessage =
              'Could not check name. Check your connection and try again.';
        });
      }
      return;
    }
    if (mounted && _nameController.text.trim() == trimmed) {
      setState(() {
        _isCheckingName = false;
        _isNameAvailable = available;
      });
    }
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final validation = UserProfileService.nameValidationError(name);
    if (validation != null) {
      setState(() => _errorMessage = validation);
      return;
    }
    if (name.length > 20) {
      setState(() => _errorMessage = 'Name must be 20 characters or less');
      return;
    }
    if (_isNameAvailable == false) {
      setState(() => _errorMessage = 'This name is already taken');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Try authentication first, but don't block on failure
      try {
        await _profileService.ensureAuthenticated();
      } catch (_) {
        // Auth failed — continue with local-only save
      }

      await _profileService.saveDisplayName(name);
      await _profileService.saveAvatarId(_selectedAvatarId);

      if (_locationData != null) {
        await _profileService.saveLocation(
          city: _locationData!.city,
          state: _locationData!.state,
          country: _locationData!.country,
          countryCode: _locationData!.countryCode,
          region: _locationData!.region,
        );
      }

      await _profileService.markSetupDone();
      widget.onComplete();
    } catch (e) {
      // Even if Firestore fails, save locally and proceed
      try {
        await _profileService.markSetupDone();
        widget.onComplete();
      } catch (_) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _errorMessage = 'Something went wrong. Please try again.';
          });
        }
      }
    }
  }

  Future<void> _linkWithGoogle() async {
    setState(() {
      _authErrorMessage = null;
      _isLinkingGoogle = true;
    });

    try {
      await _profileService.linkWithGoogle();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Google connected. Progress will sync across devices.',
            ),
            backgroundColor: Color(0xFF1C1C1E),
          ),
        );
      }
    } on FirebaseAuthException catch (e) {
      // Surface detailed Firebase auth error for debugging.
      debugPrint(
        'Google link FirebaseAuthException: code=${e.code}, message=${e.message}',
      );
      String message;
      final debugDetails = '[${e.code}] ${e.message ?? ''}'.trim();
      switch (e.code) {
        case 'credential-already-in-use':
          message = 'This Google account is already linked to another user';
          break;
        case 'provider-already-linked':
          message = 'Google is already linked to this account';
          break;
        case 'not-anonymous-user':
          message = 'Account is already linked. Sign out to switch accounts.';
          break;
        case 'network-request-failed':
          message = 'Network error. Check your connection and try again.';
          break;
        case 'sign-in-cancelled':
          message = '';
          break;
        default:
          message = e.message ?? 'Google sign-in failed. Please try again.';
      }

      if (message.isNotEmpty && mounted) {
        setState(() => _authErrorMessage = '$message\n$debugDetails');
      }
    } catch (e) {
      debugPrint('Google link general error: $e');
      final msg = e.toString();
      if (msg.contains('cancelled') || msg.contains('canceled')) {
        setState(() => _isLinkingGoogle = false);
        return;
      }
      final friendly = msg.contains('internal error')
          ? 'Google sign-in not configured. Enable it in Firebase Console → Authentication → Sign-in method.'
          : 'Google sign-in failed. Please try again.';
      if (mounted) {
        setState(() => _authErrorMessage = friendly);
      }
    } finally {
      if (mounted) {
        setState(() => _isLinkingGoogle = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Show a spinner while we probe Firestore for a returning user's profile.
    if (_isCheckingExisting) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white24, strokeWidth: 2),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final bottomInset = MediaQuery.of(context).viewInsets.bottom;
        return SingleChildScrollView(
          padding: EdgeInsets.only(
            left: 28,
            right: 28,
            bottom: bottomInset > 0 ? bottomInset + 16 : 28,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight:
                  constraints.maxHeight -
                  (bottomInset > 0 ? bottomInset + 16 : 28),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 20),

                // Avatar picker
                GestureDetector(
                  onTap: _showAvatarPicker,
                  child: Column(
                    children: [
                      Stack(
                        children: [
                          Container(
                            width: 80,
                            height: 80,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFF2C2C2C),
                                width: 2,
                              ),
                            ),
                            child: AvatarImage(
                              avatarId: _selectedAvatarId,
                              size: 80,
                            ),
                          ),
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFF1E1E1E),
                                border: Border.all(
                                  color: Colors.black,
                                  width: 2,
                                ),
                              ),
                              child: const Icon(
                                Icons.edit_rounded,
                                size: 13,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF141414),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: const Color(0xFF282828),
                            width: 1,
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.edit_rounded,
                              size: 10,
                              color: Colors.white70,
                            ),
                            SizedBox(width: 5),
                            Text(
                              'Tap to choose avatar',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.3,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Title
                const Text(
                  'Create your profile',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Pick a name to appear on leaderboards',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    height: 1.4,
                    color: Colors.white.withValues(alpha: 0.38),
                  ),
                ),
                const SizedBox(height: 20),

                // Google sign-in prompt
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF101010),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF242424)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Save your progress',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: Colors.white.withValues(alpha: 0.9),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Link Google to keep your profile and leaderboards synced across devices.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.55),
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Color(0xFF2E2E2E)),
                            padding: const EdgeInsets.symmetric(
                              vertical: 10,
                              horizontal: 12,
                            ),
                            minimumSize: const Size.fromHeight(42),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: _isLinkingGoogle ? null : _linkWithGoogle,
                          child: _isLinkingGoogle
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      width: 22,
                                      height: 22,
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: const Color(0xFFE0E0E0),
                                          width: 0.8,
                                        ),
                                      ),
                                      child: const Center(
                                        child: Text(
                                          'G',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.black,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    const Text(
                                      'CONTINUE WITH GOOGLE',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 1.1,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                      if (_authErrorMessage != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _authErrorMessage!,
                          style: const TextStyle(
                            color: Color(0xFFFF4757),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Name input
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF101010),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF242424)),
                  ),
                  child: TextField(
                    controller: _nameController,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLength: 20,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      hintText: 'Display Name',
                      hintStyle: TextStyle(
                        color: Colors.white.withValues(alpha: 0.25),
                        fontSize: 14,
                      ),
                      prefixIcon: Icon(
                        Icons.badge_outlined,
                        color: Colors.white.withValues(alpha: 0.3),
                        size: 20,
                      ),
                      counterText: '',
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                    ),
                    onChanged: (val) {
                      if (_errorMessage != null) {
                        setState(() => _errorMessage = null);
                      }
                      // Debounce the Firestore round trip so it fires once
                      // after the user pauses typing, not on every
                      // keystroke — each check is several sequential
                      // server reads, so firing one per character made
                      // results arrive late and out of order.
                      _nameCheckDebounce?.cancel();
                      final trimmed = val.trim();
                      if (UserProfileService.nameValidationError(trimmed) !=
                          null) {
                        setState(() {
                          _isCheckingName = false;
                          _isNameAvailable = null;
                        });
                        return;
                      }
                      setState(() => _isCheckingName = true);
                      _nameCheckDebounce = Timer(
                        const Duration(milliseconds: 450),
                        () => _checkNameAvailability(val),
                      );
                    },
                  ),
                ),

                // Name availability indicator
                if (_nameController.text.trim().length >= 2) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (_isCheckingName)
                        const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.5,
                            color: Colors.white70,
                          ),
                        )
                      else
                        Icon(
                          _isNameAvailable == true
                              ? Icons.check_circle_rounded
                              : Icons.cancel_rounded,
                          size: 14,
                          color: _isNameAvailable == true
                              ? const Color(0xFF4ADE80)
                              : const Color(0xFFFF4757),
                        ),
                      const SizedBox(width: 6),
                      Text(
                        _isCheckingName
                            ? 'Checking...'
                            : _isNameAvailable == true
                            ? 'Name is available'
                            : 'Name is taken',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _isCheckingName
                              ? Colors.white38
                              : _isNameAvailable == true
                              ? const Color(0xFF4ADE80)
                              : const Color(0xFFFF4757),
                        ),
                      ),
                    ],
                  ),
                ],

                if (_errorMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _errorMessage!,
                    style: const TextStyle(
                      color: Color(0xFFFF4757),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
                const SizedBox(height: 16),

                // Location indicator
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF101010),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF242424)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.location_on_rounded,
                        color: _locationData != null
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.3),
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _isDetectingLocation
                            ? Row(
                                children: [
                                  SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.5,
                                      color: Colors.white.withValues(
                                        alpha: 0.4,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    'DETECTING LOCATION',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.5,
                                      color: Colors.white.withValues(
                                        alpha: 0.35,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : _locationData != null
                            ? Text(
                                '${_locationData!.city}, ${_locationData!.country}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white70,
                                ),
                              )
                            : GestureDetector(
                                onTap: _detectLocation,
                                child: Row(
                                  children: [
                                    Text(
                                      'NOT AVAILABLE',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 1.5,
                                        color: Colors.white.withValues(
                                          alpha: 0.3,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Icon(
                                      Icons.refresh_rounded,
                                      size: 16,
                                      color: Colors.white.withValues(
                                        alpha: 0.3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Save button
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF161616),
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: const Color(0xFF111111),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: Color(0xFF2C2C2C)),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'GET STARTED',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 2,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        );
      },
    );
  }
}
