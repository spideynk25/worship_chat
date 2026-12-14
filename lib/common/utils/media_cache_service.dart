import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:worship_chat/common/utils/utils.dart';

class MediaCacheService {
  static final MediaCacheService _instance = MediaCacheService._internal();
  factory MediaCacheService() => _instance;
  MediaCacheService._internal();

  final Dio _dio = Dio();
  Dio? _dioOverride;
  String? _cacheDir;
  final Map<String, String> _memoryCache = {};
  final Map<String, Future<String?>> _inFlightDownloads = {};

  Dio get _client => _dioOverride ?? _dio;

  @visibleForTesting
  set dioForTests(Dio? dio) => _dioOverride = dio;

  @visibleForTesting
  set cacheDirForTests(String? dirPath) => _cacheDir = dirPath;

  @visibleForTesting
  void clearMemoryCacheForTests() {
    _memoryCache.clear();
    _inFlightDownloads.clear();
  }

  // Initialize cache directory
  Future<void> init() async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      _cacheDir = '${appDir.path}/media_cache';
      final dir = Directory(_cacheDir!);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      log('Media cache directory initialized: $_cacheDir');
    } catch (e) {
      log('Error initializing cache directory: $e');
    }
  }

  String _normalizeKeyUrl(String url) {
    return extractMediaUrlOrRaw(url) ?? url.trim();
  }

  bool _isRemoteUrl(String value) {
    return value.startsWith('http://') || value.startsWith('https://');
  }

  /// Associate a remote URL with an already existing local file (e.g. freshly uploaded image/video).
  /// This prevents any re-downloading or flickering when transitioning from optimistic local path to remote URL.
  void registerLocalMapping(String url, String localPath) {
    if (url.isNotEmpty && localPath.isNotEmpty) {
      _memoryCache[url] = localPath;
      final normalized = _normalizeKeyUrl(url);
      if (normalized.isNotEmpty) {
        _memoryCache[normalized] = localPath;
      }
    }
  }

  /// Synchronously get cached media path if available in memory or immediately on disk.
  /// Returns null if not cached yet.
  String? getCachedSync(String url, {String defaultExtension = 'jpg'}) {
    if (url.isEmpty) return null;
    final clean = url.startsWith('file://') ? url.replaceFirst('file://', '') : url;
    final normalized = _normalizeKeyUrl(url);
    if (_memoryCache.containsKey(url)) {
      return _memoryCache[url];
    }
    if (_memoryCache.containsKey(clean)) {
      return _memoryCache[clean];
    }
    if (normalized.isNotEmpty && _memoryCache.containsKey(normalized)) {
      return _memoryCache[normalized];
    }
    // If it's already a local file path
    final localCandidate = normalized.startsWith('file://')
        ? normalized.replaceFirst('file://', '')
        : normalized;
    if (!_isRemoteUrl(localCandidate) && localCandidate.isNotEmpty) {
      if (File(localCandidate).existsSync()) {
        _memoryCache[url] = localCandidate;
        _memoryCache[localCandidate] = localCandidate;
        return localCandidate;
      }
    }
    // Check if already in disk cache without async
    if (_cacheDir != null && normalized.isNotEmpty) {
      final fileName = _getFileNameFromUrl(
        normalized,
        defaultExtension: defaultExtension,
      );
      final diskFile = File('$_cacheDir/$fileName');
      if (diskFile.existsSync() && diskFile.lengthSync() > 0) {
        final path = diskFile.path;
        _memoryCache[url] = path;
        _memoryCache[normalized] = path;
        return path;
      }
    }
    return null;
  }

  // Generate unique filename from URL safely without path traversal
  String _getFileNameFromUrl(String url, {String defaultExtension = 'jpg'}) {
    final bytes = utf8.encode(url);
    final hash = md5.convert(bytes).toString();
    String extension = defaultExtension;
    try {
      final uri = Uri.parse(url);
      final lastSegment = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '';
      if (lastSegment.contains('.')) {
        final ext = lastSegment.split('.').last.toLowerCase();
        if (RegExp(r'^[a-z0-9]{2,5}$').hasMatch(ext)) {
          extension = ext;
        }
      }
    } catch (_) {}
    return '$hash.$extension';
  }

  // Get local file path
  Future<String> _getLocalFilePath(
    String url, {
    String defaultExtension = 'jpg',
  }) async {
    if (_cacheDir == null) await init();
    final fileName = _getFileNameFromUrl(
      url,
      defaultExtension: defaultExtension,
    );
    return '$_cacheDir/$fileName';
  }

  // Check if file exists in cache
  Future<bool> isCached(String url, {String defaultExtension = 'jpg'}) async {
    if (getCachedSync(url, defaultExtension: defaultExtension) != null) {
      return true;
    }
    try {
      final normalized = _normalizeKeyUrl(url);
      if (normalized.isEmpty) return false;
      final localPath = await _getLocalFilePath(
        normalized,
        defaultExtension: defaultExtension,
      );
      final file = File(localPath);
      final exists = await file.exists();
      if (exists && (await file.length()) > 0) {
        _memoryCache[url] = localPath;
        _memoryCache[normalized] = localPath;
        return true;
      }
      return false;
    } catch (e) {
      log('Error checking cache: $e');
      return false;
    }
  }

  // Get cached file path or download atomically if not cached
  Future<String?> getMediaPath(
    String url, {
    String defaultExtension = 'jpg',
  }) async {
    if (url.trim().isEmpty) return null;
    final normalized = _normalizeKeyUrl(url);
    if (normalized.isEmpty) return null;

    // Check fast memory cache or local file first
    final fastSync = getCachedSync(
      normalized,
      defaultExtension: defaultExtension,
    );
    if (fastSync != null) {
      return fastSync;
    }

    // If it's a local file path that exists on device
    final localCandidate = normalized.startsWith('file://')
        ? normalized.replaceFirst('file://', '')
        : normalized;
    if (!_isRemoteUrl(localCandidate)) {
      final localFile = File(localCandidate);
      if (await localFile.exists() && (await localFile.length()) > 0) {
        _memoryCache[url] = localCandidate;
        _memoryCache[localCandidate] = localCandidate;
        return localCandidate;
      }
      return null;
    }

    final flightKey = '$normalized|$defaultExtension';
    final existingFlight = _inFlightDownloads[flightKey];
    if (existingFlight != null) {
      return existingFlight;
    }

    final future = _downloadAndCache(
      rawUrl: url,
      normalizedUrl: normalized,
      defaultExtension: defaultExtension,
    );
    _inFlightDownloads[flightKey] = future;
    try {
      return await future;
    } finally {
      _inFlightDownloads.remove(flightKey);
    }
  }

  Future<String?> _downloadAndCache({
    required String rawUrl,
    required String normalizedUrl,
    required String defaultExtension,
  }) async {
    File? tempFile;
    try {
      final localPath = await _getLocalFilePath(
        normalizedUrl,
        defaultExtension: defaultExtension,
      );
      if (_cacheDir == null || _cacheDir!.isEmpty) return null;

      final file = File(localPath);
      if (await file.exists() && (await file.length()) > 0) {
        _memoryCache[rawUrl] = localPath;
        _memoryCache[normalizedUrl] = localPath;
        log('Media found in cache: $localPath');
        return localPath;
      }

      if (!await file.parent.exists()) {
        await file.parent.create(recursive: true);
      }

      tempFile = File('$localPath.${DateTime.now().microsecondsSinceEpoch}.tmp');
      log('Downloading media: $normalizedUrl');
      final response = await _client.download(
        normalizedUrl,
        tempFile.path,
        options: Options(
          connectTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(minutes: 5),
          sendTimeout: const Duration(seconds: 30),
          followRedirects: true,
        ),
        onReceiveProgress: (received, total) {
          if (total != -1) {
            final progress = (received / total * 100).toStringAsFixed(0);
            log('Download progress: $progress%');
          }
        },
      );

      final contentType =
          (response.headers.value('content-type') ?? '').toLowerCase();
      if (contentType.contains('text/html')) {
        log('Rejected non-media HTML response for $normalizedUrl');
        return null;
      }

      if (await tempFile.exists() && (await tempFile.length()) > 0) {
        if (await file.exists()) {
          await file.delete();
        }
        await tempFile.rename(localPath);
        _memoryCache[rawUrl] = localPath;
        _memoryCache[normalizedUrl] = localPath;
        log('Media downloaded successfully: $localPath');
        return localPath;
      }
      return null;
    } catch (e) {
      log('Error downloading media: $e');
      return null;
    } finally {
      if (tempFile != null) {
        try {
          if (await tempFile.exists()) {
            await tempFile.delete();
          }
        } catch (_) {}
      }
    }
  }

  /// Drops memory mapping for [url] and removes [localPath] only if it resides
  /// inside the managed media cache directory (preserving original device files).
  Future<void> evictCachedPath(String url, String? localPath) async {
    _memoryCache.remove(url);
    final normalized = _normalizeKeyUrl(url);
    if (normalized.isNotEmpty) {
      _memoryCache.remove(normalized);
    }
    if (localPath != null &&
        _cacheDir != null &&
        localPath.startsWith(_cacheDir!)) {
      try {
        final f = File(localPath);
        if (await f.exists()) {
          await f.delete();
        }
      } catch (_) {}
    }
  }

  // Clear all cached media
  Future<void> clearCache() async {
    _memoryCache.clear();
    try {
      if (_cacheDir == null) await init();
      final dir = Directory(_cacheDir!);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
        await dir.create();
        log('Cache cleared successfully');
      }
    } catch (e) {
      log('Error clearing cache: $e');
    }
  }

  // Get cache size
  Future<int> getCacheSize() async {
    try {
      if (_cacheDir == null) await init();
      final dir = Directory(_cacheDir!);
      if (!await dir.exists()) return 0;

      int totalSize = 0;
      await for (var entity in dir.list(recursive: true)) {
        if (entity is File) {
          totalSize += await entity.length();
        }
      }
      return totalSize;
    } catch (e) {
      log('Error getting cache size: $e');
      return 0;
    }
  }

  // Delete specific cached file
  Future<void> deleteCachedFile(
    String url, {
    String defaultExtension = 'jpg',
  }) async {
    try {
      _memoryCache.remove(url);
      final normalized = _normalizeKeyUrl(url);
      if (normalized.isNotEmpty) {
        _memoryCache.remove(normalized);
      }
      final localPath = await _getLocalFilePath(
        normalized.isNotEmpty ? normalized : url,
        defaultExtension: defaultExtension,
      );
      final file = File(localPath);
      if (await file.exists()) {
        await file.delete();
        log('Deleted cached file: $localPath');
      }
    } catch (e) {
      log('Error deleting cached file: $e');
    }
  }
}