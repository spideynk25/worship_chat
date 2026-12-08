import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/widgets/ai_chat_bubble_card.dart';
import 'package:worship_chat/common/widgets/ai_companion_bottom_sheet.dart';
import 'package:worship_chat/common/widgets/ai_companion_dialog.dart';
import 'package:worship_chat/common/widgets/custom_snackbar.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';
import 'package:worship_chat/features/assistant/screens/ai_assistant_screen.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_avatar.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_floating_overlay.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_live_portrait.dart';

class _FakeAiSettingsNotifier extends AiAssistantSettingsNotifier {
  final AiAssistantSettings initial;

  _FakeAiSettingsNotifier(this.initial);

  @override
  AiAssistantSettings build() => initial;
}

class _FakeSendingAiNotifier extends AiAssistantNotifier {
  final AiAssistantState initial;

  _FakeSendingAiNotifier(this.initial);

  @override
  AiAssistantState build() => initial;
}

class _RebuildCounter extends StatefulWidget {
  final VoidCallback onBuild;
  final Widget child;

  const _RebuildCounter({required this.onBuild, required this.child});

  @override
  State<_RebuildCounter> createState() => _RebuildCounterState();
}

class _RebuildCounterState extends State<_RebuildCounter> {
  @override
  Widget build(BuildContext context) {
    widget.onBuild();
    return widget.child;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'worship_ai_floating_pos_v1': jsonEncode({'x': 0.9, 'y': 0.85}),
    });
    aiCompanionEnabledNotifier.value = true;
    aiCompanionCharacterNotifier.value = AiCharacterId.sakura;
    AiLiveTaskController.instance.resetForTests();
    AiCompanionOverlayController.instance.resetForTests();
  });

  tearDown(() {
    AiLiveTaskController.instance.resetForTests();
    AiCompanionOverlayController.instance.resetForTests();
  });

  group('Calibrated Live Companion Portraits & Emotion Rig', () {
    test('all four companions have valid half-body face specs and upper-body zoom framing', () {
      for (final character in AiCharacterId.values) {
        final spec = faceSpecForCharacter(character);
        expect(spec.leftEyeCenter.dx, inInclusiveRange(0.30, 0.58));
        expect(spec.rightEyeCenter.dx, inInclusiveRange(0.52, 0.72));
        expect(
          spec.rightEyeCenter.dx - spec.leftEyeCenter.dx,
          greaterThanOrEqualTo(0.08),
        );
        expect(spec.leftEyeCenter.dy, closeTo(spec.rightEyeCenter.dy, 0.03));
        expect(spec.eyeRadiusX, greaterThan(0.02));
        expect(spec.eyeRadiusY, greaterThan(0.012));
        expect(spec.cameraZoom, inInclusiveRange(0.98, 1.06));
      }
    });

    test('AiLiveMotionSample drives breathing, sway, blinks, and mood kinematics', () {
      final openIdle = AiLiveMotionSample.evaluate(
        progress: 0.05,
        mood: AiCompanionAvatarMood.idle,
      );
      final blinkIdle = AiLiveMotionSample.evaluate(
        progress: 0.28,
        mood: AiCompanionAvatarMood.idle,
      );
      final doubleBlink = AiLiveMotionSample.evaluate(
        progress: 0.785,
        mood: AiCompanionAvatarMood.idle,
      );
      final thinking = AiLiveMotionSample.evaluate(
        progress: 0.14,
        mood: AiCompanionAvatarMood.thinking,
      );
      final working = AiLiveMotionSample.evaluate(
        progress: 0.14,
        mood: AiCompanionAvatarMood.working,
      );
      final excited = AiLiveMotionSample.evaluate(
        progress: 0.42,
        mood: AiCompanionAvatarMood.excited,
      );
      final frozen = AiLiveMotionSample.evaluate(
        progress: 0.28,
        mood: AiCompanionAvatarMood.idle,
        forceRestPose: true,
      );

      expect(openIdle.blinkAmount, lessThan(0.05));
      expect(blinkIdle.blinkAmount, greaterThan(0.9));
      expect(doubleBlink.blinkAmount, greaterThan(0.9));
      expect(openIdle.scaleBoost, isNot(equals(excited.scaleBoost)));
      expect(thinking.headTiltRad, lessThan(0.0));
      expect(thinking.pupilOffsetNorm.dx, greaterThan(0.0));
      expect(working.headTiltRad, greaterThan(0.0));
      expect(frozen.blinkAmount, equals(0.0));
      expect(frozen.scaleBoost, equals(1.0));
    });

    testWidgets(
      '58px AiCompanionAvatar visibly animates transform matrix over time for all 4 companions and all moods',
      (tester) async {
        for (final character in AiCharacterId.values) {
          for (final mood in AiCompanionAvatarMood.values) {
            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: Center(
                    child: AiCompanionAvatar(
                      size: 58,
                      character: character,
                      mood: mood,
                      showPetals: true,
                      enableAnimation: true,
                    ),
                  ),
                ),
              ),
            );

            final transformFinder = find.descendant(
              of: find.byType(AiCompanionLivePortrait),
              matching: find.byType(Transform),
            );
            expect(transformFinder, findsOneWidget);

            final firstMatrix =
                tester.widget<Transform>(transformFinder).transform.clone();

            await tester.pump(const Duration(milliseconds: 500));
            final secondMatrix =
                tester.widget<Transform>(transformFinder).transform.clone();

            expect(
              secondMatrix,
              isNot(equals(firstMatrix)),
              reason:
                  '58px live portrait must continuously animate (${character.name} / ${mood.name})',
            );
            expect(tester.takeException(), isNull);
          }
        }
      },
    );

    testWidgets(
      'AiCompanionFloatingOverlay switches live emotions across wish, error, and completion without rebuilding child',
      (tester) async {
        int childBuilds = 0;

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
              home: AiCompanionFloatingOverlay(
                child: _RebuildCounter(
                  onBuild: () => childBuilds++,
                  child: const Scaffold(body: SizedBox.expand()),
                ),
              ),
            ),
          ),
        );

        await tester.pump();
        expect(childBuilds, equals(1));

        AiLiveTaskController.instance.startOrUpdate(
          const AiLiveTaskState(
            taskId: 87,
            kind: AiLiveTaskKind.galleryUpload,
            title: 'Uploading Photos',
            message: 'Uploading 4 photos...',
            progress: 1,
            maxProgress: 4,
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        var avatar = tester.widget<AiCompanionAvatar>(
          find.descendant(
            of: find.byType(AiCompanionFloatingOverlay),
            matching: find.byType(AiCompanionAvatar),
          ).first,
        );
        expect(avatar.mood, AiCompanionAvatarMood.working);

        AiLiveTaskController.instance.startOrUpdate(
          const AiLiveTaskState(
            taskId: 88,
            kind: AiLiveTaskKind.wish,
            title: 'Wishing Queens',
            message: 'Sending wishes to Queen Rashmika...',
            progress: 2,
            maxProgress: 5,
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));

        avatar = tester.widget<AiCompanionAvatar>(
          find.descendant(
            of: find.byType(AiCompanionFloatingOverlay),
            matching: find.byType(AiCompanionAvatar),
          ).first,
        );
        expect(avatar.mood, AiCompanionAvatarMood.wishing);
        expect(avatar.character, AiCharacterId.makima);

        AiLiveTaskController.instance.complete(
          88,
          title: 'Wishing Queens',
          message: 'Network interruption',
          success: false,
        );
        await tester.pump(const Duration(milliseconds: 200));
        avatar = tester.widget<AiCompanionAvatar>(
          find.descendant(
            of: find.byType(AiCompanionFloatingOverlay),
            matching: find.byType(AiCompanionAvatar),
          ).first,
        );
        expect(avatar.mood, AiCompanionAvatarMood.concerned);

        AiLiveTaskController.instance.complete(
          88,
          title: 'Wishing Queens',
          message: 'All wishes delivered!',
          success: true,
        );
        await tester.pump(const Duration(milliseconds: 200));
        avatar = tester.widget<AiCompanionAvatar>(
          find.descendant(
            of: find.byType(AiCompanionFloatingOverlay),
            matching: find.byType(AiCompanionAvatar),
          ).first,
        );
        expect(avatar.mood, AiCompanionAvatarMood.excited);
        expect(childBuilds, equals(1));
      },
    );

    testWidgets(
      'AiAlertDialog, CustomSnackBar, and AiCompanionBottomSheetHeader propagate emotion moods',
      (tester) async {
        // 1. Destructive AlertDialog -> concerned mood
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: AiAlertDialog(
                  title: Text('Delete Folder?'),
                  content: Text('Delete all files permanently?'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<AiBubbleProfileAvatar>(find.byType(AiBubbleProfileAvatar)).mood,
          AiCompanionAvatarMood.concerned,
        );

        // 2. Wish AlertDialog -> wishing mood
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: AiAlertDialog(
                  title: Text('Wish Queen Anupama?'),
                  content: Text('Send birthday wishes now?'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<AiBubbleProfileAvatar>(find.byType(AiBubbleProfileAvatar)).mood,
          AiCompanionAvatarMood.wishing,
        );

        // 3. Bottom sheet header mood mapping
        expect(
          resolveAiSheetMood('royal birthday wishes'),
          AiCompanionAvatarMood.wishing,
        );
        expect(
          resolveAiSheetMood('delete confirmation'),
          AiCompanionAvatarMood.concerned,
        );
        expect(
          resolveAiSheetMood('uploading backup zip'),
          AiCompanionAvatarMood.working,
        );
        expect(
          resolveAiSheetMood('sort & filter gallery'),
          AiCompanionAvatarMood.thinking,
        );

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: AiCompanionBottomSheetHeader(
                  cueHint: 'royal birthday wishes',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<AiBubbleProfileAvatar>(find.byType(AiBubbleProfileAvatar)).mood,
          AiCompanionAvatarMood.wishing,
        );

        // 4. AppSnackBar error mood
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Builder(
                builder: (ctx) => Scaffold(
                  body: TextButton(
                    onPressed: () => ScaffoldMessenger.of(ctx).showSnackBar(
                      AppSnackBar.create(
                        context: ctx,
                        message: 'Upload failed',
                        type: SnackBarType.error,
                      ),
                    ),
                    child: const Text('ShowErr'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('ShowErr'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(
          tester.widget<AiBubbleProfileAvatar>(find.byType(AiBubbleProfileAvatar)).mood,
          AiCompanionAvatarMood.concerned,
        );
      },
    );

    testWidgets(
      'AiAssistantScreen uses thinking when asking AI a question and working when progression runs',
      (tester) async {
        // 1. Asking AI anything (isSending with normal question) -> thinking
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
              aiAssistantProvider.overrideWith(
                () => _FakeSendingAiNotifier(
                  const AiAssistantState(
                    isSending: true,
                    isLoaded: true,
                    sendingStatus: 'Thinking about Queen Anupama...',
                  ),
                ),
              ),
            ],
            child: const MaterialApp(home: AiAssistantScreen()),
          ),
        );
        await tester.pump(const Duration(milliseconds: 150));

        var screenAvatars = tester
            .widgetList<AiCompanionAvatar>(find.byType(AiCompanionAvatar))
            .toList();
        expect(screenAvatars, isNotEmpty);
        expect(
          screenAvatars.every((a) => a.mood == AiCompanionAvatarMood.thinking),
          isTrue,
        );

        // 2. While progression runs in AiLiveTaskController -> working
        AiLiveTaskController.instance.startOrUpdate(
          const AiLiveTaskState(
            taskId: 404,
            kind: AiLiveTaskKind.appUpdate,
            title: 'Downloading Update',
            message: 'Downloading release APK (45%)...',
            progress: 45,
            maxProgress: 100,
          ),
        );
        await tester.pump(const Duration(milliseconds: 150));

        screenAvatars = tester
            .widgetList<AiCompanionAvatar>(find.byType(AiCompanionAvatar))
            .toList();
        expect(
          screenAvatars.every((a) => a.mood == AiCompanionAvatarMood.working),
          isTrue,
        );
      },
    );

    testWidgets(
      'All companions load waist-up assets in rounded arms-visible framing and ask-AI always resolves thinking even on wish prompts',
      (tester) async {
        // 1. Every assetPath, thinkingAssetPath, and workingAssetPath loads cleanly from bundle.
        for (final character in kAiCharacters) {
          for (final path in {
            character.assetPath,
            character.thinkingAssetPath,
            character.workingAssetPath,
          }) {
            final data = await rootBundle.load(path);
            expect(data.lengthInBytes, greaterThan(10000), reason: path);
          }
          expect(character.hasCustomThinkingArt, isTrue, reason: character.name);
        }

        // 2. Asking AI anything (even mentioning wishes/birthdays) resolves to thinking.
        expect(
          resolveAiCompanionMood(
            isSending: true,
            sendingStatus: null,
          ),
          AiCompanionAvatarMood.thinking,
        );
        expect(
          resolveAiCompanionMood(
            isSending: true,
            sendingStatus: 'Thinking about royal birthday wishes...',
          ),
          AiCompanionAvatarMood.thinking,
        );
        expect(
          resolveAiCompanionMood(
            isSending: true,
            sendingStatus: 'Creating artwork...',
          ),
          AiCompanionAvatarMood.working,
        );

        // 3. Making progression resolves to working.
        for (final kind in [
          AiLiveTaskKind.galleryUpload,
          AiLiveTaskKind.galleryDownload,
          AiLiveTaskKind.appUpdate,
          AiLiveTaskKind.duplicateScan,
          AiLiveTaskKind.mediaSend,
          AiLiveTaskKind.generic,
        ]) {
          expect(
            resolveAiCompanionMood(
              isSending: false,
              activeTask: AiLiveTaskState(
                taskId: 1,
                kind: kind,
                title: 'Progressing',
                message: 'Doing task...',
                progress: 1,
                maxProgress: 5,
              ),
            ),
            AiCompanionAvatarMood.working,
          );
        }

        // 4. Portrait uses ClipRRect + BoxFit.contain (not circular face-only ClipOval).
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: AiCompanionAvatar(
                size: 128,
                height: 168,
                character: AiCharacterId.sakura,
                mood: AiCompanionAvatarMood.thinking,
                enableAnimation: false,
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byType(ClipOval), findsNothing);
        expect(
          find.descendant(
            of: find.byType(AiCompanionLivePortrait),
            matching: find.byType(ClipRRect),
          ),
          findsOneWidget,
        );
        final img = tester.widget<Image>(find.byType(Image).first);
        expect(img.fit, BoxFit.contain);
        final asset = img.image is ResizeImage
            ? (img.image as ResizeImage).imageProvider as AssetImage
            : img.image as AssetImage;
        expect(asset.assetName, 'assets/images/sakura_thinking.jpg');
      },
    );
  });
}
