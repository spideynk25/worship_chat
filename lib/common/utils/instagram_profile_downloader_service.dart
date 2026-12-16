import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/social_media_link_extractor.dart';

/// Public profile summary returned for an Instagram account.
class InstagramProfileSummary {
  final String username;
  final String fullName;
  final String biography;
  final String profilePicUrl;
  final String userId;
  final int totalPostsCount;
  final bool isPrivate;
  final bool isVerified;
  final bool hasMorePages;
  final String? nextCursor;

  const InstagramProfileSummary({
    required this.username,
    this.fullName = '',
    this.biography = '',
    this.profilePicUrl = '',
    this.userId = '',
    this.totalPostsCount = 0,
    this.isPrivate = false,
    this.isVerified = false,
    this.hasMorePages = false,
    this.nextCursor,
  });

  InstagramProfileSummary copyWith({
    String? username,
    String? fullName,
    String? biography,
    String? profilePicUrl,
    String? userId,
    int? totalPostsCount,
    bool? isPrivate,
    bool? isVerified,
    bool? hasMorePages,
    String? nextCursor,
  }) {
    return InstagramProfileSummary(
      username: username ?? this.username,
      fullName: fullName ?? this.fullName,
      biography: biography ?? this.biography,
      profilePicUrl: profilePicUrl ?? this.profilePicUrl,
      userId: userId ?? this.userId,
      totalPostsCount: totalPostsCount ?? this.totalPostsCount,
      isPrivate: isPrivate ?? this.isPrivate,
      isVerified: isVerified ?? this.isVerified,
      hasMorePages: hasMorePages ?? this.hasMorePages,
      nextCursor: nextCursor ?? this.nextCursor,
    );
  }
}

/// A full-resolution slide inside an Instagram post (actual photo or MP4 video).
class InstagramMediaSlide {
  final String id;
  final String url;
  final String? thumbnailUrl;
  final bool isVideo;
  final int? width;
  final int? height;

  const InstagramMediaSlide({
    required this.id,
    required this.url,
    this.thumbnailUrl,
    this.isVideo = false,
    this.width,
    this.height,
  });

  String get resolutionLabel {
    if (width != null && height != null && width! > 0 && height! > 0) {
      return '${width}x$height';
    }
    return isVideo ? 'VIDEO' : 'ORIGINAL';
  }
}

/// Lightweight grid item representing a public Instagram post.
///
/// The UI displays [thumbnailUrl] (capped memory cache) while [slides] preserves
/// the highest-resolution original asset URLs for untouched local downloads.
class InstagramProfilePost {
  final String shortcode;
  final String postUrl;
  final String thumbnailUrl;
  final String caption;
  final int timestampSec;
  final bool isVideo;
  final bool isCarousel;
  final bool carouselExpanded;
  final List<InstagramMediaSlide> slides;

  const InstagramProfilePost({
    required this.shortcode,
    required this.postUrl,
    required this.thumbnailUrl,
    this.caption = '',
    this.timestampSec = 0,
    this.isVideo = false,
    this.isCarousel = false,
    this.carouselExpanded = true,
    this.slides = const [],
  });

  int get mediaCount => slides.isNotEmpty ? slides.length : 1;

  String get typeBadge {
    if (isCarousel) return 'SLIDES (${slides.isNotEmpty ? slides.length : '+'})';
    if (isVideo) return 'VIDEO';
    return 'PHOTO';
  }

  InstagramProfilePost copyWith({
    String? shortcode,
    String? postUrl,
    String? thumbnailUrl,
    String? caption,
    int? timestampSec,
    bool? isVideo,
    bool? isCarousel,
    bool? carouselExpanded,
    List<InstagramMediaSlide>? slides,
  }) {
    return InstagramProfilePost(
      shortcode: shortcode ?? this.shortcode,
      postUrl: postUrl ?? this.postUrl,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      caption: caption ?? this.caption,
      timestampSec: timestampSec ?? this.timestampSec,
      isVideo: isVideo ?? this.isVideo,
      isCarousel: isCarousel ?? this.isCarousel,
      carouselExpanded: carouselExpanded ?? this.carouselExpanded,
      slides: slides ?? this.slides,
    );
  }
}

/// Result returned when loading or paginating a public Instagram profile.
class InstagramProfileFetchResult {
  final InstagramProfileSummary? summary;
  final List<InstagramProfilePost> posts;
  final bool usedInstaloader;
  final bool rateLimited;
  final bool requiresLoginWall;
  final String? errorMessage;

  const InstagramProfileFetchResult({
    this.summary,
    this.posts = const [],
    this.usedInstaloader = false,
    this.rateLimited = false,
    this.requiresLoginWall = false,
    this.errorMessage,
  });

  bool get hasData => summary != null || posts.isNotEmpty;
}

/// Status of local Python + `instaloader` availability on macOS & Windows.
class DesktopInstaloaderStatus {
  final bool pythonAvailable;
  final bool instaloaderAvailable;
  final String? pythonExecutable;
  final String? instaloaderVersion;

  const DesktopInstaloaderStatus({
    this.pythonAvailable = false,
    this.instaloaderAvailable = false,
    this.pythonExecutable,
    this.instaloaderVersion,
  });
}

typedef DesktopProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

/// Extracts public Instagram profile grids, next-page cursors, and full-quality
/// original photo/video URLs with IP rate-limit circuit breakers.
///
/// - On macOS & Windows desktop: prefers local Python `instaloader` subprocess
///   (external OS process, zero API key, zero login for public pages), with
///   pure-Dart streaming fallback.
/// - On Android: uses pure-Dart HTTP pagination cleanly in minimal RAM without
///   booting a heavyweight CPython VM inside low-end phones.
class InstagramProfileDownloaderService {
  InstagramProfileDownloaderService({
    Dio? dio,
    SocialMediaLinkExtractor? postExtractor,
    Duration? pageDelay,
    DesktopProcessRunner? processRunner,
    this.isDesktopOverride,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 30),
                followRedirects: true,
                maxRedirects: 5,
                validateStatus: (status) => status != null && status < 500,
              ),
            ),
        _postExtractor = postExtractor ?? SocialMediaLinkExtractor(dio: dio),
        _pageDelay = pageDelay ?? const Duration(milliseconds: 1600),
        _processRunner = processRunner ?? Process.run;

  final Dio _dio;
  final SocialMediaLinkExtractor _postExtractor;
  final Duration _pageDelay;
  final DesktopProcessRunner _processRunner;
  final bool? isDesktopOverride;

  static const String _igAppId = '936619743392459';
  static const String _desktopUserAgent =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 14_6) '
      'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36';
  static const Duration _cacheTtl = Duration(minutes: 5);
  static const int _maxCachedProfiles = 6;

  static const Set<String> _reservedRoutes = {
    'p',
    'reel',
    'reels',
    'tv',
    'stories',
    'explore',
    'accounts',
    'direct',
    'share',
    'legal',
    'about',
    'developer',
    'directory',
    'privacy',
    'terms',
  };

  final Map<String, ({DateTime cachedAt, InstagramProfileFetchResult result})>
      _profileCache = {};
  DateTime? _lastNetworkFetchAt;
  DateTime? _rateLimitedUntil;

  bool get _isDesktop =>
      isDesktopOverride ?? AppCapabilities.current.isDesktop;

  bool get isCoolingDown =>
      _rateLimitedUntil != null && DateTime.now().isBefore(_rateLimitedUntil!);

  /// Extracts a normalized Instagram `@username` from handles or profile URLs.
  /// Returns `null` for post/reel/TV links (`/p/...`, `/reel/...`) or invalid strings.
  static String? normalizeUsername(String? rawInput) {
    if (rawInput == null) return null;
    var trimmed = rawInput.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('@')) {
      trimmed = trimmed.substring(1).trim();
    }

    final urlCandidate = SocialMediaLinkExtractor.extractFirstUrlFromText(trimmed);
    if (urlCandidate != null) {
      final uri = Uri.tryParse(urlCandidate);
      if (uri == null ||
          !(uri.host.toLowerCase().contains('instagram.com') ||
              uri.host.toLowerCase() == 'instagr.am')) {
        return null;
      }
      final segments = uri.pathSegments
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (segments.isEmpty) return null;
      final first = segments.first.toLowerCase();
      if (_reservedRoutes.contains(first)) return null;
      if (!RegExp(r'^[A-Za-z0-9._]{1,30}$').hasMatch(segments.first)) {
        return null;
      }
      return segments.first;
    }

    if (trimmed.contains('/') || trimmed.contains(' ')) return null;
    if (_reservedRoutes.contains(trimmed.toLowerCase())) return null;
    if (!RegExp(r'^[A-Za-z0-9._]{1,30}$').hasMatch(trimmed)) return null;
    return trimmed;
  }

  /// True when [rawText] points specifically to an Instagram user profile URL
  /// (and NOT an individual post `/p/...`, `/reel/...`, or `/tv/...`).
  static bool isInstagramProfileUrl(String? rawText) {
    if (rawText == null) return false;
    final url = SocialMediaLinkExtractor.extractFirstUrlFromText(rawText);
    if (url == null) return false;
    return normalizeUsername(url) != null;
  }

  /// Checks whether local Python 3 + `instaloader` is available on desktop.
  Future<DesktopInstaloaderStatus> checkDesktopInstaloaderStatus() async {
    if (!_isDesktop) return const DesktopInstaloaderStatus();
    final pythonExe = await _findPythonExecutable();
    if (pythonExe == null) {
      return const DesktopInstaloaderStatus();
    }
    try {
      final res = await _processRunner(
        pythonExe,
        const ['-m', 'instaloader', '--version'],
      );
      if (res.exitCode == 0) {
        final out = '${res.stdout} ${res.stderr}'.trim();
        return DesktopInstaloaderStatus(
          pythonAvailable: true,
          instaloaderAvailable: true,
          pythonExecutable: pythonExe,
          instaloaderVersion: out.isNotEmpty ? out.split('\n').first.trim() : null,
        );
      }
    } catch (_) {}
    return DesktopInstaloaderStatus(
      pythonAvailable: true,
      instaloaderAvailable: false,
      pythonExecutable: pythonExe,
    );
  }

  /// Attempts `python3 -m pip install --user instaloader` on desktop when user opts in.
  Future<bool> installDesktopInstaloader() async {
    if (!_isDesktop) return false;
    final pythonExe = await _findPythonExecutable();
    if (pythonExe == null) return false;
    try {
      final res = await _processRunner(
        pythonExe,
        const ['-m', 'pip', 'install', '--user', '--upgrade', 'instaloader'],
      );
      return res.exitCode == 0;
    } catch (e) {
      log('installDesktopInstaloader failed: $e');
      return false;
    }
  }

  Future<String?> _findPythonExecutable() async {
    final candidates = Platform.isWindows
        ? const ['py', 'python', 'python3']
        : const [
            '/opt/homebrew/bin/python3',
            '/usr/local/bin/python3',
            'python3',
          ];
    for (final exe in candidates) {
      try {
        final res = await _processRunner(exe, const ['--version']);
        if (res.exitCode == 0) return exe;
      } catch (_) {}
    }
    return null;
  }

  void clearCacheForUser(String username) {
    _profileCache.remove(username.trim().toLowerCase());
  }

  /// Loads page 1 (or next page when [cursor] is supplied) for a public profile.
  Future<InstagramProfileFetchResult> fetchProfilePage({
    required String usernameInput,
    String? cursor,
    String? knownUserId,
    int pageSize = 18,
    bool bypassCache = false,
  }) async {
    final username = normalizeUsername(usernameInput);
    if (username == null) {
      return const InstagramProfileFetchResult(
        errorMessage: 'Enter a valid Instagram @username or profile link.',
      );
    }

    if (isCoolingDown) {
      final secsLeft =
          _rateLimitedUntil!.difference(DateTime.now()).inSeconds.clamp(1, 600);
      return InstagramProfileFetchResult(
        rateLimited: true,
        errorMessage:
            'Instagram rate-limit protection active (~${secsLeft}s left). Try again shortly.',
      );
    }

    final cacheKey = username.toLowerCase();
    if (cursor == null && !bypassCache) {
      final cached = _profileCache[cacheKey];
      if (cached != null &&
          DateTime.now().difference(cached.cachedAt) < _cacheTtl) {
        return cached.result;
      }
    }

    // Gentle pacing to avoid hammering Instagram endpoints.
    await _respectPacingWindow();

    // 1. Desktop: try local Python `instaloader` subprocess (page 1 up to pageSize).
    if (_isDesktop && cursor == null) {
      final desktopStatus = await checkDesktopInstaloaderStatus();
      if (desktopStatus.instaloaderAvailable &&
          desktopStatus.pythonExecutable != null) {
        final pyResult = await _fetchViaDesktopInstaloader(
          pythonExe: desktopStatus.pythonExecutable!,
          username: username,
          limit: pageSize,
        );
        if (pyResult.hasData) {
          _storeCache(cacheKey, pyResult);
          return pyResult;
        }
        if (pyResult.rateLimited) {
          _tripRateLimitCircuitBreaker();
          return pyResult;
        }
      }
    }

    // 2. Pure-Dart streaming JSON/HTML fetch (mobile + desktop fallback + pagination).
    final dartResult = await _fetchViaPureDartHttp(
      username: username,
      cursor: cursor,
      knownUserId: knownUserId,
      count: pageSize,
    );
    if (dartResult.rateLimited) {
      _tripRateLimitCircuitBreaker();
      return dartResult;
    }
    if (cursor == null && dartResult.hasData) {
      _storeCache(cacheKey, dartResult);
    }
    return dartResult;
  }

  /// Resolves every slide at full actual quality for a post before saving
  /// (expands unexpanded multi-slide carousels cleanly on demand).
  Future<InstagramProfilePost> resolvePostFullQuality(
    InstagramProfilePost post, {
    int? desktopUserPostOffset,
  }) async {
    if ((!post.isCarousel || post.carouselExpanded) && post.slides.isNotEmpty) {
      return post;
    }

    await _respectPacingWindow();
    final extracted = await _postExtractor.extractFromUrl(post.postUrl);
    if (!extracted.hasMedia) {
      return post;
    }

    final expandedSlides = <InstagramMediaSlide>[
      for (int i = 0; i < extracted.items.length; i++)
        InstagramMediaSlide(
          id: '${post.shortcode}_$i',
          url: extracted.items[i].url,
          thumbnailUrl: extracted.items[i].thumbnailUrl ?? post.thumbnailUrl,
          isVideo: extracted.items[i].isVideo,
          width: extracted.items[i].width,
          height: extracted.items[i].height,
        ),
    ];

    return post.copyWith(
      slides: expandedSlides,
      carouselExpanded: true,
      isCarousel: expandedSlides.length > 1 || post.isCarousel,
      caption: (post.caption.isEmpty && extracted.caption != null)
          ? extracted.caption!
          : post.caption,
    );
  }

  Future<void> _respectPacingWindow() async {
    if (_pageDelay <= Duration.zero || _lastNetworkFetchAt == null) {
      _lastNetworkFetchAt = DateTime.now();
      return;
    }
    final elapsed = DateTime.now().difference(_lastNetworkFetchAt!);
    if (elapsed < _pageDelay) {
      await Future.delayed(_pageDelay - elapsed);
    }
    _lastNetworkFetchAt = DateTime.now();
  }

  void _tripRateLimitCircuitBreaker() {
    _rateLimitedUntil = DateTime.now().add(const Duration(minutes: 3));
  }

  void _storeCache(String key, InstagramProfileFetchResult result) {
    if (_profileCache.length >= _maxCachedProfiles &&
        !_profileCache.containsKey(key)) {
      _profileCache.remove(_profileCache.keys.first);
    }
    _profileCache[key] = (cachedAt: DateTime.now(), result: result);
  }

  // ── Desktop Local Python `instaloader` Subprocess ──────────────────────────

  static const String _instaloaderFetchPythonScript = r'''
import json, sys
import instaloader

username = sys.argv[1]
limit = int(sys.argv[2]) if len(sys.argv) > 2 else 24

L = instaloader.Instaloader(
    download_pictures=False,
    download_videos=False,
    download_video_thumbnails=False,
    download_geotags=False,
    download_comments=False,
    save_metadata=False,
    quiet=True,
    max_connection_attempts=1,
)

try:
    profile = instaloader.Profile.from_username(L.context, username)
    posts = []
    if not profile.is_private:
        for idx, post in enumerate(profile.get_posts()):
            if idx >= limit:
                break
            slides = []
            typename = getattr(post, "typename", "")
            if typename == "GraphSidecar":
                for s_idx, node in enumerate(post.get_sidecar_nodes()):
                    is_vid = bool(getattr(node, "is_video", False))
                    url = node.video_url if (is_vid and getattr(node, "video_url", None)) else node.display_url
                    slides.append({
                        "id": f"{post.shortcode}_{s_idx}",
                        "url": url,
                        "thumbnailUrl": node.display_url,
                        "isVideo": is_vid,
                    })
            else:
                is_vid = bool(getattr(post, "is_video", False))
                url = post.video_url if (is_vid and getattr(post, "video_url", None)) else post.url
                slides.append({
                    "id": f"{post.shortcode}_0",
                    "url": url,
                    "thumbnailUrl": post.url,
                    "isVideo": is_vid,
                })
            posts.append({
                "shortcode": post.shortcode,
                "postUrl": f"https://www.instagram.com/p/{post.shortcode}/",
                "thumbnailUrl": post.url,
                "caption": (post.caption or "")[:200],
                "timestampSec": int(post.date_utc.timestamp()) if getattr(post, "date_utc", None) else 0,
                "isVideo": bool(getattr(post, "is_video", False)),
                "isCarousel": typename == "GraphSidecar",
                "slides": slides,
            })

    out = {
        "ok": True,
        "summary": {
            "username": profile.username,
            "fullName": profile.full_name or "",
            "biography": (profile.biography or "")[:240],
            "profilePicUrl": profile.profile_pic_url or "",
            "userId": str(profile.userid or ""),
            "totalPostsCount": int(profile.mediacount or len(posts)),
            "isPrivate": bool(profile.is_private),
            "isVerified": bool(profile.is_verified),
            "hasMorePages": (not profile.is_private) and int(profile.mediacount or 0) > len(posts),
        },
        "posts": posts,
    }
    print(json.dumps(out))
except Exception as e:
    msg = str(e)
    rate_limited = ("429" in msg) or ("wait a few minutes" in msg.lower()) or ("401" in msg)
    login_wall = ("login" in msg.lower()) or ("redirect" in msg.lower())
    print(json.dumps({
        "ok": False,
        "error": msg,
        "rateLimited": rate_limited,
        "requiresLoginWall": login_wall,
    }))
''';

  Future<InstagramProfileFetchResult> _fetchViaDesktopInstaloader({
    required String pythonExe,
    required String username,
    required int limit,
  }) async {
    try {
      final res = await _processRunner(
        pythonExe,
        [
          '-c',
          _instaloaderFetchPythonScript,
          username,
          limit.clamp(1, 50).toString(),
        ],
      );
      final rawOut = res.stdout.toString().trim();
      if (rawOut.isEmpty) {
        return const InstagramProfileFetchResult(
          errorMessage: 'instaloader returned no output.',
        );
      }

      final jsonLine = rawOut.split('\n').last.trim();
      final decoded = jsonDecode(jsonLine);
      if (decoded is! Map) {
        return const InstagramProfileFetchResult(
          errorMessage: 'Unexpected output from instaloader.',
        );
      }

      if (decoded['ok'] != true) {
        return InstagramProfileFetchResult(
          usedInstaloader: true,
          rateLimited: decoded['rateLimited'] == true,
          requiresLoginWall: decoded['requiresLoginWall'] == true,
          errorMessage: decoded['error']?.toString(),
        );
      }

      final summaryMap = Map<String, dynamic>.from(decoded['summary'] as Map);
      final summary = InstagramProfileSummary(
        username: summaryMap['username']?.toString() ?? username,
        fullName: summaryMap['fullName']?.toString() ?? '',
        biography: summaryMap['biography']?.toString() ?? '',
        profilePicUrl: summaryMap['profilePicUrl']?.toString() ?? '',
        userId: summaryMap['userId']?.toString() ?? '',
        totalPostsCount: _asInt(summaryMap['totalPostsCount']) ?? 0,
        isPrivate: summaryMap['isPrivate'] == true,
        isVerified: summaryMap['isVerified'] == true,
        hasMorePages: summaryMap['hasMorePages'] == true,
      );

      final rawPosts = decoded['posts'] as List? ?? const [];
      final posts = <InstagramProfilePost>[];
      for (final raw in rawPosts) {
        if (raw is! Map) continue;
        final rawSlides = raw['slides'] as List? ?? const [];
        final slides = <InstagramMediaSlide>[
          for (final rs in rawSlides)
            if (rs is Map)
              InstagramMediaSlide(
                id: rs['id']?.toString() ?? '',
                url: rs['url']?.toString() ?? '',
                thumbnailUrl: rs['thumbnailUrl']?.toString(),
                isVideo: rs['isVideo'] == true,
              ),
        ];
        posts.add(
          InstagramProfilePost(
            shortcode: raw['shortcode']?.toString() ?? '',
            postUrl: raw['postUrl']?.toString() ?? '',
            thumbnailUrl: raw['thumbnailUrl']?.toString() ?? '',
            caption: raw['caption']?.toString() ?? '',
            timestampSec: _asInt(raw['timestampSec']) ?? 0,
            isVideo: raw['isVideo'] == true,
            isCarousel: raw['isCarousel'] == true,
            carouselExpanded: true,
            slides: slides.where((s) => s.url.isNotEmpty).toList(),
          ),
        );
      }

      return InstagramProfileFetchResult(
        summary: summary,
        posts: posts,
        usedInstaloader: true,
        errorMessage: summary.isPrivate
            ? '@${summary.username} is a private account.'
            : null,
      );
    } catch (e) {
      log('Desktop instaloader execution error: $e');
      return const InstagramProfileFetchResult(
        errorMessage: 'Desktop instaloader check failed; using streaming HTTP.',
      );
    }
  }

  // ── Pure-Dart Public HTTP Profile & Pagination ─────────────────────────────

  Future<InstagramProfileFetchResult> _fetchViaPureDartHttp({
    required String username,
    String? cursor,
    String? knownUserId,
    required int count,
  }) async {
    // Cursor pagination uses Instagram feed endpoint when userId is known.
    if (cursor != null && cursor.isNotEmpty) {
      if (knownUserId != null && knownUserId.isNotEmpty) {
        final feedUrl =
            'https://www.instagram.com/api/v1/feed/user/$knownUserId/?count=$count&max_id=${Uri.encodeComponent(cursor)}';
        final feedRes = await _requestJsonOrHtml(feedUrl);
        if (feedRes.rateLimited) {
          return const InstagramProfileFetchResult(
            rateLimited: true,
            errorMessage:
                'Instagram temporarily throttled requests to protect your IP. Wait a few minutes.',
          );
        }
        if (feedRes.jsonMap != null) {
          final parsedFeed = parseFeedItemsPayload(
            feedRes.jsonMap!,
            username: username,
            userId: knownUserId,
          );
          if (parsedFeed.hasData) return parsedFeed;
        }
      }

      final gqlVars = jsonEncode({
        if (knownUserId != null && knownUserId.isNotEmpty) 'id': knownUserId,
        'username': username,
        'first': count,
        'after': cursor,
      });
      final gqlUrl =
          'https://www.instagram.com/graphql/query/?query_hash=69cba40317214236af40e7efa6977817&variables=${Uri.encodeComponent(gqlVars)}';
      final gqlRes = await _requestJsonOrHtml(gqlUrl);
      if (gqlRes.rateLimited) {
        return const InstagramProfileFetchResult(
          rateLimited: true,
          errorMessage:
              'Instagram temporarily throttled requests to protect your IP. Wait a few minutes.',
        );
      }
      if (gqlRes.jsonMap != null) {
        final parsed = parseProfileJsonPayload(
          gqlRes.jsonMap!,
          fallbackUsername: username,
        );
        if (parsed.hasData) return parsed;
      }

      return const InstagramProfileFetchResult(
        requiresLoginWall: true,
        errorMessage:
            'Instagram paused anonymous pagination beyond this page. All loaded posts are still ready to download.',
      );
    }

    // Page 1: web_profile_info API -> fallback ?__a=1 -> fallback HTML timeline JSON.
    for (final url in [
      'https://www.instagram.com/api/v1/users/web_profile_info/?username=$username',
      'https://www.instagram.com/$username/?__a=1&__d=dis',
    ]) {
      final res = await _requestJsonOrHtml(url);
      if (res.rateLimited) {
        return const InstagramProfileFetchResult(
          rateLimited: true,
          errorMessage:
              'Instagram temporarily rate-limited your IP. Wait a few minutes before retrying.',
        );
      }
      if (res.jsonMap != null) {
        final parsed = parseProfileJsonPayload(
          res.jsonMap!,
          fallbackUsername: username,
        );
        if (parsed.hasData) return parsed;
      }
    }

    final htmlRes = await _requestJsonOrHtml('https://www.instagram.com/$username/');
    if (htmlRes.rateLimited) {
      return const InstagramProfileFetchResult(
        rateLimited: true,
        errorMessage:
            'Instagram temporarily rate-limited your IP. Wait a few minutes before retrying.',
      );
    }
    if (htmlRes.html != null && htmlRes.html!.isNotEmpty) {
      final parsed = parseProfileHtmlPayload(
        htmlRes.html!,
        fallbackUsername: username,
      );
      if (parsed.hasData) return parsed;
    }

    return InstagramProfileFetchResult(
      requiresLoginWall: true,
      errorMessage:
          'Instagram restricted anonymous access for @$username right now. Try Desktop instaloader or retry in a few minutes.',
    );
  }

  Future<({
    Map<String, dynamic>? jsonMap,
    String? html,
    bool rateLimited,
    bool loginWall,
  })> _requestJsonOrHtml(String url) async {
    try {
      final res = await _dio.get<String>(
        url,
        options: Options(
          headers: const {
            'User-Agent': _desktopUserAgent,
            'X-IG-App-ID': _igAppId,
            'Accept': '*/*',
            'Accept-Language': 'en-US,en;q=0.9',
            'Referer': 'https://www.instagram.com/',
          },
          responseType: ResponseType.plain,
          validateStatus: (status) => status != null && status < 500,
        ),
      );

      final status = res.statusCode ?? 0;
      final body = res.data ?? '';
      final lower = body.toLowerCase();
      final finalUri = res.realUri.toString().toLowerCase();

      if (status == 429 ||
          lower.contains('please wait a few minutes') ||
          lower.contains('rate limit')) {
        return (
          jsonMap: null,
          html: null,
          rateLimited: true,
          loginWall: false,
        );
      }

      if (finalUri.contains('accounts/login')) {
        return (
          jsonMap: null,
          html: body,
          rateLimited: false,
          loginWall: true,
        );
      }

      if (body.trimLeft().startsWith('{')) {
        try {
          final decoded = jsonDecode(body);
          if (decoded is Map) {
            final map = Map<String, dynamic>.from(decoded);
            if (map['require_login'] == true) {
              return (
                jsonMap: null,
                html: null,
                rateLimited: false,
                loginWall: true,
              );
            }
            return (
              jsonMap: map,
              html: null,
              rateLimited: false,
              loginWall: false,
            );
          }
        } catch (_) {}
      }

      return (
        jsonMap: null,
        html: body,
        rateLimited: false,
        loginWall: lower.contains('log in to instagram'),
      );
    } on DioException catch (e) {
      final code = e.response?.statusCode ?? 0;
      if (code == 429) {
        return (
          jsonMap: null,
          html: null,
          rateLimited: true,
          loginWall: false,
        );
      }
      log('InstagramProfileDownloaderService._requestJsonOrHtml DioException: $e');
      return (
        jsonMap: null,
        html: null,
        rateLimited: false,
        loginWall: false,
      );
    } catch (e) {
      log('InstagramProfileDownloaderService._requestJsonOrHtml error: $e');
      return (
        jsonMap: null,
        html: null,
        rateLimited: false,
        loginWall: false,
      );
    }
  }

  /// Parses Instagram `web_profile_info` or GraphQL `edge_owner_to_timeline_media` JSON.
  @visibleForTesting
  static InstagramProfileFetchResult parseProfileJsonPayload(
    Map<String, dynamic> root, {
    required String fallbackUsername,
  }) {
    final userMap = _decodeMap(_decodeMap(root['data'])?['user']) ??
        _decodeMap(_decodeMap(root['graphql'])?['user']) ??
        _decodeMap(root['user']);
    if (userMap == null) {
      return const InstagramProfileFetchResult();
    }

    final timeline = _decodeMap(userMap['edge_owner_to_timeline_media']) ??
        const <String, dynamic>{};
    final pageInfo = _decodeMap(timeline['page_info']) ?? const <String, dynamic>{};
    final edges = timeline['edges'] as List? ?? const [];

    final posts = <InstagramProfilePost>[];
    for (final edge in edges) {
      final node = _decodeMap(_decodeMap(edge)?['node']);
      if (node == null) continue;
      final post = _parseGraphqlMediaNode(node);
      if (post != null) posts.add(post);
    }

    final summary = InstagramProfileSummary(
      username: userMap['username']?.toString() ?? fallbackUsername,
      fullName: userMap['full_name']?.toString() ?? '',
      biography: userMap['biography']?.toString() ?? '',
      profilePicUrl: userMap['profile_pic_url_hd']?.toString() ??
          userMap['profile_pic_url']?.toString() ??
          '',
      userId: userMap['id']?.toString() ?? '',
      totalPostsCount: _asInt(timeline['count']) ??
          _asInt(userMap['media_count']) ??
          posts.length,
      isPrivate: userMap['is_private'] == true,
      isVerified: userMap['is_verified'] == true,
      hasMorePages: pageInfo['has_next_page'] == true,
      nextCursor: pageInfo['end_cursor']?.toString(),
    );

    return InstagramProfileFetchResult(
      summary: summary,
      posts: posts,
      errorMessage: summary.isPrivate
          ? '@${summary.username} is a private account.'
          : null,
    );
  }

  /// Parses Instagram `/api/v1/feed/user/<uid>/` pagination responses, extracting
  /// full original candidates (`display_url`, `image_versions2`, `video_versions`).
  @visibleForTesting
  static InstagramProfileFetchResult parseFeedItemsPayload(
    Map<String, dynamic> root, {
    required String username,
    String userId = '',
  }) {
    final rawItems = root['items'] as List? ?? const [];
    final posts = <InstagramProfilePost>[];
    for (final raw in rawItems) {
      final item = _decodeMap(raw);
      if (item == null) continue;
      final post = _parseRestFeedItem(item);
      if (post != null) posts.add(post);
    }

    final nextCursor = root['next_max_id']?.toString();
    final moreAvailable = root['more_available'] == true &&
        nextCursor != null &&
        nextCursor.isNotEmpty;

    return InstagramProfileFetchResult(
      summary: InstagramProfileSummary(
        username: username,
        userId: userId,
        totalPostsCount: posts.length,
        hasMorePages: moreAvailable,
        nextCursor: moreAvailable ? nextCursor : null,
      ),
      posts: posts,
    );
  }

  /// Parses embedded timeline JSON inside HTML profile pages.
  @visibleForTesting
  static InstagramProfileFetchResult parseProfileHtmlPayload(
    String html, {
    required String fallbackUsername,
  }) {
    final pattern = RegExp(r'"edge_owner_to_timeline_media"\s*:\s*\{');
    final match = pattern.firstMatch(html);
    if (match != null) {
      // Walk backwards slightly to find the enclosing `user` object if possible.
      final userPattern = RegExp(r'"user"\s*:\s*\{');
      for (final um in userPattern.allMatches(html)) {
        final objText = _extractBalancedJsonObject(html, um.end - 1);
        if (objText == null || !objText.contains('edge_owner_to_timeline_media')) {
          continue;
        }
        final userMap = _decodeMap(objText);
        if (userMap != null) {
          return parseProfileJsonPayload(
            {'user': userMap},
            fallbackUsername: fallbackUsername,
          );
        }
      }

      final tlText = _extractBalancedJsonObject(html, match.end - 1);
      if (tlText != null) {
        final tlMap = _decodeMap(tlText);
        if (tlMap != null) {
          return parseProfileJsonPayload(
            {
              'user': {
                'username': fallbackUsername,
                'edge_owner_to_timeline_media': tlMap,
              },
            },
            fallbackUsername: fallbackUsername,
          );
        }
      }
    }
    return const InstagramProfileFetchResult();
  }

  static InstagramProfilePost? _parseGraphqlMediaNode(Map<String, dynamic> node) {
    final shortcode = node['shortcode']?.toString().trim() ?? '';
    if (shortcode.isEmpty) return null;

    final typename = node['__typename']?.toString() ?? '';
    final isCarousel = typename == 'GraphSidecar' ||
        node['edge_sidecar_to_children'] != null;
    final isVideo = node['is_video'] == true;
    final caption = _extractGraphqlCaption(node);
    final timestamp = _asInt(node['taken_at_timestamp']) ?? 0;

    final coverUrl = _bestGraphqlDisplayUrl(node);
    final thumbUrl = node['thumbnail_src']?.toString().trim() ?? coverUrl;

    final slides = <InstagramMediaSlide>[];
    final sidecarEdges =
        _decodeMap(node['edge_sidecar_to_children'])?['edges'] as List?;

    if (sidecarEdges != null && sidecarEdges.isNotEmpty) {
      for (int i = 0; i < sidecarEdges.length; i++) {
        final child = _decodeMap(_decodeMap(sidecarEdges[i])?['node']);
        if (child == null) continue;
        final childIsVideo = child['is_video'] == true;
        final childPhotoUrl = _bestGraphqlDisplayUrl(child);
        final childVideoUrl = child['video_url']?.toString().trim();
        final resolvedUrl = (childIsVideo &&
                childVideoUrl != null &&
                childVideoUrl.isNotEmpty)
            ? childVideoUrl
            : childPhotoUrl;
        if (resolvedUrl.isEmpty) continue;
        final dims = _decodeMap(child['dimensions']);
        slides.add(
          InstagramMediaSlide(
            id: '${shortcode}_$i',
            url: SocialMediaLinkExtractor.unescapeJsonUrl(resolvedUrl),
            thumbnailUrl: SocialMediaLinkExtractor.unescapeJsonUrl(childPhotoUrl),
            isVideo: childIsVideo,
            width: _asInt(dims?['width']),
            height: _asInt(dims?['height']),
          ),
        );
      }
    } else if (!isCarousel) {
      final videoUrl = node['video_url']?.toString().trim();
      final actualUrl =
          (isVideo && videoUrl != null && videoUrl.isNotEmpty) ? videoUrl : coverUrl;
      if (actualUrl.isNotEmpty) {
        final dims = _decodeMap(node['dimensions']);
        slides.add(
          InstagramMediaSlide(
            id: '${shortcode}_0',
            url: SocialMediaLinkExtractor.unescapeJsonUrl(actualUrl),
            thumbnailUrl: SocialMediaLinkExtractor.unescapeJsonUrl(thumbUrl),
            isVideo: isVideo,
            width: _asInt(dims?['width']),
            height: _asInt(dims?['height']),
          ),
        );
      }
    }

    // If it's a video/carousel whose child URLs or `video_url` were omitted from
    // the profile grid summary, mark `carouselExpanded = false` so the downloader
    // resolves the exact full-quality URL before saving to disk.
    final needsExpand =
        (isCarousel && slides.isEmpty) || (isVideo && slides.isEmpty);

    return InstagramProfilePost(
      shortcode: shortcode,
      postUrl: 'https://www.instagram.com/${isVideo && !isCarousel ? 'reel' : 'p'}/$shortcode/',
      thumbnailUrl: SocialMediaLinkExtractor.unescapeJsonUrl(thumbUrl),
      caption: caption,
      timestampSec: timestamp,
      isVideo: isVideo,
      isCarousel: isCarousel,
      carouselExpanded: !needsExpand,
      slides: slides,
    );
  }

  static InstagramProfilePost? _parseRestFeedItem(Map<String, dynamic> item) {
    final shortcode = item['code']?.toString().trim() ?? '';
    if (shortcode.isEmpty) return null;

    final carouselMedia = item['carousel_media'] as List?;
    final isCarousel = carouselMedia != null && carouselMedia.isNotEmpty;
    final mediaType = _asInt(item['media_type']) ?? 1;
    final isVideo = mediaType == 2 || item['video_versions'] != null;
    final caption = _decodeMap(item['caption'])?['text']?.toString().trim() ?? '';
    final timestamp = _asInt(item['taken_at']) ?? 0;

    final slides = <InstagramMediaSlide>[];
    String? thumbUrl;

    if (isCarousel) {
      for (int i = 0; i < carouselMedia.length; i++) {
        final child = _decodeMap(carouselMedia[i]);
        if (child == null) continue;
        final slide = _extractBestRestSlide(
          child,
          slideId: '${shortcode}_$i',
        );
        if (slide != null) {
          thumbUrl ??= slide.thumbnailUrl ?? slide.url;
          slides.add(slide);
        }
      }
    } else {
      final slide = _extractBestRestSlide(item, slideId: '${shortcode}_0');
      if (slide != null) {
        thumbUrl = slide.thumbnailUrl ?? slide.url;
        slides.add(slide);
      }
    }

    if (slides.isEmpty) return null;
    return InstagramProfilePost(
      shortcode: shortcode,
      postUrl: 'https://www.instagram.com/${isVideo && !isCarousel ? 'reel' : 'p'}/$shortcode/',
      thumbnailUrl: thumbUrl ?? slides.first.url,
      caption: caption,
      timestampSec: timestamp,
      isVideo: isVideo,
      isCarousel: isCarousel,
      carouselExpanded: true,
      slides: slides,
    );
  }

  static InstagramMediaSlide? _extractBestRestSlide(
    Map<String, dynamic> node, {
    required String slideId,
  }) {
    final candidates = _decodeMap(node['image_versions2'])?['candidates'] as List?;
    String? bestImageUrl;
    String? smallestThumbUrl;
    int maxArea = -1;
    int minArea = 1 << 30;
    int? maxW;
    int? maxH;

    if (candidates != null) {
      for (final c in candidates) {
        final cm = _decodeMap(c);
        final u = cm?['url']?.toString().trim();
        if (u == null || u.isEmpty) continue;
        final w = _asInt(cm?['width']) ?? 0;
        final h = _asInt(cm?['height']) ?? 0;
        final area = w * h;
        if (area >= maxArea) {
          maxArea = area;
          bestImageUrl = u;
          maxW = w > 0 ? w : null;
          maxH = h > 0 ? h : null;
        }
        if (area > 0 && area <= minArea && w >= 240) {
          minArea = area;
          smallestThumbUrl = u;
        }
      }
    }

    final videoVersions = node['video_versions'] as List?;
    if (videoVersions != null && videoVersions.isNotEmpty) {
      String? bestVideoUrl;
      int bestVideoArea = -1;
      int? vidW;
      int? vidH;
      for (final v in videoVersions) {
        final vm = _decodeMap(v);
        final u = vm?['url']?.toString().trim();
        if (u == null || u.isEmpty) continue;
        final w = _asInt(vm?['width']) ?? 0;
        final h = _asInt(vm?['height']) ?? 0;
        final area = w * h;
        if (area >= bestVideoArea) {
          bestVideoArea = area;
          bestVideoUrl = u;
          vidW = w > 0 ? w : null;
          vidH = h > 0 ? h : null;
        }
      }
      if (bestVideoUrl != null) {
        return InstagramMediaSlide(
          id: slideId,
          url: bestVideoUrl,
          thumbnailUrl: smallestThumbUrl ?? bestImageUrl,
          isVideo: true,
          width: vidW,
          height: vidH,
        );
      }
    }

    if (bestImageUrl == null) return null;
    return InstagramMediaSlide(
      id: slideId,
      url: bestImageUrl,
      thumbnailUrl: smallestThumbUrl ?? bestImageUrl,
      isVideo: false,
      width: maxW,
      height: maxH,
    );
  }

  static String _bestGraphqlDisplayUrl(Map<String, dynamic> node) {
    final resources = node['display_resources'] as List?;
    if (resources != null && resources.isNotEmpty) {
      String? best;
      int bestW = -1;
      for (final r in resources) {
        final rm = _decodeMap(r);
        final src = rm?['src']?.toString().trim();
        final w = _asInt(rm?['config_width']) ?? 0;
        if (src != null && src.isNotEmpty && w >= bestW) {
          bestW = w;
          best = src;
        }
      }
      if (best != null) return best;
    }
    return node['display_url']?.toString().trim() ?? '';
  }

  static String _extractGraphqlCaption(Map<String, dynamic> node) {
    final edges = _decodeMap(node['edge_media_to_caption'])?['edges'] as List?;
    if (edges == null || edges.isEmpty) return '';
    return _decodeMap(_decodeMap(edges.first)?['node'])?['text']
            ?.toString()
            .trim() ??
        '';
  }

  static Map<String, dynamic>? _decodeMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return null;
  }

  static int? _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v);
    return null;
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
    final maxEnd = (openBraceIndex + 400000).clamp(0, source.length);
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
        if (depth == 0) return source.substring(openBraceIndex, i + 1);
      }
    }
    return null;
  }
}
