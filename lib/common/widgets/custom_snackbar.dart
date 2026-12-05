import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';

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
      margin: margin ?? const EdgeInsets.fromLTRB(16, 0, 16, 16),
      content: _SnackBarContent(
        message: message,
        title: title,
        type: type,
        accentColor: colors.accent,
        iconData: iconData,
        actionLabel: actionLabel,
        onAction: onAction,
        onDismiss: () {
          messenger?.hideCurrentSnackBar();
        },
      ),
    );
  }

  /// Display a floating snackbar with modern design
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
  }) {
    if (messengerOverride == null && !context.mounted) return;
    final messenger = messengerOverride ?? ScaffoldMessenger.maybeOf(context);
    if (messenger == null || !messenger.mounted) return;

    final resolvedType = type ?? _inferType(message);

    // Haptic feedback
    if (resolvedType == SnackBarType.error || resolvedType == SnackBarType.warning) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }

    messenger.hideCurrentSnackBar();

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
      ),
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

class _SnackBarContent extends StatelessWidget {
  final String message;
  final String? title;
  final SnackBarType type;
  final Color accentColor;
  final IconData iconData;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onDismiss;

  const _SnackBarContent({
    required this.message,
    this.title,
    required this.type,
    required this.accentColor,
    required this.iconData,
    this.actionLabel,
    this.onAction,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    var hasScope = false;
    try {
      ProviderScope.containerOf(context, listen: false);
      hasScope = true;
    } catch (_) {
      hasScope = false;
    }

    if (hasScope) {
      return Consumer(
        builder: (context, ref, _) {
          final settings = ref.watch(aiAssistantSettingsProvider);
          return _buildCard(
            aiEnabled: settings.enabled,
            character: settings.character,
          );
        },
      );
    }

    return ListenableBuilder(
      listenable: Listenable.merge([
        sakuraAiEnabledNotifier,
        sakuraAiCharacterNotifier,
      ]),
      builder: (context, _) => _buildCard(
        aiEnabled: sakuraAiEnabledNotifier.value,
        character: sakuraAiCharacterNotifier.value,
      ),
    );
  }

  Widget _buildCard({
    required bool aiEnabled,
    required AiCharacterId character,
  }) {
    final profile = aiEnabled ? aiCharacterById(character) : null;
    final voice = profile != null ? _aiSnackBarVoices[profile.id] : null;
    final isAlertType =
        type == SnackBarType.error || type == SnackBarType.warning;
    final borderColor = profile == null
        ? accentColor.withValues(alpha: 0.38)
        : Color.lerp(
            profile.primaryColor,
            accentColor,
            isAlertType ? 0.65 : 0.4,
          )!
            .withValues(alpha: 0.5);
    final surfaceStart = profile == null
        ? const Color(0xFF1B172B)
        : Color.lerp(const Color(0xFF1A162B), profile.primaryColor, 0.14)!;
    final surfaceEnd = profile == null
        ? const Color(0xFF1B172B)
        : Color.lerp(const Color(0xFF161224), accentColor, 0.08)!;
    final hasExplicitTitle = title != null && title!.trim().isNotEmpty;
    final speakerLine = profile != null && voice != null
        ? hasExplicitTitle
            ? '${voice.emoji} ${profile.shortName} says'
            : '${voice.emoji} ${profile.shortName} says • ${voice.cueFor(type)}'
        : null;
    final actionTint =
        profile == null || isAlertType ? accentColor : profile.softColor;

    return Container(
      key: Key(
        profile != null
            ? 'app_snackbar_ai_card_${profile.id.name}'
            : 'app_snackbar_neutral_card',
      ),
      decoration: BoxDecoration(
        color: profile == null ? const Color(0xFF1B172B) : null,
        gradient: profile == null
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [surfaceStart, surfaceEnd],
              ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: borderColor,
          width: profile == null ? 1.1 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 18,
            spreadRadius: 1,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: (profile?.primaryColor ?? accentColor).withValues(alpha: 0.18),
            blurRadius: 14,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          if (profile != null)
            _AiSnackBarAvatar(
              profile: profile,
              accentColor: accentColor,
              fallbackIcon: iconData,
            )
          else
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accentColor.withValues(alpha: 0.14),
                border: Border.all(
                  color: accentColor.withValues(alpha: 0.3),
                  width: 1.0,
                ),
              ),
              child: Icon(
                iconData,
                color: accentColor,
                size: 20,
              ),
            ),
          const SizedBox(width: 11),

          // Dialogue block: speaker attribution, optional title, & exact message
          Expanded(
            child: Container(
              decoration: profile == null
                  ? null
                  : BoxDecoration(
                      border: Border(
                        left: BorderSide(
                          color: profile.primaryColor.withValues(alpha: 0.55),
                          width: 2.2,
                        ),
                      ),
                    ),
              padding:
                  profile == null ? EdgeInsets.zero : const EdgeInsets.only(left: 9),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (speakerLine != null) ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          speakerLine,
                          style: TextStyle(
                            color: profile!.softColor,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.15,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5.5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: profile.primaryColor.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color:
                                  profile.primaryColor.withValues(alpha: 0.36),
                              width: 0.7,
                            ),
                          ),
                          child: Text(
                            profile.sanctuaryRole,
                            style: TextStyle(
                              color: profile.softColor,
                              fontSize: 9.0,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                  ],
                  if (hasExplicitTitle) ...[
                    Text(
                      title!,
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
                    message,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.94),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      height: 1.25,
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),

          // Action button if provided
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: () {
                onDismiss();
                onAction!();
              },
              style: TextButton.styleFrom(
                foregroundColor: actionTint,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                actionLabel!,
                style: TextStyle(
                  color: actionTint,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],

          const SizedBox(width: 6),

          // Subtle close dismiss button
          GestureDetector(
            onTap: onDismiss,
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

class _AiSnackBarAvatar extends StatelessWidget {
  final AiCharacterProfile profile;
  final Color accentColor;
  final IconData fallbackIcon;

  const _AiSnackBarAvatar({
    required this.profile,
    required this.accentColor,
    required this.fallbackIcon,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: Key('app_snackbar_ai_avatar_${profile.id.name}'),
      width: 42,
      height: 42,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: profile.primaryColor.withValues(alpha: 0.9),
                width: 1.6,
              ),
              boxShadow: [
                BoxShadow(
                  color: profile.primaryColor.withValues(alpha: 0.35),
                  blurRadius: 10,
                  spreadRadius: 0.5,
                ),
              ],
            ),
            child: ClipOval(
              child: Image.asset(
                profile.assetPath,
                key: ValueKey('snackbar_${profile.assetPath}'),
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                cacheWidth: 120,
                errorBuilder: (_, _, _) => Container(
                  color: const Color(0xFF281934),
                  alignment: Alignment.center,
                  child: Icon(
                    fallbackIcon,
                    color: accentColor,
                    size: 20,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: 17,
              height: 17,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF151224),
                border: Border.all(
                  color: accentColor,
                  width: 1.2,
                ),
              ),
              child: Icon(
                fallbackIcon,
                color: accentColor,
                size: 10.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
