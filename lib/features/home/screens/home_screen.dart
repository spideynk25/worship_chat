import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_handler/share_handler.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/screens/combined_contact_screen.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/app_update_service.dart';
import 'package:worship_chat/common/utils/background_chat_state_sync.dart';
import 'package:worship_chat/common/utils/fcm_token_manager.dart';
import 'package:worship_chat/common/utils/firebase_notification_service.dart';
import 'package:worship_chat/common/utils/home_widget_service.dart';
import 'package:worship_chat/common/utils/share_intent_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/desktop_layout.dart';
import 'package:worship_chat/common/widgets/desktop_shortcuts.dart';
import 'package:worship_chat/common/widgets/skeleton_loader.dart';
import 'package:worship_chat/common/widgets/user_avatar.dart';
import 'package:worship_chat/features/home/widgets/desktop_command_palette.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';
import 'package:worship_chat/features/assistant/screens/ai_assistant_screen.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_avatar.dart';
import 'package:worship_chat/features/auth/controller/auth_controller.dart';
import 'package:worship_chat/features/bookmark/screens/bookmark_screen.dart';
import 'package:worship_chat/features/bookmark/utils/bookmark_actions_helper.dart';
import 'package:worship_chat/features/chat/controller/chat_controller.dart';
import 'package:worship_chat/features/chat/widgets/all_user_screen.dart';
import 'package:worship_chat/features/dashboard/screens/dashboard_page.dart';
import 'package:worship_chat/features/dashboard/screens/event_calender_page.dart';
import 'package:worship_chat/features/dashboard/widgets/todo_page.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/features/group/screens/create_group_screen.dart';
import 'package:worship_chat/features/group/screens/duplicate_finder_screen.dart';
import 'package:worship_chat/features/group/screens/folder_gallery_screen.dart';
import 'package:worship_chat/features/group/screens/instagram_profile_downloader_screen.dart';
import 'package:worship_chat/features/group/screens/queen_pooja_queendom_screen.dart';
import 'package:worship_chat/features/group/screens/queen_rashmika_queendom_screen.dart';
import 'package:worship_chat/features/group/widgets/multi_gallery_shuffle_sheet.dart';
import 'package:worship_chat/features/home/screens/photo_count_screen.dart';
import 'package:worship_chat/features/home/screens/profile_screen.dart';
import 'package:worship_chat/features/settings/screens/settings_screen.dart';
import 'package:worship_chat/features/home/widgets/dynamic_text_widget.dart';
import 'package:worship_chat/features/home/widgets/home_birthday_deities_app_bar_bottom.dart';
import 'package:worship_chat/features/dashboard/repositories/event_repository.dart';
import 'package:worship_chat/features/dashboard/widgets/today_birthdays_slideshow_widget.dart';
import 'package:worship_chat/features/share/screens/share_upload_screen.dart';
import 'package:worship_chat/features/status/controller/status_controller.dart';
import 'package:worship_chat/models/chat_contact.dart';
import 'package:worship_chat/models/event.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/user_model.dart';

class HomeScreen extends ConsumerStatefulWidget {
  static const String routeName = '/home';
  static int _mountedCount = 0;
  static HomeWidgetGalleryTarget? _pendingWidgetLaunchTarget;

  /// True while at least one [HomeScreen] instance is live in the navigation stack.
  static bool get isMountedInTree => _mountedCount > 0;

  /// True when a widget deep-link target is queued waiting for [HomeScreen].
  static bool get hasPendingWidgetLaunchTarget =>
      _pendingWidgetLaunchTarget != null;

  /// Queues a widget deep-link target until an authenticated [HomeScreen] mounts.
  static void queueWidgetLaunchTarget(HomeWidgetGalleryTarget target) {
    _pendingWidgetLaunchTarget = target;
  }

  /// Returns and clears any deferred widget deep-link target.
  static HomeWidgetGalleryTarget? takePendingWidgetLaunchTarget() {
    final pending = _pendingWidgetLaunchTarget;
    _pendingWidgetLaunchTarget = null;
    return pending;
  }

  final int? initialIndex;
  const HomeScreen({super.key, this.initialIndex});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  final GlobalKey _pageViewKey = GlobalKey();
  final GlobalKey _pageViewExpandedKey = GlobalKey();
  late int _selectedIndex;
  late final ValueNotifier<int> _selectedIndexNotifier;
  late final ValueNotifier<int> _settledIndexNotifier;
  bool _isPageScrolling = false;
  late final PageController _pageController;
  StreamSubscription? _shareSubscription;
  StreamSubscription<DocumentSnapshot>? _userSubscription;
  Stream<List<Event>>? _eventsStream;
  Stream<List<ChatContact>>? _chatContactsStream;
  Stream<List<GroupModel>>? _poojaGroupsStream;
  Stream<List<GroupModel>>? _rashmikaGroupsStream;
  Size? _lastViewportSize;
  bool _isResizingViewport = false;
  ({
    double width,
    double height,
    double textScale,
    bool hasBirthdays,
    String wishesKey,
    double headerHeight,
    double subtitleMinHeight,
  })? _cachedHeaderMetrics;
  bool _initialShareProcessed = false;
  bool _isShareScreenOpen = false;
  bool _isCommandPaletteOpen = false;
  bool _isSidebarCollapsed = false;
  AuthController? _authController;
  bool _isActiveInTree = true;

  static const List<Widget> _phoneScreens = [
    DashboardPage(),
    CombinedContactsScreen(isAllChats: false),
    QueenPoojaQueenScreen(),
    QueenRashmikaQueenScreen(),
  ];

  static const List<Widget> _galleryDeviceScreens = [
    DashboardPage(),
    QueenPoojaQueenScreen(),
    QueenRashmikaQueenScreen(),
  ];

  List<Widget> get _screens => AppCapabilities.current.chatEnabled
      ? _phoneScreens
      : _galleryDeviceScreens;

  String _safeGetCurrentUserUid() {
    return safeCurrentUserId() ?? '';
  }

  User? _safeGetCurrentUser() {
    try {
      return FirebaseAuth.instance.currentUser;
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    HomeScreen._mountedCount++;
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_handleHomeHardwareKey);
    final count = _screens.length;
    final defaultIndex = AppCapabilities.current.chatEnabled ? 1 : 0;
    _selectedIndex = (widget.initialIndex ?? defaultIndex).clamp(0, count - 1);
    _selectedIndexNotifier = ValueNotifier<int>(_selectedIndex);
    _settledIndexNotifier = ValueNotifier<int>(_selectedIndex);
    DashboardPage.activeDashboardNotifier.value = _selectedIndex == 0;
    _pageController = PageController(initialPage: _selectedIndex);
    _eventsStream =
        ref.read(eventRepositoryProvider).eventsStream().asBroadcastStream();

    if (AppCapabilities.current.chatEnabled) {
      _authController = ref.read(authControllerProvider);
      _chatContactsStream =
          ref.read(chatControllerProvider).chatContacts().asBroadcastStream();
      _poojaGroupsStream =
          ref.read(groupControllerProvider).getQueenPoojaStream().asBroadcastStream();
      _rashmikaGroupsStream = ref
          .read(groupControllerProvider)
          .getQueenRashmikaStream()
          .asBroadcastStream();
    }
    final uid = _safeGetCurrentUserUid();
    if (uid.isNotEmpty) {
      try {
        _userSubscription = FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .snapshots()
            .listen((snapshot) {
          if (snapshot.exists && snapshot.data() != null) {
            final user = UserModel.fromMap(snapshot.data() as Map<String, dynamic>);
            unawaited(cacheCurrentUserSafely(user));
            unawaited(cacheUserInHiveSafely(uid, user));
            SharedPreferences.getInstance().then((prefs) {
              prefs.setString('cached_current_user_pic', user.profilePic ?? '');
            }).catchError((_) {});
          }
        }, onError: (err) {
          debugPrint('⚠️ HomeScreen user listener error: $err');
        });
      } catch (_) {}
    }

    // Delay so widget tree is fully ready before pushing routes
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isActiveInTree) return;
      if (AppCapabilities.current.chatEnabled) {
        _initShareHandler();
      }
      if (AppCapabilities.current.notificationsEnabled) {
        FCMTokenManager.refreshAndSaveFCMToken();
      }
      if (AppCapabilities.current.chatEnabled) {
        FirebaseNotificationService.syncPendingBackgroundRepliesToHive();
        unawaited(BackgroundChatStateSync.syncPendingBackgroundSummariesToHive());
        try {
          _authController?.getUsetData();
          _authController?.setUserState(true);
        } catch (_) {}
      }
      AppUpdateService.instance.setNativeUpdateTapHandler(() {
        if (mounted && _isActiveInTree) {
          AppUpdateService.instance.openAvailableUpdateDialog(context);
        }
      });
      FirebaseNotificationService.pendingUpdateNotificationNotifier
          .addListener(_onPendingUpdateNotification);
      _onPendingUpdateNotification();
      AppUpdateService.instance.consumePendingNativeUpdateLaunch().then((launched) {
        if (!mounted || !_isActiveInTree) return;
        if (launched) {
          AppUpdateService.instance.openAvailableUpdateDialog(context);
        } else {
          AppUpdateService.instance.checkForUpdateIfAvailable(context);
        }
      });
      _drainPendingWidgetLaunch();
    });
  }

  void _drainPendingWidgetLaunch() {
    if (!mounted || !_isActiveInTree) return;
    final deferredWidgetTarget = HomeScreen.takePendingWidgetLaunchTarget();
    if (deferredWidgetTarget != null) {
      unawaited(
        openWidgetGalleryTarget(
          context: context,
          target: deferredWidgetTarget,
          ref: ref,
        ),
      );
      return;
    }
    unawaited(
      HomeWidgetService.instance.consumePendingLaunchTarget().then((target) {
        if (target == null || !mounted || !_isActiveInTree) return;
        unawaited(
          openWidgetGalleryTarget(
            context: context,
            target: target,
            ref: ref,
          ),
        );
      }),
    );
  }

  void _onPendingUpdateNotification() {
    final pending =
        FirebaseNotificationService.pendingUpdateNotificationNotifier.value;
    if (pending == null || !mounted) return;
    FirebaseNotificationService.pendingUpdateNotificationNotifier.value = null;
    AppUpdateService.instance.openAvailableUpdateDialog(context);
  }

  Future<void> _initShareHandler() async {
    final handler = ShareHandlerPlatform.instance;

    // ── Handle initial share (app launched via share) ─────────────────
    if (!_initialShareProcessed) {
      _initialShareProcessed = true;
      try {
        final initial = await handler.getInitialSharedMedia();
        if (initial != null && mounted) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              unawaited(_handleIncomingSharedMedia(initial));
            }
          });
        }
      } catch (_) {
        // No initial share intent — safe to ignore
      }
    }

    // ── Handle share while app is already open ────────────────────────
    await _shareSubscription?.cancel();
    _shareSubscription = handler.sharedMediaStream.listen((SharedMedia media) {
      unawaited(_handleIncomingSharedMedia(media));
    });
  }

  Future<void> _handleIncomingSharedMedia(SharedMedia media) async {
    final rawPayload = extractSharedPayload(media);
    if (rawPayload.isEmpty || !mounted) return;

    final sanitized = await sanitizeSharedPayloadForLaunch(rawPayload);
    if (!mounted) return;

    if (sanitized.payload.isEmpty) {
      if (rawPayload.files.isNotEmpty) {
        try {
          await ShareHandlerPlatform.instance.resetInitialSharedMedia();
        } catch (_) {}
        if (!mounted) return;
        AppSnackBar.error(
          context,
          'Could not access the shared image or file.',
        );
      }
      return;
    }

    _openShareUpload(sanitized.payload);
  }

  void _openShareUpload(SharedPayload payload) {
    if (_isShareScreenOpen || !mounted) return;
    _isShareScreenOpen = true;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ShareUploadScreen(payload: payload)),
    ).then((_) {
      _isShareScreenOpen = false;
    });
  }

  @override
  void activate() {
    super.activate();
    _isActiveInTree = true;
  }

  @override
  void deactivate() {
    _isActiveInTree = false;
    super.deactivate();
  }

  @override
  void dispose() {
    if (HomeScreen._mountedCount > 0) {
      HomeScreen._mountedCount--;
    }
    if (HomeScreen._mountedCount == 0) {
      DashboardPage.activeDashboardNotifier.value = true;
    }
    FirebaseNotificationService.pendingUpdateNotificationNotifier
        .removeListener(_onPendingUpdateNotification);
    AppUpdateService.instance.setNativeUpdateTapHandler(null);
    if (AppCapabilities.current.chatEnabled) {
      try {
        _authController?.setUserState(false);
      } catch (_) {}
    }
    _pageController.dispose();
    _selectedIndexNotifier.dispose();
    _settledIndexNotifier.dispose();
    _shareSubscription?.cancel();
    _userSubscription?.cancel();
    HardwareKeyboard.instance.removeHandler(_handleHomeHardwareKey);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  List<String> get _activeTabLabels => AppCapabilities.current.chatEnabled
      ? const ['Home', 'Chats', 'Pooja', 'Rashmika']
      : const ['Home', 'Pooja', 'Rashmika'];

  bool _handleHomeHardwareKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (!mounted || !_isActiveInTree) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;

    final keyboard = HardwareKeyboard.instance;
    final isApple = isAppleDesktopPlatform();
    final isModPressed = isApple
        ? keyboard.isMetaPressed
        : keyboard.isControlPressed;
    if (!isModPressed || keyboard.isAltPressed) return false;

    if (event.logicalKey == LogicalKeyboardKey.keyK) {
      unawaited(_openCommandPalette());
      return true;
    }

    if (_isCommandPaletteOpen) return false;

    final tabIndex = switch (event.logicalKey) {
      LogicalKeyboardKey.digit1 || LogicalKeyboardKey.numpad1 => 0,
      LogicalKeyboardKey.digit2 || LogicalKeyboardKey.numpad2 => 1,
      LogicalKeyboardKey.digit3 || LogicalKeyboardKey.numpad3 => 2,
      LogicalKeyboardKey.digit4 || LogicalKeyboardKey.numpad4 => 3,
      _ => -1,
    };
    if (tabIndex >= 0 && tabIndex < _screens.length) {
      _onItemTapped(tabIndex);
      return true;
    }
    return false;
  }

  Future<void> _openCommandPalette() async {
    if (!mounted || _isCommandPaletteOpen) return;
    _isCommandPaletteOpen = true;
    try {
      await DesktopCommandPalette.show(
        context,
        tabLabels: _activeTabLabels,
        onSelectTab: _onItemTapped,
      );
    } finally {
      _isCommandPaletteOpen = false;
    }
  }

  Widget _buildDesktopQuickJumpButton(BuildContext context) {
    final shortcutLabel = isAppleDesktopPlatform() ? '⌘K' : 'Ctrl+K';
    return Tooltip(
      message: 'Quick Jump Command Palette ($shortcutLabel)',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('desktop_command_palette_trigger'),
          onTap: _openCommandPalette,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.14),
                width: 0.9,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.search_rounded,
                  size: 15,
                  color: Colors.white.withValues(alpha: 0.78),
                ),
                const SizedBox(width: 6),
                Text(
                  'Jump',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5.5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: tabColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    shortcutLabel,
                    style: const TextStyle(
                      color: Color(0xFFFF82B2),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (!mounted || !_isActiveInTree) return;
    if (state == AppLifecycleState.resumed) {
      _drainPendingWidgetLaunch();
      AppUpdateService.instance.consumePendingNativeUpdateLaunch().then((launched) {
        if (!mounted || !_isActiveInTree) return;
        if (launched) {
          AppUpdateService.instance.openAvailableUpdateDialog(context);
        } else {
          AppUpdateService.instance.checkForUpdateOnResume(context);
        }
      });
    }
    if (!AppCapabilities.current.chatEnabled) return;
    final authController = _authController;
    switch (state) {
      case AppLifecycleState.resumed:
        authController?.setUserState(true);
        FirebaseNotificationService.syncPendingBackgroundRepliesToHive();
        unawaited(BackgroundChatStateSync.syncPendingBackgroundSummariesToHive());
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        authController?.setUserState(false);
        break;
    }
  }

  void _onItemTapped(int index) {
    if (_selectedIndex == index) return;
    final previousIndex = _selectedIndex;
    HapticFeedback.selectionClick();
    _selectedIndex = index;
    _selectedIndexNotifier.value = index;
    DashboardPage.activeDashboardNotifier.value = index == 0;
    if (!_pageController.hasClients) {
      _settledIndexNotifier.value = index;
      return;
    }
    final isAdjacent = (index - previousIndex).abs() == 1;
    if (!AppCapabilities.current.isDesktop && isAdjacent) {
      _isPageScrolling = true;
      _pageController
          .animateToPage(
            index,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() {
            if (!mounted) return;
            _isPageScrolling = false;
            _settledIndexNotifier.value = _selectedIndex;
          });
    } else {
      _isPageScrolling = false;
      _pageController.jumpToPage(index);
      _settledIndexNotifier.value = index;
    }
  }

  void _onPageChanged(int index) {
    if (_isResizingViewport) return;
    if (_selectedIndex != index) {
      HapticFeedback.selectionClick();
      _selectedIndex = index;
      _selectedIndexNotifier.value = index;
      DashboardPage.activeDashboardNotifier.value = index == 0;
      if (!_isPageScrolling) {
        _settledIndexNotifier.value = index;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUserUid = _safeGetCurrentUserUid();
    final viewportSize = MediaQuery.sizeOf(context);
    final widthChanged = _lastViewportSize != null &&
        (_lastViewportSize!.width - viewportSize.width).abs() > 0.5;
    if (widthChanged) {
      _isResizingViewport = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _isResizingViewport = false;
        if (!mounted || !_isActiveInTree || !_pageController.hasClients) return;
        final page = _pageController.page;
        if (page == null || (page - _selectedIndex).abs() > 0.01) {
          _pageController.jumpToPage(_selectedIndex);
        }
        _settledIndexNotifier.value = _selectedIndex;
      });
    }
    _lastViewportSize = viewportSize;

    final isWide = viewportSize.width >= 720;
    final isChatEnabled = AppCapabilities.current.chatEnabled;
    final screens = _screens;

    return StreamBuilder<List<Event>>(
      stream: _eventsStream ?? ref.watch(eventRepositoryProvider).eventsStream(),
      builder: (context, eventSnapshot) {
        final allEvents = eventSnapshot.data ?? const [];
        final now = DateTime.now();
        final todayBirthdays = allEvents
            .where((e) =>
                TodayBirthdaysSlideshowWidget.isToday(e, now) &&
                TodayBirthdaysSlideshowWidget.isBirthday(e))
            .toList();
        final birthdayWishes = _buildBirthdayWishes(todayBirthdays);
        final headerMetrics = _computeHeaderMetrics(
          context,
          birthdayWishes,
          hasBirthdays: todayBirthdays.isNotEmpty,
        );
        return Scaffold(
          appBar: PreferredSize(
            preferredSize: Size.fromHeight(headerMetrics.headerHeight),
            child: Hive.isBoxOpen('userBox')
                ? ValueListenableBuilder<Box<UserModel>>(
                    valueListenable: Hive.box<UserModel>('userBox').listenable(),
                    builder: (context, Box<UserModel> userBox, _) {
                      return _buildAppBar(
                        userBox.get('currentUser'),
                        currentUserUid,
                        isChatEnabled,
                        todayBirthdays: todayBirthdays,
                        birthdayWishes: birthdayWishes,
                        headerHeight: headerMetrics.headerHeight,
                        subtitleMinHeight: headerMetrics.subtitleMinHeight,
                      );
                    },
                  )
                : _buildAppBar(
                    null,
                    currentUserUid,
                    isChatEnabled,
                    todayBirthdays: todayBirthdays,
                    birthdayWishes: birthdayWishes,
                    headerHeight: headerMetrics.headerHeight,
                    subtitleMinHeight: headerMetrics.subtitleMinHeight,
                  ),
          ),
          body: Row(
            children: [
              if (isWide) ...[
                RepaintBoundary(
                  child: _HomeScreenNavHost(
                    selectedIndexListenable: _selectedIndexNotifier,
                    onItemTapped: _onItemTapped,
                    isWide: true,
                    isExpandedDesktopSidebar:
                        AppCapabilities.current.isDesktop &&
                        viewportSize.width >= DesktopLayout.fullSidebarBreakpoint &&
                        !_isSidebarCollapsed,
                    canToggleDesktopSidebar:
                        AppCapabilities.current.isDesktop &&
                        viewportSize.width >= DesktopLayout.fullSidebarBreakpoint,
                    onToggleSidebarCollapsed: () => setState(
                      () => _isSidebarCollapsed = !_isSidebarCollapsed,
                    ),
                    onOpenCommandPalette: _openCommandPalette,
                    chatContactsStream: _chatContactsStream,
                    poojaGroupsStream: _poojaGroupsStream,
                    rashmikaGroupsStream: _rashmikaGroupsStream,
                  ),
                ),
                VerticalDivider(
                  key: const ValueKey('home_nav_divider'),
                  width: 1,
                  thickness: 1,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ],
              Expanded(
                key: _pageViewExpandedKey,
                child: SafeArea(
                  top: false,
                  left: !isWide,
                  right: true,
                  bottom: false,
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (notification) {
                      if (notification.depth != 0) return false;
                      if (notification is ScrollStartNotification) {
                        _isPageScrolling = true;
                      } else if (notification is ScrollEndNotification) {
                        _isPageScrolling = false;
                        if (_settledIndexNotifier.value != _selectedIndex) {
                          _settledIndexNotifier.value = _selectedIndex;
                        }
                      }
                      return false;
                    },
                    child: RepaintBoundary(
                      child: PageView.builder(
                        key: _pageViewKey,
                        controller: _pageController,
                        onPageChanged: _onPageChanged,
                        physics: AppCapabilities.current.isDesktop
                            ? const NeverScrollableScrollPhysics()
                            : const BouncingScrollPhysics(),
                        itemCount: screens.length,
                        itemBuilder: (context, index) {
                          return ValueListenableBuilder<int>(
                            valueListenable: _settledIndexNotifier,
                            child: RepaintBoundary(
                              child: _KeepAlivePage(
                                key: ValueKey('home_keep_alive_$index'),
                                child: screens[index],
                              ),
                            ),
                            builder: (context, settledIndex, child) {
                              return TickerMode(
                                enabled: index == settledIndex,
                                child: child!,
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: isWide
              ? null
              : RepaintBoundary(
                  child: _HomeScreenNavHost(
                    selectedIndexListenable: _selectedIndexNotifier,
                    onItemTapped: _onItemTapped,
                    isWide: false,
                    chatContactsStream: _chatContactsStream,
                    poojaGroupsStream: _poojaGroupsStream,
                    rashmikaGroupsStream: _rashmikaGroupsStream,
                  ),
                ),
          floatingActionButton: isChatEnabled
              ? ValueListenableBuilder<int>(
                  valueListenable: _selectedIndexNotifier,
                  child: FloatingActionButton(
                    onPressed: () {
                      Navigator.pushNamed(context, AllUserScreen.routeName);
                    },
                    backgroundColor: tabColor,
                    child: const Icon(Icons.comment, color: Colors.white),
                  ),
                  builder: (context, selectedIndex, child) {
                    return selectedIndex == 1 ? child! : const SizedBox.shrink();
                  },
                )
              : null,
        );
      },
    );
  }

  Widget _buildDeityBirthdayStrip(
    BuildContext context,
    List<Event> todayBirthdays,
  ) {
    final hasMany = todayBirthdays.length > 3;

    return SizedBox(
      height: 53,
      child: Row(
        children: [
          Expanded(
            child: HomeBirthdayAvatarStrip(
              celebrants: todayBirthdays,
              pageSize: 3,
              onCelebrantTap: (event) {
                HomeBirthdayDeitiesAppBarBottom.openSlideshow(context, event);
              },
            ),
          ),
          if (hasMany) ...[
            const SizedBox(width: 4),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                HapticFeedback.selectionClick();
                HomeBirthdayDeitiesAppBarBottom.showAllCelebrantsSheet(
                  context,
                  todayBirthdays,
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.cake_outlined,
                      size: 13,
                      color: Color(0xFFD2B46E),
                    ),
                    const SizedBox(width: 2.5),
                    Text(
                      '${todayBirthdays.length}',
                      style: const TextStyle(
                        color: Color(0xFFE7D6AD),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 15,
                      color: Color(0xFFD2B46E),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static const TextStyle _appBarWishStyle = TextStyle(
    color: Colors.white,
    fontSize: 11.5,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.15,
    height: 1.25,
  );

  List<String> _buildBirthdayWishes(List<Event> todayBirthdays) {
    final birthdayWishes = <String>[];
    if (todayBirthdays.isEmpty) return birthdayWishes;

    final seenNames = <String>{};
    for (final event in todayBirthdays) {
      final name = TodayBirthdaysSlideshowWidget.extractCelebrantName(
        event.title,
        connectedGroupName: event.connectedGroupName,
        connectedGroupId: event.connectedGroupId,
        description: event.description,
      );
      if (name.isNotEmpty && seenNames.add(name.toLowerCase())) {
        birthdayWishes.add('Happy Birthday $name');
      }
    }
    return birthdayWishes;
  }

  bool _shouldReserveTwoWishLines(
    BuildContext context,
    List<String> birthdayWishes,
  ) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final textScaler = MediaQuery.textScalerOf(context);
    if (screenWidth < 390 || textScaler.scale(11.5) > 12.0) {
      return true;
    }
    if (birthdayWishes.isEmpty) return false;

    final maxWishWidth = math.max(1.0, screenWidth - 32.0);
    final textDirection = Directionality.of(context);
    for (final wish in birthdayWishes) {
      final painter = TextPainter(
        text: TextSpan(text: wish, style: _appBarWishStyle),
        maxLines: 1,
        textDirection: textDirection,
        textScaler: textScaler,
      );
      try {
        painter.layout(maxWidth: double.infinity);
        if (painter.width > maxWishWidth) {
          return true;
        }
      } finally {
        painter.dispose();
      }
    }
    return false;
  }

  ({double headerHeight, double subtitleMinHeight}) _computeHeaderMetrics(
    BuildContext context,
    List<String> birthdayWishes, {
    required bool hasBirthdays,
  }) {
    final size = MediaQuery.sizeOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(11.5);
    final wishesKey = birthdayWishes.join('\n');
    final cached = _cachedHeaderMetrics;
    if (cached != null &&
        cached.width == size.width &&
        cached.height == size.height &&
        cached.textScale == textScale &&
        cached.hasBirthdays == hasBirthdays &&
        cached.wishesKey == wishesKey) {
      return (
        headerHeight: cached.headerHeight,
        subtitleMinHeight: cached.subtitleMinHeight,
      );
    }

    final isShortViewport = size.height < 520;
    final textScaler = MediaQuery.textScalerOf(context);
    final lineCount =
        _shouldReserveTwoWishLines(context, birthdayWishes) ? 2 : 1;
    final subtitleLineHeight = textScaler.scale(11.5 * 1.25);
    final subtitleHeight = (subtitleLineHeight * lineCount + 2.0).ceilToDouble();
    final profileTextHeight =
        textScaler.scale(12.5 * 1.15) + 1.5 + textScaler.scale(11.0 * 1.15);
    final row1Height = math.max(
      hasBirthdays ? 53.0 : 50.0,
      profileTextHeight.ceilToDouble(),
    );
    final verticalPad = isShortViewport ? 6.0 : 14.0;
    final minHeight = isShortViewport ? 78.0 : 92.0;
    final computed = (
      headerHeight:
          math.max(minHeight, row1Height + 3.0 + subtitleHeight + verticalPad),
      subtitleMinHeight: subtitleHeight,
    );
    _cachedHeaderMetrics = (
      width: size.width,
      height: size.height,
      textScale: textScale,
      hasBirthdays: hasBirthdays,
      wishesKey: wishesKey,
      headerHeight: computed.headerHeight,
      subtitleMinHeight: computed.subtitleMinHeight,
    );
    return computed;
  }

  PreferredSizeWidget _buildAppBar(
    UserModel? user,
    String currentUserUid,
    bool isChatEnabled, {
    List<Event> todayBirthdays = const [],
    List<String> birthdayWishes = const [],
    double headerHeight = 92.0,
    double subtitleMinHeight = 17.0,
  }) {
    final authUser = _safeGetCurrentUser();

    final displayName = (user?.name != null && user!.name!.trim().isNotEmpty)
        ? user.name!.trim()
        : (authUser?.displayName != null && authUser!.displayName!.trim().isNotEmpty)
            ? authUser.displayName!.trim()
            : 'User';

    final displayUserName = (user?.userName != null && user!.userName!.trim().isNotEmpty)
        ? user.userName!.trim()
        : (authUser?.displayName != null && authUser!.displayName!.trim().isNotEmpty)
            ? authUser.displayName!.trim()
            : 'User';

    final rawPic = (user?.profilePic != null && user!.profilePic!.trim().isNotEmpty)
        ? user.profilePic!.trim()
        : (authUser?.photoURL != null && authUser!.photoURL!.trim().isNotEmpty)
            ? authUser.photoURL!.trim()
            : null;

    final displayPic = UserAvatar.sanitizeUrl(rawPic);

    return AppBar(
      automaticallyImplyLeading: false,
      centerTitle: false,
      titleSpacing: 16,
      toolbarHeight: headerHeight,
      backgroundColor: AppCapabilities.current.isDesktop &&
              MediaQuery.sizeOf(context).width >= DesktopLayout.compactRailBreakpoint
          ? const Color(0xFF13111E)
          : appBarColor,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      bottom: AppCapabilities.current.isDesktop &&
              MediaQuery.sizeOf(context).width >= DesktopLayout.compactRailBreakpoint
          ? PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Divider(
                height: 1,
                thickness: 1,
                color: Colors.white.withValues(alpha: 0.07),
              ),
            )
          : null,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: todayBirthdays.isNotEmpty
                    ? _buildDeityBirthdayStrip(context, todayBirthdays)
                    : Text(
                        isChatEnabled ? 'Worship Chat' : 'Worship Gallery',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFF6F4FC),
                          fontSize: 20.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                        ),
                      ),
              ),
              const SizedBox(width: 10),
              if (AppCapabilities.current.isDesktop &&
                  MediaQuery.sizeOf(context).width >= 480) ...[
                _buildDesktopQuickJumpButton(context),
                const SizedBox(width: 8),
              ],
              _buildProfileMenuButton(
                displayName: displayName,
                displayUserName: displayUserName,
                displayPic: displayPic,
                user: user,
                currentUserUid: currentUserUid,
                isChatEnabled: isChatEnabled,
              ),
            ],
          ),
          const SizedBox(height: 3),
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: subtitleMinHeight),
            child: Align(
              alignment: Alignment.topLeft,
              child: RepaintBoundary(
                child: ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: (bounds) => const LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Color(0xFFFF7EB3),
                      Color(0xFFFFB26B),
                      Color(0xFFFFDC88),
                    ],
                  ).createShader(
                    Rect.fromLTWH(
                      0,
                      0,
                      bounds.width > 0 ? bounds.width : 1,
                      bounds.height > 0 ? bounds.height : 1,
                    ),
                  ),
                  child: DynamicTextWidget(
                    maxLines: 2,
                    overrideTexts: birthdayWishes,
                    style: _appBarWishStyle,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileMenuButton({
    required String displayName,
    required String displayUserName,
    required String? displayPic,
    required UserModel? user,
    required String currentUserUid,
    required bool isChatEnabled,
  }) {
    return PopupMenuButton<String>(
      position: PopupMenuPosition.under,
      padding: EdgeInsets.zero,
      elevation: 16,
      shadowColor: Colors.black.withValues(alpha: 0.7),
      color: const Color(0xFF161426),
      surfaceTintColor: Colors.transparent,
      offset: const Offset(0, 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: Colors.white.withValues(alpha: 0.12),
          width: 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 108),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    color: Color(0xFFFF82B2),
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 1.5),
                RepaintBoundary(
                  child: ShimmerEffect(
                    baseColor: const Color(0xFFD2B46E),
                    highlightColor: const Color(0xFFF7EBD0),
                    duration: const Duration(seconds: 10),
                    activeFraction: 0.14,
                    child: Text(
                      displayUserName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w500,
                        fontSize: 11,
                        letterSpacing: 0.2,
                        height: 1.15,
                        shadows: [
                          Shadow(
                            color: Color(0x33D2B46E),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 9),
          ValueListenableBuilder<UpdateCheckOutcome?>(
            valueListenable:
                AppUpdateService.instance.availableOutcomeNotifier,
            builder: (context, pendingUpdate, child) {
              final hasUpdate =
                  pendingUpdate?.status == UpdateCheckStatus.updateAvailable &&
                  pendingUpdate?.updateInfo != null;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  child!,
                  if (hasUpdate)
                    Positioned(
                      top: -2,
                      right: -2,
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 18,
                          minHeight: 18,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [tabColor, accentOrange],
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFF0F0E17),
                            width: 1.8,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: tabColor.withValues(alpha: 0.65),
                              blurRadius: 6,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: const Text(
                          '1',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
            child: Hero(
              tag: user?.uid ??
                  (currentUserUid.isNotEmpty
                      ? currentUserUid
                      : 'profile_icon'),
              child: UserAvatar(url: displayPic, radius: 25),
            ),
          ),
        ],
      ),
      itemBuilder: (context) {
            final pendingUpdate =
                AppUpdateService.instance.availableOutcomeNotifier.value;
            final updateInfo =
                pendingUpdate?.status == UpdateCheckStatus.updateAvailable
                    ? pendingUpdate?.updateInfo
                    : null;

            final aiSettings = ref.read(aiAssistantSettingsProvider);
            final aiProfile = aiCharacterById(aiSettings.character);

            return [
              if (updateInfo != null) ...[
                _buildMenuActionItem(
                  icon: Icons.system_update_rounded,
                  color: const Color(0xFF00E676),
                  title: 'Update',
                  textColor: const Color(0xFF69F0AE),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00E676).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: const Color(0xFF00E676).withValues(alpha: 0.45),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      'v${updateInfo.latestVersionName}',
                      style: const TextStyle(
                        color: Color(0xFF69F0AE),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  onTap: () => Future.microtask(() {
                    if (mounted) {
                      AppUpdateService.instance.openAvailableUpdateDialog(
                        this.context,
                      );
                    }
                  }),
                ),
                _buildMenuDivider(),
              ],
            if (aiSettings.enabled)
              _buildMenuActionItem(
                icon: Icons.auto_awesome_rounded,
                color: aiProfile.primaryColor,
                title: aiProfile.name,
                trailing: AiCompanionMiniAvatar(
                  size: 20,
                  character: aiProfile.id,
                ),
                onTap: () => Future.microtask(() {
                  if (mounted) {
                    Navigator.pushNamed(
                      this.context,
                      AiAssistantScreen.routeName,
                    );
                  }
                }),
              ),
            _buildMenuActionItem(
              icon: Icons.person_rounded,
              color: const Color(0xFF8B5CF6),
              title: 'Profile',
              onTap: () => Navigator.push(
                context,
                PageRouteBuilder(
                  pageBuilder: (context, animation, secondaryAnimation) =>
                      const ProfileScreen(),
                  transitionsBuilder:
                      (context, animation, secondaryAnimation, child) {
                        return FadeTransition(
                          opacity: animation,
                          child: child,
                        );
                      },
                ),
              ),
            ),
            if (AppCapabilities.current.isDesktop)
              _buildMenuActionItem(
                icon: Icons.search_rounded,
                color: const Color(0xFFFF82B2),
                title: isAppleDesktopPlatform() ? 'Quick Jump (⌘K)' : 'Quick Jump (Ctrl+K)',
                onTap: () => Future.microtask(_openCommandPalette),
              ),
            if (isChatEnabled)
              _buildMenuActionItem(
                icon: Icons.group_add_rounded,
                color: const Color(0xFF00E676),
                title: 'Create Group',
                onTap: () => Future.microtask(() {
                  if (mounted) {
                    Navigator.pushNamed(
                      this.context,
                      CreateGroupScreen.routeName,
                    );
                  }
                }),
              ),
            _buildMenuActionItem(
              icon: Icons.bookmark_rounded,
              color: const Color(0xFFFFD700),
              title: 'Bookmarks',
              onTap: () => Future.microtask(() {
                if (mounted) {
                  Navigator.push(
                    this.context,
                    MaterialPageRoute(builder: (_) => const BookmarkScreen()),
                  );
                }
              }),
            ),
            _buildMenuActionItem(
              icon: Icons.folder_open_rounded,
              color: const Color(0xFF64B5F6),
              title: 'Folder',
              onTap: () => Future.microtask(() {
                if (mounted) {
                  FolderGalleryScreen.showPickerOptions(this.context);
                }
              }),
            ),
            _buildMenuActionItem(
              icon: Icons.download_for_offline_rounded,
              color: const Color(0xFFE1306C),
              title: 'IG Saver',
              onTap: () => Future.microtask(() {
                if (mounted) {
                  Navigator.push(
                    this.context,
                    MaterialPageRoute(
                      builder: (_) =>
                          const InstagramProfileDownloaderScreen(),
                    ),
                  );
                }
              }),
            ),
            _buildMenuActionItem(
              icon: Icons.collections_rounded,
              color: const Color(0xFFFFD700),
              title: 'Photo Counts',
              onTap: () => Future.microtask(() {
                if (mounted) {
                  Navigator.push(
                    this.context,
                    MaterialPageRoute(
                      builder: (_) => const PhotoCountScreen(),
                    ),
                  );
                }
              }),
            ),
            _buildMenuActionItem(
              icon: Icons.settings_rounded,
              color: const Color(0xFF00D2D3),
              title: 'Settings',
              onTap: () => Future.microtask(() {
                if (mounted) {
                  Navigator.push(
                    this.context,
                    MaterialPageRoute(
                      settings:
                          const RouteSettings(name: SettingsScreen.routeName),
                      builder: (_) => const SettingsScreen(),
                    ),
                  );
                }
              }),
            ),
            _buildMenuDivider(),
            _buildMenuActionItem(
              icon: Icons.logout_rounded,
              color: const Color(0xFFFF5252),
              title: 'Logout',
              textColor: const Color(0xFFFF6B6B),
              onTap: () => Future.microtask(() async {
                if (AppCapabilities.current.notificationsEnabled) {
                  try {
                    // Backend notify/index.js targets FCM registration tokens rather than FIDs.
                    // ignore: deprecated_member_use
                    await FirebaseMessaging.instance.deleteToken();
                  } catch (_) {}
                }
                await clearCachedCurrentUserSafely();
                if (mounted) {
                  try {
                    ref.read(authControllerProvider).logout(this.context);
                  } catch (_) {}
                }
              }),
            ),
            ];
          },
    );
  }

  PopupMenuItem<String> _buildMenuActionItem({
    required IconData icon,
    required Color color,
    required String title,
    Color? textColor,
    Widget? trailing,
    required VoidCallback onTap,
  }) {
    return PopupMenuItem<String>(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: color.withValues(alpha: 0.35),
                width: 0.8,
              ),
            ),
            child: Icon(icon, size: 15, color: color),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: textColor ?? Colors.white,
                letterSpacing: 0.2,
              ),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing,
          ],
        ],
      ),
    );
  }

  PopupMenuEntry<String> _buildMenuDivider() {
    return PopupMenuItem<String>(
      enabled: false,
      height: 8,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: Divider(
        color: Colors.white.withValues(alpha: 0.10),
        height: 1,
        thickness: 0.8,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Keep-Alive Wrapper to preserve state & prevent rebuilds during swiping
// ─────────────────────────────────────────────────────────────────────────────

class _KeepAlivePage extends StatefulWidget {
  final Widget child;
  const _KeepAlivePage({super.key, required this.child});

  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Navigation Host Widget (Adaptive: Side Navigation Rail on wide, Bottom Bar on compact)
// ─────────────────────────────────────────────────────────────────────────────

class _HomeScreenNavHost extends ConsumerStatefulWidget {
  final ValueNotifier<int> selectedIndexListenable;
  final ValueChanged<int> onItemTapped;
  final bool isWide;
  final bool isExpandedDesktopSidebar;
  final bool canToggleDesktopSidebar;
  final VoidCallback? onToggleSidebarCollapsed;
  final VoidCallback? onOpenCommandPalette;
  final Stream<List<ChatContact>>? chatContactsStream;
  final Stream<List<GroupModel>>? poojaGroupsStream;
  final Stream<List<GroupModel>>? rashmikaGroupsStream;

  const _HomeScreenNavHost({
    required this.selectedIndexListenable,
    required this.onItemTapped,
    required this.isWide,
    this.isExpandedDesktopSidebar = false,
    this.canToggleDesktopSidebar = false,
    this.onToggleSidebarCollapsed,
    this.onOpenCommandPalette,
    this.chatContactsStream,
    this.poojaGroupsStream,
    this.rashmikaGroupsStream,
  });

  @override
  ConsumerState<_HomeScreenNavHost> createState() => _HomeScreenNavHostState();
}

class _HomeScreenNavHostState extends ConsumerState<_HomeScreenNavHost> {
  Stream<List<ChatContact>>? _chatContactsStream;
  Stream<List<GroupModel>>? _poojaGroupsStream;
  Stream<List<GroupModel>>? _rashmikaGroupsStream;
  List<ChatContact> _initialContacts = const [];
  List<GroupModel> _initialPoojaGroups = const [];
  List<GroupModel> _initialRashmikaGroups = const [];
  bool _navIconsPrecached = false;

  @override
  void initState() {
    super.initState();
    _syncStreams();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_navIconsPrecached) {
      _navIconsPrecached = true;
      for (final asset in const [
        'assets/images/queen_pooja_nav_active.jpg',
        'assets/images/queen_pooja_nav_inactive.jpg',
        'assets/images/queen_rashmika_nav_active.jpg',
        'assets/images/queen_rashmika_nav_inactive.jpg',
      ]) {
        unawaited(
          precacheImage(
            ResizeImage(AssetImage(asset), width: 108),
            context,
          ).catchError((_) {}),
        );
      }
    }
  }

  @override
  void didUpdateWidget(covariant _HomeScreenNavHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chatContactsStream != widget.chatContactsStream ||
        oldWidget.poojaGroupsStream != widget.poojaGroupsStream ||
        oldWidget.rashmikaGroupsStream != widget.rashmikaGroupsStream) {
      _syncStreams();
    }
  }

  void _syncStreams() {
    if (!AppCapabilities.current.chatEnabled) return;
    _chatContactsStream = widget.chatContactsStream ??
        _chatContactsStream ??
        ref.read(chatControllerProvider).chatContacts().asBroadcastStream();
    _poojaGroupsStream = widget.poojaGroupsStream ??
        _poojaGroupsStream ??
        ref.read(groupControllerProvider).getQueenPoojaStream().asBroadcastStream();
    _rashmikaGroupsStream = widget.rashmikaGroupsStream ??
        _rashmikaGroupsStream ??
        ref
            .read(groupControllerProvider)
            .getQueenRashmikaStream()
            .asBroadcastStream();
    _initialContacts =
        ref.read(chatControllerProvider).getCachedContacts(isAllChats: false);
    _initialPoojaGroups =
        ref.read(groupControllerProvider).getCachedGroups('groups_pooja');
    _initialRashmikaGroups =
        ref.read(groupControllerProvider).getCachedGroups('groups_rashmika');
  }

  int _getUnreadChatsCount(List<ChatContact> contacts) {
    return contacts
        .where((c) => c.unseenCount != null && c.unseenCount != false)
        .length;
  }

  int _getUnseenStatusCount(
    List<Map<String, dynamic>> statuses,
    String currentUserUid,
  ) {
    final Map<String, List<Map<String, dynamic>>> byUser = {};
    for (final s in statuses) {
      final uid = s['uid'] as String;
      if (uid == currentUserUid) continue;
      byUser.putIfAbsent(uid, () => []).add(s);
    }

    int count = 0;
    for (final userStatuses in byUser.values) {
      final hasUnseen = userStatuses.any((s) {
        final seenBy = Map<String, dynamic>.from(s['seenBy'] as Map? ?? {});
        return !seenBy.containsKey(currentUserUid);
      });
      if (hasUnseen) count++;
    }
    return count;
  }

  int _getUnseenCountForQueendom(List<GroupModel> groups, String queendom) {
    final currentUserId =
        FirebaseAuth.instance.currentUser?.uid ?? safeCurrentUserId();
    if (currentUserId == null || currentUserId.isEmpty) return 0;
    return groups
        .where(
          (g) => g.queendom == queendom && g.hasUnseenForUser(currentUserId),
        )
        .length;
  }

  @override
  Widget build(BuildContext context) {
    if (!AppCapabilities.current.chatEnabled) {
      final navItems = [
        _NavBarItemConfig(
          iconBuilder: (isSelected) => Icon(
            Icons.grid_view_rounded,
            size: 26,
            color: isSelected ? tabColor : Colors.white.withValues(alpha: 0.55),
          ),
          label: 'Home',
          badgeCount: 0,
        ),
        _NavBarItemConfig(
          iconBuilder: (isSelected) => _buildQueendomNavIcon(
            isSelected: isSelected,
            activeAsset: 'assets/images/queen_pooja_nav_active.jpg',
            inactiveAsset: 'assets/images/queen_pooja_nav_inactive.jpg',
          ),
          label: 'Pooja',
          badgeCount: 0,
        ),
        _NavBarItemConfig(
          iconBuilder: (isSelected) => _buildQueendomNavIcon(
            isSelected: isSelected,
            activeAsset: 'assets/images/queen_rashmika_nav_active.jpg',
            inactiveAsset: 'assets/images/queen_rashmika_nav_inactive.jpg',
          ),
          label: 'Rashmika',
          badgeCount: 0,
        ),
      ];

      return ValueListenableBuilder<int>(
        valueListenable: widget.selectedIndexListenable,
        builder: (context, selectedIndex, _) {
          return widget.isWide
              ? (widget.isExpandedDesktopSidebar
                  ? _HomeScreenDesktopSidebar(
                      selectedIndex: selectedIndex,
                      onItemTapped: widget.onItemTapped,
                      navItems: navItems,
                      onCollapse: widget.onToggleSidebarCollapsed,
                      onOpenCommandPalette: widget.onOpenCommandPalette,
                    )
                  : _HomeScreenSideNavRail(
                      selectedIndex: selectedIndex,
                      onItemTapped: widget.onItemTapped,
                      navItems: navItems,
                      canExpand: widget.canToggleDesktopSidebar,
                      onExpand: widget.onToggleSidebarCollapsed,
                    ))
              : _buildModernBottomNavBar(
                  navItems: navItems,
                  selectedIndex: selectedIndex,
                );
        },
      );
    }

    final currentUserUid =
        FirebaseAuth.instance.currentUser?.uid ?? safeCurrentUserId() ?? '';
    final statuses = ref.watch(statusStreamProvider).value ?? const [];

    return StreamBuilder<List<ChatContact>>(
      initialData: _initialContacts,
      stream: _chatContactsStream ?? Stream.value(const []),
      builder: (context, chatSnapshot) {
        return StreamBuilder<List<GroupModel>>(
          initialData: _initialPoojaGroups,
          stream: _poojaGroupsStream ?? const Stream.empty(),
          builder: (context, poojaSnapshot) {
            return StreamBuilder<List<GroupModel>>(
              initialData: _initialRashmikaGroups,
              stream: _rashmikaGroupsStream ?? const Stream.empty(),
              builder: (context, rashmikaSnapshot) {
                final contacts = chatSnapshot.data ?? const [];
                final poojaGroups = poojaSnapshot.data ?? const [];
                final rashmikaGroups = rashmikaSnapshot.data ?? const [];

                final unreadChatsCount = _getUnreadChatsCount(contacts);
                final unseenStatusCount =
                    _getUnseenStatusCount(statuses, currentUserUid);
                final poojaUnseenCount =
                    _getUnseenCountForQueendom(poojaGroups, 'Queen Pooja');
                final rashmikaUnseenCount =
                    _getUnseenCountForQueendom(rashmikaGroups, 'Queen Rashmika');

                final chatTabBadge = unreadChatsCount + unseenStatusCount;

                final navItems = [
                  _NavBarItemConfig(
                    iconBuilder: (isSelected) => Icon(
                      Icons.grid_view_rounded,
                      size: 26,
                      color: isSelected
                          ? tabColor
                          : Colors.white.withValues(alpha: 0.55),
                    ),
                    label: 'Home',
                    badgeCount: 0,
                  ),
                  _NavBarItemConfig(
                    iconBuilder: (isSelected) => Icon(
                      isSelected
                          ? Icons.chat_bubble_rounded
                          : Icons.chat_bubble_outline_rounded,
                      size: 26,
                      color: isSelected
                          ? tabColor
                          : Colors.white.withValues(alpha: 0.55),
                    ),
                    label: 'Chats',
                    badgeCount: chatTabBadge,
                  ),
                  _NavBarItemConfig(
                    iconBuilder: (isSelected) => _buildQueendomNavIcon(
                      isSelected: isSelected,
                      activeAsset: 'assets/images/queen_pooja_nav_active.jpg',
                      inactiveAsset: 'assets/images/queen_pooja_nav_inactive.jpg',
                    ),
                    label: 'Pooja',
                    badgeCount: poojaUnseenCount,
                  ),
                  _NavBarItemConfig(
                    iconBuilder: (isSelected) => _buildQueendomNavIcon(
                      isSelected: isSelected,
                      activeAsset: 'assets/images/queen_rashmika_nav_active.jpg',
                      inactiveAsset: 'assets/images/queen_rashmika_nav_inactive.jpg',
                    ),
                    label: 'Rashmika',
                    badgeCount: rashmikaUnseenCount,
                  ),
                ];

                return ValueListenableBuilder<int>(
                  valueListenable: widget.selectedIndexListenable,
                  builder: (context, selectedIndex, _) {
                    return widget.isWide
                        ? (widget.isExpandedDesktopSidebar
                            ? _HomeScreenDesktopSidebar(
                                selectedIndex: selectedIndex,
                                onItemTapped: widget.onItemTapped,
                                navItems: navItems,
                                onCollapse: widget.onToggleSidebarCollapsed,
                                onOpenCommandPalette:
                                    widget.onOpenCommandPalette,
                              )
                            : _HomeScreenSideNavRail(
                                selectedIndex: selectedIndex,
                                onItemTapped: widget.onItemTapped,
                                navItems: navItems,
                                canExpand: widget.canToggleDesktopSidebar,
                                onExpand: widget.onToggleSidebarCollapsed,
                              ))
                        : _buildModernBottomNavBar(
                            navItems: navItems,
                            selectedIndex: selectedIndex,
                          );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildModernBottomNavBar({
    required List<_NavBarItemConfig> navItems,
    required int selectedIndex,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF14131B),
        border: Border(
          top: BorderSide(
            color: Colors.white.withValues(alpha: 0.08),
            width: 1.0,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(22),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: List.generate(navItems.length, (index) {
                final item = navItems[index];
                final isSelected = selectedIndex == index;

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => widget.onItemTapped(index),
                  child: Semantics(
                    label: item.label,
                    button: true,
                    selected: isSelected,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      height: 44,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                      ),
                      decoration: isSelected
                          ? BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  tabColor.withValues(alpha: 0.24),
                                  accentOrange.withValues(alpha: 0.14),
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: tabColor.withValues(alpha: 0.55),
                                width: 1,
                              ),
                            )
                          : BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              color: Colors.transparent,
                            ),
                      child: _buildNavIcon(item: item, isSelected: isSelected),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }

  static Widget _buildQueendomNavIcon({
    required bool isSelected,
    required String activeAsset,
    required String inactiveAsset,
  }) {
    final asset = isSelected ? activeAsset : inactiveAsset;
    const size = 34.0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isSelected ? tabColor : Colors.white.withValues(alpha: 0.55),
          width: isSelected ? 2.0 : 1.4,
        ),
      ),
      child: ClipOval(
        child: Image.asset(
          asset,
          width: size,
          height: size,
          cacheWidth: 108,
          fit: BoxFit.cover,
          alignment: const Alignment(0, -0.35),
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          opacity: AlwaysStoppedAnimation<double>(isSelected ? 1.0 : 0.88),
        ),
      ),
    );
  }

  static Widget _buildNavIcon({
    required _NavBarItemConfig item,
    required bool isSelected,
  }) {
    final iconWidget = item.iconBuilder(isSelected);

    if (item.badgeCount <= 0) {
      return iconWidget;
    }

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        iconWidget,
        Positioned(
          right: -3,
          bottom: -2,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 3.5, vertical: 0.5),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [tabColor, accentOrange],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF14131B), width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: tabColor.withValues(alpha: 0.45),
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            constraints: const BoxConstraints(minWidth: 13, minHeight: 13),
            child: Center(
              child: Text(
                item.badgeCount > 99
                    ? '99+'
                    : item.badgeCount > 9
                        ? '9+'
                        : '${item.badgeCount}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 8.0,
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Royal Side Navigation Rail (Desktop & Wide Tablet Screens)
// ─────────────────────────────────────────────────────────────────────────────

class _HomeScreenSideNavRail extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onItemTapped;
  final List<_NavBarItemConfig> navItems;
  final bool canExpand;
  final VoidCallback? onExpand;

  const _HomeScreenSideNavRail({
    required this.selectedIndex,
    required this.onItemTapped,
    required this.navItems,
    this.canExpand = false,
    this.onExpand,
  });

  @override
  Widget build(BuildContext context) {
    final isShortLandscape = MediaQuery.sizeOf(context).height < 520;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF14131B),
        border: Border(
          right: BorderSide(
            color: Colors.white.withValues(alpha: 0.08),
            width: 1.0,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(4, 0),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        bottom: false,
        right: false,
        child: SizedBox(
          width: isShortLandscape ? 84 : 96,
          child: Column(
            children: [
              if (canExpand && onExpand != null) ...[
                SizedBox(height: isShortLandscape ? 4 : 8),
                Tooltip(
                  message: 'Expand sidebar',
                  child: IconButton(
                    onPressed: onExpand,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.keyboard_double_arrow_right_rounded,
                      size: 18,
                      color: Colors.white.withValues(alpha: 0.65),
                    ),
                  ),
                ),
                SizedBox(height: isShortLandscape ? 2 : 4),
              ] else
                SizedBox(height: isShortLandscape ? 6 : 12),
              Expanded(
                child: ListView.separated(
                  itemCount: navItems.length,
                  separatorBuilder: (_, _) =>
                      SizedBox(height: isShortLandscape ? 4 : 8),
                  padding: EdgeInsets.fromLTRB(
                    isShortLandscape ? 8 : 10,
                    0,
                    isShortLandscape ? 8 : 10,
                    bottomInset + (isShortLandscape ? 6 : 10),
                  ),
                  itemBuilder: (context, index) {
                    final item = navItems[index];
                    final isSelected = selectedIndex == index;

                    return MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onItemTapped(index),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          curve: Curves.easeOutCubic,
                          padding: EdgeInsets.symmetric(
                            vertical: isShortLandscape ? 6 : 10,
                            horizontal: 4,
                          ),
                          decoration: isSelected
                              ? BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      tabColor.withValues(alpha: 0.24),
                                      accentOrange.withValues(alpha: 0.14),
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: tabColor.withValues(alpha: 0.55),
                                    width: 1,
                                  ),
                                )
                              : BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  color: Colors.transparent,
                                ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildRailNavIcon(item: item, isSelected: isSelected),
                              SizedBox(height: isShortLandscape ? 3 : 5),
                              Text(
                                item.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isSelected
                                      ? tabColor
                                      : Colors.white.withValues(alpha: 0.6),
                                  fontSize: isShortLandscape ? 10.5 : 11,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _buildRailNavIcon({
    required _NavBarItemConfig item,
    required bool isSelected,
  }) {
    final iconWidget = item.iconBuilder(isSelected);

    if (item.badgeCount <= 0) {
      return iconWidget;
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        iconWidget,
        Positioned(
          right: -3,
          bottom: -2,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 3.5, vertical: 0.5),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [tabColor, accentOrange],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF14131B), width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: tabColor.withValues(alpha: 0.45),
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            constraints: const BoxConstraints(minWidth: 13, minHeight: 13),
            child: Center(
              child: Text(
                item.badgeCount > 99
                    ? '99+'
                    : item.badgeCount > 9
                        ? '9+'
                        : '${item.badgeCount}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 8.0,
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Expanded Desktop Navigation Sidebar (macOS / Windows >= 1040px)
// ─────────────────────────────────────────────────────────────────────────────

class _HomeScreenDesktopSidebar extends ConsumerWidget {
  final int selectedIndex;
  final ValueChanged<int> onItemTapped;
  final List<_NavBarItemConfig> navItems;
  final VoidCallback? onCollapse;
  final VoidCallback? onOpenCommandPalette;

  const _HomeScreenDesktopSidebar({
    required this.selectedIndex,
    required this.onItemTapped,
    required this.navItems,
    this.onCollapse,
    this.onOpenCommandPalette,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isApple = isAppleDesktopPlatform();
    final modKey = isApple ? '⌘' : 'Ctrl+';
    final aiSettings = ref.watch(aiAssistantSettingsProvider);
    final aiProfile = aiCharacterById(aiSettings.character);

    return Container(
      key: const ValueKey('desktop_expanded_sidebar'),
      width: 244,
      decoration: BoxDecoration(
        color: const Color(0xFF12101B),
        border: Border(
          right: BorderSide(
            color: Colors.white.withValues(alpha: 0.08),
            width: 1.0,
          ),
        ),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Sidebar header: Quick Jump trigger & collapse button
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: onOpenCommandPalette,
                        borderRadius: BorderRadius.circular(11),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.09),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.search_rounded,
                                size: 15,
                                color: Colors.white.withValues(alpha: 0.6),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  'Quick search',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.55),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  '${modKey}K',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.65),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (onCollapse != null) ...[
                    const SizedBox(width: 4),
                    Tooltip(
                      message: 'Collapse sidebar',
                      child: IconButton(
                        onPressed: onCollapse,
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 30,
                          minHeight: 30,
                        ),
                        icon: Icon(
                          Icons.keyboard_double_arrow_left_rounded,
                          size: 17,
                          color: Colors.white.withValues(alpha: 0.55),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
                children: [
                  _sidebarSectionLabel('SANCTUARY'),
                  const SizedBox(height: 6),
                  for (var index = 0; index < navItems.length; index++) ...[
                    _DesktopSidebarNavRow(
                      item: navItems[index],
                      isSelected: selectedIndex == index,
                      shortcutLabel: '$modKey${index + 1}',
                      onTap: () => onItemTapped(index),
                    ),
                    const SizedBox(height: 4),
                  ],
                  const SizedBox(height: 14),
                  Divider(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.07),
                  ),
                  const SizedBox(height: 14),
                  _sidebarSectionLabel('WORKSPACE'),
                  const SizedBox(height: 6),
                  if (aiSettings.enabled)
                    _DesktopSidebarToolTile(
                      leading: AiCompanionMiniAvatar(
                        size: 24,
                        character: aiProfile.id,
                      ),
                      title: aiProfile.name,
                      accentColor: aiProfile.primaryColor,
                      onTap: () => Navigator.pushNamed(
                        context,
                        AiAssistantScreen.routeName,
                      ),
                    ),
                  _DesktopSidebarToolTile(
                    icon: Icons.bookmark_rounded,
                    title: 'Bookmarks',
                    accentColor: const Color(0xFFFFD700),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const BookmarkScreen()),
                    ),
                  ),
                  _DesktopSidebarToolTile(
                    icon: Icons.folder_open_rounded,
                    title: 'Local Files & ZIP',
                    accentColor: const Color(0xFF64B5F6),
                    onTap: () => FolderGalleryScreen.showPickerOptions(context),
                  ),
                  _DesktopSidebarToolTile(
                    icon: Icons.download_for_offline_rounded,
                    title: 'IG Profile Saver',
                    accentColor: const Color(0xFFE1306C),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            const InstagramProfileDownloaderScreen(),
                      ),
                    ),
                  ),
                  _DesktopSidebarToolTile(
                    icon: Icons.shuffle_rounded,
                    title: 'Multi-Shuffle',
                    accentColor: const Color(0xFFBA68C8),
                    onTap: () => MultiGalleryShuffleSheet.show(context),
                  ),
                  _DesktopSidebarToolTile(
                    icon: Icons.compare_rounded,
                    title: 'Duplicate Finder',
                    accentColor: const Color(0xFFFFB74D),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const DuplicateFinderScreen(),
                      ),
                    ),
                  ),
                  _DesktopSidebarToolTile(
                    icon: Icons.collections_rounded,
                    title: 'Photo Counts',
                    accentColor: const Color(0xFFFFD700),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const PhotoCountScreen(),
                      ),
                    ),
                  ),
                  _DesktopSidebarToolTile(
                    icon: Icons.checklist_rounded,
                    title: 'Tasks',
                    accentColor: const Color(0xFF4DD0E1),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const TodoPage()),
                    ),
                  ),
                  _DesktopSidebarToolTile(
                    icon: Icons.calendar_today_rounded,
                    title: 'Calendar',
                    accentColor: const Color(0xFFFF8A65),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const EventsCalendarPage(),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Pinned Settings footer
            Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: Colors.white.withValues(alpha: 0.07),
                  ),
                ),
              ),
              child: _DesktopSidebarToolTile(
                icon: Icons.settings_rounded,
                title: 'Settings',
                accentColor: const Color(0xFF00D2D3),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    settings: const RouteSettings(
                      name: SettingsScreen.routeName,
                    ),
                    builder: (_) => const SettingsScreen(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sidebarSectionLabel(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Text(
        title,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.42),
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}

class _DesktopSidebarNavRow extends StatefulWidget {
  final _NavBarItemConfig item;
  final bool isSelected;
  final String shortcutLabel;
  final VoidCallback onTap;

  const _DesktopSidebarNavRow({
    required this.item,
    required this.isSelected,
    required this.shortcutLabel,
    required this.onTap,
  });

  @override
  State<_DesktopSidebarNavRow> createState() => _DesktopSidebarNavRowState();
}

class _DesktopSidebarNavRowState extends State<_DesktopSidebarNavRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isSelected = widget.isSelected;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            gradient: isSelected
                ? LinearGradient(
                    colors: [
                      tabColor.withValues(alpha: 0.22),
                      accentOrange.withValues(alpha: 0.12),
                    ],
                  )
                : null,
            color: isSelected
                ? null
                : (_hovered
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.transparent),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? tabColor.withValues(alpha: 0.42)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 30,
                height: 30,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _HomeScreenSideNavRail._buildRailNavIcon(
                      item: widget.item,
                      isSelected: isSelected,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isSelected
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.78),
                    fontSize: 13.5,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              Text(
                widget.shortcutLabel,
                style: TextStyle(
                  color: isSelected
                      ? tabColor.withValues(alpha: 0.9)
                      : Colors.white.withValues(alpha: 0.28),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopSidebarToolTile extends StatefulWidget {
  final IconData? icon;
  final Widget? leading;
  final String title;
  final Color accentColor;
  final VoidCallback onTap;

  const _DesktopSidebarToolTile({
    this.icon,
    this.leading,
    required this.title,
    required this.accentColor,
    required this.onTap,
  });

  @override
  State<_DesktopSidebarToolTile> createState() =>
      _DesktopSidebarToolTileState();
}

class _DesktopSidebarToolTileState extends State<_DesktopSidebarToolTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7.5),
          decoration: BoxDecoration(
            color: _hovered
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              widget.leading ??
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: widget.accentColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Icon(
                      widget.icon,
                      size: 14,
                      color: widget.accentColor,
                    ),
                  ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _hovered
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.78),
                    fontSize: 12.8,
                    fontWeight: FontWeight.w500,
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

class _NavBarItemConfig {
  final Widget Function(bool isSelected) iconBuilder;
  final String label;
  final int badgeCount;

  const _NavBarItemConfig({
    required this.iconBuilder,
    required this.label,
    required this.badgeCount,
  });
}
