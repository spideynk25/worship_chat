import 'dart:async';
import 'dart:developer';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:worship_chat/common/utils/cloudinary_storage_service.dart';
import 'package:worship_chat/common/utils/utils.dart';

const int kUploadedThumbnailMaxDimension = 420;
const int kUploadedThumbnailJpegQuality = 76;
const int kThumbnailSkipMaxBytes = 80000;

final Dio _uploadDio = Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 45),
    receiveTimeout: const Duration(seconds: 120),
    sendTimeout: const Duration(seconds: 120),
  ),
);

String _normalizedUploadFileName(File file, {String fallbackExt = '.mp4'}) {
  final rawName = p.basename(file.path).trim();
  final ext = p.extension(rawName).toLowerCase();
  if (ext.isEmpty || ext == '.temp' || ext == '.tmp') {
    final stem = p.basenameWithoutExtension(rawName).trim();
    final safeStem = stem.isEmpty ? 'upload_${DateTime.now().millisecondsSinceEpoch}' : stem;
    return '$safeStem$fallbackExt';
  }
  return rawName;
}

Future<String?> uploadImageToCloudinary(
  File file,
  String type, {
  void Function(int sent, int total)? onProgress,
}) async {
  if (!await file.exists() || await file.length() <= 0) {
    debugPrint('Cannot upload image: missing or empty file (${file.path})');
    return null;
  }
  int attempts = 0;
  while (attempts < 3) {
    attempts++;
    try {
      log("reached image cloudinary (attempt $attempts)");
      final cloud = CloudinaryStorageService.instance.activeCloudName;
      final preset = CloudinaryStorageService.instance.activeUploadPreset;
      final url = CloudinaryStorageService.instance.uploadUrl('upload', cloudName: cloud);

      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(
          file.path,
          filename: _normalizedUploadFileName(file, fallbackExt: '.jpg'),
        ),
        'upload_preset': preset,
      });

      final response = await _uploadDio.post(
        url,
        data: formData,
        onSendProgress: onProgress,
      );
      log("image response $response");
      if (response.statusCode == 200) {
        final raw = response.data["secure_url"] as String? ??
            response.data["url"] as String? ??
            '';
        final cleanUrl = raw.startsWith('http://')
            ? raw.replaceFirst('http://', 'https://')
            : raw;
        unawaited(CloudinaryStorageService.instance.recordUploadSuccess(cloud));
        log("Image url $cleanUrl");
        return cleanUrl;
      } else {
        throw Exception('Failed to upload image: ${response.data}');
      }
    } catch (e) {
      debugPrint('Error uploading image (attempt $attempts): $e');
      if (attempts >= 3) return null;
      await Future.delayed(Duration(milliseconds: 1000 * attempts));
    }
  }
  return null;
}

Future<String?> uploadVideoToCloudinary(
  File file,
  String type, {
  void Function(int sent, int total)? onProgress,
}) async {
  if (!await file.exists() || await file.length() <= 0) {
    debugPrint('Cannot upload video: missing or empty file (${file.path})');
    return null;
  }
  int attempts = 0;
  while (attempts < 3) {
    attempts++;
    try {
      final cloud = CloudinaryStorageService.instance.activeCloudName;
      final preset = CloudinaryStorageService.instance.activeUploadPreset;
      final url = CloudinaryStorageService.instance.uploadUrl('auto/upload', cloudName: cloud);

      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(
          file.path,
          filename: _normalizedUploadFileName(file, fallbackExt: '.mp4'),
        ),
        'upload_preset': preset,
      });

      final response = await _uploadDio.post(
        url,
        data: formData,
        options: Options(
          sendTimeout: const Duration(minutes: 5),
          receiveTimeout: const Duration(minutes: 5),
        ),
        onSendProgress: onProgress,
      );
      log("Upload response $response");
      if (response.statusCode == 200) {
        final raw = response.data["secure_url"] as String? ??
            response.data["url"] as String? ??
            '';
        final cleanUrl = sanitizeMediaUrl(raw) ?? raw;
        unawaited(CloudinaryStorageService.instance.recordUploadSuccess(cloud));
        log("Media URL: $cleanUrl");
        return cleanUrl;
      } else {
        throw Exception('Failed to upload: ${response.data}');
      }
    } catch (e) {
      debugPrint('Error uploading media (attempt $attempts): $e');
      if (attempts >= 3) return null;
      await Future.delayed(Duration(milliseconds: 1000 * attempts));
    }
  }
  return null;
}

/// Instructs Cloudinary to ingest a remote HTTP/HTTPS image or video URL and
/// returns the permanent hosted HTTPS Cloudinary URL (`https://res.cloudinary.com/...`).
Future<String?> uploadRemoteUrlToCloudinary(
  String remoteUrl, {
  String resourceType = 'auto',
}) async {
  final clean = remoteUrl.trim();
  if (!clean.startsWith('http://') && !clean.startsWith('https://')) {
    return null;
  }
  int attempts = 0;
  while (attempts < 2) {
    attempts++;
    try {
      final cloud = CloudinaryStorageService.instance.activeCloudName;
      final preset = CloudinaryStorageService.instance.activeUploadPreset;
      final endpoint = CloudinaryStorageService.instance.uploadUrl(
        '$resourceType/upload',
        cloudName: cloud,
      );
      final formData = FormData.fromMap({
        'file': clean,
        'upload_preset': preset,
      });
      final response = await _uploadDio.post(
        endpoint,
        data: formData,
        options: Options(
          sendTimeout: const Duration(seconds: 60),
          receiveTimeout: const Duration(seconds: 90),
        ),
      );
      if (response.statusCode == 200) {
        final raw = response.data['secure_url'] as String? ??
            response.data['url'] as String? ??
            '';
        if (raw.isEmpty) return null;
        unawaited(CloudinaryStorageService.instance.recordUploadSuccess(cloud));
        return sanitizeMediaUrl(raw) ??
            (raw.startsWith('http://') ? raw.replaceFirst('http://', 'https://') : raw);
      }
    } catch (e) {
      debugPrint('Error uploading remote URL to Cloudinary (attempt $attempts): $e');
      if (attempts < 2) {
        await Future.delayed(const Duration(milliseconds: 800));
      }
    }
  }
  return null;
}

/// Detects whether [rawBytes] starts with a GIF magic header (`GIF87a`/`GIF89a`).
bool _looksLikeGifBytes(Uint8List rawBytes) {
  if (rawBytes.length < 6) return false;
  return rawBytes[0] == 0x47 && // G
      rawBytes[1] == 0x49 && // I
      rawBytes[2] == 0x46 && // F
      rawBytes[3] == 0x38 && // 8
      (rawBytes[4] == 0x37 || rawBytes[4] == 0x39) && // 7 or 9
      rawBytes[5] == 0x61; // a
}

enum ThumbnailSkipReason {
  gif,
  alreadySmall,
  notSmaller,
  decodeFailed,
}

/// Outcome returned by [generateThumbnailWithNativeCodec] / [generateThumbnailResult].
class ThumbnailGenerationResult {
  final Uint8List? bytes;
  final ThumbnailSkipReason? skipReason;

  const ThumbnailGenerationResult({
    this.bytes,
    this.skipReason,
  });

  bool get hasThumbnail => bytes != null && bytes!.isNotEmpty;
}

/// Pure-Dart thumbnail generator returning both bytes and exact skip reason.
ThumbnailGenerationResult generateThumbnailResult(
  Uint8List rawBytes, {
  int maxDimension = kUploadedThumbnailMaxDimension,
  int quality = kUploadedThumbnailJpegQuality,
}) {
  if (rawBytes.isEmpty) {
    return const ThumbnailGenerationResult(
      skipReason: ThumbnailSkipReason.decodeFailed,
    );
  }
  if (_looksLikeGifBytes(rawBytes)) {
    return const ThumbnailGenerationResult(
      skipReason: ThumbnailSkipReason.gif,
    );
  }
  final decoded = img.decodeImage(rawBytes);
  if (decoded == null) {
    return const ThumbnailGenerationResult(
      skipReason: ThumbnailSkipReason.decodeFailed,
    );
  }

  var processed = img.bakeOrientation(decoded);
  final maxEdge = math.max(processed.width, processed.height);
  if (maxEdge <= maxDimension && rawBytes.length <= kThumbnailSkipMaxBytes) {
    return const ThumbnailGenerationResult(
      skipReason: ThumbnailSkipReason.alreadySmall,
    );
  }

  if (maxEdge > maxDimension) {
    final scale = maxDimension / maxEdge;
    processed = img.copyResize(
      processed,
      width: (processed.width * scale).round().clamp(1, maxDimension),
      height: (processed.height * scale).round().clamp(1, maxDimension),
      interpolation: img.Interpolation.average,
    );
  }

  final encoded = Uint8List.fromList(img.encodeJpg(processed, quality: quality));
  if (encoded.isEmpty) {
    return const ThumbnailGenerationResult(
      skipReason: ThumbnailSkipReason.decodeFailed,
    );
  }
  if (encoded.length >= rawBytes.length) {
    return const ThumbnailGenerationResult(
      skipReason: ThumbnailSkipReason.notSmaller,
    );
  }
  return ThumbnailGenerationResult(bytes: encoded);
}

/// Resizes [rawBytes] into a lightweight JPEG thumbnail (~25-50 KB) suitable
/// for uploading directly to Cloudinary with zero transformation credits.
/// Returns `null` for GIFs, invalid images, or images that are already tiny.
Uint8List? generateThumbnailBytes(
  Uint8List rawBytes, {
  int maxDimension = kUploadedThumbnailMaxDimension,
  int quality = kUploadedThumbnailJpegQuality,
}) =>
    generateThumbnailResult(
      rawBytes,
      maxDimension: maxDimension,
      quality: quality,
    ).bytes;

/// Decodes and downscales [rawBytes] using the platform native codec
/// (`ui.ImageDescriptor`) first — supporting HEIC/WebP/AVIF with much lower
/// peak RAM on Android/macOS — and falls back to [generateThumbnailResult] on
/// a background isolate if the platform codec cannot handle the input.
Future<ThumbnailGenerationResult> generateThumbnailWithNativeCodec(
  Uint8List rawBytes, {
  int maxDimension = kUploadedThumbnailMaxDimension,
  int quality = kUploadedThumbnailJpegQuality,
}) async {
  if (rawBytes.isEmpty) {
    return const ThumbnailGenerationResult(
      skipReason: ThumbnailSkipReason.decodeFailed,
    );
  }
  if (_looksLikeGifBytes(rawBytes)) {
    return const ThumbnailGenerationResult(
      skipReason: ThumbnailSkipReason.gif,
    );
  }

  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? frameImage;
  try {
    buffer = await ui.ImmutableBuffer.fromUint8List(rawBytes);
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    final origW = descriptor.width;
    final origH = descriptor.height;
    if (origW <= 0 || origH <= 0) {
      throw StateError('Invalid image dimensions');
    }
    final maxEdge = math.max(origW, origH);
    if (maxEdge <= maxDimension && rawBytes.length <= kThumbnailSkipMaxBytes) {
      return const ThumbnailGenerationResult(
        skipReason: ThumbnailSkipReason.alreadySmall,
      );
    }

    int? targetW;
    int? targetH;
    if (maxEdge > maxDimension) {
      final scale = maxDimension / maxEdge;
      targetW = (origW * scale).round().clamp(1, maxDimension);
      targetH = (origH * scale).round().clamp(1, maxDimension);
    }
    codec = await descriptor.instantiateCodec(
      targetWidth: targetW,
      targetHeight: targetH,
    );
    final frame = await codec.getNextFrame();
    frameImage = frame.image;
    final byteData = await frameImage.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    if (byteData == null) {
      throw StateError('Failed to extract RGBA bytes');
    }
    final rgbaBytes = Uint8List.fromList(byteData.buffer.asUint8List());
    final encoded = await compute(
      _encodeRgbaToJpeg,
      (
        bytes: rgbaBytes,
        width: frameImage.width,
        height: frameImage.height,
        quality: quality,
      ),
    );
    if (encoded.isEmpty) {
      return const ThumbnailGenerationResult(
        skipReason: ThumbnailSkipReason.decodeFailed,
      );
    }
    if (encoded.length >= rawBytes.length) {
      return const ThumbnailGenerationResult(
        skipReason: ThumbnailSkipReason.notSmaller,
      );
    }
    return ThumbnailGenerationResult(bytes: encoded);
  } catch (e) {
    debugPrint('Native thumbnail codec fallback to Dart decoder: $e');
    return compute(generateThumbnailResult, rawBytes);
  } finally {
    frameImage?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer?.dispose();
  }
}

Uint8List _encodeRgbaToJpeg(
  ({Uint8List bytes, int width, int height, int quality}) args,
) {
  final image = img.Image.fromBytes(
    width: args.width,
    height: args.height,
    bytes: args.bytes.buffer,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  return Uint8List.fromList(img.encodeJpg(image, quality: args.quality));
}

/// Uploads [thumbBytes] as a standalone JPEG thumbnail directly to
/// [targetCloudName] without incrementing the original media file counter.
Future<String?> uploadThumbnailBytesToCloudinary(
  Uint8List thumbBytes, {
  required String targetCloudName,
  String filename = 'thumb.jpg',
}) async {
  if (thumbBytes.isEmpty) return null;
  if (!CloudinaryStorageConfig.isValidCloudName(targetCloudName)) {
    return null;
  }

  int attempts = 0;
  while (attempts < 3) {
    attempts++;
    try {
      final account = CloudinaryStorageConfig.accountFor(targetCloudName);
      final url = CloudinaryStorageService.instance
          .uploadUrl('upload', cloudName: targetCloudName);
      final formData = FormData.fromMap({
        'file': MultipartFile.fromBytes(
          thumbBytes,
          filename: filename.endsWith('.jpg') ? filename : '$filename.jpg',
        ),
        'upload_preset': account.uploadPreset,
      });
      final response = await _uploadDio.post(url, data: formData);
      if (response.statusCode == 200) {
        final raw = response.data['secure_url'] as String? ??
            response.data['url'] as String? ??
            '';
        final cleanUrl = raw.startsWith('http://')
            ? raw.replaceFirst('http://', 'https://')
            : raw;
        return cleanUrl.isNotEmpty ? cleanUrl : null;
      }
      throw Exception('Thumbnail upload failed: ${response.data}');
    } catch (e) {
      debugPrint(
        'Error uploading thumbnail to $targetCloudName (attempt $attempts): $e',
      );
      if (attempts >= 3) return null;
      await Future.delayed(Duration(milliseconds: 800 * attempts));
    }
  }
  return null;
}

/// Generates a lightweight JPEG thumbnail from [sourceFile] on a background
/// isolate and uploads it to the same Cloudinary account as [originalUrl].
Future<String?> generateAndUploadThumbnailForFile(
  File sourceFile, {
  required String originalUrl,
}) async {
  try {
    final ext = p.extension(sourceFile.path).toLowerCase();
    if (ext == '.gif') return null;
    if (!await sourceFile.exists()) return null;

    final targetCloud = extractCloudinaryCloudName(originalUrl) ??
        CloudinaryStorageService.instance.activeCloudName;
    final rawBytes = await sourceFile.readAsBytes();
    final thumbBytes = await compute(generateThumbnailBytes, rawBytes);
    if (thumbBytes == null || thumbBytes.isEmpty) return null;

    final stem = p.basenameWithoutExtension(sourceFile.path).trim();
    final safeStem = stem.isEmpty ? 'photo' : stem;
    return await uploadThumbnailBytesToCloudinary(
      thumbBytes,
      targetCloudName: targetCloud,
      filename: 'thumb_$safeStem.jpg',
    );
  } catch (e) {
    debugPrint('Error generating/uploading thumbnail: $e');
    return null;
  }
}

Future<String?> uploadDocumentToCloudinary(
  File file,
  String type, {
  void Function(int sent, int total)? onProgress,
}) async {
  int attempts = 0;
  while (attempts < 3) {
    attempts++;
    try {
      final cloud = CloudinaryStorageService.instance.activeCloudName;
      final preset = CloudinaryStorageService.instance.activeUploadPreset;
      final url = CloudinaryStorageService.instance.uploadUrl('auto/upload', cloudName: cloud);

      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(file.path),
        'upload_preset': preset,
      });

      final response = await _uploadDio.post(
        url,
        data: formData,
        onSendProgress: onProgress,
      );
      log("Document upload response $response");
      if (response.statusCode == 200) {
        final raw = response.data["secure_url"] as String? ??
            response.data["url"] as String? ??
            '';
        final cleanUrl = raw.startsWith('http://')
            ? raw.replaceFirst('http://', 'https://')
            : raw;
        unawaited(CloudinaryStorageService.instance.recordUploadSuccess(cloud));
        log("Document URL: $cleanUrl");
        return cleanUrl;
      } else {
        throw Exception('Failed to upload document: ${response.data}');
      }
    } catch (e) {
      debugPrint('Error uploading document (attempt $attempts): $e');
      if (attempts >= 3) return null;
      await Future.delayed(Duration(milliseconds: 1000 * attempts));
    }
  }
  return null;
}

