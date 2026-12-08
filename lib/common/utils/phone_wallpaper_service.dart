import 'dart:developer';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_cropper/image_cropper.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/media_cache_service.dart';
import 'package:worship_chat/common/utils/utils.dart';

enum WallpaperTarget {
  home('home', 'Home Screen'),
  lock('lock', 'Lock Screen'),
  both('both', 'Home & Lock Screens');

  final String nativeKey;
  final String label;
  const WallpaperTarget(this.nativeKey, this.label);
}

enum DesktopWallpaperStyle {
  fill('fill', 'Fill Screen'),
  fit('fit', 'Fit to Screen'),
  stretch('stretch', 'Stretch to Fill'),
  center('center', 'Center (Actual Size)');

  final String nativeKey;
  final String label;
  const DesktopWallpaperStyle(this.nativeKey, this.label);
}

Uint8List? _encodeWallpaperPngBytes(Uint8List rawBytes) {
  final decoded = img.decodeImage(rawBytes);
  if (decoded == null) return null;
  final baked = img.bakeOrientation(decoded);
  return Uint8List.fromList(img.encodePng(baked));
}

class WallpaperApplyResult {
  final bool success;
  final bool cancelled;
  final String message;

  const WallpaperApplyResult({
    required this.success,
    this.cancelled = false,
    required this.message,
  });
}

typedef WallpaperResolver = Future<String?> Function(String url);

/// Handles resolving, optionally cropping, and setting phone & desktop wallpapers.
class PhoneWallpaperService {
  PhoneWallpaperService({
    MethodChannel? channelOverride,
    this._resolverOverride,
    this._isAndroidOverride,
    this._isDesktopOverride,
    this._tempDirOverride,
  }) : _channel = channelOverride ?? const MethodChannel('worship_chat/device');

  static final PhoneWallpaperService instance = PhoneWallpaperService();

  final MethodChannel _channel;
  final WallpaperResolver? _resolverOverride;
  final bool? _isAndroidOverride;
  final bool? _isDesktopOverride;
  final Future<Directory> Function()? _tempDirOverride;

  bool get isSupported =>
      _isAndroidOverride ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  bool get isDesktopSupported =>
      _isDesktopOverride ??
      (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.macOS ||
              defaultTargetPlatform == TargetPlatform.windows));

  static const Set<String> _nativeWallpaperExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.bmp',
  };

  /// Resolves a local [File] from either [localPath] or a remote [imageUrl].
  Future<File?> resolveImageFile({String? imageUrl, String? localPath}) async {
    final trimmedLocal = localPath?.trim().replaceFirst('file://', '');
    if (trimmedLocal != null && trimmedLocal.isNotEmpty) {
      final f = File(trimmedLocal);
      if (await f.exists() && await f.length() > 0) return f;
    }

    final rawUrl = imageUrl?.trim() ?? '';
    if (rawUrl.isEmpty) return null;

    if (rawUrl.startsWith('/') || rawUrl.startsWith('file://')) {
      final f = File(rawUrl.replaceFirst('file://', ''));
      if (await f.exists() && await f.length() > 0) return f;
      return null;
    }

    final highResUrl = getOriginalHighQualityImageUrl(rawUrl);
    final cachedPath = _resolverOverride != null
        ? await _resolverOverride(highResUrl)
        : await MediaCacheService().getMediaPath(highResUrl);
    if (cachedPath == null || cachedPath.isEmpty) return null;

    final file = File(cachedPath);
    if (await file.exists() && await file.length() > 0) return file;
    return null;
  }

  /// Opens an optional phone-screen cropper matching the device aspect ratio.
  Future<File?> cropForScreen(BuildContext context, File sourceFile) async {
    final size = MediaQuery.of(context).size;
    final ratio =
        size.height > 0 ? (size.width / size.height).clamp(0.3, 1.5) : 9 / 19.5;

    final cropped = await ImageCropper().cropImage(
      sourcePath: sourceFile.path,
      compressFormat: ImageCompressFormat.jpg,
      compressQuality: 100,
      aspectRatio: CropAspectRatio(ratioX: ratio, ratioY: 1.0),
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Adjust Wallpaper Crop',
          toolbarColor: const Color(0xFF161426),
          toolbarWidgetColor: Colors.white,
          backgroundColor: Colors.black,
          activeControlsWidgetColor: tabColor,
          initAspectRatio: CropAspectRatioPreset.original,
          lockAspectRatio: false,
          hideBottomControls: false,
          showCropGrid: true,
        ),
      ],
    );

    if (cropped == null) return null;
    return File(cropped.path);
  }

  /// Downloads/resolves and applies the image to [target] on Android.
  Future<WallpaperApplyResult> applyWallpaper({
    BuildContext? context,
    String? imageUrl,
    String? localPath,
    required WallpaperTarget target,
    bool cropFirst = false,
  }) async {
    if (!isSupported) {
      return const WallpaperApplyResult(
        success: false,
        message: 'Setting phone wallpaper is supported on Android devices.',
      );
    }

    final resolved = await resolveImageFile(
      imageUrl: imageUrl,
      localPath: localPath,
    );
    if (resolved == null) {
      return const WallpaperApplyResult(
        success: false,
        message: 'Could not load high-resolution image for wallpaper.',
      );
    }

    var fileToApply = resolved;
    if (cropFirst && context != null && context.mounted) {
      final cropped = await cropForScreen(context, resolved);
      if (cropped == null) {
        return const WallpaperApplyResult(
          success: false,
          cancelled: true,
          message: 'Wallpaper crop cancelled.',
        );
      }
      fileToApply = cropped;
    }

    try {
      final applied = await _channel.invokeMethod<bool>('setWallpaper', {
        'path': fileToApply.path,
        'target': target.nativeKey,
      });
      if (applied == true) {
        return WallpaperApplyResult(
          success: true,
          message: 'Applied to ${target.label}!',
        );
      }
      return const WallpaperApplyResult(
        success: false,
        message: 'Could not apply wallpaper on this device.',
      );
    } on PlatformException catch (e) {
      log('PhoneWallpaperService PlatformException: $e');
      return WallpaperApplyResult(
        success: false,
        message: e.message ?? 'Failed to set wallpaper.',
      );
    } catch (e) {
      log('PhoneWallpaperService error: $e');
      return WallpaperApplyResult(
        success: false,
        message: 'Failed to set wallpaper: $e',
      );
    }
  }

  /// Resolves, normalizes format if needed, and sets the desktop wallpaper on
  /// macOS and Windows.
  Future<WallpaperApplyResult> applyDesktopWallpaper({
    String? imageUrl,
    String? localPath,
    DesktopWallpaperStyle style = DesktopWallpaperStyle.fill,
  }) async {
    if (!isDesktopSupported) {
      return const WallpaperApplyResult(
        success: false,
        message: 'Setting desktop wallpaper is supported on macOS and Windows.',
      );
    }

    final resolved = await resolveImageFile(
      imageUrl: imageUrl,
      localPath: localPath,
    );
    if (resolved == null) {
      return const WallpaperApplyResult(
        success: false,
        message: 'Could not load high-resolution image for wallpaper.',
      );
    }

    var fileToApply = resolved;
    final ext = p.extension(resolved.path).toLowerCase();
    if (!_nativeWallpaperExtensions.contains(ext)) {
      try {
        final rawBytes = await resolved.readAsBytes();
        final pngBytes = await compute(_encodeWallpaperPngBytes, rawBytes);
        if (pngBytes != null && pngBytes.isNotEmpty) {
          final tempDir =
              await (_tempDirOverride?.call() ?? getTemporaryDirectory());
          final outDir = Directory(p.join(tempDir.path, 'worship_chat_wallpaper'));
          if (!outDir.existsSync()) {
            outDir.createSync(recursive: true);
          }
          final pngFile = File(
            p.join(
              outDir.path,
              'desktop_wp_${DateTime.now().millisecondsSinceEpoch}.png',
            ),
          );
          await pngFile.writeAsBytes(pngBytes, flush: true);
          fileToApply = pngFile;
        }
      } catch (e) {
        log('PhoneWallpaperService PNG conversion skipped: $e');
      }
    }

    try {
      final applied = await _channel.invokeMethod<bool>('setDesktopWallpaper', {
        'path': fileToApply.path,
        'style': style.nativeKey,
      });
      if (applied == true) {
        return WallpaperApplyResult(
          success: true,
          message: 'Desktop wallpaper updated (${style.label})!',
        );
      }
      return const WallpaperApplyResult(
        success: false,
        message: 'Could not apply desktop wallpaper on this device.',
      );
    } on PlatformException catch (e) {
      log('PhoneWallpaperService desktop PlatformException: $e');
      return WallpaperApplyResult(
        success: false,
        message: e.message ?? 'Failed to set desktop wallpaper.',
      );
    } catch (e) {
      log('PhoneWallpaperService desktop error: $e');
      return WallpaperApplyResult(
        success: false,
        message: 'Failed to set desktop wallpaper: $e',
      );
    }
  }

  /// Reveals a local file or folder in Finder (macOS) or File Explorer (Windows).
  Future<bool> revealInFileManager(String path) async {
    final cleanPath = path.trim().replaceFirst('file://', '');
    if (cleanPath.isEmpty ||
        FileSystemEntity.typeSync(cleanPath) == FileSystemEntityType.notFound) {
      return false;
    }
    try {
      final ok = await _channel.invokeMethod<bool>('revealInFileManager', {
        'path': cleanPath,
      });
      return ok == true;
    } catch (e) {
      log('PhoneWallpaperService revealInFileManager error: $e');
      return false;
    }
  }
}
