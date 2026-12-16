import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_handler/share_handler.dart';
import 'package:worship_chat/common/utils/share_intent_service.dart';
import 'package:worship_chat/common/utils/social_media_link_extractor.dart';
import 'package:worship_chat/common/widgets/social_link_import_sheet.dart';
import 'package:worship_chat/features/auth/controller/auth_controller.dart';
import 'package:worship_chat/features/chat/controller/chat_controller.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/features/group/controller/group_gallery_controller.dart';
import 'package:worship_chat/features/group/repository/group_gallery_repository.dart';
import 'package:worship_chat/features/group/screens/group_gallery_screen.dart';
import 'package:worship_chat/features/share/screens/share_upload_screen.dart';
import 'package:worship_chat/models/chat_contact.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_gallery_image.dart';
import 'package:worship_chat/models/user_model.dart';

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

ResponseBody _jsonResponse(Object payload, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

ResponseBody _htmlResponse(String html, {int statusCode = 200}) {
  return ResponseBody.fromString(
    html,
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['text/html; charset=utf-8'],
    },
  );
}

ResponseBody _bytesResponse(
  List<int> bytes, {
  required String contentType,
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

// ── Repository & Widget Fakes ────────────────────────────────────────────────

class _FakeAuthUser extends Fake implements User {
  @override
  String get uid => 'user_123';
}

class _FakeAuth extends Fake implements FirebaseAuth {
  final _user = _FakeAuthUser();
  @override
  User? get currentUser => _user;
}

// ignore: subtype_of_sealed_class
class _FakeGalleryDoc extends Fake implements DocumentReference<Map<String, dynamic>> {
  final List<Map<String, dynamic>> savedDocs;
  _FakeGalleryDoc(this.savedDocs);

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async {
    savedDocs.add(Map<String, dynamic>.from(data));
  }
}

// ignore: subtype_of_sealed_class
class _FakeGallerySubCollection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  final List<Map<String, dynamic>> savedDocs;
  _FakeGallerySubCollection(this.savedDocs);

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _FakeGalleryDoc(savedDocs);
}

// ignore: subtype_of_sealed_class
class _FakeGroupDoc extends Fake implements DocumentReference<Map<String, dynamic>> {
  final List<Map<String, dynamic>> savedDocs;
  final List<Map<String, dynamic>> groupUpdates;
  _FakeGroupDoc(this.savedDocs, this.groupUpdates);

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _FakeGallerySubCollection(savedDocs);

  @override
  Future<void> update(Map<Object, Object?> data) async {
    groupUpdates.add(Map<String, dynamic>.from(data));
  }

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async {
    groupUpdates.add(Map<String, dynamic>.from(data));
  }
}

// ignore: subtype_of_sealed_class
class _FakeGroupsCollection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  final List<Map<String, dynamic>> savedDocs;
  final List<Map<String, dynamic>> groupUpdates;
  _FakeGroupsCollection(this.savedDocs, this.groupUpdates);

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _FakeGroupDoc(savedDocs, groupUpdates);
}

// ignore: subtype_of_sealed_class
class _FakeFirestore extends Fake implements FirebaseFirestore {
  final List<Map<String, dynamic>> savedGalleryDocs = [];
  final List<Map<String, dynamic>> groupUpdates = [];

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _FakeGroupsCollection(savedGalleryDocs, groupUpdates);
}

class _FakeGroupController implements GroupController {
  final List<GroupModel> groups;
  _FakeGroupController(this.groups);

  @override
  Stream<List<GroupModel>> chatGroups() => Stream.value(groups);

  @override
  Stream<List<GroupModel>> getQueenPoojaStream() => Stream.value(groups);

  @override
  Stream<List<GroupModel>> getQueenRashmikaStream() => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeChatController implements ChatController {
  @override
  Stream<List<ChatContact>> chatContacts() => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _RecordingGalleryController extends GroupGalleryController {
  List<ExtractedMediaItem>? lastUploadedItems;
  String? lastUploadedGroupId;
  String? lastCaption;

  _RecordingGalleryController()
      : super(
          repository: GroupGalleryRepository(
            firestore: _FakeFirestore(),
            auth: _FakeAuth(),
          ),
        );

  @override
  Stream<List<GroupGalleryImage>> getGalleryStream(String groupId) =>
      Stream.value(const []);

  @override
  Future<({int photosUploaded, int videosUploaded})> uploadExtractedMedia({
    required String groupId,
    required List<ExtractedMediaItem> items,
    required String uploaderName,
    String? caption,
    SocialMediaLinkExtractor? extractor,
    void Function(int completed, int total)? onProgress,
    void Function(String phase)? onPhase,
  }) async {
    lastUploadedGroupId = groupId;
    lastUploadedItems = List.of(items);
    lastCaption = caption;
    final photos = items.where((i) => !i.isVideo).length;
    final videos = items.where((i) => i.isVideo).length;
    onProgress?.call(items.length, items.length);
    return (photosUploaded: photos, videosUploaded: videos);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SocialMediaLinkExtractor Unit Tests', () {
    test('extractFirstUrlFromText strips caption text and trailing punctuation cleanly', () {
      expect(
        SocialMediaLinkExtractor.extractFirstUrlFromText(
          'Look at this post! (https://www.instagram.com/p/C8xYz99Ab/?igsh=1234).',
        ),
        'https://www.instagram.com/p/C8xYz99Ab/?igsh=1234',
      );
      expect(
        SocialMediaLinkExtractor.extractFirstUrlFromText('Just plain caption'),
        isNull,
      );
    });

    test('classifyUrl and upgradeMediaUrlQuality handle major platforms', () {
      expect(
        SocialMediaLinkExtractor.classifyUrl(
          'https://www.instagram.com/reel/Cx123/',
        ),
        SocialMediaSource.instagram,
      );
      expect(
        SocialMediaLinkExtractor.classifyUrl(
          'https://x.com/pooja/status/123456',
        ),
        SocialMediaSource.xTwitter,
      );
      expect(
        SocialMediaLinkExtractor.classifyUrl(
          'https://cdn.example.com/photo.jpg',
        ),
        SocialMediaSource.directMedia,
      );
      expect(
        SocialMediaLinkExtractor.upgradeMediaUrlQuality(
          'https://pbs.twimg.com/media/Abc123?format=jpg&name=small',
        ),
        'https://pbs.twimg.com/media/Abc123?format=jpg&name=orig',
      );
      expect(
        SocialMediaLinkExtractor.upgradeMediaUrlQuality(
          'https://i.pinimg.com/564x/aa/bb/cc.jpg',
        ),
        'https://i.pinimg.com/originals/aa/bb/cc.jpg',
      );
    });

    test('parseInstagramHtml extracts multi-slide carousel photos and videos from embedded JSON while stripping UI assets', () {
      const html = '''
      <html>
        <head>
          <meta property="og:description" content="Queen evening saree look" />
        </head>
        <body>
          <img class="ProfileAvatar" src="https://static.cdninstagram.com/rsrc.php/v3/avatar.png" />
          <script>
            window.__data = {
              "shortcode_media": {
                "edge_media_to_caption": {"edges": [{"node": {"text": "Royal gala night"}}]},
                "edge_sidecar_to_children": {
                  "edges": [
                    {
                      "node": {
                        "is_video": false,
                        "dimensions": {"width": 1080, "height": 1350},
                        "display_resources": [
                          {"src": "https://scontent.cdninstagram.com/v/slide1_640.jpg?ig_cache_key=k1", "config_width": 640},
                          {"src": "https://scontent.cdninstagram.com/v/slide1_1080.jpg?ig_cache_key=k1", "config_width": 1080}
                        ]
                      }
                    },
                    {
                      "node": {
                        "is_video": true,
                        "dimensions": {"width": 1080, "height": 1920},
                        "display_url": "https://scontent.cdninstagram.com/v/slide2_poster.jpg?ig_cache_key=k2_thumb",
                        "video_url": "https://scontent.cdninstagram.com/v/slide2_clip.mp4?ig_cache_key=k2"
                      }
                    }
                  ]
                }
              }
            };
          </script>
        </body>
      </html>
      ''';

      final res = SocialMediaLinkExtractor.parseInstagramHtml(
        html,
        sourceUrl: 'https://www.instagram.com/p/C8abc/',
      );

      expect(res.source, SocialMediaSource.instagram);
      expect(res.caption, 'Royal gala night');
      expect(res.items.length, 2);
      expect(res.items[0].isVideo, isFalse);
      expect(res.items[0].url, contains('slide1_1080.jpg'));
      expect(res.items[0].width, 1080);
      expect(res.items[1].isVideo, isTrue);
      expect(res.items[1].url, contains('slide2_clip.mp4'));
      expect(res.items[1].thumbnailUrl, contains('slide2_poster.jpg'));
    });

    test('extractFromUrl extracts X/Twitter multi-photo and video carousel via fxtwitter JSON', () async {
      final dio = Dio();
      dio.httpClientAdapter = _RouteMockAdapter((options) {
        if (options.uri.host == 'api.fxtwitter.com') {
          return _jsonResponse({
            'tweet': {
              'text': 'Stage stills',
              'media': {
                'all': [
                  {
                    'type': 'photo',
                    'url': 'https://pbs.twimg.com/media/One.jpg?name=medium',
                    'width': 1200,
                    'height': 1500,
                  },
                  {
                    'type': 'video',
                    'url': 'https://video.twimg.com/ext_tw_video/clip.mp4',
                    'thumbnail_url': 'https://pbs.twimg.com/ext_tw_video_thumb/thumb.jpg',
                    'width': 720,
                    'height': 1280,
                  },
                ],
              },
            },
          });
        }
        return _htmlResponse('', statusCode: 404);
      });

      final extractor = SocialMediaLinkExtractor(dio: dio);
      final res = await extractor.extractFromUrl(
        'Check this out https://x.com/user/status/99887766',
      );

      expect(res.source, SocialMediaSource.xTwitter);
      expect(res.caption, 'Stage stills');
      expect(res.items.length, 2);
      expect(res.items[0].url, 'https://pbs.twimg.com/media/One.jpg?name=orig');
      expect(res.items[1].isVideo, isTrue);
      expect(res.items[1].url, 'https://video.twimg.com/ext_tw_video/clip.mp4');
    });

    test('extractFromUrl flags Instagram login wall cleanly with requiresLoginOrWebView', () async {
      final dio = Dio();
      dio.httpClientAdapter = _RouteMockAdapter((options) {
        return _htmlResponse(
          '<html><title>Login • Instagram</title><body>Log in to Instagram via accounts/login</body></html>',
        );
      });

      final extractor = SocialMediaLinkExtractor(dio: dio);
      final res = await extractor.extractFromUrl(
        'https://www.instagram.com/p/C9private/',
      );

      expect(res.hasMedia, isFalse);
      expect(res.requiresLoginOrWebView, isTrue);
    });

    test('extractFromUrl extracts Reddit multi-image gallery JSON', () async {
      final dio = Dio();
      dio.httpClientAdapter = _RouteMockAdapter((options) {
        if (options.uri.path.endsWith('.json')) {
          return _jsonResponse([
            {
              'data': {
                'children': [
                  {
                    'data': {
                      'title': 'Album Title',
                      'gallery_data': {
                        'items': [
                          {'media_id': 'm1'},
                          {'media_id': 'm2'},
                        ],
                      },
                      'media_metadata': {
                        'm1': {
                          's': {'u': 'https://i.redd.it/one.jpg', 'x': 1000, 'y': 1400},
                        },
                        'm2': {
                          's': {'mp4': 'https://v.redd.it/two.mp4', 'u': 'https://i.redd.it/poster.jpg'},
                        },
                      },
                    },
                  },
                ],
              },
            },
          ]);
        }
        return _htmlResponse('', statusCode: 404);
      });

      final extractor = SocialMediaLinkExtractor(dio: dio);
      final res = await extractor.extractFromUrl(
        'https://www.reddit.com/r/pics/comments/abc123/post/',
      );

      expect(res.source, SocialMediaSource.reddit);
      expect(res.caption, 'Album Title');
      expect(res.items.length, 2);
      expect(res.items[0].url, 'https://i.redd.it/one.jpg');
      expect(res.items[1].isVideo, isTrue);
      expect(res.items[1].url, 'https://v.redd.it/two.mp4');
    });
  });

  group('Cloudinary Gallery Upload Integration Tests', () {
    test('uploadExtractedMedia downloads media, uploads to Cloudinary, falls back to remote URL ingest, and writes Cloudinary links to gallery', () async {
      final tempDir = Directory.systemTemp.createTempSync('social_dl_test_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final dio = Dio();
      dio.httpClientAdapter = _RouteMockAdapter((options) {
        if (options.uri.toString().contains('ok_photo')) {
          return _bytesResponse([0xFF, 0xD8, 0xFF, 0xE0], contentType: 'image/jpeg');
        }
        if (options.uri.toString().contains('ok_video')) {
          return _bytesResponse([0x00, 0x00, 0x00, 0x20, 0x66, 0x74, 0x79, 0x70], contentType: 'video/mp4');
        }
        return _htmlResponse('blocked locally', statusCode: 403);
      });

      final firestore = _FakeFirestore();
      final repo = GroupGalleryRepository(
        firestore: firestore,
        auth: _FakeAuth(),
        imageUploader: (file, type, {onProgress}) async {
          onProgress?.call(10, 10);
          return 'https://res.cloudinary.com/debeuo9x0/image/upload/v1/local_photo.jpg';
        },
        videoUploader: (file, type, {onProgress}) async {
          onProgress?.call(20, 20);
          return 'https://res.cloudinary.com/debeuo9x0/video/upload/v1/local_video.mp4';
        },
        remoteUrlUploader: (remoteUrl, {resourceType = 'auto'}) async {
          if (remoteUrl.contains('remote_photo')) {
            return 'https://res.cloudinary.com/debeuo9x0/image/upload/v1/edge_remote_photo.jpg';
          }
          return null;
        },
      );

      final result = await repo.uploadExtractedMedia(
        groupId: 'grp_pooja',
        uploaderName: 'Tester',
        caption: 'Instagram Post',
        extractor: SocialMediaLinkExtractor(dio: dio),
        items: const [
          ExtractedMediaItem(
            id: '1',
            url: 'https://scontent.cdninstagram.com/ok_photo.jpg',
            isVideo: false,
            sourceName: 'Instagram',
          ),
          ExtractedMediaItem(
            id: '2',
            url: 'https://scontent.cdninstagram.com/ok_video.mp4',
            isVideo: true,
            sourceName: 'Instagram',
          ),
          ExtractedMediaItem(
            id: '3',
            url: 'https://cdn.example.com/remote_photo.jpg',
            isVideo: false,
            sourceName: 'Web',
          ),
        ],
      );

      expect(result.photosUploaded, 2);
      expect(result.videosUploaded, 1);
      expect(firestore.savedGalleryDocs.length, 3);
      expect(
        firestore.savedGalleryDocs.map((d) => d['imageUrl']),
        containsAll([
          'https://res.cloudinary.com/debeuo9x0/image/upload/v1/local_photo.jpg',
          'https://res.cloudinary.com/debeuo9x0/video/upload/v1/local_video.mp4',
          'https://res.cloudinary.com/debeuo9x0/image/upload/v1/edge_remote_photo.jpg',
        ]),
      );
    });
  });

  group('UI Tests for Shared Link & In-Gallery Import', () {
    test('SharedPayload classifies Instagram links cleanly', () {
      final media = SharedMedia(
        content: 'Look! https://www.instagram.com/p/C8xyz/?igsh=123',
      );
      final payload = extractSharedPayload(media);
      expect(payload.isInstagram, isTrue);
      expect(payload.hasExtractableMediaLink, isTrue);
      expect(payload.displayTitle, 'Instagram Post');
      expect(payload.extractedUrl, 'https://www.instagram.com/p/C8xyz/?igsh=123');
    });

    testWidgets('ShareUploadScreen extracts Instagram carousel slides, lets user toggle selection, and uploads via Cloudinary to selected Gallery', (tester) async {
      final groupModel = GroupModel(
        senderId: 'u1',
        name: 'Pooja',
        groupId: 'grp_main_pooja',
        lastMessage: '',
        groupPic: '',
        membersUid: const ['user_123'],
        timeSent: DateTime.now(),
        fcmTokens: const [],
        unseenMessages: const {},
        position: 'Queen',
        family: 'Main',
      );
      final galleryController = _RecordingGalleryController();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            groupControllerProvider.overrideWithValue(
              _FakeGroupController([groupModel]),
            ),
            chatControllerProvider.overrideWithValue(_FakeChatController()),
            groupGalleryControllerProvider.overrideWithValue(galleryController),
            userDataAuthProvider.overrideWith(
              (ref) async => UserModel(
                name: 'Devotee',
                userName: 'devotee',
                uid: 'user_123',
                profilePic: '',
                isOnline: true,
                email: 'devotee@example.com',
                groupId: const ['grp_main_pooja'],
              ),
            ),
          ],
          child: MaterialApp(
            home: ShareUploadScreen(
              payload: const SharedPayload(
                text: 'https://www.instagram.com/p/TestPost1/',
                type: SharedPayloadType.text,
              ),
              homeScreenBuilder: () => const Scaffold(body: Text('HomeRoot')),
              groupGalleryScreenBuilder: (group, _) =>
                  Scaffold(body: Text('OpenedGallery:${group.groupId}')),
              linkExtractorOverride: (url) async => const SocialLinkExtractionResult(
                sourceUrl: 'https://www.instagram.com/p/TestPost1/',
                source: SocialMediaSource.instagram,
                caption: 'Red saree look',
                items: [
                  ExtractedMediaItem(
                    id: 'slide_1',
                    url: 'https://cdn.example.com/slide_1.jpg',
                    sourceName: 'Instagram',
                  ),
                  ExtractedMediaItem(
                    id: 'slide_2',
                    url: 'https://cdn.example.com/slide_2.mp4',
                    isVideo: true,
                    sourceName: 'Instagram',
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('INSTAGRAM'), findsOneWidget);
      expect(find.text('2 of 2 slides ready for Cloudinary Gallery'), findsOneWidget);
      expect(find.text('Share Destination:'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('group_tile_grp_main_pooja')));
      await tester.pumpAndSettle();

      expect(find.text('Upload 2 extracted items to Gallery'), findsOneWidget);

      await tester.tap(find.text('Upload 2 extracted items to Gallery'));
      await tester.pumpAndSettle();

      expect(galleryController.lastUploadedGroupId, 'grp_main_pooja');
      expect(galleryController.lastUploadedItems?.length, 2);
      expect(galleryController.lastCaption, 'Red saree look');
      expect(find.text('OpenedGallery:grp_main_pooja'), findsOneWidget);
    });

    testWidgets('ShareUploadScreen shows login-wall recovery Retry action when automatic extraction requires login', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            groupControllerProvider.overrideWithValue(_FakeGroupController(const [])),
            chatControllerProvider.overrideWithValue(_FakeChatController()),
          ],
          child: MaterialApp(
            home: ShareUploadScreen(
              payload: const SharedPayload(
                text: 'https://www.instagram.com/p/PrivatePost/',
                type: SharedPayloadType.text,
              ),
              linkExtractorOverride: (url) async => const SocialLinkExtractionResult(
                sourceUrl: 'https://www.instagram.com/p/PrivatePost/',
                source: SocialMediaSource.instagram,
                requiresLoginOrWebView: true,
                errorMessage: 'Instagram asked for login to load full slides.',
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('INSTAGRAM'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('SocialLinkImportSheet extracts link media and invokes upload callback on confirmation', (tester) async {
      List<ExtractedMediaItem>? imported;
      String? importedCaption;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SocialLinkImportSheet(
              accentColor: Colors.amber,
              groupName: 'Main Pooja',
              initialUrl: 'https://www.instagram.com/p/TestSheet1/',
              extractOverride: (url) async => const SocialLinkExtractionResult(
                sourceUrl: 'https://www.instagram.com/p/TestSheet1/',
                source: SocialMediaSource.instagram,
                caption: 'Evening glow',
                items: [
                  ExtractedMediaItem(
                    id: 'a1',
                    url: 'https://cdn.example.com/a1.jpg',
                    width: 1080,
                    height: 1350,
                    sourceName: 'Instagram',
                  ),
                ],
              ),
              onImportConfirmed: (selected, caption) async {
                imported = selected;
                importedCaption = caption;
              },
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('1 media found (Instagram)'), findsOneWidget);
      expect(find.text('Upload 1 Item to Gallery via Cloudinary'), findsOneWidget);

      await tester.tap(find.text('Upload 1 Item to Gallery via Cloudinary'));
      await tester.pumpAndSettle();

      expect(imported?.length, 1);
      expect(imported?.single.url, 'https://cdn.example.com/a1.jpg');
      expect(importedCaption, 'Evening glow');
    });

    testWidgets('GroupGalleryScreen shows Import Link AppBar icon button cleanly', (tester) async {
      final controller = _RecordingGalleryController();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            groupGalleryControllerProvider.overrideWithValue(controller),
          ],
          child: const MaterialApp(
            home: GroupGalleryScreen(
              groupId: 'grp_test',
              groupName: 'Queen Pooja',
              accentColor: Colors.amber,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('gallery_import_link_button')), findsOneWidget);
    });
  });
}
