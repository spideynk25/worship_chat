import 'dart:async';
import 'dart:developer';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:gallery_saver_plus/gallery_saver.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/background_task_service.dart';
import 'package:worship_chat/common/utils/instagram_profile_downloader_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';

/// Phase of the background device download queue.
enum DeviceDownloadStatus {
  idle,
  resolving,
  downloading,
  paused,
  completed,
  cancelled,
  failed,
}

/// Snapshot describing live background download progress for the UI and
/// notification tray.
class DeviceDownloadJobSnapshot {
  final String username;
  final String targetDescription;
  final DeviceDownloadStatus status;
  final int totalItems;
  final int completedItems;
  final int skippedExisting;
  final int failedItems;
  final String currentLabel;
  final String? lastSavedDirectory;
  final String? errorMessage;

  const DeviceDownloadJobSnapshot({
    this.username = '',
    this.targetDescription = '',
    this.status = DeviceDownloadStatus.idle,
    this.totalItems = 0,
    this.completedItems = 0,
    this.skippedExisting = 0,
    this.failedItems = 0,
    this.currentLabel = '',
    this.lastSavedDirectory,
    this.errorMessage,
  });

  bool get isActive =>
      status == DeviceDownloadStatus.resolving ||
      status == DeviceDownloadStatus.downloading ||
      status == DeviceDownloadStatus.paused;

  double get fraction =>
      totalItems > 0 ? ((completedItems + skippedExisting) / totalItems).clamp(0.0, 1.0) : 0.0;

  DeviceDownloadJobSnapshot copyWith({
    String? username,
    String? targetDescription,
    DeviceDownloadStatus? status,
    int? totalItems,
    int? completedItems,
    int? skippedExisting,
    int? failedItems,
    String? currentLabel,
    String? lastSavedDirectory,
    String? errorMessage,
    bool clearError = false,
  }) {
    return DeviceDownloadJobSnapshot(
      username: username ?? this.username,
      targetDescription: targetDescription ?? this.targetDescription,
      status: status ?? this.status,
      totalItems: totalItems ?? this.totalItems,
      completedItems: completedItems ?? this.completedItems,
      skippedExisting: skippedExisting ?? this.skippedExisting,
      failedItems: failedItems ?? this.failedItems,
      currentLabel: currentLabel ?? this.currentLabel,
      lastSavedDirectory: lastSavedDirectory ?? this.lastSavedDirectory,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

typedef DeviceGallerySaverFn = Future<bool?> Function(
  String filePath, {
  required bool isVideo,
  required String albumName,
});

/// Global low-memory, background-safe download queue that streams original
/// Instagram photos and videos directly to device storage (no Cloudinary upload).
///
/// - Uses [Dio.download] chunked streaming straight to disk (~5 MB RAM footprint).
/// - Uses [BackgroundTaskService] (`FOREGROUND_SERVICE_DATA_SYNC` + `WakeLock`)
///   so Android continues downloading smoothly with screen off or in background.
/// - Supports pause, resume, cancel, duplicate skip on desktop folders, and
///   immediate temp file deletion after saving into the phone Gallery album.
class DeviceMediaDownloadManager {
  DeviceMediaDownloadManager({
    Dio? dio,
    InstagramProfileDownloaderService? profileService,
    DeviceGallerySaverFn? gallerySaver,
    Future<Directory> Function()? tempDirectoryProvider,
    Future<Directory> Function()? downloadsDirectoryProvider,
    this.isDesktopOverride,
    this.isAndroidOverride,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 20),
                receiveTimeout: const Duration(minutes: 3),
                followRedirects: true,
                maxRedirects: 5,
              ),
            ),
        _profileService = profileService ?? InstagramProfileDownloaderService(),
        _gallerySaver = gallerySaver ?? _defaultGallerySaver,
        _tempDirectoryProvider = tempDirectoryProvider ?? getTemporaryDirectory,
        _downloadsDirectoryProvider =
            downloadsDirectoryProvider ?? _defaultDownloadsDirectory;

  static final DeviceMediaDownloadManager instance = DeviceMediaDownloadManager();

  final Dio _dio;
  final InstagramProfileDownloaderService _profileService;
  final DeviceGallerySaverFn _gallerySaver;
  final Future<Directory> Function() _tempDirectoryProvider;
  final Future<Directory> Function() _downloadsDirectoryProvider;
  final bool? isDesktopOverride;
  final bool? isAndroidOverride;

  final ValueNotifier<DeviceDownloadJobSnapshot> stateNotifier =
      ValueNotifier<DeviceDownloadJobSnapshot>(const DeviceDownloadJobSnapshot());

  final Set<CancelToken> _activeCancelTokens = {};
  bool _pauseRequested = false;
  bool _cancelRequested = false;
  Completer<void>? _resumeCompleter;

  bool get _isDesktop => isDesktopOverride ?? AppCapabilities.current.isDesktop;
  bool get _isAndroid =>
      isAndroidOverride ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  static Future<Directory> _defaultDownloadsDirectory() async {
    if (!kIsWeb && (Platform.isMacOS || Platform.isWindows || Platform.isLinux)) {
      return await getDownloadsDirectory() ??
          await getApplicationDocumentsDirectory();
    }
    return getApplicationDocumentsDirectory();
  }

  static Future<bool?> _defaultGallerySaver(
    String filePath, {
    required bool isVideo,
    required String albumName,
  }) {
    if (isVideo) {
      return GallerySaver.saveVideo(
        filePath,
        albumName: albumName,
        toDcim: false,
      );
    }
    return GallerySaver.saveImage(
      filePath,
      albumName: albumName,
      toDcim: false,
    );
  }

  /// Resolves the default desktop output directory (`<Downloads>/Worship Chat/Instagram/<username>`).
  Future<String> resolveDefaultDesktopFolder(String username) async {
    final base = await _downloadsDirectoryProvider();
    final safeUser = username.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return p.join(base.path, 'Worship Chat', 'Instagram', safeUser);
  }

  void pause() {
    if (!stateNotifier.value.isActive) return;
    _pauseRequested = true;
    _resumeCompleter ??= Completer<void>();
    stateNotifier.value = stateNotifier.value.copyWith(
      status: DeviceDownloadStatus.paused,
      currentLabel: 'Paused — tap Resume to continue',
    );
  }

  void resume() {
    if (stateNotifier.value.status != DeviceDownloadStatus.paused) return;
    _pauseRequested = false;
    _resumeCompleter?.complete();
    _resumeCompleter = null;
    stateNotifier.value = stateNotifier.value.copyWith(
      status: DeviceDownloadStatus.downloading,
      currentLabel: 'Resuming download...',
    );
  }

  void cancel() {
    if (!stateNotifier.value.isActive) return;
    _cancelRequested = true;
    _pauseRequested = false;
    for (final token in _activeCancelTokens.toList()) {
      token.cancel('Cancelled by user');
    }
    _activeCancelTokens.clear();
    if (_resumeCompleter != null && !_resumeCompleter!.isCompleted) {
      _resumeCompleter!.complete();
    }
    _resumeCompleter = null;
  }

  /// Starts a background stream-to-disk download job for selected [posts].
  /// Returns immediately once queued so closing the UI screen keeps downloads alive.
  Future<void> enqueuePostsDownload({
    required String username,
    required List<InstagramProfilePost> posts,
    String? desktopTargetDirectory,
    String mobileAlbumName = 'Worship Chat',
  }) async {
    if (posts.isEmpty || stateNotifier.value.isActive) return;

    _pauseRequested = false;
    _cancelRequested = false;
    _resumeCompleter = null;

    final safeUser = username.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final desktopDir = _isDesktop
        ? (desktopTargetDirectory?.trim().isNotEmpty == true
            ? desktopTargetDirectory!.trim()
            : await resolveDefaultDesktopFolder(safeUser))
        : null;

    stateNotifier.value = DeviceDownloadJobSnapshot(
      username: safeUser,
      targetDescription:
          _isDesktop ? (desktopDir ?? 'Local Folder') : 'Album: $mobileAlbumName',
      status: DeviceDownloadStatus.resolving,
      totalItems: posts.fold<int>(0, (sum, p) => sum + p.mediaCount),
      completedItems: 0,
      skippedExisting: 0,
      failedItems: 0,
      currentLabel: 'Preparing original quality URLs...',
      lastSavedDirectory: desktopDir,
    );

    unawaited(
      _executeBackgroundQueue(
        username: safeUser,
        posts: List<InstagramProfilePost>.from(posts),
        desktopDir: desktopDir,
        mobileAlbumName: mobileAlbumName,
      ),
    );
  }

  Future<void> _executeBackgroundQueue({
    required String username,
    required List<InstagramProfilePost> posts,
    required String? desktopDir,
    required String mobileAlbumName,
  }) async {
    final totalInitial = stateNotifier.value.totalItems;
    try {
      await BackgroundTaskService.instance.runWithBackgroundTask<void>(
        title: 'Downloading @$username',
        initialMessage: 'Preparing $totalInitial original files...',
        maxProgress: totalInitial,
        kind: AiLiveTaskKind.galleryDownload,
        targetLabel: _isDesktop ? 'Device Folder' : mobileAlbumName,
        task: (updateBgProgress) async {
          Directory? destDir;
          Directory? tempWorkDir;
          if (_isDesktop && desktopDir != null) {
            destDir = Directory(desktopDir);
            if (!await destDir.exists()) {
              await destDir.create(recursive: true);
            }
          } else {
            final tmpBase = await _tempDirectoryProvider();
            tempWorkDir = Directory(p.join(tmpBase.path, 'ig_dl_$username'));
            if (!await tempWorkDir.exists()) {
              await tempWorkDir.create(recursive: true);
            }
          }

          // 1. Expand only unexpanded carousel/video posts to resolve full actual quality URLs.
          final slidesToSave = <({InstagramProfilePost post, InstagramMediaSlide slide})>[];
          for (int i = 0; i < posts.length; i++) {
            if (_cancelRequested) break;
            if (_pauseRequested && _resumeCompleter != null) {
              await _resumeCompleter!.future;
            }
            if (_cancelRequested) break;

            var post = posts[i];
            if (!post.carouselExpanded || post.slides.isEmpty) {
              stateNotifier.value = stateNotifier.value.copyWith(
                currentLabel:
                    'Resolving full quality (${i + 1}/${posts.length})...',
              );
              post = await _profileService.resolvePostFullQuality(post);
            }
            for (final slide in post.slides) {
              if (slide.url.trim().isNotEmpty) {
                slidesToSave.add((post: post, slide: slide));
              }
            }
          }

          if (_cancelRequested) {
            stateNotifier.value = stateNotifier.value.copyWith(
              status: DeviceDownloadStatus.cancelled,
              currentLabel: 'Download cancelled.',
            );
            return;
          }

          final totalSlides = slidesToSave.length;
          int completed = 0;
          int skipped = 0;
          int failed = 0;

          stateNotifier.value = stateNotifier.value.copyWith(
            status: DeviceDownloadStatus.downloading,
            totalItems: totalSlides,
            currentLabel: 'Downloading 0 / $totalSlides original files...',
          );

          // 2. Stream strictly 1-2 items at a time directly to disk (ultra-low RAM).
          final workerLimit = _isDesktop ? 2 : 1;
          int nextIndex = 0;

          Future<void> runWorker() async {
            while (true) {
              if (_cancelRequested) return;
              if (_pauseRequested && _resumeCompleter != null) {
                await _resumeCompleter!.future;
              }
              if (_cancelRequested) return;

              final myIdx = nextIndex;
              if (myIdx >= slidesToSave.length) return;
              nextIndex++;

              final entry = slidesToSave[myIdx];
              final slide = entry.slide;
              final ext = _inferExtension(slide);
              final fileName = '${slide.id}$ext';

              if (destDir != null) {
                final existingFile = File(p.join(destDir.path, fileName));
                if (await existingFile.exists() &&
                    await existingFile.length() > 0) {
                  skipped++;
                  _emitProgress(
                    updateBgProgress: updateBgProgress,
                    completed: completed,
                    skipped: skipped,
                    failed: failed,
                    total: totalSlides,
                    fileName: fileName,
                  );
                  continue;
                }
              }

              final targetPath = destDir != null
                  ? p.join(destDir.path, '$fileName.part')
                  : p.join(tempWorkDir!.path, fileName);

              final ok = await _streamDownloadToFile(
                url: slide.url,
                savePath: targetPath,
                isDesktopDestination: destDir != null,
                finalDesktopPath:
                    destDir != null ? p.join(destDir.path, fileName) : null,
                isVideo: slide.isVideo,
                mobileAlbumName: mobileAlbumName,
              );

              if (ok) {
                completed++;
              } else if (!_cancelRequested) {
                failed++;
              }

              _emitProgress(
                updateBgProgress: updateBgProgress,
                completed: completed,
                skipped: skipped,
                failed: failed,
                total: totalSlides,
                fileName: fileName,
              );
            }
          }

          await Future.wait(
            List.generate(
              workerLimit.clamp(1, totalSlides.clamp(1, 2)),
              (_) => runWorker(),
            ),
          );

          if (tempWorkDir != null && await tempWorkDir.exists()) {
            try {
              await tempWorkDir.delete(recursive: true);
            } catch (_) {}
          }

          if (_cancelRequested) {
            stateNotifier.value = stateNotifier.value.copyWith(
              status: DeviceDownloadStatus.cancelled,
              completedItems: completed,
              skippedExisting: skipped,
              failedItems: failed,
              currentLabel:
                  'Cancelled ($completed saved to device before stopping).',
            );
            return;
          }

          stateNotifier.value = stateNotifier.value.copyWith(
            status: DeviceDownloadStatus.completed,
            completedItems: completed,
            skippedExisting: skipped,
            failedItems: failed,
            currentLabel:
                'Saved $completed item${completed == 1 ? '' : 's'}${skipped > 0 ? ' ($skipped already existed)' : ''}${failed > 0 ? ', $failed failed' : ''}',
          );
        },
        successMessage: 'Finished downloading @$username to device',
      );
    } catch (e) {
      log('DeviceMediaDownloadManager error: $e');
      stateNotifier.value = stateNotifier.value.copyWith(
        status: DeviceDownloadStatus.failed,
        errorMessage: 'Download interrupted: $e',
        currentLabel: 'Download stopped due to an error.',
      );
    }
  }

  void _emitProgress({
    required void Function(String message, {int? progress, int? maxProgress})
        updateBgProgress,
    required int completed,
    required int skipped,
    required int failed,
    required int total,
    required String fileName,
  }) {
    final done = completed + skipped;
    final label = 'Saved $done / $total ($fileName)';
    stateNotifier.value = stateNotifier.value.copyWith(
      completedItems: completed,
      skippedExisting: skipped,
      failedItems: failed,
      currentLabel: label,
    );
    updateBgProgress(label, progress: done, maxProgress: total);
  }

  Future<bool> _streamDownloadToFile({
    required String url,
    required String savePath,
    required bool isDesktopDestination,
    required String? finalDesktopPath,
    required bool isVideo,
    required String mobileAlbumName,
  }) async {
    final cancelToken = CancelToken();
    _activeCancelTokens.add(cancelToken);
    final tempFile = File(savePath);
    try {
      await _dio.download(
        url,
        savePath,
        cancelToken: cancelToken,
        deleteOnError: true,
        options: Options(
          headers: const {
            'Referer': 'https://www.instagram.com/',
            'User-Agent':
                'Mozilla/5.0 (Macintosh; Intel Mac OS X 14_6) AppleWebKit/537.36',
          },
        ),
      );

      if (!await tempFile.exists() || await tempFile.length() <= 0) {
        return false;
      }

      if (isDesktopDestination && finalDesktopPath != null) {
        await tempFile.rename(finalDesktopPath);
        return true;
      }

      // Mobile / Android: commit into device Photo/Video Gallery album and delete temp file immediately.
      if (_isAndroid || !isDesktopDestination) {
        final saved = await _gallerySaver(
          tempFile.path,
          isVideo: isVideo,
          albumName: mobileAlbumName,
        );
        try {
          if (await tempFile.exists()) {
            await tempFile.delete();
          }
        } catch (_) {}
        return saved != false;
      }
      return true;
    } catch (e) {
      try {
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
      } catch (_) {}
      if (e is DioException && CancelToken.isCancel(e)) {
        return false;
      }
      log('_streamDownloadToFile failed for $url: $e');
      return false;
    } finally {
      _activeCancelTokens.remove(cancelToken);
    }
  }

  static String _inferExtension(InstagramMediaSlide slide) {
    final uriPath = Uri.tryParse(slide.url)?.path.toLowerCase() ?? '';
    for (final ext in const ['.jpg', '.jpeg', '.png', '.webp', '.mp4', '.mov']) {
      if (uriPath.endsWith(ext)) return ext;
    }
    if (slide.isVideo || looksLikeVideoPathOrUrl(slide.url)) return '.mp4';
    return '.jpg';
  }
}
