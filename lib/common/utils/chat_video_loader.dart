import 'dart:async';
import 'dart:developer';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';
import 'package:worship_chat/common/utils/media_cache_service.dart';
import 'package:worship_chat/common/utils/utils.dart';

typedef VideoFileControllerFactory = VideoPlayerController Function(File file);
typedef VideoNetworkControllerFactory = VideoPlayerController Function(Uri uri);

class LoadedChatVideo {
  final VideoPlayerController controller;
  final String? localPath;
  final String resolvedUrl;

  const LoadedChatVideo({
    required this.controller,
    required this.resolvedUrl,
    this.localPath,
  });
}

/// Shared resilient video loader for chat bubbles, cached widgets, and fullscreen
/// media previews.
///
/// Order for remote URLs:
/// 1. Verified local disk/memory cache (`0ms`, offline-ready).
/// 2. Progressive network streaming (`VideoPlayerController.networkUrl`) + non-blocking cache prefetch.
/// 3. Atomic full download via [MediaCacheService] + `VideoPlayerController.file`.
/// 4. Cloudinary universal `f_mp4,vc_h264` compatibility stream/cache fallback for device-incompatible codecs.
class ChatVideoLoader {
  ChatVideoLoader._();

  @visibleForTesting
  static VideoFileControllerFactory? fileControllerFactoryForTests;

  @visibleForTesting
  static VideoNetworkControllerFactory? networkControllerFactoryForTests;

  @visibleForTesting
  static void resetForTests() {
    fileControllerFactoryForTests = null;
    networkControllerFactoryForTests = null;
  }

  static VideoPlayerController _createFileController(File file) {
    final factory = fileControllerFactoryForTests;
    return factory != null ? factory(file) : VideoPlayerController.file(file);
  }

  static VideoPlayerController _createNetworkController(Uri uri) {
    final factory = networkControllerFactoryForTests;
    return factory != null
        ? factory(uri)
        : VideoPlayerController.networkUrl(uri);
  }

  static bool _isRemoteUrl(String value) =>
      value.startsWith('http://') || value.startsWith('https://');

  static bool _hasUsableFile(String? path) {
    if (path == null || path.isEmpty) return false;
    final file = File(path);
    return file.existsSync() && file.lengthSync() > 0;
  }

  static Future<({VideoPlayerController? controller, bool cancelled})>
      _tryInitialize(
    VideoPlayerController controller,
    String label,
    bool Function()? isCancelled,
  ) async {
    try {
      await controller.initialize();
      if (isCancelled?.call() == true) {
        try {
          await controller.dispose();
        } catch (_) {}
        return (controller: null, cancelled: true);
      }
      return (controller: controller, cancelled: false);
    } catch (e) {
      log('Video init failed ($label): $e');
      try {
        await controller.dispose();
      } catch (_) {}
      return (controller: null, cancelled: false);
    }
  }

  static void _prefetchInBackground(
    MediaCacheService cache,
    String url, {
    bool Function()? isCancelled,
    void Function(String localPath)? onBackgroundCached,
  }) {
    unawaited(
      cache.getMediaPath(url, defaultExtension: 'mp4').then((path) {
        if (path != null &&
            _hasUsableFile(path) &&
            isCancelled?.call() != true) {
          onBackgroundCached?.call(path);
        }
      }).catchError((_) {}),
    );
  }

  static Future<LoadedChatVideo?> _tryRemoteUrl({
    required String url,
    required bool useCachedMedia,
    required bool preferStreamForUncached,
    required MediaCacheService cache,
    bool Function()? isCancelled,
    void Function(String localPath)? onBackgroundCached,
  }) async {
    // 1. Verified local disk/memory cache
    if (useCachedMedia) {
      final syncPath = cache.getCachedSync(url, defaultExtension: 'mp4');
      if (_hasUsableFile(syncPath)) {
        final attempt = await _tryInitialize(
          _createFileController(File(syncPath!)),
          'cached-file',
          isCancelled,
        );
        if (attempt.cancelled) return null;
        if (attempt.controller != null) {
          return LoadedChatVideo(
            controller: attempt.controller!,
            localPath: syncPath,
            resolvedUrl: url,
          );
        }
        await cache.evictCachedPath(url, syncPath);
      }
    }

    // 2. Progressive HTTP stream (instant first frame without 45s upfront download failure)
    if (preferStreamForUncached || !useCachedMedia) {
      final uri = Uri.tryParse(url);
      if (uri != null && uri.isAbsolute) {
        final attempt = await _tryInitialize(
          _createNetworkController(uri),
          'network-stream',
          isCancelled,
        );
        if (attempt.cancelled) return null;
        if (attempt.controller != null) {
          if (useCachedMedia) {
            _prefetchInBackground(
              cache,
              url,
              isCancelled: isCancelled,
              onBackgroundCached: onBackgroundCached,
            );
          }
          return LoadedChatVideo(
            controller: attempt.controller!,
            localPath: null,
            resolvedUrl: url,
          );
        }
      }
    }

    // 3. Atomic full download + file playback fallback
    if (useCachedMedia) {
      final downloadedPath = await cache.getMediaPath(
        url,
        defaultExtension: 'mp4',
      );
      if (isCancelled?.call() == true) return null;
      if (_hasUsableFile(downloadedPath)) {
        final attempt = await _tryInitialize(
          _createFileController(File(downloadedPath!)),
          'downloaded-file',
          isCancelled,
        );
        if (attempt.cancelled) return null;
        if (attempt.controller != null) {
          return LoadedChatVideo(
            controller: attempt.controller!,
            localPath: downloadedPath,
            resolvedUrl: url,
          );
        }
        await cache.evictCachedPath(url, downloadedPath);
      }
    }

    return null;
  }

  static Future<LoadedChatVideo?> loadVideo({
    required String rawMediaData,
    bool useCachedMedia = true,
    bool preferStreamForUncached = true,
    MediaCacheService? cacheService,
    bool Function()? isCancelled,
    void Function(String localPath)? onBackgroundCached,
  }) async {
    final resolved = extractMediaUrlOrRaw(rawMediaData) ?? rawMediaData.trim();
    if (resolved.isEmpty) return null;

    final cache = cacheService ?? MediaCacheService();

    if (!_isRemoteUrl(resolved)) {
      final syncPath = cache.getCachedSync(resolved, defaultExtension: 'mp4');
      final candidate = syncPath ??
          (resolved.startsWith('file://')
              ? resolved.replaceFirst('file://', '')
              : resolved);
      if (_hasUsableFile(candidate)) {
        final attempt = await _tryInitialize(
          _createFileController(File(candidate)),
          'local-file',
          isCancelled,
        );
        if (attempt.cancelled || attempt.controller == null) return null;
        return LoadedChatVideo(
          controller: attempt.controller!,
          localPath: candidate,
          resolvedUrl: resolved,
        );
      }
      return null;
    }

    final primary = await _tryRemoteUrl(
      url: resolved,
      useCachedMedia: useCachedMedia,
      preferStreamForUncached: preferStreamForUncached,
      cache: cache,
      isCancelled: isCancelled,
      onBackgroundCached: onBackgroundCached,
    );
    if (primary != null || isCancelled?.call() == true) {
      return primary;
    }

    // 4. Universal H.264/MP4 Cloudinary transcode fallback for unsupported screen-recorder codecs
    final compatUrl = getCompatibleCloudinaryVideoUrl(resolved);
    if (compatUrl == null || compatUrl == resolved) {
      return null;
    }

    return _tryRemoteUrl(
      url: compatUrl,
      useCachedMedia: useCachedMedia,
      preferStreamForUncached: true,
      cache: cache,
      isCancelled: isCancelled,
      onBackgroundCached: onBackgroundCached,
    );
  }
}
