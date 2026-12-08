import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/widgets/ai_chat_bubble_card.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';

enum SnackBarType {
  info,
  success,
  error,
  warning,
}

/// A modern, beautiful, unified floating SnackBar for Worship Chat.
class AppSnackBar {
  AppSnackBar._();

  /// Create a styled [SnackBar] widget
  static SnackBar create({
    required BuildContext context,
    required String message,
    String? title,
    SnackBarType type = SnackBarType.info,
    Duration duration = const Duration(milliseconds: 3200),
    String? actionLabel,
    VoidCallback? onAction,
    IconData? customIcon,
    EdgeInsetsGeometry? margin,
    ValueListenable<AiLiveTaskState?>? progressListenable,
  }) {
    final colors = _getColorsForType(type);
    final iconData = customIcon ?? _getIconForType(type);
    final messenger = ScaffoldMessenger.maybeOf(context);

    return SnackBar(
      elevation: 0,
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.transparent,
      duration: duration,
      padding: EdgeInsets.zero,
      margin: margin ?? const EdgeInsets.fromLTRB(12, 0, 12, 14),
      content: _SnackBarContent(
        message: message,
        title: title,
        type: type,
        accentColor: colors.accent,
        iconData: iconData,
        actionLabel: actionLabel,
        onAction: onAction,
        progressListenable: progressListenable,
        onDismiss: () {
          messenger?.hideCurrentSnackBar();
        },
      ),
    );
  }

  /// Display a floating snackbar with modern design, merged seamlessly with
  /// the active floating AI companion avatar whenever it is visible on screen.
  static void show(
    BuildContext context, {
    required String message,
    String? title,
    SnackBarType? type,
    Duration duration = const Duration(milliseconds: 3200),
    String? actionLabel,
    VoidCallback? onAction,
    IconData? customIcon,
    ScaffoldMessengerState? messengerOverride,
    EdgeInsetsGeometry? margin,
    ValueListenable<AiLiveTaskState?>? progressListenable,
  }) {
    if (messengerOverride == null && !context.mounted) return;
    final messenger = messengerOverride ?? ScaffoldMessenger.maybeOf(context);
    if (messengerOverride == null && (messenger == null || !messenger.mounted)) {
      // Even without a ScaffoldMessenger, allow routing into the floating AI
      // avatar when visible!
      if (!AiLiveTaskController.instance.floatingOverlayVisibleNotifier.value) {
        return;
      }
    } else if (messenger != null && !messenger.mounted) {
      return;
    }

    final resolvedType = type ?? _inferType(message);

    // Haptic feedback
    if (resolvedType == SnackBarType.error || resolvedType == SnackBarType.warning) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }

    messenger?.hideCurrentSnackBar();

    final aiCtrl = AiLiveTaskController.instance;
    if (messengerOverride == null &&
        aiCtrl.floatingOverlayVisibleNotifier.value &&
        _isAiCompanionEnabled(context)) {
      final colors = _getColorsForType(resolvedType);
      final iconData = customIcon ?? _getIconForType(resolvedType);
      final isAlertType =
          resolvedType == SnackBarType.error ||
          resolvedType == SnackBarType.warning;
      final hasExplicitTitle = title != null && title.trim().isNotEmpty;
      final mood = progressListenable != null
          ? AiCompanionAvatarMood.working
          : isAlertType
              ? AiCompanionAvatarMood.concerned
              : resolvedType == SnackBarType.success
                  ? AiCompanionAvatarMood.excited
                  : AiCompanionAvatarMood.idle;

      aiCtrl.showFloatingToast(
        AiFloatingToastState(
          toastId: aiCtrl.nextToastId(),
          message: message,
          title: title,
          accentColor: colors.accent,
          badgeIcon: iconData,
          mood: mood,
          speakerLineBuilder: (profile) {
            final voice = _aiSnackBarVoices[profile.id]!;
            return hasExplicitTitle
                ? '${voice.emoji} ${profile.shortName} says'
                : '${voice.emoji} ${profile.shortName} says • ${voice.cueFor(resolvedType)}';
          },
          actionLabel: actionLabel,
          onAction: onAction,
          progressListenable: progressListenable,
        ),
        duration: duration,
      );
      return;
    }

    if (messenger == null || !messenger.mounted) return;

    messenger.showSnackBar(
      create(
        context: messenger.context,
        message: message,
        title: title,
        type: resolvedType,
        duration: duration,
        actionLabel: actionLabel,
        onAction: onAction,
        customIcon: customIcon,
        margin: margin,
        progressListenable: progressListenable,
      ),
    );
  }

  static bool _isAiCompanionEnabled(BuildContext context) {
    if (!AiLiveTaskController.instance.isAiAccessAllowed) {
      return false;
    }
    try {
      return ProviderScope.containerOf(context, listen: false)
          .read(aiAssistantSettingsProvider)
          .enabled;
    } catch (_) {
      return aiCompanionEnabledNotifier.value;
    }
  }

  /// Convenience helper for live progression rendered inside the AI chat bubble.
  static void liveProgress(
    BuildContext context, {
    ValueListenable<AiLiveTaskState?>? taskListenable,
    String message = 'Working on it...',
    String? title,
    Duration duration = const Duration(seconds: 12),
    ScaffoldMessengerState? messengerOverride,
    EdgeInsetsGeometry? margin,
  }) {
    show(
      context,
      message: message,
      title: title,
      type: SnackBarType.info,
      duration: duration,
      messengerOverride: messengerOverride,
      margin: margin,
      progressListenable:
          taskListenable ?? AiLiveTaskController.instance.activeTaskNotifier,
    );
  }

  /// Convenience helper for Success
  static void success(
    BuildContext context,
    String message, {
    String? title,
    Duration duration = const Duration(milliseconds: 3000),
    String? actionLabel,
    VoidCallback? onAction,
    IconData? customIcon,
    ScaffoldMessengerState? messengerOverride,
    EdgeInsetsGeometry? margin,
  }) {
    show(
      context,
      message: message,
      title: title,
      type: SnackBarType.success,
      duration: duration,
      actionLabel: actionLabel,
      onAction: onAction,
      customIcon: customIcon,
      messengerOverride: messengerOverride,
      margin: margin,
    );
  }

  /// Convenience helper for Error
  static void error(
    BuildContext context,
    String message, {
    String? title,
    Duration duration = const Duration(milliseconds: 3500),
    String? actionLabel,
    VoidCallback? onAction,
    IconData? customIcon,
    ScaffoldMessengerState? messengerOverride,
    EdgeInsetsGeometry? margin,
  }) {
    show(
      context,
      message: message,
      title: title,
      type: SnackBarType.error,
      duration: duration,
      actionLabel: actionLabel,
      onAction: onAction,
      customIcon: customIcon,
      messengerOverride: messengerOverride,
      margin: margin,
    );
  }

  /// Convenience helper for Info
  static void info(
    BuildContext context,
    String message, {
    String? title,
    Duration duration = const Duration(milliseconds: 3000),
    String? actionLabel,
    VoidCallback? onAction,
    IconData? customIcon,
    ScaffoldMessengerState? messengerOverride,
    EdgeInsetsGeometry? margin,
  }) {
    show(
      context,
      message: message,
      title: title,
      type: SnackBarType.info,
      duration: duration,
      actionLabel: actionLabel,
      onAction: onAction,
      customIcon: customIcon,
      messengerOverride: messengerOverride,
      margin: margin,
    );
  }

  /// Convenience helper for Warning
  static void warning(
    BuildContext context,
    String message, {
    String? title,
    Duration duration = const Duration(milliseconds: 3200),
    String? actionLabel,
    VoidCallback? onAction,
    IconData? customIcon,
    ScaffoldMessengerState? messengerOverride,
    EdgeInsetsGeometry? margin,
  }) {
    show(
      context,
      message: message,
      title: title,
      type: SnackBarType.warning,
      duration: duration,
      actionLabel: actionLabel,
      onAction: onAction,
      customIcon: customIcon,
      messengerOverride: messengerOverride,
      margin: margin,
    );
  }

  static SnackBarType _inferType(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('error') ||
        lower.contains('failed') ||
        lower.contains('could not') ||
        lower.contains('denied') ||
        lower.contains('unable') ||
        lower.contains('cannot') ||
        lower.contains('not found')) {
      return SnackBarType.error;
    }
    if (lower.contains('success') ||
        lower.contains('copied') ||
        lower.contains('saved') ||
        lower.contains('updated') ||
        lower.contains('sent') ||
        lower.contains('connected') ||
        lower.contains('joined') ||
        lower.contains('created') ||
        lower.contains('done')) {
      return SnackBarType.success;
    }
    if (lower.contains('warning') ||
        lower.contains('please') ||
        lower.contains('required') ||
        lower.contains('enter') ||
        lower.contains('select')) {
      return SnackBarType.warning;
    }
    return SnackBarType.info;
  }

  static _SnackBarColors _getColorsForType(SnackBarType type) {
    switch (type) {
      case SnackBarType.success:
        return const _SnackBarColors(
          accent: Color(0xFF00E676),
        );
      case SnackBarType.error:
        return const _SnackBarColors(
          accent: Color(0xFFFF5252),
        );
      case SnackBarType.warning:
        return const _SnackBarColors(
          accent: Color(0xFFFFB300),
        );
      case SnackBarType.info:
        return const _SnackBarColors(
          accent: tabColor,
        );
    }
  }

  static IconData _getIconForType(SnackBarType type) {
    switch (type) {
      case SnackBarType.success:
        return Icons.check_circle_rounded;
      case SnackBarType.error:
        return Icons.error_outline_rounded;
      case SnackBarType.warning:
        return Icons.warning_amber_rounded;
      case SnackBarType.info:
        return Icons.info_outline_rounded;
    }
  }
}

class _SnackBarColors {
  final Color accent;
  const _SnackBarColors({required this.accent});
}

class _AiSnackBarVoice {
  final String emoji;
  final String successCue;
  final String errorCue;
  final String warningCue;
  final String infoCue;

  const _AiSnackBarVoice({
    required this.emoji,
    required this.successCue,
    required this.errorCue,
    required this.warningCue,
    required this.infoCue,
  });

  String cueFor(SnackBarType type) {
    switch (type) {
      case SnackBarType.success:
        return successCue;
      case SnackBarType.error:
        return errorCue;
      case SnackBarType.warning:
        return warningCue;
      case SnackBarType.info:
        return infoCue;
    }
  }
}

const Map<AiCharacterId, _AiSnackBarVoice> _aiSnackBarVoices = {
  AiCharacterId.sakura: _AiSnackBarVoice(
    emoji: '🖤',
    successCue: 'All set!',
    errorCue: 'Oh no, hit a snag!',
    warningCue: 'Quick heads-up!',
    infoCue: 'Here you go!',
  ),
  AiCharacterId.hinata: _AiSnackBarVoice(
    emoji: '🖤',
    successCue: 'All done for you...',
    errorCue: 'I’m sorry, something slipped...',
    warningCue: 'Please take a quick look...',
    infoCue: 'Softly letting you know...',
  ),
  AiCharacterId.nami: _AiSnackBarVoice(
    emoji: '🖤',
    successCue: 'Handled smoothly!',
    errorCue: 'Hold on — ran into trouble!',
    warningCue: 'Heads up on this!',
    infoCue: 'Quick note from me!',
  ),
  AiCharacterId.makima: _AiSnackBarVoice(
    emoji: '🖤',
    successCue: 'Taken care of.',
    errorCue: 'Needs your attention.',
    warningCue: 'A quiet caution.',
    infoCue: 'A quiet note for you.',
  ),
};

class _SnackBarContent extends StatefulWidget {
  final String message;
  final String? title;
  final SnackBarType type;
  final Color accentColor;
  final IconData iconData;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onDismiss;
  final ValueListenable<AiLiveTaskState?>? progressListenable;

  const _SnackBarContent({
    required this.message,
    this.title,
    required this.type,
    required this.accentColor,
    required this.iconData,
    this.actionLabel,
    this.onAction,
    required this.onDismiss,
    this.progressListenable,
  });

  @override
  State<_SnackBarContent> createState() => _SnackBarContentState();
}

class _SnackBarContentState extends State<_SnackBarContent> {
  @override
  void initState() {
    super.initState();
    AiLiveTaskController.instance.pushBottomSnackBarVisibility();
  }

  @override
  void dispose() {
    AiLiveTaskController.instance.popBottomSnackBarVisibility();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AiCompanionStateBuilder(
      builder: (context, aiEnabled, character) => _buildWithProgress(
        aiEnabled: aiEnabled,
        character: character,
      ),
    );
  }

  Widget _buildWithProgress({
    required bool aiEnabled,
    required AiCharacterId character,
  }) {
    if (widget.progressListenable == null) {
      return _buildCard(
        aiEnabled: aiEnabled,
        character: character,
        task: null,
      );
    }
    return ValueListenableBuilder<AiLiveTaskState?>(
      valueListenable: widget.progressListenable!,
      builder: (context, task, _) => _buildCard(
        aiEnabled: aiEnabled,
        character: character,
        task: task,
      ),
    );
  }

  Widget _buildCard({
    required bool aiEnabled,
    required AiCharacterId character,
    required AiLiveTaskState? task,
  }) {
    final profile = aiEnabled ? aiCharacterById(character) : null;
    if (profile == null) {
      return _buildNeutralCard(task: task);
    }

    final voice = _aiSnackBarVoices[profile.id]!;
    final isAlertType =
        widget.type == SnackBarType.error ||
        widget.type == SnackBarType.warning ||
        (task?.isError ?? false);
    final effectiveAccent = task?.isError == true
        ? const Color(0xFFFF5252)
        : task?.isCompleted == true
            ? const Color(0xFF00E676)
            : widget.accentColor;
    final hasExplicitTitle =
        widget.title != null && widget.title!.trim().isNotEmpty;
    final speakerLine = task != null
        ? (task.isError
            ? '${voice.emoji} ${profile.shortName} says • ${voice.errorCue}'
            : task.isCompleted
                ? '${voice.emoji} ${profile.shortName} says • ${voice.successCue}'
                : '${voice.emoji} ${profile.shortName} says • On it!')
        : hasExplicitTitle
            ? '${voice.emoji} ${profile.shortName} says'
            : '${voice.emoji} ${profile.shortName} says • ${voice.cueFor(widget.type)}';
    final badgeIcon = task == null
        ? widget.iconData
        : task.isError
            ? Icons.error_outline_rounded
            : task.isCompleted
                ? Icons.check_circle_rounded
                : switch (task.kind) {
                    AiLiveTaskKind.wish => Icons.favorite_rounded,
                    AiLiveTaskKind.galleryUpload => Icons.cloud_upload_rounded,
                    AiLiveTaskKind.galleryDownload => Icons.downloading_rounded,
                    AiLiveTaskKind.appUpdate => Icons.system_update_rounded,
                    AiLiveTaskKind.duplicateScan => Icons.content_copy_rounded,
                    AiLiveTaskKind.mediaSend => Icons.send_rounded,
                    AiLiveTaskKind.generic => Icons.sync_rounded,
                  };
    final actionTint = isAlertType ? effectiveAccent : profile.softColor;
    final avatarMood = isAlertType
        ? AiCompanionAvatarMood.concerned
        : task != null && !task.isCompleted
            ? (task.kind == AiLiveTaskKind.wish
                ? AiCompanionAvatarMood.wishing
                : AiCompanionAvatarMood.working)
            : (task?.isCompleted == true || widget.type == SnackBarType.success)
                ? AiCompanionAvatarMood.excited
                : AiCompanionAvatarMood.idle;

    return Row(
      key: Key('app_snackbar_ai_card_${profile.id.name}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: AiBubbleProfileAvatar(
            profile: profile,
            accentColor: effectiveAccent,
            badgeIcon: badgeIcon,
            size: 40,
            mood: avatarMood,
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: AiSpeechBubbleCard(
            profile: profile,
            accentColor: actionTint,
            speakerLine: speakerLine,
            message: widget.message,
            title: widget.title,
            actionLabel: widget.actionLabel,
            onAction: widget.onAction,
            onDismiss: widget.onDismiss,
            liveTask: task,
            tailDirection: AiBubbleTailDirection.left,
          ),
        ),
      ],
    );
  }

  Widget _buildNeutralCard({AiLiveTaskState? task}) {
    final hasExplicitTitle =
        widget.title != null && widget.title!.trim().isNotEmpty;
    final displayTitle = task?.title ?? widget.title;
    final displayMessage = task?.message ?? widget.message;

    return Container(
      key: const Key('app_snackbar_neutral_card'),
      decoration: BoxDecoration(
        color: const Color(0xFF1B172B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: widget.accentColor.withValues(alpha: 0.38),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 18,
            spreadRadius: 1,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: widget.accentColor.withValues(alpha: 0.16),
            blurRadius: 14,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.accentColor.withValues(alpha: 0.14),
              border: Border.all(
                color: widget.accentColor.withValues(alpha: 0.3),
                width: 1.0,
              ),
            ),
            child: Icon(
              widget.iconData,
              color: widget.accentColor,
              size: 20,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasExplicitTitle || (displayTitle != null && displayTitle.isNotEmpty)) ...[
                  Text(
                    displayTitle!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.1,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  displayMessage,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.92),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    height: 1.25,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                if (task?.fraction != null) ...[
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: task!.fraction,
                      minHeight: 4,
                      backgroundColor: Colors.white.withValues(alpha: 0.12),
                      valueColor: AlwaysStoppedAnimation<Color>(widget.accentColor),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (widget.actionLabel != null && widget.onAction != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: () {
                widget.onDismiss();
                widget.onAction!();
              },
              style: TextButton.styleFrom(
                foregroundColor: widget.accentColor,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                widget.actionLabel!,
                style: TextStyle(
                  color: widget.accentColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
          const SizedBox(width: 6),
          GestureDetector(
            onTap: widget.onDismiss,
            behavior: HitTestBehavior.opaque,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
              child: const Icon(
                Icons.close_rounded,
                size: 14,
                color: Colors.white54,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
