import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:worship_chat/common/widgets/custom_snackbar.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/models/user_model.dart';

export 'package:worship_chat/common/widgets/ai_companion_bottom_sheet.dart';
export 'package:worship_chat/common/widgets/ai_companion_dialog.dart';
export 'package:worship_chat/common/widgets/ai_companion_pickers.dart';
export 'package:worship_chat/common/widgets/custom_snackbar.dart';

DateTime parseFirestoreTimestamp(dynamic raw, {DateTime? fallback}) {
  if (raw is Timestamp) return raw.toDate();
  if (raw is DateTime) return raw;
  if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
  return fallback ?? DateTime.fromMillisecondsSinceEpoch(0);
}

String? safeCurrentUserId() {
  try {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null && uid.isNotEmpty) return uid;
  } catch (_) {}
  try {
    if (Hive.isBoxOpen('userBox')) {
      final cached = Hive.box<UserModel>('userBox').get('currentUser');
      if (cached != null && cached.uid != null && cached.uid!.isNotEmpty) {
        return cached.uid;
      }
    }
  } catch (_) {}
  return null;
}

User? safeCurrentUser() {
  try {
    return FirebaseAuth.instance.currentUser;
  } catch (_) {
    return null;
  }
}

/// Reads the persisted chat image visibility preference from Hive safely.
Future<bool> readDisplayImagePreference() async {
  try {
    final Box displayImageBox = Hive.isBoxOpen('displayImage')
        ? Hive.box('displayImage')
        : await Hive.openBox('displayImage');
    final value = displayImageBox.get('displayImage');
    return value is bool ? value : true;
  } catch (e) {
    log('⚠️ Failed to read displayImage preference: $e');
    return true;
  }
}

/// Runs [action] immediately when outside a build/mount phase, or schedules it
/// for post-frame execution so providers are never modified during widget build.
void runSafelyAfterBuild(
  bool Function() isMounted,
  VoidCallback action,
) {
  final phase = SchedulerBinding.instance.schedulerPhase;
  if (phase == SchedulerPhase.persistentCallbacks ||
      phase == SchedulerPhase.midFrameMicrotasks) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isMounted()) action();
    });
    return;
  }
  action();
}

/// Limits automatic Hive compaction on small frequently-updated boxes like
/// `userBox`, avoiding excessive `.hivec` churn and deletion races.
bool userBoxCompactionStrategy(int entries, int deletedEntries) =>
    deletedEntries > 500;

/// Returns whether two cached [UserModel] instances hold identical fields.
bool isSameCachedUserModel(UserModel a, UserModel b) {
  return a.uid == b.uid &&
      a.userName == b.userName &&
      a.name == b.name &&
      a.profilePic == b.profilePic &&
      a.isOnline == b.isOnline &&
      a.email == b.email &&
      a.fcmToken == b.fcmToken &&
      a.lastSeen == b.lastSeen &&
      listEquals(a.groupId, b.groupId);
}

Future<void> _userBoxMutationQueue = Future<void>.value();

/// Waits for all queued `userBox` mutations to settle (useful in test tearDown).
@visibleForTesting
Future<void> waitForUserBoxMutations() =>
    _userBoxMutationQueue.catchError((_) {});

Future<T?> _enqueueUserBoxMutation<T>(
  Future<T?> Function() action, {
  bool runInRootZone = false,
}) {
  final completer = Completer<T?>();
  Future<void> run() async {
    try {
      final result = await action();
      if (!completer.isCompleted) {
        completer.complete(result);
      }
    } catch (e) {
      log('⚠️ Safe Hive userBox mutation error ignored: $e');
      if (!completer.isCompleted) {
        completer.complete(null);
      }
    }
  }

  if (runInRootZone) {
    _userBoxMutationQueue = Zone.root.run(
      () => _userBoxMutationQueue.then((_) => Zone.root.run(run)),
    );
  } else {
    _userBoxMutationQueue = _userBoxMutationQueue.then((_) => run());
  }
  return completer.future;
}

/// Serializes and deduplicates [UserModel] writes into Hive `userBox` while
/// absorbing filesystem compaction errors such as missing `.hivec` temp files.
/// Returns `true` if a write was performed, or `false` if skipped/failed.
Future<bool> cacheUserInHiveSafely(
  String key,
  UserModel user, {
  Box<UserModel>? boxOverride,
}) async {
  final result = await _enqueueUserBoxMutation<bool>(() async {
    final Box<UserModel>? box = boxOverride ??
        (Hive.isBoxOpen('userBox') ? Hive.box<UserModel>('userBox') : null);
    if (box == null) return false;
    final existing = box.get(key);
    if (existing != null && isSameCachedUserModel(existing, user)) {
      return false;
    }
    await box.put(key, user);
    return true;
  }, runInRootZone: boxOverride == null);
  return result ?? false;
}

/// Serializes and deduplicates caching `'currentUser'` in Hive `userBox`.
Future<bool> cacheCurrentUserSafely(
  UserModel user, {
  Box<UserModel>? boxOverride,
}) {
  return cacheUserInHiveSafely('currentUser', user, boxOverride: boxOverride);
}

/// Safely removes `'currentUser'` from Hive `userBox` using the serialized queue.
Future<void> clearCachedCurrentUserSafely({
  Box<UserModel>? boxOverride,
}) async {
  await _enqueueUserBoxMutation<void>(() async {
    final Box<UserModel>? box = boxOverride ??
        (Hive.isBoxOpen('userBox') ? Hive.box<UserModel>('userBox') : null);
    if (box == null || !box.containsKey('currentUser')) return;
    await box.delete('currentUser');
  }, runInRootZone: boxOverride == null);
}

void showSnackBar({
  required BuildContext context,
  required String content,
  String? title,
  SnackBarType? type,
  Duration duration = const Duration(milliseconds: 3200),
  String? actionLabel,
  VoidCallback? onAction,
  IconData? customIcon,
}) {
  AppSnackBar.show(
    context,
    message: content,
    title: title,
    type: type,
    duration: duration,
    actionLabel: actionLabel,
    onAction: onAction,
    customIcon: customIcon,
  );
}

/// Picks a single image from [source] (gallery or camera on mobile, file picker on desktop).
const Set<String> supportedExternalImageExtensions = {
  '.jpg',
  '.jpeg',
  '.png',
  '.webp',
  '.gif',
  '.heic',
  '.heif',
  '.bmp',
  '.tif',
  '.tiff',
  '.avif',
};

const Set<String> convertibleRasterImageExtensions = {
  '.bmp',
  '.tif',
  '.tiff',
};

/// Decodes `file://` URIs and strips wrapping quotes from external file paths.
String normalizeExternalFilePath(String rawPath) {
  final trimmed = rawPath.trim();
  if (trimmed.isEmpty) return '';
  final unquoted = (trimmed.startsWith('"') && trimmed.endsWith('"')) ||
          (trimmed.startsWith("'") && trimmed.endsWith("'"))
      ? trimmed.substring(1, trimmed.length - 1).trim()
      : trimmed;
  if (unquoted.startsWith('file://')) {
    final uri = Uri.tryParse(unquoted);
    if (uri != null && uri.scheme == 'file') {
      try {
        return p.normalize(uri.toFilePath());
      } catch (_) {}
    }
    try {
      return p.normalize(Uri.decodeFull(unquoted.replaceFirst('file://', '')));
    } catch (_) {
      return p.normalize(unquoted.replaceFirst('file://', ''));
    }
  }
  return p.normalize(unquoted);
}

bool isSupportedExternalImagePath(String rawPath) {
  final clean = normalizeExternalFilePath(rawPath);
  if (clean.isEmpty) return false;
  return supportedExternalImageExtensions.contains(
    p.extension(clean).toLowerCase(),
  );
}

/// Top-level isolate entrypoint that converts `.bmp` / `.tif` / `.tiff` raster files to PNG.
Future<Uint8List?> convertRasterImageFileToPng(String filePath) async {
  try {
    final file = File(filePath);
    if (!file.existsSync() || file.lengthSync() <= 0) return null;
    final rawBytes = await file.readAsBytes();
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) return null;
    final baked = img.bakeOrientation(decoded);
    return Uint8List.fromList(img.encodePng(baked));
  } catch (_) {
    return null;
  }
}

/// Normalizes external image paths, filters out missing or empty files, and converts
/// desktop/external raster-only formats (`.bmp`/`.tif`/`.tiff`) to `.png`.
Future<List<File>> normalizeExternalImageFiles(
  Iterable<String> rawPaths, {
  Directory? outputDir,
  bool requireExisting = true,
  bool convertRasterToPng = true,
}) async {
  final seen = <String>{};
  final candidates = <String>[];

  for (final raw in rawPaths) {
    final cleanPath = normalizeExternalFilePath(raw);
    if (cleanPath.isEmpty || !seen.add(cleanPath)) continue;
    if (requireExisting) {
      try {
        final file = File(cleanPath);
        if (!file.existsSync() || file.lengthSync() <= 0) continue;
      } catch (_) {
        continue;
      }
    }
    candidates.add(cleanPath);
  }

  if (candidates.isEmpty) return const <File>[];

  final result = List<File?>.filled(candidates.length, null);
  final convertibleIndices = <int>[];

  for (var i = 0; i < candidates.length; i++) {
    final path = candidates[i];
    final ext = p.extension(path).toLowerCase();
    if (convertRasterToPng && convertibleRasterImageExtensions.contains(ext)) {
      convertibleIndices.add(i);
    } else {
      result[i] = File(path);
    }
  }

  if (convertibleIndices.isNotEmpty) {
    final tempDir = outputDir ??
        Directory(p.join(Directory.systemTemp.path, 'worship_chat_external_img'));
    if (!tempDir.existsSync()) {
      tempDir.createSync(recursive: true);
    }
    const batchSize = 4;
    for (var start = 0; start < convertibleIndices.length; start += batchSize) {
      final end = (start + batchSize).clamp(0, convertibleIndices.length);
      final chunk = convertibleIndices.sublist(start, end);
      await Future.wait(
        chunk.map((idx) async {
          final path = candidates[idx];
          try {
            final pngBytes = await compute(convertRasterImageFileToPng, path);
            if (pngBytes != null && pngBytes.isNotEmpty) {
              final pngFile = File(
                p.join(tempDir.path, 'ext_${const Uuid().v4()}.png'),
              );
              await pngFile.writeAsBytes(pngBytes, flush: false);
              result[idx] = pngFile;
              return;
            }
          } catch (e) {
            log('Failed converting external image $path to PNG: $e');
          }
          result[idx] = File(path);
        }),
      );
    }
  }

  return result.whereType<File>().toList();
}

Future<File?> pickImageFromSource(
  BuildContext context, {
  ImageSource source = ImageSource.gallery,
  Future<String?> Function()? pickerOverride,
}) async {
  try {
    String? rawPath;
    if (pickerOverride != null) {
      rawPath = await pickerOverride();
    } else if (AppCapabilities.current.isDesktop) {
      final files = await FilePicker.pickFiles(type: FileType.image);
      rawPath = files.isEmpty ? null : files.first.path;
    } else {
      final pickedImage = await ImagePicker().pickImage(source: source);
      rawPath = pickedImage?.path;
    }

    if (rawPath == null || rawPath.trim().isEmpty) return null;
    final normalized = await normalizeExternalImageFiles([rawPath]);
    if (normalized.isEmpty) {
      if (context.mounted) {
        AppSnackBar.error(
          context,
          'Selected image file was empty or unavailable.',
        );
      }
      return null;
    }
    return normalized.first;
  } catch (e) {
    log('pickImageFromSource error: $e');
    if (context.mounted) {
      AppSnackBar.error(context, 'Could not pick image: $e');
    }
  }
  return null;
}

Future<File?> pickImageFromGallery(BuildContext context) =>
    pickImageFromSource(context, source: ImageSource.gallery);

/// Pick multiple images from the gallery (returns a list, possibly empty).
Future<List<File>> pickMultipleImagesFromGallery(
  BuildContext context, {
  Future<List<String>> Function()? pickerOverride,
}) async {
  try {
    final List<String> rawPaths;
    if (pickerOverride != null) {
      rawPaths = await pickerOverride();
    } else if (AppCapabilities.current.isDesktop) {
      final files = await FilePicker.pickFiles(type: FileType.image);
      rawPaths = files.map((file) => file.path).whereType<String>().toList();
    } else {
      final pickedImages = await ImagePicker().pickMultiImage();
      rawPaths = pickedImages.map((x) => x.path).toList();
    }

    final nonEmptyRaw = rawPaths.where((r) => r.trim().isNotEmpty).toList();
    if (nonEmptyRaw.isEmpty) return [];

    final normalized = await normalizeExternalImageFiles(nonEmptyRaw);
    if (normalized.isEmpty && context.mounted) {
      AppSnackBar.error(
        context,
        'Selected image files were empty or inaccessible.',
      );
    }
    return normalized;
  } catch (e) {
    log('pickMultipleImagesFromGallery: $e');
    if (context.mounted) {
      AppSnackBar.error(context, 'Could not pick images: $e');
    }
  }
  return [];
}

Future<File?> pickVideoFromGallery(BuildContext context) async {
  File? video;
  try {
    final pickedVideo = await ImagePicker().pickVideo(
      source: ImageSource.gallery,
    );
    if (pickedVideo != null) {
      video = File(pickedVideo.path);
    }
    return video;
  } catch (e) {
    log("$e");
    showSnackBar(context: context, content: e.toString());
  }
  return null;
}

/// Records a video using the device camera and validates that the output file is non-empty.
Future<File?> recordVideoFromCamera(
  BuildContext context, {
  Future<XFile?> Function()? pickerOverride,
}) async {
  try {
    final picked = await (pickerOverride?.call() ??
        ImagePicker().pickVideo(source: ImageSource.camera));
    if (picked == null) return null;
    final file = File(picked.path);
    if (!file.existsSync() || file.lengthSync() <= 0) {
      if (context.mounted) {
        AppSnackBar.error(
          context,
          'Recorded video file was empty. Please try again.',
        );
      }
      return null;
    }
    return file;
  } catch (e) {
    log('recordVideoFromCamera error: $e');
    if (context.mounted) {
      AppSnackBar.error(context, 'Could not record video: $e');
    }
    return null;
  }
}

/// Pick multiple videos from the gallery using FilePicker (returns a list).
Future<List<File>> pickMultipleVideosFromGallery(BuildContext context) async {
  try {
    // FilePicker.pickFiles() in v13 always returns List<PlatformFile>
    // and natively supports multi-pick.
    final files = await FilePicker.pickFiles(type: FileType.video);
    if (files.isNotEmpty) {
      return files
          .where((pf) => pf.path != null)
          .map((pf) => File(pf.path!))
          .toList();
    }
  } catch (e) {
    log('pickMultipleVideosFromGallery: $e');
    showSnackBar(context: context, content: e.toString());
  }
  return [];
}

/// Converts keyboard-inserted content (e.g. GIFs/stickers chosen from Gboard/keyboard)
/// into a local File suitable for preview and Cloudinary upload.
Future<File?> getFileFromKeyboardInsertedContent(
  KeyboardInsertedContent content, [
  Directory? targetDir,
]) async {
  try {
    String ext = 'gif';
    final mime = content.mimeType.toLowerCase();
    if (mime.contains('png')) {
      ext = 'png';
    } else if (mime.contains('jpeg') || mime.contains('jpg')) {
      ext = 'jpg';
    } else if (mime.contains('webp')) {
      ext = 'webp';
    } else if (mime.contains('gif')) {
      ext = 'gif';
    } else if (mime.contains('heic')) {
      ext = 'heic';
    } else if (mime.contains('heif')) {
      ext = 'heif';
    } else if (mime.contains('bmp')) {
      ext = 'bmp';
    } else if (mime.contains('tiff') || mime.contains('tif')) {
      ext = 'tiff';
    } else if (mime.contains('avif')) {
      ext = 'avif';
    } else if (content.uri.contains('.')) {
      final uriExt = content.uri.split('.').last.split('?').first.split('#').first.toLowerCase();
      if (const [
        'gif',
        'png',
        'jpg',
        'jpeg',
        'webp',
        'heic',
        'heif',
        'bmp',
        'tif',
        'tiff',
        'avif',
      ].contains(uriExt)) {
        ext = uriExt;
      }
    } else if (mime.startsWith('image/')) {
      ext = 'jpg';
    }

    final dir = targetDir ?? await getTemporaryDirectory();
    final tempFilePath = p.join(dir.path, 'kb_${const Uuid().v4()}.$ext');
    final tempFile = File(tempFilePath);

    // 1. Direct inline data
    if (content.data != null && content.data!.isNotEmpty) {
      await tempFile.writeAsBytes(content.data!);
      log(
        '✅ Saved keyboard content directly from bytes (${content.data!.length} bytes) to $tempFilePath',
      );
      final normalized = await normalizeExternalImageFiles(
        [tempFile.path],
        outputDir: dir,
      );
      return normalized.isEmpty ? null : normalized.first;
    }

    final uriStr = content.uri.trim();
    if (uriStr.isEmpty) return null;

    // 2. Android content:// URI
    if (uriStr.startsWith('content://')) {
      const platform = MethodChannel('my.app/accounts');
      try {
        final dynamic pathResult = await platform.invokeMethod('getFilePath', {
          'uri': uriStr,
        });
        if (pathResult != null &&
            pathResult is String &&
            pathResult.isNotEmpty) {
          final normalized = await normalizeExternalImageFiles(
            [pathResult],
            outputDir: dir,
          );
          if (normalized.isNotEmpty) {
            log('✅ Retrieved file path from platform channel: ${normalized.first.path}');
            return normalized.first;
          }
        }
      } catch (e) {
        log('Warning: getFilePath platform call failed: $e');
      }

      try {
        final dynamic rawBytes = await platform.invokeMethod('readContentUri', {
          'uri': uriStr,
        });
        if (rawBytes != null) {
          final bytes = Uint8List.fromList(List<int>.from(rawBytes));
          if (bytes.isNotEmpty) {
            await tempFile.writeAsBytes(bytes);
            log(
              '✅ Read bytes from content URI via platform channel (${bytes.length} bytes)',
            );
            final normalized = await normalizeExternalImageFiles(
              [tempFile.path],
              outputDir: dir,
            );
            return normalized.isEmpty ? null : normalized.first;
          }
        }
      } catch (e) {
        log('Warning: readContentUri platform call failed: $e');
      }
    }

    // 3. file:// URI (with URL decoding) or local file path
    if (uriStr.startsWith('file://') ||
        (!uriStr.startsWith('http://') && !uriStr.startsWith('https://'))) {
      final normalized = await normalizeExternalImageFiles(
        [uriStr],
        outputDir: dir,
      );
      if (normalized.isNotEmpty) return normalized.first;
    }

    // 4. Remote network URL (some keyboards provide http/https URLs)
    if (uriStr.startsWith('http://') || uriStr.startsWith('https://')) {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 20),
        ),
      );
      final response = await dio.get<List<int>>(
        uriStr,
        options: Options(responseType: ResponseType.bytes),
      );
      if (response.statusCode == 200 &&
          response.data != null &&
          response.data!.isNotEmpty) {
        await tempFile.writeAsBytes(response.data!);
        log('✅ Downloaded keyboard content from URL to $tempFilePath');
        final normalized = await normalizeExternalImageFiles(
          [tempFile.path],
          outputDir: dir,
        );
        return normalized.isEmpty ? null : normalized.first;
      }
    }
  } catch (e) {
    log('❌ Error processing keyboard inserted content: $e');
  }
  return null;
}

/// Pick any file / document (.pdf, .zip, .mp3, .apk, .docx, etc.)
Future<File?> pickDocumentFile(BuildContext context) async {
  try {
    final result = await FilePicker.pickFiles(type: FileType.any);
    if (result.isNotEmpty && result.first.path != null) {
      final pickedPath = result.first.path!;
      final file = File(pickedPath);
      if (await file.exists()) {
        final length = await file.length();
        log('✅ Selected document: ${result.first.name} ($length bytes)');
        return file;
      }
    }
  } catch (e) {
    log('❌ Error picking document: $e');
    showSnackBar(context: context, content: 'Could not select file: $e');
  }
  return null;
}

/// Normalizes any remote media URL: trims whitespace, skips `'null'`, and
/// upgrades insecure `http://` public URLs (such as legacy Cloudinary URLs)
/// to `https://` so cleartext connection resets and blocks are avoided.
String? sanitizeMediaUrl(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed == 'null') return null;
  if (trimmed.startsWith('http://')) {
    final uri = Uri.tryParse(trimmed);
    final host = uri?.host.toLowerCase() ?? '';
    final isLocalHost =
        host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '::1' ||
        host.startsWith('10.') ||
        host.startsWith('192.168.');
    if (!isLocalHost) {
      return trimmed.replaceFirst('http://', 'https://');
    }
  }
  return trimmed;
}

/// Sanitizes optional message `fileMessageData` values: upgrades remote `http://`
/// URLs to `https://` while preserving JSON payloads, local paths, and null.
String? sanitizeMessageMediaField(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.startsWith('http://')) {
    return sanitizeMediaUrl(trimmed);
  }
  return raw;
}

/// Extracts a clean URL or local file path from raw `fileMessageData`
/// (handles plain URLs, whitespace, `http://` Cloudinary links, and JSON `{"url": ...}` maps).
String? extractMediaUrlOrRaw(String? raw) {
  if (raw == null) return null;
  var candidate = raw.trim();
  if (candidate.isEmpty || candidate == 'null') return null;
  if (candidate.startsWith('{')) {
    try {
      final decoded = jsonDecode(candidate);
      if (decoded is Map && decoded['url'] != null) {
        final inner = decoded['url'].toString().trim();
        if (inner.isNotEmpty && inner != 'null') {
          candidate = inner;
        }
      }
    } catch (_) {}
  }
  return sanitizeMediaUrl(candidate) ?? candidate;
}

/// Builds a universal H.264/MP4 Cloudinary playback URL for videos whose native
/// encoding or container fails on a receiving device. Returns `null` when [rawUrl]
/// is not a transformable Cloudinary `/video/upload/` URL.
String? getCompatibleCloudinaryVideoUrl(String rawUrl) {
  final clean = extractMediaUrlOrRaw(rawUrl) ?? rawUrl.trim();
  if (!clean.startsWith('https://') && !clean.startsWith('http://')) {
    return null;
  }
  final uri = Uri.tryParse(clean);
  if (uri == null || !uri.host.toLowerCase().contains('cloudinary.com')) {
    return null;
  }
  const uploadToken = '/video/upload/';
  final uploadIdx = uri.path.indexOf(uploadToken);
  if (uploadIdx == -1) return null;

  var afterUpload = uri.path.substring(uploadIdx + uploadToken.length);
  if (afterUpload.isEmpty) return null;
  if (afterUpload.contains('vc_h264') && afterUpload.contains('f_mp4')) {
    return null;
  }

  // Strip any incompatible first-segment transform if before a version or asset path.
  final versionMatch = RegExp(r'^(?:[^/]+/)*(v\d+/.+)$').firstMatch(afterUpload);
  if (versionMatch != null) {
    afterUpload = versionMatch.group(1)!;
  }

  afterUpload = afterUpload.replaceFirst(
    RegExp(r'\.(mov|mkv|avi|webm|3gp|m4v)$', caseSensitive: false),
    '.mp4',
  );
  final transformedPath =
      '${uri.path.substring(0, uploadIdx + uploadToken.length)}f_mp4,vc_h264/$afterUpload';
  return uri.replace(path: transformedPath).toString();
}

/// Returns true when [value] looks like a video file path or video URL.
bool looksLikeVideoPathOrUrl(String? value) {
  final raw = (value ?? '').trim();
  if (raw.isEmpty) return false;
  final lower = raw.toLowerCase();
  if (lower.contains('/video/upload')) return true;
  final pathOnly = lower.split('?').first.split('#').first;
  return pathOnly.endsWith('.mp4') ||
      pathOnly.endsWith('.mov') ||
      pathOnly.endsWith('.webm') ||
      pathOnly.endsWith('.m4v') ||
      pathOnly.endsWith('.avi') ||
      pathOnly.endsWith('.mkv') ||
      pathOnly.endsWith('.3gp');
}

/// Builds a fast JPEG video poster frame URL (`so_0,f_jpg`) for Cloudinary
/// `/video/upload/` URLs, or returns `null` if [rawUrl] is not a Cloudinary video URL.
String? getCloudinaryVideoThumbnailUrl(String rawUrl, {int width = 800}) {
  final clean = extractMediaUrlOrRaw(rawUrl) ?? rawUrl.trim();
  if (!clean.startsWith('https://') && !clean.startsWith('http://')) {
    return null;
  }
  final uri = Uri.tryParse(clean);
  if (uri == null || !uri.host.toLowerCase().contains('cloudinary.com')) {
    return null;
  }
  const uploadToken = '/video/upload/';
  final uploadIdx = uri.path.indexOf(uploadToken);
  if (uploadIdx == -1) return null;

  var afterUpload = uri.path.substring(uploadIdx + uploadToken.length);
  if (afterUpload.isEmpty) return null;

  final versionMatch = RegExp(r'^(?:[^/]+/)*(v\d+/.+)$').firstMatch(afterUpload);
  if (versionMatch != null) {
    afterUpload = versionMatch.group(1)!;
  }

  final hasVideoExt = RegExp(
    r'\.(mp4|mov|mkv|avi|webm|3gp|m4v)$',
    caseSensitive: false,
  ).hasMatch(afterUpload);
  if (hasVideoExt) {
    afterUpload = afterUpload.replaceFirst(
      RegExp(r'\.(mp4|mov|mkv|avi|webm|3gp|m4v)$', caseSensitive: false),
      '.jpg',
    );
  } else if (!afterUpload.toLowerCase().endsWith('.jpg')) {
    afterUpload = '$afterUpload.jpg';
  }

  final transformedPath =
      '${uri.path.substring(0, uploadIdx + uploadToken.length)}so_0,f_jpg,q_auto,w_$width,c_limit/$afterUpload';
  return uri.replace(path: transformedPath).toString();
}

/// Returns a [CachedNetworkImageProvider] with an HTTPS-sanitized URL when [raw]
/// is a valid HTTP/HTTPS URL, or null otherwise.
ImageProvider? safeNetworkImageProvider(String? raw) {
  final clean = sanitizeMediaUrl(raw);
  if (clean == null) return null;
  if (clean.startsWith('https://') || clean.startsWith('http://')) {
    return CachedNetworkImageProvider(clean);
  }
  return null;
}

/// Ensures the given image URL points to the pristine, uncompressed, highest-quality original.
/// If it's a Cloudinary URL that contains transformation parameters (e.g. `f_auto`, `q_auto`,
/// `w_1080`, `c_scale`), those transforms are stripped so the original full-resolution asset
/// is fetched.
String getOriginalHighQualityImageUrl(String url) {
  final sanitized = sanitizeMediaUrl(url);
  if (sanitized == null || sanitized.isEmpty) return url;
  var cleaned = sanitized;

  // Cloudinary URL cleaning
  const uploadToken = '/upload/';
  final uploadIdx = cleaned.indexOf(uploadToken);
  if (uploadIdx != -1) {
    final afterUpload = cleaned.substring(uploadIdx + uploadToken.length);

    // If there is a version prefix (v1234567/...), everything before it is transformation parameters
    final versionRegex = RegExp(r'^(?:[^\/]+\/)*(v\d+\/.+)$');
    final match = versionRegex.firstMatch(afterUpload);
    if (match != null) {
      cleaned =
          cleaned.substring(0, uploadIdx + uploadToken.length) +
          match.group(1)!;
    } else {
      // If there is no version prefix, check if the first path segment is a transformation segment
      final slashIdx = afterUpload.indexOf('/');
      if (slashIdx != -1) {
        final firstSegment = afterUpload.substring(0, slashIdx);
        // Typical Cloudinary transforms contain commas or underscore tags (w_, h_, q_, f_, c_, etc.)
        if (firstSegment.contains(',') ||
            RegExp(r'^(?:[a-z]{1,3}_[a-zA-Z0-9_:\.-]+)+$')
                .hasMatch(firstSegment)) {
          cleaned =
              cleaned.substring(0, uploadIdx + uploadToken.length) +
              afterUpload.substring(slashIdx + 1);
        }
      }
    }
  }

  return cleaned;
}

/// Transforms a remote image URL (especially Cloudinary) to fetch an optimized,
/// fast-loading edge asset (`f_auto,q_auto,w_$width,c_limit`).
/// Reduces payload size by up to 95-99% for instantaneous loading in chat feeds.
String getOptimizedRoleplayImageUrl(String url, {int width = 800}) {
  final sanitized = sanitizeMediaUrl(url);
  if (sanitized == null || sanitized.isEmpty) return url;
  var cleaned = sanitized;

  const uploadToken = '/upload/';
  final uploadIdx = cleaned.indexOf(uploadToken);
  if (uploadIdx != -1) {
    // Strip existing lossy or conflicting transforms first to have a clean URL
    final pristine = getOriginalHighQualityImageUrl(cleaned);
    final pristineIdx = pristine.indexOf(uploadToken);
    if (pristineIdx != -1) {
      final afterUpload = pristine.substring(pristineIdx + uploadToken.length);
      return '${pristine.substring(0, pristineIdx + uploadToken.length)}f_auto,q_auto,w_$width,c_limit/$afterUpload';
    }
  }

  return cleaned;
}

/// Extracts a clean file extension from a media URL (e.g. 'jpg', 'png', 'webp', 'gif').
/// Defaults to [defaultExt] (e.g. 'jpg') if none can be identified.
String getImageExtensionFromUrl(String url, {String defaultExt = 'jpg'}) {
  try {
    final uri = Uri.parse(url);
    final path = uri.path;
    final lastDot = path.lastIndexOf('.');
    if (lastDot != -1 && lastDot < path.length - 1) {
      final ext = path.substring(lastDot + 1).toLowerCase();
      if (['jpg', 'jpeg', 'png', 'webp', 'heic', 'gif', 'bmp'].contains(ext)) {
        return ext;
      }
    }
  } catch (_) {}
  return defaultExt;
}

/// Safe thumbnail renderer for local external images with memory caps (`cacheWidth`)
/// and a clean placeholder fallback when an image format or file fails to decode.
class ExternalImageThumbnail extends StatelessWidget {
  final File file;
  final double? width;
  final double? height;
  final int cacheWidth;
  final BoxFit fit;
  final IconData fallbackIcon;
  final double fallbackIconSize;

  const ExternalImageThumbnail({
    super.key,
    required this.file,
    this.width,
    this.height,
    this.cacheWidth = 220,
    this.fit = BoxFit.cover,
    this.fallbackIcon = Icons.broken_image_outlined,
    this.fallbackIconSize = 24,
  });

  Widget _buildFallback() => Container(
        width: width,
        height: height,
        color: const Color(0xFF1E1A2E),
        alignment: Alignment.center,
        child: Icon(
          fallbackIcon,
          color: Colors.white.withValues(alpha: 0.45),
          size: fallbackIconSize,
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (!file.existsSync() || file.lengthSync() <= 0) {
      return _buildFallback();
    }
    return Image.file(
      file,
      width: width,
      height: height,
      fit: fit,
      cacheWidth: cacheWidth,
      errorBuilder: (_, _, _) => _buildFallback(),
    );
  }
}
