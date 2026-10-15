import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ─── Theme Constants (matching TripRank Dark & Gold theme) ───
const _kBgDark = Color(0xFF101018);
const _kCardDark = Color(0xFF191926);
const _kBorderDark = Color(0xFF262638);
const _kAmber = Color(0xFFFFB800);
const _kPurple = Color(0xFF7C6FF7);

/// Manages intelligent in-app review prompts and user feedback filtering.
class AppReviewService {
  static const _keyTripCount = 'review_trip_count';
  static const _keyHasRated = 'review_has_rated';
  static const _keyLastPromptTimestamp = 'review_last_prompt_ms';

  // Cooldown rules
  static const int _minTripsBeforePrompt = 2; // Prompt after 2 trips
  static const int _cooldownDays = 4; // Don't ask again within 4 days

  /// Checks eligibility and shows the rating bottom sheet if conditions are met.
  /// Ideal to call right after a trip is completed or on trip details screen.
  static Future<void> promptReviewIfEligible(
    BuildContext context, {
    double? tripScore,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // If user has already rated on store, don't ask again
      final hasRated = prefs.getBool(_keyHasRated) ?? false;
      if (hasRated) return;

      // Increment trip count
      final tripCount = (prefs.getInt(_keyTripCount) ?? 0) + 1;
      await prefs.setInt(_keyTripCount, tripCount);

      // Check cooldown timestamp
      final lastPrompt = prefs.getInt(_keyLastPromptTimestamp) ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      final daysSinceLastPrompt = (now - lastPrompt) / (1000 * 60 * 60 * 24);

      if (daysSinceLastPrompt < _cooldownDays) return;

      // Check if eligible:
      // 1. User has completed at least 2 trips, OR
      // 2. User achieved a stellar score (>= 85) on this trip
      final isHighScoringTrip = (tripScore != null && tripScore >= 85.0);
      final hasEnoughTrips = tripCount >= _minTripsBeforePrompt;

      if ((hasEnoughTrips || isHighScoringTrip) && context.mounted) {
        // Record prompt timestamp
        await prefs.setInt(_keyLastPromptTimestamp, now);

        // Slight delay so the user lands comfortably on the screen first
        await Future.delayed(const Duration(milliseconds: 600));
        if (context.mounted) {
          showRatingBottomSheet(context, tripScore: tripScore);
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('AppReviewService.promptReviewIfEligible error: $e');
      }
    }
  }

  /// Manually show the rating bottom sheet (e.g. from Settings/Profile or after a high score).
  static Future<void> showRatingBottomSheet(
    BuildContext context, {
    double? tripScore,
  }) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _AppRatingBottomSheet(tripScore: tripScore),
    );
  }

  /// Directly launch the store review or native prompt
  static Future<void> openStoreReview() async {
    try {
      final inAppReview = InAppReview.instance;
      if (await inAppReview.isAvailable()) {
        await inAppReview.requestReview();
      } else {
        await inAppReview.openStoreListing();
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyHasRated, true);
    } catch (e) {
      if (kDebugMode) debugPrint('AppReviewService.openStoreReview error: $e');
    }
  }

  /// Backwards-compatible hook for driving dashboard
  static Future<void> onTripCompleted({double? score}) async {
    // Left for direct calls without context; context-aware callers use promptReviewIfEligible
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Themed Rating Bottom Sheet
// ─────────────────────────────────────────────────────────────────────────────

class _AppRatingBottomSheet extends StatefulWidget {
  final double? tripScore;

  const _AppRatingBottomSheet({this.tripScore});

  @override
  State<_AppRatingBottomSheet> createState() => _AppRatingBottomSheetState();
}

class _AppRatingBottomSheetState extends State<_AppRatingBottomSheet>
    with SingleTickerProviderStateMixin {
  int _selectedRating = 5; // Default to 5 stars
  bool _submittedFeedback = false;
  String? _feedbackCategory;
  final TextEditingController _feedbackController = TextEditingController();
  late final AnimationController _animController;

  static const _feedbackTags = [
    'GPS Accuracy',
    'Driving Score',
    'Battery Usage',
    'App Design',
    'Speed Limits',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    _feedbackController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final isGreatScore = (widget.tripScore != null && widget.tripScore! >= 85);

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
      decoration: BoxDecoration(
        color: _kBgDark,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _kBorderDark, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.7),
            blurRadius: 40,
            spreadRadius: 10,
          ),
          BoxShadow(
            color: (_selectedRating >= 4 ? _kAmber : _kPurple).withValues(
              alpha: 0.12,
            ),
            blurRadius: 30,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 18),

          if (_submittedFeedback)
            _buildThankYouView()
          else if (_selectedRating <= 3)
            _buildConstructiveFeedbackView()
          else
            _buildStandardReviewView(isGreatScore),
        ],
      ),
    );
  }

  // ── Positive / Standard View (4-5 Stars) ───────────────────────────────────
  Widget _buildStandardReviewView(bool isGreatScore) {
    return Column(
      children: [
        // Trophy / Star badge
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _kAmber.withValues(alpha: 0.12),
            border: Border.all(
              color: _kAmber.withValues(alpha: 0.4),
              width: 1.5,
            ),
          ),
          child: Icon(
            isGreatScore ? Icons.emoji_events_rounded : Icons.star_rounded,
            color: _kAmber,
            size: 30,
          ),
        ),
        const SizedBox(height: 14),

        // Title
        Text(
          isGreatScore ? 'INCREDIBLE DRIVE! 🏆' : 'ENJOYING TRIPRANK?',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
          ),
        ),
        const SizedBox(height: 8),

        // Subtitle
        Text(
          isGreatScore
              ? 'You scored ${widget.tripScore!.toInt()}/100! Your 5-star review helps more drivers find TripRank.'
              : 'Your review fuels our AI driving algorithms and keeps updates coming!',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.55),
            fontSize: 13,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 20),

        // Star selector
        _buildStarRow(),
        const SizedBox(height: 24),

        // Primary Button: Rate on Google Play
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton.icon(
            onPressed: () async {
              HapticFeedback.mediumImpact();
              Navigator.pop(context);
              await AppReviewService.openStoreReview();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: _kAmber,
              foregroundColor: Colors.black,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(Icons.star_rounded, size: 20, color: Colors.black),
            label: const Text(
              'RATE ON GOOGLE PLAY',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Dismiss button
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            'MAYBE LATER',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.3),
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.5,
            ),
          ),
        ),
      ],
    );
  }

  // ── Constructive Feedback View (1-3 Stars - Protects Play Store Rating) ────
  Widget _buildConstructiveFeedbackView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Text(
            'HOW CAN WE IMPROVE?',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w900,
              letterSpacing: 2,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            'Help us make your driving experience better',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.5),
              fontSize: 12,
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Star row to allow changing mind
        Center(child: _buildStarRow()),
        const SizedBox(height: 16),

        // Quick feedback chips
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _feedbackTags.map((tag) {
            final isSelected = _feedbackCategory == tag;
            return ChoiceChip(
              label: Text(tag),
              selected: isSelected,
              onSelected: (selected) {
                setState(() => _feedbackCategory = selected ? tag : null);
              },
              backgroundColor: _kCardDark,
              selectedColor: _kPurple.withValues(alpha: 0.3),
              labelStyle: TextStyle(
                color: isSelected ? _kPurple : Colors.white70,
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(color: isSelected ? _kPurple : _kBorderDark),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),

        // Custom note text input
        TextField(
          controller: _feedbackController,
          maxLines: 2,
          style: const TextStyle(color: Colors.white, fontSize: 13),
          decoration: InputDecoration(
            hintText: 'Tell us what went wrong (optional)...',
            hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.3)),
            filled: true,
            fillColor: _kCardDark,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _kBorderDark),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _kBorderDark),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _kPurple),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Submit feedback button
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: () {
              HapticFeedback.lightImpact();
              setState(() => _submittedFeedback = true);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: _kPurple,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'SUBMIT FEEDBACK',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Thank you confirmation view ───────────────────────────────────────────
  Widget _buildThankYouView() {
    return Column(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF2ED8A3).withValues(alpha: 0.15),
          ),
          child: const Icon(
            Icons.check_circle_rounded,
            color: Color(0xFF2ED8A3),
            size: 28,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'THANK YOU!',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Your feedback was received and directly helps our team improve TripRank.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.5),
            fontSize: 12,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 44,
          child: OutlinedButton(
            onPressed: () => Navigator.pop(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white70,
              side: const BorderSide(color: _kBorderDark),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'DONE',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Interactive Star Rating Row ───────────────────────────────────────────
  Widget _buildStarRow() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: _kCardDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kBorderDark),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(5, (index) {
          final starNum = index + 1;
          final isSelected = starNum <= _selectedRating;

          return GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _selectedRating = starNum);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: AnimatedScale(
                scale: isSelected ? 1.15 : 1.0,
                duration: const Duration(milliseconds: 150),
                child: Icon(
                  isSelected ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: isSelected
                      ? (_selectedRating >= 4 ? _kAmber : _kPurple)
                      : Colors.white24,
                  size: 32,
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}
