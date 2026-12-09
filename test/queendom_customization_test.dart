import 'dart:convert';
import 'dart:io';

import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/features/group/utils/group_template_helper.dart';
import 'package:worship_chat/features/settings/models/queendom_customization_model.dart';
import 'package:worship_chat/features/settings/providers/queendom_customization_provider.dart';
import 'package:worship_chat/features/settings/screens/queendom_management_screen.dart';
import 'package:worship_chat/features/settings/screens/settings_screen.dart';
import 'package:worship_chat/features/settings/widgets/queendom_color_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('QueendomCustomization Model & Provider Tests', () {
    test('Default families and categories are pre-populated', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final state = container.read(queendomCustomizationProvider);

      expect(state.customFamilies.isEmpty, isTrue);
      expect(state.customCategories.isEmpty, isTrue);

      // Default 13 families + 'None'
      expect(state.allFamilies.contains('None'), isTrue);
      expect(state.allFamilies.contains('Aura'), isTrue);
      expect(state.allFamilies.contains('Core'), isTrue);
      expect(state.allFamilies.contains('Velisse'), isTrue);
      expect(state.familyOrder.length, 13);

      // Default categories + 'None', with Mystique between Elfwitch and Enchantress
      expect(state.allPositions.contains('None'), isTrue);
      expect(state.allPositions.contains('Aura Elixiria'), isTrue);
      expect(state.allPositions.contains('Goddess'), isTrue);
      expect(state.allCategories.length, 14);
      final posList = state.allCategories.map((c) => c.position).toList();
      final elfIdx = posList.indexOf('Elfwitch');
      final encIdx = posList.indexOf('Enchantress');
      final mysIdx = posList.indexOf('Mystique');
      expect(elfIdx, greaterThanOrEqualTo(0));
      expect(mysIdx, equals(elfIdx + 1));
      expect(encIdx, equals(mysIdx + 1));
    });

    test('Adding, editing, deleting, and resetting families works and persists', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(queendomCustomizationProvider.notifier);

      // 1. Add custom family
      final addRes = await notifier.addFamily('Celestial');
      expect(addRes.success, isTrue);
      expect(
        container.read(queendomCustomizationProvider).customFamilies.contains('Celestial'),
        isTrue,
      );
      expect(
        container.read(queendomCustomizationProvider).allFamilies.contains('Celestial'),
        isTrue,
      );

      // Duplicate add fails
      final dupRes = await notifier.addFamily('celestial');
      expect(dupRes.success, isFalse);

      // 2. Edit family
      final editRes = await notifier.editFamily(
        originalName: 'Celestial',
        updatedName: 'Celestial Seraph',
      );
      expect(editRes.success, isTrue);
      expect(
        container.read(queendomCustomizationProvider).allFamilies.contains('Celestial Seraph'),
        isTrue,
      );
      expect(
        container.read(queendomCustomizationProvider).allFamilies.contains('Celestial'),
        isFalse,
      );

      // Edit non-existent family fails
      final editGhost = await notifier.editFamily(
        originalName: 'Unknown',
        updatedName: 'Something',
      );
      expect(editGhost.success, isFalse);

      // 3. Delete family
      final delRes = await notifier.deleteFamily('Celestial Seraph');
      expect(delRes.success, isTrue);
      expect(
        container.read(queendomCustomizationProvider).allFamilies.contains('Celestial Seraph'),
        isFalse,
      );

      // Deleting already removed family fails
      final delAgain = await notifier.deleteFamily('Celestial Seraph');
      expect(delAgain.success, isFalse);

      // 4. Reset to defaults
      await notifier.deleteFamily('Velisse');
      expect(
        container.read(queendomCustomizationProvider).allFamilies.contains('Velisse'),
        isFalse,
      );
      final resetRes = await notifier.resetFamiliesToDefault();
      expect(resetRes.success, isTrue);
      expect(
        container.read(queendomCustomizationProvider).allFamilies.contains('Velisse'),
        isTrue,
      );
      expect(container.read(queendomCustomizationProvider).familyOrder.length, 13);
    });

    test('Adding, editing, deleting, and resetting categories works and persists', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(queendomCustomizationProvider.notifier);

      const newCategory = QueendomCategory(
        title: 'Archangels',
        position: 'Archangel',
        color: Color(0xFF00E5FF),
        emoji: '🪽',
        hasOtherFamilies: true,
      );

      // 1. Add category
      final addRes = await notifier.addCategory(newCategory);
      expect(addRes.success, isTrue);
      expect(
        container
            .read(queendomCustomizationProvider)
            .customCategories
            .any((c) => c.position == 'Archangel'),
        isTrue,
      );
      expect(
        container.read(queendomCustomizationProvider).allPositions.contains('Archangel'),
        isTrue,
      );

      // Duplicate add fails
      final dupRes = await notifier.addCategory(newCategory);
      expect(dupRes.success, isFalse);

      // Check structure
      expect(
        container
            .read(queendomCustomizationProvider)
            .categoryHasOtherFamilies('Archangel'),
        isTrue,
      );
      expect(GroupTemplateHelper.categoryHasOtherFamilies('Archangel'), isTrue);

      // 2. Edit category
      final editRes = await notifier.editCategory(
        originalPosition: 'Archangel',
        updatedCategory: const QueendomCategory(
          title: 'Seraphim Angels',
          position: 'Seraph',
          color: Color(0xFFFF1493),
          emoji: '🕊️',
          hasOtherFamilies: false,
        ),
      );
      expect(editRes.success, isTrue);
      expect(
        container.read(queendomCustomizationProvider).allPositions.contains('Seraph'),
        isTrue,
      );
      expect(
        container.read(queendomCustomizationProvider).allPositions.contains('Archangel'),
        isFalse,
      );
      final seraphCat = container
          .read(queendomCustomizationProvider)
          .getCategoryByPosition('Seraph');
      expect(seraphCat, isNotNull);
      expect(seraphCat!.title, 'Seraphim Angels');
      expect(seraphCat.color, const Color(0xFFFF1493));

      // 3. Delete category
      final delRes = await notifier.deleteCategory('Seraph');
      expect(delRes.success, isTrue);
      expect(
        container.read(queendomCustomizationProvider).allPositions.contains('Seraph'),
        isFalse,
      );

      // 4. Reset categories to defaults
      await notifier.deleteCategory('Goddess');
      expect(
        container.read(queendomCustomizationProvider).allPositions.contains('Goddess'),
        isFalse,
      );
      final resetRes = await notifier.resetCategoriesToDefault();
      expect(resetRes.success, isTrue);
      expect(
        container.read(queendomCustomizationProvider).allPositions.contains('Goddess'),
        isTrue,
      );
      expect(container.read(queendomCustomizationProvider).allCategories.length, 14);
    });

    test('Template generator formats deity name and wishes for custom category', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(queendomCustomizationProvider.notifier);
      await notifier.addCategory(
        const QueendomCategory(
          title: 'Valkyries',
          position: 'Valkyrie',
          color: Color(0xFFFF69B4),
          emoji: '🗡️',
          hasOtherFamilies: true,
        ),
      );

      // Generate template with family
      final withFam = GroupTemplateHelper.generateTemplate(
        position: 'Valkyrie',
        name: 'Freya',
        family: 'Celestial',
      );
      expect(withFam.livingPlace.contains('SANCTUM OF'), isTrue);
      expect(withFam.livingPlace.contains('CELESTIAL VALKYRIE FREYA'), isTrue);
      expect(withFam.wish.contains('Hail Celestial Valkyrie Freya'), isTrue);

      // Clean up
      await notifier.deleteCategory('Valkyrie');
    });

    test('Migrates legacy short default titles to full names while preserving user edits', () async {
      SharedPreferences.setMockInitialValues({
        QueendomCustomizationNotifier.allCategoriesPrefKey: [
          '{"title":"Aura Goddesses","position":"Aura Elixiria","color":4294956800,"emoji":"","hasOtherFamilies":false,"isCustom":false}',
          '{"title":"Custom Supreme Title","position":"Core Supreme Goddess","color":4283076834,"emoji":"","hasOtherFamilies":false,"isCustom":false}',
          '{"title":"Golden Blossom","position":"Golden Blossom Goddess","color":4291799817,"emoji":"","hasOtherFamilies":false,"isCustom":false}',
        ],
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(queendomCustomizationProvider);
      await Future.delayed(const Duration(milliseconds: 50));

      final state = container.read(queendomCustomizationProvider);
      expect(state.getCategoryByPosition('Aura Elixiria')?.title, 'Aura Elixiria Goddesses');
      expect(state.getCategoryByPosition('Core Supreme Goddess')?.title, 'Custom Supreme Title');
      expect(state.getCategoryByPosition('Golden Blossom Goddess')?.title, 'Golden Blossom Goddesses');
    });

    test('Promotes pre-existing user Mystique category between Elfwitch and Enchantress', () async {
      final legacyDefaults = QueendomCategory.defaultCategories
          .where((c) => c.position != 'Mystique')
          .map((c) => jsonEncode(c.toJson()))
          .toList();
      legacyDefaults.add(
        '{"title":"Mystique","position":"Mystique","color":4293848814,"emoji":"🔮","hasOtherFamilies":false,"isCustom":true}',
      );
      SharedPreferences.setMockInitialValues({
        QueendomCustomizationNotifier.allCategoriesPrefKey: legacyDefaults,
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(queendomCustomizationProvider);
      await Future.delayed(const Duration(milliseconds: 50));

      final state = container.read(queendomCustomizationProvider);
      final positions = state.allCategories.map((c) => c.position).toList();
      expect(positions.where((p) => p == 'Mystique').length, 1);
      final elfIdx = positions.indexOf('Elfwitch');
      final mysIdx = positions.indexOf('Mystique');
      final encIdx = positions.indexOf('Enchantress');
      expect(mysIdx, elfIdx + 1);
      expect(encIdx, mysIdx + 1);

      final mystique = state.getCategoryByPosition('Mystique');
      expect(mystique, isNotNull);
      expect(mystique!.isCustom, isFalse);
      expect(mystique.color.toARGB32(), 4293848814);
    });
  });

  group('QueendomColorPicker Tests', () {
    testWidgets('QueendomColorPicker initializes and updates from hex text input', (tester) async {
      Color pickedColor = const Color(0xFFFF0000);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QueendomColorPicker(
              initialColor: const Color(0xFFFF0000),
              onColorChanged: (c) => pickedColor = c,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Hex code input has #FF0000
      expect(find.text('#FF0000'), findsOneWidget);

      // Enter a new hex code #00FF00 (Green)
      await tester.enterText(find.byType(TextField), '#00FF00');
      await tester.pumpAndSettle();

      expect(pickedColor.toARGB32(), const Color(0xFF00FF00).toARGB32());
    });

    testWidgets('Tapping Royal Preset swatch updates picked color', (tester) async {
      Color pickedColor = const Color(0xFF000000);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QueendomColorPicker(
              initialColor: const Color(0xFF000000),
              onColorChanged: (c) => pickedColor = c,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap on Imperial Gold preset (first royal preset)
      final goldPreset = find.byWidgetPredicate(
        (w) => w is Container && (w.decoration is BoxDecoration) &&
            ((w.decoration as BoxDecoration).color == const Color(0xFFFFD700)),
      );
      expect(goldPreset, findsWidgets);

      await tester.tap(goldPreset.first);
      await tester.pumpAndSettle();

      expect(pickedColor.toARGB32(), const Color(0xFFFFD700).toARGB32());
    });
  });

  group('SettingsScreen Navigation & Clean UI Tests', () {
    testWidgets('SettingsScreen has 0 edit nav options (Edit Profile removed and user tile is static)', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify 'Settings' app bar title
      expect(find.text('Settings'), findsOneWidget);

      // Verify 'Edit Profile' row is completely REMOVED
      expect(find.text('Edit Profile'), findsNothing);

      // Verify Queendom Customization row exists
      expect(find.text('Queendom Families & Categories'), findsOneWidget);
      expect(
        find.text('Add custom families, positions & group categories'),
        findsOneWidget,
      );

      // Verify Display Settings row exists
      expect(find.text('Display Settings'), findsOneWidget);
    });

    testWidgets('Tapping Queendom Families & Categories navigates to QueendomManagementScreen', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap on Queendom Families & Categories
      await tester.tap(find.text('Queendom Families & Categories'));
      await tester.pumpAndSettle();

      // Verify navigation to QueendomManagementScreen
      expect(find.byType(QueendomManagementScreen), findsOneWidget);
      expect(find.text('Queendom Customization'), findsOneWidget);
      expect(find.textContaining('Categories ('), findsOneWidget);
      expect(find.textContaining('Families ('), findsOneWidget);
      expect(find.text('Add New Category / Position'), findsOneWidget);
    });
  });

  group('QueendomManagementScreen UI Tests', () {
    testWidgets('Renders categories and families tabs with Edit & Delete options and Color Picker', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: QueendomManagementScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Categories tab active by default
      expect(find.text('Add New Category / Position'), findsOneWidget);
      expect(find.text('Aura Elixiria Goddesses'), findsOneWidget);
      expect(find.text('Core Supreme Goddesses'), findsOneWidget);
      expect(find.text('Goddesses'), findsOneWidget);

      // Edit and Delete icons present for categories
      expect(find.byTooltip('Edit Category'), findsWidgets);
      expect(find.byTooltip('Delete Category'), findsWidgets);

      // Tap Edit Category on first item
      await tester.tap(find.byTooltip('Edit Category').first);
      await tester.pumpAndSettle();

      // Verify Edit Category bottom sheet opened
      expect(find.text('Edit Category'), findsOneWidget);
      expect(find.text('Color Picker'), findsOneWidget);
      expect(find.text('Save Changes'), findsOneWidget);

      // Tap Color Picker button inside sheet
      await tester.tap(find.text('Color Picker'));
      await tester.pumpAndSettle();

      // Verify QueendomColorPicker dialog opens
      expect(find.byType(QueendomColorPicker), findsOneWidget);
      expect(find.text('Edit Accent Color'), findsOneWidget);
      expect(find.text('Apply Color'), findsOneWidget);

      // Close dialog and bottom sheet
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      // Switch to Families tab
      await tester.tap(find.textContaining('Families ('));
      await tester.pumpAndSettle();

      expect(find.text('Add New Royal Family'), findsOneWidget);
      expect(find.text('Aura'), findsOneWidget);
      expect(find.text('Core'), findsOneWidget);
      expect(find.text('Velisse'), findsOneWidget);

      // Edit and Delete icons present for families
      expect(find.byTooltip('Edit Family'), findsWidgets);
      expect(find.byTooltip('Delete Family'), findsWidgets);

      // Tap Edit Family on first family
      await tester.tap(find.byTooltip('Edit Family').first);
      await tester.pumpAndSettle();

      // Verify Edit Family dialog opens
      expect(find.text('Edit Royal Family'), findsOneWidget);
      expect(find.text('Update family name:'), findsOneWidget);
      expect(find.text('Save Changes'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    });

    testWidgets(
        'Adding a new family shows it uniformly under Queendom Families without Custom label',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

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

      expect(find.text('QUEENDOM FAMILIES (13)'), findsOneWidget);
      expect(find.text('Custom'), findsNothing);
      expect(find.text('Default'), findsNothing);
      expect(find.textContaining('CUSTOM FAMILIES'), findsNothing);

      // Add a brand-new family name
      await tester.tap(find.text('Add New Royal Family'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Celestial');
      await tester.tap(find.text('Save Family'));
      await tester.pumpAndSettle();

      // New family sits directly in the unified QUEENDOM FAMILIES list without a Custom category
      expect(find.text('QUEENDOM FAMILIES (14)'), findsOneWidget);
      expect(find.textContaining('CUSTOM FAMILIES'), findsNothing);
      expect(find.text('Custom'), findsNothing);
      expect(find.text('Default'), findsNothing);
      expect(find.text('Aura'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Celestial'),
        200,
        scrollable: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      );
      expect(find.text('Celestial'), findsOneWidget);
    });

    testWidgets(
        'User-added categories appear uniformly under Queendom Categories without Custom label',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: QueendomManagementScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('QUEENDOM CATEGORIES (14)'), findsOneWidget);
      expect(find.textContaining('CUSTOM CATEGORIES'), findsNothing);
      expect(find.text('Custom'), findsNothing);
      expect(find.text('Default'), findsNothing);

      await tester.tap(find.text('Add New Category / Position'));
      await tester.pumpAndSettle();

      final textFields = find.byType(TextField);
      await tester.enterText(textFields.at(0), 'Valkyrie');
      await tester.enterText(textFields.at(1), 'Valkyries');
      await tester.tap(find.text('Save Category'));
      await tester.pumpAndSettle();

      expect(find.text('QUEENDOM CATEGORIES (15)'), findsOneWidget);
      expect(find.textContaining('CUSTOM CATEGORIES'), findsNothing);
      expect(find.text('Custom'), findsNothing);
      expect(find.text('Default'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Valkyries'),
        200,
        scrollable: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      );
      expect(find.text('Valkyries'), findsOneWidget);
    });

    test(
        'Discovers existing group families (e.g. Celestia) and respects explicit deletions',
        () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(queendomCustomizationProvider.notifier);

      // Merging discovered families imports Celestia once and skips None/empty/dupes
      await notifier.mergeDiscoveredFamilies([
        null,
        '',
        'None',
        'celestia',
        'CELESTIA',
        'Aura',
      ]);
      expect(
        container.read(queendomCustomizationProvider).allFamilies.contains('Celestia'),
        isTrue,
      );
      expect(
        container
            .read(queendomCustomizationProvider)
            .families
            .where((f) => f.toLowerCase() == 'celestia')
            .length,
        1,
      );

      // Explicit deletion suppresses auto-rediscovery from existing groups
      await notifier.deleteFamily('Celestia');
      expect(
        container.read(queendomCustomizationProvider).allFamilies.contains('Celestia'),
        isFalse,
      );
      await notifier.mergeDiscoveredFamilies(['Celestia']);
      expect(
        container.read(queendomCustomizationProvider).allFamilies.contains('Celestia'),
        isFalse,
      );

      // Explicit re-addition clears suppression cleanly
      final reAdd = await notifier.addFamily('Celestia');
      expect(reAdd.success, isTrue);
      expect(
        container.read(queendomCustomizationProvider).allFamilies.contains('Celestia'),
        isTrue,
      );
    });

  });

  group('Queendom Family Recovery from Hive Group Cache', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('queendom_fam_hive_');
      Hive.init(tempDir.path);
      final box = await Hive.openBox('groups_cache');
      await box.put('groups_pooja', [
        {
          'groupId': 'grp_celestia_1',
          'name': 'Disha',
          'family': 'Celestia',
          'position': 'Goddess',
        },
      ]);
    });

    tearDown(() async {
      await Hive.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    testWidgets(
        'QueendomManagementScreen recovers Celestia from cached groups even if SharedPreferences only had defaults',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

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

      expect(find.text('QUEENDOM FAMILIES (14)'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Celestia'),
        200,
        scrollable: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      );
      expect(find.text('Celestia'), findsOneWidget);
    });
  });
}
