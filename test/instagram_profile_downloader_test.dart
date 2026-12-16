import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_handler/share_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/background_task_service.dart';
import 'package:worship_chat/common/utils/device_media_download_manager.dart';
import 'package:worship_chat/common/utils/instagram_profile_downloader_service.dart';
import 'package:worship_chat/common/utils/share_intent_service.dart';
import 'package:worship_chat/common/utils/social_media_link_extractor.dart';
import 'package:worship_chat/features/group/screens/instagram_profile_downloader_screen.dart';
import 'package:worship_chat/features/settings/screens/settings_screen.dart';
import 'package:worship_chat/features/share/screens/share_upload_screen.dart';
import 'package:worship_chat/features/chat/controller/chat_controller.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/models/chat_contact.dart';
import 'package:worship_chat/models/group.dart';

class _RouteMockAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) handler;

  _RouteMockAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Object data, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(data),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

ResponseBody _bytesResponse(
  List<int> bytes, {
  String contentType = 'image/jpeg',
  int statusCode = 200,
}) {
  return ResponseBody.fromBytes(
    bytes,
    statusCode,
    headers: {
      Headers.contentTypeHeader: [contentType],
    },
  );
}

class _StubGroupController implements GroupController {
  @override
  Stream<List<GroupModel>> chatGroups() => Stream.value(const []);
  @override
  Stream<List<GroupModel>> getQueenPoojaStream() => Stream.value(const []);
  @override
  Stream<List<GroupModel>> getQueenRashmikaStream() => Stream.value(const []);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _StubChatController implements ChatController {
  @override
  Stream<List<ChatContact>> chatContacts() => Stream.value(const []);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    BackgroundTaskService.instance.resetForTests();
    AppCapabilities.debugOverride = null;
  });

  group('InstagramProfileDownloaderService Unit Tests', () {
    test('normalizeUsername and isInstagramProfileUrl distinguish profiles from posts', () {
      expect(
        InstagramProfileDownloaderService.normalizeUsername('@poojahegde'),
        'poojahegde',
      );
      expect(
        InstagramProfileDownloaderService.normalizeUsername(
          'https://www.instagram.com/rashmika_mandanna/?igsh=xyz',
        ),
        'rashmika_mandanna',
      );
      expect(
        InstagramProfileDownloaderService.normalizeUsername(
          'https://www.instagram.com/p/C8xyz/',
        ),
        isNull,
      );
      expect(
        InstagramProfileDownloaderService.normalizeUsername(
          'https://www.instagram.com/reel/Abc123/',
        ),
        isNull,
      );
      expect(
        InstagramProfileDownloaderService.isInstagramProfileUrl(
          'https://www.instagram.com/poojahegde/',
        ),
        isTrue,
      );
      expect(
        InstagramProfileDownloaderService.isInstagramProfileUrl(
          'https://www.instagram.com/p/C8xyz/',
        ),
        isFalse,
      );
    });

    test('parseProfileJsonPayload preserves highest actual photo & video resolutions and carousels', () {
      final result = InstagramProfileDownloaderService.parseProfileJsonPayload(
        {
          'data': {
            'user': {
              'id': '98765',
              'username': 'poojahegde',
              'full_name': 'Pooja Hegde',
              'biography': 'Cinema & Style',
              'profile_pic_url_hd': 'https://cdn.example.com/avatar_hd.jpg',
              'is_verified': true,
              'is_private': false,
              'edge_owner_to_timeline_media': {
                'count': 120,
                'page_info': {
                  'has_next_page': true,
                  'end_cursor': 'CURSOR_PAGE_2',
                },
                'edges': [
                  {
                    'node': {
                      '__typename': 'GraphImage',
                      'shortcode': 'POST_IMG_1',
                      'thumbnail_src': 'https://cdn.example.com/thumb_320.jpg',
                      'display_url': 'https://cdn.example.com/fallback_1080.jpg',
                      'display_resources': [
                        {'src': 'https://cdn.example.com/w640.jpg', 'config_width': 640},
                        {'src': 'https://cdn.example.com/orig_1440.jpg', 'config_width': 1440},
                      ],
                      'dimensions': {'width': 1440, 'height': 1800},
                      'is_video': false,
                    },
                  },
                  {
                    'node': {
                      '__typename': 'GraphSidecar',
                      'shortcode': 'POST_CAR_2',
                      'thumbnail_src': 'https://cdn.example.com/car_thumb.jpg',
                      'edge_sidecar_to_children': {
                        'edges': [
                          {
                            'node': {
                              'is_video': false,
                              'display_resources': [
                                {'src': 'https://cdn.example.com/c1_orig.jpg', 'config_width': 1080},
                              ],
                              'dimensions': {'width': 1080, 'height': 1350},
                            },
                          },
                          {
                            'node': {
                              'is_video': true,
                              'display_url': 'https://cdn.example.com/c2_poster.jpg',
                              'video_url': 'https://cdn.example.com/c2_reel.mp4',
                              'dimensions': {'width': 1080, 'height': 1920},
                            },
                          },
                        ],
                      },
                    },
                  },
                ],
              },
            },
          },
        },
        fallbackUsername: 'poojahegde',
      );

      expect(result.summary?.username, 'poojahegde');
      expect(result.summary?.totalPostsCount, 120);
      expect(result.summary?.hasMorePages, isTrue);
      expect(result.summary?.nextCursor, 'CURSOR_PAGE_2');
      expect(result.posts.length, 2);

      // Actual highest resolution selected for download, keeping thumbnail separate.
      expect(result.posts[0].thumbnailUrl, 'https://cdn.example.com/thumb_320.jpg');
      expect(result.posts[0].slides.single.url, 'https://cdn.example.com/orig_1440.jpg');
      expect(result.posts[0].slides.single.width, 1440);

      // Carousel slides preserved cleanly.
      expect(result.posts[1].isCarousel, isTrue);
      expect(result.posts[1].slides.length, 2);
      expect(result.posts[1].slides[0].url, 'https://cdn.example.com/c1_orig.jpg');
      expect(result.posts[1].slides[1].isVideo, isTrue);
      expect(result.posts[1].slides[1].url, 'https://cdn.example.com/c2_reel.mp4');
    });

    test('parseFeedItemsPayload picks largest resolution from image_versions2 and video_versions', () {
      final result = InstagramProfileDownloaderService.parseFeedItemsPayload(
        {
          'more_available': true,
          'next_max_id': 'NEXT_FEED_CURSOR',
          'items': [
            {
              'code': 'FEED_VID_1',
              'media_type': 2,
              'image_versions2': {
                'candidates': [
                  {'url': 'https://cdn.example.com/p_small.jpg', 'width': 320, 'height': 320},
                  {'url': 'https://cdn.example.com/p_hd.jpg', 'width': 1080, 'height': 1920},
                ],
              },
              'video_versions': [
                {'url': 'https://cdn.example.com/vid_low.mp4', 'width': 480, 'height': 854},
                {'url': 'https://cdn.example.com/vid_orig.mp4', 'width': 1080, 'height': 1920},
              ],
            },
          ],
        },
        username: 'poojahegde',
        userId: '98765',
      );

      expect(result.summary?.hasMorePages, isTrue);
      expect(result.summary?.nextCursor, 'NEXT_FEED_CURSOR');
      expect(result.posts.single.slides.single.url, 'https://cdn.example.com/vid_orig.mp4');
      expect(result.posts.single.slides.single.width, 1080);
    });

    test('Desktop uses local Python instaloader subprocess when available and returns full slides', () async {
      final service = InstagramProfileDownloaderService(
        pageDelay: Duration.zero,
        isDesktopOverride: true,
        processRunner: (exe, args) async {
          if (args.contains('--version')) {
            return ProcessResult(1, 0, '4.14.1', '');
          }
          if (args.contains('-c')) {
            return ProcessResult(
              2,
              0,
              jsonEncode({
                'ok': true,
                'summary': {
                  'username': 'poojahegde',
                  'fullName': 'Pooja Hegde',
                  'biography': 'Actress',
                  'profilePicUrl': '',
                  'userId': '555',
                  'totalPostsCount': 40,
                  'isPrivate': false,
                  'isVerified': true,
                  'hasMorePages': true,
                },
                'posts': [
                  {
                    'shortcode': 'PY1',
                    'postUrl': 'https://www.instagram.com/p/PY1/',
                    'thumbnailUrl': 'https://cdn.example.com/py1_thumb.jpg',
                    'caption': 'From instaloader',
                    'timestampSec': 1700000000,
                    'isVideo': false,
                    'isCarousel': true,
                    'slides': [
                      {
                        'id': 'PY1_0',
                        'url': 'https://cdn.example.com/py1_0_full.jpg',
                        'thumbnailUrl': 'https://cdn.example.com/py1_thumb.jpg',
                        'isVideo': false,
                      },
                      {
                        'id': 'PY1_1',
                        'url': 'https://cdn.example.com/py1_1_clip.mp4',
                        'thumbnailUrl': 'https://cdn.example.com/py1_thumb.jpg',
                        'isVideo': true,
                      },
                    ],
                  },
                ],
              }),
              '',
            );
          }
          return ProcessResult(3, 1, '', 'unexpected');
        },
      );

      final res = await service.fetchProfilePage(usernameInput: '@poojahegde');
      expect(res.usedInstaloader, isTrue);
      expect(res.posts.single.shortcode, 'PY1');
      expect(res.posts.single.slides.length, 2);
      expect(res.posts.single.slides.last.url, 'https://cdn.example.com/py1_1_clip.mp4');
    });

    test('Rate-limit circuit breaker halts subsequent requests immediately after 429', () async {
      int hitCount = 0;
      final dio = Dio();
      dio.httpClientAdapter = _RouteMockAdapter((_) {
        hitCount++;
        return _jsonResponse({'message': 'Please wait a few minutes'}, statusCode: 429);
      });

      final service = InstagramProfileDownloaderService(
        dio: dio,
        pageDelay: Duration.zero,
        isDesktopOverride: false,
      );

      final first = await service.fetchProfilePage(usernameInput: 'poojahegde');
      expect(first.rateLimited, isTrue);
      expect(service.isCoolingDown, isTrue);
      final hitsAfterFirst = hitCount;

      final second = await service.fetchProfilePage(usernameInput: 'rashmika_mandanna');
      expect(second.rateLimited, isTrue);
      expect(hitCount, hitsAfterFirst);
    });

    test('resolvePostFullQuality expands unexpanded carousel slides using link extractor', () async {
      final dio = Dio();
      dio.httpClientAdapter = _RouteMockAdapter((options) {
        if (options.uri.path.contains('/embed/')) {
          return ResponseBody.fromString(
            '''
            <script>
              window.__g = {"shortcode_media": {"edge_sidecar_to_children": {"edges": [
                {"node": {"display_url": "https://scontent.cdninstagram.com/v/s1.jpg"}},
                {"node": {"is_video": true, "video_url": "https://scontent.cdninstagram.com/v/s2.mp4"}}
              ]}}};
            </script>
            ''',
            200,
            headers: {
              Headers.contentTypeHeader: ['text/html'],
            },
          );
        }
        return ResponseBody.fromString('', 404);
      });

      final service = InstagramProfileDownloaderService(
        dio: dio,
        postExtractor: SocialMediaLinkExtractor(dio: dio),
        pageDelay: Duration.zero,
        isDesktopOverride: false,
      );

      const unexpanded = InstagramProfilePost(
        shortcode: 'CAR99',
        postUrl: 'https://www.instagram.com/p/CAR99/',
        thumbnailUrl: 'https://cdn.example.com/cover.jpg',
        isCarousel: true,
        carouselExpanded: false,
      );

      final resolved = await service.resolvePostFullQuality(unexpanded);
      expect(resolved.carouselExpanded, isTrue);
      expect(resolved.slides.length, 2);
      expect(resolved.slides[0].url, 'https://scontent.cdninstagram.com/v/s1.jpg');
      expect(resolved.slides[1].isVideo, isTrue);
      expect(resolved.slides[1].url, 'https://scontent.cdninstagram.com/v/s2.mp4');
    });
  });

  group('DeviceMediaDownloadManager Background Streaming Tests', () {
    test('Mobile streams full-quality files to device Gallery album and deletes temp files immediately', () async {
      final tempDir = Directory.systemTemp.createTempSync('ig_mobile_dl_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final savedCalls = <({bool isVideo, String albumName, int byteCount})>[];
      final dio = Dio();
      dio.httpClientAdapter = _RouteMockAdapter((options) {
        if (options.uri.toString().endsWith('.mp4')) {
          return _bytesResponse(
            [0x00, 0x00, 0x00, 0x20, 0x66, 0x74, 0x79, 0x70, 0x6D, 0x70],
            contentType: 'video/mp4',
          );
        }
        return _bytesResponse([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);
      });

      final manager = DeviceMediaDownloadManager(
        dio: dio,
        tempDirectoryProvider: () async => tempDir,
        isDesktopOverride: false,
        isAndroidOverride: true,
        gallerySaver: (path, {required isVideo, required albumName}) async {
          final f = File(path);
          expect(f.existsSync(), isTrue);
          savedCalls.add((
            isVideo: isVideo,
            albumName: albumName,
            byteCount: f.lengthSync(),
          ));
          return true;
        },
      );

      await manager.enqueuePostsDownload(
        username: 'poojahegde',
        posts: const [
          InstagramProfilePost(
            shortcode: 'P1',
            postUrl: 'https://www.instagram.com/p/P1/',
            thumbnailUrl: 'https://cdn.example.com/thumb.jpg',
            slides: [
              InstagramMediaSlide(
                id: 'P1_0',
                url: 'https://cdn.example.com/P1_0.jpg',
              ),
              InstagramMediaSlide(
                id: 'P1_1',
                url: 'https://cdn.example.com/P1_1.mp4',
                isVideo: true,
              ),
            ],
          ),
        ],
      );

      // Wait for async queue completion.
      for (int i = 0; i < 40; i++) {
        if (!manager.stateNotifier.value.isActive &&
            manager.stateNotifier.value.status == DeviceDownloadStatus.completed) {
          break;
        }
        await Future.delayed(const Duration(milliseconds: 25));
      }

      expect(manager.stateNotifier.value.status, DeviceDownloadStatus.completed);
      expect(manager.stateNotifier.value.completedItems, 2);
      expect(savedCalls.length, 2);
      expect(savedCalls[0].isVideo, isFalse);
      expect(savedCalls[0].byteCount, 6);
      expect(savedCalls[1].isVideo, isTrue);
      expect(savedCalls[1].byteCount, 10);
      expect(savedCalls.every((c) => c.albumName == 'Worship Chat'), isTrue);
      // Temp dir must be cleaned up immediately so low-end phones do not fill storage.
      expect(Directory('${tempDir.path}/ig_dl_poojahegde').existsSync(), isFalse);
      expect(BackgroundTaskService.instance.activeTaskCount, 0);
    });

    test('Desktop writes actual-quality files into output folder and skips existing downloads', () async {
      final outBase = Directory.systemTemp.createTempSync('ig_desk_dl_');
      addTearDown(() {
        if (outBase.existsSync()) outBase.deleteSync(recursive: true);
      });

      final targetFolder = Directory('${outBase.path}/Worship Chat/Instagram/poojahegde')
        ..createSync(recursive: true);
      // Pre-create one existing file to verify resume / skip behavior.
      File('${targetFolder.path}/D1_0.jpg').writeAsBytesSync([1, 2, 3]);

      final dio = Dio();
      dio.httpClientAdapter = _RouteMockAdapter((_) {
        return _bytesResponse([9, 8, 7, 6, 5]);
      });

      final manager = DeviceMediaDownloadManager(
        dio: dio,
        downloadsDirectoryProvider: () async => outBase,
        isDesktopOverride: true,
        isAndroidOverride: false,
      );

      await manager.enqueuePostsDownload(
        username: 'poojahegde',
        posts: const [
          InstagramProfilePost(
            shortcode: 'D1',
            postUrl: 'https://www.instagram.com/p/D1/',
            thumbnailUrl: '',
            slides: [
              InstagramMediaSlide(
                id: 'D1_0',
                url: 'https://cdn.example.com/D1_0.jpg',
              ),
              InstagramMediaSlide(
                id: 'D1_1',
                url: 'https://cdn.example.com/D1_1.jpg',
              ),
            ],
          ),
        ],
      );

      for (int i = 0; i < 40; i++) {
        if (manager.stateNotifier.value.status == DeviceDownloadStatus.completed) {
          break;
        }
        await Future.delayed(const Duration(milliseconds: 25));
      }

      expect(manager.stateNotifier.value.status, DeviceDownloadStatus.completed);
      expect(manager.stateNotifier.value.skippedExisting, 1);
      expect(manager.stateNotifier.value.completedItems, 1);
      expect(File('${targetFolder.path}/D1_0.jpg').readAsBytesSync(), [1, 2, 3]);
      expect(File('${targetFolder.path}/D1_1.jpg').readAsBytesSync(), [9, 8, 7, 6, 5]);
    });
  });

  group('InstagramProfileDownloaderScreen UI & Integration Tests', () {
    testWidgets('Loads grid, filters photos/videos, starts background download cleanly without narrow overflow', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(360, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.android,
        isTablet: false,
      );

      final outTemp = Directory.systemTemp.createTempSync('ig_ui_dl_');
      addTearDown(() {
        if (outTemp.existsSync()) outTemp.deleteSync(recursive: true);
      });

      final dio = Dio();
      dio.httpClientAdapter = _RouteMockAdapter((options) {
        if (options.uri.toString().contains('web_profile_info')) {
          return _jsonResponse({
            'data': {
              'user': {
                'id': '111',
                'username': 'poojahegde',
                'full_name': 'Pooja Hegde',
                'biography': 'Welcome',
                'profile_pic_url_hd': '',
                'is_verified': true,
                'is_private': false,
                'edge_owner_to_timeline_media': {
                  'count': 2,
                  'page_info': {'has_next_page': false},
                  'edges': [
                    {
                      'node': {
                        '__typename': 'GraphImage',
                        'shortcode': 'UI_IMG',
                        'thumbnail_src': '',
                        'display_url': 'https://cdn.example.com/ui_img.jpg',
                        'is_video': false,
                      },
                    },
                    {
                      'node': {
                        '__typename': 'GraphVideo',
                        'shortcode': 'UI_VID',
                        'thumbnail_src': '',
                        'display_url': 'https://cdn.example.com/ui_vid_poster.jpg',
                        'video_url': 'https://cdn.example.com/ui_vid.mp4',
                        'is_video': true,
                      },
                    },
                  ],
                },
              },
            },
          });
        }
        return _bytesResponse([0xFF, 0xD8, 0xFF, 0xD9]);
      });

      final profileService = InstagramProfileDownloaderService(
        dio: dio,
        pageDelay: Duration.zero,
        isDesktopOverride: false,
      );
      final savedIds = <bool>[];
      final downloadManager = DeviceMediaDownloadManager(
        dio: dio,
        profileService: profileService,
        tempDirectoryProvider: () async => outTemp,
        isDesktopOverride: false,
        isAndroidOverride: true,
        gallerySaver: (_, {required isVideo, required albumName}) async {
          savedIds.add(isVideo);
          return true;
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: InstagramProfileDownloaderScreen(
            initialUsernameOrUrl: '@poojahegde',
            profileServiceOverride: profileService,
            downloadManagerOverride: downloadManager,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Pooja Hegde'), findsOneWidget);
      expect(find.text('All (2)'), findsOneWidget);
      expect(find.text('Photos (1)'), findsOneWidget);
      expect(find.text('Videos (1)'), findsOneWidget);
      expect(find.text('2 of 2 selected'), findsOneWidget);

      await tester.ensureVisible(find.text('Videos (1)'));
      await tester.tap(find.text('Videos (1)'));
      await tester.pumpAndSettle();
      expect(find.text('VIDEO'), findsOneWidget);
      expect(find.text('PHOTO'), findsNothing);

      await tester.ensureVisible(find.text('All (2)'));
      await tester.tap(find.text('All (2)'));
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        await tester.tap(find.text('Download 2 Actual-Quality Files to Device'));
        for (int i = 0; i < 40; i++) {
          if (downloadManager.stateNotifier.value.status ==
              DeviceDownloadStatus.completed) {
            break;
          }
          await Future.delayed(const Duration(milliseconds: 25));
        }
      });
      await tester.pumpAndSettle();

      expect(savedIds.length, 2);
      expect(downloadManager.stateNotifier.value.status, DeviceDownloadStatus.completed);
    });

    testWidgets('SettingsScreen navigates to InstagramProfileDownloaderScreen', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Instagram Profile Downloader'));
      expect(find.text('Instagram Profile Downloader'), findsOneWidget);
      await tester.tap(find.text('Instagram Profile Downloader'));
      await tester.pumpAndSettle();

      expect(find.text('Save Public Instagram Media to Device'), findsOneWidget);
    });

    testWidgets('ShareUploadScreen shows profile downloader shortcut when an Instagram profile link is shared', (tester) async {
      final payload = extractSharedPayload(
        SharedMedia(content: 'https://www.instagram.com/poojahegde/'),
      );
      expect(payload.isInstagramProfile, isTrue);
      expect(payload.displayTitle, 'Instagram Profile');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            groupControllerProvider.overrideWithValue(_StubGroupController()),
            chatControllerProvider.overrideWithValue(_StubChatController()),
          ],
          child: MaterialApp(
            home: ShareUploadScreen(payload: payload),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Open Instagram Profile Downloader'), findsOneWidget);
    });
  });
}
