import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/background_task_service.dart';
import 'package:worship_chat/common/utils/cloudinary_storage_service.dart';
import 'package:worship_chat/common/utils/file_messages.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';

typedef ThumbnailBackfillDownloader = Future<Uint8List?> Function(String url);
typedef ThumbnailBackfillGenerator = Future<Uint8List?> Function(
  Uint8List rawBytes,
);
typedef ThumbnailBackfillUploader = Future<String?> Function(
  Uint8List thumbBytes, {
  required String targetCloudName,
  required String filename,
});

/// Represents one unique original image URL that needs a thumbnail uploaded
/// to its own Cloudinary account, plus every Firestore document sharing it.
class ThumbnailBackfillItem {
  final String imageUrl;
  final String cloudName;
  final List<DocumentReference<Map<String, dynamic>>> docRefs;

  const ThumbnailBackfillItem({
    required this.imageUrl,
    required this.cloudName,
    required this.docRefs,
  });
}

/// Summary returned by [CloudinaryThumbnailBackfillService.scanPending].
class ThumbnailBackfillScanResult {
  final List<ThumbnailBackfillItem> items;
  final int alreadyDoneCount;
  final int skippedPreviouslyCount;
  final Map<String, int> pendingByCloud;
  final Map<String, String> knownThumbsByUrl;
  final bool hitQuotaLimit;

  const ThumbnailBackfillScanResult({
    required this.items,
    required this.alreadyDoneCount,
    required this.pendingByCloud,
    this.skippedPreviouslyCount = 0,
    this.knownThumbsByUrl = const {},
    this.hitQuotaLimit = false,
  });

  int get totalPending => items.length;
  int get totalDocRefs =>
      items.fold<int>(0, (total, item) => total + item.docRefs.length);
}

/// Live state reported while scanning or backfilling old photo thumbnails.
class CloudinaryBackfillProgress {
  final bool isScanning;
  final bool isRunning;
  final bool cancelRequested;
  final int totalTargets;
  final int processed;
  final int uploaded;
  final int reused;
  final int skipped;
  final int skippedAlreadySmall;
  final int skippedUnsupported;
  final int failed;
  final bool pausedByQuota;
  final Map<String, int> uploadedByCloud;
  final String statusMessage;
  final ThumbnailBackfillScanResult? lastScan;

  const CloudinaryBackfillProgress({
    this.isScanning = false,
    this.isRunning = false,
    this.cancelRequested = false,
    this.totalTargets = 0,
    this.processed = 0,
    this.uploaded = 0,
    this.reused = 0,
    this.skipped = 0,
    this.skippedAlreadySmall = 0,
    this.skippedUnsupported = 0,
    this.failed = 0,
    this.pausedByQuota = false,
    this.uploadedByCloud = const {},
    this.statusMessage = '',
    this.lastScan,
  });

  double get fraction =>
      totalTargets <= 0 ? 0.0 : (processed / totalTargets).clamp(0.0, 1.0);

  CloudinaryBackfillProgress copyWith({
    bool? isScanning,
    bool? isRunning,
    bool? cancelRequested,
    int? totalTargets,
    int? processed,
    int? uploaded,
    int? reused,
    int? skipped,
    int? skippedAlreadySmall,
    int? skippedUnsupported,
    int? failed,
    bool? pausedByQuota,
    Map<String, int>? uploadedByCloud,
    String? statusMessage,
    ThumbnailBackfillScanResult? lastScan,
  }) {
    return CloudinaryBackfillProgress(
      isScanning: isScanning ?? this.isScanning,
      isRunning: isRunning ?? this.isRunning,
      cancelRequested: cancelRequested ?? this.cancelRequested,
      totalTargets: totalTargets ?? this.totalTargets,
      processed: processed ?? this.processed,
      uploaded: uploaded ?? this.uploaded,
      reused: reused ?? this.reused,
      skipped: skipped ?? this.skipped,
      skippedAlreadySmall: skippedAlreadySmall ?? this.skippedAlreadySmall,
      skippedUnsupported: skippedUnsupported ?? this.skippedUnsupported,
      failed: failed ?? this.failed,
      pausedByQuota: pausedByQuota ?? this.pausedByQuota,
      uploadedByCloud: uploadedByCloud ?? this.uploadedByCloud,
      statusMessage: statusMessage ?? this.statusMessage,
      lastScan: lastScan ?? this.lastScan,
    );
  }
}

/// Generates lightweight JPEG thumbnails (~420px, ~25-50 KB) for older
/// Cloudinary photos and uploads each thumbnail directly back to the **same
/// Cloudinary account** extracted from the photo's original URL.
///
/// Updates `thumbnailUrl` directly on `groups/{groupId}/gallery/{imageId}` and
/// matching `bookmarks/{bookmarkId}` documents while deduplicating shared URLs
/// and supporting batch limits + cancel/resume.
class CloudinaryThumbnailBackfillService {
  CloudinaryThumbnailBackfillService({
    FirebaseFirestore? firestore,
    ThumbnailBackfillDownloader? downloader,
    ThumbnailBackfillGenerator? generator,
    ThumbnailBackfillUploader? uploader,
    Future<ThumbnailGenerationResult> Function(Uint8List rawBytes)?
        resultGenerator,
    this.maxConcurrent = 1,
  })  : _firestoreOverride = firestore,
        _downloader = downloader ?? _defaultDownloadBytes,
        _resultGenerator = resultGenerator ??
            (generator != null
                ? ((bytes) async {
                    final out = await generator(bytes);
                    return ThumbnailGenerationResult(
                      bytes: out,
                      skipReason: out == null || out.isEmpty
                          ? ThumbnailSkipReason.decodeFailed
                          : null,
                    );
                  })
                : _defaultGenerateThumbnailResult),
        _uploader = uploader ?? _defaultUploadThumbnail;

  static final CloudinaryThumbnailBackfillService instance =
      CloudinaryThumbnailBackfillService();

  // v2 un-skips URLs previously poisoned by v1 decode/null bugs.
  static const String _skippedPrefsKey = 'cloudinary_thumb_backfill_skipped_v2';
  static const String _uploadedThumbsCacheKey =
      'cloudinary_thumb_backfill_uploaded_map_v1';

  final FirebaseFirestore? _firestoreOverride;
  final ThumbnailBackfillDownloader _downloader;
  final Future<ThumbnailGenerationResult> Function(Uint8List rawBytes)
      _resultGenerator;
  final ThumbnailBackfillUploader _uploader;
  final int maxConcurrent;

  final ValueNotifier<CloudinaryBackfillProgress> progressNotifier =
      ValueNotifier<CloudinaryBackfillProgress>(
    const CloudinaryBackfillProgress(),
  );

  bool _cancelRequested = false;
  bool _runInFlight = false;

  void cancel() {
    if (!_runInFlight && !progressNotifier.value.isRunning) return;
    _cancelRequested = true;
    progressNotifier.value = progressNotifier.value.copyWith(
      cancelRequested: true,
      statusMessage: 'Stopping after current batch finishes...',
    );
  }

  static Future<Uint8List?> _defaultDownloadBytes(String url) async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 40),
        responseType: ResponseType.bytes,
      ),
    );
    try {
      final resp = await dio.get<List<int>>(url);
      if (resp.statusCode == 200 && resp.data != null && resp.data!.isNotEmpty) {
        return Uint8List.fromList(resp.data!);
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      dio.close();
    }
  }

  static Future<ThumbnailGenerationResult> _defaultGenerateThumbnailResult(
    Uint8List rawBytes,
  ) {
    return generateThumbnailWithNativeCodec(rawBytes);
  }

  static bool _isQuotaExceededError(Object error) {
    if (error is FirebaseException) {
      final code = error.code.toLowerCase();
      if (code == 'resource-exhausted' || code == 'resource_exhausted') {
        return true;
      }
    }
    final msg = error.toString().toLowerCase();
    return msg.contains('resource_exhausted') ||
        msg.contains('resource-exhausted') ||
        msg.contains('quota exceeded');
  }

  Future<Map<String, String>> _loadCachedUploadedThumbs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_uploadedThumbsCacheKey);
      if (raw == null || raw.isEmpty) return <String, String>{};
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return {
          for (final entry in decoded.entries)
            if (entry.key is String && entry.value is String)
              entry.key as String: entry.value as String,
        };
      }
    } catch (_) {}
    return <String, String>{};
  }

  Future<void> _saveCachedUploadedThumbs(Map<String, String> thumbs) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      var toStore = thumbs;
      if (thumbs.length > 3000) {
        final entries = thumbs.entries.toList();
        toStore = Map<String, String>.fromEntries(
          entries.sublist(entries.length - 3000),
        );
      }
      await prefs.setString(_uploadedThumbsCacheKey, jsonEncode(toStore));
    } catch (_) {}
  }

  static Future<String?> _defaultUploadThumbnail(
    Uint8List thumbBytes, {
    required String targetCloudName,
    required String filename,
  }) {
    return uploadThumbnailBytesToCloudinary(
      thumbBytes,
      targetCloudName: targetCloudName,
      filename: filename,
    );
  }

  FirebaseFirestore? _resolveFirestore() {
    if (_firestoreOverride != null) return _firestoreOverride;
    if (Firebase.apps.isEmpty) return null;
    return FirebaseFirestore.instance;
  }

  bool _isEligibleImageUrl(String url, {String? mediaType}) {
    final clean = url.trim();
    if (clean.isEmpty) return false;
    final lower = clean.toLowerCase();
    if ((mediaType ?? '').toLowerCase() == 'video') return false;
    if (lower.contains('/video/upload') ||
        lower.endsWith('.mp4') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.m4v') ||
        lower.endsWith('.avi') ||
        lower.endsWith('.mkv') ||
        lower.endsWith('.gif')) {
      return false;
    }
    return extractCloudinaryCloudName(clean) != null;
  }

  Future<Set<String>> _loadSkippedUrls() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_skippedPrefsKey) ?? const []).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> _saveSkippedUrls(Set<String> urls) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = urls.toList();
      if (list.length > 5000) {
        list.removeRange(0, list.length - 5000);
      }
      await prefs.setStringList(_skippedPrefsKey, list);
    } catch (_) {}
  }

  /// Scans all group galleries and bookmarks for older Cloudinary photos
  /// missing `thumbnailUrl`, grouped by exact matching Cloudinary account.
  Future<ThumbnailBackfillScanResult> scanPending({
    bool includeSkipped = false,
  }) async {
    final db = _resolveFirestore();
    if (db == null) {
      return const ThumbnailBackfillScanResult(
        items: [],
        alreadyDoneCount: 0,
        pendingByCloud: {},
      );
    }

    progressNotifier.value = progressNotifier.value.copyWith(
      isScanning: true,
      statusMessage: 'Scanning galleries & bookmarks for old photos...',
    );

    try {
      final skippedUrls =
          includeSkipped ? <String>{} : await _loadSkippedUrls();
      if (includeSkipped) {
        await _saveSkippedUrls(<String>{});
      }
      final cachedUploaded = await _loadCachedUploadedThumbs();
      final knownThumbsByUrl = <String, String>{...cachedUploaded};
      final refsByUrl = <String, List<DocumentReference<Map<String, dynamic>>>>{};
      final cloudByUrl = <String, String>{};
      int alreadyDoneCount = 0;
      int skippedPreviouslyCount = 0;
      bool hitQuotaLimit = false;

      void registerDoc(
        DocumentReference<Map<String, dynamic>> ref,
        Map<String, dynamic> data,
      ) {
        final rawUrl = sanitizeMediaUrl(data['imageUrl']?.toString()) ?? '';
        if (!_isEligibleImageUrl(
          rawUrl,
          mediaType: data['mediaType']?.toString(),
        )) {
          return;
        }
        final canonicalUrl = getOriginalHighQualityImageUrl(rawUrl);
        final rawThumb = sanitizeMediaUrl(data['thumbnailUrl']?.toString());
        if (rawThumb != null && rawThumb.isNotEmpty) {
          knownThumbsByUrl[canonicalUrl] = rawThumb;
          alreadyDoneCount++;
          return;
        }
        if (skippedUrls.contains(canonicalUrl)) {
          skippedPreviouslyCount++;
          return;
        }

        final cloud = extractCloudinaryCloudName(canonicalUrl);
        if (cloud == null) return;
        cloudByUrl[canonicalUrl] = cloud;
        refsByUrl.putIfAbsent(canonicalUrl, () => []).add(ref);
      }

      // 1. Scan all groups/*/gallery docs, stopping cleanly on quota limit.
      try {
        final groupsSnap = await db.collection('groups').get();
        for (final groupDoc in groupsSnap.docs) {
          final gallerySnap =
              await groupDoc.reference.collection('gallery').get();
          for (final doc in gallerySnap.docs) {
            registerDoc(doc.reference, doc.data());
          }
        }

        // 2. Scan bookmarks docs so shared URLs reuse the same thumbnail.
        final bookmarksSnap = await db.collection('bookmarks').get();
        for (final doc in bookmarksSnap.docs) {
          registerDoc(doc.reference, doc.data());
        }
      } catch (e) {
        if (_isQuotaExceededError(e)) {
          hitQuotaLimit = true;
        } else {
          rethrow;
        }
      }

      // Link any docs that share a URL whose thumbnail already exists on
      // another document (so we immediately reuse it without re-uploading!).
      final pendingItems = <ThumbnailBackfillItem>[];
      final pendingByCloud = <String, int>{
        for (final acc in CloudinaryStorageConfig.accounts) acc.cloudName: 0,
      };
      refsByUrl.forEach((url, refs) {
        final cloud = cloudByUrl[url]!;
        pendingItems.add(
          ThumbnailBackfillItem(
            imageUrl: url,
            cloudName: cloud,
            docRefs: refs,
          ),
        );
        if (!knownThumbsByUrl.containsKey(url)) {
          pendingByCloud[cloud] = (pendingByCloud[cloud] ?? 0) + 1;
        }
      });

      final result = ThumbnailBackfillScanResult(
        items: pendingItems,
        alreadyDoneCount: alreadyDoneCount,
        skippedPreviouslyCount: skippedPreviouslyCount,
        pendingByCloud: pendingByCloud,
        knownThumbsByUrl: Map<String, String>.unmodifiable(knownThumbsByUrl),
        hitQuotaLimit: hitQuotaLimit,
      );
      final statusMsg = hitQuotaLimit
          ? (pendingItems.isEmpty
              ? 'Firestore daily read quota exceeded. Try again after quota resets.'
              : 'Firestore quota reached after finding ${pendingItems.length} photo(s). Retry after quota resets.')
          : (pendingItems.isEmpty
              ? 'All eligible Cloudinary photos already have thumbnails.'
              : 'Found ${pendingItems.length} photo(s) needing thumbnails.');
      progressNotifier.value = progressNotifier.value.copyWith(
        isScanning: false,
        pausedByQuota: hitQuotaLimit,
        lastScan: result,
        statusMessage: statusMsg,
      );
      return result;
    } catch (e) {
      final isQuota = _isQuotaExceededError(e);
      progressNotifier.value = progressNotifier.value.copyWith(
        isScanning: false,
        pausedByQuota: isQuota,
        statusMessage: isQuota
            ? 'Firestore daily read quota exceeded. Try again after quota resets.'
            : 'Scan failed: $e',
      );
      rethrow;
    }
  }

  /// Backfills thumbnails for up to [maxImages] pending unique URLs (or all if
  /// `null`), uploading each thumbnail directly to the photo's original
  /// Cloudinary account inside [BackgroundTaskService] so work keeps running
  /// when the user leaves Settings, minimizes the app, or locks the screen.
  Future<CloudinaryBackfillProgress> runBackfill({
    int? maxImages,
    ThumbnailBackfillScanResult? scanResult,
  }) async {
    if (_runInFlight || progressNotifier.value.isRunning) {
      return progressNotifier.value;
    }
    _runInFlight = true;
    _cancelRequested = false;

    String finalStatus = 'No pending photos to backfill.';
    final taskId = await BackgroundTaskService.instance.startTask(
      title: 'Uploading Old Thumbnails',
      initialMessage: scanResult == null
          ? 'Scanning old photos...'
          : 'Preparing old photos...',
      kind: AiLiveTaskKind.galleryUpload,
      targetLabel: 'Cloudinary Thumbnails',
    );
    progressNotifier.value = progressNotifier.value.copyWith(
      isRunning: true,
      cancelRequested: false,
      statusMessage: scanResult == null
          ? 'Scanning old photos...'
          : 'Preparing old photos...',
    );

    try {
      // Reuse the last scan snapshot instead of re-reading all 50K+ Firestore
      // docs on every Start Backfill tap.
      final existingScan = scanResult ?? progressNotifier.value.lastScan;
      final effectiveScan = (existingScan != null && existingScan.items.isNotEmpty)
          ? existingScan
          : await scanPending();
      final queue = maxImages != null && maxImages > 0
          ? effectiveScan.items.take(maxImages).toList()
          : List<ThumbnailBackfillItem>.from(effectiveScan.items);

      if (queue.isEmpty) {
        finalStatus = effectiveScan.hitQuotaLimit
            ? 'Firestore daily read quota exceeded. Try again after quota resets.'
            : 'No pending photos to backfill.';
        final doneState = progressNotifier.value.copyWith(
          isRunning: false,
          cancelRequested: false,
          pausedByQuota: effectiveScan.hitQuotaLimit,
          totalTargets: 0,
          processed: 0,
          statusMessage: finalStatus,
        );
        progressNotifier.value = doneState;
        await BackgroundTaskService.instance.completeTask(
          taskId,
          title: 'Uploading Old Thumbnails',
          message: finalStatus,
          success: !effectiveScan.hitQuotaLimit,
        );
        return doneState;
      }

      final skippedUrls = await _loadSkippedUrls();
      final cachedUploaded = await _loadCachedUploadedThumbs();
      final existingThumbs = <String, String>{
        ...cachedUploaded,
        ...effectiveScan.knownThumbsByUrl,
      };
      final newlyUploadedThumbs = <String, String>{...cachedUploaded};
      final completedUrls = <String>{};

      progressNotifier.value = CloudinaryBackfillProgress(
        isRunning: true,
        totalTargets: queue.length,
        statusMessage: 'Preparing ${queue.length} photo(s)...',
        lastScan: effectiveScan,
      );
      unawaited(
        BackgroundTaskService.instance.updateProgress(
          taskId,
          title: 'Uploading Old Thumbnails',
          message: 'Preparing ${queue.length} photo(s)...',
          progress: 0,
          maxProgress: queue.length,
        ),
      );

      int nextIdx = 0;
      int processed = 0;
      int uploaded = 0;
      int reused = 0;
      int skipped = 0;
      int skippedAlreadySmall = 0;
      int skippedUnsupported = 0;
      int failed = 0;
      bool pausedByQuota = false;
      final uploadedByCloud = <String, int>{
        for (final acc in CloudinaryStorageConfig.accounts) acc.cloudName: 0,
      };

      void emitProgress(String status, {String? cloudName}) {
        progressNotifier.value = progressNotifier.value.copyWith(
          isRunning: true,
          cancelRequested: _cancelRequested,
          pausedByQuota: pausedByQuota,
          totalTargets: queue.length,
          processed: processed,
          uploaded: uploaded,
          reused: reused,
          skipped: skipped,
          skippedAlreadySmall: skippedAlreadySmall,
          skippedUnsupported: skippedUnsupported,
          failed: failed,
          uploadedByCloud: Map<String, int>.unmodifiable(uploadedByCloud),
          statusMessage: status,
        );
        if (cloudName != null) {
          BackgroundTaskService.instance.updateLiveContext(
            taskId,
            currentItemLabel:
                CloudinaryStorageConfig.accountFor(cloudName).label,
          );
        }
        unawaited(
          BackgroundTaskService.instance.updateProgress(
            taskId,
            title: 'Uploading Old Thumbnails',
            message: status,
            progress: processed,
            maxProgress: queue.length,
          ),
        );
      }

      Future<void> worker() async {
        while (!_cancelRequested && !pausedByQuota) {
          final idx = nextIdx;
          if (idx >= queue.length) break;
          nextIdx++;

          final item = queue[idx];
          try {
            String? thumbUrl = existingThumbs[item.imageUrl];
            bool didUploadNow = false;
            if (thumbUrl != null && thumbUrl.isNotEmpty) {
              reused++;
            } else {
              final rawBytes = await _downloader(item.imageUrl);
              if (rawBytes == null || rawBytes.isEmpty) {
                failed++;
                continue;
              }
              final genResult = await _resultGenerator(rawBytes);
              if (!genResult.hasThumbnail) {
                final reason =
                    genResult.skipReason ?? ThumbnailSkipReason.decodeFailed;
                skipped++;
                if (reason == ThumbnailSkipReason.decodeFailed) {
                  // Do NOT permanently hide decode failures so future app
                  // versions / retries can process them.
                  skippedUnsupported++;
                  debugPrint(
                    '⚠️ Thumbnail decode failed for ${item.imageUrl} (${rawBytes.length} bytes)',
                  );
                } else {
                  skippedAlreadySmall++;
                  skippedUrls.add(item.imageUrl);
                  completedUrls.add(item.imageUrl);
                  debugPrint(
                    'ℹ️ Thumbnail skipped (${reason.name}) for ${item.imageUrl} (${rawBytes.length} bytes)',
                  );
                }
                continue;
              }
              final fileStem =
                  'thumb_${DateTime.now().millisecondsSinceEpoch}_$idx';
              thumbUrl = await _uploader(
                genResult.bytes!,
                targetCloudName: item.cloudName,
                filename: '$fileStem.jpg',
              );
              if (thumbUrl == null || thumbUrl.isEmpty) {
                failed++;
                continue;
              }
              existingThumbs[item.imageUrl] = thumbUrl;
              newlyUploadedThumbs[item.imageUrl] = thumbUrl;
              uploaded++;
              didUploadNow = true;
              uploadedByCloud[item.cloudName] =
                  (uploadedByCloud[item.cloudName] ?? 0) + 1;
            }

            try {
              await Future.wait(
                item.docRefs.map(
                  (ref) => ref.update({'thumbnailUrl': thumbUrl}),
                ),
              );
              completedUrls.add(item.imageUrl);
            } catch (e) {
              if (_isQuotaExceededError(e)) {
                pausedByQuota = true;
                // Keep newly uploaded thumbUrl cached locally so the next run
                // links Firestore directly without re-uploading to Cloudinary.
                if (didUploadNow) {
                  await _saveCachedUploadedThumbs(newlyUploadedThumbs);
                }
              }
              failed++;
            }
          } catch (e) {
            if (_isQuotaExceededError(e)) {
              pausedByQuota = true;
            }
            failed++;
          } finally {
            processed++;
            final skipDetail = skipped > 0
                ? ' ($skippedAlreadySmall small • $skippedUnsupported unsupported)'
                : '';
            emitProgress(
              'Processed $processed of ${queue.length} '
              '($uploaded uploaded • $skipped skipped$skipDetail • $failed failed)',
              cloudName: item.cloudName,
            );
          }
        }
      }

      final workerCount = math.max(1, math.min(maxConcurrent, queue.length));
      await Future.wait(List.generate(workerCount, (_) => worker()));
      await _saveSkippedUrls(skippedUrls);
      if (newlyUploadedThumbs.length > cachedUploaded.length) {
        await _saveCachedUploadedThumbs(newlyUploadedThumbs);
      }

      // Trim completed/skipped items from lastScan in memory so pressing Start
      // Backfill for the next batch continues with zero extra Firestore reads.
      final remainingItems = effectiveScan.items
          .where((item) => !completedUrls.contains(item.imageUrl))
          .toList(growable: false);
      final remainingByCloud = <String, int>{
        for (final acc in CloudinaryStorageConfig.accounts) acc.cloudName: 0,
      };
      for (final item in remainingItems) {
        if (!existingThumbs.containsKey(item.imageUrl)) {
          remainingByCloud[item.cloudName] =
              (remainingByCloud[item.cloudName] ?? 0) + 1;
        }
      }
      final updatedScan = ThumbnailBackfillScanResult(
        items: remainingItems,
        alreadyDoneCount: effectiveScan.alreadyDoneCount + uploaded + reused,
        skippedPreviouslyCount:
            effectiveScan.skippedPreviouslyCount + skippedAlreadySmall,
        pendingByCloud: remainingByCloud,
        knownThumbsByUrl: Map<String, String>.unmodifiable(existingThumbs),
        hitQuotaLimit: pausedByQuota || effectiveScan.hitQuotaLimit,
      );

      final skipSummary = skipped > 0
          ? '$skipped skipped ($skippedAlreadySmall already small, $skippedUnsupported unsupported)'
          : '0 skipped';
      finalStatus = pausedByQuota
          ? 'Paused by Firestore quota at $processed/${queue.length}: $uploaded uploaded, $reused reused, $skipSummary, $failed failed. Resume after quota resets.'
          : _cancelRequested
              ? 'Stopped at $processed/${queue.length}: $uploaded uploaded, $skipSummary, $failed failed.'
              : 'Done: $uploaded uploaded, $reused reused, $skipSummary, $failed failed.';
      final finalState = progressNotifier.value.copyWith(
        isRunning: false,
        cancelRequested: false,
        pausedByQuota: pausedByQuota,
        processed: processed,
        uploaded: uploaded,
        reused: reused,
        skipped: skipped,
        skippedAlreadySmall: skippedAlreadySmall,
        skippedUnsupported: skippedUnsupported,
        failed: failed,
        uploadedByCloud: Map<String, int>.unmodifiable(uploadedByCloud),
        statusMessage: finalStatus,
        lastScan: updatedScan,
      );
      progressNotifier.value = finalState;
      await BackgroundTaskService.instance.completeTask(
        taskId,
        title: 'Uploading Old Thumbnails',
        message: finalStatus,
        success: !pausedByQuota,
      );
      return finalState;
    } catch (e) {
      progressNotifier.value = progressNotifier.value.copyWith(
        isRunning: false,
        cancelRequested: false,
        statusMessage: 'Backfill failed: $e',
      );
      await BackgroundTaskService.instance.completeTask(
        taskId,
        title: 'Uploading Old Thumbnails',
        message: 'Thumbnail backfill failed: $e',
        success: false,
      );
      rethrow;
    } finally {
      _runInFlight = false;
    }
  }
}
