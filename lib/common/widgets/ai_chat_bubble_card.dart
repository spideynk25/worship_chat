import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_live_portrait.dart';

/// Shared gradient surface & glowing border palette derived from the active AI
/// companion and contextual accent color.
class AiBubblePalette {
  final Color surfaceStart;
  final Color surfaceEnd;
  final Color borderColor;

  const AiBubblePalette({
    required this.surfaceStart,
    required this.surfaceEnd,
    required this.borderColor,
  });

  factory AiBubblePalette.fromCharacter(
    AiCharacterProfile profile,
    Color accentColor,
  ) {
    return AiBubblePalette(
      surfaceStart: Color.lerp(
        const Color(0xFF1B172C),
        profile.primaryColor,
        0.16,
      )!,
      surfaceEnd: Color.lerp(
        const Color(0xFF131022),
        accentColor,
        0.09,
      )!,
      borderColor: Color.lerp(
        profile.primaryColor,
        accentColor,
        0.42,
      )!
          .withValues(alpha: 0.52),
    );
  }
}

/// Resolves live AI companion enabled state & active character safely inside or
/// outside a Riverpod [ProviderScope].
class AiCompanionStateBuilder extends StatelessWidget {
  final Widget Function(
    BuildContext context,
    bool aiEnabled,
    AiCharacterId character,
  ) builder;

  const AiCompanionStateBuilder({
    super.key,
    required this.builder,
  });

  @override
  Widget build(BuildContext context) {
    final liveCtrl = AiLiveTaskController.instance;
    var hasScope = false;
    try {
      ProviderScope.containerOf(context, listen: false);
      hasScope = true;
    } catch (_) {
      hasScope = false;
    }

    return ListenableBuilder(
      listenable: Listenable.merge([
        liveCtrl.authenticatedNotifier,
        liveCtrl.authScreenOpenNotifier,
      ]),
      builder: (context, _) {
        final authAllowed = liveCtrl.isAiAccessAllowed;
        if (hasScope) {
          return Consumer(
            builder: (context, ref, _) {
              final settings = ref.watch(aiAssistantSettingsProvider);
              return builder(
                context,
                settings.enabled && authAllowed,
                settings.character,
              );
            },
          );
        }

        return ListenableBuilder(
          listenable: Listenable.merge([
            aiCompanionEnabledNotifier,
            aiCompanionCharacterNotifier,
          ]),
          builder: (context, _) => builder(
            context,
            aiCompanionEnabledNotifier.value && authAllowed,
            aiCompanionCharacterNotifier.value,
          ),
        );
      },
    );
  }
}

/// Direction toward the AI companion's avatar where the speech bubble tail points.
enum AiBubbleTailDirection {
  left,
  right,
  top,
  bottom,
  none,
}

/// Circular AI companion portrait badge placed beside chat-bubble snackbars & dialogs.
/// Expressive framed AI companion portrait badge with finite entrance life motion,
/// mood-specific facial expression, and contextual action badge dot.
class AiBubbleProfileAvatar extends StatefulWidget {
  final AiCharacterProfile profile;
  final Color accentColor;
  final IconData badgeIcon;
  final double size;
  final AiCompanionAvatarMood mood;
  final Key? avatarKey;
  final Key? imageKey;

  const AiBubbleProfileAvatar({
    super.key,
    required this.profile,
    required this.accentColor,
    required this.badgeIcon,
    this.size = 42,
    this.mood = AiCompanionAvatarMood.idle,
    this.avatarKey,
    this.imageKey,
  });

  @override
  State<AiBubbleProfileAvatar> createState() => _AiBubbleProfileAvatarState();
}

class _AiBubbleProfileAvatarState extends State<AiBubbleProfileAvatar>
    with SingleTickerProviderStateMixin {
  // Finite animation controller ensures live entrance blink/head-sway plays
  // smoothly in real UI while settling promptly in widget tests (`pumpAndSettle`).
  late final AnimationController _entranceController;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..forward();
  }

  @override
  void didUpdateWidget(covariant AiBubbleProfileAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mood != widget.mood ||
        oldWidget.profile.id != widget.profile.id) {
      _entranceController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final size = widget.size;
    final avatarInnerSize = size - 2;
    final disableAnimations = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return SizedBox(
      key: widget.avatarKey ?? Key('app_snackbar_ai_avatar_${profile.id.name}'),
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedBuilder(
            animation: _entranceController,
            builder: (context, _) {
              final raw = _entranceController.value;
              final isAnimating = !disableAnimations && _entranceController.isAnimating;
              // Map entrance curve across the 0.28 blink window so opening a
              // dialog/snackbar gives a crisp expressive greeting blink & head nod.
              final mappedProgress = isAnimating ? (raw * 0.44) : 0.04;
              final reaction = isAnimating ? raw : 0.0;

              return Container(
                width: avatarInnerSize,
                height: avatarInnerSize,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(
                    (avatarInnerSize * 0.24).clamp(6.0, 28.0),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: profile.primaryColor.withValues(alpha: 0.36),
                      blurRadius: 12,
                      spreadRadius: 0.6,
                    ),
                  ],
                ),
                child: AiCompanionLivePortrait(
                  profile: profile,
                  size: avatarInnerSize,
                  mood: widget.mood,
                  ringAccent: widget.accentColor,
                  progress: mappedProgress,
                  reactionProgress: reaction,
                  showParticles: false,
                  animate: isAnimating,
                  borderWidth: 1.75,
                  imageKey:
                      widget.imageKey ??
                      ValueKey('snackbar_${profile.assetPathForMood(widget.mood)}'),
                  fallbackBuilder: (_, _, _) => Container(
                    color: const Color(0xFF281934),
                    alignment: Alignment.center,
                    child: Icon(
                      widget.badgeIcon,
                      color: widget.accentColor,
                      size: size * 0.45,
                    ),
                  ),
                ),
              );
            },
          ),
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: 17,
              height: 17,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF141122),
                border: Border.all(
                  color: widget.accentColor,
                  width: 1.25,
                ),
              ),
              child: Icon(
                widget.badgeIcon,
                color: widget.accentColor,
                size: 10,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Realistic speech bubble widget supporting regular AI messages, live gallery
/// upload/wish progression inside the bubble, and directional speech tails so
/// both bottom snackbars and floating near-profile bubbles look organic.
class AiSpeechBubbleCard extends StatelessWidget {
  final AiCharacterProfile profile;
  final Color accentColor;
  final String speakerLine;
  final String message;
  final String? title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onDismiss;
  final VoidCallback? onTapBubble;
  final AiLiveTaskState? liveTask;
  final AiBubbleTailDirection tailDirection;
  final double tailFraction;
  final bool showRolePill;
  final Key? cardKey;

  const AiSpeechBubbleCard({
    super.key,
    required this.profile,
    required this.accentColor,
    required this.speakerLine,
    required this.message,
    this.title,
    this.actionLabel,
    this.onAction,
    this.onDismiss,
    this.onTapBubble,
    this.liveTask,
    this.tailDirection = AiBubbleTailDirection.left,
    this.tailFraction = 0.5,
    this.showRolePill = true,
    this.cardKey,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AiBubblePalette.fromCharacter(profile, accentColor);
    final surfaceStart = palette.surfaceStart;
    final surfaceEnd = palette.surfaceEnd;
    final borderColor = palette.borderColor;

    final Radius cornerDefault = const Radius.circular(18);
    const Radius cornerTail = Radius.circular(5);
    final BorderRadius bubbleRadius = switch (tailDirection) {
      AiBubbleTailDirection.left => BorderRadius.only(
          topLeft: cornerTail,
          topRight: cornerDefault,
          bottomLeft: cornerDefault,
          bottomRight: cornerDefault,
        ),
      AiBubbleTailDirection.right => BorderRadius.only(
          topLeft: cornerDefault,
          topRight: cornerTail,
          bottomLeft: cornerDefault,
          bottomRight: cornerDefault,
        ),
      AiBubbleTailDirection.top => BorderRadius.only(
          topLeft: tailFraction < 0.35 ? cornerTail : cornerDefault,
          topRight: tailFraction > 0.65 ? cornerTail : cornerDefault,
          bottomLeft: cornerDefault,
          bottomRight: cornerDefault,
        ),
      AiBubbleTailDirection.bottom => BorderRadius.only(
          topLeft: cornerDefault,
          topRight: cornerDefault,
          bottomLeft: tailFraction < 0.35 ? cornerTail : cornerDefault,
          bottomRight: tailFraction > 0.65 ? cornerTail : cornerDefault,
        ),
      AiBubbleTailDirection.none => BorderRadius.all(cornerDefault),
    };

    final bubbleBody = Container(
      key: cardKey,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [surfaceStart, surfaceEnd],
        ),
        borderRadius: bubbleRadius,
        border: Border.all(color: borderColor, width: 1.15),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.48),
            blurRadius: 16,
            spreadRadius: 0.5,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: profile.primaryColor.withValues(alpha: 0.2),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: bubbleRadius,
        child: InkWell(
          onTap: onTapBubble,
          borderRadius: bubbleRadius,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
            child: _buildInnerContent(),
          ),
        ),
      ),
    );

    if (tailDirection == AiBubbleTailDirection.none) {
      return bubbleBody;
    }

    return _TailAnchoredBubble(
      tailDirection: tailDirection,
      tailFraction: tailFraction,
      fillColor: tailDirection == AiBubbleTailDirection.right ||
              tailDirection == AiBubbleTailDirection.bottom
          ? surfaceEnd
          : surfaceStart,
      borderColor: borderColor,
      child: bubbleBody,
    );
  }

  Widget _buildInnerContent() {
    final task = liveTask;
    final hasExplicitTitle = title != null && title!.trim().isNotEmpty;
    final hasAction = actionLabel != null && onAction != null;
    final statusTickColor = (task?.isError ?? false)
        ? const Color(0xFFFF5252)
        : (task?.isCompleted ?? true)
            ? profile.softColor
            : accentColor;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header: AI speaker cue + Queen Fuck Toy pill + dismiss button
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 3,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    speakerLine,
                    style: TextStyle(
                      color: profile.softColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.15,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (showRolePill)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5.5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: profile.primaryColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: profile.primaryColor.withValues(alpha: 0.36),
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
            ),
            if (task != null && task.percent != null) ...[
              const SizedBox(width: 6),
              Container(
                key: Key('ai_bubble_percent_${task.taskId}'),
                constraints: const BoxConstraints(minWidth: 38),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.45),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  '${task.percent}%',
                  style: TextStyle(
                    color: accentColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
            if (onDismiss != null) ...[
              const SizedBox(width: 6),
              GestureDetector(
                onTap: onDismiss,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.07),
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 13,
                    color: Colors.white60,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 5),

        if (task != null)
          _LiveProgressBody(
            task: task,
            profile: profile,
            accentColor: accentColor,
          )
        else ...[
          if (hasExplicitTitle) ...[
            Text(
              title!,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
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
              height: 1.28,
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ],

        const SizedBox(height: 5),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            if (hasAction)
              Flexible(
                child: TextButton(
                  onPressed: () {
                    onDismiss?.call();
                    onAction!();
                  },
                  style: TextButton.styleFrom(
                    backgroundColor: accentColor.withValues(alpha: 0.16),
                    foregroundColor: accentColor,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                        color: accentColor.withValues(alpha: 0.42),
                        width: 0.8,
                      ),
                    ),
                  ),
                  child: Text(
                    actionLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: accentColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              )
            else
              const SizedBox.shrink(),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  task == null
                      ? 'just now'
                      : task.isError
                          ? 'failed'
                          : task.isCompleted
                              ? 'done'
                              : 'live',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.48),
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 3),
                Icon(
                  task != null && !task.isCompleted && !task.isError
                      ? Icons.sync_rounded
                      : Icons.done_all_rounded,
                  size: 12,
                  color: statusTickColor.withValues(alpha: 0.85),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _LiveProgressBody extends StatelessWidget {
  final AiLiveTaskState task;
  final AiCharacterProfile profile;
  final Color accentColor;

  const _LiveProgressBody({
    required this.task,
    required this.profile,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final gradientColors = switch (task.kind) {
      AiLiveTaskKind.wish => [
          const Color(0xFFFFD700),
          const Color(0xFFFF4081),
        ],
      AiLiveTaskKind.galleryUpload => [
          profile.primaryColor,
          const Color(0xFF38BDF8),
        ],
      AiLiveTaskKind.galleryDownload => [
          const Color(0xFF4ADE80),
          const Color(0xFF22D3EE),
        ],
      AiLiveTaskKind.appUpdate => [
          const Color(0xFFFFD700),
          const Color(0xFF38BDF8),
        ],
      AiLiveTaskKind.duplicateScan => [
          const Color(0xFFA78BFA),
          const Color(0xFFF472B6),
        ],
      AiLiveTaskKind.mediaSend || AiLiveTaskKind.generic => [
          profile.primaryColor,
          accentColor,
        ],
    };

    final stepText =
        (task.progress != null && task.maxProgress != null && task.maxProgress! > 0)
            ? (task.maxProgress! >= 100 && task.kind == AiLiveTaskKind.galleryUpload
                ? null
                : '${task.progress}/${task.maxProgress}')
            : null;
    final detailChips = <String>[
      if (task.currentItemLabel != null &&
          task.currentItemLabel!.trim().isNotEmpty)
        task.currentItemLabel!.trim(),
      ?(task.formattedBytes ?? stepText),
      if (task.targetLabel != null && task.targetLabel!.trim().isNotEmpty)
        task.targetLabel!.trim(),
    ];

    return AnimatedSize(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _TaskMediaThumbnail(
              task: task,
              accentColor: gradientColors.last,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 1.5),
                  Text(
                    task.message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      height: 1.25,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (detailChips.isNotEmpty) ...[
          const SizedBox(height: 6),
          SizedBox(
            height: 21,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  for (var i = 0; i < detailChips.length && i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 5),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 165),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          detailChips[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.82),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 7),
        RepaintBoundary(
          child: _AnimatedProgressBarTrack(
            fraction: task.fraction,
            colors: task.isError
                ? const [Color(0xFFFF5252), Color(0xFFFF8A80)]
                : task.isCompleted
                    ? const [Color(0xFF00E676), Color(0xFF69F0AE)]
                    : gradientColors,
          ),
        ),
        ],
      ),
    );
  }
}

class _TaskMediaThumbnail extends StatelessWidget {
  final AiLiveTaskState task;
  final Color accentColor;

  const _TaskMediaThumbnail({
    required this.task,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final fallbackIcon = switch (task.kind) {
      AiLiveTaskKind.wish => Icons.favorite_rounded,
      AiLiveTaskKind.galleryUpload => Icons.cloud_upload_rounded,
      AiLiveTaskKind.galleryDownload => Icons.downloading_rounded,
      AiLiveTaskKind.appUpdate => Icons.system_update_rounded,
      AiLiveTaskKind.duplicateScan => Icons.content_copy_rounded,
      AiLiveTaskKind.mediaSend => Icons.send_rounded,
      AiLiveTaskKind.generic => Icons.auto_awesome_rounded,
    };

    Widget inner;
    final File? file = task.previewFile;
    final String? url = task.previewUrl;
    final netProvider = safeNetworkImageProvider(url);

    if (file != null) {
      inner = Image.file(
        file,
        fit: BoxFit.cover,
        cacheWidth: 96,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _fallbackGlyph(fallbackIcon),
      );
    } else if (netProvider != null) {
      inner = Image(
        image: ResizeImage.resizeIfNeeded(114, 114, netProvider),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _fallbackGlyph(fallbackIcon),
      );
    } else {
      inner = _fallbackGlyph(fallbackIcon);
    }

    return Container(
      key: Key('ai_bubble_media_${task.kind.name}'),
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: accentColor.withValues(alpha: 0.14),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.45),
          width: 1.0,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: inner,
      ),
    );
  }

  Widget _fallbackGlyph(IconData icon) {
    return Container(
      color: accentColor.withValues(alpha: 0.14),
      alignment: Alignment.center,
      child: Icon(icon, color: accentColor, size: 19),
    );
  }
}

class _AnimatedProgressBarTrack extends StatelessWidget {
  final double? fraction;
  final List<Color> colors;

  const _AnimatedProgressBarTrack({
    required this.fraction,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    if (fraction == null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: LinearProgressIndicator(
          minHeight: 5.5,
          backgroundColor: Colors.white.withValues(alpha: 0.10),
          valueColor: AlwaysStoppedAnimation<Color>(colors.first),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth.isFinite ? constraints.maxWidth : 120.0;
        return Container(
          height: 6,
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.centerLeft,
          child: TweenAnimationBuilder<double>(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            tween: Tween<double>(begin: 0, end: fraction!.clamp(0.0, 1.0)),
            builder: (context, animatedValue, _) {
              final fillW = (maxW * animatedValue).clamp(0.0, maxW);
              return Container(
                width: fillW,
                height: 6,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: colors),
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: colors.last.withValues(alpha: 0.45),
                      blurRadius: 6,
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _TailAnchoredBubble extends StatelessWidget {
  final AiBubbleTailDirection tailDirection;
  final double tailFraction;
  final Color fillColor;
  final Color borderColor;
  final Widget child;

  const _TailAnchoredBubble({
    required this.tailDirection,
    required this.tailFraction,
    required this.fillColor,
    required this.borderColor,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    const double tailW = 8;
    const double tailH = 11;

    switch (tailDirection) {
      case AiBubbleTailDirection.left:
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: CustomPaint(
                size: const Size(tailW, tailH),
                painter: _SpeechTailPainter(
                  direction: tailDirection,
                  fillColor: fillColor,
                  borderColor: borderColor,
                ),
              ),
            ),
            Flexible(child: child),
          ],
        );
      case AiBubbleTailDirection.right:
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(child: child),
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: CustomPaint(
                size: const Size(tailW, tailH),
                painter: _SpeechTailPainter(
                  direction: tailDirection,
                  fillColor: fillColor,
                  borderColor: borderColor,
                ),
              ),
            ),
          ],
        );
      case AiBubbleTailDirection.top:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment((tailFraction * 2 - 1).clamp(-0.82, 0.82), 0),
              child: CustomPaint(
                size: const Size(12, 7),
                painter: _SpeechTailPainter(
                  direction: tailDirection,
                  fillColor: fillColor,
                  borderColor: borderColor,
                ),
              ),
            ),
            child,
          ],
        );
      case AiBubbleTailDirection.bottom:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            child,
            Align(
              alignment: Alignment((tailFraction * 2 - 1).clamp(-0.82, 0.82), 0),
              child: CustomPaint(
                size: const Size(12, 7),
                painter: _SpeechTailPainter(
                  direction: tailDirection,
                  fillColor: fillColor,
                  borderColor: borderColor,
                ),
              ),
            ),
          ],
        );
      case AiBubbleTailDirection.none:
        return child;
    }
  }
}

class _SpeechTailPainter extends CustomPainter {
  final AiBubbleTailDirection direction;
  final Color fillColor;
  final Color borderColor;

  const _SpeechTailPainter({
    required this.direction,
    required this.fillColor,
    required this.borderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final fillPath = Path();
    final strokePath = Path();
    final w = size.width;
    final h = size.height;

    switch (direction) {
      case AiBubbleTailDirection.left:
        fillPath
          ..moveTo(w + 1, 0)
          ..lineTo(0, h * 0.45)
          ..lineTo(w + 1, h)
          ..close();
        strokePath
          ..moveTo(w, 0)
          ..lineTo(0, h * 0.45)
          ..lineTo(w, h);
      case AiBubbleTailDirection.right:
        fillPath
          ..moveTo(-1, 0)
          ..lineTo(w, h * 0.45)
          ..lineTo(-1, h)
          ..close();
        strokePath
          ..moveTo(0, 0)
          ..lineTo(w, h * 0.45)
          ..lineTo(0, h);
      case AiBubbleTailDirection.top:
        fillPath
          ..moveTo(0, h + 1)
          ..lineTo(w * 0.5, 0)
          ..lineTo(w, h + 1)
          ..close();
        strokePath
          ..moveTo(0, h)
          ..lineTo(w * 0.5, 0)
          ..lineTo(w, h);
      case AiBubbleTailDirection.bottom:
        fillPath
          ..moveTo(0, -1)
          ..lineTo(w * 0.5, h)
          ..lineTo(w, -1)
          ..close();
        strokePath
          ..moveTo(0, 0)
          ..lineTo(w * 0.5, h)
          ..lineTo(w, 0);
      case AiBubbleTailDirection.none:
        return;
    }

    canvas.drawPath(
      fillPath,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      strokePath,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SpeechTailPainter oldDelegate) =>
      oldDelegate.direction != direction ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.borderColor != borderColor;
}
