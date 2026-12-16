import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import 'package:worship_chat/common/utils/utils.dart';

/// Platform classification for an external link shared or pasted for gallery import.
enum SocialMediaSource {
  instagram,
  xTwitter,
  reddit,
  pinterest,
  tumblr,
  directMedia,
  web,
  unknown;

  String get displayName {
    switch (this) {
      case SocialMediaSource.instagram:
        return 'Instagram';
      case SocialMediaSource.xTwitter:
        return 'X / Twitter';
      case SocialMediaSource.reddit:
        return 'Reddit';
      case SocialMediaSource.pinterest:
        return 'Pinterest';
      case SocialMediaSource.tumblr:
        return 'Tumblr';
      case SocialMediaSource.directMedia:
        return 'Direct Media';
      case SocialMediaSource.web:
        return 'Web Link';
      case SocialMediaSource.unknown:
        return 'Link';
    }
  }
}

/// A single photo or video extracted from a shared post or web link.
class ExtractedMediaItem {
  final String id;
  final String url;
  final String? thumbnailUrl;
  final bool isVideo;
  final int? width;
  final int? height;
  final String sourceName;
  final Map<String, String> headers;

  const ExtractedMediaItem({
    required this.id,
    required this.url,
    this.thumbnailUrl,
    this.isVideo = false,
    this.width,
    this.height,
    this.sourceName = 'Web',
    this.headers = const {},
  });

  String get displayResolution {
    if (width != null && height != null && width! > 0 && height! > 0) {
      return '${width}x$height';
    }
    return isVideo ? 'VIDEO' : 'PHOTO';
  }

  ExtractedMediaItem copyWith({
    String? id,
    String? url,
    String? thumbnailUrl,
    bool? isVideo,
    int? width,
    int? height,
    String? sourceName,
    Map<String, String>? headers,
  }) {
    return ExtractedMediaItem(
      id: id ?? this.id,
      url: url ?? this.url,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      isVideo: isVideo ?? this.isVideo,
      width: width ?? this.width,
      height: height ?? this.height,
      sourceName: sourceName ?? this.sourceName,
      headers: headers ?? this.headers,
    );
  }
}

/// Extraction outcome returned for any URL shared into Worship Chat or pasted
/// inside a Group Gallery.
class SocialLinkExtractionResult {
  final String sourceUrl;
  final SocialMediaSource source;
  final List<ExtractedMediaItem> items;
  final String? caption;
  final bool requiresLoginOrWebView;
  final String? errorMessage;

  const SocialLinkExtractionResult({
    required this.sourceUrl,
    required this.source,
    this.items = const [],
    this.caption,
    this.requiresLoginOrWebView = false,
    this.errorMessage,
  });

  bool get hasMedia => items.isNotEmpty;
  int get imageCount => items.where((i) => !i.isVideo).length;
  int get videoCount => items.where((i) => i.isVideo).length;
}

/// Result of downloading selected [ExtractedMediaItem] entries into temp files
/// ready for Cloudinary upload.
class DownloadedMediaBatch {
  final List<File> imageFiles;
  final List<File> videoFiles;
  final List<ExtractedMediaItem> failedItems;

  const DownloadedMediaBatch({
    this.imageFiles = const [],
    this.videoFiles = const [],
    this.failedItems = const [],
  });

  int get downloadedCount => imageFiles.length + videoFiles.length;
  bool get hasAnyDownloaded => downloadedCount > 0;
}

/// Extracts high-resolution photos and videos from Instagram, X/Twitter, Reddit,
/// Pinterest, blogs, and direct media links so they can be previewed, uploaded
/// to Cloudinary, and added to a Group Gallery.
class SocialMediaLinkExtractor {
  SocialMediaLinkExtractor({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 30),
                followRedirects: true,
                maxRedirects: 6,
                validateStatus: (status) => status != null && status < 500,
              ),
            );

  final Dio _dio;

  static const String _browserUserAgent =
      'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) '
      'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1';
  static const String _desktopUserAgent =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 14_6) '
      'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36';

  static final RegExp _urlRegex = RegExp(
    r'https?://[^\s<>"\]\)]+',
    caseSensitive: false,
  );

  static const Set<String> _imageExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.gif',
    '.bmp',
    '.heic',
    '.heif',
  };

  static const Set<String> _videoExtensions = {
    '.mp4',
    '.mov',
    '.m4v',
    '.webm',
    '.avi',
    '.mkv',
    '.3gp',
  };

  /// Pulls the first valid HTTP/HTTPS URL out of shared text (even when apps
  /// prepend captions or hashtags before/after the link).
  static String? extractFirstUrlFromText(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final match = _urlRegex.firstMatch(trimmed);
    if (match == null) return null;
    var candidate = match.group(0)!.trim();
    while (candidate.isNotEmpty &&
        RegExp(r'''[.,;!?'"\)\]\}>]+$''').hasMatch(candidate)) {
      candidate = candidate.substring(0, candidate.length - 1);
    }
    final parsed = Uri.tryParse(candidate);
    if (parsed == null || !parsed.hasScheme || parsed.host.trim().isEmpty) {
      return null;
    }
    return candidate;
  }

  /// Identifies the source platform for [rawUrl].
  static SocialMediaSource classifyUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) return SocialMediaSource.unknown;
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();

    if (_hasAnyExtension(path, _imageExtensions) ||
        _hasAnyExtension(path, _videoExtensions)) {
      return SocialMediaSource.directMedia;
    }
    if (host.contains('instagram.com') || host == 'instagr.am' || host.endsWith('.instagr.am')) {
      return SocialMediaSource.instagram;
    }
    if (host == 'x.com' ||
        host.endsWith('.x.com') ||
        host == 'twitter.com' ||
        host.endsWith('.twitter.com') ||
        host.contains('fxtwitter.com') ||
        host.contains('vxtwitter.com') ||
        host == 't.co') {
      return SocialMediaSource.xTwitter;
    }
    if (host.contains('reddit.com') || host == 'redd.it' || host.endsWith('.redd.it')) {
      return SocialMediaSource.reddit;
    }
    if (host.contains('pinterest.') || host == 'pin.it') {
      return SocialMediaSource.pinterest;
    }
    if (host.contains('tumblr.com')) {
      return SocialMediaSource.tumblr;
    }
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      return SocialMediaSource.web;
    }
    return SocialMediaSource.unknown;
  }

  static bool _hasAnyExtension(String path, Set<String> extensions) {
    final lower = path.toLowerCase();
    for (final ext in extensions) {
      if (lower.endsWith(ext)) return true;
    }
    return false;
  }

  /// Upgrades known CDN thumbnails (X `pbs.twimg.com`, Pinterest `i.pinimg.com`)
  /// to original / full resolution while preserving URL integrity.
  static String upgradeMediaUrlQuality(String url) {
    final clean = decodeHtmlEntities(url.trim());
    final uri = Uri.tryParse(clean);
    if (uri == null) return clean;
    final host = uri.host.toLowerCase();

    if (host.contains('pbs.twimg.com') && uri.path.contains('/media/')) {
      final qp = Map<String, String>.from(uri.queryParameters);
      if (qp.containsKey('name') && qp['name'] != 'orig') {
        qp['name'] = 'orig';
        return uri.replace(queryParameters: qp).toString();
      }
      if (!qp.containsKey('name') && !uri.path.contains(':orig')) {
        qp['name'] = 'orig';
        return uri.replace(queryParameters: qp).toString();
      }
    }

    if (host.contains('i.pinimg.com')) {
      final upgradedPath = uri.path.replaceFirst(
        RegExp(r'^/(236x|474x|564x|736x)/'),
        '/originals/',
      );
      if (upgradedPath != uri.path) {
        return uri.replace(path: upgradedPath).toString();
      }
    }

    return clean;
  }

  /// Unescapes HTML entities cleanly (`&amp;`, `&#x2F;`, etc.).
  static String decodeHtmlEntities(String value) {
    return value
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#x27;', "'")
        .replaceAll('&#39;', "'")
        .replaceAll('&#x2F;', '/')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');
  }

  /// Unescapes JSON-encoded URLs (`\/`, `\u0026`, etc.).
  static String unescapeJsonUrl(String raw) {
    return decodeHtmlEntities(
      raw
          .replaceAll(r'\/', '/')
          .replaceAll(r'\u0026', '&')
          .replaceAll(r'\u002F', '/')
          .replaceAll(r'\u003D', '=')
          .replaceAll(r'\u003F', '?'),
    ).trim();
  }

  /// Extracts all media items available for [rawInputUrl] (or raw shared text).
  Future<SocialLinkExtractionResult> extractFromUrl(String rawInputUrl) async {
    final extracted = extractFirstUrlFromText(rawInputUrl) ?? rawInputUrl.trim();
    final uri = Uri.tryParse(extracted);
    if (uri == null || (!uri.isScheme('http') && !uri.isScheme('https'))) {
      return SocialLinkExtractionResult(
        sourceUrl: extracted,
        source: SocialMediaSource.unknown,
        errorMessage: 'Please enter a valid http:// or https:// link.',
      );
    }

    final initialSource = classifyUrl(extracted);
    if (initialSource == SocialMediaSource.directMedia) {
      final isVideo = looksLikeVideoPathOrUrl(extracted);
      return SocialLinkExtractionResult(
        sourceUrl: extracted,
        source: SocialMediaSource.directMedia,
        items: [
          ExtractedMediaItem(
            id: _stableMediaId(extracted),
            url: upgradeMediaUrlQuality(extracted),
            isVideo: isVideo,
            sourceName: 'Direct Media',
          ),
        ],
      );
    }

    try {
      switch (initialSource) {
        case SocialMediaSource.xTwitter:
          return await _extractXTwitter(extracted);
        case SocialMediaSource.instagram:
          return await _extractInstagram(extracted);
        case SocialMediaSource.reddit:
          return await _extractReddit(extracted);
        case SocialMediaSource.pinterest:
        case SocialMediaSource.tumblr:
        case SocialMediaSource.web:
          return await _extractGenericWeb(extracted, initialSource);
        case SocialMediaSource.directMedia:
        case SocialMediaSource.unknown:
          return SocialLinkExtractionResult(
            sourceUrl: extracted,
            source: initialSource,
            errorMessage: 'Unsupported link format.',
          );
      }
    } catch (e) {
      log('SocialMediaLinkExtractor.extractFromUrl error: $e');
      return SocialLinkExtractionResult(
        sourceUrl: extracted,
        source: initialSource,
        requiresLoginOrWebView: initialSource == SocialMediaSource.instagram,
        errorMessage: 'Could not extract media automatically from this link.',
      );
    }
  }

  // ── X / Twitter ───────────────────────────────────────────────────────────

  static ({String? screenName, String statusId})? parseTweetUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    final match = RegExp(
      r'^/(?:([^/]+)/)?status(?:es)?/(\d+)',
      caseSensitive: false,
    ).firstMatch(uri.path);
    if (match == null) return null;
    return (
      screenName: match.group(1),
      statusId: match.group(2)!,
    );
  }

  Future<SocialLinkExtractionResult> _extractXTwitter(String url) async {
    var canonicalUrl = url;
    if (Uri.tryParse(url)?.host.toLowerCase() == 't.co') {
      canonicalUrl = await _resolveRedirectUrl(url);
    }

    final parsedTweet = parseTweetUrl(canonicalUrl);
    if (parsedTweet != null) {
      final userPart = (parsedTweet.screenName == null ||
              parsedTweet.screenName!.isEmpty)
          ? 'i'
          : parsedTweet.screenName!;

      // 1) fxtwitter JSON API (returns full carousel photos & MP4 videos)
      try {
        final apiUrl =
            'https://api.fxtwitter.com/$userPart/status/${parsedTweet.statusId}';
        final res = await _dio.get<dynamic>(
          apiUrl,
          options: Options(
            headers: const {'User-Agent': _desktopUserAgent},
            responseType: ResponseType.json,
          ),
        );
        final parsed = _parseFxTwitterJson(
          _decodeMap(res.data),
          sourceUrl: canonicalUrl,
        );
        if (parsed != null && parsed.hasMedia) {
          return parsed;
        }
      } catch (e) {
        log('fxtwitter extraction fallback: $e');
      }

      // 2) vxtwitter JSON API fallback
      try {
        final apiUrl =
            'https://api.vxtwitter.com/$userPart/status/${parsedTweet.statusId}';
        final res = await _dio.get<dynamic>(
          apiUrl,
          options: Options(
            headers: const {'User-Agent': _desktopUserAgent},
            responseType: ResponseType.json,
          ),
        );
        final parsed = _parseVxTwitterJson(
          _decodeMap(res.data),
          sourceUrl: canonicalUrl,
        );
        if (parsed != null && parsed.hasMedia) {
          return parsed;
        }
      } catch (e) {
        log('vxtwitter extraction fallback: $e');
      }
    }

    // 3) OpenGraph fallback
    final fallback = await _extractGenericWeb(
      canonicalUrl,
      SocialMediaSource.xTwitter,
    );
    if (fallback.hasMedia) return fallback;
    return SocialLinkExtractionResult(
      sourceUrl: canonicalUrl,
      source: SocialMediaSource.xTwitter,
      errorMessage: 'No downloadable photos or videos found in this X / Twitter post.',
    );
  }

  SocialLinkExtractionResult? _parseFxTwitterJson(
    Map<String, dynamic>? root, {
    required String sourceUrl,
  }) {
    if (root == null) return null;
    final tweet = _decodeMap(root['tweet']) ?? root;
    final media = _decodeMap(tweet['media']);
    if (media == null) return null;

    final caption = tweet['text']?.toString().trim();
    final items = <ExtractedMediaItem>[];
    final seenUrls = <String>{};

    void addCandidate(dynamic rawEntry, {bool forceVideo = false}) {
      final entry = _decodeMap(rawEntry);
      if (entry == null) return;
      final type = entry['type']?.toString().toLowerCase() ?? '';
      final isVideo = forceVideo ||
          type == 'video' ||
          type == 'gif' ||
          looksLikeVideoPathOrUrl(entry['url']?.toString());

      var mediaUrl = entry['url']?.toString().trim() ?? '';
      if (mediaUrl.isEmpty && isVideo && entry['variants'] is List) {
        mediaUrl = _pickBestTwitterVariantUrl(entry['variants'] as List);
      }
      if (mediaUrl.isEmpty) return;

      final upgraded = isVideo ? mediaUrl : upgradeMediaUrlQuality(mediaUrl);
      if (!seenUrls.add(upgraded)) return;

      items.add(
        ExtractedMediaItem(
          id: _stableMediaId(upgraded),
          url: upgraded,
          thumbnailUrl: entry['thumbnail_url']?.toString().trim(),
          isVideo: isVideo,
          width: _asInt(entry['width']),
          height: _asInt(entry['height']),
          sourceName: 'X / Twitter',
        ),
      );
    }

    if (media['all'] is List) {
      for (final raw in media['all'] as List) {
        addCandidate(raw);
      }
    }
    if (items.isEmpty && media['photos'] is List) {
      for (final raw in media['photos'] as List) {
        addCandidate(raw);
      }
    }
    if (items.isEmpty && media['videos'] is List) {
      for (final raw in media['videos'] as List) {
        addCandidate(raw, forceVideo: true);
      }
    }

    if (items.isEmpty) return null;
    return SocialLinkExtractionResult(
      sourceUrl: sourceUrl,
      source: SocialMediaSource.xTwitter,
      items: items,
      caption: (caption != null && caption.isNotEmpty) ? caption : null,
    );
  }

  SocialLinkExtractionResult? _parseVxTwitterJson(
    Map<String, dynamic>? root, {
    required String sourceUrl,
  }) {
    if (root == null) return null;
    final caption = root['text']?.toString().trim();
    final items = <ExtractedMediaItem>[];
    final seenUrls = <String>{};

    final extended = root['media_extended'];
    if (extended is List) {
      for (final raw in extended) {
        final entry = _decodeMap(raw);
        if (entry == null) continue;
        final type = entry['type']?.toString().toLowerCase() ?? '';
        final rawUrl = entry['url']?.toString().trim() ?? '';
        if (rawUrl.isEmpty) continue;
        final isVideo = type == 'video' ||
            type == 'gif' ||
            looksLikeVideoPathOrUrl(rawUrl);
        final upgraded = isVideo ? rawUrl : upgradeMediaUrlQuality(rawUrl);
        if (!seenUrls.add(upgraded)) continue;
        final size = _decodeMap(entry['size']);
        items.add(
          ExtractedMediaItem(
            id: _stableMediaId(upgraded),
            url: upgraded,
            thumbnailUrl: entry['thumbnail_url']?.toString().trim(),
            isVideo: isVideo,
            width: _asInt(size?['width']),
            height: _asInt(size?['height']),
            sourceName: 'X / Twitter',
          ),
        );
      }
    }

    if (items.isEmpty && root['mediaURLs'] is List) {
      for (final raw in root['mediaURLs'] as List) {
        final rawUrl = raw?.toString().trim() ?? '';
        if (rawUrl.isEmpty) continue;
        final isVideo = looksLikeVideoPathOrUrl(rawUrl);
        final upgraded = isVideo ? rawUrl : upgradeMediaUrlQuality(rawUrl);
        if (!seenUrls.add(upgraded)) continue;
        items.add(
          ExtractedMediaItem(
            id: _stableMediaId(upgraded),
            url: upgraded,
            isVideo: isVideo,
            sourceName: 'X / Twitter',
          ),
        );
      }
    }

    if (items.isEmpty) return null;
    return SocialLinkExtractionResult(
      sourceUrl: sourceUrl,
      source: SocialMediaSource.xTwitter,
      items: items,
      caption: (caption != null && caption.isNotEmpty) ? caption : null,
    );
  }

  String _pickBestTwitterVariantUrl(List variants) {
    String bestUrl = '';
    int bestBitrate = -1;
    for (final v in variants) {
      final m = _decodeMap(v);
      if (m == null) continue;
      final contentType = m['content_type']?.toString().toLowerCase() ?? '';
      final url = m['url']?.toString().trim() ?? '';
      if (url.isEmpty || (!contentType.contains('mp4') && !url.contains('.mp4'))) {
        continue;
      }
      final bitrate = _asInt(m['bitrate']) ?? 0;
      if (bitrate >= bestBitrate) {
        bestBitrate = bitrate;
        bestUrl = url;
      }
    }
    return bestUrl;
  }

  // ── Instagram ─────────────────────────────────────────────────────────────

  static ({String kind, String shortcode})? parseInstagramPostUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    final match = RegExp(
      r'^/(?:[^/]+/)?(p|reel|reels|tv)/([A-Za-z0-9_-]+)',
      caseSensitive: false,
    ).firstMatch(uri.path);
    if (match == null) return null;
    var kind = match.group(1)!.toLowerCase();
    if (kind == 'reels') kind = 'reel';
    return (kind: kind, shortcode: match.group(2)!);
  }

  Future<SocialLinkExtractionResult> _extractInstagram(String url) async {
    var canonicalUrl = url;
    final uri = Uri.tryParse(url);
    final isShortShare = uri != null &&
        (uri.host.toLowerCase().contains('instagr.am') ||
            uri.path.toLowerCase().contains('/share/'));
    if (isShortShare) {
      canonicalUrl = await _resolveRedirectUrl(url);
    }

    final parsedPost = parseInstagramPostUrl(canonicalUrl);
    final normalizedPostUrl = parsedPost != null
        ? 'https://www.instagram.com/${parsedPost.kind}/${parsedPost.shortcode}/'
        : canonicalUrl;

    var sawLoginGate = false;

    // Strategy 1: Instagram embed HTML/JSON (/embed/captioned/ then /embed/)
    if (parsedPost != null) {
      for (final suffix in const ['embed/captioned/', 'embed/']) {
        final embedUrl =
            'https://www.instagram.com/${parsedPost.kind}/${parsedPost.shortcode}/$suffix';
        try {
          final response = await _dio.get<String>(
            embedUrl,
            options: Options(
              headers: const {
                'User-Agent': _desktopUserAgent,
                'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
                'Accept-Language': 'en-US,en;q=0.9',
              },
              responseType: ResponseType.plain,
            ),
          );
          final html = response.data ?? '';
          final finalUri = response.realUri.toString().toLowerCase();
          if (finalUri.contains('accounts/login') ||
              _looksLikeInstagramLoginGate(html)) {
            sawLoginGate = true;
          }
          if (html.isNotEmpty) {
            final result = parseInstagramHtml(
              html,
              sourceUrl: normalizedPostUrl,
            );
            if (result.hasMedia) {
              return result;
            }
            if (result.requiresLoginOrWebView) {
              sawLoginGate = true;
            }
          }
        } catch (e) {
          log('Instagram embed ($suffix) fetch failed: $e');
        }
      }
    }

    // Strategy 2: Canonical post HTML + ?__a=1&__d=dis JSON if exposed
    for (final candidateUrl in [
      normalizedPostUrl,
      if (parsedPost != null) '$normalizedPostUrl?__a=1&__d=dis',
    ]) {
      try {
        final response = await _dio.get<String>(
          candidateUrl,
          options: Options(
            headers: const {
              'User-Agent': _desktopUserAgent,
              'Accept': 'text/html,application/json,*/*;q=0.8',
              'Accept-Language': 'en-US,en;q=0.9',
            },
            responseType: ResponseType.plain,
          ),
        );
        final body = response.data ?? '';
        final finalUri = response.realUri.toString().toLowerCase();
        if (finalUri.contains('accounts/login') ||
            _looksLikeInstagramLoginGate(body)) {
          sawLoginGate = true;
        }
        if (body.trimLeft().startsWith('{')) {
          final parsedJson = _decodeMap(body);
          final items = _extractInstagramItemsFromJsonMap(parsedJson);
          if (items.isNotEmpty) {
            return SocialLinkExtractionResult(
              sourceUrl: normalizedPostUrl,
              source: SocialMediaSource.instagram,
              items: items,
              caption: _extractCaptionFromInstagramJson(parsedJson),
            );
          }
        } else if (body.isNotEmpty) {
          final result = parseInstagramHtml(
            body,
            sourceUrl: normalizedPostUrl,
          );
          if (result.hasMedia) {
            return result;
          }
          if (result.requiresLoginOrWebView) {
            sawLoginGate = true;
          }
        }
      } catch (e) {
        log('Instagram page fetch failed ($candidateUrl): $e');
      }
    }

    return SocialLinkExtractionResult(
      sourceUrl: normalizedPostUrl,
      source: SocialMediaSource.instagram,
      requiresLoginOrWebView: true,
      errorMessage: sawLoginGate
          ? 'Instagram asked for login to load full slides. Open in Built-in Instagram Viewer to capture all photos & videos.'
          : 'Could not extract media automatically from Instagram. Open in Built-in Instagram Viewer to capture loaded slides.',
    );
  }

  /// Parses Instagram embed or post HTML (JSON blobs, `<video>`, `EmbeddedMediaImage`,
  /// `og:video`, and `og:image` metadata) into deduplicated high-res [ExtractedMediaItem]s.
  static SocialLinkExtractionResult parseInstagramHtml(
    String html, {
    required String sourceUrl,
  }) {
    final items = <ExtractedMediaItem>[];
    final dedupKeys = <String>{};
    String? caption;

    void addItem(ExtractedMediaItem candidate) {
      final cleanUrl = decodeHtmlEntities(candidate.url.trim());
      if (!_isValidExternalMediaUrl(cleanUrl)) return;
      if (_isInstagramUiAssetUrl(cleanUrl)) return;
      final key = _instagramMediaDedupKey(cleanUrl);
      if (dedupKeys.contains(key)) return;
      dedupKeys.add(key);
      items.add(
        candidate.copyWith(
          id: _stableMediaId(cleanUrl),
          url: cleanUrl,
          sourceName: 'Instagram',
          headers: candidate.headers.isNotEmpty
              ? candidate.headers
              : const {'Referer': 'https://www.instagram.com/'},
        ),
      );
    }

    // 1. Parse embedded JSON blocks (handles full multi-photo carousels & reels)
    for (final key in const [
      'xdt_shortcode_media',
      'shortcode_media',
      'edge_sidecar_to_children',
    ]) {
      for (final jsonObj in _extractJsonObjectsForKey(html, key)) {
        caption ??= _extractCaptionFromInstagramJson(jsonObj);
        for (final item in _extractInstagramItemsFromJsonMap(jsonObj)) {
          addItem(item);
        }
      }
    }

    // 2. Parse <script type="application/json"> payloads containing display_url / carousel_media
    final scriptJsonRegex = RegExp(
      r'''<script[^>]*type=["']application/json["'][^>]*>([\s\S]*?)</script>''',
      caseSensitive: false,
    );
    for (final match in scriptJsonRegex.allMatches(html)) {
      final rawJson = match.group(1)?.trim() ?? '';
      if (rawJson.isEmpty ||
          (!rawJson.contains('display_url') &&
              !rawJson.contains('video_url') &&
              !rawJson.contains('image_versions2'))) {
        continue;
      }
      final map = _decodeMap(rawJson);
      if (map != null) {
        caption ??= _extractCaptionFromInstagramJson(map);
        for (final item in _extractInstagramItemsFromJsonMap(map)) {
          addItem(item);
        }
      }
    }

    // 3. Parse escaped or inline `video_url` / `display_url` pairs if JSON parsing missed them
    if (items.isEmpty) {
      final videoUrlMatches = RegExp(
        r'''"video_url"\s*:\s*"(https?:[^"]+)"''',
        caseSensitive: false,
      ).allMatches(html);
      for (final m in videoUrlMatches) {
        addItem(
          ExtractedMediaItem(
            id: '',
            url: unescapeJsonUrl(m.group(1)!),
            isVideo: true,
            sourceName: 'Instagram',
          ),
        );
      }

      final displayUrlMatches = RegExp(
        r'''"display_url"\s*:\s*"(https?:[^"]+)"''',
        caseSensitive: false,
      ).allMatches(html);
      for (final m in displayUrlMatches) {
        addItem(
          ExtractedMediaItem(
            id: '',
            url: unescapeJsonUrl(m.group(1)!),
            isVideo: false,
            sourceName: 'Instagram',
          ),
        );
      }
    }

    // 4. HTML <video> & <img class="EmbeddedMediaImage"> inside embed HTML
    final videoTagSrcRegex = RegExp(
      r'''<(?:video|source)[^>]+src=["'](https?://[^"']+)["']''',
      caseSensitive: false,
    );
    for (final m in videoTagSrcRegex.allMatches(html)) {
      addItem(
        ExtractedMediaItem(
          id: '',
          url: m.group(1)!,
          isVideo: true,
          sourceName: 'Instagram',
        ),
      );
    }

    final embedImgRegex = RegExp(
      r'''<img[^>]*class=["'][^"']*EmbeddedMediaImage[^"']*["'][^>]*>''',
      caseSensitive: false,
    );
    for (final m in embedImgRegex.allMatches(html)) {
      final tag = m.group(0)!;
      final bestUrl = _pickBestUrlFromImgTag(tag);
      if (bestUrl != null) {
        addItem(
          ExtractedMediaItem(
            id: '',
            url: bestUrl,
            isVideo: false,
            sourceName: 'Instagram',
          ),
        );
      }
    }

    // 5. OpenGraph tags as clean single-item fallback
    final ogTags = _parseMetaTags(html);
    caption ??= ogTags['og:description'] ?? ogTags['twitter:description'];
    for (final key in const ['og:video:secure_url', 'og:video']) {
      final v = ogTags[key];
      if (v != null && v.isNotEmpty) {
        addItem(
          ExtractedMediaItem(
            id: '',
            url: v,
            thumbnailUrl: ogTags['og:image:secure_url'] ?? ogTags['og:image'],
            isVideo: true,
            sourceName: 'Instagram',
          ),
        );
      }
    }
    for (final key in const [
      'og:image:secure_url',
      'og:image',
      'twitter:image:src',
      'twitter:image',
    ]) {
      final u = ogTags[key];
      if (u != null && u.isNotEmpty) {
        addItem(
          ExtractedMediaItem(
            id: '',
            url: u,
            isVideo: false,
            sourceName: 'Instagram',
          ),
        );
      }
    }

    final loginWall = items.isEmpty && _looksLikeInstagramLoginGate(html);
    return SocialLinkExtractionResult(
      sourceUrl: sourceUrl,
      source: SocialMediaSource.instagram,
      items: items,
      caption: _cleanCaptionText(caption),
      requiresLoginOrWebView: loginWall,
    );
  }

  static List<ExtractedMediaItem> _extractInstagramItemsFromJsonMap(
    dynamic node,
  ) {
    final results = <ExtractedMediaItem>[];
    final seen = <String>{};

    void addUrl(
      String rawUrl, {
      required bool isVideo,
      String? thumb,
      int? width,
      int? height,
    }) {
      final clean = unescapeJsonUrl(rawUrl);
      if (!_isValidExternalMediaUrl(clean) || _isInstagramUiAssetUrl(clean)) {
        return;
      }
      final key = _instagramMediaDedupKey(clean);
      if (!seen.add(key)) return;
      results.add(
        ExtractedMediaItem(
          id: _stableMediaId(clean),
          url: clean,
          thumbnailUrl: thumb != null ? unescapeJsonUrl(thumb) : null,
          isVideo: isVideo,
          width: width,
          height: height,
          sourceName: 'Instagram',
          headers: const {'Referer': 'https://www.instagram.com/'},
        ),
      );
    }

    void visitMediaNode(Map<String, dynamic> map) {
      // Sidecar carousel children
      final sidecar = _decodeMap(map['edge_sidecar_to_children']);
      if (sidecar != null && sidecar['edges'] is List) {
        for (final edge in sidecar['edges'] as List) {
          final edgeMap = _decodeMap(edge);
          final child = _decodeMap(edgeMap?['node']) ?? edgeMap;
          if (child != null) visitMediaNode(child);
        }
        return;
      }

      if (map['carousel_media'] is List) {
        for (final item in map['carousel_media'] as List) {
          final child = _decodeMap(item);
          if (child != null) visitMediaNode(child);
        }
        return;
      }

      // Single video node
      final videoVersions = map['video_versions'];
      final videoUrl = map['video_url']?.toString();
      if (videoUrl != null && videoUrl.isNotEmpty) {
        addUrl(
          videoUrl,
          isVideo: true,
          thumb: _bestInstagramImageUrlFromMap(map),
          width: _asInt(_decodeMap(map['dimensions'])?['width']),
          height: _asInt(_decodeMap(map['dimensions'])?['height']),
        );
        return;
      }
      if (videoVersions is List && videoVersions.isNotEmpty) {
        final first = _decodeMap(videoVersions.first);
        final vUrl = first?['url']?.toString();
        if (vUrl != null && vUrl.isNotEmpty) {
          addUrl(
            vUrl,
            isVideo: true,
            thumb: _bestInstagramImageUrlFromMap(map),
            width: _asInt(first?['width']),
            height: _asInt(first?['height']),
          );
          return;
        }
      }

      // Single image node
      final bestImage = _bestInstagramImageUrlFromMap(map);
      if (bestImage != null && bestImage.isNotEmpty) {
        final dims = _decodeMap(map['dimensions']);
        addUrl(
          bestImage,
          isVideo: false,
          width: _asInt(dims?['width']) ?? _asInt(map['original_width']),
          height: _asInt(dims?['height']) ?? _asInt(map['original_height']),
        );
      }
    }

    void walk(dynamic current) {
      if (current is List) {
        for (final child in current) {
          walk(child);
        }
        return;
      }
      if (current is! Map) return;
      final map = Map<String, dynamic>.from(current);

      if (map.containsKey('edge_sidecar_to_children') ||
          map.containsKey('carousel_media') ||
          map.containsKey('display_url') ||
          map.containsKey('display_resources') ||
          map.containsKey('video_url') ||
          map.containsKey('image_versions2') ||
          map.containsKey('video_versions')) {
        visitMediaNode(map);
      }
      for (final value in map.values) {
        if (value is Map || value is List) {
          walk(value);
        }
      }
    }

    walk(node);
    return results;
  }

  static String? _bestInstagramImageUrlFromMap(Map<String, dynamic> map) {
    if (map['display_resources'] is List) {
      final list = map['display_resources'] as List;
      String? bestUrl;
      int bestWidth = -1;
      for (final r in list) {
        final rm = _decodeMap(r);
        final src = rm?['src']?.toString().trim();
        final w = _asInt(rm?['config_width']) ?? 0;
        if (src != null && src.isNotEmpty && w >= bestWidth) {
          bestWidth = w;
          bestUrl = src;
        }
      }
      if (bestUrl != null) return bestUrl;
    }

    final displayUrl = map['display_url']?.toString().trim();
    if (displayUrl != null && displayUrl.isNotEmpty) return displayUrl;

    final candidates = _decodeMap(map['image_versions2'])?['candidates'];
    if (candidates is List && candidates.isNotEmpty) {
      String? bestUrl;
      int bestWidth = -1;
      for (final c in candidates) {
        final cm = _decodeMap(c);
        final u = cm?['url']?.toString().trim();
        final w = _asInt(cm?['width']) ?? 0;
        if (u != null && u.isNotEmpty && w >= bestWidth) {
          bestWidth = w;
          bestUrl = u;
        }
      }
      if (bestUrl != null) return bestUrl;
    }

    return null;
  }

  static String? _extractCaptionFromInstagramJson(dynamic node) {
    String? found;
    void walk(dynamic current) {
      if (found != null) return;
      if (current is List) {
        for (final item in current) {
          walk(item);
        }
        return;
      }
      if (current is! Map) return;
      final edgeCaption = _decodeMap(current['edge_media_to_caption']);
      if (edgeCaption != null && edgeCaption['edges'] is List) {
        for (final edge in edgeCaption['edges'] as List) {
          final text = _decodeMap(_decodeMap(edge)?['node'])?['text']?.toString();
          if (text != null && text.trim().isNotEmpty) {
            found = text.trim();
            return;
          }
        }
      }
      final captionMap = _decodeMap(current['caption']);
      if (captionMap != null && captionMap['text'] is String) {
        final text = (captionMap['text'] as String).trim();
        if (text.isNotEmpty) {
          found = text;
          return;
        }
      }
      for (final value in current.values) {
        if (value is Map || value is List) {
          walk(value);
        }
      }
    }

    walk(node);
    return _cleanCaptionText(found);
  }

  static bool _looksLikeInstagramLoginGate(String html) {
    final lower = html.toLowerCase();
    return lower.contains('accounts/login') ||
        lower.contains('log in to instagram') ||
        lower.contains('login • instagram') ||
        lower.contains('sign up to see photos and videos');
  }

  static bool _isInstagramUiAssetUrl(String url) {
    final lower = url.toLowerCase();
    if (lower.contains('static.cdninstagram.com') ||
        lower.contains('/rsrc.php') ||
        lower.contains('instagram.com/static/') ||
        lower.contains('profile_pic') ||
        lower.contains('s150x150') ||
        lower.contains('p150x150')) {
      return true;
    }
    return false;
  }

  static String _instagramMediaDedupKey(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return url;
    final igKey = uri.queryParameters['ig_cache_key'];
    if (igKey != null && igKey.isNotEmpty) return igKey;
    return '${uri.host}${uri.path}';
  }

  // ── Reddit ────────────────────────────────────────────────────────────────

  Future<SocialLinkExtractionResult> _extractReddit(String url) async {
    var canonical = url;
    final lower = url.toLowerCase();
    if (lower.contains('redd.it') || lower.contains('/s/')) {
      canonical = await _resolveRedirectUrl(url);
    }

    final uri = Uri.tryParse(canonical);
    if (uri != null && uri.host.toLowerCase().contains('reddit.com')) {
      final cleanPath = uri.path.endsWith('/')
          ? uri.path.substring(0, uri.path.length - 1)
          : uri.path;
      final jsonUrl = uri
          .replace(path: '$cleanPath.json', queryParameters: const {'raw_json': '1'})
          .toString();

      try {
        final res = await _dio.get<dynamic>(
          jsonUrl,
          options: Options(
            headers: const {'User-Agent': _desktopUserAgent},
            responseType: ResponseType.json,
          ),
        );
        final parsed = parseRedditJson(res.data, sourceUrl: canonical);
        if (parsed.hasMedia) return parsed;
      } catch (e) {
        log('Reddit JSON extraction failed: $e');
      }
    }

    return _extractGenericWeb(canonical, SocialMediaSource.reddit);
  }

  /// Parses Reddit post `.json` array payloads including multi-image galleries.
  static SocialLinkExtractionResult parseRedditJson(
    dynamic payload, {
    required String sourceUrl,
  }) {
    final items = <ExtractedMediaItem>[];
    final seen = <String>{};
    String? caption;

    void addUrl(String rawUrl, {bool isVideo = false, String? thumb, int? w, int? h}) {
      final clean = decodeHtmlEntities(rawUrl.trim());
      if (!_isValidExternalMediaUrl(clean) || !seen.add(clean)) return;
      items.add(
        ExtractedMediaItem(
          id: _stableMediaId(clean),
          url: clean,
          thumbnailUrl: thumb != null ? decodeHtmlEntities(thumb) : null,
          isVideo: isVideo,
          width: w,
          height: h,
          sourceName: 'Reddit',
        ),
      );
    }

    Map<String, dynamic>? postData;
    if (payload is List && payload.isNotEmpty) {
      final listing = _decodeMap(payload.first);
      final children = _decodeMap(listing?['data'])?['children'];
      if (children is List && children.isNotEmpty) {
        postData = _decodeMap(_decodeMap(children.first)?['data']);
      }
    } else if (payload is Map) {
      postData = Map<String, dynamic>.from(payload);
    }

    if (postData != null) {
      caption = postData['title']?.toString().trim();

      // Multi-photo gallery_data + media_metadata
      final galleryItems = _decodeMap(postData['gallery_data'])?['items'];
      final mediaMeta = _decodeMap(postData['media_metadata']);
      if (galleryItems is List && mediaMeta != null) {
        for (final g in galleryItems) {
          final gm = _decodeMap(g);
          final mediaId = gm?['media_id']?.toString();
          if (mediaId == null) continue;
          final meta = _decodeMap(mediaMeta[mediaId]);
          final s = _decodeMap(meta?['s']);
          final mp4 = s?['mp4']?.toString();
          final img = s?['u']?.toString() ?? s?['gif']?.toString();
          if (mp4 != null && mp4.isNotEmpty) {
            addUrl(
              mp4,
              isVideo: true,
              thumb: img,
              w: _asInt(s?['x']),
              h: _asInt(s?['y']),
            );
          } else if (img != null && img.isNotEmpty) {
            addUrl(
              img,
              isVideo: false,
              w: _asInt(s?['x']),
              h: _asInt(s?['y']),
            );
          }
        }
      }

      // Reddit video
      if (items.isEmpty) {
        final secureMedia = _decodeMap(postData['secure_media']) ??
            _decodeMap(postData['media']);
        final redditVideo = _decodeMap(secureMedia?['reddit_video']);
        final fallbackVideo = redditVideo?['fallback_url']?.toString();
        if (fallbackVideo != null && fallbackVideo.isNotEmpty) {
          addUrl(
            fallbackVideo,
            isVideo: true,
            thumb: postData['thumbnail']?.toString(),
            w: _asInt(redditVideo?['width']),
            h: _asInt(redditVideo?['height']),
          );
        }
      }

      // Direct image link
      if (items.isEmpty) {
        final direct = postData['url_overridden_by_dest']?.toString() ??
            postData['url']?.toString() ??
            '';
        if (_hasAnyExtension(direct, _imageExtensions)) {
          addUrl(direct, isVideo: false);
        } else if (_hasAnyExtension(direct, _videoExtensions)) {
          addUrl(direct, isVideo: true);
        }
      }

      // Preview high-res image
      if (items.isEmpty) {
        final previewImages = _decodeMap(postData['preview'])?['images'];
        if (previewImages is List) {
          for (final img in previewImages) {
            final source = _decodeMap(_decodeMap(img)?['source']);
            final u = source?['url']?.toString();
            if (u != null && u.isNotEmpty) {
              addUrl(
                u,
                isVideo: false,
                w: _asInt(source?['width']),
                h: _asInt(source?['height']),
              );
            }
          }
        }
      }
    }

    return SocialLinkExtractionResult(
      sourceUrl: sourceUrl,
      source: SocialMediaSource.reddit,
      items: items,
      caption: (caption != null && caption.isNotEmpty) ? caption : null,
    );
  }

  // ── Generic Web / Pinterest / Tumblr ──────────────────────────────────────

  Future<SocialLinkExtractionResult> _extractGenericWeb(
    String url,
    SocialMediaSource source,
  ) async {
    var effectiveUrl = url;
    if (source == SocialMediaSource.pinterest &&
        Uri.tryParse(url)?.host.toLowerCase() == 'pin.it') {
      effectiveUrl = await _resolveRedirectUrl(url);
    }

    final response = await _dio.get<dynamic>(
      effectiveUrl,
      options: Options(
        headers: const {
          'User-Agent': _browserUserAgent,
          'Accept': 'text/html,application/xhtml+xml,image/*,video/*,*/*;q=0.8',
        },
        responseType: ResponseType.bytes,
      ),
    );

    final contentType =
        response.headers.value('content-type')?.toLowerCase() ?? '';
    final finalUrl = response.realUri.toString().isNotEmpty
        ? response.realUri.toString()
        : effectiveUrl;

    if (contentType.startsWith('image/') || contentType.startsWith('video/')) {
      final isVideo = contentType.startsWith('video/');
      return SocialLinkExtractionResult(
        sourceUrl: finalUrl,
        source: SocialMediaSource.directMedia,
        items: [
          ExtractedMediaItem(
            id: _stableMediaId(finalUrl),
            url: upgradeMediaUrlQuality(finalUrl),
            isVideo: isVideo,
            sourceName: 'Direct Media',
          ),
        ],
      );
    }

    final rawBytes = response.data is List<int>
        ? (response.data as List<int>)
        : const <int>[];
    final html = utf8.decode(rawBytes, allowMalformed: true);
    if (html.trim().isEmpty) {
      return SocialLinkExtractionResult(
        sourceUrl: finalUrl,
        source: source,
        errorMessage: 'Page returned empty content.',
      );
    }

    final parsed = parseGenericWebHtml(
      html,
      sourceUrl: finalUrl,
      source: source,
    );
    if (parsed.hasMedia) return parsed;
    return SocialLinkExtractionResult(
      sourceUrl: finalUrl,
      source: source,
      errorMessage: 'No images or videos found on this link.',
    );
  }

  /// Extracts images & videos from HTML meta tags (`og:video`, `og:image`,
  /// `twitter:image`), Pinterest/JSON-LD blocks, and `<img>` elements.
  static SocialLinkExtractionResult parseGenericWebHtml(
    String html, {
    required String sourceUrl,
    SocialMediaSource source = SocialMediaSource.web,
  }) {
    final items = <ExtractedMediaItem>[];
    final seen = <String>{};
    final meta = _parseMetaTags(html);

    void addUrl(
      String rawUrl, {
      required bool isVideo,
      String? thumb,
    }) {
      var clean = decodeHtmlEntities(rawUrl.trim());
      if (clean.startsWith('//')) {
        clean = 'https:$clean';
      } else if (clean.startsWith('/')) {
        final base = Uri.tryParse(sourceUrl);
        if (base != null) clean = base.resolve(clean).toString();
      }
      if (!_isValidExternalMediaUrl(clean)) return;
      final upgraded = isVideo ? clean : upgradeMediaUrlQuality(clean);
      if (!seen.add(upgraded)) return;
      items.add(
        ExtractedMediaItem(
          id: _stableMediaId(upgraded),
          url: upgraded,
          thumbnailUrl: thumb,
          isVideo: isVideo,
          sourceName: source.displayName,
        ),
      );
    }

    for (final key in const ['og:video:secure_url', 'og:video', 'twitter:player:stream']) {
      final val = meta[key];
      if (val != null && val.isNotEmpty) {
        addUrl(
          val,
          isVideo: true,
          thumb: meta['og:image:secure_url'] ?? meta['og:image'],
        );
      }
    }

    for (final key in const [
      'og:image:secure_url',
      'og:image',
      'twitter:image:src',
      'twitter:image',
    ]) {
      final val = meta[key];
      if (val != null && val.isNotEmpty) {
        addUrl(val, isVideo: false);
      }
    }

    // Pinterest full-size image hints if present
    if (source == SocialMediaSource.pinterest) {
      final pinMatches = RegExp(
        r'https://i\.pinimg\.com/(?:originals|736x|564x)/[A-Za-z0-9/._-]+\.(?:jpg|jpeg|png|webp|gif)',
        caseSensitive: false,
      ).allMatches(html);
      for (final m in pinMatches) {
        addUrl(m.group(0)!, isVideo: false);
        if (items.length >= 12) break;
      }
    }

    // Fallback: inspect explicit JSON-LD contentUrl / image arrays
    final ldJsonRegex = RegExp(
      r'''<script[^>]*type=["']application/ld\+json["'][^>]*>([\s\S]*?)</script>''',
      caseSensitive: false,
    );
    for (final m in ldJsonRegex.allMatches(html)) {
      final decoded = _decodeMap(m.group(1) ?? '');
      if (decoded == null) continue;
      final contentUrl = decoded['contentUrl']?.toString();
      if (contentUrl != null && contentUrl.isNotEmpty) {
        addUrl(contentUrl, isVideo: looksLikeVideoPathOrUrl(contentUrl));
      }
      final img = decoded['image'];
      if (img is String) {
        addUrl(img, isVideo: false);
      } else if (img is List) {
        for (final entry in img) {
          if (entry is String) addUrl(entry, isVideo: false);
        }
      } else if (img is Map && img['url'] is String) {
        addUrl(img['url'] as String, isVideo: false);
      }
    }

    final caption = _cleanCaptionText(
      meta['og:title'] ?? meta['twitter:title'] ?? meta['description'],
    );
    return SocialLinkExtractionResult(
      sourceUrl: sourceUrl,
      source: source,
      items: items,
      caption: caption,
    );
  }

  // ── Media Downloader (before Cloudinary upload) ───────────────────────────

  /// Downloads [items] into temporary files on disk so they can be uploaded to
  /// Cloudinary via `GroupGalleryRepository.uploadImages` / `uploadVideos`.
  Future<DownloadedMediaBatch> downloadExtractedMedia(
    List<ExtractedMediaItem> items, {
    Directory? tempDir,
    void Function(int completed, int total)? onProgress,
  }) async {
    if (items.isEmpty) {
      return const DownloadedMediaBatch();
    }

    final targetDir = tempDir ??
        Directory(
          p.join(
            Directory.systemTemp.path,
            'worship_chat_social_imports',
            const Uuid().v4(),
          ),
        );
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }

    final imageFiles = <File>[];
    final videoFiles = <File>[];
    final failedItems = <ExtractedMediaItem>[];

    for (int i = 0; i < items.length; i++) {
      final item = items[i];
      try {
        final mergedHeaders = <String, String>{
          'User-Agent': _browserUserAgent,
          if (item.sourceName == 'Instagram') 'Referer': 'https://www.instagram.com/',
          ...item.headers,
        };
        final response = await _dio.get<List<int>>(
          item.url,
          options: Options(
            headers: mergedHeaders,
            responseType: ResponseType.bytes,
          ),
        );
        final bytes = response.data ?? const <int>[];
        if (response.statusCode != 200 || bytes.isEmpty) {
          failedItems.add(item);
        } else {
          final contentType =
              response.headers.value('content-type')?.toLowerCase() ?? '';
          if (contentType.contains('text/html') ||
              contentType.contains('application/json')) {
            failedItems.add(item);
          } else {
            final isVideo = item.isVideo || contentType.startsWith('video/');
            final ext = _resolveExtension(
              url: item.url,
              contentType: contentType,
              isVideo: isVideo,
            );
            final file = File(
              p.join(targetDir.path, 'social_${i + 1}_${const Uuid().v4()}$ext'),
            );
            await file.writeAsBytes(bytes, flush: true);
            if (isVideo) {
              videoFiles.add(file);
            } else {
              imageFiles.add(file);
            }
          }
        }
      } catch (e) {
        log('SocialMediaLinkExtractor.downloadExtractedMedia error: $e');
        failedItems.add(item);
      }
      onProgress?.call(i + 1, items.length);
    }

    return DownloadedMediaBatch(
      imageFiles: imageFiles,
      videoFiles: videoFiles,
      failedItems: failedItems,
    );
  }

  // ── Internal Parsing Utilities ────────────────────────────────────────────

  Future<String> _resolveRedirectUrl(String url) async {
    try {
      final res = await _dio.head<dynamic>(
        url,
        options: Options(
          headers: const {'User-Agent': _browserUserAgent},
        ),
      );
      final resolved = res.realUri.toString();
      if (resolved.isNotEmpty) return resolved;
    } catch (_) {
      try {
        final res = await _dio.get<dynamic>(
          url,
          options: Options(
            headers: const {'User-Agent': _browserUserAgent},
            responseType: ResponseType.stream,
          ),
        );
        final resolved = res.realUri.toString();
        if (resolved.isNotEmpty) return resolved;
      } catch (_) {}
    }
    return url;
  }

  static String _resolveExtension({
    required String url,
    required String contentType,
    required bool isVideo,
  }) {
    if (contentType.contains('png')) return '.png';
    if (contentType.contains('webp')) return '.webp';
    if (contentType.contains('gif')) return '.gif';
    if (contentType.contains('jpeg') || contentType.contains('jpg')) return '.jpg';
    if (contentType.contains('quicktime')) return '.mov';
    if (contentType.contains('webm')) return '.webm';
    if (contentType.contains('mp4')) return '.mp4';

    final uriPath = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    for (final ext in [..._imageExtensions, ..._videoExtensions]) {
      if (uriPath.endsWith(ext)) return ext;
    }
    return isVideo ? '.mp4' : '.jpg';
  }

  static Map<String, String> _parseMetaTags(String html) {
    final map = <String, String>{};
    final metaRegex = RegExp(
      r'<meta\b[^>]*>',
      caseSensitive: false,
    );
    final attrRegex = RegExp(
      r'''([a-zA-Z0-9_:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''',
    );

    for (final m in metaRegex.allMatches(html)) {
      final tag = m.group(0)!;
      String? key;
      String? content;
      for (final attr in attrRegex.allMatches(tag)) {
        final name = attr.group(1)!.toLowerCase();
        final value = decodeHtmlEntities(attr.group(2) ?? attr.group(3) ?? '');
        if ((name == 'property' || name == 'name') && key == null) {
          key = value.toLowerCase().trim();
        } else if (name == 'content') {
          content = value.trim();
        }
      }
      if (key != null &&
          key.isNotEmpty &&
          content != null &&
          content.isNotEmpty &&
          !map.containsKey(key)) {
        map[key] = content;
      }
    }
    return map;
  }

  static String? _pickBestUrlFromImgTag(String imgTag) {
    final srcsetMatch = RegExp(
      r'''srcset\s*=\s*["']([^"']+)["']''',
      caseSensitive: false,
    ).firstMatch(imgTag);
    if (srcsetMatch != null) {
      final entries = srcsetMatch.group(1)!.split(',');
      String? bestUrl;
      int bestWidth = -1;
      for (final raw in entries) {
        final parts = raw.trim().split(RegExp(r'\s+'));
        if (parts.isEmpty) continue;
        final candidate = decodeHtmlEntities(parts.first);
        int w = 0;
        if (parts.length > 1) {
          final wMatch = RegExp(r'^(\d+)w$').firstMatch(parts[1]);
          if (wMatch != null) w = int.tryParse(wMatch.group(1)!) ?? 0;
        }
        if (w >= bestWidth && candidate.startsWith('http')) {
          bestWidth = w;
          bestUrl = candidate;
        }
      }
      if (bestUrl != null) return bestUrl;
    }

    final srcMatch = RegExp(
      r'''src\s*=\s*["'](https?://[^"']+)["']''',
      caseSensitive: false,
    ).firstMatch(imgTag);
    return srcMatch != null ? decodeHtmlEntities(srcMatch.group(1)!) : null;
  }

  static List<Map<String, dynamic>> _extractJsonObjectsForKey(
    String source,
    String key,
  ) {
    final results = <Map<String, dynamic>>[];
    final keyPattern = RegExp('''["']${RegExp.escape(key)}["']\\s*:\\s*\\{''');
    for (final match in keyPattern.allMatches(source)) {
      final startBrace = match.end - 1;
      final rawObj = _extractBalancedJsonObject(source, startBrace);
      if (rawObj == null) continue;
      final decoded = _decodeMap(rawObj);
      if (decoded != null) {
        results.add(decoded);
      }
    }
    return results;
  }

  static String? _extractBalancedJsonObject(String source, int openBraceIndex) {
    if (openBraceIndex < 0 ||
        openBraceIndex >= source.length ||
        source[openBraceIndex] != '{') {
      return null;
    }
    int depth = 0;
    bool inString = false;
    bool escaped = false;
    final maxEnd = (openBraceIndex + 250000).clamp(0, source.length);

    for (int i = openBraceIndex; i < maxEnd; i++) {
      final ch = source[i];
      if (escaped) {
        escaped = false;
        continue;
      }
      if (ch == r'\') {
        if (inString) escaped = true;
        continue;
      }
      if (ch == '"') {
        inString = !inString;
        continue;
      }
      if (inString) continue;
      if (ch == '{') {
        depth++;
      } else if (ch == '}') {
        depth--;
        if (depth == 0) {
          return source.substring(openBraceIndex, i + 1);
        }
      }
    }
    return null;
  }

  static Map<String, dynamic>? _decodeMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return null;
  }

  static int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static bool _isValidExternalMediaUrl(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        (uri.isScheme('http') || uri.isScheme('https')) &&
        uri.host.trim().isNotEmpty;
  }

  static String? _cleanCaptionText(String? raw) {
    if (raw == null) return null;
    final clean = decodeHtmlEntities(raw).replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return null;
    return clean.length > 240 ? '${clean.substring(0, 237)}...' : clean;
  }

  static String _stableMediaId(String url) {
    return url.hashCode.toUnsigned(32).toRadixString(16);
  }
}
