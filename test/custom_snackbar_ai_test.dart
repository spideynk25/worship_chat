import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/background_task_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/ai_chat_bubble_card.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_avatar.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_floating_overlay.dart';

class _FakeAiSettingsNotifier extends AiAssistantSettingsNotifier {
  final AiAssistantSettings initial;

  _FakeAiSettingsNotifier(this.initial);

  @override
  AiAssistantSettings build() => initial;
}

Future<void> _pumpSnackBarHarness(
  WidgetTester tester, {
  AiAssistantSettings? scopedSettings,
  void Function(BuildContext context)? onTrigger,
  Size viewportSize = const Size(400, 800),
}) async {
  tester.view.physicalSize = viewportSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  late BuildContext capturedContext;

  final app = MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) {
          capturedContext = context;
          return Center(
            child: ElevatedButton(
              onPressed: () {
                if (onTrigger != null) {
                  onTrigger(context);
                } else {
                  AppSnackBar.success(context, 'Task copied');
                }
              },
              child: const Text('Trigger'),
            ),
          );
        },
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
  expect(capturedContext.mounted, isTrue);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    aiCompanionEnabledNotifier.value = true;
    aiCompanionCharacterNotifier.value = AiCharacterId.sakura;
    BackgroundTaskService.instance.resetForTests();
    AiLiveTaskController.instance.resetForTests();
    AiCompanionOverlayController.instance.resetForTests();
  });

  tearDown(() {
    aiCompanionEnabledNotifier.value = true;
    aiCompanionCharacterNotifier.value = AiCharacterId.sakura;
    BackgroundTaskService.instance.resetForTests();
    AiLiveTaskController.instance.resetForTests();
    AiCompanionOverlayController.instance.resetForTests();
  });

  group('AppSnackBar AI companion voice & avatar', () {
    testWidgets('renders each AI companion with her avatar, persona voice, and exact message', (
      tester,
    ) async {
      final expectations = <AiCharacterId, String>{
        AiCharacterId.sakura: '🖤 Sakura says • All set!',
        AiCharacterId.hinata: '🖤 Hinata says • All done for you...',
        AiCharacterId.nami: '🖤 Nami says • Handled smoothly!',
        AiCharacterId.makima: '🖤 Makima says • Taken care of.',
      };

      for (final entry in expectations.entries) {
        final characterId = entry.key;
        final expectedHeader = entry.value;
        final profile = aiCharacterById(characterId);

        aiCompanionCharacterNotifier.value = characterId;
        await _pumpSnackBarHarness(tester);

        await tester.tap(find.text('Trigger'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          find.byKey(Key('app_snackbar_ai_card_${characterId.name}')),
          findsOneWidget,
        );
        expect(
          find.byKey(Key('app_snackbar_ai_avatar_${characterId.name}')),
          findsOneWidget,
        );
        expect(find.text(expectedHeader), findsOneWidget);
        expect(find.text(profile.sanctuaryRole), findsOneWidget);
        expect(find.text('Task copied'), findsOneWidget);
        expect(find.textContaining('🌸'), findsNothing);
        expect(find.textContaining('🍊'), findsNothing);
        expect(find.textContaining('🦊'), findsNothing);
        expect(find.textContaining('💜'), findsNothing);

        final imageWidget = tester.widget<Image>(
          find.byKey(ValueKey('snackbar_${profile.assetPath}')),
        );
        final imageProvider = imageWidget.image;
        final resolvedAsset = imageProvider is ResizeImage
            ? imageProvider.imageProvider as AssetImage
            : imageProvider as AssetImage;
        expect(resolvedAsset.assetName, profile.assetPath);
      }
    });

    testWidgets('updates live when character changes or AI companion is disabled', (
      tester,
    ) async {
      await _pumpSnackBarHarness(tester);
      await tester.tap(find.text('Trigger'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byKey(const Key('app_snackbar_ai_card_sakura')), findsOneWidget);
      expect(find.text('🖤 Sakura says • All set!'), findsOneWidget);

      aiCompanionCharacterNotifier.value = AiCharacterId.hinata;
      await tester.pump();
      expect(find.byKey(const Key('app_snackbar_ai_card_hinata')), findsOneWidget);
      expect(find.text('🖤 Hinata says • All done for you...'), findsOneWidget);

      aiCompanionEnabledNotifier.value = false;
      await tester.pump();
      expect(find.byKey(const Key('app_snackbar_neutral_card')), findsOneWidget);
      expect(find.text('Task copied'), findsOneWidget);
      expect(find.textContaining('says'), findsNothing);
    });

    testWidgets('respects ProviderScope aiAssistantSettingsProvider overrides', (
      tester,
    ) async {
      await _pumpSnackBarHarness(
        tester,
        scopedSettings: const AiAssistantSettings(
          enabled: true,
          character: AiCharacterId.makima,
        ),
        onTrigger: (ctx) {
          AppSnackBar.error(ctx, 'Failed to sync backup');
        },
      );

      await tester.tap(find.text('Trigger'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byKey(const Key('app_snackbar_ai_card_makima')), findsOneWidget);
      expect(
        find.text('🖤 Makima says • Needs your attention.'),
        findsOneWidget,
      );
      expect(find.text('Fuck Toy of Queen Rashmika'), findsOneWidget);
      expect(find.text('Failed to sync backup'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await _pumpSnackBarHarness(
        tester,
        scopedSettings: const AiAssistantSettings(
          enabled: false,
          character: AiCharacterId.makima,
        ),
      );
      await tester.tap(find.text('Trigger'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('app_snackbar_neutral_card')), findsOneWidget);
    });

    testWidgets('preserves explicit title, action callback, showSnackBar utility, and tight 320px width', (
      tester,
    ) async {
      aiCompanionCharacterNotifier.value = AiCharacterId.nami;
      var actionPressed = false;

      await _pumpSnackBarHarness(
        tester,
        viewportSize: const Size(320, 568),
        onTrigger: (ctx) {
          showSnackBar(
            context: ctx,
            content: 'Delivered a rather long royal status confirmation message to the chat room.',
            title: 'Wallpaper Updated',
            actionLabel: 'View Chat',
            onAction: () => actionPressed = true,
          );
        },
      );

      await tester.tap(find.text('Trigger'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(tester.takeException(), isNull);
      expect(find.text('🖤 Nami says'), findsOneWidget);
      expect(find.text('Fuck Toy of Queen Pooja'), findsOneWidget);
      expect(find.text('Wallpaper Updated'), findsOneWidget);
      expect(
        find.text(
          'Delivered a rather long royal status confirmation message to the chat room.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('View Chat'));
      await tester.pump();
      expect(actionPressed, isTrue);
    });

    testWidgets('renders realistic speech bubble and live gallery/wish progression inside AppSnackBar', (
      tester,
    ) async {
      aiCompanionCharacterNotifier.value = AiCharacterId.nami;

      await _pumpSnackBarHarness(
        tester,
        viewportSize: const Size(320, 640),
        onTrigger: (ctx) => AppSnackBar.liveProgress(ctx),
      );

      AiLiveTaskController.instance.startOrUpdate(
        const AiLiveTaskState(
          taskId: 401,
          kind: AiLiveTaskKind.galleryUpload,
          title: 'Uploading to Gallery',
          message: 'Uploading photo 2 of 4...',
          progress: 180,
          maxProgress: 400,
          currentItemLabel: 'Photo 2 of 4',
          targetLabel: 'Queen Pooja Sanctuary',
          bytesSent: 1572864,
          totalBytes: 3145728,
        ),
      );

      await tester.tap(find.text('Trigger'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(tester.takeException(), isNull);
      expect(find.byType(AiBubbleProfileAvatar), findsOneWidget);
      expect(find.byType(AiSpeechBubbleCard), findsOneWidget);
      expect(find.text('Uploading to Gallery'), findsOneWidget);
      expect(find.text('Uploading photo 2 of 4...'), findsOneWidget);
      expect(find.text('Photo 2 of 4'), findsOneWidget);
      expect(find.text('1.5 / 3.0 MB'), findsOneWidget);
      expect(find.text('45%'), findsOneWidget);
      expect(find.text('live'), findsOneWidget);

      // Update live to wish progression and completion
      AiLiveTaskController.instance.startOrUpdate(
        const AiLiveTaskState(
          taskId: 402,
          kind: AiLiveTaskKind.wish,
          title: 'Wishing Queens',
          message: 'Wishing Queen Rashmika (3/4)...',
          progress: 3,
          maxProgress: 4,
          currentItemLabel: 'Queen Rashmika',
          targetLabel: 'Queens',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(tester.takeException(), isNull);
      expect(find.text('Wishing Queens'), findsOneWidget);
      expect(find.text('Wishing Queen Rashmika (3/4)...'), findsOneWidget);
      expect(find.text('75%'), findsOneWidget);

      AiLiveTaskController.instance.complete(
        402,
        title: 'Wishing Queens',
        message: 'Sent royal wishes to 4 mistresses!',
        success: true,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('done'), findsOneWidget);
    });
  });

  group('AiCompanionFloatingOverlay near-profile bubble & overflow protection', () {
    test('computeFloatingBubblePlacement stays strictly inside safe bounds across every quadrant and keyboard state', () {
      const screen = Size(320, 568);
      const safePad = EdgeInsets.only(top: 24, bottom: 16);

      final testRects = <String, Rect>{
        'topLeft': const Rect.fromLTWH(8, 32, 58, 58),
        'topRight': const Rect.fromLTWH(254, 32, 58, 58),
        'bottomLeft': const Rect.fromLTWH(8, 486, 58, 58),
        'bottomRight': const Rect.fromLTWH(254, 486, 58, 58),
        'center': const Rect.fromLTWH(131, 255, 58, 58),
      };

      for (final entry in testRects.entries) {
        final p = computeFloatingBubblePlacement(
          screen: screen,
          safePadding: safePad,
          keyboardBottom: 0,
          avatarRect: entry.value,
        );
        expect(p.maxWidth, greaterThanOrEqualTo(186.0), reason: entry.key);
        expect(p.maxHeight, greaterThanOrEqualTo(56.0), reason: entry.key);
        if (p.left != null) {
          expect(p.left!, greaterThanOrEqualTo(8.0), reason: entry.key);
          expect(
            p.left! + p.maxWidth,
            lessThanOrEqualTo(screen.width - 8.0 + 0.01),
            reason: entry.key,
          );
        }
        if (p.right != null) {
          expect(p.right!, greaterThanOrEqualTo(8.0), reason: entry.key);
          expect(
            screen.width - p.right! - p.maxWidth,
            greaterThanOrEqualTo(8.0 - 0.01),
            reason: entry.key,
          );
        }
        if (p.top != null) {
          expect(p.top!, greaterThanOrEqualTo(safePad.top + 8.0), reason: entry.key);
          expect(
            p.top! + p.maxHeight,
            lessThanOrEqualTo(screen.height - safePad.bottom - 8.0 + 0.01),
            reason: entry.key,
          );
        }
        if (p.bottom != null) {
          expect(p.bottom!, greaterThanOrEqualTo(8.0), reason: entry.key);
          expect(
            screen.height - p.bottom! - p.maxHeight,
            greaterThanOrEqualTo(safePad.top + 8.0 - 0.01),
            reason: entry.key,
          );
        }
      }

      // Center avatar forces top/bottom stack placement with upward tail
      final centerPlacement = computeFloatingBubblePlacement(
        screen: screen,
        safePadding: EdgeInsets.zero,
        keyboardBottom: 160,
        avatarRect: const Rect.fromLTWH(131, 180, 58, 58),
      );
      expect(
        centerPlacement.tailDirection,
        anyOf(AiBubbleTailDirection.bottom, AiBubbleTailDirection.top),
      );
    });

    testWidgets('shows live progression bubble near dragged floating profile without pixel overflow in every corner & center', (
      tester,
    ) async {
      final positions = <({String label, double x, double y, AiBubbleTailDirection expectedTail})>[
        (label: 'top-left', x: 0.0, y: 0.0, expectedTail: AiBubbleTailDirection.left),
        (label: 'top-right', x: 1.0, y: 0.0, expectedTail: AiBubbleTailDirection.right),
        (label: 'bottom-left', x: 0.0, y: 1.0, expectedTail: AiBubbleTailDirection.left),
        (label: 'bottom-right', x: 1.0, y: 1.0, expectedTail: AiBubbleTailDirection.right),
        (label: 'center-upper', x: 0.5, y: 0.45, expectedTail: AiBubbleTailDirection.top),
        (label: 'center-lower', x: 0.5, y: 0.58, expectedTail: AiBubbleTailDirection.bottom),
      ];

      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final pos in positions) {
        SharedPreferences.setMockInitialValues({
          'worship_ai_floating_pos_v1': jsonEncode({'x': pos.x, 'y': pos.y}),
        });

        AiLiveTaskController.instance.startOrUpdate(
          const AiLiveTaskState(
            taskId: 88,
            kind: AiLiveTaskKind.wish,
            title: 'Wishing Aura Elixiria Goddesses',
            message: 'Wishing Aura Elixiria Goddess Pooja (3/8)...',
            progress: 3,
            maxProgress: 8,
            currentItemLabel: 'Aura Elixiria Goddess Pooja',
            targetLabel: 'Aura Elixiria Goddesses Sanctuary',
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              aiAssistantSettingsProvider.overrideWith(
                () => _FakeAiSettingsNotifier(
                  const AiAssistantSettings(
                    enabled: true,
                    character: AiCharacterId.nami,
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              builder: (context, child) => AiCompanionFloatingOverlay(
                child: child ?? const SizedBox.shrink(),
              ),
              home: const Scaffold(
                body: Center(child: Text('Gallery Screen')),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));

        expect(tester.takeException(), isNull, reason: pos.label);
        final bubbleFinder = find.byKey(const Key('ai_floating_chat_bubble'));
        expect(bubbleFinder, findsOneWidget, reason: pos.label);

        final bubbleRect = tester.getRect(bubbleFinder);
        expect(bubbleRect.left, greaterThanOrEqualTo(0.0), reason: pos.label);
        expect(bubbleRect.right, lessThanOrEqualTo(320.0), reason: pos.label);
        expect(bubbleRect.top, greaterThanOrEqualTo(0.0), reason: pos.label);
        expect(bubbleRect.bottom, lessThanOrEqualTo(568.0), reason: pos.label);

        final card = tester.widget<AiSpeechBubbleCard>(find.byType(AiSpeechBubbleCard));
        expect(card.tailDirection, pos.expectedTail, reason: pos.label);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });

    testWidgets(
      'merges AppSnackBar toast directly onto floating AI avatar without spawning a separate SnackBar or duplicate avatar image',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'worship_ai_floating_pos_v1': jsonEncode({'x': 1.0, 'y': 0.8}),
        });
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var undoTapped = false;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              aiAssistantSettingsProvider.overrideWith(
                () => _FakeAiSettingsNotifier(
                  const AiAssistantSettings(
                    enabled: true,
                    character: AiCharacterId.sakura,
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
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Builder(
                        builder: (ctx) => ElevatedButton(
                          onPressed: () => AppSnackBar.success(
                            ctx,
                            'Task copied',
                            actionLabel: 'Undo',
                            onAction: () => undoTapped = true,
                          ),
                          child: const Text('Show Toast'),
                        ),
                      ),
                      Builder(
                        builder: (ctx) => ElevatedButton(
                          onPressed: () =>
                              AppSnackBar.error(ctx, 'Upload failed'),
                          child: const Text('Show Error'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));

        await tester.tap(find.text('Show Toast'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(tester.takeException(), isNull);
        expect(find.byType(SnackBar), findsNothing);
        expect(find.byType(AiBubbleProfileAvatar), findsNothing);
        expect(find.byType(AiCompanionAvatar), findsOneWidget);
        expect(find.byKey(const Key('ai_floating_chat_bubble')), findsOneWidget);
        expect(find.byType(AiSpeechBubbleCard), findsOneWidget);
        expect(find.text('Task copied'), findsOneWidget);
        expect(
          tester.widget<AiCompanionAvatar>(find.byType(AiCompanionAvatar)).mood,
          AiCompanionAvatarMood.excited,
        );

        await tester.tap(find.text('Undo'));
        await tester.pump();
        expect(undoTapped, isTrue);
        expect(find.byKey(const Key('ai_floating_chat_bubble')), findsNothing);

        await tester.tap(find.text('Show Error'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byType(SnackBar), findsNothing);
        expect(find.byType(AiBubbleProfileAvatar), findsNothing);
        expect(find.byType(AiCompanionAvatar), findsOneWidget);
        expect(find.text('Upload failed'), findsOneWidget);
        expect(
          tester.widget<AiCompanionAvatar>(find.byType(AiCompanionAvatar)).mood,
          AiCompanionAvatarMood.concerned,
        );

        AiLiveTaskController.instance.resetForTests();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'renders APK update and duplicate scan live progress inside floating companion speech bubble',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'worship_ai_floating_pos_v1': jsonEncode({'x': 1.0, 'y': 0.85}),
        });
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              aiAssistantSettingsProvider.overrideWith(
                () => _FakeAiSettingsNotifier(
                  const AiAssistantSettings(
                    enabled: true,
                    character: AiCharacterId.sakura,
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              builder: (context, child) => AiCompanionFloatingOverlay(
                child: child ?? const SizedBox.shrink(),
              ),
              home: const Scaffold(
                body: Center(child: Text('Update Host')),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));

        // 1. APK update download live progress
        AiLiveTaskController.instance.startOrUpdate(
          const AiLiveTaskState(
            taskId: 801,
            kind: AiLiveTaskKind.appUpdate,
            title: 'Downloading Update',
            message: 'Downloading v1.0.13...',
            progress: 50,
            maxProgress: 100,
            currentItemLabel: 'Worship Chat APK',
            targetLabel: 'v1.0.13',
            bytesSent: 5242880,
            totalBytes: 10485760,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('ai_floating_progress_bubble_801')), findsOneWidget);
        expect(find.text('🖤 Sakura says • Updating...'), findsOneWidget);
        expect(find.text('Downloading Update'), findsOneWidget);
        expect(find.text('5.0 / 10.0 MB'), findsOneWidget);
        expect(find.text('50%'), findsOneWidget);

        // 2. Duplicate scan live progress
        AiLiveTaskController.instance.startOrUpdate(
          const AiLiveTaskState(
            taskId: 802,
            kind: AiLiveTaskKind.duplicateScan,
            title: 'Scanning Duplicates',
            message: 'Comparing 40 gallery photos...',
            progress: 20,
            maxProgress: 40,
            currentItemLabel: '3 groups found',
            targetLabel: 'All Galleries',
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('ai_floating_progress_bubble_802')), findsOneWidget);
        expect(find.text('🖤 Sakura says • Scanning...'), findsOneWidget);
        expect(find.text('Scanning Duplicates'), findsOneWidget);
        expect(find.text('50%'), findsOneWidget);

        AiLiveTaskController.instance.complete(
          802,
          title: 'Duplicate Scan Complete',
          message: 'Found 3 duplicate groups.',
          success: true,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.text('🖤 Sakura says • All set!'), findsOneWidget);
        expect(find.text('100%'), findsOneWidget);

        // Advance past linger auto-dismiss timer so test tears down cleanly
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'wishing progression keeps app child & avatar rebuild-free, deduplicates identical states, and locks bubble width',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'worship_ai_floating_pos_v1': jsonEncode({'x': 1.0, 'y': 0.85}),
        });
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        int childBuildCount = 0;
        final stableChild = Builder(
          builder: (context) {
            childBuildCount++;
            return const Scaffold(
              body: Center(child: Text('Queendom Host')),
            );
          },
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              aiAssistantSettingsProvider.overrideWith(
                () => _FakeAiSettingsNotifier(
                  const AiAssistantSettings(
                    enabled: true,
                    character: AiCharacterId.sakura,
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              builder: (context, child) => AiCompanionFloatingOverlay(
                child: child ?? const SizedBox.shrink(),
              ),
              home: stableChild,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final baselineChildBuilds = childBuildCount;

        // Deduplication check: identical task states only fire listener once.
        int notifierTicks = 0;
        void tickCounter() => notifierTicks++;
        AiLiveTaskController.instance.activeTaskNotifier.addListener(tickCounter);
        addTearDown(
          () => AiLiveTaskController.instance.activeTaskNotifier
              .removeListener(tickCounter),
        );

        const initialWish = AiLiveTaskState(
          taskId: 901,
          kind: AiLiveTaskKind.wish,
          title: 'Wishing Queens',
          message: 'Wishing Anu (1/4)...',
          progress: 0,
          maxProgress: 4,
          currentItemLabel: 'Anu',
          targetLabel: 'Queens',
        );
        AiLiveTaskController.instance.startOrUpdate(initialWish);
        AiLiveTaskController.instance.startOrUpdate(initialWish);
        expect(notifierTicks, 1);

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        final firstWidth = tester
            .getSize(find.byKey(const Key('ai_floating_progress_bubble_901')))
            .width;

        // Push a long mistress name step
        AiLiveTaskController.instance.startOrUpdate(
          const AiLiveTaskState(
            taskId: 901,
            kind: AiLiveTaskKind.wish,
            title: 'Wishing Queens',
            message: 'Wishing Aura Elixiria Goddess Rashmika Mandanna Sanctuary (2/4)...',
            progress: 2,
            maxProgress: 4,
            currentItemLabel: 'Aura Elixiria Goddess Rashmika Mandanna Sanctuary',
            targetLabel: 'Queens',
            previewUrl: 'https://example.com/queen.jpg',
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 160));

        final secondWidth = tester
            .getSize(find.byKey(const Key('ai_floating_progress_bubble_901')))
            .width;

        // App child did not rebuild across wish ticks; bubble width stayed locked.
        expect(childBuildCount, baselineChildBuilds);
        expect(secondWidth, closeTo(firstWidth, 0.5));
        expect(tester.takeException(), isNull);

        AiLiveTaskController.instance.complete(
          901,
          title: 'Wishing Queens',
          message: 'Sent royal wishes to Queens',
          success: true,
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  });
}
