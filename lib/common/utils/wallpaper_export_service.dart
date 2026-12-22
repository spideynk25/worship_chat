import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:gallery_saver_plus/gallery_saver.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:worship_chat/common/utils/phone_wallpaper_service.dart';

/// Target widescreen resolutions supported for wallpaper conversion & download.
enum WallpaperExportResolution {
  hd1900(
    width: 1900,
    height: 1080,
    label: '1900 × 1080',
    fileSuffix: '1900x1080',
    subtitle: 'Full widescreen HD wallpaper',
    badge: 'HD',
  ),
  uhd4k(
    width: 3840,
    height: 2160,
    label: '3840 × 2160',
    fileSuffix: '3840x2160',
    subtitle: 'Ultra HD 4K widescreen wallpaper',
    badge: '4K',
  );

  final int width;
  final int height;
  final String label;
  final String fileSuffix;
  final String subtitle;
  final String badge;

  const WallpaperExportResolution({
    required this.width,
    required this.height,
    required this.label,
    required this.fileSuffix,
    required this.subtitle,
    required this.badge,
  });
}

/// Framing mode used when adapting photos of any aspect ratio to widescreen.
enum WallpaperExportFit {
  blurFill(
    label: 'Ambient Blur',
    description: 'Full photo centered over a softly blurred background',
  ),
  cover(
    label: 'Fill / Crop',
    description: 'Fills every pixel edge-to-edge with portrait-safe framing',
  ),
  contain(
    label: 'Fit Dark',
    description: 'Full photo centered on a sleek dark background',
  );

  final String label;
  final String description;

  const WallpaperExportFit({
    required this.label,
    required this.description,
  });
}

/// Isolate payload for converting raw image bytes into a resized wallpaper JPEG.
class WallpaperRenderRequest {
  final Uint8List sourceBytes;
  final int targetWidth;
  final int targetHeight;
  final WallpaperExportFit fit;
  final int jpegQuality;

  const WallpaperRenderRequest({
    required this.sourceBytes,
    required this.targetWidth,
    required this.targetHeight,
    this.fit = WallpaperExportFit.blurFill,
    this.jpegQuality = 95,
  });
}

/// Result returned after attempting to convert and download a wallpaper image.
class WallpaperExportResult {
  final bool success;
  final bool cancelled;
  final String? savedPath;
  final String message;

  const WallpaperExportResult({
    required this.success,
    this.cancelled = false,
    this.savedPath,
    required this.message,
  });
}

/// Top-level isolate function that decodes [WallpaperRenderRequest.sourceBytes],
/// converts to exact target dimensions using the chosen [WallpaperExportFit],
/// and encodes as a high-quality JPEG.
Uint8List? renderWallpaperBytes(WallpaperRenderRequest request) {
  final decoded = img.decodeImage(request.sourceBytes);
  if (decoded == null) return null;

  final source = img.bakeOrientation(decoded);
  final targetW = request.targetWidth;
  final targetH = request.targetHeight;
  if (targetW <= 0 || targetH <= 0 || source.width <= 0 || source.height <= 0) {
    return null;
  }

  final img.Image output;
  switch (request.fit) {
    case WallpaperExportFit.cover:
      output = _renderCover(source, targetW, targetH);
      break;
    case WallpaperExportFit.contain:
      output = _renderContain(source, targetW, targetH);
      break;
    case WallpaperExportFit.blurFill:
      output = _renderBlurFill(source, targetW, targetH);
      break;
  }

  return Uint8List.fromList(img.encodeJpg(output, quality: request.jpegQuality));
}

img.Image _renderCover(
  img.Image source,
  int targetW,
  int targetH, {
  img.Interpolation interpolation = img.Interpolation.cubic,
  double verticalBias = 0.25,
}) {
  final scaleW = targetW / source.width;
  final scaleH = targetH / source.height;
  final scale = scaleW > scaleH ? scaleW : scaleH;

  final scaledW = (source.width * scale).ceil().clamp(targetW, 1 << 20);
  final scaledH = (source.height * scale).ceil().clamp(targetH, 1 << 20);

  final resized = img.copyResize(
    source,
    width: scaledW,
    height: scaledH,
    interpolation: interpolation,
  );

  final cropX = ((resized.width - targetW) / 2).round().clamp(
        0,
        resized.width - targetW,
      );
  final maxCropY = resized.height - targetH;
  final cropY = (maxCropY * verticalBias).round().clamp(0, maxCropY);

  return img.copyCrop(
    resized,
    x: cropX,
    y: cropY,
    width: targetW,
    height: targetH,
  );
}

img.Image _renderContain(img.Image source, int targetW, int targetH) {
  final canvas = img.Image(width: targetW, height: targetH);
  img.fill(canvas, color: img.ColorRgb8(11, 10, 16));
  return _compositeCenteredFit(canvas, source, targetW, targetH);
}

img.Image _renderBlurFill(img.Image source, int targetW, int targetH) {
  // Blur a compact cover-cropped buffer first (orders of magnitude faster on
  // 4K exports and low-end mobile devices) then upscale smoothly for the backdrop.
  final smallW = 240;
  final smallH = (smallW * targetH / targetW).round().clamp(90, 240);
  final bgSmall = _renderCover(
    source,
    smallW,
    smallH,
    interpolation: img.Interpolation.average,
    verticalBias: 0.5,
  );
  img.gaussianBlur(bgSmall, radius: 14);
  for (final pixel in bgSmall) {
    pixel.r = (pixel.r * 0.68).round();
    pixel.g = (pixel.g * 0.68).round();
    pixel.b = (pixel.b * 0.68).round();
  }

  final backdrop = img.copyResize(
    bgSmall,
    width: targetW,
    height: targetH,
    interpolation: img.Interpolation.linear,
  );
  return _compositeCenteredFit(backdrop, source, targetW, targetH);
}

img.Image _compositeCenteredFit(
  img.Image canvas,
  img.Image source,
  int targetW,
  int targetH,
) {
  final scaleW = targetW / source.width;
  final scaleH = targetH / source.height;
  final scale = scaleW < scaleH ? scaleW : scaleH;

  final fitW = (source.width * scale).round().clamp(1, targetW);
  final fitH = (source.height * scale).round().clamp(1, targetH);

  final foreground = img.copyResize(
    source,
    width: fitW,
    height: fitH,
    interpolation: img.Interpolation.cubic,
  );

  final dstX = ((targetW - fitW) / 2).round();
  final dstY = ((targetH - fitH) / 2).round();

  img.compositeImage(canvas, foreground, dstX: dstX, dstY: dstY);
  return canvas;
}

/// Converts photos to `1900×1080` or `3840×2160` wallpapers and saves them to
/// the device gallery (mobile) or via the native save dialog (desktop).
class WallpaperExportService {
  WallpaperExportService({
    Future<File?> Function({String? imageUrl, String? localPath})?
        resolverOverride,
    bool? isDesktopOverride,
    Future<Uri?> Function(String fileName, Uint8List bytes)? saveDesktopOverride,
    Future<bool?> Function(String filePath)? saveMobileOverride,
    Future<Directory> Function()? tempDirOverride,
  }) : _resolverOverride = resolverOverride,
       _isDesktopOverride = isDesktopOverride,
       _saveDesktopOverride = saveDesktopOverride,
       _saveMobileOverride = saveMobileOverride,
       _tempDirOverride = tempDirOverride;

  static final WallpaperExportService instance = WallpaperExportService();

  final Future<File?> Function({String? imageUrl, String? localPath})?
      _resolverOverride;
  final bool? _isDesktopOverride;
  final Future<Uri?> Function(String fileName, Uint8List bytes)?
      _saveDesktopOverride;
  final Future<bool?> Function(String filePath)? _saveMobileOverride;
  final Future<Directory> Function()? _tempDirOverride;

  bool get _isDesktop =>
      _isDesktopOverride ??
      (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.macOS ||
              defaultTargetPlatform == TargetPlatform.windows ||
              defaultTargetPlatform == TargetPlatform.linux));

  /// Sanitizes a user/group title into a safe wallpaper filename stem.
  static String buildFileName({
    String? baseName,
    required WallpaperExportResolution resolution,
  }) {
    final cleaned = (baseName ?? '')
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '')
        .toLowerCase();
    final stem = cleaned.isEmpty
        ? 'worship_wallpaper'
        : (cleaned.length > 48 ? cleaned.substring(0, 48) : cleaned);
    return '${stem}_${resolution.fileSuffix}.jpg';
  }

  Future<WallpaperExportResult> exportAndDownload({
    String? imageUrl,
    String? localPath,
    String? baseName,
    required WallpaperExportResolution resolution,
    required WallpaperExportFit fit,
  }) async {
    final sourceFile = _resolverOverride != null
        ? await _resolverOverride(imageUrl: imageUrl, localPath: localPath)
        : await PhoneWallpaperService.instance.resolveImageFile(
            imageUrl: imageUrl,
            localPath: localPath,
          );
    if (sourceFile == null || !await sourceFile.exists()) {
      return const WallpaperExportResult(
        success: false,
        message: 'Could not load original photo to convert.',
      );
    }

    final rawBytes = await sourceFile.readAsBytes();
    final rendered = await compute(
      renderWallpaperBytes,
      WallpaperRenderRequest(
        sourceBytes: rawBytes,
        targetWidth: resolution.width,
        targetHeight: resolution.height,
        fit: fit,
      ),
    );
    if (rendered == null || rendered.isEmpty) {
      return const WallpaperExportResult(
        success: false,
        message: 'Could not convert this image format.',
      );
    }

    final fileName = buildFileName(
      baseName: baseName,
      resolution: resolution,
    );

    if (_isDesktop) {
      final saver = _saveDesktopOverride ?? _defaultDesktopSave;
      final savedUri = await saver(fileName, rendered);
      if (savedUri == null) {
        return const WallpaperExportResult(
          success: false,
          cancelled: true,
          message: 'Save cancelled.',
        );
      }
      final savedPath =
          savedUri.scheme == 'file' ? savedUri.toFilePath() : savedUri.path;
      return WallpaperExportResult(
        success: true,
        savedPath: savedPath.isNotEmpty ? savedPath : null,
        message: 'Saved ${resolution.label} wallpaper (${fit.label})',
      );
    }

    final tempDir = _tempDirOverride != null
        ? await _tempDirOverride()
        : await getTemporaryDirectory();
    final tempFile = File('${tempDir.path}/$fileName');
    try {
      await tempFile.writeAsBytes(rendered, flush: true);
      final saveMobile = _saveMobileOverride ?? _defaultMobileSave;
      final saved = await saveMobile(tempFile.path);
      if (saved == true) {
        return WallpaperExportResult(
          success: true,
          savedPath: tempFile.path,
          message:
              'Saved ${resolution.label} wallpaper to Worship Chat Wallpapers!',
        );
      }
      return const WallpaperExportResult(
        success: false,
        message: 'Could not save wallpaper to gallery.',
      );
    } finally {
      if (await tempFile.exists()) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
    }
  }

  static Future<Uri?> _defaultDesktopSave(String fileName, Uint8List bytes) {
    return FilePicker.saveFile(
      dialogTitle: 'Save Wallpaper',
      fileName: fileName,
      bytes: bytes,
    );
  }

  static Future<bool?> _defaultMobileSave(String filePath) {
    return GallerySaver.saveImage(
      filePath,
      albumName: 'Worship Chat Wallpapers',
      toDcim: false,
    );
  }
}
