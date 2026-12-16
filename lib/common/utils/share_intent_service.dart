import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_handler/share_handler.dart';
import 'package:worship_chat/common/utils/instagram_profile_downloader_service.dart';
import 'package:worship_chat/common/utils/social_media_link_extractor.dart';
import 'package:worship_chat/common/utils/utils.dart';

/// Tracks the latest chat/group send error without altering controller signatures.
class MediaSendTracker {
  MediaSendTracker._();

  static String? _lastError;
  static String? get lastError => _lastError;

  static void clear() {
    _lastError = null;
  }

  static void recordFailure(Object error) {
    _lastError = error.toString();
  }
}

enum SharedPayloadType {
  image,
  video,
  text,
  file,
}

class SharedPayload {
  final List<File> files;
  final String? text;
  final SharedPayloadType type;

  const SharedPayload({
    this.files = const [],
    this.text,
    required this.type,
  });

  bool get isEmpty =>
      files.isEmpty && (text == null || text!.trim().isEmpty);
  bool get isNotEmpty => !isEmpty;
  bool get isTextOnly =>
      (type == SharedPayloadType.text) ||
      (files.isEmpty && text != null && text!.trim().isNotEmpty);
  bool get isMedia => files.isNotEmpty;
  bool get canUploadToGallery =>
      type == SharedPayloadType.image && files.isNotEmpty;

  bool get isYouTube {
    if (text == null) return false;
    final lower = text!.toLowerCase();
    return lower.contains('youtube.com') || lower.contains('youtu.be');
  }

  String? get extractedUrl =>
      SocialMediaLinkExtractor.extractFirstUrlFromText(text);

  bool get isInstagram {
    final target = extractedUrl ?? text;
    if (target == null) return false;
    final lower = target.toLowerCase();
    return lower.contains('instagram.com') || lower.contains('instagr.am');
  }

  bool get isXTwitter {
    if (text == null) return false;
    final lower = text!.toLowerCase();
    return lower.contains('twitter.com') || lower.contains('x.com');
  }

  bool get isWebLink {
    if (text == null) return false;
    final lower = text!.trim().toLowerCase();
    return lower.startsWith('http://') || lower.startsWith('https://');
  }

  bool get isInstagramProfile =>
      InstagramProfileDownloaderService.isInstagramProfileUrl(text);

  bool get hasExtractableMediaLink =>
      extractedUrl != null && !isYouTube && !isInstagramProfile;

  String get displayTitle {
    if (isYouTube) return 'YouTube Link';
    if (isInstagramProfile) return 'Instagram Profile';
    if (isInstagram) return 'Instagram Post';
    if (isXTwitter) return 'X / Twitter Post';
    if (isWebLink) return 'Web Link';
    if (isTextOnly) return 'Shared Text';
    if (type == SharedPayloadType.video) {
      return files.length == 1 ? '1 Video' : '${files.length} Videos';
    }
    if (type == SharedPayloadType.image) {
      return files.length == 1 ? '1 Photo' : '${files.length} Photos';
    }
    return files.length == 1 ? '1 File' : '${files.length} Files';
  }
}

final sharedFilesProvider =
    NotifierProvider<SharedFilesNotifier, List<File>>(SharedFilesNotifier.new);

class SharedFilesNotifier extends Notifier<List<File>> {
  @override
  List<File> build() => [];

  void setFiles(List<File> files) => state = files;

  void clear() {
    state = [];
    // Reset the native intent so it doesn't replay on next app restart
    try {
      ShareHandler.instance.resetInitialSharedMedia();
    } catch (_) {}
  }
}

final sharedPayloadProvider =
    NotifierProvider<SharedPayloadNotifier, SharedPayload?>(
      SharedPayloadNotifier.new,
    );

class SharedPayloadNotifier extends Notifier<SharedPayload?> {
  @override
  SharedPayload? build() => null;

  void setPayload(SharedPayload payload) => state = payload;

  void clear() {
    state = null;
    try {
      ShareHandler.instance.resetInitialSharedMedia();
    } catch (_) {}
  }
}

SharedPayload extractSharedPayload(SharedMedia media) {
  final content = media.content?.trim();
  final attachments =
      media.attachments?.whereType<SharedAttachment>().toList() ?? [];

  final List<File> files = [];
  SharedPayloadType type = SharedPayloadType.text;

  if (attachments.isNotEmpty) {
    bool hasVideo = false;
    bool hasImage = false;
    bool hasFile = false;

    for (final a in attachments) {
      final path = normalizeExternalFilePath(a.path);
      if (path.isEmpty) continue;
      final file = File(path);
      files.add(file);

      final lower = path.toLowerCase();
      if (a.type == SharedAttachmentType.video ||
          lower.endsWith('.mp4') ||
          lower.endsWith('.mov') ||
          lower.endsWith('.mkv') ||
          lower.endsWith('.avi') ||
          lower.endsWith('.webm') ||
          lower.endsWith('.3gp')) {
        hasVideo = true;
      } else if (a.type == SharedAttachmentType.image ||
          isSupportedExternalImagePath(path)) {
        hasImage = true;
      } else {
        hasFile = true;
      }
    }

    if (hasVideo) {
      type = SharedPayloadType.video;
    } else if (hasImage) {
      type = SharedPayloadType.image;
    } else if (hasFile) {
      type = SharedPayloadType.file;
    }
  }

  if (files.isEmpty && content != null && content.isNotEmpty) {
    type = SharedPayloadType.text;
  }

  return SharedPayload(
    files: files,
    text: (content != null && content.isNotEmpty) ? content : null,
    type: type,
  );
}

List<File> extractImageFiles(SharedMedia media) {
  if (media.attachments == null) return [];
  return media.attachments!
      .where((a) {
        if (a == null) return false;
        final path = normalizeExternalFilePath(a.path);
        if (path.isEmpty) return false;
        return a.type == SharedAttachmentType.image ||
            isSupportedExternalImagePath(path);
      })
      .map((a) => File(normalizeExternalFilePath(a!.path)))
      .toList();
}

/// Validates and normalizes files in a real external share payload before opening UI.
Future<({SharedPayload payload, int droppedCount})>
    sanitizeSharedPayloadForLaunch(
  SharedPayload payload, {
  Directory? outputDir,
}) async {
  if (payload.files.isEmpty) {
    return (payload: payload, droppedCount: 0);
  }

  final rawPaths = payload.files
      .map((f) => normalizeExternalFilePath(f.path))
      .where((path) => path.isNotEmpty)
      .toList();

  final validFiles = await normalizeExternalImageFiles(
    rawPaths,
    outputDir: outputDir,
    requireExisting: true,
    convertRasterToPng: payload.type == SharedPayloadType.image,
  );
  final droppedCount = (payload.files.length - validFiles.length).clamp(0, payload.files.length);

  return (
    payload: SharedPayload(
      files: validFiles,
      text: payload.text,
      type: payload.type,
    ),
    droppedCount: droppedCount,
  );
}
