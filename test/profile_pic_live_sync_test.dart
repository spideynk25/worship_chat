import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/user_avatar.dart';
import 'package:worship_chat/features/auth/controller/auth_controller.dart';
import 'package:worship_chat/features/auth/repository/auth_repository.dart';
import 'package:worship_chat/features/chat/controller/chat_controller.dart';
import 'package:worship_chat/features/chat/screens/user_info_screen.dart';
import 'package:worship_chat/features/chat/widgets/contact_list.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/features/group/widgets/group_chat_list_widget.dart';
import 'package:worship_chat/models/chat_contact.dart';
import 'package:worship_chat/models/group_chat_message_model.dart';
import 'package:worship_chat/models/one_to_one_message_model.dart';
import 'package:worship_chat/models/user_model.dart';

class _FakeAuthUser implements User {
  _FakeAuthUser(this.uid);
  @override
  final String uid;

  @override
  String? get displayName => 'Peer';

  @override
  String? get photoURL => 'https://cdn.example.com/old.jpg';

  @override
  String? get email => '$uid@example.com';

  @override
  Future<void> updateProfile({String? displayName, String? photoURL}) async {
    throw Exception('Simulated keychain updateProfile failure');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFirebaseAuth implements FirebaseAuth {
  _FakeFirebaseAuth(this._user);
  final User? _user;

  @override
  User? get currentUser => _user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// Firestore test doubles implement interfaces rather than extending sealed classes.
// ignore: subtype_of_sealed_class
class _FakeDocSnapshot implements DocumentSnapshot<Map<String, dynamic>> {
  _FakeDocSnapshot(this._id, this._data);
  final String _id;
  final Map<String, dynamic>? _data;

  @override
  String get id => _id;

  @override
  bool get exists => _data != null;

  @override
  Map<String, dynamic>? data() => _data;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _FakeQueryDocSnapshot implements QueryDocumentSnapshot<Map<String, dynamic>> {
  _FakeQueryDocSnapshot(this._id, this._data, this._ref);
  final String _id;
  final Map<String, dynamic> _data;
  final DocumentReference<Map<String, dynamic>> _ref;

  @override
  String get id => _id;

  @override
  bool get exists => true;

  @override
  Map<String, dynamic> data() => _data;

  @override
  DocumentReference<Map<String, dynamic>> get reference => _ref;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _FakeQuerySnapshot implements QuerySnapshot<Map<String, dynamic>> {
  _FakeQuerySnapshot(this._docs);
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> _docs;

  @override
  List<QueryDocumentSnapshot<Map<String, dynamic>>> get docs => _docs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _FakeWriteBatch implements WriteBatch {
  _FakeWriteBatch(this.store);
  final _FakeFirestore store;
  final List<({String path, Map<String, dynamic> data})> _ops = [];

  @override
  void update<T>(DocumentReference<T> document, T data) {
    final docRef = document as _FakeDocRef;
    final mapData =
        data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
    _ops.add((path: docRef.pathKey, data: mapData));
  }

  @override
  Future<void> commit() async {
    for (final op in _ops) {
      store.writeDoc(op.path, op.data, merge: true);
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _FakeDocRef implements DocumentReference<Map<String, dynamic>> {
  _FakeDocRef(this.pathKey, this.store);
  final String pathKey;
  final _FakeFirestore store;

  @override
  String get id => pathKey.split('/').last;

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    return _FakeDocSnapshot(id, store.docs[pathKey]);
  }

  @override
  Stream<DocumentSnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) {
    return store.streamFor(pathKey);
  }

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async {
    store.writeDoc(pathKey, data, merge: options?.merge == true);
  }

  @override
  Future<void> update(Map<Object, Object?> data) async {
    final mapped = <String, dynamic>{};
    data.forEach((k, v) => mapped[k.toString()] = v);
    store.writeDoc(pathKey, mapped, merge: true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _FakeQuery implements Query<Map<String, dynamic>> {
  _FakeQuery(this.collectionName, this.store, {this.field, this.isEqualTo});
  final String collectionName;
  final _FakeFirestore store;
  final Object? field;
  final Object? isEqualTo;

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    final prefix = '$collectionName/';
    final docs = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    store.docs.forEach((key, val) {
      if (!key.startsWith(prefix)) return;
      final rest = key.substring(prefix.length);
      if (rest.contains('/')) return;
      if (field != null && val[field.toString()] != isEqualTo) return;
      docs.add(_FakeQueryDocSnapshot(rest, val, _FakeDocRef(key, store)));
    });
    return _FakeQuerySnapshot(docs);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _FakeCollection implements CollectionReference<Map<String, dynamic>> {
  _FakeCollection(this.name, this.store);
  final String name;
  final _FakeFirestore store;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) {
    final id = path ?? 'doc_${store.docs.length}';
    return _FakeDocRef('$name/$id', store);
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
  }) =>
      _FakeQuery(name, store, field: field, isEqualTo: isEqualTo);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _FakeFirestore implements FirebaseFirestore {
  final Map<String, Map<String, dynamic>> docs = {};
  final Map<String, StreamController<DocumentSnapshot<Map<String, dynamic>>>>
      _controllers = {};

  Stream<DocumentSnapshot<Map<String, dynamic>>> streamFor(
    String pathKey,
  ) async* {
    if (docs.containsKey(pathKey)) {
      yield _FakeDocSnapshot(pathKey.split('/').last, docs[pathKey]);
    }
    final ctrl = _controllers.putIfAbsent(
      pathKey,
      () => StreamController<DocumentSnapshot<Map<String, dynamic>>>.broadcast(),
    );
    yield* ctrl.stream;
  }

  void writeDoc(
    String pathKey,
    Map<String, dynamic> data, {
    bool merge = false,
  }) {
    if (merge) {
      final merged = Map<String, dynamic>.from(docs[pathKey] ?? {});
      merged.addAll(data);
      docs[pathKey] = merged;
    } else {
      docs[pathKey] = Map<String, dynamic>.from(data);
    }
    final ctrl = _controllers[pathKey];
    if (ctrl != null && !ctrl.isClosed) {
      ctrl.add(_FakeDocSnapshot(pathKey.split('/').last, docs[pathKey]));
    }
  }

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _FakeCollection(collectionPath, this);

  @override
  WriteBatch batch() => _FakeWriteBatch(this);

  Future<void> dispose() async {
    for (final ctrl in _controllers.values) {
      await ctrl.close();
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthController extends Fake implements AuthController {
  _FakeAuthController(this.repo);
  final AuthRepository repo;

  @override
  Stream<UserModel> userDataById(String userId) => repo.userData(userId);

  @override
  Stream<UserModel?> watchUserById(String userId) => repo.watchUserById(userId);
}

class _FakeGroupController extends Fake implements GroupController {
  _FakeGroupController({required this.messagesStream});
  final Stream<List<GroupChatMessageModel>> messagesStream;

  @override
  Stream<List<GroupChatMessageModel>> getGroupChat(String groupId) =>
      messagesStream;

  @override
  Future<void> setChatMessageSeen(
    BuildContext context,
    String groupId,
    String messageId,
  ) async {}

  @override
  void markGroupAsSeen(String groupId) {}
}

class _FakeChatController extends Fake implements ChatController {
  _FakeChatController({required this.contactsStream, this.cached = const []});
  final Stream<List<ChatContact>> contactsStream;
  final List<ChatContact> cached;

  @override
  List<ChatContact> getCachedContacts({bool isAllChats = false}) => cached;

  @override
  Stream<List<ChatContact>> chatContacts() => contactsStream;

  @override
  Future<List<OneToOneMessageModel>> getSharedMedia(String userId) async =>
      const [];

  @override
  Future<List<OneToOneMessageModel>> getSharedLinks(String userId) async =>
      const [];
}

Future<void> _flushHiveInTest(WidgetTester tester) async {
  await tester.runAsync(waitForUserBoxMutations);
  await tester.pump();
}

Future<void> _pumpRiverpod(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(Duration.zero);
  await tester.pump(Duration.zero);
  await tester.pump();
}

void main() {
  late Directory hiveDir;

  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    hiveDir = await Directory.systemTemp.createTemp('profile_live_sync_test_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, (call) async => hiveDir.path);
    Hive.init(hiveDir.path);
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(UserModelAdapter());
    }
    await Hive.openBox<UserModel>('userBox');
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await waitForUserBoxMutations();
    if (Hive.isBoxOpen('userBox')) {
      await Hive.box<UserModel>('userBox').clear();
    }
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, null);
    await waitForUserBoxMutations();
    await Hive.close();
    if (hiveDir.existsSync()) {
      hiveDir.deleteSync(recursive: true);
    }
  });

  group('resolveLiveUserProfilePic helper', () {
    test('prefers live URL, clears stale fallback when live photo removed, and upgrades http', () {
      final removedUser = UserModel(
        name: 'Alice',
        uid: 'u1',
        profilePic: '',
        isOnline: true,
        email: 'a@example.com',
        groupId: const [],
      );
      expect(
        resolveLiveUserProfilePic(removedUser, 'https://stale.example.com/old.jpg'),
        isNull,
      );

      final updatedUser = UserModel(
        name: 'Alice',
        uid: 'u1',
        profilePic: 'http://cdn.example.com/new.jpg',
        isOnline: true,
        email: 'a@example.com',
        groupId: const [],
      );
      expect(
        resolveLiveUserProfilePic(updatedUser, 'https://stale.example.com/old.jpg'),
        'https://cdn.example.com/new.jpg',
      );

      expect(
        resolveLiveUserProfilePic(null, 'http://fallback.example.com/f.jpg'),
        'https://fallback.example.com/f.jpg',
      );
    });
  });

  group('AuthRepository live watch & propagation', () {
    test('watchUserById seeds from Hive and emits live Firestore updates to other users & Hive', () async {
      final firestore = _FakeFirestore();
      final auth = _FakeFirebaseAuth(_FakeAuthUser('viewer_uid'));
      final repo = AuthRepository(auth: auth, firestore: firestore);

      // Seed peer user in Hive with stale avatar as GroupChatListWidget previously cached forever.
      await Hive.box<UserModel>('userBox').put(
        'peer_1',
        UserModel(
          name: 'Priya',
          uid: 'peer_1',
          profilePic: 'https://cdn.example.com/day1_old.jpg',
          isOnline: false,
          email: 'p@example.com',
          groupId: const [],
        ),
      );
      firestore.writeDoc('users/peer_1', {
        'uid': 'peer_1',
        'name': 'Priya',
        'userName': 'priya',
        'email': 'p@example.com',
        'profilePic': 'https://cdn.example.com/day2_new.jpg',
        'isOnline': true,
        'groupId': <String>[],
      });

      final emitted = <UserModel?>[];
      final sub = repo.watchUserById('peer_1').listen(emitted.add);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      firestore.writeDoc('users/peer_1', {
        'uid': 'peer_1',
        'name': 'Priya S',
        'userName': 'priya',
        'email': 'p@example.com',
        'profilePic': 'https://cdn.example.com/day3_latest.jpg',
        'isOnline': true,
        'groupId': <String>[],
      });
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(emitted.first?.profilePic, 'https://cdn.example.com/day1_old.jpg');
      expect(emitted.last?.profilePic, 'https://cdn.example.com/day3_latest.jpg');
      expect(
        Hive.box<UserModel>('userBox').get('peer_1')?.profilePic,
        'https://cdn.example.com/day3_latest.jpg',
      );

      await sub.cancel();
      await firestore.dispose();
    });

    test('saveUserDataToFirebase updates Firestore, Hive, bookmarks, and status even if Auth updateProfile throws', () async {
      final firestore = _FakeFirestore();
      final auth = _FakeFirebaseAuth(_FakeAuthUser('my_uid'));
      final repo = AuthRepository(auth: auth, firestore: firestore);

      firestore.writeDoc('users/my_uid', {
        'uid': 'my_uid',
        'name': 'Old Name',
        'userName': 'Peer',
        'profilePic': 'https://cdn.example.com/old.jpg',
        'groupId': <String>[],
      });
      firestore.writeDoc('bookmarks/bm_1', {
        'bookmarkId': 'bm_1',
        'userId': 'my_uid',
        'userName': 'Old Name',
        'userProfilePic': 'https://cdn.example.com/old.jpg',
      });
      firestore.writeDoc('status/st_1', {
        'statusId': 'st_1',
        'uid': 'my_uid',
        'userName': 'Old Name',
        'profilePic': 'https://cdn.example.com/old.jpg',
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Access ref via minimal provider helper
      late Ref capturedRef;
      final helperProvider = Provider<int>((ref) {
        capturedRef = ref;
        return 0;
      });
      container.read(helperProvider);

      final saved = await repo.saveUserDataToFirebase(
        name: 'New Name',
        userName: 'Peer',
        profilePic: null,
        profilePicUrlOverride: 'https://cdn.example.com/updated.jpg',
        ref: capturedRef,
        context: null,
        navigateHomeOnComplete: false,
      );

      expect(saved, isTrue);
      expect(
        firestore.docs['users/my_uid']?['profilePic'],
        'https://cdn.example.com/updated.jpg',
      );
      expect(
        firestore.docs['bookmarks/bm_1']?['userProfilePic'],
        'https://cdn.example.com/updated.jpg',
      );
      expect(
        firestore.docs['status/st_1']?['profilePic'],
        'https://cdn.example.com/updated.jpg',
      );
      expect(
        Hive.box<UserModel>('userBox').get('currentUser')?.profilePic,
        'https://cdn.example.com/updated.jpg',
      );
      expect(
        Hive.box<UserModel>('userBox').get('my_uid')?.profilePic,
        'https://cdn.example.com/updated.jpg',
      );
      await firestore.dispose();
    });
  });

  group('UI Live Avatar Widgets', () {
    testWidgets('LiveUserAvatar updates immediately when peer profilePic changes or is removed', (tester) async {
      final streamCtrl = StreamController<UserModel?>.broadcast();
      addTearDown(streamCtrl.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userByIdStreamProvider('peer_2').overrideWith((_) => streamCtrl.stream),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: LiveUserAvatar(
                userId: 'peer_2',
                fallbackUrl: 'https://cdn.example.com/initial_fallback.jpg',
              ),
            ),
          ),
        ),
      );

      UserAvatar avatar = tester.widget<UserAvatar>(find.byType(UserAvatar));
      expect(avatar.url, 'https://cdn.example.com/initial_fallback.jpg');

      streamCtrl.add(
        UserModel(
          name: 'Peer 2',
          uid: 'peer_2',
          profilePic: 'https://cdn.example.com/new_live.jpg',
          isOnline: true,
          email: 'p2@example.com',
          groupId: const [],
        ),
      );
      await _pumpRiverpod(tester);
      avatar = tester.widget<UserAvatar>(find.byType(UserAvatar));
      expect(avatar.url, 'https://cdn.example.com/new_live.jpg');

      // Removing photo emits empty string and clears fallback instead of reverting to stale pic.
      streamCtrl.add(
        UserModel(
          name: 'Peer 2',
          uid: 'peer_2',
          profilePic: '',
          isOnline: true,
          email: 'p2@example.com',
          groupId: const [],
        ),
      );
      await _pumpRiverpod(tester);
      avatar = tester.widget<UserAvatar>(find.byType(UserAvatar));
      expect(avatar.url, isNull);
    });

    testWidgets('GroupChatListWidget updates peer profilePic live instead of locking onto stale Hive cache', (tester) async {
      await tester.runAsync(() async {
        await Hive.box<UserModel>('userBox').put(
          'currentUser',
          UserModel(
            name: 'Viewer',
            uid: 'viewer_uid',
            profilePic: 'https://cdn.example.com/viewer.jpg',
            isOnline: true,
            email: 'v@example.com',
            groupId: const [],
          ),
        );
        await Hive.box<UserModel>('userBox').put(
          'peer_grp_1',
          UserModel(
            name: 'Sakshi',
            uid: 'peer_grp_1',
            profilePic: 'https://cdn.example.com/old_group_pic.jpg',
            isOnline: true,
            email: 's@example.com',
            groupId: const [],
          ),
        );
      });

      final firestore = _FakeFirestore();
      firestore.writeDoc('users/viewer_uid', {
        'uid': 'viewer_uid',
        'name': 'Viewer',
        'userName': 'viewer',
        'email': 'v@example.com',
        'profilePic': 'https://cdn.example.com/viewer.jpg',
        'isOnline': true,
        'groupId': const <String>[],
      });
      firestore.writeDoc('users/peer_grp_1', {
        'uid': 'peer_grp_1',
        'name': 'Sakshi',
        'userName': 'sakshi',
        'email': 's@example.com',
        'profilePic': 'https://cdn.example.com/old_group_pic.jpg',
        'isOnline': true,
        'groupId': const <String>[],
      });

      final repo = AuthRepository(
        auth: _FakeFirebaseAuth(_FakeAuthUser('viewer_uid')),
        firestore: firestore,
      );
      final fakeAuthController = _FakeAuthController(repo);
      final fakeGroupController = _FakeGroupController(
        messagesStream: Stream.value([
          GroupChatMessageModel(
            senderId: 'peer_grp_1',
            receiverIds: const ['viewer_uid'],
            text: 'Jai Maa!',
            messageType: 'text',
            timeSent: DateTime(2026, 12, 15, 11, 0),
            messageId: 'grp_msg_1',
            repliedMessage: '',
            repliedTo: '',
            repliedMessageType: 'text',
            groupId: 'grp_test_1',
          ),
        ]),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWithValue(fakeAuthController),
            groupControllerProvider.overrideWithValue(fakeGroupController),
            userDataAuthProvider.overrideWith(
              (_) async => Hive.box<UserModel>('userBox').get('currentUser'),
            ),
            // Bind directly to repo.watchUserById so stream runs identically to Firebase-initialized runtime.
            userByIdStreamProvider('peer_grp_1')
                .overrideWith((_) => fakeAuthController.watchUserById('peer_grp_1')),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: GroupChatListWidget(groupId: 'grp_test_1'),
            ),
          ),
        ),
      );
      await _pumpRiverpod(tester);
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        tester.widget<UserAvatar>(find.byType(UserAvatar).first).url,
        'https://cdn.example.com/old_group_pic.jpg',
      );

      // Peer updates their profile pic in Firestore while viewer has group chat open.
      firestore.writeDoc('users/peer_grp_1', {
        'uid': 'peer_grp_1',
        'name': 'Sakshi',
        'userName': 'sakshi',
        'email': 's@example.com',
        'profilePic': 'https://cdn.example.com/new_group_pic.jpg',
        'isOnline': true,
        'groupId': const <String>[],
      });
      await _pumpRiverpod(tester);
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        tester.widget<UserAvatar>(find.byType(UserAvatar).first).url,
        'https://cdn.example.com/new_group_pic.jpg',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await _pumpRiverpod(tester);
      await firestore.dispose();
      await _flushHiveInTest(tester);
    });

    testWidgets('ContactList updates contact profilePic live even when chatContacts stream stays static', (tester) async {
      final peerCtrl = StreamController<UserModel?>.broadcast();
      addTearDown(peerCtrl.close);

      final fakeChatController = _FakeChatController(
        cached: [
          ChatContact(
            name: 'Ananya',
            profilePic: 'https://cdn.example.com/old_contact.jpg',
            uid: 'peer_c1',
            timeSent: DateTime(2026, 12, 15, 10, 0),
            lastMessage: 'Hello',
            fcmToken: '',
            unseenCount: false,
            chatBackgroundUrl: null,
          ),
        ],
        contactsStream: Stream.value([
          ChatContact(
            name: 'Ananya',
            profilePic: 'https://cdn.example.com/old_contact.jpg',
            uid: 'peer_c1',
            timeSent: DateTime(2026, 12, 15, 10, 0),
            lastMessage: 'Hello',
            fcmToken: '',
            unseenCount: false,
            chatBackgroundUrl: null,
          ),
        ]),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            chatControllerProvider.overrideWithValue(fakeChatController),
            userByIdStreamProvider('peer_c1').overrideWith((_) => peerCtrl.stream),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ContactList(isAllChats: false)),
          ),
        ),
      );
      await _pumpRiverpod(tester);

      expect(
        tester.widget<UserAvatar>(find.byType(UserAvatar)).url,
        'https://cdn.example.com/old_contact.jpg',
      );

      peerCtrl.add(
        UserModel(
          name: 'Ananya Live',
          uid: 'peer_c1',
          profilePic: 'https://cdn.example.com/updated_contact.jpg',
          isOnline: true,
          email: 'ananya@example.com',
          groupId: const [],
        ),
      );
      await _pumpRiverpod(tester);

      expect(
        tester.widget<UserAvatar>(find.byType(UserAvatar)).url,
        'https://cdn.example.com/updated_contact.jpg',
      );
      expect(find.text('Ananya Live'), findsOneWidget);
    });

    testWidgets('UserInfoScreen renders updated live profilePic from stream instead of stale widget arg', (tester) async {
      final firestore = _FakeFirestore();
      firestore.writeDoc('users/info_uid', {
        'uid': 'info_uid',
        'name': 'Live Hero Name',
        'userName': 'livehero',
        'email': 'hero@example.com',
        'profilePic': 'https://cdn.example.com/live_hero.jpg',
        'isOnline': true,
        'groupId': <String>[],
      });
      final repo = AuthRepository(
        auth: _FakeFirebaseAuth(_FakeAuthUser('viewer')),
        firestore: firestore,
      );
      final fakeAuthController = _FakeAuthController(repo);
      final fakeChatController = _FakeChatController(
        contactsStream: const Stream.empty(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWithValue(fakeAuthController),
            chatControllerProvider.overrideWithValue(fakeChatController),
          ],
          child: const MaterialApp(
            home: UserInfoScreen(
              userId: 'info_uid',
              profilePic: 'https://cdn.example.com/stale_arg.jpg',
              name: 'Stale Name',
            ),
          ),
        ),
      );
      await _pumpRiverpod(tester);

      expect(
        tester.widget<UserAvatar>(find.byType(UserAvatar)).url,
        'https://cdn.example.com/live_hero.jpg',
      );

      firestore.writeDoc('users/info_uid', {
        'uid': 'info_uid',
        'name': 'Live Hero Updated',
        'userName': 'livehero',
        'email': 'hero@example.com',
        'profilePic': 'https://cdn.example.com/live_hero_2.jpg',
        'isOnline': true,
        'groupId': <String>[],
      });
      await _pumpRiverpod(tester);

      expect(
        tester.widget<UserAvatar>(find.byType(UserAvatar)).url,
        'https://cdn.example.com/live_hero_2.jpg',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await _pumpRiverpod(tester);
      await firestore.dispose();
      await _flushHiveInTest(tester);
    });
  });
}
