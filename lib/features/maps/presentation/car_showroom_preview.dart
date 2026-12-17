import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:trip_pulse_ai/features/maps/domain/car_marker_catalog.dart';
import 'package:trip_pulse_ai/features/maps/presentation/automotive_location_puck.dart';

/// Clean, minimal dark studio showroom card displaying the active car marker.
///
/// On iOS devices, when [option.has3dModel] is true, renders a live interactive
/// 360-degree auto-rotating 3D `.glb` turntable over a seamless PNG fallback.
class CarShowroomPreview extends StatefulWidget {
  final CarMarkerOption option;
  final double height;

  const CarShowroomPreview({
    super.key,
    required this.option,
    this.height = 172,
  });

  @override
  State<CarShowroomPreview> createState() => _CarShowroomPreviewState();
}

class _CarShowroomPreviewState extends State<CarShowroomPreview>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turntableController;
  MethodChannel? _channel;
  bool _nativeReady = false;
  bool _nativeFailed = false;
  double _dragYawOffset = 0.0;

  bool get _isFlutterTest {
    try {
      return !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  bool get _supportsNative3dShowroom {
    if (kIsWeb) return false;
    final isMobile =
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android;
    if (!isMobile) return false;
    return !_isFlutterTest;
  }

  @override
  void initState() {
    super.initState();
    _turntableController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 7),
    );
    if (!_isFlutterTest) {
      _turntableController.repeat();
    }
  }

  @override
  void didUpdateWidget(CarShowroomPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.option.modelAssetPath != widget.option.modelAssetPath) {
      final nextModel = widget.option.modelAssetPath;
      if (nextModel != null && _channel != null && !_nativeFailed) {
        _channel!.invokeMethod<void>('setModel', {'assetPath': nextModel});
      }
      if (nextModel == null && _nativeReady) {
        setState(() => _nativeReady = false);
      }
    }
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    _turntableController.dispose();
    super.dispose();
  }

  void _onPlatformViewCreated(int viewId) {
    final channel = MethodChannel('triprank/car_showroom_3d_$viewId');
    _channel = channel;
    channel.setMethodCallHandler((call) async {
      if (!mounted) return;
      if (call.method == 'onReady') {
        setState(() {
          _nativeReady = true;
          _nativeFailed = false;
        });
      } else if (call.method == 'onError') {
        setState(() {
          _nativeFailed = true;
          _nativeReady = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final option = widget.option;
    final useNative3d =
        _supportsNative3dShowroom && option.has3dModel && !_nativeFailed;

    return Container(
      width: double.infinity,
      height: widget.height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF15171D), Color(0xFF0C0D11)],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Subtle matte studio floor ellipse (no color glow)
          Positioned(
            bottom: 34,
            child: Container(
              width: 150,
              height: 22,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: RadialGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.06),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          // Fallback / preload smooth studio motion preview
          Positioned.fill(
            bottom: 24,
            child: GestureDetector(
              onHorizontalDragUpdate: (details) {
                if (!useNative3d || !_nativeReady) {
                  setState(() {
                    _dragYawOffset += details.delta.dx * 0.012;
                  });
                }
              },
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 220),
                opacity: (useNative3d && _nativeReady) ? 0.0 : 1.0,
                child: AnimatedBuilder(
                  animation: _turntableController,
                  builder: (context, child) {
                    final angle =
                        (_turntableController.value * 2 * math.pi) +
                        _dragYawOffset;
                    final bob = math.sin(angle) * 2.5;
                    final yaw = math.sin(angle) * 0.24;
                    return Transform.translate(
                      offset: Offset(0, bob),
                      child: Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0014)
                          ..rotateY(yaw),
                        child: child,
                      ),
                    );
                  },
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 20,
                      ),
                      child: option.isDefault
                          ? const AutomotiveLocationPuck(size: 62)
                          : Image.asset(
                              option.assetPath!,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.directions_car_filled_rounded,
                                color: Colors.white70,
                                size: 48,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Live interactive 360° 3D .glb showroom on iOS and Android
          if (useNative3d)
            Positioned.fill(
              bottom: 22,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 240),
                opacity: _nativeReady ? 1.0 : 0.01,
                child: defaultTargetPlatform == TargetPlatform.android
                    ? AndroidView(
                        viewType: 'triprank/car_showroom_3d',
                        creationParams: <String, dynamic>{
                          'assetPath': option.modelAssetPath,
                        },
                        creationParamsCodec: const StandardMessageCodec(),
                        gestureRecognizers:
                            <Factory<OneSequenceGestureRecognizer>>{
                              Factory<OneSequenceGestureRecognizer>(
                                () => EagerGestureRecognizer(),
                              ),
                            },
                        onPlatformViewCreated: _onPlatformViewCreated,
                      )
                    : UiKitView(
                        viewType: 'triprank/car_showroom_3d',
                        creationParams: <String, dynamic>{
                          'assetPath': option.modelAssetPath,
                        },
                        creationParamsCodec: const StandardMessageCodec(),
                        gestureRecognizers:
                            <Factory<OneSequenceGestureRecognizer>>{
                              Factory<OneSequenceGestureRecognizer>(
                                () => EagerGestureRecognizer(),
                              ),
                            },
                        onPlatformViewCreated: _onPlatformViewCreated,
                      ),
              ),
            ),

          // Minimal car name + subtle 360° hint
          Positioned(
            left: 16,
            right: 16,
            bottom: 12,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    option.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.88),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.1,
                    ),
                  ),
                ),
                if (option.has3dModel) ...[
                  const SizedBox(width: 6),
                  Icon(
                    Icons.threesixty_rounded,
                    size: 15,
                    color: Colors.white.withValues(alpha: 0.38),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
