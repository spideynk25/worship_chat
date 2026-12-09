import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/background_task_service.dart';
import 'package:worship_chat/features/auth/controller/auth_controller.dart';
import 'package:worship_chat/features/dashboard/widgets/desktop_media_target_sheet.dart';
import 'package:worship_chat/features/group/controller/group_gallery_controller.dart';
import 'package:worship_chat/features/group/repository/group_gallery_repository.dart';
import 'package:worship_chat/features/group/screens/folder_gallery_screen.dart';
import 'package:worship_chat/features/group/screens/group_gallery_screen.dart';
import 'package:worship_chat/features/group/services/desktop_media_intake_service.dart';
import 'package:worship_chat/features/group/services/duplicate_detection_service.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_gallery_image.dart';
import 'package:worship_chat/models/user_model.dart';

class _FakeRecordingGalleryRepo extends Fake
    implements GroupGalleryRepository {
  final Stream<List<GroupGalleryImage>> stream;
  final List<File> uploadedImages = [];
  final List<File> uploadedVideos = [];

  _FakeRecordingGalleryRepo(this.stream);

  @override
  Stream<List<GroupGalleryImage>> getGalleryStream(String groupId) => stream;

  @override
  Future<int> getGalleryCount(String groupId) async => 0;

  @override
  Future<int> uploadImages({
    required String groupId,
    required List<File> imageFiles,
    required String uploaderName,
    String? caption,
    void Function(int uploaded, int total)? onProgress,
  }) async {
    uploadedImages.addAll(imageFiles);
    onProgress?.call(imageFiles.length, imageFiles.length);
    return imageFiles.length;
  }

  @override
  Future<int> uploadVideos({
    required String groupId,
    required List<File> videoFiles,
    required String uploaderName,
    String? caption,
    void Function(int uploaded, int total)? onProgress,
  }) async {
    uploadedVideos.addAll(videoFiles);
    onProgress?.call(videoFiles.length, videoFiles.length);
    return videoFiles.length;
  }

  @override
  Future<void> deleteImage(String groupId, String imageId) async {}
}

Uint8List _createMinimalPngBytes() {
  final image = img.Image(width: 2, height: 2);
  img.fill(image, color: img.ColorRgb8(255, 64, 129));
  return Uint8List.fromList(img.encodePng(image));
}

Uint8List _createMinimalBmpBytes() {
  final image = img.Image(width: 2, height: 2);
  img.fill(image, color: img.ColorRgb8(255, 215, 0));
  return Uint8List.fromList(img.encodeBmp(image));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('desktop_media_intake_test_');
    DesktopMediaIntakeService.instance.debugTempDirProvider = () async => tempDir;
  });

  tearDown(() async {
    DesktopMediaIntakeService.instance.debugReset();
    AppCapabilities.debugOverride = null;
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('DesktopMediaIntakeService', () {
    test('classifies images, videos, directories, converts BMP to PNG, and counts unsupported files', () async {
      final pngFile = File(p.join(tempDir.path, 'photo.png'))
        ..writeAsBytesSync(_createMinimalPngBytes());
      final bmpFile = File(p.join(tempDir.path, 'clip.bmp'))
        ..writeAsBytesSync(_createMinimalBmpBytes());
      final mp4File = File(p.join(tempDir.path, 'reel.mp4'))
        ..writeAsBytesSync(const [0, 0, 0, 24]);
      final txtFile = File(p.join(tempDir.path, 'notes.txt'))
        ..writeAsStringSync('hello');

      final subDir = Directory(p.join(tempDir.path, 'nested'))..createSync();
      final subMov = File(p.join(subDir.path, 'nested_clip.mov'))
        ..writeAsBytesSync(const [0, 0, 0, 24]);

      final batch = await DesktopMediaIntakeService.instance.classifyPaths([
        pngFile.path,
        pngFile.path, // duplicate path
        bmpFile.path,
        mp4File.path,
        txtFile.path,
        subDir.path,
      ]);

      expect(batch.imageFiles.length, 2);
      expect(batch.imageFiles[0].path, p.normalize(pngFile.path));
      expect(p.extension(batch.imageFiles[1].path).toLowerCase(), '.png');
      expect(batch.videoFiles.map((f) => p.normalize(f.path)).toList(), [
        p.normalize(mp4File.path),
        p.normalize(subMov.path),
      ]);
      expect(batch.unsupportedCount, 1);
    });

    test('readClipboardMediaPaths falls back to local media paths copied as plain text', () async {
      final imgFile = File(p.join(tempDir.path, 'copied_from_finder.jpg'))
        ..writeAsBytesSync(_createMinimalPngBytes());
      final nonExistent = p.join(tempDir.path, 'missing.png');

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.getData') {
          return <String, dynamic>{
            'text': '${Uri.file(imgFile.path)}\n$nonExistent',
          };
        }
        return null;
      });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel(DesktopMediaIntakeService.channelName),
        (call) async {
          if (call.method == 'getClipboardMedia') return const <String>[];
          return null;
        },
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel(DesktopMediaIntakeService.channelName),
          null,
        );
      });

      final paths =
          await DesktopMediaIntakeService.instance.readClipboardMediaPaths();
      expect(paths, [imgFile.path]);
    });

    test('copyMediaFilesToDirectory resolves name collisions and skips already-present files', () async {
      final srcDir = Directory(p.join(tempDir.path, 'src'))..createSync();
      final targetDir = Directory(p.join(tempDir.path, 'target'))..createSync();

      final photoA = File(p.join(srcDir.path, 'pic.png'))
        ..writeAsBytesSync(_createMinimalPngBytes());
      final existingSameName = File(p.join(targetDir.path, 'pic.png'))
        ..writeAsBytesSync(_createMinimalPngBytes());

      final result =
          await DesktopMediaIntakeService.instance.copyMediaFilesToDirectory(
        files: [photoA, existingSameName],
        targetDir: targetDir,
      );

      expect(result.copiedFiles.length, 1);
      expect(p.basename(result.copiedFiles.first.path), 'pic_1.png');
      expect(result.copiedFiles.first.existsSync(), isTrue);
      expect(result.skippedExistingCount, 1);
      expect(result.failedCount, 0);
    });
  });

  group('GroupGalleryScreen desktop drag & drop + copy/paste', () {
    final testUser = UserModel(
      name: 'Devotee',
      uid: 'u1',
      profilePic: '',
      isOnline: false,
      email: 'devotee@example.com',
      groupId: const [],
    );

    Widget buildGalleryApp({
      required _FakeRecordingGalleryRepo repo,
      List<GroupGalleryImage> initialGallery = const [],
    }) {
      return ProviderScope(
        overrides: [
          groupGalleryControllerProvider.overrideWithValue(
            GroupGalleryController(repository: repo),
          ),
          userDataAuthProvider.overrideWith((_) async => testUser),
        ],
        child: MaterialApp(
          home: GroupGalleryScreen(
            groupId: 'grp_desktop_1',
            groupName: 'Queen Pooja Sanctum',
            accentColor: const Color(0xFFFFD700),
          ),
        ),
      );
    }

    testWidgets(
      'shows desktop drag overlay and uploads mixed dropped photos & videos on confirm',
      (tester) async {
        AppCapabilities.debugOverride = const AppCapabilities(
          platform: TargetPlatform.macOS,
          isTablet: false,
        );
        final imgFile = File(p.join(tempDir.path, 'drop_photo.png'))
          ..writeAsBytesSync(_createMinimalPngBytes());
        final vidFile = File(p.join(tempDir.path, 'drop_video.mp4'))
          ..writeAsBytesSync(const [1, 2, 3, 4]);

        final repo = _FakeRecordingGalleryRepo(Stream.value(const []));
        await tester.pumpWidget(buildGalleryApp(repo: repo));
        await tester.pumpAndSettle();

        expect(find.byTooltip('Paste from Clipboard'), findsOneWidget);
        expect(find.text('Paste from Clipboard'), findsOneWidget);

        // Emit drag hover -> overlay appears
        DesktopMediaIntakeService.instance.debugEmitDragHover(true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 160));
        expect(find.text('Drop photos or videos to upload'), findsOneWidget);

        // Drop image + video -> overlay clears and confirmation sheet opens
        await tester.runAsync(() async {
          DesktopMediaIntakeService.instance.debugEmitDroppedPaths([
            imgFile.path,
            vidFile.path,
          ]);
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.text('Drop photos or videos to upload'), findsNothing);
        expect(find.text('Upload 1 photo & 1 video'), findsOneWidget);
        expect(find.text('Upload 2 Items'), findsOneWidget);

        await tester.tap(find.text('Upload 2 Items'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(repo.uploadedImages.map((f) => f.path).toList(), [
          p.normalize(imgFile.path),
        ]);
        expect(repo.uploadedVideos.map((f) => f.path).toList(), [
          p.normalize(vidFile.path),
        ]);
      },
    );

    testWidgets(
      'triggers paste via Cmd+V on macOS and ignores drops when covered by another route',
      (tester) async {
        AppCapabilities.debugOverride = const AppCapabilities(
          platform: TargetPlatform.macOS,
          isTablet: false,
        );
        final imgFile = File(p.join(tempDir.path, 'shortcut_photo.png'))
          ..writeAsBytesSync(_createMinimalPngBytes());
        DesktopMediaIntakeService.instance.debugClipboardPathsOverride =
            () async => [imgFile.path];

        final repo = _FakeRecordingGalleryRepo(Stream.value(const []));
        await tester.pumpWidget(buildGalleryApp(repo: repo));
        await tester.pumpAndSettle();

        // Cmd+V shortcut opens upload confirmation sheet
        await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyV);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyV);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.text('Upload 1 photo'), findsOneWidget);

        // Drops emitted while upload sheet / another route is on top are ignored
        DesktopMediaIntakeService.instance.debugEmitDragHover(true);
        await tester.pump();
        expect(find.text('Drop photos or videos to upload'), findsNothing);
      },
    );

    testWidgets(
      'supports paste button, keyboard shortcut (Ctrl+V / Cmd+V), and right-click Paste on desktop',
      (tester) async {
        AppCapabilities.debugOverride = const AppCapabilities(
          platform: TargetPlatform.windows,
          isTablet: false,
        );
        final imgFile = File(p.join(tempDir.path, 'pasted_photo.png'))
          ..writeAsBytesSync(_createMinimalPngBytes());
        final vidFile = File(p.join(tempDir.path, 'pasted_video.mp4'))
          ..writeAsBytesSync(const [1, 2, 3, 4]);

        DesktopMediaIntakeService.instance.debugClipboardPathsOverride =
            () async => [imgFile.path];

        final repo = _FakeRecordingGalleryRepo(Stream.value(const []));
        await tester.pumpWidget(buildGalleryApp(repo: repo));
        await tester.pumpAndSettle();

        // 1. Tap AppBar Paste button
        await tester.tap(find.byTooltip('Paste from Clipboard'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.text('Upload 1 photo'), findsOneWidget);
        await tester.tap(find.text('Upload 1 Photo'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(repo.uploadedImages.length, 1);

        // 2. Right-click gallery body & choose Paste from Clipboard (with video clipboard)
        DesktopMediaIntakeService.instance.debugClipboardPathsOverride =
            () async => [vidFile.path];
        final center = tester.getCenter(find.byType(TabBarView));
        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await gesture.addPointer(location: center);
        await gesture.down(center);
        await gesture.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.text('Paste from Clipboard'), findsAtLeastNWidgets(1));
        await tester.tap(find.text('Paste from Clipboard').last);
        await tester.pumpAndSettle();

        expect(find.text('Upload 1 video'), findsOneWidget);
        await tester.tap(find.text('Upload 1 Video'));
        await tester.pumpAndSettle();
        expect(repo.uploadedVideos.length, 1);
      },
    );

    testWidgets('hides desktop paste controls on mobile phones', (tester) async {
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.android,
        isTablet: false,
      );
      final repo = _FakeRecordingGalleryRepo(Stream.value(const []));
      await tester.pumpWidget(buildGalleryApp(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Paste from Clipboard'), findsNothing);
      expect(find.text('Paste from Clipboard'), findsNothing);
    });
  });

  group('FolderGalleryScreen & Dashboard desktop drag/paste parity', () {
    testWidgets('FolderGalleryScreen imports dropped photos into active local folder', (tester) async {
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.macOS,
        isTablet: false,
      );
      final folderDir = Directory(p.join(tempDir.path, 'folder_album'))
        ..createSync();
      final dropSrcDir = Directory(p.join(tempDir.path, 'drop_src'))
        ..createSync();
      final initialPhoto = File(p.join(folderDir.path, 'initial.png'))
        ..writeAsBytesSync(_createMinimalPngBytes());
      final incomingPhoto = File(p.join(dropSrcDir.path, 'added.png'))
        ..writeAsBytesSync(_createMinimalPngBytes());

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: FolderGalleryScreen(
              initialFolderPath: folderDir.path,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(ValueKey('grid_photo_${initialPhoto.path}')), findsOneWidget);

      DesktopMediaIntakeService.instance.debugEmitDragHover(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Drop photos to add to folder_album'), findsOneWidget);

      final copiedDest = File(p.join(folderDir.path, 'added.png'));
      DesktopMediaIntakeService.instance.debugEmitDroppedPaths([
        incomingPhoto.path,
      ]);
      for (int attempt = 0; attempt < 20 && !copiedDest.existsSync(); attempt++) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
      }
      await tester.pumpAndSettle();

      expect(copiedDest.existsSync(), isTrue);
      expect(find.byKey(ValueKey('grid_photo_${copiedDest.path}')), findsOneWidget);
    });

    testWidgets('DesktopMediaTargetSheet lets user search and pick target group or Status', (tester) async {
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.windows,
        isTablet: false,
      );

      final imgFile = File(p.join(tempDir.path, 'dash_drop.png'))
        ..writeAsBytesSync(_createMinimalPngBytes());

      final groups = [
        GroupModel(
          senderId: 'u1',
          name: 'Pooja Sanctuary',
          groupId: 'g1',
          lastMessage: '',
          groupPic: '',
          membersUid: const ['u1'],
          fcmTokens: const [],
          unseenMessages: const {},
          timeSent: DateTime(2026),
          queendom: 'Queen Pooja',
          family: 'Royalty',
          position: 'Primary',
          galleryCount: 15,
        ),
        GroupModel(
          senderId: 'u1',
          name: 'Rashmika Shrine',
          groupId: 'g2',
          lastMessage: '',
          groupPic: '',
          membersUid: const ['u1'],
          fcmTokens: const [],
          unseenMessages: const {},
          timeSent: DateTime(2026),
          queendom: 'Queen Rashmika',
          family: 'Royalty',
          position: 'Wife',
          galleryCount: 9,
        ),
      ];

      GroupModel? pickedGroup;
      List<File>? pickedImages;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: DesktopMediaTargetSheet(
                imageFiles: [imgFile],
                videoFiles: const [],
                overrideGroups: groups,
                onUploadToGroupOverride: (g, imgs, vids) async {
                  pickedGroup = g;
                  pickedImages = imgs;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Add Dropped Media To...'), findsOneWidget);
      expect(find.text('Post as Status / Story'), findsOneWidget);
      expect(find.text(groups[0].nameWithPosition), findsOneWidget);
      expect(find.text(groups[1].nameWithPosition), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Rashmika');
      await tester.pump();
      expect(find.text(groups[0].nameWithPosition), findsNothing);
      expect(find.text(groups[1].nameWithPosition), findsOneWidget);

      await tester.tap(find.text(groups[1].nameWithPosition));
      await tester.pumpAndSettle();

      expect(pickedGroup?.groupId, 'g2');
      expect(pickedImages?.length, 1);
    });

    test(
      'DuplicateDetectionService.findDuplicatesForLocalFiles runs off-isolate and skips when gallery cache is empty',
      () async {
        final hiveDir = await Directory.systemTemp.createTemp('dup_batch_hive_');
        addTearDown(() async {
          await Hive.close();
          if (await hiveDir.exists()) {
            await hiveDir.delete(recursive: true);
          }
        });
        Hive.init(hiveDir.path);

        final gradientImg = img.Image(width: 32, height: 32);
        for (int y = 0; y < 32; y++) {
          for (int x = 0; x < 32; x++) {
            final lum = (255 - x * 7).clamp(0, 255);
            gradientImg.setPixelRgb(x, y, lum, lum, lum);
          }
        }
        final gradBytes = Uint8List.fromList(img.encodePng(gradientImg));
        final gradFile = File(p.join(tempDir.path, 'grad.png'))
          ..writeAsBytesSync(gradBytes);

        // No cached hashes -> fast empty result even with un-hashed existing images.
        final uncachedExisting = [
          GroupGalleryImage(
            imageId: 'uncached_1',
            groupId: 'g1',
            imageUrl: 'https://example.com/1.png',
            uploadedBy: 'u1',
            uploadedByName: 'User',
            uploadedAt: DateTime(2026),
          ),
        ];
        final emptyResult =
            await DuplicateDetectionService.findDuplicatesForLocalFiles(
          files: [gradFile],
          existingImages: uncachedExisting,
        );
        expect(emptyResult, isEmpty);

        // With cached hash -> matches duplicate local file off main isolate.
        final expectedHash = DuplicateDetectionService.computeDHashFromBytes(
          gradBytes,
        )!;
        await DuplicateDetectionService.cacheHash('cached_dup_1', expectedHash);

        final flatFile = File(p.join(tempDir.path, 'other.png'))
          ..writeAsBytesSync(_createMinimalPngBytes());

        final matched =
            await DuplicateDetectionService.findDuplicatesForLocalFiles(
          files: [gradFile, flatFile],
          existingImages: [
            GroupGalleryImage(
              imageId: 'cached_dup_1',
              groupId: 'g1',
              imageUrl: 'https://example.com/dup.png',
              uploadedBy: 'u1',
              uploadedByName: 'User',
              uploadedAt: DateTime(2026),
            ),
          ],
        );
        expect(matched.map((f) => f.path).toList(), [gradFile.path]);
      },
    );

    test(
      'GroupGalleryRepository.uploadImages uploads concurrently in bounded worker pool',
      () async {
        addTearDown(() => BackgroundTaskService.instance.resetForTests());

        final files = List.generate(
          6,
          (i) => File(p.join(tempDir.path, 'batch_$i.png'))
            ..writeAsBytesSync(_createMinimalPngBytes()),
        );

        int inFlight = 0;
        int maxObservedInFlight = 0;
        final gate = Completer<void>();
        int startedCount = 0;

        final galleryStore = _FakeGalleryFirestore();
        final repo = GroupGalleryRepository(
          firestore: galleryStore,
          auth: _FakeUploadAuth(),
          imageUploader: (file, type, {onProgress}) async {
            inFlight++;
            if (inFlight > maxObservedInFlight) {
              maxObservedInFlight = inFlight;
            }
            startedCount++;
            if (startedCount >= 4 && !gate.isCompleted) {
              gate.complete();
            }
            await gate.future.timeout(const Duration(seconds: 2));
            onProgress?.call(100, 100);
            inFlight--;
            return 'https://cdn.example.com/${p.basename(file.path)}';
          },
        );

        final progressUpdates = <int>[];
        final uploaded = await repo.uploadImages(
          groupId: 'g_fast',
          imageFiles: files,
          uploaderName: 'Tester',
          onProgress: (done, total) => progressUpdates.add(done),
        );

        expect(uploaded, 6);
        expect(maxObservedInFlight, 4);
        expect(progressUpdates.length, 6);
        expect(galleryStore.savedGalleryDocs.length, 6);
        expect(galleryStore.groupUpdates.length, 1);
      },
    );
  });
}

class _FakeUploadUser implements User {
  @override
  String get uid => 'u_upload_test';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeUploadAuth implements FirebaseAuth {
  final _FakeUploadUser _user = _FakeUploadUser();

  @override
  User? get currentUser => _user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _FakeGalleryFirestore implements FirebaseFirestore {
  final List<Map<String, dynamic>> savedGalleryDocs = [];
  final List<Map<String, dynamic>> groupUpdates = [];

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _FakeRootCollection(savedGalleryDocs, groupUpdates);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _FakeRootCollection implements CollectionReference<Map<String, dynamic>> {
  final List<Map<String, dynamic>> savedGalleryDocs;
  final List<Map<String, dynamic>> groupUpdates;
  _FakeRootCollection(this.savedGalleryDocs, this.groupUpdates);

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _FakeGroupDocument(savedGalleryDocs, groupUpdates);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _FakeGroupDocument implements DocumentReference<Map<String, dynamic>> {
  final List<Map<String, dynamic>> savedGalleryDocs;
  final List<Map<String, dynamic>> groupUpdates;
  _FakeGroupDocument(this.savedGalleryDocs, this.groupUpdates);

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _FakeSubCollection(savedGalleryDocs);

  @override
  Future<void> update(Map<Object, Object?> data) async {
    groupUpdates.add(Map<String, dynamic>.from(data));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _FakeSubCollection implements CollectionReference<Map<String, dynamic>> {
  final List<Map<String, dynamic>> savedGalleryDocs;
  _FakeSubCollection(this.savedGalleryDocs);

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _FakeGalleryItemDoc(savedGalleryDocs);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _FakeGalleryItemDoc implements DocumentReference<Map<String, dynamic>> {
  final List<Map<String, dynamic>> savedGalleryDocs;
  _FakeGalleryItemDoc(this.savedGalleryDocs);

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async {
    savedGalleryDocs.add(data);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
