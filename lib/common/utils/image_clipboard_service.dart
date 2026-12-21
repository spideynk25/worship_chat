import 'dart:developer';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:worship_chat/common/utils/media_cache_service.dart';
import 'package:worship_chat/common/utils/utils.dart';

/// Copies local or remote images onto the native OS clipboard across Android,
/// macOS, and Windows so users can paste the actual image into other apps.
class ImageClipboardService {
  ImageClipboardService._();

  static const MethodChannel _channel = MethodChannel('worship_chat/device');

  @visibleForTesting
  static Future<bool> Function(String imageUrlOrPath)? debugCopyOverride;

  /// Resolves [imageUrlOrPath] to a local file (downloading if remote) and writes
  /// the actual image to the platform clipboard.
  static Future<bool> copyImage(
    String imageUrlOrPath, {
    Future<String?> Function(String url)? pathResolverOverride,
  }) async {
    final clean = imageUrlOrPath.trim();
    if (clean.isEmpty) return false;

    if (debugCopyOverride != null) {
      return debugCopyOverride!(clean);
    }

    try {
      String? localPath = await _resolveLocalImagePath(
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

      Uint8List? pngBytes;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
        pngBytes = await _encodePngForWindows(file);
      }

      final copied = await _channel.invokeMethod<bool>(
        'copyImageToClipboard',
        <String, dynamic>{
          'path': file.path,
          'pngBytes': ?pngBytes,
        },
      );
      return copied == true;
    } on MissingPluginException {
      return false;
    } catch (e) {
      log('❌ ImageClipboardService.copyImage failed: $e');
      return false;
    }
  }

  /// Copies [imageUrlOrPath] to the clipboard with haptic feedback and user snackbar.
  static Future<bool> copyImageWithFeedback(
    BuildContext context,
    String imageUrlOrPath, {
    Future<String?> Function(String url)? pathResolverOverride,
  }) async {
    HapticFeedback.mediumImpact().ignore();
    final ok = await copyImage(
      imageUrlOrPath,
      pathResolverOverride: pathResolverOverride,
    );
    if (!context.mounted) return ok;
    if (ok) {
      AppSnackBar.success(context, 'Image copied to clipboard');
    } else {
      AppSnackBar.error(context, 'Could not copy image');
    }
    return ok;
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

    final cached = await MediaCacheService().getMediaPath(clean);
    if (cached != null && File(cached).existsSync()) {
      return cached;
    }

    // Fallback direct download into temporary storage if MediaCacheService
    // isn't initialized yet or skipped caching.
    try {
      final tempDir = await getTemporaryDirectory();
      final uri = Uri.tryParse(clean);
      final rawExt = uri?.path.split('.').last.toLowerCase() ?? 'jpg';
      final ext = RegExp(r'^(png|jpe?g|webp|gif|bmp)$').hasMatch(rawExt)
          ? rawExt
          : 'jpg';
      final outPath =
          '${tempDir.path}/clipboard_${DateTime.now().microsecondsSinceEpoch}.$ext';
      await Dio().download(clean, outPath);
      final downloaded = File(outPath);
      if (downloaded.existsSync() && downloaded.lengthSync() > 0) {
        return outPath;
      }
    } catch (e) {
      log('⚠️ Fallback clipboard image download failed: $e');
    }
    return null;
  }

  static Future<Uint8List?> _encodePngForWindows(File file) async {
    try {
      final rawBytes = await file.readAsBytes();
      if (rawBytes.length >= 8 &&
          rawBytes[0] == 0x89 &&
          rawBytes[1] == 0x50 &&
          rawBytes[2] == 0x4E &&
          rawBytes[3] == 0x47) {
        return rawBytes;
      }
      final decoded = img.decodeImage(rawBytes);
      if (decoded == null) return null;
      return Uint8List.fromList(img.encodePng(decoded));
    } catch (_) {
      return null;
    }
  }
}
