import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/providers/message_reply_provider.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/background_task_service.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_floating_overlay.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/features/group/utils/queendom_group_helper.dart';
import 'package:worship_chat/models/group.dart';

class _FakeAiSettingsNotifier extends AiAssistantSettingsNotifier {
  final AiAssistantSettings initial;

  _FakeAiSettingsNotifier(this.initial);

  @override
  AiAssistantSettings build() => initial;
}

class _CountingHost extends StatefulWidget {
  final void Function() onBuild;
  final Widget child;

  const _CountingHost({
    required this.onBuild,
    required this.child,
  });

  @override
  State<_CountingHost> createState() => _CountingHostState();
}

class _CountingHostState extends State<_CountingHost> {
  @override
  Widget build(BuildContext context) {
    widget.onBuild();
    return widget.child;
  }
}

class _StubGroupController extends Fake implements GroupController {
  final List<String> wishedGroupIds = [];

  @override
  Future<void> sendTextMessage(
    BuildContext context,
    String text,
    String groupId,
    String messageType,
    dynamic file,
    List<String> fcmToken,
    List<String> receiverIds,
    String groupName,
    String type, {
    String? mediaGroupId,
    MessageReply? messageReplyOverride,
    bool clearReply = false,
    bool sendNotification = true,
  }) async {
    wishedGroupIds.add(groupId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final List<MethodCall> notificationCalls = [];

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'worship_ai_floating_pos_v1': jsonEncode({'x': 1.0, 'y': 0.85}),
    });
    aiCompanionEnabledNotifier.value = true;
    aiCompanionCharacterNotifier.value = AiCharacterId.sakura;
    BackgroundTaskService.instance.resetForTests();
    AiLiveTaskController.instance.resetForTests();
    AiCompanionOverlayController.instance.resetForTests();
    notificationCalls.clear();
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    AppCapabilities.resetForTests();
    BackgroundTaskService.instance.resetForTests();
    AiLiveTaskController.instance.resetForTests();
    AiCompanionOverlayController.instance.resetForTests();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('worship_chat/device'),
      null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      null,
    );
  });

  group('Smooth Live Wish Progression & Rebuild Isolation', () {
    test(
      'AiLiveTaskState equality prevents duplicate listener notifications',
      () {
        int ticks = 0;
        void listener() => ticks++;
        AiLiveTaskController.instance.activeTaskNotifier.addListener(listener);
        addTearDown(
          () => AiLiveTaskController.instance.activeTaskNotifier
              .removeListener(listener),
        );

        const state = AiLiveTaskState(
          taskId: 901,
          kind: AiLiveTaskKind.wish,
          title: 'Wishing Queens',
          message: 'Wishing Queen Anu (1/5)...',
          progress: 0,
          maxProgress: 5,
          currentItemLabel: 'Queen Anu',
          targetLabel: 'Queens',
          previewUrl: 'https://example.com/anu.jpg',
        );

        AiLiveTaskController.instance.startOrUpdate(state);
        AiLiveTaskController.instance.startOrUpdate(state);
        AiLiveTaskController.instance.updateMeta(
          taskId: 901,
          title: 'Wishing Queens',
          message: 'Wishing Queen Anu (1/5)...',
          progress: 0,
          maxProgress: 5,
          currentItemLabel: 'Queen Anu',
          targetLabel: 'Queens',
          previewUrl: 'https://example.com/anu.jpg',
        );
        expect(ticks, 1);

        AiLiveTaskController.instance.updateMeta(
          taskId: 901,
          message: 'Wishing Queen Pooja (2/5)...',
          progress: 1,
          currentItemLabel: 'Queen Pooja',
          previewUrl: 'https://example.com/pooja.jpg',
        );
        expect(ticks, 2);
      },
    );

    test(
      'BackgroundTaskService throttles rapid OS notification IPC while keeping bubble instant',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        FlutterLocalNotificationsPlatform.instance =
            AndroidFlutterLocalNotificationsPlugin();
        AppCapabilities.debugOverride = const AppCapabilities(
          platform: TargetPlatform.android,
          isTablet: false,
        );
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel('worship_chat/device'),
          (_) async => true,
        );
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel('dexterous.com/flutter/local_notifications'),
          (call) async {
            notificationCalls.add(call);
            return true;
          },
        );

        final service = BackgroundTaskService.instance;
        final taskId = await service.startTask(
          title: 'Wishing Queens',
          initialMessage: 'Wishing 1/10...',
          maxProgress: 10,
          kind: AiLiveTaskKind.wish,
        );

        final initialFgCount = notificationCalls
            .where((c) => c.method == 'startForegroundService')
            .length;
        expect(initialFgCount, 1);

        for (int i = 1; i <= 8; i++) {
          await service.updateProgress(
            taskId,
            title: 'Wishing Queens',
            message: 'Wishing $i/10...',
            progress: i,
            maxProgress: 10,
          );
          expect(
            AiLiveTaskController.instance.activeTaskNotifier.value?.progress,
            i,
          );
        }

        // Rapid mid-loop ticks must not flood Android startForegroundService
        // (startTask + first updateProgress = 2; subsequent rapid ticks are throttled).
        final midFgCount = notificationCalls
            .where((c) => c.method == 'startForegroundService')
            .length;
        expect(midFgCount, 2);

        // Final progress (10/10) still synchronizes cleanly.
        await service.updateProgress(
          taskId,
          title: 'Wishing Queens',
          message: 'Wished all 10/10',
          progress: 10,
          maxProgress: 10,
        );
        final finalFgCount = notificationCalls
            .where((c) => c.method == 'startForegroundService')
            .length;
        expect(finalFgCount, 3);

        await service.completeTask(
          taskId,
          title: 'Wishing Queens',
          message: 'Sent royal wishes to Queens',
        );
      },
    );

    testWidgets(
      'floating wish progress isolates app child rebuilds, locks bubble width, and uses gaplessPlayback thumbnails',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        int childBuildCount = 0;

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
              home: _CountingHost(
                onBuild: () => childBuildCount++,
                child: const Scaffold(
                  body: Center(child: Text('Queendom Host')),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));

        final baselineBuilds = childBuildCount;

        AiLiveTaskController.instance.startOrUpdate(
          const AiLiveTaskState(
            taskId: 902,
            kind: AiLiveTaskKind.wish,
            title: 'Wishing Queens',
            message: 'Wishing Anu (1/4)...',
            progress: 0,
            maxProgress: 4,
            currentItemLabel: 'Anu',
            targetLabel: 'Queens',
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 140));

        final firstSize = tester.getSize(
          find.byKey(const Key('ai_floating_progress_bubble_902')),
        );

        // Switch to a long mistress name + network image + non-zero progress
        AiLiveTaskController.instance.startOrUpdate(
          const AiLiveTaskState(
            taskId: 902,
            kind: AiLiveTaskKind.wish,
            title: 'Wishing Queens',
            message:
                'Wishing Aura Elixiria Goddess Rashmika Mandanna Sanctuary (2/4)...',
            progress: 2,
            maxProgress: 4,
            currentItemLabel:
                'Aura Elixiria Goddess Rashmika Mandanna Sanctuary',
            targetLabel: 'Queens',
            previewUrl: 'https://example.com/rashmika.jpg',
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 160));

        final secondSize = tester.getSize(
          find.byKey(const Key('ai_floating_progress_bubble_902')),
        );

        // App child rebuilt ZERO times across progress steps!
        expect(childBuildCount, baselineBuilds);
        // Bubble width stayed rock-solid locked!
        expect(secondSize.width, closeTo(firstSize.width, 0.5));
        expect(tester.takeException(), isNull);

        // Network thumbnail enforces gaplessPlayback so swapping mistresses never blinks blank
        final thumbFinder = find.descendant(
          of: find.byKey(const Key('ai_bubble_media_wish')),
          matching: find.byType(Image),
        );
        expect(thumbFinder, findsOneWidget);
        expect(tester.widget<Image>(thumbFinder).gaplessPlayback, isTrue);

        // Local previewFile thumbnail also enforces gaplessPlayback
        final tmpFile = File(
          '${Directory.systemTemp.path}/wish_thumb_test.jpg',
        );
        AiLiveTaskController.instance.startOrUpdate(
          AiLiveTaskState(
            taskId: 902,
            kind: AiLiveTaskKind.wish,
            title: 'Wishing Queens',
            message: 'Wishing Queen Pooja (3/4)...',
            progress: 3,
            maxProgress: 4,
            currentItemLabel: 'Queen Pooja',
            targetLabel: 'Queens',
            previewFile: tmpFile,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 160));
        expect(tester.widget<Image>(thumbFinder).gaplessPlayback, isTrue);

        AiLiveTaskController.instance.complete(
          902,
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

    testWidgets(
      'confirmAndWishCategoryGroups emits one cohesive atomic update per mistress without bottom snackbar collision when overlay is active',
      (tester) async {
        AppCapabilities.resetForTests();
        FlutterLocalNotificationsPlatform.instance =
            AndroidFlutterLocalNotificationsPlugin();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel('worship_chat/device'),
          (_) async => true,
        );
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel('dexterous.com/flutter/local_notifications'),
          (_) async => true,
        );
        final stubController = _StubGroupController();
        final groups = [
          GroupModel(
            senderId: 'u1',
            name: 'Anupama',
            groupId: 'g1',
            lastMessage: '',
            groupPic: 'https://example.com/anu.jpg',
            membersUid: ['u1'],
            fcmTokens: [],
            unseenMessages: {},
            position: 'Queen',
            wish: 'Long live Queen Anupama!',
          ),
          GroupModel(
            senderId: 'u1',
            name: 'Pooja',
            groupId: 'g2',
            lastMessage: '',
            groupPic: 'https://example.com/pooja.jpg',
            membersUid: ['u1'],
            fcmTokens: [],
            unseenMessages: {},
            position: 'Queen',
            wish: 'Long live Queen Pooja!',
          ),
          GroupModel(
            senderId: 'u1',
            name: 'Rashmika',
            groupId: 'g3',
            lastMessage: '',
            groupPic: 'https://example.com/rash.jpg',
            membersUid: ['u1'],
            fcmTokens: [],
            unseenMessages: {},
            position: 'Queen',
            wish: 'Long live Queen Rashmika!',
          ),
        ];

        final isWishing = ValueNotifier<bool>(false);
        final recordedTasks = <AiLiveTaskState>[];
        void recordTask() {
          final t = AiLiveTaskController.instance.activeTaskNotifier.value;
          if (t != null) recordedTasks.add(t);
        }

        AiLiveTaskController.instance.activeTaskNotifier.addListener(recordTask);
        addTearDown(() {
          AiLiveTaskController.instance.activeTaskNotifier
              .removeListener(recordTask);
          isWishing.dispose();
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              groupControllerProvider.overrideWithValue(stubController),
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
                body: Consumer(
                  builder: (ctx, ref, _) => ElevatedButton(
                    onPressed: () => confirmAndWishCategoryGroups(
                      context: ctx,
                      ref: ref,
                      categoryTitle: 'Queens',
                      accentColor: Colors.pinkAccent,
                      queendomType: 'queenPooja',
                      groupsToWish: groups,
                      isWishingNotifier: isWishing,
                      isMounted: () => true,
                    ),
                    child: const Text('Start Wish All'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        await tester.tap(find.text('Start Wish All'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        await tester.tap(find.widgetWithText(ElevatedButton, 'Wish All 🙇🏻‍♂️'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 200));

        expect(stubController.wishedGroupIds, equals(['g1', 'g2', 'g3']));
        // 3 mistresses -> 1 initial (g1) + 1 (g2) + 1 (g3) + 1 final 3/3 + 1 completed = <= 5 emissions (zero 3x per-mistress churn!)
        expect(recordedTasks.length, lessThanOrEqualTo(5));
        expect(recordedTasks.first.currentItemLabel, contains('Anupama'));
        expect(recordedTasks.last.isCompleted, isTrue);
        // No redundant bottom SnackBar bumped the floating bubble upward
        expect(find.byType(SnackBar), findsNothing);

        await tester.pump(const Duration(seconds: 3));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  });
}
