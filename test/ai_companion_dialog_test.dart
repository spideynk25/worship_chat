import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/ai_chat_bubble_card.dart';
import 'package:worship_chat/common/widgets/ai_companion_dialog.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_avatar.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_floating_overlay.dart';
import 'package:worship_chat/features/chat/widgets/delete_message_dialog.dart';
import 'package:worship_chat/features/dashboard/widgets/task_item_actions_helper.dart';

class _FakeAiSettingsNotifier extends AiAssistantSettingsNotifier {
  final AiAssistantSettings initial;

  _FakeAiSettingsNotifier(this.initial);

  @override
  AiAssistantSettings build() => initial;
}

Future<void> _pumpDialogHost(
  WidgetTester tester, {
  required Widget Function(BuildContext context) dialogBuilder,
  AiAssistantSettings? scopedSettings,
  Size viewportSize = const Size(400, 800),
  EdgeInsets viewInsets = EdgeInsets.zero,
  void Function(Object? result)? onResult,
}) async {
  tester.view.physicalSize = viewportSize;
  tester.view.devicePixelRatio = 1.0;
  tester.view.viewInsets = FakeViewPadding(
    left: viewInsets.left,
    top: viewInsets.top,
    right: viewInsets.right,
    bottom: viewInsets.bottom,
  );
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);

  final app = MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: ElevatedButton(
            onPressed: () async {
              final res = await showDialog<dynamic>(
                context: context,
                builder: dialogBuilder,
              );
              onResult?.call(res);
            },
            child: const Text('Open Popup'),
          ),
        ),
      ),
    ),
  );

  if (scopedSettings != null) {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiAssistantSettingsProvider.overrideWith(
            () => _FakeAiSettingsNotifier(scopedSettings),
          ),
        ],
        child: app,
      ),
    );
  } else {
    await tester.pumpWidget(app);
  }
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    aiCompanionEnabledNotifier.value = true;
    aiCompanionCharacterNotifier.value = AiCharacterId.sakura;
    AiLiveTaskController.instance.resetForTests();
    AiCompanionOverlayController.instance.resetForTests();
  });

  tearDown(() {
    aiCompanionEnabledNotifier.value = true;
    aiCompanionCharacterNotifier.value = AiCharacterId.sakura;
    AiLiveTaskController.instance.resetForTests();
    AiCompanionOverlayController.instance.resetForTests();
  });

  group('AiAlertDialog & merged AI companion popups', () {
    testWidgets('renders each AI companion avatar, voice cue, and Queen role badge', (
      tester,
    ) async {
      final expectedDestructiveCues = <AiCharacterId, String>{
        AiCharacterId.sakura: '🖤 Sakura asks • Just making sure!',
        AiCharacterId.hinata: '🖤 Hinata asks • May I check with you?',
        AiCharacterId.nami: '🖤 Nami asks • Want to be sure first!',
        AiCharacterId.makima: '🖤 Makima asks • Please confirm first.',
      };

      for (final entry in expectedDestructiveCues.entries) {
        final characterId = entry.key;
        final profile = aiCharacterById(characterId);
        aiCompanionCharacterNotifier.value = characterId;

        await _pumpDialogHost(
          tester,
          dialogBuilder: (ctx) => AiAlertDialog(
            title: const Text('Delete Subtask?'),
            content: const Text('Remove "Prepare crown" permanently?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        );

        await tester.tap(find.text('Open Popup'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(Key('app_dialog_ai_card_${characterId.name}')),
          findsOneWidget,
        );
        expect(
          find.byKey(Key('app_dialog_ai_avatar_${characterId.name}')),
          findsOneWidget,
        );
        expect(find.text(entry.value), findsOneWidget);
        expect(find.text(profile.sanctuaryRole), findsOneWidget);
        expect(find.text('Delete Subtask?'), findsOneWidget);
        expect(find.textContaining('🌸'), findsNothing);
        expect(find.textContaining('🍊'), findsNothing);
        expect(find.textContaining('🦊'), findsNothing);
        expect(find.textContaining('💜'), findsNothing);

        final imageWidget = tester.widget<Image>(
          find.byKey(ValueKey('dialog_${profile.assetPath}')),
        );
        final resolvedAsset = imageWidget.image is ResizeImage
            ? (imageWidget.image as ResizeImage).imageProvider as AssetImage
            : imageWidget.image as AssetImage;
        expect(resolvedAsset.assetName, profile.assetPath);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('uses loving wish cue for wishing confirmation and honors Riverpod ProviderScope character', (
      tester,
    ) async {
      await _pumpDialogHost(
        tester,
        scopedSettings: const AiAssistantSettings(
          enabled: true,
          character: AiCharacterId.nami,
        ),
        dialogBuilder: (ctx) => AiAlertDialog(
          accentColor: const Color(0xFFFFD700),
          badgeIcon: Icons.favorite_rounded,
          title: const Text('Wish All Queen Pooja?'),
          content: const Text(
            'Send royal devotion wishes to all 4 mistresses in Queen Pooja?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Wish All'),
            ),
          ],
        ),
      );

      await tester.tap(find.text('Open Popup'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('app_dialog_ai_card_nami')), findsOneWidget);
      expect(find.text('🖤 Nami asks • Send these royal wishes?'), findsOneWidget);
      expect(find.text('Fuck Toy of Queen Pooja'), findsOneWidget);
      expect(find.text('Wish All Queen Pooja?'), findsOneWidget);
    });

    testWidgets('showTaskDeleteConfirmDialog returns confirmed choice with AI avatar popup', (
      tester,
    ) async {
      bool? deletedChoice;
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  deletedChoice = await showTaskDeleteConfirmDialog(
                    context,
                    dialogTitle: 'Delete Subtask?',
                    message: 'Are you sure you want to delete this subtask?',
                  );
                },
                child: const Text('Delete Subtask'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Delete Subtask'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('app_dialog_ai_avatar_sakura')), findsOneWidget);
      expect(find.text('🖤 Sakura asks • Just making sure!'), findsOneWidget);

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(deletedChoice, isTrue);
    });

    testWidgets('DeleteMessageDialog renders inside AiCompanionDialogFrame and triggers action', (
      tester,
    ) async {
      var deletedForEveryone = false;
      aiCompanionCharacterNotifier.value = AiCharacterId.makima;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  DeleteMessageDialog.show(
                    context: context,
                    isMyMessage: true,
                    onDeleteForMe: () {},
                    onDeleteForEveryone: () => deletedForEveryone = true,
                  );
                },
                child: const Text('Trigger Delete Message'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Trigger Delete Message'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('app_dialog_ai_card_makima')), findsOneWidget);
      expect(find.text('🖤 Makima asks • Which delete option?'), findsOneWidget);
      expect(find.text('Delete for everyone'), findsOneWidget);

      await tester.tap(find.text('Delete for everyone'));
      await tester.pumpAndSettle();
      expect(deletedForEveryone, isTrue);
    });

    testWidgets('falls back to neutral card when AI is disabled and switches live', (
      tester,
    ) async {
      await _pumpDialogHost(
        tester,
        dialogBuilder: (ctx) => AiAlertDialog(
          title: const Text('Sign Out'),
          content: const Text('Are you sure you want to log out?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
          ],
        ),
      );

      await tester.tap(find.text('Open Popup'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app_dialog_ai_card_sakura')), findsOneWidget);

      aiCompanionCharacterNotifier.value = AiCharacterId.hinata;
      await tester.pump();
      expect(find.byKey(const Key('app_dialog_ai_card_hinata')), findsOneWidget);

      aiCompanionEnabledNotifier.value = false;
      await tester.pump();
      expect(find.byKey(const Key('app_dialog_neutral_card')), findsOneWidget);
      expect(find.byKey(const Key('app_dialog_ai_avatar_hinata')), findsNothing);
    });

    testWidgets('never overflows on narrow 320px viewports with keyboard insets and long content', (
      tester,
    ) async {
      final errors = <FlutterErrorDetails>[];
      final originalOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        errors.add(details);
        originalOnError?.call(details);
      };
      try {
        await _pumpDialogHost(
          tester,
          viewportSize: const Size(320, 568),
          viewInsets: const EdgeInsets.only(bottom: 220),
          dialogBuilder: (ctx) => AiAlertDialog(
            title: const Text(
              'Very Long Confirmation Title For Narrow Device Testing Without Overflow',
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Line 1 — Please verify every detail carefully before confirming this action across your Queendom gallery.',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: TextEditingController(text: 'Celestia'),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Line 2 — Extra tall explanation text so scrolling activates cleanly when the keyboard is open.',
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel Action'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Secondary Action'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Confirm Long Button'),
              ),
            ],
          ),
        );

        await tester.tap(find.text('Open Popup'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('app_dialog_ai_card_sakura')), findsOneWidget);
        expect(errors, isEmpty);
      } finally {
        FlutterError.onError = originalOnError;
      }
    });

    testWidgets(
      'docks single floating AI avatar onto open dialog without spawning a second avatar image',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'worship_ai_floating_pos_v1': jsonEncode({'x': 1.0, 'y': 0.88}),
        });
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var deletedForEveryone = false;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              aiAssistantSettingsProvider.overrideWith(
                () => _FakeAiSettingsNotifier(
                  const AiAssistantSettings(
                    enabled: true,
                    character: AiCharacterId.makima,
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              builder: (context, child) => AiCompanionFloatingOverlay(
                child: child ?? const SizedBox.shrink(),
              ),
              home: Scaffold(
                body: Center(
                  child: Builder(
                    builder: (context) => ElevatedButton(
                      onPressed: () {
                        DeleteMessageDialog.show(
                          context: context,
                          isMyMessage: true,
                          onDeleteForMe: () {},
                          onDeleteForEveryone: () =>
                              deletedForEveryone = true,
                        );
                      },
                      child: const Text('Trigger Merged Dialog'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));

        final floatingFinder =
            find.byKey(const Key('ai_floating_avatar_button'));
        final initialCenter = tester.getCenter(floatingFinder);

        await tester.tap(find.text('Trigger Merged Dialog'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 260));

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('app_dialog_ai_card_makima')), findsOneWidget);
        expect(find.byType(AiBubbleProfileAvatar), findsNothing);
        expect(find.byKey(const Key('app_dialog_ai_avatar_makima')), findsNothing);
        expect(find.byType(AiCompanionAvatar), findsOneWidget);
        expect(
          tester.widget<AiCompanionAvatar>(find.byType(AiCompanionAvatar)).mood,
          AiCompanionAvatarMood.concerned,
        );

        final cardTopLeft = tester.getTopLeft(
          find.byKey(const Key('app_dialog_ai_card_makima')),
        );
        final dockedCenter = tester.getCenter(floatingFinder);
        expect(dockedCenter, isNot(equals(initialCenter)));
        expect(dockedCenter.dx, closeTo(cardTopLeft.dx + 14.5 + 29.0, 2.5));
        expect(dockedCenter.dy, closeTo(cardTopLeft.dy - 23.5 + 29.0, 2.5));

        await tester.tap(find.text('Delete for everyone'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 260));
        expect(deletedForEveryone, isTrue);
        expect(
          AiLiveTaskController.instance.activeDialogAnchorNotifier.value,
          isNull,
        );
        final restoredCenter = tester.getCenter(floatingFinder);
        expect(restoredCenter.dx, closeTo(initialCenter.dx, 2.5));
        expect(restoredCenter.dy, closeTo(initialCenter.dy, 2.5));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  });
}
