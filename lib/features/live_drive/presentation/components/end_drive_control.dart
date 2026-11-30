import 'package:flutter/material.dart';

import 'live_drive_palette.dart';

/// Control button for starting and ending a drive with accidental stop prevention.
class EndDriveControl extends StatelessWidget {
  final bool isRecording;
  final bool isSaving;
  final VoidCallback onStart;
  final VoidCallback onConfirmEnd;
  final VoidCallback? onDiscard;

  const EndDriveControl({
    super.key,
    required this.isRecording,
    this.isSaving = false,
    required this.onStart,
    required this.onConfirmEnd,
    this.onDiscard,
  });

  void _showEndConfirmation(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) =>
          _FinishDriveSheet(onConfirmEnd: onConfirmEnd, onDiscard: onDiscard),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Show a disabled saving state while the trip is being written to disk
    if (isSaving) {
      return _PillButton(
        color: LiveDrivePalette.danger.withValues(alpha: 0.5),
        foreground: Colors.white,
        icon: const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
          ),
        ),
        label: 'Saving…',
        onPressed: null,
      );
    }
    if (!isRecording) {
      return _PillButton(
        color: Colors.white,
        foreground: Colors.black,
        icon: const Icon(Icons.play_arrow_rounded, size: 26),
        label: 'Start Drive',
        onPressed: onStart,
      );
    }
    // The confirmation sheet guards against an accidental stop.
    return _PillButton(
      color: LiveDrivePalette.danger,
      foreground: Colors.white,
      icon: Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(3.5),
        ),
      ),
      label: 'End Trip',
      onPressed: () => _showEndConfirmation(context),
    );
  }
}

class _PillButton extends StatelessWidget {
  final Color color;
  final Color foreground;
  final Widget icon;
  final String label;
  final VoidCallback? onPressed;

  const _PillButton({
    required this.color,
    required this.foreground,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: foreground,
          shape: const StadiumBorder(),
          elevation: 0,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconTheme.merge(
              data: IconThemeData(color: foreground),
              child: icon,
            ),
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Finish Drive?" confirmation: save, resume, or (optionally) discard.
class _FinishDriveSheet extends StatelessWidget {
  final VoidCallback onConfirmEnd;
  final VoidCallback? onDiscard;

  const _FinishDriveSheet({required this.onConfirmEnd, this.onDiscard});

  @override
  Widget build(BuildContext context) {
    void closeThen(VoidCallback action) {
      Navigator.of(context).pop();
      action();
    }

    return Container(
      decoration: const BoxDecoration(
        color: LiveDrivePalette.sheet,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: LiveDrivePalette.glassBorder)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: LiveDrivePalette.handle,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 22),
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: LiveDrivePalette.card,
                border: Border.all(color: LiveDrivePalette.cardBorder),
              ),
              child: const Icon(
                Icons.flag_rounded,
                color: Colors.white,
                size: 26,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Finish Drive?',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Your trip telemetry, route geometry, and driving score will be saved.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                height: 1.4,
                color: LiveDrivePalette.label,
              ),
            ),
            const SizedBox(height: 26),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton(
                onPressed: () => closeThen(onConfirmEnd),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  shape: const StadiumBorder(),
                ),
                child: const Text(
                  'End & Save Drive',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  backgroundColor: LiveDrivePalette.card,
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: LiveDrivePalette.cardBorder),
                  shape: const StadiumBorder(),
                ),
                child: const Text(
                  'Resume Drive',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            if (onDiscard != null) ...[
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => closeThen(onDiscard!),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFFF4D5A),
                ),
                child: const Text(
                  'Discard Trip',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
