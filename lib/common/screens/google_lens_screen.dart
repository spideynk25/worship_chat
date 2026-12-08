import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:worship_chat/common/utils/google_lens_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/desktop_shortcuts.dart';

typedef GoogleLensWebViewControllerBuilder = WebViewController Function();
typedef GoogleLensLocalUploadHandler = Future<String?> Function(String filePath);
typedef GoogleLensExternalFallbackHandler = Future<bool> Function();

/// Fullscreen in-app browser dedicated to Google Lens visual search results.
///
/// Keeps users inside Worship Chat when tapping Google Lens on chat images,
/// bookmarks, or gallery photos while supporting Back/Forward navigation,
/// reload, link copy, local image upload, and an explicit external fallback.
class GoogleLensScreen extends StatefulWidget {
  final String? initialUrl;
  final String? localImagePath;
  final String? previewImageUrl;

  @visibleForTesting
  final GoogleLensWebViewControllerBuilder? controllerBuilder;

  @visibleForTesting
  final GoogleLensLocalUploadHandler? localUploadHandler;

  @visibleForTesting
  final GoogleLensExternalFallbackHandler? externalFallbackHandler;

  const GoogleLensScreen({
    super.key,
    this.initialUrl,
    this.localImagePath,
    this.previewImageUrl,
    this.controllerBuilder,
    this.localUploadHandler,
    this.externalFallbackHandler,
  });

  @override
  State<GoogleLensScreen> createState() => _GoogleLensScreenState();
}

enum _LensMenuAction { forward, reload, copyLink, openExternal }

class _GoogleLensScreenState extends State<GoogleLensScreen> {
  static const Color _bgColor = Color(0xFF0B0E14);
  static const Color _appBarColor = Color(0xFF111622);
  static const Color _accentCyan = Color(0xFF00E5FF);

  late final WebViewController _controller;
  bool _canGoBack = false;
  bool _canGoForward = false;
  bool _isUploadingLocal = false;
  bool _isPageLoading = true;
  double _progress = 0.0;
  String? _currentUrl;
  String? _pageTitle;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.initialUrl;
    _controller = _createConfiguredController();
    _startInitialLoad();
  }

  WebViewController _createConfiguredController() {
    final controller = widget.controllerBuilder?.call() ?? WebViewController();
    controller
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(_bgColor)
      ..setUserAgent(GoogleLensService.mobileChromeUserAgent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (!mounted) return;
            setState(() {
              _progress = (progress.clamp(0, 100)) / 100.0;
            });
          },
          onPageStarted: (url) {
            if (!mounted) return;
            setState(() {
              _currentUrl = url;
              _isPageLoading = true;
              _errorMessage = null;
            });
            _refreshHistoryState();
          },
          onPageFinished: (url) async {
            if (!mounted) return;
            String? title;
            try {
              title = await _controller.getTitle();
            } catch (_) {}
            if (!mounted) return;
            setState(() {
              _currentUrl = url;
              _pageTitle = _cleanPageTitle(title);
              _isPageLoading = false;
              _progress = 1.0;
            });
            await _refreshHistoryState();
          },
          onUrlChange: (change) {
            if (!mounted || change.url == null) return;
            setState(() {
              _currentUrl = change.url;
            });
            _refreshHistoryState();
          },
          onWebResourceError: (error) {
            if (!mounted) return;
            // Ignore subresource errors (analytics/ads/favicons) so the main Lens page remains interactive.
            if (error.isForMainFrame == false) return;
            setState(() {
              _isPageLoading = false;
              _errorMessage = error.description.isNotEmpty
                  ? error.description
                  : 'Failed to load Google Lens results.';
            });
          },
          onNavigationRequest: _handleNavigationRequest,
        ),
      );
    return controller;
  }

  String? _cleanPageTitle(String? title) {
    final trimmed = title?.trim();
    if (trimmed == null || trimmed.isEmpty || trimmed == 'about:blank') {
      return null;
    }
    return trimmed;
  }

  Future<void> _startInitialLoad() async {
    final initialUrl = widget.initialUrl?.trim();
    if (initialUrl != null && initialUrl.isNotEmpty) {
      await _loadWebUrl(initialUrl);
      return;
    }

    final localPath = widget.localImagePath?.trim();
    if (localPath != null && localPath.isNotEmpty) {
      await _uploadAndOpenLocalImage(localPath);
      return;
    }

    if (!mounted) return;
    setState(() {
      _isPageLoading = false;
      _errorMessage = 'No image source available for Google Lens.';
    });
  }

  Future<void> _uploadAndOpenLocalImage(String localPath) async {
    if (!mounted) return;
    setState(() {
      _isUploadingLocal = true;
      _isPageLoading = true;
      _errorMessage = null;
      _progress = 0.2;
    });

    final handler =
        widget.localUploadHandler ?? GoogleLensService.uploadLocalImageForLensUrl;
    final lensResultUrl = await handler(localPath);
    if (!mounted) return;

    if (lensResultUrl == null || lensResultUrl.isEmpty) {
      setState(() {
        _isUploadingLocal = false;
        _isPageLoading = false;
        _errorMessage =
            'Could not upload this photo to Google Lens. Check your connection or open it in the Google Lens app.';
      });
      return;
    }

    setState(() {
      _isUploadingLocal = false;
      _currentUrl = lensResultUrl;
    });
    await _loadWebUrl(lensResultUrl);
  }

  Future<void> _loadWebUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      if (!mounted) return;
      setState(() {
        _isPageLoading = false;
        _errorMessage = 'Invalid Google Lens URL.';
      });
      return;
    }

    try {
      await _controller.loadRequest(uri);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isPageLoading = false;
        _errorMessage = 'Could not open Google Lens page.';
      });
    }
  }

  NavigationDecision _handleNavigationRequest(NavigationRequest request) {
    final decision = GoogleLensService.classifyNavigationUrl(
      request.url,
      isMainFrame: request.isMainFrame,
    );
    if (decision.allowInWebView) {
      return NavigationDecision.navigate;
    }
    if (decision.fallbackWebUrl != null) {
      unawaited(_loadWebUrl(decision.fallbackWebUrl!));
    }
    return NavigationDecision.prevent;
  }

  Future<void> _refreshHistoryState() async {
    try {
      final back = await _controller.canGoBack();
      final forward = await _controller.canGoForward();
      if (!mounted) return;
      if (back != _canGoBack || forward != _canGoForward) {
        setState(() {
          _canGoBack = back;
          _canGoForward = forward;
        });
      }
    } catch (_) {}
  }

  Future<void> _handleSystemBack() async {
    try {
      if (await _controller.canGoBack()) {
        await _controller.goBack();
        await _refreshHistoryState();
        return;
      }
    } catch (_) {}

    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _stepBackInWebView() async {
    try {
      if (await _controller.canGoBack()) {
        await _controller.goBack();
        await _refreshHistoryState();
      }
    } catch (_) {}
  }

  Future<void> _stepForwardInWebView() async {
    try {
      if (await _controller.canGoForward()) {
        await _controller.goForward();
        await _refreshHistoryState();
      }
    } catch (_) {}
  }

  Future<void> _reload() async {
    if ((_currentUrl == null || _currentUrl!.isEmpty) &&
        widget.localImagePath != null &&
        widget.localImagePath!.isNotEmpty) {
      await _uploadAndOpenLocalImage(widget.localImagePath!);
      return;
    }
    if (_errorMessage != null &&
        _currentUrl != null &&
        _currentUrl!.isNotEmpty) {
      if (mounted) {
        setState(() {
          _errorMessage = null;
          _isPageLoading = true;
        });
      }
      await _loadWebUrl(_currentUrl!);
      return;
    }
    if (mounted) {
      setState(() {
        _errorMessage = null;
        _isPageLoading = true;
      });
    }
    try {
      await _controller.reload();
    } catch (_) {
      if (_currentUrl != null && _currentUrl!.isNotEmpty) {
        await _loadWebUrl(_currentUrl!);
      }
    }
  }

  Future<void> _copyLink() async {
    final target = _currentUrl ?? widget.initialUrl ?? widget.previewImageUrl;
    if (target == null || target.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: target));
    if (!mounted) return;
    AppSnackBar.show(context, message: 'Copied link to clipboard');
  }

  Future<void> _openInExternalApp() async {
    if (widget.externalFallbackHandler != null) {
      await widget.externalFallbackHandler!();
      return;
    }
    await GoogleLensService.openExternalFallback(
      context: context,
      imageUrl: _currentUrl ?? widget.previewImageUrl ?? widget.initialUrl,
      localPath: widget.localImagePath,
    );
  }

  String get _subtitleText {
    if (_isUploadingLocal) return 'Uploading image...';
    if (_pageTitle != null && _pageTitle!.isNotEmpty) return _pageTitle!;
    final uri = _currentUrl != null ? Uri.tryParse(_currentUrl!) : null;
    if (uri != null && uri.host.isNotEmpty) return uri.host;
    return 'Visual search';
  }

  @override
  Widget build(BuildContext context) {
    final showProgressBar = _isUploadingLocal || (_isPageLoading && _progress < 1.0);
    final isApple = isAppleDesktopPlatform();
    final mod = isApple ? 'Cmd' : 'Ctrl';

    return DesktopMediaViewerShortcuts(
      onPrevious: _canGoBack ? () => unawaited(_stepBackInWebView()) : null,
      onNext: _canGoForward ? () => unawaited(_stepForwardInWebView()) : null,
      onReload: () => unawaited(_reload()),
      onEscape: () => unawaited(_handleSystemBack()),
      accentColor: _accentCyan,
      helpEntries: [
        const DesktopShortcutEntry(keys: 'Left / Right', description: 'Navigate web history'),
        DesktopShortcutEntry(keys: '$mod+R', description: 'Reload results'),
        const DesktopShortcutEntry(keys: 'Esc', description: 'Back or close Google Lens'),
      ],
      child: PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        unawaited(_handleSystemBack());
      },
      child: Scaffold(
        backgroundColor: _bgColor,
        appBar: AppBar(
          backgroundColor: _appBarColor,
          foregroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleSpacing: 0,
          leading: IconButton(
            icon: const Icon(Icons.close_rounded),
            tooltip: 'Close Google Lens',
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: Row(
            children: [
              _LensPreviewThumbnail(
                localImagePath: widget.localImagePath,
                previewImageUrl: widget.previewImageUrl,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Google Lens',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      _subtitleText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Colors.white60,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            if (_canGoBack)
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
                tooltip: 'Web Back',
                onPressed: _stepBackInWebView,
              ),
            IconButton(
              icon: const Icon(Icons.refresh_rounded, size: 21),
              tooltip: 'Reload',
              onPressed: _reload,
            ),
            PopupMenuButton<_LensMenuAction>(
              color: const Color(0xFF1A2130),
              icon: const Icon(Icons.more_vert_rounded),
              tooltip: 'More options',
              onSelected: (action) {
                switch (action) {
                  case _LensMenuAction.forward:
                    unawaited(_stepForwardInWebView());
                  case _LensMenuAction.reload:
                    unawaited(_reload());
                  case _LensMenuAction.copyLink:
                    unawaited(_copyLink());
                  case _LensMenuAction.openExternal:
                    unawaited(_openInExternalApp());
                }
              },
              itemBuilder: (context) => [
                if (_canGoForward)
                  const PopupMenuItem(
                    value: _LensMenuAction.forward,
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.arrow_forward_rounded, color: Colors.white),
                      title: Text('Forward', style: TextStyle(color: Colors.white)),
                    ),
                  ),
                const PopupMenuItem(
                  value: _LensMenuAction.reload,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.refresh_rounded, color: Colors.white),
                    title: Text('Reload page', style: TextStyle(color: Colors.white)),
                  ),
                ),
                const PopupMenuItem(
                  value: _LensMenuAction.copyLink,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.link_rounded, color: Colors.white),
                    title: Text('Copy link', style: TextStyle(color: Colors.white)),
                  ),
                ),
                const PopupMenuItem(
                  value: _LensMenuAction.openExternal,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.open_in_new_rounded, color: Colors.white),
                    title: Text(
                      'Open in external app',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(2.5),
            child: showProgressBar
                ? LinearProgressIndicator(
                    minHeight: 2.5,
                    value: (_isUploadingLocal || _progress <= 0.05)
                        ? null
                        : _progress,
                    backgroundColor: Colors.white12,
                    valueColor: const AlwaysStoppedAnimation<Color>(_accentCyan),
                  )
                : const SizedBox(height: 2.5),
          ),
        ),
        body: SafeArea(
          top: false,
          child: _buildBody(),
        ),
      ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isUploadingLocal) {
      return const _LensStatusCard(
        isLoading: true,
        message: 'Uploading photo to Google Lens...',
      );
    }

    if (_errorMessage != null) {
      return _LensStatusCard(
        isLoading: false,
        message: _errorMessage!,
        onRetry: _reload,
        onOpenExternal: _openInExternalApp,
      );
    }

    return WebViewWidget(controller: _controller);
  }
}

class _LensPreviewThumbnail extends StatelessWidget {
  final String? localImagePath;
  final String? previewImageUrl;

  const _LensPreviewThumbnail({
    required this.localImagePath,
    required this.previewImageUrl,
  });

  @override
  Widget build(BuildContext context) {
    final localFile = (localImagePath != null && localImagePath!.isNotEmpty)
        ? File(localImagePath!)
        : null;
    final cleanUrl = sanitizeMediaUrl(previewImageUrl);

    Widget child = const Padding(
      padding: EdgeInsets.all(4),
      child: GoogleLensIcon(size: 18),
    );

    if (localFile != null && localFile.existsSync()) {
      child = Image.file(
        localFile,
        fit: BoxFit.cover,
        cacheWidth: 96,
        errorBuilder: (_, _, _) => const Padding(
          padding: EdgeInsets.all(4),
          child: GoogleLensIcon(size: 18),
        ),
      );
    } else if (cleanUrl != null &&
        (cleanUrl.startsWith('http://') || cleanUrl.startsWith('https://'))) {
      child = CachedNetworkImage(
        imageUrl: cleanUrl,
        fit: BoxFit.cover,
        memCacheWidth: 96,
        placeholder: (_, _) => const Padding(
          padding: EdgeInsets.all(4),
          child: GoogleLensIcon(size: 18),
        ),
        errorWidget: (_, _, _) => const Padding(
          padding: EdgeInsets.all(4),
          child: GoogleLensIcon(size: 18),
        ),
      );
    }

    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white24, width: 0.8),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _LensStatusCard extends StatelessWidget {
  final bool isLoading;
  final String message;
  final VoidCallback? onRetry;
  final VoidCallback? onOpenExternal;

  const _LensStatusCard({
    required this.isLoading,
    required this.message,
    this.onRetry,
    this.onOpenExternal,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF141A26),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const GoogleLensIcon(size: 40),
              const SizedBox(height: 16),
              if (isLoading) ...[
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF00E5FF)),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
              if (!isLoading) ...[
                const SizedBox(height: 20),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    if (onRetry != null)
                      ElevatedButton.icon(
                        onPressed: onRetry,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF00E5FF),
                          foregroundColor: Colors.black,
                        ),
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Try Again'),
                      ),
                    if (onOpenExternal != null)
                      OutlinedButton.icon(
                        onPressed: onOpenExternal,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white24),
                        ),
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: const Text('Open Externally'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
