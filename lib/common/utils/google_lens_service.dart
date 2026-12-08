import 'dart:async';
import 'dart:developer';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:worship_chat/common/screens/google_lens_screen.dart';
import 'package:worship_chat/common/utils/media_cache_service.dart';
import 'package:worship_chat/common/utils/utils.dart';

const int _maxDirectLensUploadBytes = 1500 * 1024;
const int _maxLensUploadDimension = 1600;

Uint8List _prepareLocalImageForLens(Uint8List rawBytes) {
  if (rawBytes.lengthInBytes <= _maxDirectLensUploadBytes) {
    return rawBytes;
  }
  final decoded = img.decodeImage(rawBytes);
  if (decoded == null) {
    return rawBytes;
  }
  final img.Image resized;
  if (decoded.width > _maxLensUploadDimension ||
      decoded.height > _maxLensUploadDimension) {
    resized = decoded.width >= decoded.height
        ? img.copyResize(decoded, width: _maxLensUploadDimension)
        : img.copyResize(decoded, height: _maxLensUploadDimension);
  } else {
    resized = decoded;
  }
  return Uint8List.fromList(img.encodeJpg(resized, quality: 85));
}

/// Service for launching Google Lens visual reverse-image search on images
/// across Chats, Bookmarks, and Gallery.
///
/// Opens Google Lens results inside Worship Chat via [GoogleLensScreen]
/// (supporting both hosted URLs and local photo uploads), with an optional
/// explicit external fallback when requested by the user.
class GoogleLensService {
  static const MethodChannel _channel = MethodChannel('worship_chat/device');

  static const String mobileChromeUserAgent =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

  static final Dio _lensUploadDio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 25),
    ),
  );

  /// Builds the official Google Lens reverse-image search URL for a hosted image.
  static String buildLensWebUrl(String imageUrl) {
    final cleanUrl = getOriginalHighQualityImageUrl(imageUrl.trim());
    return 'https://lens.google.com/uploadbyurl?url=${Uri.encodeComponent(cleanUrl)}';
  }

  /// Classifies a WebView navigation URL so results stay inside Worship Chat
  /// instead of jumping out to external apps via custom or `intent://` schemes.
  static ({bool allowInWebView, String? fallbackWebUrl}) classifyNavigationUrl(
    String rawUrl, {
    bool isMainFrame = true,
  }) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      return (allowInWebView: false, fallbackWebUrl: null);
    }

    final uri = Uri.tryParse(trimmed);
    final scheme = uri?.scheme.toLowerCase() ?? '';
    if (scheme == 'http' || scheme == 'https') {
      return (allowInWebView: true, fallbackWebUrl: null);
    }

    if (trimmed == 'about:blank' ||
        (!isMainFrame && (scheme == 'blob' || scheme == 'data' || scheme == 'about'))) {
      return (allowInWebView: true, fallbackWebUrl: null);
    }

    if (scheme == 'intent') {
      return (
        allowInWebView: false,
        fallbackWebUrl: extractIntentFallbackUrl(trimmed),
      );
    }

    return (allowInWebView: false, fallbackWebUrl: null);
  }

  /// Extracts an `http://` or `https://` `S.browser_fallback_url` from an Android
  /// `intent://...#Intent;...;end` URI if present.
  static String? extractIntentFallbackUrl(String rawUrl) {
    final hashIndex = rawUrl.indexOf('#Intent;');
    if (hashIndex == -1) return null;

    final fragment = rawUrl.substring(hashIndex + '#Intent;'.length);
    for (final segment in fragment.split(';')) {
      const prefix = 'S.browser_fallback_url=';
      if (segment.startsWith(prefix)) {
        final encoded = segment.substring(prefix.length);
        try {
          final decoded = Uri.decodeComponent(encoded).trim();
          final uri = Uri.tryParse(decoded);
          if (uri != null &&
              (uri.scheme == 'http' || uri.scheme == 'https')) {
            return decoded;
          }
        } catch (_) {
          return null;
        }
      }
    }
    return null;
  }

  /// Uploads a local image file to Google Lens web upload endpoint and returns
  /// the redirected Google Lens search result URL for in-app WebView display.
  static Future<String?> uploadLocalImageForLensUrl(
    String filePath, {
    Dio? dio,
  }) async {
    final cleanPath = filePath.trim().replaceFirst('file://', '');
    if (cleanPath.isEmpty) return null;

    final file = File(cleanPath);
    if (!file.existsSync()) return null;

    try {
      final rawBytes = await file.readAsBytes();
      if (rawBytes.isEmpty) return null;

      final wasLarge = rawBytes.lengthInBytes > _maxDirectLensUploadBytes;
      final uploadBytes = wasLarge
          ? await compute(_prepareLocalImageForLens, rawBytes)
          : rawBytes;

      final ext = p.extension(cleanPath).toLowerCase();
      final mime = wasLarge
          ? DioMediaType('image', 'jpeg')
          : switch (ext) {
              '.png' => DioMediaType('image', 'png'),
              '.webp' => DioMediaType('image', 'webp'),
              '.gif' => DioMediaType('image', 'gif'),
              _ => DioMediaType('image', 'jpeg'),
            };
      final fileName = wasLarge
          ? 'lens_search.jpg'
          : (p.basename(cleanPath).isNotEmpty
                ? p.basename(cleanPath)
                : 'lens_search.jpg');

      final formData = FormData.fromMap({
        'encoded_image': MultipartFile.fromBytes(
          uploadBytes,
          filename: fileName,
          contentType: mime,
        ),
      });

      final client = dio ?? _lensUploadDio;
      final response = await client.post<dynamic>(
        'https://lens.google.com/v3/upload',
        data: formData,
        options: Options(
          headers: const {
            'User-Agent': mobileChromeUserAgent,
          },
          followRedirects: false,
          validateStatus: (status) => status != null && status < 400,
        ),
      );

      final location = response.headers.value('location')?.trim();
      if (location == null || location.isEmpty) return null;

      final resolved = Uri.parse(
        'https://lens.google.com/v3/upload',
      ).resolve(location);
      if (resolved.scheme == 'http' || resolved.scheme == 'https') {
        return resolved.toString();
      }
      return null;
    } catch (e) {
      log('GoogleLensService local upload error: $e');
      return null;
    }
  }

  /// Opens Google Lens search inside the app itself for [imageUrl] or [localPath].
  static Future<bool> search({
    BuildContext? context,
    String? imageUrl,
    String? localPath,
    bool showFeedback = true,
    @visibleForTesting bool? allowInAppWebViewOverride,
    @visibleForTesting WebViewController Function()? webViewControllerBuilder,
    @visibleForTesting Future<String?> Function(String)? localUploadHandlerOverride,
    @visibleForTesting Future<bool> Function(Uri, LaunchMode)? launchUrlOverride,
  }) async {
    HapticFeedback.lightImpact();

    final resolved = _resolveSources(imageUrl: imageUrl, localPath: localPath);
    if (!resolved.hasValidLocalFile && !resolved.hasValidRemoteUrl) {
      if (context != null && context.mounted && showFeedback) {
        AppSnackBar.show(
          context,
          message: '⚠️ Image unavailable for Google Lens',
        );
      }
      return false;
    }

    final canUseInAppWebView = allowInAppWebViewOverride ??
        (!kIsWeb && WebViewPlatform.instance != null);

    if (context != null && context.mounted && canUseInAppWebView) {
      final targetUrl = resolved.hasValidRemoteUrl
          ? buildLensWebUrl(resolved.resolvedUrl!)
          : null;
      unawaited(
        Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => GoogleLensScreen(
              initialUrl: targetUrl,
              localImagePath: resolved.resolvedPath,
              previewImageUrl: resolved.resolvedUrl,
              controllerBuilder: webViewControllerBuilder,
              localUploadHandler: localUploadHandlerOverride,
            ),
          ),
        ),
      );
      return true;
    }

    return _launchPlatformFallback(
      resolvedUrl: resolved.hasValidRemoteUrl ? resolved.resolvedUrl : null,
      resolvedPath: resolved.hasValidLocalFile ? resolved.resolvedPath : null,
      preferExternal: false,
      context: context,
      showFeedback: showFeedback,
      localUploadHandlerOverride: localUploadHandlerOverride,
      launchUrlOverride: launchUrlOverride,
    );
  }

  /// Explicitly opens Google Lens (or the current result link) in an external app/browser
  /// when chosen manually from the in-app Google Lens screen.
  static Future<bool> openExternalFallback({
    BuildContext? context,
    String? imageUrl,
    String? localPath,
    bool showFeedback = true,
    @visibleForTesting Future<String?> Function(String)? localUploadHandlerOverride,
    @visibleForTesting Future<bool> Function(Uri, LaunchMode)? launchUrlOverride,
  }) async {
    final resolved = _resolveSources(imageUrl: imageUrl, localPath: localPath);
    if (!resolved.hasValidLocalFile && !resolved.hasValidRemoteUrl) {
      if (context != null && context.mounted && showFeedback) {
        AppSnackBar.show(
          context,
          message: 'Could not open external Google Lens for this image',
        );
      }
      return false;
    }

    return _launchPlatformFallback(
      resolvedUrl: resolved.hasValidRemoteUrl ? resolved.resolvedUrl : null,
      resolvedPath: resolved.hasValidLocalFile ? resolved.resolvedPath : null,
      preferExternal: true,
      context: context,
      showFeedback: showFeedback,
      localUploadHandlerOverride: localUploadHandlerOverride,
      launchUrlOverride: launchUrlOverride,
    );
  }

  static ({
    String? resolvedUrl,
    String? resolvedPath,
    bool hasValidRemoteUrl,
    bool hasValidLocalFile,
  }) _resolveSources({
    String? imageUrl,
    String? localPath,
  }) {
    String? resolvedUrl;
    String? resolvedPath;

    if (localPath != null && localPath.trim().isNotEmpty) {
      resolvedPath = localPath.trim().replaceFirst('file://', '');
    }

    if (imageUrl != null && imageUrl.trim().isNotEmpty) {
      final trimmed = imageUrl.trim();
      if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
        resolvedUrl = sanitizeMediaUrl(trimmed) ?? trimmed;
      } else if (trimmed.startsWith('/') || trimmed.startsWith('file://')) {
        resolvedPath ??= trimmed.replaceFirst('file://', '');
      }
    }

    if (resolvedPath == null && resolvedUrl != null) {
      final cached = MediaCacheService().getCachedSync(resolvedUrl);
      if (cached != null && File(cached).existsSync()) {
        resolvedPath = cached;
      }
    }

    final hasValidLocalFile =
        resolvedPath != null && File(resolvedPath).existsSync();
    final hasValidRemoteUrl = resolvedUrl != null && resolvedUrl.isNotEmpty;

    return (
      resolvedUrl: resolvedUrl,
      resolvedPath: resolvedPath,
      hasValidRemoteUrl: hasValidRemoteUrl,
      hasValidLocalFile: hasValidLocalFile,
    );
  }

  static Future<bool> _launchPlatformFallback({
    required String? resolvedUrl,
    required String? resolvedPath,
    required bool preferExternal,
    BuildContext? context,
    bool showFeedback = true,
    Future<String?> Function(String)? localUploadHandlerOverride,
    Future<bool> Function(Uri, LaunchMode)? launchUrlOverride,
  }) async {
    bool success = false;

    if (preferExternal && !kIsWeb && Platform.isAndroid) {
      try {
        final result = await _channel.invokeMethod<bool>('openGoogleLens', {
          'path': resolvedPath,
          'url': resolvedUrl,
        });
        if (result == true) {
          success = true;
        }
      } catch (e) {
        log('GoogleLensService native fallback error: $e');
      }
    }

    var effectiveUrl = resolvedUrl;
    if (!success &&
        (effectiveUrl == null || effectiveUrl.isEmpty) &&
        resolvedPath != null &&
        resolvedPath.isNotEmpty &&
        (!Platform.isAndroid || !preferExternal)) {
      effectiveUrl = await (localUploadHandlerOverride ?? uploadLocalImageForLensUrl)(
        resolvedPath,
      );
    }

    if (!success && effectiveUrl != null && effectiveUrl.isNotEmpty) {
      try {
        final isAlreadyLensOrSearchUrl = effectiveUrl.contains('lens.google.com') ||
            effectiveUrl.contains('www.google.com/search');
        final targetUri = Uri.parse(
          isAlreadyLensOrSearchUrl ? effectiveUrl : buildLensWebUrl(effectiveUrl),
        );
        final launcher = launchUrlOverride ?? ((uri, mode) => launchUrl(uri, mode: mode));
        success = await launcher(
          targetUri,
          preferExternal
              ? LaunchMode.externalApplication
              : LaunchMode.inAppBrowserView,
        );
        if (!success) {
          success = await launcher(targetUri, LaunchMode.platformDefault);
        }
      } catch (e) {
        log('GoogleLensService web url error: $e');
      }
    }

    if (!success && !preferExternal && !kIsWeb && Platform.isAndroid && resolvedPath != null) {
      try {
        final result = await _channel.invokeMethod<bool>('openGoogleLens', {
          'path': resolvedPath,
          'url': resolvedUrl,
        });
        if (result == true) {
          success = true;
        }
      } catch (e) {
        log('GoogleLensService native error: $e');
      }
    }

    if (!success && context != null && context.mounted && showFeedback) {
      AppSnackBar.show(
        context,
        message: 'Could not open Google Lens for this image',
      );
    }

    return success;
  }
}

/// A pixel-perfect, scalable widget that renders the iconic Google Lens viewfinder icon
/// using Google's signature 4-color palette (Blue, Red, Yellow, Green) or a custom color.
class GoogleLensIcon extends StatelessWidget {
  final double size;
  final Color? color;
  final bool useGoogleColors;

  const GoogleLensIcon({
    super.key,
    this.size = 22.0,
    this.color,
    this.useGoogleColors = true,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GoogleLensPainter(
          color: color,
          useGoogleColors: useGoogleColors && color == null,
        ),
      ),
    );
  }
}

class _GoogleLensPainter extends CustomPainter {
  final Color? color;
  final bool useGoogleColors;

  const _GoogleLensPainter({
    this.color,
    required this.useGoogleColors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final strokeWidth = (w / 24.0) * 2.3;

    final blue =
        useGoogleColors ? const Color(0xFF4285F4) : (color ?? Colors.white);
    final red =
        useGoogleColors ? const Color(0xFFEA4335) : (color ?? Colors.white);
    final yellow =
        useGoogleColors ? const Color(0xFFFBBC05) : (color ?? Colors.white);
    final green =
        useGoogleColors ? const Color(0xFF34A853) : (color ?? Colors.white);

    final pad = w * 0.12;
    final left = pad;
    final top = pad;
    final right = w - pad;
    final bottom = h - pad;
    final cornerRadius = w * 0.22;
    final segment = w * 0.26;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Top-Left Corner (Blue)
    paint.color = blue;
    final tlPath = Path()
      ..moveTo(left, top + segment)
      ..lineTo(left, top + cornerRadius)
      ..arcToPoint(
        Offset(left + cornerRadius, top),
        radius: Radius.circular(cornerRadius),
      )
      ..lineTo(left + segment, top);
    canvas.drawPath(tlPath, paint);

    // Top-Right Corner (Red)
    paint.color = red;
    final trPath = Path()
      ..moveTo(right - segment, top)
      ..lineTo(right - cornerRadius, top)
      ..arcToPoint(
        Offset(right, top + cornerRadius),
        radius: Radius.circular(cornerRadius),
      )
      ..lineTo(right, top + segment);
    canvas.drawPath(trPath, paint);

    // Bottom-Right Corner (Yellow)
    paint.color = yellow;
    final brPath = Path()
      ..moveTo(right, bottom - segment)
      ..lineTo(right, bottom - cornerRadius)
      ..arcToPoint(
        Offset(right - cornerRadius, bottom),
        radius: Radius.circular(cornerRadius),
      )
      ..lineTo(right - segment, bottom);
    canvas.drawPath(brPath, paint);

    // Bottom-Left Corner (Green)
    paint.color = green;
    final blPath = Path()
      ..moveTo(left + segment, bottom)
      ..lineTo(left + cornerRadius, bottom)
      ..arcToPoint(
        Offset(left, bottom - cornerRadius),
        radius: Radius.circular(cornerRadius),
      )
      ..lineTo(left, bottom - segment);
    canvas.drawPath(blPath, paint);

    // Center Lens Circle (Blue)
    paint.color = blue;
    paint.style = PaintingStyle.stroke;
    canvas.drawCircle(
      Offset(w / 2, h / 2),
      w * 0.15,
      paint,
    );

    // Inner dot (Red sensor)
    paint.style = PaintingStyle.fill;
    paint.color = red;
    canvas.drawCircle(
      Offset(w / 2 + w * 0.04, h / 2 - h * 0.04),
      w * 0.045,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _GoogleLensPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.useGoogleColors != useGoogleColors;
  }
}
