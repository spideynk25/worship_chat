import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/widgets/aura_elixiria_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/core_supreme_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/cylinder_crown_painter.dart';
import 'package:worship_chat/features/group/widgets/dark_angel_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/demi_goddess_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/elfwitch_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/enchantress_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/first_born_princess_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/goddess_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/golden_blossom_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/mystique_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/queen_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/second_born_princess_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/supreme_goddess_3d_crown.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_compositor.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';
import 'package:worship_chat/features/group/widgets/family_crest_3d.dart';
import 'package:worship_chat/features/group/widgets/third_born_princess_3d_crown.dart';

/// Set to true if dragging feels like it rotates the crown the wrong way.
const bool kFlipTurntable = false;

/// Loads and caches the pre-rendered turntable frames of a crown.
class CrownTurntableCache {
  static const int frameCount = 36; // must match FRAMES in render_crowns.py
  static const int decodeWidth = 320;
  static const int maxCachedCrowns = 3;

  static final Map<String, List<ui.Image?>> _frames = {};
  static final Map<String, List<VoidCallback>> _listeners = {};
  static final Set<String> _loading = {};
  static final Set<String> _missing = {};
  static final List<String> _order = [];

  /// assets/emojis/queen.png -> "queen"
  static String keyFromAsset(String asset) {
    final file = asset.split('/').last;
    final dot = file.lastIndexOf('.');
    return dot == -1 ? file : file.substring(0, dot);
  }

  static String framePath(String key, int i) =>
      'assets/crowns/$key/${key}_${i.toString().padLeft(2, '0')}.png';

  static bool isReady(String key) {
    final f = _frames[key];
    return f != null && !f.any((e) => e == null);
  }

  static void clear() {
    _frames.clear();
    _listeners.clear();
    _loading.clear();
    _missing.clear();
    _order.clear();
    CrownWithFamily3dModel.clearCache();
  }

  static List<ui.Image?>? framesFor(String key) =>
      isReady(key) ? _frames[key] : null;

  static void load(BuildContext context, String key, VoidCallback onUpdate) {
    if (isReady(key) || _missing.contains(key)) {
      onUpdate();
      return;
    }
    _listeners.putIfAbsent(key, () => []).add(onUpdate);
    if (!_loading.add(key)) return;

    final frames = List<ui.Image?>.filled(frameCount, null);
    _frames[key] = frames;
    _order.remove(key);
    _order.add(key);
    while (_order.length > maxCachedCrowns) {
      final old = _order.removeAt(0);
      _frames.remove(old); // let GC free it (may still be painting)
    }

    var done = 0;
    var failed = false;
    final config = createLocalImageConfiguration(context);

    void finish() {
      _loading.remove(key);
      final cbs = _listeners.remove(key) ?? [];
      for (final cb in cbs) {
        cb();
      }
    }

    for (int i = 0; i < frameCount; i++) {
      final stream = ResizeImage(
        AssetImage(framePath(key, i)),
        width: decodeWidth,
        allowUpscaling: false,
      ).resolve(config);

      ImageStreamListener? l;
      l = ImageStreamListener(
        (info, _) {
          frames[i] = info.image;
          stream.removeListener(l!);
          done++;
          if (done == frameCount && !failed) finish();
        },
        onError: (e, s) {
          stream.removeListener(l!);
          if (!failed) {
            failed = true;
            _missing.add(key);
            _frames.remove(key);
            finish();
          }
        },
      );
      stream.addListener(l);
    }
  }
}

/// Picks (and cross-fades) the pre-rendered frames for the current yaw.
class TurntableCrownPainter extends CustomPainter {
  final List<ui.Image?> frames;
  final double yaw;
  final Color glowColor;
  final bool enableShadow;

  const TurntableCrownPainter({
    required this.frames,
    required this.yaw,
    required this.glowColor,
    this.enableShadow = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, cx = w / 2, cy = h / 2;

    if (enableShadow) {
      // Floor shadow
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx, cy + h * 0.40),
          width: w * 0.70,
          height: w * 0.16,
        ),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.45)
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            (w * 0.046).clamp(1.5, 12.0),
          ),
      );
    }

    // Soft aura
    final auraRect = Rect.fromCenter(
      center: Offset(cx, enableShadow ? (cy + h * 0.05) : cy),
      width: w,
      height: h * 0.85,
    );
    canvas.drawOval(
      auraRect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            glowColor.withValues(alpha: 0.15),
            glowColor.withValues(alpha: 0.03),
            Colors.transparent,
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(auraRect),
    );

    final n = frames.length;
    final a = kFlipTurntable ? -yaw : yaw;
    final turns = a / (math.pi * 2);
    final f = (turns - turns.floorToDouble()) * n;
    final i0 = f.floor() % n;
    final i1 = (i0 + 1) % n;
    final t = f - f.floor();

    final dest = Rect.fromCenter(
      center: Offset(cx, cy - h * 0.02),
      width: w * 0.92,
      height: h * 0.92,
    );

    void draw(ui.Image? img, double opacity) {
      if (img == null) return;
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        dest,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Colors.white.withValues(alpha: opacity),
      );
    }

    draw(frames[i0], 1.0);
    if (t > 0.02) draw(frames[i1], t);
  }

  @override
  bool shouldRepaint(covariant TurntableCrownPainter old) =>
      old.yaw != yaw ||
      old.frames != frames ||
      old.glowColor != glowColor ||
      old.enableShadow != enableShadow;
}

/// Returns true when [assetPath] refers to the Aura Elixiria royal crown.
bool isAuraElixiriaCrownAsset(String assetPath) {
  final lower = CrownTurntableCache.keyFromAsset(assetPath).toLowerCase();
  return lower == 'aura_elixiria' || lower == 'aura_elixeria';
}

/// Returns true when [assetPath] refers to the Core Supreme Goddess crown.
bool isCoreSupremeCrownAsset(String assetPath) {
  final lower = CrownTurntableCache.keyFromAsset(assetPath).toLowerCase();
  return lower == 'core_supreme';
}

/// Returns true when [assetPath] refers to the Supreme Goddess crown.
bool isSupremeGoddessCrownAsset(String assetPath) {
  final lower = CrownTurntableCache.keyFromAsset(assetPath).toLowerCase();
  return lower == 'supreme_goddess';
}

/// Returns true when [assetPath] refers to the Golden Blossom Goddess crown.
bool isGoldenBlossomCrownAsset(String assetPath) {
  final lower = CrownTurntableCache.keyFromAsset(assetPath).toLowerCase();
  return lower == 'golden_blossom';
}

/// Returns true when [assetPath] refers to the Goddess crown.
bool isGoddessCrownAsset(String assetPath) {
  final lower = CrownTurntableCache.keyFromAsset(assetPath).toLowerCase();
  return lower == 'goddess';
}

/// Returns true when [assetPath] refers to the Demi Goddess crown.
bool isDemiGoddessCrownAsset(String assetPath) {
  final lower = CrownTurntableCache.keyFromAsset(assetPath).toLowerCase();
  return lower == 'demi_goddess';
}

/// Returns true when [assetPath] refers to the Dark Angel crown.
bool isDarkAngelCrownAsset(String assetPath) {
  final lower = CrownTurntableCache.keyFromAsset(assetPath).toLowerCase();
  return lower == 'dark_angel';
}

/// Returns true when [assetPath] refers to the Queen Imperial crown.
bool isQueenCrownAsset(String assetPath) {
  final lower = CrownTurntableCache.keyFromAsset(assetPath).toLowerCase();
  return lower == 'queen';
}

/// Returns true when [assetPath] refers to the Elfwitch crown.
bool isElfwitchCrownAsset(String assetPath) {
  final lower = CrownTurntableCache.keyFromAsset(assetPath).toLowerCase();
  return lower == 'elfwitch';
}

/// Returns true when [assetPath] refers to the Mystique crown.
bool isMystiqueCrownAsset(String assetPath) {
  final lower = CrownTurntableCache.keyFromAsset(assetPath).toLowerCase();
  return lower == 'mystique';
}

/// Returns true when [assetPath] refers to the Enchantress crown.
bool isEnchantressCrownAsset(String assetPath) {
  final lower = CrownTurntableCache.keyFromAsset(assetPath).toLowerCase();
  return lower == 'enchantress';
}

/// Returns true when [assetPath] refers to the First Born Princess crown.
bool isFirstBornPrincessCrownAsset(String assetPath) {
  final lower = CrownTurntableCache.keyFromAsset(assetPath).toLowerCase();
  return lower == 'first_born_princess';
}

/// Returns true when [assetPath] refers to the Second Born Princess crown.
bool isSecondBornPrincessCrownAsset(String assetPath) {
  final lower = CrownTurntableCache.keyFromAsset(assetPath).toLowerCase();
  return lower == 'second_born_princess';
}

/// Returns true when [assetPath] refers to the Third Born Princess crown.
bool isThirdBornPrincessCrownAsset(String assetPath) {
  final lower = CrownTurntableCache.keyFromAsset(assetPath).toLowerCase();
  return lower == 'third_born_princess';
}

/// Returns true when [assetPath] represents one of the 14 Royal House Crests.
bool isFamilyCrestAsset(String assetPath) =>
    FamilyCrest3dModel.isFamilyCrestAsset(assetPath);

/// Resolves the baked real-time 3D mesh for any of the 14 rank crowns or
/// 14 Royal Family Crests, or null if not backed by a parametric 3D CAD mesh.
CrownMesh3dData? _resolveBaseCrown3dMesh(String assetPath) {
  if (isAuraElixiriaCrownAsset(assetPath)) return AuraElixiria3dModel.mesh;
  if (isCoreSupremeCrownAsset(assetPath)) return CoreSupreme3dModel.mesh;
  if (isSupremeGoddessCrownAsset(assetPath)) return SupremeGoddess3dModel.mesh;
  if (isGoldenBlossomCrownAsset(assetPath)) return GoldenBlossom3dModel.mesh;
  if (isGoddessCrownAsset(assetPath)) return Goddess3dModel.mesh;
  if (isDemiGoddessCrownAsset(assetPath)) return DemiGoddess3dModel.mesh;
  if (isDarkAngelCrownAsset(assetPath)) return DarkAngel3dModel.mesh;
  if (isQueenCrownAsset(assetPath)) return Queen3dModel.mesh;
  if (isElfwitchCrownAsset(assetPath)) return Elfwitch3dModel.mesh;
  if (isMystiqueCrownAsset(assetPath)) return Mystique3dModel.mesh;
  if (isEnchantressCrownAsset(assetPath)) return Enchantress3dModel.mesh;
  if (isFirstBornPrincessCrownAsset(assetPath)) {
    return FirstBornPrincess3dModel.mesh;
  }
  if (isSecondBornPrincessCrownAsset(assetPath)) {
    return SecondBornPrincess3dModel.mesh;
  }
  if (isThirdBornPrincessCrownAsset(assetPath)) {
    return ThirdBornPrincess3dModel.mesh;
  }
  return null;
}

/// Resolves the baked real-time 3D mesh for any of the 14 rank crowns or
/// 14 Royal Family Crests, optionally fusing a matching [family] crest inlay
/// onto the front centerpiece of a rank crown, or null if unsupported.
CrownMesh3dData? resolveCrown3dMesh(String assetPath, {String? family}) {
  final baseRankMesh = _resolveBaseCrown3dMesh(assetPath);
  if (baseRankMesh != null) {
    if (family != null) {
      return CrownWithFamily3dModel.compose(
            crownAssetPath: assetPath,
            baseCrownMesh: baseRankMesh,
            family: family,
          ) ??
          baseRankMesh;
    }
    return baseRankMesh;
  }
  return FamilyCrest3dModel.meshForAsset(assetPath);
}

/// Returns true for any crown or family crest backed by a full real-time 3D
/// multi-part mesh.
bool hasReal3dMeshCrown(String assetPath) =>
    isAuraElixiriaCrownAsset(assetPath) ||
    isCoreSupremeCrownAsset(assetPath) ||
    isSupremeGoddessCrownAsset(assetPath) ||
    isGoldenBlossomCrownAsset(assetPath) ||
    isGoddessCrownAsset(assetPath) ||
    isDemiGoddessCrownAsset(assetPath) ||
    isDarkAngelCrownAsset(assetPath) ||
    isQueenCrownAsset(assetPath) ||
    isElfwitchCrownAsset(assetPath) ||
    isMystiqueCrownAsset(assetPath) ||
    isEnchantressCrownAsset(assetPath) ||
    isFirstBornPrincessCrownAsset(assetPath) ||
    isSecondBornPrincessCrownAsset(assetPath) ||
    isThirdBornPrincessCrownAsset(assetPath) ||
    isFamilyCrestAsset(assetPath);

/// Real 3D mesh model when supported for this crown or family crest,
/// pre-rendered frames if present, or the universal cylinder painter fallback.
CustomPainter buildCrownPainter({
  required String assetPath,
  String? family,
  ui.Image? frontImage,
  ui.Image? profileImage,
  ui.Image? rearImage,
  required double yaw,
  required double pitch,
  required Color glowColor,
  bool enableShadow = true,
  double zoom = 1.0,
  bool wireframeOverlay = false,
  CrownLightingPreset3d lightingPreset = CrownLightingPreset3d.royalGold,
}) {
  final familySpec = FamilyCrest3dModel.specForAsset(assetPath);
  if (familySpec != null) {
    return FamilyCrest3dPainter(
      spec: familySpec,
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
      lightingPreset: lightingPreset,
    );
  }
  if (family != null && CrownFamilyMountSpec3d.isRankCrownAsset(assetPath)) {
    final baseMesh = _resolveBaseCrown3dMesh(assetPath);
    final composed = CrownWithFamily3dModel.compose(
      crownAssetPath: assetPath,
      baseCrownMesh: baseMesh,
      family: family,
    );
    if (composed != null) {
      return CrownMesh3dPainter(
        mesh: composed,
        yaw: yaw,
        pitch: pitch,
        glowColor: glowColor,
        enableShadow: enableShadow,
        zoom: zoom,
        wireframeOverlay: wireframeOverlay,
        lightingPreset: lightingPreset,
      );
    }
  }
  if (lightingPreset != CrownLightingPreset3d.royalGold) {
    final mesh = resolveCrown3dMesh(assetPath);
    if (mesh != null) {
      return CrownMesh3dPainter(
        mesh: mesh,
        yaw: yaw,
        pitch: pitch,
        glowColor: glowColor,
        enableShadow: enableShadow,
        zoom: zoom,
        wireframeOverlay: wireframeOverlay,
        lightingPreset: lightingPreset,
      );
    }
  }
  if (isAuraElixiriaCrownAsset(assetPath)) {
    return AuraElixiria3dCrownPainter(
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }
  if (isCoreSupremeCrownAsset(assetPath)) {
    return CoreSupreme3dCrownPainter(
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }
  if (isSupremeGoddessCrownAsset(assetPath)) {
    return SupremeGoddess3dCrownPainter(
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }
  if (isGoldenBlossomCrownAsset(assetPath)) {
    return GoldenBlossom3dCrownPainter(
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }
  if (isGoddessCrownAsset(assetPath)) {
    return Goddess3dCrownPainter(
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }
  if (isDemiGoddessCrownAsset(assetPath)) {
    return DemiGoddess3dCrownPainter(
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }
  if (isDarkAngelCrownAsset(assetPath)) {
    return DarkAngel3dCrownPainter(
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }
  if (isQueenCrownAsset(assetPath)) {
    return Queen3dCrownPainter(
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }
  if (isElfwitchCrownAsset(assetPath)) {
    return Elfwitch3dCrownPainter(
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }
  if (isMystiqueCrownAsset(assetPath)) {
    return Mystique3dCrownPainter(
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }
  if (isEnchantressCrownAsset(assetPath)) {
    return Enchantress3dCrownPainter(
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }
  if (isFirstBornPrincessCrownAsset(assetPath)) {
    return FirstBornPrincess3dCrownPainter(
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }
  if (isSecondBornPrincessCrownAsset(assetPath)) {
    return SecondBornPrincess3dCrownPainter(
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }
  if (isThirdBornPrincessCrownAsset(assetPath)) {
    return ThirdBornPrincess3dCrownPainter(
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }
  final key = CrownTurntableCache.keyFromAsset(assetPath);
  final frames = CrownTurntableCache.framesFor(key);
  if (frames != null) {
    return TurntableCrownPainter(
      frames: frames,
      yaw: yaw,
      glowColor: glowColor,
      enableShadow: enableShadow,
    );
  }
  final isQueenImperial = assetPath.toLowerCase().contains('queen.png');
  return CylinderCrownPainter(
    frontImage: frontImage!,
    profileImage: profileImage,
    rearImage: rearImage,
    yaw: yaw,
    pitch: pitch,
    glowColor: glowColor,
    hasVelvet: isQueenImperial,
    enableShadow: enableShadow,
  );
}