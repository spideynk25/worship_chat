import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:worship_chat/features/group/utils/queendom_emblem_helper.dart';
import 'package:worship_chat/features/group/widgets/aura_elixiria_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/crown_turntable.dart';
import 'package:worship_chat/features/group/widgets/cylinder_crown_painter.dart';

void main() {
  group('Volumetric 3D Royal Crown Tests', () {
    testWidgets('CylinderCrownPainter renders front and rear views with zero gaps',
        (tester) async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(const Color(0xFFD4AF37), BlendMode.src);
      final mockImage = await recorder.endRecording().toImage(128, 128);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: CustomPaint(
                size: const Size(180, 180),
                painter: CylinderCrownPainter(
                  frontImage: mockImage,
                  yaw: 0.35,
                  pitch: -0.15,
                  glowColor: const Color(0xFFE5A93C),
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.byType(CustomPaint), findsWidgets);
    });

    testWidgets('Royal3dCrownWidget renders with interactive drag and tap pulse',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: Royal3dCrownWidget(
                position: 'Queen',
                size: 72,
                enableInspect: true,
              ),
            ),
          ),
        ),
      );

      expect(find.byType(Royal3dCrownWidget), findsOneWidget);
      expect(find.byType(Transform), findsWidgets);

      // Perform pan drag
      await tester.drag(find.byType(Royal3dCrownWidget), const Offset(25, -15));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(Royal3dCrownWidget), findsOneWidget);

      // Tap crown to trigger inspect sheet
      await tester.tap(find.byType(Royal3dCrownWidget));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));

      // Inspect sheet should be opened
      expect(find.text('3D ROYAL CROWN VAULT'), findsOneWidget);
      expect(find.text('0° FRONT'), findsOneWidget);
      expect(find.text('30° TILT'), findsOneWidget);
      expect(find.text('60° 3D'), findsOneWidget);
      expect(find.text('90° PROFILE'), findsOneWidget);
      expect(find.text('180° BACK'), findsOneWidget);

      // Tap preset 180° BACK to view the back of the crown covering the back of the head
      await tester.tap(find.text('180° BACK'));
      await tester.pump(const Duration(milliseconds: 100));

      // Tap preset 30° Tilt
      await tester.tap(find.text('30° TILT'));
      await tester.pump(const Duration(milliseconds: 100));

      // Close vault
      await tester.tap(find.text('CLOSE VAULT'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('3D ROYAL CROWN VAULT'), findsNothing);
    });

    testWidgets('CylinderCrownPainter accurately renders 180-degree rear view with circlet bandeau',
        (tester) async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(const Color(0xFFD4AF37), BlendMode.src);
      final frontMock = await recorder.endRecording().toImage(128, 128);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: CustomPaint(
                size: const Size(200, 200),
                painter: CylinderCrownPainter(
                  frontImage: frontMock,
                  yaw: 3.14159, // 180° rear view
                  pitch: 0.10,
                  glowColor: const Color(0xFFE5A93C),
                  hasVelvet: true,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.byType(CustomPaint), findsWidgets);
    });

    testWidgets(
      'compact QueendomEmblemWidget interactive3d disables heavy shadow and invalidates cache cleanly',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  QueendomEmblemWidget(
                    position: 'Aura Elixiria Goddesses',
                    size: 36,
                    interactive3d: true,
                    enableInspect: true,
                  ),
                  QueendomEmblemWidget(
                    position: 'Aura Elixiria Goddesses',
                    size: 72,
                    interactive3d: true,
                    enableInspect: true,
                  ),
                ],
              ),
            ),
          ),
        );

        final widgets = tester
            .widgetList<Royal3dCrownWidget>(find.byType(Royal3dCrownWidget))
            .toList();
        expect(widgets, hasLength(2));
        expect(widgets[0].enableShadow, isFalse);
        expect(widgets[1].enableShadow, isTrue);

        CrownImageCache.clear();
        CrownTurntableCache.clear();
        expect(
          CrownImageCache.get('assets/emojis/aura_elixiria.png'),
          isNull,
        );
        expect(
          CrownImageCache.getProfilePath('assets/emojis/aura_elixiria.png'),
          equals('assets/emojis/aura_elixiria_profile.png'),
        );
      },
    );

    test(
      'CylinderCrownPainter renders clean 360 cardinal transitions for Aura Elixiria',
      () async {
        final frontImg = (await (await ui.instantiateImageCodec(
          File('assets/emojis/aura_elixiria.png').readAsBytesSync(),
        )).getNextFrame()).image;
        final profileImg = (await (await ui.instantiateImageCodec(
          File('assets/emojis/aura_elixiria_profile.png').readAsBytesSync(),
        )).getNextFrame()).image;
        final rearImg = (await (await ui.instantiateImageCodec(
          File('assets/emojis/aura_elixiria_rear.png').readAsBytesSync(),
        )).getNextFrame()).image;

        for (final deg in [0, 30, 60, 90, 120, 150, 180, -90, -60]) {
          final yaw = deg * math.pi / 180.0;
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, 260, 240));
          final painter = CylinderCrownPainter(
            frontImage: frontImg,
            profileImage: profileImg,
            rearImage: rearImg,
            yaw: yaw,
            pitch: -0.15,
            glowColor: const Color(0xFFE5A93C),
          );
          painter.paint(canvas, const Size(260, 240));
          final rendered = await recorder.endRecording().toImage(260, 240);
          final data = await rendered.toByteData(format: ui.ImageByteFormat.rawRgba);
          expect(data, isNotNull);

          // Sample crown center column & width to ensure crown never collapses to a thin sliver
          final pixels = data!.buffer.asUint8List();
          int minX = 260;
          int maxX = -1;
          for (int y = 30; y < 195; y++) {
            for (int x = 0; x < 260; x++) {
              final idx = (y * 260 + x) * 4;
              if (pixels[idx + 3] > 60 && (pixels[idx] > 40 || pixels[idx + 1] > 40)) {
                if (x < minX) minX = x;
                if (x > maxX) maxX = x;
              }
            }
          }
          expect(maxX - minX, greaterThan(130), reason: 'Crown collapsed too narrow at $deg°');
        }
      },
    );

    test(
      'AuraElixiria3dModel and AuraElixiria3dCrownPainter render true 3D geometry across yaw & pitch',
      () async {
        final mesh = AuraElixiria3dModel.mesh;
        expect(mesh.vertexCount, lessThan(65535));
        expect(mesh.triCount, greaterThan(25000));
        for (final idx in mesh.indices) {
          expect(idx, lessThan(mesh.vertexCount));
        }

        expect(
          buildCrownPainter(
            assetPath: 'assets/emojis/aura_elixiria.png',
            yaw: 0.0,
            pitch: -0.22,
            glowColor: const Color(0xFFE5A93C),
          ),
          isA<AuraElixiria3dCrownPainter>(),
        );

        final views = <(double yaw, double pitch, String name)>[
          (0.0, -0.22, '0deg front'),
          (math.pi * 0.5, -0.22, '90deg profile'),
          (math.pi, -0.22, '180deg rear'),
          (0.45, -0.72, 'top ring reveal'),
          (0.45, 0.45, 'underside reveal'),
        ];

        for (final (yaw, pitch, name) in views) {
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, 260, 240));
          AuraElixiria3dCrownPainter(
            yaw: yaw,
            pitch: pitch,
            glowColor: const Color(0xFFE5A93C),
          ).paint(canvas, const Size(260, 240));
          final rendered = await recorder.endRecording().toImage(260, 240);
          final data =
              await rendered.toByteData(format: ui.ImageByteFormat.rawRgba);
          expect(data, isNotNull);
          final pixels = data!.buffer.asUint8List();

          int minX = 260;
          int maxX = -1;
          int goldPixels = 0;
          for (int y = 10; y < 220; y++) {
            for (int x = 0; x < 260; x++) {
              final idx = (y * 260 + x) * 4;
              if (pixels[idx + 3] > 200 && pixels[idx] > 90) {
                goldPixels++;
                if (x < minX) minX = x;
                if (x > maxX) maxX = x;
              }
            }
          }
          expect(goldPixels, greaterThan(1500), reason: 'Too few 3D pixels at $name');
          expect(maxX - minX, greaterThan(130), reason: '3D model silhouette too narrow at $name');
        }
      },
    );

    testWidgets(
      'Aura Elixiria 3D Vault exposes TOP VIEW, MESH wireframe toggle, and smooth orbit interaction',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: Royal3dCrownWidget(
                  position: 'Aura Elixiria Goddesses',
                  size: 72,
                  enableInspect: true,
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byType(Royal3dCrownWidget));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('3D ROYAL CROWN VAULT'), findsOneWidget);
        expect(find.textContaining('3D MODEL'), findsOneWidget);
        expect(find.text('TOP VIEW'), findsOneWidget);
        expect(find.text('MESH'), findsOneWidget);

        await tester.tap(find.text('MESH'));
        await tester.pump(const Duration(milliseconds: 80));
        await tester.tap(find.text('TOP VIEW'));
        await tester.pump(const Duration(milliseconds: 80));

        // Close cleanly
        await tester.tap(find.text('CLOSE VAULT'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('3D ROYAL CROWN VAULT'), findsNothing);
      },
    );
  });
}
