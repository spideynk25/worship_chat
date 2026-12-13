import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';

/// Builds and caches the true 3D multi-part jewelry CAD mesh of the
/// **Golden Blossom Goddess Crown**:
/// - Hollow solid 360° gold circlet band with pearl-trimmed scalloped lace bottom
///   border, dual pearl rails, rear hinged clasp, and oval Citrine temple medallions
/// - Lush forehead botanical garden sculpted in 3D: central Hero Honey Citrine
///   flanked by Amber Citrine & Lime-Green Peridot teardrops, central blooming Lotus,
///   spiraled 3D Golden Roses, pointed 5-petal Golden Lilies with pearl centers,
///   pearl bosses, and twin 8-pointed celestial cheek stars under gull-wing arches
/// - Summit radiant Oval Golden Citrine framed by pavé pearls & 24 golden/pearl
///   sunburst rays (with golden sunburst backplate & citrine window at 180°)
/// - Twin swept pearl-bordered filigree celestial wings with amber wing-root gems
/// - 360° triple-draped golden chain festoons, pearl-centered 5-petal golden
///   blossom charms, and faceted honey-citrine briolette drops.
class GoldenBlossom3dModel {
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

  static double _bandBottomY(double absTheta) {
    // Scalloped lower lace curve sits cleanly level around the crown circumference
    return -0.35;
  }

  static double _bandTopY(double absTheta) {
    final crest = math.sin(_smoothstep(1.08, 0.08, absTheta) * math.pi) * 0.24;
    final centerDip = _smoothstep(0.28, 0.0, absTheta) * 0.05;
    return -0.02 + crest + centerDip;
  }

  static CrownMesh3dData _build() {
    final b = MeshBuilder3d();

    const double rIn = 0.77;
    const double rOut = 0.87;
    const int ringSegs = 64;

    // ── 1. Hollow Solid 360° Ornate Circlet Band ──────────────────────────
    final bandRings = <List<int>>[];
    const int profilePts = 12;
    for (int i = 0; i <= ringSegs; i++) {
      final theta = -math.pi + (math.pi * 2.0 * i / ringSegs);
      final absT = theta.abs();
      final botY = _bandBottomY(absT);
      final topY = _bandTopY(absT);
      final midLow = ui.lerpDouble(botY, topY, 0.14)!;
      final midHi = ui.lerpDouble(botY, topY, 0.86)!;
      final rChannel = rOut - 0.014;
      final rLip = rOut + 0.006;
      final rRim = rOut + 0.002;

      final profile = <(double, double, double, double, CrownMaterial3d, double)>[
        (rIn + 0.018, topY + 0.006, 0.25, 0.96, CrownMaterial3d.goldPolished, 0.92),
        (rRim, topY + 0.014, 0.55, 0.84, CrownMaterial3d.goldPolished, 1.00),
        (rLip, topY - 0.022, 0.98, 0.18, CrownMaterial3d.goldPolished, 0.98),
        (rLip - 0.010, midHi, 0.96, -0.25, CrownMaterial3d.goldRecessed, 0.72),
        (rChannel, midHi - 0.015, 0.99, 0.02, CrownMaterial3d.goldRecessed, 0.68),
        (rChannel, midLow + 0.015, 0.99, -0.02, CrownMaterial3d.goldRecessed, 0.65),
        (rLip - 0.010, midLow, 0.96, 0.25, CrownMaterial3d.goldRecessed, 0.70),
        (rLip, botY + 0.022, 0.98, -0.18, CrownMaterial3d.goldPolished, 0.92),
        (rRim, botY - 0.012, 0.55, -0.84, CrownMaterial3d.goldPolished, 0.78),
        (rIn + 0.018, botY - 0.005, 0.25, -0.96, CrownMaterial3d.goldRecessed, 0.50),
        (rIn, botY + 0.030, -0.99, -0.05, CrownMaterial3d.goldRecessed, 0.34),
        (rIn, topY - 0.030, -0.99, 0.05, CrownMaterial3d.goldRecessed, 0.42),
      ];

      final radOut = _cylNormal(theta);
      final ring = <int>[];
      for (int p = 0; p < profilePts; p++) {
        final spec = profile[p];
        final pt = _cyl(spec.$1, theta, spec.$2);
        final nrm = Vec3(
          radOut.x * spec.$3,
          spec.$4,
          radOut.z * spec.$3,
        ).normalized();
        ring.add(b.addVertex(pt, nrm, spec.$5, ao: spec.$6));
      }
      bandRings.add(ring);
    }
    b.stitchRings(bandRings, closeRing: true, flipWinding: false);

    // ── 2. Scalloped Pearl Lace Bottom Edge & Side/Rear Beaded Pearl Rails ──
    // Continuous scalloped gold lace arches fringed with micro pearls (`0°..360°`)
    const int scallopCount = 26;
    for (int i = 0; i < scallopCount; i++) {
      final t0 = -math.pi + (math.pi * 2.0 * i / scallopCount);
      final t1 = -math.pi + (math.pi * 2.0 * (i + 1) / scallopCount);
      final tMid = (t0 + t1) * 0.5;
      if (tMid.abs() > 3.04) continue; // leave tiny gap right under 180° hinge
      final absM = tMid.abs();
      final baseY = _bandBottomY(absM) - 0.005;
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.012, t0, baseY),
          _cyl(rOut + 0.018, tMid, baseY - 0.042),
          _cyl(rOut + 0.012, t1, baseY),
        ],
        controlRadii: const [0.009, 0.011, 0.009],
        subdivs: 2,
        sides: 5,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.004,
      );
      b.addSphere(
        center: _cyl(rOut + 0.019, tMid, baseY - 0.042),
        radius: 0.016,
        stacks: 3,
        slices: 5,
        material: CrownMaterial3d.pearl,
        layerBias: 0.0048,
      );
    }

    for (final side in [-1.0, 1.0]) {
      const int beadCount = 22;
      for (int i = 0; i < beadCount; i++) {
        final t = i / (beadCount - 1);
        final theta = side * (0.98 + t * (3.02 - 0.98));
        final absT = theta.abs();
        b.addSphere(
          center: _cyl(rOut + 0.016, theta, _bandTopY(absT) - 0.002),
          radius: 0.023,
          stacks: 4,
          slices: 5,
          material: CrownMaterial3d.pearl,
          layerBias: 0.002,
        );
        b.addSphere(
          center: _cyl(rOut + 0.016, theta, _bandBottomY(absT) + 0.002),
          radius: 0.023,
          stacks: 4,
          slices: 5,
          material: CrownMaterial3d.pearl,
          layerBias: 0.002,
        );
      }
    }

    // ── 3. Rear 3-Knuckle Hinged Clasp (`180°`) & Floral Back Band ─────────
    {
      const double pi = math.pi;
      for (final side in [-1.0, 1.0]) {
        final th = pi + side * 0.055;
        b.addSweptTube(
          points: [
            _cyl(rOut + 0.015, th, -0.33),
            _cyl(rOut + 0.022, th, -0.185),
            _cyl(rOut + 0.015, th, -0.04),
          ],
          radii: const [0.015, 0.018, 0.015],
          sides: 6,
          material: CrownMaterial3d.goldPolished,
          layerBias: 0.003,
        );
      }
      for (final segY in [(-0.32, -0.235), (-0.225, -0.14), (-0.13, -0.045)]) {
        b.addSweptTube(
          points: [
            _cyl(rOut + 0.023, pi, segY.$1),
            _cyl(rOut + 0.027, pi, (segY.$1 + segY.$2) * 0.5),
            _cyl(rOut + 0.023, pi, segY.$2),
          ],
          radii: const [0.023, 0.026, 0.023],
          sides: 8,
          material: CrownMaterial3d.goldPolished,
          layerBias: 0.004,
        );
      }
      b.addSphere(
        center: _cyl(rOut + 0.024, pi, -0.028),
        radius: 0.020,
        stacks: 4,
        slices: 5,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.005,
      );
      b.addSphere(
        center: _cyl(rOut + 0.024, pi, -0.335),
        radius: 0.020,
        stacks: 4,
        slices: 5,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.005,
      );
    }

    // 3D Botanical Sculpture Helpers: Pointed Golden Blossom & Spiraled Golden Rose
    void addGoldenBlossom3d({
      required double theta,
      required double radius,
      required double y,
      required double blossomRadius,
      CrownMaterial3d centerMat = CrownMaterial3d.pearl,
      double layerBias = 0.005,
    }) {
      final c = _cyl(radius, theta, y);
      final n = _cylNormal(theta, 0.06);
      final right = const Vec3(0, 1, 0).cross(n).normalized();
      final up = n.cross(right).normalized();

      for (int k = 0; k < 5; k++) {
        final a = math.pi * 2.0 * k / 5.0;
        final dir = up * math.cos(a) + right * math.sin(a);
        final rw = right * math.cos(a) - up * math.sin(a);
        final fwd = (dir * 0.90 + n * 0.42).normalized();
        final pOut = rw.cross(fwd).normalized();
        b.addSculptedPetal(
          baseCenter: c + n * 0.006 + dir * (blossomRadius * 0.14),
          forwardDir: fwd,
          rightDir: rw,
          outwardDir: pOut,
          length: blossomRadius * 0.92,
          maxWidth: blossomRadius * 0.62,
          cupDepth: blossomRadius * 0.15,
          thickness: blossomRadius * 0.16,
          backBend: -0.18,
          lengthSteps: 4,
          widthSteps: 3,
          material: CrownMaterial3d.goldPolished,
          innerMaterial: CrownMaterial3d.goldPolished,
          aoBase: 0.68,
          aoTip: 1.0,
          layerBias: layerBias,
        );
      }

      b.addSphere(
        center: c + n * (blossomRadius * 0.24),
        radius: blossomRadius * 0.26,
        stacks: 4,
        slices: 6,
        material: centerMat,
        aoBase: 0.80,
        aoTop: 1.0,
        layerBias: layerBias + 0.002,
      );
    }

    void addSculptedRose3d({
      required double theta,
      required double radius,
      required double y,
      required double roseRadius,
      double layerBias = 0.005,
    }) {
      final c = _cyl(radius, theta, y);
      final n = _cylNormal(theta, 0.14);
      final right = const Vec3(0, 1, 0).cross(n).normalized();
      final up = n.cross(right).normalized();

      // Tightly cupped 24K gold rose with overlapping concentric petal tiers
      for (int k = 0; k < 6; k++) {
        final a = math.pi * 2.0 * k / 6.0;
        final dir = up * math.cos(a) + right * math.sin(a);
        final rw = right * math.cos(a) - up * math.sin(a);
        final fwd = (dir * 0.68 + n * 0.72).normalized();
        final pOut = rw.cross(fwd).normalized();
        b.addSculptedPetal(
          baseCenter: c + dir * (roseRadius * 0.12),
          forwardDir: fwd,
          rightDir: rw,
          outwardDir: pOut,
          length: roseRadius * 0.88,
          maxWidth: roseRadius * 1.10,
          cupDepth: roseRadius * 0.28,
          thickness: roseRadius * 0.17,
          backBend: -0.32,
          lengthSteps: 4,
          widthSteps: 3,
          material: CrownMaterial3d.goldPolished,
          innerMaterial: CrownMaterial3d.goldPolished,
          aoBase: 0.56,
          aoTip: 1.0,
          layerBias: layerBias,
        );
      }
      for (int k = 0; k < 4; k++) {
        final a = 0.45 + math.pi * 2.0 * k / 4.0;
        final dir = up * math.cos(a) + right * math.sin(a);
        final rw = right * math.cos(a) - up * math.sin(a);
        final fwd = (dir * 0.44 + n * 0.90).normalized();
        final pOut = rw.cross(fwd).normalized();
        b.addSculptedPetal(
          baseCenter: c + n * (roseRadius * 0.16) + dir * (roseRadius * 0.08),
          forwardDir: fwd,
          rightDir: rw,
          outwardDir: pOut,
          length: roseRadius * 0.62,
          maxWidth: roseRadius * 0.82,
          cupDepth: roseRadius * 0.24,
          thickness: roseRadius * 0.15,
          backBend: -0.46,
          lengthSteps: 3,
          widthSteps: 3,
          material: CrownMaterial3d.goldPolished,
          aoBase: 0.66,
          aoTip: 1.0,
          layerBias: layerBias + 0.001,
        );
      }
      b.addSphere(
        center: c + n * (roseRadius * 0.30),
        radius: roseRadius * 0.26,
        stacks: 4,
        slices: 6,
        material: CrownMaterial3d.goldPolished,
        aoBase: 0.72,
        aoTop: 1.0,
        layerBias: layerBias + 0.002,
      );
    }

    // Side & Rear Band Floral Scrolls, Blossoms & Honey Citrine/Amber Jewels
    void addBandFloralScroll(double thetaCenter, double spanHalf, {bool withBlossom = true}) {
      for (final dir in [-1.0, 1.0]) {
        for (final yFlip in [-1.0, 1.0]) {
          final ctrl = <Vec3>[];
          final rads = <double>[];
          for (int k = 0; k <= 4; k++) {
            final t = k / 4.0;
            final a = t * math.pi * 1.40;
            final spiralR = 0.044 * (1.0 - t * 0.38);
            final dt = dir * ((t * 0.85 * spanHalf) + math.cos(a) * spiralR * 0.60);
            final dy = -0.185 + yFlip * (0.024 + math.sin(a) * spiralR * 0.88);
            ctrl.add(_cyl(rOut + 0.005, thetaCenter + dt, dy));
            rads.add(0.009 - t * 0.002);
          }
          b.addSmoothTube(
            controlPoints: ctrl,
            controlRadii: rads,
            subdivs: 2,
            sides: 5,
            material: CrownMaterial3d.goldPolished,
            layerBias: 0.0025,
          );
        }
      }
      if (withBlossom) {
        addGoldenBlossom3d(
          theta: thetaCenter,
          radius: rOut + 0.012,
          y: -0.185,
          blossomRadius: 0.056,
          layerBias: 0.0035,
        );
      }
    }

    for (final side in [-1.0, 1.0]) {
      addBandFloralScroll(side * 1.24, 0.10, withBlossom: false);
      addBandFloralScroll(side * 1.56, 0.10, withBlossom: true);
      addBandFloralScroll(side * 1.90, 0.10, withBlossom: false);
      addBandFloralScroll(side * 2.22, 0.10, withBlossom: true);
      addBandFloralScroll(side * 2.62, 0.13, withBlossom: false);
      addBandFloralScroll(side * 2.94, 0.11, withBlossom: true);

      void addSideGem(double deg, CrownMaterial3d mat, {double rx = 0.046, double ry = 0.064}) {
        final th = side * deg * math.pi / 180.0;
        b.addFacetedGemstone(
          center: _cyl(rOut + 0.018, th, -0.185),
          normal: _cylNormal(th),
          upAxis: const Vec3(0, 1, 0),
          radiusX: rx,
          radiusY: ry,
          height: 0.036,
          material: mat,
          facets: 8,
          layerBias: 0.004,
        );
      }

      addSideGem(78, CrownMaterial3d.citrineGold);
      addSideGem(104, CrownMaterial3d.peridotGreen);
      addSideGem(160, CrownMaterial3d.citrineGold);

      // Oval Citrine Temple Medallion at ±138° circled by pavé pearls
      final medTh = side * 138.0 * math.pi / 180.0;
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.022, medTh, -0.185),
        normal: _cylNormal(medTh),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.062,
        radiusY: 0.090,
        height: 0.046,
        material: CrownMaterial3d.citrineGold,
        facets: 10,
        paveBeads: 14,
        layerBias: 0.0045,
      );
    }

    // ── 4. Forehead Gull-Wing Arches, Sculpted Floral Bouquet & Cheek Stars ──
    {
      final topArch = <Vec3>[];
      final topRad = <double>[];
      final botArch = <Vec3>[];
      final botRad = <double>[];
      const int nArch = 36;
      for (int i = 0; i <= nArch; i++) {
        final t = i / nArch;
        final th = -1.04 + t * 2.08;
        final absT = th.abs();
        topArch.add(_cyl(rOut + 0.018, th, _bandTopY(absT) - 0.002));
        topRad.add(0.018 + 0.005 * _smoothstep(1.0, 0.2, absT));
        botArch.add(_cyl(rOut + 0.018, th, _bandBottomY(absT) + 0.002));
        botRad.add(0.014 + 0.004 * (1.0 - absT));
      }
      b.addSweptTube(
        points: topArch,
        radii: topRad,
        sides: 7,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.006,
      );
      b.addSweptTube(
        points: botArch,
        radii: botRad,
        sides: 7,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.006,
      );
    }

    // Center Hero Faceted Honey Citrine + Double Gold/Pearl Bezel (0°, y = -0.18)
    b.addFacetedGemstone(
      center: _cyl(rOut + 0.030, 0.0, -0.18),
      normal: _cylNormal(0.0),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.090,
      radiusY: 0.128,
      height: 0.056,
      material: CrownMaterial3d.citrineGold,
      facets: 12,
      paveBeads: 20,
      layerBias: 0.0065,
    );
    // Small amber stone tucked right below hero citrine
    b.addFacetedGemstone(
      center: _cyl(rOut + 0.026, 0.0, -0.34),
      normal: _cylNormal(0.0),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.028,
      radiusY: 0.028,
      height: 0.024,
      material: CrownMaterial3d.citrineGold,
      facets: 8,
      layerBias: 0.0068,
    );

    // Asymmetric-Symmetric Flanking Teardrop Gems (`-17°` Amber, `+17°` Peridot Green!)
    b.addTeardropGemMount(
      center: _cyl(rOut + 0.028, -0.29, -0.16),
      normal: _cylNormal(-0.29),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.044,
      heightUp: 0.068,
      heightDown: 0.048,
      depthHalf: 0.032,
      material: CrownMaterial3d.citrineGold,
      segments: 12,
      haloBeads: 12,
      layerBias: 0.0065,
    );
    b.addTeardropGemMount(
      center: _cyl(rOut + 0.028, 0.29, -0.16),
      normal: _cylNormal(0.29),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.044,
      heightUp: 0.068,
      heightDown: 0.048,
      depthHalf: 0.032,
      material: CrownMaterial3d.peridotGreen,
      segments: 12,
      haloBeads: 12,
      layerBias: 0.0065,
    );

    // Center Blooming Golden Lotus Crown perched right above Hero Citrine (`0°, y = -0.02`)
    {
      final lotusBase = _cyl(rOut + 0.020, 0.0, -0.02);
      final fwdMain = _cylNormal(0.0, 0.45);
      final tangentR = const Vec3(1, 0, 0);
      for (int k = 0; k < 5; k++) {
        final phi = -1.10 + k * 0.55;
        final dir = (fwdMain * 0.70 + tangentR * math.sin(phi) + const Vec3(0, 0.64, 0)).normalized();
        final rw = tangentR * math.cos(phi * 0.5) - _cylNormal(0.0) * math.sin(phi * 0.5);
        final pOut = rw.cross(dir).normalized();
        b.addSculptedPetal(
          baseCenter: lotusBase + tangentR * (math.sin(phi) * 0.03),
          forwardDir: dir,
          rightDir: rw,
          outwardDir: pOut,
          length: 0.160 - (k - 2).abs() * 0.012,
          maxWidth: 0.082,
          cupDepth: 0.020,
          thickness: 0.018,
          backBend: 0.18,
          lengthSteps: 4,
          widthSteps: 3,
          material: CrownMaterial3d.goldPolished,
          aoBase: 0.66,
          aoTip: 1.0,
          layerBias: 0.0068,
        );
      }
    }

    // Symmetric Botanical Floral Composition + Vine Scrolls across Left & Right Forehead
    for (final side in [-1.0, 1.0]) {
      // Rich swirling golden botanical leaf tendril scrolls weaving around flowers
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.016, side * 0.14, -0.28),
          _cyl(rOut + 0.019, side * 0.32, -0.28),
          _cyl(rOut + 0.019, side * 0.44, -0.10),
          _cyl(rOut + 0.020, side * 0.60, -0.14),
          _cyl(rOut + 0.018, side * 0.78, -0.02),
        ],
        controlRadii: const [0.012, 0.014, 0.014, 0.013, 0.012],
        subdivs: 3,
        sides: 5,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0045,
      );
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.016, side * 0.22, -0.06),
          _cyl(rOut + 0.019, side * 0.36, 0.08),
          _cyl(rOut + 0.018, side * 0.58, 0.12),
        ],
        controlRadii: const [0.011, 0.013, 0.011],
        subdivs: 3,
        sides: 5,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0045,
      );

      // Hero Sculpted 3D Golden Roses flanking Center Lotus (±16°, y = +0.01) & Outer Temple (±52°, y = -0.11)
      addSculptedRose3d(
        theta: side * 0.28,
        radius: rOut + 0.024,
        y: 0.01,
        roseRadius: 0.095,
        layerBias: 0.0065,
      );
      addSculptedRose3d(
        theta: side * 0.90,
        radius: rOut + 0.020,
        y: -0.11,
        roseRadius: 0.088,
        layerBias: 0.006,
      );

      // Large Hero 5-Petal Golden Blossom Lily (±28°, y = -0.17)
      addGoldenBlossom3d(
        theta: side * 0.50,
        radius: rOut + 0.026,
        y: -0.17,
        blossomRadius: 0.105,
        layerBias: 0.0068,
      );
      // Lower flanking smaller Golden Blossoms & Upper Vine Blossoms
      addGoldenBlossom3d(
        theta: side * 0.24,
        radius: rOut + 0.024,
        y: -0.31,
        blossomRadius: 0.062,
        layerBias: 0.0065,
      );
      addGoldenBlossom3d(
        theta: side * 0.72,
        radius: rOut + 0.022,
        y: -0.25,
        blossomRadius: 0.068,
        layerBias: 0.0062,
      );
      addGoldenBlossom3d(
        theta: side * 0.49,
        radius: rOut + 0.022,
        y: 0.07,
        blossomRadius: 0.056,
        layerBias: 0.0062,
      );

      // Large Luminous Pearl Cabochons along lower botanical crest (±23°, ±45°, ±59°)
      b.addSphere(
        center: _cyl(rOut + 0.026, side * 0.41, -0.30),
        radius: 0.032,
        stacks: 5,
        slices: 7,
        material: CrownMaterial3d.pearl,
        layerBias: 0.0068,
      );
      b.addSphere(
        center: _cyl(rOut + 0.024, side * 0.78, -0.30),
        radius: 0.029,
        stacks: 4,
        slices: 6,
        material: CrownMaterial3d.pearl,
        layerBias: 0.0065,
      );

      // Delicate Sculpted Botanical Vine Stems & Leaves rising inside Gull-Wing Alcove
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.016, side * 0.52, -0.02),
          _cyl(rOut + 0.019, side * 0.62, 0.14),
          _cyl(rOut + 0.018, side * 0.74, 0.18),
        ],
        controlRadii: const [0.012, 0.013, 0.009],
        subdivs: 3,
        sides: 5,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0045,
      );

      // 8-Pointed Golden Cheek Star inside Gull-Wing Alcove (±28°, y = +0.14)
      final starTh = side * 0.49;
      b.addStarburst3d(
        center: _cyl(rOut + 0.028, starTh, 0.14),
        normal: _cylNormal(starTh, 0.06),
        upAxis: const Vec3(0, 1, 0),
        rayCount: 8,
        outerRadius: 0.062,
        altOuterRadius: 0.044,
        innerRadius: 0.019,
        depthHalf: 0.024,
        primaryMaterial: CrownMaterial3d.goldPolished,
        centerBossMaterial: CrownMaterial3d.pearl,
        bossRadius: 0.015,
        layerBias: 0.0085,
      );
    }

    // ── 5. Summit Imperial Oval Golden Citrine & 24-Ray Pearl Sunburst ────
    final sunCenter = Vec3(0.0, 0.44, 0.74);
    final sunNrm = _cylNormal(0.0, 0.04);

    // Sculpted gold base stem collars seat the summit sunburst behind the central lotus
    b.addSweptTube(
      points: [Vec3(0, 0.04, 0.80), sunCenter - const Vec3(0, 0.20, 0)],
      radii: const [0.028, 0.024],
      sides: 7,
      material: CrownMaterial3d.goldPolished,
    );
    for (final side in [-1.0, 1.0]) {
      b.addSmoothTube(
        controlPoints: [
          _cyl(rIn + 0.045, side * 0.22, 0.10),
          Vec3(side * 0.16, 0.20, 0.76),
          sunCenter + Vec3(side * 0.12, -0.14, 0.0),
        ],
        controlRadii: const [0.020, 0.018, 0.016],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
      );
    }

    // 24 Radiating 3D Golden Sun-Rays with pearl-pavé cardinal channels & pearl tips
    for (int i = 0; i < 24; i++) {
      final a = math.pi * 2.0 * i / 24.0;
      final dir = Vec3(math.sin(a), math.cos(a), 0).normalized();
      final isCardinal = (i == 0 || i == 6 || i == 18);
      final isMajor = i.isEven;
      final startR = 0.175;
      final endR = isCardinal
          ? 0.45
          : isMajor
              ? (0.37 + 0.04 * math.cos(a).abs())
              : 0.30;

      final tipAngle = (dir.x * endR / 0.80).clamp(-0.65, 0.65);
      final zTipWrap = -0.10 * tipAngle * tipAngle;
      final p0 = sunCenter + dir * startR;
      final pTip = sunCenter + dir * endR + Vec3(0, 0, zTipWrap);

      b.addSweptTube(
        points: [p0, p0 * 0.4 + pTip * 0.6, pTip],
        radii: [
          isCardinal ? 0.022 : (isMajor ? 0.018 : 0.013),
          isCardinal ? 0.018 : (isMajor ? 0.014 : 0.010),
          0.005,
        ],
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        ao: isMajor ? 0.96 : 0.86,
        layerBias: 0.002,
      );

      if (isCardinal || (isMajor && math.cos(a) > 0.35)) {
        final int beadsOnRay = isCardinal ? 5 : 3;
        for (int bIdx = 1; bIdx <= beadsOnRay; bIdx++) {
          final bf = bIdx / (beadsOnRay + 1);
          final bp = p0 * (1.0 - bf) + pTip * bf;
          b.addSphere(
            center: bp + sunNrm * 0.010,
            radius: isCardinal ? 0.015 : 0.012,
            stacks: 3,
            slices: 5,
            material: CrownMaterial3d.pearl,
            layerBias: 0.0035,
          );
          b.addSphere(
            center: bp - sunNrm * 0.010,
            radius: isCardinal ? 0.014 : 0.011,
            stacks: 3,
            slices: 5,
            material: CrownMaterial3d.pearl,
            layerBias: 0.0035,
          );
        }
      }

      if (isMajor && i != 12) {
        final pearlRadius = (i == 0)
            ? 0.036
            : (isCardinal || i == 2 || i == 22)
                ? 0.029
                : 0.023;
        b.addSphere(
          center: pTip + sunNrm * 0.006,
          radius: pearlRadius,
          stacks: 4,
          slices: 6,
          material: CrownMaterial3d.pearl,
          aoBase: 0.82,
          aoTop: 1.0,
          layerBias: 0.004,
        );
      }
    }

    // Golden Sunburst Backplate + Faceted Citrine Window (visible at 180° BACK!)
    b.addStarburst3d(
      center: sunCenter - sunNrm * 0.010,
      normal: -sunNrm,
      upAxis: const Vec3(0, 1, 0),
      rayCount: 16,
      outerRadius: 0.24,
      altOuterRadius: 0.19,
      innerRadius: 0.13,
      depthHalf: 0.020,
      primaryMaterial: CrownMaterial3d.goldPolished,
      centerBossMaterial: CrownMaterial3d.citrineGold,
      bossRadius: 0.095,
      layerBias: 0.002,
    );

    // Central Imperial Brilliant-Cut Honey Citrine + Pearl Halo Oval Ring
    b.addFacetedGemstone(
      center: sunCenter + sunNrm * 0.014,
      normal: sunNrm,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.126,
      radiusY: 0.166,
      height: 0.066,
      material: CrownMaterial3d.citrineGold,
      facets: 12,
      paveBeads: 22,
      layerBias: 0.006,
    );

    // ── 6. Twin Pearl-Bordered Celestial Golden Wings with Amber Gems ───────
    for (final side in [-1.0, 1.0]) {
      Vec3 wingSurface(double u, double v) {
        final thLead = side * (0.98 + 0.46 * math.sin(u * math.pi * 0.84));
        final rLead = 0.88 + 0.45 * math.pow(math.sin(u * math.pi * 0.68), 0.72);
        final yLead = -0.06 + 0.34 * u + 0.46 * u * u;

        final thTrail = side * (0.94 + 0.86 * math.sin(u * math.pi * 0.68));
        final rTrail = 0.85 + 0.16 * u;
        final yTrail = -0.08 + 0.32 * u + 0.44 * math.pow(u, 1.75);

        final chordFade = math.pow(1.0 - math.pow(u, 2.3), 0.75).toDouble();
        final th = ui.lerpDouble(thLead, thTrail, (1.0 - v) * (0.20 + 0.80 * chordFade))!;
        final r = ui.lerpDouble(rTrail, rLead, v)! + 0.065 * math.sin(v * math.pi) * chordFade;
        final y = ui.lerpDouble(yTrail, yLead, v)!;
        return _cyl(r, th, y);
      }

      // Outer & Inner Pearl-Studded Wing Crescent Borders
      {
        final pts = <Vec3>[];
        final rads = <double>[];
        const steps = 20;
        for (int i = 0; i <= steps; i++) {
          final u = i / steps;
          pts.add(wingSurface(u, 1.0));
          rads.add(0.025 * (1.0 - math.pow(u, 2.2)) + 0.0025);
          if (i >= 1 && i <= steps - 1) {
            b.addSphere(
              center: wingSurface(u, 0.94),
              radius: 0.017 * (1.0 - 0.50 * u),
              stacks: 4,
              slices: 5,
              material: CrownMaterial3d.pearl,
              layerBias: 0.003,
            );
          }
        }
        b.addSweptTube(
          points: pts,
          radii: rads,
          sides: 8,
          material: CrownMaterial3d.goldPolished,
          ao: 0.98,
        );
      }

      {
        final pts = <Vec3>[];
        final rads = <double>[];
        const steps = 18;
        for (int i = 0; i <= steps; i++) {
          final u = i / steps;
          pts.add(wingSurface(u, 0.84));
          rads.add(0.014 * (1.0 - math.pow(u, 2.0)) + 0.002);
        }
        b.addSweptTube(
          points: pts,
          radii: rads,
          sides: 6,
          material: CrownMaterial3d.goldPolished,
          ao: 0.95,
        );
      }

      {
        final pts = <Vec3>[];
        final rads = <double>[];
        const steps = 20;
        for (int i = 0; i <= steps; i++) {
          final u = i / steps;
          final vTrail = 0.04 + 0.92 * math.pow(u, 2.0);
          pts.add(wingSurface(u, vTrail));
          rads.add(0.017 * (1.0 - math.pow(u, 2.0)) + 0.0025);
        }
        b.addSweptTube(
          points: pts,
          radii: rads,
          sides: 7,
          material: CrownMaterial3d.goldPolished,
          ao: 0.94,
        );
      }

      // 6 Arched Feather Vanes accented with Honey Amber Citrine & Pearl Droplets
      for (int f = 0; f < 6; f++) {
        final fFrac = f / 5.0;
        final uRoot = 0.06 + f * 0.11;
        final uMid = uRoot + 0.18 * (1.0 - 0.35 * fFrac);
        final uTip = math.min(0.32 + f * 0.125, 0.96);

        b.addSmoothTube(
          controlPoints: [
            wingSurface(uRoot, 0.08 + 0.12 * fFrac),
            wingSurface(uMid, 0.38 + 0.25 * fFrac),
            wingSurface(uTip, 0.82),
            wingSurface(uTip - 0.04, 0.72),
          ],
          controlRadii: const [0.015, 0.014, 0.011, 0.006],
          subdivs: 3,
          sides: 6,
          material: CrownMaterial3d.goldPolished,
          ao: 0.95,
        );

        final accPt = wingSurface(uMid + 0.04, 0.50 + 0.20 * fFrac);
        final accNrm = Vec3(accPt.x, 0.0, accPt.z).normalized();
        b.addFacetedGemstone(
          center: accPt + accNrm * 0.006,
          normal: accNrm,
          upAxis: const Vec3(0, 1, 0),
          radiusX: 0.022,
          radiusY: 0.030,
          height: 0.020,
          material: CrownMaterial3d.citrineGold,
          facets: 6,
          withBezel: false,
          layerBias: 0.004,
          addSparkle: f == 3,
        );
      }

      // Prominent Amber Citrine Cabochon at Wing Shoulder Base (±53°, y = +0.06)
      final shTh = side * 0.94;
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.022, shTh, 0.07),
        normal: _cylNormal(shTh, 0.10),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.042,
        radiusY: 0.056,
        height: 0.036,
        material: CrownMaterial3d.citrineGold,
        facets: 8,
        layerBias: 0.0055,
      );
    }

    // ── 7. 360° Golden Chain Swags, Pearl-Centered Blossoms & Citrine Drops ─
    void addGoldenChainSwag({
      required Vec3 p0,
      required Vec3 p1,
      required double sag,
      required int beads,
    }) {
      for (int i = 0; i < beads; i++) {
        final t = (i + 0.5) / beads;
        final mid = p0 * (1.0 - t) + p1 * t;
        final rad = Vec3(mid.x, 0, mid.z).normalized();
        final pt = mid +
            rad * (math.sin(t * math.pi) * 0.022) -
            Vec3(0, sag * math.sin(t * math.pi), 0);
        b.addSphere(
          center: pt,
          radius: 0.012,
          stacks: 4,
          slices: 5,
          material: CrownMaterial3d.goldPolished,
          aoBase: 0.76,
          aoTop: 1.0,
          layerBias: 0.002,
        );
      }
    }

    void addStem(Vec3 topPt, double len) {
      b.addSweptTube(
        points: [topPt, topPt - Vec3(0, len, 0)],
        radii: const [0.008, 0.007],
        sides: 5,
        material: CrownMaterial3d.goldPolished,
      );
    }

    // Center Double Stacked 5-Petal Gold Blossom with Pearl Center (0°)
    addStem(_cyl(rOut + 0.016, 0.0, -0.37), 0.25);
    b.addFivePetalBlossomDrop(
      center: _cyl(rOut + 0.016, 0.0, -0.49),
      normal: _cylNormal(0.0),
      upAxis: const Vec3(0, 1, 0),
      radius: 0.048,
      petalMaterial: CrownMaterial3d.goldPolished,
      centerMaterial: CrownMaterial3d.pearl,
    );
    b.addFivePetalBlossomDrop(
      center: _cyl(rOut + 0.016, 0.0, -0.62),
      normal: _cylNormal(0.0),
      upAxis: const Vec3(0, 1, 0),
      radius: 0.072,
      petalMaterial: CrownMaterial3d.goldPolished,
      centerMaterial: CrownMaterial3d.pearl,
    );

    for (final side in [-1.0, 1.0]) {
      final pCenter = _cyl(rOut + 0.018, 0.0, -0.37);
      final pMid = _cyl(rOut + 0.020, side * 0.44, -0.36);
      final pCorner = _cyl(rOut + 0.020, side * 0.84, -0.35);

      addGoldenChainSwag(p0: pCenter, p1: pMid, sag: 0.18, beads: 11);
      addGoldenChainSwag(
          p0: _cyl(rOut + 0.018, 0.0, -0.35), p1: pMid, sag: 0.11, beads: 9);
      addGoldenChainSwag(p0: pMid, p1: pCorner, sag: 0.16, beads: 10);

      final pWingA = _cyl(0.92, side * 1.14, -0.14);
      addGoldenChainSwag(p0: pCorner, p1: pWingA, sag: 0.14, beads: 9);

      final pRear1 = _cyl(rOut + 0.018, side * 2.24, -0.35);
      final pRear2 = _cyl(rOut + 0.018, side * 2.74, -0.35);
      final pRear3 = _cyl(rOut + 0.018, side * 3.10, -0.35);
      addGoldenChainSwag(p0: pRear1, p1: pRear2, sag: 0.14, beads: 9);
      addGoldenChainSwag(p0: pRear2, p1: pRear3, sag: 0.13, beads: 8);

      // Large Hero 5-Petal Gold Blossom with Pearl Center (±25°, y = -0.58)
      addStem(_cyl(rOut + 0.018, side * 0.44, -0.36), 0.21);
      b.addFivePetalBlossomDrop(
        center: _cyl(rOut + 0.018, side * 0.44, -0.58),
        normal: _cylNormal(side * 0.44),
        upAxis: const Vec3(0, 1, 0),
        radius: 0.072,
        petalMaterial: CrownMaterial3d.goldPolished,
        centerMaterial: CrownMaterial3d.pearl,
      );

      // Outer Honey Citrine Teardrop Pendants (±45°, ±59°)
      addStem(_cyl(rOut + 0.018, side * 0.78, -0.35), 0.10);
      b.addCrystalBriolette(
        topAttach: _cyl(rOut + 0.018, side * 0.78, -0.45),
        length: 0.135,
        maxRadius: 0.032,
        material: CrownMaterial3d.citrineGold,
      );

      addStem(_cyl(0.90, side * 1.03, -0.28), 0.10);
      b.addCrystalBriolette(
        topAttach: _cyl(0.90, side * 1.03, -0.38),
        length: 0.125,
        maxRadius: 0.030,
        material: CrownMaterial3d.citrineGold,
      );

      // Rear Floral Blossom Drops (±142°)
      addStem(_cyl(rOut + 0.018, side * 2.48, -0.35), 0.16);
      b.addFivePetalBlossomDrop(
        center: _cyl(rOut + 0.018, side * 2.48, -0.52),
        normal: _cylNormal(side * 2.48),
        upAxis: const Vec3(0, 1, 0),
        radius: 0.060,
        petalMaterial: CrownMaterial3d.goldPolished,
        centerMaterial: CrownMaterial3d.pearl,
      );
    }

    final mesh = b.build();
    assert(
      mesh.vertexCount < 65535,
      'GoldenBlossom3dModel vertexCount (${mesh.vertexCount}) exceeds Uint16 limit 65535',
    );
    return mesh;
  }
}

/// CustomPainter rendering the true 3D Golden Blossom Goddess crown model with
/// full yaw, pitch, zoom, sculpted golden roses & blossoms, honey citrines & wireframe toggle.
class GoldenBlossom3dCrownPainter extends CustomPainter {
  final double yaw;
  final double pitch;
  final Color glowColor;
  final bool enableShadow;
  final double zoom;
  final bool wireframeOverlay;

  const GoldenBlossom3dCrownPainter({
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
      mesh: GoldenBlossom3dModel.mesh,
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }

  @override
  bool shouldRepaint(covariant GoldenBlossom3dCrownPainter old) =>
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.glowColor != glowColor ||
      old.enableShadow != enableShadow ||
      old.zoom != zoom ||
      old.wireframeOverlay != wireframeOverlay;
}
