import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

/// Permission request screen shown after onboarding pages.
class PermissionScreen extends StatefulWidget {
  final VoidCallback onComplete;

  const PermissionScreen({super.key, required this.onComplete});

  @override
  State<PermissionScreen> createState() => _PermissionScreenState();
}

class _PermissionScreenState extends State<PermissionScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeIn;

  bool _locationGranted = false;
  bool _notificationGranted = false;
  bool _requesting = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..forward();
    _fadeIn = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _checkExisting();
  }

  Future<void> _checkExisting() async {
    final locStatus = await Permission.location.status;
    final notifStatus = await Permission.notification.status;
    if (mounted) {
      setState(() {
        _locationGranted = locStatus.isGranted;
        _notificationGranted = notifStatus.isGranted;
      });
    }
  }

  Future<void> _requestLocation() async {
    setState(() => _requesting = true);
    final status = await Permission.locationWhenInUse.request();
    if (status.isGranted) {
      await Geolocator.isLocationServiceEnabled();
    }
    if (mounted) {
      setState(() {
        _locationGranted = status.isGranted;
        _requesting = false;
      });
    }
  }

  Future<void> _requestNotification() async {
    setState(() => _requesting = true);
    final status = await Permission.notification.request();
    if (mounted) {
      setState(() {
        _notificationGranted = status.isGranted;
        _requesting = false;
      });
    }
  }

  // Location is required; motion and notifications are optional
  bool get _allGranted => _locationGranted;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeIn,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          children: [
            const SizedBox(height: 24),

            // Icon
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF111111),
                border: Border.all(color: const Color(0xFF222222)),
              ),
              child: const Icon(
                Icons.shield_rounded,
                color: Colors.white,
                size: 24,
              ),
            ),
            const SizedBox(height: 20),

            // Title
            const Text(
              'PERMISSIONS',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                letterSpacing: 4,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'TripPulse needs these to track\nand analyze your driving.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.4),
                height: 1.5,
              ),
            ),
            const SizedBox(height: 32),

            // Permission cards
            _PermissionCard(
              icon: Icons.location_on_rounded,
              title: 'LOCATION',
              description: 'Track route, speed, and distance via GPS.',
              isGranted: _locationGranted,
              onRequest: _requesting ? null : _requestLocation,
              delay: 0,
            ),
            const SizedBox(height: 12),
            _PermissionCard(
              icon: Icons.notifications_active_rounded,
              title: 'NOTIFICATIONS',
              description: 'Trip summaries, achievements, and tips.',
              isGranted: _notificationGranted,
              onRequest: _requesting ? null : _requestNotification,
              delay: 1,
            ),

            const Spacer(),

            // Continue button
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: widget.onComplete,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF161616),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: Color(0xFF2C2C2C)),
                  ),
                ),
                child: Text(
                  _allGranted ? 'CONTINUE' : 'CONTINUE ANYWAY',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'You can change these in Settings anytime.',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
                color: Colors.white.withValues(alpha: 0.25),
              ),
            ),
            const SizedBox(height: 28),
          ],
        ),
      ),
    );
  }
}

/// Permission card in Tesla theme.
class _PermissionCard extends StatefulWidget {
  final IconData icon;
  final String title;
  final String description;
  final bool isGranted;
  final VoidCallback? onRequest;
  final int delay;

  const _PermissionCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.isGranted,
    required this.onRequest,
    required this.delay,
  });

  @override
  State<_PermissionCard> createState() => _PermissionCardState();
}

class _PermissionCardState extends State<_PermissionCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slideController;
  late final Animation<Offset> _slideAnim;
  late final Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _slideController, curve: Curves.easeOutCubic),
        );
    _fadeAnim = Tween<double>(
      begin: 0,
      end: 1,
    ).animate(CurvedAnimation(parent: _slideController, curve: Curves.easeOut));

    Future.delayed(Duration(milliseconds: 200 + widget.delay * 120), () {
      if (mounted) _slideController.forward();
    });
  }

  @override
  void dispose() {
    _slideController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _slideAnim,
      child: FadeTransition(
        opacity: _fadeAnim,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF111111),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: widget.isGranted
                  ? const Color(0xFF4ADE80).withValues(alpha: 0.3)
                  : const Color(0xFF222222),
            ),
          ),
          child: Row(
            children: [
              // Icon
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.isGranted
                      ? const Color(0xFF4ADE80).withValues(alpha: 0.12)
                      : const Color(0xFF1A1A1A),
                ),
                child: Icon(
                  widget.isGranted ? Icons.check_rounded : widget.icon,
                  color: widget.isGranted
                      ? const Color(0xFF4ADE80)
                      : Colors.white54,
                  size: 20,
                ),
              ),
              const SizedBox(width: 14),
              // Text
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      widget.description,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.35),
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // Action
              if (widget.isGranted)
                const Text(
                  'GRANTED',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.5,
                    color: Color(0xFF4ADE80),
                  ),
                )
              else
                GestureDetector(
                  onTap: widget.onRequest,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1C1C1E),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF333333)),
                    ),
                    child: const Text(
                      'ALLOW',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.5,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
