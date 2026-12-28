import 'dart:async';
import 'dart:developer';
import 'dart:io';
import 'dart:math' as math;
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

/// Resizes [rawBytes] into a lightweight JPEG thumbnail (~25-50 KB) suitable
/// for uploading directly to Cloudinary with zero transformation credits.
/// Returns `null` for GIFs, invalid images, or images that are already tiny.
Uint8List? generateThumbnailBytes(
  Uint8List rawBytes, {
  int maxDimension = kUploadedThumbnailMaxDimension,
  int quality = kUploadedThumbnailJpegQuality,
}) {
  if (rawBytes.isEmpty || _looksLikeGifBytes(rawBytes)) return null;
  final decoded = img.decodeImage(rawBytes);
  if (decoded == null) return null;

  var processed = img.bakeOrientation(decoded);
  final maxEdge = math.max(processed.width, processed.height);
  if (maxEdge <= maxDimension && rawBytes.length <= kThumbnailSkipMaxBytes) {
    return null;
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
  if (encoded.isEmpty || encoded.length >= rawBytes.length) {
    return null;
  }
  return encoded;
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

