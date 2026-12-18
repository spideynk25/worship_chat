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
import 'package:worship_chat/common/widgets/desktop_layout.dart';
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

  @visibleForTesting
  final String? overrideCurrentUserId;

  const DashboardPage({
    super.key,
    this.overrideStatuses,
    this.overrideGalleryGroups,
    this.overrideGalleryImages,
    this.overrideCurrentUserId,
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
    if (widget.overrideCurrentUserId != null) {
      return widget.overrideCurrentUserId!;
    }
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

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final useWideBento = width >= 940;

        final Widget scrollChild;
        if (useWideBento) {
          scrollChild = DesktopConstrainedBody(
            maxWidth: 1400,
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _BannerSection(
                  imageLoadFailed: _imageLoadFailed,
                  currentUserId: currentUserId,
                  isDesktopHero: true,
                  onDesktopPasteTap: isDesktop ? () => _handleDesktopPaste() : null,
                  onDesktopBrowseTap: isDesktop
                      ? () => FolderGalleryScreen.showPickerOptions(context)
                      : null,
                ),
                const SizedBox(height: 22),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 7,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const TodayBirthdaysSlideshowWidget(),
                          _RecentBookmarks(
                            currentUserId: currentUserId,
                            useGridLayout: true,
                            bottomSpacing: showDashboardSocialAndGallery ? 20 : 0,
                          ),
                          if (showDashboardSocialAndGallery)
                            _DesktopSectionShell(
                              child: RecentGalleryPhotosSection(
                                key: _recentGalleryKey,
                                currentUserId: currentUserId,
                                overrideGroups: widget.overrideGalleryGroups,
                                overrideImages: widget.overrideGalleryImages,
                                useGridLayout: true,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 22),
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (showDashboardSocialAndGallery) ...[
                            _DesktopSectionShell(
                              padding: const EdgeInsets.fromLTRB(4, 14, 4, 10),
                              child: StatusStoriesStrip(
                                currentUserUid: currentUserId,
                                showSectionHeader: true,
                                showBottomDivider: false,
                                overrideStatuses: widget.overrideStatuses,
                              ),
                            ),
                            const SizedBox(height: 20),
                          ],
                          const _DesktopSectionShell(
                            padding: EdgeInsets.fromLTRB(0, 14, 0, 14),
                            child: EventShortcutsWidget(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        } else {
          scrollChild = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _BannerSection(
                imageLoadFailed: _imageLoadFailed,
                currentUserId: currentUserId,
              ),
              const TodayBirthdaysSlideshowWidget(),
              if (showDashboardSocialAndGallery) ...[
                const SizedBox(height: 20),
                StatusStoriesStrip(
                  currentUserUid: currentUserId,
                  showSectionHeader: true,
                  showBottomDivider: false,
                  overrideStatuses: widget.overrideStatuses,
                ),
              ],
              const SizedBox(height: 24),
              const EventShortcutsWidget(),
              if (showDashboardSocialAndGallery) ...[
                const SizedBox(height: 24),
                RecentGalleryPhotosSection(
                  key: _recentGalleryKey,
                  currentUserId: currentUserId,
                  overrideGroups: widget.overrideGalleryGroups,
                  overrideImages: widget.overrideGalleryImages,
                ),
              ],
              const SizedBox(height: 24),
              _RecentBookmarks(currentUserId: currentUserId),
              const SizedBox(height: 36),
            ],
          );
        }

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
                child: scrollChild,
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
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Banner Section
// img1 hero + sticker portraits + glassmorphism action pills at bottom
// ─────────────────────────────────────────────────────────────────────────────

class _BannerSection extends ConsumerWidget {
  final bool imageLoadFailed;
  final String currentUserId;
  final bool isDesktopHero;
  final VoidCallback? onDesktopPasteTap;
  final VoidCallback? onDesktopBrowseTap;
  const _BannerSection({
    required this.imageLoadFailed,
    required this.currentUserId,
    this.isDesktopHero = false,
    this.onDesktopPasteTap,
    this.onDesktopBrowseTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (imageLoadFailed) {
      return Container(height: 280, color: Colors.grey[900]);
    }

    final bookmarkCount = currentUserId.isNotEmpty
        ? ref
            .watch(bookmarkControllerProvider)
            .allBookmarks()
            .map((list) => deduplicateBookmarksByImageUrl(list).length)
            .handleError((_) {})
        : Stream.value(0);

    if (isDesktopHero) {
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF141122),
              Color(0xFF1E172F),
              Color(0xFF110E1B),
            ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.10),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.42),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(21),
          child: Stack(
            children: [
              Positioned(
                right: -60,
                top: -70,
                width: 340,
                height: 340,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          tabColor.withValues(alpha: 0.22),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(26, 20, 20, 20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      flex: 10,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            StreamBuilder<int>(
                              stream: bookmarkCount,
                              initialData: 0,
                              builder: (context, snap) {
                                final pills = _buildActionPills(
                                  context,
                                  ref,
                                  snap.data ?? 0,
                                );
                                return Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: pills,
                                );
                              },
                            ),
                            if (onDesktopPasteTap != null &&
                                onDesktopBrowseTap != null) ...[
                              const SizedBox(height: 18),
                              _DesktopIntakeHintCard(
                                onPasteTap: onDesktopPasteTap!,
                                onBrowseTap: onDesktopBrowseTap!,
                                embeddedInHero: true,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 11,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 320),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.45),
                                  blurRadius: 18,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(15),
                              child: AspectRatio(
                                aspectRatio: 12 / 7,
                                child: Image.asset(
                                  'assets/images/img1.png',
                                  fit: BoxFit.contain,
                                  filterQuality: FilterQuality.high,
                                  errorBuilder: (_, _, _) =>
                                      Container(color: Colors.grey[900]),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final double bannerHeight =
        MediaQuery.sizeOf(context).height < 520 ? 185.0 : 250.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final useUncroppedContain = constraints.maxWidth > 460;
        return SizedBox(
          width: double.infinity,
          height: bannerHeight,
          child: ColoredBox(
            color: const Color(0xFF110F1D),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  'assets/images/img1.png',
                  fit: useUncroppedContain ? BoxFit.contain : BoxFit.cover,
                  alignment: Alignment.center,
                  filterQuality: FilterQuality.high,
                  errorBuilder: (_, _, _) => Container(color: Colors.grey[900]),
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
                        stops: [0.0, 0.65, 1.0],
                      ),
                    ),
                  ),
                ),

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
                      final pills = _buildActionPills(
                        context,
                        ref,
                        snap.data ?? 0,
                      );
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        child: Row(
                          children: [
                            for (int i = 0; i < pills.length; i++) ...[
                              if (i > 0) const SizedBox(width: 10),
                              pills[i],
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Widget> _buildActionPills(BuildContext context, WidgetRef ref, int count) {
    final aiEnabled = ref.watch(
      aiAssistantSettingsProvider.select((s) => s.enabled),
    );
    final aiProfile = aiEnabled
        ? aiCharacterById(
            ref.watch(aiAssistantSettingsProvider.select((s) => s.character)),
          )
        : null;

    return [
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
      _ActionPill(
        icon: Icons.task_alt_rounded,
        iconColor: accentOrange,
        label: 'Tasks',
        onTap: () => Navigator.pushNamed(
          context,
          TodoPage.routeName,
        ),
      ),
      _ActionPill(
        icon: Icons.calendar_today_rounded,
        iconColor: tabColor,
        label: 'Calendar',
        onTap: () => Navigator.pushNamed(
          context,
          EventsCalendarPage.routeName,
        ),
      ),
      if (aiProfile != null)
        _ActionPill(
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
        ),
    ];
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
  final bool useGridLayout;
  final double bottomSpacing;
  const _RecentBookmarks({
    required this.currentUserId,
    this.useGridLayout = false,
    this.bottomSpacing = 0,
  });

  Widget _withBottomSpacing(Widget child) {
    if (bottomSpacing <= 0) return child;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomSpacing),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (currentUserId.isEmpty) return const SizedBox.shrink();
    return StreamBuilder<List<BookmarkModel>>(
      stream: ref.watch(bookmarkControllerProvider).allBookmarks(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _withBottomSpacing(const RecentBookmarksSkeleton());
        }
        final bookmarks = deduplicateBookmarksByImageUrl(snapshot.data ?? []);
        if (bookmarks.isEmpty) return const SizedBox.shrink();

        final recent = bookmarks.take(useGridLayout ? 8 : 6).toList();

        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Text(
                    'RECENT BOOKMARKS',
                    style: TextStyle(
                      color: Colors.grey[400],
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const Spacer(),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const BookmarkScreen()),
                      ),
                      child: Text(
                        'See all',
                        style: TextStyle(
                          color: tabColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (useGridLayout)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = DesktopLayout.gridColumnsForWidth(
                      constraints.maxWidth,
                      targetTileWidth: 145,
                      minCount: 3,
                      maxCount: 4,
                    );
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: recent.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        childAspectRatio: 0.92,
                      ),
                      itemBuilder: (context, index) => _BookmarkThumbTile(
                        bm: recent[index],
                        fillParent: true,
                      ),
                    );
                  },
                ),
              )
            else
              SizedBox(
                height: 110,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: recent.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, index) =>
                      _BookmarkThumbTile(bm: recent[index]),
                ),
              ),
          ],
        );

        if (!useGridLayout) return _withBottomSpacing(content);
        return _withBottomSpacing(
          _DesktopSectionShell(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: content,
          ),
        );
      },
    );
  }
}

class _BookmarkThumbTile extends StatelessWidget {
  final BookmarkModel bm;
  final bool fillParent;

  const _BookmarkThumbTile({
    required this.bm,
    this.fillParent = false,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const BookmarkScreen()),
        ),
        child: Stack(
          fit: fillParent ? StackFit.expand : StackFit.loose,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: fillParent
                  ? CachedNetworkImage(
                      imageUrl: bm.imageUrl,
                      fit: BoxFit.cover,
                    )
                  : CachedNetworkImage(
                      imageUrl: bm.imageUrl,
                      width: 110,
                      height: 110,
                      fit: BoxFit.cover,
                    ),
            ),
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
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const Positioned(
              top: 6,
              right: 6,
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
      ),
    );
  }
}

class _DesktopSectionShell extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const _DesktopSectionShell({
    required this.child,
    this.padding = const EdgeInsets.symmetric(vertical: 14),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: const Color(0xFF141122),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _DesktopIntakeHintCard extends StatelessWidget {
  final VoidCallback onPasteTap;
  final VoidCallback onBrowseTap;
  final bool embeddedInHero;

  const _DesktopIntakeHintCard({
    required this.onPasteTap,
    required this.onBrowseTap,
    this.embeddedInHero = false,
  });

  @override
  Widget build(BuildContext context) {
    final modKey = isAppleDesktopPlatform() ? '⌘V' : 'Ctrl+V';
    final inner = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: tabColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tabColor.withValues(alpha: 0.35)),
              ),
              child: const Icon(
                Icons.file_upload_outlined,
                color: tabColor,
                size: 19,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Quick Desktop Drop',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Drop photos, videos, directories, or ZIP archives here',
                    style: TextStyle(
                      color: Colors.white54,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: onPasteTap,
              icon: const Icon(Icons.content_paste_rounded, size: 15),
              label: Text('Paste ($modKey)'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFFF8DB8),
                side: BorderSide(color: tabColor.withValues(alpha: 0.4)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: onBrowseTap,
              icon: const Icon(Icons.folder_open_rounded, size: 15),
              label: const Text('Open Local'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF7DD3FC),
                side: BorderSide(
                  color: const Color(0xFF7DD3FC).withValues(alpha: 0.4),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
          ],
        ),
      ],
    );

    if (embeddedInHero) {
      return Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.045),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.10),
          ),
        ),
        child: inner,
      );
    }

    return _DesktopSectionShell(
      padding: const EdgeInsets.all(18),
      child: inner,
    );
  }
}
