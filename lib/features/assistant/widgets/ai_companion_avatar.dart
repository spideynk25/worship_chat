import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';

const String kDefaultCompanionAvatarAsset = 'assets/images/sakura_avatar.jpg';
const Color kCompanionPrimaryPink = Color(0xFFFF6B9D);
const Color kCompanionSoftPink = Color(0xFFFFB7C5);
const Color kCompanionMintGreen = Color(0xFF4ADE80);

enum AiCompanionAvatarMood {
  idle,
  thinking,
  excited,
}

/// Animated digital avatar portrait for the selected Queen's Fuck Toy AI companion
/// (Sakura Haruno, Hinata Hyuga, Nami, or Makima) with companion-themed
/// ambient aura particles and thinking rings.
class AiCompanionAvatar extends StatefulWidget {
  final double size;
  final AiCompanionAvatarMood mood;
  final AiCharacterId character;
  final bool showPetals;
  final bool enableAnimation;
  final VoidCallback? onTap;

  const AiCompanionAvatar({
    super.key,
    this.size = 96,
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
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _durationForMood(widget.mood),
    );
    if (widget.enableAnimation) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant AiCompanionAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mood != widget.mood) {
      _controller.duration = _durationForMood(widget.mood);
      if (widget.enableAnimation && _controller.isAnimating) {
        _controller.repeat();
      }
    }
    if (oldWidget.enableAnimation != widget.enableAnimation) {
      if (widget.enableAnimation) {
        _controller.repeat();
      } else {
        _controller.stop();
      }
    }
  }

  Duration _durationForMood(AiCompanionAvatarMood mood) {
    switch (mood) {
      case AiCompanionAvatarMood.thinking:
        return const Duration(milliseconds: 2200);
      case AiCompanionAvatarMood.excited:
        return const Duration(milliseconds: 2800);
      case AiCompanionAvatarMood.idle:
        return const Duration(milliseconds: 5200);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _ringColorForMood(
    AiCompanionAvatarMood mood,
    AiCharacterProfile profile,
  ) {
    switch (mood) {
      case AiCompanionAvatarMood.thinking:
        return profile.thinkingColor;
      case AiCompanionAvatarMood.excited:
        return const Color(0xFFFFD700);
      case AiCompanionAvatarMood.idle:
        return profile.primaryColor;
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = aiCharacterById(widget.character);
    final size = widget.size;
    final outerSize = widget.showPetals ? size * 1.24 : size * 1.1;
    final accent = _ringColorForMood(widget.mood, profile);

    final avatarBody = AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        final breath = math.sin(t * math.pi * 2);
        final floatDy = widget.size >= 60 ? breath * 2.2 : 0.0;
        final haloAlpha =
            widget.mood == AiCompanionAvatarMood.thinking ? 0.42 : 0.24;

        return RepaintBoundary(
          child: SizedBox(
            width: outerSize,
          height: outerSize,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              if (widget.showPetals ||
                  widget.mood == AiCompanionAvatarMood.thinking)
                CustomPaint(
                  size: Size.square(outerSize),
                  painter: _AiCompanionAuraPainter(
                    progress: t,
                    characterId: profile.id,
                    accent: accent,
                    softColor: profile.softColor,
                    isThinking: widget.mood == AiCompanionAvatarMood.thinking,
                    drawPetals: widget.showPetals,
                  ),
                ),
              Transform.translate(
                offset: Offset(0, floatDy),
                child: Container(
                  width: size,
                  height: size,
                  padding: EdgeInsets.all(size >= 60 ? 3.0 : 2.0),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [
                        accent,
                        profile.softColor,
                        profile.primaryColor,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(
                          alpha: (haloAlpha + breath * 0.08).clamp(0.1, 0.7),
                        ),
                        blurRadius: size * 0.22,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: child,
                  ),
                ),
              ),
            ],
          ),
        ),
        );
      },
      child: Image.asset(
        profile.assetPath,
        key: ValueKey(profile.assetPath),
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        cacheWidth: (size * 3).round().clamp(96, 512),
        errorBuilder: (_, _, _) => Container(
          color: const Color(0xFF281934),
          alignment: Alignment.center,
          child: Icon(
            Icons.auto_awesome_rounded,
            color: profile.softColor,
            size: size * 0.45,
          ),
        ),
      ),
    );

    if (widget.onTap == null) {
      return avatarBody;
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: avatarBody,
    );
  }
}

class _AiCompanionAuraPainter extends CustomPainter {
  final double progress;
  final AiCharacterId characterId;
  final Color accent;
  final Color softColor;
  final bool isThinking;
  final bool drawPetals;

  const _AiCompanionAuraPainter({
    required this.progress,
    required this.characterId,
    required this.accent,
    required this.softColor,
    required this.isThinking,
    required this.drawPetals,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseRadius = size.width * 0.44;

    if (isThinking) {
      final arcPaint = Paint()
        ..color = accent.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = (size.width * 0.025).clamp(1.6, 3.2);

      final startAngle = progress * math.pi * 2;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: baseRadius),
        startAngle,
        math.pi * 0.72,
        false,
        arcPaint,
      );
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: baseRadius),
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
        final orbitR =
            baseRadius * (0.95 + 0.08 * math.sin(progress * math.pi * 2 + i));
        final px = center.dx + math.cos(angle) * orbitR;
        final py = center.dy + math.sin(angle) * orbitR;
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
          ..color = softColor.withValues(alpha: alpha)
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
      oldDelegate.isThinking != isThinking ||
      oldDelegate.accent != accent ||
      oldDelegate.softColor != softColor ||
      oldDelegate.drawPetals != drawPetals;
}

/// Compact static circular avatar used inside menu rows, cards, and dashboard pills.
class AiCompanionMiniAvatar extends StatelessWidget {
  final double size;
  final AiCharacterId character;

  const AiCompanionMiniAvatar({
    super.key,
    this.size = 24,
    this.character = AiCharacterId.sakura,
  });

  @override
  Widget build(BuildContext context) {
    final profile = aiCharacterById(character);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: profile.primaryColor.withValues(alpha: 0.85),
          width: 1.2,
        ),
      ),
      child: ClipOval(
        child: Image.asset(
          profile.assetPath,
          key: ValueKey('mini_${profile.assetPath}'),
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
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
