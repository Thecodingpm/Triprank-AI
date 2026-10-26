import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/services/leaderboard/firestore_leaderboard_service.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/ui/widgets/avatune_avatar.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Avatar Selection Screen — local images
// ─────────────────────────────────────────────────────────────────────────────

class AvatarSelectionScreen extends ConsumerStatefulWidget {
  const AvatarSelectionScreen({super.key});

  @override
  ConsumerState<AvatarSelectionScreen> createState() =>
      _AvatarSelectionScreenState();
}

class _AvatarSelectionScreenState extends ConsumerState<AvatarSelectionScreen> {
  String _selectedId = avatarIds[0];
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadCurrent();
  }

  Future<void> _loadCurrent() async {
    final service = ref.read(userProfileServiceProvider);
    final id = await service.getAvatarId();
    if (mounted) {
      setState(() {
        _selectedId = id?.isNotEmpty == true ? id! : avatarIds[0];
        _isLoading = false;
      });
    }
  }

  Future<void> _uploadPhoto() async {
    if (_isSaving) return;
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 86,
      maxWidth: 1200,
      maxHeight: 1200,
    );
    if (!mounted || image == null) return;
    setState(() => _isSaving = true);
    try {
      final url = await ref
          .read(userProfileServiceProvider)
          .saveCustomAvatar(File(image.path));
      if (!mounted) return;
      setState(() {
        _selectedId = url;
        _isSaving = false;
      });
      if (context.canPop()) context.pop(url);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not upload image. Try again.')),
      );
    }
  }

  Future<void> _selectAvatar(String id) async {
    if (_isSaving) return;
    setState(() {
      _selectedId = id;
      _isSaving = true;
    });

    try {
      final service = ref.read(userProfileServiceProvider);
      await service.saveAvatarId(id);
    } catch (e) {
      debugPrint('Avatar local save fallback: $e');
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user_avatar_id', id);
      } catch (_) {}
    }

    // Best-effort non-blocking remote sync
    unawaited(() async {
      try {
        final service = ref.read(userProfileServiceProvider);
        await service.ensureAuthenticated();
        final leaderboardService = ref.read(
          firestoreLeaderboardServiceProvider,
        );
        await leaderboardService.updateProfile(avatarId: id);
        debugPrint('Avatar synced to leaderboard: $id');
      } catch (remoteErr) {
        debugPrint('Remote avatar sync deferred: $remoteErr');
      }
    }());

    if (mounted) {
      setState(() => _isSaving = false);
      if (context.canPop()) {
        context.pop(id);
      } else {
        context.go('/');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            // ── Header ──
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => context.pop(),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFF222222)),
                      ),
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        color: Colors.white54,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  const Text(
                    'CHOOSE AVATAR',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 4,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 32),

            // ── Selected avatar preview ──
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF333333), width: 2),
              ),
              child: AvatarImage(avatarId: _selectedId, size: 100),
            ),

            const SizedBox(height: 14),
            TextButton.icon(
              onPressed: _isSaving ? null : _uploadPhoto,
              icon: const Icon(Icons.add_a_photo_rounded, size: 18),
              label: const Text('Upload your own image'),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                textStyle: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),

            const SizedBox(height: 18),

            // ── Divider ──
            Container(
              height: 0.5,
              margin: const EdgeInsets.symmetric(horizontal: 24),
              color: const Color(0xFF222222),
            ),

            const SizedBox(height: 24),

            // ── Grid ──
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Colors.white24,
                        strokeWidth: 2,
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      physics: const BouncingScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisSpacing: 16,
                            crossAxisSpacing: 16,
                          ),
                      itemCount: avatarIds.length,
                      itemBuilder: (context, index) {
                        final id = avatarIds[index];
                        final isSelected = id == _selectedId;
                        return GestureDetector(
                          onTap: _isSaving
                              ? null
                              : () async => _selectAvatar(id),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: isSelected
                                    ? Colors.white
                                    : const Color(0xFF222222),
                                width: isSelected ? 2 : 1,
                              ),
                              color: const Color(0xFF0A0A0A),
                            ),
                            padding: const EdgeInsets.all(8),
                            child: Opacity(
                              opacity: _isSaving ? 0.6 : 1.0,
                              child: AvatarImage(avatarId: id, size: 100),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
