import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/app_update_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/ai_companion_pickers.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';
import 'package:worship_chat/features/assistant/screens/ai_assistant_screen.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_avatar.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_floating_overlay.dart';
import 'package:worship_chat/features/group/screens/duplicate_finder_screen.dart';
import 'package:worship_chat/features/group/screens/folder_gallery_screen.dart';
import 'package:worship_chat/features/home/screens/gallery_home_screen.dart';
import 'package:worship_chat/features/settings/screens/settings_screen.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_gallery_image.dart';

class _MockDioAdapter implements HttpClientAdapter {
  final FutureOr<ResponseBody> Function(RequestOptions options) handler;

  _MockDioAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return await handler(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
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

  group('AiCompanionPickers (showAiDatePicker & showAiTimePicker)', () {
    testWidgets(
      'showAiDatePicker styles all 4 companions, returns picked date, supports 320x568 & neutral fallback',
      (tester) async {
        final expectedCues = <AiCharacterId, String>{
          AiCharacterId.sakura: '🖤 Sakura asks • Which day shall we mark?',
          AiCharacterId.hinata: '🖤 Hinata asks • Which date should I save?',
          AiCharacterId.nami: '🖤 Nami asks • Lock in which date?',
          AiCharacterId.makima: '🖤 Makima asks • Choose the scheduled date.',
        };

        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        DateTime? pickedDate;
        for (final entry in expectedCues.entries) {
          aiCompanionCharacterNotifier.value = entry.key;
          final profile = aiCharacterById(entry.key);
          pickedDate = null;

          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => Center(
                    child: ElevatedButton(
                      onPressed: () async {
                        pickedDate = await showAiDatePicker(
                          context: ctx,
                          initialDate: DateTime(2026, 5, 10),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2030),
                          helpText: 'Select Event Date',
                        );
                      },
                      child: const Text('Pick Date'),
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.tap(find.text('Pick Date'));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull, reason: entry.key.name);
          expect(
            find.byKey(Key('app_date_picker_ai_card_${entry.key.name}')),
            findsOneWidget,
          );
          expect(find.text(entry.value), findsOneWidget);
          expect(find.text(profile.sanctuaryRole), findsOneWidget);

          await tester.ensureVisible(find.byKey(const Key('ai_date_picker_confirm')));
          await tester.tap(find.byKey(const Key('ai_date_picker_confirm')));
          await tester.pumpAndSettle();

          expect(pickedDate, DateUtils.dateOnly(DateTime(2026, 5, 10)));
        }

        // Neutral dark card fallback when AI companion is disabled
        aiCompanionEnabledNotifier.value = false;
        pickedDate = DateTime(1999);
        await tester.tap(find.text('Pick Date'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('app_date_picker_neutral_card')),
          findsOneWidget,
        );
        await tester.ensureVisible(find.byKey(const Key('ai_date_picker_cancel')));
        await tester.tap(find.byKey(const Key('ai_date_picker_cancel')));
        await tester.pumpAndSettle();
        expect(pickedDate, isNull);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'showAiTimePicker adjusts hour/minute/period, applies presets, and falls back to neutral card when AI is off',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        aiCompanionCharacterNotifier.value = AiCharacterId.nami;
        TimeOfDay? pickedTime;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      pickedTime = await showAiTimePicker(
                        context: ctx,
                        initialTime: const TimeOfDay(hour: 9, minute: 0),
                        alwaysUse24HourFormat: false,
                        helpText: 'Select Event Time',
                      );
                    },
                    child: const Text('Pick Time'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Pick Time'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const Key('app_time_picker_ai_card_nami')),
          findsOneWidget,
        );
        expect(
          find.text('🖤 Nami asks • Set the hour cleanly!'),
          findsOneWidget,
        );
        expect(find.text('Fuck Toy of Queen Pooja'), findsOneWidget);

        // Tap preset chip 6:00 PM then bump +1h and +1m -> 7:01 PM (19:01)
        await tester.tap(find.text('6:00 PM'));
        await tester.pump();
        await tester.tap(find.byKey(const Key('ai_time_hour_inc')));
        await tester.tap(find.byKey(const Key('ai_time_minute_inc')));
        await tester.pump();

        await tester.tap(find.byKey(const Key('ai_time_picker_confirm')));
        await tester.pumpAndSettle();
        expect(pickedTime, const TimeOfDay(hour: 19, minute: 1));

        // Disabled companion -> neutral fallback
        aiCompanionEnabledNotifier.value = false;
        await tester.tap(find.text('Pick Time'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('app_time_picker_neutral_card')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('ai_time_picker_cancel')));
        await tester.pumpAndSettle();
        expect(pickedTime, isNull);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Gallery Sort Bottom Sheet', () {
    testWidgets(
      'GalleryHomeScreen sort pill opens companion-styled bottom sheet and updates sort label',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              galleryGroupsProvider.overrideWith(
                (_) => Stream.value(<GroupModel>[
                  GroupModel(
                    senderId: 'u1',
                    name: 'Zebra Queen',
                    groupId: 'g1',
                    lastMessage: '',
                    groupPic: '',
                    membersUid: ['u1'],
                    fcmTokens: [],
                    unseenMessages: {},
                    galleryCount: 10,
                  ),
                  GroupModel(
                    senderId: 'u1',
                    name: 'Alpha Queen',
                    groupId: 'g2',
                    lastMessage: '',
                    groupPic: '',
                    membersUid: ['u1'],
                    fcmTokens: [],
                    unseenMessages: {},
                    galleryCount: 2,
                  ),
                ]),
              ),
            ],
            child: const MaterialApp(home: GalleryHomeScreen()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));

        expect(find.text('Most Photos'), findsOneWidget);
        await tester.tap(find.text('Most Photos'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('app_sheet_ai_card_sakura')), findsOneWidget);
        expect(find.text('Sort Galleries By'), findsOneWidget);
        expect(find.byKey(const Key('gallery_sort_option_Name (A-Z)')), findsOneWidget);

        await tester.tap(find.byKey(const Key('gallery_sort_option_Name (A-Z)')));
        await tester.pumpAndSettle();

        expect(find.text('Name (A-Z)'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Equal Space Layout for All 4 Companions', () {
    testWidgets(
      'SettingsScreen companion cards share equal width and height across all 4 characters',
      (tester) async {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(home: SettingsScreen()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final sizes = <Size>[];
        for (final c in kAiCharacters) {
          final finder = find.byKey(Key('ai_character_option_${c.id.name}'));
          await tester.ensureVisible(finder);
          expect(finder, findsOneWidget);
          sizes.add(tester.getSize(finder));
        }

        for (final size in sizes) {
          expect(size.width, closeTo(sizes.first.width, 1.0));
          expect(size.height, closeTo(sizes.first.height, 1.0));
        }
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AiAssistantScreen and quick chat show only the single active AI companion while Settings changes it',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: AiCompanionFloatingOverlay(
                child: Scaffold(body: SizedBox.expand()),
              ),
            ),
          ),
        );
        await tester.pump();

        // Open quick chat from floating button -> only active companion (Sakura) is shown,
        // without the 4-AI inline switcher bar.
        await tester.tap(find.byType(AiCompanionAvatar).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byType(AiCompanionSwitcherRow), findsNothing);
        for (final c in kAiCharacters) {
          expect(find.byKey(Key('ai_overlay_companion_${c.id.name}')), findsNothing);
        }
        expect(find.text('Sakura Haruno'), findsOneWidget);

        // Full AI Assistant screen also shows only the active companion.
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: AiAssistantScreen()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byType(AiCompanionSwitcherRow), findsNothing);
        for (final c in kAiCharacters) {
          expect(find.byKey(Key('ai_screen_companion_${c.id.name}')), findsNothing);
        }
        expect(find.text('Sakura Haruno'), findsWidgets);

        // User changes companion from Settings -> updates chat cleanly.
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: SettingsScreen()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        final hinataOption = find.byKey(const Key('ai_character_option_hinata'));
        await tester.ensureVisible(hinataOption);
        await tester.tap(hinataOption);
        await tester.pump();

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: AiAssistantScreen()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Hinata Hyuga'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Live Progress Bubbles for APK Update, ZIP & Duplicate Scan', () {
    test(
      'AppUpdateService.downloadApk reports AiLiveTaskKind.appUpdate progress, completion, and SHA mismatch failure',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('apk_live_test_');
        const channel = MethodChannel('plugins.flutter.io/path_provider');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getTemporaryDirectory') {
            return tempDir.path;
          }
          return tempDir.path;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        });

        final apkBytes = utf8.encode('synthetic-worship-chat-apk-binary-payload');
        final validSha = sha256.convert(apkBytes).toString();
        final dio = Dio();
        dio.httpClientAdapter = _MockDioAdapter((_) async {
          return ResponseBody.fromBytes(
            apkBytes,
            200,
            headers: {
              Headers.contentLengthHeader: ['${apkBytes.length}'],
            },
          );
        });

        final seenStates = <AiLiveTaskState>[];
        void listener() {
          final v = AiLiveTaskController.instance.activeTaskNotifier.value;
          if (v != null) seenStates.add(v);
        }

        AiLiveTaskController.instance.activeTaskNotifier.addListener(listener);
        addTearDown(
          () => AiLiveTaskController.instance.activeTaskNotifier
              .removeListener(listener),
        );

        final service = AppUpdateService(isAndroidOverride: true, dio: dio);
        final file = await service.downloadApk(
          AppUpdateInfo(
            latestVersionCode: 14,
            latestVersionName: '1.0.13',
            apkUrl: 'https://cdn.example.com/app-release.apk',
            sha256: validSha,
          ),
          liveTaskId: 7701,
        );

        expect(await file.exists(), isTrue);
        expect(
          seenStates.any(
            (s) =>
                s.taskId == 7701 &&
                s.kind == AiLiveTaskKind.appUpdate &&
                s.title == 'Verifying Update',
          ),
          isTrue,
        );
        final finalTask = AiLiveTaskController.instance.activeTaskNotifier.value;
        expect(finalTask, isNotNull);
        expect(finalTask!.kind, AiLiveTaskKind.appUpdate);
        expect(finalTask.title, 'Update Ready');
        expect(finalTask.isCompleted, isTrue);
        expect(finalTask.isError, isFalse);

        // SHA-256 mismatch sets error state on live task bubble
        await expectLater(
          () => service.downloadApk(
            const AppUpdateInfo(
              latestVersionCode: 15,
              latestVersionName: '1.0.14',
              apkUrl: 'https://cdn.example.com/bad.apk',
              sha256: 'deadbeef0000',
            ),
            liveTaskId: 7702,
          ),
          throwsA(isA<FormatException>()),
        );
        final failedTask = AiLiveTaskController.instance.activeTaskNotifier.value;
        expect(failedTask, isNotNull);
        expect(failedTask!.taskId, 7702);
        expect(failedTask.title, 'Update Failed');
        expect(failedTask.isError, isTrue);
      },
    );

    testWidgets(
      'FolderGalleryScreen emits Archive Unpacked live progress when extracting multi-photo ZIP',
      (tester) async {
        final zipDir = Directory.systemTemp.createTempSync('zip_live_multi_');
        addTearDown(() {
          if (zipDir.existsSync()) zipDir.deleteSync(recursive: true);
        });
        final zipFile = File('${zipDir.path}/Royal_Archive.zip');
        final archive = Archive();
        final sample = <int>[255, 216, 255, 224, 0, 16];
        for (int i = 1; i <= 15; i++) {
          archive.addFile(ArchiveFile('img_$i.jpg', sample.length, sample));
        }
        zipFile.writeAsBytesSync(ZipEncoder().encode(archive));

        final seenZipStates = <AiLiveTaskState>[];
        void captureZipState() {
          final v = AiLiveTaskController.instance.activeTaskNotifier.value;
          if (v != null) seenZipStates.add(v);
        }

        AiLiveTaskController.instance.activeTaskNotifier
            .addListener(captureZipState);
        addTearDown(
          () => AiLiveTaskController.instance.activeTaskNotifier
              .removeListener(captureZipState),
        );

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: FolderGalleryScreen(initialFolderPath: zipFile.path),
            ),
          ),
        );
        for (int i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }

        expect(find.text('15'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('15 Photos'), 250);
        expect(find.text('15 Photos'), findsOneWidget);

        expect(
          seenZipStates.any(
            (s) =>
                s.kind == AiLiveTaskKind.galleryDownload &&
                s.title == 'Unpacking ZIP Archive' &&
                s.maxProgress == 15,
          ),
          isTrue,
        );
        final task = AiLiveTaskController.instance.activeTaskNotifier.value;
        expect(task, isNotNull);
        expect(task!.kind, AiLiveTaskKind.galleryDownload);
        expect(task.title, 'Archive Unpacked');
        expect(task.isCompleted, isTrue);
        expect(task.isError, isFalse);
      },
    );

    testWidgets(
      'DuplicateFinderScreen emits AiLiveTaskKind.duplicateScan progress & completion',
      (tester) async {
        final images = [
          GroupGalleryImage(
            imageId: 'i1',
            groupId: 'g1',
            imageUrl: 'https://example.com/a.jpg',
            uploadedBy: 'u1',
            uploadedByName: 'Devotee',
            uploadedAt: DateTime(2026, 1, 1),
          ),
          GroupGalleryImage(
            imageId: 'i2',
            groupId: 'g1',
            imageUrl: 'https://example.com/a.jpg',
            uploadedBy: 'u1',
            uploadedByName: 'Devotee',
            uploadedAt: DateTime(2026, 1, 2),
          ),
        ];

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: DuplicateFinderScreen(
                initialImages: images,
                groupId: 'g1',
                groupName: 'Queen Anupama',
              ),
            ),
          ),
        );

        await tester.pump();
        for (int i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }

        final task = AiLiveTaskController.instance.activeTaskNotifier.value;
        expect(task, isNotNull);
        expect(task!.kind, AiLiveTaskKind.duplicateScan);
        expect(task.title, 'Duplicate Scan Complete');
        expect(task.isCompleted, isTrue);
        expect(task.isError, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
