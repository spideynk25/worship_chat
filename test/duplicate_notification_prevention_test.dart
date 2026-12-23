import 'dart:convert';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/firebase_notification_service.dart';
import 'package:worship_chat/common/utils/notification_media_helper.dart';
import 'package:worship_chat/features/assistant/services/ai_notification_helper.dart';
import 'package:worship_chat/models/group_chat_message_model.dart';
import 'package:worship_chat/models/group_gallery_image.dart';
import 'package:worship_chat/models/one_to_one_message_model.dart';
import 'package:worship_chat/models/user_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  final List<MethodCall> notificationCalls = [];

  void configurePlatform(TargetPlatform platform) {
    AppCapabilities.debugOverride = AppCapabilities(
      platform: platform,
      isTablet: false,
    );
    debugDefaultTargetPlatformOverride = platform;
    if (platform == TargetPlatform.iOS) {
      FlutterLocalNotificationsPlatform.instance = IOSFlutterLocalNotificationsPlugin();
    } else {
      FlutterLocalNotificationsPlatform.instance =
          AndroidFlutterLocalNotificationsPlugin();
    }
  }

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('dup_notif_test_');
    Hive.init(tempDir.path);
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(UserModelAdapter());
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(OneToOneMessageModelAdapter());
    }
    if (!Hive.isAdapterRegistered(2)) {
      Hive.registerAdapter(GroupChatMessageModelAdapter());
    }
    if (!Hive.isAdapterRegistered(10)) {
      Hive.registerAdapter(GroupGalleryImageAdapter());
    }

    NotificationMediaHelper.debugCacheDirOverride = tempDir;
    AiNotificationHelper.resetForTests();
    FirebaseNotificationService.resetForTests();
    configurePlatform(TargetPlatform.android);

    SharedPreferences.setMockInitialValues({
      'cached_current_user_id': 'user_me_123',
      'cached_current_user_name': 'Tester',
    });
    notificationCalls.clear();

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dexterous.com/flutter/local_notifications'),
          (MethodCall call) async {
            notificationCalls.add(call);
            return true;
          },
        );
  });

  tearDown(() async {
    await Hive.close();
    NotificationMediaHelper.debugCacheDirOverride = null;
    AiNotificationHelper.resetForTests();
    FirebaseNotificationService.resetForTests();
    AppCapabilities.resetForTests();
    debugDefaultTargetPlatformOverride = null;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dexterous.com/flutter/local_notifications'),
          null,
        );

    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Duplicate notification prevention', () {
    test('empty data messageId falls back cleanly to FCM messageId and deduplicates', () async {
      const msg = RemoteMessage(
        messageId: 'fcm-empty-fallback-1',
        data: {
          'type': 'chat',
          'senderUid': 'alice_uid',
          'name': 'Alice',
          'messageId': '',
          'text': 'Hello!',
        },
      );

      await Future.wait([
        FirebaseNotificationService.showNotificationFromRemoteMessage(msg),
        FirebaseNotificationService.showNotificationFromRemoteMessage(msg),
      ]);
      await FirebaseNotificationService.showNotificationFromRemoteMessage(
        msg,
        isForeground: true,
      );

      final showCalls = notificationCalls.where((c) => c.method == 'show').toList();
      expect(showCalls, hasLength(1));
    });

    test('suppresses self-sent notification echoes', () async {
      const selfEcho = RemoteMessage(
        messageId: 'fcm-self-1',
        data: {
          'type': 'group',
          'groupId': 'grp_1',
          'groupName': 'Royal Court',
          'senderUid': 'user_me_123',
          'name': 'Tester',
          'messageId': 'msg-self-1',
          'text': 'My own message echoed back',
        },
      );

      await FirebaseNotificationService.showNotificationFromRemoteMessage(selfEcho);

      final showCalls = notificationCalls.where((c) => c.method == 'show').toList();
      expect(showCalls, isEmpty);
    });

    test('deduplicates repeated story notifications by statusId', () async {
      const storyMsg = RemoteMessage(
        data: {
          'type': 'story',
          'uid': 'alice_uid',
          'senderUid': 'alice_uid',
          'statusId': 'story_999',
          'name': 'Alice',
          'title': 'Alice added a new story',
          'body': 'View new story photo from Alice',
        },
      );

      await FirebaseNotificationService.showNotificationFromRemoteMessage(storyMsg);
      await FirebaseNotificationService.showNotificationFromRemoteMessage(storyMsg);

      final showCalls = notificationCalls.where((c) => c.method == 'show').toList();
      expect(showCalls, hasLength(1));
    });

    test('suppresses delivery already recorded on disk by another isolate', () async {
      SharedPreferences.setMockInitialValues({
        'cached_current_user_id': 'user_me_123',
        'fcm_processed_delivery_keys_v1': jsonEncode({
          'id|alice_uid|msg-cross-isolate-1':
              DateTime.now().millisecondsSinceEpoch - 500,
        }),
      });

      const msg = RemoteMessage(
        messageId: 'fcm-second-delivery',
        data: {
          'type': 'chat',
          'senderUid': 'alice_uid',
          'name': 'Alice',
          'messageId': 'msg-cross-isolate-1',
          'text': 'Should not appear twice',
        },
      );

      await FirebaseNotificationService.showNotificationFromRemoteMessage(
        msg,
        isForeground: true,
      );

      final showCalls = notificationCalls.where((c) => c.method == 'show').toList();
      expect(showCalls, isEmpty);
    });

    test('iOS skips background local banner when APNs already presented alert, but shows foreground banner', () async {
      configurePlatform(TargetPlatform.iOS);

      final bgMsg = RemoteMessage(
        messageId: 'ios-bg-1',
        notification: const RemoteNotification(
          title: 'Alice',
          body: 'Background message',
        ),
        data: const {
          'type': 'chat',
          'senderUid': 'alice_uid',
          'receiverId': 'user_me_123',
          'name': 'Alice',
          'messageId': 'msg-ios-bg-1',
          'messageType': 'text',
          'text': 'Background message',
        },
      );

      await FirebaseNotificationService.showNotificationFromRemoteMessage(bgMsg);
      expect(notificationCalls.where((c) => c.method == 'show'), isEmpty);

      // Hive message must still have been ingested in background!
      final box = Hive.box('messages');
      final cached = box.get('user_me_123_alice_uid') as List?;
      expect(cached, isNotNull);
      expect(cached!.length, 1);

      const fgMsg = RemoteMessage(
        messageId: 'ios-fg-2',
        notification: RemoteNotification(
          title: 'Alice',
          body: 'Foreground message',
        ),
        data: {
          'type': 'chat',
          'senderUid': 'alice_uid',
          'receiverId': 'user_me_123',
          'name': 'Alice',
          'messageId': 'msg-ios-fg-2',
          'messageType': 'text',
          'text': 'Foreground message',
        },
      );

      await FirebaseNotificationService.showNotificationFromRemoteMessage(
        fgMsg,
        isForeground: true,
      );
      expect(notificationCalls.where((c) => c.method == 'show'), hasLength(1));
    });

    test('Android background notification with system payload suppresses second chime, whereas data-only and foreground alert normally', () async {
      configurePlatform(TargetPlatform.android);

      final bgWithSystemNotif = RemoteMessage(
        messageId: 'android-sys-1',
        notification: const RemoteNotification(
          title: 'Alice',
          body: 'System alert already fired',
        ),
        data: const {
          'type': 'chat',
          'senderUid': 'alice_uid',
          'receiverId': 'user_me_123',
          'name': 'Alice',
          'messageId': 'msg-android-sys-1',
          'messageType': 'text',
          'text': 'System alert already fired',
        },
      );

      await FirebaseNotificationService.showNotificationFromRemoteMessage(
        bgWithSystemNotif,
      );

      final bgDataOnly = RemoteMessage(
        messageId: 'android-data-2',
        data: const {
          'type': 'chat',
          'senderUid': 'alice_uid',
          'receiverId': 'user_me_123',
          'name': 'Alice',
          'messageId': 'msg-android-data-2',
          'messageType': 'text',
          'text': 'Pure data push',
        },
      );

      await FirebaseNotificationService.showNotificationFromRemoteMessage(
        bgDataOnly,
      );

      final fgWithSystemNotif = RemoteMessage(
        messageId: 'android-fg-3',
        notification: const RemoteNotification(
          title: 'Alice',
          body: 'Foreground message',
        ),
        data: const {
          'type': 'chat',
          'senderUid': 'alice_uid',
          'receiverId': 'user_me_123',
          'name': 'Alice',
          'messageId': 'msg-android-fg-3',
          'messageType': 'text',
          'text': 'Foreground message',
        },
      );

      await FirebaseNotificationService.showNotificationFromRemoteMessage(
        fgWithSystemNotif,
        isForeground: true,
      );

      final showCalls = notificationCalls
          .where((c) => c.method == 'show')
          .toList();
      expect(showCalls, hasLength(3));

      final bgSysSpecifics = Map<String, dynamic>.from(
        (showCalls[0].arguments as Map)['platformSpecifics'] as Map,
      );
      expect(bgSysSpecifics['silent'], isTrue);
      expect(bgSysSpecifics['onlyAlertOnce'], isTrue);
      expect(bgSysSpecifics['playSound'], isFalse);
      expect(bgSysSpecifics['enableVibration'], isFalse);

      final bgDataSpecifics = Map<String, dynamic>.from(
        (showCalls[1].arguments as Map)['platformSpecifics'] as Map,
      );
      expect(bgDataSpecifics['silent'], isFalse);
      expect(bgDataSpecifics['onlyAlertOnce'], isFalse);
      expect(bgDataSpecifics['playSound'], isTrue);
      expect(bgDataSpecifics['enableVibration'], isTrue);

      final fgSpecifics = Map<String, dynamic>.from(
        (showCalls[2].arguments as Map)['platformSpecifics'] as Map,
      );
      expect(fgSpecifics['silent'], isFalse);
      expect(fgSpecifics['onlyAlertOnce'], isFalse);
      expect(fgSpecifics['playSound'], isTrue);
      expect(fgSpecifics['enableVibration'], isTrue);
    });

    test('showAppUpdateNotification sets onlyAlertOnce and respects silent parameter', () async {
      configurePlatform(TargetPlatform.android);

      await FirebaseNotificationService.showAppUpdateNotification(
        versionName: '1.0.20',
        versionCode: 21,
      );
      await FirebaseNotificationService.showAppUpdateNotification(
        versionName: '1.0.20',
        versionCode: 21,
        silent: true,
      );

      final showCalls = notificationCalls
          .where((c) => c.method == 'show')
          .toList();
      expect(showCalls, hasLength(2));

      final loudSpecifics = Map<String, dynamic>.from(
        (showCalls[0].arguments as Map)['platformSpecifics'] as Map,
      );
      expect(loudSpecifics['onlyAlertOnce'], isTrue);
      expect(loudSpecifics['silent'], isFalse);
      expect(loudSpecifics['playSound'], isTrue);

      final silentSpecifics = Map<String, dynamic>.from(
        (showCalls[1].arguments as Map)['platformSpecifics'] as Map,
      );
      expect(silentSpecifics['onlyAlertOnce'], isTrue);
      expect(silentSpecifics['silent'], isTrue);
      expect(silentSpecifics['playSound'], isFalse);
    });

    test('common wish_summary notifications keep distinct tags/ids and never override each other', () async {
      configurePlatform(TargetPlatform.android);

      const firstSameRole = RemoteMessage(
        data: {
          'type': 'wish_summary',
          'isWish': 'true',
          'categoryTitle': 'Demi Goddesses',
          'role': 'demi goddesses',
          'senderName': 'Anu Rashmika',
          'wishSenderUid': 'u_anu',
          'title': '🙇🏻‍♂️ Royal Wishes',
          'body': 'Anu Rashmika wished all the demi goddesses',
          // Simulate an older app version sending a static per-role tag.
          'tag': 'wish_summary_demi_goddesses',
          'messageId': 'wish_summary_1798031000001_demi_goddesses',
        },
      );
      const secondSameRole = RemoteMessage(
        data: {
          'type': 'wish_summary',
          'isWish': 'true',
          'categoryTitle': 'Demi Goddesses',
          'role': 'demi goddesses',
          'senderName': 'Priyanka Pooja',
          'wishSenderUid': 'u_priya',
          'title': '🙇🏻‍♂️ Royal Wishes',
          'body': 'Priyanka Pooja wished all the demi goddesses',
          'tag': 'wish_summary_demi_goddesses',
          'messageId': 'wish_summary_1798031000002_demi_goddesses',
        },
      );
      const differentRole = RemoteMessage(
        data: {
          'type': 'wish_summary',
          'isWish': 'true',
          'categoryTitle': 'Empresses',
          'role': 'empresses',
          'senderName': 'Anu Rashmika',
          'wishSenderUid': 'u_anu',
          'title': '🙇🏻‍♂️ Royal Wishes',
          'body': 'Anu Rashmika wished all the empresses',
          'tag': 'wish_summary_1798031000003_empresses',
          'messageId': 'wish_summary_1798031000003_empresses',
        },
      );

      await FirebaseNotificationService.showNotificationFromRemoteMessage(
        firstSameRole,
      );
      // Duplicate delivery of the exact same wish_summary must still dedup.
      await FirebaseNotificationService.showNotificationFromRemoteMessage(
        firstSameRole,
        isForeground: true,
      );
      await FirebaseNotificationService.showNotificationFromRemoteMessage(
        secondSameRole,
      );
      await FirebaseNotificationService.showNotificationFromRemoteMessage(
        differentRole,
      );

      final showCalls = notificationCalls
          .where((c) => c.method == 'show')
          .toList();
      expect(showCalls, hasLength(3));

      final ids = showCalls
          .map((c) => (c.arguments as Map)['id'] as int)
          .toSet();
      final tags = showCalls
          .map(
            (c) => ((c.arguments as Map)['platformSpecifics'] as Map)['tag']
                as String?,
          )
          .toSet();

      expect(ids, hasLength(3));
      expect(tags, equals({
        'wish_summary_1798031000001_demi_goddesses',
        'wish_summary_1798031000002_demi_goddesses',
        'wish_summary_1798031000003_empresses',
      }));

      final prefs = await SharedPreferences.getInstance();
      final leakedKeys = prefs
          .getKeys()
          .where((k) => k.contains('wish_summary_1798031000'))
          .toList();
      expect(leakedKeys, isEmpty);
    });
  });
}
