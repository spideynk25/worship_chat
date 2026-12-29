import 'dart:convert';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/background_task_service.dart';
import 'package:worship_chat/common/utils/firebase_notification_service.dart';
import 'package:worship_chat/common/utils/notification_media_helper.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/services/ai_notification_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempCacheDir;
  final List<MethodCall> notificationCalls = [];
  final List<MethodCall> deviceCalls = [];

  setUp(() async {
    tempCacheDir = Directory.systemTemp.createTempSync('ai_notif_test_');
    NotificationMediaHelper.debugCacheDirOverride = tempCacheDir;
    AiNotificationHelper.resetForTests();
    FirebaseNotificationService.resetForTests();
    BackgroundTaskService.instance.resetForTests();
    AppCapabilities.debugOverride = const AppCapabilities(
      platform: TargetPlatform.android,
      isTablet: false,
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    FlutterLocalNotificationsPlatform.instance =
        AndroidFlutterLocalNotificationsPlugin();

    SharedPreferences.setMockInitialValues({});
    notificationCalls.clear();
    deviceCalls.clear();

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dexterous.com/flutter/local_notifications'),
          (MethodCall call) async {
            notificationCalls.add(call);
            return true;
          },
        );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('worship_chat/device'), (
          MethodCall call,
        ) async {
          deviceCalls.add(call);
          return true;
        });
  });

  tearDown(() async {
    NotificationMediaHelper.debugCacheDirOverride = null;
    AiNotificationHelper.resetForTests();
    FirebaseNotificationService.resetForTests();
    BackgroundTaskService.instance.resetForTests();
    AppCapabilities.resetForTests();
    debugDefaultTargetPlatformOverride = null;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dexterous.com/flutter/local_notifications'),
          null,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('worship_chat/device'),
          null,
        );

    if (tempCacheDir.existsSync()) {
      await tempCacheDir.delete(recursive: true);
    }
  });

  group('AiNotificationHelper formatting', () {
    test('formats app updates, wish reminders, progress, and generic alerts for every character', () {
      for (final character in AiCharacterId.values) {
        final profile = character.profile;
        final ctx = AiNotificationContext(enabled: true, profile: profile);

        final updateCopy = AiNotificationHelper.formatAppUpdate(
          context: ctx,
          versionName: 'v2.4.0',
          versionCode: 42,
          releaseNotes: 'Performance boost',
          forceUpdate: false,
        );
        expect(updateCopy.title, startsWith('${profile.shortName}: '));
        expect(updateCopy.title, isNot(contains('🖤')));
        expect(updateCopy.title, contains('2.4.0'));
        expect(updateCopy.body, contains('Performance boost'));
        expect(
          updateCopy.summaryText,
          '${profile.name} • ${profile.sanctuaryRole}',
        );

        final forceCopy = AiNotificationHelper.formatAppUpdate(
          context: ctx,
          versionName: '2.5.0',
          versionCode: 43,
          forceUpdate: true,
        );
        expect(forceCopy.title, startsWith('${profile.shortName}: '));
        expect(forceCopy.title, isNot(contains('🖤')));
        expect(forceCopy.title, contains('2.5.0'));
        expect(forceCopy.body, contains('Build 43'));

        final wishCopy = AiNotificationHelper.formatWishReminder(
          context: ctx,
          rawTitle: '👑 Royal Wish Alert (90% Deadline)',
          rawBody: "You haven't wished Samantha! Only 10% left.",
        );
        expect(wishCopy.title, startsWith('${profile.shortName}: '));
        expect(wishCopy.title, isNot(contains('🖤')));
        expect(wishCopy.title, contains('(90%)'));
        expect(wishCopy.body, contains('Samantha'));
        expect(
          wishCopy.summaryText,
          '${profile.name} • ${profile.sanctuaryRole}',
        );

        final progressCopy = AiNotificationHelper.formatProgress(
          context: ctx,
          rawTitle: 'Uploading to Gallery',
          rawMessage: 'Uploading 2 of 4 photos...',
          progress: 2,
          maxProgress: 4,
        );
        expect(progressCopy.title, startsWith('${profile.shortName}: '));
        expect(progressCopy.title, isNot(contains('🖤')));
        expect(progressCopy.title, contains('Uploading to Gallery'));
        expect(progressCopy.title, contains('50%'));
        expect(progressCopy.body, contains('Uploading 2 of 4 photos...'));
        expect(
          progressCopy.summaryText,
          '${profile.name} • ${profile.sanctuaryRole}',
        );

        final genericCopy = AiNotificationHelper.formatGenericNotification(
          context: ctx,
          rawTitle: 'System Maintenance',
          rawBody: 'All servers online.',
        );
        expect(genericCopy.title, startsWith('${profile.shortName}: '));
        expect(genericCopy.title, isNot(contains('🖤')));
        expect(genericCopy.body, contains('All servers online.'));
        expect(
          genericCopy.summaryText,
          '${profile.name} • ${profile.sanctuaryRole}',
        );

        for (final rendered in [
          updateCopy.title,
          updateCopy.body,
          forceCopy.title,
          forceCopy.body,
          wishCopy.title,
          wishCopy.body,
          progressCopy.title,
          progressCopy.body,
          genericCopy.title,
          genericCopy.body,
        ]) {
          expect(rendered, isNot(contains('🌸')));
          expect(rendered, isNot(contains('🍊')));
          expect(rendered, isNot(contains('🦊')));
          expect(rendered, isNot(contains('💜')));
        }
      }
    });

    test(
      'falls back to neutral standard text when AI is disabled in Settings',
      () {
        final disabledCtx = AiNotificationContext(
          enabled: false,
          profile: AiCharacterId.sakura.profile,
        );

        final updateCopy = AiNotificationHelper.formatAppUpdate(
          context: disabledCtx,
          versionName: '1.2.3',
          versionCode: 12,
        );
        expect(updateCopy.title, 'Worship Chat v1.2.3 Available');
        expect(updateCopy.title, isNot(contains('Sakura')));

        final wishCopy = AiNotificationHelper.formatWishReminder(
          context: disabledCtx,
          rawTitle: '👑 Royal Wish Alert (80% Deadline)',
          rawBody: 'Remember to wish!',
        );
        expect(wishCopy.title, '👑 Royal Wish Alert (80% Deadline)');
        expect(wishCopy.body, 'Remember to wish!');

        final progressCopy = AiNotificationHelper.formatProgress(
          context: disabledCtx,
          rawTitle: 'Sending video',
          rawMessage: 'Uploading...',
        );
        expect(progressCopy.title, 'Sending video');
        expect(progressCopy.body, 'Uploading...');
      },
    );
  });

  group('Circular AI notification portrait assets', () {
    test('crops all 4 bundled anime portraits into 192x192 circular PNGs and caches them', () async {
      for (final character in AiCharacterId.values) {
        final file = await AiNotificationHelper.resolveAvatarFile(
          character.profile,
        );
        expect(
          file,
          isNotNull,
          reason: 'Expected circular PNG for ${character.name}',
        );
        expect(file!.existsSync(), isTrue);

        final decoded = img.decodePng(await file.readAsBytes());
        expect(decoded, isNotNull);
        expect(decoded!.width, 192);
        expect(decoded.height, 192);

        // Corner pixel outside the circle must be transparent; center must be opaque.
        expect(decoded.getPixel(0, 0).a, 0);
        expect(decoded.getPixel(96, 96).a, greaterThan(200));

        // Second call returns cached file immediately.
        final cachedAgain = await AiNotificationHelper.resolveAvatarFile(
          character.profile,
        );
        expect(cachedAgain?.path, file.path);
      }
    });
  });

  group('End-to-end common & progress notifications', () {
    Future<void> setAiPrefs({
      required bool enabled,
      required AiCharacterId character,
    }) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        kAiAssistantSettingsPrefKey,
        AiAssistantSettings(enabled: enabled, character: character).toJson(),
      );
    }

    test('showAppUpdateNotification attaches selected AI voice, color, and circular avatar', () async {
      await setAiPrefs(enabled: true, character: AiCharacterId.nami);

      await FirebaseNotificationService.showAppUpdateNotification(
        versionName: '2.0.1',
        versionCode: 20,
        releaseNotes: 'Fast transfers',
      );

      final showCalls = notificationCalls
          .where((c) => c.method == 'show')
          .toList();
      expect(showCalls, hasLength(1));
      final args = Map<String, dynamic>.from(showCalls.single.arguments as Map);
      final platform = Map<String, dynamic>.from(
        args['platformSpecifics'] as Map,
      );

      expect(args['title'].toString(), contains('Nami'));
      expect(args['title'].toString(), contains('2.0.1'));
      expect(args['body'].toString(), contains('Fast transfers'));
      final expectedColor = AiCharacterId.nami.profile.primaryColor;
      expect(platform['largeIcon'], isNotNull);
      expect(File(platform['largeIcon'].toString()).existsSync(), isTrue);
      expect(platform['subText'], 'Nami • Fuck Toy of Queen Pooja');
      expect(platform['colorAlpha'], (expectedColor.a * 255).round());
      expect(platform['colorRed'], (expectedColor.r * 255).round());
      expect(platform['colorGreen'], (expectedColor.g * 255).round());
      expect(platform['colorBlue'], (expectedColor.b * 255).round());
    });

    test(
      'showWishReminderNotification attaches selected AI voice and avatar',
      () async {
        await setAiPrefs(enabled: true, character: AiCharacterId.hinata);

        await FirebaseNotificationService.showWishReminderNotification(
          id: 777,
          title: '👑 Royal Wish Alert (80% Deadline)',
          body: "You haven't wished Queen Pooja! Only 20% left.",
          payload: jsonEncode({'type': 'group', 'groupId': 'g1'}),
        );

        final showCalls = notificationCalls
            .where((c) => c.method == 'show')
            .toList();
        expect(showCalls, hasLength(1));
        final args = Map<String, dynamic>.from(
          showCalls.single.arguments as Map,
        );
        final platform = Map<String, dynamic>.from(
          args['platformSpecifics'] as Map,
        );

        expect(args['title'].toString(), contains('Hinata'));
        expect(args['title'].toString(), contains('(80%)'));
        expect(args['body'].toString(), contains('Queen Pooja'));
        expect(platform['largeIcon'], isNotNull);
        expect(File(platform['largeIcon'].toString()).existsSync(), isTrue);
        expect(
          platform['subText'],
          'Hinata Hyuga • Fuck Toy of Queen Priyanka',
        );
      },
    );

    test('BackgroundTaskService progression bar displays AI character avatar, progress, and voice', () async {
      await setAiPrefs(enabled: true, character: AiCharacterId.makima);

      final taskId = await BackgroundTaskService.instance.startTask(
        title: 'Downloading Gallery ZIP',
        initialMessage: 'Preparing download...',
        maxProgress: 10,
      );

      await BackgroundTaskService.instance.updateProgress(
        taskId,
        title: 'Downloading Gallery ZIP',
        message: 'Downloading 5 of 10 photos...',
        progress: 5,
        maxProgress: 10,
      );

      final fgCalls = notificationCalls
          .where((c) => c.method == 'startForegroundService')
          .toList();
      expect(fgCalls, hasLength(2));

      final updatedArgs = Map<String, dynamic>.from(
        fgCalls.last.arguments as Map,
      );
      final notifData = Map<String, dynamic>.from(
        updatedArgs['notificationData'] as Map,
      );
      final platform = Map<String, dynamic>.from(
        notifData['platformSpecifics'] as Map,
      );

      expect(notifData['title'].toString(), startsWith('Makima: '));
      expect(notifData['title'].toString(), isNot(contains('🖤')));
      expect(notifData['title'].toString(), isNot(contains('🦊')));
      expect(notifData['title'].toString(), contains('50%'));
      expect(
        notifData['body'].toString(),
        contains('Downloading 5 of 10 photos...'),
      );
      expect(platform['showProgress'], isTrue);
      expect(platform['progress'], 5);
      expect(platform['maxProgress'], 10);
      expect(platform['subText'], 'Makima • Fuck Toy of Queen Rashmika');
      expect(platform['largeIcon'], isNotNull);
      expect(File(platform['largeIcon'].toString()).existsSync(), isTrue);

      await BackgroundTaskService.instance.completeTask(
        taskId,
        title: 'Downloading Gallery ZIP',
        message: 'Done',
      );
    });

    test('general FCM notice without sender or group adopts AI companion avatar when enabled', () async {
      await setAiPrefs(enabled: true, character: AiCharacterId.sakura);

      await FirebaseNotificationService.showNotificationFromRemoteMessage(
        const RemoteMessage(
          data: {
            'title': 'Daily Blessing Ready',
            'body': 'Check today’s schedule in Worship Chat.',
          },
        ),
      );

      final showCalls = notificationCalls
          .where((c) => c.method == 'show')
          .toList();
      expect(showCalls, hasLength(1));
      final args = Map<String, dynamic>.from(showCalls.single.arguments as Map);
      final platform = Map<String, dynamic>.from(
        args['platformSpecifics'] as Map,
      );

      expect(args['title'].toString(), contains('Sakura'));
      expect(args['body'].toString(), contains('Check today’s schedule'));
      expect(platform['largeIcon'], isNotNull);
      expect(File(platform['largeIcon'].toString()).existsSync(), isTrue);
    });

    test(
      'common notifications omit AI avatar and persona when AI is disabled',
      () async {
        await setAiPrefs(enabled: false, character: AiCharacterId.makima);

        await FirebaseNotificationService.showAppUpdateNotification(
          versionName: '2.0.2',
          versionCode: 21,
        );

        final showCalls = notificationCalls
            .where((c) => c.method == 'show')
            .toList();
        expect(showCalls, hasLength(1));
        final args = Map<String, dynamic>.from(
          showCalls.single.arguments as Map,
        );
        final platform = Map<String, dynamic>.from(
          args['platformSpecifics'] as Map,
        );

        expect(args['title'].toString(), 'Worship Chat v2.0.2 Available');
        expect(platform['largeIcon'], isNull);
        expect(platform['subText'], isNull);
      },
    );

    test('deduplicates repeated FCM messageId deliveries and cancels system id=0 duplicate', () async {
      await setAiPrefs(enabled: true, character: AiCharacterId.hinata);

      const firstMsg = RemoteMessage(
        messageId: 'fcm-dup-1',
        data: {
          'type': 'chat',
          'senderUid': 'user_alice',
          'name': 'Alice',
          'messageId': 'msg-uuid-100',
          'text': 'Good morning!',
        },
      );

      // Simultaneous duplicate invocation + sequential retry
      await Future.wait([
        FirebaseNotificationService.showNotificationFromRemoteMessage(firstMsg),
        FirebaseNotificationService.showNotificationFromRemoteMessage(firstMsg),
      ]);
      await FirebaseNotificationService.showNotificationFromRemoteMessage(
        firstMsg,
      );

      final showCalls = notificationCalls
          .where((c) => c.method == 'show')
          .toList();
      expect(showCalls, hasLength(1));

      final cancelCalls = notificationCalls
          .where((c) => c.method == 'cancel')
          .toList();
      expect(
        cancelCalls.any((c) {
          final args = Map<String, dynamic>.from(c.arguments as Map);
          return args['id'] == 0 && args['tag'] == 'user_alice';
        }),
        isTrue,
      );

      // Separate message with distinct messageId in same chat still posts cleanly
      await FirebaseNotificationService.showNotificationFromRemoteMessage(
        const RemoteMessage(
          messageId: 'fcm-dup-2',
          data: {
            'type': 'chat',
            'senderUid': 'user_alice',
            'name': 'Alice',
            'messageId': 'msg-uuid-101',
            'text': 'Good morning!',
          },
        ),
      );
      expect(notificationCalls.where((c) => c.method == 'show').length, 2);
    });

    test('deduplicates repeated app_update FCM pushes and cancels system id=0 app_update duplicate', () async {
      await setAiPrefs(enabled: true, character: AiCharacterId.nami);

      const updateMsg = RemoteMessage(
        messageId: 'fcm-upd-12',
        data: {
          'type': 'app_update',
          'versionName': '1.0.11',
          'versionCode': '12',
          'releaseNotes': 'Duplicate notification fix',
        },
      );

      await FirebaseNotificationService.showNotificationFromRemoteMessage(
        updateMsg,
      );
      await FirebaseNotificationService.showNotificationFromRemoteMessage(
        updateMsg,
      );

      final showCalls = notificationCalls
          .where((c) => c.method == 'show')
          .toList();
      expect(showCalls, hasLength(1));

      final cancelCalls = notificationCalls
          .where((c) => c.method == 'cancel')
          .toList();
      expect(
        cancelCalls.any((c) {
          final args = Map<String, dynamic>.from(c.arguments as Map);
          return args['id'] == 0 && args['tag'] == 'app_update';
        }),
        isTrue,
      );
    });
  });
}
