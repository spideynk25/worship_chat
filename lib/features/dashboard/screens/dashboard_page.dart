import 'dart:async';
import 'dart:developer';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/desktop_shortcuts.dart';
import 'package:worship_chat/common/widgets/skeleton_loader.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';
import 'package:worship_chat/features/assistant/screens/ai_assistant_screen.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_avatar.dart';
import 'package:worship_chat/features/bookmark/controller/bookmark_controller.dart';
import 'package:worship_chat/features/bookmark/screens/bookmark_screen.dart';
import 'package:worship_chat/features/dashboard/controller/event_controller.dart';
import 'package:worship_chat/features/dashboard/providers/todo_providers.dart';
import 'package:worship_chat/features/dashboard/screens/event_calender_page.dart';
import 'package:worship_chat/features/dashboard/widgets/desktop_media_target_sheet.dart';
import 'package:worship_chat/features/dashboard/widgets/event_shortcuts_widget.dart';
import 'package:worship_chat/features/dashboard/widgets/recent_gallery_photos_section.dart';
import 'package:worship_chat/features/dashboard/widgets/today_birthdays_slideshow_widget.dart';
import 'package:worship_chat/features/dashboard/widgets/todo_page.dart';
import 'package:worship_chat/features/group/screens/folder_gallery_screen.dart';
import 'package:worship_chat/features/group/services/desktop_media_intake_service.dart';
import 'package:worship_chat/features/status/controller/status_controller.dart';
import 'package:worship_chat/features/status/widgets/status_stories_strip.dart';
import 'package:worship_chat/models/bookmark_model.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_gallery_image.dart';

class DashboardPage extends ConsumerStatefulWidget {
  /// Tracks whether the Dashboard tab is currently the visible Home tab so
  /// desktop drag-and-drop / paste only intercepts when Dashboard is focused.
  static final ValueNotifier<bool> activeDashboardNotifier =
      ValueNotifier<bool>(true);

  /// Optional test overrides to inject status/gallery content without Firebase.
  @visibleForTesting
  final List<Map<String, dynamic>>? overrideStatuses;

  @visibleForTesting
  final List<GroupModel>? overrideGalleryGroups;

  @visibleForTesting
  final List<GroupGalleryImage>? overrideGalleryImages;

  const DashboardPage({
    super.key,
    this.overrideStatuses,
    this.overrideGalleryGroups,
    this.overrideGalleryImages,
  });

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  final GlobalKey<RecentGalleryPhotosSectionState> _recentGalleryKey =
      GlobalKey<RecentGalleryPhotosSectionState>();

  StreamSubscription<bool>? _dragHoverSubscription;
  StreamSubscription<List<String>>? _droppedPathsSubscription;
  StreamSubscription<void>? _pasteTriggerSubscription;
  bool _isDragHovering = false;
  bool _isProcessingIntake = false;
  bool _acquiredDesktopIntake = false;
  DateTime? _lastShortcutPasteAt;

  String get currentUserId {
    try {
      return FirebaseAuth.instance.currentUser?.uid ?? '';
    } catch (_) {
      return '';
    }
  }
  bool _imagesPreloaded = false;
  bool _imageLoadFailed = false;

  bool get _isDashboardIntakeActive =>
      mounted &&
      (ModalRoute.of(context)?.isCurrent ?? true) &&
      DashboardPage.activeDashboardNotifier.value;

  @override
  void initState() {
    super.initState();
    DashboardPage.activeDashboardNotifier.addListener(_onDashboardTabActivityChanged);
    if (AppCapabilities.current.isDesktop) {
      _setupDesktopMediaIntake();
    }
  }

  void _onDashboardTabActivityChanged() {
    if (!mounted) return;
    if (!DashboardPage.activeDashboardNotifier.value && _isDragHovering) {
      setState(() => _isDragHovering = false);
    }
    _syncDesktopPasteRegistration();
  }

  void _setupDesktopMediaIntake() {
    final intake = DesktopMediaIntakeService.instance;
    _syncDesktopPasteRegistration();
    _dragHoverSubscription = intake.dragHoverStream.listen((hovering) {
      if (!mounted) return;
      final isActive = hovering && _isDashboardIntakeActive;
      if (_isDragHovering != isActive) {
        setState(() => _isDragHovering = isActive);
      }
    });
    _droppedPathsSubscription = intake.droppedPathsStream.listen((paths) {
      if (!_isDashboardIntakeActive) return;
      if (_isDragHovering) {
        setState(() => _isDragHovering = false);
      }
      _handleDesktopMediaPaths(paths, fromDrop: true);
    });
    _pasteTriggerSubscription = intake.pasteTriggerStream.listen((_) {
      if (!_isDashboardIntakeActive) return;
      _handleDesktopPaste(isShortcut: true);
    });
  }

  void _syncDesktopPasteRegistration() {
    final shouldAcquire =
        AppCapabilities.current.isDesktop &&
        DashboardPage.activeDashboardNotifier.value;
    if (shouldAcquire && !_acquiredDesktopIntake) {
      _acquiredDesktopIntake = true;
      DesktopMediaIntakeService.instance.acquireNativePaste();
    } else if (!shouldAcquire && _acquiredDesktopIntake) {
      _acquiredDesktopIntake = false;
      DesktopMediaIntakeService.instance.releaseNativePaste();
    }
  }

  @override
  void dispose() {
    DashboardPage.activeDashboardNotifier.removeListener(_onDashboardTabActivityChanged);
    _dragHoverSubscription?.cancel();
    _droppedPathsSubscription?.cancel();
    _pasteTriggerSubscription?.cancel();
    if (_acquiredDesktopIntake) {
      _acquiredDesktopIntake = false;
      DesktopMediaIntakeService.instance.releaseNativePaste();
    }
    super.dispose();
  }

  Future<void> _handleDesktopPaste({bool isShortcut = false}) async {
    if (!_isDashboardIntakeActive || isEditableTextFocused()) return;
    final now = DateTime.now();
    if (_isProcessingIntake) return;
    if (isShortcut &&
        _lastShortcutPasteAt != null &&
        now.difference(_lastShortcutPasteAt!).inMilliseconds < 80) {
      return;
    }
    if (isShortcut) {
      _lastShortcutPasteAt = now;
    }

    _isProcessingIntake = true;
    try {
      final paths =
          await DesktopMediaIntakeService.instance.readClipboardMediaPaths();
      if (!mounted) return;
      if (paths.isEmpty) {
        AppSnackBar.show(
          context,
          message: 'Clipboard does not contain an image or video.',
        );
        return;
      }
      await _processDesktopMediaPaths(paths, fromDrop: false);
    } finally {
      _isProcessingIntake = false;
    }
  }

  Future<void> _handleDesktopMediaPaths(
    List<String> rawPaths, {
    required bool fromDrop,
  }) async {
    if (!_isDashboardIntakeActive || _isProcessingIntake) return;
    _isProcessingIntake = true;
    try {
      await _processDesktopMediaPaths(rawPaths, fromDrop: fromDrop);
    } finally {
      _isProcessingIntake = false;
    }
  }

  Future<void> _processDesktopMediaPaths(
    List<String> rawPaths, {
    required bool fromDrop,
  }) async {
    if (fromDrop && rawPaths.length == 1) {
      final raw = rawPaths.first.trim();
      final singlePath = raw.startsWith('file://')
          ? (Uri.tryParse(raw)?.toFilePath() ?? raw)
          : raw;
      if (singlePath.isNotEmpty &&
          (FileSystemEntity.isDirectorySync(singlePath) ||
              (singlePath.toLowerCase().endsWith('.zip') &&
                  File(singlePath).existsSync()))) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => FolderGalleryScreen(
              initialFolderPath: singlePath,
            ),
          ),
        );
        return;
      }
    }

    final batch =
        await DesktopMediaIntakeService.instance.classifyPaths(rawPaths);
    if (!mounted) return;
    if (batch.isEmpty) {
      AppSnackBar.show(
        context,
        message: fromDrop
            ? 'No supported photos or videos found in dropped files.'
            : 'Clipboard does not contain an image or video.',
      );
      return;
    }

    await DesktopMediaTargetSheet.show(
      context,
      imageFiles: batch.imageFiles,
      videoFiles: batch.videoFiles,
      unsupportedCount: batch.unsupportedCount,
      overrideGroups: widget.overrideGalleryGroups,
    );
    if (mounted) {
      unawaited(_recentGalleryKey.currentState?.refresh());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_imagesPreloaded) {
      _preloadImages();
      _imagesPreloaded = true;
    }
  }

  Future<void> _preloadImages() async {
    try {
      if (!mounted) return;
      await precacheImage(const AssetImage('assets/images/img1.png'), context);
      if (!mounted) return;
      await precacheImage(const AssetImage('assets/images/img2.png'), context);
      if (!mounted) return;
      await precacheImage(const AssetImage('assets/images/img3.png'), context);
      if (mounted && _imageLoadFailed) {
        setState(() => _imageLoadFailed = false);
      }
    } catch (e) {
      log('❌ Error preloading images: $e');
      if (mounted) setState(() => _imageLoadFailed = true);
    }
  }

  Future<void> _handleRefresh() async {
    try {
      HapticFeedback.lightImpact();

      // Reload events for birthday shortcuts & celebrations slideshow
      final eventFuture =
          ref.read(eventControllerProvider.notifier).loadEvents();

      // Invalidate stream providers to trigger fresh snapshot fetch
      ref.invalidate(todosStreamProvider);
      ref.invalidate(todoStatsProvider);

      if (!AppCapabilities.current.chatEnabled) {
        ref.invalidate(statusStreamProvider);
        await _recentGalleryKey.currentState?.refresh();
      }

      // Preload images again if previously failed
      if (_imageLoadFailed) {
        await _preloadImages();
      }

      await eventFuture;
    } catch (e) {
      log('❌ Error refreshing dashboard: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final showDashboardSocialAndGallery = !AppCapabilities.current.chatEnabled;
    final isDesktop = AppCapabilities.current.isDesktop;

    Widget content = Stack(
      children: [
        RefreshIndicator(
          color: tabColor,
          backgroundColor: const Color(0xFF1B1528),
          onRefresh: _handleRefresh,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Banner: hero + stickers + action pills overlaid ──────────
                _BannerSection(
                  imageLoadFailed: _imageLoadFailed,
                  currentUserId: currentUserId,
                ),

                // ── Today's Birthday Celebrations Slideshow (Active on birthdays) ──
                const TodayBirthdaysSlideshowWidget(),

                // ── Status / Stories strip on desktop & tablet dashboards ────
                if (showDashboardSocialAndGallery) ...[
                  const SizedBox(height: 20),
                  StatusStoriesStrip(
                    currentUserUid: currentUserId,
                    showSectionHeader: true,
                    showBottomDivider: false,
                    overrideStatuses: widget.overrideStatuses,
                  ),
                ],

                // ── Birthday & Event Shortcuts ────────────────────────────────
                const SizedBox(height: 24),
                const EventShortcutsWidget(),

                // ── Recently added gallery photos on desktop & tablet dashboards ─
                if (showDashboardSocialAndGallery) ...[
                  const SizedBox(height: 24),
                  RecentGalleryPhotosSection(
                    key: _recentGalleryKey,
                    currentUserId: currentUserId,
                    overrideGroups: widget.overrideGalleryGroups,
                    overrideImages: widget.overrideGalleryImages,
                  ),
                ],

                // ── Recent bookmarks ──────────────────────────────────────────
                const SizedBox(height: 24),
                _RecentBookmarks(currentUserId: currentUserId),

                const SizedBox(height: 36),
              ],
            ),
          ),
        ),
        if (_isDragHovering)
          const DesktopDropOverlay(
            accentColor: tabColor,
            title: 'Drop photos, videos, or a folder',
            subtitle: 'Upload to any Queendom gallery, post Status, or browse folder',
          ),
      ],
    );

    if (isDesktop) {
      final isApple = isAppleDesktopPlatform();
      content = CallbackShortcuts(
        bindings: {
          SingleActivator(
            LogicalKeyboardKey.keyV,
            meta: isApple,
            control: !isApple,
          ): () => _handleDesktopPaste(isShortcut: true),
        },
        child: content,
      );
    }

    return content;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Banner Section
// img1 hero + sticker portraits + glassmorphism action pills at bottom
// ─────────────────────────────────────────────────────────────────────────────

class _BannerSection extends ConsumerWidget {
  final bool imageLoadFailed;
  final String currentUserId;
  const _BannerSection({
    required this.imageLoadFailed,
    required this.currentUserId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (imageLoadFailed) {
      return Container(height: 280, color: Colors.grey[900]);
    }

    final bookmarkCount = currentUserId.isNotEmpty
        ? ref
            .watch(bookmarkControllerProvider)
            .myBookmarks()
            .map((list) => list.length)
            .handleError((_) {})
        : Stream.value(0);

    const double bannerHeight = 250.0;

    return SizedBox(
      width: double.infinity,
      height: bannerHeight,
      child: Stack(
        fit: StackFit.expand,
        children: [
                Image.asset(
                  'assets/images/img1.png',
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.high,
                  errorBuilder: (_, _, _) =>
                      Container(color: Colors.grey[900]),
                ),

                // Dark gradient — bottom 1/2 dims for pill readability
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  height: bannerHeight * 0.55,
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Color(0xCC000000),
                          Colors.black,
                        ],
                        stops: [0.0, 0.7, 1.0],
                      ),
                    ),
                  ),
                ),

                // Side vignette
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.black.withValues(alpha: 0.3),
                          Colors.transparent,
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.3),
                        ],
                        stops: const [0.0, 0.18, 0.82, 1.0],
                      ),
                    ),
                  ),
                ),

                // ── Action pills overlay — bottom of img1 ───────────────
                Positioned(
                  bottom: 16,
                  left: 16,
                  right: 16,
                  child: StreamBuilder<int>(
                    stream: bookmarkCount,
                    initialData: 0,
                    builder: (context, snap) {
                      final count = snap.data ?? 0;
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        child: Row(
                          children: [
                            // Bookmark pill
                            _ActionPill(
                              icon: Icons.bookmark_rounded,
                              iconColor: Colors.amber,
                              label: 'Bookmarks',
                              badge: count > 0 ? '$count' : null,
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const BookmarkScreen(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            // Tasks pill
                            _ActionPill(
                              icon: Icons.task_alt_rounded,
                              iconColor: accentOrange,
                              label: 'Tasks',
                              onTap: () => Navigator.pushNamed(
                                context,
                                TodoPage.routeName,
                              ),
                            ),
                            const SizedBox(width: 10),
                            // Calendar pill
                            _ActionPill(
                              icon: Icons.calendar_today_rounded,
                              iconColor: tabColor,
                              label: 'Calendar',
                              onTap: () => Navigator.pushNamed(
                                context,
                                EventsCalendarPage.routeName,
                              ),
                            ),
                            if (ref.watch(
                              aiAssistantSettingsProvider
                                  .select((s) => s.enabled),
                            )) ...[
                              const SizedBox(width: 10),
                              // Selected AI companion pill
                              Builder(
                                builder: (context) {
                                  final aiProfile = aiCharacterById(
                                    ref.watch(
                                      aiAssistantSettingsProvider
                                          .select((s) => s.character),
                                    ),
                                  );
                                  return _ActionPill(
                                    icon: Icons.auto_awesome_rounded,
                                    iconColor: aiProfile.primaryColor,
                                    leadingWidget: AiCompanionMiniAvatar(
                                      size: 30,
                                      character: aiProfile.id,
                                    ),
                                    label: aiProfile.pillLabel,
                                    onTap: () => Navigator.pushNamed(
                                      context,
                                      AiAssistantScreen.routeName,
                                    ),
                                  );
                                },
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
  }
}


// ─────────────────────────────────────────────────────────────────────────────
// Glassmorphism Action Pill — used inside the banner overlay
// ─────────────────────────────────────────────────────────────────────────────

class _ActionPill extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Widget? leadingWidget;
  final String label;
  final String? badge;
  final VoidCallback onTap;

  const _ActionPill({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
    this.leadingWidget,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.18),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                leadingWidget ??
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: iconColor.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(icon, color: iconColor, size: 16),
                    ),
                if (badge != null)
                  Positioned(
                    top: -5,
                    right: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: iconColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        badge!,
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}



// ─────────────────────────────────────────────────────────────────────────────
// Recent Bookmarks
// ─────────────────────────────────────────────────────────────────────────────

class _RecentBookmarks extends ConsumerWidget {
  final String currentUserId;
  const _RecentBookmarks({required this.currentUserId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (currentUserId.isEmpty) return const SizedBox.shrink();
    return StreamBuilder<List<BookmarkModel>>(
      stream: ref.watch(bookmarkControllerProvider).myBookmarks(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const RecentBookmarksSkeleton();
        }
        final bookmarks = snapshot.data ?? [];
        if (bookmarks.isEmpty) return const SizedBox.shrink();

        final recent = bookmarks.take(6).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Text(
                    'RECENT BOOKMARKS',
                    style: TextStyle(
                      color: Colors.grey[500],
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const BookmarkScreen()),
                    ),
                    child: Text(
                      'See all',
                      style: TextStyle(
                        color: tabColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 110,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: recent.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final bm = recent[index];
                  return GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const BookmarkScreen()),
                    ),
                    child: Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: CachedNetworkImage(
                            imageUrl: bm.imageUrl,
                            width: 110,
                            height: 110,
                            fit: BoxFit.cover,
                          ),
                        ),
                        // Group name chip at bottom
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Colors.black87],
                              ),
                              borderRadius: BorderRadius.vertical(
                                bottom: Radius.circular(12),
                              ),
                            ),
                            child: Text(
                              bm.groupName,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 9,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        // Bookmark icon
                        const Positioned(
                          top: 4,
                          right: 4,
                          child: Icon(
                            Icons.bookmark,
                            color: Colors.amber,
                            size: 14,
                            shadows: [
                              Shadow(color: Colors.black54, blurRadius: 4),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
