import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/screens/group_chat_screen.dart';
import 'package:worship_chat/features/group/utils/queendom_emblem_helper.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_compositor.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';
import 'package:worship_chat/features/group/widgets/crown_turntable.dart';
import 'package:worship_chat/features/group/widgets/family_crest_3d.dart';
import 'package:worship_chat/features/group/widgets/queendom_desktop_layout.dart';
import 'package:worship_chat/features/group/widgets/royal_avatar_decoration.dart';
import 'package:worship_chat/features/home/widgets/desktop_command_palette.dart';
import 'package:worship_chat/features/settings/screens/queendom_management_screen.dart';
import 'package:worship_chat/features/settings/screens/settings_screen.dart';
import 'package:worship_chat/models/group.dart';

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
      final rankAssets = [
        for (final key in CrownFamilyMountSpec3d.socketsByKey.keys)
          'assets/emojis/$key.png',
      ];
      expect(rankAssets.length, 14);
      for (final assetPath in rankAssets) {
        expect(hasReal3dMeshCrown(assetPath), isTrue);
        final mesh = resolveCrown3dMesh(assetPath);
        expect(mesh, isNotNull);
        expect(mesh!.vertexCount, lessThan(65535));
        expect(mesh.triCount, greaterThan(200));

        for (final preset in CrownLightingPreset3d.values) {
          final painter = buildCrownPainter(
            assetPath: assetPath,
            yaw: 0.75,
            pitch: -0.28,
            glowColor: preset.accentColor,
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

  group('In-Group Mistress 3D Crown Showcase', () {
    testWidgets(
      'MistressGroupCrownCard renders fused 3D crown inline inside group for House-paired & Common Crown mistresses and hides for uncrowned subgroups',
      (tester) async {
        tester.view.physicalSize = const Size(480, 920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final houseMistress = GroupModel(
          senderId: 'u1',
          name: 'Shilpa',
          groupId: 'g_shilpa',
          lastMessage: '',
          groupPic: '',
          membersUid: const ['u1'],
          fcmTokens: const [],
          unseenMessages: const {},
          queendom: 'Queen Pooja',
          position: 'Elfwitch',
          family: 'Main',
          priority: 1,
        );

        final commonMistress = GroupModel(
          senderId: 'u1',
          name: 'Kriti',
          groupId: 'g_kriti',
          lastMessage: '',
          groupPic: '',
          membersUid: const ['u1'],
          fcmTokens: const [],
          unseenMessages: const {},
          queendom: 'Queen Pooja',
          position: 'Goddess',
          family: null,
          priority: 2,
        );

        final wifeSubgroup = GroupModel(
          senderId: 'u1',
          name: 'Wife Sub',
          groupId: 'g_wife',
          lastMessage: '',
          groupPic: '',
          membersUid: const ['u1'],
          fcmTokens: const [],
          unseenMessages: const {},
          queendom: 'Queen Pooja',
          position: 'Wife',
          family: 'Main',
          isSubGroup: true,
          subGroupType: 'Wife',
        );

        // 1. House-paired mistress renders Main Elfwitch crown + interactive stage + House Emblem bar
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: MistressGroupCrownCard(
                  group: houseMistress,
                  accentColor: const Color(0xFF2ECC71),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 80));

        expect(find.byKey(const ValueKey('mistress_group_crown_card')),
            findsOneWidget);
        expect(find.text('MAIN ELFWITCH CROWN'), findsOneWidget);
        expect(find.text('Shilpa • House of Main'), findsOneWidget);
        expect(find.text('House of Main Emblem Inlay'), findsOneWidget);
        expect(find.text('0° FRONT'), findsOneWidget);
        expect(find.text('180° BACK'), findsOneWidget);
        expect(find.text('MESH'), findsOneWidget);
        expect(find.text('CORONATION'), findsOneWidget);

        // Expand inline card -> opens full 3D Vault without any Armory buttons
        await tester.tap(find.byTooltip('Open Full 3D View'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('MAIN ELFWITCH'), findsOneWidget);
        expect(find.text('SHILPA • HOUSE OF MAIN CROWN'), findsOneWidget);
        expect(find.text('HOUSE CROWNS'), findsNothing);
        expect(find.text('ARMORY'), findsNothing);
        expect(find.text('ALL 14 HOUSES'), findsNothing);

        await tester.ensureVisible(find.text('CLOSE VAULT'));
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tap(find.text('CLOSE VAULT'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        // 2. Common Crown mistress renders her Goddess Common Crown with no House Emblem strip
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: MistressGroupCrownCard(
                  group: commonMistress,
                  accentColor: const Color(0xFF9B59B6),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 80));

        expect(find.text('GODDESS CROWN'), findsOneWidget);
        expect(find.text('Kriti • Common Crown'), findsOneWidget);
        expect(find.textContaining('Emblem Inlay'), findsNothing);

        // 3. Uncrowned subgroup renders no crown card
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: Scaffold(
              body: MistressGroupCrownCard(
                group: wifeSubgroup,
                accentColor: const Color(0xFFE91E63),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.byKey(const ValueKey('mistress_group_crown_card')),
            findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'RoyalSanctuaryAppBarBottom shows paired crown pill in group chat and opens mistress 3D Vault',
      (tester) async {
        final shilpa = GroupModel(
          senderId: 'u1',
          name: 'Shilpa',
          groupId: 'g_shilpa',
          lastMessage: '',
          groupPic: '',
          membersUid: const ['u1'],
          fcmTokens: const [],
          unseenMessages: const {},
          queendom: 'Queen Pooja',
          position: 'Elfwitch',
          family: 'Main',
          livingPlace: 'Mystic Forest',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              appBar: AppBar(
                bottom: RoyalSanctuaryAppBarBottom(
                  initialGroup: shilpa,
                  accentColor: const Color(0xFF2ECC71),
                ),
              ),
              body: const SizedBox.shrink(),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Main Elfwitch'), findsOneWidget);
        await tester.tap(find.text('Main Elfwitch'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('MAIN ELFWITCH'), findsOneWidget);
        expect(find.text('SHILPA • HOUSE OF MAIN CROWN'), findsOneWidget);
        expect(find.text('ARMORY'), findsNothing);
        expect(find.text('HOUSE CROWNS'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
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
      expect(find.text('GOLD'), findsNothing);
      expect(find.text('MOONLIT'), findsNothing);
      expect(find.text('RUBY'), findsNothing);
      expect(find.text('OBSIDIAN'), findsNothing);
      expect(find.text('CORONATION'), findsOneWidget);
      expect(find.text('ALL 14 HOUSES'), findsNothing);

      await tester.tap(find.text('CORONATION'));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(find.text('CLOSE VAULT'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('HOUSE OF CELESTIA'), findsNothing);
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
      expect(find.text('3D Crowns & Houses'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'dragging directly over a crown badge scrolls QueendomDesktopCategorySidebar cleanly',
      (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        final entries = List.generate(
          20,
          (i) => QueendomCategoryNavEntry(
            title: 'Rank $i',
            position: i.isEven ? 'Queen' : 'Goddess',
            color: const Color(0xFFFFD700),
            emoji: '',
            groupCount: i + 1,
            unseenCount: 0,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 250,
                height: 300,
                child: QueendomDesktopCategorySidebar(
                  controller: controller,
                  entries: entries,
                  selectedIndex: 0,
                  onSelect: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(controller.offset, equals(0.0));
        await tester.drag(
          find.byType(Royal3dCrownWidget).first,
          const Offset(0, -180),
        );
        await tester.pump(const Duration(milliseconds: 300));

        expect(controller.offset, greaterThan(50.0));
        expect(find.byType(Scrollbar), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('DesktopCommandPalette omits removed Royal 3D Crown Armory item',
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
      expect(find.text('Royal 3D Crown Armory'), findsNothing);
    });

    testWidgets('SettingsScreen omits removed Royal 3D Crown Armory item',
        (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Royal 3D Crown Armory'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'QueendomManagementScreen Families tab exposes per-row 3D inspection without Armory screen button',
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

      expect(find.text('Explore 3D Royal House Crests'), findsNothing);
      expect(find.byTooltip('View 3D Family Emblem'), findsWidgets);

      await tester.tap(find.byTooltip('View 3D Family Emblem').first);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('3D ROYAL HOUSE CREST'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('3D Family Emblem Crown Inlay Composition', () {
    test('All 14x14 Rank Crown + Family Crest composites build validly within Uint16 limits',
        () async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      final rankAssets = [
        for (final key in CrownFamilyMountSpec3d.socketsByKey.keys)
          (key: key, assetPath: 'assets/emojis/$key.png'),
      ];
      for (final crown in rankAssets) {
        final baseMesh = resolveCrown3dMesh(crown.assetPath)!;
        expect(CrownFamilyMountSpec3d.isRankCrownAsset(crown.assetPath), isTrue);

        // Invalid / empty families fall back cleanly to the bare rank crown mesh
        for (final emptyFam in [null, '', 'None', 'UnknownHouse']) {
          final resolved = resolveCrown3dMesh(crown.assetPath, family: emptyFam);
          expect(identical(resolved, baseMesh), isTrue);
        }

        for (final crest in FamilyCrest3dModel.specs) {
          final composed = resolveCrown3dMesh(
            crown.assetPath,
            family: crest.familyName,
          )!;
          expect(composed.vertexCount, greaterThan(baseMesh.vertexCount));
          expect(
            composed.vertexCount,
            lessThan(65535),
            reason:
                '${crown.key} + ${crest.familyName} exceeded Uint16 vertex limit',
          );
          expect(composed.triCount, greaterThan(baseMesh.triCount));
          for (final idx in composed.indices) {
            expect(idx, lessThan(composed.vertexCount));
          }

          // Case-insensitive lookup reuses identical cached composite mesh
          final ci = resolveCrown3dMesh(
            crown.assetPath,
            family: ' ${crest.familyName.toLowerCase()} ',
          );
          expect(identical(composed, ci), isTrue);

          // Sample key yaw/pitch paint calls across composite pairs
          if (crown.key == 'queen' || crown.key == 'aura_elixiria') {
            final painter = buildCrownPainter(
              assetPath: crown.assetPath,
              family: crest.familyName,
              yaw: 0.55,
              pitch: -0.22,
              glowColor: crest.accentColor,
            );
            painter.paint(canvas, const Size(120, 120));
          }
        }
      }

      // Standalone family crest assets do not double-compose
      for (final crest in FamilyCrest3dModel.specs) {
        final standalone = resolveCrown3dMesh(crest.assetPath);
        final withFamily = resolveCrown3dMesh(crest.assetPath, family: 'Main');
        expect(identical(standalone, withFamily), isTrue);
      }

      final picture = recorder.endRecording();
      final img = await picture.toImage(120, 120);
      img.dispose();
    });

    testWidgets(
        'Small avatar/list icons stay crisp 2D while large 3D emblems & Vaults fuse family crest',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                // Compact non-3D badge stays crisp 2D image
                QueendomEmblemWidget(
                  position: 'Queen',
                  family: 'Main',
                  size: 20,
                ),
                // Compact avatar crown stays crisp 2D image
                RoyalAvatarDecoration(
                  position: 'Queen',
                  family: 'Main',
                  avatarRadius: 24,
                  enableAnimation: false,
                  child: CircleAvatar(radius: 24, child: Text('Q')),
                ),
                // Interactive large 3D emblem fuses family crest
                QueendomEmblemWidget(
                  position: 'Queen',
                  family: 'Main',
                  size: 48,
                  interactive3d: true,
                ),
                // Large hero avatar crown (62px >= 54) fuses family crest
                RoyalAvatarDecoration(
                  position: 'Enchantress',
                  family: 'Zyra',
                  avatarRadius: 50,
                  enableAnimation: false,
                  child: CircleAvatar(radius: 50, child: Text('Z')),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(Royal3dCrownWidget), findsNWidgets(2));
      final crownWidgets = tester
          .widgetList<Royal3dCrownWidget>(find.byType(Royal3dCrownWidget))
          .toList();
      expect(crownWidgets[0].family, 'Main');
      expect(crownWidgets[1].family, 'Zyra');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Vault inspect sheet shows canonical House Crown without manual inlay chooser or Armory link',
        (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: Royal3dCrownWidget(
                  position: 'Elfwitch',
                  family: 'Main',
                  size: 64,
                  enableInspect: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 80));

      await tester.tap(find.byType(Royal3dCrownWidget));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('MAIN ELFWITCH'), findsOneWidget);
      expect(find.text('ELFWITCH • HOUSE OF MAIN CROWN'), findsOneWidget);
      expect(find.text('HOUSE CROWNS'), findsNothing);
      expect(find.text('ARMORY'), findsNothing);
      expect(find.text('ALL 14 HOUSES'), findsNothing);
      expect(find.text('CROWN ONLY'), findsNothing);
      expect(find.text('AURA'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Per-mistress Position preview pills open House & Common Crown Vaults cleanly',
        (tester) async {
      final shilpa = GroupModel(
        senderId: 'u1',
        name: 'Shilpa',
        groupId: 'g_shilpa',
        lastMessage: '',
        groupPic: '',
        membersUid: const ['u1'],
        fcmTokens: const [],
        unseenMessages: const {},
        queendom: 'Queen Pooja',
        position: 'Elfwitch',
        family: 'Main',
        priority: 1,
      );
      final kriti = GroupModel(
        senderId: 'u1',
        name: 'Kriti',
        groupId: 'g_kriti',
        lastMessage: '',
        groupPic: '',
        membersUid: const ['u1'],
        fcmTokens: const [],
        unseenMessages: const {},
        queendom: 'Queen Pooja',
        position: 'Goddess',
        family: null,
        priority: 4,
      );

      // House-paired pill (Elfwitch • Main) -> MAIN ELFWITCH Vault
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => QueendomEmblemHelper.buildPositionPreviewPill(
                  context: context,
                  group: shilpa,
                  accentColor: const Color(0xFF2ECC71),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Elfwitch'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('MAIN ELFWITCH'), findsOneWidget);
      expect(find.text('SHILPA • HOUSE OF MAIN CROWN'), findsOneWidget);
      expect(find.text('HOUSE CROWNS'), findsNothing);
      expect(find.text('ARMORY'), findsNothing);
      expect(find.text('CROWN ONLY'), findsNothing);

      await tester.ensureVisible(find.text('CLOSE VAULT'));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(find.text('CLOSE VAULT'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Common Crown pill (Goddess • no family) -> GODDESS Common Crown Vault
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => QueendomEmblemHelper.buildPositionPreviewPill(
                  context: context,
                  group: kriti,
                  accentColor: const Color(0xFF9B59B6),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Goddess'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('GODDESS'), findsOneWidget);
      expect(find.text('KRITI • COMMON CROWN'), findsOneWidget);
      expect(find.text('ARMORY'), findsNothing);
      expect(find.text('CROWN ONLY'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
