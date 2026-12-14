import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/features/bookmark/controller/bookmark_controller.dart';
import 'package:worship_chat/features/bookmark/repository/bookmark_repository.dart';
import 'package:worship_chat/features/bookmark/screens/bookmark_screen.dart';
import 'package:worship_chat/features/bookmark/screens/collection_detail_screen.dart';
import 'package:worship_chat/features/bookmark/widgets/save_to_collection_sheet.dart';
import 'package:worship_chat/features/group/controller/group_gallery_controller.dart';
import 'package:worship_chat/features/group/repository/group_gallery_repository.dart';
import 'package:worship_chat/features/group/screens/group_gallery_screen.dart';
import 'package:worship_chat/features/home/screens/gallery_home_screen.dart'
    show galleryGroupsProvider;
import 'package:worship_chat/models/bookmark_collection_model.dart';
import 'package:worship_chat/models/bookmark_model.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_gallery_image.dart';

class _FakeGroupGalleryRepo extends Fake implements GroupGalleryRepository {
  @override
  Stream<List<GroupGalleryImage>> getGalleryStream(String groupId) =>
      Stream.value(const <GroupGalleryImage>[]);

  @override
  Future<int> getGalleryCount(String groupId) async => 0;
}

class _FakeAuth extends Fake implements FirebaseAuth {
  @override
  User? get currentUser => null;
}

// Firestore interfaces are replaced with isolated test doubles.
// ignore: subtype_of_sealed_class
class _FakeBatchDocRef extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  _FakeBatchDocRef(this.id);
  @override
  final String id;
}

// Firestore interfaces are replaced with isolated test doubles.
// ignore: subtype_of_sealed_class
class _FakeCollectionsRef extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _FakeBatchDocRef(path ?? '');
}

class _RecordedBatchUpdate {
  final String docId;
  final Map<String, dynamic> data;
  _RecordedBatchUpdate(this.docId, this.data);
}

class _FakeWriteBatch extends Fake implements WriteBatch {
  final List<_RecordedBatchUpdate> updates = [];
  bool committed = false;

  @override
  void update<T>(DocumentReference<T> document, T data) {
    updates.add(
      _RecordedBatchUpdate(
        document.id,
        Map<String, dynamic>.from(data as Map),
      ),
    );
  }

  @override
  Future<void> commit() async {
    committed = true;
  }
}

// Firestore interfaces are replaced with isolated test doubles.
// ignore: subtype_of_sealed_class
class _FakeBatchFirestore extends Fake implements FirebaseFirestore {
  final _FakeWriteBatch lastBatch = _FakeWriteBatch();

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _FakeCollectionsRef();

  @override
  WriteBatch batch() => lastBatch;
}

class FakeBookmarkController implements BookmarkController {
  final List<BookmarkCollectionModel> collections;
  final List<BookmarkModel> bookmarks;

  String? toggledColId;
  String? toggledBmId;
  bool? toggledIsInCol;
  String? movedBmId;
  String? movedTargetColId;
  List<String>? movedRemoveFromIds;

  FakeBookmarkController({
    this.collections = const [],
    this.bookmarks = const [],
  });

  @override
  BookmarkRepository get repository => throw UnimplementedError();

  @override
  Stream<List<BookmarkCollectionModel>> allCollections() =>
      Stream.value(collections);

  @override
  Stream<List<BookmarkCollectionModel>> collectionsForUser(String userId) {
    return Stream.value(collections);
  }

  @override
  Future<bool> toggleBookmarkInCollection({
    required String collectionId,
    required String bookmarkId,
    required bool isInCollection,
  }) async {
    toggledColId = collectionId;
    toggledBmId = bookmarkId;
    toggledIsInCol = isInCollection;
    return true;
  }

  @override
  Future<bool> replaceBookmarkImage({
    required String bookmarkId,
    required String newImageUrl,
  }) async =>
      true;

  @override
  Future<BookmarkCollectionModel?> createCollection({
    required String name,
    List<String> initialBookmarkIds = const [],
    String? coverImageUrl,
  }) async {
    return BookmarkCollectionModel(
      id: 'new_col_1',
      userId: 'test_user',
      name: name,
      bookmarkIds: initialBookmarkIds,
      coverImageUrl: coverImageUrl,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  @override
  Stream<bool> isBookmarked(String imageUrl) => Stream.value(false);

  @override
  Future<bool> toggleBookmark({
    required String imageUrl,
    required String groupId,
    required String groupName,
    required String userName,
    required String userProfilePic,
  }) async =>
      true;

  @override
  Future<bool> removeBookmark({
    required String bookmarkId,
    String? imageUrl,
  }) async =>
      true;

  @override
  Future<BookmarkToggleResult> toggleBookmarkWithResult({
    required String imageUrl,
    required String groupId,
    required String groupName,
    required String userName,
    required String userProfilePic,
  }) async =>
      const BookmarkToggleResult(isBookmarked: true, bookmarkId: 'test_bm_id');

  @override
  Future<String?> ensureBookmarked({
    required String imageUrl,
    required String groupId,
    required String groupName,
    required String userName,
    required String userProfilePic,
  }) async =>
      'test_bm_id';

  @override
  Future<String?> getBookmarkIdForImage(String imageUrl) async => 'test_bm_id';

  @override
  Stream<List<BookmarkModel>> myBookmarks() => Stream.value(bookmarks);

  @override
  Stream<List<BookmarkModel>> allBookmarks() => Stream.value(bookmarks);

  @override
  Stream<List<BookmarkModel>> bookmarksForUser(String userId) =>
      Stream.value(bookmarks);

  @override
  Future<bool> updateCollectionName({
    required String collectionId,
    required String newName,
  }) async =>
      true;

  @override
  Future<bool> deleteCollection(String collectionId) async => true;

  @override
  Future<bool> addBookmarkToCollection({
    required String collectionId,
    required String bookmarkId,
  }) async =>
      true;

  @override
  Future<bool> addBookmarksToCollection({
    required String collectionId,
    required List<String> bookmarkIds,
  }) async =>
      true;

  @override
  Future<bool> removeBookmarkFromCollection({
    required String collectionId,
    required String bookmarkId,
  }) async =>
      true;

  @override
  Future<bool> moveBookmarkToCollection({
    required String bookmarkId,
    required String targetCollectionId,
    List<String> removeFromCollectionIds = const [],
  }) async {
    movedBmId = bookmarkId;
    movedTargetColId = targetCollectionId;
    movedRemoveFromIds = List<String>.from(removeFromCollectionIds);
    return true;
  }
}

void main() {
  group('BookmarkToggleResult Unit Tests', () {
    test('Constructs with isBookmarked = true and bookmarkId', () {
      const result = BookmarkToggleResult(
        isBookmarked: true,
        bookmarkId: 'bm_abc_123',
      );
      expect(result.isBookmarked, isTrue);
      expect(result.bookmarkId, 'bm_abc_123');
    });

    test('Constructs with isBookmarked = false and null bookmarkId', () {
      const result = BookmarkToggleResult(
        isBookmarked: false,
        bookmarkId: null,
      );
      expect(result.isBookmarked, isFalse);
      expect(result.bookmarkId, isNull);
    });
  });

  group('SaveToCollectionSheet Widget Tests', () {
    testWidgets('Renders header, New Collection action, and collection list',
        (tester) async {
      final collections = [
        BookmarkCollectionModel(
          id: 'col_queen_pooja',
          userId: 'test_user',
          name: 'Queen Pooja Hegde',
          coverImageUrl: 'https://example.com/p1.jpg',
          bookmarkIds: const ['existing_bm'],
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
        BookmarkCollectionModel(
          id: 'col_queen_rashmika',
          userId: 'test_user',
          name: 'Queen Rashmika Mandanna',
          coverImageUrl: 'https://example.com/r1.jpg',
          bookmarkIds: const ['target_bm_id'],
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      ];

      final fakeController =
          FakeBookmarkController(collections: collections);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookmarkControllerProvider.overrideWithValue(fakeController),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SaveToCollectionSheet(
                bookmarkId: 'target_bm_id',
                imageUrl: 'https://example.com/r1.jpg',
                userId: 'test_user',
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Header checks
      expect(find.text('Save to Collection'), findsOneWidget);
      expect(find.text('Tap to add or remove from folders'), findsOneWidget);
      expect(find.text('New Collection'), findsOneWidget);

      // Collections checks
      expect(find.text('Queen Pooja Hegde'), findsOneWidget);
      expect(find.text('Queen Rashmika Mandanna'), findsOneWidget);

      // Rashmika already contains 'target_bm_id' -> has check icon
      expect(find.byIcon(Icons.check), findsOneWidget);

      // Tap Queen Pooja Hegde to add to collection
      await tester.tap(find.text('Queen Pooja Hegde'));
      await tester.pump();

      expect(fakeController.toggledColId, 'col_queen_pooja');
      expect(fakeController.toggledBmId, 'target_bm_id');
      expect(fakeController.toggledIsInCol, isFalse);
    });

    testWidgets('Tapping New Collection opens dialog and creates collection',
        (tester) async {
      final fakeController = FakeBookmarkController(collections: const []);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookmarkControllerProvider.overrideWithValue(fakeController),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SaveToCollectionSheet(
                bookmarkId: 'target_bm_id',
                imageUrl: 'https://example.com/test.jpg',
                userId: 'test_user',
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Tap "New Collection"
      await tester.tap(find.text('New Collection'));
      await tester.pumpAndSettle();

      // Verify dialog is shown
      expect(find.bySubtype<AlertDialog>(), findsOneWidget);
      expect(find.text('Collection name'), findsOneWidget);

      // Enter name and submit
      await tester.enterText(find.byType(TextField), 'My Queen Pooja Collection');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      // Dialog dismissed
      expect(find.bySubtype<AlertDialog>(), findsNothing);
    });

    testWidgets('Displays empty state message when no collections exist',
        (tester) async {
      final fakeController = FakeBookmarkController(collections: const []);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookmarkControllerProvider.overrideWithValue(fakeController),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SaveToCollectionSheet(
                bookmarkId: 'target_bm_id',
                imageUrl: 'https://example.com/test.jpg',
                userId: 'test_user',
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('No collections yet'), findsOneWidget);
      expect(
        find.text('Tap "New Collection" above to create your first folder.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'Move mode excludes source collection and moves bookmark on tap',
      (tester) async {
        final collections = [
          BookmarkCollectionModel(
            id: 'col_queen_pooja',
            userId: 'test_user',
            name: 'Queen Pooja Hegde',
            bookmarkIds: const [],
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
          BookmarkCollectionModel(
            id: 'col_queen_rashmika',
            userId: 'test_user',
            name: 'Queen Rashmika Mandanna',
            bookmarkIds: const ['target_bm_id'],
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        ];
        final fakeController = FakeBookmarkController(collections: collections);
        BookmarkCollectionModel? movedResult;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              bookmarkControllerProvider.overrideWithValue(fakeController),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => ElevatedButton(
                    onPressed: () async {
                      movedResult = await SaveToCollectionSheet.showMove(
                        context: ctx,
                        bookmarkId: 'target_bm_id',
                        imageUrl: 'https://example.com/r1.jpg',
                        userId: 'test_user',
                        sourceCollectionId: 'col_queen_rashmika',
                        sourceCollectionName: 'Queen Rashmika Mandanna',
                      );
                    },
                    child: const Text('Open Move'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Move'));
        await tester.pumpAndSettle();

        expect(find.text('Move to Collection'), findsOneWidget);
        expect(
          find.text('Move from "Queen Rashmika Mandanna" to another folder'),
          findsOneWidget,
        );
        expect(find.text('Queen Pooja Hegde'), findsOneWidget);
        expect(find.text('Queen Rashmika Mandanna'), findsNothing);

        await tester.tap(find.text('Queen Pooja Hegde'));
        await tester.pumpAndSettle();

        expect(fakeController.movedBmId, 'target_bm_id');
        expect(fakeController.movedTargetColId, 'col_queen_pooja');
        expect(fakeController.movedRemoveFromIds, ['col_queen_rashmika']);
        expect(movedResult?.id, 'col_queen_pooja');
      },
    );

    testWidgets(
      'Move mode without sourceCollectionId moves bookmark out of all current collections',
      (tester) async {
        final collections = [
          BookmarkCollectionModel(
            id: 'col_a',
            userId: 'test_user',
            name: 'Collection A',
            bookmarkIds: const ['target_bm_id'],
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
          BookmarkCollectionModel(
            id: 'col_b',
            userId: 'test_user',
            name: 'Collection B',
            bookmarkIds: const ['target_bm_id'],
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
          BookmarkCollectionModel(
            id: 'col_c',
            userId: 'test_user',
            name: 'Collection C',
            bookmarkIds: const [],
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        ];
        final fakeController = FakeBookmarkController(collections: collections);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              bookmarkControllerProvider.overrideWithValue(fakeController),
            ],
            child: const MaterialApp(
              home: Scaffold(
                body: SaveToCollectionSheet(
                  bookmarkId: 'target_bm_id',
                  imageUrl: 'https://example.com/test.jpg',
                  userId: 'test_user',
                  isMoveMode: true,
                ),
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Current'), findsNWidgets(2));
        await tester.tap(find.text('Collection C'));
        await tester.pump();

        expect(fakeController.movedBmId, 'target_bm_id');
        expect(fakeController.movedTargetColId, 'col_c');
        expect(fakeController.movedRemoveFromIds, ['col_a', 'col_b']);
      },
    );

    testWidgets(
      'Move mode New Collection creates folder and removes from source collection',
      (tester) async {
        final collections = [
          BookmarkCollectionModel(
            id: 'col_queen_rashmika',
            userId: 'test_user',
            name: 'Queen Rashmika',
            bookmarkIds: const ['target_bm_id'],
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        ];
        final fakeController = FakeBookmarkController(collections: collections);
        BookmarkCollectionModel? movedResult;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              bookmarkControllerProvider.overrideWithValue(fakeController),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => ElevatedButton(
                    onPressed: () async {
                      movedResult = await SaveToCollectionSheet.showMove(
                        context: ctx,
                        bookmarkId: 'target_bm_id',
                        imageUrl: 'https://example.com/r1.jpg',
                        userId: 'test_user',
                        sourceCollectionId: 'col_queen_rashmika',
                        sourceCollectionName: 'Queen Rashmika',
                      );
                    },
                    child: const Text('Open Move'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Move'));
        await tester.pumpAndSettle();

        expect(find.text('No other collections yet'), findsOneWidget);
        await tester.tap(find.text('New Collection'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), 'Divine Favorites');
        await tester.tap(find.text('Create'));
        await tester.pumpAndSettle();

        expect(fakeController.movedBmId, 'target_bm_id');
        expect(fakeController.movedTargetColId, 'new_col_1');
        expect(fakeController.movedRemoveFromIds, ['col_queen_rashmika']);
        expect(movedResult?.name, 'Divine Favorites');
      },
    );
  });

  group('Bookmark Gallery Navigation & Collection Move Integration Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.android,
        isTablet: false,
      );
    });

    tearDown(AppCapabilities.resetForTests);

    testWidgets(
      'BookmarkFullscreenViewer navigates to originating GroupGalleryScreen and moves between collections',
      (tester) async {
        final now = DateTime(2026, 5, 1);
        final bm1 = BookmarkModel(
          bookmarkId: 'bm_1',
          userId: 'u_me',
          userName: 'Tester',
          userProfilePic: '',
          imageUrl: 'https://example.com/bm1.jpg',
          groupId: 'grp_rashmika',
          groupName: 'Queen Rashmika',
          bookmarkedAt: now,
        );
        final bm2 = BookmarkModel(
          bookmarkId: 'bm_2',
          userId: 'u_me',
          userName: 'Tester',
          userProfilePic: '',
          imageUrl: 'https://example.com/bm2.jpg',
          groupId: '',
          groupName: '',
          bookmarkedAt: now,
        );

        final collections = [
          BookmarkCollectionModel(
            id: 'col_source',
            userId: 'u_me',
            name: 'Source Folder',
            bookmarkIds: const ['bm_1', 'bm_2'],
            createdAt: now,
            updatedAt: now,
          ),
          BookmarkCollectionModel(
            id: 'col_dest',
            userId: 'u_me',
            name: 'Destination Folder',
            bookmarkIds: const [],
            createdAt: now,
            updatedAt: now,
          ),
        ];

        final targetGroup = GroupModel(
          groupId: 'grp_rashmika',
          name: 'Queen Rashmika',
          groupPic: '',
          lastMessage: '',
          senderId: '',
          timeSent: now,
          membersUid: const ['u_me'],
          fcmTokens: const [],
          unseenMessages: const {},
          queendom: 'Queen Rashmika',
          position: 'Goddess',
        );

        final fakeController = FakeBookmarkController(
          collections: collections,
          bookmarks: [bm1, bm2],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              bookmarkControllerProvider.overrideWithValue(fakeController),
              galleryGroupsProvider.overrideWith(
                (_) => Stream.value([targetGroup]),
              ),
              groupGalleryControllerProvider.overrideWithValue(
                GroupGalleryController(repository: _FakeGroupGalleryRepo()),
              ),
            ],
            child: MaterialApp(
              home: BookmarkFullscreenViewer(
                bookmarks: [bm1, bm2],
                initialIndex: 0,
                currentUserId: 'u_me',
                isOwner: true,
                sourceCollectionId: 'col_source',
                sourceCollectionName: 'Source Folder',
                onRemove: null,
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // 1. Move to other collection removes moved item from current collection viewer
        expect(find.byTooltip('Move to other collection'), findsOneWidget);
        await tester.tap(find.byTooltip('Move to other collection'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text('Destination Folder'), findsOneWidget);
        await tester.tap(find.text('Destination Folder'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(fakeController.movedBmId, 'bm_1');
        expect(fakeController.movedTargetColId, 'col_dest');
        expect(fakeController.movedRemoveFromIds, ['col_source']);
        // Viewer now shows only bm_2 (which has no groupId -> Gallery button hidden)
        expect(find.text('1 / 1'), findsOneWidget);
        expect(find.text('Gallery'), findsNothing);

        // 2. Re-open on bm_1 and tap Gallery button to navigate to GroupGalleryScreen
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              bookmarkControllerProvider.overrideWithValue(fakeController),
              galleryGroupsProvider.overrideWith(
                (_) => Stream.value([targetGroup]),
              ),
              groupGalleryControllerProvider.overrideWithValue(
                GroupGalleryController(repository: _FakeGroupGalleryRepo()),
              ),
            ],
            child: MaterialApp(
              home: BookmarkFullscreenViewer(
                bookmarks: [bm1],
                initialIndex: 0,
                currentUserId: 'u_me',
                isOwner: true,
                onRemove: null,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Gallery'), findsOneWidget);
        await tester.tap(find.text('Gallery'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        final pushedGallery = tester.widget<GroupGalleryScreen>(
          find.byType(GroupGalleryScreen),
        );
        expect(pushedGallery.groupId, 'grp_rashmika');
        expect(pushedGallery.groupName, targetGroup.nameWithPosition);
      },
    );

    testWidgets(
      'CollectionDetailScreen options expose Go to Gallery and Move to Other Collection',
      (tester) async {
        final now = DateTime(2026, 5, 1);
        final bm1 = BookmarkModel(
          bookmarkId: 'bm_10',
          userId: 'u_me',
          userName: 'Tester',
          userProfilePic: '',
          imageUrl: 'https://example.com/bm10.jpg',
          groupId: 'grp_pooja',
          groupName: 'Queen Pooja',
          bookmarkedAt: now,
        );
        final colA = BookmarkCollectionModel(
          id: 'col_a',
          userId: 'u_me',
          name: 'Royal Collection',
          bookmarkIds: const ['bm_10'],
          createdAt: now,
          updatedAt: now,
        );
        final colB = BookmarkCollectionModel(
          id: 'col_b',
          userId: 'u_me',
          name: 'Archival Collection',
          bookmarkIds: const [],
          createdAt: now,
          updatedAt: now,
        );
        final poojaGroup = GroupModel(
          groupId: 'grp_pooja',
          name: 'Queen Pooja',
          groupPic: '',
          lastMessage: '',
          senderId: '',
          timeSent: now,
          membersUid: const ['u_me'],
          fcmTokens: const [],
          unseenMessages: const {},
          queendom: 'Queen Pooja',
          position: 'Supreme Goddess',
        );

        final fakeController = FakeBookmarkController(
          collections: [colA, colB],
          bookmarks: [bm1],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              bookmarkControllerProvider.overrideWithValue(fakeController),
              galleryGroupsProvider.overrideWith(
                (_) => Stream.value([poojaGroup]),
              ),
              groupGalleryControllerProvider.overrideWithValue(
                GroupGalleryController(repository: _FakeGroupGalleryRepo()),
              ),
            ],
            child: MaterialApp(
              home: CollectionDetailScreen(
                collection: colA,
                userId: 'u_me',
                currentUserId: 'u_me',
                isOwner: true,
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // Long-press the bookmark tile to open options sheet
        await tester.longPress(find.byIcon(Icons.bookmark));
        await tester.pumpAndSettle();

        expect(find.text('Go to Gallery'), findsOneWidget);
        expect(find.text('Move to Other Collection'), findsOneWidget);

        // Tap Go to Gallery -> navigates to GroupGalleryScreen for grp_pooja
        await tester.tap(find.text('Go to Gallery'));
        await tester.pumpAndSettle();

        final pushedGallery = tester.widget<GroupGalleryScreen>(
          find.byType(GroupGalleryScreen),
        );
        expect(pushedGallery.groupId, 'grp_pooja');
        expect(pushedGallery.groupName, poojaGroup.nameWithPosition);
      },
    );
  });

  group('BookmarkRepository.moveBookmarkToCollection Unit Tests', () {
    test(
      'batches atomic arrayRemove on deduplicated sources (excluding target) and arrayUnion on target',
      () async {
        final fakeDb = _FakeBatchFirestore();
        final repo = BookmarkRepository(firestore: fakeDb, auth: _FakeAuth());

        final ok = await repo.moveBookmarkToCollection(
          bookmarkId: ' bm_42 ',
          targetCollectionId: ' col_target ',
          removeFromCollectionIds: [
            'col_src_1',
            'col_src_1',
            'col_target',
            '',
            ' col_src_2 ',
          ],
        );

        expect(ok, isTrue);
        expect(fakeDb.lastBatch.committed, isTrue);
        final updatedIds = fakeDb.lastBatch.updates.map((u) => u.docId).toList();
        expect(updatedIds, ['col_src_1', 'col_src_2', 'col_target']);
        for (final update in fakeDb.lastBatch.updates) {
          expect(update.data['bookmarkIds'], isA<FieldValue>());
          expect(update.data['updatedAt'], isA<int>());
        }
      },
    );

    test('returns false when bookmarkId or targetCollectionId is empty', () async {
      final fakeDb = _FakeBatchFirestore();
      final repo = BookmarkRepository(firestore: fakeDb, auth: _FakeAuth());

      expect(
        await repo.moveBookmarkToCollection(
          bookmarkId: '  ',
          targetCollectionId: 'col_target',
        ),
        isFalse,
      );
      expect(
        await repo.moveBookmarkToCollection(
          bookmarkId: 'bm_1',
          targetCollectionId: '',
        ),
        isFalse,
      );
      expect(fakeDb.lastBatch.committed, isFalse);
    });
  });
}
