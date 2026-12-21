import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/home_widget_service.dart';
import 'package:worship_chat/common/utils/phone_wallpaper_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/wallpaper_widget_sheet.dart';
import 'package:worship_chat/features/bookmark/utils/bookmark_actions_helper.dart';
import 'package:worship_chat/features/settings/screens/home_widget_settings_screen.dart';
import 'package:worship_chat/features/settings/screens/settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const deviceChannel = MethodChannel('worship_chat/device');
  const eventsChannel = MethodChannel('worship_chat/home_widget_events');

  late Directory tempDir;
  late List<MethodCall> recordedCalls;
  late int mockNativeCurrentIndex;
  late int mockInstalledWidgetCount;
  late int mockBirthdayInstalledCount;
  late bool mockExtractThumbShouldSucceed;
  late bool mockCanPin;
  late bool mockDesktopVisible;
  late bool mockDesktopAlwaysOnTop;
  late Map<String, dynamic>? mockPendingWidgetLaunch;
  late bool mockWallpaperSuccess;
  String? mockWallpaperErrorCode;

  late Map<int, String> mockBindings;
  late Map<String, int> mockSlotIndexes;
  late List<Map<String, dynamic>> mockNativeExtraSlots;
  late Map<String, bool> mockSlotDesktopVisible;
  late Map<String, bool> mockSlotDesktopAlwaysOnTop;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tempDir = Directory.systemTemp.createTempSync('worship_widget_test_');
    HomeWidgetService.debugDirectoryProviderOverride = () async => tempDir;
    recordedCalls = [];
    mockNativeCurrentIndex = 0;
    mockInstalledWidgetCount = 1;
    mockBirthdayInstalledCount = 0;
    mockExtractThumbShouldSucceed = true;
    mockCanPin = true;
    mockDesktopVisible = false;
    mockDesktopAlwaysOnTop = true;
    mockPendingWidgetLaunch = null;
    mockWallpaperSuccess = true;
    mockWallpaperErrorCode = null;
    mockBindings = {};
    mockSlotIndexes = {};
    mockNativeExtraSlots = [];
    mockSlotDesktopVisible = {};
    mockSlotDesktopAlwaysOnTop = {};

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(deviceChannel, (call) async {
      recordedCalls.add(call);
      switch (call.method) {
        case 'updatePhotoWidget':
          final args = call.arguments as Map?;
          if (args != null) {
            if (args['currentIndex'] is num) {
              mockNativeCurrentIndex = (args['currentIndex'] as num).toInt();
            }
            if (args['desktopWidgetVisible'] is bool) {
              mockDesktopVisible = args['desktopWidgetVisible'] as bool;
            }
            if (args['desktopAlwaysOnTop'] is bool) {
              mockDesktopAlwaysOnTop = args['desktopAlwaysOnTop'] as bool;
            }
            final slots = args['slots'];
            if (slots is List && slots.length > 1) {
              for (final raw in slots) {
                if (raw is Map) {
                  final sid = raw['slotId']?.toString();
                  if (sid != null && sid.isNotEmpty) {
                    if (raw['currentIndex'] is num) {
                      mockSlotIndexes[sid] =
                          (raw['currentIndex'] as num).toInt();
                    }
                    if (raw['desktopWidgetVisible'] is bool) {
                      mockSlotDesktopVisible[sid] =
                          raw['desktopWidgetVisible'] as bool;
                    }
                    if (raw['desktopAlwaysOnTop'] is bool) {
                      mockSlotDesktopAlwaysOnTop[sid] =
                          raw['desktopAlwaysOnTop'] as bool;
                    }
                  }
                }
              }
            } else if (slots is List) {
              for (final raw in slots) {
                if (raw is Map) {
                  final sid = raw['slotId']?.toString();
                  if (sid != null && sid.isNotEmpty) {
                    if (raw['desktopWidgetVisible'] is bool) {
                      mockSlotDesktopVisible[sid] =
                          raw['desktopWidgetVisible'] as bool;
                    }
                    if (raw['desktopAlwaysOnTop'] is bool) {
                      mockSlotDesktopAlwaysOnTop[sid] =
                          raw['desktopAlwaysOnTop'] as bool;
                    }
                  }
                }
              }
            }
          }
          return true;
        case 'nextPhotoWidget':
          mockNativeCurrentIndex++;
          return true;
        case 'prevPhotoWidget':
          mockNativeCurrentIndex =
              mockNativeCurrentIndex > 0 ? mockNativeCurrentIndex - 1 : 0;
          return true;
        case 'shufflePhotoWidget':
          return true;
        case 'setDesktopWidgetOptions':
          final args = call.arguments as Map?;
          if (args != null) {
            final sid = args['slotId']?.toString();
            if (args['visible'] is bool) {
              mockDesktopVisible = args['visible'] as bool;
              if (sid != null && sid.isNotEmpty) {
                mockSlotDesktopVisible[sid] = args['visible'] as bool;
              }
            }
            if (args['alwaysOnTop'] is bool) {
              mockDesktopAlwaysOnTop = args['alwaysOnTop'] as bool;
              if (sid != null && sid.isNotEmpty) {
                mockSlotDesktopAlwaysOnTop[sid] = args['alwaysOnTop'] as bool;
              }
            }
          }
          return true;
        case 'hasPendingWidgetLaunch':
          return mockPendingWidgetLaunch != null;
        case 'consumePendingWidgetLaunch':
          final payload = mockPendingWidgetLaunch;
          mockPendingWidgetLaunch = null;
          return payload;
        case 'requestPinPhotoWidget':
          final args = call.arguments as Map?;
          final sid = args?['slotId']?.toString();
          mockDesktopVisible = true;
          if (sid != null && sid.isNotEmpty) {
            mockSlotDesktopVisible[sid] = true;
          }
          return mockCanPin;
        case 'requestPinBirthdayWidget':
          final args = call.arguments as Map?;
          final sid = args?['slotId']?.toString();
          mockBirthdayInstalledCount = 1;
          mockDesktopVisible = true;
          if (sid != null && sid.isNotEmpty) {
            mockSlotDesktopVisible[sid] = true;
          }
          return mockCanPin;
        case 'extractVideoThumbnail':
          if (!mockExtractThumbShouldSucceed) return null;
          final args = call.arguments as Map?;
          final outputPath = args?['outputPath']?.toString();
          if (outputPath == null || outputPath.isEmpty) return null;
          final thumbFile = File(outputPath);
          thumbFile.parent.createSync(recursive: true);
          thumbFile.writeAsBytesSync(const [
            0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
            0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
            0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
            0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
            0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
            0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
            0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
            0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
            0x42, 0x60, 0x82,
          ]);
          return thumbFile.path;
        case 'getPhotoWidgetInfo':
          final isDesk = AppCapabilities.current.isDesktop;
          return <String, dynamic>{
            'installedCount': isDesk
                ? (mockSlotDesktopVisible.isNotEmpty
                    ? mockSlotDesktopVisible.values.where((v) => v).length
                    : (mockDesktopVisible ? 1 : 0))
                : mockInstalledWidgetCount,
            'birthdayInstalledCount': isDesk ? 0 : mockBirthdayInstalledCount,
            'birthdayCanPin': mockCanPin,
            'canPin': mockCanPin,
            'currentIndex': mockNativeCurrentIndex,
            'desktopSupported': isDesk,
            'desktopVisible': mockDesktopVisible,
            'desktopAlwaysOnTop': mockDesktopAlwaysOnTop,
            if (mockBindings.isNotEmpty)
              'bindings': {
                for (final e in mockBindings.entries) '${e.key}': e.value,
              },
            if (mockSlotIndexes.isNotEmpty) 'slotIndexes': mockSlotIndexes,
            if (mockSlotDesktopVisible.isNotEmpty)
              'slotDesktopVisible': mockSlotDesktopVisible,
            if (mockSlotDesktopAlwaysOnTop.isNotEmpty)
              'slotDesktopAlwaysOnTop': mockSlotDesktopAlwaysOnTop,
            if (mockNativeExtraSlots.isNotEmpty)
              'nativeExtraSlots': mockNativeExtraSlots,
          };
        case 'setWallpaper':
        case 'setDesktopWallpaper':
          if (mockWallpaperErrorCode != null) {
            throw PlatformException(
              code: mockWallpaperErrorCode!,
              message: 'Simulated wallpaper failure',
            );
          }
          return mockWallpaperSuccess;
        case 'revealInFileManager':
          return true;
        default:
          return null;
      }
    });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(deviceChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(eventsChannel, null);
    await HomeWidgetService.instance.disposeRuntime();
    HomeWidgetService.debugDirectoryProviderOverride = null;
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
    HomeWidgetService.instance.configNotifier.value = const HomeWidgetConfig();
    AppCapabilities.debugOverride = null;
  });

  File createSampleImageFile(String name) {
    final file = File('${tempDir.path}/$name');
    // Valid 1x1 transparent PNG so Image.file decodes cleanly in widget tests.
    file.writeAsBytesSync(const [
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
      0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
      0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
      0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
      0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
      0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
      0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
      0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
      0x42, 0x60, 0x82,
    ]);
    return file;
  }

  group('HomeWidgetConfig Unit Tests', () {
    test('copyWith wraps currentIndex cleanly within playlist bounds', () {
      const photos = [
        HomeWidgetPhoto(id: '1', localPath: '/tmp/a.jpg', title: 'One'),
        HomeWidgetPhoto(id: '2', localPath: '/tmp/b.jpg', title: 'Two'),
      ];
      const base = HomeWidgetConfig(photos: photos, currentIndex: 0);

      expect(base.copyWith(currentIndex: 2).currentIndex, 0);
      expect(base.copyWith(currentIndex: -1).currentIndex, 1);
      expect(base.copyWith(photos: const []).currentIndex, 0);
    });

    test('JSON roundtrip preserves fields and handles invalid payloads', () {
      const config = HomeWidgetConfig(
        photos: [
          HomeWidgetPhoto(
            id: 'p1',
            localPath: '/data/p1.jpg',
            sourceUrl: 'https://example.com/p1.jpg',
            title: 'Grace',
            subtitle: 'Collection',
          ),
        ],
        currentIndex: 0,
        showTitle: false,
        intervalMinutes: 360,
        sourceLabel: 'Royal Favorites',
      );

      final parsed = HomeWidgetConfig.fromJsonString(config.toJsonString());
      expect(parsed.photos.length, 1);
      expect(parsed.photos.first.id, 'p1');
      expect(parsed.photos.first.title, 'Grace');
      expect(parsed.showTitle, isFalse);
      expect(parsed.intervalMinutes, 360);
      expect(parsed.sourceLabel, 'Royal Favorites');

      final fallback = HomeWidgetConfig.fromJsonString('{broken json');
      expect(fallback.photos, isEmpty);
      expect(fallback.intervalMinutes, 60);
      expect(fallback.showTitle, isTrue);
    });
  });

  group('HomeWidgetService Unit Tests', () {
    test('pinSinglePhoto materializes offline file, deduplicates, and updates Android widget', () async {
      final sample1 = createSampleImageFile('first.jpg');
      final sample2 = createSampleImageFile('second.png');

      final service = HomeWidgetService(
        directoryProviderOverride: () async => tempDir,
        isAndroidOverride: true,
      );

      final ok1 = await service.pinSinglePhoto(
        HomeWidgetPhotoInput(
          id: 'photo_1',
          localPath: sample1.path,
          title: 'Morning Praise',
          subtitle: 'Gallery',
        ),
      );
      expect(ok1, isTrue);

      final ok2 = await service.pinSinglePhoto(
        HomeWidgetPhotoInput(
          id: 'photo_2',
          localPath: sample2.path,
          title: 'Evening Glory',
          subtitle: 'Collection',
        ),
      );
      expect(ok2, isTrue);

      // Re-pinning photo_1 moves it to index 0 without duplicating
      final repin = await service.pinSinglePhoto(
        HomeWidgetPhotoInput(
          id: 'photo_1',
          localPath: sample1.path,
          title: 'Morning Praise',
          subtitle: 'Gallery',
        ),
      );
      expect(repin, isTrue);

      final config = await service.loadConfig();
      expect(config.photos.length, 2);
      expect(config.photos.first.id, 'photo_1');
      expect(File(config.photos.first.localPath).existsSync(), isTrue);

      final updateCalls =
          recordedCalls.where((c) => c.method == 'updatePhotoWidget').toList();
      expect(updateCalls.length, 3);
      final latestArgs = Map<String, dynamic>.from(updateCalls.last.arguments);
      expect((latestArgs['photos'] as List).length, 2);
      expect(latestArgs['currentIndex'], 0);
    });

    test('syncPlaylist caps at 24 photos, prunes removed cache files, and rotates index', () async {
      final service = HomeWidgetService(
        directoryProviderOverride: () async => tempDir,
        isAndroidOverride: true,
      );

      final firstPhoto = createSampleImageFile('keep_old.jpg');
      await service.pinSinglePhoto(
        HomeWidgetPhotoInput(id: 'old_one', localPath: firstPhoto.path),
      );
      final oldCachedPath = (await service.loadConfig()).photos.first.localPath;
      expect(File(oldCachedPath).existsSync(), isTrue);

      final inputs = List.generate(30, (i) {
        final f = createSampleImageFile('batch_$i.jpg');
        return HomeWidgetPhotoInput(
          id: 'item_$i',
          localPath: f.path,
          title: 'Title $i',
        );
      });

      final syncedCount = await service.syncPlaylist(
        items: inputs,
        sourceLabel: 'Sunday Worship',
      );
      expect(syncedCount, HomeWidgetService.maxPlaylistLength);
      expect(File(oldCachedPath).existsSync(), isFalse);

      var loaded = await service.loadConfig();
      expect(loaded.sourceLabel, 'Sunday Worship');
      expect(loaded.photos.length, 24);
      expect(loaded.currentIndex, 0);

      await service.nextPhoto();
      loaded = await service.loadConfig();
      expect(loaded.currentIndex, 1);

      await service.updatePreferences(showTitle: false, intervalMinutes: 30);
      loaded = await service.loadConfig();
      expect(loaded.showTitle, isFalse);
      expect(loaded.intervalMinutes, 30);

      await service.removePhoto('item_0');
      loaded = await service.loadConfig();
      expect(loaded.photos.length, 23);

      await service.clearAll();
      loaded = await service.loadConfig();
      expect(loaded.photos, isEmpty);
    });

    test('loadConfig reconciles native index and requestPinWidget forwards platform check', () async {
      final f1 = createSampleImageFile('s1.jpg');
      final f2 = createSampleImageFile('s2.jpg');

      final service = HomeWidgetService(
        directoryProviderOverride: () async => tempDir,
        isAndroidOverride: true,
      );
      await service.syncPlaylist(
        items: [
          HomeWidgetPhotoInput(id: 'a', localPath: f1.path),
          HomeWidgetPhotoInput(id: 'b', localPath: f2.path),
        ],
        sourceLabel: 'Test',
      );

      mockNativeCurrentIndex = 1;
      final loaded = await service.loadConfig();
      expect(loaded.currentIndex, 1);

      expect(await service.requestPinWidget(), isTrue);

      final unsupportedService = HomeWidgetService(
        directoryProviderOverride: () async => tempDir,
        isAndroidOverride: false,
      );
      expect(await unsupportedService.requestPinWidget(), isFalse);
    });

    test('previousPhoto wraps backwards and shuffleNextPhoto selects a different photo', () async {
      final f1 = createSampleImageFile('prev1.jpg');
      final f2 = createSampleImageFile('prev2.jpg');
      final f3 = createSampleImageFile('prev3.jpg');
      final service = HomeWidgetService(
        directoryProviderOverride: () async => tempDir,
        isAndroidOverride: true,
      );

      await service.syncPlaylist(
        items: [
          HomeWidgetPhotoInput(id: 'a', localPath: f1.path, groupId: 'g1', groupName: 'Aura'),
          HomeWidgetPhotoInput(id: 'b', localPath: f2.path, groupId: 'g2', groupName: 'Queen'),
          HomeWidgetPhotoInput(id: 'c', localPath: f3.path, groupId: 'g3', groupName: 'Supreme'),
        ],
        sourceLabel: 'Group',
      );
      expect(service.currentConfig.currentIndex, 0);
      expect(service.currentConfig.photos.first.groupId, 'g1');

      await service.previousPhoto();
      expect(service.currentConfig.currentIndex, 2);

      await service.shuffleNextPhoto(randomSeed: 7);
      expect(service.currentConfig.currentIndex, isNot(2));

      await service.updatePreferences(shuffleOrder: true);
      expect(service.currentConfig.shuffleOrder, isTrue);
    });

    test('desktop service manages floating frame visibility, alwaysOnTop, and cloud sync', () async {
      final f1 = createSampleImageFile('cloud1.jpg');
      final f2 = createSampleImageFile('cloud2.jpg');
      var downloads = 0;
      Map<String, dynamic>? pushedCloud;

      final service = HomeWidgetService(
        directoryProviderOverride: () async => tempDir,
        isDesktopOverride: true,
        mediaResolverOverride: (url) async {
          downloads++;
          return url.contains('p1') ? f1.path : f2.path;
        },
        cloudWriterOverride: (data) async {
          pushedCloud = data;
        },
      );

      final count = await service.syncPlaylist(
        items: [
          HomeWidgetPhotoInput(
            id: 'p1',
            imageUrl: 'https://example.com/p1.jpg',
            title: 'Goddess 1',
            groupId: 'grp_1',
            groupName: 'Goddess',
          ),
        ],
        sourceLabel: 'Bookmarks',
      );
      expect(count, 1);
      expect(pushedCloud?['sourceLabel'], 'Bookmarks');
      expect((pushedCloud?['photos'] as List).length, 1);
      expect(downloads, 1);

      expect(await service.requestPinWidget(), isTrue);
      expect(service.currentConfig.desktopWidgetVisible, isTrue);

      await service.setDesktopWidgetOptions(
        visible: true,
        alwaysOnTop: false,
      );
      expect(service.currentConfig.desktopAlwaysOnTop, isFalse);
      expect(mockDesktopAlwaysOnTop, isFalse);

      // Apply newer remote cloud payload containing p1 (already cached) + p2.
      final appliedNewer = await service.applyCloudPayload({
        'photos': [
          {
            'id': 'p1',
            'url': 'https://example.com/p1.jpg',
            'title': 'Goddess 1',
            'subtitle': 'Synced',
            'groupId': 'grp_1',
            'groupName': 'Goddess',
          },
          {
            'id': 'p2',
            'url': 'https://example.com/p2.jpg',
            'title': 'Goddess 2',
            'subtitle': 'Synced',
            'groupId': 'grp_2',
            'groupName': 'Queen',
          },
        ],
        'currentIndex': 1,
        'showTitle': false,
        'intervalMinutes': 30,
        'shuffleOrder': true,
        'sourceLabel': 'Cloud Album',
        'updatedAtMs': DateTime.now().millisecondsSinceEpoch + 50000,
      });
      expect(appliedNewer, isTrue);
      // p1 should be reused without re-downloading; only p2 downloads.
      expect(downloads, 2);
      expect(service.currentConfig.photos.length, 2);
      expect(service.currentConfig.currentIndex, 1);
      expect(service.currentConfig.shuffleOrder, isTrue);
      // Machine-local alwaysOnTop remains false across cloud apply!
      expect(service.currentConfig.desktopAlwaysOnTop, isFalse);

      // Older cloud timestamps are ignored cleanly.
      final skippedStale = await service.applyCloudPayload({
        'photos': const [],
        'updatedAtMs': 100,
      });
      expect(skippedStale, isFalse);
      await service.disposeRuntime();
    });

    test('native event channel dispatches desktop widget controls, toggle_pin, and open_gallery', () async {
      final f1 = createSampleImageFile('ev1.jpg');
      final f2 = createSampleImageFile('ev2.jpg');
      HomeWidgetGalleryTarget? openedTarget;
      const testEventsChannel = MethodChannel('worship_chat/home_widget_events_unit');

      final service = HomeWidgetService(
        eventsChannelOverride: testEventsChannel,
        directoryProviderOverride: () async => tempDir,
        isDesktopOverride: true,
      );
      await service.syncPlaylist(
        items: [
          HomeWidgetPhotoInput(
            id: 'e1',
            localPath: f1.path,
            title: 'First',
            groupId: 'grp_e1',
            groupName: 'Mystique',
          ),
          HomeWidgetPhotoInput(
            id: 'e2',
            localPath: f2.path,
            title: 'Second',
            groupId: 'grp_e2',
            groupName: 'Queen',
          ),
        ],
        sourceLabel: 'Album',
      );
      await service.initialize(
        onOpenGallery: (target) {
          openedTarget = target;
        },
      );

      final codec = const StandardMethodCodec();
      Future<void> sendNativeEvent(String method, Map<String, dynamic> args) async {
        final data = codec.encodeMethodCall(MethodCall(method, args));
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
          testEventsChannel.name,
          data,
          (_) {},
        );
      }

      await sendNativeEvent('onDesktopWidgetAction', {'action': 'next'});
      expect(service.currentConfig.currentIndex, 1);

      await sendNativeEvent('onDesktopWidgetAction', {'action': 'prev'});
      expect(service.currentConfig.currentIndex, 0);

      await sendNativeEvent('onDesktopWidgetAction', {'action': 'shuffle'});
      expect(service.currentConfig.currentIndex, 1);

      await sendNativeEvent('onDesktopWidgetAction', {
        'action': 'toggle_pin',
        'alwaysOnTop': false,
      });
      expect(service.currentConfig.desktopAlwaysOnTop, isFalse);

      await sendNativeEvent('onDesktopWidgetAction', {'action': 'closed'});
      expect(service.currentConfig.desktopWidgetVisible, isFalse);

      await sendNativeEvent('onDesktopWidgetAction', {'action': 'show'});
      expect(service.currentConfig.desktopWidgetVisible, isTrue);

      await sendNativeEvent('onDesktopWidgetAction', {
        'action': 'open_gallery',
        'photoId': 'e2',
        'groupId': 'grp_e2',
        'groupName': 'Queen',
        'title': 'Second',
      });
      expect(openedTarget?.groupId, 'grp_e2');
      expect(openedTarget?.groupName, 'Queen');

      mockPendingWidgetLaunch = {
        'action': 'open_gallery',
        'photoId': 'e1',
        'groupId': 'grp_e1',
        'groupName': 'Mystique',
        'title': 'First',
      };
      final pending = await service.consumePendingLaunchTarget();
      expect(pending?.groupId, 'grp_e1');
      expect(
        await service.consumePendingLaunchTarget(),
        isNull,
      );
      await service.disposeRuntime();
    });

    test('multi-slot widgets keep separate bookmarks, preserve cached files across slots, and sync independently via cloud & events', () async {
      final bm1 = createSampleImageFile('bookmark_1.jpg');
      final bm2 = createSampleImageFile('bookmark_2.png');
      final bm3 = createSampleImageFile('bookmark_3.jpg');
      Map<String, dynamic>? cloudPayload;

      final service = HomeWidgetService(
        directoryProviderOverride: () async => tempDir,
        eventsChannelOverride: const MethodChannel('worship_chat/multi_widget_ev'),
        isAndroidOverride: true,
        cloudWriterOverride: (payload) async {
          cloudPayload = payload;
        },
      );

      // Pin first bookmark to default Widget 1
      await service.pinSinglePhoto(
        HomeWidgetPhotoInput(
          id: 'bm_1',
          localPath: bm1.path,
          imageUrl: 'https://cdn.example.com/bm1.jpg',
          title: 'Queen Aura',
          groupId: 'g1',
        ),
        slotId: HomeWidgetConfig.defaultSlotId,
        exclusive: true,
      );

      // Pin second bookmark into a brand new independent Widget 2
      await service.pinSinglePhoto(
        HomeWidgetPhotoInput(
          id: 'bm_2',
          localPath: bm2.path,
          imageUrl: 'https://cdn.example.com/bm2.png',
          title: 'Sacred Lotus',
          groupId: 'g2',
        ),
        createNewSlot: true,
        newSlotName: 'Bookmark Two',
        exclusive: true,
      );

      var cfg = await service.loadConfig();
      expect(cfg.effectiveSlots.length, 2);
      final slot1 = cfg.effectiveSlots[0];
      final slot2 = cfg.effectiveSlots[1];
      expect(slot1.photos.map((p) => p.id), ['bm_1']);
      expect(slot2.name, 'Bookmark Two');
      expect(slot2.photos.map((p) => p.id), ['bm_2']);
      expect(File(slot1.photos.first.localPath).existsSync(), isTrue);
      expect(File(slot2.photos.first.localPath).existsSync(), isTrue);

      // Adding/syncing bm_3 into Widget 2 must NOT disturb Widget 1 or delete bm_1's file!
      await service.syncPlaylist(
        slotId: slot2.slotId,
        sourceLabel: 'Second Collection',
        items: [
          HomeWidgetPhotoInput(
            id: 'bm_2',
            localPath: bm2.path,
            imageUrl: 'https://cdn.example.com/bm2.png',
            title: 'Sacred Lotus',
          ),
          HomeWidgetPhotoInput(
            id: 'bm_3',
            localPath: bm3.path,
            imageUrl: 'https://cdn.example.com/bm3.jpg',
            title: 'Golden Crown',
          ),
        ],
      );

      await service.nextPhoto(slotId: slot2.slotId);
      cfg = service.currentConfig;
      expect(cfg.slotById(slot1.slotId).currentIndex, 0);
      expect(cfg.slotById(slot1.slotId).photos.first.id, 'bm_1');
      expect(cfg.slotById(slot2.slotId).currentIndex, 1);
      expect(cfg.slotById(slot2.slotId).photos[1].id, 'bm_3');
      expect(File(slot1.photos.first.localPath).existsSync(), isTrue);

      // Cloud payload contains both independent slots.
      expect((cloudPayload?['slots'] as List).length, 2);

      // Native event for slot 2 only advances slot 2.
      HomeWidgetGalleryTarget? openTarget;
      await service.initialize(onOpenGallery: (t) => openTarget = t);
      const codec = StandardMethodCodec();
      final prevCall = codec.encodeMethodCall(
        MethodCall('onPhotoWidgetTapped', {
          'action': 'prev',
          'slotId': slot2.slotId,
        }),
      );
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        'worship_chat/multi_widget_ev',
        prevCall,
        (_) {},
      );
      expect(service.currentConfig.slotById(slot2.slotId).currentIndex, 0);
      expect(service.currentConfig.slotById(slot1.slotId).photos.first.id, 'bm_1');

      // Native extra launcher slot adoption
      mockBindings = {101: slot1.slotId, 102: 'slot_102'};
      mockNativeExtraSlots = [
        {'slotId': 'slot_102', 'name': 'Widget 3'},
      ];
      cfg = await service.loadConfig();
      expect(cfg.effectiveSlots.any((s) => s.slotId == 'slot_102'), isTrue);
      expect(cfg.appWidgetIdsForSlot('slot_102'), [102]);

      // Tapping empty widget opens settings targeted to that slot
      final settingsCall = codec.encodeMethodCall(
        const MethodCall('onPhotoWidgetTapped', {
          'action': 'open_settings',
          'slotId': 'slot_102',
          'openSettings': true,
        }),
      );
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        'worship_chat/multi_widget_ev',
        settingsCall,
        (_) {},
      );
      expect(openTarget?.openSettings, isTrue);
      expect(openTarget?.slotId, 'slot_102');

      // Deleting Widget 2 keeps Widget 1 intact
      await service.deleteWidgetSlot(slot2.slotId);
      expect(
        service.currentConfig.effectiveSlots.any((s) => s.slotId == slot2.slotId),
        isFalse,
      );
      expect(File(slot1.photos.first.localPath).existsSync(), isTrue);

      await service.disposeRuntime();
    });
  });

  group('PhoneWallpaperService Unit Tests', () {
    test('returns unsupported message when not on Android', () async {
      final service = PhoneWallpaperService(isAndroidOverride: false);
      final result = await service.applyWallpaper(
        localPath: '/tmp/any.jpg',
        target: WallpaperTarget.home,
      );
      expect(result.success, isFalse);
      expect(result.message, contains('Android'));
    });

    test('resolves local and cached remote files and sends target key cleanly', () async {
      final local = createSampleImageFile('wall.jpg');
      final remoteCached = createSampleImageFile('remote_cached.jpg');

      final service = PhoneWallpaperService(
        isAndroidOverride: true,
        resolverOverride: (_) async => remoteCached.path,
      );

      final localResult = await service.applyWallpaper(
        localPath: local.path,
        target: WallpaperTarget.lock,
      );
      expect(localResult.success, isTrue);
      expect(localResult.message, contains('Lock Screen'));

      final remoteResult = await service.applyWallpaper(
        imageUrl: 'https://cdn.example.com/photo.jpg',
        target: WallpaperTarget.both,
      );
      expect(remoteResult.success, isTrue);

      final calls =
          recordedCalls.where((c) => c.method == 'setWallpaper').toList();
      expect(calls.length, 2);
      expect(calls[0].arguments, {
        'path': local.path,
        'target': 'lock',
      });
      expect(calls[1].arguments, {
        'path': remoteCached.path,
        'target': 'both',
      });
    });

    test('handles missing file and native PlatformException gracefully', () async {
      final local = createSampleImageFile('wall_err.jpg');
      final service = PhoneWallpaperService(isAndroidOverride: true);

      final missingResult = await service.applyWallpaper(
        localPath: '${tempDir.path}/does_not_exist.jpg',
        target: WallpaperTarget.home,
      );
      expect(missingResult.success, isFalse);

      mockWallpaperErrorCode = 'WALLPAPER_ERROR';
      final errorResult = await service.applyWallpaper(
        localPath: local.path,
        target: WallpaperTarget.home,
      );
      expect(errorResult.success, isFalse);
      expect(errorResult.message, contains('Simulated wallpaper failure'));
    });
    test('PhoneWallpaperService applies desktop wallpaper on macOS/Windows and reveals local files', () async {
      final local = createSampleImageFile('desktop_wall.png');

      final desktopService = PhoneWallpaperService(
        isAndroidOverride: false,
        isDesktopOverride: true,
        tempDirOverride: () async => tempDir,
      );

      final result = await desktopService.applyDesktopWallpaper(
        localPath: local.path,
        style: DesktopWallpaperStyle.fit,
      );
      expect(result.success, isTrue);
      expect(result.message, contains('Fit to Screen'));

      final unsupportedService = PhoneWallpaperService(
        isAndroidOverride: false,
        isDesktopOverride: false,
      );
      final unsupported = await unsupportedService.applyDesktopWallpaper(
        localPath: local.path,
      );
      expect(unsupported.success, isFalse);

      expect(await desktopService.revealInFileManager(local.path), isTrue);
      expect(
        await desktopService.revealInFileManager('${tempDir.path}/missing.png'),
        isFalse,
      );
    });
  });

  group('Wallpaper & Widget UI Tests', () {
    testWidgets('WallpaperAndWidgetSheet renders actions and toggles crop switch', (tester) async {
      final sample = createSampleImageFile('ui_preview.jpg');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WallpaperAndWidgetSheet(
              photoId: 'ui_1',
              localPath: sample.path,
              title: 'Royal Queen',
              subtitle: 'Gallery',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Wallpaper & Home Widget'), findsOneWidget);
      expect(find.text('Royal Queen'), findsOneWidget);
      expect(find.text('Crop to Screen Before Applying'), findsOneWidget);
      expect(find.text('Home Screen Wallpaper'), findsOneWidget);
      expect(find.text('Lock Screen Wallpaper'), findsOneWidget);
      expect(find.text('Both Home & Lock Screens'), findsOneWidget);
      expect(find.text('Pin Photo to Home Widget'), findsOneWidget);
      expect(find.text('Widget Settings & Collection Sync'), findsOneWidget);

      final cropSwitch = tester.widget<Switch>(find.byType(Switch));
      expect(cropSwitch.value, isFalse);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      final updatedSwitch = tester.widget<Switch>(find.byType(Switch));
      expect(updatedSwitch.value, isTrue);
    });

    testWidgets('HomeWidgetSettingsScreen displays 3-tab Studio and updates independent Look, Timing & Behavior', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: HomeWidgetSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Home Screen Widget'), findsOneWidget);
      expect(find.text('No Photos Selected'), findsOneWidget);
      expect(find.text('Content'), findsOneWidget);
      expect(find.text('Look & Feel'), findsOneWidget);
      expect(find.text('Behavior'), findsOneWidget);
      expect(find.text('Add Photo Widget to Home Screen'), findsOneWidget);
      expect(find.text('Add Photo from Device'), findsOneWidget);
      expect(find.text('Add Photo from Galleries'), findsOneWidget);
      expect(find.text('Add a Bookmark'), findsOneWidget);
      expect(find.text('Add a Whole Single Gallery'), findsOneWidget);
      expect(find.text('Add Whole Multiple Galleries'), findsOneWidget);

      // Switch to Look & Feel tab
      await tester.ensureVisible(find.text('Look & Feel'));
      await tester.tap(find.text('Look & Feel'));
      await tester.pumpAndSettle();

      expect(find.text('Show Photo Caption'), findsOneWidget);
      expect(find.text('Show Item Counter'), findsOneWidget);
      expect(find.text('Show Prev / Shuffle / Next Buttons'), findsOneWidget);

      await tester.ensureVisible(find.text('Glass'));
      await tester.tap(find.text('Glass'));
      await tester.pumpAndSettle();
      expect(
        HomeWidgetService.instance.configNotifier.value.activeSlot.themePreset,
        HomeWidgetThemePreset.glass,
      );

      await tester.ensureVisible(find.text('Fit Full Image'));
      await tester.tap(find.text('Fit Full Image'));
      await tester.pumpAndSettle();
      expect(
        HomeWidgetService.instance.configNotifier.value.activeSlot.fitMode,
        HomeWidgetFitMode.contain,
      );

      await tester.ensureVisible(find.text('Show Photo Caption'));
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(HomeWidgetService.instance.configNotifier.value.showTitle, isFalse);

      // Switch to Behavior tab
      await tester.ensureVisible(find.text('Behavior'));
      await tester.tap(find.text('Behavior'));
      await tester.pumpAndSettle();

      expect(find.text('Every 30m'), findsOneWidget);
      expect(find.text('Shuffle Rotation Order'), findsOneWidget);
      expect(find.text('Sync This Widget Across Devices'), findsOneWidget);

      await tester.ensureVisible(find.text('Every 30m'));
      await tester.tap(find.text('Every 30m'));
      await tester.pumpAndSettle();
      expect(HomeWidgetService.instance.configNotifier.value.intervalMinutes, 30);

      await tester.ensureVisible(find.text('Shuffle Rotation Order'));
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(
        HomeWidgetService.instance.configNotifier.value.shuffleOrder,
        isTrue,
      );

      await tester.ensureVisible(find.text('Next Slide'));
      await tester.tap(find.text('Next Slide'));
      await tester.pumpAndSettle();
      expect(
        HomeWidgetService.instance.configNotifier.value.activeSlot.tapAction,
        HomeWidgetTapAction.nextItem,
      );
    });

    testWidgets('SettingsScreen lists Home Screen Widget and navigates to HomeWidgetSettingsScreen', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Home Screen Widget'), findsOneWidget);
      expect(
        find.text('Photo widget playlist, desktop frame & cloud sync'),
        findsOneWidget,
      );

      await tester.tap(find.text('Home Screen Widget'));
      await tester.pumpAndSettle();

      expect(find.byType(HomeWidgetSettingsScreen), findsOneWidget);
      expect(find.text('Content'), findsOneWidget);
      expect(find.text('Look & Feel'), findsOneWidget);
      expect(find.text('Behavior'), findsOneWidget);
    });

    testWidgets('HomeWidgetSettingsScreen shows Desktop Frame controls and Prev/Shuffle/Next on macOS/Windows', (tester) async {
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.macOS,
        isTablet: false,
      );
      addTearDown(() => AppCapabilities.debugOverride = null);

      final f1 = createSampleImageFile('desk_p1.jpg');
      final f2 = createSampleImageFile('desk_p2.jpg');
      await HomeWidgetService.instance.syncPlaylist(
        items: [
          HomeWidgetPhotoInput(
            id: 'd1',
            localPath: f1.path,
            title: 'Desk One',
            groupId: 'gd1',
          ),
          HomeWidgetPhotoInput(
            id: 'd2',
            localPath: f2.path,
            title: 'Desk Two',
            groupId: 'gd2',
          ),
        ],
        sourceLabel: 'Desktop Playlist',
      );

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: HomeWidgetSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Show Floating Desktop Frame'), findsAtLeastNWidgets(1));
      expect(find.text('Keep Above Other Windows'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pumpAndSettle();
      expect(HomeWidgetService.instance.configNotifier.value.currentIndex, 1);

      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      expect(HomeWidgetService.instance.configNotifier.value.currentIndex, 0);

      await tester.tap(find.byIcon(Icons.shuffle_rounded));
      await tester.pumpAndSettle();
      expect(HomeWidgetService.instance.configNotifier.value.currentIndex, 1);

      await tester.tap(find.text('Behavior'));
      await tester.pumpAndSettle();
      expect(find.text('Sync Across Devices Now'), findsOneWidget);

      await HomeWidgetService.instance.disposeRuntime();
    });

    testWidgets('WallpaperAndWidgetSheet shows desktop wallpaper, Desktop Widget & Reveal options on macOS/Windows', (tester) async {
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.macOS,
        isTablet: false,
      );
      addTearDown(() => AppCapabilities.debugOverride = null);

      final sample = createSampleImageFile('mac_wall.jpg');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WallpaperAndWidgetSheet(
              photoId: 'mac_1',
              localPath: sample.path,
              title: 'Desktop Portrait',
              groupId: 'grp_mac',
              groupName: 'Aura',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Wallpaper & Desktop Widget'), findsOneWidget);
      expect(find.text('SET AS DESKTOP WALLPAPER'), findsOneWidget);
      expect(find.text('DESKTOP PHOTO WIDGET'), findsOneWidget);
      expect(find.text('Pin Photo to Desktop Widget'), findsOneWidget);
      expect(find.text('Pin as New Separate Widget'), findsOneWidget);
      expect(find.text('Desktop Widget Settings & Sync'), findsOneWidget);
      expect(find.text('Fill Screen (Recommended)'), findsOneWidget);
      expect(find.text('Fit to Screen'), findsOneWidget);
      expect(find.text('Reveal in Finder'), findsOneWidget);
      expect(find.text('Pin Photo to Home Widget'), findsNothing);
      expect(find.text('Crop to Screen Before Applying'), findsNothing);
    });

    testWidgets('HomeWidgetSettingsScreen can add a 2nd independent widget and switch between bookmarks', (tester) async {
      final f1 = createSampleImageFile('ui_bm_1.jpg');
      final f2 = createSampleImageFile('ui_bm_2.jpg');

      await HomeWidgetService.instance.pinSinglePhoto(
        HomeWidgetPhotoInput(
          id: 'b1',
          localPath: f1.path,
          title: 'First Bookmark',
        ),
        exclusive: true,
      );

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: HomeWidgetSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('YOUR WIDGETS (1)'), findsOneWidget);
      expect(find.text('Widget 1'), findsOneWidget);
      expect(find.text('First Bookmark'), findsOneWidget);

      await tester.tap(find.text('New Widget'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create Photo Widget'));
      await tester.pumpAndSettle();

      expect(find.text('YOUR WIDGETS (2)'), findsOneWidget);
      expect(find.text('Photo Widget 2'), findsOneWidget);
      expect(find.text('No Photos Selected'), findsOneWidget);

      final slot2Id = HomeWidgetService.instance.currentConfig.activeSlot.slotId;
      await HomeWidgetService.instance.pinSinglePhoto(
        HomeWidgetPhotoInput(
          id: 'b2',
          localPath: f2.path,
          title: 'Second Bookmark',
        ),
        slotId: slot2Id,
        exclusive: true,
      );
      await tester.pumpAndSettle();

      expect(find.text('Second Bookmark'), findsOneWidget);
      expect(find.text('First Bookmark'), findsNothing);

      // Switching back to Widget 1 shows First Bookmark again
      await tester.tap(find.text('Widget 1'));
      await tester.pumpAndSettle();
      expect(find.text('First Bookmark'), findsOneWidget);
      expect(find.text('Second Bookmark'), findsNothing);

      await HomeWidgetService.instance.disposeRuntime();
    });

    testWidgets('WallpaperAndWidgetSheet lets user pin a second bookmark as a new separate widget', (tester) async {
      final f1 = createSampleImageFile('sheet_bm_1.jpg');
      final f2 = createSampleImageFile('sheet_bm_2.jpg');

      await HomeWidgetService.instance.pinSinglePhoto(
        HomeWidgetPhotoInput(
          id: 'sb1',
          localPath: f1.path,
          title: 'Bookmark Alpha',
        ),
        exclusive: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WallpaperAndWidgetSheet(
              photoId: 'sb2',
              localPath: f2.path,
              title: 'Bookmark Beta',
              subtitle: 'Bookmarks',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pin as New Separate Widget'), findsOneWidget);

      await tester.ensureVisible(find.text('Pin as New Separate Widget'));
      await tester.tap(find.text('Pin as New Separate Widget'));
      await tester.pumpAndSettle();

      final cfg = HomeWidgetService.instance.currentConfig;
      expect(cfg.effectiveSlots.length, 2);
      expect(cfg.effectiveSlots[0].photos.single.id, 'sb1');
      expect(cfg.effectiveSlots[1].photos.single.id, 'sb2');
    });

    test('Video widget helpers identify videos, generate Cloudinary posters, and append individual media without wiping existing items', () async {
      expect(looksLikeVideoPathOrUrl('/tmp/clip.mp4'), isTrue);
      expect(looksLikeVideoPathOrUrl('https://res.cloudinary.com/demo/video/upload/v1/sample.mov'), isTrue);
      expect(looksLikeVideoPathOrUrl('/tmp/photo.jpg'), isFalse);

      expect(
        getCloudinaryVideoThumbnailUrl(
          'https://res.cloudinary.com/demo/video/upload/v1/worship_chat/clip.mp4',
          width: 640,
        ),
        'https://res.cloudinary.com/demo/video/upload/so_0,f_jpg,q_auto,w_420,c_limit/v1/worship_chat/clip.jpg',
      );

      final img = createSampleImageFile('mix_photo.jpg');
      final video = File('${tempDir.path}/mix_video.mp4')
        ..writeAsBytesSync(const [0x00, 0x00, 0x00, 0x20, 0x66, 0x74, 0x79, 0x70]);

      await HomeWidgetService.instance.pinSinglePhoto(
        HomeWidgetPhotoInput(
          id: 'm_photo',
          localPath: img.path,
          title: 'Initial Photo',
        ),
        exclusive: true,
      );

      final added = await HomeWidgetService.instance.addItemsToSlot(
        items: [
          HomeWidgetPhotoInput(
            id: 'm_photo',
            localPath: img.path,
            title: 'Duplicate Ignored',
          ),
          HomeWidgetPhotoInput(
            id: 'm_video',
            localPath: video.path,
            mediaType: 'video',
            title: 'Gallery Video',
            subtitle: 'Pooja Gallery',
          ),
        ],
      );

      expect(added, 1);
      final slot = HomeWidgetService.instance.currentConfig.activeSlot;
      expect(slot.photos.length, 2);
      expect(slot.photos.first.id, 'm_photo');
      expect(slot.photos.last.id, 'm_video');
      expect(slot.photos.last.isVideo, isTrue);
      expect(File(slot.photos.last.videoLocalPath).existsSync(), isTrue);
      expect(File(slot.photos.last.localPath).existsSync(), isTrue);

      // Even if native video thumbnail extraction returns null, a valid PNG poster fallback is generated.
      mockExtractThumbShouldSucceed = false;
      final videoNoThumb = File('${tempDir.path}/fallback_video.mp4')
        ..writeAsBytesSync(const [0x00, 0x00, 0x00, 0x18, 0x66, 0x74, 0x79, 0x70]);
      final addedFallback = await HomeWidgetService.instance.addItemsToSlot(
        items: [
          HomeWidgetPhotoInput(
            id: 'm_video_fallback',
            localPath: videoNoThumb.path,
            mediaType: 'video',
            title: 'Fallback Video',
          ),
        ],
      );
      expect(addedFallback, 1);
      final fbItem = HomeWidgetService.instance.currentConfig.activeSlot.photos.last;
      expect(fbItem.isVideo, isTrue);
      expect(File(fbItem.localPath).existsSync(), isTrue);
      expect(File(fbItem.localPath).readAsBytesSync().take(4).toList(), [0x89, 0x50, 0x4E, 0x47]);

      await HomeWidgetService.instance.disposeRuntime();
    });

    test('Birthday Home Widget calculates countdowns dynamically, syncs, filters, and roundtrips through cloud JSON', () async {
      final now = DateTime.now();
      final tomorrow = DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
      final inTenDays = DateTime(now.year, now.month, now.day).add(const Duration(days: 10));
      final avatar = createSampleImageFile('celebrant_pooja.jpg');

      const fixedEntry = HomeWidgetBirthdayEntry(
        id: 'b_fixed',
        celebrantName: 'Pooja Hedge',
        title: "Pooja's Birthday",
        month: 10,
        day: 13,
        year: 1990,
        isRecurring: true,
        groupName: 'Main Pooja',
      );
      expect(fixedEntry.computeDaysUntil(reference: DateTime(2026, 10, 13)), 0);
      expect(fixedEntry.countdownLabel(reference: DateTime(2026, 10, 13)), 'Today');
      expect(fixedEntry.computeDaysUntil(reference: DateTime(2026, 10, 12)), 1);
      expect(fixedEntry.countdownLabel(reference: DateTime(2026, 10, 12)), 'Tomorrow');
      expect(fixedEntry.computeDaysUntil(reference: DateTime(2026, 10, 14)), 364);

      final created = await HomeWidgetService.instance.createBirthdayWidgetSlot(
        name: 'Birthdays',
        birthdayFilter: 'all',
        birthdays: [
          HomeWidgetBirthdayInput(
            id: 'bd_rash',
            celebrantName: 'Rashmika Mandanna',
            title: "Rashmika's Special Day",
            month: inTenDays.month,
            day: inTenDays.day,
            year: 1996,
            groupId: 'grp_rash',
            groupName: 'Main Rashmika',
            queendom: 'Aura',
          ),
          HomeWidgetBirthdayInput(
            id: 'bd_pooja',
            celebrantName: 'Pooja Hegde',
            title: "Pooja's Birthday",
            month: tomorrow.month,
            day: tomorrow.day,
            year: 1990,
            groupId: 'grp_pooja',
            groupName: 'Main Pooja',
            queendom: 'Main',
            localAvatarPath: avatar.path,
          ),
        ],
      );

      expect(created.isBirthdayWidget, isTrue);
      expect(created.birthdays.length, 2);
      // Nearest birthday sorts first.
      expect(created.birthdays.first.id, 'bd_pooja');
      expect(File(created.birthdays.first.localAvatarPath).existsSync(), isTrue);

      await HomeWidgetService.instance.nextPhoto(slotId: created.slotId);
      expect(HomeWidgetService.instance.currentConfig.slotById(created.slotId).currentIndex, 1);

      await HomeWidgetService.instance.updateBirthdayPreferences(
        slotId: created.slotId,
        birthdayFilter: 'rashmika',
        showUpcomingList: false,
      );
      final updated = HomeWidgetService.instance.currentConfig.slotById(created.slotId);
      expect(updated.birthdayFilter, 'rashmika');
      expect(updated.showUpcomingList, isFalse);

      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.android,
        isTablet: false,
      );
      final pinned = await HomeWidgetService.instance.requestPinBirthdayWidget(
        slotId: created.slotId,
      );
      expect(pinned, isTrue);
      expect(
        recordedCalls.any((c) => c.method == 'requestPinBirthdayWidget'),
        isTrue,
      );

      final cloudPayload = HomeWidgetService.instance.currentConfig.toCloudMap();
      HomeWidgetService.instance.configNotifier.value = const HomeWidgetConfig();
      final applied = await HomeWidgetService.instance.applyCloudPayload(
        cloudPayload,
        force: true,
      );
      expect(applied, isTrue);
      final restored = HomeWidgetService.instance.currentConfig.slotById(created.slotId);
      expect(restored.kind, HomeWidgetKind.birthday);
      expect(restored.birthdays.length, 2);

      await HomeWidgetService.instance.disposeRuntime();
    });

    testWidgets('WallpaperAndWidgetSheet hides wallpaper section for videos and pins as video widget', (tester) async {
      final poster = createSampleImageFile('video_thumb.png');
      final video = File('${tempDir.path}/sheet_video.mp4')
        ..writeAsBytesSync(const [0x00, 0x00, 0x00, 0x20, 0x66, 0x74, 0x79, 0x70]);

      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.android,
        isTablet: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WallpaperAndWidgetSheet(
              photoId: 'vid_1',
              localPath: video.path,
              thumbnailUrl: poster.path,
              isVideo: true,
              title: 'Stage Highlight',
              subtitle: 'Main Pooja',
              groupId: 'grp_1',
              groupName: 'Main Pooja',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('HOME SCREEN VIDEO WIDGET'), findsOneWidget);
      expect(find.text('Pin Video to Home Widget'), findsOneWidget);
      expect(find.text('Set as Phone Wallpaper'), findsNothing);

      await tester.ensureVisible(find.text('Pin Video to Home Widget'));
      await tester.tap(find.text('Pin Video to Home Widget'));
      await tester.pumpAndSettle();

      final slot = HomeWidgetService.instance.currentConfig.activeSlot;
      expect(slot.photos.length, 1);
      expect(slot.photos.single.id, 'vid_1');
      expect(slot.photos.single.isVideo, isTrue);

      await HomeWidgetService.instance.disposeRuntime();
    });

    testWidgets('HomeWidgetSettingsScreen renders Birthday widget controls and pins Birthday widget', (tester) async {
      final now = DateTime.now();
      final avatar = createSampleImageFile('ui_bday.jpg');

      final slot = await HomeWidgetService.instance.createBirthdayWidgetSlot(
        name: 'Royal Birthdays',
        birthdays: [
          HomeWidgetBirthdayInput(
            id: 'ui_bd_1',
            celebrantName: 'Pooja Hegde',
            title: "Pooja's Birthday",
            month: now.month,
            day: now.day,
            year: 1990,
            groupName: 'Main Pooja',
            localAvatarPath: avatar.path,
          ),
          HomeWidgetBirthdayInput(
            id: 'ui_bd_2',
            celebrantName: 'Rashmika Mandanna',
            title: "Rashmika's Birthday",
            month: now.add(const Duration(days: 5)).month,
            day: now.add(const Duration(days: 5)).day,
            year: 1996,
            groupName: 'Main Rashmika',
          ),
        ],
      );

      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.android,
        isTablet: false,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: HomeWidgetSettingsScreen(initialSlotId: slot.slotId),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('New Widget'), findsOneWidget);
      expect(find.text('Choose Queendom or Celebrants'), findsOneWidget);
      expect(find.text('Show Upcoming Birthdays List'), findsNothing);
      expect(find.text('Add Birthday Widget to Home Screen'), findsOneWidget);
      expect(find.text('Pooja Hegde'), findsWidgets);
      expect(find.text('🎂 Birthday Today'), findsOneWidget);
      // Future birthday (in 5 days) must only live in calendar sync list, not on widget countdown cards.
      expect(find.text('IN 5 DAYS'), findsNothing);

      await tester.ensureVisible(find.text('Add Birthday Widget to Home Screen'));
      await tester.tap(find.text('Add Birthday Widget to Home Screen'));
      await tester.pumpAndSettle();

      expect(
        recordedCalls.any((c) => c.method == 'requestPinBirthdayWidget'),
        isTrue,
      );

      await HomeWidgetService.instance.disposeRuntime();
    });

    test('Per-widget independence: local-only widgets, style/timing isolation, dynamic birthday filters & cloud sync protection', () async {
      final fSynced = createSampleImageFile('ind_synced.jpg');
      final fLocal = createSampleImageFile('ind_local.jpg');
      Map<String, dynamic>? pushedCloud;

      final service = HomeWidgetService(
        directoryProviderOverride: () async => tempDir,
        eventsChannelOverride: const MethodChannel('worship_chat/ind_test_ev'),
        isDesktopOverride: true,
        cloudWriterOverride: (payload) async => pushedCloud = payload,
      );

      await service.pinSinglePhoto(
        HomeWidgetPhotoInput(
          id: 'synced_1',
          localPath: fSynced.path,
          imageUrl: 'https://cdn.example.com/synced1.jpg',
          title: 'Synced Frame',
        ),
        exclusive: true,
      );
      await service.updatePreferences(
        slotId: HomeWidgetConfig.defaultSlotId,
        themePreset: HomeWidgetThemePreset.gold,
        accentColorHex: '#FFFFD700',
        fitMode: HomeWidgetFitMode.contain,
        cornerRadius: 28,
        borderWidth: 2.5,
        backgroundOpacity: 0.75,
        frameWidth: 340,
        frameHeight: 220,
        intervalSeconds: 15,
        showCounter: false,
        showControls: false,
        tapAction: HomeWidgetTapAction.nextItem,
      );

      final localOnly = await service.createWidgetSlot(
        name: 'Private Mac Frame',
        syncToCloud: false,
      );
      await service.pinSinglePhoto(
        HomeWidgetPhotoInput(
          id: 'local_1',
          localPath: fLocal.path,
          imageUrl: 'https://cdn.example.com/local1.jpg',
          title: 'Local Frame',
        ),
        slotId: localOnly.slotId,
        exclusive: true,
      );

      // Cloud export must exclude local-only widget!
      final cloudSlots = (pushedCloud?['slots'] as List?) ?? const [];
      expect(cloudSlots.length, 1);
      expect((cloudSlots.first as Map)['slotId'], HomeWidgetConfig.defaultSlotId);

      // Stepping photo stays local and never pushes to cloud.
      final pushBeforeStep = pushedCloud;
      await service.nextPhoto(slotId: HomeWidgetConfig.defaultSlotId);
      expect(identical(pushedCloud, pushBeforeStep), isTrue);

      // Remote cloud update must preserve local-only slot & selectedSlotId!
      final applied = await service.applyCloudPayload({
        'selectedSlotId': HomeWidgetConfig.defaultSlotId,
        'slots': [
          {
            'slotId': HomeWidgetConfig.defaultSlotId,
            'name': 'Remote Renamed',
            'photos': [
              {
                'id': 'synced_1',
                'url': 'https://cdn.example.com/synced1.jpg',
                'title': 'Synced Frame',
              },
            ],
            'themePreset': 'rose',
            'intervalSeconds': 300,
          },
        ],
        'updatedAtMs': DateTime.now().millisecondsSinceEpoch + 99999,
      });
      expect(applied, isTrue);
      expect(service.currentConfig.selectedSlotId, localOnly.slotId);
      expect(
        service.currentConfig.effectiveSlots.any((s) => s.slotId == localOnly.slotId),
        isTrue,
      );
      expect(
        service.currentConfig.slotById(HomeWidgetConfig.defaultSlotId).themePreset,
        HomeWidgetThemePreset.rose,
      );

      // Dynamic queendom & specific celebrant birthday filtering
      final now = DateTime.now();
      final bdaySlot = await service.createBirthdayWidgetSlot(
        name: 'Mystique Birthdays',
        birthdayFilter: 'queendom',
        selectedQueendomFilter: 'Mystique',
        birthdays: [
          HomeWidgetBirthdayInput(
            id: 'b_m1',
            celebrantName: 'Lady A',
            title: 'Lady A Bday',
            month: now.month,
            day: now.day,
            year: 1995,
            queendom: 'Mystique',
          ),
          HomeWidgetBirthdayInput(
            id: 'b_o1',
            celebrantName: 'Lady B',
            title: 'Lady B Bday',
            month: now.month,
            day: now.day,
            year: 1994,
            queendom: 'Aura',
          ),
        ],
      );
      expect(bdaySlot.birthdays.map((b) => b.id).toList(), ['b_m1']);

      await service.disposeRuntime();
    });

    testWidgets('Separated Photo, Video & Birthday workflows: empty creation, tap-to-configure options, single video pin & No Birthday Today', (tester) async {
      // 1. Separate Photo Widget starts empty; tapping preview shows all 5 Photo configure options.
      final photoSlot = await HomeWidgetService.instance.createWidgetSlot(
        name: 'My Photos',
        kind: HomeWidgetKind.photo,
      );
      expect(photoSlot.isPhotoWidget, isTrue);
      expect(photoSlot.photos, isEmpty);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: HomeWidgetSettingsScreen(initialSlotId: photoSlot.slotId),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No Photos Selected'), findsOneWidget);
      await tester.tap(find.text('No Photos Selected'));
      await tester.pumpAndSettle();

      expect(find.text('Configure My Photos'), findsOneWidget);
      expect(find.text('Add Photo from Device'), findsWidgets);
      expect(find.text('Add Photo from Galleries'), findsWidgets);
      expect(find.text('Add a Bookmark'), findsWidgets);
      expect(find.text('Add a Whole Single Gallery'), findsWidgets);
      expect(find.text('Add Whole Multiple Galleries'), findsWidgets);
      expect(find.text('Add Single Video from Device'), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // 2. Separate Video Widget starts empty; tapping preview shows ONLY 2 single-video options.
      final videoSlot = await HomeWidgetService.instance.createWidgetSlot(
        name: 'Single Video Frame',
        kind: HomeWidgetKind.video,
      );
      expect(videoSlot.isVideoWidget, isTrue);
      expect(videoSlot.photos, isEmpty);

      await HomeWidgetService.instance.selectSlot(videoSlot.slotId);
      await tester.pumpAndSettle();

      expect(find.text('No Video Selected'), findsOneWidget);
      await tester.tap(find.text('No Video Selected'));
      await tester.pumpAndSettle();

      expect(find.text('Configure Single Video Frame'), findsOneWidget);
      expect(find.text('Add Single Video from Device'), findsWidgets);
      expect(find.text('Add Single Video from Gallery'), findsWidgets);
      expect(find.text('Add Photo from Device'), findsNothing);
      expect(find.text('Add a Bookmark'), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // Pinning a second video to a Video Widget keeps strictly 1 video (exclusive).
      final v1 = File('${tempDir.path}/vid_only_1.mp4')
        ..writeAsBytesSync(const [0x00, 0x00, 0x00, 0x20, 0x66, 0x74, 0x79, 0x70]);
      final v2 = File('${tempDir.path}/vid_only_2.mp4')
        ..writeAsBytesSync(const [0x00, 0x00, 0x00, 0x20, 0x66, 0x74, 0x79, 0x70]);
      await HomeWidgetService.instance.pinSinglePhoto(
        HomeWidgetPhotoInput(id: 'vo1', localPath: v1.path, mediaType: 'video', title: 'Clip 1'),
        slotId: videoSlot.slotId,
      );
      await HomeWidgetService.instance.pinSinglePhoto(
        HomeWidgetPhotoInput(id: 'vo2', localPath: v2.path, mediaType: 'video', title: 'Clip 2'),
        slotId: videoSlot.slotId,
      );
      final updatedVideoSlot =
          HomeWidgetService.instance.currentConfig.slotById(videoSlot.slotId);
      expect(updatedVideoSlot.isVideoWidget, isTrue);
      expect(updatedVideoSlot.photos.length, 1);
      expect(updatedVideoSlot.photos.single.id, 'vo2');

      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.android,
        isTablet: false,
      );
      await HomeWidgetService.instance.requestPinWidget(slotId: videoSlot.slotId);
      expect(
        recordedCalls.any((c) => c.method == 'requestPinVideoWidget'),
        isTrue,
      );

      // 3. Birthday Widget with NO birthday today strictly displays "No Birthday Today".
      final futureDay = DateTime.now().add(const Duration(days: 4));
      final noTodayBdaySlot = await HomeWidgetService.instance.createBirthdayWidgetSlot(
        name: 'Today Only Birthdays',
        birthdays: [
          HomeWidgetBirthdayInput(
            id: 'future_only',
            celebrantName: 'Future Mistress',
            title: 'Future Bday',
            month: futureDay.month,
            day: futureDay.day,
            year: 1995,
          ),
        ],
      );
      expect(noTodayBdaySlot.todayBirthdays(), isEmpty);

      await HomeWidgetService.instance.selectSlot(noTodayBdaySlot.slotId);
      await tester.pumpAndSettle();
      expect(find.text('No Birthday Today'), findsWidgets);

      // 4. Launching HomeWidgetSettingsScreen with openConfigureOnOpen on empty slot auto-opens Configure sheet.
      final emptyVideoForTap = await HomeWidgetService.instance.createWidgetSlot(
        name: 'Tapped Launcher Video',
        kind: HomeWidgetKind.video,
      );
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: HomeWidgetSettingsScreen(
              key: ValueKey(emptyVideoForTap.slotId),
              initialSlotId: emptyVideoForTap.slotId,
              openConfigureOnOpen: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Configure Tapped Launcher Video'), findsOneWidget);
      expect(find.text('Add Single Video from Device'), findsWidgets);
      expect(find.text('Add Single Video from Gallery'), findsWidgets);

      await HomeWidgetService.instance.disposeRuntime();
    });

    test(
      'HomeWidgetService deduplicates launchNonce across event channel and pending launch and adopts new slots',
      () async {
        AppCapabilities.debugOverride = const AppCapabilities(
          platform: TargetPlatform.android,
          isTablet: false,
        );
        addTearDown(() => AppCapabilities.debugOverride = null);

        const customEvents = MethodChannel('worship_chat/nonce_widget_ev');
        final service = HomeWidgetService(
          isAndroidOverride: true,
          eventsChannelOverride: customEvents,
          directoryProviderOverride: () async => tempDir,
        );

        final launchedTargets = <HomeWidgetGalleryTarget>[];
        await service.initialize(onOpenGallery: launchedTargets.add);

        // Native launcher created slot_new_202 not yet in Flutter config, and
        // MainActivity both fires onPhotoWidgetTapped and keeps pendingWidgetLaunch.
        mockBindings = {202: 'slot_new_202'};
        mockNativeExtraSlots = [
          {'slotId': 'slot_new_202', 'name': 'Fresh Widget', 'kind': 'video'},
        ];
        final payload = <String, dynamic>{
          'action': 'open_settings',
          'slotId': 'slot_new_202',
          'openSettings': true,
          'launchNonce': 'nonce_1001',
        };
        mockPendingWidgetLaunch = Map<String, dynamic>.from(payload);
        expect(await service.hasPendingWidgetLaunch(), isTrue);

        const codec = StandardMethodCodec();
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
          'worship_chat/nonce_widget_ev',
          codec.encodeMethodCall(MethodCall('onPhotoWidgetTapped', payload)),
          (_) {},
        );

        expect(launchedTargets.length, 1);
        expect(launchedTargets.single.openSettings, isTrue);
        expect(launchedTargets.single.slotId, 'slot_new_202');
        expect(
          service.currentConfig.effectiveSlots
              .any((s) => s.slotId == 'slot_new_202'),
          isTrue,
        );

        // Resume check consumes the same launchNonce -> deduplicated to null!
        final dupResult = await service.consumePendingLaunchTarget();
        expect(dupResult, isNull);
        expect(await service.hasPendingWidgetLaunch(), isFalse);

        // Subsequent tap with a fresh nonce and only slotId (e.g. cold-start buffered)
        // resolves openSettings = true cleanly.
        mockPendingWidgetLaunch = <String, dynamic>{
          'slotId': 'slot_new_202',
          'launchNonce': 'nonce_1002',
        };
        final coldTarget = await service.consumePendingLaunchTarget();
        expect(coldTarget, isNotNull);
        expect(coldTarget!.openSettings, isTrue);
        expect(coldTarget.slotId, 'slot_new_202');

        await service.disposeRuntime();
      },
    );

    testWidgets(
      'openWidgetGalleryTarget opens HomeWidgetSettingsScreen directly for non-group targets and replaces an existing Settings route without stacking',
      (tester) async {
        final photoSlot = await HomeWidgetService.instance.createWidgetSlot(
          name: 'Local Photo Card',
          kind: HomeWidgetKind.photo,
        );
        final videoSlot = await HomeWidgetService.instance.createWidgetSlot(
          name: 'Local Video Card',
          kind: HomeWidgetKind.video,
        );

        final navKey = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              navigatorKey: navKey,
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => Center(
                    child: ElevatedButton(
                      onPressed: () {
                        openWidgetGalleryTarget(
                          context: ctx,
                          target: HomeWidgetGalleryTarget(
                            slotId: photoSlot.slotId,
                            title: 'Device Picture',
                            openSettings: false,
                          ),
                        );
                      },
                      child: const Text('Trigger Local Widget Tap'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap a non-group widget target -> opens HomeWidgetSettingsScreen & auto-opens Configure sheet.
        await tester.tap(find.text('Trigger Local Widget Tap'));
        await tester.pumpAndSettle();

        expect(find.byType(HomeWidgetSettingsScreen), findsOneWidget);
        expect(find.text('Configure Local Photo Card'), findsOneWidget);

        // Now tap a second widget while HomeWidgetSettingsScreen + Configure sheet are already open.
        openWidgetGalleryTarget(
          context: navKey.currentContext!,
          navigator: navKey.currentState,
          target: HomeWidgetGalleryTarget(
            slotId: videoSlot.slotId,
            openSettings: true,
          ),
        );
        await tester.pumpAndSettle();

        // Only ONE HomeWidgetSettingsScreen should be active (replaced in place, not stacked).
        expect(find.byType(HomeWidgetSettingsScreen), findsOneWidget);
        expect(find.text('Configure Local Video Card'), findsOneWidget);
        expect(find.text('Configure Local Photo Card'), findsNothing);

        // Dismiss sheet then pop once -> returns straight back to root Scaffold!
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        navKey.currentState!.pop();
        await tester.pumpAndSettle();

        expect(find.text('Trigger Local Widget Tap'), findsOneWidget);
        expect(find.byType(HomeWidgetSettingsScreen), findsNothing);
      },
    );
  });
}
