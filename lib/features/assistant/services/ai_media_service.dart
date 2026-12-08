import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:worship_chat/common/utils/file_messages.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/services/ai_app_query_solver.dart';
import 'package:worship_chat/features/assistant/services/ai_context_service.dart';
import 'package:worship_chat/models/bookmark_model.dart';
import 'package:worship_chat/models/chat_contact.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_chat_message_model.dart';
import 'package:worship_chat/models/group_gallery_image.dart';
import 'package:worship_chat/models/one_to_one_message_model.dart';
import 'package:worship_chat/models/user_model.dart';

typedef CloudinaryImageUploader = Future<String?> Function(
  File file,
  String type,
);

class AiMediaResolutionResult {
  final List<AiChatMediaAttachment> attachments;
  final List<String> notes;

  const AiMediaResolutionResult({
    this.attachments = const [],
    this.notes = const [],
  });
}

typedef _GradioEndpointSpec = ({
  String baseUrl,
  String modelLabel,
  List<dynamic> Function(String prompt) buildPayload,
});

typedef _ChatMediaCandidate = ({
  String url,
  String chatTitle,
  DateTime timeSent,
  String? caption,
  String? groupId,
  String? groupName,
});

class AiMediaService {
  final Dio _dio;
  final FirebaseFirestore? firestoreOverride;
  final CloudinaryImageUploader _cloudinaryUploader;
  final Future<Directory> Function()? generatedDirProvider;
  final math.Random _random;
  final _uuid = const Uuid();

  static final List<_GradioEndpointSpec> _gradioEndpoints = [
    (
      baseUrl: 'https://black-forest-labs-flux-1-schnell.hf.space',
      modelLabel: 'FLUX.1-schnell',
      buildPayload: (prompt) => [prompt, 0, true, 768, 768, 4],
    ),
    (
      baseUrl: 'https://evalstate-flux1-schnell.hf.space',
      modelLabel: 'FLUX.1-schnell',
      buildPayload: (prompt) => [prompt, 0, true, 768, 768, 4],
    ),
    (
      baseUrl: 'https://stabilityai-stable-diffusion-3-5-large-turbo.hf.space',
      modelLabel: 'SD 3.5 Turbo',
      buildPayload: (prompt) => [prompt, '', 0, true, 768, 768, 0.0, 4],
    ),
    (
      baseUrl: 'https://multimodalart-flux-1-merged.hf.space',
      modelLabel: 'FLUX.1-merged',
      buildPayload: (prompt) => [prompt, 0, true, 768, 768, 3.5, 8],
    ),
  ];

  AiMediaService({
    Dio? dio,
    this.firestoreOverride,
    CloudinaryImageUploader? cloudinaryUploader,
    this.generatedDirProvider,
    math.Random? random,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 20),
                receiveTimeout: const Duration(seconds: 60),
                sendTimeout: const Duration(seconds: 20),
              ),
            ),
        _cloudinaryUploader = cloudinaryUploader ?? uploadImageToCloudinary,
        _random = random ?? math.Random();

  FirebaseFirestore? get _firestore {
    if (firestoreOverride != null) return firestoreOverride;
    try {
      if (Firebase.apps.isNotEmpty) return FirebaseFirestore.instance;
    } catch (_) {}
    return null;
  }

  Future<AiMediaResolutionResult> resolveRequests({
    required List<AiMediaRequest> requests,
    required AiAppContextSnapshot snapshot,
    required AiAssistantSettings settings,
    void Function(String status)? onStatus,
  }) async {
    if (requests.isEmpty) return const AiMediaResolutionResult();

    final attachments = <AiChatMediaAttachment>[];
    final notes = <String>[];
    final seenUrls = <String>{};

    for (final req in requests) {
      switch (req.type) {
        case AiMediaRequestType.generateImage:
          onStatus?.call('Creating artwork...');
          final res = await _generateImage(
            request: req,
            settings: settings,
          );
          for (final a in res.attachments) {
            if (seenUrls.add(a.imageUrl)) attachments.add(a);
          }
          notes.addAll(res.notes);
          break;

        case AiMediaRequestType.galleryImage:
          onStatus?.call('Fetching gallery photos...');
          final res = await _fetchGalleryImages(
            request: req,
            snapshot: snapshot,
            character: settings.character,
          );
          for (final a in res.attachments) {
            if (seenUrls.add(a.imageUrl)) attachments.add(a);
          }
          notes.addAll(res.notes);
          break;

        case AiMediaRequestType.chatImage:
          onStatus?.call('Searching chat photos...');
          final res = await _fetchChatImages(
            request: req,
            snapshot: snapshot,
          );
          for (final a in res.attachments) {
            if (seenUrls.add(a.imageUrl)) attachments.add(a);
          }
          notes.addAll(res.notes);
          break;

        case AiMediaRequestType.profilePic:
          onStatus?.call('Finding profile pic...');
          final res = await _fetchProfilePics(
            request: req,
            snapshot: snapshot,
            character: settings.character,
          );
          for (final a in res.attachments) {
            if (seenUrls.add(a.imageUrl)) attachments.add(a);
          }
          notes.addAll(res.notes);
          break;
      }
    }

    return AiMediaResolutionResult(
      attachments: attachments,
      notes: notes.toSet().toList(),
    );
  }

  // ── 1. Create / Generate Own Image ────────────────────────────────────────

  Future<AiMediaResolutionResult> _generateImage({
    required AiMediaRequest request,
    required AiAssistantSettings settings,
  }) async {
    final profile = aiCharacterById(settings.character);
    final rawPrompt = (request.prompt ?? '').trim();
    final prompt = rawPrompt.isNotEmpty
        ? rawPrompt
        : _buildDefaultCreativePrompt(profile);

    Uint8List? imageBytes;
    var extension = 'webp';

    // 1. Optional OpenRouter image-capable model when user explicitly configured one + key
    final apiKey = settings.apiKey.trim();
    final modelLower = settings.effectiveModelId.toLowerCase();
    if (apiKey.isNotEmpty && modelLower.contains('image')) {
      final orResult = await _tryOpenRouterImage(
        prompt: prompt,
        modelId: settings.effectiveModelId,
        apiKey: apiKey,
      );
      if (orResult != null) {
        imageBytes = orResult.bytes;
        extension = orResult.ext;
      }
    }

    // 2. Built-in free HuggingFace Gradio FLUX / SD3.5 pipeline
    if (imageBytes == null) {
      for (final spec in _gradioEndpoints) {
        final generated = await _tryGradioSpace(spec, prompt);
        if (generated != null && generated.bytes.isNotEmpty) {
          imageBytes = generated.bytes;
          extension = generated.ext;
          break;
        }
      }
    }

    if (imageBytes == null || imageBytes.isEmpty) {
      return const AiMediaResolutionResult(
        notes: [
          'Could not generate an image right now — please check your internet connection and try again.',
        ],
      );
    }

    // Persist locally first so bytes are always safe on device.
    final localFile = await _saveGeneratedBytesToDisk(
      imageBytes,
      extension: extension,
    );

    // Upload to Cloudinary so the generated image has a permanent HTTPS URL
    // that works across restarts and can be forwarded to any Worship Chat group/chat.
    String? permanentUrl;
    if (localFile != null) {
      try {
        final uploaded = await _cloudinaryUploader(localFile, 'ai_generated');
        permanentUrl = sanitizeMediaUrl(uploaded);
      } catch (_) {}
    }

    final resolvedUrl = (permanentUrl != null && permanentUrl.isNotEmpty)
        ? permanentUrl
        : (localFile?.path ?? '');
    if (resolvedUrl.isEmpty) {
      return const AiMediaResolutionResult(
        notes: ['Generated image could not be stored locally.'],
      );
    }

    return AiMediaResolutionResult(
      attachments: [
        AiChatMediaAttachment(
          id: _uuid.v4(),
          imageUrl: resolvedUrl,
          sourceType: AiMediaSourceType.generated,
          sourceLabel: 'Created by ${profile.shortName}',
          caption: (request.caption?.trim().isNotEmpty ?? false)
              ? request.caption!.trim()
              : prompt,
          prompt: prompt,
        ),
      ],
    );
  }

  Future<({Uint8List bytes, String ext})?> _tryOpenRouterImage({
    required String prompt,
    required String modelId,
    required String apiKey,
  }) async {
    try {
      final response = await _dio.post<dynamic>(
        kDefaultOpenRouterChatUrl,
        options: Options(
          headers: {
            'Authorization': 'Bearer $apiKey',
            'Content-Type': 'application/json',
            'HTTP-Referer': kDefaultVercelBackendUrl,
            'X-Title': 'Worship Chat Assistant',
          },
        ),
        data: {
          'model': modelId,
          'messages': [
            {'role': 'user', 'content': prompt},
          ],
          'modalities': ['image', 'text'],
        },
      );

      final data = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : const <String, dynamic>{};
      final choices = data['choices'] as List? ?? const [];
      if (choices.isEmpty || choices.first is! Map) return null;
      final message = (choices.first as Map)['message'];
      if (message is! Map) return null;

      final images = message['images'] as List? ?? const [];
      for (final img in images) {
        if (img is Map) {
          final url = img['image_url'] is Map
              ? (img['image_url'] as Map)['url']?.toString()
              : img['url']?.toString();
          if (url != null && url.isNotEmpty) {
            return await _decodeOrDownloadUrl(url);
          }
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<({Uint8List bytes, String ext})?> _tryGradioSpace(
    _GradioEndpointSpec spec,
    String prompt,
  ) async {
    try {
      final postRes = await _dio.post<dynamic>(
        '${spec.baseUrl}/gradio_api/call/infer',
        options: Options(
          headers: const {'Content-Type': 'application/json'},
        ),
        data: {'data': spec.buildPayload(prompt)},
      );

      final postMap = postRes.data is Map
          ? Map<String, dynamic>.from(postRes.data as Map)
          : _tryDecodeJsonMap(postRes.data?.toString() ?? '');
      final eventId = postMap?['event_id']?.toString().trim() ?? '';
      if (eventId.isEmpty) return null;

      final sseRes = await _dio.get<String>(
        '${spec.baseUrl}/gradio_api/call/infer/$eventId',
        options: Options(responseType: ResponseType.plain),
      );
      final body = sseRes.data ?? '';
      final imageUrl = _extractGradioOutputUrl(body, spec.baseUrl);
      if (imageUrl == null || imageUrl.isEmpty) return null;
      return await _decodeOrDownloadUrl(imageUrl);
    } catch (_) {
      return null;
    }
  }

  String? _extractGradioOutputUrl(String sseBody, String baseUrl) {
    final lines = sseBody.split('\n');
    String? currentEvent;
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.startsWith('event:')) {
        currentEvent = line.substring(6).trim().toLowerCase();
        continue;
      }
      if (!line.startsWith('data:')) continue;
      if (currentEvent == 'error') return null;

      final payload = line.substring(5).trim();
      if (payload.isEmpty || payload == 'null') continue;
      try {
        final decoded = jsonDecode(payload);
        if (decoded is List && decoded.isNotEmpty) {
          final first = decoded.first;
          String? rawUrl;
          if (first is Map) {
            rawUrl = first['url']?.toString() ?? first['path']?.toString();
            if (rawUrl != null &&
                !rawUrl.startsWith('http') &&
                !rawUrl.startsWith('data:')) {
              final cleanBase = baseUrl.replaceAll(RegExp(r'/+$'), '');
              final cleanPath = rawUrl.startsWith('/') ? rawUrl : '/$rawUrl';
              rawUrl = '$cleanBase/gradio_api/file=$cleanPath';
            }
          } else if (first is String) {
            rawUrl = first;
          }
          if (rawUrl != null && rawUrl.isNotEmpty) {
            return rawUrl;
          }
        }
      } catch (_) {}
    }
    return null;
  }

  Future<({Uint8List bytes, String ext})?> _decodeOrDownloadUrl(
    String rawUrl,
  ) async {
    if (rawUrl.startsWith('data:image/')) {
      final commaIdx = rawUrl.indexOf(',');
      if (commaIdx > 0) {
        final header = rawUrl.substring(0, commaIdx).toLowerCase();
        final ext = header.contains('png')
            ? 'png'
            : header.contains('webp')
                ? 'webp'
                : 'jpg';
        final bytes = base64Decode(rawUrl.substring(commaIdx + 1));
        return (bytes: bytes, ext: ext);
      }
      return null;
    }

    try {
      final res = await _dio.get<List<int>>(
        rawUrl,
        options: Options(responseType: ResponseType.bytes, followRedirects: true),
      );
      final data = res.data;
      if (data == null || data.isEmpty) return null;
      final contentType =
          (res.headers.value('content-type') ?? '').toLowerCase();
      final lowerUrl = rawUrl.toLowerCase();
      final ext = (contentType.contains('png') || lowerUrl.contains('.png'))
          ? 'png'
          : (contentType.contains('webp') || lowerUrl.contains('.webp'))
              ? 'webp'
              : 'jpg';
      return (bytes: Uint8List.fromList(data), ext: ext);
    } catch (_) {
      return null;
    }
  }

  Future<File?> _saveGeneratedBytesToDisk(
    Uint8List bytes, {
    required String extension,
  }) async {
    try {
      final baseDir = generatedDirProvider != null
          ? await generatedDirProvider!()
          : await getApplicationDocumentsDirectory();
      final folder = Directory('${baseDir.path}/ai_generated_images');
      if (!await folder.exists()) {
        await folder.create(recursive: true);
      }
      final file = File('${folder.path}/ai_${_uuid.v4()}.$extension');
      await file.writeAsBytes(bytes, flush: true);
      return file;
    } catch (_) {
      return null;
    }
  }

  String _buildDefaultCreativePrompt(AiCharacterProfile profile) {
    return 'anime digital illustration of a luminous royal sanctuary dedicated to ${profile.mistressQueen}, glowing lotus lanterns, floating silk ribbons, cherry blossom twilight sky, rich golden ambiance, highly detailed';
  }

  // ── 2. Fetch Gallery Images ───────────────────────────────────────────────

  Future<AiMediaResolutionResult> _fetchGalleryImages({
    required AiMediaRequest request,
    required AiAppContextSnapshot snapshot,
    required AiCharacterId character,
  }) async {
    final firestore = _firestore;
    if (firestore == null) {
      return const AiMediaResolutionResult(
        notes: ['Gallery access is unavailable offline.'],
      );
    }

    final wantsBookmarks =
        (request.targetType ?? '').toLowerCase().contains('bookmark') ||
            (request.targetName ?? '').toLowerCase().contains('bookmark') ||
            (request.query ?? '').toLowerCase().contains('bookmark');

    if (wantsBookmarks) {
      final bmResult = await _fetchBookmarkedImages(
        firestore: firestore,
        request: request,
        snapshot: snapshot,
      );
      if (bmResult.attachments.isNotEmpty) return bmResult;
    }

    final candidates = <({GroupModel group, GroupGalleryImage image})>[];
    final targetGroups = _resolveCandidateGroups(
      snapshot: snapshot,
      targetName: request.targetName,
      character: character,
      preferNonEmptyGallery: true,
    );

    final groupsToQuery = request.targetName != null
        ? targetGroups.take(5).toList()
        : targetGroups.take(10).toList();

    for (final group in groupsToQuery) {
      var imgs = await _queryGroupGallery(firestore, group.groupId);
      if (imgs.isEmpty &&
          group.parentGroupId != null &&
          group.parentGroupId!.isNotEmpty) {
        imgs = await _queryGroupGallery(firestore, group.parentGroupId!);
      }
      for (final img in imgs) {
        candidates.add((group: group, image: img));
      }
      if (request.targetName == null &&
          request.pick == AiMediaPickStrategy.latest &&
          candidates.length >= request.count * 2) {
        break;
      }
    }

    if (candidates.isEmpty) {
      final label = request.targetName != null
          ? 'No gallery images found for "${request.targetName}".'
          : 'No gallery images found yet.';
      return AiMediaResolutionResult(notes: [label]);
    }

    var filtered = candidates;
    final queryLower = (request.query ?? '').trim().toLowerCase();
    if (queryLower.isNotEmpty && queryLower != 'bookmark') {
      final queryMatched = candidates.where((c) {
        final cap = (c.image.caption ?? '').toLowerCase();
        final gName = c.group.nameWithPosition.toLowerCase();
        return cap.contains(queryLower) || gName.contains(queryLower);
      }).toList();
      if (queryMatched.isNotEmpty) {
        filtered = queryMatched;
      }
    }

    filtered.sort((a, b) => b.image.uploadedAt.compareTo(a.image.uploadedAt));
    final picked = _pickUnique(
      filtered,
      urlOf: (item) => item.image.imageUrl,
      pick: request.pick,
      count: request.count,
    );

    return AiMediaResolutionResult(
      attachments: picked
          .map(
            (item) => AiChatMediaAttachment(
              id: item.image.imageId.isNotEmpty
                  ? item.image.imageId
                  : _uuid.v4(),
              imageUrl: item.image.imageUrl,
              sourceType: AiMediaSourceType.gallery,
              sourceLabel: 'Gallery • ${item.group.nameWithPosition}',
              caption: item.image.caption?.trim().isNotEmpty == true
                  ? item.image.caption!.trim()
                  : item.group.nameWithPosition,
              groupId: item.group.groupId,
              groupName: item.group.nameWithPosition,
            ),
          )
          .toList(),
    );
  }

  Future<List<GroupGalleryImage>> _queryGroupGallery(
    FirebaseFirestore firestore,
    String groupId,
  ) async {
    try {
      final snap = await firestore
          .collection('groups')
          .doc(groupId)
          .collection('gallery')
          .orderBy('uploadedAt', descending: true)
          .limit(50)
          .get()
          .timeout(const Duration(seconds: 5));
      return snap.docs
          .map((d) => GroupGalleryImage.fromMap(d.data()))
          .where((img) => !img.isVideo && img.imageUrl.trim().isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<AiMediaResolutionResult> _fetchBookmarkedImages({
    required FirebaseFirestore firestore,
    required AiMediaRequest request,
    required AiAppContextSnapshot snapshot,
  }) async {
    final uid = snapshot.currentUserUid ?? '';
    if (uid.isEmpty) return const AiMediaResolutionResult();
    try {
      final snap = await firestore
          .collection('bookmarks')
          .where('userId', isEqualTo: uid)
          .limit(60)
          .get()
          .timeout(const Duration(seconds: 5));
      final bookmarks = snap.docs
          .map((d) => BookmarkModel.fromMap(d.data()))
          .where((b) => b.imageUrl.isNotEmpty && !_isVideoUrl(b.imageUrl))
          .toList()
        ..sort((a, b) => b.bookmarkedAt.compareTo(a.bookmarkedAt));

      var filtered = bookmarks;
      final target = (request.targetName ?? '').trim().toLowerCase();
      if (target.isNotEmpty && !target.contains('bookmark')) {
        final byTarget = bookmarks
            .where((b) => b.groupName.toLowerCase().contains(target))
            .toList();
        if (byTarget.isNotEmpty) filtered = byTarget;
      }
      if (filtered.isEmpty) return const AiMediaResolutionResult();

      final picked = _pickUnique(
        filtered,
        urlOf: (b) => b.imageUrl,
        pick: request.pick,
        count: request.count,
      );
      return AiMediaResolutionResult(
        attachments: picked
            .map(
              (b) => AiChatMediaAttachment(
                id: b.bookmarkId.isNotEmpty ? b.bookmarkId : _uuid.v4(),
                imageUrl: b.imageUrl,
                sourceType: AiMediaSourceType.gallery,
                sourceLabel: b.groupName.isNotEmpty
                    ? 'Bookmark • ${b.groupName}'
                    : 'Saved Bookmark',
                caption: b.groupName.isNotEmpty ? b.groupName : 'Saved photo',
                groupId: b.groupId,
                groupName: b.groupName,
              ),
            )
            .toList(),
      );
    } catch (_) {
      return const AiMediaResolutionResult();
    }
  }

  // ── 3. Fetch Chat Images (Group & 1-to-1) ────────────────────────────────

  Future<AiMediaResolutionResult> _fetchChatImages({
    required AiMediaRequest request,
    required AiAppContextSnapshot snapshot,
  }) async {
    final firestore = _firestore;
    final uid = snapshot.currentUserUid ?? '';
    final chatType = (request.targetType ?? 'auto').trim().toLowerCase();
    final targetName = _effectiveTargetName(
      request.targetName,
      activeScreenHint: snapshot.activeScreenHint,
    );

    final candidates = <_ChatMediaCandidate>[];

    final searchGroups = chatType != 'direct';
    final searchDirect = chatType != 'group' && uid.isNotEmpty;

    final matchedGroups = targetName != null
        ? _matchGroups(snapshot.groups, targetName)
        : (List<GroupModel>.of(snapshot.groups)
          ..sort(
            (a, b) => (b.timeSent ?? DateTime(0))
                .compareTo(a.timeSent ?? DateTime(0)),
          ));

    final matchedContacts = targetName != null
        ? _matchContacts(snapshot.directContacts, targetName)
        : (List<ChatContact>.of(snapshot.directContacts)
          ..sort(
            (a, b) => (b.timeSent ?? DateTime(0))
                .compareTo(a.timeSent ?? DateTime(0)),
          ));

    if (searchGroups && matchedGroups.isNotEmpty) {
      for (final g in matchedGroups.take(8)) {
        final groupImgs = await _collectGroupChatImages(
          firestore: firestore,
          group: g,
          currentUid: uid,
        );
        candidates.addAll(groupImgs);
      }
    }

    if (searchDirect && matchedContacts.isNotEmpty) {
      for (final c in matchedContacts.take(8)) {
        final directImgs = await _collectDirectChatImages(
          firestore: firestore,
          currentUid: uid,
          contact: c,
        );
        candidates.addAll(directImgs);
      }
    }

    if (candidates.isEmpty) {
      final scope = targetName != null ? ' in "$targetName"' : ' in your chats';
      return AiMediaResolutionResult(
        notes: ['No images found$scope yet.'],
      );
    }

    candidates.sort((a, b) => b.timeSent.compareTo(a.timeSent));
    final picked = _pickUnique(
      candidates,
      urlOf: (c) => c.url,
      pick: request.pick,
      count: request.count,
    );

    return AiMediaResolutionResult(
      attachments: picked
          .map(
            (c) => AiChatMediaAttachment(
              id: _uuid.v4(),
              imageUrl: c.url,
              sourceType: AiMediaSourceType.chat,
              sourceLabel: 'Chat • ${c.chatTitle}',
              caption: (c.caption?.trim().isNotEmpty ?? false)
                  ? c.caption!.trim()
                  : c.chatTitle,
              groupId: c.groupId,
              groupName: c.groupName,
            ),
          )
          .toList(),
    );
  }

  Future<List<_ChatMediaCandidate>> _collectGroupChatImages({
    required FirebaseFirestore? firestore,
    required GroupModel group,
    required String currentUid,
  }) async {
    final byUrl = <String, _ChatMediaCandidate>{};
    final title = group.nameWithPosition.isNotEmpty
        ? group.nameWithPosition
        : group.name;

    void addMessage(GroupChatMessageModel m) {
      if (m.isDeleted || m.deletedFor.contains(currentUid)) return;
      final type = m.messageType.trim().toLowerCase();
      if (type == 'document' ||
          type == 'audio' ||
          type == 'video' ||
          type == 'location' ||
          type == 'live_location') {
        return;
      }
      final isImageType = type == 'image' || type == 'roleplay';
      final url = _extractCleanMediaUrl(
        m.fileMessageData,
        textFallback: isImageType ? m.text : null,
      );
      if (url.isEmpty || _isVideoUrl(url)) return;
      if (!isImageType) return;
      final caption = _cleanCaption(m.text, url);
      byUrl[url] = (
        url: url,
        chatTitle: title,
        timeSent: m.timeSent,
        caption: caption,
        groupId: group.groupId,
        groupName: title,
      );
    }

    // Local Hive cache
    try {
      if (Hive.isBoxOpen('messages')) {
        final raw = Hive.box('messages').get(group.groupId);
        if (raw is List) {
          for (final item in raw) {
            if (item is GroupChatMessageModel) {
              addMessage(item);
            } else if (item is Map) {
              try {
                addMessage(
                  GroupChatMessageModel.fromMap(Map<String, dynamic>.from(item)),
                );
              } catch (_) {}
            }
          }
        }
      }
    } catch (_) {}

    // Remote Firestore chats
    if (firestore != null) {
      try {
        final snap = await firestore
            .collection('groups')
            .doc(group.groupId)
            .collection('chats')
            .orderBy('timeSent', descending: true)
            .limit(50)
            .get()
            .timeout(const Duration(seconds: 5));
        for (final doc in snap.docs) {
          try {
            addMessage(GroupChatMessageModel.fromMap(doc.data()));
          } catch (_) {}
        }
      } catch (_) {}
    }

    return byUrl.values.toList();
  }

  Future<List<_ChatMediaCandidate>> _collectDirectChatImages({
    required FirebaseFirestore? firestore,
    required String currentUid,
    required ChatContact contact,
  }) async {
    final byUrl = <String, _ChatMediaCandidate>{};
    final title = contact.name.trim().isNotEmpty ? contact.name.trim() : 'Direct Chat';

    void addMessage(OneToOneMessageModel m) {
      if (m.isDeleted || m.deletedFor.contains(currentUid)) return;
      final type = m.messageType.trim().toLowerCase();
      if (type != 'image') return;
      final url = _extractCleanMediaUrl(
        m.fileMessageData,
        textFallback: m.text,
      );
      if (url.isEmpty || _isVideoUrl(url)) return;
      byUrl[url] = (
        url: url,
        chatTitle: title,
        timeSent: m.timeSent,
        caption: _cleanCaption(m.text, url),
        groupId: null,
        groupName: null,
      );
    }

    // Local Hive cache
    try {
      if (Hive.isBoxOpen('messages')) {
        final raw = Hive.box('messages').get('${currentUid}_${contact.uid}');
        if (raw is List) {
          for (final item in raw) {
            if (item is OneToOneMessageModel) {
              addMessage(item);
            } else if (item is Map) {
              try {
                addMessage(
                  OneToOneMessageModel.fromMap(Map<String, dynamic>.from(item)),
                );
              } catch (_) {}
            }
          }
        }
      }
    } catch (_) {}

    // Remote Firestore direct chat messages
    if (firestore != null) {
      try {
        final snap = await firestore
            .collection('users')
            .doc(currentUid)
            .collection('chats')
            .doc(contact.uid)
            .collection('messages')
            .orderBy('timeSent', descending: true)
            .limit(50)
            .get()
            .timeout(const Duration(seconds: 5));
        for (final doc in snap.docs) {
          try {
            addMessage(OneToOneMessageModel.fromMap(doc.data()));
          } catch (_) {}
        }
      } catch (_) {}
    }

    return byUrl.values.toList();
  }

  // ── 4. Fetch Profile Pics of Users and Groups ─────────────────────────────

  Future<AiMediaResolutionResult> _fetchProfilePics({
    required AiMediaRequest request,
    required AiAppContextSnapshot snapshot,
    required AiCharacterId character,
  }) async {
    final targetType = (request.targetType ?? 'auto').trim().toLowerCase();
    final targetName = (request.targetName ?? '').trim();
    final lowerName = targetName.toLowerCase();
    final attachments = <AiChatMediaAttachment>[];
    final notes = <String>[];

    final isSelfName = lowerName == 'me' ||
        lowerName == 'my' ||
        lowerName == 'mine' ||
        lowerName == 'myself' ||
        lowerName == 'self' ||
        (snapshot.userName.isNotEmpty &&
            lowerName == snapshot.userName.trim().toLowerCase()) ||
        (snapshot.userHandle.isNotEmpty &&
            lowerName == snapshot.userHandle.trim().toLowerCase());

    if (targetType == 'companion') {
      final profile = aiCharacterById(character);
      attachments.add(
        AiChatMediaAttachment(
          id: _uuid.v4(),
          imageUrl: 'asset:${profile.assetPath}',
          sourceType: AiMediaSourceType.companionAvatar,
          sourceLabel: '${profile.shortName} Avatar',
          caption: profile.name,
        ),
      );
      return AiMediaResolutionResult(attachments: attachments);
    }

    if (targetType == 'self' || (targetType == 'auto' && isSelfName)) {
      final selfPic = await _resolveSignedInUserProfilePic(snapshot);
      if (selfPic != null && selfPic.isNotEmpty) {
        attachments.add(
          AiChatMediaAttachment(
            id: _uuid.v4(),
            imageUrl: selfPic,
            sourceType: AiMediaSourceType.userProfile,
            sourceLabel: 'Your Profile Pic',
            caption: snapshot.userName,
          ),
        );
      } else {
        notes.add('${snapshot.userName} does not have a profile picture set.');
      }
      if (targetType == 'self') {
        return AiMediaResolutionResult(attachments: attachments, notes: notes);
      }
    }

    // Companion avatar explicit lookup ("your pic" / companion name without group context)
    if (targetType == 'auto' &&
        attachments.isEmpty &&
        (lowerName == 'you' || lowerName == 'your' || lowerName == 'yourself')) {
      final profile = aiCharacterById(character);
      attachments.add(
        AiChatMediaAttachment(
          id: _uuid.v4(),
          imageUrl: 'asset:${profile.assetPath}',
          sourceType: AiMediaSourceType.companionAvatar,
          sourceLabel: '${profile.shortName} Avatar',
          caption: profile.name,
        ),
      );
      return AiMediaResolutionResult(attachments: attachments);
    }

    final wantsGroup = targetType == 'group' || targetType == 'auto';
    final wantsUser = targetType == 'user' || targetType == 'auto';

    if (wantsGroup && attachments.isEmpty) {
      final groupPics = await _resolveGroupProfilePics(
        snapshot: snapshot,
        targetName: targetName.isEmpty ? null : targetName,
        character: character,
        pick: request.pick,
        count: request.count,
      );
      attachments.addAll(groupPics);
    }

    if (wantsUser && (targetType == 'user' || attachments.isEmpty)) {
      final userPics = await _resolveOtherUserProfilePics(
        snapshot: snapshot,
        targetName: targetName.isEmpty ? null : targetName,
        includeSelfIfUnspecified: targetType == 'user' && targetName.isEmpty,
        count: request.count,
        pick: request.pick,
      );
      attachments.addAll(userPics);
    }

    if (attachments.isEmpty && notes.isEmpty) {
      final targetDesc = targetName.isNotEmpty ? '"$targetName"' : 'the requested profile';
      notes.add('No profile picture is set for $targetDesc yet.');
    }

    return AiMediaResolutionResult(
      attachments: attachments.take(4).toList(),
      notes: notes,
    );
  }

  Future<String?> _resolveSignedInUserProfilePic(
    AiAppContextSnapshot snapshot,
  ) async {
    final fromSnapshot = sanitizeMediaUrl(snapshot.userProfilePic);
    if (fromSnapshot != null && fromSnapshot.isNotEmpty) return fromSnapshot;

    try {
      if (Hive.isBoxOpen('userBox')) {
        final localUser = Hive.box<UserModel>('userBox').get('currentUser');
        final pic = sanitizeMediaUrl(localUser?.profilePic);
        if (pic != null && pic.isNotEmpty) return pic;
      }
    } catch (_) {}

    final firestore = _firestore;
    final uid = snapshot.currentUserUid ??
        (Firebase.apps.isNotEmpty ? FirebaseAuth.instance.currentUser?.uid : null);
    if (firestore != null && uid != null && uid.isNotEmpty) {
      try {
        final doc = await firestore
            .collection('users')
            .doc(uid)
            .get()
            .timeout(const Duration(seconds: 4));
        final data = doc.data();
        if (data != null) {
          final user = UserModel.fromMap(data);
          final pic = sanitizeMediaUrl(user.profilePic);
          if (pic != null && pic.isNotEmpty) return pic;
        }
      } catch (_) {}
    }

    try {
      if (Firebase.apps.isNotEmpty) {
        final photo = sanitizeMediaUrl(FirebaseAuth.instance.currentUser?.photoURL);
        if (photo != null && photo.isNotEmpty) return photo;
      }
    } catch (_) {}

    return null;
  }

  Future<List<AiChatMediaAttachment>> _resolveGroupProfilePics({
    required AiAppContextSnapshot snapshot,
    required String? targetName,
    required AiCharacterId character,
    required AiMediaPickStrategy pick,
    required int count,
  }) async {
    final matched = targetName != null
        ? _matchGroups(snapshot.groups, targetName)
        : _resolveCandidateGroups(
            snapshot: snapshot,
            targetName: null,
            character: character,
            preferNonEmptyGallery: false,
          );

    final withPics = <GroupModel>[];
    final firestore = _firestore;
    for (final g in matched) {
      var pic = sanitizeMediaUrl(g.groupPic) ?? '';
      if (pic.isEmpty && firestore != null && targetName != null) {
        try {
          final doc = await firestore
              .collection('groups')
              .doc(g.groupId)
              .get()
              .timeout(const Duration(seconds: 3));
          pic = sanitizeMediaUrl(doc.data()?['groupPic']?.toString()) ?? '';
        } catch (_) {}
      }
      if (pic.isNotEmpty) {
        withPics.add(pic == g.groupPic ? g : g.copyWith(groupPic: pic));
      }
      if (targetName == null && withPics.length >= count * 2) break;
    }

    final chosen = _pickUnique(
      withPics,
      urlOf: (g) => g.groupPic,
      pick: pick,
      count: count,
    );

    return chosen
        .map(
          (g) => AiChatMediaAttachment(
            id: _uuid.v4(),
            imageUrl: sanitizeMediaUrl(g.groupPic) ?? g.groupPic,
            sourceType: AiMediaSourceType.groupProfile,
            sourceLabel: 'Group Pic • ${g.nameWithPosition}',
            caption: g.nameWithPosition,
            groupId: g.groupId,
            groupName: g.nameWithPosition,
          ),
        )
        .toList();
  }

  Future<List<AiChatMediaAttachment>> _resolveOtherUserProfilePics({
    required AiAppContextSnapshot snapshot,
    required String? targetName,
    required bool includeSelfIfUnspecified,
    required int count,
    required AiMediaPickStrategy pick,
  }) async {
    final entries = <({String name, String url})>[];
    final seenUrls = <String>{};

    if (includeSelfIfUnspecified) {
      final selfPic = await _resolveSignedInUserProfilePic(snapshot);
      if (selfPic != null && selfPic.isNotEmpty && seenUrls.add(selfPic)) {
        entries.add((name: snapshot.userName, url: selfPic));
      }
    }

    final contacts = targetName != null
        ? _matchContacts(snapshot.directContacts, targetName)
        : snapshot.directContacts;
    for (final c in contacts) {
      final pic = sanitizeMediaUrl(c.profilePic) ?? '';
      if (pic.isNotEmpty && seenUrls.add(pic)) {
        entries.add((name: c.name, url: pic));
      }
    }

    // Query Firestore 'users' collection if needed (e.g. target user isn't in recent direct chats).
    final firestore = _firestore;
    if (firestore != null && (entries.isEmpty || targetName != null)) {
      try {
        final usersSnap = await firestore
            .collection('users')
            .limit(100)
            .get()
            .timeout(const Duration(seconds: 4));
        for (final doc in usersSnap.docs) {
          final user = UserModel.fromMap(doc.data());
          final pic = sanitizeMediaUrl(user.profilePic) ?? '';
          if (pic.isEmpty) continue;
          final uName = (user.name ?? '').trim();
          final uHandle = (user.userName ?? '').trim();
          final display = uName.isNotEmpty ? uName : uHandle;
          if (display.isEmpty) continue;
          if (targetName != null &&
              !_matchesNameTerm(display, targetName) &&
              !_matchesNameTerm(uHandle, targetName)) {
            continue;
          }
          if (seenUrls.add(pic)) {
            entries.add((name: display, url: pic));
          }
        }
      } catch (_) {}
    }

    if (entries.isEmpty) return const [];
    final chosen = _pickUnique(
      entries,
      urlOf: (e) => e.url,
      pick: pick,
      count: count,
    );

    return chosen
        .map(
          (e) => AiChatMediaAttachment(
            id: _uuid.v4(),
            imageUrl: e.url,
            sourceType: AiMediaSourceType.userProfile,
            sourceLabel: 'User Pic • ${e.name}',
            caption: e.name,
          ),
        )
        .toList();
  }

  // ── Shared Matching / URL Helpers ─────────────────────────────────────────

  String? _effectiveTargetName(
    String? rawTarget, {
    String? activeScreenHint,
  }) {
    final cleaned = rawTarget?.trim() ?? '';
    if (cleaned.isNotEmpty) return cleaned;
    final hint = activeScreenHint?.trim() ?? '';
    if (hint.toLowerCase().startsWith('chat with ')) {
      final contact = hint.substring(10).trim();
      if (contact.isNotEmpty) return contact;
    }
    return null;
  }

  List<GroupModel> _resolveCandidateGroups({
    required AiAppContextSnapshot snapshot,
    required String? targetName,
    required AiCharacterId character,
    required bool preferNonEmptyGallery,
  }) {
    if (targetName != null && targetName.trim().isNotEmpty) {
      return _matchGroups(snapshot.groups, targetName);
    }

    final profile = aiCharacterById(character);
    final queenShort = profile.mistressQueen
        .replaceFirst(RegExp(r'^queen\s+', caseSensitive: false), '')
        .trim()
        .toLowerCase();

    final sorted = List<GroupModel>.of(snapshot.groups);
    sorted.sort((a, b) {
      if (preferNonEmptyGallery) {
        final aHas = a.galleryCount > 0 ? 1 : 0;
        final bHas = b.galleryCount > 0 ? 1 : 0;
        if (aHas != bHas) return bHas.compareTo(aHas);
      } else {
        final aPic = (a.groupPic.trim().isNotEmpty) ? 1 : 0;
        final bPic = (b.groupPic.trim().isNotEmpty) ? 1 : 0;
        if (aPic != bPic) return bPic.compareTo(aPic);
      }

      final aComp = (AiAppQuerySolver.containsWholeWord(a.name, queenShort) ||
              AiAppQuerySolver.containsWholeWord(
                  a.name, profile.shortName.toLowerCase()))
          ? 1
          : 0;
      final bComp = (AiAppQuerySolver.containsWholeWord(b.name, queenShort) ||
              AiAppQuerySolver.containsWholeWord(
                  b.name, profile.shortName.toLowerCase()))
          ? 1
          : 0;
      if (aComp != bComp) return bComp.compareTo(aComp);

      if (preferNonEmptyGallery && a.galleryCount != b.galleryCount) {
        return b.galleryCount.compareTo(a.galleryCount);
      }
      return (b.timeSent ?? DateTime(0)).compareTo(a.timeSent ?? DateTime(0));
    });
    return sorted;
  }

  List<GroupModel> _matchGroups(List<GroupModel> groups, String target) {
    final trimmed = target.trim().toLowerCase();
    if (trimmed.isEmpty) return const [];
    final scored = <({GroupModel group, int score})>[];
    for (final g in groups) {
      var score = 0;
      final name = g.name.toLowerCase();
      final fullName = g.nameWithPosition.toLowerCase();
      final place = g.effectiveLivingPlace.toLowerCase();
      if (name == trimmed || fullName == trimmed) {
        score = 100;
      } else if (AiAppQuerySolver.containsWholeWord(fullName, trimmed)) {
        score = 80;
      } else if (fullName.contains(trimmed) || name.contains(trimmed)) {
        score = 60;
      } else if (place.contains(trimmed) ||
          (g.queendom?.toLowerCase().contains(trimmed) ?? false) ||
          (g.family?.toLowerCase().contains(trimmed) ?? false)) {
        score = 40;
      } else {
        final words = trimmed
            .split(RegExp(r'\s+'))
            .where((w) => w.length >= 2)
            .toList();
        if (words.isNotEmpty &&
            words.every(
              (w) => fullName.contains(w) || place.contains(w),
            )) {
          score = 35;
        }
      }
      if (score > 0) scored.add((group: g, score: score));
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.map((e) => e.group).toList();
  }

  List<ChatContact> _matchContacts(List<ChatContact> contacts, String target) {
    final trimmed = target.trim().toLowerCase();
    if (trimmed.isEmpty) return const [];
    return contacts.where((c) => _matchesNameTerm(c.name, trimmed)).toList();
  }

  bool _matchesNameTerm(String candidate, String query) {
    final cLower = candidate.trim().toLowerCase();
    final qLower = query.trim().toLowerCase();
    if (cLower.isEmpty || qLower.isEmpty) return false;
    return cLower == qLower ||
        cLower.contains(qLower) ||
        AiAppQuerySolver.containsWholeWord(cLower, qLower);
  }

  List<T> _pickUnique<T>(
    List<T> items, {
    required String Function(T) urlOf,
    required AiMediaPickStrategy pick,
    required int count,
  }) {
    final seen = <String>{};
    final deduped = <T>[];
    for (final item in items) {
      final url = urlOf(item).trim();
      if (url.isNotEmpty && seen.add(url)) {
        deduped.add(item);
      }
    }
    if (deduped.isEmpty) return const [];

    List<T> ordered;
    switch (pick) {
      case AiMediaPickStrategy.latest:
        ordered = deduped;
        break;
      case AiMediaPickStrategy.oldest:
        ordered = deduped.reversed.toList();
        break;
      case AiMediaPickStrategy.random:
        ordered = List<T>.of(deduped)..shuffle(_random);
        break;
    }
    return ordered.take(count.clamp(1, 4)).toList();
  }

  String _extractCleanMediaUrl(String? raw, {String? textFallback}) {
    if (raw != null && raw.trim().isNotEmpty) {
      final trimmed = raw.trim();
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map && decoded['url'] != null) {
          final clean = sanitizeMediaUrl(decoded['url'].toString());
          if (clean != null && clean.isNotEmpty) return clean;
        }
      } catch (_) {}
      final clean = sanitizeMediaUrl(trimmed);
      if (clean != null && clean.isNotEmpty) return clean;
    }
    if (textFallback != null && textFallback.trim().isNotEmpty) {
      final clean = sanitizeMediaUrl(textFallback.trim());
      if (clean != null && clean.startsWith('http')) return clean;
    }
    return '';
  }

  String? _cleanCaption(String text, String url) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || trimmed == url) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return null;
    }
    return trimmed;
  }

  bool _isVideoUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('/video/upload') ||
        lower.endsWith('.mp4') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.m4v') ||
        lower.endsWith('.avi') ||
        lower.endsWith('.mkv');
  }

  Map<String, dynamic>? _tryDecodeJsonMap(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }
}

/// Deterministic natural-language fallback for AI image requests when free text
/// LLMs forget `<action>` tags, claim they cannot send images, or hit rate limits.
class AiMediaIntentResolver {
  AiMediaIntentResolver._();

  static final RegExp _countOrMetaPattern = RegExp(
    r'\b(how many|how much|count|counts|total|number of|zero photos|empty gallery|most photos|least photos|open photo|open gallery)\b',
    caseSensitive: false,
  );

  static final RegExp _generateVerbPattern = RegExp(
    r'\b(create|generate|make|draw|paint|sketch|design|render|imagine)\b',
    caseSensitive: false,
  );

  static final RegExp _visualNounPattern = RegExp(
    r'\b(image|images|pic|pics|picture|pictures|photo|photos|art|artwork|drawing|painting|portrait|wallpaper|illustration)\b',
    caseSensitive: false,
  );

  static final RegExp _sendActionPattern = RegExp(
    r'\b(send|show|give|share|fetch|pull|get|bring|grab|pick|take|post)\b',
    caseSensitive: false,
  );

  static final RegExp _profilePicPattern = RegExp(
    r'\b(profile\s*pic(?:ture)?s?|profile\s*photos?|dp|pfp|avatars?|selfie|user\s*pics?|group\s*pics?|group\s*icon)\b',
    caseSensitive: false,
  );

  static final RegExp _galleryPattern = RegExp(
    r'\b(gallery|galleries|bookmark|bookmarks)\b',
    caseSensitive: false,
  );

  static final RegExp _chatPattern = RegExp(
    r'\b(chat|chats|messages?|roleplay)\b',
    caseSensitive: false,
  );

  static final RegExp _refusalPattern = RegExp(
    r"(cannot|can't|unable to|do not have|don't have|as an ai|text-based|text only|cannot generate|can't generate|cannot send|can't send|cannot display|cannot view)",
    caseSensitive: false,
  );

  static bool looksLikeFalseMediaRefusal(String reply) =>
      _refusalPattern.hasMatch(reply);

  static String buildSuccessReplyForAttachments(
    List<AiChatMediaAttachment> attachments, {
    required AiCharacterId character,
  }) {
    final profile = aiCharacterById(character);
    if (attachments.length == 1) {
      final first = attachments.first;
      switch (first.sourceType) {
        case AiMediaSourceType.generated:
          return 'Here is the image I created for you as ${profile.shortName}! ✨';
        case AiMediaSourceType.gallery:
          return 'Here is that photo from ${first.sourceLabel ?? 'the gallery'}!';
        case AiMediaSourceType.chat:
          return 'Here is that photo from ${first.sourceLabel ?? 'chat'}!';
        case AiMediaSourceType.groupProfile:
        case AiMediaSourceType.userProfile:
        case AiMediaSourceType.companionAvatar:
          return 'Here is ${first.sourceLabel ?? 'the profile picture'}!';
      }
    }
    return 'Here are ${attachments.length} images ready for you! ✨';
  }

  static List<AiMediaRequest> inferFromUserPrompt(
    String query, {
    required AiCharacterId character,
    required AiAppContextSnapshot snapshot,
  }) {
    final trimmed = query.trim();
    if (trimmed.isEmpty || _countOrMetaPattern.hasMatch(trimmed)) {
      return const [];
    }

    final lower = trimmed.toLowerCase();
    final requests = <AiMediaRequest>[];
    final pick = _detectPickStrategy(lower);
    final count = _detectRequestedCount(lower);
    final matchedGroup = _findFirstMentionedGroupName(trimmed, snapshot.groups);
    final matchedContact =
        _findFirstMentionedContactName(trimmed, snapshot.directContacts);

    final hasGalleryOrChatScope =
        _galleryPattern.hasMatch(lower) || _chatPattern.hasMatch(lower);

    // 1. Profile pic(s) of user and/or groups
    final asksProfilePic = _profilePicPattern.hasMatch(lower) ||
        (!hasGalleryOrChatScope &&
            _sendActionPattern.hasMatch(lower) &&
            (lower.contains('my pic') ||
                lower.contains('my photo') ||
                lower.contains('your pic') ||
                lower.contains('your photo')));

    if (asksProfilePic) {
      final mentionsSelf = RegExp(r'\b(my|mine|myself|user|users)\b',
              caseSensitive: false)
          .hasMatch(lower);
      final mentionsGroups =
          RegExp(r'\b(group|groups)\b', caseSensitive: false).hasMatch(lower) ||
              matchedGroup != null;
      final mentionsCompanion = RegExp(
              r'\b(your|yourself|selfie)\b',
              caseSensitive: false)
          .hasMatch(lower);
      final extractedName = matchedGroup ??
          matchedContact ??
          _extractSubjectNameFromProfilePrompt(trimmed);

      if (mentionsSelf && mentionsGroups) {
        requests.add(
          AiMediaRequest(
            type: AiMediaRequestType.profilePic,
            targetType: 'self',
            targetName: 'me',
            pick: pick,
          ),
        );
        requests.add(
          AiMediaRequest(
            type: AiMediaRequestType.profilePic,
            targetType: 'group',
            targetName: matchedGroup,
            pick: pick,
            count: matchedGroup != null ? 1 : count.clamp(2, 3),
          ),
        );
      } else if (mentionsCompanion &&
          !mentionsGroups &&
          matchedContact == null) {
        requests.add(
          const AiMediaRequest(
            type: AiMediaRequestType.profilePic,
            targetType: 'companion',
          ),
        );
      } else if (mentionsGroups) {
        requests.add(
          AiMediaRequest(
            type: AiMediaRequestType.profilePic,
            targetType: 'group',
            targetName: matchedGroup,
            pick: pick,
            count: (lower.contains('groups') || lower.contains('pics')) &&
                    matchedGroup == null
                ? count.clamp(2, 3)
                : 1,
          ),
        );
      } else if (matchedContact != null) {
        requests.add(
          AiMediaRequest(
            type: AiMediaRequestType.profilePic,
            targetType: 'user',
            targetName: matchedContact,
          ),
        );
      } else if (mentionsSelf || lower.contains('user')) {
        final isExplicitSelf =
            RegExp(r'\b(my|mine|myself)\b', caseSensitive: false)
                .hasMatch(lower);
        requests.add(
          AiMediaRequest(
            type: AiMediaRequestType.profilePic,
            targetType: isExplicitSelf ? 'self' : 'user',
            targetName: isExplicitSelf ? 'me' : extractedName,
            count: lower.contains('users') ? count.clamp(2, 3) : 1,
            pick: pick,
          ),
        );
      } else {
        requests.add(
          AiMediaRequest(
            type: AiMediaRequestType.profilePic,
            targetType: 'auto',
            targetName: extractedName,
            pick: pick,
            count: count,
          ),
        );
      }
    }

    // 2. Gallery photos (from gallery or bookmarks)
    if (_galleryPattern.hasMatch(lower) &&
        (_visualNounPattern.hasMatch(lower) || _sendActionPattern.hasMatch(lower))) {
      requests.add(
        AiMediaRequest(
          type: AiMediaRequestType.galleryImage,
          targetName: matchedGroup,
          query: lower.contains('bookmark') ? 'bookmark' : null,
          targetType: lower.contains('bookmark') ? 'bookmark' : null,
          pick: pick,
          count: count,
        ),
      );
    }

    // 3. Chat photos (group chat or 1-to-1 chat)
    if (_chatPattern.hasMatch(lower) &&
        _visualNounPattern.hasMatch(lower) &&
        (_sendActionPattern.hasMatch(lower) || lower.contains('from chat'))) {
      final isDirect = RegExp(r'\b(1-to-1|1-on-1|direct|personal|dm)\b',
              caseSensitive: false)
          .hasMatch(lower) ||
          (matchedContact != null && matchedGroup == null);
      requests.add(
        AiMediaRequest(
          type: AiMediaRequestType.chatImage,
          targetName: matchedGroup ?? matchedContact,
          targetType: isDirect ? 'direct' : (matchedGroup != null ? 'group' : 'auto'),
          pick: pick,
          count: count,
        ),
      );
    }

    // 4. AI image creation / generation
    final asksCreation = (_generateVerbPattern.hasMatch(lower) &&
            _visualNounPattern.hasMatch(lower)) ||
        (_sendActionPattern.hasMatch(lower) &&
            (lower.contains('own image') ||
                lower.contains('own picture') ||
                lower.contains('own pic') ||
                lower.contains('own photo') ||
                lower.contains('ai image')));

    if (asksCreation) {
      requests.add(
        AiMediaRequest(
          type: AiMediaRequestType.generateImage,
          prompt: _extractCreativePrompt(trimmed, aiCharacterById(character)),
        ),
      );
    }

    return requests;
  }

  static String? _extractSubjectNameFromProfilePrompt(String rawQuery) {
    var cleaned = rawQuery.trim();
    cleaned = cleaned.replaceFirst(
      RegExp(
        r'^(?:hey\s+|hi\s+)?(?:sakura|hinata|nami|makima)[,\s]+',
        caseSensitive: false,
      ),
      '',
    );
    cleaned = cleaned.replaceAll(
      RegExp(
        r'\b(?:please|can you|could you|send|show|give|share|fetch|pull|get|bring|the|me|a|an|profile\s*pic(?:ture)?s?|profile\s*photos?|dp|pfp|avatars?|user\s*pics?|group\s*pics?|of|for|user|users|group|groups)\b',
        caseSensitive: false,
      ),
      ' ',
    );
    cleaned = cleaned.replaceAll(RegExp(r"'s\b", caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), ' ').trim();
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ');
    return cleaned.length >= 2 ? cleaned : null;
  }

  static AiMediaPickStrategy _detectPickStrategy(String lower) {
    if (RegExp(r'\b(random|any|surprise)\b').hasMatch(lower)) {
      return AiMediaPickStrategy.random;
    }
    if (RegExp(r'\b(oldest|first)\b').hasMatch(lower)) {
      return AiMediaPickStrategy.oldest;
    }
    return AiMediaPickStrategy.latest;
  }

  static int _detectRequestedCount(String lower) {
    final match = RegExp(
      r'\b([2-4])\s+(?:[a-z-]+\s+){0,2}(?:images?|photos?|pics?|pictures?|dps?|avatars?)\b',
    ).firstMatch(lower);
    if (match != null) {
      return int.tryParse(match.group(1)!) ?? 1;
    }
    if (RegExp(r'\b(few|multiple|some|both)\b').hasMatch(lower)) {
      return 2;
    }
    return 1;
  }

  static String? _findFirstMentionedGroupName(
    String query,
    List<GroupModel> groups,
  ) {
    final matches = AiAppQuerySolver.matchGroupsForQuery(groups, query);
    if (matches.isEmpty) return null;
    return matches.first.nameWithPosition.isNotEmpty
        ? matches.first.nameWithPosition
        : matches.first.name;
  }

  static String? _findFirstMentionedContactName(
    String query,
    List<ChatContact> contacts,
  ) {
    for (final c in contacts) {
      final name = c.name.trim();
      if (name.length < 2) continue;
      if (AiAppQuerySolver.containsWholeWord(query, name)) {
        return name;
      }
    }
    return null;
  }

  static String _extractCreativePrompt(
    String rawQuery,
    AiCharacterProfile profile,
  ) {
    var cleaned = rawQuery.trim();
    cleaned = cleaned.replaceFirst(
      RegExp(
        r'^(?:hey\s+|hi\s+)?(?:sakura|hinata|nami|makima)[,\s]+',
        caseSensitive: false,
      ),
      '',
    );
    cleaned = cleaned.replaceFirst(
      RegExp(
        r'^(?:please\s+|can you\s+|could you\s+)?(?:create|generate|make|draw|paint|sketch|design|render|send me|show me)\s+(?:your\s+own\s+|an?\s+|some\s+)?(?:ai\s+)?(?:image|picture|pic|photo|artwork|art|drawing|painting)\s*(?:of|about|showing|for)?\s*',
        caseSensitive: false,
      ),
      '',
    );
    cleaned = cleaned.trim();
    if (cleaned.length < 4 ||
        RegExp(r'^(?:and\s+send(?:\s+it)?(?:\s+to\s+me)?|for\s+me)$',
                caseSensitive: false)
            .hasMatch(cleaned)) {
      return 'anime digital art of ${profile.mistressQueen} in a radiant golden sanctuary with glowing lanterns and flower petals, cinematic lighting, high detail';
    }
    return cleaned;
  }
}
