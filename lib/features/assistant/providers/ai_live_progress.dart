import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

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

/// Global coordinator bridging [BackgroundTaskService] / repositories with both
/// floating near-profile chat bubbles and [AppSnackBar].
class AiLiveTaskController {
  AiLiveTaskController._();

  static final AiLiveTaskController instance = AiLiveTaskController._();

  final ValueNotifier<AiLiveTaskState?> activeTaskNotifier =
      ValueNotifier<AiLiveTaskState?>(null);

  /// Tracks how many bottom [SnackBar] instances are currently mounted so
  /// [AiCompanionFloatingOverlay] can glide upward and avoid overlapping bottom toasts.
  final ValueNotifier<bool> bottomSnackBarVisibleNotifier = ValueNotifier<bool>(
    false,
  );

  int _bottomSnackBarCount = 0;
  String? _pendingTargetLabel;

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
    _bottomSnackBarCount = 0;
    _pendingTargetLabel = null;
    activeTaskNotifier.value = null;
    bottomSnackBarVisibleNotifier.value = false;
  }

  @visibleForTesting
  void resetForTests() => clearAll();

  SchedulerPhase? _safeSchedulerPhase() {
    try {
      return SchedulerBinding.instance.schedulerPhase;
    } catch (_) {
      return null;
    }
  }

  void _setTaskSafe(AiLiveTaskState? next) {
    if (activeTaskNotifier.value == next) return;
    if (_safeSchedulerPhase() == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (activeTaskNotifier.value != next) {
          activeTaskNotifier.value = next;
        }
      });
    } else {
      activeTaskNotifier.value = next;
    }
  }

  void _setSnackVisibleSafe(bool visible) {
    if (_safeSchedulerPhase() == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (bottomSnackBarVisibleNotifier.value != visible) {
          bottomSnackBarVisibleNotifier.value = visible;
        }
      });
    } else {
      bottomSnackBarVisibleNotifier.value = visible;
    }
  }
}
