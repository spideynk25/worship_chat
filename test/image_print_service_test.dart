import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/common/utils/image_print_service.dart';
import 'package:worship_chat/features/bookmark/controller/bookmark_controller.dart';
import 'package:worship_chat/features/bookmark/screens/bookmark_screen.dart';
import 'package:worship_chat/features/group/screens/recent_gallery_photos_screen.dart';
import 'package:worship_chat/models/bookmark_model.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_gallery_image.dart';

class _FakeBookmarkController extends Fake implements BookmarkController {
  @override
  Stream<bool> isBookmarked(String imageUrl) => Stream.value(false);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('worship_chat/device');

  tearDown(() {
    ImagePrintService.debugPrintOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('ImagePrintService', () {
    test('returns false for empty path without invoking native channel',
        () async {
      var invoked = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        invoked = true;
        return true;
      });

      final ok = await ImagePrintService.printImage('   ');
      expect(ok, isFalse);
      expect(invoked, isFalse);
    });

    test(
        'invokes printImage MethodChannel with resolved file path and sanitized title',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('print_svc_test_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final imgFile = File('${tempDir.path}/sample.jpg')
        ..writeAsBytesSync(const [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);

      MethodCall? captured;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        captured = call;
        return true;
      });

      final ok = await ImagePrintService.printImage(
        imgFile.path,
        title: '  Royal\nPhoto   Card  ',
      );

      expect(ok, isTrue);
      expect(captured, isNotNull);
      expect(captured!.method, 'printImage');
      final args = Map<String, dynamic>.from(captured!.arguments as Map);
      expect(args['path'], imgFile.path);
      expect(args['title'], 'Royal Photo Card');
    });

    testWidgets(
      'BookmarkFullscreenViewer renders Print photo button and invokes print service',
      (tester) async {
        String? printedUrl;
        String? printedTitle;
        ImagePrintService.debugPrintOverride = (url, {title}) async {
          printedUrl = url;
          printedTitle = title;
          return true;
        };

        final bookmark = BookmarkModel(
          bookmarkId: 'bm_1',
          userId: 'u_1',
          userName: 'Anu Rashmika',
          userProfilePic: '',
          imageUrl: 'https://example.com/photo.jpg',
          groupId: 'grp_1',
          groupName: 'Queen Pooja',
          bookmarkedAt: DateTime(2026, 12, 22),
        );

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: BookmarkFullscreenViewer(
                bookmarks: [bookmark],
                initialIndex: 0,
                isOwner: true,
                currentUserId: 'u_1',
                onRemove: (_) async {},
              ),
            ),
          ),
        );
        await tester.pump();

        final printBtn = find.byTooltip('Print photo');
        expect(printBtn, findsOneWidget);
        await tester.tap(printBtn);
        await tester.pump();

        expect(printedUrl, 'https://example.com/photo.jpg');
        expect(printedTitle, 'Queen Pooja');
      },
    );

    testWidgets(
      'RecentPhotoViewerScreen shows Print photo button for photos and hides it for videos',
      (tester) async {
        String? printedUrl;
        String? printedTitle;
        ImagePrintService.debugPrintOverride = (url, {title}) async {
          printedUrl = url;
          printedTitle = title;
          return true;
        };

        final group = GroupModel(
          senderId: 'u_1',
          name: 'Pooja',
          groupId: 'grp_1',
          lastMessage: '',
          groupPic: '',
          membersUid: const ['u_1'],
          fcmTokens: const [],
          unseenMessages: const {},
          position: 'Queen',
        );

        final photo = GroupGalleryImage(
          imageId: 'img_1',
          groupId: 'grp_1',
          imageUrl: 'https://example.com/recent.jpg',
          uploadedBy: 'u_1',
          uploadedByName: 'Anu Rashmika',
          uploadedAt: DateTime(2026, 12, 22),
          caption: 'Morning Portrait',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              bookmarkControllerProvider
                  .overrideWithValue(_FakeBookmarkController()),
            ],
            child: MaterialApp(
              home: RecentPhotoViewerScreen(
                key: const ValueKey('recent_photo'),
                images: [photo],
                initialIndex: 0,
                groupsById: {'grp_1': group},
              ),
            ),
          ),
        );
        await tester.pump();

        final printBtn = find.byTooltip('Print photo');
        expect(printBtn, findsOneWidget);
        await tester.tap(printBtn);
        await tester.pump();

        expect(printedUrl, 'https://example.com/recent.jpg');
        expect(printedTitle, 'Morning Portrait');

        final video = GroupGalleryImage(
          imageId: 'vid_1',
          groupId: 'grp_1',
          imageUrl: 'https://example.com/clip.mp4',
          uploadedBy: 'u_1',
          uploadedByName: 'Anu Rashmika',
          uploadedAt: DateTime(2026, 12, 22),
          mediaType: 'video',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              bookmarkControllerProvider
                  .overrideWithValue(_FakeBookmarkController()),
            ],
            child: MaterialApp(
              home: RecentPhotoViewerScreen(
                key: const ValueKey('recent_video'),
                images: [video],
                initialIndex: 0,
                groupsById: {'grp_1': group},
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byTooltip('Print photo'), findsNothing);
      },
    );
  });
}
