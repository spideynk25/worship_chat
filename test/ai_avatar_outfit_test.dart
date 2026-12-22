import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_avatar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    aiCompanionOutfitNotifier.value = AiAvatarOutfit.classic;
  });

  group('AiAvatarOutfit model & assets', () {
    test('every character has all 6 custom outfit assets and each file exists on disk', () {
      final expectedOutfits = AiAvatarOutfit.values
          .where((o) => o != AiAvatarOutfit.classic)
          .toList();
      expect(expectedOutfits.length, 6);
      for (final profile in kAiCharacters) {
        expect(File(profile.assetPath).existsSync(), isTrue,
            reason: 'Missing base asset: ${profile.assetPath}');
        for (final outfit in expectedOutfits) {
          expect(
            profile.hasOutfitArt(outfit),
            isTrue,
            reason: 'Missing outfit mapping for ${profile.id.name}/${outfit.name}',
          );
          final path = profile.outfitAssetPaths[outfit]!;
          expect(
            File(path).existsSync(),
            isTrue,
            reason:
                'Missing outfit asset for ${profile.id.name}/${outfit.name}: $path',
          );
        }
      }
    });

    test('AiAssistantSettings persists outfit and defaults to classic', () {
      const defaultSettings = AiAssistantSettings();
      expect(defaultSettings.outfit, AiAvatarOutfit.classic);

      final updated = defaultSettings.copyWith(outfit: AiAvatarOutfit.royalGown);
      final restored = AiAssistantSettings.fromJson(updated.toJson());
      expect(restored.outfit, AiAvatarOutfit.royalGown);

      final missingOutfit = AiAssistantSettings.fromMap({'character': 'makima'});
      expect(missingOutfit.outfit, AiAvatarOutfit.classic);

      final removedSaree = AiAssistantSettings.fromMap({
        'character': 'sakura',
        'outfit': 'indianFestive',
      });
      expect(removedSaree.outfit, AiAvatarOutfit.classic);
    });

    test('assetPathForMood resolves available outfits and falls back cleanly to classic', () {
      final sakura = aiCharacterById(AiCharacterId.sakura);
      expect(
        sakura.assetPathForMood(
          AiCompanionAvatarMood.idle,
          outfit: AiAvatarOutfit.royalGown,
        ),
        'assets/images/sakura_royal_gown.jpg',
      );
      expect(
        sakura.assetPathForMood(
          AiCompanionAvatarMood.thinking,
          outfit: AiAvatarOutfit.classic,
        ),
        'assets/images/sakura_thinking.jpg',
      );

      // Every character supports all 6 custom outfits
      final nami = aiCharacterById(AiCharacterId.nami);
      for (final outfit in AiAvatarOutfit.values) {
        expect(nami.hasOutfitArt(outfit), isTrue);
      }
      expect(
        nami.assetPathForMood(
          AiCompanionAvatarMood.idle,
          outfit: AiAvatarOutfit.japaneseDress,
        ),
        'assets/images/nami_japanese_dress.jpg',
      );
    });
  });

  group('AiOutfitSwitcherRow & reactive avatar', () {
    testWidgets('shows available outfits per character and updates mini avatar live', (tester) async {
      AiAvatarOutfit selected = AiAvatarOutfit.classic;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Column(
                children: [
                  const AiCompanionMiniAvatar(
                    size: 40,
                    character: AiCharacterId.sakura,
                  ),
                  AiOutfitSwitcherRow(
                    character: AiCharacterId.sakura,
                    activeOutfit: selected,
                    onSelect: (next) {
                      setState(() => selected = next);
                      aiCompanionOutfitNotifier.value = next;
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Classic'), findsOneWidget);
      expect(find.text('Royal Gown'), findsOneWidget);
      expect(find.text('Summer Dress'), findsOneWidget);
      expect(find.text('Casual Chic'), findsOneWidget);
      expect(find.text('Celestial'), findsOneWidget);
      expect(find.text('Chinese Dress'), findsOneWidget);
      expect(find.text('Japanese Kimono'), findsOneWidget);
      expect(find.text('Festive Saree'), findsNothing);
      expect(
        find.byKey(const ValueKey('mini_assets/images/sakura_avatar.jpg')),
        findsWidgets,
      );

      await tester.tap(find.byKey(const Key('ai_outfit_option_royalGown')));
      await tester.pumpAndSettle();
      expect(selected, AiAvatarOutfit.royalGown);
      expect(
        find.byKey(const ValueKey('mini_assets/images/sakura_royal_gown.jpg')),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
