import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:share_handler/share_handler.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/share_intent_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/features/auth/controller/auth_controller.dart';
import 'package:worship_chat/features/chat/controller/chat_controller.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/features/group/services/gallery_media_service.dart';
import 'package:worship_chat/features/share/screens/share_upload_screen.dart';
import 'package:worship_chat/models/chat_contact.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/user_model.dart';

Uint8List _minimalPngBytes() {
  final image = img.Image(width: 2, height: 2);
  img.fill(image, color: img.ColorRgb8(255, 64, 129));
  return Uint8List.fromList(img.encodePng(image));
}

Uint8List _minimalBmpBytes() {
  final image = img.Image(width: 2, height: 2);
  img.fill(image, color: img.ColorRgb8(0, 200, 180));
  return Uint8List.fromList(img.encodeBmp(image));
}

class _FailingChatController implements ChatController {
  @override
  Stream<List<ChatContact>> chatContacts() => Stream.value([
        ChatContact(
          name: 'Devotee Friend',
          profilePic: '',
          uid: 'contact_1',
          timeSent: DateTime.now(),
          lastMessage: 'Hi',
          fcmToken: 'tok_1',
          unseenCount: false,
          chatBackgroundUrl: null,
        ),
      ]);

  @override
  Future<void> sendTextMessage(
    BuildContext context,
    String text,
    String receiverUserId,
    String messageType,
    dynamic file,
    String fcmToken,
    bool? unseenCount,
    String? chatBackgroundUrl,
    String type, {
    String? groupId,
    dynamic messageReplyOverride,
    bool clearReply = false,
  }) async {
    MediaSendTracker.recordFailure(Exception('Upload failed'));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _NoopGroupController implements GroupController {
  @override
  Stream<List<GroupModel>> getQueenPoojaStream() => Stream.value(const []);

  @override
  Stream<List<GroupModel>> getQueenRashmikaStream() => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ext_img_attach_test_');
    MediaSendTracker.clear();
  });

  tearDown(() async {
    AppCapabilities.debugOverride = null;
    MediaSendTracker.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('my.app/accounts'), null);
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('External image path & share intent normalization', () {
    test('normalizeExternalFilePath decodes file:// URIs with spaces and quotes', () {
      expect(
        normalizeExternalFilePath('"file:///tmp/My%20Vacation%20Photo.jpg"'),
        p.normalize('/tmp/My Vacation Photo.jpg'),
      );
      expect(
        normalizeExternalFilePath('file:///storage/emulated/0/DCIM/IMG_1.png'),
        p.normalize('/storage/emulated/0/DCIM/IMG_1.png'),
      );
    });

    test('isSupportedExternalImagePath covers HEIF, TIFF, BMP, WEBP, AVIF', () {
      for (final ext in [
        'jpg',
        'jpeg',
        'png',
        'webp',
        'gif',
        'heic',
        'heif',
        'bmp',
        'tif',
        'tiff',
        'avif',
      ]) {
        expect(
          isSupportedExternalImagePath('/tmp/photo.${ext.toUpperCase()}'),
          isTrue,
          reason: 'Expected .$ext to be recognized as an image',
        );
      }
      expect(isSupportedExternalImagePath('/tmp/notes.pdf'), isFalse);
      expect(isSupportedExternalImagePath('/tmp/clip.mp4'), isFalse);
    });

    test('extractSharedPayload decodes file:// URIs and classifies HEIF/TIFF as images', () {
      final media = SharedMedia(
        attachments: [
          SharedAttachment(
            path: 'file:///storage/My%20Shot.heif',
            type: SharedAttachmentType.file,
          ),
          SharedAttachment(
            path: '/storage/scan.tiff',
            type: SharedAttachmentType.file,
          ),
        ],
      );

      final payload = extractSharedPayload(media);

      expect(payload.type, SharedPayloadType.image);
      expect(payload.canUploadToGallery, isTrue);
      expect(payload.files.map((f) => f.path).toList(), [
        p.normalize('/storage/My Shot.heif'),
        p.normalize('/storage/scan.tiff'),
      ]);
      expect(extractImageFiles(media).length, 2);
    });

    test('sanitizeSharedPayloadForLaunch drops missing/empty files and converts BMP to PNG', () async {
      final validPng = File(p.join(tempDir.path, 'valid.png'))
        ..writeAsBytesSync(_minimalPngBytes());
      final validBmp = File(p.join(tempDir.path, 'legacy.bmp'))
        ..writeAsBytesSync(_minimalBmpBytes());
      final emptyFile = File(p.join(tempDir.path, 'empty.jpg'))..createSync();
      final missingPath = p.join(tempDir.path, 'missing.jpg');

      final payload = SharedPayload(
        type: SharedPayloadType.image,
        files: [validPng, validBmp, emptyFile, File(missingPath)],
        text: 'Shared memories',
      );

      final sanitized = await sanitizeSharedPayloadForLaunch(
        payload,
        outputDir: tempDir,
      );

      expect(sanitized.droppedCount, 2);
      expect(sanitized.payload.files.length, 2);
      expect(sanitized.payload.files[0].path, p.normalize(validPng.path));
      expect(p.extension(sanitized.payload.files[1].path).toLowerCase(), '.png');
      expect(sanitized.payload.files[1].existsSync(), isTrue);
      expect(sanitized.payload.files[1].lengthSync(), greaterThan(0));
    });

    test('sanitizeSharedPayloadForLaunch yields empty payload when all shared files are unreadable', () async {
      final emptyFile = File(p.join(tempDir.path, 'broken.jpg'))..createSync();
      final payload = SharedPayload(
        type: SharedPayloadType.image,
        files: [emptyFile, File(p.join(tempDir.path, 'absent.png'))],
      );

      final sanitized = await sanitizeSharedPayloadForLaunch(
        payload,
        outputDir: tempDir,
      );

      expect(sanitized.droppedCount, 2);
      expect(sanitized.payload.files, isEmpty);
      expect(sanitized.payload.isEmpty, isTrue);
    });
  });

  group('External image pickers & keyboard content insertion', () {
    testWidgets('pickImageFromSource rejects empty picked file with error message', (tester) async {
      final zeroFile = File(p.join(tempDir.path, 'empty.jpg'))..createSync();
      File? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  result = await pickImageFromSource(
                    context,
                    pickerOverride: () async => zeroFile.path,
                  );
                },
                child: const Text('Pick Single'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Pick Single'));
      await tester.pump();

      expect(result, isNull);
      expect(
        find.text('Selected image file was empty or unavailable.'),
        findsOneWidget,
      );
    });

    testWidgets('pickMultipleImagesFromGallery filters duplicates and empty files', (tester) async {
      final png1 = File(p.join(tempDir.path, 'one.png'))
        ..writeAsBytesSync(_minimalPngBytes());
      final empty = File(p.join(tempDir.path, 'zero.png'))..createSync();
      List<File> picked = const [];

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  picked = await pickMultipleImagesFromGallery(
                    context,
                    pickerOverride: () async => [
                      Uri.file(png1.path).toString(),
                      png1.path, // duplicate after decoding file://
                      empty.path,
                      p.join(tempDir.path, 'does_not_exist.jpg'),
                    ],
                  );
                },
                child: const Text('Pick Multi'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Pick Multi'));
      await tester.pump();

      expect(picked.length, 1);
      expect(picked.single.path, p.normalize(png1.path));
    });

    test('getFileFromKeyboardInsertedContent decodes file:// URI with spaces and handles Android content:// webp', () async {
      final spaceFile = File(p.join(tempDir.path, 'My Sticker Photo.webp'))
        ..writeAsBytesSync(const [82, 73, 70, 70, 12, 0, 0, 0]);
      final insertedFromUri = await getFileFromKeyboardInsertedContent(
        KeyboardInsertedContent(
          uri: Uri.file(spaceFile.path).toString(),
          mimeType: 'image/webp',
        ),
        tempDir,
      );
      expect(insertedFromUri?.path, p.normalize(spaceFile.path));

      final emptyFile = File(p.join(tempDir.path, 'zero_kb.png'))..createSync();
      final rejectedEmpty = await getFileFromKeyboardInsertedContent(
        KeyboardInsertedContent(
          uri: Uri.file(emptyFile.path).toString(),
          mimeType: 'image/png',
        ),
        tempDir,
      );
      expect(rejectedEmpty, isNull);

      final channelCopy = File(p.join(tempDir.path, 'kb_1.webp'))
        ..writeAsBytesSync(const [82, 73, 70, 70, 1, 2, 3, 4]);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('my.app/accounts'), (call) async {
        if (call.method == 'getFilePath') {
          return channelCopy.path;
        }
        return null;
      });

      final fromContentUri = await getFileFromKeyboardInsertedContent(
        const KeyboardInsertedContent(
          uri: 'content://com.google.android.inputmethod/item/123',
          mimeType: 'image/webp',
        ),
        tempDir,
      );
      expect(fromContentUri?.path, p.normalize(channelCopy.path));
      expect(p.extension(fromContentUri!.path), '.webp');
    });

    test('GalleryMediaService.pickImages normalizes file:// paths, drops empty files, and converts BMP', () async {
      final png = File(p.join(tempDir.path, 'gallery_ok.png'))
        ..writeAsBytesSync(_minimalPngBytes());
      final bmp = File(p.join(tempDir.path, 'gallery_bmp.bmp'))
        ..writeAsBytesSync(_minimalBmpBytes());
      final zero = File(p.join(tempDir.path, 'gallery_empty.jpg'))..createSync();

      final service = GalleryMediaService(
        isDesktop: true,
        temporaryDirectory: () async => tempDir,
      );
      final files = await service.pickImages(
        pickerOverride: () async => [
          Uri.file(png.path).toString(),
          bmp.path,
          zero.path,
        ],
      );

      expect(files.length, 2);
      expect(files[0].path, p.normalize(png.path));
      expect(p.extension(files[1].path).toLowerCase(), '.png');
    });
  });

  group('Preview resilience & upload failure handling', () {
    testWidgets('ExternalImageThumbnail guards missing/empty files, caps memory with ResizeImage, and handles decode errors', (tester) async {
      final missingFile = File(p.join(tempDir.path, 'absent.jpg'));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ExternalImageThumbnail(
                file: missingFile,
                width: 72,
                height: 72,
              ),
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);

      final emptyFile = File(p.join(tempDir.path, 'zero.jpg'))..createSync();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ExternalImageThumbnail(
                file: emptyFile,
                width: 72,
                height: 72,
              ),
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);

      final validFile = File(p.join(tempDir.path, 'corrupt.jpg'))
        ..writeAsBytesSync(const [1, 2, 3, 4, 5]);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ExternalImageThumbnail(
                file: validFile,
                width: 72,
                height: 72,
                cacheWidth: 220,
              ),
            ),
          ),
        ),
      );

      final imageWidget = tester.widget<Image>(find.byType(Image));
      expect(imageWidget.image, isA<ResizeImage>());
      expect((imageWidget.image as ResizeImage).width, 220);
      expect(imageWidget.errorBuilder, isNotNull);

      final fallback = imageWidget.errorBuilder!(
        tester.element(find.byType(Image)),
        Exception('Invalid image data'),
        StackTrace.empty,
      );
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: fallback)));
      expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
    });

    testWidgets('ShareUploadScreen reports failure and stays open when direct chat send fails', (tester) async {
      final testUser = UserModel(
        name: 'Tester',
        userName: 'tester',
        uid: 'u_1',
        profilePic: '',
        isOnline: true,
        email: 'tester@example.com',
        groupId: [],
      );
      final payload = SharedPayload(
        type: SharedPayloadType.image,
        files: [File('/tmp/ext_photo.jpg')],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            chatControllerProvider.overrideWithValue(_FailingChatController()),
            groupControllerProvider.overrideWithValue(_NoopGroupController()),
            userDataAuthProvider.overrideWith((ref) => Future.value(testUser)),
          ],
          child: MaterialApp(
            home: ShareUploadScreen(payload: payload),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Devotee Friend'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Send 1 photo to Devotee Friend'));
      await tester.pumpAndSettle();

      expect(find.text('QUEENDOM SHARE'), findsOneWidget);
      expect(
        find.text('⚠️ Upload failed. Please check your connection and try again.'),
        findsOneWidget,
      );
    });
  });
}
