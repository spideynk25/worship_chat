import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';
import 'package:worship_chat/features/assistant/screens/ai_assistant_screen.dart';
import 'package:worship_chat/features/assistant/services/ai_action_parser.dart';
import 'package:worship_chat/features/assistant/services/ai_assistant_service.dart';
import 'package:worship_chat/features/assistant/services/ai_context_service.dart';
import 'package:worship_chat/features/assistant/services/ai_media_service.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_media_widgets.dart';
import 'package:worship_chat/models/chat_contact.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_chat_message_model.dart';
import 'package:worship_chat/models/one_to_one_message_model.dart';
import 'package:worship_chat/models/user_model.dart';

class _MockHttpAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;
  _MockHttpAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

// Firestore interfaces are replaced with isolated local test doubles.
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
  Map<String, dynamic>? data() =>
      _data == null ? null : Map<String, dynamic>.from(_data);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _FakeQueryDocSnapshot
    implements QueryDocumentSnapshot<Map<String, dynamic>> {
  _FakeQueryDocSnapshot(this._id, this._data, this._ref);
  final String _id;
  final Map<String, dynamic> _data;
  final DocumentReference<Map<String, dynamic>> _ref;

  @override
  String get id => _id;

  @override
  bool get exists => true;

  @override
  DocumentReference<Map<String, dynamic>> get reference => _ref;

  @override
  Map<String, dynamic> data() => Map<String, dynamic>.from(_data);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeQuerySnapshot implements QuerySnapshot<Map<String, dynamic>> {
  _FakeQuerySnapshot(this._docs);
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> _docs;

  @override
  List<QueryDocumentSnapshot<Map<String, dynamic>>> get docs => _docs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _FakeDocRef implements DocumentReference<Map<String, dynamic>> {
  _FakeDocRef(this.pathKey, this.store);
  final String pathKey;
  final _FakeFirestore store;

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async =>
      _FakeDocSnapshot(pathKey.split('/').last, store.docs[pathKey]);

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _FakeCollection('$pathKey/$path', store);

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async {
    store.docs[pathKey] = Map<String, dynamic>.from(data);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _FakeCollection implements CollectionReference<Map<String, dynamic>> {
  _FakeCollection(
    this.pathKey,
    this.store, {
    this.filterField,
    this.filterEquals,
    this.arrayContainsValue,
    this.orderByField,
    this.descending = false,
    this.limitCount,
  });

  final String pathKey;
  final _FakeFirestore store;
  final String? filterField;
  final Object? filterEquals;
  final Object? arrayContainsValue;
  final String? orderByField;
  final bool descending;
  final int? limitCount;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) {
    final id = path ?? 'doc_${store.docs.length}';
    return _FakeDocRef('$pathKey/$id', store);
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
  }) {
    return _FakeCollection(
      pathKey,
      store,
      filterField: field.toString(),
      filterEquals: isEqualTo,
      arrayContainsValue: arrayContains,
      orderByField: orderByField,
      descending: descending,
      limitCount: limitCount,
    );
  }

  @override
  Query<Map<String, dynamic>> orderBy(
    Object field, {
    bool descending = false,
  }) {
    return _FakeCollection(
      pathKey,
      store,
      filterField: filterField,
      filterEquals: filterEquals,
      arrayContainsValue: arrayContainsValue,
      orderByField: field.toString(),
      descending: descending,
      limitCount: limitCount,
    );
  }

  @override
  Query<Map<String, dynamic>> limit(int limit) {
    return _FakeCollection(
      pathKey,
      store,
      filterField: filterField,
      filterEquals: filterEquals,
      arrayContainsValue: arrayContainsValue,
      orderByField: orderByField,
      descending: descending,
      limitCount: limit,
    );
  }

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    final prefix = '$pathKey/';
    final rows = <({String id, String key, Map<String, dynamic> data})>[];
    store.docs.forEach((key, val) {
      if (key.startsWith(prefix) && !key.substring(prefix.length).contains('/')) {
        if (filterField != null && filterEquals != null) {
          if (val[filterField] != filterEquals) return;
        }
        if (filterField != null && arrayContainsValue != null) {
          final arr = val[filterField];
          if (arr is! List || !arr.contains(arrayContainsValue)) return;
        }
        rows.add((
          id: key.substring(prefix.length),
          key: key,
          data: val,
        ));
      }
    });

    if (orderByField != null) {
      rows.sort((a, b) {
        final av = a.data[orderByField];
        final bv = b.data[orderByField];
        if (av is Comparable && bv is Comparable) {
          final cmp = av.compareTo(bv);
          return descending ? -cmp : cmp;
        }
        return 0;
      });
    }

    final limited = limitCount != null ? rows.take(limitCount!) : rows;
    return _FakeQuerySnapshot(
      limited
          .map(
            (r) => _FakeQueryDocSnapshot(
              r.id,
              r.data,
              _FakeDocRef(r.key, store),
            ),
          )
          .toList(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFirestore implements FirebaseFirestore {
  final Map<String, Map<String, dynamic>> docs = {};

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _FakeCollection(collectionPath, this);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 1x1 transparent PNG bytes
  final validPngBytes = Uint8List.fromList(const [
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
    0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
    0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
    0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
  ]);

  group('AiChatMediaAttachment & AiActionParser', () {
    test('AiChatMessage round-trips media attachments cleanly via JSON', () {
      final msg = AiChatMessage(
        id: 'm1',
        role: 'assistant',
        content: 'Here is your sanctuary art.',
        createdAt: DateTime(2026, 12, 7, 19, 10),
        attachments: const [
          AiChatMediaAttachment(
            id: 'att1',
            imageUrl: 'https://res.cloudinary.com/debeuo9x0/image/upload/art.png',
            sourceType: AiMediaSourceType.generated,
            sourceLabel: 'Created by Sakura',
            caption: 'Golden temple lotus',
            prompt: 'golden temple lotus',
          ),
          AiChatMediaAttachment(
            id: 'att2',
            imageUrl: 'asset:assets/images/sakura_avatar.jpg',
            sourceType: AiMediaSourceType.companionAvatar,
            sourceLabel: 'Sakura Avatar',
          ),
        ],
      );

      final restored = AiChatMessage.fromJson(msg.toJson());
      expect(restored.hasAttachments, isTrue);
      expect(restored.attachments, hasLength(2));
      expect(restored.attachments[0].sourceType, AiMediaSourceType.generated);
      expect(restored.attachments[0].isRemote, isTrue);
      expect(restored.attachments[0].prompt, 'golden temple lotus');
      expect(restored.attachments[1].isAsset, isTrue);
      expect(restored.attachments[1].sourceLabel, 'Sakura Avatar');
    });

    test('AiActionParser parses all 4 AI image tags and aliases cleanly', () {
      const reply = '''
Sending them right now!
<action>{"type":"generate_image","prompt":"glowing lotus sanctuary","caption":"Lotus Art"}</action>
<action>{"type":"send_gallery_image","groupName":"Queen Pooja","pick":"random","count":2}</action>
<media>{"type":"send_chat_image","targetName":"Rahul","chatType":"direct","pick":"latest"}</media>
<image>{"type":"send_profile_pic","targetType":"group","name":"Queen Rashmika"}</image>
''';

      final parsed = AiActionParser.parse(reply, messageIdPrefix: 'msg_media');
      expect(parsed.visibleText, 'Sending them right now!');
      expect(parsed.actions, isEmpty);
      expect(parsed.mediaRequests, hasLength(4));

      expect(parsed.mediaRequests[0].type, AiMediaRequestType.generateImage);
      expect(parsed.mediaRequests[0].prompt, 'glowing lotus sanctuary');
      expect(parsed.mediaRequests[0].caption, 'Lotus Art');

      expect(parsed.mediaRequests[1].type, AiMediaRequestType.galleryImage);
      expect(parsed.mediaRequests[1].targetName, 'Queen Pooja');
      expect(parsed.mediaRequests[1].pick, AiMediaPickStrategy.random);
      expect(parsed.mediaRequests[1].count, 2);

      expect(parsed.mediaRequests[2].type, AiMediaRequestType.chatImage);
      expect(parsed.mediaRequests[2].targetName, 'Rahul');
      expect(parsed.mediaRequests[2].targetType, 'direct');

      expect(parsed.mediaRequests[3].type, AiMediaRequestType.profilePic);
      expect(parsed.mediaRequests[3].targetType, 'group');
      expect(parsed.mediaRequests[3].targetName, 'Queen Rashmika');
    });

    test('AiActionParser does not leak raw tag when LLM sends only an image tag', () {
      const reply =
          '<action>{"type":"generate_image","prompt":"golden sunset shrine"}</action>';
      final parsed = AiActionParser.parse(reply, messageIdPrefix: 'only_tag');
      expect(parsed.visibleText, '');
      expect(parsed.mediaRequests, hasLength(1));
      expect(parsed.mediaRequests.first.prompt, 'golden sunset shrine');
    });
  });

  group('AiMediaIntentResolver', () {
    final snapshot = AiAppContextSnapshot(
      userName: 'Nandha',
      userProfilePic: 'https://example.com/me.jpg',
      groups: [
        GroupModel(
          senderId: 'u1',
          name: 'Pooja',
          groupId: 'g_pooja',
          lastMessage: '',
          groupPic: 'https://example.com/pooja_dp.jpg',
          membersUid: const ['u1'],
          fcmTokens: const [],
          unseenMessages: const {},
          position: 'Queen',
          queendom: 'Queen Pooja',
          galleryCount: 25,
        ),
        GroupModel(
          senderId: 'u1',
          name: 'Kajal',
          groupId: 'g_kajal',
          lastMessage: '',
          groupPic: 'https://example.com/kajal_dp.jpg',
          membersUid: const ['u1'],
          fcmTokens: const [],
          unseenMessages: const {},
          position: 'Dark Angel',
          queendom: 'Queen Pooja',
          galleryCount: 8,
        ),
      ],
      directContacts: [
        ChatContact(
          name: 'Rahul',
          profilePic: 'https://example.com/rahul_dp.jpg',
          uid: 'u_rahul',
          timeSent: DateTime(2026, 12, 7),
          lastMessage: 'Hi',
          fcmToken: '',
          unseenCount: false,
          chatBackgroundUrl: '',
        ),
      ],
    );

    test('detects create, gallery, chat, and user+group profile pic prompts', () {
      final createReqs = AiMediaIntentResolver.inferFromUserPrompt(
        'Sakura, create an image of cherry blossoms over a temple',
        character: AiCharacterId.sakura,
        snapshot: snapshot,
      );
      expect(createReqs, hasLength(1));
      expect(createReqs.first.type, AiMediaRequestType.generateImage);
      expect(
        createReqs.first.prompt,
        contains('cherry blossoms over a temple'),
      );

      final galleryReqs = AiMediaIntentResolver.inferFromUserPrompt(
        'Send 2 random photos from Queen Pooja gallery',
        character: AiCharacterId.sakura,
        snapshot: snapshot,
      );
      expect(galleryReqs, hasLength(1));
      expect(galleryReqs.first.type, AiMediaRequestType.galleryImage);
      expect(galleryReqs.first.targetName, 'Queen Pooja');
      expect(galleryReqs.first.pick, AiMediaPickStrategy.random);
      expect(galleryReqs.first.count, 2);

      final chatReqs = AiMediaIntentResolver.inferFromUserPrompt(
        'Take the latest photo from Rahul chat',
        character: AiCharacterId.sakura,
        snapshot: snapshot,
      );
      expect(chatReqs, hasLength(1));
      expect(chatReqs.first.type, AiMediaRequestType.chatImage);
      expect(chatReqs.first.targetName, 'Rahul');
      expect(chatReqs.first.targetType, 'direct');

      final bothProfileReqs = AiMediaIntentResolver.inferFromUserPrompt(
        'Send profile pics of user and groups',
        character: AiCharacterId.sakura,
        snapshot: snapshot,
      );
      expect(bothProfileReqs, hasLength(2));
      expect(bothProfileReqs[0].type, AiMediaRequestType.profilePic);
      expect(bothProfileReqs[0].targetType, 'self');
      expect(bothProfileReqs[1].type, AiMediaRequestType.profilePic);
      expect(bothProfileReqs[1].targetType, 'group');
    });

    test('never triggers image requests on factual photo-count questions', () {
      for (final q in const [
        'How many photos does Queen Pooja have?',
        'Total gallery photos across the app?',
        'Which groups have zero photos?',
        'Open photo counts screen',
      ]) {
        final reqs = AiMediaIntentResolver.inferFromUserPrompt(
          q,
          character: AiCharacterId.sakura,
          snapshot: snapshot,
        );
        expect(reqs, isEmpty, reason: 'Query "$q" should not trigger image fetch');
      }
    });
  });

  group('AiMediaService', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('ai_media_service_test_');
    });

    tearDown(() async {
      await Hive.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('generates image via Gradio SSE, persists locally, and uploads to Cloudinary',
        () async {
      final dio = Dio();
      dio.httpClientAdapter = _MockHttpAdapter((options) async {
        final path = options.uri.toString();
        if (options.method == 'POST' && path.endsWith('/gradio_api/call/infer')) {
          return ResponseBody.fromString(
            jsonEncode({'event_id': 'evt_123'}),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        }
        if (path.endsWith('/gradio_api/call/infer/evt_123')) {
          return ResponseBody.fromString(
            'event: complete\ndata: [{"url": "${options.uri.scheme}://${options.uri.host}/gradio_api/file=/tmp/out.png"}]\n\n',
            200,
            headers: {
              Headers.contentTypeHeader: ['text/event-stream'],
            },
          );
        }
        if (path.contains('/gradio_api/file=/tmp/out.png')) {
          return ResponseBody.fromBytes(
            validPngBytes,
            200,
            headers: {
              Headers.contentTypeHeader: ['image/png'],
            },
          );
        }
        return ResponseBody.fromString('Not found', 404);
      });

      File? uploadedFile;
      final service = AiMediaService(
        dio: dio,
        generatedDirProvider: () async => tempDir,
        cloudinaryUploader: (file, type) async {
          uploadedFile = file;
          expect(type, 'ai_generated');
          return 'https://res.cloudinary.com/debeuo9x0/image/upload/v1/ai_lotus.png';
        },
      );

      final result = await service.resolveRequests(
        requests: const [
          AiMediaRequest(
            type: AiMediaRequestType.generateImage,
            prompt: 'glowing lotus temple at twilight',
          ),
        ],
        snapshot: const AiAppContextSnapshot(),
        settings: const AiAssistantSettings(character: AiCharacterId.sakura),
      );

      expect(result.notes, isEmpty);
      expect(result.attachments, hasLength(1));
      final att = result.attachments.first;
      expect(
        att.imageUrl,
        'https://res.cloudinary.com/debeuo9x0/image/upload/v1/ai_lotus.png',
      );
      expect(att.sourceType, AiMediaSourceType.generated);
      expect(att.sourceLabel, 'Created by Sakura');
      expect(uploadedFile, isNotNull);
      expect(uploadedFile!.existsSync(), isTrue);
    });

    test('falls back to local generated image file if Cloudinary upload returns null',
        () async {
      final dio = Dio();
      dio.httpClientAdapter = _MockHttpAdapter((options) async {
        final path = options.uri.toString();
        if (options.method == 'POST' && path.endsWith('/gradio_api/call/infer')) {
          return ResponseBody.fromString(
            jsonEncode({'event_id': 'evt_local'}),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        }
        if (path.endsWith('/gradio_api/call/infer/evt_local')) {
          return ResponseBody.fromString(
            'event: complete\ndata: [{"url": "data:image/png;base64,${base64Encode(validPngBytes)}"}]\n\n',
            200,
          );
        }
        return ResponseBody.fromString('Not found', 404);
      });

      final service = AiMediaService(
        dio: dio,
        generatedDirProvider: () async => tempDir,
        cloudinaryUploader: (_, _) async => null,
      );

      final result = await service.resolveRequests(
        requests: const [
          AiMediaRequest(
            type: AiMediaRequestType.generateImage,
            prompt: 'moonlit royal lantern garden',
          ),
        ],
        snapshot: const AiAppContextSnapshot(),
        settings: const AiAssistantSettings(),
      );

      expect(result.attachments, hasLength(1));
      expect(result.attachments.first.isLocalFile, isTrue);
      expect(File(result.attachments.first.imageUrl).existsSync(), isTrue);
    });

    test('falls back to secondary Gradio Space when primary endpoint returns 503',
        () async {
      final visitedHosts = <String>[];
      final dio = Dio();
      dio.httpClientAdapter = _MockHttpAdapter((options) async {
        visitedHosts.add(options.uri.host);
        if (options.uri.host.contains('black-forest-labs')) {
          return ResponseBody.fromString('Service busy', 503);
        }
        final path = options.uri.toString();
        if (options.method == 'POST' && path.endsWith('/gradio_api/call/infer')) {
          return ResponseBody.fromString(
            jsonEncode({'event_id': 'evt_fallback'}),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        }
        if (path.endsWith('/gradio_api/call/infer/evt_fallback')) {
          return ResponseBody.fromString(
            'event: complete\ndata: [{"url": "data:image/png;base64,${base64Encode(validPngBytes)}"}]\n\n',
            200,
          );
        }
        return ResponseBody.fromString('Not found', 404);
      });

      final service = AiMediaService(
        dio: dio,
        generatedDirProvider: () async => tempDir,
        cloudinaryUploader: (_, _) async =>
            'https://res.cloudinary.com/debeuo9x0/image/upload/v1/fallback.png',
      );

      final result = await service.resolveRequests(
        requests: const [
          AiMediaRequest(
            type: AiMediaRequestType.generateImage,
            prompt: 'celestial moon crown',
          ),
        ],
        snapshot: const AiAppContextSnapshot(),
        settings: const AiAssistantSettings(),
      );

      expect(visitedHosts, contains('black-forest-labs-flux-1-schnell.hf.space'));
      expect(visitedHosts, contains('evalstate-flux1-schnell.hf.space'));
      expect(result.attachments, hasLength(1));
      expect(
        result.attachments.first.imageUrl,
        'https://res.cloudinary.com/debeuo9x0/image/upload/v1/fallback.png',
      );
    });

    test('resolves gallery images, group & roleplay & 1-to-1 chat images, and user & group profile pics',
        () async {
      Hive.init(tempDir.path);
      if (!Hive.isAdapterRegistered(UserModelAdapter().typeId)) {
        Hive.registerAdapter(UserModelAdapter());
      }
      final userBox = await Hive.openBox<UserModel>('userBox');
      await userBox.put(
        'currentUser',
        UserModel(
          uid: 'u_self',
          name: 'Nandha',
          userName: 'nandha_devotee',
          profilePic: 'https://cdn.example.com/self_dp.jpg',
        ),
      );
      final msgBox = await Hive.openBox('messages');
      await msgBox.put('g_pooja', [
        GroupChatMessageModel(
          senderId: 'roleplay',
          receiverIds: const ['u_self'],
          groupId: 'g_pooja',
          text: 'Royal evening blessing',
          messageType: 'roleplay',
          timeSent: DateTime(2026, 12, 7, 18, 0),
          messageId: 'gm_roleplay',
          fileMessageData: 'https://cdn.example.com/chat_roleplay.jpg',
          repliedMessage: '',
          repliedTo: '',
          repliedMessageType: 'text',
        ).toMap(),
      ]);

      final fakeDb = _FakeFirestore();
      // Group gallery images (includes one video that must be excluded)
      fakeDb.docs['groups/g_pooja/gallery/img_1'] = {
        'imageId': 'img_1',
        'groupId': 'g_pooja',
        'imageUrl': 'https://cdn.example.com/gal_pooja_1.jpg',
        'uploadedBy': 'u_self',
        'uploadedByName': 'Nandha',
        'uploadedAt': DateTime(2026, 12, 7, 12, 0).millisecondsSinceEpoch,
        'caption': 'Golden Throne',
        'mediaType': 'image',
      };
      fakeDb.docs['groups/g_pooja/gallery/vid_1'] = {
        'imageId': 'vid_1',
        'groupId': 'g_pooja',
        'imageUrl': 'https://cdn.example.com/gal_pooja_vid.mp4',
        'uploadedBy': 'u_self',
        'uploadedByName': 'Nandha',
        'uploadedAt': DateTime(2026, 12, 7, 13, 0).millisecondsSinceEpoch,
        'mediaType': 'video',
      };
      // Direct 1-to-1 chat image in Firestore
      fakeDb.docs['users/u_self/chats/u_rahul/messages/dm_1'] =
          OneToOneMessageModel(
        senderId: 'u_rahul',
        receiverId: 'u_self',
        text: '',
        messageType: 'image',
        timeSent: DateTime(2026, 12, 7, 17, 0),
        messageId: 'dm_1',
        fileMessageData: 'https://cdn.example.com/dm_rahul.jpg',
        repliedMessage: '',
        repliedTo: '',
        repliedMessageType: 'text',
      ).toMap();
      // Firestore users doc for non-contact lookup
      fakeDb.docs['users/u_anita'] = {
        'uid': 'u_anita',
        'name': 'Anita',
        'userName': 'anita_r',
        'profilePic': 'https://cdn.example.com/anita_dp.jpg',
      };

      final snapshot = AiAppContextSnapshot(
        userName: 'Nandha',
        userHandle: 'nandha_devotee',
        userProfilePic: 'https://cdn.example.com/self_dp.jpg',
        currentUserUid: 'u_self',
        groups: [
          GroupModel(
            senderId: 'u_self',
            name: 'Pooja',
            groupId: 'g_pooja',
            lastMessage: 'Hi',
            groupPic: 'https://cdn.example.com/pooja_group_dp.jpg',
            membersUid: const ['u_self'],
            fcmTokens: const [],
            unseenMessages: const {},
            position: 'Queen',
            queendom: 'Queen Pooja',
            galleryCount: 1,
          ),
        ],
        directContacts: [
          ChatContact(
            name: 'Rahul',
            profilePic: 'https://cdn.example.com/rahul_dp.jpg',
            uid: 'u_rahul',
            timeSent: DateTime(2026, 12, 7, 17, 0),
            lastMessage: 'Photo',
            fcmToken: '',
            unseenCount: false,
            chatBackgroundUrl: '',
          ),
        ],
      );

      final service = AiMediaService(
        firestoreOverride: fakeDb,
        random: math.Random(42),
      );

      final res = await service.resolveRequests(
        requests: const [
          AiMediaRequest(
            type: AiMediaRequestType.galleryImage,
            targetName: 'Queen Pooja',
            pick: AiMediaPickStrategy.latest,
          ),
          AiMediaRequest(
            type: AiMediaRequestType.chatImage,
            targetName: 'Queen Pooja',
            targetType: 'group',
          ),
          AiMediaRequest(
            type: AiMediaRequestType.chatImage,
            targetName: 'Rahul',
            targetType: 'direct',
          ),
          AiMediaRequest(
            type: AiMediaRequestType.profilePic,
            targetType: 'self',
            targetName: 'me',
          ),
          AiMediaRequest(
            type: AiMediaRequestType.profilePic,
            targetType: 'group',
            targetName: 'Queen Pooja',
          ),
          AiMediaRequest(
            type: AiMediaRequestType.profilePic,
            targetType: 'user',
            targetName: 'Anita',
          ),
          AiMediaRequest(
            type: AiMediaRequestType.profilePic,
            targetType: 'companion',
          ),
        ],
        snapshot: snapshot,
        settings: const AiAssistantSettings(character: AiCharacterId.sakura),
      );

      expect(res.attachments, hasLength(7));
      expect(res.attachments[0].sourceType, AiMediaSourceType.gallery);
      expect(res.attachments[0].imageUrl, 'https://cdn.example.com/gal_pooja_1.jpg');

      expect(res.attachments[1].sourceType, AiMediaSourceType.chat);
      expect(res.attachments[1].imageUrl, 'https://cdn.example.com/chat_roleplay.jpg');

      expect(res.attachments[2].sourceType, AiMediaSourceType.chat);
      expect(res.attachments[2].imageUrl, 'https://cdn.example.com/dm_rahul.jpg');

      expect(res.attachments[3].sourceType, AiMediaSourceType.userProfile);
      expect(res.attachments[3].imageUrl, 'https://cdn.example.com/self_dp.jpg');

      expect(res.attachments[4].sourceType, AiMediaSourceType.groupProfile);
      expect(
        res.attachments[4].imageUrl,
        'https://cdn.example.com/pooja_group_dp.jpg',
      );

      expect(res.attachments[5].sourceType, AiMediaSourceType.userProfile);
      expect(res.attachments[5].imageUrl, 'https://cdn.example.com/anita_dp.jpg');

      expect(res.attachments[6].sourceType, AiMediaSourceType.companionAvatar);
      expect(
        res.attachments[6].imageUrl,
        'asset:assets/images/sakura_avatar.jpg',
      );
    });
  });

  group('AiAssistantNotifier + UI Media Integration', () {
    late Directory tempDir;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      tempDir = Directory.systemTemp.createTempSync('ai_media_ui_test_');
    });

    tearDown(() async {
      await Hive.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('notifier recovers with real group profile pic even if LLM omits tag or rate-limits',
        () async {
      Hive.init(tempDir.path);
      final groupsBox = await Hive.openBox('groups_cache');
      await groupsBox.put('groups_all_u1', [
        GroupModel(
          senderId: 'u1',
          name: 'Pooja',
          groupId: 'g_pooja',
          lastMessage: '',
          groupPic: 'https://cdn.example.com/pooja_dp.jpg',
          membersUid: const ['u1'],
          fcmTokens: const [],
          unseenMessages: const {},
          position: 'Queen',
          queendom: 'Queen Pooja',
        ).toMap(),
      ]);

      final dio = Dio();
      dio.httpClientAdapter = _MockHttpAdapter((options) async {
        // Simulate 429 rate limit on chat endpoint
        return ResponseBody.fromString(
          jsonEncode({'error': 'Rate limit'}),
          429,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final container = ProviderContainer(
        overrides: [
          aiAssistantServiceProvider.overrideWithValue(
            AiAssistantService(
              dio: dio,
              idTokenProvider: () async => 'test-token',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(aiAssistantProvider.notifier)
          .sendMessage('Send Queen Pooja profile pic');

      final state = container.read(aiAssistantProvider);
      expect(state.messages, hasLength(2));
      final reply = state.messages.last;
      expect(reply.isError, isFalse);
      expect(reply.attachments, hasLength(1));
      expect(reply.attachments.first.sourceType, AiMediaSourceType.groupProfile);
      expect(
        reply.attachments.first.imageUrl,
        'https://cdn.example.com/pooja_dp.jpg',
      );
    });

    testWidgets(
        'AiAssistantScreen renders generated image attachment card, Forward/Save buttons, fullscreen viewer, and image studio sheet',
        timeout: const Timeout(Duration(seconds: 20)),
        (tester) async {
      final dio = Dio();
      dio.httpClientAdapter = _MockHttpAdapter((options) async {
        return ResponseBody.fromString(
          jsonEncode({
            'reply':
                'Here is a serene sakura sanctuary for you!\n<action>{"type":"generate_image","prompt":"serene sakura sanctuary","caption":"Sakura Sanctuary"}</action>',
            'model': kDefaultOpenRouterModel,
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final mediaDio = Dio();
      mediaDio.httpClientAdapter = _MockHttpAdapter((options) async {
        final path = options.uri.toString();
        if (options.method == 'POST' && path.endsWith('/gradio_api/call/infer')) {
          return ResponseBody.fromString(
            jsonEncode({'event_id': 'evt_widget'}),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        }
        if (path.endsWith('/gradio_api/call/infer/evt_widget')) {
          return ResponseBody.fromString(
            'event: complete\ndata: [{"url": "data:image/png;base64,${base64Encode(validPngBytes)}"}]\n\n',
            200,
          );
        }
        return ResponseBody.fromString('Not found', 404);
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            aiAssistantServiceProvider.overrideWithValue(
              AiAssistantService(
                dio: dio,
                idTokenProvider: () async => 'test-token',
              ),
            ),
            aiMediaServiceProvider.overrideWithValue(
              AiMediaService(
                dio: mediaDio,
                generatedDirProvider: () async => tempDir,
                cloudinaryUploader: (_, _) async => null,
              ),
            ),
          ],
          child: const MaterialApp(home: AiAssistantScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Open the new AI Image Quick Actions sheet from the composer button
      await tester.tap(find.byTooltip('Create or send image'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Ask Sakura for Images'), findsOneWidget);
      expect(find.text('Latest Gallery Photo'), findsOneWidget);
      expect(find.text('Latest Chat Photo'), findsOneWidget);
      expect(find.text('My Profile Pic'), findsOneWidget);
      expect(find.text('Group Profile Pics'), findsOneWidget);

      // Dismiss sheet cleanly and send text prompt to trigger generated image
      Navigator.of(tester.element(find.text('Ask Sakura for Images'))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await tester.enterText(
        find.byType(TextField),
        'Create an image of a sakura sanctuary',
      );
      await tester.tap(find.byTooltip('Send'));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AiAssistantScreen)),
      );
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
        if (!container.read(aiAssistantProvider).isSending &&
            container.read(aiAssistantProvider).messages.length >= 2) {
          break;
        }
      }

      final msgs = container.read(aiAssistantProvider).messages;
      expect(msgs, hasLength(2));
      expect(find.text('Here is a serene sakura sanctuary for you!'), findsOneWidget);
      expect(find.byType(AiCompanionMediaGrid), findsOneWidget);
      expect(find.text('Created by Sakura'), findsOneWidget);
      expect(find.byTooltip('Forward image'), findsOneWidget);
      expect(find.byTooltip('Save image'), findsOneWidget);

      // Tapping the image card opens full-screen PhotoView viewer
      await tester.tap(find.text('Created by Sakura'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(AiMediaFullScreenViewer), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Pop back and advance mood timer cleanly
      Navigator.of(tester.element(find.byType(AiMediaFullScreenViewer))).pop();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets(
        'Quick Actions sheet Group Profile Pics renders multi-image grid without overflow',
        timeout: const Timeout(Duration(seconds: 20)),
        (tester) async {
      const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathChannel, (call) async => tempDir.path);
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pathChannel, null),
      );

      await tester.runAsync(() async {
        Hive.init(tempDir.path);
        final groupsBox = await Hive.openBox('groups_cache');
        await groupsBox.put('groups_all_u1', [
          GroupModel(
            senderId: 'u1',
            name: 'Pooja',
            groupId: 'g1',
            lastMessage: '',
            groupPic: 'https://cdn.example.com/g1.jpg',
            membersUid: const ['u1'],
            fcmTokens: const [],
            unseenMessages: const {},
            position: 'Queen',
            queendom: 'Queen Pooja',
          ).toMap(),
          GroupModel(
            senderId: 'u1',
            name: 'Kajal',
            groupId: 'g2',
            lastMessage: '',
            groupPic: 'https://cdn.example.com/g2.jpg',
            membersUid: const ['u1'],
            fcmTokens: const [],
            unseenMessages: const {},
            position: 'Dark Angel',
            queendom: 'Queen Pooja',
          ).toMap(),
        ]);
      });

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: AiAssistantScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.byTooltip('Create or send image'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await tester.tap(find.text('Group Profile Pics'));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AiAssistantScreen)),
      );
      for (int i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        if (!container.read(aiAssistantProvider).isSending &&
            container.read(aiAssistantProvider).messages.length >= 2) {
          break;
        }
      }

      expect(container.read(aiAssistantProvider).messages, hasLength(2));
      final reply = container.read(aiAssistantProvider).messages.last;
      expect(reply.attachments, hasLength(2));
      expect(find.byType(AiCompanionMediaGrid), findsOneWidget);
      expect(find.text('Group Pic • Queen Pooja'), findsOneWidget);
      expect(find.text('Group Pic • Dark Angel Kajal'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.runAsync(() async {
        await Hive.close();
      });
      await tester.pump(const Duration(seconds: 4));
    });
  });
}
