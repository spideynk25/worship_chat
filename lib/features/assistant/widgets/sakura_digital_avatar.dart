import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';

const String kSakuraAvatarAsset = 'assets/images/sakura_avatar.jpg';
const Color kSakuraBlossomPink = Color(0xFFFF6B9D);
const Color kSakuraSoftPink = Color(0xFFFFB7C5);
const Color kSakuraChakraMint = Color(0xFF4ADE80);

enum SakuraAvatarMood {
  idle,
  thinking,
  excited,
}

/// Animated digital avatar portrait for the selected anime AI companion
/// (Sakura Haruno, Hinata Hyuga, Nami, or Makima) with character-themed
/// ambient aura particles and thinking rings.
class SakuraDigitalAvatar extends StatefulWidget {
  final double size;
  final SakuraAvatarMood mood;
  final AiCharacterId character;
  final bool showPetals;
  final bool enableAnimation;
  final VoidCallback? onTap;

  const SakuraDigitalAvatar({
    super.key,
    this.size = 96,
    this.mood = SakuraAvatarMood.idle,
    this.character = AiCharacterId.sakura,
    this.showPetals = true,
    this.enableAnimation = true,
    this.onTap,
  });

  @override
  State<SakuraDigitalAvatar> createState() => _SakuraDigitalAvatarState();
}

class _SakuraDigitalAvatarState extends State<SakuraDigitalAvatar>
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
  void didUpdateWidget(covariant SakuraDigitalAvatar oldWidget) {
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

  Duration _durationForMood(SakuraAvatarMood mood) {
    switch (mood) {
      case SakuraAvatarMood.thinking:
        return const Duration(milliseconds: 2200);
      case SakuraAvatarMood.excited:
        return const Duration(milliseconds: 2800);
      case SakuraAvatarMood.idle:
        return const Duration(milliseconds: 5200);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _ringColorForMood(
    SakuraAvatarMood mood,
    AiCharacterProfile profile,
  ) {
    switch (mood) {
      case SakuraAvatarMood.thinking:
        return profile.thinkingColor;
      case SakuraAvatarMood.excited:
        return const Color(0xFFFFD700);
      case SakuraAvatarMood.idle:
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
            widget.mood == SakuraAvatarMood.thinking ? 0.42 : 0.24;

        return SizedBox(
          width: outerSize,
          height: outerSize,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              if (widget.showPetals || widget.mood == SakuraAvatarMood.thinking)
                CustomPaint(
                  size: Size.square(outerSize),
                  painter: _SakuraAuraPainter(
                    progress: t,
                    characterId: profile.id,
                    accent: accent,
                    softColor: profile.softColor,
                    isThinking: widget.mood == SakuraAvatarMood.thinking,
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
        );
      },
      child: Image.asset(
        profile.assetPath,
        key: ValueKey(profile.assetPath),
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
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

class _SakuraAuraPainter extends CustomPainter {
  final double progress;
  final AiCharacterId characterId;
  final Color accent;
  final Color softColor;
  final bool isThinking;
  final bool drawPetals;

  const _SakuraAuraPainter({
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
        final r = (size.width * 0.032).clamp(2.2, 5.2);
        final paint = Paint()
          ..color = softColor.withValues(alpha: alpha)
          ..style = PaintingStyle.fill;

        switch (characterId) {
          case AiCharacterId.sakura:
            canvas.drawOval(
              Rect.fromCenter(
                center: Offset.zero,
                width: r * 1.9,
                height: r * 1.1,
              ),
              paint,
            );
          case AiCharacterId.hinata:
            canvas.drawCircle(Offset.zero, r * 0.85, paint);
          case AiCharacterId.nami:
            final starPath = Path()
              ..moveTo(0, -r * 1.25)
              ..lineTo(r * 0.85, 0)
              ..lineTo(0, r * 1.25)
              ..lineTo(-r * 0.85, 0)
              ..close();
            canvas.drawPath(starPath, paint);
          case AiCharacterId.makima:
            canvas.drawCircle(Offset.zero, r * 0.9, paint);
            canvas.drawCircle(
              Offset.zero,
              r * 1.35,
              Paint()
                ..color = const Color(0xFFFBBF24).withValues(alpha: alpha * 0.5)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.0,
            );
        }
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SakuraAuraPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.characterId != characterId ||
      oldDelegate.isThinking != isThinking ||
      oldDelegate.accent != accent ||
      oldDelegate.softColor != softColor ||
      oldDelegate.drawPetals != drawPetals;
}

/// Compact static circular avatar used inside menu rows, cards, and dashboard pills.
class SakuraMiniAvatar extends StatelessWidget {
  final double size;
  final AiCharacterId character;

  const SakuraMiniAvatar({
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
