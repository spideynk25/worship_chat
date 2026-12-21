import 'dart:async';
import 'dart:developer';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:worship_chat/common/utils/cloudinary_storage_service.dart';
import 'package:worship_chat/common/utils/utils.dart';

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

