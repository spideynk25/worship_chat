import 'dart:async';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/firebase_notification_service.dart';
import 'package:worship_chat/features/auth/controller/auth_controller.dart';
import 'package:worship_chat/features/chat/repositories/chat_repository.dart';
import 'package:worship_chat/features/chat/widgets/my_message_card.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/features/group/repository/group_repository.dart';
import 'package:worship_chat/features/group/widgets/group_chat_list_widget.dart';
import 'package:worship_chat/models/group_chat_message_model.dart';
import 'package:worship_chat/models/group_gallery_image.dart';
import 'package:worship_chat/models/one_to_one_message_model.dart';
import 'package:worship_chat/models/user_model.dart';

class _FakeGroupController implements GroupController {
  final StreamController<List<GroupChatMessageModel>> streamController;
  int markGroupAsSeenCalls = 0;
  int setChatMessageSeenCalls = 0;

  _FakeGroupController(this.streamController);

  @override
  Stream<List<GroupChatMessageModel>> getGroupChat(String groupId) =>
      streamController.stream;

  @override
  Future<void> markGroupAsSeen(String groupId) async {
    markGroupAsSeenCalls++;
  }

  @override
  Future<void> setChatMessageSeen(
    BuildContext context,
    String groupId,
    String messageId,
  ) async {
    setChatMessageSeenCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('hive_rebuild_test_');
    Hive.init(tempDir.path);

    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(UserModelAdapter());
    }
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(OneToOneMessageModelAdapter());
    }
    if (!Hive.isAdapterRegistered(2)) {
      Hive.registerAdapter(GroupChatMessageModelAdapter());
    }
    if (!Hive.isAdapterRegistered(10)) {
      Hive.registerAdapter(GroupGalleryImageAdapter());
    }

    SharedPreferences.setMockInitialValues({
      'cached_current_user_id': 'user_me_123',
      'cached_current_user_name': 'Test User',
    });
  });

  tearDown(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('Background Message Double Rebuild Prevention Tests', () {
    test('1-to-1 background message: opening chat marks message seen optimistically without rebuild loop', () async {
      final currentUserId = 'user_me_123';
      final partnerId = 'sender_456';

      // 1. Ingest background notification message into Hive while chat is not focused
      final payload = {
        'type': 'chat',
        'senderUid': partnerId,
        'receiverId': currentUserId,
        'name': 'Pooja',
        'messageId': 'msg_bg_001',
        'messageType': 'text',
        'text': 'Hello while chat was unfocused!',
        'timeSent': DateTime(2026, 11, 22, 10, 00).toIso8601String(),
      };
      await FirebaseNotificationService.ingestNotificationDataIntoHive(payload);

      final box = Hive.box('messages');
      final localKey = '${currentUserId}_$partnerId';
      final cachedList = box.get(localKey) as List;
      expect(cachedList.length, 1);

      // In Hive, message arrives with isSeen: false
      final bgMsg = cachedList.first as OneToOneMessageModel;
      expect(bgMsg.isSeen, isFalse);

      // 2. Simulate opening chat: _loadInitialCachedMessages()
      final List<OneToOneMessageModel> displayMessages = [];
      bool hasUnseenIncoming = false;

      for (final item in cachedList) {
        OneToOneMessageModel? m;
        if (item is OneToOneMessageModel) {
          m = item;
        }
        if (m != null) {
          if (m.receiverId == currentUserId && (!m.isSeen || !m.isDelivered)) {
            hasUnseenIncoming = true;
            m = m.copyWith(isSeen: true, isDelivered: true);
          }
          displayMessages.add(m);
        }
      }

      expect(hasUnseenIncoming, isTrue);
      expect(displayMessages.first.isSeen, isTrue);

      // 3. Use production ChatRepository.hasMessageListChanged helper
      // 4. When Firestore snapshot arrives with isSeen: true
      final firestoreSnapshotMessages = [
        bgMsg.copyWith(isSeen: true, isDelivered: true),
      ];

      // Must NOT report change because displayMessages is already seen
      expect(
        ChatRepository.hasMessageListChanged(
          displayMessages,
          firestoreSnapshotMessages,
          currentUserId: currentUserId,
        ),
        isFalse,
      );

      // Even if Firestore snapshot had isSeen: false initially, incoming messages
      // never trigger a visual change for the receiver
      final firestoreSnapshotInitial = [
        bgMsg.copyWith(isSeen: false, isDelivered: true),
      ];
      expect(
        ChatRepository.hasMessageListChanged(
          displayMessages,
          firestoreSnapshotInitial,
          currentUserId: currentUserId,
        ),
        isFalse,
      );
    });

    test('Group background message: opening chat marks message seen optimistically without rebuild loop', () async {
      final currentUserId = 'user_me_123';
      final groupId = 'group_queendom_789';

      // 1. Ingest group notification into Hive
      final payload = {
        'type': 'group',
        'groupId': groupId,
        'groupName': 'Queendom of Pooja',
        'name': 'Rashmika',
        'senderId': 'sender_rashmika',
        'senderUid': 'sender_rashmika',
        'messageId': 'grp_bg_001',
        'messageType': 'text',
        'text': 'Group message while unfocused!',
        'timeSent': DateTime(2026, 11, 22, 10, 30).toIso8601String(),
        'receiverIds': 'user_me_123,other_user',
      };
      await FirebaseNotificationService.ingestNotificationDataIntoHive(payload);

      final box = Hive.box('messages');
      final cachedList = box.get(groupId) as List;
      expect(cachedList.length, 1);

      // 2. Simulate opening group chat: _loadInitialCachedMessages()
      final List<GroupChatMessageModel> displayMessages = [];
      bool hasUnseenIncoming = false;

      for (final item in cachedList) {
        GroupChatMessageModel? m;
        if (item is GroupChatMessageModel) {
          m = item;
        }
        if (m != null) {
          if (m.senderId != currentUserId && (!m.isSeen || !m.isDelivered)) {
            hasUnseenIncoming = true;
            m = m.copyWith(isSeen: true, isDelivered: true);
          }
          displayMessages.add(m);
        }
      }

      expect(hasUnseenIncoming, isTrue);
      expect(displayMessages.first.isSeen, isTrue);

      // 3. Use production GroupRepository.hasGroupMessageListChanged helper
      // 4. When Firestore snapshot arrives with isSeen: true or false
      final firestoreGroupMessages = [
        (cachedList.first as GroupChatMessageModel).copyWith(isSeen: true, isDelivered: true),
      ];
      final firestoreGroupUnseen = [
        (cachedList.first as GroupChatMessageModel).copyWith(isSeen: false, isDelivered: false),
      ];

      expect(
        GroupRepository.hasGroupMessageListChanged(
          displayMessages,
          firestoreGroupMessages,
          currentUserId: currentUserId,
        ),
        isFalse,
      );
      expect(
        GroupRepository.hasGroupMessageListChanged(
          displayMessages,
          firestoreGroupUnseen,
          currentUserId: currentUserId,
        ),
        isFalse,
      );
    });

    test('Outgoing messages still correctly trigger rebuild when receiver marks them seen', () {
      final currentUserId = 'user_me_123';
      final now = DateTime(2026, 11, 22, 11, 00);

      final myMessage = OneToOneMessageModel(
        senderId: currentUserId, // Sent by ME
        receiverId: 'partner_456',
        text: 'Hello partner!',
        messageType: 'text',
        timeSent: now,
        messageId: 'my_msg_001',
        isDelivered: true,
        isSeen: false, // Not yet seen by partner
        repliedMessage: '',
        repliedTo: '',
        repliedMessageType: 'text',
      );

      final displayMessages = [myMessage];

      // Partner reads message: isSeen changes from false to true
      final partnerReadMessages = [
        myMessage.copyWith(isSeen: true),
      ];

      // MUST trigger rebuild so MyMessageCard shows the blue double ticks!
      expect(
        ChatRepository.hasMessageListChanged(
          displayMessages,
          partnerReadMessages,
          currentUserId: currentUserId,
        ),
        isTrue,
      );

      // Reactions / pins / edits must also trigger rebuilds
      expect(
        ChatRepository.hasMessageListChanged(
          displayMessages,
          [myMessage.copyWith(reactions: {'partner_456': '❤️'})],
          currentUserId: currentUserId,
        ),
        isTrue,
      );
      expect(
        ChatRepository.hasMessageListChanged(
          displayMessages,
          [myMessage.copyWith(isPinned: true)],
          currentUserId: currentUserId,
        ),
        isTrue,
      );
    });

    testWidgets(
      'GroupChatListWidget preserves card State across status/pin/reaction updates and deduplicates markGroupAsSeen',
      (tester) async {
        const currentUserId = 'user_me_123';
        const groupId = 'group_stability_1';
        final streamController =
            StreamController<List<GroupChatMessageModel>>.broadcast();
        final fakeController = _FakeGroupController(streamController);
        final userStreamController = StreamController<UserModel?>.broadcast();

        final me = UserModel(
          name: 'Me',
          uid: currentUserId,
          profilePic: 'https://example.com/me.jpg',
          isOnline: true,
          groupId: const [],
          userName: 'me',
          fcmToken: '',
          email: 'me@example.com',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              groupControllerProvider.overrideWithValue(fakeController),
              userDataAuthProvider.overrideWith((ref) async => me),
              userByIdStreamProvider(currentUserId).overrideWith(
                (ref) => userStreamController.stream,
              ),
              userByIdStreamProvider('other_user').overrideWith(
                (ref) => Stream.value(
                  UserModel(
                    name: 'Other',
                    uid: 'other_user',
                    profilePic: 'https://example.com/other.jpg',
                    isOnline: false,
                    groupId: const [],
                    userName: 'other',
                    fcmToken: '',
                    email: 'other@example.com',
                  ),
                ),
              ),
            ],
            child: const MaterialApp(
              home: Scaffold(
                body: GroupChatListWidget(groupId: groupId),
              ),
            ),
          ),
        );

        userStreamController.add(me);
        await tester.pump();

        final t0 = DateTime(2026, 12, 29, 12, 0);
        final incoming = GroupChatMessageModel(
          senderId: 'other_user',
          groupId: groupId,
          receiverIds: const [currentUserId],
          text: 'Hello group',
          messageType: 'text',
          timeSent: t0,
          messageId: 'grp_in_1',
          isSeen: false,
          isDelivered: false,
          repliedMessage: '',
          repliedTo: '',
          repliedMessageType: 'text',
        );
        final outgoing = GroupChatMessageModel(
          senderId: currentUserId,
          groupId: groupId,
          receiverIds: const ['other_user'],
          text: 'On my way',
          messageType: 'text',
          timeSent: t0.add(const Duration(seconds: 5)),
          messageId: 'grp_out_1',
          isSending: true,
          isSeen: false,
          isDelivered: false,
          repliedMessage: '',
          repliedTo: '',
          repliedMessageType: 'text',
        );

        streamController.add([incoming, outgoing]);
        await tester.pump();
        await tester.pump();

        // markGroupAsSeen called once; redundant per-row setChatMessageSeen NOT called
        expect(fakeController.markGroupAsSeenCalls, 1);
        expect(fakeController.setChatMessageSeenCalls, 0);

        final initialCardState = tester.state(find.byType(MyMessageCard));

        // Echo with same unseen incoming message must NOT call markGroupAsSeen again
        streamController.add([
          incoming.copyWith(isDelivered: true),
          outgoing,
        ]);
        await tester.pump();
        await tester.pump();
        expect(fakeController.markGroupAsSeenCalls, 1);

        // Transition outgoing isSending -> delivered -> seen + pinned + reaction
        streamController.add([
          incoming.copyWith(isSeen: true, isDelivered: true),
          outgoing.copyWith(isSending: false, isDelivered: true),
        ]);
        await tester.pump();
        expect(
          identical(tester.state(find.byType(MyMessageCard)), initialCardState),
          isTrue,
        );

        streamController.add([
          incoming.copyWith(isSeen: true, isDelivered: true),
          outgoing.copyWith(
            isSending: false,
            isDelivered: true,
            isSeen: true,
            isPinned: true,
            reactions: const {'other_user': '❤️'},
          ),
        ]);
        await tester.pump();
        expect(
          identical(tester.state(find.byType(MyMessageCard)), initialCardState),
          isTrue,
        );

        // Verify updated reaction & pin actually rendered on the reused State
        expect(find.text('❤️'), findsOneWidget);

        await streamController.close();
        await userStreamController.close();
      },
    );
  });
}
