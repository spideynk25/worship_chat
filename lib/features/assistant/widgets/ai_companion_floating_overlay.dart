import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/widgets/ai_chat_bubble_card.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';
import 'package:worship_chat/features/assistant/screens/ai_assistant_screen.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_chat_components.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_avatar.dart';

/// Shared state controller connecting [AiCompanionRouteObserver] and [RootGate]
/// with [AiCompanionFloatingOverlay].
class AiCompanionOverlayController {
  AiCompanionOverlayController._();

  static final AiCompanionOverlayController instance = AiCompanionOverlayController._();

  final ValueNotifier<bool> bootGateActive = ValueNotifier<bool>(false);
  final ValueNotifier<bool> hideForRoute = ValueNotifier<bool>(false);
  final ValueNotifier<bool> aiScreenOpen = ValueNotifier<bool>(false);
  final ValueNotifier<String?> activeScreenHint = ValueNotifier<String?>(null);
  int _aiScreenDepth = 0;

  void enterAiScreen() {
    _aiScreenDepth += 1;
    if (_aiScreenDepth > 0 && !aiScreenOpen.value) {
      _updateSafe(() {
        if (_aiScreenDepth > 0 && !aiScreenOpen.value) {
          aiScreenOpen.value = true;
        }
      });
    }
  }

  void exitAiScreen() {
    if (_aiScreenDepth > 0) {
      _aiScreenDepth -= 1;
    }
    if (_aiScreenDepth == 0 && aiScreenOpen.value) {
      _updateSafe(() {
        if (_aiScreenDepth == 0 && aiScreenOpen.value) {
          aiScreenOpen.value = false;
        }
      });
    }
  }

  void setBootGateActive(bool active) {
    if (bootGateActive.value == active) return;
    _updateSafe(() {
      if (bootGateActive.value != active) {
        bootGateActive.value = active;
      }
    });
  }

  void updateRouteState({
    required bool hide,
    required String? screenHint,
  }) {
    if (hideForRoute.value == hide && activeScreenHint.value == screenHint) {
      return;
    }
    _updateSafe(() {
      if (hideForRoute.value != hide) {
        hideForRoute.value = hide;
      }
      if (activeScreenHint.value != screenHint) {
        activeScreenHint.value = screenHint;
      }
    });
  }

  void resetForTests() {
    _aiScreenDepth = 0;
    bootGateActive.value = false;
    hideForRoute.value = false;
    aiScreenOpen.value = false;
    activeScreenHint.value = null;
  }

  void _updateSafe(VoidCallback fn) {
    final phase = SchedulerBinding.instance.schedulerPhase;
    // Defer updates unless the scheduler is completely idle so ValueNotifier
    // listeners mounting inside warm-up or build frames never rebuild mid-frame.
    if (phase != SchedulerPhase.idle) {
      WidgetsBinding.instance.addPostFrameCallback((_) => fn());
    } else {
      fn();
    }
  }
}

/// Tracks active [PageRoute]s so the floating AI companion avatar automatically hides
/// on splash, auth, status viewers, and the full-screen AI chat route, while
/// providing real-time screen awareness on every other screen.
class AiCompanionRouteObserver extends NavigatorObserver {
  final List<PageRoute<dynamic>> _pageStack = [];

  static const Set<String> _hiddenRouteNames = {
    '/landing',
    '/login-screen',
    '/register-screen',
    '/forget-screen',
    '/user-information-screen',
    '/ai-assistant',
    '/view-status-screen',
    '/confirm-status-screen',
  };

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    if (route is PageRoute<dynamic>) {
      _pageStack.add(route);
      _syncTopRoute();
    }
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    if (oldRoute is PageRoute<dynamic>) {
      _pageStack.remove(oldRoute);
    }
    if (newRoute is PageRoute<dynamic>) {
      _pageStack.add(newRoute);
    }
    _syncTopRoute();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    if (route is PageRoute<dynamic>) {
      _pageStack.remove(route);
      _syncTopRoute();
    }
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    if (route is PageRoute<dynamic>) {
      _pageStack.remove(route);
      _syncTopRoute();
    }
  }

  void _syncTopRoute() {
    if (_pageStack.isEmpty) {
      AiCompanionOverlayController.instance.updateRouteState(
        hide: false,
        screenHint: null,
      );
      return;
    }

    final top = _pageStack.last;
    final name = top.settings.name?.trim() ?? '';
    final hide = _hiddenRouteNames.contains(name);
    final hint = _describeRoute(top, name);
    AiCompanionOverlayController.instance.updateRouteState(
      hide: hide,
      screenHint: hint,
    );
  }

  String? _describeRoute(PageRoute<dynamic> route, String routeName) {
    switch (routeName) {
      case '/home':
        return 'Home & Queendom';
      case '/gallery-home':
        return 'Queendom Gallery';
      case '/todo-page':
        return 'Shared Tasks';
      case '/events-calendar-page':
        return 'Events Calendar';
      case '/bookmarks':
        return 'Bookmarks';
      case '/settings-screen':
        return 'Settings';
      case '/profile-screen':
        return 'Profile';
      case '/photo-counts':
        return 'Photo Counts';
      case '/duplicate-finder':
        return 'Duplicate Finder';
      case '/display-settings-screen':
        return 'Display Settings';
      case '/home-widget-settings':
        return 'Home Widget Settings';
      case '/queendom-management-screen':
        return 'Queendom Customization';
      case '/development-screen':
        return 'Diagnostics';
      case '/mobile-chat-screen':
        final args = route.settings.arguments;
        if (args is Map && args['name'] is String) {
          final contact = (args['name'] as String).trim();
          if (contact.isNotEmpty) return 'Chat with $contact';
        }
        return '1-on-1 Chat';
      default:
        return 'Worship Chat';
    }
  }
}

/// Global floating AI companion avatar + instant expandable quick-help sheet
/// rendered above active app routes via `MaterialApp.builder`.
class AiCompanionFloatingOverlay extends ConsumerStatefulWidget {
  final Widget child;
  final GlobalKey<NavigatorState>? navigatorKey;

  const AiCompanionFloatingOverlay({
    super.key,
    required this.child,
    this.navigatorKey,
  });

  @override
  ConsumerState<AiCompanionFloatingOverlay> createState() =>
      _AiCompanionFloatingOverlayState();
}

class _AiCompanionFloatingOverlayState extends ConsumerState<AiCompanionFloatingOverlay>
    with WidgetsBindingObserver {
  static const double _avatarSize = 58.0;
  static const double _edgeMargin = 8.0;
  static const String _floatingPosPrefKey = 'worship_ai_floating_pos_v1';

  double _xFraction = 1.0;
  double _yFraction = 0.72;
  bool _hasUserMovedDuringSession = false;
  Offset? _dragOffset;
  bool _isExpanded = false;
  bool _hasUnreadReply = false;
  String? _previewReply;
  Timer? _previewTimer;
  Timer? _taskLingerTimer;
  int? _lastScheduledCompletedTaskId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AiCompanionOverlayController.instance.hideForRoute
        .addListener(_collapseIfHidden);
    AiCompanionOverlayController.instance.aiScreenOpen
        .addListener(_collapseIfHidden);
    AiLiveTaskController.instance.activeTaskNotifier
        .addListener(_onLiveTaskChanged);
    _loadSavedPosition();
  }

  void _onLiveTaskChanged() {
    final task = AiLiveTaskController.instance.activeTaskNotifier.value;
    if (task == null || !task.isCompleted) {
      _taskLingerTimer?.cancel();
      _taskLingerTimer = null;
      _lastScheduledCompletedTaskId = null;
      return;
    }
    if (_lastScheduledCompletedTaskId == task.taskId) return;
    _lastScheduledCompletedTaskId = task.taskId;
    _taskLingerTimer?.cancel();
    _taskLingerTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) {
        AiLiveTaskController.instance.dismiss(task.taskId);
      }
    });
  }

  void _collapseIfHidden() {
    final ctrl = AiCompanionOverlayController.instance;
    if ((ctrl.hideForRoute.value || ctrl.aiScreenOpen.value) &&
        _isExpanded &&
        mounted) {
      setState(() => _isExpanded = false);
    }
  }

  Future<void> _loadSavedPosition() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_floatingPosPrefKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final savedX = (decoded['x'] as num?)?.toDouble();
      final savedY = (decoded['y'] as num?)?.toDouble();
      if (savedX == null || savedY == null) return;
      if (!mounted || _hasUserMovedDuringSession) return;
      setState(() {
        _xFraction = savedX.clamp(0.0, 1.0);
        _yFraction = savedY.clamp(0.0, 1.0);
      });
    } catch (_) {}
  }

  Future<void> _saveFloatingPosition(double xFraction, double yFraction) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _floatingPosPrefKey,
        jsonEncode({'x': xFraction, 'y': yFraction}),
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AiCompanionOverlayController.instance.hideForRoute
        .removeListener(_collapseIfHidden);
    AiCompanionOverlayController.instance.aiScreenOpen
        .removeListener(_collapseIfHidden);
    AiLiveTaskController.instance.activeTaskNotifier
        .removeListener(_onLiveTaskChanged);
    _previewTimer?.cancel();
    _taskLingerTimer?.cancel();
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() async {
    if (_isExpanded && mounted) {
      setState(() => _isExpanded = false);
      return true;
    }
    return false;
  }

  void _openQuickPanel() {
    HapticFeedback.selectionClick();
    _previewTimer?.cancel();
    setState(() {
      _isExpanded = true;
      _hasUnreadReply = false;
      _previewReply = null;
    });
  }

  void _minimizeQuickPanel() {
    if (!mounted) return;
    setState(() => _isExpanded = false);
  }

  void _openFullScreenChat() {
    setState(() {
      _isExpanded = false;
      _hasUnreadReply = false;
      _previewReply = null;
    });
    final nav = widget.navigatorKey?.currentState ?? Navigator.maybeOf(context);
    nav?.pushNamed(AiAssistantScreen.routeName);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(aiAssistantSettingsProvider);
    final aiEnabled = settings.enabled;
    final profile = aiCharacterById(settings.character);
    final aiState = ref.watch(aiAssistantProvider);

    ref.listen<bool>(
      aiAssistantSettingsProvider.select((s) => s.enabled),
      (prev, next) {
        if (!next && _isExpanded && mounted) {
          setState(() {
            _isExpanded = false;
            _previewReply = null;
            _hasUnreadReply = false;
          });
        }
      },
    );

    ref.listen<AiCharacterId>(
      aiAssistantSettingsProvider.select((s) => s.character),
      (prev, next) {
        if (prev != next && mounted) {
          _previewTimer?.cancel();
          setState(() {
            _previewReply = null;
            _hasUnreadReply = false;
          });
        }
      },
    );

    ref.listen<AiAssistantState>(aiAssistantProvider, (prev, next) {
      if (!_isExpanded &&
          prev?.isSending == true &&
          !next.isSending &&
          next.messages.isNotEmpty &&
          !next.messages.last.isUser &&
          mounted) {
        final snippet = next.messages.last.content.replaceAll('\n', ' ').trim();
        _previewTimer?.cancel();
        setState(() {
          _hasUnreadReply = true;
          _previewReply = snippet;
        });
        _previewTimer = Timer(const Duration(seconds: 4), () {
          if (mounted) {
            setState(() => _previewReply = null);
          }
        });
      }
    });

    final ctrl = AiCompanionOverlayController.instance;
    final liveCtrl = AiLiveTaskController.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([
        ctrl.bootGateActive,
        ctrl.hideForRoute,
        ctrl.aiScreenOpen,
        liveCtrl.activeTaskNotifier,
        liveCtrl.bottomSnackBarVisibleNotifier,
      ]),
      builder: (context, _) {
        final visible = aiEnabled &&
            !ctrl.bootGateActive.value &&
            !ctrl.hideForRoute.value &&
            !ctrl.aiScreenOpen.value;
        if (!visible) {
          return widget.child;
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            if (!_isExpanded)
              ..._buildFloatingDockItems(
                context,
                aiState.isSending,
                profile,
                liveTask: liveCtrl.activeTaskNotifier.value,
                avoidBottomSnackBar: liveCtrl.bottomSnackBarVisibleNotifier.value,
              ),
            if (_isExpanded)
              Positioned.fill(
                child: _AiCompanionPanelOverlayHost(
                  navigatorKey: widget.navigatorKey,
                  onMinimize: _minimizeQuickPanel,
                  onExpandFullScreen: _openFullScreenChat,
                ),
              ),
          ],
        );
      },
    );
  }

  void _finishDrag({
    required double minX,
    required double spanX,
    required double minY,
    required double spanY,
    required Offset fallback,
  }) {
    final dropped = _dragOffset ?? fallback;
    final nextXFraction = ((dropped.dx - minX) / spanX).clamp(0.0, 1.0);
    final nextYFraction = ((dropped.dy - minY) / spanY).clamp(0.0, 1.0);
    setState(() {
      _hasUserMovedDuringSession = true;
      _xFraction = nextXFraction;
      _yFraction = nextYFraction;
      _dragOffset = null;
    });
    _saveFloatingPosition(nextXFraction, nextYFraction);
  }

  List<Widget> _buildFloatingDockItems(
    BuildContext context,
    bool isSending,
    AiCharacterProfile profile, {
    AiLiveTaskState? liveTask,
    bool avoidBottomSnackBar = false,
  }) {
    final media = MediaQuery.of(context);
    final screen = media.size;
    final padding = media.padding;
    final keyboardBottom = media.viewInsets.bottom;

    final minX = math.max(_edgeMargin, padding.left + _edgeMargin);
    final maxX = math.max(
      minX,
      screen.width - padding.right - _avatarSize - _edgeMargin,
    );
    final spanX = math.max(1.0, maxX - minX);

    final minY = padding.top + 8.0;
    final maxY = math.max(
      minY,
      screen.height - padding.bottom - keyboardBottom - _avatarSize - 8.0,
    );
    final snackClearance = avoidBottomSnackBar ? 104.0 : 0.0;
    final effectiveMaxY = math.max(minY, maxY - snackClearance);
    final spanY = math.max(1.0, maxY - minY);

    final isDragging = _dragOffset != null;
    final double currentX;
    final double currentY;
    if (isDragging) {
      currentX = _dragOffset!.dx.clamp(minX, maxX);
      currentY = _dragOffset!.dy.clamp(minY, maxY);
    } else {
      currentX = (minX + _xFraction * spanX).clamp(minX, maxX);
      currentY = (minY + _yFraction * spanY).clamp(minY, effectiveMaxY);
    }

    final mood = (isSending || (liveTask != null && !liveTask.isCompleted && !liveTask.isError))
        ? AiCompanionAvatarMood.thinking
        : _hasUnreadReply || (liveTask?.isCompleted == true && !liveTask!.isError)
            ? AiCompanionAvatarMood.excited
            : AiCompanionAvatarMood.idle;

    final avatarButton = GestureDetector(
      key: const Key('ai_floating_avatar_button'),
      behavior: HitTestBehavior.opaque,
      onTap: _openQuickPanel,
      onPanStart: (_) {
        setState(() {
          _dragOffset = Offset(currentX, currentY);
        });
      },
      onPanUpdate: (details) {
        final base = _dragOffset ?? Offset(currentX, currentY);
        setState(() {
          _dragOffset = Offset(
            (base.dx + details.delta.dx).clamp(minX, maxX),
            (base.dy + details.delta.dy).clamp(minY, maxY),
          );
        });
      },
      onPanEnd: (_) => _finishDrag(
        minX: minX,
        spanX: spanX,
        minY: minY,
        spanY: spanY,
        fallback: Offset(currentX, currentY),
      ),
      onPanCancel: () {
        if (_dragOffset != null) {
          _finishDrag(
            minX: minX,
            spanX: spanX,
            minY: minY,
            spanY: spanY,
            fallback: Offset(currentX, currentY),
          );
        }
      },
      child: Semantics(
        button: true,
        label: 'Ask ${profile.name} AI',
        child: Container(
          width: _avatarSize,
          height: _avatarSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: (isSending
                        ? profile.thinkingColor
                        : profile.primaryColor)
                    .withValues(alpha: 0.42),
                blurRadius: 16,
                spreadRadius: 1,
                offset: const Offset(0, 4),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              AiCompanionAvatar(
                size: _avatarSize,
                mood: mood,
                character: profile.id,
                showPetals: !isDragging,
                enableAnimation: !isDragging,
              ),
              if (isSending || _hasUnreadReply)
                Positioned(
                  right: 1,
                  top: 1,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: isSending
                          ? profile.thinkingColor
                          : profile.primaryColor,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF0F0E17),
                        width: 2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    final items = <Widget>[];
    final hasPreview =
        _previewReply != null && _previewReply!.trim().isNotEmpty;
    if (!isDragging && (liveTask != null || hasPreview)) {
      final avatarRect = Rect.fromLTWH(
        currentX,
        currentY,
        _avatarSize,
        _avatarSize,
      );
      final placement = computeFloatingBubblePlacement(
        screen: screen,
        safePadding: padding,
        keyboardBottom: keyboardBottom,
        avatarRect: avatarRect,
        snackBarReserveBottom: snackClearance,
      );

      final isLiveTask = liveTask != null;
      final effectiveAccent = isLiveTask
          ? (liveTask.isError
              ? const Color(0xFFFF5252)
              : liveTask.isCompleted
                  ? const Color(0xFF00E676)
                  : switch (liveTask.kind) {
                      AiLiveTaskKind.wish => const Color(0xFFFF4081),
                      AiLiveTaskKind.galleryUpload => const Color(0xFF38BDF8),
                      AiLiveTaskKind.galleryDownload => const Color(0xFF4ADE80),
                      AiLiveTaskKind.appUpdate => const Color(0xFF818CF8),
                      AiLiveTaskKind.duplicateScan => const Color(0xFFF59E0B),
                      AiLiveTaskKind.mediaSend ||
                      AiLiveTaskKind.generic =>
                        profile.primaryColor,
                    })
          : profile.softColor;

      final speakerCue = isLiveTask
          ? (liveTask.isError
              ? '🖤 ${profile.shortName} says • Hit a snag'
              : liveTask.isCompleted
                  ? '🖤 ${profile.shortName} says • All set!'
                  : switch (liveTask.kind) {
                      AiLiveTaskKind.wish =>
                        '🖤 ${profile.shortName} says • Wishing...',
                      AiLiveTaskKind.galleryUpload =>
                        '🖤 ${profile.shortName} says • Uploading...',
                      AiLiveTaskKind.galleryDownload =>
                        '🖤 ${profile.shortName} says • Saving...',
                      AiLiveTaskKind.appUpdate =>
                        '🖤 ${profile.shortName} says • Updating...',
                      AiLiveTaskKind.duplicateScan =>
                        '🖤 ${profile.shortName} says • Scanning...',
                      AiLiveTaskKind.mediaSend =>
                        '🖤 ${profile.shortName} says • Sending...',
                      AiLiveTaskKind.generic =>
                        '🖤 ${profile.shortName} says • Working...',
                    })
          : '🖤 ${profile.shortName} says';

      items.add(
        Positioned(
          key: const Key('ai_floating_chat_bubble'),
          left: placement.left,
          right: placement.right,
          top: placement.top,
          bottom: placement.bottom,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: placement.maxWidth,
              maxHeight: placement.maxHeight,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: AiSpeechBubbleCard(
                  cardKey: Key(
                    isLiveTask
                        ? 'ai_floating_progress_bubble_${liveTask.taskId}'
                        : 'ai_floating_preview_bubble',
                  ),
                  profile: profile,
                  accentColor: effectiveAccent,
                  speakerLine: speakerCue,
                  message: isLiveTask ? liveTask.message : _previewReply!,
                  liveTask: liveTask,
                  tailDirection: placement.tailDirection,
                  tailFraction: placement.tailFraction,
                  showRolePill: placement.maxWidth >= 210,
                  onTapBubble: isLiveTask ? null : _openQuickPanel,
                  onDismiss: () {
                    if (isLiveTask) {
                      AiLiveTaskController.instance.dismiss(liveTask.taskId);
                    } else {
                      _previewTimer?.cancel();
                      if (mounted) {
                        setState(() => _previewReply = null);
                      }
                    }
                  },
                ),
              ),
            ),
          ),
        ),
      );
    }

    items.add(
      AnimatedPositioned(
        duration: isDragging
            ? Duration.zero
            : const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        left: currentX,
        top: currentY,
        child: Material(
          type: MaterialType.transparency,
          child: avatarButton,
        ),
      ),
    );

    return items;
  }
}

/// Exact viewport placement for a speech bubble anchored to the dragged floating AI avatar.
@immutable
class FloatingBubblePlacement {
  final double? left;
  final double? right;
  final double? top;
  final double? bottom;
  final double maxWidth;
  final double maxHeight;
  final AiBubbleTailDirection tailDirection;
  final double tailFraction;

  const FloatingBubblePlacement({
    this.left,
    this.right,
    this.top,
    this.bottom,
    required this.maxWidth,
    required this.maxHeight,
    required this.tailDirection,
    this.tailFraction = 0.5,
  });
}

/// Computes an overflow-safe position beside, above, or below [avatarRect] for
/// any user-chosen floating position across arbitrary screen sizes and insets.
FloatingBubblePlacement computeFloatingBubblePlacement({
  required Size screen,
  required EdgeInsets safePadding,
  required double keyboardBottom,
  required Rect avatarRect,
  double snackBarReserveBottom = 0.0,
}) {
  const double edge = 8.0;
  const double gap = 6.0;
  const double minSideWidth = 186.0;
  const double preferredBubbleWidth = 266.0;
  const double preferredVertMaxHeight = 280.0;

  final safeLeft = math.max(edge, safePadding.left + edge);
  final safeRight = math.max(
    safeLeft + 80.0,
    screen.width - safePadding.right - edge,
  );
  final safeTop = safePadding.top + edge;
  final safeBottom = math.max(
    safeTop + 72.0,
    screen.height -
        safePadding.bottom -
        keyboardBottom -
        snackBarReserveBottom -
        edge,
  );

  final usableW = math.max(80.0, safeRight - safeLeft);
  final usableH = math.max(72.0, safeBottom - safeTop);

  final leftSpace = avatarRect.left - safeLeft - gap;
  final rightSpace = safeRight - avatarRect.right - gap;
  final topSpace = avatarRect.top - safeTop - gap;
  final bottomSpace = safeBottom - avatarRect.bottom - gap;

  // Prefer placing beside the avatar when sufficient horizontal room exists.
  if (math.max(leftSpace, rightSpace) >= minSideWidth) {
    final bool placeOnRight = rightSpace >= leftSpace;
    final double availSideW = math.max(minSideWidth, placeOnRight ? rightSpace : leftSpace);
    final double bubbleW = math.min(preferredBubbleWidth, math.min(availSideW, usableW));

    final bool inUpperHalf = avatarRect.center.dy <= (safeTop + safeBottom) / 2;
    if (inUpperHalf) {
      final double top = avatarRect.top.clamp(
        safeTop,
        math.max(safeTop, safeBottom - 84.0),
      );
      final double maxH = math.max(60.0, math.min(usableH, safeBottom - top));
      return FloatingBubblePlacement(
        left: placeOnRight ? avatarRect.right + gap : null,
        right: placeOnRight ? null : screen.width - (avatarRect.left - gap),
        top: top,
        maxWidth: bubbleW,
        maxHeight: maxH,
        tailDirection:
            placeOnRight ? AiBubbleTailDirection.left : AiBubbleTailDirection.right,
      );
    } else {
      final double bottomAnchorY = avatarRect.bottom.clamp(
        math.min(safeBottom, safeTop + 84.0),
        safeBottom,
      );
      final double maxH = math.max(60.0, math.min(usableH, bottomAnchorY - safeTop));
      return FloatingBubblePlacement(
        left: placeOnRight ? avatarRect.right + gap : null,
        right: placeOnRight ? null : screen.width - (avatarRect.left - gap),
        bottom: math.max(edge, screen.height - bottomAnchorY),
        maxWidth: bubbleW,
        maxHeight: maxH,
        tailDirection:
            placeOnRight ? AiBubbleTailDirection.left : AiBubbleTailDirection.right,
      );
    }
  }

  // Otherwise (avatar placed horizontally near middle on a compact viewport),
  // stack cleanly ABOVE or BELOW the avatar using full safe width.
  final double bubbleW = math.min(276.0, usableW);
  final double bubbleLeft = (avatarRect.center.dx - bubbleW / 2).clamp(
    safeLeft,
    math.max(safeLeft, safeRight - bubbleW),
  );
  final double tailFrac =
      ((avatarRect.center.dx - bubbleLeft) / math.max(1.0, bubbleW))
          .clamp(0.14, 0.86);

  final bool placeAbove = topSpace >= bottomSpace;
  if (placeAbove) {
    final double anchorBottomY = avatarRect.top - gap;
    final double maxH = math.max(56.0, math.min(preferredVertMaxHeight, topSpace));
    return FloatingBubblePlacement(
      left: bubbleLeft,
      bottom: math.max(edge, screen.height - anchorBottomY),
      maxWidth: bubbleW,
      maxHeight: maxH,
      tailDirection: AiBubbleTailDirection.bottom,
      tailFraction: tailFrac,
    );
  }

  final double anchorTopY = (avatarRect.bottom + gap).clamp(
    safeTop,
    math.max(safeTop, safeBottom - 56.0),
  );
  final double maxH = math.max(56.0, math.min(preferredVertMaxHeight, bottomSpace));
  return FloatingBubblePlacement(
    left: bubbleLeft,
    top: anchorTopY,
    maxWidth: bubbleW,
    maxHeight: maxH,
    tailDirection: AiBubbleTailDirection.top,
    tailFraction: tailFrac,
  );
}

/// Hosts [_AiCompanionExpandedAssistSheet] inside a dedicated [Overlay] so
/// [TextField] and [SelectableText] toolbars always have an [Overlay] ancestor.
class _AiCompanionPanelOverlayHost extends StatefulWidget {
  final GlobalKey<NavigatorState>? navigatorKey;
  final VoidCallback onMinimize;
  final VoidCallback onExpandFullScreen;

  const _AiCompanionPanelOverlayHost({
    required this.navigatorKey,
    required this.onMinimize,
    required this.onExpandFullScreen,
  });

  @override
  State<_AiCompanionPanelOverlayHost> createState() =>
      _AiCompanionPanelOverlayHostState();
}

class _AiCompanionPanelOverlayHostState extends State<_AiCompanionPanelOverlayHost> {
  late final OverlayEntry _entry;

  @override
  void initState() {
    super.initState();
    _entry = OverlayEntry(
      builder: (_) => _AiCompanionExpandedAssistSheet(
        navigatorKey: widget.navigatorKey,
        onMinimize: () => widget.onMinimize(),
        onExpandFullScreen: () => widget.onExpandFullScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Overlay(initialEntries: [_entry]);
  }
}

class _AiCompanionExpandedAssistSheet extends ConsumerStatefulWidget {
  final GlobalKey<NavigatorState>? navigatorKey;
  final VoidCallback onMinimize;
  final VoidCallback onExpandFullScreen;

  const _AiCompanionExpandedAssistSheet({
    required this.navigatorKey,
    required this.onMinimize,
    required this.onExpandFullScreen,
  });

  @override
  ConsumerState<_AiCompanionExpandedAssistSheet> createState() =>
      _AiCompanionExpandedAssistSheetState();
}

class _AiCompanionExpandedAssistSheetState
    extends ConsumerState<_AiCompanionExpandedAssistSheet> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send([String? overrideText]) async {
    final text = (overrideText ?? _inputController.text).trim();
    if (text.isEmpty) return;
    if (overrideText == null) {
      _inputController.clear();
    }
    _scrollToBottom();
    await ref.read(aiAssistantProvider.notifier).sendMessage(
          text,
          activeScreenHint:
              AiCompanionOverlayController.instance.activeScreenHint.value,
        );
    _scrollToBottom();
  }

  void _scrollToBottom() {
    scrollAiChatToBottom(
      _scrollController,
      isMounted: () => mounted,
      duration: const Duration(milliseconds: 220),
    );
  }

  @override
  Widget build(BuildContext context) {
    final characterId = ref.watch(
      aiAssistantSettingsProvider.select((s) => s.character),
    );
    final profile = aiCharacterById(characterId);
    final state = ref.watch(aiAssistantProvider);
    ref.listen<int>(
      aiAssistantProvider.select((s) => s.messages.length),
      (_, _) => _scrollToBottom(),
    );

    final media = MediaQuery.of(context);
    final size = media.size;
    final bottomInset = media.viewInsets.bottom;
    final topSafe = media.padding.top;
    final bottomSafe = media.padding.bottom;

    final availableHeight = math.max(
      240.0,
      size.height - topSafe - bottomSafe - bottomInset - 28.0,
    );
    final panelHeight = math.min(availableHeight * 0.78, 470.0);
    final panelWidth = math.min(size.width - 20.0, 420.0);
    final navContext = widget.navigatorKey?.currentContext;

    return ValueListenableBuilder<String?>(
      valueListenable: AiCompanionOverlayController.instance.activeScreenHint,
      builder: (context, screenHint, _) {
        final prompts = aiCompanionPromptsForScreen(
          screenHint,
          character: characterId,
        );
        final mood = state.isSending
            ? AiCompanionAvatarMood.thinking
            : AiCompanionAvatarMood.idle;

        return Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onMinimize,
                  child: Container(
                    color: Colors.black.withValues(alpha: 0.45),
                  ),
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                bottom: bottomInset + bottomSafe + 12,
                child: Center(
                  child: Container(
                    width: panelWidth,
                    height: panelHeight,
                    decoration: BoxDecoration(
                      color: const Color(0xFF12101E),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: profile.primaryColor.withValues(alpha: 0.45),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: profile.primaryColor.withValues(alpha: 0.22),
                          blurRadius: 24,
                          spreadRadius: 1,
                        ),
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.6),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(21),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: const Alignment(0, -0.7),
                            radius: 1.2,
                            colors: [
                              profile.primaryColor.withValues(alpha: 0.12),
                              const Color(0xFF100E1B),
                              const Color(0xFF0B0A13),
                            ],
                            stops: const [0.0, 0.52, 1.0],
                          ),
                        ),
                        child: Column(
                          children: [
                            _buildPanelHeader(
                              profile: profile,
                              mood: mood,
                              isSending: state.isSending,
                              screenHint: screenHint,
                            ),
                            if (panelHeight >= 310)
                              AiCompanionSwitcherRow(
                                activeCharacter: characterId,
                                keyPrefix: 'ai_overlay_companion',
                                padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                                backgroundColor: const Color(0xFF141122),
                                borderColor: Colors.white.withValues(alpha: 0.06),
                                avatarSize: 18,
                                fontSize: 10.5,
                                borderRadius: 10,
                                itemPadding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 5,
                                ),
                                onSelect: (id) => ref
                                    .read(aiAssistantSettingsProvider.notifier)
                                    .setCharacter(id),
                              ),
                            _buildContextChipsRow(prompts, profile),
                            Expanded(
                              child: state.messages.isEmpty
                                  ? _buildQuickEmptyState(
                                      profile: profile,
                                      screenHint: screenHint,
                                    )
                                  : AiCompanionChatMessagesList(
                                      controller: _scrollController,
                                      messages: state.messages,
                                      isSending: state.isSending,
                                      mood: mood,
                                      character: characterId,
                                      padding: const EdgeInsets.fromLTRB(
                                        12,
                                        10,
                                        12,
                                        10,
                                      ),
                                      bubbleMaxWidthBuilder: (msg) =>
                                          panelWidth *
                                          (msg.isUser ? 0.78 : 0.72),
                                      navigationContext: navContext,
                                      onBeforeNavigateAction: (_) =>
                                          widget.onMinimize(),
                                    ),
                            ),
                            AiCompanionChatInputBar(
                              controller: _inputController,
                              isSending: state.isSending,
                              hintText: 'Ask ${profile.shortName} right here...',
                              accentColor: profile.primaryColor,
                              useSafeArea: false,
                              onSend: () => _send(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPanelHeader({
    required AiCharacterProfile profile,
    required AiCompanionAvatarMood mood,
    required bool isSending,
    required String? screenHint,
  }) {
    final subtitle = isSending
        ? profile.thinkingStatus
        : screenHint != null && screenHint.isNotEmpty
            ? 'Helping on $screenHint'
            : profile.sanctuaryRole;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: const Color(0xFF19162B),
        border: Border(
          bottom: BorderSide(
            color: profile.primaryColor.withValues(alpha: 0.25),
          ),
        ),
      ),
      child: Row(
        children: [
          AiCompanionAvatar(
            size: 38,
            mood: mood,
            character: profile.id,
            showPetals: false,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        profile.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: profile.primaryColor.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: profile.primaryColor.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        'LIVE',
                        style: TextStyle(
                          color: profile.softColor,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  '🖤 ${profile.sanctuaryRole}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: profile.softColor.withValues(alpha: 0.9),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle != profile.sanctuaryRole)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isSending
                          ? profile.thinkingColor
                          : Colors.white70,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Open full screen',
            icon: const Icon(
              Icons.open_in_full_rounded,
              color: Colors.white70,
              size: 19,
            ),
            onPressed: widget.onExpandFullScreen,
          ),
          IconButton(
            tooltip: 'Minimize floating avatar',
            icon: const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: Colors.white70,
              size: 24,
            ),
            onPressed: widget.onMinimize,
          ),
        ],
      ),
    );
  }

  Widget _buildContextChipsRow(
    List<({String label, String prompt, IconData icon})> prompts,
    AiCharacterProfile profile,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF151225),
        border: Border(
          bottom: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: prompts
              .map(
                (q) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ActionChip(
                    avatar: Icon(q.icon, size: 15, color: profile.softColor),
                    label: Text(
                      q.label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    backgroundColor: const Color(0xFF211C38),
                    side: BorderSide(
                      color: profile.primaryColor.withValues(alpha: 0.35),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onPressed: () => _send(q.prompt),
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  Widget _buildQuickEmptyState({
    required AiCharacterProfile profile,
    required String? screenHint,
  }) {
    final locationText = screenHint != null && screenHint.isNotEmpty
        ? 'Right here on $screenHint'
        : 'Right here beside you';
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AiCompanionAvatar(
              size: 72,
              mood: AiCompanionAvatarMood.idle,
              character: profile.id,
              showPetals: true,
            ),
            const SizedBox(height: 10),
            Text(
              '$locationText — ask me anything!',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              profile.welcomeQuote,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white60,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
