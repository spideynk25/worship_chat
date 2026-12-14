import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/bookmark/controller/bookmark_controller.dart';
import 'package:worship_chat/features/bookmark/repository/bookmark_repository.dart';
import 'package:worship_chat/features/bookmark/screens/bookmark_screen.dart';
import 'package:worship_chat/features/bookmark/screens/collection_detail_screen.dart';
import 'package:worship_chat/models/bookmark_collection_model.dart';
import 'package:worship_chat/models/bookmark_model.dart';

class _TestUser extends Fake implements User {
  _TestUser(this.uid);
  @override
  final String uid;
}

class _SwitchableFakeAuth extends Fake implements FirebaseAuth {
  _SwitchableFakeAuth(this.currentUid);
  String currentUid;

  @override
  User? get currentUser => currentUid.isEmpty ? null : _TestUser(currentUid);
}

// Firestore interfaces are replaced with isolated test doubles.
// ignore: subtype_of_sealed_class
class _FakeQueryDoc extends Fake
    implements QueryDocumentSnapshot<Map<String, dynamic>> {
  _FakeQueryDoc(this.id, this._data, this.reference);
  @override
  final String id;
  final Map<String, dynamic> _data;
  @override
  final DocumentReference<Map<String, dynamic>> reference;

  @override
  bool get exists => true;

  @override
  Map<String, dynamic> data() => Map<String, dynamic>.from(_data);
}

// Firestore interfaces are replaced with isolated test doubles.
// ignore: subtype_of_sealed_class
class _FakeDocSnap extends Fake
    implements DocumentSnapshot<Map<String, dynamic>> {
  _FakeDocSnap(this.id, this._data);
  @override
  final String id;
  final Map<String, dynamic>? _data;

  @override
  bool get exists => _data != null;

  @override
  Map<String, dynamic>? data() =>
      _data == null ? null : Map<String, dynamic>.from(_data);
}

// Firestore interfaces are replaced with isolated test doubles.
// ignore: subtype_of_sealed_class
class _FakeQuerySnap extends Fake implements QuerySnapshot<Map<String, dynamic>> {
  _FakeQuerySnap(this.docs);
  @override
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
}

class _QueryFilter {
  final String field;
  final Object? isEqualTo;
  final Object? arrayContains;

  const _QueryFilter({
    required this.field,
    this.isEqualTo,
    this.arrayContains,
  });

  bool matches(Map<String, dynamic> data) {
    if (isEqualTo != null && data[field] != isEqualTo) {
      return false;
    }
    if (arrayContains != null) {
      final list = data[field];
      if (list is! List || !list.contains(arrayContains)) {
        return false;
      }
    }
    return true;
  }
}

// Firestore interfaces are replaced with isolated test doubles.
// ignore: subtype_of_sealed_class
class _FakeDocRef extends Fake implements DocumentReference<Map<String, dynamic>> {
  _FakeDocRef(this.collectionName, this.id, this.store);
  final String collectionName;
  @override
  final String id;
  final _InMemoryFirestore store;

  String get _path => '$collectionName/$id';

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    return _FakeDocSnap(id, store.docs[_path]);
  }

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async {
    if (options?.merge == true) {
      final existing = Map<String, dynamic>.from(store.docs[_path] ?? {});
      existing.addAll(data);
      store.docs[_path] = existing;
    } else {
      store.docs[_path] = Map<String, dynamic>.from(data);
    }
    store.notifyChanged();
  }

  @override
  Future<void> update(Map<Object, Object?> data) async {
    final existing = Map<String, dynamic>.from(store.docs[_path] ?? {});
    data.forEach((k, v) {
      final key = k.toString();
      if (v is FieldValue && existing[key] is List) {
        final currentList = List<dynamic>.from(existing[key] as List);
        currentList.removeWhere((item) => v == FieldValue.arrayRemove([item]));
        existing[key] = currentList;
      } else {
        existing[key] = v;
      }
    });
    store.docs[_path] = existing;
    store.notifyChanged();
  }

  @override
  Future<void> delete() async {
    store.docs.remove(_path);
    store.notifyChanged();
  }
}

// Firestore interfaces are replaced with isolated test doubles.
// ignore: subtype_of_sealed_class
class _FakeQuery extends Fake implements Query<Map<String, dynamic>> {
  _FakeQuery(
    this.collectionName,
    this.store, {
    this.filters = const [],
    this.orderByField,
    this.descending = false,
    this.limitCount,
  });

  final String collectionName;
  final _InMemoryFirestore store;
  final List<_QueryFilter> filters;
  final String? orderByField;
  final bool descending;
  final int? limitCount;

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _evaluate() {
    final prefix = '$collectionName/';
    final matched = <MapEntry<String, Map<String, dynamic>>>[];
    store.docs.forEach((key, value) {
      if (key.startsWith(prefix) && !key.substring(prefix.length).contains('/')) {
        if (filters.every((f) => f.matches(value))) {
          matched.add(MapEntry(key.substring(prefix.length), value));
        }
      }
    });

    if (orderByField != null) {
      matched.sort((a, b) {
        final va = a.value[orderByField] as Comparable? ?? 0;
        final vb = b.value[orderByField] as Comparable? ?? 0;
        return descending ? vb.compareTo(va) : va.compareTo(vb);
      });
    }

    final sliced =
        limitCount != null ? matched.take(limitCount!) : matched;
    return sliced
        .map(
          (e) => _FakeQueryDoc(
            e.key,
            e.value,
            _FakeDocRef(collectionName, e.key, store),
          ),
        )
        .toList();
  }

  @override
  Query<Map<String, dynamic>> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) {
    return _FakeQuery(
      collectionName,
      store,
      filters: [
        ...filters,
        _QueryFilter(
          field: field.toString(),
          isEqualTo: isEqualTo,
          arrayContains: arrayContains,
        ),
      ],
      orderByField: orderByField,
      descending: descending,
      limitCount: limitCount,
    );
  }

  @override
  Query<Map<String, dynamic>> orderBy(Object field, {bool descending = false}) {
    return _FakeQuery(
      collectionName,
      store,
      filters: filters,
      orderByField: field.toString(),
      descending: descending,
      limitCount: limitCount,
    );
  }

  @override
  Query<Map<String, dynamic>> limit(int limit) {
    return _FakeQuery(
      collectionName,
      store,
      filters: filters,
      orderByField: orderByField,
      descending: descending,
      limitCount: limit,
    );
  }

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    return _FakeQuerySnap(_evaluate());
  }

  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) async* {
    yield _FakeQuerySnap(_evaluate());
    await for (final _ in store.changes) {
      yield _FakeQuerySnap(_evaluate());
    }
  }
}

// Firestore interfaces are replaced with isolated test doubles.
// ignore: subtype_of_sealed_class
class _FakeCollectionRef extends _FakeQuery
    implements CollectionReference<Map<String, dynamic>> {
  _FakeCollectionRef(super.collectionName, super.store);

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) {
    final id = path ?? 'doc_${store.docs.length}';
    return _FakeDocRef(collectionName, id, store);
  }
}

class _InMemoryFirestore extends Fake implements FirebaseFirestore {
  final Map<String, Map<String, dynamic>> docs = {};
  final StreamController<void> _changeCtrl =
      StreamController<void>.broadcast();

  Stream<void> get changes => _changeCtrl.stream;

  void notifyChanged() {
    if (!_changeCtrl.isClosed) {
      _changeCtrl.add(null);
    }
  }

  void dispose() {
    _changeCtrl.close();
  }

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    return _FakeCollectionRef(collectionPath, this);
  }
}

class _SpyCommonBookmarkController extends Fake implements BookmarkController {
  _SpyCommonBookmarkController({
    required List<BookmarkModel> bookmarks,
    required List<BookmarkCollectionModel> collections,
  })  : _bookmarks = List<BookmarkModel>.from(bookmarks),
        _collections = List<BookmarkCollectionModel>.from(collections);

  final List<BookmarkModel> _bookmarks;
  final List<BookmarkCollectionModel> _collections;
  final _bmCtrl = StreamController<List<BookmarkModel>>.broadcast();
  final _colCtrl =
      StreamController<List<BookmarkCollectionModel>>.broadcast();

  final List<({String bookmarkId, String? imageUrl})> removedBookmarks = [];

  @override
  Stream<List<BookmarkModel>> allBookmarks() async* {
    yield List<BookmarkModel>.from(_bookmarks);
    yield* _bmCtrl.stream;
  }

  @override
  Stream<List<BookmarkModel>> myBookmarks() => allBookmarks();

  @override
  Stream<List<BookmarkModel>> bookmarksForUser(String userId) => allBookmarks();

  @override
  Stream<List<BookmarkCollectionModel>> allCollections() async* {
    yield List<BookmarkCollectionModel>.from(_collections);
    yield* _colCtrl.stream;
  }

  @override
  Stream<List<BookmarkCollectionModel>> collectionsForUser(String userId) =>
      allCollections();

  @override
  Future<bool> removeBookmark({
    required String bookmarkId,
    String? imageUrl,
  }) async {
    removedBookmarks.add((bookmarkId: bookmarkId, imageUrl: imageUrl));
    _bookmarks.removeWhere(
      (b) =>
          b.bookmarkId == bookmarkId ||
          (imageUrl != null && imageUrl.isNotEmpty && b.imageUrl == imageUrl),
    );
    _bmCtrl.add(List<BookmarkModel>.from(_bookmarks));
    for (var i = 0; i < _collections.length; i++) {
      final c = _collections[i];
      if (c.containsBookmark(bookmarkId)) {
        _collections[i] = c.copyWith(
          bookmarkIds: c.bookmarkIds.where((id) => id != bookmarkId).toList(),
        );
      }
    }
    _colCtrl.add(List<BookmarkCollectionModel>.from(_collections));
    return true;
  }

  void dispose() {
    _bmCtrl.close();
    _colCtrl.close();
  }
}

void main() {
  group('BookmarkRepository Common Bookmarks Unit Tests', () {
    late _InMemoryFirestore db;
    late _SwitchableFakeAuth auth;
    late BookmarkRepository repo;

    setUp(() {
      db = _InMemoryFirestore();
      auth = _SwitchableFakeAuth('user_a');
      repo = BookmarkRepository(firestore: db, auth: auth);

      db.docs['users/user_a'] = {
        'name': 'Alice',
        'profilePic': 'https://example.com/alice.jpg',
      };
      db.docs['users/user_b'] = {
        'name': 'Bob',
        'profilePic': 'https://example.com/bob.jpg',
      };
    });

    tearDown(() {
      db.dispose();
    });

    test(
      'isBookmarked, ensureBookmarked, and toggleBookmarkWithResult operate on a common pool across users',
      () async {
        const photoUrl = 'https://example.com/shared_photo.jpg';

        // User A bookmarks a photo and puts it into a collection
        final addRes = await repo.toggleBookmarkWithResult(
          imageUrl: photoUrl,
          groupId: 'grp_1',
          groupName: 'Queen Rashmika',
          userName: 'Alice',
          userProfilePic: 'https://example.com/alice.jpg',
        );
        expect(addRes.isBookmarked, isTrue);
        final bmId = addRes.bookmarkId!;

        final col = await repo.createCollection(
          name: 'Shared Favorites',
          initialBookmarkIds: [bmId],
          coverImageUrl: photoUrl,
        );
        expect(col, isNotNull);

        // Switch active user to User B
        auth.currentUid = 'user_b';

        // User B sees the photo as bookmarked, reuses same ID, and sees Alice's collection
        expect(await repo.isBookmarked(photoUrl).first, isTrue);
        expect(await repo.getBookmarkIdForImage(photoUrl), bmId);
        expect(
          await repo.ensureBookmarked(
            imageUrl: photoUrl,
            groupId: 'grp_1',
            groupName: 'Queen Rashmika',
            userName: 'Bob',
            userProfilePic: '',
          ),
          bmId,
        );
        final sharedCols = await repo.allCollections().first;
        expect(sharedCols.map((c) => c.id), [col!.id]);

        // User B toggles bookmark off -> deletes Alice's bookmark and cleans Shared Favorites collection
        final toggleOff = await repo.toggleBookmarkWithResult(
          imageUrl: photoUrl,
          groupId: 'grp_1',
          groupName: 'Queen Rashmika',
          userName: 'Bob',
          userProfilePic: '',
        );
        expect(toggleOff.isBookmarked, isFalse);
        expect(toggleOff.bookmarkId, isNull);
        expect(await repo.isBookmarked(photoUrl).first, isFalse);
        expect(await repo.allBookmarks().first, isEmpty);

        final updatedCols = await repo.allCollections().first;
        expect(updatedCols.single.bookmarkIds, isEmpty);
      },
    );

    test(
      'removeBookmark by another user deletes the target bookmark, legacy same-URL duplicates, and collection refs',
      () async {
        const dupUrl = 'https://example.com/legacy_dup.jpg';
        db.docs['bookmarks/bm_alice'] = BookmarkModel(
          bookmarkId: 'bm_alice',
          userId: 'user_a',
          userName: 'Alice',
          userProfilePic: '',
          imageUrl: dupUrl,
          groupId: 'grp_1',
          groupName: 'Queen Pooja',
          bookmarkedAt: DateTime(2026, 6, 1),
        ).toMap();
        db.docs['bookmarks/bm_charlie'] = BookmarkModel(
          bookmarkId: 'bm_charlie',
          userId: 'user_c',
          userName: 'Charlie',
          userProfilePic: '',
          imageUrl: dupUrl,
          groupId: 'grp_1',
          groupName: 'Queen Pooja',
          bookmarkedAt: DateTime(2026, 6, 2),
        ).toMap();
        db.docs['bookmark_collections/col_alice'] = BookmarkCollectionModel(
          id: 'col_alice',
          userId: 'user_a',
          name: 'Alice Folder',
          bookmarkIds: const ['bm_alice', 'bm_charlie', 'bm_keep'],
          createdAt: DateTime(2026, 6, 1),
          updatedAt: DateTime(2026, 6, 1),
        ).toMap();

        // User B (who did not create either bookmark or collection) removes bm_alice
        auth.currentUid = 'user_b';
        final ok = await repo.removeBookmark(
          bookmarkId: 'bm_alice',
          imageUrl: dupUrl,
        );
        expect(ok, isTrue);

        // Both legacy docs with dupUrl are gone, and both IDs are removed from Alice's collection
        expect(db.docs.containsKey('bookmarks/bm_alice'), isFalse);
        expect(db.docs.containsKey('bookmarks/bm_charlie'), isFalse);
        expect(
          db.docs['bookmark_collections/col_alice']?['bookmarkIds'],
          ['bm_keep'],
        );

        // Legacy stream getters also return common data
        expect(await repo.myBookmarks().first, isEmpty);
        expect(await repo.bookmarksForUser('user_b').first, isEmpty);
        final cols = await repo.collectionsForUser('user_b').first;
        expect(cols.single.id, 'col_alice');
      },
    );

    test(
      'deduplicateBookmarksByImageUrl keeps newest non-empty URL entries while preserving distinct items',
      () {
        final list = [
          BookmarkModel(
            bookmarkId: 'bm_new',
            userId: 'user_b',
            userName: 'Bob',
            userProfilePic: '',
            imageUrl: 'https://example.com/same.jpg',
            groupId: 'g1',
            groupName: 'Group 1',
            bookmarkedAt: DateTime(2026, 6, 3),
          ),
          BookmarkModel(
            bookmarkId: 'bm_old',
            userId: 'user_a',
            userName: 'Alice',
            userProfilePic: '',
            imageUrl: 'https://example.com/same.jpg',
            groupId: 'g1',
            groupName: 'Group 1',
            bookmarkedAt: DateTime(2026, 6, 1),
          ),
          BookmarkModel(
            bookmarkId: 'bm_other',
            userId: 'user_a',
            userName: 'Alice',
            userProfilePic: '',
            imageUrl: 'https://example.com/other.jpg',
            groupId: 'g2',
            groupName: 'Group 2',
            bookmarkedAt: DateTime(2026, 6, 2),
          ),
        ];

        final deduped = deduplicateBookmarksByImageUrl(list);
        expect(deduped.map((b) => b.bookmarkId), ['bm_new', 'bm_other']);
      },
    );
  });

  group('Common Bookmarks Screen & Viewer Widget Tests', () {
    testWidgets(
      'BookmarkScreen renders unified Collections & All Bookmarks for multiple users and lets user B remove user A bookmark',
      (tester) async {
        final bmAlice = BookmarkModel(
          bookmarkId: 'bm_alice',
          userId: 'user_a',
          userName: 'Alice',
          userProfilePic: '',
          imageUrl: 'https://example.com/alice_bm.jpg',
          groupId: 'grp_1',
          groupName: 'Queen Rashmika',
          bookmarkedAt: DateTime(2026, 6, 2),
        );
        final bmBob = BookmarkModel(
          bookmarkId: 'bm_bob',
          userId: 'user_b',
          userName: 'Bob',
          userProfilePic: '',
          imageUrl: 'https://example.com/bob_bm.jpg',
          groupId: 'grp_2',
          groupName: 'Queen Pooja',
          bookmarkedAt: DateTime(2026, 6, 1),
        );
        final sharedCol = BookmarkCollectionModel(
          id: 'col_shared',
          userId: 'user_a',
          name: 'Queen Favorites',
          bookmarkIds: const ['bm_alice'],
          createdAt: DateTime(2026, 6, 1),
          updatedAt: DateTime(2026, 6, 2),
        );

        final spyCtrl = _SpyCommonBookmarkController(
          bookmarks: [bmAlice, bmBob],
          collections: [sharedCol],
        );
        addTearDown(spyCtrl.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              bookmarkControllerProvider.overrideWithValue(spyCtrl),
            ],
            child: const MaterialApp(
              home: BookmarkScreen(currentUserId: 'user_b'),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // Opens directly to Collections & All Bookmarks tabs (no separate per-user list!)
        expect(find.text('Bookmarks'), findsOneWidget);
        expect(find.text('Collections'), findsOneWidget);
        expect(find.text('All Bookmarks'), findsWidgets);
        expect(find.text('Queen Favorites'), findsOneWidget);

        // Shared collection card exposes manage menu even when viewer is user_b and creator was user_a
        expect(find.byType(PopupMenuButton<String>), findsOneWidget);

        // Switch to All Bookmarks tab -> sees BOTH Alice's and Bob's bookmarks together
        await tester.tap(find.text('All Bookmarks').first);
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.bookmark), findsNWidgets(2));

        // Long-press Alice's bookmark as user_b -> can move, organize, and remove Alice's bookmark
        await tester.longPress(find.byIcon(Icons.bookmark).first);
        await tester.pumpAndSettle();

        expect(find.text('Move to Other Collection'), findsOneWidget);
        expect(find.text('Manage Collections'), findsOneWidget);
        expect(
          find.text('Added by Alice • Remove for everyone'),
          findsOneWidget,
        );

        await tester.ensureVisible(find.text('Remove Bookmark'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remove Bookmark'));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'This bookmark was added by Alice. Remove it from Bookmarks and all collections?',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Remove'));
        await tester.pumpAndSettle();

        expect(spyCtrl.removedBookmarks.length, 1);
        expect(spyCtrl.removedBookmarks.single.bookmarkId, 'bm_alice');
        expect(
          spyCtrl.removedBookmarks.single.imageUrl,
          'https://example.com/alice_bm.jpg',
        );
        expect(find.byIcon(Icons.bookmark), findsOneWidget);
      },
    );

    testWidgets(
      'BookmarkFullscreenViewer shows attribution and allows user B to remove a bookmark added by user A',
      (tester) async {
        final bmAlice = BookmarkModel(
          bookmarkId: 'bm_alice',
          userId: 'user_a',
          userName: 'Alice',
          userProfilePic: '',
          imageUrl: 'https://example.com/alice_bm.jpg',
          groupId: '',
          groupName: '',
          bookmarkedAt: DateTime(2026, 6, 2),
        );

        String? removedId;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: BookmarkFullscreenViewer(
                bookmarks: [bmAlice],
                initialIndex: 0,
                currentUserId: 'user_b',
                isOwner: true,
                onRemove: (bm) async {
                  removedId = bm.bookmarkId;
                },
              ),
            ),
          ),
        );

        await tester.pump();
        expect(find.text('Added by Alice'), findsOneWidget);
        expect(find.byTooltip('Remove bookmark'), findsOneWidget);

        await tester.tap(find.byTooltip('Remove bookmark'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text('Remove'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(removedId, 'bm_alice');
      },
    );

    testWidgets(
      'CollectionDetailScreen allows user B to remove a bookmark added by user A entirely',
      (tester) async {
        final bmAlice = BookmarkModel(
          bookmarkId: 'bm_alice',
          userId: 'user_a',
          userName: 'Alice',
          userProfilePic: '',
          imageUrl: 'https://example.com/alice_bm.jpg',
          groupId: '',
          groupName: '',
          bookmarkedAt: DateTime(2026, 6, 2),
        );
        final col = BookmarkCollectionModel(
          id: 'col_shared',
          userId: 'user_a',
          name: 'Queen Favorites',
          bookmarkIds: const ['bm_alice'],
          createdAt: DateTime(2026, 6, 1),
          updatedAt: DateTime(2026, 6, 2),
        );

        final spyCtrl = _SpyCommonBookmarkController(
          bookmarks: [bmAlice],
          collections: [col],
        );
        addTearDown(spyCtrl.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              bookmarkControllerProvider.overrideWithValue(spyCtrl),
            ],
            child: MaterialApp(
              home: CollectionDetailScreen(
                collection: col,
                userId: 'user_b',
                currentUserId: 'user_b',
                isOwner: true,
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        await tester.longPress(find.byIcon(Icons.bookmark));
        await tester.pumpAndSettle();

        expect(find.text('Remove Bookmark Entirely'), findsOneWidget);
        await tester.ensureVisible(find.text('Remove Bookmark Entirely'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remove Bookmark Entirely'));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'This bookmark was added by Alice. Remove it from Bookmarks and all collections?',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Remove'));
        await tester.pumpAndSettle();

        expect(spyCtrl.removedBookmarks.length, 1);
        expect(spyCtrl.removedBookmarks.single.bookmarkId, 'bm_alice');
      },
    );
  });
}
