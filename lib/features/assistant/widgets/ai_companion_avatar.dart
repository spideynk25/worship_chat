import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_live_portrait.dart';

export 'package:worship_chat/features/assistant/models/ai_assistant_models.dart'
    show AiCompanionAvatarMood;

const String kDefaultCompanionAvatarAsset = 'assets/images/sakura_avatar.jpg';
const Color kCompanionPrimaryPink = Color(0xFFFF6B9D);
const Color kCompanionSoftPink = Color(0xFFFFB7C5);
const Color kCompanionMintGreen = Color(0xFF4ADE80);

/// Animated digital avatar portrait for the selected Queen's companion
/// (Sakura Haruno, Hinata Hyuga, Nami, or Makima) with live breathing, blinking,
/// calibrated facial expressions, companion-themed aura particles, and thinking rings.
class AiCompanionAvatar extends StatefulWidget {
  final double size;
  final double? height;
  final AiCompanionAvatarMood mood;
  final AiCharacterId character;
  final bool showPetals;
  final bool enableAnimation;
  final VoidCallback? onTap;

  const AiCompanionAvatar({
    super.key,
    this.size = 96,
    this.height,
    this.mood = AiCompanionAvatarMood.idle,
    this.character = AiCharacterId.sakura,
    this.showPetals = true,
    this.enableAnimation = true,
    this.onTap,
  });

  @override
  State<AiCompanionAvatar> createState() => _AiCompanionAvatarState();
}

class _AiCompanionAvatarState extends State<AiCompanionAvatar>
    with TickerProviderStateMixin {
  late final AnimationController _controller;
  late final AnimationController _reactionController;
  late final Listenable _mergedAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _durationForMood(widget.mood),
    );
    _reactionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
    );
    _mergedAnimation = Listenable.merge([_controller, _reactionController]);
    if (widget.enableAnimation) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant AiCompanionAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mood != widget.mood) {
      _controller.duration = _durationForMood(widget.mood);
      if (widget.enableAnimation) {
        if (_controller.isAnimating) {
          _controller.repeat();
        }
        _reactionController.forward(from: 0.0);
      }
    }
    if (oldWidget.character != widget.character && widget.enableAnimation) {
      _reactionController.forward(from: 0.0);
    }
    if (oldWidget.enableAnimation != widget.enableAnimation) {
      if (widget.enableAnimation) {
        _controller.repeat();
      } else {
        _controller.stop();
        _reactionController.stop();
      }
    }
  }

  Duration _durationForMood(AiCompanionAvatarMood mood) {
    switch (mood) {
      case AiCompanionAvatarMood.thinking:
        return const Duration(milliseconds: 2200);
      case AiCompanionAvatarMood.working:
        return const Duration(milliseconds: 1650);
      case AiCompanionAvatarMood.excited:
        return const Duration(milliseconds: 2400);
      case AiCompanionAvatarMood.wishing:
        return const Duration(milliseconds: 3000);
      case AiCompanionAvatarMood.concerned:
        return const Duration(milliseconds: 2000);
      case AiCompanionAvatarMood.idle:
        return const Duration(milliseconds: 3400);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _reactionController.dispose();
    super.dispose();
  }

  Color _ringColorForMood(
    AiCompanionAvatarMood mood,
    AiCharacterProfile profile,
  ) {
    switch (mood) {
      case AiCompanionAvatarMood.thinking:
        return profile.thinkingColor;
      case AiCompanionAvatarMood.working:
        return const Color(0xFF38BDF8);
      case AiCompanionAvatarMood.excited:
        return const Color(0xFFFFD700);
      case AiCompanionAvatarMood.wishing:
        return const Color(0xFFFF6B9D);
      case AiCompanionAvatarMood.concerned:
        return const Color(0xFFFF7043);
      case AiCompanionAvatarMood.idle:
        return profile.primaryColor;
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = aiCharacterById(widget.character);
    final size = widget.size;
    final portraitHeight = widget.height ?? size;
    final padFactor = widget.showPetals ? 1.24 : 1.1;
    final outerWidth = size * padFactor;
    final outerHeight = portraitHeight + size * (padFactor - 1.0);
    final cornerRadius =
        (math.min(size, portraitHeight) * 0.24).clamp(6.0, 28.0);
    final accent = _ringColorForMood(widget.mood, profile);

    final avatarBody = AnimatedBuilder(
      animation: _mergedAnimation,
      builder: (context, _) {
        final t = _controller.value;
        final reaction = _reactionController.isAnimating ? _reactionController.value : 0.0;
        final breath = widget.enableAnimation ? math.sin(t * math.pi * 2) : 0.0;
        final floatDy = widget.enableAnimation
            ? breath * (size * 0.024).clamp(0.8, 2.8)
            : 0.0;
        final haloAlpha = widget.mood == AiCompanionAvatarMood.thinking ||
                widget.mood == AiCompanionAvatarMood.working ||
                widget.mood == AiCompanionAvatarMood.wishing
            ? 0.42
            : 0.26;
        final borderWidth = size >= 90
            ? 3.0
            : size >= 50
                ? 2.3
                : 1.7;

        return RepaintBoundary(
          child: SizedBox(
            width: outerWidth,
            height: outerHeight,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                if (widget.showPetals ||
                    widget.mood == AiCompanionAvatarMood.thinking ||
                    widget.mood == AiCompanionAvatarMood.working ||
                    widget.mood == AiCompanionAvatarMood.wishing ||
                    widget.mood == AiCompanionAvatarMood.concerned)
                  CustomPaint(
                    size: Size(outerWidth, outerHeight),
                    painter: _AiCompanionAuraPainter(
                      progress: t,
                      characterId: profile.id,
                      accent: accent,
                      softColor: profile.softColor,
                      mood: widget.mood,
                      drawPetals: widget.showPetals ||
                          widget.mood == AiCompanionAvatarMood.wishing ||
                          widget.mood == AiCompanionAvatarMood.working,
                    ),
                  ),
                Transform.translate(
                  offset: Offset(0, floatDy),
                  child: Container(
                    width: size,
                    height: portraitHeight,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(cornerRadius),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(
                            alpha: (haloAlpha + breath * 0.08).clamp(0.1, 0.7),
                          ),
                          blurRadius: size * 0.24,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: AiCompanionLivePortrait(
                      profile: profile,
                      size: size,
                      height: portraitHeight,
                      mood: widget.mood,
                      ringAccent: accent,
                      progress: t,
                      reactionProgress: reaction,
                      showParticles: widget.showPetals ||
                          widget.mood == AiCompanionAvatarMood.wishing ||
                          widget.mood == AiCompanionAvatarMood.working ||
                          widget.mood == AiCompanionAvatarMood.excited ||
                          size >= 48,
                      animate: widget.enableAnimation,
                      borderWidth: borderWidth,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (widget.onTap == null) {
      return avatarBody;
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (widget.enableAnimation) {
          _reactionController.forward(from: 0.0);
        }
        widget.onTap?.call();
      },
      child: avatarBody,
    );
  }
}

class _AiCompanionAuraPainter extends CustomPainter {
  final double progress;
  final AiCharacterId characterId;
  final Color accent;
  final Color softColor;
  final AiCompanionAvatarMood mood;
  final bool drawPetals;

  const _AiCompanionAuraPainter({
    required this.progress,
    required this.characterId,
    required this.accent,
    required this.softColor,
    required this.mood,
    required this.drawPetals,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseRx = size.width * 0.44;
    final baseRy = size.height * 0.44;
    final baseRect = Rect.fromCenter(
      center: center,
      width: baseRx * 2,
      height: baseRy * 2,
    );
    final outerRect = Rect.fromCenter(
      center: center,
      width: baseRx * 2.1,
      height: baseRy * 2.1,
    );
    final isWorking = mood == AiCompanionAvatarMood.working;
    final isThinking = mood == AiCompanionAvatarMood.thinking;
    final isConcerned = mood == AiCompanionAvatarMood.concerned;

    if (isWorking) {
      final workPaint = Paint()
        ..color = accent.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = (size.width * 0.028).clamp(1.8, 3.4);
      final startAngle = progress * math.pi * 2;
      canvas.drawArc(
        baseRect,
        startAngle,
        math.pi * 0.85,
        false,
        workPaint,
      );
      canvas.drawArc(
        outerRect,
        -startAngle * 1.4,
        math.pi * 0.55,
        false,
        workPaint
          ..color = const Color(0xFFFBBF24).withValues(alpha: 0.8)
          ..strokeWidth = (size.width * 0.020).clamp(1.4, 2.6),
      );
    } else if (isThinking || isConcerned) {
      final arcPaint = Paint()
        ..color = accent.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = (size.width * 0.025).clamp(1.6, 3.2);

      final startAngle = progress * math.pi * 2;
      canvas.drawArc(
        baseRect,
        startAngle,
        math.pi * 0.72,
        false,
        arcPaint,
      );
      canvas.drawArc(
        baseRect,
        startAngle + math.pi,
        math.pi * 0.45,
        false,
        arcPaint..color = softColor.withValues(alpha: 0.65),
      );
    }

    if (drawPetals) {
      const particleCount = 6;
      for (int i = 0; i < particleCount; i++) {
        final angle =
            (progress * math.pi * 2) + (i * math.pi * 2 / particleCount);
        final pulse = 0.95 + 0.08 * math.sin(progress * math.pi * 2 + i);
        final px = center.dx + math.cos(angle) * baseRx * pulse;
        final py = center.dy + math.sin(angle) * baseRy * pulse;
        final alpha =
            (0.45 + 0.35 * math.sin(angle + progress * math.pi)).clamp(
          0.15,
          0.85,
        );

        canvas.save();
        canvas.translate(px, py);
        canvas.rotate(angle + 0.7);
        final r = (size.width * 0.028).clamp(2.0, 4.6);
        final paint = Paint()
          ..color = (isWorking && i.isOdd ? const Color(0xFFFBBF24) : softColor)
              .withValues(alpha: alpha)
          ..style = PaintingStyle.fill;

        // Uniform Queendom sanctuary aura orbs (no anime-themed shapes).
        canvas.drawCircle(Offset.zero, r * 0.9, paint);
        canvas.drawCircle(
          Offset.zero,
          r * 1.35,
          Paint()
            ..color = accent.withValues(alpha: alpha * 0.45)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.9,
        );
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AiCompanionAuraPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.characterId != characterId ||
      oldDelegate.mood != mood ||
      oldDelegate.accent != accent ||
      oldDelegate.softColor != softColor ||
      oldDelegate.drawPetals != drawPetals;
}

/// Compact framed upper-body avatar used inside menu rows, cards, and dashboard pills.
class AiCompanionMiniAvatar extends StatelessWidget {
  final double size;
  final AiCharacterId character;
  final AiCompanionAvatarMood mood;
  final AiAvatarOutfit? outfit;

  const AiCompanionMiniAvatar({
    super.key,
    this.size = 24,
    this.character = AiCharacterId.sakura,
    this.mood = AiCompanionAvatarMood.idle,
    this.outfit,
  });

  @override
  Widget build(BuildContext context) {
    final profile = aiCharacterById(character);
    final radius = (size * 0.24).clamp(4.0, 12.0);

    return ValueListenableBuilder<AiAvatarOutfit>(
      valueListenable: aiCompanionOutfitNotifier,
      builder: (context, activeOutfit, _) {
        final activeAssetPath = profile.assetPathForMood(
          mood,
          outfit: outfit ?? activeOutfit,
        );
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: const Color(0xFF140D26),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: profile.primaryColor.withValues(alpha: 0.85),
              width: 1.2,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(math.max(3.0, radius - 1.0)),
            child: Image.asset(
              activeAssetPath,
              key: ValueKey('mini_$activeAssetPath'),
              fit: BoxFit.contain,
              alignment: Alignment.center,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => Container(
                color: const Color(0xFF281934),
                alignment: Alignment.center,
                child: Icon(
                  Icons.auto_awesome_rounded,
                  color: profile.softColor,
                  size: size * 0.58,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Equal-width horizontal 4-companion selector bar giving Sakura, Hinata, Nami,
/// and Makima balanced tap targets and height across screens.
class AiCompanionSwitcherRow extends StatelessWidget {
  final AiCharacterId activeCharacter;
  final ValueChanged<AiCharacterId> onSelect;
  final String keyPrefix;
  final EdgeInsetsGeometry padding;
  final Color backgroundColor;
  final Color borderColor;
  final double avatarSize;
  final double fontSize;
  final double borderRadius;
  final EdgeInsetsGeometry itemPadding;

  const AiCompanionSwitcherRow({
    super.key,
    required this.activeCharacter,
    required this.onSelect,
    required this.keyPrefix,
    this.padding = const EdgeInsets.fromLTRB(12, 8, 12, 6),
    this.backgroundColor = const Color(0xFF12101F),
    this.borderColor = const Color(0x14FFFFFF),
    this.avatarSize = 20,
    this.fontSize = 11.5,
    this.borderRadius = 12,
    this.itemPadding = const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border(
          bottom: BorderSide(color: borderColor),
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (int i = 0; i < kAiCharacters.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: _buildItem(kAiCharacters[i]),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildItem(AiCharacterProfile companion) {
    final selected = companion.id == activeCharacter;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('${keyPrefix}_${companion.id.name}'),
        borderRadius: BorderRadius.circular(borderRadius),
        onTap: () => onSelect(companion.id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: itemPadding,
          decoration: BoxDecoration(
            color: selected
                ? companion.primaryColor.withValues(alpha: 0.2)
                : const Color(0xFF1A172B),
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(
              color: selected
                  ? companion.primaryColor.withValues(alpha: 0.85)
                  : Colors.white.withValues(alpha: 0.08),
              width: selected ? 1.2 : 0.8,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AiCompanionMiniAvatar(
                size: avatarSize,
                character: companion.id,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  companion.shortName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? Colors.white : Colors.white70,
                    fontSize: fontSize,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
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

/// Compact outfit selector showing live thumbnail previews for each outfit
/// available on [character].
class AiOutfitSwitcherRow extends StatelessWidget {
  final AiCharacterId character;
  final AiAvatarOutfit activeOutfit;
  final ValueChanged<AiAvatarOutfit> onSelect;
  final String keyPrefix;

  const AiOutfitSwitcherRow({
    super.key,
    required this.character,
    required this.activeOutfit,
    required this.onSelect,
    this.keyPrefix = 'ai_outfit_option',
  });

  @override
  Widget build(BuildContext context) {
    final profile = aiCharacterById(character);
    final availableOutfits = [
      for (final outfit in AiAvatarOutfit.values)
        if (profile.hasOutfitArt(outfit)) outfit,
    ];
    final effectiveActive = profile.hasOutfitArt(activeOutfit)
        ? activeOutfit
        : AiAvatarOutfit.classic;

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final outfit in availableOutfits)
          _buildChip(
            profile: profile,
            outfit: outfit,
            selected: outfit == effectiveActive,
          ),
      ],
    );
  }

  Widget _buildChip({
    required AiCharacterProfile profile,
    required AiAvatarOutfit outfit,
    required bool selected,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('${keyPrefix}_${outfit.name}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => onSelect(outfit),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? profile.primaryColor.withValues(alpha: 0.2)
                : const Color(0xFF1E1B33),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? profile.primaryColor.withValues(alpha: 0.85)
                  : Colors.white.withValues(alpha: 0.09),
              width: selected ? 1.3 : 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AiCompanionMiniAvatar(
                size: 26,
                character: profile.id,
                outfit: outfit,
              ),
              const SizedBox(width: 7),
              Text(
                outfit.label,
                style: TextStyle(
                  color: selected ? Colors.white : Colors.white70,
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 5),
                Icon(
                  Icons.check_circle_rounded,
                  size: 13,
                  color: profile.primaryColor,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
