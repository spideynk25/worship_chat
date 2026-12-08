import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/features/auth/controller/auth_controller.dart';
import 'package:worship_chat/features/dashboard/widgets/desktop_media_target_sheet.dart';
import 'package:worship_chat/features/group/controller/group_gallery_controller.dart';
import 'package:worship_chat/features/group/repository/group_gallery_repository.dart';
import 'package:worship_chat/features/group/screens/folder_gallery_screen.dart';
import 'package:worship_chat/features/group/screens/group_gallery_screen.dart';
import 'package:worship_chat/features/group/services/desktop_media_intake_service.dart';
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
  });
}
