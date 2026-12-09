import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/desktop_layout.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_chat_components.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_avatar.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_floating_overlay.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_media_widgets.dart';
import 'package:worship_chat/features/auth/screens/login_screen.dart';

class AiAssistantScreen extends ConsumerStatefulWidget {
  static const String routeName = '/ai-assistant';

  const AiAssistantScreen({super.key});

  @override
  ConsumerState<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends ConsumerState<AiAssistantScreen> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _isExcited = false;
  Timer? _moodTimer;
  int _reactionIndex = 0;

  @override
  void initState() {
    super.initState();
    AiCompanionOverlayController.instance.enterAiScreen();
  }

  @override
  void dispose() {
    AiCompanionOverlayController.instance.exitAiScreen();
    _moodTimer?.cancel();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _triggerExcitedPulse(
    AiCharacterProfile profile, [
    String? snackMessage,
  ]) {
    HapticFeedback.lightImpact();
    _moodTimer?.cancel();
    setState(() {
      _isExcited = true;
      _reactionIndex = (_reactionIndex + 1) % profile.tapLines.length;
    });
    if (snackMessage != null && mounted) {
      showSnackBar(context: context, content: snackMessage);
    }
    _moodTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() => _isExcited = false);
      }
    });
  }

  Future<void> _send([
    String? overrideText,
    List<AiMediaRequest>? explicitMediaRequests,
  ]) async {
    final text = (overrideText ?? _inputController.text).trim();
    if (text.isEmpty) return;
    if (overrideText == null) {
      _inputController.clear();
    }
    _scrollToBottom();
    final profile = aiCharacterById(
      ref.read(aiAssistantSettingsProvider).character,
    );
    await ref.read(aiAssistantProvider.notifier).sendMessage(
          text,
          explicitMediaRequests: explicitMediaRequests,
        );
    if (mounted) {
      _triggerExcitedPulse(profile);
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    scrollAiChatToBottom(_scrollController, isMounted: () => mounted);
  }

  Future<void> _confirmClearHistory(AiCharacterProfile profile) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AiAlertDialog(
        backgroundColor: const Color(0xFF1A172B),
        accentColor: const Color(0xFFFF5252),
        badgeIcon: Icons.delete_sweep_rounded,
        title: Text(
          'Clear Chat with ${profile.shortName}?',
          style: const TextStyle(color: Colors.white, fontSize: 17),
        ),
        content: Text(
          'This removes your local conversation history with ${profile.name} on this device.',
          style: const TextStyle(color: Colors.white70, fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Colors.white60),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Clear',
              style: TextStyle(color: Color(0xFFFF5252)),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(aiAssistantProvider.notifier).clearHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AiLiveTaskController.instance.isAiAccessAllowed) {
      return const LoginScreen();
    }
    final characterId = ref.watch(
      aiAssistantSettingsProvider.select((s) => s.character),
    );
    final profile = aiCharacterById(characterId);
    final state = ref.watch(aiAssistantProvider);
    final safeReactionIndex = _reactionIndex % profile.tapLines.length;

    ref.listen<int>(
      aiAssistantProvider.select((s) => s.messages.length),
      (_, _) => _scrollToBottom(),
    );

    return ValueListenableBuilder<AiLiveTaskState?>(
      valueListenable: AiLiveTaskController.instance.activeTaskNotifier,
      builder: (context, activeTask, _) {
        final mood = resolveAiCompanionMood(
          isSending: state.isSending,
          sendingStatus: state.sendingStatus,
          activeTask: activeTask,
          isExcited: _isExcited,
        );
        return _buildScaffold(
          context,
          characterId: characterId,
          profile: profile,
          state: state,
          mood: mood,
          activeTask: activeTask,
          safeReactionIndex: safeReactionIndex,
        );
      },
    );
  }

  Widget _buildScaffold(
    BuildContext context, {
    required AiCharacterId characterId,
    required AiCharacterProfile profile,
    required AiAssistantState state,
    required AiCompanionAvatarMood mood,
    required AiLiveTaskState? activeTask,
    required int safeReactionIndex,
  }) {

    return Scaffold(
      backgroundColor: const Color(0xFF0B0A13),
      appBar: AppBar(
        backgroundColor: const Color(0xFF131122),
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: profile.primaryColor.withValues(alpha: 0.16),
          ),
        ),
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 4,
        title: Row(
          children: [
            AiCompanionAvatar(
              size: 38,
              mood: mood,
              character: characterId,
              showPetals: false,
              onTap: () => _triggerExcitedPulse(
                profile,
                profile.tapLines[safeReactionIndex],
              ),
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
                            fontSize: 16,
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
                          color: profile.primaryColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: profile.primaryColor.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          '🖤 ${profile.mistressQueen}',
                          style: TextStyle(
                            color: profile.softColor,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    mood == AiCompanionAvatarMood.working
                        ? (activeTask?.title ??
                            state.sendingStatus ??
                            profile.workingStatus)
                        : state.isSending
                            ? (state.sendingStatus ?? profile.thinkingStatus)
                            : _isExcited
                                ? profile.readyTagline
                                : profile.roleSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: mood == AiCompanionAvatarMood.working
                          ? const Color(0xFF38BDF8)
                          : state.isSending
                              ? profile.thinkingColor
                              : profile.softColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (state.messages.isNotEmpty)
            IconButton(
              tooltip: 'Clear chat history',
              icon: const Icon(
                Icons.delete_sweep_rounded,
                color: Colors.white70,
                size: 21,
              ),
              onPressed: () => _confirmClearHistory(profile),
            ),
        ],
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.75),
            radius: 1.15,
            colors: [
              profile.primaryColor.withValues(alpha: 0.13),
              const Color(0xFF0E0D18),
              const Color(0xFF0B0A13),
            ],
            stops: const [0.0, 0.48, 1.0],
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isStudioSplit =
                AppCapabilities.current.isDesktop &&
                constraints.maxWidth >= 900;
            final bubbleMaxCap = isStudioSplit ? 540.0 : 580.0;

            final mainChatColumn = DesktopConstrainedBody(
              maxWidth: 880,
              child: Column(
                children: [
                  if (state.messages.isNotEmpty)
                    _buildCompanionWhisper(
                      profile: profile,
                      isSending: state.isSending,
                      mood: mood,
                      statusText: activeTask != null && !activeTask.isCompleted
                          ? activeTask.message
                          : state.sendingStatus,
                      reactionIndex: safeReactionIndex,
                    ),
                  Expanded(
                    child: state.messages.isEmpty
                        ? _buildEmptyState(
                            profile: profile,
                            mood: mood,
                            reactionIndex: safeReactionIndex,
                            compactInStudio: isStudioSplit,
                          )
                        : AiCompanionChatMessagesList(
                            controller: _scrollController,
                            messages: state.messages,
                            isSending: state.isSending,
                            typingStatusText: state.sendingStatus,
                            mood: mood,
                            character: characterId,
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                            bubbleMaxWidthBuilder: (msg) {
                              final baseWidth = isStudioSplit
                                  ? (constraints.maxWidth - 310)
                                  : constraints.maxWidth;
                              final fractionWidth =
                                  baseWidth * (msg.isUser ? 0.72 : 0.70);
                              return fractionWidth.clamp(220.0, bubbleMaxCap);
                            },
                          ),
                  ),
                  AiCompanionChatInputBar(
                    controller: _inputController,
                    isSending: state.isSending,
                    hintText: 'Message ${profile.name}...',
                    accentColor: profile.primaryColor,
                    onMediaMenuTap: () => showAiMediaQuickActionsSheet(
                      context: context,
                      profile: profile,
                      onSubmit: (prompt, reqs) => _send(prompt, reqs),
                    ),
                    onSend: () => _send(),
                  ),
                ],
              ),
            );

            if (!isStudioSplit) return mainChatColumn;

            return Row(
              children: [
                _buildDesktopCompanionPane(
                  profile: profile,
                  mood: mood,
                  state: state,
                  activeTask: activeTask,
                  reactionIndex: safeReactionIndex,
                ),
                Expanded(child: mainChatColumn),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildDesktopCompanionPane({
    required AiCharacterProfile profile,
    required AiCompanionAvatarMood mood,
    required AiAssistantState state,
    required AiLiveTaskState? activeTask,
    required int reactionIndex,
  }) {
    final prompts = aiCompanionPromptsForScreen(null, character: profile.id);
    final isWorking = mood == AiCompanionAvatarMood.working;
    final statusColor = isWorking
        ? const Color(0xFF38BDF8)
        : state.isSending
            ? profile.thinkingColor
            : profile.primaryColor;
    final statusLabel = isWorking
        ? (activeTask?.title ?? state.sendingStatus ?? profile.workingStatus)
        : state.isSending
            ? (state.sendingStatus ?? profile.thinkingStatus)
            : _isExcited
                ? profile.readyTagline
                : profile.roleSubtitle;

    return Container(
      width: 300,
      decoration: BoxDecoration(
        color: const Color(0xFF100E1B).withValues(alpha: 0.9),
        border: Border(
          right: BorderSide(
            color: profile.primaryColor.withValues(alpha: 0.16),
          ),
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
        children: [
          Center(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 156,
                  height: 186,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        profile.primaryColor.withValues(alpha: 0.28),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
                AiCompanionAvatar(
                  size: 132,
                  height: 172,
                  mood: mood,
                  character: profile.id,
                  showPetals: true,
                  onTap: () => _triggerExcitedPulse(
                    profile,
                    profile.tapLines[reactionIndex],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            profile.name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: statusColor.withValues(alpha: 0.42)),
              ),
              child: Text(
                statusLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: profile.softColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF171428),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: profile.primaryColor.withValues(alpha: 0.22),
              ),
            ),
            child: Text(
              _isExcited
                  ? '"${profile.tapLines[reactionIndex]}"'
                  : profile.welcomeQuote,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12,
                height: 1.4,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'QUICK STARTS',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.44),
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 8),
          for (final q in prompts)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _buildPromptTile(q, profile),
            ),
        ],
      ),
    );
  }

  Widget _buildCompanionWhisper({
    required AiCharacterProfile profile,
    required bool isSending,
    required AiCompanionAvatarMood mood,
    String? statusText,
    required int reactionIndex,
  }) {
    final isWorking = mood == AiCompanionAvatarMood.working;
    final activeHighlight = isWorking || isSending;
    final statusAccent =
        isWorking ? const Color(0xFF38BDF8) : profile.thinkingColor;
    final statusLine = isWorking
        ? (statusText ?? profile.workingStatus)
        : isSending
            ? (statusText ?? profile.thinkingStatus)
            : _isExcited
                ? profile.tapLines[reactionIndex]
                : 'Tap avatar anytime • Live context enabled';

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
      child: GestureDetector(
        onTap: () => _triggerExcitedPulse(profile),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFF171528).withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: (activeHighlight ? statusAccent : profile.primaryColor)
                  .withValues(alpha: 0.24),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: activeHighlight ? statusAccent : profile.primaryColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: Text(
                    statusLine,
                    key: ValueKey(statusLine),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: activeHighlight ? profile.softColor : Colors.white70,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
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

  Widget _buildEmptyState({
    required AiCharacterProfile profile,
    required AiCompanionAvatarMood mood,
    required int reactionIndex,
    bool compactInStudio = false,
  }) {
    if (compactInStudio) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 42,
                color: profile.primaryColor.withValues(alpha: 0.75),
              ),
              const SizedBox(height: 14),
              Text(
                'Ask ${profile.shortName} anything',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Pick a Quick Start on the left or write a message below.\nPress Enter to send, Shift+Enter for a new line.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.56),
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final prompts = aiCompanionPromptsForScreen(null, character: profile.id);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
      child: Column(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 158,
                height: 196,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      profile.primaryColor.withValues(alpha: 0.28),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
              AiCompanionAvatar(
                size: 128,
                height: 168,
                mood: mood,
                character: profile.id,
                showPetals: true,
                onTap: () => _triggerExcitedPulse(profile),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            profile.name,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
            decoration: BoxDecoration(
              color: profile.primaryColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: profile.primaryColor.withValues(alpha: 0.42),
              ),
            ),
            child: Text(
              profile.sanctuaryRole,
              style: TextStyle(
                color: profile.softColor,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [const Color(0xFF1A172D), const Color(0xFF141223)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: profile.primaryColor.withValues(alpha: 0.26),
              ),
            ),
            child: Text(
              _isExcited
                  ? '"${profile.tapLines[reactionIndex]}"'
                  : profile.welcomeQuote,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                height: 1.45,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'QUICK STARTS FOR ${profile.shortName.toUpperCase()}',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.48),
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
            ),
          ),
          const SizedBox(height: 10),
          for (int row = 0; row < prompts.length; row += 2) ...[
            if (row > 0) const SizedBox(height: 10),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _buildPromptTile(prompts[row], profile),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: row + 1 < prompts.length
                        ? _buildPromptTile(prompts[row + 1], profile)
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPromptTile(
    ({String label, String prompt, IconData icon}) q,
    AiCharacterProfile profile,
  ) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _send(q.prompt),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Color.lerp(
                  const Color(0xFF1B1830),
                  profile.primaryColor,
                  0.06,
                )!,
                const Color(0xFF141222),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: profile.primaryColor.withValues(alpha: 0.22),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: profile.primaryColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(q.icon, color: profile.softColor, size: 17),
              ),
              const SizedBox(height: 10),
              Text(
                q.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                q.prompt,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 11,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
