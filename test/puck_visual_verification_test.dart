import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/features/maps/presentation/map_puck_image_generator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Generate Wheelz-style puck dot, cone, and composite PNG bytes', () async {
    MapPuckImageGenerator.clearCache();

    final dotBytes = await MapPuckImageGenerator.generateWheelzStyleDotBytes();
    expect(dotBytes, isNotNull);
    expect(dotBytes.length, greaterThan(200));
    // Verify PNG signature (0x89 0x50 0x4E 0x47)
    expect(dotBytes.sublist(0, 4), equals([0x89, 0x50, 0x4E, 0x47]));

    final coneBytes = await MapPuckImageGenerator.generateWheelzStyleConeBytes();
    expect(coneBytes, isNotNull);
    expect(coneBytes.length, greaterThan(200));
    expect(coneBytes.sublist(0, 4), equals([0x89, 0x50, 0x4E, 0x47]));

    final compositeBytes = await MapPuckImageGenerator.generateWheelzCompositePuckBytes();
    expect(compositeBytes, isNotNull);
    expect(compositeBytes.length, greaterThan(200));
    expect(compositeBytes.sublist(0, 4), equals([0x89, 0x50, 0x4E, 0x47]));

    // Write to scratch directory for visual inspection
    final scratchDir = Directory('/Users/ahmadmuaaz/.gemini/antigravity-ide/brain/0e80c4a8-76b5-4b14-bbd6-c2225c50e3d8/scratch');
    if (!scratchDir.existsSync()) {
      scratchDir.createSync(recursive: true);
    }
    File('${scratchDir.path}/generated_wheelz_dot.png').writeAsBytesSync(dotBytes);
    File('${scratchDir.path}/generated_wheelz_cone.png').writeAsBytesSync(coneBytes);
    File('${scratchDir.path}/generated_wheelz_composite.png').writeAsBytesSync(compositeBytes);

    // Also render on dark automotive map background (#151821)
    final darkRecorder = ui.PictureRecorder();
    final darkCanvas = Canvas(darkRecorder, const Rect.fromLTWH(0, 0, 256, 256));
    darkCanvas.drawRect(
      const Rect.fromLTWH(0, 0, 256, 256),
      Paint()..color = const Color(0xFF151821),
    );
    final compCodec = await ui.instantiateImageCodec(compositeBytes);
    final compFrame = await compCodec.getNextFrame();
    darkCanvas.drawImage(compFrame.image, Offset.zero, Paint());
    final darkImg = await darkRecorder.endRecording().toImage(256, 256);
    final darkByteData = await darkImg.toByteData(format: ui.ImageByteFormat.png);
    File('${scratchDir.path}/generated_wheelz_on_dark_map.png')
        .writeAsBytesSync(darkByteData!.buffer.asUint8List());
  });
}
