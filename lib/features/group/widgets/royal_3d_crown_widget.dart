import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/common/widgets/ai_companion_bottom_sheet.dart';
import 'package:worship_chat/features/group/utils/queendom_emblem_helper.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_compositor.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';
import 'package:worship_chat/features/group/widgets/crown_turntable.dart';
import 'package:worship_chat/features/group/widgets/family_crest_3d.dart';
import 'package:worship_chat/models/group.dart';

/// In-memory cache for decoded crown [ui.Image]s (front + optional rear).
class CrownImageCache {
  static final Map<String, ui.Image> _cache = {};
  static final Map<String, List<VoidCallback>> _listeners = {};

  static ui.Image? get(String assetPath) => _cache[assetPath];

  static void clear() {
    _cache.clear();
    _listeners.clear();
  }

  /// e.g. assets/emojis/queen.png -> assets/emojis/queen_rear.png
  static String? getRearPath(String frontPath) {
    final dot = frontPath.lastIndexOf('.');
    if (dot == -1) return null;
    return '${frontPath.substring(0, dot)}_rear${frontPath.substring(dot)}';
  }

  /// e.g. assets/emojis/aura_elixiria.png -> assets/emojis/aura_elixiria_profile.png
  static String? getProfilePath(String frontPath) {
    final dot = frontPath.lastIndexOf('.');
    if (dot == -1) return null;
    return '${frontPath.substring(0, dot)}_profile${frontPath.substring(dot)}';
  }

  static void load(
    BuildContext context,
    String assetPath,
    VoidCallback onLoaded,
  ) {
    if (_cache.containsKey(assetPath)) {
      onLoaded();
      return;
    }

    _listeners.putIfAbsent(assetPath, () => []).add(onLoaded);
    if (_listeners[assetPath]!.length > 1) return;

    // Decode at max 768px wide: sharper downscaling + less memory.
    final imageProvider = ResizeImage(
      AssetImage(assetPath),
      width: 768,
      allowUpscaling: false,
    );
    final stream = imageProvider.resolve(createLocalImageConfiguration(context));
    ImageStreamListener? listener;
    listener = ImageStreamListener(
      (ImageInfo info, bool syncCall) {
        _cache[assetPath] = info.image;
        final callbacks = _listeners.remove(assetPath) ?? [];
        for (final cb in callbacks) {
          cb();
        }
        stream.removeListener(listener!);
      },
      onError: (err, stack) {
        _listeners.remove(assetPath);
        stream.removeListener(listener!);
      },
    );
    stream.addListener(listener);
  }

  /// Preloads the front image, optional profile & rear views, and the
  /// pre-rendered 3D turntable frames (if they exist).
  static void loadSuite(
    BuildContext context,
    String frontPath,
    VoidCallback onLoaded,
  ) {
    load(context, frontPath, onLoaded);
    final profile = getProfilePath(frontPath);
    if (profile != null) {
      load(context, profile, onLoaded);
    }
    final rear = getRearPath(frontPath);
    if (rear != null) {
      load(context, rear, onLoaded);
    }
    CrownTurntableCache.load(
      context,
      CrownTurntableCache.keyFromAsset(frontPath),
      onLoaded,
    );
  }
}

/// Interactive volumetric 3D royal crown.
///
/// - If pre-rendered 3D turntable frames exist for the crown
///   (`assets/crowns/[name]/[name]_00..35.png`) they are used: real back,
///   real depth, real detail.
/// - Otherwise falls back to the cylinder-wrapped painter.
/// - Touch / hover tilt, idle floating sway, tap-to-inspect vault.
class Royal3dCrownWidget extends StatefulWidget {
  final String? position;
  final String? emoji;
  final String? assetPath;
  final String? family;
  final String? title;
  final String? subtitle;
  final String? groupId;
  final double size;
  final Widget? fallback;
  final bool interactive;
  final bool? enableDragTilt;
  final bool idleFloating;
  final bool enableGlint;
  final bool enableShadow;
  final bool enableInspect;
  final Color? glowColor;
  final VoidCallback? onTap;
  final CrownLightingPreset3d lightingPreset;
  final int celebrationTrigger;

  const Royal3dCrownWidget({
    super.key,
    this.position,
    this.emoji,
    this.assetPath,
    this.family,
    this.title,
    this.subtitle,
    this.groupId,
    this.size = 48.0,
    this.fallback,
    this.interactive = true,
    this.enableDragTilt,
    this.idleFloating = true,
    this.enableGlint = false,
    this.enableShadow = true,
    this.enableInspect = true,
    this.glowColor,
    this.onTap,
    this.lightingPreset = CrownLightingPreset3d.royalGold,
    this.celebrationTrigger = 0,
  });

  @override
  State<Royal3dCrownWidget> createState() => _Royal3dCrownWidgetState();

  static void showVault({
    required BuildContext context,
    String? position,
    String? emoji,
    String? assetPath,
    String? family,
    String? title,
    String? subtitle,
    String? groupId,
    Color? glowColor,
    CrownLightingPreset3d initialLighting = CrownLightingPreset3d.royalGold,
  }) {
    final asset = assetPath ??
        QueendomEmblemHelper.getAsset(position: position, emoji: emoji);
    if (asset == null) return;
    final familySpec = FamilyCrest3dModel.specForAsset(asset);
    final resolvedFamily = familySpec == null
        ? CrownFamilyMountSpec3d.resolveFamily(family)?.familyName
        : null;
    final cleanPos = position?.trim();
    final defaultTitle = familySpec?.title ??
        (resolvedFamily != null && cleanPos != null && cleanPos.isNotEmpty
            ? '$resolvedFamily $cleanPos'
            : (cleanPos != null && cleanPos.isNotEmpty ? cleanPos : null)) ??
        'Royal Crown';
    final resolvedTitle = title ?? defaultTitle;
    final resolvedGlow = glowColor ?? familySpec?.accentColor;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _RoyalCrownInspectSheet(
        assetPath: asset,
        title: resolvedTitle,
        subtitle: subtitle,
        position: position,
        groupId: groupId,
        emoji: emoji,
        glowColor: resolvedGlow,
        initialLighting: initialLighting,
        initialFamily: resolvedFamily,
      ),
    );
  }
}

class _Royal3dCrownWidgetState extends State<Royal3dCrownWidget>
    with TickerProviderStateMixin {
  late final AnimationController _idleController;
  late final AnimationController _springController;
  late final AnimationController _pulseController;
  late final AnimationController _coronationController;

  double _dragTiltX = 0.0; // yaw   (-1.2 .. 1.2)
  double _dragTiltY = 0.0; // pitch (-1.2 .. 1.2)
  double _releasedTiltX = 0.0;
  double _releasedTiltY = 0.0;
  bool _isInteracting = false;
  String? _loadedAsset;

  @override
  void initState() {
    super.initState();
    _idleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3400),
    );
    if (widget.idleFloating) {
      _idleController.repeat();
    }

    _springController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );

    _coronationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
  }

  @override
  void reassemble() {
    super.reassemble();
    CrownImageCache.clear();
    CrownTurntableCache.clear();
    _loadedAsset = null;
    _resolveImage();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveImage();
  }

  @override
  void didUpdateWidget(covariant Royal3dCrownWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assetPath != widget.assetPath ||
        oldWidget.position != widget.position ||
        oldWidget.emoji != widget.emoji) {
      _resolveImage();
    }
    if (oldWidget.idleFloating != widget.idleFloating) {
      if (widget.idleFloating) {
        if (!_idleController.isAnimating) _idleController.repeat();
      } else {
        _idleController.stop();
      }
    }
    if (widget.celebrationTrigger > oldWidget.celebrationTrigger) {
      _coronationController.forward(from: 0.0);
    }
  }

  String? _asset() =>
      widget.assetPath ??
      QueendomEmblemHelper.getAsset(
        position: widget.position,
        emoji: widget.emoji,
      );

  void _resolveImage() {
    final asset = _asset();
    if (asset != null && asset != _loadedAsset) {
      _loadedAsset = asset;
      if (widget.size >= 40.0) {
        CrownImageCache.loadSuite(context, asset, () {
          if (mounted) setState(() {});
        });
      } else {
        CrownImageCache.load(context, asset, () {
          if (mounted) setState(() {});
        });
      }
    }
  }

  @override
  void dispose() {
    _idleController.dispose();
    _springController.dispose();
    _pulseController.dispose();
    _coronationController.dispose();
    super.dispose();
  }

  void _onPanStart(DragStartDetails details) {
    if (!widget.interactive) return;
    setState(() {
      _isInteracting = true;
      _springController.stop();
    });
    _updateTilt(details.localPosition);
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (!widget.interactive) return;
    _updateTilt(details.localPosition);
  }

  void _onPanEnd(DragEndDetails details) {
    if (!widget.interactive) return;
    _releasedTiltX = _dragTiltX;
    _releasedTiltY = _dragTiltY;
    setState(() => _isInteracting = false);
    _springController.forward(from: 0.0);
  }

  void _onHover(PointerEvent event) {
    if (!widget.interactive) return;
    setState(() {
      _isInteracting = true;
      _springController.stop();
    });
    _updateTilt(event.localPosition);
  }

  void _onExit(PointerEvent event) {
    if (!widget.interactive) return;
    _releasedTiltX = _dragTiltX;
    _releasedTiltY = _dragTiltY;
    setState(() => _isInteracting = false);
    _springController.forward(from: 0.0);
  }

  void _updateTilt(Offset localPosition) {
    final half = widget.size / 2.0;
    if (half <= 0) return;
    final nx = ((localPosition.dx - half) / half).clamp(-1.2, 1.2);
    final ny = ((localPosition.dy - half) / half).clamp(-1.2, 1.2);
    setState(() {
      _dragTiltX = nx;
      _dragTiltY = ny;
    });
  }

  void _handleTap() {
    _pulseController.forward(from: 0.0);
    if (widget.onTap != null) {
      widget.onTap!();
    } else if (widget.enableInspect) {
      final asset = _asset();
      if (asset == null) return;
      Royal3dCrownWidget.showVault(
        context: context,
        position: widget.position,
        emoji: widget.emoji,
        assetPath: asset,
        family: widget.family,
        title: widget.title,
        subtitle: widget.subtitle,
        groupId: widget.groupId,
        glowColor: widget.glowColor,
        initialLighting: widget.lightingPreset,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final asset = _asset();

    if (asset == null) {
      return widget.fallback ?? const SizedBox.shrink();
    }

    final cachedUiImage = CrownImageCache.get(asset);
    final profileAsset = CrownImageCache.getProfilePath(asset);
    final profileImage =
        profileAsset != null ? CrownImageCache.get(profileAsset) : null;
    final rearAsset = CrownImageCache.getRearPath(asset);
    final rearImage = rearAsset != null ? CrownImageCache.get(rearAsset) : null;
    final effectiveGlow = widget.glowColor ?? const Color(0xFFE5A93C);

    return AnimatedBuilder(
      animation: Listenable.merge([
        _idleController,
        _springController,
        _pulseController,
        _coronationController,
      ]),
      builder: (context, child) {
        double currentX;
        double currentY;

        if (_isInteracting) {
          currentX = _dragTiltX;
          currentY = _dragTiltY;
        } else {
          final springProgress =
              Curves.elasticOut.transform(_springController.value);
          final springX =
              ui.lerpDouble(_releasedTiltX, 0.0, springProgress) ?? 0.0;
          final springY =
              ui.lerpDouble(_releasedTiltY, 0.0, springProgress) ?? 0.0;

          if (widget.idleFloating) {
            final t = _idleController.value * math.pi * 2;
            currentX = springX + math.sin(t) * 0.16;
            currentY = springY + math.cos(t * 0.8) * 0.10;
          } else {
            currentX = springX;
            currentY = springY;
          }
        }

        // Tap pulse: 1.0 -> 0.94 -> 1.05 -> 1.0
        double tapScale = 1.0;
        if (_pulseController.isAnimating) {
          final p = _pulseController.value;
          if (p < 0.3) {
            tapScale = 1.0 - (p / 0.3) * 0.06;
          } else if (p < 0.7) {
            tapScale = 0.94 + ((p - 0.3) / 0.4) * 0.11;
          } else {
            tapScale = 1.05 - ((p - 0.7) / 0.3) * 0.05;
          }
        }

        final has3dMesh = hasReal3dMeshCrown(asset);
        final isStaticCompactBadge = widget.size <= 32.0 &&
            !widget.idleFloating &&
            !_isInteracting &&
            !_springController.isAnimating &&
            !_pulseController.isAnimating &&
            !_coronationController.isAnimating;
        final coronationSpin = _coronationController.isAnimating
            ? Curves.easeInOutCubic.transform(_coronationController.value) *
                math.pi *
                2.0
            : 0.0;
        final yawAngle = currentX * (has3dMesh ? 0.62 : 0.52) + coronationSpin;
        final pitchAngle = -currentY * 0.34 - (has3dMesh ? 0.16 : 0.0);

        final canvasFamily = widget.size >= 40.0 ? widget.family : null;
        final Widget crownDisplay;
        if (!isStaticCompactBadge && (has3dMesh || cachedUiImage != null)) {
          crownDisplay = RepaintBoundary(
            child: CustomPaint(
              size: Size(widget.size, widget.size),
              painter: buildCrownPainter(
                assetPath: asset,
                family: canvasFamily,
                frontImage: cachedUiImage,
                profileImage: profileImage,
                rearImage: rearImage,
                yaw: yawAngle,
                pitch: pitchAngle,
                glowColor: effectiveGlow,
                enableShadow: widget.enableShadow,
                lightingPreset: widget.lightingPreset,
              ),
            ),
          );
        } else {
          crownDisplay = Image.asset(
            asset,
            width: widget.size,
            height: widget.size,
            cacheWidth: (widget.size * 3).round().clamp(48, 256),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) =>
                widget.fallback ?? const SizedBox.shrink(),
          );
        }

        final transformed = Transform(
          transform: Matrix4.diagonal3Values(tapScale, tapScale, tapScale),
          alignment: Alignment.center,
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: crownDisplay,
          ),
        );

        if (!widget.interactive) return transformed;

        final allowDragTilt = widget.enableDragTilt ?? (widget.size >= 40.0);
        final canTap = widget.onTap != null || widget.enableInspect;

        if (!allowDragTilt) {
          if (!canTap) return transformed;
          return MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _handleTap,
              child: transformed,
            ),
          );
        }

        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onHover: _onHover,
          onExit: _onExit,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: _onPanStart,
            onPanUpdate: _onPanUpdate,
            onPanEnd: _onPanEnd,
            onTap: _handleTap,
            child: transformed,
          ),
        );
      },
    );
  }
}

/// Interactive 360° 3D turntable / drag-orbit viewport and controls shared by
/// both the Vault inspection sheet and the inline [MistressGroupCrownCard].
class Royal3dCrownStage extends StatefulWidget {
  final String assetPath;
  final String? family;
  final Color? glowColor;
  final double viewportHeight;
  final CrownLightingPreset3d initialLighting;

  const Royal3dCrownStage({
    super.key,
    required this.assetPath,
    this.family,
    this.glowColor,
    this.viewportHeight = 235,
    this.initialLighting = CrownLightingPreset3d.royalGold,
  });

  @override
  State<Royal3dCrownStage> createState() => _Royal3dCrownStageState();
}

class _Royal3dCrownStageState extends State<Royal3dCrownStage>
    with TickerProviderStateMixin {
  late final AnimationController _turntableController;
  late final AnimationController _inertiaController;
  late final AnimationController _coronationController;
  double _manualRotX = -0.22; // pitch: slight elevated showroom angle
  double _manualRotY = 0.0; // yaw
  double _zoom = 1.0;
  double _baseZoom = 1.0;
  double _velYaw = 0.0;
  double _velPitch = 0.0;
  double _lastInertiaTick = 0.0;
  bool _isDragging = false;
  bool _autoTurntable = true;
  bool _wireframeOverlay = false;

  @override
  void initState() {
    super.initState();
    _turntableController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();
    _inertiaController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..addListener(_onInertiaTick);
    _coronationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..addListener(() => setState(() {}));
  }

  void _onInertiaTick() {
    final t = _inertiaController.value;
    final dt = (t - _lastInertiaTick).clamp(0.0, 0.1);
    _lastInertiaTick = t;
    if (dt <= 0) return;
    final decay = math.pow(1.0 - t, 1.8).toDouble();
    setState(() {
      _manualRotY += _velYaw * dt * decay;
      _manualRotX = (_manualRotX - _velPitch * dt * decay).clamp(-0.95, 0.72);
    });
  }

  @override
  void reassemble() {
    super.reassemble();
    CrownImageCache.clear();
    CrownTurntableCache.clear();
    CrownImageCache.loadSuite(context, widget.assetPath, () {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    CrownImageCache.loadSuite(context, widget.assetPath, () {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant Royal3dCrownStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assetPath != widget.assetPath) {
      CrownImageCache.loadSuite(context, widget.assetPath, () {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _coronationController.dispose();
    _inertiaController.dispose();
    _turntableController.dispose();
    super.dispose();
  }

  void _triggerCoronationSpin() {
    _inertiaController.stop();
    setState(() {
      _autoTurntable = false;
    });
    _coronationController.forward(from: 0.0);
  }

  void _setPresetAngle(double targetYaw, double targetPitch) {
    _inertiaController.stop();
    setState(() {
      _autoTurntable = false;
      _manualRotY = targetYaw;
      _manualRotX = targetPitch;
    });
  }

  @override
  Widget build(BuildContext context) {
    final effectiveColor = widget.glowColor ?? const Color(0xFFE5A93C);
    final familySpec = FamilyCrest3dModel.specForAsset(widget.assetPath);
    final isFamilyCrest = familySpec != null;
    final fixedFamily = isFamilyCrest
        ? null
        : CrownFamilyMountSpec3d.resolveFamily(widget.family)?.familyName;
    final isMeshModel = hasReal3dMeshCrown(widget.assetPath);
    final cachedImage = CrownImageCache.get(widget.assetPath);
    final profileAsset = CrownImageCache.getProfilePath(widget.assetPath);
    final profileImage =
        profileAsset != null ? CrownImageCache.get(profileAsset) : null;
    final rearAsset = CrownImageCache.getRearPath(widget.assetPath);
    final rearImage = rearAsset != null ? CrownImageCache.get(rearAsset) : null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Listener(
          onPointerSignal: (event) {
            if (event is PointerScrollEvent && isMeshModel) {
              setState(() {
                _zoom = (_zoom - event.scrollDelta.dy * 0.0018).clamp(0.75, 1.80);
              });
            }
          },
          child: GestureDetector(
            onDoubleTap: isMeshModel
                ? () {
                    _inertiaController.stop();
                    setState(() {
                      _manualRotY = 0.0;
                      _manualRotX = -0.22;
                      _zoom = 1.0;
                    });
                  }
                : null,
            onScaleStart: (_) {
              _inertiaController.stop();
              _baseZoom = _zoom;
              setState(() {
                _isDragging = true;
                _autoTurntable = false;
              });
            },
            onScaleUpdate: (d) {
              setState(() {
                _manualRotY += d.focalPointDelta.dx * 0.015;
                _manualRotX = (_manualRotX - d.focalPointDelta.dy * 0.015)
                    .clamp(-0.95, 0.72);
                if (isMeshModel && d.scale != 1.0) {
                  _zoom = (_baseZoom * d.scale).clamp(0.75, 1.80);
                }
              });
            },
            onScaleEnd: (d) {
              final v = d.velocity.pixelsPerSecond;
              setState(() => _isDragging = false);
              if (isMeshModel && v.distance > 120) {
                _velYaw = (v.dx * 0.008).clamp(-10.0, 10.0);
                _velPitch = (v.dy * 0.006).clamp(-6.0, 6.0);
                _lastInertiaTick = 0.0;
                _inertiaController.forward(from: 0.0);
              }
            },
            child: Container(
              height: widget.viewportHeight,
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [
                    effectiveColor.withValues(alpha: 0.18),
                    Colors.black.withValues(alpha: 0.5),
                  ],
                  radius: 0.85,
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _isDragging
                      ? effectiveColor
                      : effectiveColor.withValues(alpha: 0.25),
                  width: _isDragging ? 1.8 : 1.0,
                ),
              ),
              child: AnimatedBuilder(
                animation: _turntableController,
                builder: (context, _) {
                  final autoY = _autoTurntable
                      ? _turntableController.value * math.pi * 2
                      : 0.0;
                  final totalYaw = _manualRotY + autoY;
                  final totalPitch = _manualRotX;
                  final yawDeg =
                      (((totalYaw * 180 / math.pi) % 360 + 360) % 360).round();

                  if (isMeshModel || cachedImage != null) {
                    final paintSide =
                        (widget.viewportHeight - 16).clamp(150.0, 240.0);
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        // Exhibition plinth
                        Positioned(
                          bottom: 12,
                          child: Container(
                            width: 170,
                            height: 26,
                            decoration: BoxDecoration(
                              borderRadius: const BorderRadius.all(
                                Radius.elliptical(85, 13),
                              ),
                              gradient: const RadialGradient(
                                colors: [
                                  Color(0xFF221F30),
                                  Color(0xFF0F0E17),
                                ],
                              ),
                              border: Border.all(
                                color: effectiveColor.withValues(alpha: 0.65),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: effectiveColor.withValues(alpha: 0.25),
                                  blurRadius: 18,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                          ),
                        ),
                        CustomPaint(
                          size: Size(paintSide + 20, paintSide),
                          painter: buildCrownPainter(
                            assetPath: widget.assetPath,
                            family: fixedFamily,
                            frontImage: cachedImage,
                            profileImage: profileImage,
                            rearImage: rearImage,
                            yaw: totalYaw +
                                (_coronationController.isAnimating
                                    ? Curves.easeInOutCubic.transform(
                                            _coronationController.value) *
                                        math.pi *
                                        2.0
                                    : 0.0),
                            pitch: totalPitch,
                            glowColor: effectiveColor,
                            zoom: _zoom,
                            wireframeOverlay: _wireframeOverlay,
                            lightingPreset: widget.initialLighting,
                          ),
                        ),
                        if (isMeshModel) ...[
                          Positioned(
                            top: 10,
                            left: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: effectiveColor.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                '3D MODEL • $yawDeg°',
                                style: TextStyle(
                                  color: effectiveColor,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.9,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 10,
                            right: 12,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => setState(() =>
                                  _wireframeOverlay = !_wireframeOverlay),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: _wireframeOverlay
                                      ? effectiveColor.withValues(alpha: 0.28)
                                      : Colors.black.withValues(alpha: 0.45),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: _wireframeOverlay
                                        ? effectiveColor
                                        : Colors.white.withValues(alpha: 0.2),
                                  ),
                                ),
                                child: Text(
                                  'MESH',
                                  style: TextStyle(
                                    color: _wireframeOverlay
                                        ? effectiveColor
                                        : Colors.white.withValues(alpha: 0.75),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.9,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    );
                  }

                  final transform = Matrix4.identity()
                    ..setEntry(3, 2, 0.0018)
                    ..rotateY(totalYaw)
                    ..rotateX(totalPitch);

                  return Center(
                    child: Transform(
                      transform: transform,
                      alignment: Alignment.center,
                      child: Image.asset(
                        widget.assetPath,
                        width: 200,
                        height: 200,
                        fit: BoxFit.contain,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            _buildPresetChip(
                "0° FRONT", () => _setPresetAngle(0.0, -0.22), effectiveColor),
            _buildPresetChip(
                "30° TILT", () => _setPresetAngle(0.52, -0.22), effectiveColor),
            _buildPresetChip(
                "60° 3D", () => _setPresetAngle(1.05, -0.22), effectiveColor),
            _buildPresetChip("90° PROFILE",
                () => _setPresetAngle(1.57, -0.22), effectiveColor),
            _buildPresetChip("180° BACK",
                () => _setPresetAngle(math.pi, -0.22), effectiveColor),
            if (isMeshModel)
              _buildPresetChip("TOP VIEW",
                  () => _setPresetAngle(0.45, -0.68), effectiveColor),
            _buildPresetChip(
              _autoTurntable ? "AUTO: 360°" : "AUTO-SPIN",
              () => setState(() => _autoTurntable = !_autoTurntable),
              effectiveColor,
              isActive: _autoTurntable,
            ),
            if (isMeshModel)
              _buildPresetChip(
                "CORONATION",
                _triggerCoronationSpin,
                effectiveColor,
                isActive: _coronationController.isAnimating,
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildPresetChip(
    String label,
    VoidCallback onTap,
    Color color, {
    bool isActive = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isActive
              ? color.withValues(alpha: 0.25)
              : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isActive ? color : Colors.white.withValues(alpha: 0.15),
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isActive ? color : Colors.white.withValues(alpha: 0.8),
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
      ),
    );
  }
}

/// Inline interactive 3D Crown Showcase displayed directly inside a Mistress's
/// Group screen so the user can view and rotate her crown in place.
class MistressGroupCrownCard extends StatelessWidget {
  final GroupModel group;
  final Color accentColor;
  final double viewportHeight;

  const MistressGroupCrownCard({
    super.key,
    required this.group,
    required this.accentColor,
    this.viewportHeight = 210,
  });

  @override
  Widget build(BuildContext context) {
    final asset = QueendomEmblemHelper.resolveCrownAssetForGroup(group);
    if (asset == null) return const SizedBox.shrink();

    final crownTitle = QueendomEmblemHelper.resolveCrownTitleForGroup(group) ??
        'Royal Crown';
    final resolvedFamily = QueendomFamilyEmblemHelper.resolveFamily(
      family: group.family,
      fallbackText: '${group.effectiveLivingPlace} ${group.name}',
    );
    final famAsset = resolvedFamily != null
        ? QueendomFamilyEmblemHelper.getAsset(resolvedFamily)
        : null;
    final rawName = group.name.trim();
    final wearerName = rawName.isNotEmpty
        ? rawName
        : QueendomEmblemHelper.cleanTitle(group.nameWithPosition);
    final subtitleText = resolvedFamily != null
        ? '$wearerName • House of $resolvedFamily'
        : '$wearerName • Common Crown';

    return Container(
      key: const ValueKey('mistress_group_crown_card'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: const Color(0xFF141222),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.35),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: 0.12),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: accentColor.withValues(alpha: 0.45)),
                ),
                child: Icon(
                  Icons.workspace_premium_rounded,
                  color: accentColor,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${crownTitle.toUpperCase()} CROWN',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: accentColor.withValues(alpha: 0.9),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Open Full 3D View',
                icon: Icon(
                  Icons.open_in_full_rounded,
                  color: accentColor,
                  size: 18,
                ),
                onPressed: () => QueendomEmblemHelper.showMistressCrownVault(
                  context: context,
                  group: group,
                  glowColor: accentColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Royal3dCrownStage(
            assetPath: asset,
            family: resolvedFamily,
            glowColor: accentColor,
            viewportHeight: viewportHeight,
          ),
          if (resolvedFamily != null && famAsset != null) ...[
            const SizedBox(height: 10),
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => Royal3dCrownWidget.showVault(
                  context: context,
                  assetPath: famAsset,
                  glowColor: accentColor,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.28),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.24),
                    ),
                  ),
                  child: Row(
                    children: [
                      QueendomFamilyEmblemWidget(
                        family: resolvedFamily,
                        size: 20,
                        interactive3d: true,
                        enableInspect: true,
                        idleFloating: false,
                        glowColor: accentColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'House of $resolvedFamily Emblem Inlay',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.threed_rotation_rounded,
                        size: 15,
                        color: accentColor,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Luxury 3D Royal Vault modal sheet for interactive crown inspection.
class _RoyalCrownInspectSheet extends StatelessWidget {
  final String assetPath;
  final String title;
  final String? subtitle;
  final String? position;
  final String? groupId;
  final String? emoji;
  final Color? glowColor;
  final CrownLightingPreset3d initialLighting;
  final String? initialFamily;

  const _RoyalCrownInspectSheet({
    required this.assetPath,
    required this.title,
    this.subtitle,
    this.position,
    this.groupId,
    this.emoji,
    this.glowColor,
    this.initialLighting = CrownLightingPreset3d.royalGold,
    this.initialFamily,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveColor = glowColor ?? const Color(0xFFE5A93C);
    final familySpec = FamilyCrest3dModel.specForAsset(assetPath);
    final fixedFamily =
        CrownFamilyMountSpec3d.resolveFamily(initialFamily)?.familyName;
    final isFamilyCrest = familySpec != null;

    final String subtitleText;
    if (isFamilyCrest) {
      subtitleText = '3D ROYAL HOUSE CREST';
    } else if (fixedFamily != null) {
      final hasDistinctWearer = subtitle != null &&
          subtitle!.trim().isNotEmpty &&
          subtitle!.trim().toLowerCase() != title.trim().toLowerCase();
      final posUpper = (position != null && position!.trim().isNotEmpty)
          ? position!.trim().toUpperCase()
          : 'HOUSE CROWN';
      subtitleText = hasDistinctWearer
          ? '${subtitle!.trim().toUpperCase()} • HOUSE OF ${fixedFamily.toUpperCase()} CROWN'
          : '$posUpper • HOUSE OF ${fixedFamily.toUpperCase()} CROWN';
    } else if (subtitle != null &&
        subtitle!.trim().isNotEmpty &&
        subtitle!.trim().toLowerCase() != title.trim().toLowerCase()) {
      subtitleText = '${subtitle!.trim().toUpperCase()} • COMMON CROWN';
    } else {
      subtitleText = '3D ROYAL CROWN VAULT';
    }

    return AiCompanionBottomSheet(
      scrollable: true,
      accentColor: effectiveColor,
      badgeIcon:
          isFamilyCrest ? Icons.shield_rounded : Icons.workspace_premium_rounded,
      cueHint: isFamilyCrest
          ? 'displaying the 3D royal family emblem'
          : 'displaying the 3D royal crown',
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title.toUpperCase(),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.5,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            subtitleText,
            style: TextStyle(
              color: effectiveColor,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 2.0,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          Royal3dCrownStage(
            assetPath: assetPath,
            family: fixedFamily,
            glowColor: effectiveColor,
            initialLighting: initialLighting,
            viewportHeight: 235,
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.threed_rotation_rounded,
                  size: 16, color: effectiveColor),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  familySpec?.subtitle ??
                      'Drag in any direction to rotate in 3D',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: effectiveColor,
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                'CLOSE VAULT',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

BorderRadius verticalTopRadius(double r) =>
    BorderRadius.vertical(top: Radius.circular(r));