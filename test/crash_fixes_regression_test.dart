import 'dart:async';
import 'dart:io';

import 'package:any_link_preview/any_link_preview.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:worship_chat/common/providers/message_edit_provider.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/flutter_material_bridge.dart';
import 'package:worship_chat/common/widgets/user_avatar.dart';
import 'package:worship_chat/features/auth/controller/auth_controller.dart';
import 'package:worship_chat/features/chat/controller/chat_controller.dart';
import 'package:worship_chat/features/chat/widgets/one_to_one_bottom_chat_field_widget.dart';
import 'package:worship_chat/features/dashboard/repositories/event_repository.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/features/group/utils/queendom_group_helper.dart';
import 'package:worship_chat/features/group/widgets/group_bottom_chat_field_widget.dart';
import 'package:worship_chat/features/home/screens/gallery_home_screen.dart';
import 'package:worship_chat/features/home/screens/home_screen.dart';
import 'package:worship_chat/models/bookmark_model.dart';
import 'package:worship_chat/models/chat_contact.dart';
import 'package:worship_chat/models/event.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_chat_message_model.dart';
import 'package:worship_chat/models/group_gallery_image.dart';
import 'package:worship_chat/models/one_to_one_message_model.dart';
import 'package:worship_chat/models/user_model.dart';

class _FakeAuthController implements AuthController {
  final List<bool> userStateCalls = [];

  @override
  void setUserState(bool isOnline) {
    userStateCalls.add(isOnline);
  }

  @override
  Future<UserModel?> getUsetData() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeChatController implements ChatController {
  final List<String> typingCalls = [];

  @override
  void setTypingStatus(String receiverUserId, bool isTyping) {
    typingCalls.add('$receiverUserId:$isTyping');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeGroupController implements GroupController {
  final List<String> typingCalls = [];
  final List<GroupModel> poojaGroups;
  final List<GroupModel> rashmikaGroups;

  _FakeGroupController({
    this.poojaGroups = const [],
    this.rashmikaGroups = const [],
  });

  @override
  void setGroupTypingStatus(String groupId, bool isTyping) {
    typingCalls.add('$groupId:$isTyping');
  }

  @override
  List<GroupModel> getCachedGroups(String key) => const [];

  @override
  Stream<List<GroupModel>> getQueenPoojaStream() async* {
    // Deliberately single-subscription async* stream matching production.
    yield poojaGroups;
  }

  @override
  Stream<List<GroupModel>> getQueenRashmikaStream() async* {
    // Deliberately single-subscription async* stream matching production.
    yield rashmikaGroups;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeEventRepository extends EventRepository {
  @override
  Future<List<Event>> fetchEvents() async => const [];

  @override
  Stream<List<Event>> eventsStream() => Stream.value(const []);
}

GroupModel _sampleGroup({
  required String id,
  required String name,
  required String queendom,
}) {
  return GroupModel(
    senderId: 'u1',
    name: name,
    groupId: id,
    lastMessage: '',
    groupPic: '',
    membersUid: const ['u1'],
    fcmTokens: const [],
    unseenMessages: const {},
    timeSent: DateTime(2026, 11, 27),
    queendom: queendom,
    family: 'Main',
    position: 'Queen',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    AppCapabilities.debugOverride = null;
  });

  testWidgets(
      'OneToOneBottomChatFieldWidget disposes safely while typing & editing without ref-after-dispose crash',
      (tester) async {
    final fakeChatController = _FakeChatController();
    final container = ProviderContainer(
      overrides: [
        chatControllerProvider.overrideWithValue(fakeChatController),
      ],
    );
    addTearDown(container.dispose);

    container.read(messageEditProvider.notifier).set(MessageEdit(
      messageId: 'm1',
      text: 'Original',
      chatType: 'one_to_one',
      receiverUserId: 'receiver_1',
    ));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: OneToOneBottomChatFieldWidget(
              receiverUserId: 'receiver_1',
              fcmToken: '',
              unseenCount: false,
              chatBackgroundUrl: null,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'Om Namah Shivaya');
    await tester.pump();
    expect(fakeChatController.typingCalls, ['receiver_1:true']);

    // Immediately dispose the widget while _isTyping == true and _typingTimer is active.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);

    expect(
      fakeChatController.typingCalls,
      ['receiver_1:true', 'receiver_1:false'],
    );
    expect(container.read(messageEditProvider), isNull);

    // Ensure the cancelled 2s timer never fires into a disposed State.
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'GroupBottomChatFieldWidget disposes safely while typing & editing without ref-after-dispose crash',
      (tester) async {
    final fakeGroupController = _FakeGroupController();
    final container = ProviderContainer(
      overrides: [
        groupControllerProvider.overrideWithValue(fakeGroupController),
      ],
    );
    addTearDown(container.dispose);

    container.read(messageEditProvider.notifier).set(MessageEdit(
      messageId: 'm2',
      text: 'Original group msg',
      chatType: 'group',
      groupId: 'group_1',
    ));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: GroupBottomChatFieldWidget(
              groupId: 'group_1',
              receiverIds: ['u2'],
              fcmToken: ['tok'],
              groupName: 'Sanctuary',
              wish: 'Blessings',
              queendom: 'Queen Pooja',
              type: 'group',
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'Happy Birthday');
    await tester.pump();
    expect(fakeGroupController.typingCalls, ['group_1:true']);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);

    expect(
      fakeGroupController.typingCalls,
      ['group_1:true', 'group_1:false'],
    );
    expect(container.read(messageEditProvider), isNull);

    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'showQueendomGroupPicker keeps TabBarView single-subscription streams alive across tab swipes',
      (tester) async {
    final pooja = _sampleGroup(
      id: 'g_pooja',
      name: 'Pooja Temple',
      queendom: 'Queen Pooja',
    );
    final rashmika = _sampleGroup(
      id: 'g_rashmika',
      name: 'Rashmika Temple',
      queendom: 'Queen Rashmika',
    );
    final fakeGroupController = _FakeGroupController(
      poojaGroups: [pooja],
      rashmikaGroups: [rashmika],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          groupControllerProvider.overrideWithValue(fakeGroupController),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => ElevatedButton(
                onPressed: () {
                  showQueendomGroupPicker(context, ref: ref);
                },
                child: const Text('Open Picker'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Picker'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Pooja Temple', findRichText: true, skipOffstage: false),
      findsNothing,
    );
    expect(
      find.textContaining('POOJA TEMPLE', findRichText: true),
      findsOneWidget,
    );

    // Switch to Queen Rashmika tab and back multiple times; single-subscription
    // async* streams must NOT throw "Stream has already been listened to."
    await tester.tap(find.text('Queen Rashmika'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      find.textContaining('RASHMIKA TEMPLE', findRichText: true),
      findsOneWidget,
    );

    await tester.tap(find.text('Queen Pooja'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      find.textContaining('POOJA TEMPLE', findRichText: true),
      findsOneWidget,
    );

    await tester.tap(find.text('Queen Rashmika'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('HomeScreen lifecycle safety', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('home_lifecycle_test_');
      Hive.init(tempDir.path);
      if (!Hive.isAdapterRegistered(0)) {
        Hive.registerAdapter(UserModelAdapter());
      }
      final userBox = await Hive.openBox<UserModel>('userBox');
      await userBox.put(
        'currentUser',
        UserModel(
          name: 'Test User',
          userName: 'test_user',
          uid: 'u1',
          profilePic: '',
          isOnline: true,
          email: 'test@example.com',
          groupId: const [],
          fcmToken: '',
        ),
      );
    });

    tearDown(() async {
      await Hive.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    testWidgets(
        'HomeScreen ignores late lifecycle notifications delivered after tree deactivation/dispose',
        (tester) async {
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.macOS,
        isTablet: false,
      );
      final fakeAuthController = _FakeAuthController();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWithValue(fakeAuthController),
            galleryGroupsProvider
                .overrideWith((_) => Stream.value(<GroupModel>[])),
            eventRepositoryProvider.overrideWithValue(_FakeEventRepository()),
          ],
          child: const MaterialApp(
            home: HomeScreen(initialIndex: 0),
          ),
        ),
      );
      await tester.pump();

      final observer =
          tester.state(find.byType(HomeScreen)) as WidgetsBindingObserver;

      // Tear down ProviderScope + HomeScreen and simulate an in-flight snapshot
      // observer callback matching WidgetsBinding.handleAppLifecycleStateChanged.
      await tester.pumpWidget(const SizedBox.shrink());
      observer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      observer.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(tester.takeException(), isNull);
    });
  });

  group('Media URL sanitization & image provider safety', () {
    test('sanitizeMediaUrl upgrades legacy http:// Cloudinary URLs to https://', () {
      expect(
        sanitizeMediaUrl(
          '  http://res.cloudinary.com/djr22nlx9/image/upload/v1760522323/public/cropped_1760522317990_uefspg.jpg  ',
        ),
        'https://res.cloudinary.com/djr22nlx9/image/upload/v1760522323/public/cropped_1760522317990_uefspg.jpg',
      );
      expect(sanitizeMediaUrl('http://localhost:8080/img.png'),
          'http://localhost:8080/img.png');
      expect(sanitizeMediaUrl('http://192.168.1.5/img.png'),
          'http://192.168.1.5/img.png');
      expect(sanitizeMediaUrl('   '), isNull);
      expect(sanitizeMediaUrl('null'), isNull);
      expect(
        sanitizeMessageMediaField('{"lat":12.9,"lng":77.6}'),
        '{"lat":12.9,"lng":77.6}',
      );
    });

    test('Models automatically normalize legacy http:// Cloudinary URLs on parse', () {
      final group = GroupModel.fromMap({
        'groupId': 'g1',
        'name': 'Pooja',
        'groupPic': 'http://res.cloudinary.com/debeuo9x0/image/upload/v1/a.jpg',
        'chatBackgroundUrl':
            'http://res.cloudinary.com/debeuo9x0/image/upload/v1/bg.jpg',
      });
      expect(group.groupPic, startsWith('https://'));
      expect(group.chatBackgroundUrl, startsWith('https://'));

      final galleryImg = GroupGalleryImage.fromMap({
        'imageId': 'i1',
        'groupId': 'g1',
        'imageUrl': 'http://res.cloudinary.com/djr22nlx9/image/upload/v1/g.jpg',
      });
      expect(galleryImg.imageUrl, startsWith('https://'));

      final bookmark = BookmarkModel.fromMap({
        'bookmarkId': 'b1',
        'imageUrl': 'http://res.cloudinary.com/djr22nlx9/image/upload/v1/b.jpg',
        'userProfilePic':
            'http://res.cloudinary.com/djr22nlx9/image/upload/v1/u.jpg',
      });
      expect(bookmark.imageUrl, startsWith('https://'));
      expect(bookmark.userProfilePic, startsWith('https://'));

      final contact = ChatContact.fromMap({
        'uid': 'c1',
        'name': 'User',
        'profilePic':
            'http://res.cloudinary.com/djr22nlx9/image/upload/v1/p.jpg',
        'chatBackgroundUrl':
            'http://res.cloudinary.com/djr22nlx9/image/upload/v1/bg2.jpg',
      });
      expect(contact.profilePic, startsWith('https://'));
      expect(contact.chatBackgroundUrl, startsWith('https://'));

      final msg1 = OneToOneMessageModel.fromMap({
        'messageId': 'm1',
        'messageType': 'image',
        'fileMessageData':
            'http://res.cloudinary.com/debeuo9x0/image/upload/v1/m.jpg',
      });
      expect(msg1.fileMessageData, startsWith('https://'));

      final msg2 = GroupChatMessageModel.fromMap({
        'messageId': 'm2',
        'messageType': 'image',
        'fileMessageData':
            'http://res.cloudinary.com/debeuo9x0/image/upload/v1/m2.jpg',
      });
      expect(msg2.fileMessageData, startsWith('https://'));
    });

    testWidgets('SafeNetworkCircleAvatar renders cleanly with empty or null URLs',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SafeNetworkCircleAvatar(
              imageUrl: '',
              radius: 20,
              fallbackChild: Icon(Icons.group),
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.group), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'FlutterMaterialBridge prevents Material.of null crash on didExceedDeadline for flutter/material pub widgets',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ListView(
                children: [
                  FlutterMaterialBridge(
                    child: SizedBox(
                      height: 110,
                      child: AnyLinkPreview(
                        link: 'https://example.com',
                        previewHeight: 100,
                        errorWidget: const Text('Fallback preview'),
                        placeholderWidget: const Text('Loading preview'),
                      ),
                    ),
                  ),
                  FlutterMaterialBridge(
                    child: TableCalendar<String>(
                      firstDay: DateTime.utc(2020, 1, 1),
                      lastDay: DateTime.utc(2030, 12, 31),
                      focusedDay: DateTime.utc(2026, 12, 5),
                      calendarFormat: CalendarFormat.month,
                      onFormatChanged: (_) {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));

        // Long press (exceeds kPressTimeout 100ms deadline) inside a ListView
        // exercises TapGestureRecognizer.didExceedDeadline -> _createSplash ->
        // Material.of(context) for widgets using package:flutter/material.dart.
        final chevronFinder = find.byIcon(Icons.chevron_right).first;
        expect(chevronFinder, findsOneWidget);
        final gesture =
            await tester.startGesture(tester.getCenter(chevronFinder));
        await tester.pump(const Duration(milliseconds: 150));
        await gesture.up();
        await tester.pump();

        // Also long-press FormatButton ("2 weeks") which uses flutter InkWell on Android.
        final formatFinder = find.text('2 weeks');
        if (formatFinder.evaluate().isNotEmpty) {
          final fGesture =
              await tester.startGesture(tester.getCenter(formatFinder));
          await tester.pump(const Duration(milliseconds: 150));
          await fGesture.up();
          await tester.pump();
        }
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}
