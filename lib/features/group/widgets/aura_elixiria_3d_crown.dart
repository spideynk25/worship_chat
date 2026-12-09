import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';

/// Builds and caches the true 3D multi-part jewelry CAD mesh of the
/// **Aura Elixiria Goddess Crown**:
/// - Hollow solid 360° engraved circlet band (inner wall + outer recessed channel + bevel lips)
/// - Dual 360° pearl rails & 3-knuckle rear hinge clasp (`180°`)
/// - Forehead diadem cartouche with raised golden S-scrolls & pierced lotus gallery
/// - Full jewel suite (hero center Citrine, flanking Emerald/Ruby/Amethyst/Garnets,
///   profile Sapphire/Aquamarine/Emerald step-cuts, oval sapphire temple medallions)
/// - 7 multi-tier sculpted 3D golden lotuses & buds + apex teardrop sky-blue sapphire
/// - Twin swept pierced filigree wings curving back around the temples in 3D space
/// - 360° catenary pearl festoons, 5-petal enamel blossom charms & crystal briolettes.
class AuraElixiria3dModel {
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
    final frontPull = _smoothstep(1.05, 0.0, absTheta);
    final cusp = math.pow(_smoothstep(0.32, 0.0, absTheta), 1.4).toDouble();
    return -0.36 - 0.06 * frontPull - 0.04 * cusp;
  }

  static double _bandTopY(double absTheta) {
    final shoulder = _smoothstep(1.10, 0.42, absTheta);
    final centralDome = math.pow(_smoothstep(0.60, 0.0, absTheta), 1.3).toDouble();
    return -0.02 + 0.14 * shoulder + 0.10 * centralDome;
  }

  static CrownMesh3dData _build() {
    final b = MeshBuilder3d();

    const double rIn = 0.77;
    const double rOut = 0.87;
    const int ringSegs = 64;

    // ── 1. Hollow Solid 360° Circlet Band (outer + inner + beveled rims) ───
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

    // ── 2. Dual 360° Pearl Rails (Sides & Rear) ────────────────────────────
    for (final side in [-1.0, 1.0]) {
      const int pearlRailCount = 22;
      for (int i = 0; i < pearlRailCount; i++) {
        final t = i / (pearlRailCount - 1);
        final theta = side * (0.95 + t * (3.02 - 0.95));
        final absT = theta.abs();
        final topY = _bandTopY(absT) - 0.002;
        final botY = _bandBottomY(absT) + 0.002;
        b.addSphere(
          center: _cyl(rOut + 0.018, theta, topY),
          radius: 0.026,
          stacks: 4,
          slices: 6,
          material: CrownMaterial3d.pearl,
          aoBase: 0.78,
          aoTop: 1.0,
          layerBias: 0.002,
        );
        b.addSphere(
          center: _cyl(rOut + 0.018, theta, botY),
          radius: 0.026,
          stacks: 4,
          slices: 6,
          material: CrownMaterial3d.pearl,
          aoBase: 0.74,
          aoTop: 0.98,
          layerBias: 0.002,
        );
      }
    }

    // ── 3. Rear 3-Knuckle Hinged Clasp at 180° (Matches Rear Photo) ────────
    {
      const double pi = math.pi;
      for (final side in [-1.0, 1.0]) {
        final th = pi + side * 0.055;
        b.addSweptTube(
          points: [
            _cyl(rOut + 0.015, th, -0.34),
            _cyl(rOut + 0.022, th, -0.19),
            _cyl(rOut + 0.015, th, -0.04),
          ],
          radii: const [0.015, 0.018, 0.015],
          sides: 6,
          material: CrownMaterial3d.goldPolished,
          layerBias: 0.003,
        );
      }
      for (final segY in [(-0.33, -0.24), (-0.23, -0.14), (-0.13, -0.04)]) {
        b.addSweptTube(
          points: [
            _cyl(rOut + 0.024, pi, segY.$1),
            _cyl(rOut + 0.028, pi, (segY.$1 + segY.$2) * 0.5),
            _cyl(rOut + 0.024, pi, segY.$2),
          ],
          radii: const [0.025, 0.028, 0.025],
          sides: 8,
          material: CrownMaterial3d.goldPolished,
          layerBias: 0.004,
        );
      }
      b.addSphere(
        center: _cyl(rOut + 0.024, pi, -0.028),
        radius: 0.022,
        stacks: 4,
        slices: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.005,
      );
      b.addSphere(
        center: _cyl(rOut + 0.024, pi, -0.342),
        radius: 0.022,
        stacks: 4,
        slices: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.005,
      );
    }

    // ── 4. Side & Rear Raised 3D Filigree Scrollwork + Temple Clasp Rosettes
    void addBandScrollPanel(double thetaCenter, double spanHalf, {bool withRosette = true}) {
      for (final dir in [-1.0, 1.0]) {
        // Upper & lower symmetrical S-scroll tendrils
        for (final yFlip in [-1.0, 1.0]) {
          final pts = <Vec3>[];
          final rads = <double>[];
          for (int k = 0; k <= 8; k++) {
            final t = k / 8.0;
            final a = t * math.pi * 1.45;
            final spiralR = 0.044 * (1.0 - t * 0.42);
            final dt = dir * ((t * 0.85 * spanHalf) + math.cos(a) * spiralR * 0.62);
            final dy = -0.19 + yFlip * (0.026 + math.sin(a) * spiralR * 0.90);
            pts.add(_cyl(rOut + 0.005, thetaCenter + dt, dy));
            rads.add(0.009 - t * 0.0025);
          }
          b.addSweptTube(
            points: pts,
            radii: rads,
            sides: 5,
            material: CrownMaterial3d.goldPolished,
            layerBias: 0.0025,
          );
        }
      }
      if (withRosette) {
        // 4-petal filigree gold rosette boss + micro pearl center
        for (int p = 0; p < 4; p++) {
          final pa = p * math.pi * 0.5 + math.pi * 0.25;
          b.addSphere(
            center: _cyl(
              rOut + 0.007,
              thetaCenter + math.cos(pa) * 0.028,
              -0.19 + math.sin(pa) * 0.026,
            ),
            radius: 0.013,
            stacks: 3,
            slices: 5,
            material: CrownMaterial3d.goldPolished,
            layerBias: 0.0028,
          );
        }
        b.addSphere(
          center: _cyl(rOut + 0.011, thetaCenter, -0.19),
          radius: 0.016,
          stacks: 4,
          slices: 5,
          material: CrownMaterial3d.pearl,
          layerBias: 0.0032,
        );
      }
    }

    for (final side in [-1.0, 1.0]) {
      // Continuous filigree scroll bays filling the full side & rear circumference
      addBandScrollPanel(side * 1.12, 0.11, withRosette: false); // 64°
      addBandScrollPanel(side * 1.40, 0.10, withRosette: false); // 80°
      addBandScrollPanel(side * 1.68, 0.10, withRosette: false); // 96°
      addBandScrollPanel(side * 1.96, 0.10, withRosette: true); // 112°
      addBandScrollPanel(side * 2.22, 0.10, withRosette: false); // 127°
      addBandScrollPanel(side * 2.60, 0.14, withRosette: true); // 149°
      addBandScrollPanel(side * 2.95, 0.12, withRosette: true); // 169°

      void addBandOctGem(double deg, CrownMaterial3d mat, {double w = 0.055, double h = 0.068}) {
        final th = side * deg * math.pi / 180.0;
        b.addOctagonStepGem(
          center: _cyl(rOut + 0.015, th, -0.19),
          normal: _cylNormal(th),
          upAxis: const Vec3(0, 1, 0),
          halfW: w,
          halfH: h,
          height: 0.038,
          material: mat,
          layerBias: 0.004,
        );
      }

      addBandOctGem(71, CrownMaterial3d.sapphireBlue, w: 0.050, h: 0.062);
      addBandOctGem(89, CrownMaterial3d.aquaBlue, w: 0.048, h: 0.062);
      addBandOctGem(104, CrownMaterial3d.emeraldGreen, w: 0.052, h: 0.066);
      addBandOctGem(120, CrownMaterial3d.sapphireBlue, w: 0.048, h: 0.062);
      addBandOctGem(160, CrownMaterial3d.rubyPink, w: 0.046, h: 0.058);

      // Ornate Oval Sapphire Temple Medallion Clasp at ±137°
      final medTh = side * 137.0 * math.pi / 180.0;
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.022, medTh, -0.19),
        normal: _cylNormal(medTh),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.062,
        radiusY: 0.095,
        height: 0.048,
        material: CrownMaterial3d.sapphireBlue,
        facets: 10,
        paveBeads: 14,
        layerBias: 0.0045,
      );
      b.addSphere(
        center: _cyl(rOut + 0.024, medTh - side * 0.095, -0.19),
        radius: 0.028,
        stacks: 4,
        slices: 6,
        material: CrownMaterial3d.pearl,
        layerBias: 0.0048,
      );
      b.addSphere(
        center: _cyl(rOut + 0.024, medTh + side * 0.095, -0.19),
        radius: 0.028,
        stacks: 4,
        slices: 6,
        material: CrownMaterial3d.pearl,
        layerBias: 0.0048,
      );
    }

    // ── 5. Front Diadem Cartouche, Raised Scrollwork & Hero Jewels ─────────
    {
      final archPts = <Vec3>[];
      final archRads = <double>[];
      const int nArch = 32;
      for (int i = 0; i <= nArch; i++) {
        final t = i / nArch;
        final th = -0.98 + t * 1.96;
        final absT = th.abs();
        final y = _bandTopY(absT) - 0.002;
        archPts.add(_cyl(rOut + 0.018, th, y));
        archRads.add(0.013 + 0.004 * (1.0 - absT));
      }
      b.addSweptTube(
        points: archPts,
        radii: archRads,
        sides: 7,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.006,
      );

      final lowerArchPts = <Vec3>[];
      final lowerRads = <double>[];
      for (int i = 0; i <= nArch; i++) {
        final t = i / nArch;
        final th = -0.98 + t * 1.96;
        final absT = th.abs();
        final y = _bandBottomY(absT) + 0.002;
        lowerArchPts.add(_cyl(rOut + 0.018, th, y));
        lowerRads.add(0.012 + 0.004 * (1.0 - absT));
      }
      b.addSweptTube(
        points: lowerArchPts,
        radii: lowerRads,
        sides: 7,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.006,
      );
    }

    // Symmetric smooth Catmull-Rom S-scroll filigree vines flanking the hero oval & temple spires
    for (final side in [-1.0, 1.0]) {
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.018, 0.0, 0.09),
          _cyl(rOut + 0.020, side * 0.14, 0.06),
          _cyl(rOut + 0.020, side * 0.28, -0.11),
          _cyl(rOut + 0.020, side * 0.22, -0.32),
          _cyl(rOut + 0.018, 0.0, -0.39),
        ],
        controlRadii: const [0.015, 0.016, 0.016, 0.015, 0.016],
        subdivs: 4,
        sides: 7,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.003,
      );

      // Rich curling filigree scrollwork in front cheek panels (upper & lower double S-scrolls)
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.015, side * 0.30, -0.25),
          _cyl(rOut + 0.017, side * 0.44, -0.11),
          _cyl(rOut + 0.019, side * 0.60, -0.05),
          _cyl(rOut + 0.018, side * 0.68, -0.17),
          _cyl(rOut + 0.017, side * 0.56, -0.26),
        ],
        controlRadii: const [0.014, 0.016, 0.015, 0.013, 0.011],
        subdivs: 4,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0028,
      );
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.016, side * 0.28, -0.04),
          _cyl(rOut + 0.018, side * 0.40, 0.04),
          _cyl(rOut + 0.018, side * 0.52, -0.02),
          _cyl(rOut + 0.017, side * 0.48, -0.12),
        ],
        controlRadii: const [0.012, 0.014, 0.013, 0.010],
        subdivs: 4,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0028,
      );
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.015, side * 0.72, -0.08),
          _cyl(rOut + 0.017, side * 0.84, -0.05),
          _cyl(rOut + 0.017, side * 0.90, -0.18),
          _cyl(rOut + 0.016, side * 0.82, -0.27),
        ],
        controlRadii: const [0.012, 0.013, 0.012, 0.010],
        subdivs: 4,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0028,
      );

      // Sculpted Double-Rail Open Peaked Arch Finial at temple shoulder (±44°)
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.014, side * 0.60, 0.02),
          _cyl(rOut + 0.020, side * 0.68, 0.20),
          _cyl(rOut + 0.022, side * 0.74, 0.33),
          _cyl(rOut + 0.020, side * 0.80, 0.18),
          _cyl(rOut + 0.014, side * 0.86, 0.02),
        ],
        controlRadii: const [0.016, 0.018, 0.015, 0.017, 0.016],
        subdivs: 3,
        sides: 7,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.003,
      );
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.010, side * 0.66, 0.06),
          _cyl(rOut + 0.015, side * 0.74, 0.24),
          _cyl(rOut + 0.010, side * 0.81, 0.06),
        ],
        controlRadii: const [0.011, 0.013, 0.011],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.goldRecessed,
        layerBias: 0.0022,
      );
    }

    // Hero Center Faceted Oval Citrine + Dense Pave Pearl Halo
    b.addFacetedGemstone(
      center: _cyl(rOut + 0.034, 0.0, -0.15),
      normal: _cylNormal(0.0, 0.02),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.132,
      radiusY: 0.175,
      height: 0.072,
      material: CrownMaterial3d.citrineGold,
      facets: 12,
      paveBeads: 32,
      layerBias: 0.005,
    );

    // Small Amethyst Oval right above hero citrine
    b.addFacetedGemstone(
      center: _cyl(rOut + 0.030, 0.0, 0.115),
      normal: _cylNormal(0.0, 0.08),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.038,
      radiusY: 0.056,
      height: 0.034,
      material: CrownMaterial3d.amethystPurple,
      facets: 8,
      layerBias: 0.0045,
    );

    // Flanking Emerald (Left) & Ruby Magenta (Right)
    b.addFacetedGemstone(
      center: _cyl(rOut + 0.026, -0.25, -0.17),
      normal: _cylNormal(-0.25),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.054,
      radiusY: 0.072,
      height: 0.044,
      material: CrownMaterial3d.emeraldGreen,
      facets: 10,
      layerBias: 0.0045,
    );
    b.addFacetedGemstone(
      center: _cyl(rOut + 0.026, 0.25, -0.17),
      normal: _cylNormal(0.25),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.054,
      radiusY: 0.072,
      height: 0.044,
      material: CrownMaterial3d.rubyPink,
      facets: 10,
      layerBias: 0.0045,
    );

    // Asymmetric Multi-Gem Accents
    b.addFacetedGemstone(
      center: _cyl(rOut + 0.022, -0.56, -0.18),
      normal: _cylNormal(-0.56),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.042,
      radiusY: 0.052,
      height: 0.034,
      material: CrownMaterial3d.garnetRed,
      facets: 8,
      layerBias: 0.004,
    );
    b.addFacetedGemstone(
      center: _cyl(rOut + 0.022, 0.56, -0.16),
      normal: _cylNormal(0.56),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.052,
      radiusY: 0.064,
      height: 0.040,
      material: CrownMaterial3d.citrineGold,
      facets: 8,
      layerBias: 0.004,
    );
    b.addFacetedGemstone(
      center: _cyl(rOut + 0.020, -0.78, -0.19),
      normal: _cylNormal(-0.78),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.040,
      radiusY: 0.050,
      height: 0.032,
      material: CrownMaterial3d.emeraldGreen,
      facets: 8,
      layerBias: 0.004,
    );
    b.addFacetedGemstone(
      center: _cyl(rOut + 0.020, 0.78, -0.19),
      normal: _cylNormal(0.78),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.044,
      radiusY: 0.054,
      height: 0.034,
      material: CrownMaterial3d.amethystPurple,
      facets: 8,
      layerBias: 0.004,
    );

    // Temple Peaked Fin Jewels & Lower Hero Pearl Bosses
    b.addFacetedGemstone(
      center: _cyl(rOut + 0.024, -0.74, 0.14),
      normal: _cylNormal(-0.74, 0.08),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.034,
      radiusY: 0.046,
      height: 0.030,
      material: CrownMaterial3d.amethystPurple,
      facets: 8,
      layerBias: 0.0045,
    );
    b.addFacetedGemstone(
      center: _cyl(rOut + 0.024, 0.74, 0.14),
      normal: _cylNormal(0.74, 0.08),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.034,
      radiusY: 0.046,
      height: 0.030,
      material: CrownMaterial3d.aquaBlue,
      facets: 8,
      layerBias: 0.0045,
    );

    for (final side in [-1.0, 1.0]) {
      b.addSphere(
        center: _cyl(rOut + 0.026, side * 0.43, -0.34),
        radius: 0.036,
        stacks: 5,
        slices: 8,
        material: CrownMaterial3d.pearl,
        layerBias: 0.0045,
      );
      b.addSphere(
        center: _cyl(rOut + 0.024, side * 0.85, -0.31),
        radius: 0.033,
        stacks: 5,
        slices: 8,
        material: CrownMaterial3d.pearl,
        layerBias: 0.0045,
      );
    }

    // ── 6. Pierced Golden Filigree Lotus Gallery & 7 Sculpted 3D Lotuses ───
    // Curving calligraphic lotus vine stems rising cleanly on the outer gallery rim
    for (final side in [-1.0, 1.0]) {
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut - 0.008, side * 0.04, 0.02),
          _cyl(rIn + 0.045, side * 0.20, 0.16),
          _cyl(rIn + 0.032, side * 0.34, 0.36),
          _cyl(rIn + 0.025, side * 0.34, 0.49),
        ],
        controlRadii: const [0.020, 0.018, 0.016, 0.014],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        ao: 0.88,
        layerBias: 0.001,
      );
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut - 0.008, side * 0.18, 0.01),
          _cyl(rIn + 0.046, side * 0.42, 0.12),
          _cyl(rIn + 0.035, side * 0.54, 0.22),
        ],
        controlRadii: const [0.018, 0.017, 0.014],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        ao: 0.86,
        layerBias: 0.001,
      );
      // Graceful S-scroll lattice loop behind lotuses
      b.addSmoothTube(
        controlPoints: [
          _cyl(rIn + 0.048, side * 0.10, 0.10),
          _cyl(rIn + 0.042, side * 0.24, 0.24),
          _cyl(rIn + 0.042, side * 0.40, 0.18),
          _cyl(rIn + 0.048, side * 0.34, 0.08),
        ],
        controlRadii: const [0.013, 0.014, 0.013, 0.011],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.goldRecessed,
        ao: 0.84,
        layerBias: 0.001,
      );
    }
    b.addSweptTube(
      points: [
        _cyl(rOut - 0.008, 0.0, 0.04),
        _cyl(rIn + 0.045, 0.0, 0.18),
        _cyl(rIn + 0.028, 0.0, 0.30),
      ],
      radii: const [0.022, 0.019, 0.017],
      sides: 6,
      material: CrownMaterial3d.goldPolished,
      ao: 0.88,
      layerBias: 0.001,
    );
    // Connecting horizontal pierced gallery arch + lower filigree scrolls behind lotuses
    {
      final galPts = <Vec3>[];
      final galRads = <double>[];
      for (int i = 0; i <= 18; i++) {
        final t = i / 18.0;
        final th = -0.68 + t * 1.36;
        final archY = 0.12 + 0.12 * math.cos(th * 2.0);
        galPts.add(_cyl(rIn + 0.046, th, archY));
        galRads.add(0.015);
      }
      b.addSweptTube(
        points: galPts,
        radii: galRads,
        sides: 6,
        material: CrownMaterial3d.goldRecessed,
        ao: 0.82,
      );
    }

    void addLotusBlossom3d({
      required double theta,
      required double radius,
      required double y,
      required double scale,
      int outerCount = 8,
      int innerCount = 6,
    }) {
      final c = _cyl(radius, theta, y);
      final radial = _cylNormal(theta);
      final tangentR = Vec3(math.cos(theta), 0, -math.sin(theta));
      final axisUp = (const Vec3(0, 0.88, 0) + radial * 0.46).normalized();
      final locRight = (tangentR - axisUp * tangentR.dot(axisUp)).normalized();
      final locFwd = axisUp.cross(locRight).normalized();

      // Golden fluted seedpod receptacle in heart of blossom
      b.addSphere(
        center: c + axisUp * (0.045 * scale),
        radius: 0.075 * scale,
        stacks: 5,
        slices: 8,
        material: CrownMaterial3d.goldRecessed,
        scale: const Vec3(1.0, 0.72, 1.0),
        aoBase: 0.65,
        aoTop: 1.0,
      );
      b.addSphere(
        center: c + axisUp * (0.082 * scale),
        radius: 0.056 * scale,
        stacks: 4,
        slices: 8,
        material: CrownMaterial3d.goldPolished,
        scale: const Vec3(1.0, 0.45, 1.0),
        aoBase: 0.85,
        aoTop: 1.0,
      );

      void addTier({
        required int count,
        required double angleOffset,
        required double flareRad,
        required double petalLen,
        required double petalWidth,
        required double liftY,
        required double radialOff,
        required double backBend,
        required double cupDepth,
        required double aoBase,
      }) {
        for (int k = 0; k < count; k++) {
          final phi = angleOffset + math.pi * 2.0 * k / count;
          final dirOut = (locFwd * math.cos(phi) + locRight * math.sin(phi)).normalized();
          final rightVec = dirOut.cross(axisUp).normalized();
          final petalDir = (dirOut * math.sin(flareRad) + axisUp * math.cos(flareRad)).normalized();
          final pOut = rightVec.cross(petalDir).normalized();
          b.addSculptedPetal(
            baseCenter: c + dirOut * (radialOff * scale) + axisUp * (liftY * scale),
            forwardDir: petalDir,
            rightDir: rightVec,
            outwardDir: pOut,
            length: petalLen * scale,
            maxWidth: petalWidth * scale,
            cupDepth: cupDepth * scale,
            thickness: 0.022 * scale,
            backBend: backBend,
            lengthSteps: 5,
            widthSteps: 4,
            material: CrownMaterial3d.goldPolished,
            innerMaterial: CrownMaterial3d.goldPolished,
            aoBase: aoBase,
            aoTip: 1.0,
          );
        }
      }

      // Outer wide lush blooming lotus petals cupping gently upward at tip
      addTier(
        count: outerCount,
        angleOffset: 0.0,
        flareRad: 1.18,
        petalLen: 0.215,
        petalWidth: 0.135,
        liftY: 0.015,
        radialOff: 0.036,
        backBend: 0.14,
        cupDepth: 0.026,
        aoBase: 0.56,
      );
      // Mid overlapping cupped lotus petals
      addTier(
        count: innerCount + 1,
        angleOffset: math.pi / (innerCount + 1),
        flareRad: 0.72,
        petalLen: 0.195,
        petalWidth: 0.115,
        liftY: 0.038,
        radialOff: 0.032,
        backBend: 0.22,
        cupDepth: 0.024,
        aoBase: 0.65,
      );
      // Inner upright petals cupping receptacle
      addTier(
        count: innerCount,
        angleOffset: 0.25,
        flareRad: 0.36,
        petalLen: 0.160,
        petalWidth: 0.092,
        liftY: 0.056,
        radialOff: 0.028,
        backBend: 0.28,
        cupDepth: 0.020,
        aoBase: 0.74,
      );
    }

    // Center Hero Blooming Lotus
    addLotusBlossom3d(
      theta: 0.0,
      radius: 0.76,
      y: 0.30,
      scale: 1.06,
      outerCount: 8,
      innerCount: 6,
    );

    // Upper & Lower Symmetrical Lotuses + Closed Lotus Buds
    for (final side in [-1.0, 1.0]) {
      addLotusBlossom3d(
        theta: side * 0.34,
        radius: 0.75,
        y: 0.52,
        scale: 0.80,
        outerCount: 7,
        innerCount: 5,
      );
      addLotusBlossom3d(
        theta: side * 0.54,
        radius: 0.80,
        y: 0.23,
        scale: 0.76,
        outerCount: 7,
        innerCount: 5,
      );

      // Closed Sculpted Teardrop Lotus Bud (petals cup inward to form a plump bud tip!)
      final budTh = side * 0.72;
      final budBase = _cyl(0.83, budTh, 0.30);
      final radial = _cylNormal(budTh);
      final tangentR = Vec3(math.cos(budTh), 0, -math.sin(budTh));
      final budAxis = (const Vec3(0, 0.94, 0) + radial * 0.32).normalized();
      final bRight = (tangentR - budAxis * tangentR.dot(budAxis)).normalized();
      final bFwd = budAxis.cross(bRight).normalized();
      b.addSphere(
        center: budBase + budAxis * 0.075,
        radius: 0.056,
        stacks: 5,
        slices: 7,
        material: CrownMaterial3d.goldRecessed,
        scale: const Vec3(0.82, 1.35, 0.82),
        aoBase: 0.65,
        aoTop: 0.98,
      );
      for (int k = 0; k < 5; k++) {
        final phi = math.pi * 2.0 * k / 5.0;
        final dir = (bFwd * math.cos(phi) + bRight * math.sin(phi)).normalized();
        final rw = dir.cross(budAxis).normalized();
        final fDir = (budAxis * 0.88 + dir * 0.42).normalized();
        b.addSculptedPetal(
          baseCenter: budBase + dir * 0.012,
          forwardDir: fDir,
          rightDir: rw,
          outwardDir: dir,
          length: 0.175,
          maxWidth: 0.095,
          cupDepth: 0.024,
          thickness: 0.020,
          backBend: -0.44,
          lengthSteps: 5,
          widthSteps: 3,
          material: CrownMaterial3d.goldPolished,
          aoBase: 0.70,
          aoTip: 1.0,
        );
      }
      b.addSmoothTube(
        controlPoints: [
          _cyl(0.84, budTh * 0.95, 0.12),
          _cyl(0.83, budTh * 0.98, 0.22),
          _cyl(0.83, budTh, 0.31),
        ],
        controlRadii: const [0.019, 0.017, 0.016],
        subdivs: 3,
        sides: 6,
      );
    }

    // ── 7. Apex Teardrop Sky-Blue Diamond / Sapphire (Both Front & Back) ───
    b.addTeardropGemMount(
      center: _cyl(0.71, 0.0, 0.80),
      normal: _cylNormal(0.0, 0.06),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.145,
      heightUp: 0.23,
      heightDown: 0.155,
      depthHalf: 0.056,
      material: CrownMaterial3d.skySapphire,
      segments: 16,
      haloBeads: 28,
      layerBias: 0.003,
    );
    for (final side in [-1.0, 1.0]) {
      b.addSweptTube(
        points: [
          _cyl(0.74, side * 0.10, 0.38),
          _cyl(0.72, side * 0.06, 0.56),
          _cyl(0.71, side * 0.02, 0.66),
        ],
        radii: const [0.020, 0.018, 0.016],
        sides: 6,
        material: CrownMaterial3d.goldPolished,
      );
    }

    // ── 8. Twin Wide-Fanning Swept 3D Celestial Filigree Wings ─────────────
    for (final side in [-1.0, 1.0]) {
      // Diagonal curved cylindrical wing manifold visible in BOTH 0° front & 90° profile:
      // u: 0 (temple root) -> 1 (soaring upper crescent tip)
      // v: 0 (inner/rear scalloped chord near crown body) -> 1 (outer sweeping wing ridge)
      Vec3 wingSurface(double u, double v) {
        // Outer crescent ridge flares wide laterally (r up to 1.33) then curls inward smoothly at apex tip
        final thLead = side * (0.98 + 0.46 * math.sin(u * math.pi * 0.84));
        final rLead = 0.88 + 0.46 * math.pow(math.sin(u * math.pi * 0.68), 0.72);
        final yLead = -0.04 + 0.36 * u + 0.54 * u * u;

        // Inner / trailing chord stays nearer crown rim & sweeps back in Z to ~106°, with subtle 3D camber
        final thTrail = side * (0.94 + 0.86 * math.sin(u * math.pi * 0.68));
        final rTrail = 0.85 + 0.16 * u;
        final yTrail = -0.06 + 0.34 * u + 0.52 * math.pow(u, 1.75);

        final chordFade = math.pow(1.0 - math.pow(u, 2.3), 0.75).toDouble();
        final th = ui.lerpDouble(thLead, thTrail, (1.0 - v) * (0.20 + 0.80 * chordFade))!;
        final r = ui.lerpDouble(rTrail, rLead, v)! + 0.065 * math.sin(v * math.pi) * chordFade;
        final y = ui.lerpDouble(yTrail, yLead, v)!;
        return _cyl(r, th, y);
      }

      // Primary Outer Sculpted Crescent Spine tapering smoothly to a celestial wingtip point
      {
        final pts = <Vec3>[];
        final rads = <double>[];
        const steps = 22;
        for (int i = 0; i <= steps; i++) {
          final u = i / steps;
          pts.add(wingSurface(u, 1.0));
          final tipTaper = 1.0 - math.pow(u, 2.2);
          rads.add(0.026 * tipTaper + 0.0025);
        }
        b.addSweptTube(
          points: pts,
          radii: rads,
          sides: 8,
          material: CrownMaterial3d.goldPolished,
          ao: 0.98,
        );
      }

      // Parallel Inner Pierced Border Spine (v = 0.84) tapering cleanly to tip
      {
        final pts = <Vec3>[];
        final rads = <double>[];
        const steps = 20;
        for (int i = 0; i <= steps; i++) {
          final u = i / steps;
          pts.add(wingSurface(u, 0.84));
          rads.add(0.015 * (1.0 - math.pow(u, 2.0)) + 0.002);
          if (i >= 2 && i <= 17 && i.isEven) {
            b.addSphere(
              center: wingSurface(u, 0.92),
              radius: 0.014 * (1.0 - 0.55 * u),
              stacks: 4,
              slices: 5,
              material: CrownMaterial3d.goldPolished,
            );
          }
        }
        b.addSweptTube(
          points: pts,
          radii: rads,
          sides: 6,
          material: CrownMaterial3d.goldPolished,
          ao: 0.95,
        );
      }

      // Broad Scalloped Lower / Trailing Wing Arch (v = 0.04 -> smoothly up to tip)
      {
        final pts = <Vec3>[];
        final rads = <double>[];
        const steps = 22;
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

      // 6 Smoothly Arched Feather Rib Vanes + Flowing Filigree Scroll Curls
      for (int f = 0; f < 6; f++) {
        final fFrac = f / 5.0;
        final uRoot = 0.06 + f * 0.11;
        final uMid = uRoot + 0.18 * (1.0 - 0.35 * fFrac);
        final uTip = math.min(0.32 + f * 0.125, 0.96);

        final p0 = wingSurface(uRoot, 0.08 + 0.12 * fFrac);
        final p1 = wingSurface(uMid, 0.38 + 0.25 * fFrac);
        final p2 = wingSurface(uTip, 0.82);

        b.addSmoothTube(
          controlPoints: [
            p0,
            p1,
            p2,
            wingSurface(uTip - 0.04, 0.72),
          ],
          controlRadii: const [0.015, 0.014, 0.011, 0.006],
          subdivs: 4,
          sides: 6,
          material: CrownMaterial3d.goldPolished,
          ao: 0.95,
        );

        // Smoothly curved scalloped feather tip lobe along trailing wing edge
        if (f > 0) {
          final tipStart = wingSurface(uRoot, 0.06 + 0.10 * fFrac);
          final tipEnd = wingSurface(uRoot + 0.16, 0.22 + 0.15 * fFrac);
          b.addSmoothTube(
            controlPoints: [
              tipStart,
              wingSurface(uRoot + 0.08, 0.02 + 0.12 * fFrac),
              tipEnd,
            ],
            controlRadii: const [0.012, 0.014, 0.010],
            subdivs: 4,
            sides: 6,
            material: CrownMaterial3d.goldPolished,
            ao: 0.92,
          );
        }

        // Smooth Filigree C-Scroll Curl inside open feather bay
        final bayU = (uRoot + uTip) * 0.5;
        final bayV = 0.32 + 0.22 * fFrac;
        b.addSmoothTube(
          controlPoints: [
            wingSurface(bayU - 0.07, bayV - 0.08),
            wingSurface(bayU - 0.02, bayV + 0.08),
            wingSurface(bayU + 0.06, bayV + 0.02),
            wingSurface(bayU + 0.03, bayV - 0.10),
          ],
          controlRadii: const [0.009, 0.010, 0.009, 0.007],
          subdivs: 4,
          sides: 5,
          material: CrownMaterial3d.goldRecessed,
          ao: 0.88,
        );
      }

      // Wing Shoulder Jewels mounted neatly along leading wing base
      b.addFacetedGemstone(
        center: wingSurface(0.14, 0.72) + _cylNormal(side * 1.0) * 0.015,
        normal: _cylNormal(side * 1.02, 0.08),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.038,
        radiusY: 0.048,
        height: 0.030,
        material: CrownMaterial3d.citrineGold,
        facets: 8,
        layerBias: 0.004,
      );
      b.addFacetedGemstone(
        center: wingSurface(0.28, 0.70) + _cylNormal(side * 1.12) * 0.015,
        normal: _cylNormal(side * 1.12, 0.10),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.030,
        radiusY: 0.040,
        height: 0.026,
        material: CrownMaterial3d.sapphireBlue,
        facets: 8,
        layerBias: 0.004,
      );
    }

    // ── 9. 360° Hanging Catenary Pearl Festoons, Blossoms & Crystal Drops ──
    void addPearlSwag({
      required Vec3 p0,
      required Vec3 p1,
      required double sag,
      required int pearls,
      double pearlRadius = 0.016,
    }) {
      for (int i = 0; i < pearls; i++) {
        final t = (i + 0.5) / pearls;
        final mid = p0 * (1.0 - t) + p1 * t;
        // Bow radially outward slightly from cylinder center so beads drape freely
        final rad = Vec3(mid.x, 0, mid.z).normalized();
        final pt = mid + rad * (math.sin(t * math.pi) * 0.025) - Vec3(0, sag * math.sin(t * math.pi), 0);
        b.addSphere(
          center: pt,
          radius: pearlRadius,
          stacks: 4,
          slices: 5,
          material: CrownMaterial3d.pearl,
          aoBase: 0.80,
          aoTop: 1.0,
          layerBias: 0.002,
        );
      }
    }

    for (final side in [-1.0, 1.0]) {
      final pFrontCenter = _cyl(rOut + 0.015, 0.0, -0.43);
      final pFrontMid = _cyl(rOut + 0.020, side * 0.43, -0.36);
      final pFrontCorner = _cyl(rOut + 0.020, side * 0.85, -0.32);

      // Front double festoons (`0° -> ±25°`) & outer front (`±25° -> ±49°`)
      addPearlSwag(p0: pFrontCenter, p1: pFrontMid, sag: 0.16, pearls: 10);
      addPearlSwag(
        p0: _cyl(rOut + 0.015, 0.0, -0.40),
        p1: pFrontMid,
        sag: 0.10,
        pearls: 9,
      );
      addPearlSwag(p0: pFrontMid, p1: pFrontCorner, sag: 0.15, pearls: 10);

      // Sweeping pearl swags anchored along actual lower wing trailing arch (`54° -> 96°`)
      final pWingA = _cyl(0.92, side * 1.15, -0.06);
      final pWingB = _cyl(1.02, side * 1.48, 0.08);
      final pWingC = _cyl(1.06, side * 1.72, 0.24);
      addPearlSwag(p0: pFrontCorner, p1: pWingA, sag: 0.14, pearls: 9);
      addPearlSwag(p0: pWingA, p1: pWingB, sag: 0.16, pearls: 9);
      addPearlSwag(p0: pWingB, p1: pWingC, sag: 0.14, pearls: 8);

      // Rear Festoons (`±128° -> ±178°` matching back photo!)
      final pRearMed = _cyl(rOut + 0.020, side * 2.24, -0.35);
      final pRearMid = _cyl(rOut + 0.020, side * 2.74, -0.35);
      final pRearClasp = _cyl(rOut + 0.020, side * 3.10, -0.35);
      addPearlSwag(p0: pRearMed, p1: pRearMid, sag: 0.15, pearls: 9);
      addPearlSwag(p0: pRearMid, p1: pRearClasp, sag: 0.14, pearls: 8);
    }

    // Helper: Golden wire bail stem connecting dangling charms cleanly to rim
    void addCharmStem(Vec3 topPt, double dropLen) {
      b.addSweptTube(
        points: [topPt, topPt - Vec3(0, dropLen, 0)],
        radii: const [0.008, 0.007],
        sides: 5,
        material: CrownMaterial3d.goldPolished,
      );
    }

    // Center Double 5-Petal Mother-of-Pearl Blossom Drop
    addCharmStem(_cyl(rOut + 0.015, 0.0, -0.43), 0.15);
    b.addFivePetalBlossomDrop(
      center: _cyl(rOut + 0.015, 0.0, -0.58),
      normal: _cylNormal(0.0),
      upAxis: const Vec3(0, 1, 0),
      radius: 0.068,
    );
    b.addFivePetalBlossomDrop(
      center: _cyl(rOut + 0.015, 0.0, -0.48),
      normal: _cylNormal(0.0),
      upAxis: const Vec3(0, 1, 0),
      radius: 0.048,
    );

    for (final side in [-1.0, 1.0]) {
      addCharmStem(_cyl(rOut + 0.018, side * 0.43, -0.36), 0.15);
      b.addFivePetalBlossomDrop(
        center: _cyl(rOut + 0.018, side * 0.43, -0.52),
        normal: _cylNormal(side * 0.43),
        upAxis: const Vec3(0, 1, 0),
        radius: 0.062,
      );

      addCharmStem(_cyl(rOut + 0.018, side * 2.48, -0.35), 0.15);
      b.addFivePetalBlossomDrop(
        center: _cyl(rOut + 0.018, side * 2.48, -0.51),
        normal: _cylNormal(side * 2.48),
        upAxis: const Vec3(0, 1, 0),
        radius: 0.060,
      );

      addCharmStem(_cyl(rOut + 0.018, side * 2.94, -0.35), 0.14);
      b.addFivePetalBlossomDrop(
        center: _cyl(rOut + 0.018, side * 2.94, -0.49),
        normal: _cylNormal(side * 2.94),
        upAxis: const Vec3(0, 1, 0),
        radius: 0.052,
      );
    }

    // Faceted Translucent Crystal Briolette Teardrop Drops
    for (final side in [-1.0, 1.0]) {
      final anchorFront = _cyl(rOut + 0.02, side * 0.72, -0.35);
      addCharmStem(anchorFront, 0.08);
      b.addCrystalBriolette(
        topAttach: anchorFront - const Vec3(0, 0.08, 0),
        length: 0.125,
        maxRadius: 0.028,
      );

      final anchorWing1 = _cyl(0.98, side * 1.15, -0.05);
      addCharmStem(anchorWing1, 0.16);
      b.addCrystalBriolette(
        topAttach: anchorWing1 - const Vec3(0, 0.16, 0),
        length: 0.118,
        maxRadius: 0.027,
      );

      final anchorWing2 = _cyl(1.10, side * 1.48, 0.08);
      addCharmStem(anchorWing2, 0.16);
      b.addCrystalBriolette(
        topAttach: anchorWing2 - const Vec3(0, 0.16, 0),
        length: 0.114,
        maxRadius: 0.025,
      );

      final anchorRear = _cyl(rOut + 0.02, side * 2.24, -0.35);
      addCharmStem(anchorRear, 0.08);
      b.addCrystalBriolette(
        topAttach: anchorRear - const Vec3(0, 0.08, 0),
        length: 0.118,
        maxRadius: 0.026,
      );
    }

    final mesh = b.build();
    assert(
      mesh.vertexCount < 65535,
      'AuraElixiria3dModel vertexCount (${mesh.vertexCount}) exceeds Uint16 limit 65535',
    );
    return mesh;
  }
}

/// CustomPainter rendering the true 3D Aura Elixiria crown model with full
/// yaw, pitch, zoom, metallic studio reflections, and optional wireframe mode.
class AuraElixiria3dCrownPainter extends CustomPainter {
  final double yaw;
  final double pitch;
  final Color glowColor;
  final bool enableShadow;
  final double zoom;
  final bool wireframeOverlay;

  const AuraElixiria3dCrownPainter({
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
      mesh: AuraElixiria3dModel.mesh,
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }

  @override
  bool shouldRepaint(covariant AuraElixiria3dCrownPainter old) =>
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.glowColor != glowColor ||
      old.enableShadow != enableShadow ||
      old.zoom != zoom ||
      old.wireframeOverlay != wireframeOverlay;
}
