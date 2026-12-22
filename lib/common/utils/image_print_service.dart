import 'dart:developer';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:worship_chat/common/utils/media_cache_service.dart';
import 'package:worship_chat/common/utils/utils.dart';

/// Opens the native OS print dialog for a local or remote photo on Android,
/// macOS, iOS, and Windows with zero extra third-party PDF dependencies.
class ImagePrintService {
  ImagePrintService._();

  static const MethodChannel _channel = MethodChannel('worship_chat/device');

  @visibleForTesting
  static Future<bool> Function(String imageUrlOrPath, {String? title})?
      debugPrintOverride;

  /// Resolves [imageUrlOrPath] to a local file (preferring original high
  /// quality and local cache) and hands it to the native OS print dialog.
  static Future<bool> printImage(
    String imageUrlOrPath, {
    String? title,
    Future<String?> Function(String url)? pathResolverOverride,
  }) async {
    final clean = imageUrlOrPath.trim();
    if (clean.isEmpty) return false;

    final resolvedTitle = _sanitizeJobTitle(title);

    if (debugPrintOverride != null) {
      return debugPrintOverride!(clean, title: resolvedTitle);
    }

    try {
      final localPath = await _resolveLocalImagePath(
        clean,
        pathResolverOverride: pathResolverOverride,
      );
      if (localPath == null || localPath.isEmpty) {
        return false;
      }

      final file = File(localPath);
      if (!file.existsSync() || file.lengthSync() <= 0) {
        return false;
      }

      final printed = await _channel.invokeMethod<bool>(
        'printImage',
        <String, dynamic>{
          'path': file.path,
          'title': resolvedTitle,
        },
      );
      return printed == true;
    } on MissingPluginException {
      return false;
    } catch (e) {
      log('❌ ImagePrintService.printImage failed: $e');
      return false;
    }
  }

  /// Launches the OS print sheet with haptic feedback and user-facing errors
  /// if the image cannot be prepared or printing is unsupported.
  static Future<bool> printImageWithFeedback(
    BuildContext context,
    String imageUrlOrPath, {
    String? title,
    Future<String?> Function(String url)? pathResolverOverride,
  }) async {
    HapticFeedback.lightImpact().ignore();
    final ok = await printImage(
      imageUrlOrPath,
      title: title,
      pathResolverOverride: pathResolverOverride,
    );
    if (!context.mounted) return ok;
    if (!ok) {
      AppSnackBar.error(context, 'Could not open printer for this photo');
    }
    return ok;
  }

  static String _sanitizeJobTitle(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) return 'Worship Chat Photo';
    final cleaned = trimmed
        .replaceAll(RegExp(r'[\r\n\t]+'), ' ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    if (cleaned.isEmpty) return 'Worship Chat Photo';
    return cleaned.length > 80 ? cleaned.substring(0, 80).trim() : cleaned;
  }

  static Future<String?> _resolveLocalImagePath(
    String clean, {
    Future<String?> Function(String url)? pathResolverOverride,
  }) async {
    if (pathResolverOverride != null) {
      return pathResolverOverride(clean);
    }

    final isRemote =
        clean.startsWith('http://') || clean.startsWith('https://');
    if (!isRemote) {
      final candidate = clean.startsWith('file://')
          ? clean.replaceFirst('file://', '')
          : clean;
      if (candidate.isNotEmpty && File(candidate).existsSync()) {
        return candidate;
      }
      return null;
    }

    final highQualityUrl = getOriginalHighQualityImageUrl(clean);
    final cached = await MediaCacheService().getMediaPath(highQualityUrl);
    if (cached != null && File(cached).existsSync()) {
      return cached;
    }

    if (highQualityUrl != clean) {
      final fallbackCached = await MediaCacheService().getMediaPath(clean);
      if (fallbackCached != null && File(fallbackCached).existsSync()) {
        return fallbackCached;
      }
    }

    try {
      final tempDir = await getTemporaryDirectory();
      final uri = Uri.tryParse(highQualityUrl);
      final rawExt = uri?.path.split('.').last.toLowerCase() ?? 'jpg';
      final ext = RegExp(r'^(png|jpe?g|webp|bmp)$').hasMatch(rawExt)
          ? rawExt
          : 'jpg';
      final outPath =
          '${tempDir.path}/print_${DateTime.now().microsecondsSinceEpoch}.$ext';
      await Dio().download(highQualityUrl, outPath);
      final downloaded = File(outPath);
      if (downloaded.existsSync() && downloaded.lengthSync() > 0) {
        return outPath;
      }
    } catch (e) {
      log('⚠️ Fallback print image download failed: $e');
    }
    return null;
  }
}
