import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';

/// Builds and caches the true 3D multi-part jewelry CAD mesh of the
/// **First Born Princess Crown** (`first_born_princess.png`):
/// - Open-backed pale pastel blush-rose silver (`blushRoseSilver`) beveled
///   tiara headband (`±142°`) featuring delicate openwork inner temple-arm
///   leaf filigree cutouts (`±78°..±110°`) and rounded rear tips
/// - Airy filigree cathedral skeleton of symmetrical rose-silver S-scrolls,
///   spirals, and sweeping arches (`±39°, ±70°`) with genuine 3D open negative
///   space visible across all 360° angles
/// - Six bold multi-faceted luminous orchid-lavender 8-pointed crystal compass
///   stars (`orchidCrystal`) with sharp beveled pyramidal peaks and rear
///   rose-silver collet spider mounts: Hero Center Star (`0°, y = +0.44`),
///   Front Band Star (`0°, y = -0.32`), Wing Tip Stars (`±40°`), and Outer
///   Temple Stars (`±70°`).
class FirstBornPrincess3dModel {
  static CrownMesh3dData? _cached;

  static CrownMesh3dData get mesh => _cached ??= _build();

  static Vec3 _cyl(double r, double theta, double y) =>
      Vec3(r * math.sin(theta), y, r * math.cos(theta));

  static Vec3 _cylNormal(double theta, [double yTilt = 0.0]) =>
      Vec3(math.sin(theta), yTilt, math.cos(theta)).normalized();

  static double _smoothstep(double e0, double e1, double x) {
    final t = ((x - e0) / (e1 - e0)).clamp(0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
  }

  static double _bandY(double absTheta) {
    final frontDip = _smoothstep(0.50, 0.0, absTheta) * 0.022;
    final rearTaper = _smoothstep(1.30, 2.48, absTheta) * 0.015;
    return -0.325 - frontDip + rearTaper;
  }

  static CrownMesh3dData _build() {
    final b = MeshBuilder3d();

    const double rBand = 0.85;
    const double maxTheta = 2.48; // ~142° open-backed tiara headband wrap
    const int bandSegs = 60;

    void addSymmetricTube({
      required List<(double rOff, double absTh, double y, double rad)> specs,
      int subdivs = 3,
      int sides = 6,
      CrownMaterial3d material = CrownMaterial3d.blushRoseSilver,
      double layerBias = 0.005,
    }) {
      for (final side in [-1.0, 1.0]) {
        b.addSmoothTube(
          controlPoints: [
            for (final s in specs) _cyl(rBand + s.$1, side * s.$2, s.$3),
          ],
          controlRadii: [for (final s in specs) s.$4],
          subdivs: subdivs,
          sides: sides,
          material: material,
          layerBias: layerBias,
        );
      }
    }

    void addCompassStarWithMount({
      required Vec3 center,
      required Vec3 normal,
      required double outerRadius,
      required double altOuterRadius,
      required double innerRadius,
      required double depthHalf,
      required double mountRad,
      double? topOuterRadius,
      double? bottomOuterRadius,
      double? sideOuterRadius,
      double layerBias = 0.0068,
    }) {
      b.addStarburst3d(
        center: center,
        normal: normal,
        upAxis: const Vec3(0, 1, 0),
        rayCount: 8,
        outerRadius: outerRadius,
        altOuterRadius: altOuterRadius,
        innerRadius: innerRadius,
        depthHalf: depthHalf,
        primaryMaterial: CrownMaterial3d.orchidCrystal,
        bossRadius: 0.0, // crisp sharp 8-facet diamond crystal peak!
        topOuterRadius: topOuterRadius,
        bottomOuterRadius: bottomOuterRadius,
        sideOuterRadius: sideOuterRadius,
        layerBias: layerBias,
        addCenterSparkle: true,
      );
      // Sculpted rose-silver rear collet cross-rails backing the star at 135°/180°
      final n = normal.normalized();
      const up = Vec3(0, 1, 0);
      final right = up.cross(n).normalized();
      final backAnchor = center - n * (depthHalf * 0.58);
      final rVertTop = (topOuterRadius ?? outerRadius) * 0.50;
      final rVertBot = (bottomOuterRadius ?? outerRadius) * 0.45;
      final rHoriz = (sideOuterRadius ?? outerRadius) * 0.50;
      b.addSweptTube(
        points: [backAnchor + up * rVertTop, backAnchor - up * rVertBot],
        radii: [mountRad, mountRad],
        sides: 5,
        material: CrownMaterial3d.blushRoseRecessed,
        layerBias: layerBias - 0.0014,
      );
      b.addSweptTube(
        points: [backAnchor - right * rHoriz, backAnchor + right * rHoriz],
        radii: [mountRad, mountRad],
        sides: 5,
        material: CrownMaterial3d.blushRoseRecessed,
        layerBias: layerBias - 0.0014,
      );
    }

    // ── 1. Open-Backed Blush Rose-Silver Tiara Headband & Arm Cutouts ─────
    final bandRings = <List<int>>[];
    const int profPts = 8;
    for (int i = 0; i <= bandSegs; i++) {
      final t = i / bandSegs;
      final theta = -maxTheta + t * (maxTheta * 2.0);
      final absT = theta.abs();
      final yc = _bandY(absT);
      final taper = 0.44 + 0.56 * _smoothstep(maxTheta, 0.92, absT);
      final halfH = 0.032 * taper;
      final radThick = 0.026 * taper;
      final radOut = _cylNormal(theta);

      final prof = <(double, double, double, double, CrownMaterial3d, double)>[
        (rBand + radThick * 0.18, yc + halfH, 0.18, 0.98, CrownMaterial3d.blushRoseSilver, 0.96),
        (rBand + radThick * 0.94, yc + halfH * 0.46, 0.88, 0.48, CrownMaterial3d.blushRoseSilver, 1.00),
        (rBand + radThick * 1.02, yc, 1.0, 0.0, CrownMaterial3d.blushRoseSilver, 1.00),
        (rBand + radThick * 0.94, yc - halfH * 0.46, 0.88, -0.48, CrownMaterial3d.blushRoseRecessed, 0.84),
        (rBand + radThick * 0.18, yc - halfH, 0.18, -0.98, CrownMaterial3d.blushRoseRecessed, 0.68),
        (rBand - radThick * 0.72, yc - halfH * 0.55, -0.82, -0.55, CrownMaterial3d.blushRoseRecessed, 0.48),
        (rBand - radThick * 0.82, yc, -1.0, 0.0, CrownMaterial3d.blushRoseRecessed, 0.42),
        (rBand - radThick * 0.72, yc + halfH * 0.55, -0.82, 0.55, CrownMaterial3d.blushRoseRecessed, 0.52),
      ];

      final ring = <int>[];
      for (int p = 0; p < profPts; p++) {
        final sp = prof[p];
        final pt = _cyl(sp.$1, theta, sp.$2);
        final nrm = Vec3(radOut.x * sp.$3, sp.$4, radOut.z * sp.$3).normalized();
        ring.add(b.addVertex(pt, nrm, sp.$5, ao: sp.$6));
      }
      bandRings.add(ring);
    }
    b.stitchRings(bandRings, closeRing: true, flipWinding: false);

    // Smooth rounded rear terminal spheres
    for (final side in [-1.0, 1.0]) {
      final tipTh = side * maxTheta;
      b.addSphere(
        center: _cyl(rBand, tipTh, _bandY(tipTh.abs())),
        radius: 0.016,
        stacks: 4,
        slices: 6,
        material: CrownMaterial3d.blushRoseSilver,
        aoBase: 0.68,
        aoTop: 0.98,
      );
    }

    // Gleaming front collar trim rail cleanly seated along upper collar shoulder (±78°)
    b.addSmoothTube(
      controlPoints: [
        for (int i = 0; i <= 26; i++)
          () {
            final th = -1.36 + (2.72 * i / 26);
            return _cyl(rBand + 0.026, th, _bandY(th.abs()) + 0.030);
          }(),
      ],
      controlRadii: List<double>.filled(27, 0.008),
      subdivs: 1,
      sides: 6,
      material: CrownMaterial3d.blushRoseSilver,
      layerBias: 0.0058,
    );

    // Openwork Side-Arm Gothic Leaf Cutouts beneath Temple Headband (±78°..±112°)
    addSymmetricTube(
      specs: const [
        (0.002, 1.38, -0.335, 0.010),
        (0.004, 1.54, -0.405, 0.011),
        (0.004, 1.72, -0.345, 0.011),
        (0.002, 1.88, -0.388, 0.010),
        (0.000, 1.98, -0.320, 0.009),
      ],
      subdivs: 2,
      sides: 5,
      material: CrownMaterial3d.blushRoseRecessed,
      layerBias: 0.0044,
    );
    addSymmetricTube(
      specs: const [
        (0.002, 1.48, -0.328, 0.009),
        (0.004, 1.62, -0.395, 0.010),
        (0.004, 1.80, -0.322, 0.009),
      ],
      subdivs: 2,
      sides: 5,
      material: CrownMaterial3d.blushRoseSilver,
      layerBias: 0.0046,
    );

    // ── 2. Center Lattice Arches, Upper Volutes & Primary Compass Stars ───
    {
      // Open V-window above Mini Star: Intersecting V-Ribs & Inner Top Spiral Volutes
      addSymmetricTube(
        specs: const [
          (0.018, 0.032, -0.285, 0.014),
          (0.015, 0.135, -0.025, 0.015),
          (0.012, 0.215, 0.175, 0.015),
          (0.011, 0.155, 0.265, 0.014),
          (0.010, 0.095, 0.215, 0.012),
          (0.010, 0.115, 0.145, 0.009),
        ],
        layerBias: 0.0058,
      );

      // Upper Hero Cradle Arches sweeping behind Hero Star shoulders (`0.27, +0.28` -> `0.06, +0.44`)
      addSymmetricTube(
        specs: const [
          (0.016, 0.048, -0.255, 0.013),
          (0.013, 0.190, 0.045, 0.014),
          (0.011, 0.270, 0.280, 0.015),
          (0.009, 0.205, 0.425, 0.014),
          (0.005, 0.060, 0.445, 0.014),
        ],
        layerBias: 0.0055,
      );
      // Horizontal rear bridge tying left & right Hero Cradle Arches firmly behind Hero Star center
      b.addSweptTube(
        points: [
          _cyl(rBand + 0.004, -0.070, 0.445),
          _cyl(rBand + 0.002, 0.0, 0.445),
          _cyl(rBand + 0.004, 0.070, 0.445),
        ],
        radii: const [0.012, 0.013, 0.012],
        sides: 5,
        material: CrownMaterial3d.blushRoseRecessed,
        layerBias: 0.0050,
      );

      // Side Shoulder Finial Buds bracketing Hero Star (`±0.28, +0.34`)
      addSymmetricTube(
        specs: const [
          (0.012, 0.265, 0.235, 0.012),
          (0.012, 0.305, 0.335, 0.011),
          (0.011, 0.245, 0.355, 0.008),
        ],
        subdivs: 2,
        sides: 5,
        layerBias: 0.0056,
      );
      for (final side in [-1.0, 1.0]) {
        b.addSphere(
          center: _cyl(rBand + 0.012, side * 0.305, 0.338),
          radius: 0.014,
          stacks: 3,
          slices: 5,
          material: CrownMaterial3d.blushRoseSilver,
          layerBias: 0.0060,
        );
      }

      // Grand Hero Center 8-Pointed Elongated Compass Crystal Star (`0°, y = +0.44`)
      addCompassStarWithMount(
        center: _cyl(rBand + 0.018, 0.0, 0.44),
        normal: _cylNormal(0.0, 0.03),
        outerRadius: 0.285,
        topOuterRadius: 0.335,
        bottomOuterRadius: 0.385,
        sideOuterRadius: 0.285,
        altOuterRadius: 0.205,
        innerRadius: 0.095,
        depthHalf: 0.068,
        mountRad: 0.012,
        layerBias: 0.0074,
      );

      // Front Band Mini 8-Pointed Crystal Compass Star (`0°, y = -0.322`)
      addCompassStarWithMount(
        center: _cyl(rBand + 0.036, 0.0, -0.322),
        normal: _cylNormal(0.0),
        outerRadius: 0.104,
        topOuterRadius: 0.118,
        bottomOuterRadius: 0.120,
        sideOuterRadius: 0.104,
        altOuterRadius: 0.072,
        innerRadius: 0.038,
        depthHalf: 0.034,
        mountRad: 0.007,
        layerBias: 0.0078,
      );
    }

    // ── 3. Sweeping Cathedral Wing Arches, Spirals & 4 Side Wing Stars ─────
    {
      // Lower-Inner Snail C-Scroll above front collar (`±0.10..0.40`)
      addSymmetricTube(
        specs: const [
          (0.020, 0.085, -0.285, 0.014),
          (0.020, 0.265, -0.268, 0.015),
          (0.019, 0.395, -0.175, 0.014),
          (0.018, 0.320, -0.095, 0.012),
          (0.017, 0.225, -0.145, 0.010),
          (0.017, 0.265, -0.205, 0.008),
        ],
        layerBias: 0.0058,
      );

      // Grand Sweeping Shoulder Cathedral Arch -> Wing Star 1 (`±0.70, +0.24`) -> Collar Pillar (`±0.78, -0.30`)
      addSymmetricTube(
        specs: const [
          (0.017, 0.065, -0.245, 0.015),
          (0.017, 0.295, 0.065, 0.016),
          (0.016, 0.520, 0.245, 0.016),
          (0.015, 0.705, 0.238, 0.015),
          (0.017, 0.775, 0.020, 0.015),
          (0.019, 0.785, -0.298, 0.015),
        ],
        layerBias: 0.0060,
      );

      // Delicate Openwork Filigree C-Scrolls Inside First Bay (`±0.42..±0.72`)
      addSymmetricTube(
        specs: const [
          (0.019, 0.420, -0.295, 0.013),
          (0.018, 0.560, -0.245, 0.014),
          (0.017, 0.610, -0.115, 0.012),
          (0.016, 0.525, -0.075, 0.010),
          (0.016, 0.465, -0.155, 0.008),
        ],
        layerBias: 0.0056,
      );
      addSymmetricTube(
        specs: const [
          (0.018, 0.755, -0.285, 0.012),
          (0.017, 0.675, -0.185, 0.012),
          (0.016, 0.750, -0.045, 0.012),
        ],
        subdivs: 2,
        sides: 5,
        layerBias: 0.0056,
      );

      // Outer Wing Cathedral Arch -> Temple Star 2 (`±1.22, +0.02`) -> Corner Finial (`±1.34, -0.30`)
      addSymmetricTube(
        specs: const [
          (0.016, 0.650, -0.085, 0.014),
          (0.016, 0.895, 0.085, 0.015),
          (0.016, 1.095, 0.095, 0.015),
          (0.016, 1.225, 0.022, 0.014),
          (0.017, 1.300, -0.145, 0.014),
          (0.019, 1.340, -0.300, 0.014),
        ],
        layerBias: 0.0059,
      );

      // Outer Temple Openwork C-Scrolls Inside Second Bay (`±0.82..±1.26`)
      addSymmetricTube(
        specs: const [
          (0.018, 0.840, -0.295, 0.013),
          (0.018, 1.010, -0.255, 0.013),
          (0.017, 1.065, -0.115, 0.012),
          (0.017, 0.965, -0.075, 0.010),
          (0.016, 0.905, -0.165, 0.008),
        ],
        layerBias: 0.0055,
      );
      addSymmetricTube(
        specs: const [
          (0.018, 1.220, -0.295, 0.013),
          (0.018, 1.135, -0.195, 0.012),
          (0.017, 1.215, -0.015, 0.012),
        ],
        subdivs: 2,
        sides: 5,
        layerBias: 0.0055,
      );

      // Twin Wing Tip Stars (`±40°`, y = +0.245) & Twin Outer Temple Stars (`±70°`, y = +0.022)
      for (final side in [-1.0, 1.0]) {
        final wing1Th = side * 0.705;
        addCompassStarWithMount(
          center: _cyl(rBand + 0.024, wing1Th, 0.245),
          normal: _cylNormal(side * 0.56, 0.04),
          outerRadius: 0.135,
          topOuterRadius: 0.168,
          bottomOuterRadius: 0.148,
          sideOuterRadius: 0.145,
          altOuterRadius: 0.095,
          innerRadius: 0.048,
          depthHalf: 0.042,
          mountRad: 0.008,
          layerBias: 0.0074,
        );

        final wing2Th = side * 1.225;
        addCompassStarWithMount(
          center: _cyl(rBand + 0.024, wing2Th, 0.022),
          normal: _cylNormal(side * 1.02, 0.04),
          outerRadius: 0.115,
          topOuterRadius: 0.138,
          bottomOuterRadius: 0.122,
          sideOuterRadius: 0.126,
          altOuterRadius: 0.082,
          innerRadius: 0.042,
          depthHalf: 0.036,
          mountRad: 0.007,
          layerBias: 0.0074,
        );
      }
    }

    return b.build();
  }
}

/// Real-time hardware-accelerated 3D painter for the **First Born Princess Crown**
/// featuring pastel rose-silver filigree, side-arm cutouts, and 6 orchid crystal stars.
class FirstBornPrincess3dCrownPainter extends CustomPainter {
  final double yaw;
  final double pitch;
  final Color glowColor;
  final bool enableShadow;
  final double zoom;
  final bool wireframeOverlay;

  const FirstBornPrincess3dCrownPainter({
    required this.yaw,
    required this.pitch,
    required this.glowColor,
    this.enableShadow = true,
    this.zoom = 1.0,
    this.wireframeOverlay = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    Crown3dRasterizer.paint(
      canvas: canvas,
      size: size,
      mesh: FirstBornPrincess3dModel.mesh,
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }

  @override
  bool shouldRepaint(covariant FirstBornPrincess3dCrownPainter old) =>
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.glowColor != glowColor ||
      old.enableShadow != enableShadow ||
      old.zoom != zoom ||
      old.wireframeOverlay != wireframeOverlay;
}
