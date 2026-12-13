import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/features/chat/widgets/forward_message_sheet.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/features/group/controller/group_gallery_controller.dart';
import 'package:worship_chat/features/group/repository/group_gallery_repository.dart';
import 'package:worship_chat/features/group/screens/edit_group_screen.dart';
import 'package:worship_chat/features/group/screens/group_gallery_screen.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_gallery_image.dart';

class FakeGroupGallerySelectionRepo extends Fake
    implements GroupGalleryRepository {
  final Stream<List<GroupGalleryImage>> stream;
  final List<String> deletedImageIds = [];

  FakeGroupGallerySelectionRepo(this.stream);

  @override
  Stream<List<GroupGalleryImage>> getGalleryStream(String groupId) => stream;

  @override
  Future<int> getGalleryCount(String groupId) async => 0;

  @override
  Future<void> deleteImage(String groupId, String imageId) async {
    deletedImageIds.add(imageId);
  }

  @override
  Future<int> uploadImages({
    required String groupId,
    required List<File> imageFiles,
    required String uploaderName,
    String? caption,
    void Function(int uploaded, int total)? onProgress,
  }) async => imageFiles.length;

  @override
  Future<int> uploadVideos({
    required String groupId,
    required List<File> videoFiles,
    required String uploaderName,
    String? caption,
    void Function(int uploaded, int total)? onProgress,
  }) async => videoFiles.length;
}

class FakeGroupCtrlForGalleryEdit extends Fake implements GroupController {
  final List<GroupModel> cachedGroups;
  FakeGroupCtrlForGalleryEdit(this.cachedGroups);

  @override
  List<GroupModel> getCachedGroups(String category) => cachedGroups;

  @override
  Future<List<int>> getTakenPriorities({
    required String queendom,
    required String position,
    String? excludeGroupId,
  }) async =>
      const [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    AppCapabilities.debugOverride = const AppCapabilities(
      platform: TargetPlatform.android,
      isTablet: false,
    );
  });

  tearDown(() => AppCapabilities.debugOverride = null);

  final List<GroupGalleryImage> testPhotos = [
    GroupGalleryImage(
      imageId: 'img_1',
      groupId: 'group_test_1',
      imageUrl: 'https://example.com/p1.jpg',
      uploadedBy: 'u1',
      uploadedByName: 'Alice',
      uploadedAt: DateTime(2026, 1, 1),
      mediaType: 'image',
    ),
    GroupGalleryImage(
      imageId: 'img_2',
      groupId: 'group_test_1',
      imageUrl: 'https://example.com/p2.jpg',
      uploadedBy: 'u1',
      uploadedByName: 'Alice',
      uploadedAt: DateTime(2026, 1, 2),
      mediaType: 'image',
    ),
    GroupGalleryImage(
      imageId: 'img_3',
      groupId: 'group_test_1',
      imageUrl: 'https://example.com/p3.jpg',
      uploadedBy: 'u2',
      uploadedByName: 'Bob',
      uploadedAt: DateTime(2026, 1, 3),
      mediaType: 'image',
    ),
  ];

  test('ForwardMessageSheet supports single and multiple payloads', () {
    const singlePayload = ForwardMessagePayload(
      text: 'Photo 1',
      messageType: 'image',
      fileMessageData: 'https://example.com/1.jpg',
    );
    final sheetSingle = ForwardMessageSheet(payload: singlePayload);
    expect(sheetSingle.payloads.length, 1);
    expect(sheetSingle.payload.fileMessageData, 'https://example.com/1.jpg');

    const multiplePayloads = [
      ForwardMessagePayload(
        text: 'Photo 1',
        messageType: 'image',
        fileMessageData: 'https://example.com/1.jpg',
      ),
      ForwardMessagePayload(
        text: 'Video 1',
        messageType: 'video',
        fileMessageData: 'https://example.com/v1.mp4',
      ),
    ];
    final sheetMulti = ForwardMessageSheet(payloads: multiplePayloads);
    expect(sheetMulti.payloads.length, 2);
    expect(sheetMulti.payloads[0].isImage, isTrue);
    expect(sheetMulti.payloads[1].isVideo, isTrue);
    expect(sheetMulti.payload.fileMessageData, 'https://example.com/1.jpg');
  });

  testWidgets(
    'GroupGalleryScreen renders Photos & Videos tabs with accurate counts and switches cleanly',
    (tester) async {
      final streamController =
          StreamController<List<GroupGalleryImage>>.broadcast();
      final fakeRepo = FakeGroupGallerySelectionRepo(streamController.stream);
      final controller = GroupGalleryController(repository: fakeRepo);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            groupGalleryControllerProvider.overrideWithValue(controller),
          ],
          child: const MaterialApp(
            home: GroupGalleryScreen(
              groupId: 'group_test_1',
              groupName: 'Test Royal Group',
              accentColor: Color(0xFFE91E63),
            ),
          ),
        ),
      );

      await tester.pump();

      streamController.add(testPhotos);
      await tester.pumpAndSettle();

      expect(find.text('Gallery'), findsOneWidget);
      expect(find.text('Photos'), findsOneWidget);
      expect(find.text('Videos'), findsOneWidget);
      expect(find.text('3'), findsNWidgets(2));
      expect(find.text('0'), findsOneWidget);
      expect(find.text('Add Photos'), findsOneWidget);

      await tester.tap(find.text('Videos'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(FloatingActionButton, 'Add Videos'),
        findsOneWidget,
      );

      await tester.tap(find.text('Photos'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(FloatingActionButton, 'Add Photos'),
        findsOneWidget,
      );

      await streamController.close();
    },
  );

  testWidgets(
    'Long-pressing a gallery item opens AI companion photo options sheet',
    (tester) async {
      final streamController =
          StreamController<List<GroupGalleryImage>>.broadcast();
      final fakeRepo = FakeGroupGallerySelectionRepo(streamController.stream);
      final controller = GroupGalleryController(repository: fakeRepo);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            groupGalleryControllerProvider.overrideWithValue(controller),
          ],
          child: const MaterialApp(
            home: GroupGalleryScreen(
              groupId: 'group_test_1',
              groupName: 'Test Royal Group',
              accentColor: Color(0xFFE91E63),
            ),
          ),
        ),
      );

      await tester.pump();
      streamController.add(testPhotos);
      await tester.pumpAndSettle();

      final firstGridTile = find
          .descendant(
            of: find.byType(SliverGrid),
            matching: find.byType(GestureDetector),
          )
          .first;
      await tester.longPress(firstGridTile);
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text('Forward Photo'), findsOneWidget);
      expect(find.text('Save to Collection'), findsOneWidget);
      expect(find.text('Remove Text'), findsOneWidget);
      expect(find.text('Wallpaper & Home Widget'), findsOneWidget);
      expect(find.text('Set as Profile Pic'), findsOneWidget);

      final dynamic widgetsAppState = tester.state(find.byType(WidgetsApp));
      await widgetsAppState.didPopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsNothing);

      await streamController.close();
    },
  );

  testWidgets(
    'Action toolbar displays cleanly with long group title and toggles Shuffle / Restore order',
    (tester) async {
      final streamController =
          StreamController<List<GroupGalleryImage>>.broadcast();
      final fakeRepo = FakeGroupGallerySelectionRepo(streamController.stream);
      final controller = GroupGalleryController(repository: fakeRepo);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            groupGalleryControllerProvider.overrideWithValue(controller),
          ],
          child: const MaterialApp(
            home: GroupGalleryScreen(
              groupId: 'group_test_1',
              groupName:
                  'Aura Elixiria Goddess Rashmika Mandanna Supreme Queendom',
              accentColor: Color(0xFFE91E63),
            ),
          ),
        ),
      );

      await tester.pump();
      streamController.add(testPhotos);
      await tester.pumpAndSettle();

      expect(
        find.text('Aura Elixiria Goddess Rashmika Mandanna Supreme Queendom'),
        findsOneWidget,
      );

      expect(find.text('Gallery'), findsOneWidget);
      expect(find.text('3'), findsNWidgets(2));

      expect(find.byTooltip('Shuffle'), findsOneWidget);
      expect(find.byTooltip('Multi-Gallery Shuffle'), findsOneWidget);
      expect(find.byTooltip('Slideshow'), findsOneWidget);
      expect(find.byTooltip('Download all as ZIP'), findsOneWidget);
      expect(find.byTooltip('Smart Duplicate Finder'), findsOneWidget);
      expect(find.byTooltip('Restore order'), findsNothing);

      await tester.tap(find.byTooltip('Shuffle'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Shuffle again (multi-shuffle)'), findsOneWidget);
      expect(find.byTooltip('Restore order'), findsOneWidget);
      expect(find.byIcon(Icons.format_list_numbered_rounded), findsOneWidget);

      await tester.tap(find.byTooltip('Restore order'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Shuffle'), findsOneWidget);
      expect(find.byTooltip('Restore order'), findsNothing);
      expect(find.byIcon(Icons.shuffle_rounded), findsOneWidget);

      await streamController.close();
    },
  );

  testWidgets(
    'GroupGalleryScreen shows Edit Group action on desktop and opens EditGroupScreen',
    (tester) async {
      addTearDown(() => AppCapabilities.debugOverride = null);
      final testGroup = GroupModel(
        senderId: 'user1',
        name: 'Shilpa Shetty',
        groupId: 'group_test_1',
        lastMessage: 'All Hail',
        groupPic: '',
        membersUid: const ['user1'],
        fcmTokens: const [],
        unseenMessages: const {},
        queendom: 'Queen Pooja',
        position: 'Golden Blossom Goddess',
        family: 'None',
        priority: 1,
        order: 1,
        livingPlace: 'GOLDEN SANCTUM OF GOLDEN BLOSSOM GODDESS SHILPA SHETTY',
        wish: 'All Hail Golden Blossom Goddess Shilpa Shetty',
      );

      final fakeRepo = FakeGroupGallerySelectionRepo(Stream.value(testPhotos));
      final galleryController = GroupGalleryController(repository: fakeRepo);
      final groupController = FakeGroupCtrlForGalleryEdit([testGroup]);

      // Hidden on mobile phone
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.android,
        isTablet: false,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            groupGalleryControllerProvider.overrideWithValue(galleryController),
            groupControllerProvider.overrideWithValue(groupController),
          ],
          child: const MaterialApp(
            home: GroupGalleryScreen(
              groupId: 'group_test_1',
              groupName: 'Golden Blossom Goddess Shilpa Shetty',
              accentColor: Color(0xFFFFD700),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Edit Group'), findsNothing);

      // Visible on macOS & Windows and navigates to EditGroupScreen via cache resolution
      for (final platform in const [
        TargetPlatform.macOS,
        TargetPlatform.windows,
      ]) {
        AppCapabilities.debugOverride = AppCapabilities(
          platform: platform,
          isTablet: false,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              groupGalleryControllerProvider
                  .overrideWithValue(galleryController),
              groupControllerProvider.overrideWithValue(groupController),
            ],
            child: const MaterialApp(
              home: GroupGalleryScreen(
                groupId: 'group_test_1',
                groupName: 'Golden Blossom Goddess Shilpa Shetty',
                accentColor: Color(0xFFFFD700),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byTooltip('Edit Group'), findsOneWidget);
        await tester.tap(find.byTooltip('Edit Group'));
        await tester.pumpAndSettle();

        expect(find.byType(EditGroupScreen), findsOneWidget);
        expect(find.text('Edit Group'), findsOneWidget);
        expect(find.text('Shilpa Shetty'), findsOneWidget);

        // Pop back cleanly
        final dynamic widgetsAppState = tester.state(find.byType(WidgetsApp));
        await widgetsAppState.didPopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(EditGroupScreen), findsNothing);
      }
    },
  );

  testWidgets(
    'Desktop GroupGalleryScreen displays mistress 3D Crown preview button and opens Vault in original color',
    (tester) async {
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.macOS,
        isTablet: false,
      );
      final fakeRepo = FakeGroupGallerySelectionRepo(Stream.value(testPhotos));
      final galleryController = GroupGalleryController(repository: fakeRepo);
      final mainElfwitch = GroupModel(
        senderId: 'u1',
        name: 'Shilpa Shetty',
        groupId: 'group_test_1',
        lastMessage: '',
        groupPic: '',
        membersUid: const ['u1'],
        fcmTokens: const [],
        unseenMessages: const {},
        queendom: 'Queen Pooja',
        position: 'Elfwitch',
        family: 'Main',
      );
      final groupController = FakeGroupCtrlForGalleryEdit([mainElfwitch]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            groupGalleryControllerProvider.overrideWithValue(galleryController),
            groupControllerProvider.overrideWithValue(groupController),
          ],
          child: const MaterialApp(
            home: GroupGalleryScreen(
              groupId: 'group_test_1',
              groupName: 'Shilpa Shetty',
              accentColor: Color(0xFF2ECC71),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));

      final crownButton = find.byKey(const ValueKey('gallery_crown_preview_button'));
      expect(crownButton, findsOneWidget);
      expect(find.text('Main Elfwitch Crown'), findsOneWidget);

      await tester.tap(crownButton);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('MAIN ELFWITCH'), findsOneWidget);
      expect(find.text('SHILPA SHETTY • HOUSE OF MAIN CROWN'), findsOneWidget);
      expect(find.text('GOLD'), findsNothing);
      expect(find.text('MOONLIT'), findsNothing);
      expect(find.text('RUBY'), findsNothing);
      expect(find.text('OBSIDIAN'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
