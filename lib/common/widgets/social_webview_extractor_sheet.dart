import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:worship_chat/common/utils/social_media_link_extractor.dart';

typedef SocialWebViewControllerBuilder = WebViewController Function();

/// Interactive WebView screen allowing users to view a social post normally
/// (signing in if Instagram asks for authentication and swiping carousel slides)
/// and capture all loaded high-resolution photos & videos for Cloudinary upload.
class SocialWebExtractorScreen extends StatefulWidget {
  final String initialUrl;
  final SocialMediaSource source;

  @visibleForTesting
  final SocialWebViewControllerBuilder? controllerBuilder;

  const SocialWebExtractorScreen({
    super.key,
    required this.initialUrl,
    this.source = SocialMediaSource.instagram,
    this.controllerBuilder,
  });

  static bool get isSupportedPlatform =>
      !kIsWeb && WebViewPlatform.instance != null;

  @override
  State<SocialWebExtractorScreen> createState() =>
      _SocialWebExtractorScreenState();
}

class _SocialWebExtractorScreenState extends State<SocialWebExtractorScreen> {
  static const Color _bgColor = Color(0xFF0A0912);
  static const Color _barColor = Color(0xFF141122);
  static const Color _accentGold = Color(0xFFFFD700);

  late final WebViewController _controller;
  final Map<String, ExtractedMediaItem> _capturedByKey = {};
  double _progress = 0.0;
  bool _isLoading = true;
  bool _isScanning = false;
  Timer? _scanDebounce;

  static const String _collectMediaScript = r'''
(() => {
  try {
    const out = [];
    const seen = new Set();
    const parseSrcsetBest = (srcset) => {
      if (!srcset) return '';
      let bestUrl = '';
      let bestW = -1;
      for (const entry of srcset.split(',')) {
        const parts = entry.trim().split(/\s+/);
        if (!parts[0]) continue;
        let w = 0;
        if (parts[1] && parts[1].endsWith('w')) {
          w = parseInt(parts[1], 10) || 0;
        }
        if (w >= bestW && parts[0].startsWith('http')) {
          bestW = w;
          bestUrl = parts[0];
        }
      }
      return bestUrl;
    };

    const scopeRoots = document.querySelectorAll('article, main, [role="dialog"]');
    const roots = scopeRoots.length > 0 ? Array.from(scopeRoots) : [document.body];

    for (const root of roots) {
      if (!root) continue;
      for (const video of root.querySelectorAll('video')) {
        const poster = video.getAttribute('poster') || '';
        const directSrc = video.currentSrc || video.src || '';
        const sourceEl = video.querySelector('source[src]');
        const src = directSrc || (sourceEl ? sourceEl.getAttribute('src') : '') || '';
        if (src && src.startsWith('http') && !seen.has(src)) {
          seen.add(src);
          out.push({
            url: src,
            thumbnailUrl: poster,
            isVideo: true,
            width: video.videoWidth || 0,
            height: video.videoHeight || 0
          });
        }
      }

      for (const img of root.querySelectorAll('img')) {
        const alt = (img.getAttribute('alt') || '').toLowerCase();
        if (alt.includes('profile picture') || alt.includes('avatar')) continue;
        const url = parseSrcsetBest(img.getAttribute('srcset')) || img.currentSrc || img.src || '';
        if (!url || !url.startsWith('http')) continue;
        const lower = url.toLowerCase();
        if (lower.includes('static.cdninstagram.com') ||
            lower.includes('/rsrc.php') ||
            lower.includes('s150x150') ||
            lower.includes('p150x150')) {
          continue;
        }
        const nw = img.naturalWidth || img.width || 0;
        const nh = img.naturalHeight || img.height || 0;
        if (nw > 0 && nw < 180 && nh > 0 && nh < 180) continue;
        const dedup = url.split('?')[0];
        if (!seen.has(dedup)) {
          seen.add(dedup);
          out.push({
            url: url,
            thumbnailUrl: null,
            isVideo: false,
            width: nw,
            height: nh
          });
        }
      }
    }

    const ogImg = document.querySelector('meta[property="og:image:secure_url"], meta[property="og:image"]');
    const ogVid = document.querySelector('meta[property="og:video:secure_url"], meta[property="og:video"]');
    if (out.length === 0 && ogVid && ogVid.content) {
      out.push({
        url: ogVid.content,
        thumbnailUrl: ogImg ? ogImg.content : null,
        isVideo: true,
        width: 0,
        height: 0
      });
    } else if (out.length === 0 && ogImg && ogImg.content) {
      out.push({
        url: ogImg.content,
        thumbnailUrl: null,
        isVideo: false,
        width: 0,
        height: 0
      });
    }

    return JSON.stringify({ items: out });
  } catch (e) {
    return JSON.stringify({ items: [], error: String(e) });
  }
})();
''';

  @override
  void initState() {
    super.initState();
    _controller = (widget.controllerBuilder?.call() ?? WebViewController())
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(_bgColor)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (!mounted) return;
            setState(() => _progress = (p.clamp(0, 100)) / 100.0);
          },
          onPageStarted: (_) {
            if (!mounted) return;
            setState(() => _isLoading = true);
          },
          onPageFinished: (_) {
            if (!mounted) return;
            setState(() => _isLoading = false);
            _scheduleAutoScan();
          },
        ),
      );
    final uri = Uri.tryParse(widget.initialUrl);
    if (uri != null) {
      _controller.loadRequest(uri);
    }
  }

  @override
  void dispose() {
    _scanDebounce?.cancel();
    super.dispose();
  }

  void _scheduleAutoScan() {
    _scanDebounce?.cancel();
    _scanDebounce = Timer(const Duration(milliseconds: 900), () {
      if (mounted) {
        _scanLoadedMedia();
      }
    });
  }

  Future<void> _scanLoadedMedia() async {
    if (_isScanning || !mounted) return;
    setState(() => _isScanning = true);
    try {
      final raw = await _controller.runJavaScriptReturningResult(_collectMediaScript);
      final parsedString = _normalizeJsResult(raw);
      if (parsedString.isEmpty) return;

      final decoded = jsonDecode(parsedString);
      if (decoded is! Map) return;
      final rawItems = decoded['items'];
      if (rawItems is! List) return;

      for (final rawEntry in rawItems) {
        if (rawEntry is! Map) continue;
        final url = rawEntry['url']?.toString().trim() ?? '';
        if (!url.startsWith('http')) continue;
        final isVideo = rawEntry['isVideo'] == true;
        final w = (rawEntry['width'] as num?)?.toInt();
        final h = (rawEntry['height'] as num?)?.toInt();
        final thumb = rawEntry['thumbnailUrl']?.toString().trim();

        final keyUri = Uri.tryParse(url);
        final key = keyUri != null ? '${keyUri.host}${keyUri.path}' : url;
        _capturedByKey[key] = ExtractedMediaItem(
          id: key.hashCode.toUnsigned(32).toRadixString(16),
          url: url,
          thumbnailUrl: (thumb != null && thumb.isNotEmpty) ? thumb : null,
          isVideo: isVideo,
          width: (w != null && w > 0) ? w : null,
          height: (h != null && h > 0) ? h : null,
          sourceName: widget.source.displayName,
          headers: widget.source == SocialMediaSource.instagram
              ? const {'Referer': 'https://www.instagram.com/'}
              : const {},
        );
      }
    } catch (_) {
      // Ignore JS evaluation errors during page navigation.
    } finally {
      if (mounted) {
        setState(() => _isScanning = false);
      }
    }
  }

  String _normalizeJsResult(Object? raw) {
    if (raw == null) return '';
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.startsWith('"') && trimmed.endsWith('"')) {
        try {
          final inner = jsonDecode(trimmed);
          if (inner is String) return inner;
        } catch (_) {}
      }
      return trimmed;
    }
    return raw.toString();
  }

  void _finishWithCaptured() async {
    await _scanLoadedMedia();
    if (!mounted) return;
    Navigator.of(context).pop(_capturedByKey.values.toList());
  }

  @override
  Widget build(BuildContext context) {
    final count = _capturedByKey.length;
    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: _barColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${widget.source.displayName} Viewer',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              'Swipe carousel slides, then tap Grab Media',
              style: TextStyle(color: Colors.grey[400], fontSize: 11),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Scan current slides',
            icon: Icon(
              Icons.radar_rounded,
              color: _isScanning ? Colors.grey : _accentGold,
            ),
            onPressed: _isScanning ? null : _scanLoadedMedia,
          ),
          IconButton(
            tooltip: 'Reload',
            icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
            onPressed: () => _controller.reload(),
          ),
        ],
        bottom: _isLoading
            ? PreferredSize(
                preferredSize: const Size.fromHeight(2.5),
                child: LinearProgressIndicator(
                  value: _progress > 0 ? _progress : null,
                  backgroundColor: Colors.transparent,
                  valueColor: const AlwaysStoppedAnimation<Color>(_accentGold),
                ),
              )
            : null,
      ),
      body: WebViewWidget(controller: _controller),
      bottomNavigationBar: SafeArea(
        child: Container(
          color: _barColor,
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count detected',
                  style: TextStyle(
                    color: count > 0 ? _accentGold : Colors.grey[400],
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _finishWithCaptured,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _accentGold,
                    foregroundColor: const Color(0xFF0E0B16),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.cloud_upload_rounded, size: 18),
                  label: Text(
                    count > 0
                        ? 'Grab $count Slide${count == 1 ? '' : 's'}'
                        : 'Scan & Grab Media',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
