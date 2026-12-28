import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:worship_chat/common/utils/background_task_service.dart';
import 'package:worship_chat/common/utils/file_messages.dart';
import 'package:worship_chat/common/utils/social_media_link_extractor.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_gallery_image.dart';

const int _galleryOptimizeThresholdBytes = 2500000;
const int _galleryMaxUploadDimension = 2880;

typedef GalleryMediaUploader = Future<String?> Function(
  File file,
  String type, {
  void Function(int sent, int total)? onProgress,
});

typedef GalleryRemoteUrlUploader = Future<String?> Function(
  String remoteUrl, {
  String resourceType,
});

bool _imageHasTransparentPixels(img.Image image) {
  if (image.numChannels < 4) return false;
  final stepX = (image.width / 64).ceil().clamp(1, image.width);
  final stepY = (image.height / 64).ceil().clamp(1, image.height);
  for (int y = 0; y < image.height; y += stepY) {
    for (int x = 0; x < image.width; x += stepX) {
      if (image.getPixel(x, y).a < 252) return true;
    }
  }
  return false;
}

/// Optimizes oversized (> 2.5 MB) raster images in a background isolate before upload
/// while preserving smaller files, GIF animations, and transparent assets untouched.
Future<String?> _optimizeGalleryImageToTempPath(String sourcePath) async {
  try {
    final ext = p.extension(sourcePath).toLowerCase();
    if (ext == '.gif') return null;

    final file = File(sourcePath);
    if (!await file.exists()) return null;
    final rawLength = await file.length();
    if (rawLength <= _galleryOptimizeThresholdBytes) return null;

    final rawBytes = await file.readAsBytes();
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) return null;

    var processed = img.bakeOrientation(decoded);
    final maxDim = math.max(processed.width, processed.height);
    final wasResized = maxDim > _galleryMaxUploadDimension;
    if (wasResized) {
      final scale = _galleryMaxUploadDimension / maxDim;
      processed = img.copyResize(
        processed,
        width: (processed.width * scale).round().clamp(1, _galleryMaxUploadDimension),
        height: (processed.height * scale).round().clamp(1, _galleryMaxUploadDimension),
        interpolation: img.Interpolation.average,
      );
    }

    final hasAlpha = _imageHasTransparentPixels(processed);
    if (hasAlpha && !wasResized) {
      return null;
    }

    final List<int> encoded = hasAlpha
        ? img.encodePng(processed)
        : img.encodeJpg(processed, quality: 90);
    if (encoded.isEmpty || encoded.length >= (rawBytes.length * 0.85)) {
      return null;
    }

    final outExt = hasAlpha ? 'png' : 'jpg';
    final tempDir = Directory(
      p.join(Directory.systemTemp.path, 'worship_chat_upload_opt'),
    );
    if (!await tempDir.exists()) {
      await tempDir.create(recursive: true);
    }
    final outFile = File(
      p.join(tempDir.path, 'opt_${const Uuid().v4()}.$outExt'),
    );
    await outFile.writeAsBytes(encoded, flush: false);
    return outFile.path;
  } catch (_) {
    return null;
  }
}

final groupGalleryRepositoryProvider = Provider(
  (ref) => GroupGalleryRepository(
    firestore: FirebaseFirestore.instance,
    auth: FirebaseAuth.instance,
  ),
);

class GroupGalleryRepository {
  final FirebaseFirestore firestore;
  final FirebaseAuth auth;
  final GalleryMediaUploader? imageUploader;
  final GalleryMediaUploader? videoUploader;
  final GalleryRemoteUrlUploader? remoteUrlUploader;

  GroupGalleryRepository({
    required this.firestore,
    required this.auth,
    this.imageUploader,
    this.videoUploader,
    this.remoteUrlUploader,
  });

  // ── Stream all gallery images for a group ─────────────────────────────────
  Stream<List<GroupGalleryImage>> getGalleryStream(String groupId) {
    return firestore
        .collection('groups')
        .doc(groupId)
        .collection('gallery')
        .orderBy('uploadedAt', descending: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            return GroupGalleryImage.fromMap(doc.data());
          }).toList();
        });
  }

  /// Fetches gallery images across multiple group IDs in parallel chunks for
  /// picker UIs, excluding videos and sorting newest-first.
  Future<List<GroupGalleryImage>> getAllGalleryImagesForPicker(
    List<String> groupIds, {
    int maxPerGroup = 60,
  }) async {
    final allImages = <GroupGalleryImage>[];
    for (int i = 0; i < groupIds.length; i += 8) {
      final chunk = groupIds.sublist(
        i,
        i + 8 > groupIds.length ? groupIds.length : i + 8,
      );
      final chunkResults = await Future.wait(
        chunk.map((id) async {
          try {
            final snapshot = await firestore
                .collection('groups')
                .doc(id)
                .collection('gallery')
                .orderBy('uploadedAt', descending: true)
                .limit(maxPerGroup)
                .get();
            return snapshot.docs
                .map((doc) => GroupGalleryImage.fromMap(doc.data()))
                .where((img) => !img.isVideo && img.imageUrl.trim().isNotEmpty)
                .toList();
          } catch (e) {
            log('Error fetching picker gallery for group $id: $e');
            return const <GroupGalleryImage>[];
          }
        }),
      );
      for (final list in chunkResults) {
        allImages.addAll(list);
      }
    }
    allImages.sort((a, b) => b.uploadedAt.compareTo(a.uploadedAt));
    return allImages;
  }

  /// Fetches gallery images across multiple group IDs for multi-gallery shuffling
  Future<List<GroupGalleryImage>> getMultiGalleryImages(List<String> groupIds) async {
    final allImages = <GroupGalleryImage>[];
    for (final id in groupIds) {
      try {
        final snapshot = await firestore
            .collection('groups')
            .doc(id)
            .collection('gallery')
            .get();
        final images = snapshot.docs
            .map((doc) => GroupGalleryImage.fromMap(doc.data()))
            .toList();
        allImages.addAll(images);
      } catch (e) {
        log('Error fetching multi-gallery for group $id: $e');
      }
    }
    return allImages;
  }

  // ── Upload multiple images ────────────────────────────────────────────────
  /// Returns the count of successfully uploaded images.
  Future<int> uploadImages({
    required String groupId,
    required List<File> imageFiles,
    required String uploaderName,
    String? caption,
    void Function(int uploaded, int total)? onProgress,
  }) => _uploadMediaBatch(
    groupId: groupId,
    files: imageFiles,
    isVideo: false,
    uploaderName: uploaderName,
    caption: caption,
    maxConcurrent: 4,
    uploader: imageUploader ?? uploadImageToCloudinary,
    onProgress: onProgress,
  );

  // ── Upload multiple videos ────────────────────────────────────────────────
  /// Returns the count of successfully uploaded videos.
  Future<int> uploadVideos({
    required String groupId,
    required List<File> videoFiles,
    required String uploaderName,
    String? caption,
    void Function(int uploaded, int total)? onProgress,
  }) => _uploadMediaBatch(
    groupId: groupId,
    files: videoFiles,
    isVideo: true,
    uploaderName: uploaderName,
    caption: caption,
    maxConcurrent: 2,
    uploader: videoUploader ?? uploadVideoToCloudinary,
    onProgress: onProgress,
  );

  Future<int> _uploadMediaBatch({
    required String groupId,
    required List<File> files,
    required bool isVideo,
    required String uploaderName,
    required int maxConcurrent,
    required GalleryMediaUploader uploader,
    String? caption,
    void Function(int uploaded, int total)? onProgress,
  }) async {
    final currentUserId = auth.currentUser?.uid;
    if (currentUserId == null) {
      log('❌ ${isVideo ? 'uploadVideos' : 'uploadImages'}: no current user');
      return 0;
    }

    if (files.isEmpty) return 0;

    int? activeTaskId;
    final totalUnits = files.length * 100;
    final singular = isVideo ? 'video' : 'photo';
    final plural = isVideo ? 'videos' : 'photos';
    final itemTitlePrefix = isVideo ? 'Video' : 'Photo';

    return await BackgroundTaskService.instance.runWithBackgroundTask<int>(
      title: 'Uploading to Gallery',
      initialMessage: 'Uploading 1 of ${files.length} $plural...',
      successMessage:
          '${files.length} ${files.length == 1 ? singular : plural} added to gallery',
      kind: AiLiveTaskKind.galleryUpload,
      maxProgress: totalUnits,
      previewFile: isVideo ? null : files.first,
      currentItemLabel: '$itemTitlePrefix 1 of ${files.length}',
      onTaskStarted: (id) => activeTaskId = id,
      task: (updateProgress) async {
        int successCount = 0;
        int completedCount = 0;
        int nextIndex = 0;
        final fractions = List<double>.filled(files.length, 0.0);
        final sentPerFile = List<int>.filled(files.length, 0);
        final totalPerFile = List<int>.filled(files.length, 0);
        var lastLiveUpdate = DateTime.fromMillisecondsSinceEpoch(0);
        final batchBaseTime = DateTime.now();

        void emitAggregateProgress({
          File? previewFile,
          bool force = false,
        }) {
          if (activeTaskId == null) return;
          final now = DateTime.now();
          if (!force && now.difference(lastLiveUpdate).inMilliseconds < 120) {
            return;
          }
          lastLiveUpdate = now;

          final totalFraction = fractions.fold<double>(0.0, (a, b) => a + b);
          final cumulative = (totalFraction * 100).round().clamp(0, totalUnits);
          final totalSent = sentPerFile.fold<int>(0, (a, b) => a + b);
          final totalBytesKnown = totalPerFile.fold<int>(0, (a, b) => a + b);
          final displayStep = (completedCount + 1).clamp(1, files.length);

          BackgroundTaskService.instance.updateLiveContext(
            activeTaskId!,
            progress: cumulative,
            maxProgress: totalUnits,
            bytesSent: totalBytesKnown > 0 ? totalSent : null,
            totalBytes: totalBytesKnown > 0 ? totalBytesKnown : null,
            previewFile: previewFile,
            currentItemLabel: '$itemTitlePrefix $displayStep of ${files.length}',
          );
        }

        Future<void> runWorker() async {
          while (true) {
            final idx = nextIndex;
            if (idx >= files.length) break;
            nextIndex++;

            final originalFile = files[idx];
            File uploadFile = originalFile;
            File? tempOptimizedFile;

            try {
              if (!isVideo) {
                final optimizedPath = await compute(
                  _optimizeGalleryImageToTempPath,
                  originalFile.path,
                );
                if (optimizedPath != null && optimizedPath.isNotEmpty) {
                  tempOptimizedFile = File(optimizedPath);
                  uploadFile = tempOptimizedFile;
                }
              }

              final mediaUrl = await uploader(
                uploadFile,
                'gallery',
                onProgress: (sent, totalBytes) {
                  if (totalBytes <= 0) return;
                  sentPerFile[idx] = sent;
                  totalPerFile[idx] = totalBytes;
                  fractions[idx] = (sent / totalBytes).clamp(0.0, 1.0);
                  emitAggregateProgress(
                    previewFile: isVideo ? null : originalFile,
                    force: sent >= totalBytes,
                  );
                },
              );

              if (mediaUrl == null || mediaUrl.isEmpty) {
                log('⚠️ Cloudinary $singular upload returned null for file $idx');
                continue;
              }

              final imageId = const Uuid().v1();
              String? thumbnailUrl;
              if (!isVideo) {
                thumbnailUrl = await generateAndUploadThumbnailForFile(
                  uploadFile,
                  originalUrl: mediaUrl,
                );
              }
              final galleryMedia = GroupGalleryImage(
                imageId: imageId,
                groupId: groupId,
                imageUrl: mediaUrl,
                uploadedBy: currentUserId,
                uploadedByName: uploaderName,
                uploadedAt: batchBaseTime.add(
                  Duration(milliseconds: files.length - idx),
                ),
                caption: (caption != null && caption.trim().isNotEmpty)
                    ? caption.trim()
                    : null,
                mediaType: isVideo ? 'video' : 'image',
                thumbnailUrl: thumbnailUrl,
              );

              await firestore
                  .collection('groups')
                  .doc(groupId)
                  .collection('gallery')
                  .doc(imageId)
                  .set(galleryMedia.toMap());

              fractions[idx] = 1.0;
              successCount++;
              log('✅ Uploaded gallery $singular ${idx + 1}/${files.length}');
              onProgress?.call(successCount, files.length);
            } catch (e) {
              log('❌ Error uploading gallery $singular $idx: $e');
              fractions[idx] = 1.0;
            } finally {
              completedCount++;
              final totalFraction =
                  fractions.fold<double>(0.0, (a, b) => a + b);
              updateProgress(
                'Uploaded $successCount of ${files.length} $plural',
                progress: (totalFraction * 100).round().clamp(0, totalUnits),
                maxProgress: totalUnits,
              );
              if (tempOptimizedFile != null) {
                try {
                  if (await tempOptimizedFile.exists()) {
                    await tempOptimizedFile.delete();
                  }
                } catch (_) {}
              }
            }
          }
        }

        final workerCount = math.min(maxConcurrent, files.length);
        await Future.wait(
          List.generate(workerCount, (_) => runWorker()),
        );

        // Update group doc with gallery count
        if (successCount > 0) {
          try {
            await firestore.collection('groups').doc(groupId).update({
              'galleryCount': FieldValue.increment(successCount),
              'lastGalleryUpdate': DateTime.now().millisecondsSinceEpoch,
            });
          } catch (e) {
            log('⚠️ Could not update galleryCount on group doc: $e');
          }
        }

        return successCount;
      },
    );
  }

  // ── Add single image from existing URL (Forwarding) ──────────────────────
  Future<bool> addGalleryImageFromUrl({
    required String groupId,
    required String imageUrl,
    required String uploaderName,
    String? caption,
  }) async {
    if (imageUrl.trim().isEmpty) {
      log('❌ addGalleryImageFromUrl: empty imageUrl');
      return false;
    }

    final currentUserId = auth.currentUser?.uid;
    if (currentUserId == null) {
      log('❌ addGalleryImageFromUrl: no authenticated user');
      return false;
    }

    try {
      final imageId = const Uuid().v1();
      final isVideo = imageUrl.contains('/video/upload') ||
          imageUrl.toLowerCase().endsWith('.mp4') ||
          imageUrl.toLowerCase().endsWith('.mov') ||
          imageUrl.toLowerCase().endsWith('.webm') ||
          imageUrl.toLowerCase().endsWith('.m4v');
      final cleanUrl = isVideo
          ? imageUrl.trim()
          : getOriginalHighQualityImageUrl(imageUrl.trim());
      String? inheritedThumbUrl;
      if (!isVideo && cleanUrl.isNotEmpty) {
        try {
          final existingBm = await firestore
              .collection('bookmarks')
              .where('imageUrl', isEqualTo: cleanUrl)
              .limit(1)
              .get();
          if (existingBm.docs.isNotEmpty) {
            final rawThumb =
                existingBm.docs.first.data()['thumbnailUrl']?.toString().trim();
            if (rawThumb != null && rawThumb.isNotEmpty) {
              inheritedThumbUrl = rawThumb;
            }
          }
        } catch (_) {}
      }
      final galleryImage = GroupGalleryImage(
        imageId: imageId,
        groupId: groupId,
        imageUrl: cleanUrl,
        uploadedBy: currentUserId,
        uploadedByName: uploaderName,
        uploadedAt: DateTime.now(),
        caption: (caption != null && caption.trim().isNotEmpty)
            ? caption.trim()
            : null,
        mediaType: isVideo ? 'video' : 'image',
        thumbnailUrl: inheritedThumbUrl,
      );

      await firestore
          .collection('groups')
          .doc(groupId)
          .collection('gallery')
          .doc(imageId)
          .set(galleryImage.toMap());

      await firestore.collection('groups').doc(groupId).set({
        'galleryCount': FieldValue.increment(1),
        'lastGalleryUpdate': DateTime.now().millisecondsSinceEpoch,
      }, SetOptions(merge: true));

      log('✅ Forwarded image to gallery: $imageId in group $groupId');
      return true;
    } catch (e) {
      log('❌ Error adding gallery image from url: $e');
      return false;
    }
  }

  /// Downloads extracted social-media photos & videos, uploads them to
  /// Cloudinary (with remote-URL Cloudinary ingestion fallback when public),
  /// and saves the resulting Cloudinary links to the target group's gallery.
  Future<({int photosUploaded, int videosUploaded})> uploadExtractedMedia({
    required String groupId,
    required List<ExtractedMediaItem> items,
    required String uploaderName,
    String? caption,
    SocialMediaLinkExtractor? extractor,
    void Function(int completed, int total)? onProgress,
    void Function(String phase)? onPhase,
  }) async {
    if (items.isEmpty) {
      return (photosUploaded: 0, videosUploaded: 0);
    }

    final currentUserId = auth.currentUser?.uid;
    if (currentUserId == null) {
      return (photosUploaded: 0, videosUploaded: 0);
    }

    final activeExtractor = extractor ?? SocialMediaLinkExtractor();
    final total = items.length;
    onPhase?.call('Downloading ${total == 1 ? 'media' : '$total items'}...');

    final batch = await activeExtractor.downloadExtractedMedia(
      items,
      onProgress: (done, itemTotal) => onProgress?.call(done ~/ 2, itemTotal),
    );

    int photosUploaded = 0;
    int videosUploaded = 0;
    final remoteUploadFn = remoteUrlUploader ?? uploadRemoteUrlToCloudinary;

    try {
      if (batch.imageFiles.isNotEmpty) {
        onPhase?.call('Uploading photos to Cloudinary...');
        photosUploaded = await uploadImages(
          groupId: groupId,
          imageFiles: batch.imageFiles,
          uploaderName: uploaderName,
          caption: caption,
          onProgress: (done, _) {
            onProgress?.call(
              (total ~/ 2 + done).clamp(0, total),
              total,
            );
          },
        );
      }

      if (batch.videoFiles.isNotEmpty) {
        onPhase?.call('Uploading videos to Cloudinary...');
        videosUploaded = await uploadVideos(
          groupId: groupId,
          videoFiles: batch.videoFiles,
          uploaderName: uploaderName,
          caption: caption,
          onProgress: (done, _) {
            onProgress?.call(
              (total ~/ 2 + photosUploaded + done).clamp(0, total),
              total,
            );
          },
        );
      }

      // Remote-URL Cloudinary fallback for unauthenticated public HTTPS links if
      // local mobile download was blocked by TLS/hotlink constraints.
      for (final failed in batch.failedItems) {
        if (failed.headers.containsKey('Cookie')) continue;
        onPhase?.call('Uploading to Cloudinary...');
        final cloudinaryUrl = await remoteUploadFn(
          failed.url,
          resourceType: failed.isVideo ? 'video' : 'image',
        );
        if (cloudinaryUrl != null && cloudinaryUrl.isNotEmpty) {
          final added = await addGalleryImageFromUrl(
            groupId: groupId,
            imageUrl: cloudinaryUrl,
            uploaderName: uploaderName,
            caption: caption,
          );
          if (added) {
            if (failed.isVideo) {
              videosUploaded++;
            } else {
              photosUploaded++;
            }
          }
        }
      }
      onProgress?.call(photosUploaded + videosUploaded, total);
    } finally {
      for (final f in [...batch.imageFiles, ...batch.videoFiles]) {
        try {
          if (await f.exists()) {
            await f.delete();
          }
        } catch (_) {}
      }
    }

    return (
      photosUploaded: photosUploaded,
      videosUploaded: videosUploaded,
    );
  }

  // ── Delete an image ───────────────────────────────────────────────────────
  Future<void> deleteImage(String groupId, String imageId) async {
    final currentUserId = auth.currentUser?.uid;
    if (currentUserId == null) return;

    try {
      final docRef = firestore
          .collection('groups')
          .doc(groupId)
          .collection('gallery')
          .doc(imageId);

      final doc = await docRef.get();
      if (!doc.exists) return;

      // ✅ Removed the uploadedBy ownership check entirely

      await docRef.delete();

      await firestore.collection('groups').doc(groupId).update({
        'galleryCount': FieldValue.increment(-1),
      });

      log('✅ Deleted gallery image $imageId');
    } catch (e) {
      log('❌ Error deleting gallery image: $e');
    }
  }

  static const String _recentCachePrefix = 'recent_gallery_photos_v1_';

  /// Ranks user groups so recently updated / populated galleries are queried first.
  @visibleForTesting
  static List<GroupModel> selectGroupsForRecentFetch(
    List<GroupModel> groups, {
    int maxGroups = 16,
  }) {
    final seen = <String>{};
    final unique = <GroupModel>[];
    for (final g in groups) {
      if (g.groupId.trim().isEmpty || !seen.add(g.groupId)) continue;
      unique.add(g);
    }

    int compareGroups(GroupModel a, GroupModel b) {
      final aHasGallery = a.galleryCount > 0 || a.lastGalleryUpdate != null;
      final bHasGallery = b.galleryCount > 0 || b.lastGalleryUpdate != null;
      if (aHasGallery != bHasGallery) return aHasGallery ? -1 : 1;

      final aGalleryMs = a.lastGalleryUpdate?.millisecondsSinceEpoch ?? 0;
      final bGalleryMs = b.lastGalleryUpdate?.millisecondsSinceEpoch ?? 0;
      if (aGalleryMs != bGalleryMs) return bGalleryMs.compareTo(aGalleryMs);

      final aMsgMs = a.timeSent?.millisecondsSinceEpoch ?? 0;
      final bMsgMs = b.timeSent?.millisecondsSinceEpoch ?? 0;
      if (aMsgMs != bMsgMs) return bMsgMs.compareTo(aMsgMs);

      if (a.galleryCount != b.galleryCount) {
        return b.galleryCount.compareTo(a.galleryCount);
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    }

    unique.sort(compareGroups);
    return unique.take(maxGroups).toList();
  }

  /// Merges per-group gallery slices, removes duplicates, filters media if needed,
  /// and returns newest-first entries capped to [maxItems].
  @visibleForTesting
  static List<GroupGalleryImage> mergeAndSortRecentPhotos(
    List<List<GroupGalleryImage>> perGroupLists, {
    int maxItems = 30,
    bool photosOnly = true,
  }) {
    final seenIds = <String>{};
    final merged = <GroupGalleryImage>[];
    for (final list in perGroupLists) {
      for (final img in list) {
        final cleanUrl = img.imageUrl.trim();
        if (cleanUrl.isEmpty) continue;
        if (photosOnly && img.isVideo) continue;
        final dedupeKey =
            img.imageId.trim().isNotEmpty ? img.imageId.trim() : cleanUrl;
        if (!seenIds.add(dedupeKey)) continue;
        merged.add(img);
      }
    }
    merged.sort((a, b) => b.uploadedAt.compareTo(a.uploadedAt));
    if (merged.length > maxItems) {
      return merged.sublist(0, maxItems);
    }
    return merged;
  }

  @visibleForTesting
  static List<GroupGalleryImage> decodeRecentPhotosCache(String rawJson) {
    if (rawJson.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! List) return const [];
      final out = <GroupGalleryImage>[];
      for (final item in decoded) {
        if (item is Map) {
          final img = GroupGalleryImage.fromMap(Map<String, dynamic>.from(item));
          if (img.imageUrl.trim().isNotEmpty) {
            out.add(img);
          }
        }
      }
      out.sort((a, b) => b.uploadedAt.compareTo(a.uploadedAt));
      return out;
    } catch (e) {
      log('Error decoding recent gallery cache: $e');
      return const [];
    }
  }

  @visibleForTesting
  static String encodeRecentPhotosCache(List<GroupGalleryImage> items) {
    return jsonEncode(items.map((e) => e.toMap()).toList());
  }

  Future<List<GroupGalleryImage>> getCachedRecentGalleryPhotos(String uid) async {
    if (uid.trim().isEmpty) return const [];
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_recentCachePrefix$uid');
      if (raw == null || raw.isEmpty) return const [];
      return decodeRecentPhotosCache(raw);
    } catch (e) {
      log('Error loading recent gallery cache: $e');
      return const [];
    }
  }

  Future<void> _saveRecentGalleryCache(
    String uid,
    List<GroupGalleryImage> items,
  ) async {
    if (uid.trim().isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_recentCachePrefix$uid',
        encodeRecentPhotosCache(items),
      );
    } catch (e) {
      log('Error saving recent gallery cache: $e');
    }
  }

  /// Fetches recently added gallery media across the user's groups, ordered
  /// newest first, and optionally updates local cache for instant next-open display.
  Future<List<GroupGalleryImage>> getRecentGalleryPhotos({
    required List<GroupModel> groups,
    int limit = 24,
    int limitPerGroup = 8,
    int maxGroupsToQuery = 16,
    bool photosOnly = true,
    bool saveCache = true,
  }) async {
    final prioritized = selectGroupsForRecentFetch(
      groups,
      maxGroups: maxGroupsToQuery,
    );
    if (prioritized.isEmpty) return const [];

    final perGroupResults = <List<GroupGalleryImage>>[];
    for (int i = 0; i < prioritized.length; i += 8) {
      final chunk = prioritized.sublist(
        i,
        i + 8 > prioritized.length ? prioritized.length : i + 8,
      );
      final chunkLists = await Future.wait(
        chunk.map((group) async {
          try {
            final snapshot = await firestore
                .collection('groups')
                .doc(group.groupId)
                .collection('gallery')
                .orderBy('uploadedAt', descending: true)
                .limit(limitPerGroup)
                .get();
            return snapshot.docs
                .map((doc) => GroupGalleryImage.fromMap(doc.data()))
                .toList();
          } catch (e) {
            log('Error fetching recent photos for group ${group.groupId}: $e');
            return const <GroupGalleryImage>[];
          }
        }),
      );
      perGroupResults.addAll(chunkLists);
    }

    final merged = mergeAndSortRecentPhotos(
      perGroupResults,
      maxItems: limit,
      photosOnly: photosOnly,
    );

    if (saveCache && photosOnly) {
      final uid = auth.currentUser?.uid ?? '';
      if (uid.isNotEmpty) {
        await _saveRecentGalleryCache(uid, merged.take(24).toList());
      }
    }
    return merged;
  }

  // ── Get total image count ─────────────────────────────────────────────────
  Future<int> getGalleryCount(String groupId) async {
    try {
      final snapshot = await firestore
          .collection('groups')
          .doc(groupId)
          .collection('gallery')
          .count()
          .get();
      return snapshot.count ?? 0;
    } catch (e) {
      log('❌ Error getting gallery count: $e');
      return 0;
    }
  }
}
