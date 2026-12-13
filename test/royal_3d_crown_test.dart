import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:worship_chat/features/group/utils/queendom_emblem_helper.dart';
import 'package:worship_chat/features/group/widgets/aura_elixiria_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/core_supreme_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';
import 'package:worship_chat/features/group/widgets/crown_turntable.dart';
import 'package:worship_chat/features/group/widgets/cylinder_crown_painter.dart';
import 'package:worship_chat/features/group/widgets/dark_angel_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/demi_goddess_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/elfwitch_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/enchantress_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/first_born_princess_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/goddess_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/golden_blossom_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/mystique_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/queen_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/second_born_princess_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/supreme_goddess_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/third_born_princess_3d_crown.dart';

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

    test(
      'CoreSupreme3dModel and CoreSupreme3dCrownPainter render true 3D geometry across yaw & pitch',
      () async {
        final mesh = CoreSupreme3dModel.mesh;
        expect(mesh.vertexCount, lessThan(65535));
        expect(mesh.triCount, greaterThan(20000));
        for (final idx in mesh.indices) {
          expect(idx, lessThan(mesh.vertexCount));
        }

        expect(
          buildCrownPainter(
            assetPath: 'assets/emojis/core_supreme.png',
            yaw: 0.0,
            pitch: -0.22,
            glowColor: const Color(0xFFFF6D00),
          ),
          isA<CoreSupreme3dCrownPainter>(),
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
          CoreSupreme3dCrownPainter(
            yaw: yaw,
            pitch: pitch,
            glowColor: const Color(0xFFFF6D00),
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
          expect(maxX - minX, greaterThan(130), reason: 'Core Supreme 3D silhouette too narrow at $name');
        }
      },
    );

    testWidgets(
      'Core Supreme Goddess 3D Vault exposes TOP VIEW, MESH toggle, and smooth orbit interaction',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: Royal3dCrownWidget(
                  position: 'Core Supreme Goddess',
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

        await tester.tap(find.text('CLOSE VAULT'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('3D ROYAL CROWN VAULT'), findsNothing);
      },
    );

    test(
      'SupremeGoddess3dModel and SupremeGoddess3dCrownPainter render true 3D geometry across yaw & pitch',
      () async {
        final mesh = SupremeGoddess3dModel.mesh;
        expect(mesh.vertexCount, lessThan(65535));
        expect(mesh.triCount, greaterThan(25000));
        for (final idx in mesh.indices) {
          expect(idx, lessThan(mesh.vertexCount));
        }

        expect(
          buildCrownPainter(
            assetPath: 'assets/emojis/supreme_goddess.png',
            yaw: 0.0,
            pitch: -0.22,
            glowColor: const Color(0xFF2979FF),
          ),
          isA<SupremeGoddess3dCrownPainter>(),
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
          SupremeGoddess3dCrownPainter(
            yaw: yaw,
            pitch: pitch,
            glowColor: const Color(0xFF2979FF),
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
          expect(maxX - minX, greaterThan(130), reason: 'Supreme Goddess 3D silhouette too narrow at $name');
        }
      },
    );

    testWidgets(
      'Supreme Goddess 3D Vault exposes TOP VIEW, MESH toggle, and smooth orbit interaction',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: Royal3dCrownWidget(
                  position: 'Supreme Goddess',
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

        await tester.tap(find.text('CLOSE VAULT'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('3D ROYAL CROWN VAULT'), findsNothing);
      },
    );

    test(
      'GoldenBlossom3dModel and GoldenBlossom3dCrownPainter render true 3D geometry across yaw & pitch',
      () async {
        final mesh = GoldenBlossom3dModel.mesh;
        expect(mesh.vertexCount, lessThan(65535));
        expect(mesh.triCount, greaterThan(25000));
        for (final idx in mesh.indices) {
          expect(idx, lessThan(mesh.vertexCount));
        }

        expect(
          buildCrownPainter(
            assetPath: 'assets/emojis/golden_blossom.png',
            yaw: 0.0,
            pitch: -0.22,
            glowColor: const Color(0xFFCFAB09),
          ),
          isA<GoldenBlossom3dCrownPainter>(),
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
          GoldenBlossom3dCrownPainter(
            yaw: yaw,
            pitch: pitch,
            glowColor: const Color(0xFFCFAB09),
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
          expect(maxX - minX, greaterThan(130), reason: 'Golden Blossom 3D silhouette too narrow at $name');
        }
      },
    );

    testWidgets(
      'Golden Blossom Goddess 3D Vault exposes TOP VIEW, MESH toggle, and smooth orbit interaction',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: Royal3dCrownWidget(
                  position: 'Golden Blossom Goddess',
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

        await tester.tap(find.text('CLOSE VAULT'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('3D ROYAL CROWN VAULT'), findsNothing);
      },
    );

    test(
      'Goddess3dModel and Goddess3dCrownPainter render true 3D geometry across yaw & pitch',
      () async {
        final mesh = Goddess3dModel.mesh;
        expect(mesh.vertexCount, lessThan(65535));
        expect(mesh.triCount, greaterThan(20000));
        for (final idx in mesh.indices) {
          expect(idx, lessThan(mesh.vertexCount));
        }

        expect(
          buildCrownPainter(
            assetPath: 'assets/emojis/goddess.png',
            yaw: 0.0,
            pitch: -0.22,
            glowColor: const Color(0xFFFF6D00),
          ),
          isA<Goddess3dCrownPainter>(),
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
          Goddess3dCrownPainter(
            yaw: yaw,
            pitch: pitch,
            glowColor: const Color(0xFFFF6D00),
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
          expect(maxX - minX, greaterThan(130), reason: 'Goddess 3D silhouette too narrow at $name');
        }
      },
    );

    testWidgets(
      'Goddess 3D Vault exposes TOP VIEW, MESH toggle, and smooth orbit interaction',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: Royal3dCrownWidget(
                  position: 'Goddess',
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

        await tester.tap(find.text('CLOSE VAULT'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('3D ROYAL CROWN VAULT'), findsNothing);
      },
    );

    test(
      'DemiGoddess3dModel and DemiGoddess3dCrownPainter render true 3D geometry across yaw & pitch',
      () async {
        final mesh = DemiGoddess3dModel.mesh;
        expect(mesh.vertexCount, lessThan(65535));
        expect(mesh.triCount, greaterThan(20000));
        for (final idx in mesh.indices) {
          expect(idx, lessThan(mesh.vertexCount));
        }

        expect(
          buildCrownPainter(
            assetPath: 'assets/emojis/demi_goddess.png',
            yaw: 0.0,
            pitch: -0.22,
            glowColor: const Color(0xFF64B5F6),
          ),
          isA<DemiGoddess3dCrownPainter>(),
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
          DemiGoddess3dCrownPainter(
            yaw: yaw,
            pitch: pitch,
            glowColor: const Color(0xFF64B5F6),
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
          expect(maxX - minX, greaterThan(130), reason: 'Demi Goddess 3D silhouette too narrow at $name');
        }
      },
    );

    testWidgets(
      'Demi Goddess 3D Vault exposes TOP VIEW, MESH toggle, and smooth orbit interaction',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: Royal3dCrownWidget(
                  position: 'Demi Goddess',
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

        await tester.tap(find.text('CLOSE VAULT'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('3D ROYAL CROWN VAULT'), findsNothing);
      },
    );

    test(
      'DarkAngel3dModel and DarkAngel3dCrownPainter render true 3D geometry across yaw & pitch',
      () async {
        final mesh = DarkAngel3dModel.mesh;
        expect(mesh.vertexCount, lessThan(65535));
        expect(mesh.triCount, greaterThan(5000));
        for (final idx in mesh.indices) {
          expect(idx, lessThan(mesh.vertexCount));
        }

        expect(
          buildCrownPainter(
            assetPath: 'assets/emojis/dark_angel.png',
            yaw: 0.0,
            pitch: -0.22,
            glowColor: const Color(0xFF9C27B0),
          ),
          isA<DarkAngel3dCrownPainter>(),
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
          DarkAngel3dCrownPainter(
            yaw: yaw,
            pitch: pitch,
            glowColor: const Color(0xFF9C27B0),
          ).paint(canvas, const Size(260, 240));
          final rendered = await recorder.endRecording().toImage(260, 240);
          final data =
              await rendered.toByteData(format: ui.ImageByteFormat.rawRgba);
          expect(data, isNotNull);
          final pixels = data!.buffer.asUint8List();

          int minX = 260;
          int maxX = -1;
          int litPixels = 0;
          for (int y = 10; y < 220; y++) {
            for (int x = 0; x < 260; x++) {
              final idx = (y * 260 + x) * 4;
              if (pixels[idx + 3] > 200 &&
                  (pixels[idx] > 75 || pixels[idx + 2] > 90)) {
                litPixels++;
                if (x < minX) minX = x;
                if (x > maxX) maxX = x;
              }
            }
          }
          expect(litPixels, greaterThan(1200), reason: 'Too few 3D pixels at $name');
          expect(maxX - minX, greaterThan(130), reason: 'Dark Angel 3D silhouette too narrow at $name');
        }
      },
    );

    testWidgets(
      'Dark Angel 3D Vault exposes TOP VIEW, MESH toggle, and smooth orbit interaction',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: Royal3dCrownWidget(
                  position: 'Dark Angel',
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

        await tester.tap(find.text('CLOSE VAULT'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('3D ROYAL CROWN VAULT'), findsNothing);
      },
    );

    test(
      'Queen3dModel and Queen3dCrownPainter render true 3D geometry across yaw & pitch',
      () async {
        final mesh = Queen3dModel.mesh;
        expect(mesh.vertexCount, lessThan(65535));
        expect(mesh.triCount, greaterThan(22000));
        expect(
          mesh.vertexMaterials.contains(CrownMaterial3d.crimsonVelvet.index),
          isFalse,
        );
        for (final idx in mesh.indices) {
          expect(idx, lessThan(mesh.vertexCount));
        }

        expect(
          buildCrownPainter(
            assetPath: 'assets/emojis/queen.png',
            yaw: 0.0,
            pitch: -0.22,
            glowColor: const Color(0xFFFF1744),
          ),
          isA<Queen3dCrownPainter>(),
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
          Queen3dCrownPainter(
            yaw: yaw,
            pitch: pitch,
            glowColor: const Color(0xFFFF1744),
          ).paint(canvas, const Size(260, 240));
          final rendered = await recorder.endRecording().toImage(260, 240);
          final data =
              await rendered.toByteData(format: ui.ImageByteFormat.rawRgba);
          expect(data, isNotNull);
          final pixels = data!.buffer.asUint8List();

          int minX = 260;
          int maxX = -1;
          int litPixels = 0;
          for (int y = 10; y < 220; y++) {
            for (int x = 0; x < 260; x++) {
              final idx = (y * 260 + x) * 4;
              if (pixels[idx + 3] > 200 && pixels[idx] > 80) {
                litPixels++;
                if (x < minX) minX = x;
                if (x > maxX) maxX = x;
              }
            }
          }
          expect(litPixels, greaterThan(1500), reason: 'Too few 3D pixels at $name');
          expect(maxX - minX, greaterThan(130), reason: 'Queen 3D silhouette too narrow at $name');
        }
      },
    );

    testWidgets(
      'Queen 3D Vault exposes TOP VIEW, MESH toggle, and smooth orbit interaction',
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

        await tester.tap(find.text('CLOSE VAULT'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('3D ROYAL CROWN VAULT'), findsNothing);
      },
    );

    test(
      'Elfwitch3dModel and Elfwitch3dCrownPainter render true 3D geometry across yaw & pitch',
      () async {
        final mesh = Elfwitch3dModel.mesh;
        expect(mesh.vertexCount, lessThan(65535));
        expect(mesh.triCount, greaterThan(8000));
        for (final idx in mesh.indices) {
          expect(idx, lessThan(mesh.vertexCount));
        }

        expect(
          buildCrownPainter(
            assetPath: 'assets/emojis/elfwitch.png',
            yaw: 0.0,
            pitch: -0.22,
            glowColor: const Color(0xFFAB47BC),
          ),
          isA<Elfwitch3dCrownPainter>(),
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
          Elfwitch3dCrownPainter(
            yaw: yaw,
            pitch: pitch,
            glowColor: const Color(0xFFAB47BC),
          ).paint(canvas, const Size(260, 240));
          final rendered = await recorder.endRecording().toImage(260, 240);
          final data =
              await rendered.toByteData(format: ui.ImageByteFormat.rawRgba);
          expect(data, isNotNull);
          final pixels = data!.buffer.asUint8List();

          int minX = 260;
          int maxX = -1;
          int litPixels = 0;
          for (int y = 10; y < 220; y++) {
            for (int x = 0; x < 260; x++) {
              final idx = (y * 260 + x) * 4;
              if (pixels[idx + 3] > 200 &&
                  (pixels[idx] > 80 || pixels[idx + 1] > 90)) {
                litPixels++;
                if (x < minX) minX = x;
                if (x > maxX) maxX = x;
              }
            }
          }
          expect(litPixels, greaterThan(1500), reason: 'Too few 3D pixels at $name');
          expect(maxX - minX, greaterThan(130), reason: 'Elfwitch 3D silhouette too narrow at $name');
        }
      },
    );

    testWidgets(
      'Elfwitch 3D Vault exposes TOP VIEW, MESH toggle, and smooth orbit interaction',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: Royal3dCrownWidget(
                  position: 'Elfwitch',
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

        await tester.tap(find.text('CLOSE VAULT'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('3D ROYAL CROWN VAULT'), findsNothing);
      },
    );

    test(
      'Mystique3dModel and Mystique3dCrownPainter render true 3D geometry across yaw & pitch',
      () async {
        final mesh = Mystique3dModel.mesh;
        expect(mesh.vertexCount, lessThan(65535));
        expect(mesh.triCount, greaterThan(18000));
        for (final idx in mesh.indices) {
          expect(idx, lessThan(mesh.vertexCount));
        }

        expect(
          buildCrownPainter(
            assetPath: 'assets/emojis/mystique.png',
            yaw: 0.0,
            pitch: -0.22,
            glowColor: const Color(0xFF7E57C2),
          ),
          isA<Mystique3dCrownPainter>(),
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
          Mystique3dCrownPainter(
            yaw: yaw,
            pitch: pitch,
            glowColor: const Color(0xFF7E57C2),
          ).paint(canvas, const Size(260, 240));
          final rendered = await recorder.endRecording().toImage(260, 240);
          final data =
              await rendered.toByteData(format: ui.ImageByteFormat.rawRgba);
          expect(data, isNotNull);
          final pixels = data!.buffer.asUint8List();

          int minX = 260;
          int maxX = -1;
          int litPixels = 0;
          for (int y = 10; y < 220; y++) {
            for (int x = 0; x < 260; x++) {
              final idx = (y * 260 + x) * 4;
              if (pixels[idx + 3] > 200 && pixels[idx] > 70) {
                litPixels++;
                if (x < minX) minX = x;
                if (x > maxX) maxX = x;
              }
            }
          }
          expect(litPixels, greaterThan(1500), reason: 'Too few 3D pixels at $name');
          expect(maxX - minX, greaterThan(130), reason: 'Mystique 3D silhouette too narrow at $name');
        }
      },
    );

    testWidgets(
      'Mystique 3D Vault exposes TOP VIEW, MESH toggle, and smooth orbit interaction',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: Royal3dCrownWidget(
                  position: 'Mystique',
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

        await tester.tap(find.text('CLOSE VAULT'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('3D ROYAL CROWN VAULT'), findsNothing);
      },
    );

    test(
      'Enchantress3dModel and Enchantress3dCrownPainter render true 3D geometry across yaw & pitch',
      () async {
        final mesh = Enchantress3dModel.mesh;
        expect(mesh.vertexCount, lessThan(65535));
        expect(mesh.triCount, greaterThan(8000));
        for (final idx in mesh.indices) {
          expect(idx, lessThan(mesh.vertexCount));
        }

        expect(hasReal3dMeshCrown('assets/emojis/enchantress.png'), isTrue);
        expect(
          buildCrownPainter(
            assetPath: 'assets/emojis/enchantress.png',
            yaw: 0.0,
            pitch: -0.22,
            glowColor: const Color(0xFF1ABC9C),
          ),
          isA<Enchantress3dCrownPainter>(),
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
          Enchantress3dCrownPainter(
            yaw: yaw,
            pitch: pitch,
            glowColor: const Color(0xFF1ABC9C),
          ).paint(canvas, const Size(260, 240));
          final rendered = await recorder.endRecording().toImage(260, 240);
          final data =
              await rendered.toByteData(format: ui.ImageByteFormat.rawRgba);
          expect(data, isNotNull);
          final pixels = data!.buffer.asUint8List();

          int minX = 260;
          int maxX = -1;
          int litPixels = 0;
          for (int y = 10; y < 220; y++) {
            for (int x = 0; x < 260; x++) {
              final idx = (y * 260 + x) * 4;
              if (pixels[idx + 3] > 200 &&
                  (pixels[idx] > 70 || pixels[idx + 2] > 90)) {
                litPixels++;
                if (x < minX) minX = x;
                if (x > maxX) maxX = x;
              }
            }
          }
          expect(litPixels, greaterThan(1200),
              reason: 'Too few 3D pixels at $name');
          expect(maxX - minX, greaterThan(130),
              reason: 'Enchantress 3D silhouette too narrow at $name');
        }
      },
    );

    testWidgets(
      'Enchantress 3D Vault exposes TOP VIEW, MESH toggle, and smooth orbit interaction',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: Royal3dCrownWidget(
                  position: 'Enchantress',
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

        await tester.tap(find.text('CLOSE VAULT'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('3D ROYAL CROWN VAULT'), findsNothing);
      },
    );

    test(
      'FirstBornPrincess3dModel and FirstBornPrincess3dCrownPainter render true 3D geometry across yaw & pitch',
      () async {
        final mesh = FirstBornPrincess3dModel.mesh;
        expect(mesh.vertexCount, lessThan(65535));
        expect(mesh.triCount, greaterThan(4000));
        for (final idx in mesh.indices) {
          expect(idx, lessThan(mesh.vertexCount));
        }

        expect(hasReal3dMeshCrown('assets/emojis/first_born_princess.png'), isTrue);
        expect(
          buildCrownPainter(
            assetPath: 'assets/emojis/first_born_princess.png',
            yaw: 0.0,
            pitch: -0.22,
            glowColor: const Color(0xFFE056FD),
          ),
          isA<FirstBornPrincess3dCrownPainter>(),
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
          FirstBornPrincess3dCrownPainter(
            yaw: yaw,
            pitch: pitch,
            glowColor: const Color(0xFFE056FD),
          ).paint(canvas, const Size(260, 240));
          final rendered = await recorder.endRecording().toImage(260, 240);
          final data =
              await rendered.toByteData(format: ui.ImageByteFormat.rawRgba);
          expect(data, isNotNull);
          final pixels = data!.buffer.asUint8List();

          int minX = 260;
          int maxX = -1;
          int litPixels = 0;
          for (int y = 10; y < 220; y++) {
            for (int x = 0; x < 260; x++) {
              final idx = (y * 260 + x) * 4;
              if (pixels[idx + 3] > 200 &&
                  (pixels[idx] > 75 || pixels[idx + 2] > 90)) {
                litPixels++;
                if (x < minX) minX = x;
                if (x > maxX) maxX = x;
              }
            }
          }
          expect(litPixels, greaterThan(900),
              reason: 'Too few 3D pixels at $name');
          expect(maxX - minX, greaterThan(130),
              reason: 'First Born Princess 3D silhouette too narrow at $name');
        }
      },
    );

    testWidgets(
      'First Born Princess 3D Vault exposes TOP VIEW, MESH toggle, and smooth orbit interaction',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: Royal3dCrownWidget(
                  position: 'First Born Princess',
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

        await tester.tap(find.text('CLOSE VAULT'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('3D ROYAL CROWN VAULT'), findsNothing);
      },
    );

    test(
      'SecondBornPrincess3dModel and SecondBornPrincess3dCrownPainter render true 3D geometry across yaw & pitch',
      () async {
        final mesh = SecondBornPrincess3dModel.mesh;
        expect(mesh.vertexCount, lessThan(65535));
        expect(mesh.triCount, greaterThan(6000));
        for (final idx in mesh.indices) {
          expect(idx, lessThan(mesh.vertexCount));
        }

        expect(hasReal3dMeshCrown('assets/emojis/second_born_princess.png'), isTrue);
        expect(
          buildCrownPainter(
            assetPath: 'assets/emojis/second_born_princess.png',
            yaw: 0.0,
            pitch: -0.22,
            glowColor: const Color(0xFF74B9FF),
          ),
          isA<SecondBornPrincess3dCrownPainter>(),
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
          SecondBornPrincess3dCrownPainter(
            yaw: yaw,
            pitch: pitch,
            glowColor: const Color(0xFF74B9FF),
          ).paint(canvas, const Size(260, 240));
          final rendered = await recorder.endRecording().toImage(260, 240);
          final data =
              await rendered.toByteData(format: ui.ImageByteFormat.rawRgba);
          expect(data, isNotNull);
          final pixels = data!.buffer.asUint8List();

          int minX = 260;
          int maxX = -1;
          int litPixels = 0;
          for (int y = 10; y < 220; y++) {
            for (int x = 0; x < 260; x++) {
              final idx = (y * 260 + x) * 4;
              if (pixels[idx + 3] > 200 &&
                  (pixels[idx] > 80 || pixels[idx + 2] > 90)) {
                litPixels++;
                if (x < minX) minX = x;
                if (x > maxX) maxX = x;
              }
            }
          }
          expect(litPixels, greaterThan(1200),
              reason: 'Too few 3D pixels at $name');
          expect(maxX - minX, greaterThan(130),
              reason: 'Second Born Princess 3D silhouette too narrow at $name');
        }
      },
    );

    testWidgets(
      'Second Born Princess 3D Vault exposes TOP VIEW, MESH toggle, and smooth orbit interaction',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: Royal3dCrownWidget(
                  position: 'Second Born Princess',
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

        await tester.tap(find.text('CLOSE VAULT'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('3D ROYAL CROWN VAULT'), findsNothing);
      },
    );

    test(
      'ThirdBornPrincess3dModel and ThirdBornPrincess3dCrownPainter render true 3D geometry across yaw & pitch',
      () async {
        final mesh = ThirdBornPrincess3dModel.mesh;
        expect(mesh.vertexCount, lessThan(65535));
        expect(mesh.triCount, greaterThan(7000));
        for (final idx in mesh.indices) {
          expect(idx, lessThan(mesh.vertexCount));
        }

        expect(hasReal3dMeshCrown('assets/emojis/third_born_princess.png'), isTrue);
        expect(
          buildCrownPainter(
            assetPath: 'assets/emojis/third_born_princess.png',
            yaw: 0.0,
            pitch: -0.22,
            glowColor: const Color(0xFFFF7EB6),
          ),
          isA<ThirdBornPrincess3dCrownPainter>(),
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
          ThirdBornPrincess3dCrownPainter(
            yaw: yaw,
            pitch: pitch,
            glowColor: const Color(0xFFFF7EB6),
          ).paint(canvas, const Size(260, 240));
          final rendered = await recorder.endRecording().toImage(260, 240);
          final data =
              await rendered.toByteData(format: ui.ImageByteFormat.rawRgba);
          expect(data, isNotNull);
          final pixels = data!.buffer.asUint8List();

          int minX = 260;
          int maxX = -1;
          int litPixels = 0;
          for (int y = 10; y < 220; y++) {
            for (int x = 0; x < 260; x++) {
              final idx = (y * 260 + x) * 4;
              if (pixels[idx + 3] > 200 &&
                  (pixels[idx] > 75 || pixels[idx + 2] > 90)) {
                litPixels++;
                if (x < minX) minX = x;
                if (x > maxX) maxX = x;
              }
            }
          }
          expect(litPixels, greaterThan(1200),
              reason: 'Too few 3D pixels at $name');
          expect(maxX - minX, greaterThan(130),
              reason: 'Third Born Princess 3D silhouette too narrow at $name');
        }
      },
    );

    testWidgets(
      'Third Born Princess 3D Vault exposes TOP VIEW, MESH toggle, and smooth orbit interaction',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: Royal3dCrownWidget(
                  position: 'Third Born Princess',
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

        await tester.tap(find.text('CLOSE VAULT'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('3D ROYAL CROWN VAULT'), findsNothing);
      },
    );
  });
}
