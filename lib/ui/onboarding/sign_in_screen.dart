import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';

import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/features/trip_history/viewmodel/trip_history_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/services/leaderboard/score_submission_helper.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/ui/onboarding/onboarding_screen.dart';

/// Minimal, clean Gray & White Sign In Screen.
/// Free of visual clutter, extra badges, and bloated text.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();

  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMessage;
  String? _loadingMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _handleSignIn({
    bool isGoogle = false,
    bool isApple = false,
    String? email,
    String? password,
  }) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _loadingMessage = null;
    });

    try {
      final profileService = ref.read(userProfileServiceProvider);

      if (isGoogle) {
        final isNewAccount = await profileService.signInWithGoogle();
        // Google/Apple don't have a separate "sign up" step to tap
        // instead — tapping the button here is already the deliberate,
        // explicit action, so just continue rather than making the user
        // go find a different button. Just say so, instead of doing it
        // silently like before.
        if (isNewAccount && mounted) {
          setState(() => _loadingMessage = 'Setting up your account…');
        }
      } else if (isApple) {
        final isNewAccount = await profileService.signInWithApple();
        if (isNewAccount && mounted) {
          setState(() => _loadingMessage = 'Setting up your account…');
        }
      } else {
        await profileService.signInWithEmail(email!, password!);
      }

      final user = FirebaseAuth.instance.currentUser;
      final uid = user?.uid;
      if (uid == null) {
        throw FirebaseAuthException(
          code: 'auth-failed',
          message: 'Unable to sign in. Please try again.',
        );
      }

      // A brand-new Google/Apple identity (just created above) or an
      // existing account that's still mid-onboarding (linked but never
      // finished picking a display name) both land here without a
      // profile — send them to onboarding rather than an empty dashboard.
      final hasProfile = await profileService.isSetupDone();
      if (!hasProfile) {
        if (mounted) {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(
              builder: (_) =>
                  const OnboardingScreen(startAtProfileSetup: true),
            ),
            (route) => false,
          );
        }
        return;
      }

      // Restore saved trips from cloud into local SQLite
      try {
        await ref.read(tripRepositoryProvider).restoreTripsFromCloud();
        await ref.read(tripHistoryProvider.notifier).loadTrips();
      } catch (_) {}

      // Restore Pro membership
      try {
        await ref.read(revenueCatServiceProvider.notifier).logIn(uid);
        await ref.read(revenueCatServiceProvider.notifier).restorePurchases();
        await ref.read(premiumServiceProvider.notifier).restoreFromFirestore();
      } catch (_) {}

      try {
        await resubmitScoreToLeaderboard(ref);
      } catch (_) {}

      if (mounted) {
        context.go(AppRoutes.dashboard);
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (e.code == 'sign-in-cancelled') {
            _errorMessage = null;
          } else {
            _errorMessage = switch (e.code) {
              'user-not-found' => 'No account found with this email.',
              'wrong-password' => 'Incorrect password.',
              'invalid-credential' => 'Invalid email or password.',
              'invalid-email' => 'Invalid email address.',
              'user-disabled' => 'This account has been disabled.',
              'too-many-requests' => 'Too many attempts. Try again later.',
              _ => e.message ?? 'Sign in failed.',
            };
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Sign in failed. Check your internet connection.';
        });
      }
    }
  }

  Future<void> _handleDirectStoreRestore() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final isPro = await ref
          .read(revenueCatServiceProvider.notifier)
          .restorePurchases();
      await ref.read(premiumServiceProvider.notifier).restoreFromFirestore();

      if (isPro) {
        await ref.read(userProfileServiceProvider).markSetupDone();
        await resubmitScoreToLeaderboard(ref);
        if (mounted) {
          context.go(AppRoutes.dashboard);
        }
      } else {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _errorMessage = 'No active subscription found on this device.';
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Unable to restore purchases.';
        });
      }
    }
  }

  Future<void> _handleForgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _errorMessage = 'Enter your email address to reset password.';
      });
      _emailFocus.requestFocus();
      return;
    }

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF222222),
            content: Text(
              'Reset email sent to $email',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        );
      }
    } on FirebaseAuthException catch (e) {
      setState(() {
        _errorMessage = e.message ?? 'Failed to send reset email.';
      });
    } catch (_) {
      setState(() {
        _errorMessage = 'Could not send reset email.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Minimal Back Button
                Padding(
                  padding: const EdgeInsets.only(left: 16, top: 12),
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      } else {
                        context.go(AppRoutes.onboarding);
                      }
                    },
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: const Color(0xFF141414),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF242424)),
                      ),
                      child: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),

                // Form
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(24, 24, 24, bottomInset + 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Clean minimal Title
                        const Text(
                          'Sign In',
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                            color: Colors.white,
                          ),
                        ),

                        const SizedBox(height: 28),

                        // Google Sign-In (Clean Dark Matte)
                        GestureDetector(
                          onTap: _isLoading
                              ? null
                              : () => _handleSignIn(isGoogle: true),
                          child: Container(
                            width: double.infinity,
                            height: 50,
                            decoration: BoxDecoration(
                              color: const Color(0xFF161616),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xFF282828),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SvgPicture.asset(
                                  'assets/icons/google_logo.svg',
                                  width: 16,
                                  height: 16,
                                ),
                                const SizedBox(width: 10),
                                const Text(
                                  'Continue with Google',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        if (!kIsWeb &&
                            defaultTargetPlatform == TargetPlatform.iOS) ...[
                          const SizedBox(height: 12),
                          // Apple Sign-In (iOS only)
                          GestureDetector(
                            onTap: _isLoading
                                ? null
                                : () => _handleSignIn(isApple: true),
                            child: Container(
                              width: double.infinity,
                              height: 50,
                              decoration: BoxDecoration(
                                color: const Color(0xFF161616),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFF282828),
                                ),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.apple,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  SizedBox(width: 10),
                                  Text(
                                    'Continue with Apple',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],

                        const SizedBox(height: 20),

                        // Minimal Divider
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 1,
                                color: const Color(0xFF222222),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              child: Text(
                                'or',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white.withValues(alpha: 0.3),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Container(
                                height: 1,
                                color: const Color(0xFF222222),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 20),

                        // Email Field
                        _buildInputField(
                          controller: _emailController,
                          focusNode: _emailFocus,
                          hintText: 'Email',
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                        ),

                        const SizedBox(height: 12),

                        // Password Field
                        _buildInputField(
                          controller: _passwordController,
                          focusNode: _passwordFocus,
                          hintText: 'Password',
                          obscureText: _obscurePassword,
                          autofillHints: const [AutofillHints.password],
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 18,
                              color: Colors.white.withValues(alpha: 0.35),
                            ),
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                          ),
                        ),

                        // Forgot Password
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _isLoading ? null : _handleForgotPassword,
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              foregroundColor: Colors.white.withValues(
                                alpha: 0.5,
                              ),
                            ),
                            child: const Text(
                              'Forgot password?',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ),

                        // Error Banner
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 4),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFFFF453A,
                              ).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(
                                  0xFFFF453A,
                                ).withValues(alpha: 0.3),
                              ),
                            ),
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFFFF6961),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],

                        const SizedBox(height: 8),

                        // Clean Solid White Sign In Button
                        GestureDetector(
                          onTap: _isLoading
                              ? null
                              : () {
                                  final email = _emailController.text.trim();
                                  final password = _passwordController.text;
                                  if (email.isEmpty || password.isEmpty) {
                                    setState(() {
                                      _errorMessage =
                                          'Enter both email and password.';
                                    });
                                    return;
                                  }
                                  HapticFeedback.selectionClick();
                                  _handleSignIn(
                                    isGoogle: false,
                                    email: email,
                                    password: password,
                                  );
                                },
                          child: Container(
                            width: double.infinity,
                            height: 52,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Center(
                              child: Text(
                                'Sign In',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.black,
                                ),
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 24),

                        // Minimal Restore Purchases Link
                        Center(
                          child: GestureDetector(
                            onTap: _isLoading ? null : _handleDirectStoreRestore,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                'Restore Purchases',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.white.withValues(alpha: 0.4),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Minimal Loading Overlay
          if (_isLoading)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.75),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 36,
                        height: 36,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Colors.white,
                          ),
                        ),
                      ),
                      if (_loadingMessage != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          _loadingMessage!,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: Colors.white.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String hintText,
    TextInputType? keyboardType,
    bool obscureText = false,
    Widget? suffixIcon,
    List<String>? autofillHints,
  }) {
    return Container(
      height: 50,
      decoration: BoxDecoration(
        color: const Color(0xFF141414),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: focusNode.hasFocus
              ? Colors.white.withValues(alpha: 0.6)
              : const Color(0xFF242424),
          width: 1,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              keyboardType: keyboardType,
              obscureText: obscureText,
              autofillHints: autofillHints,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Colors.white,
              ),
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: TextStyle(
                  fontSize: 14,
                  color: Colors.white.withValues(alpha: 0.25),
                ),
                border: InputBorder.none,
                isDense: true,
              ),
              onSubmitted: (_) {
                if (focusNode == _emailFocus) {
                  _passwordFocus.requestFocus();
                }
              },
            ),
          ),
          ?suffixIcon,
        ],
      ),
    );
  }
}
