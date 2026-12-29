import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/background_chat_state_sync.dart';
import 'package:worship_chat/common/utils/firebase_notification_service.dart';
import 'package:worship_chat/features/chat/repositories/chat_repository.dart';
import 'package:worship_chat/features/group/repository/group_repository.dart';
import 'package:worship_chat/models/group_chat_message_model.dart';
import 'package:worship_chat/models/group_gallery_image.dart';
import 'package:worship_chat/models/one_to_one_message_model.dart';
import 'package:worship_chat/models/user_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('bg_chat_sync_test_');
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
    await Hive.openBox('contacts_cache');
    await Hive.openBox('groups_cache');
    await Hive.openBox('messages');

    BackgroundChatStateSync.resetForTests();
    SharedPreferences.setMockInitialValues({
      'cached_current_user_id': 'user_me_123',
      'cached_current_user_name': 'Test User',
    });
  });

  tearDown(() async {
    BackgroundChatStateSync.resetForTests();
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('formatLastMessagePreview formats media and text cleanly', () {
    expect(
      BackgroundChatStateSync.formatLastMessagePreview(
        messageType: 'text',
        text: '  Hello!  ',
      ),
      'Hello!',
    );
    expect(
      BackgroundChatStateSync.formatLastMessagePreview(
        messageType: 'image',
        text: '',
      ),
      '📷 Photo',
    );
    expect(
      BackgroundChatStateSync.formatLastMessagePreview(
        messageType: 'video',
        text: '',
      ),
      '🎥 Video',
    );
    expect(
      BackgroundChatStateSync.formatLastMessagePreview(
        messageType: 'gif',
        text: '',
      ),
      '🎞️ GIF',
    );
    expect(
      BackgroundChatStateSync.formatLastMessagePreview(
        messageType: 'document',
        text: 'notes.pdf',
      ),
      '📄 notes.pdf',
    );
    expect(
      BackgroundChatStateSync.formatLastMessagePreview(
        messageType: 'location',
        text: '',
      ),
      '📍 Location',
    );
    expect(
      BackgroundChatStateSync.formatLastMessagePreview(
        messageType: 'live_location',
        text: '',
      ),
      '📡 Live Location',
    );
    expect(
      BackgroundChatStateSync.formatLastMessagePreview(
        messageType: 'roleplay',
        text: '',
      ),
      '🎭 Roleplay photo',
    );
    expect(
      BackgroundChatStateSync.formatLastMessagePreview(
        messageType: 'image',
        text: '',
        isDeleted: true,
      ),
      'This message was deleted',
    );
  });

  test('syncPendingBackgroundSummariesToHive merges 1-to-1 updates and sorts newest first', () async {
    final contactsBox = Hive.box('contacts_cache');
    final t1 = DateTime(2026, 12, 22, 17, 0);
    final t2 = DateTime(2026, 12, 22, 17, 30);
    final t3 = DateTime(2026, 12, 22, 17, 45);

    await contactsBox.put('user_chats_user_me_123', [
      {
        'uid': 'uid_a',
        'name': 'Alice',
        'lastMessage': 'Old message',
        'timeSent': t1.millisecondsSinceEpoch,
        'unseenCount': false,
      },
      {
        'uid': 'uid_b',
        'name': 'Bob',
        'lastMessage': 'Bob recent',
        'timeSent': t2.millisecondsSinceEpoch,
        'unseenCount': false,
      },
    ]);

    await BackgroundChatStateSync.recordOneToOneSummary(
      currentUserId: 'user_me_123',
      partnerUid: 'uid_a',
      name: 'Alice',
      lastMessage: 'New background message',
      timeSent: t3,
      unseenCount: true,
    );

    // Out-of-order older message must NOT overwrite t3.
    await BackgroundChatStateSync.recordOneToOneSummary(
      currentUserId: 'user_me_123',
      partnerUid: 'uid_a',
      name: 'Alice',
      lastMessage: 'Stale message',
      timeSent: t2,
      unseenCount: true,
    );

    await BackgroundChatStateSync.syncPendingBackgroundSummariesToHive(
      notifyListeners: false,
    );

    final updated =
        (contactsBox.get('user_chats_user_me_123') as List).cast<Map>();
    expect(updated.first['uid'], 'uid_a');
    expect(updated.first['lastMessage'], 'New background message');
    expect(updated.first['timeSent'], t3.millisecondsSinceEpoch);
    expect(updated.first['unseenCount'], isTrue);
  });

  test('group background ingestion updates groups_cache even without messageId or media URL', () async {
    final groupsBox = Hive.box('groups_cache');
    final t1 = DateTime(2026, 12, 22, 16, 0);
    final t2 = DateTime(2026, 12, 22, 18, 0);

    await groupsBox.put('groups_pooja_user_me_123', [
      {
        'senderId': 'other_1',
        'name': 'Test Goddess',
        'groupId': 'group_queendom_789',
        'lastMessage': 'Earlier',
        'groupPic': '',
        'membersUid': ['user_me_123', 'sender_99'],
        'timeSent': t1.millisecondsSinceEpoch,
        'fcmTokens': <String>[],
        'unseenMessages': {'user_me_123': false},
        'queendom': 'Queen Pooja',
      },
    ]);

    await FirebaseNotificationService.ingestNotificationDataIntoHive({
      'type': 'group',
      'groupId': 'group_queendom_789',
      'senderId': 'sender_99',
      'messageType': 'image',
      'text': '',
      'timeSent': t2.toIso8601String(),
    });

    final cachedGroups =
        (groupsBox.get('groups_pooja_user_me_123') as List).cast<Map>();
    expect(cachedGroups.single['lastMessage'], '📷 Photo');
    expect(cachedGroups.single['timeSent'], t2.millisecondsSinceEpoch);
    expect(cachedGroups.single['senderId'], 'sender_99');
    expect(cachedGroups.single['unseenMessages']['user_me_123'], isTrue);

    // Group message payload lacked messageId/fileMessageData, so no phantom message is created.
    expect(Hive.box('messages').get('group_queendom_789'), isNull);
  });

  test('read watermarks with underscore IDs suppress stale unseen badges and allow newer messages', () async {
    final t1 = DateTime(2026, 12, 22, 12, 0);
    final tRead = DateTime(2026, 12, 22, 12, 5);
    final tNew = DateTime(2026, 12, 22, 12, 10);

    final contactsBox = Hive.box('contacts_cache');
    await contactsBox.put('user_chats_user_me_123', [
      {
        'uid': 'partner_with_underscore',
        'name': 'Partner',
        'lastMessage': 'Msg 1',
        'timeSent': t1.millisecondsSinceEpoch,
        'unseenCount': true,
      },
    ]);

    final groupsBox = Hive.box('groups_cache');
    await groupsBox.put('groups_rashmika_user_me_123', [
      {
        'senderId': 'member_x',
        'name': 'Group X',
        'groupId': 'group_with_underscore',
        'lastMessage': 'GMsg 1',
        'groupPic': '',
        'membersUid': ['user_me_123', 'member_x'],
        'timeSent': t1.millisecondsSinceEpoch,
        'fcmTokens': <String>[],
        'unseenMessages': {'user_me_123': true},
        'queendom': 'Queen Rashmika',
      },
    ]);

    await BackgroundChatStateSync.recordOneToOneMarkedRead(
      currentUserId: 'user_me_123',
      partnerUid: 'partner_with_underscore',
      readAt: tRead,
    );
    await BackgroundChatStateSync.recordGroupMarkedRead(
      currentUserId: 'user_me_123',
      groupId: 'group_with_underscore',
      readAt: tRead,
    );

    // Clear in-memory map to simulate cold resume from another isolate.
    BackgroundChatStateSync.resetForTests();

    await BackgroundChatStateSync.syncPendingBackgroundSummariesToHive(
      notifyListeners: false,
    );

    final contactAfterRead =
        (contactsBox.get('user_chats_user_me_123') as List).cast<Map>().single;
    expect(contactAfterRead['unseenCount'], isFalse);

    final groupAfterRead =
        (groupsBox.get('groups_rashmika_user_me_123') as List)
            .cast<Map>()
            .single;
    expect(groupAfterRead['unseenMessages']['user_me_123'], isFalse);

    // A newer message after readAt must light up unseen again.
    await BackgroundChatStateSync.recordOneToOneSummary(
      currentUserId: 'user_me_123',
      partnerUid: 'partner_with_underscore',
      name: 'Partner',
      lastMessage: 'Msg 2',
      timeSent: tNew,
      unseenCount: true,
    );
    await BackgroundChatStateSync.recordGroupSummary(
      currentUserId: 'user_me_123',
      groupId: 'group_with_underscore',
      senderId: 'member_x',
      lastMessage: 'GMsg 2',
      timeSent: tNew,
      hasUnseen: true,
    );
    await BackgroundChatStateSync.syncPendingBackgroundSummariesToHive(
      notifyListeners: false,
    );

    final contactAfterNew =
        (contactsBox.get('user_chats_user_me_123') as List).cast<Map>().single;
    expect(contactAfterNew['lastMessage'], 'Msg 2');
    expect(contactAfterNew['unseenCount'], isTrue);

    final groupAfterNew =
        (groupsBox.get('groups_rashmika_user_me_123') as List)
            .cast<Map>()
            .single;
    expect(groupAfterNew['lastMessage'], 'GMsg 2');
    expect(groupAfterNew['unseenMessages']['user_me_123'], isTrue);
  });

  test('isActiveChat ingestion updates lastMessage without lighting unseen badge', () async {
    final t = DateTime(2026, 12, 22, 19, 0);
    await FirebaseNotificationService.ingestNotificationDataIntoHive({
      'type': 'chat',
      'senderUid': 'sender_open',
      'receiverId': 'user_me_123',
      'name': 'Open Chat User',
      'messageId': 'msg_open_1',
      'messageType': 'text',
      'text': 'Live while reading',
      'timeSent': t.toIso8601String(),
    }, isActiveChat: true);

    final contact =
        (Hive.box('contacts_cache').get('user_chats_user_me_123') as List)
            .cast<Map>()
            .firstWhere((c) => c['uid'] == 'sender_open');
    expect(contact['lastMessage'], 'Live while reading');
    expect(contact['unseenCount'], isFalse);
  });

  test('recordBackgroundReply marks 1-to-1 and group chats as seen with reply preview', () async {
    final t1 = DateTime(2026, 12, 22, 19, 0);
    final tReply = DateTime(2026, 12, 22, 19, 1);

    await Hive.box('contacts_cache').put('user_chats_user_me_123', [
      {
        'uid': 'sender_reply',
        'name': 'Priyanka Pooja',
        'lastMessage': 'Incoming msg',
        'timeSent': t1.millisecondsSinceEpoch,
        'unseenCount': true,
      },
    ]);
    await Hive.box('groups_cache').put('groups_pooja_user_me_123', [
      {
        'senderId': 'other_member',
        'name': 'Sanctuary Group',
        'groupId': 'group_reply_1',
        'lastMessage': 'Incoming group msg',
        'groupPic': '',
        'membersUid': ['user_me_123', 'other_member'],
        'timeSent': t1.millisecondsSinceEpoch,
        'fcmTokens': <String>[],
        'unseenMessages': {'user_me_123': true},
        'queendom': 'Queen Pooja',
      },
    ]);

    await FirebaseNotificationService.recordBackgroundReply(
      chatId: 'user_me_123_sender_reply',
      isGroup: false,
      messageMap: OneToOneMessageModel(
        senderId: 'user_me_123',
        receiverId: 'sender_reply',
        text: 'Got it!',
        messageType: 'text',
        timeSent: tReply,
        messageId: 'reply_1to1_1',
        repliedMessage: '',
        repliedTo: '',
        repliedMessageType: 'text',
      ).toMap(),
      replyText: 'Got it!',
      timeSent: tReply,
      receiverName: 'Priyanka Pooja',
      currentUserId: 'user_me_123',
    );

    await FirebaseNotificationService.recordBackgroundReply(
      chatId: 'group_reply_1',
      isGroup: true,
      messageMap: GroupChatMessageModel(
        senderId: 'user_me_123',
        receiverIds: ['other_member'],
        groupId: 'group_reply_1',
        text: 'On it!',
        messageType: 'text',
        timeSent: tReply,
        messageId: 'reply_grp_1',
        repliedMessage: '',
        repliedTo: '',
        repliedMessageType: 'text',
      ).toMap(),
      replyText: 'On it!',
      timeSent: tReply,
      currentUserId: 'user_me_123',
    );

    final contact =
        (Hive.box('contacts_cache').get('user_chats_user_me_123') as List)
            .cast<Map>()
            .single;
    expect(contact['lastMessage'], 'Got it!');
    expect(contact['unseenCount'], isFalse);

    final group =
        (Hive.box('groups_cache').get('groups_pooja_user_me_123') as List)
            .cast<Map>()
            .single;
    expect(group['lastMessage'], 'On it!');
    expect(group['unseenMessages']['user_me_123'], isFalse);

    // Ensure listener helpers execute safely even with no mounted UI streams.
    ChatRepository.notifyContactListChanged();
    GroupRepository.notifyGroupListsChanged();
  });

  test('ingestNotificationDataIntoHive parses epoch-millis timeSent strings accurately', () async {
    final sentAt = DateTime(2026, 12, 29, 9, 40, 0);
    await FirebaseNotificationService.ingestNotificationDataIntoHive({
      'type': 'chat',
      'senderUid': 'anu_uid',
      'receiverId': 'user_me_123',
      'name': 'Anu Rashmika',
      'messageId': 'msg_epoch_1',
      'messageType': 'text',
      'text': 'Epoch timestamp test',
      'timeSent': sentAt.millisecondsSinceEpoch.toString(),
    });

    final contactsBox = Hive.box('contacts_cache');
    final raw = contactsBox.get('user_chats_user_me_123') as List;
    final anu = Map<String, dynamic>.from(raw.single as Map);
    expect(anu['lastMessage'], 'Epoch timestamp test');
    expect(anu['timeSent'], sentAt.millisecondsSinceEpoch);

    // Same-timestamp update with new preview must overwrite previous text.
    await FirebaseNotificationService.ingestNotificationDataIntoHive({
      'type': 'chat',
      'senderUid': 'anu_uid',
      'receiverId': 'user_me_123',
      'name': 'Anu Rashmika',
      'messageId': 'msg_epoch_2',
      'messageType': 'text',
      'text': 'Updated text at same ms',
      'timeSent': sentAt.millisecondsSinceEpoch.toString(),
    });
    final updatedRaw = contactsBox.get('user_chats_user_me_123') as List;
    final updatedAnu = Map<String, dynamic>.from(updatedRaw.single as Map);
    expect(updatedAnu['lastMessage'], 'Updated text at same ms');
  });
}
