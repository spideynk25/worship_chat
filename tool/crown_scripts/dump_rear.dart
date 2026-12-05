import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:worship_chat/features/group/widgets/cylinder_crown_painter.dart';

void main() {
  test('dump rear image', () async {
    final bytes = File('assets/emojis/queen.png').readAsBytesSync();
    final codec = await ui.instantiateImageCodec(bytes);
    final frontImage = (await codec.getNextFrame()).image;

    const size = Size(260, 240);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawColor(const Color(0xFF0F0E17), BlendMode.src);

    final painter = CylinderCrownPainter(
      frontImage: frontImage,
      yaw: math.pi,
      pitch: -0.15,
      glowColor: const Color(0xFFE5A93C),
    );
    painter.paint(canvas, size);

    final picture = recorder.endRecording();
    final img = await picture.toImage(size.width.toInt(), size.height.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    final buffer = byteData!.buffer.asUint8List();
    File('/Users/nandhakumar/.gemini/antigravity/brain/9d8e4d9b-b461-4a7b-96a6-6e732447b51f/rear_crown_generated.png')
        .writeAsBytesSync(buffer);
    // ignore: avoid_print
    print('Saved rear image');
  });
}
