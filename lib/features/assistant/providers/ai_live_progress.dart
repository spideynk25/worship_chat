import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/models/user_model.dart';

/// Semantic category for live in-app progression bubbles.
enum AiLiveTaskKind {
  galleryUpload,
  galleryDownload,
  appUpdate,
  duplicateScan,
  wish,
  mediaSend,
  generic,
}

/// Snapshot of a background task rendered inside the AI chat bubble.
class AiLiveTaskState {
  final int taskId;
  final AiLiveTaskKind kind;
  final String title;
  final String message;
  final int? progress;
  final int? maxProgress;
  final String? currentItemLabel;
  final String? targetLabel;
  final File? previewFile;
  final String? previewUrl;
  final int? bytesSent;
  final int? totalBytes;
  final bool isCompleted;
  final bool isError;

  const AiLiveTaskState({
    required this.taskId,
    required this.kind,
    required this.title,
    required this.message,
    this.progress,
    this.maxProgress,
    this.currentItemLabel,
    this.targetLabel,
    this.previewFile,
    this.previewUrl,
    this.bytesSent,
    this.totalBytes,
    this.isCompleted = false,
    this.isError = false,
  });

  double? get fraction {
    if (progress != null && maxProgress != null && maxProgress! > 0) {
      return (progress! / maxProgress!).clamp(0.0, 1.0);
    }
    if (bytesSent != null && totalBytes != null && totalBytes! > 0) {
      return (bytesSent! / totalBytes!).clamp(0.0, 1.0);
    }
    return isCompleted ? 1.0 : null;
  }

  int? get percent {
    final f = fraction;
    if (f == null) return null;
    return (f * 100).round().clamp(0, 100);
  }

  String? get formattedBytes {
    final total = totalBytes;
    if (total == null || total <= 0) return null;
    final sent = (bytesSent ?? 0).clamp(0, total);
    if (total >= 1024 * 1024) {
      final sentMb = (sent / (1024 * 1024)).toStringAsFixed(1);
      final totalMb = (total / (1024 * 1024)).toStringAsFixed(1);
      return '$sentMb / $totalMb MB';
    }
    final sentKb = (sent / 1024).round();
    final totalKb = (total / 1024).round().clamp(1, 999999);
    return '$sentKb / $totalKb KB';
  }

  AiLiveTaskState copyWith({
    AiLiveTaskKind? kind,
    String? title,
    String? message,
    int? progress,
    int? maxProgress,
    bool clearProgress = false,
    String? currentItemLabel,
    String? targetLabel,
    File? previewFile,
    bool clearPreviewFile = false,
    String? previewUrl,
    bool clearPreviewUrl = false,
    int? bytesSent,
    int? totalBytes,
    bool clearBytes = false,
    bool? isCompleted,
    bool? isError,
  }) {
    return AiLiveTaskState(
      taskId: taskId,
      kind: kind ?? this.kind,
      title: title ?? this.title,
      message: message ?? this.message,
      progress: clearProgress ? null : (progress ?? this.progress),
      maxProgress: clearProgress ? null : (maxProgress ?? this.maxProgress),
      currentItemLabel: currentItemLabel ?? this.currentItemLabel,
      targetLabel: targetLabel ?? this.targetLabel,
      previewFile: clearPreviewFile ? null : (previewFile ?? this.previewFile),
      previewUrl: clearPreviewUrl ? null : (previewUrl ?? this.previewUrl),
      bytesSent: clearBytes ? null : (bytesSent ?? this.bytesSent),
      totalBytes: clearBytes ? null : (totalBytes ?? this.totalBytes),
      isCompleted: isCompleted ?? this.isCompleted,
      isError: isError ?? this.isError,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AiLiveTaskState &&
          taskId == other.taskId &&
          kind == other.kind &&
          title == other.title &&
          message == other.message &&
          progress == other.progress &&
          maxProgress == other.maxProgress &&
          currentItemLabel == other.currentItemLabel &&
          targetLabel == other.targetLabel &&
          previewFile?.path == other.previewFile?.path &&
          previewUrl == other.previewUrl &&
          bytesSent == other.bytesSent &&
          totalBytes == other.totalBytes &&
          isCompleted == other.isCompleted &&
          isError == other.isError;

  @override
  int get hashCode => Object.hash(
        taskId,
        kind,
        title,
        message,
        progress,
        maxProgress,
        currentItemLabel,
        targetLabel,
        previewFile?.path,
        previewUrl,
        bytesSent,
        totalBytes,
        isCompleted,
        isError,
      );
}

/// Payload for merging [AppSnackBar] toasts directly onto the single floating
/// AI companion avatar when visible on screen.
@immutable
class AiFloatingToastState {
  final int toastId;
  final String message;
  final String? title;
  final Color accentColor;
  final IconData badgeIcon;
  final AiCompanionAvatarMood mood;
  final String Function(AiCharacterProfile profile) speakerLineBuilder;
  final String? actionLabel;
  final VoidCallback? onAction;
  final ValueListenable<AiLiveTaskState?>? progressListenable;

  const AiFloatingToastState({
    required this.toastId,
    required this.message,
    this.title,
    required this.accentColor,
    required this.badgeIcon,
    required this.mood,
    required this.speakerLineBuilder,
    this.actionLabel,
    this.onAction,
    this.progressListenable,
  });
}

/// Anchor coordinates and mood metadata emitted by an active [AiCompanionDialogFrame]
/// so the single floating AI companion avatar docks cleanly onto the dialog's
/// speech-bubble notch instead of spawning a second avatar image.
@immutable
class AiDialogAnchorState {
  final int dialogId;
  final Rect cardGlobalRect;
  final AiCompanionAvatarMood mood;
  final Color? accentColor;
  final IconData badgeIcon;

  const AiDialogAnchorState({
    required this.dialogId,
    required this.cardGlobalRect,
    required this.mood,
    this.accentColor,
    required this.badgeIcon,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AiDialogAnchorState &&
          other.dialogId == dialogId &&
          other.cardGlobalRect == cardGlobalRect &&
          other.mood == mood &&
          other.accentColor == accentColor &&
          other.badgeIcon == badgeIcon;

  @override
  int get hashCode =>
      Object.hash(dialogId, cardGlobalRect, mood, accentColor, badgeIcon);
}

/// Infers a [AiLiveTaskKind] cleanly from any task title when callers don't
/// pass an explicit kind.
AiLiveTaskKind inferAiLiveTaskKind(String title, {AiLiveTaskKind? explicit}) {
  if (explicit != null) return explicit;
  final lower = title.toLowerCase();
  if (lower.contains('wish')) return AiLiveTaskKind.wish;
  if (lower.contains('update') || lower.contains('apk')) {
    return AiLiveTaskKind.appUpdate;
  }
  if (lower.contains('duplicate')) return AiLiveTaskKind.duplicateScan;
  if (lower.contains('upload') && lower.contains('gallery')) {
    return AiLiveTaskKind.galleryUpload;
  }
  if (lower.contains('zip') ||
      lower.contains('download') ||
      lower.contains('saving')) {
    return AiLiveTaskKind.galleryDownload;
  }
  if (lower.contains('sending') || lower.contains('upload')) {
    return AiLiveTaskKind.mediaSend;
  }
  return AiLiveTaskKind.generic;
}

/// Canonical avatar expression resolver: uses [AiCompanionAvatarMood.thinking]
/// while asking the AI anything (unless active media work is executing) and
/// [AiCompanionAvatarMood.working] (or [AiCompanionAvatarMood.wishing] for
/// active wish deliveries) while making any task progression.
AiCompanionAvatarMood resolveAiCompanionMood({
  required bool isSending,
  String? sendingStatus,
  AiLiveTaskState? activeTask,
  bool isExcited = false,
}) {
  if (activeTask != null && activeTask.isError) {
    return AiCompanionAvatarMood.concerned;
  }
  if (activeTask != null && !activeTask.isCompleted) {
    return activeTask.kind == AiLiveTaskKind.wish
        ? AiCompanionAvatarMood.wishing
        : AiCompanionAvatarMood.working;
  }
  if (isSending) {
    return isAiWorkingStatus(sendingStatus)
        ? AiCompanionAvatarMood.working
        : AiCompanionAvatarMood.thinking;
  }
  if (activeTask?.isCompleted == true || isExcited) {
    return AiCompanionAvatarMood.excited;
  }
  return AiCompanionAvatarMood.idle;
}

/// Global coordinator bridging [BackgroundTaskService] / repositories with both
/// floating near-profile chat bubbles and [AppSnackBar].
class AiLiveTaskController {
  AiLiveTaskController._();

  static final AiLiveTaskController instance = AiLiveTaskController._();

  final ValueNotifier<AiLiveTaskState?> activeTaskNotifier =
      ValueNotifier<AiLiveTaskState?>(null);

  /// Active toast/snackbar routed directly into [AiCompanionFloatingOverlay].
  final ValueNotifier<AiFloatingToastState?> activeToastNotifier =
      ValueNotifier<AiFloatingToastState?>(null);

  /// Active dialog bubble card tracked so [AiCompanionFloatingOverlay] docks
  /// onto the dialog's notch instead of rendering a separate dialog avatar.
  final ValueNotifier<AiDialogAnchorState?> activeDialogAnchorNotifier =
      ValueNotifier<AiDialogAnchorState?>(null);

  /// Tracks whether the single floating AI companion avatar overlay is mounted & visible.
  final ValueNotifier<bool> floatingOverlayVisibleNotifier = ValueNotifier<bool>(
    false,
  );

  /// Tracks how many bottom [SnackBar] instances are currently mounted so
  /// [AiCompanionFloatingOverlay] can glide upward and avoid overlapping bottom toasts.
  final ValueNotifier<bool> bottomSnackBarVisibleNotifier = ValueNotifier<bool>(
    false,
  );

  /// Tracks whether the user has completed authentication and is allowed to access AI.
  final ValueNotifier<bool> authenticatedNotifier = ValueNotifier<bool>(true);

  /// Tracks whether any unauthenticated auth/landing screen is currently mounted.
  final ValueNotifier<bool> authScreenOpenNotifier = ValueNotifier<bool>(false);

  int _authScreenDepth = 0;
  int _bottomSnackBarCount = 0;
  String? _pendingTargetLabel;
  Timer? _toastAutoHideTimer;
  int _nextToastId = 1;
  int _nextDialogId = 1;

  int nextToastId() => _nextToastId++;
  int nextDialogId() => _nextDialogId++;

  void setFloatingOverlayVisible(bool visible) {
    if (floatingOverlayVisibleNotifier.value == visible) return;
    _runSafe(() {
      if (floatingOverlayVisibleNotifier.value != visible) {
        floatingOverlayVisibleNotifier.value = visible;
        if (!visible) {
          _toastAutoHideTimer?.cancel();
          _toastAutoHideTimer = null;
          activeToastNotifier.value = null;
          activeDialogAnchorNotifier.value = null;
        }
      }
    });
  }

  void showFloatingToast(
    AiFloatingToastState toast, {
    Duration duration = const Duration(milliseconds: 3200),
  }) {
    _toastAutoHideTimer?.cancel();
    _runSafe(() {
      activeToastNotifier.value = toast;
    });
    _toastAutoHideTimer = Timer(duration, () {
      if (activeToastNotifier.value?.toastId == toast.toastId) {
        activeToastNotifier.value = null;
      }
    });
  }

  void dismissFloatingToast([int? toastId]) {
    if (toastId != null && activeToastNotifier.value?.toastId != toastId) {
      return;
    }
    _toastAutoHideTimer?.cancel();
    _toastAutoHideTimer = null;
    if (activeToastNotifier.value == null) return;
    _runSafe(() {
      if (toastId == null || activeToastNotifier.value?.toastId == toastId) {
        activeToastNotifier.value = null;
      }
    });
  }

  void setDialogAnchor(AiDialogAnchorState anchor) {
    if (activeDialogAnchorNotifier.value == anchor) return;
    _runSafe(() {
      if (activeDialogAnchorNotifier.value != anchor) {
        activeDialogAnchorNotifier.value = anchor;
      }
    });
  }

  void clearDialogAnchor(int dialogId) {
    if (activeDialogAnchorNotifier.value?.dialogId != dialogId) return;
    _runSafe(() {
      if (activeDialogAnchorNotifier.value?.dialogId == dialogId) {
        activeDialogAnchorNotifier.value = null;
      }
    });
  }

  /// Optionally attaches a target label (e.g. gallery group name) to the next
  /// task started without altering repository/controller signatures.
  void setNextTaskTarget(String? targetLabel) {
    final trimmed = targetLabel?.trim();
    _pendingTargetLabel = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  String? consumePendingTargetLabel() {
    final val = _pendingTargetLabel;
    _pendingTargetLabel = null;
    return val;
  }

  void startOrUpdate(AiLiveTaskState next) {
    _setTaskSafe(next);
  }

  void updateMeta({
    required int taskId,
    AiLiveTaskKind? kind,
    String? title,
    String? message,
    int? progress,
    int? maxProgress,
    String? currentItemLabel,
    String? targetLabel,
    File? previewFile,
    String? previewUrl,
    int? bytesSent,
    int? totalBytes,
  }) {
    final current = activeTaskNotifier.value;
    if (current == null || current.taskId != taskId) {
      startOrUpdate(
        AiLiveTaskState(
          taskId: taskId,
          kind: kind ?? AiLiveTaskKind.generic,
          title: title ?? 'Working...',
          message: message ?? '',
          progress: progress,
          maxProgress: maxProgress,
          currentItemLabel: currentItemLabel,
          targetLabel: targetLabel,
          previewFile: previewFile,
          previewUrl: previewUrl,
          bytesSent: bytesSent,
          totalBytes: totalBytes,
        ),
      );
      return;
    }

    startOrUpdate(
      current.copyWith(
        kind: kind,
        title: title,
        message: message,
        progress: progress,
        maxProgress: maxProgress,
        currentItemLabel: currentItemLabel,
        targetLabel: targetLabel,
        previewFile: previewFile,
        previewUrl: previewUrl,
        bytesSent: bytesSent,
        totalBytes: totalBytes,
      ),
    );
  }

  void complete(
    int taskId, {
    required String title,
    required String message,
    bool success = true,
  }) {
    final current = activeTaskNotifier.value;
    if (current != null && current.taskId == taskId) {
      _setTaskSafe(
        current.copyWith(
          title: title,
          message: message,
          progress: success ? (current.maxProgress ?? 100) : current.progress,
          maxProgress: current.maxProgress ?? (success ? 100 : null),
          isCompleted: true,
          isError: !success,
        ),
      );
    } else {
      _setTaskSafe(
        AiLiveTaskState(
          taskId: taskId,
          kind: inferAiLiveTaskKind(title),
          title: title,
          message: message,
          progress: success ? 100 : null,
          maxProgress: success ? 100 : null,
          isCompleted: true,
          isError: !success,
        ),
      );
    }
  }

  void dismiss([int? taskId]) {
    if (taskId != null && activeTaskNotifier.value?.taskId != taskId) {
      return;
    }
    _setTaskSafe(null);
  }

  void pushBottomSnackBarVisibility() {
    _bottomSnackBarCount += 1;
    if (_bottomSnackBarCount > 0 && !bottomSnackBarVisibleNotifier.value) {
      _setSnackVisibleSafe(true);
    }
  }

  void popBottomSnackBarVisibility() {
    if (_bottomSnackBarCount > 0) {
      _bottomSnackBarCount -= 1;
    }
    if (_bottomSnackBarCount == 0 && bottomSnackBarVisibleNotifier.value) {
      _setSnackVisibleSafe(false);
    }
  }

  void clearAll() {
    _toastAutoHideTimer?.cancel();
    _toastAutoHideTimer = null;
    _bottomSnackBarCount = 0;
    _pendingTargetLabel = null;
    activeTaskNotifier.value = null;
    activeToastNotifier.value = null;
    activeDialogAnchorNotifier.value = null;
    bottomSnackBarVisibleNotifier.value = false;
  }

  void setAuthenticated(bool value) {
    if (authenticatedNotifier.value == value) return;
    _runSafe(() {
      if (authenticatedNotifier.value != value) {
        authenticatedNotifier.value = value;
      }
      if (!value) {
        clearAll();
        floatingOverlayVisibleNotifier.value = false;
      }
    });
  }

  void enterAuthScreen() {
    _authScreenDepth += 1;
    _runSafe(() {
      if (_authScreenDepth > 0 && !authScreenOpenNotifier.value) {
        authScreenOpenNotifier.value = true;
      }
    });
  }

  void exitAuthScreen() {
    if (_authScreenDepth > 0) {
      _authScreenDepth -= 1;
    }
    _runSafe(() {
      final shouldBeOpen = _authScreenDepth > 0;
      if (authScreenOpenNotifier.value != shouldBeOpen) {
        authScreenOpenNotifier.value = shouldBeOpen;
      }
    });
  }

  /// Returns `true` only when no auth screen is active and authentication has succeeded.
  bool get isAiAccessAllowed {
    if (!authenticatedNotifier.value || authScreenOpenNotifier.value) {
      return false;
    }
    if (Firebase.apps.isNotEmpty) {
      try {
        final user = FirebaseAuth.instance.currentUser;
        if (user != null) {
          return user.emailVerified;
        }
        if (Hive.isBoxOpen('userBox')) {
          return Hive.box<UserModel>('userBox').get('currentUser') != null;
        }
        return false;
      } catch (_) {
        return false;
      }
    }
    return true;
  }

  @visibleForTesting
  void resetForTests() {
    clearAll();
    floatingOverlayVisibleNotifier.value = false;
    _authScreenDepth = 0;
    authScreenOpenNotifier.value = false;
    authenticatedNotifier.value = true;
  }

  SchedulerPhase? _safeSchedulerPhase() {
    try {
      return SchedulerBinding.instance.schedulerPhase;
    } catch (_) {
      return null;
    }
  }

  void _runSafe(VoidCallback fn) {
    final phase = _safeSchedulerPhase();
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => fn());
    } else {
      fn();
    }
  }

  void _setTaskSafe(AiLiveTaskState? next) {
    if (activeTaskNotifier.value == next) return;
    _runSafe(() {
      if (activeTaskNotifier.value != next) {
        activeTaskNotifier.value = next;
      }
    });
  }

  void _setSnackVisibleSafe(bool visible) {
    _runSafe(() {
      if (bottomSnackBarVisibleNotifier.value != visible) {
        bottomSnackBarVisibleNotifier.value = visible;
      }
    });
  }
}

/// Locks AI Companion access and floating overlay whenever any authentication
/// or landing screen is active in the widget tree.
mixin AiAuthLockMixin<T extends StatefulWidget> on State<T> {
  @override
  void initState() {
    super.initState();
    AiLiveTaskController.instance.setAuthenticated(false);
    AiLiveTaskController.instance.enterAuthScreen();
  }

  @override
  void dispose() {
    AiLiveTaskController.instance.exitAuthScreen();
    super.dispose();
  }
}
