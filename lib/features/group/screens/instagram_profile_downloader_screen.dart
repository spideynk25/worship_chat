import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/device_media_download_manager.dart';
import 'package:worship_chat/common/utils/instagram_profile_downloader_service.dart';
import 'package:worship_chat/common/utils/phone_wallpaper_service.dart';
import 'package:worship_chat/common/widgets/custom_snackbar.dart';

enum _IgFilterKind { all, photos, videos, carousels }

/// Low-memory, background-safe downloader for public Instagram user pages.
///
/// Loads lightweight thumbnails/metadata first, expands selected carousels &
/// videos on demand at full original resolution, and streams downloads straight
/// to device storage (Android Gallery album or Desktop folder) without uploading
/// to Cloudinary.
class InstagramProfileDownloaderScreen extends StatefulWidget {
  static const routeName = '/instagram-profile-downloader';

  final String? initialUsernameOrUrl;
  final bool autoLoadOnOpen;

  @visibleForTesting
  final InstagramProfileDownloaderService? profileServiceOverride;

  @visibleForTesting
  final DeviceMediaDownloadManager? downloadManagerOverride;

  const InstagramProfileDownloaderScreen({
    super.key,
    this.initialUsernameOrUrl,
    this.autoLoadOnOpen = true,
    this.profileServiceOverride,
    this.downloadManagerOverride,
  });

  @override
  State<InstagramProfileDownloaderScreen> createState() =>
      _InstagramProfileDownloaderScreenState();
}

class _InstagramProfileDownloaderScreenState
    extends State<InstagramProfileDownloaderScreen> {
  static const String _recentHandlesPrefKey = 'ig_profile_recent_handles_v1';
  static const Color _bgColor = Color(0xFF0A0912);
  static const Color _cardColor = Color(0xFF141122);
  static const Color _igPink = Color(0xFFE1306C);
  static const Color _igOrange = Color(0xFFF77737);
  static const Color _gold = Color(0xFFFFD700);

  late final TextEditingController _handleController;
  late final InstagramProfileDownloaderService _profileService;
  late final DeviceMediaDownloadManager _downloadManager;

  InstagramProfileSummary? _summary;
  final List<InstagramProfilePost> _posts = [];
  final Set<String> _selectedShortcodes = {};
  List<String> _recentHandles = [];
  _IgFilterKind _filter = _IgFilterKind.all;

  bool _isLoadingFirstPage = false;
  bool _isLoadingNextPage = false;
  bool _usedInstaloader = false;
  bool _isInstallingInstaloader = false;
  DesktopInstaloaderStatus? _desktopInstaloaderStatus;
  String? _customDesktopDirectory;
  String? _statusBanner;

  @override
  void initState() {
    super.initState();
    _profileService =
        widget.profileServiceOverride ?? InstagramProfileDownloaderService();
    _downloadManager =
        widget.downloadManagerOverride ?? DeviceMediaDownloadManager.instance;
    _handleController = TextEditingController(
      text: widget.initialUsernameOrUrl ?? '',
    );

    _loadRecentHandles();
    if (AppCapabilities.current.isDesktop) {
      _refreshDesktopEngineStatus();
    }
    if (widget.autoLoadOnOpen &&
        (widget.initialUsernameOrUrl ?? '').trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadProfile();
      });
    }
  }

  @override
  void dispose() {
    _handleController.dispose();
    super.dispose();
  }

  Future<void> _loadRecentHandles() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_recentHandlesPrefKey) ?? const [];
      if (mounted) {
        setState(() => _recentHandles = saved.take(6).toList());
      }
    } catch (_) {}
  }

  Future<void> _rememberHandle(String username) async {
    try {
      final updated = [
        username,
        ..._recentHandles.where(
          (h) => h.toLowerCase() != username.toLowerCase(),
        ),
      ].take(6).toList();
      if (mounted) {
        setState(() => _recentHandles = updated);
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_recentHandlesPrefKey, updated);
    } catch (_) {}
  }

  Future<void> _refreshDesktopEngineStatus() async {
    final status = await _profileService.checkDesktopInstaloaderStatus();
    if (mounted) {
      setState(() => _desktopInstaloaderStatus = status);
    }
  }

  Future<void> _installDesktopInstaloader() async {
    if (_isInstallingInstaloader) return;
    setState(() => _isInstallingInstaloader = true);
    final ok = await _profileService.installDesktopInstaloader();
    if (!mounted) return;
    setState(() => _isInstallingInstaloader = false);
    await _refreshDesktopEngineStatus();
    if (!mounted) return;
    if (ok) {
      AppSnackBar.success(context, 'Installed Python instaloader successfully');
    } else {
      AppSnackBar.error(
        context,
        'Could not install instaloader automatically; using built-in streaming.',
      );
    }
  }

  Future<void> _pasteFromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final raw = data?.text?.trim() ?? '';
      if (!mounted || raw.isEmpty) return;
      _handleController.text = raw;
      setState(() {});
      await _loadProfile();
    } catch (_) {}
  }

  Future<void> _pickDesktopFolder() async {
    try {
      final pickedUri = await FilePicker.pickDirectory(
        dialogTitle: 'Select Download Folder',
      );
      if (pickedUri == null || !mounted) return;
      final path = pickedUri.scheme == 'file'
          ? pickedUri.toFilePath()
          : pickedUri.toString();
      if (path.trim().isNotEmpty) {
        setState(() => _customDesktopDirectory = path.trim());
      }
    } catch (_) {}
  }

  Future<void> _loadProfile({bool bypassCache = false}) async {
    final input = _handleController.text.trim();
    if (input.isEmpty || _isLoadingFirstPage) return;
    FocusScope.of(context).unfocus();

    final normalized = InstagramProfileDownloaderService.normalizeUsername(input);
    if (normalized == null) {
      setState(() {
        _statusBanner =
            'Enter a valid Instagram @username or profile link (e.g. @poojahegde).';
      });
      return;
    }

    setState(() {
      _isLoadingFirstPage = true;
      _statusBanner = null;
      _summary = null;
      _posts.clear();
      _selectedShortcodes.clear();
      _usedInstaloader = false;
    });

    final result = await _profileService.fetchProfilePage(
      usernameInput: normalized,
      bypassCache: bypassCache,
    );
    if (!mounted) return;

    await _rememberHandle(normalized);
    if (!mounted) return;

    setState(() {
      _isLoadingFirstPage = false;
      _summary = result.summary;
      _posts
        ..clear()
        ..addAll(result.posts);
      _usedInstaloader = result.usedInstaloader;
      _statusBanner = result.errorMessage;
      // Pre-select loaded items for quick 1-tap Download All, or user can pick individually.
      _selectedShortcodes
        ..clear()
        ..addAll(result.posts.map((p) => p.shortcode));
    });
  }

  Future<void> _loadNextPage() async {
    final summary = _summary;
    if (summary == null ||
        !summary.hasMorePages ||
        summary.nextCursor == null ||
        _isLoadingNextPage) {
      return;
    }

    setState(() => _isLoadingNextPage = true);
    final nextRes = await _profileService.fetchProfilePage(
      usernameInput: summary.username,
      cursor: summary.nextCursor,
      knownUserId: summary.userId,
    );
    if (!mounted) return;

    final existingCodes = _posts.map((p) => p.shortcode).toSet();
    final appended = nextRes.posts
        .where((p) => !existingCodes.contains(p.shortcode))
        .toList();

    setState(() {
      _isLoadingNextPage = false;
      if (nextRes.summary != null) {
        _summary = summary.copyWith(
          hasMorePages: nextRes.summary!.hasMorePages,
          nextCursor: nextRes.summary!.nextCursor,
        );
      } else {
        _summary = summary.copyWith(hasMorePages: false);
      }
      _posts.addAll(appended);
      if (nextRes.errorMessage != null) {
        _statusBanner = nextRes.errorMessage;
      }
    });
  }

  List<InstagramProfilePost> get _filteredPosts {
    switch (_filter) {
      case _IgFilterKind.all:
        return _posts;
      case _IgFilterKind.photos:
        return _posts.where((p) => !p.isVideo && !p.isCarousel).toList();
      case _IgFilterKind.videos:
        return _posts.where((p) => p.isVideo).toList();
      case _IgFilterKind.carousels:
        return _posts.where((p) => p.isCarousel).toList();
    }
  }

  List<InstagramProfilePost> get _selectedPosts =>
      _posts.where((p) => _selectedShortcodes.contains(p.shortcode)).toList();

  Future<void> _startBackgroundDownload() async {
    final selected = _selectedPosts;
    final username = _summary?.username ??
        InstagramProfileDownloaderService.normalizeUsername(
          _handleController.text,
        );
    if (selected.isEmpty || username == null) return;

    await _downloadManager.enqueuePostsDownload(
      username: username,
      posts: selected,
      desktopTargetDirectory: _customDesktopDirectory,
    );
    if (!mounted) return;
    AppSnackBar.success(
      context,
      'Started background download for ${selected.length} post${selected.length == 1 ? '' : 's'} to device',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = AppCapabilities.current.isDesktop;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final gridCols = screenWidth >= 1000
        ? 5
        : screenWidth >= 680
            ? 4
            : 3;

    final filtered = _filteredPosts;
    final selected = _selectedPosts;
    final selectedFileEstimate =
        selected.fold<int>(0, (sum, p) => sum + p.mediaCount);

    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: const Color(0xFF120F1D),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.download_for_offline_rounded, color: _igPink, size: 20),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Instagram Profile Downloader',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (isDesktop)
            IconButton(
              tooltip: 'Choose Download Folder',
              icon: const Icon(Icons.folder_open_rounded, color: _gold, size: 20),
              onPressed: _pickDesktopFolder,
            ),
          if (_summary != null)
            IconButton(
              tooltip: 'Refresh Profile',
              icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
              onPressed: () => _loadProfile(bypassCache: true),
            ),
        ],
      ),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildSearchBar(isDesktop),
                  if (_recentHandles.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    _buildRecentHandleChips(),
                  ],
                  const SizedBox(height: 10),
                  _buildDestinationAndEngineStrip(isDesktop),
                  ValueListenableBuilder<DeviceDownloadJobSnapshot>(
                    valueListenable: _downloadManager.stateNotifier,
                    builder: (context, job, _) {
                      if (job.status == DeviceDownloadStatus.idle) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: _buildBackgroundJobCard(job, isDesktop),
                      );
                    },
                  ),
                  if (_statusBanner != null) ...[
                    const SizedBox(height: 10),
                    _buildAlertBanner(_statusBanner!),
                  ],
                  if (_isLoadingFirstPage) ...[
                    const SizedBox(height: 28),
                    const Center(
                      child: Column(
                        children: [
                          CircularProgressIndicator(color: _igPink),
                          SizedBox(height: 12),
                          Text(
                            'Loading lightweight public grid preview...',
                            style: TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ] else if (_summary != null) ...[
                    const SizedBox(height: 12),
                    _buildProfileCard(_summary!),
                    const SizedBox(height: 12),
                    _buildFilterAndSelectBar(filtered),
                  ] else ...[
                    const SizedBox(height: 24),
                    _buildEmptyIntroCard(isDesktop),
                  ],
                ],
              ),
            ),
          ),
          if (filtered.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: gridCols,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  childAspectRatio: 0.88,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) => _buildGridTile(filtered[index]),
                  childCount: filtered.length,
                ),
              ),
            ),
          if (_summary?.hasMorePages == true && !_isLoadingFirstPage)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                child: Center(
                  child: OutlinedButton.icon(
                    onPressed: _isLoadingNextPage ? null : _loadNextPage,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _gold,
                      side: BorderSide(color: _gold.withValues(alpha: 0.45)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: _isLoadingNextPage
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _gold,
                            ),
                          )
                        : const Icon(Icons.expand_more_rounded),
                    label: Text(
                      _isLoadingNextPage
                          ? 'Loading older posts...'
                          : 'Load More Posts',
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: _posts.isEmpty
          ? null
          : SafeArea(
              child: ValueListenableBuilder<DeviceDownloadJobSnapshot>(
                valueListenable: _downloadManager.stateNotifier,
                builder: (context, job, _) {
                  final busy = job.isActive;
                  return Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF120F1D),
                      border: Border(
                        top: BorderSide(
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                      ),
                    ),
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed:
                            (selected.isEmpty || busy) ? null : _startBackgroundDownload,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _igPink,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: const Color(0xFF262235),
                          disabledForegroundColor: Colors.grey[500],
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: Icon(
                          busy
                              ? Icons.downloading_rounded
                              : Icons.download_rounded,
                        ),
                        label: Text(
                          busy
                              ? 'Background Download Running...'
                              : selected.isEmpty
                                  ? 'Select posts to download'
                                  : 'Download $selectedFileEstimate Actual-Quality File${selectedFileEstimate == 1 ? '' : 's'} to Device',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }

  Widget _buildSearchBar(bool isDesktop) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _handleController,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Enter @username or instagram.com/user/',
              hintStyle: TextStyle(color: Colors.grey[500], fontSize: 13),
              prefixIcon: const Icon(
                Icons.alternate_email_rounded,
                color: _igOrange,
                size: 19,
              ),
              suffixIcon: IconButton(
                tooltip: 'Paste',
                icon: const Icon(
                  Icons.content_paste_rounded,
                  color: Colors.white70,
                  size: 18,
                ),
                onPressed: _pasteFromClipboard,
              ),
              filled: true,
              fillColor: _cardColor,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.12),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.12),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _igPink),
              ),
            ),
            onSubmitted: (_) => _loadProfile(),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 46,
          child: ElevatedButton(
            onPressed: _isLoadingFirstPage ? null : () => _loadProfile(),
            style: ElevatedButton.styleFrom(
              backgroundColor: _gold,
              foregroundColor: const Color(0xFF0E0B16),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text(
              'Load',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRecentHandleChips() {
    return SizedBox(
      height: 30,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _recentHandles.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final handle = _recentHandles[i];
          return GestureDetector(
            onTap: () {
              _handleController.text = handle;
              _loadProfile();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _cardColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.12),
                ),
              ),
              child: Text(
                '@$handle',
                style: const TextStyle(color: Colors.white70, fontSize: 11.5),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildDestinationAndEngineStrip(bool isDesktop) {
    final instaStatus = _desktopInstaloaderStatus;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.save_alt_rounded, size: 15, color: _gold),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  isDesktop
                      ? (_customDesktopDirectory != null
                          ? 'Folder: $_customDesktopDirectory'
                          : 'Folder: Downloads/Worship Chat/Instagram')
                      : 'Saves directly to Device Gallery (Worship Chat album)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.grey[300], fontSize: 11.5),
                ),
              ),
            ],
          ),
          if (isDesktop && instaStatus != null)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  instaStatus.instaloaderAvailable
                      ? Icons.check_circle_rounded
                      : Icons.memory_rounded,
                  size: 14,
                  color: instaStatus.instaloaderAvailable
                      ? const Color(0xFF00E676)
                      : Colors.amber,
                ),
                const SizedBox(width: 5),
                Text(
                  _usedInstaloader || instaStatus.instaloaderAvailable
                      ? 'Python instaloader ready'
                      : (instaStatus.pythonAvailable
                          ? 'instaloader not installed'
                          : 'Streaming HTTP mode'),
                  style: TextStyle(color: Colors.grey[300], fontSize: 11.5),
                ),
                if (instaStatus.pythonAvailable &&
                    !instaStatus.instaloaderAvailable) ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _isInstallingInstaloader
                        ? null
                        : _installDesktopInstaloader,
                    child: Text(
                      _isInstallingInstaloader ? 'Installing...' : 'Install',
                      style: const TextStyle(
                        color: _gold,
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildBackgroundJobCard(
    DeviceDownloadJobSnapshot job,
    bool isDesktop,
  ) {
    final isPaused = job.status == DeviceDownloadStatus.paused;
    final isDone = job.status == DeviceDownloadStatus.completed;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1A162B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: (isDone ? const Color(0xFF00E676) : _igPink)
              .withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isDone
                    ? Icons.check_circle_rounded
                    : isPaused
                        ? Icons.pause_circle_filled_rounded
                        : Icons.downloading_rounded,
                size: 18,
                color: isDone ? const Color(0xFF00E676) : _gold,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '@${job.username} • ${job.currentLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (job.isActive) ...[
                IconButton(
                  tooltip: isPaused ? 'Resume' : 'Pause',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    color: _gold,
                    size: 19,
                  ),
                  onPressed: isPaused
                      ? _downloadManager.resume
                      : _downloadManager.pause,
                ),
                IconButton(
                  tooltip: 'Cancel',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.close_rounded,
                    color: Colors.redAccent,
                    size: 19,
                  ),
                  onPressed: _downloadManager.cancel,
                ),
              ],
              if (isDesktop &&
                  isDone &&
                  job.lastSavedDirectory != null &&
                  job.lastSavedDirectory!.isNotEmpty)
                TextButton.icon(
                  onPressed: () {
                    PhoneWallpaperService().revealInFileManager(
                      job.lastSavedDirectory!,
                    );
                  },
                  icon: const Icon(Icons.folder_open_rounded, size: 15),
                  label: const Text('Open', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
          if (job.totalItems > 0) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: job.fraction,
                minHeight: 5,
                backgroundColor: Colors.white12,
                valueColor: AlwaysStoppedAnimation<Color>(
                  isDone ? const Color(0xFF00E676) : _igPink,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAlertBanner(String message) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: Colors.orangeAccent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.orangeAccent.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, color: Colors.orangeAccent, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileCard(InstagramProfileSummary summary) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: const Color(0xFF282040),
            backgroundImage: summary.profilePicUrl.isNotEmpty
                ? CachedNetworkImageProvider(
                    summary.profilePicUrl,
                    maxWidth: 128,
                    maxHeight: 128,
                  )
                : null,
            child: summary.profilePicUrl.isEmpty
                ? const Icon(Icons.person_rounded, color: _gold)
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        summary.fullName.isNotEmpty
                            ? summary.fullName
                            : '@${summary.username}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                    if (summary.isVerified) ...[
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.verified_rounded,
                        color: Colors.lightBlueAccent,
                        size: 14,
                      ),
                    ],
                  ],
                ),
                Text(
                  '@${summary.username} • ${summary.totalPostsCount} posts',
                  style: TextStyle(color: Colors.grey[400], fontSize: 12),
                ),
                if (summary.biography.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    summary.biography,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.grey[300], fontSize: 11.5),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterAndSelectBar(List<InstagramProfilePost> filtered) {
    final photoCount = _posts.where((p) => !p.isVideo && !p.isCarousel).length;
    final videoCount = _posts.where((p) => p.isVideo).length;
    final carouselCount = _posts.where((p) => p.isCarousel).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _FilterChipPill(
                label: 'All (${_posts.length})',
                selected: _filter == _IgFilterKind.all,
                onTap: () => setState(() => _filter = _IgFilterKind.all),
              ),
              const SizedBox(width: 6),
              _FilterChipPill(
                label: 'Photos ($photoCount)',
                selected: _filter == _IgFilterKind.photos,
                onTap: () => setState(() => _filter = _IgFilterKind.photos),
              ),
              const SizedBox(width: 6),
              _FilterChipPill(
                label: 'Videos ($videoCount)',
                selected: _filter == _IgFilterKind.videos,
                onTap: () => setState(() => _filter = _IgFilterKind.videos),
              ),
              const SizedBox(width: 6),
              _FilterChipPill(
                label: 'Slides ($carouselCount)',
                selected: _filter == _IgFilterKind.carousels,
                onTap: () => setState(() => _filter = _IgFilterKind.carousels),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _SmallActionButton(
              label: 'Select All',
              onTap: () {
                setState(() {
                  _selectedShortcodes.addAll(filtered.map((p) => p.shortcode));
                });
              },
            ),
            _SmallActionButton(
              label: 'Latest 15',
              onTap: () {
                setState(() {
                  _selectedShortcodes
                    ..clear()
                    ..addAll(filtered.take(15).map((p) => p.shortcode));
                });
              },
            ),
            _SmallActionButton(
              label: 'Clear',
              onTap: () => setState(() => _selectedShortcodes.clear()),
            ),
            Text(
              '${_selectedPosts.length} of ${_posts.length} selected',
              style: const TextStyle(
                color: _gold,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildGridTile(InstagramProfilePost post) {
    final isSelected = _selectedShortcodes.contains(post.shortcode);
    return GestureDetector(
      onTap: () {
        setState(() {
          if (isSelected) {
            _selectedShortcodes.remove(post.shortcode);
          } else {
            _selectedShortcodes.add(post.shortcode);
          }
        });
      },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? _gold : Colors.white.withValues(alpha: 0.14),
            width: isSelected ? 2.2 : 1,
          ),
          color: _cardColor,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (post.thumbnailUrl.isNotEmpty)
                CachedNetworkImage(
                  imageUrl: post.thumbnailUrl,
                  memCacheWidth: 260,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => Container(color: _cardColor),
                  errorWidget: (_, _, _) => Center(
                    child: Icon(
                      post.isVideo ? Icons.videocam_rounded : Icons.image_rounded,
                      color: Colors.white30,
                    ),
                  ),
                )
              else
                Center(
                  child: Icon(
                    post.isVideo ? Icons.videocam_rounded : Icons.image_rounded,
                    color: Colors.white30,
                  ),
                ),
              Positioned(
                top: 6,
                right: 6,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: isSelected ? _gold : Colors.black54,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white70),
                  ),
                  child: isSelected
                      ? const Icon(
                          Icons.check_rounded,
                          size: 14,
                          color: Colors.black,
                        )
                      : null,
                ),
              ),
              Positioned(
                left: 6,
                bottom: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    post.typeBadge,
                    style: TextStyle(
                      color: post.isVideo ? _igOrange : _gold,
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyIntroCard(bool isDesktop) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        children: [
          const Icon(Icons.photo_camera_back_rounded, size: 38, color: _igPink),
          const SizedBox(height: 10),
          const Text(
            'Save Public Instagram Media to Device',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isDesktop
                ? 'Loads public profile photos, carousels, and Reels with Python instaloader or HTTP streaming, then saves actual full-resolution files cleanly in the background.'
                : 'Low-memory paged browser + background foreground service download. Saves actual original-resolution photos and videos directly to your phone without uploading to cloud.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey[400], fontSize: 12.5, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChipPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFFE1306C).withValues(alpha: 0.22)
              : const Color(0xFF141122),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? const Color(0xFFE1306C)
                : Colors.white.withValues(alpha: 0.12),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? const Color(0xFFFF85A2) : Colors.white70,
            fontSize: 12,
            fontWeight: selected ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _SmallActionButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _SmallActionButton({
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
