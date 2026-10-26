import 'package:flutter/material.dart';

/// Keeps purchase options hidden until the account's access is known.
class SubscriptionSetupView extends StatelessWidget {
  final VoidCallback? onRetry;
  final VoidCallback? onClose;
  final String? title;
  final String? subtitle;

  const SubscriptionSetupView({
    super.key,
    this.onRetry,
    this.onClose,
    this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && onClose != null) onClose!();
    },
    child: Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            if (onClose != null)
              Positioned(
                top: 14,
                right: 18,
                child: GestureDetector(
                  onTap: onClose,
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF1C1C1E),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.2),
                      ),
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onRetry == null)
                      const CircularProgressIndicator(color: Colors.white),
                    const SizedBox(height: 24),
                    Text(
                      title ??
                          (onRetry == null
                              ? 'Setting things up for you…'
                              : 'Couldn’t check your subscription'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      subtitle ??
                          (onRetry == null
                              ? 'Checking your account and Pro access.'
                              : 'Check your connection and try again.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white60, fontSize: 14),
                    ),
                    if (onRetry != null) ...[
                      const SizedBox(height: 24),
                      FilledButton(onPressed: onRetry, child: const Text('Try again')),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
