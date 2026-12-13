import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/screens/royal_crown_armory_screen.dart';
import 'package:worship_chat/features/group/utils/queendom_emblem_helper.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';
import 'package:worship_chat/features/group/widgets/crown_turntable.dart';
import 'package:worship_chat/features/group/widgets/family_crest_3d.dart';
import 'package:worship_chat/features/group/widgets/queendom_desktop_layout.dart';
import 'package:worship_chat/features/home/widgets/desktop_command_palette.dart';
import 'package:worship_chat/features/settings/screens/queendom_management_screen.dart';
import 'package:worship_chat/features/settings/screens/settings_screen.dart';

void main() {
  group('3D Royal Family Crests & Lighting Presets', () {
    test('All 14 Royal Family Crests build valid 3D meshes and paint across presets',
        () async {
      expect(FamilyCrest3dModel.specs.length, 14);
      final expectedFamilies = {
        'Aura',
        'Core',
        'Main',
        'Eternal',
        'Divine',
        'Wicked',
        'Lustra',
        'Rumia',
        'Erotica',
        'Elegant',
        'Elora',
        'Zyra',
        'Velisse',
        'Celestia',
      };
      expect(
        FamilyCrest3dModel.specs.map((s) => s.familyName).toSet(),
        expectedFamilies,
      );

      final elegantSpec = FamilyCrest3dModel.specForFamily('Elegant')!;
      expect(elegantSpec.motif, FamilyCrestMotif3d.sapphireFleurMedallion);
      expect(elegantSpec.subtitle.toLowerCase(), isNot(contains('swan')));
      expect(elegantSpec.subtitle.toLowerCase(), isNot(contains('bird')));

      final mainSpec = FamilyCrest3dModel.specForFamily('Main')!;
      expect(mainSpec.motif, FamilyCrestMotif3d.imperialAstralMedallion);
      expect(mainSpec.hasCrownlet, isFalse);
      expect(mainSpec.subtitle.toLowerCase(), contains('astral'));

      expect(
        FamilyCrest3dModel.specForFamily('Eternal')!.motif,
        FamilyCrestMotif3d.eternalInfinityFlame,
      );
      expect(
        FamilyCrest3dModel.specForFamily('Divine')!.motif,
        FamilyCrestMotif3d.divineCelestialAureole,
      );
      expect(
        FamilyCrest3dModel.specForFamily('Wicked')!.motif,
        FamilyCrestMotif3d.arcaneObsidianAmethyst,
      );
      expect(
        FamilyCrest3dModel.specForFamily('Rumia')!.motif,
        FamilyCrestMotif3d.enchantedMidnightLotus,
      );
      expect(
        FamilyCrest3dModel.specForFamily('Zyra')!.motif,
        FamilyCrestMotif3d.arcanePrismNova,
      );
      expect(
        FamilyCrest3dModel.specForFamily('Velisse')!.motif,
        FamilyCrestMotif3d.heirloomOrchidCameo,
      );
      expect(
        FamilyCrest3dModel.specForFamily('Celestia')!.motif,
        FamilyCrestMotif3d.celestialAuroraAstrolabe,
      );

      for (final spec in FamilyCrest3dModel.specs) {
        final sub = spec.subtitle.toLowerCase();
        for (final forbidden in const [
          'swan',
          'bird',
          'serpent',
          'ouroboros',
          'bat',
          'lion',
          'wing',
          'cross',
          'crescent',
          'seraph',
        ]) {
          expect(
            sub,
            isNot(contains(forbidden)),
            reason: '${spec.familyName} subtitle must not include $forbidden',
          );
        }
        expect(spec.shieldShape, FamilyShieldShape3d.none);
        expect(spec.hasCrownlet, isFalse);
        expect(isFamilyCrestAsset(spec.assetPath), isTrue);
        expect(hasReal3dMeshCrown(spec.assetPath), isTrue);

        final mesh = resolveCrown3dMesh(spec.assetPath);
        expect(mesh, isNotNull);
        expect(mesh!.vertexCount, greaterThan(150));
        expect(mesh.vertexCount, lessThan(65535));
        expect(mesh.triCount, greaterThan(100));

        final defaultPainter = buildCrownPainter(
          assetPath: spec.assetPath,
          yaw: 0.4,
          pitch: -0.22,
          glowColor: spec.accentColor,
        );
        expect(defaultPainter, isA<FamilyCrest3dPainter>());

        for (final preset in CrownLightingPreset3d.values) {
          final litPainter = buildCrownPainter(
            assetPath: spec.assetPath,
            yaw: math.pi * 0.5,
            pitch: -0.35,
            glowColor: spec.accentColor,
            wireframeOverlay: true,
            lightingPreset: preset,
          );
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          litPainter.paint(canvas, const Size(180, 180));
          final pic = recorder.endRecording();
          pic.dispose();
        }
      }
    });

    test('All 14 Queendom Rank Crowns render cleanly under every studio lighting preset',
        () {
      expect(ArmoryArtifactSpec.rankCrowns.length, 14);
      for (final crown in ArmoryArtifactSpec.rankCrowns) {
        expect(hasReal3dMeshCrown(crown.assetPath), isTrue);
        final mesh = resolveCrown3dMesh(crown.assetPath);
        expect(mesh, isNotNull);
        expect(mesh!.vertexCount, lessThan(65535));
        expect(mesh.triCount, greaterThan(200));

        for (final preset in CrownLightingPreset3d.values) {
          final painter = buildCrownPainter(
            assetPath: crown.assetPath,
            yaw: 0.75,
            pitch: -0.28,
            glowColor: crown.accentColor,
            lightingPreset: preset,
          );
          if (preset != CrownLightingPreset3d.royalGold) {
            expect(painter, isA<CrownMesh3dPainter>());
          }
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          painter.paint(canvas, const Size(180, 180));
          recorder.endRecording().dispose();
        }
      }
    });
  });

  group('RoyalCrownArmoryScreen UI & Compare Mode', () {
    testWidgets(
      'Renders 14 Crowns and 14 Royal Houses tabs, studio lighting, Coronation spin & Compare 2 at desktop width',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const MaterialApp(
            home: RoyalCrownArmoryScreen(),
          ),
        );
        await tester.pump(const Duration(milliseconds: 80));

        expect(find.text('Royal 3D Crown Armory'), findsOneWidget);
        expect(find.text('Crowns (14)'), findsOneWidget);
        expect(find.text('Royal Houses (14)'), findsOneWidget);
        expect(find.text('Aura Elixiria'), findsWidgets);
        expect(find.text('MESH'), findsOneWidget);
        expect(find.text('CORONATION'), findsOneWidget);

        // Toggle Moonlit Violet lighting & MESH wireframe
        await tester.tap(find.text('Moonlit Violet'));
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.textContaining('MOONLIT •'), findsOneWidget);

        await tester.tap(find.text('MESH'));
        await tester.pump(const Duration(milliseconds: 50));

        // Trigger Coronation Spin ceremony
        await tester.tap(find.text('CORONATION'));
        await tester.pump(const Duration(milliseconds: 250));

        // Enable Compare 2 mode & select Slot B
        await tester.tap(find.text('Compare 2'));
        await tester.pump(const Duration(milliseconds: 80));
        expect(find.text('SYNC COMPARE'), findsOneWidget);
        expect(find.text('SLOT A:'), findsOneWidget);
        expect(find.text('SLOT B:'), findsOneWidget);

        await tester.tap(find.text('Core Supreme Goddess').first);
        await tester.pump(const Duration(milliseconds: 60));
        expect(
          find.text('Aura Elixiria vs Core Supreme Goddess'),
          findsOneWidget,
        );

        // Switch to Royal Houses tab
        await tester.tap(find.text('Royal Houses (14)'));
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.text('House of Aura'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Adapts cleanly to mobile viewport without layout overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: RoyalCrownArmoryScreen(initialTabIndex: 1),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('House of Aura'), findsWidgets);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -380));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('House of Core'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('3D Family Vault, Coronation Celebration & Navigation Entry Points', () {
    testWidgets('QueendomFamilyEmblemWidget interactive3d opens 3D Royal House Vault',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: QueendomFamilyEmblemWidget(
                family: 'Celestia',
                size: 54,
                interactive3d: true,
                enableInspect: true,
                idleFloating: false,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byType(Royal3dCrownWidget));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('HOUSE OF CELESTIA'), findsOneWidget);
      expect(find.text('3D ROYAL HOUSE CREST'), findsOneWidget);
      expect(find.text('MOONLIT'), findsOneWidget);
      expect(find.text('OBSIDIAN'), findsOneWidget);
      expect(find.text('CORONATION'), findsOneWidget);
      expect(find.text('ALL 14 HOUSES'), findsOneWidget);

      await tester.tap(find.text('MOONLIT'));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(find.text('ALL 14 HOUSES'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(RoyalCrownArmoryScreen), findsOneWidget);
      expect(find.text('House of Celestia'), findsWidgets);
    });

    testWidgets(
        'QueendomFamilyEmblemHelper.buildFamilyEmblemBadge interactive3d opens 3D Crest Viewer',
        (tester) async {
      final badge = QueendomFamilyEmblemHelper.buildFamilyEmblemBadge(
        family: 'Main',
        accentColor: const Color(0xFFFFD54F),
        size: 28,
        interactive3d: true,
        enableInspect: true,
        idleFloating: false,
      );
      expect(badge, isNotNull);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Center(child: badge)),
        ),
      );
      await tester.pump();
      expect(find.byType(Royal3dCrownWidget), findsOneWidget);

      await tester.tap(find.byType(Royal3dCrownWidget));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('HOUSE OF MAIN'), findsOneWidget);
      expect(find.text('3D ROYAL HOUSE CREST'), findsOneWidget);
      await tester.tap(find.text('CLOSE VAULT'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('3D ROYAL HOUSE CREST'), findsNothing);
    });

    testWidgets('Royal3dCrownWidget celebrationTrigger runs Coronation Spin cleanly',
        (tester) async {
      int spinTick = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Column(
                children: [
                  Royal3dCrownWidget(
                    position: 'Queen',
                    size: 64,
                    idleFloating: false,
                    celebrationTrigger: spinTick,
                  ),
                  ElevatedButton(
                    onPressed: () => setState(() => spinTick++),
                    child: const Text('Celebrate'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Celebrate'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 950));
      expect(tester.takeException(), isNull);
    });

    testWidgets('QueendomDesktopCategorySidebar renders live 3D crown badges',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 250,
              height: 600,
              child: QueendomDesktopCategorySidebar(
                entries: const [
                  QueendomCategoryNavEntry(
                    title: 'Aura Elixiria Goddesses',
                    position: 'Aura Elixiria',
                    color: Color(0xFFFFD700),
                    emoji: '',
                    groupCount: 4,
                    unseenCount: 1,
                  ),
                  QueendomCategoryNavEntry(
                    title: 'Queens',
                    position: 'Queen',
                    color: Color(0xFFFF6347),
                    emoji: '',
                    groupCount: 3,
                    unseenCount: 0,
                  ),
                ],
                selectedIndex: 0,
                onSelect: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 60));

      expect(find.byType(Royal3dCrownWidget), findsNWidgets(2));
      expect(find.text('3D Crowns & Houses'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('DesktopCommandPalette searches and opens Royal 3D Crown Armory',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => DesktopCommandPalette.show(
                    context,
                    overrideGroups: const [],
                    overrideRecentFolders: const [],
                  ),
                  child: const Text('Open Palette'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Palette'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Armory');
      await tester.pump();
      expect(find.text('Royal 3D Crown Armory'), findsOneWidget);
    });

    testWidgets('SettingsScreen lists Royal 3D Crown Armory and opens it on tap',
        (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Royal 3D Crown Armory'), findsOneWidget);
      await tester.tap(find.text('Royal 3D Crown Armory'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(RoyalCrownArmoryScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'QueendomManagementScreen Families tab exposes 3D Family Emblem viewer & per-row 3D inspection',
        (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: QueendomManagementScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('Families ('));
      await tester.pumpAndSettle();

      expect(find.text('Explore 3D Royal House Crests'), findsOneWidget);
      expect(find.byTooltip('View 3D Family Emblem'), findsWidgets);

      await tester.tap(find.byTooltip('View 3D Family Emblem').first);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('3D ROYAL HOUSE CREST'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
