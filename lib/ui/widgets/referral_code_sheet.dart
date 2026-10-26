import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/services/backend/trusted_backend.dart';

/// Shared creator-referral-code entry sheet. Shown from Settings and from
/// the paywall ("Have a code?" footer link) — same widget, same behavior,
/// so applying a code works identically no matter where someone starts.
class ReferralCodeSheet extends ConsumerStatefulWidget {
  /// Called once a code is successfully applied, so a caller showing live
  /// pricing (the paywall) can refresh and reflect the discount.
  final VoidCallback? onApplied;

  const ReferralCodeSheet({super.key, this.onApplied});

  /// Opens this sheet with the app's standard bottom-sheet styling.
  static Future<void> show(BuildContext context, {VoidCallback? onApplied}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF111111),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
      ),
      builder: (ctx) => ReferralCodeSheet(onApplied: onApplied),
    );
  }

  @override
  ConsumerState<ReferralCodeSheet> createState() => _ReferralCodeSheetState();
}

class _ReferralCodeSheetState extends ConsumerState<ReferralCodeSheet> {
  final _controller = TextEditingController();
  bool _isLoading = true;
  bool _isApplying = false;
  String? _appliedCode;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadExistingReferral();
  }

  Future<void> _loadExistingReferral() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }
    try {
      final doc = await FirebaseFirestore.instance
          .doc('user_referrals/$uid')
          .get();
      if (!mounted) return;
      setState(() {
        _appliedCode = doc.data()?['creatorId'] as String?;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleApply() async {
    final code = _controller.text.trim();
    if (code.isEmpty || _isApplying) return;
    setState(() {
      _isApplying = true;
      _error = null;
    });
    try {
      await ref.read(premiumServiceProvider.notifier).applyCreatorCode(code);
      if (!mounted) return;
      setState(() {
        _appliedCode = code.toUpperCase();
        _isApplying = false;
      });
      widget.onApplied?.call();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isApplying = false;
        _error = userFriendlyErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'REFERRAL CODE',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w900,
              letterSpacing: 3,
              color: Colors.white.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: 16),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white38,
                ),
              ),
            )
          else if (_appliedCode != null) ...[
            Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: Color(0xFF4ADE80),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Code $_appliedCode is applied to your account.',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'A referral code can only be applied once.',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.4),
              ),
            ),
          ] else ...[
            TextField(
              controller: _controller,
              maxLength: 15,
              autofocus: true,
              enabled: !_isApplying,
              textCapitalization: TextCapitalization.characters,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                letterSpacing: 1,
              ),
              decoration: InputDecoration(
                hintText: 'Enter creator code',
                hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.2)),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.05),
                border: const OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide.none,
                ),
                counterStyle: TextStyle(
                  color: Colors.white.withValues(alpha: 0.3),
                ),
              ),
              onSubmitted: (_) => _handleApply(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(
                    Icons.cancel_rounded,
                    size: 14,
                    color: Color(0xFFFF4757),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFFF4757),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: MaterialButton(
                color: Colors.white,
                disabledColor: Colors.white38,
                elevation: 0,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.zero,
                ),
                onPressed: _isApplying ? null : _handleApply,
                child: _isApplying
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.black,
                        ),
                      )
                    : const Text(
                        'APPLY',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2,
                          color: Colors.black,
                        ),
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
