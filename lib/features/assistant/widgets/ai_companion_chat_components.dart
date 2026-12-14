import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';
import 'package:worship_chat/features/assistant/services/ai_reply_formatter.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_avatar.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_media_widgets.dart';
import 'package:worship_chat/features/assistant/widgets/ai_formatted_reply_text.dart';

/// Returns context-aware 1-tap prompts tailored to the active screen and character.
List<({String label, String prompt, IconData icon})> aiCompanionPromptsForScreen(
  String? screenHint, {
  AiCharacterId character = AiCharacterId.sakura,
}) {
  final profile = aiCharacterById(character);
  final name = profile.shortName;
  final lower = (screenHint ?? '').toLowerCase();
  if (lower.contains('chat')) {
    return [
      (
        label: 'Sweet reply idea',
        prompt:
            '$name, give me 3 warm, devotional, and sweet reply ideas I can use in this chat right now.',
        icon: Icons.chat_bubble_outline_rounded,
      ),
      (
        label: 'Craft a royal wish',
        prompt:
            '$name, write a poetic, heartfelt royal wish I can copy and send in this chat.',
        icon: Icons.auto_awesome_rounded,
      ),
      (
        label: 'Daily briefing',
        prompt:
            '$name, give me a quick summary of upcoming birthdays, events, and my current tasks.',
        icon: Icons.today_rounded,
      ),
      (
        label: 'Add a task',
        prompt: '$name, create a task from what we just talked about.',
        icon: Icons.add_task_rounded,
      ),
    ];
  }
  if (lower.contains('gallery') || lower.contains('photo')) {
    return [
      (
        label: 'Organize gallery',
        prompt:
            '$name, create a shared task to organize new gallery photos this weekend.',
        icon: Icons.photo_library_outlined,
      ),
      (
        label: 'Royal caption',
        prompt:
            '$name, write 3 poetic royal captions for my Queendom gallery memories.',
        icon: Icons.auto_awesome_rounded,
      ),
      (
        label: 'Daily briefing',
        prompt:
            '$name, give me a quick summary of upcoming birthdays, events, and my current tasks.',
        icon: Icons.today_rounded,
      ),
      (
        label: profile.chatPromptTitle,
        prompt: profile.chatPromptText,
        icon: Icons.favorite_border_rounded,
      ),
    ];
  }

  return [
    (
      label: 'Daily briefing',
      prompt:
          '$name, give me a quick summary of upcoming birthdays, events, and my current tasks.',
      icon: Icons.today_rounded,
    ),
    (
      label: 'Craft a royal wish',
      prompt:
          '$name, write a poetic, heartfelt royal birthday wish for one of my Queendom mistresses.',
      icon: Icons.auto_awesome_rounded,
    ),
    (
      label: 'Add a task',
      prompt:
          '$name, create a shared task to organize new gallery photos this weekend.',
      icon: Icons.add_task_rounded,
    ),
    (
      label: profile.chatPromptTitle,
      prompt: profile.chatPromptText,
      icon: Icons.favorite_border_rounded,
    ),
  ];
}

IconData aiCompanionActionIcon(AiActionType type) {
  switch (type) {
    case AiActionType.createTodo:
      return Icons.add_task_rounded;
    case AiActionType.createEvent:
      return Icons.event_available_rounded;
    case AiActionType.openScreen:
      return Icons.open_in_new_rounded;
    case AiActionType.copyWish:
      return Icons.auto_awesome_rounded;
  }
}

/// Scrolls a `reverse: true` AI chat [ScrollController] back to the most recent
/// message anchored at the bottom (`0.0`).
void scrollAiChatToBottom(
  ScrollController controller, {
  required bool Function() isMounted,
  Duration duration = const Duration(milliseconds: 240),
}) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!isMounted() || !controller.hasClients) return;
    final position = controller.position;
    if (position.pixels <= 1.0) return;
    controller.animateTo(
      0.0,
      duration: duration,
      curve: Curves.easeOutCubic,
    );
  });
}

/// Bottom-anchored (`reverse: true`) chronological message list so opening or
/// returning to AI chat always starts from the most recent messages at bottom.
class AiCompanionChatMessagesList extends StatelessWidget {
  final ScrollController controller;
  final List<AiChatMessage> messages;
  final bool isSending;
  final String? typingStatusText;
  final AiCompanionAvatarMood mood;
  final AiCharacterId character;
  final EdgeInsetsGeometry padding;
  final double Function(AiChatMessage message) bubbleMaxWidthBuilder;
  final BuildContext? navigationContext;
  final ValueChanged<AiProposedAction>? onBeforeNavigateAction;

  const AiCompanionChatMessagesList({
    super.key,
    required this.controller,
    required this.messages,
    required this.isSending,
    this.typingStatusText,
    required this.mood,
    required this.character,
    required this.padding,
    required this.bubbleMaxWidthBuilder,
    this.navigationContext,
    this.onBeforeNavigateAction,
  });

  @override
  Widget build(BuildContext context) {
    final totalCount = messages.length + (isSending ? 1 : 0);
    return ListView.builder(
      controller: controller,
      reverse: true,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: padding,
      itemCount: totalCount,
      itemBuilder: (context, index) {
        if (isSending && index == 0) {
          return AiCompanionTypingBubble(
            mood: mood,
            character: character,
            statusText: typingStatusText,
          );
        }
        final offsetFromLatest = isSending ? index - 1 : index;
        final chronologicalIndex = messages.length - 1 - offsetFromLatest;
        final msg = messages[chronologicalIndex];
        return AiCompanionMessageBubble(
          key: ValueKey('ai_msg_${msg.id}_$chronologicalIndex'),
          message: msg,
          character: character,
          bubbleMaxWidth: bubbleMaxWidthBuilder(msg),
          navigationContext: navigationContext,
          onBeforeNavigateAction: onBeforeNavigateAction,
        );
      },
    );
  }
}

class AiCompanionMessageBubble extends ConsumerWidget {
  final AiChatMessage message;
  final double bubbleMaxWidth;
  final AiCharacterId character;
  final BuildContext? navigationContext;
  final ValueChanged<AiProposedAction>? onBeforeNavigateAction;

  const AiCompanionMessageBubble({
    super.key,
    required this.message,
    required this.bubbleMaxWidth,
    this.character = AiCharacterId.sakura,
    this.navigationContext,
    this.onBeforeNavigateAction,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = aiCharacterById(character);
    final isUser = message.isUser;

    final userGradient = LinearGradient(
      colors: [
        Color.lerp(messageColor, profile.primaryColor, 0.30) ?? messageColor,
        const Color(0xFF471235),
      ],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );

    final assistantGradient = message.isError
        ? const LinearGradient(
            colors: [Color(0xFF391924), Color(0xFF28121B)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          )
        : LinearGradient(
            colors: [
              Color.lerp(const Color(0xFF1D1A30), profile.primaryColor, 0.08)!,
              const Color(0xFF141222),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          );

    final borderColor = isUser
        ? Color.lerp(tabColor, profile.primaryColor, 0.45)!
            .withValues(alpha: 0.45)
        : message.isError
            ? const Color(0xFFFF5252).withValues(alpha: 0.50)
            : profile.primaryColor.withValues(alpha: 0.28);

    final visibleContent = isUser || message.isError
        ? message.content.trim()
        : AiReplyFormatter.cleanReply(message.content);
    final hasVisibleText = visibleContent.isNotEmpty;

    final bubbleCard = Container(
      constraints: BoxConstraints(maxWidth: bubbleMaxWidth),
      child: Column(
        crossAxisAlignment:
            isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
            decoration: BoxDecoration(
              gradient: isUser ? userGradient : assistantGradient,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(isUser ? 20 : 6),
                topRight: const Radius.circular(20),
                bottomLeft: const Radius.circular(20),
                bottomRight: Radius.circular(isUser ? 6 : 20),
              ),
              border: Border.all(color: borderColor, width: 1.0),
              boxShadow: [
                BoxShadow(
                  color: (isUser ? profile.primaryColor : Colors.black)
                      .withValues(alpha: isUser ? 0.14 : 0.28),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isUser) ...[
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: message.isError
                              ? const Color(0xFFFF5252)
                              : profile.primaryColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          profile.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: profile.softColor,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (hasVisibleText)
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              final copyText = message.isError
                                  ? message.content
                                  : AiReplyFormatter.toPlainCopyText(
                                      message.content,
                                    );
                              Clipboard.setData(
                                ClipboardData(text: copyText),
                              );
                              showSnackBar(
                                context: navigationContext ?? context,
                                content: 'Copied response',
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.content_copy_rounded,
                                    size: 11.5,
                                    color: Colors.white60,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Copy',
                                    style: TextStyle(
                                      color: Colors.white60,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 7),
                ],
                if (hasVisibleText)
                  isUser
                      ? SelectableText(
                          message.content,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.95),
                            fontSize: 14.2,
                            height: 1.48,
                          ),
                        )
                      : AiFormattedReplyText(
                          text: visibleContent,
                          profile: profile,
                          isError: message.isError,
                          cleanEmotes: false,
                        ),
                if (message.attachments.isNotEmpty) ...[
                  if (hasVisibleText) const SizedBox(height: 10),
                  AiCompanionMediaGrid(
                    attachments: message.attachments,
                    profile: profile,
                    navigationContext: navigationContext,
                    onBeforeNavigate: onBeforeNavigateAction == null
                        ? null
                        : () => onBeforeNavigateAction!(
                              const AiProposedAction(
                                id: 'media_nav',
                                type: AiActionType.openScreen,
                                label: 'Media',
                                params: {},
                              ),
                            ),
                  ),
                ],
              ],
            ),
          ),
          if (message.proposedActions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                children: message.proposedActions
                    .map(
                      (act) => AiCompanionActionCard(
                        messageId: message.id,
                        action: act,
                        character: character,
                        navigationContext: navigationContext,
                        onBeforeNavigateAction: onBeforeNavigateAction,
                      ),
                    )
                    .toList(),
              ),
            ),
        ],
      ),
    );

    if (isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: bubbleCard,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2, right: 8),
            child: AiCompanionMiniAvatar(size: 30, character: character),
          ),
          Flexible(child: bubbleCard),
        ],
      ),
    );
  }
}

class AiCompanionActionCard extends ConsumerWidget {
  final String messageId;
  final AiProposedAction action;
  final AiCharacterId character;
  final BuildContext? navigationContext;
  final ValueChanged<AiProposedAction>? onBeforeNavigateAction;

  const AiCompanionActionCard({
    super.key,
    required this.messageId,
    required this.action,
    this.character = AiCharacterId.sakura,
    this.navigationContext,
    this.onBeforeNavigateAction,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = aiCharacterById(character);
    final isDone = action.status == AiActionStatus.completed;
    final isDismissed = action.status == AiActionStatus.dismissed;
    final actionContext = navigationContext ?? context;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color.lerp(
              const Color(0xFF201B36),
              isDone ? const Color(0xFF00E676) : profile.primaryColor,
              0.08,
            )!,
            const Color(0xFF171427),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDone
              ? const Color(0xFF00E676).withValues(alpha: 0.45)
              : profile.primaryColor.withValues(alpha: 0.36),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: (isDone
                          ? const Color(0xFF00E676)
                          : profile.primaryColor)
                      .withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  aiCompanionActionIcon(action.type),
                  size: 16,
                  color: isDone ? const Color(0xFF69F0AE) : profile.softColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  action.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isDismissed ? Colors.white38 : Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    decoration: isDismissed ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              if (action.status != AiActionStatus.pending)
                Container(
                  margin: const EdgeInsets.only(left: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: (isDone ? const Color(0xFF00E676) : Colors.white)
                        .withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    isDone ? 'Done ✓' : 'Dismissed',
                    style: TextStyle(
                      color: isDone ? const Color(0xFF69F0AE) : Colors.white38,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          if (action.status == AiActionStatus.pending) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => ref
                      .read(aiAssistantProvider.notifier)
                      .dismissAction(messageId: messageId, actionId: action.id),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  child: const Text(
                    'Dismiss',
                    style: TextStyle(color: Colors.white54, fontSize: 11.5),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () async {
                    try {
                      if (action.type == AiActionType.openScreen) {
                        onBeforeNavigateAction?.call(action);
                      }
                      final feedback = await ref
                          .read(aiAssistantProvider.notifier)
                          .executeProposedAction(
                            context: actionContext,
                            messageId: messageId,
                            action: action,
                          );
                      if (feedback != null && actionContext.mounted) {
                        showSnackBar(
                          context: actionContext,
                          content: feedback,
                        );
                      }
                    } catch (e) {
                      if (actionContext.mounted) {
                        showSnackBar(
                          context: actionContext,
                          content: 'Action failed: $e',
                        );
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: profile.primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size(76, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  child: const Text(
                    'Confirm',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Modern animated AI pulse-wave indicator replacing generic circular spinners.
class AiCompanionTypingBubble extends StatefulWidget {
  final AiCompanionAvatarMood mood;
  final AiCharacterId character;
  final String? statusText;

  const AiCompanionTypingBubble({
    super.key,
    this.mood = AiCompanionAvatarMood.thinking,
    this.character = AiCharacterId.sakura,
    this.statusText,
  });

  @override
  State<AiCompanionTypingBubble> createState() => _AiCompanionTypingBubbleState();
}

class _AiCompanionTypingBubbleState extends State<AiCompanionTypingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = aiCharacterById(widget.character);

    return Padding(
      key: const Key('ai_typing_wave_indicator'),
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AiCompanionAvatar(
            size: 32,
            mood: widget.mood,
            character: widget.character,
            showPetals: false,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final t = _controller.value;
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color.lerp(
                          const Color(0xFF1D1A31),
                          profile.thinkingColor,
                          0.09,
                        )!,
                        const Color(0xFF151324),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(6),
                      topRight: Radius.circular(20),
                      bottomLeft: Radius.circular(20),
                      bottomRight: Radius.circular(20),
                    ),
                    border: Border.all(
                      color: profile.thinkingColor.withValues(alpha: 0.42),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: profile.thinkingColor.withValues(alpha: 0.16),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _TypingWaveOrbs(
                        progress: t,
                        primaryColor: profile.primaryColor,
                        softColor: profile.softColor,
                        thinkingColor: profile.thinkingColor,
                      ),
                      const SizedBox(width: 11),
                      Flexible(
                        child: ShaderMask(
                          blendMode: BlendMode.srcIn,
                          shaderCallback: (bounds) {
                            final slide = (t * 2.0) - 0.5;
                            return LinearGradient(
                              begin: Alignment(slide - 0.5, 0),
                              end: Alignment(slide + 0.5, 0),
                              colors: [
                                profile.softColor.withValues(alpha: 0.70),
                                Colors.white,
                                profile.thinkingColor,
                              ],
                            ).createShader(bounds);
                          },
                          child: Text(
                            (widget.statusText?.trim().isNotEmpty ?? false)
                                ? widget.statusText!.trim()
                                : profile.thinkingStatus,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.15,
                            ),
                          ),
                        ),
                      ),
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

class _TypingWaveOrbs extends StatelessWidget {
  final double progress;
  final Color primaryColor;
  final Color softColor;
  final Color thinkingColor;

  const _TypingWaveOrbs({
    required this.progress,
    required this.primaryColor,
    required this.softColor,
    required this.thinkingColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = [primaryColor, softColor, thinkingColor];
    return SizedBox(
      height: 16,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: List.generate(3, (index) {
          final phase = (progress * math.pi * 2) - (index * 0.85);
          final wave = math.sin(phase);
          final dy = -wave * 3.4;
          final scale = 0.82 + (wave + 1.0) * 0.22;
          final glowAlpha = (0.35 + (wave + 1.0) * 0.28).clamp(0.25, 0.88);
          final orbColor = colors[index];

          return Padding(
            padding: EdgeInsets.only(right: index == 2 ? 0 : 5),
            child: Transform.translate(
              offset: Offset(0, dy),
              child: Transform.scale(
                scale: scale,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: orbColor,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: orbColor.withValues(alpha: glowAlpha),
                        blurRadius: 7,
                        spreadRadius: 0.5,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class AiCompanionChatInputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool isSending;
  final String hintText;
  final VoidCallback onSend;
  final VoidCallback? onMediaMenuTap;
  final bool useSafeArea;
  final Color accentColor;

  const AiCompanionChatInputBar({
    super.key,
    required this.controller,
    required this.isSending,
    required this.onSend,
    this.onMediaMenuTap,
    this.hintText = 'Message your companion...',
    this.useSafeArea = true,
    this.accentColor = kCompanionPrimaryPink,
  });

  @override
  Widget build(BuildContext context) {
    final composer = Padding(
      padding: EdgeInsets.fromLTRB(12, 6, 12, useSafeArea ? 10 : 10),
      child: Container(
        padding: EdgeInsets.fromLTRB(
          onMediaMenuTap != null ? 6 : 14,
          5,
          6,
          5,
        ),
        decoration: BoxDecoration(
          color: const Color(0xFF171528),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: accentColor.withValues(alpha: isSending ? 0.45 : 0.28),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.36),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
            BoxShadow(
              color: accentColor.withValues(alpha: 0.08),
              blurRadius: 18,
              spreadRadius: 0,
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (onMediaMenuTap != null) ...[
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                tooltip: 'Create or send image',
                onPressed: isSending ? null : onMediaMenuTap,
                icon: Icon(
                  Icons.add_photo_alternate_rounded,
                  color: isSending
                      ? Colors.white24
                      : accentColor.withValues(alpha: 0.92),
                  size: 21,
                ),
              ),
              const SizedBox(width: 2),
            ],
            Expanded(
              child: Focus(
                onKeyEvent: (node, event) {
                  if (!AppCapabilities.current.isDesktop ||
                      event is! KeyDownEvent) {
                    return KeyEventResult.ignored;
                  }
                  final isEnter =
                      event.logicalKey == LogicalKeyboardKey.enter ||
                      event.logicalKey == LogicalKeyboardKey.numpadEnter;
                  if (!isEnter) return KeyEventResult.ignored;
                  final keyboard = HardwareKeyboard.instance;
                  if (keyboard.isShiftPressed ||
                      keyboard.isControlPressed ||
                      keyboard.isMetaPressed ||
                      keyboard.isAltPressed) {
                    return KeyEventResult.ignored;
                  }
                  if (!isSending) {
                    onSend();
                  }
                  return KeyEventResult.handled;
                },
                child: TextField(
                  controller: controller,
                  maxLines: 4,
                  minLines: 1,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => onSend(),
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: hintText,
                    hintStyle: const TextStyle(
                      color: Colors.white38,
                      fontSize: 14,
                    ),
                    isDense: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    accentColor,
                    Color.lerp(accentColor, accentOrange, 0.45) ?? accentColor,
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: accentColor.withValues(alpha: 0.38),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: IconButton(
                padding: EdgeInsets.zero,
                tooltip: 'Send',
                onPressed: isSending ? null : onSend,
                icon: Icon(
                  isSending
                      ? Icons.auto_awesome_rounded
                      : Icons.arrow_upward_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (!useSafeArea) return composer;
    return SafeArea(top: false, child: composer);
  }
}
