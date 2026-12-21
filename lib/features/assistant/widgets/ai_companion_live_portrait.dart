import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';

/// Calibrated normalized `[0..1]` facial landmarks and camera framing per AI companion
/// so blink eyelids, blush, brows, sparkles, and framing align equally across all characters.
class AiCharacterFaceSpec {
  final Offset leftEyeCenter;
  final Offset rightEyeCenter;
  final double eyeRadiusX;
  final double eyeRadiusY;
  final Offset leftBrowOuter;
  final Offset leftBrowPeak;
  final Offset leftBrowInner;
  final Offset leftCheekCenter;
  final Offset mouthCenter;
  final double mouthHalfWidth;
  final Color lidTopColor;
  final Color lidCreaseColor;
  final Color lidBottomColor;
  final Color blushColor;
  final Color browColor;
  final Color lashColor;
  final Color irisGlowColor;
  final double cameraZoom;
  final double cameraShiftY;

  const AiCharacterFaceSpec({
    required this.leftEyeCenter,
    required this.rightEyeCenter,
    required this.eyeRadiusX,
    required this.eyeRadiusY,
    required this.leftBrowOuter,
    required this.leftBrowPeak,
    required this.leftBrowInner,
    required this.leftCheekCenter,
    required this.mouthCenter,
    required this.mouthHalfWidth,
    required this.lidTopColor,
    required this.lidCreaseColor,
    required this.lidBottomColor,
    required this.blushColor,
    required this.browColor,
    required this.lashColor,
    required this.irisGlowColor,
    required this.cameraZoom,
    required this.cameraShiftY,
  });

  double get _faceCenterDoubleX => leftEyeCenter.dx + rightEyeCenter.dx;
  double get _eyeTiltDeltaY => rightEyeCenter.dy - leftEyeCenter.dy;

  Offset get rightCheekCenter => Offset(
        _faceCenterDoubleX - leftCheekCenter.dx,
        leftCheekCenter.dy + _eyeTiltDeltaY,
      );
  Offset get rightBrowOuter => Offset(
        _faceCenterDoubleX - leftBrowOuter.dx,
        leftBrowOuter.dy + _eyeTiltDeltaY,
      );
  Offset get rightBrowPeak => Offset(
        _faceCenterDoubleX - leftBrowPeak.dx,
        leftBrowPeak.dy + _eyeTiltDeltaY,
      );
  Offset get rightBrowInner => Offset(
        _faceCenterDoubleX - leftBrowInner.dx,
        leftBrowInner.dy + _eyeTiltDeltaY,
      );
}

const Map<AiCharacterId, AiCharacterFaceSpec> kAiCharacterFaceSpecs = {
  AiCharacterId.sakura: AiCharacterFaceSpec(
    leftEyeCenter: Offset(0.426, 0.264),
    rightEyeCenter: Offset(0.578, 0.264),
    eyeRadiusX: 0.025,
    eyeRadiusY: 0.017,
    leftBrowOuter: Offset(0.394, 0.236),
    leftBrowPeak: Offset(0.426, 0.228),
    leftBrowInner: Offset(0.456, 0.236),
    leftCheekCenter: Offset(0.424, 0.305),
    mouthCenter: Offset(0.502, 0.344),
    mouthHalfWidth: 0.026,
    lidTopColor: Color(0xFFF6D9D5),
    lidCreaseColor: Color(0xFFE0B4B0),
    lidBottomColor: Color(0xFFF3C7C5),
    blushColor: Color(0xFFFF6B9D),
    browColor: Color(0xFF8C535A),
    lashColor: Color(0xFF1A1216),
    irisGlowColor: Color(0xFF86EFAC),
    cameraZoom: 1.00,
    cameraShiftY: 0.0,
  ),
  AiCharacterId.hinata: AiCharacterFaceSpec(
    leftEyeCenter: Offset(0.428, 0.235),
    rightEyeCenter: Offset(0.571, 0.235),
    eyeRadiusX: 0.029,
    eyeRadiusY: 0.016,
    leftBrowOuter: Offset(0.396, 0.205),
    leftBrowPeak: Offset(0.428, 0.197),
    leftBrowInner: Offset(0.458, 0.205),
    leftCheekCenter: Offset(0.425, 0.275),
    mouthCenter: Offset(0.500, 0.312),
    mouthHalfWidth: 0.024,
    lidTopColor: Color(0xFFF5EAE4),
    lidCreaseColor: Color(0xFFDCC3BE),
    lidBottomColor: Color(0xFFF3CFCB),
    blushColor: Color(0xFFFF7AA8),
    browColor: Color(0xFF282644),
    lashColor: Color(0xFF191628),
    irisGlowColor: Color(0xFFE9D5FF),
    cameraZoom: 1.00,
    cameraShiftY: 0.0,
  ),
  AiCharacterId.nami: AiCharacterFaceSpec(
    leftEyeCenter: Offset(0.408, 0.250),
    rightEyeCenter: Offset(0.533, 0.240),
    eyeRadiusX: 0.024,
    eyeRadiusY: 0.017,
    leftBrowOuter: Offset(0.380, 0.218),
    leftBrowPeak: Offset(0.408, 0.210),
    leftBrowInner: Offset(0.436, 0.216),
    leftCheekCenter: Offset(0.415, 0.286),
    mouthCenter: Offset(0.478, 0.324),
    mouthHalfWidth: 0.024,
    lidTopColor: Color(0xFFF8E6D6),
    lidCreaseColor: Color(0xFFDCBEA8),
    lidBottomColor: Color(0xFFF5CEBA),
    blushColor: Color(0xFFFF7E67),
    browColor: Color(0xFF8C4E35),
    lashColor: Color(0xFF1D1310),
    irisGlowColor: Color(0xFFFDE68A),
    cameraZoom: 1.00,
    cameraShiftY: 0.0,
  ),
  AiCharacterId.makima: AiCharacterFaceSpec(
    leftEyeCenter: Offset(0.436, 0.217),
    rightEyeCenter: Offset(0.558, 0.218),
    eyeRadiusX: 0.025,
    eyeRadiusY: 0.014,
    leftBrowOuter: Offset(0.406, 0.192),
    leftBrowPeak: Offset(0.436, 0.186),
    leftBrowInner: Offset(0.464, 0.192),
    leftCheekCenter: Offset(0.435, 0.254),
    mouthCenter: Offset(0.497, 0.289),
    mouthHalfWidth: 0.023,
    lidTopColor: Color(0xFFEED4C7),
    lidCreaseColor: Color(0xFFD5B1A3),
    lidBottomColor: Color(0xFFEDCAC0),
    blushColor: Color(0xFFFB7185),
    browColor: Color(0xFF753832),
    lashColor: Color(0xFF1B1214),
    irisGlowColor: Color(0xFFFACC15),
    cameraZoom: 1.00,
    cameraShiftY: 0.0,
  ),
};

AiCharacterFaceSpec faceSpecForCharacter(AiCharacterId id) =>
    kAiCharacterFaceSpecs[id] ?? kAiCharacterFaceSpecs[AiCharacterId.sakura]!;

/// Instantaneous kinematic & facial state computed from normalized ticker progress `[0..1]`.
class AiLiveMotionSample {
  final double breathWave;
  final double swayWave;
  final double headTiltRad;
  final double offsetXFactor;
  final double offsetYFactor;
  final double scaleBoost;
  final double blinkAmount;
  final Offset pupilOffsetNorm;
  final double shimmerSweep;

  const AiLiveMotionSample({
    required this.breathWave,
    required this.swayWave,
    required this.headTiltRad,
    required this.offsetXFactor,
    required this.offsetYFactor,
    required this.scaleBoost,
    required this.blinkAmount,
    required this.pupilOffsetNorm,
    required this.shimmerSweep,
  });

  static double _bell(double t, double center, double halfWidth) {
    final dist = (t - center).abs();
    if (dist >= halfWidth) return 0.0;
    final u = dist / halfWidth;
    final c = math.cos(u * math.pi * 0.5);
    return c * c;
  }

  factory AiLiveMotionSample.evaluate({
    required double progress,
    required AiCompanionAvatarMood mood,
    double pulseProgress = 0.0,
    bool forceRestPose = false,
  }) {
    if (forceRestPose) {
      return AiLiveMotionSample(
        breathWave: 0.0,
        swayWave: 0.0,
        headTiltRad: switch (mood) {
          AiCompanionAvatarMood.thinking => -0.024,
          AiCompanionAvatarMood.working => 0.014,
          _ => 0.0,
        },
        offsetXFactor: 0.0,
        offsetYFactor: 0.0,
        scaleBoost: 1.0,
        blinkAmount: 0.0,
        pupilOffsetNorm: switch (mood) {
          AiCompanionAvatarMood.thinking => const Offset(0.004, -0.003),
          AiCompanionAvatarMood.working => const Offset(0.0, -0.0008),
          _ => Offset.zero,
        },
        shimmerSweep: -0.5,
      );
    }

    final twoPi = math.pi * 2;
    final breath = math.sin(progress * twoPi);
    final sway = math.sin(progress * twoPi * 0.5 + 0.65) * 0.65 +
        math.sin(progress * twoPi * 1.5 - 0.4) * 0.35;
    final bounce = math.sin(progress * twoPi * 2).abs();

    // Two distinct blink windows in one cycle + a crisp reaction blink when tapped.
    final double naturalBlink = math.max(
      _bell(progress, 0.28, 0.035),
      math.max(
        _bell(progress, 0.72, 0.030),
        _bell(progress, 0.785, 0.028),
      ),
    );
    final tapBlink = pulseProgress > 0.0 && pulseProgress < 0.45
        ? math.sin((pulseProgress / 0.45) * math.pi) * 0.94
        : 0.0;
    final blinkAmount = math.max(naturalBlink, tapBlink).clamp(0.0, 1.0);

    final tapSpring = pulseProgress > 0.0
        ? math.sin(pulseProgress * math.pi * 2.2) *
            (1.0 - pulseProgress) *
            0.095
        : 0.0;

    final (double tiltBias, double tiltAmp, double dyAmp, double scaleAmp) =
        switch (mood) {
      AiCompanionAvatarMood.excited => (
          0.012,
          0.024,
          0.018,
          0.028 + 0.012 * bounce,
        ),
      AiCompanionAvatarMood.wishing => (
          0.016,
          0.020,
          0.016,
          0.024 +
              0.018 *
                  math.pow(math.max(0.0, math.sin(progress * twoPi * 2)), 4),
        ),
      AiCompanionAvatarMood.thinking => (-0.025, 0.014, 0.012, 0.016),
      AiCompanionAvatarMood.working => (0.014, 0.012, 0.014, 0.018 + 0.008 * bounce),
      AiCompanionAvatarMood.concerned => (0.0, 0.012, 0.012, 0.014),
      AiCompanionAvatarMood.idle => (0.0, 0.018, 0.014, 0.020),
    };

    final pupilOffset = switch (mood) {
      AiCompanionAvatarMood.thinking => Offset(
          0.0045 + math.sin(progress * twoPi) * 0.0022,
          -0.0032 + math.cos(progress * twoPi) * 0.001,
        ),
      AiCompanionAvatarMood.working => Offset(
          math.sin(progress * twoPi * 1.5) * 0.0018,
          -0.0008,
        ),
      AiCompanionAvatarMood.excited => Offset(
          math.sin(progress * twoPi) * 0.0022,
          -0.001,
        ),
      AiCompanionAvatarMood.wishing => const Offset(0.0, 0.001),
      AiCompanionAvatarMood.concerned => Offset(
          math.sin(progress * twoPi * 2) * 0.0015,
          0.001,
        ),
      AiCompanionAvatarMood.idle => Offset(
          math.sin(progress * twoPi * 0.5) * 0.002,
          math.cos(progress * twoPi) * 0.0008,
        ),
    };

    return AiLiveMotionSample(
      breathWave: breath,
      swayWave: sway,
      headTiltRad: tiltBias + sway * tiltAmp,
      offsetXFactor: sway * 0.016,
      offsetYFactor: -breath * dyAmp - bounce * (mood == AiCompanionAvatarMood.excited ? 0.012 : 0.0),
      scaleBoost: 1.0 + scaleAmp * (0.5 + 0.5 * breath) + tapSpring,
      blinkAmount: blinkAmount,
      pupilOffsetNorm: pupilOffset,
      shimmerSweep: (progress * 1.45) - 0.25,
    );
  }
}

/// Renders a live, upper-body companion portrait with mood-matched pose artwork,
/// rounded arms-visible framing, periodic blinking, and crystalline sweep border.
class AiCompanionLivePortrait extends StatelessWidget {
  final AiCharacterProfile profile;
  final double size;
  final double? height;
  final AiCompanionAvatarMood mood;
  final Color ringAccent;
  final double progress;
  final double reactionProgress;
  final bool showParticles;
  final bool animate;
  final double borderWidth;
  final Key? imageKey;
  final AiAvatarOutfit? outfit;
  final Widget Function(BuildContext, Object, StackTrace?)? fallbackBuilder;

  const AiCompanionLivePortrait({
    super.key,
    required this.profile,
    required this.size,
    this.height,
    required this.mood,
    required this.ringAccent,
    required this.progress,
    this.reactionProgress = 0.0,
    this.showParticles = true,
    this.animate = true,
    this.borderWidth = 2.1,
    this.imageKey,
    this.outfit,
    this.fallbackBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final portraitHeight = height ?? size;
    final cornerRadius =
        (math.min(size, portraitHeight) * 0.24).clamp(6.0, 28.0);
    final innerRadius = math.max(4.0, cornerRadius - borderWidth * 0.45);
    final spec = faceSpecForCharacter(profile.id);
    final motion = AiLiveMotionSample.evaluate(
      progress: progress,
      mood: mood,
      pulseProgress: reactionProgress,
      forceRestPose: !animate,
    );

    final totalZoom = spec.cameraZoom * motion.scaleBoost;
    final panX = motion.offsetXFactor * size;
    final panY = (spec.cameraShiftY + motion.offsetYFactor) * portraitHeight;

    final rigMatrix = Matrix4.identity()
      ..translateByDouble(panX, panY, 0.0, 1.0)
      ..rotateZ(motion.headTiltRad)
      ..scaleByDouble(totalZoom, totalZoom, 1.0, 1.0);

    final moodColor = switch (mood) {
      AiCompanionAvatarMood.excited => const Color(0xFFFFD700),
      AiCompanionAvatarMood.wishing => const Color(0xFFFF6B9D),
      AiCompanionAvatarMood.thinking => profile.thinkingColor,
      AiCompanionAvatarMood.working => const Color(0xFF38BDF8),
      AiCompanionAvatarMood.concerned => const Color(0xFFFF7043),
      AiCompanionAvatarMood.idle => ringAccent,
    };

    return CustomPaint(
      foregroundPainter: _AiSweepRingPainter(
        progress: animate ? progress : 0.15,
        primaryColor: profile.primaryColor,
        softColor: profile.softColor,
        moodColor: moodColor,
        mood: mood,
        borderWidth: borderWidth,
        cornerRadius: cornerRadius,
        reactionProgress: reactionProgress,
      ),
      child: Padding(
        padding: EdgeInsets.all(borderWidth * 0.45),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(innerRadius),
          child: SizedBox(
            width: size,
            height: portraitHeight,
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0.0, -0.15),
                      radius: 0.92,
                      colors: [
                        Color.lerp(
                          const Color(0xFF1A1432),
                          profile.primaryColor,
                          0.16,
                        )!,
                        const Color(0xFF120D24),
                        const Color(0xFF0C0918),
                      ],
                      stops: const [0.0, 0.58, 1.0],
                    ),
                  ),
                ),
                Transform(
                  alignment: Alignment.center,
                  transform: rigMatrix,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ValueListenableBuilder<AiAvatarOutfit>(
                        valueListenable: aiCompanionOutfitNotifier,
                        builder: (context, activeOutfit, _) {
                          final activeAssetPath = profile.assetPathForMood(
                            mood,
                            outfit: outfit ?? activeOutfit,
                          );
                          return Image.asset(
                            activeAssetPath,
                            key: imageKey ?? ValueKey(activeAssetPath),
                            fit: BoxFit.contain,
                            alignment: Alignment.center,
                            gaplessPlayback: true,
                            cacheWidth: (size * 3.2).round().clamp(160, 720),
                            errorBuilder: fallbackBuilder ??
                                (_, _, _) => Container(
                                      color: const Color(0xFF281934),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Icons.auto_awesome_rounded,
                                        color: profile.softColor,
                                        size: size * 0.42,
                                      ),
                                    ),
                          );
                        },
                      ),
                      CustomPaint(
                        painter: _AiFacialExpressionPainter(
                          spec: spec,
                          profile: profile,
                          mood: mood,
                          motion: motion,
                          progress: progress,
                          reactionProgress: reactionProgress,
                        ),
                      ),
                    ],
                  ),
                ),
                // Soft edge feather blends 3:4 margins smoothly on square frames.
                if (size / math.max(1.0, portraitHeight) > 0.85)
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                            const Color(0xFF0E0B1D).withValues(alpha: 0.82),
                            Colors.transparent,
                            Colors.transparent,
                            const Color(0xFF0E0B1D).withValues(alpha: 0.82),
                          ],
                          stops: const [0.0, 0.16, 0.84, 1.0],
                        ),
                      ),
                    ),
                  ),
                IgnorePointer(
                  child: CustomPaint(
                    painter: _AiInnerAtmospherePainter(
                      progress: progress,
                      mood: mood,
                      primaryColor: profile.primaryColor,
                      softColor: profile.softColor,
                      moodColor: moodColor,
                      cornerRadius: innerRadius,
                      shimmerSweep: motion.shimmerSweep,
                      showParticles: showParticles,
                      animate: animate,
                      reactionProgress: reactionProgress,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AiFacialExpressionPainter extends CustomPainter {
  static const double _sourceAspect = 896.0 / 1200.0;
  final AiCharacterFaceSpec spec;
  final AiCharacterProfile profile;
  final AiCompanionAvatarMood mood;
  final AiLiveMotionSample motion;
  final double progress;
  final double reactionProgress;

  const _AiFacialExpressionPainter({
    required this.spec,
    required this.profile,
    required this.mood,
    required this.motion,
    required this.progress,
    required this.reactionProgress,
  });

  Rect _containedImageRect(Size canvasSize) {
    final w = canvasSize.width;
    final h = math.max(1.0, canvasSize.height);
    if (w / h > _sourceAspect) {
      final imgW = h * _sourceAspect;
      return Rect.fromLTWH((w - imgW) * 0.5, 0.0, imgW, h);
    }
    final imgH = w / _sourceAspect;
    return Rect.fromLTWH(0.0, (h - imgH) * 0.5, w, imgH);
  }

  Offset _map(Rect img, Offset norm) =>
      Offset(img.left + norm.dx * img.width, img.top + norm.dy * img.height);

  @override
  void paint(Canvas canvas, Size size) {
    // Dedicated thinking & working pose portraits already depict full eye gaze,
    // brows, arms, and active task gestures without synthetic face patches.
    if (mood == AiCompanionAvatarMood.thinking && profile.hasCustomThinkingArt) {
      return;
    }
    if (mood == AiCompanionAvatarMood.working && profile.hasCustomWorkingArt) {
      return;
    }

    final img = _containedImageRect(size);
    final w = img.width;
    final blushAlpha = switch (mood) {
      AiCompanionAvatarMood.wishing => 0.34,
      AiCompanionAvatarMood.excited => 0.28,
      AiCompanionAvatarMood.working => 0.10,
      AiCompanionAvatarMood.idle => 0.03,
      AiCompanionAvatarMood.thinking => 0.04,
      AiCompanionAvatarMood.concerned => 0.02,
    };

    if (blushAlpha > 0.05) {
      _paintCheekBlush(
        canvas,
        _map(img, spec.leftCheekCenter),
        w,
        blushAlpha,
        showHatchLines: false,
      );
      _paintCheekBlush(
        canvas,
        _map(img, spec.rightCheekCenter),
        w,
        blushAlpha,
        showHatchLines: false,
      );
    }

    if (mood == AiCompanionAvatarMood.excited) {
      _paintSmileRadiance(canvas, img);
    } else if (mood == AiCompanionAvatarMood.concerned) {
      _paintConcernedAtmosphere(canvas, img);
    } else if (mood == AiCompanionAvatarMood.working &&
        !profile.hasCustomWorkingArt) {
      _paintFocusedWorkHoloScreen(canvas, img);
    }

    _paintEyeWithBlinkAndSparkle(
      canvas,
      img,
      centerNorm: spec.leftEyeCenter,
      isLeft: true,
    );
    _paintEyeWithBlinkAndSparkle(
      canvas,
      img,
      centerNorm: spec.rightEyeCenter,
      isLeft: false,
    );
  }

  void _paintFocusedWorkHoloScreen(Canvas canvas, Rect img) {
    final screenCenter = _map(img, const Offset(0.50, 0.72));
    final screenW = img.width * 0.62;
    final screenH = img.height * 0.24;
    final screenRect = Rect.fromCenter(
      center: screenCenter,
      width: screenW,
      height: screenH,
    );
    final rRect = RRect.fromRectAndRadius(
      screenRect,
      Radius.circular(math.max(4.0, screenH * 0.16)),
    );

    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF38BDF8).withValues(alpha: 0.36),
          profile.thinkingColor.withValues(alpha: 0.18),
          Colors.transparent,
        ],
      ).createShader(
        Rect.fromCenter(
          center: screenCenter,
          width: screenW * 1.35,
          height: screenH * 1.8,
        ),
      );
    canvas.drawOval(
      Rect.fromCenter(
        center: screenCenter,
        width: screenW * 1.25,
        height: screenH * 1.5,
      ),
      glowPaint,
    );

    canvas.drawRRect(
      rRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF0F2942).withValues(alpha: 0.68),
            const Color(0xFF1A1536).withValues(alpha: 0.62),
          ],
        ).createShader(screenRect),
    );
    canvas.drawRRect(
      rRect,
      Paint()
        ..color = const Color(0xFF38BDF8).withValues(alpha: 0.82)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (img.width * 0.018).clamp(0.9, 1.8),
    );

    if (img.width >= 36) {
      final barMargin = screenW * 0.14;
      final barY = screenRect.top + screenH * 0.38;
      final barW = screenW - barMargin * 2;
      final barH = math.max(2.0, screenH * 0.14);
      final track = Rect.fromLTWH(
        screenRect.left + barMargin,
        barY,
        barW,
        barH,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(track, Radius.circular(barH)),
        Paint()..color = Colors.white.withValues(alpha: 0.18),
      );
      final fillFrac = 0.28 + 0.62 * ((math.sin(progress * math.pi * 2) + 1) * 0.5);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(track.left, track.top, barW * fillFrac, barH),
          Radius.circular(barH),
        ),
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFF38BDF8), Color(0xFF4ADE80)],
          ).createShader(track),
      );

      final linePaint = Paint()
        ..color = const Color(0xFF7DD3FC).withValues(alpha: 0.72)
        ..strokeWidth = (barH * 0.5).clamp(0.8, 1.4)
        ..strokeCap = StrokeCap.round;
      final lineY = screenRect.top + screenH * 0.72;
      canvas.drawLine(
        Offset(track.left, lineY),
        Offset(track.left + barW * 0.55, lineY),
        linePaint,
      );
    }
  }

  void _paintCheekBlush(
    Canvas canvas,
    Offset center,
    double w,
    double alpha, {
    required bool showHatchLines,
  }) {
    final radius = w * 0.045;
    final blushPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          spec.blushColor.withValues(alpha: alpha),
          spec.blushColor.withValues(alpha: alpha * 0.40),
          spec.blushColor.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(1.30, 0.72);
    canvas.drawCircle(Offset.zero, radius, blushPaint);

    if (showHatchLines && w >= 64) {
      final strokePaint = Paint()
        ..color = spec.blushColor.withValues(alpha: (alpha * 0.65).clamp(0.0, 0.36))
        ..strokeWidth = (w * 0.007).clamp(0.6, 1.2)
        ..strokeCap = StrokeCap.round;
      for (final dx in [-0.016, 0.0, 0.016]) {
        final x0 = w * dx;
        canvas.drawLine(
          Offset(x0 - w * 0.004, radius * 0.18),
          Offset(x0 + w * 0.004, -radius * 0.18),
          strokePaint,
        );
      }
    }
    canvas.restore();
  }

  void _paintSmileRadiance(Canvas canvas, Rect img) {
    final mouth = _map(img, spec.mouthCenter);
    final radius = img.width * 0.050;
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFFD5E5).withValues(alpha: 0.28),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: mouth, radius: radius));
    canvas.drawCircle(mouth, radius, paint);
  }

  void _paintConcernedAtmosphere(Canvas canvas, Rect img) {
    final w = img.width;
    final h = img.height;

    // Subtle cool upper mood vignette only (no opaque brow/skin blobs over face art).
    final shadowPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFF1D1536).withValues(alpha: 0.22),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(img.left, img.top + h * 0.06, w, h * 0.22));
    canvas.drawRect(
      Rect.fromLTWH(img.left, img.top + h * 0.06, w, h * 0.22),
      shadowPaint,
    );

    // Classic delicate anime concern bead well clear of face/hair on upper-right rim
    final dropCenter = _map(img, const Offset(0.76, 0.20));
    final dropSize = (w * 0.026).clamp(1.6, 3.6);
    final dropPath = Path()
      ..moveTo(dropCenter.dx, dropCenter.dy - dropSize * 1.15)
      ..quadraticBezierTo(
        dropCenter.dx + dropSize * 0.95,
        dropCenter.dy + dropSize * 0.35,
        dropCenter.dx,
        dropCenter.dy + dropSize * 0.95,
      )
      ..quadraticBezierTo(
        dropCenter.dx - dropSize * 0.95,
        dropCenter.dy + dropSize * 0.35,
        dropCenter.dx,
        dropCenter.dy - dropSize * 1.15,
      )
      ..close();
    canvas.drawPath(
      dropPath,
      Paint()..color = const Color(0xFF93C5FD).withValues(alpha: 0.85),
    );
  }

  void _paintEyeWithBlinkAndSparkle(
    Canvas canvas,
    Rect img, {
    required Offset centerNorm,
    required bool isLeft,
  }) {
    final w = img.width;
    final h = img.height;
    final mappedCenter = _map(img, centerNorm);
    final cx = mappedCenter.dx;
    final cy = mappedCenter.dy;
    final rx = spec.eyeRadiusX * w;
    final ry = spec.eyeRadiusY * h;

    final openFraction = 1.0 - motion.blinkAmount;

    // 1. Live shimmering iris catchlight while eye is sufficiently open
    if (openFraction > 0.35) {
      final irisCenter = Offset(
        cx + motion.pupilOffsetNorm.dx * w,
        cy + motion.pupilOffsetNorm.dy * h,
      );
      final glintPulse = 0.65 + 0.35 * math.sin(progress * math.pi * 4 + (isLeft ? 0 : 0.4));
      final glintRadius = (rx * 0.23).clamp(0.9, 3.6);
      final glintOffset = Offset(
        irisCenter.dx - rx * 0.16,
        irisCenter.dy - ry * 0.22,
      );

      canvas.drawCircle(
        glintOffset,
        glintRadius,
        Paint()
          ..color = Colors.white.withValues(
            alpha: (openFraction * 0.78 * glintPulse).clamp(0.0, 0.85),
          ),
      );

      if (mood == AiCompanionAvatarMood.excited ||
          mood == AiCompanionAvatarMood.wishing ||
          mood == AiCompanionAvatarMood.working ||
          reactionProgress > 0.05) {
        final starPos = Offset(
          irisCenter.dx + rx * 0.20,
          irisCenter.dy + ry * 0.16,
        );
        final starRadius = (rx * 0.26).clamp(1.0, 4.2);
        final starPaint = Paint()
          ..color = spec.irisGlowColor.withValues(
            alpha: (openFraction * 0.75).clamp(0.0, 0.85),
          )
          ..strokeWidth = (rx * 0.09).clamp(0.6, 1.4)
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          Offset(starPos.dx - starRadius, starPos.dy),
          Offset(starPos.dx + starRadius, starPos.dy),
          starPaint,
        );
        canvas.drawLine(
          Offset(starPos.dx, starPos.dy - starRadius),
          Offset(starPos.dx, starPos.dy + starRadius),
          starPaint,
        );
      }
    }

    // 2. Smooth eyelid closure & lash arc (renders blink AND wishing half-lid cleanly!)
    final blink = motion.blinkAmount;
    if (blink > 0.04) {
      final eyeRect = Rect.fromCenter(
        center: Offset(cx, cy),
        width: rx * 2.40,
        height: ry * 2.75,
      );
      final topY = cy - ry * 1.28;
      final closeY = topY + (ry * 2.34) * blink;

      canvas.save();
      // Almond clip prevents lid paint from protruding below the eye opening
      final clipRect = Rect.fromLTRB(
        eyeRect.left - rx * 0.12,
        topY - ry * 0.2,
        eyeRect.right + rx * 0.12,
        closeY + ry * 0.55,
      );
      canvas.clipRect(clipRect);

      final isHappyClosed =
          mood == AiCompanionAvatarMood.excited && blink > 0.65;
      final sag = isHappyClosed ? -ry * 0.35 * blink : ry * 0.28 * blink;

      final lidPath = Path()
        ..moveTo(eyeRect.left, topY)
        ..lineTo(eyeRect.right, topY)
        ..lineTo(eyeRect.right, closeY - ry * 0.16)
        ..quadraticBezierTo(cx, closeY + sag, eyeRect.left, closeY - ry * 0.14)
        ..close();

      final lidPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            spec.lidTopColor.withValues(alpha: 0.0),
            spec.lidTopColor.withValues(alpha: 0.92),
            spec.lidCreaseColor,
            spec.lidBottomColor,
          ],
          stops: const [0.0, 0.22, 0.65, 1.0],
        ).createShader(
          Rect.fromLTRB(eyeRect.left, topY, eyeRect.right, closeY + ry * 0.3),
        );

      canvas.drawPath(lidPath, lidPaint);

      // Crisp curved anime eyelash line
      final lashPath = Path()
        ..moveTo(
          cx - rx * (isLeft ? 1.02 : 0.96),
          closeY - ry * 0.16,
        )
        ..quadraticBezierTo(
          cx,
          closeY + sag,
          cx + rx * (isLeft ? 0.96 : 1.02),
          closeY - ry * 0.16,
        );
      canvas.drawPath(
        lashPath,
        Paint()
          ..color = spec.lashColor.withValues(alpha: (0.45 + 0.55 * blink).clamp(0.0, 1.0))
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = (ry * 0.34).clamp(1.1, 3.0),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _AiFacialExpressionPainter old) =>
      old.mood != mood ||
      old.motion.blinkAmount != motion.blinkAmount ||
      old.motion.pupilOffsetNorm != motion.pupilOffsetNorm ||
      old.progress != progress ||
      old.reactionProgress != reactionProgress ||
      old.spec != spec ||
      old.profile.id != profile.id;
}

class _AiInnerAtmospherePainter extends CustomPainter {
  final double progress;
  final AiCompanionAvatarMood mood;
  final Color primaryColor;
  final Color softColor;
  final Color moodColor;
  final double cornerRadius;
  final double shimmerSweep;
  final bool showParticles;
  final bool animate;
  final double reactionProgress;

  const _AiInnerAtmospherePainter({
    required this.progress,
    required this.mood,
    required this.primaryColor,
    required this.softColor,
    required this.moodColor,
    required this.cornerRadius,
    required this.shimmerSweep,
    required this.showParticles,
    required this.animate,
    required this.reactionProgress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rRect = RRect.fromRectAndRadius(rect, Radius.circular(cornerRadius));
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final radius = math.max(size.width, size.height) * 0.58;

    // 1. Subtle radial inner rim tint matching current mood
    final rimPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.transparent,
          Colors.transparent,
          moodColor.withValues(
            alpha: mood == AiCompanionAvatarMood.idle ? 0.14 : 0.24,
          ),
        ],
        stops: const [0.0, 0.72, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawRRect(rRect, rimPaint);

    // 2. Crystalline holographic light sweep gliding softly across the glass
    if (animate && shimmerSweep > -0.3 && shimmerSweep < 1.3) {
      final sweepCenter = Offset(
        size.width * shimmerSweep,
        size.height * (shimmerSweep * 0.85),
      );
      final bandWidth = size.width * 0.34;
      final beamPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.0),
            Colors.white.withValues(alpha: 0.08),
            moodColor.withValues(alpha: 0.06),
            Colors.white.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.44, 0.56, 1.0],
        ).createShader(
          Rect.fromCenter(
            center: sweepCenter,
            width: bandWidth * 2.4,
            height: bandWidth * 2.4,
          ),
        );
      canvas.drawRRect(rRect, beamPaint);
    }

    // 3. Delicate floating motes strictly along the outer dark margins
    if (showParticles && animate && size.width >= 48) {
      final moteCount =
          mood == AiCompanionAvatarMood.wishing ||
              mood == AiCompanionAvatarMood.excited
          ? 6
          : 4;
      for (int i = 0; i < moteCount; i++) {
        final seed = (i * 0.37) % 1.0;
        final driftY = ((progress * 1.0 + seed) % 1.0);
        final y = size.height * (0.94 - driftY * 0.88);
        final sideBase = (i.isEven ? 0.09 : 0.91) + ((seed - 0.5) * 0.06);
        final x = size.width * sideBase +
            math.sin((progress * math.pi * 2) + i * 1.4) * (size.width * 0.02);

        final fade = math.sin(driftY * math.pi).clamp(0.0, 1.0);
        final dotR = (size.width * 0.020).clamp(1.0, 2.6);

        if (mood == AiCompanionAvatarMood.wishing && i % 2 == 0) {
          _drawTinyHeart(
            canvas,
            Offset(x, y),
            dotR * 1.5,
            softColor.withValues(alpha: 0.72 * fade),
          );
        } else {
          canvas.drawCircle(
            Offset(x, y),
            dotR,
            Paint()
              ..color = (i.isEven ? softColor : moodColor)
                  .withValues(alpha: 0.68 * fade),
          );
        }
      }
    }

    // 4. Tap / mood-switch flash wave
    if (reactionProgress > 0.0 && reactionProgress < 0.7) {
      final wave = reactionProgress / 0.7;
      final wavePaint = Paint()
        ..color = softColor.withValues(alpha: (1.0 - wave) * 0.36)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (size.width * 0.04 * (1.0 - wave)).clamp(0.8, 2.8);
      canvas.drawCircle(center, radius * (0.32 + 0.55 * wave), wavePaint);
    }
  }

  void _drawTinyHeart(Canvas canvas, Offset c, double s, Color color) {
    final path = Path()
      ..moveTo(c.dx, c.dy + s * 0.65)
      ..cubicTo(
        c.dx - s * 1.1,
        c.dy - s * 0.1,
        c.dx - s * 0.6,
        c.dy - s * 0.9,
        c.dx,
        c.dy - s * 0.35,
      )
      ..cubicTo(
        c.dx + s * 0.6,
        c.dy - s * 0.9,
        c.dx + s * 1.1,
        c.dy - s * 0.1,
        c.dx,
        c.dy + s * 0.65,
      );
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _AiInnerAtmospherePainter old) => true;
}

class _AiSweepRingPainter extends CustomPainter {
  final double progress;
  final Color primaryColor;
  final Color softColor;
  final Color moodColor;
  final AiCompanionAvatarMood mood;
  final double borderWidth;
  final double cornerRadius;
  final double reactionProgress;

  const _AiSweepRingPainter({
    required this.progress,
    required this.primaryColor,
    required this.softColor,
    required this.moodColor,
    required this.mood,
    required this.borderWidth,
    required this.cornerRadius,
    required this.reactionProgress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final inset = borderWidth * 0.5;
    final rect = Rect.fromLTWH(
      inset,
      inset,
      math.max(1.0, size.width - borderWidth),
      math.max(1.0, size.height - borderWidth),
    );
    final rRect = RRect.fromRectAndRadius(rect, Radius.circular(cornerRadius));

    final angle = progress * math.pi * 2;
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth =
          borderWidth +
          (reactionProgress > 0 ? 0.6 * (1.0 - reactionProgress) : 0.0)
      ..shader = SweepGradient(
        transform: GradientRotation(angle),
        colors: [
          primaryColor.withValues(alpha: 0.72),
          softColor,
          Colors.white.withValues(alpha: 0.95),
          moodColor,
          primaryColor.withValues(alpha: 0.72),
        ],
        stops: const [0.0, 0.32, 0.45, 0.64, 1.0],
      ).createShader(rect);

    canvas.drawRRect(rRect, ringPaint);
  }

  @override
  bool shouldRepaint(covariant _AiSweepRingPainter old) => true;
}
