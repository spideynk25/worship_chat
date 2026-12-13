import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';

/// Builds and caches the true 3D multi-part jewelry CAD mesh of the
/// **Supreme Goddess Crown**:
/// - Hollow solid 360° filigree gold circlet with top & bottom pearl rails, rear
///   3-knuckle hinged clasp, oval fire-opal temple medallions, and side sapphires/emeralds
/// - Twin sweeping baroque upper forehead arches inlaid with cobalt blue sapphire pavé,
///   framing 8-point golden stars, pearl cascades, and intricate S-scrollwork
/// - Front jewel triad: central Milky Fire-Opal flanked by Emeralds & Crimson Rubies,
///   cheek Sapphires, outer Fire-Opals, and lower sapphire briolette anchors
/// - Summit imperial oval Royal Sapphire encircled by pearl halo & 24 radiating
///   golden/pearl-tipped starburst rays (double-sided front & back)
/// - Twin swept pierced filigree wings accented with sapphire & ruby feather stones
///   and pearl-beaded outer spines
/// - 360° golden chain & pearl garlands dangling faceted royal sapphire teardrop drops.
class SupremeGoddess3dModel {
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
    final frontDip = _smoothstep(1.05, 0.0, absTheta);
    return -0.35 - 0.025 * frontDip;
  }

  /// Upper band edge matches the iconic gull-wing forehead arch dipping down at
  /// 0° under the radiant apex sapphire sunburst and cresting up around ±36°.
  static double _bandTopY(double absTheta) {
    final crest = math.sin(_smoothstep(1.06, 0.06, absTheta) * math.pi) * 0.25;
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

    // ── 2. Dual 360° Pearl Borders (Sides & Rear) ─────────────────────────
    for (final side in [-1.0, 1.0]) {
      const int beadCount = 22;
      for (int i = 0; i < beadCount; i++) {
        final t = i / (beadCount - 1);
        final theta = side * (0.98 + t * (3.02 - 0.98));
        final absT = theta.abs();
        final topY = _bandTopY(absT) - 0.002;
        final botY = _bandBottomY(absT) + 0.002;
        b.addSphere(
          center: _cyl(rOut + 0.016, theta, topY),
          radius: 0.024,
          stacks: 4,
          slices: 5,
          material: CrownMaterial3d.pearl,
          aoBase: 0.78,
          aoTop: 1.0,
          layerBias: 0.002,
        );
        b.addSphere(
          center: _cyl(rOut + 0.016, theta, botY),
          radius: 0.024,
          stacks: 4,
          slices: 5,
          material: CrownMaterial3d.pearl,
          aoBase: 0.74,
          aoTop: 0.98,
          layerBias: 0.002,
        );
      }
    }

    // ── 3. Rear 3-Knuckle Hinged Clasp (`180°`) & Side/Back Baroque Scrolls ──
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

    void addBandBaroqueScroll(double thetaCenter, double spanHalf, {bool withPearl = true}) {
      for (final dir in [-1.0, 1.0]) {
        for (final yFlip in [-1.0, 1.0]) {
          final ctrl = <Vec3>[];
          final rads = <double>[];
          for (int k = 0; k <= 4; k++) {
            final t = k / 4.0;
            final a = t * math.pi * 1.40;
            final spiralR = 0.045 * (1.0 - t * 0.38);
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
      if (withPearl) {
        b.addSphere(
          center: _cyl(rOut + 0.011, thetaCenter, -0.185),
          radius: 0.017,
          stacks: 4,
          slices: 5,
          material: CrownMaterial3d.pearl,
          layerBias: 0.0032,
        );
      }
    }

    for (final side in [-1.0, 1.0]) {
      addBandBaroqueScroll(side * 1.22, 0.10, withPearl: true);
      addBandBaroqueScroll(side * 1.54, 0.10, withPearl: false);
      addBandBaroqueScroll(side * 1.86, 0.10, withPearl: true);
      addBandBaroqueScroll(side * 2.18, 0.10, withPearl: false);
      addBandBaroqueScroll(side * 2.62, 0.13, withPearl: true);
      addBandBaroqueScroll(side * 2.94, 0.11, withPearl: false);

      void addSideGem(double deg, CrownMaterial3d mat, {double rx = 0.046, double ry = 0.064}) {
        final th = side * deg * math.pi / 180.0;
        b.addFacetedGemstone(
          center: _cyl(rOut + 0.017, th, -0.185),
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

      addSideGem(76, CrownMaterial3d.sapphireBlue);
      addSideGem(96, CrownMaterial3d.rubyPink);
      addSideGem(117, CrownMaterial3d.emeraldGreen);
      addSideGem(160, CrownMaterial3d.sapphireBlue);

      // Oval Opal Temple Medallion at ±138° circled by pavé pearls
      final medTh = side * 138.0 * math.pi / 180.0;
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.022, medTh, -0.185),
        normal: _cylNormal(medTh),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.060,
        radiusY: 0.090,
        height: 0.044,
        material: CrownMaterial3d.opalRainbow,
        facets: 10,
        paveBeads: 14,
        layerBias: 0.0045,
      );
    }

    // ── 4. Forehead Gull-Wing Sapphire Arch Rails & Baroque Scrollwork ──────
    // Top sapphire-inlaid sweep rail tracing the front arches + lower rail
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
        topRad.add(0.016 + 0.004 * _smoothstep(1.0, 0.2, absT));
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

      // Calibré Royal Blue Sapphires inlaid densely along the sweeping gull-wing arches!
      for (final side in [-1.0, 1.0]) {
        const int sapCount = 15;
        for (int s = 0; s < sapCount; s++) {
          final frac = s / (sapCount - 1);
          final th = side * (0.12 + frac * 0.86);
          final absT = th.abs();
          final yPos = _bandTopY(absT) - 0.015;
          b.addFacetedGemstone(
            center: _cyl(rOut + 0.018, th, yPos),
            normal: _cylNormal(th, 0.16),
            upAxis: const Vec3(0, 1, 0),
            radiusX: 0.025,
            radiusY: 0.023,
            height: 0.022,
            material: CrownMaterial3d.sapphireBlue,
            facets: 6,
            withBezel: false,
            layerBias: 0.0068,
            addSparkle: s == 5 || s == 10,
          );
        }
      }
    }

    // Intricate Foreground Baroque S-Scrolls, C-Curls & 8-Pointed Temple Stars
    for (final side in [-1.0, 1.0]) {
      // Lower sweeping wave scroll cradling front Emeralds & central Opal
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.018, 0.0, -0.35),
          _cyl(rOut + 0.022, side * 0.15, -0.32),
          _cyl(rOut + 0.022, side * 0.28, -0.14),
          _cyl(rOut + 0.021, side * 0.48, -0.26),
          _cyl(rOut + 0.022, side * 0.72, -0.16),
          _cyl(rOut + 0.022, side * 0.90, -0.02),
        ],
        controlRadii: const [0.014, 0.015, 0.015, 0.014, 0.015, 0.013],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0045,
      );

      // Upper cheek S-scroll curl hugging under the sapphire gull-wing arch
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.018, side * 0.16, -0.06),
          _cyl(rOut + 0.021, side * 0.34, 0.08),
          _cyl(rOut + 0.020, side * 0.56, 0.10),
          _cyl(rOut + 0.019, side * 0.74, 0.04),
          _cyl(rOut + 0.018, side * 0.64, -0.06),
        ],
        controlRadii: const [0.012, 0.014, 0.014, 0.012, 0.010],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0045,
      );

      // Secondary filigree scroll inside lower outer cheek bay
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.016, side * 0.56, -0.31),
          _cyl(rOut + 0.019, side * 0.68, -0.24),
          _cyl(rOut + 0.018, side * 0.76, -0.30),
        ],
        controlRadii: const [0.011, 0.012, 0.010],
        subdivs: 3,
        sides: 5,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0042,
      );

      // Raised golden 8-pointed celestial star cleanly proud of upper arch cheek (±28°, y = +0.10)
      final starTh = side * 0.49;
      b.addStarburst3d(
        center: _cyl(rOut + 0.026, starTh, 0.10),
        normal: _cylNormal(starTh, 0.06),
        upAxis: const Vec3(0, 1, 0),
        rayCount: 8,
        outerRadius: 0.072,
        altOuterRadius: 0.050,
        innerRadius: 0.022,
        depthHalf: 0.024,
        primaryMaterial: CrownMaterial3d.goldPolished,
        centerBossMaterial: CrownMaterial3d.pearl,
        bossRadius: 0.016,
        layerBias: 0.008,
      );

      // Vertical Pearl Trio Cascade flanking center arches (±24°)
      for (int p = 0; p < 3; p++) {
        b.addSphere(
          center: _cyl(rOut + 0.022, side * 0.39, 0.06 - p * 0.055),
          radius: 0.022,
          stacks: 4,
          slices: 5,
          material: CrownMaterial3d.pearl,
          layerBias: 0.0055,
        );
      }
    }

    // ── 5. Hero Front Jewel Triad: Opals, Emeralds, Rubies & Sapphires ──────
    // Center Milky White Fire-Opal + Pearl Pave Halo (0°, y = -0.21)
    b.addFacetedGemstone(
      center: _cyl(rOut + 0.030, 0.0, -0.21),
      normal: _cylNormal(0.0),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.084,
      radiusY: 0.114,
      height: 0.054,
      material: CrownMaterial3d.opalRainbow,
      facets: 12,
      paveBeads: 20,
      layerBias: 0.006,
    );

    // Center Vertical Crimson Ruby sitting right at center apex V-cleft (0°, y = +0.02)
    b.addFacetedGemstone(
      center: _cyl(rOut + 0.028, 0.0, 0.02),
      normal: _cylNormal(0.0, 0.06),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.058,
      radiusY: 0.078,
      height: 0.046,
      material: CrownMaterial3d.rubyPink,
      facets: 10,
      layerBias: 0.0062,
    );

    for (final side in [-1.0, 1.0]) {
      // Flanking Emeralds inside curved scroll cradles (±16°, y = -0.23)
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.026, side * 0.27, -0.23),
        normal: _cylNormal(side * 0.27),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.048,
        radiusY: 0.056,
        height: 0.038,
        material: CrownMaterial3d.emeraldGreen,
        facets: 8,
        paveBeads: 10,
        layerBias: 0.0058,
      );

      // Pair of small Emeralds framing Opal & Ruby (±10°, y = -0.09)
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.026, side * 0.17, -0.09),
        normal: _cylNormal(side * 0.17),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.028,
        radiusY: 0.032,
        height: 0.026,
        material: CrownMaterial3d.emeraldGreen,
        facets: 8,
        layerBias: 0.0058,
      );

      // Flanking Round Crimson Rubies (±15°, y = -0.04)
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.026, side * 0.25, -0.04),
        normal: _cylNormal(side * 0.25),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.042,
        radiusY: 0.048,
        height: 0.036,
        material: CrownMaterial3d.rubyPink,
        facets: 8,
        layerBias: 0.0058,
      );

      // Cheek Sapphire Rosette (±34°, y = -0.09) circled by mini pearls
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.025, side * 0.59, -0.09),
        normal: _cylNormal(side * 0.59),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.038,
        radiusY: 0.044,
        height: 0.034,
        material: CrownMaterial3d.sapphireBlue,
        facets: 8,
        paveBeads: 10,
        layerBias: 0.0056,
      );

      // Temple Cheek Fire-Opal Oval (±52°, y = -0.19)
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.024, side * 0.90, -0.19),
        normal: _cylNormal(side * 0.90),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.048,
        radiusY: 0.072,
        height: 0.038,
        material: CrownMaterial3d.opalRainbow,
        facets: 10,
        paveBeads: 12,
        layerBias: 0.0056,
      );

      // Outer Cheek Small Round Sapphire (±44°, y = -0.27)
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.024, side * 0.76, -0.27),
        normal: _cylNormal(side * 0.76),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.030,
        radiusY: 0.034,
        height: 0.028,
        material: CrownMaterial3d.sapphireBlue,
        facets: 8,
        layerBias: 0.0056,
      );
    }

    // ── 6. Summit Imperial Oval Royal Sapphire & 24-Ray Pearl Sunburst ────
    final sunCenter = Vec3(0.0, 0.44, 0.74);
    final sunNrm = _cylNormal(0.0, 0.04);

    // Sleek sculpted gold collar anchoring sun medallion cleanly behind the center Ruby crest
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

    // 24 Radiating 3D Golden Sun-Rays studded with pavé pearls & pearl finials!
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

      // Pavé diamond-pearl studs lined cleanly along cardinal & top diagonal rays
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

    // Golden Sunburst Rear Bezel Plate + Center Royal Sapphire Window (visible at 180° BACK!)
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
      centerBossMaterial: CrownMaterial3d.sapphireBlue,
      bossRadius: 0.095,
      layerBias: 0.002,
    );

    // Central Imperial Brilliant-Cut Royal Sapphire + Pearl Halo Oval Ring
    b.addFacetedGemstone(
      center: sunCenter + sunNrm * 0.014,
      normal: sunNrm,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.128,
      radiusY: 0.168,
      height: 0.068,
      material: CrownMaterial3d.sapphireBlue,
      facets: 12,
      paveBeads: 22,
      layerBias: 0.006,
    );

    // ── 7. Twin Sapphire & Ruby Accented Celestial Filigree Wings ──────────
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

      // Primary Pearl-Edged Wing Leading Spine + Inner Bevel Track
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

      // Inner Border Rail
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

      // Lower Trailing Wing Arch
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

      // 6 Arched Feather Vanes with Cobalt Sapphire & Crimson Ruby Wing Channel Accents!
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

        final gemPt = wingSurface(uMid + 0.04, 0.50 + 0.20 * fFrac);
        final gemNrm = Vec3(gemPt.x, 0.0, gemPt.z).normalized();
        b.addFacetedGemstone(
          center: gemPt + gemNrm * 0.006,
          normal: gemNrm,
          upAxis: const Vec3(0, 1, 0),
          radiusX: 0.022,
          radiusY: 0.032,
          height: 0.020,
          material: (f == 2 || f == 4)
              ? CrownMaterial3d.rubyPink
              : CrownMaterial3d.sapphireBlue,
          facets: 6,
          withBezel: false,
          layerBias: 0.004,
          addSparkle: f == 3,
        );
      }
    }

    // ── 8. 360° Golden Chain Swags & Royal Blue Sapphire Teardrop Drops ────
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
          radius: (i % 3 == 1) ? 0.018 : 0.012,
          stacks: 4,
          slices: 5,
          material: (i % 3 == 1)
              ? CrownMaterial3d.pearl
              : CrownMaterial3d.goldPolished,
          aoBase: 0.76,
          aoTop: 1.0,
          layerBias: 0.002,
        );
      }
    }

    void addSapphirePendant(double theta, double topY, double dropStemLen, double dropLen) {
      final anchor = _cyl(rOut + 0.022, theta, topY);
      // Round sapphire anchor cabochon sitting cleanly on the lower rim
      b.addFacetedGemstone(
        center: anchor,
        normal: _cylNormal(theta),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.032,
        radiusY: 0.034,
        height: 0.026,
        material: CrownMaterial3d.sapphireBlue,
        facets: 8,
        layerBias: 0.0055,
      );
      b.addSweptTube(
        points: [anchor, anchor - Vec3(0, dropStemLen, 0)],
        radii: const [0.008, 0.007],
        sides: 5,
        material: CrownMaterial3d.goldPolished,
      );
      b.addCrystalBriolette(
        topAttach: anchor - Vec3(0, dropStemLen, 0),
        length: dropLen,
        maxRadius: 0.032,
        material: CrownMaterial3d.sapphireBlue,
      );
    }

    // Center Front Sapphire Teardrop Pendant (0°)
    addSapphirePendant(0.0, -0.36, 0.14, 0.14);

    for (final side in [-1.0, 1.0]) {
      final pCenter = _cyl(rOut + 0.018, 0.0, -0.37);
      final pMid = _cyl(rOut + 0.020, side * 0.44, -0.35);
      final pCorner = _cyl(rOut + 0.020, side * 0.84, -0.34);

      addGoldenChainSwag(p0: pCenter, p1: pMid, sag: 0.16, beads: 11);
      addGoldenChainSwag(
          p0: _cyl(rOut + 0.018, 0.0, -0.35), p1: pMid, sag: 0.10, beads: 9);
      addGoldenChainSwag(p0: pMid, p1: pCorner, sag: 0.14, beads: 10);

      final pRear1 = _cyl(rOut + 0.018, side * 2.24, -0.34);
      final pRear2 = _cyl(rOut + 0.018, side * 2.74, -0.34);
      final pRear3 = _cyl(rOut + 0.018, side * 3.10, -0.34);
      addGoldenChainSwag(p0: pRear1, p1: pRear2, sag: 0.14, beads: 9);
      addGoldenChainSwag(p0: pRear2, p1: pRear3, sag: 0.13, beads: 8);

      // Front flanking (±25°), temple (±48°), side (±68°), and rear (±145°) sapphire drops!
      addSapphirePendant(side * 0.44, -0.35, 0.12, 0.135);
      addSapphirePendant(side * 0.84, -0.34, 0.11, 0.125);
      addSapphirePendant(side * 1.18, -0.33, 0.10, 0.120);
      addSapphirePendant(side * 2.52, -0.34, 0.11, 0.125);
    }

    final mesh = b.build();
    assert(
      mesh.vertexCount < 65535,
      'SupremeGoddess3dModel vertexCount (${mesh.vertexCount}) exceeds Uint16 limit 65535',
    );
    return mesh;
  }
}

/// CustomPainter rendering the true 3D Supreme Goddess crown model with full
/// yaw, pitch, zoom, royal sapphire sunburst, fire-opals, and wireframe toggle.
class SupremeGoddess3dCrownPainter extends CustomPainter {
  final double yaw;
  final double pitch;
  final Color glowColor;
  final bool enableShadow;
  final double zoom;
  final bool wireframeOverlay;

  const SupremeGoddess3dCrownPainter({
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
      mesh: SupremeGoddess3dModel.mesh,
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }

  @override
  bool shouldRepaint(covariant SupremeGoddess3dCrownPainter old) =>
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.glowColor != glowColor ||
      old.enableShadow != enableShadow ||
      old.zoom != zoom ||
      old.wireframeOverlay != wireframeOverlay;
}
