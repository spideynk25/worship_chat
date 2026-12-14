import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/home_widget_service.dart';
import 'package:worship_chat/common/utils/phone_wallpaper_service.dart';
import 'package:worship_chat/common/widgets/wallpaper_widget_sheet.dart';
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
  late bool mockCanPin;
  late bool mockDesktopVisible;
  late bool mockDesktopAlwaysOnTop;
  late Map<String, dynamic>? mockPendingWidgetLaunch;
  late bool mockWallpaperSuccess;
  String? mockWallpaperErrorCode;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tempDir = Directory.systemTemp.createTempSync('worship_widget_test_');
    HomeWidgetService.debugDirectoryProviderOverride = () async => tempDir;
    recordedCalls = [];
    mockNativeCurrentIndex = 0;
    mockInstalledWidgetCount = 1;
    mockCanPin = true;
    mockDesktopVisible = false;
    mockDesktopAlwaysOnTop = true;
    mockPendingWidgetLaunch = null;
    mockWallpaperSuccess = true;
    mockWallpaperErrorCode = null;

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
            if (args['visible'] is bool) {
              mockDesktopVisible = args['visible'] as bool;
            }
            if (args['alwaysOnTop'] is bool) {
              mockDesktopAlwaysOnTop = args['alwaysOnTop'] as bool;
            }
          }
          return true;
        case 'consumePendingWidgetLaunch':
          final payload = mockPendingWidgetLaunch;
          mockPendingWidgetLaunch = null;
          return payload;
        case 'requestPinPhotoWidget':
          mockDesktopVisible = true;
          return mockCanPin;
        case 'getPhotoWidgetInfo':
          final isDesk = AppCapabilities.current.isDesktop;
          return <String, dynamic>{
            'installedCount': isDesk
                ? (mockDesktopVisible ? 1 : 0)
                : mockInstalledWidgetCount,
            'canPin': mockCanPin,
            'currentIndex': mockNativeCurrentIndex,
            'desktopSupported': isDesk,
            'desktopVisible': mockDesktopVisible,
            'desktopAlwaysOnTop': mockDesktopAlwaysOnTop,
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
      expect(await service.consumePendingLaunchTarget(), isNull);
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

    testWidgets('HomeWidgetSettingsScreen displays controls and updates rotation interval & caption', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: HomeWidgetSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Home Screen Widget'), findsOneWidget);
      expect(find.text('No Photos Pinned'), findsOneWidget);
      expect(find.text('SYNC SOURCE'), findsOneWidget);
      expect(find.text('WIDGET PREFERENCES'), findsOneWidget);
      expect(find.text('Add Widget to Home Screen'), findsOneWidget);
      expect(find.text('Sync Bookmark Collection'), findsOneWidget);
      expect(find.text('Sync Group Gallery'), findsOneWidget);
      expect(find.text('Every 30m'), findsOneWidget);
      expect(find.text('Show Photo Caption'), findsOneWidget);
      expect(find.text('Shuffle Rotation Order'), findsOneWidget);

      await tester.ensureVisible(find.text('Every 30m'));
      await tester.tap(find.text('Every 30m'));
      await tester.pumpAndSettle();

      expect(HomeWidgetService.instance.configNotifier.value.intervalMinutes, 30);

      await tester.ensureVisible(find.text('Show Photo Caption'));
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();

      expect(HomeWidgetService.instance.configNotifier.value.showTitle, isFalse);

      await tester.ensureVisible(find.text('Shuffle Rotation Order'));
      await tester.tap(find.byType(Switch).at(1));
      await tester.pumpAndSettle();

      expect(
        HomeWidgetService.instance.configNotifier.value.shuffleOrder,
        isTrue,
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
      expect(find.text('SYNC SOURCE'), findsOneWidget);
      expect(find.text('WIDGET PREFERENCES'), findsOneWidget);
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

      expect(
        find.text('Floating Desktop Frame & macOS Menu Bar'),
        findsOneWidget,
      );
      expect(find.text('Show Floating Desktop Frame'), findsAtLeastNWidgets(1));
      expect(find.text('Keep Above Other Windows'), findsOneWidget);
      expect(find.text('Sync Across Devices Now'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pumpAndSettle();
      expect(HomeWidgetService.instance.configNotifier.value.currentIndex, 1);

      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      expect(HomeWidgetService.instance.configNotifier.value.currentIndex, 0);

      await tester.tap(find.byIcon(Icons.shuffle_rounded));
      await tester.pumpAndSettle();
      expect(HomeWidgetService.instance.configNotifier.value.currentIndex, 1);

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
      expect(find.text('Desktop Widget Settings & Sync'), findsOneWidget);
      expect(find.text('Fill Screen (Recommended)'), findsOneWidget);
      expect(find.text('Fit to Screen'), findsOneWidget);
      expect(find.text('Reveal in Finder'), findsOneWidget);
      expect(find.text('Pin Photo to Home Widget'), findsNothing);
      expect(find.text('Crop to Screen Before Applying'), findsNothing);
    });
  });
}
