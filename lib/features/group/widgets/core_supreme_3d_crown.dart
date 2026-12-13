import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';

/// Builds and caches the true 3D multi-part jewelry CAD mesh of the
/// **Core Supreme Goddess Crown**:
/// - Hollow solid 360° celestial engraved gold circlet band with pearl/gold rails & rear hinge
/// - Forehead sculpted 16-ray central golden sunburst medallion flanked by twin
///   iridescent labradorite shield gems, outer temple sunburst wheels, and swirling S-scrolls
/// - Sweeping semicircular 3D celestial zodiac halo arch studded with star beads & twin
///   silver crescent moons, crowned by an 8-pointed silver-diamond & gold apex starburst
/// - Suspended central oval Citrine medallion ringed by diamond-pearl cabochons &
///   16 individually bezel-set faceted rainbow/opal navette stones
/// - Twin swept pierced filigree celestial wings curving back in 3D space
/// - 360° golden chain festoons, golden pearl bosses, and solid 24K gold 5-petal blossom drops.
class CoreSupreme3dModel {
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
    final wave = math.sin(absTheta * 3.0) * 0.015 * _smoothstep(1.10, 0.25, absTheta);
    return -0.35 - 0.05 * frontPull - wave;
  }

  static double _bandTopY(double absTheta) {
    final shoulderSwell =
        math.sin(_smoothstep(1.15, 0.20, absTheta) * math.pi) * 0.11;
    final frontLift = _smoothstep(0.55, 0.0, absTheta) * 0.04;
    return -0.02 + shoulderSwell + frontLift;
  }

  static CrownMesh3dData _build() {
    final b = MeshBuilder3d();

    const double rIn = 0.77;
    const double rOut = 0.87;
    const int ringSegs = 64;

    // ── 1. Hollow Solid 360° Celestial Circlet Band ───────────────────────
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

    // ── 2. Dual 360° Beaded Gold & Pearl Rails (Sides & Rear) ──────────────
    for (final side in [-1.0, 1.0]) {
      const int beadCount = 22;
      for (int i = 0; i < beadCount; i++) {
        final t = i / (beadCount - 1);
        final theta = side * (0.96 + t * (3.02 - 0.96));
        final absT = theta.abs();
        final topY = _bandTopY(absT) - 0.002;
        final botY = _bandBottomY(absT) + 0.002;
        b.addSphere(
          center: _cyl(rOut + 0.014, theta, topY),
          radius: 0.022,
          stacks: 4,
          slices: 5,
          material: CrownMaterial3d.goldPolished,
          aoBase: 0.78,
          aoTop: 1.0,
          layerBias: 0.002,
        );
        b.addSphere(
          center: _cyl(rOut + 0.014, theta, botY),
          radius: 0.022,
          stacks: 4,
          slices: 5,
          material: CrownMaterial3d.goldPolished,
          aoBase: 0.74,
          aoTop: 0.98,
          layerBias: 0.002,
        );
      }
    }

    // ── 3. Rear Celestial Hinged Clasp (`180°`) & Side/Back Star-Gem Panels ──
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
      // Small starburst pin clasp finial at rear center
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

    void addBandCelestialScroll(double thetaCenter, double spanHalf, {bool withStar = true}) {
      for (final dir in [-1.0, 1.0]) {
        for (final yFlip in [-1.0, 1.0]) {
          final ctrl = <Vec3>[];
          final rads = <double>[];
          for (int k = 0; k <= 4; k++) {
            final t = k / 4.0;
            final a = t * math.pi * 1.35;
            final spiralR = 0.044 * (1.0 - t * 0.35);
            final dt = dir * ((t * 0.85 * spanHalf) + math.cos(a) * spiralR * 0.60);
            final dy = -0.185 + yFlip * (0.024 + math.sin(a) * spiralR * 0.85);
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
      if (withStar) {
        b.addStarburst3d(
          center: _cyl(rOut + 0.009, thetaCenter, -0.185),
          normal: _cylNormal(thetaCenter),
          upAxis: const Vec3(0, 1, 0),
          rayCount: 8,
          outerRadius: 0.048,
          altOuterRadius: 0.032,
          innerRadius: 0.018,
          depthHalf: 0.012,
          primaryMaterial: CrownMaterial3d.goldPolished,
          centerBossMaterial: CrownMaterial3d.pearl,
          bossRadius: 0.012,
          layerBias: 0.0032,
        );
      }
    }

    for (final side in [-1.0, 1.0]) {
      addBandCelestialScroll(side * 1.18, 0.10, withStar: true);
      addBandCelestialScroll(side * 1.50, 0.10, withStar: false);
      addBandCelestialScroll(side * 1.82, 0.10, withStar: true);
      addBandCelestialScroll(side * 2.18, 0.10, withStar: false);
      addBandCelestialScroll(side * 2.60, 0.13, withStar: true);
      addBandCelestialScroll(side * 2.94, 0.11, withStar: false);

      // Multi-gem celestial jewel accents wrapping around sides & back
      void addSideGem(double deg, CrownMaterial3d mat, {double rx = 0.044, double ry = 0.062}) {
        final th = side * deg * math.pi / 180.0;
        b.addFacetedGemstone(
          center: _cyl(rOut + 0.016, th, -0.185),
          normal: _cylNormal(th),
          upAxis: const Vec3(0, 1, 0),
          radiusX: rx,
          radiusY: ry,
          height: 0.034,
          material: mat,
          facets: 8,
          layerBias: 0.004,
        );
      }

      addSideGem(75, CrownMaterial3d.sapphireBlue);
      addSideGem(95, CrownMaterial3d.emeraldGreen);
      addSideGem(116, CrownMaterial3d.amethystPurple);
      addSideGem(161, CrownMaterial3d.rubyPink);

      // Oval Citrine Celestial Temple Medallion at ±138° (echoing the front centerpiece!)
      final medTh = side * 138.0 * math.pi / 180.0;
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.022, medTh, -0.185),
        normal: _cylNormal(medTh),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.060,
        radiusY: 0.088,
        height: 0.044,
        material: CrownMaterial3d.citrineGold,
        facets: 10,
        paveBeads: 14,
        layerBias: 0.0045,
      );
    }

    // ── 4. Forehead Diadem Sunburst Medallions, Labradorite & Wave Scrolls ──
    {
      final topArch = <Vec3>[];
      final topRad = <double>[];
      final botArch = <Vec3>[];
      final botRad = <double>[];
      for (int i = 0; i <= 32; i++) {
        final t = i / 32.0;
        final th = -0.98 + t * 1.96;
        final absT = th.abs();
        topArch.add(_cyl(rOut + 0.018, th, _bandTopY(absT) - 0.002));
        topRad.add(0.013 + 0.004 * (1.0 - absT));
        botArch.add(_cyl(rOut + 0.018, th, _bandBottomY(absT) + 0.002));
        botRad.add(0.012 + 0.004 * (1.0 - absT));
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

    // Central 16-Ray Golden Sunburst Medallion mounted directly on forehead shield (0°, y = -0.19)
    b.addStarburst3d(
      center: _cyl(rOut + 0.018, 0.0, -0.19),
      normal: _cylNormal(0.0),
      upAxis: const Vec3(0, 1, 0),
      rayCount: 16,
      outerRadius: 0.160,
      altOuterRadius: 0.125,
      innerRadius: 0.056,
      depthHalf: 0.032,
      primaryMaterial: CrownMaterial3d.goldPolished,
      centerBossMaterial: CrownMaterial3d.pearl,
      bossRadius: 0.036,
      layerBias: 0.008,
    );

    for (final side in [-1.0, 1.0]) {
      // Sweeping baroque golden scroll wave ribbons hugging foreground forehead crest
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.020, 0.0, -0.02),
          _cyl(rOut + 0.024, side * 0.18, -0.04),
          _cyl(rOut + 0.024, side * 0.34, -0.11),
          _cyl(rOut + 0.022, side * 0.56, -0.25),
          _cyl(rOut + 0.024, side * 0.78, -0.12),
          _cyl(rOut + 0.024, side * 0.92, 0.08),
        ],
        controlRadii: const [0.015, 0.016, 0.016, 0.015, 0.015, 0.013],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0045,
      );

      // Lower sweeping baroque filigree curl framing bottom of forehead starbursts
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.020, side * 0.06, -0.34),
          _cyl(rOut + 0.023, side * 0.24, -0.35),
          _cyl(rOut + 0.024, side * 0.44, -0.27),
          _cyl(rOut + 0.022, side * 0.66, -0.29),
          _cyl(rOut + 0.022, side * 0.88, -0.19),
        ],
        controlRadii: const [0.014, 0.015, 0.014, 0.014, 0.013],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0045,
      );

      // Twin forehead S-scroll curls flanking center sunburst
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.020, side * 0.14, 0.02),
          _cyl(rOut + 0.022, side * 0.09, -0.05),
          _cyl(rOut + 0.020, side * 0.22, -0.04),
          _cyl(rOut + 0.018, side * 0.26, -0.10),
        ],
        controlRadii: const [0.011, 0.012, 0.011, 0.009],
        subdivs: 3,
        sides: 5,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0048,
      );

      // Iridescent Fire-Labradorite Forehead Shield Gem (±21°)
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.028, side * 0.36, -0.15),
        normal: _cylNormal(side * 0.36),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.052,
        radiusY: 0.072,
        height: 0.046,
        material: CrownMaterial3d.fireLabradorite,
        facets: 8,
        layerBias: 0.0058,
      );

      // Outer Temple 12-Ray Sunburst Wheel (±39°)
      final templeTh = side * 0.68;
      b.addStarburst3d(
        center: _cyl(rOut + 0.016, templeTh, -0.16),
        normal: _cylNormal(templeTh),
        upAxis: const Vec3(0, 1, 0),
        rayCount: 12,
        outerRadius: 0.112,
        altOuterRadius: 0.090,
        innerRadius: 0.040,
        depthHalf: 0.026,
        primaryMaterial: CrownMaterial3d.goldPolished,
        centerBossMaterial: CrownMaterial3d.pearl,
        bossRadius: 0.028,
        layerBias: 0.008,
      );

      // Golden Sphere Bosses sitting cleanly above lower corner scrolls
      b.addSphere(
        center: _cyl(rOut + 0.024, side * 0.56, -0.32),
        radius: 0.036,
        stacks: 5,
        slices: 7,
        material: CrownMaterial3d.citrineGold,
        layerBias: 0.005,
      );
      b.addSphere(
        center: _cyl(rOut + 0.022, side * 0.85, -0.29),
        radius: 0.030,
        stacks: 4,
        slices: 6,
        material: CrownMaterial3d.citrineGold,
        layerBias: 0.005,
      );

      // Golden Amber Shoulder Cabochon at wing temple mount (±52°, y = 0.06)
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.020, side * 0.90, 0.06),
        normal: _cylNormal(side * 0.90, 0.12),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.044,
        radiusY: 0.048,
        height: 0.036,
        material: CrownMaterial3d.citrineGold,
        facets: 8,
        layerBias: 0.005,
      );
    }

    // ── 5. Sculpted Semicircular 3D Celestial Zodiac Halo Arch ──────────────
    // Seated cleanly inside the upper crown circlet wall at arcAngle = ±1.96 rad!
    Vec3 haloPt(double arcAngleRad, double radialOffset, [double zShift = 0.0]) {
      final x = radialOffset * math.sin(arcAngleRad);
      final y = 0.25 + radialOffset * math.cos(arcAngleRad);
      final footBlend = _smoothstep(1.10, 1.96, arcAngleRad.abs());
      final r = 0.77 + 0.06 * footBlend + zShift;
      final theta = (x / r).clamp(-1.05, 1.05);
      return Vec3(r * math.sin(theta), y, r * math.cos(theta));
    }

    Vec3 haloNormal(double arcAngleRad) {
      final theta = (0.58 * math.sin(arcAngleRad) / 0.78).clamp(-1.05, 1.05);
      return _cylNormal(theta);
    }

    // Solid Closed Chamfered Halo Band (`radial 0.49 .. 0.63`, anchored into rim!)
    {
      const int arcSteps = 34;
      final haloRings = <List<int>>[];
      for (int i = 0; i <= arcSteps; i++) {
        final a = -1.96 + (3.92 * i / arcSteps);
        final nFront = haloNormal(a);
        final outDir = Vec3(math.sin(a), math.cos(a), 0).normalized();

        final pOuterF = haloPt(a, 0.62, 0.022);
        final pInnerF = haloPt(a, 0.50, 0.022);
        final pOuterB = haloPt(a, 0.62, -0.022);
        final pInnerB = haloPt(a, 0.50, -0.022);

        final ring = <int>[
          b.addVertex(pOuterF, nFront, CrownMaterial3d.goldRecessed, ao: 0.85),
          b.addVertex(pOuterF + outDir * 0.012 - nFront * 0.010, outDir, CrownMaterial3d.goldPolished, ao: 0.98),
          b.addVertex(pOuterB, -nFront, CrownMaterial3d.goldRecessed, ao: 0.80),
          b.addVertex(pInnerB, -nFront, CrownMaterial3d.goldRecessed, ao: 0.78),
          b.addVertex(pInnerF - outDir * 0.012 - nFront * 0.010, -outDir, CrownMaterial3d.goldPolished, ao: 0.92),
          b.addVertex(pInnerF, nFront, CrownMaterial3d.goldRecessed, ao: 0.84),
        ];
        haloRings.add(ring);
      }
      b.stitchRings(haloRings, closeRing: true, flipWinding: true);
    }

    // Outer & Inner Beaded Gold Halo Rims + Celestial Constellation Dots & Filigree Ticks
    {
      final outerRim = <Vec3>[];
      final innerRim = <Vec3>[];
      final outerRad = <double>[];
      final innerRad = <double>[];
      const int steps = 34;
      for (int i = 0; i <= steps; i++) {
        final a = -1.96 + (3.92 * i / steps);
        outerRim.add(haloPt(a, 0.635, 0.0));
        innerRim.add(haloPt(a, 0.49, 0.0));
        outerRad.add(0.024);
        innerRad.add(0.019);

        if (i >= 3 && i <= steps - 3 && i.isEven && i != steps ~/ 2) {
          final starR = (i % 4 == 0) ? 0.545 : 0.585;
          b.addSphere(
            center: haloPt(a, starR, 0.025),
            radius: (i % 4 == 0) ? 0.017 : 0.012,
            stacks: 4,
            slices: 5,
            material: CrownMaterial3d.pearl,
            layerBias: 0.003,
          );
          b.addSphere(
            center: haloPt(a, starR, -0.025),
            radius: (i % 4 == 0) ? 0.017 : 0.012,
            stacks: 4,
            slices: 5,
            material: CrownMaterial3d.pearl,
            layerBias: 0.003,
          );
          // Raised diagonal golden constellation ray rib inside halo band (front & back!)
          b.addSweptTube(
            points: [haloPt(a - 0.04, 0.52, 0.023), haloPt(a + 0.04, 0.60, 0.023)],
            radii: const [0.006, 0.006],
            sides: 4,
            material: CrownMaterial3d.goldPolished,
            layerBias: 0.0022,
          );
          b.addSweptTube(
            points: [haloPt(a - 0.04, 0.52, -0.023), haloPt(a + 0.04, 0.60, -0.023)],
            radii: const [0.006, 0.006],
            sides: 4,
            material: CrownMaterial3d.goldPolished,
            layerBias: 0.0022,
          );
        }
      }
      b.addSweptTube(
        points: outerRim,
        radii: outerRad,
        sides: 8,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.002,
      );
      b.addSweptTube(
        points: innerRim,
        radii: innerRad,
        sides: 7,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.002,
      );
    }

    // Sweeping Baroque Wave Scroll Bridges connecting inner forehead cleanly over halo rim
    for (final side in [-1.0, 1.0]) {
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut - 0.015, side * 0.24, 0.02),
          _cyl(0.80, side * 0.36, 0.29),
          haloPt(side * 1.45, 0.62, 0.02),
          _cyl(rOut + 0.005, side * 0.88, 0.06),
        ],
        controlRadii: const [0.015, 0.018, 0.017, 0.015],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0028,
      );

      // Sculpted Silver-Platinum Crescent Moon nesting neatly inside halo flanks
      final moonCenter = _cyl(0.75, side * 0.44, 0.17);
      final mNrm = _cylNormal(side * 0.44);
      final mRight = const Vec3(0, 1, 0).cross(mNrm).normalized();
      final moonPts = <Vec3>[];
      final moonRads = <double>[];
      for (int k = 0; k <= 8; k++) {
        final t = k / 8.0;
        final ang = -1.25 + t * 2.50;
        final cX = -side * math.cos(ang) * 0.055;
        final cY = math.sin(ang) * 0.068;
        moonPts.add(moonCenter + mRight * cX + Vec3(0, cY, 0));
        moonRads.add(0.003 + 0.020 * math.sin(t * math.pi));
      }
      b.addSweptTube(
        points: moonPts,
        radii: moonRads,
        sides: 6,
        material: CrownMaterial3d.silverPlatinum,
        layerBias: 0.003,
      );
    }

    // ── 6. Apex 8-Pointed Silver-Diamond & Gold Summit Starburst ───────────
    final apexStarCenter = haloPt(0.0, 0.64, 0.0);
    b.addStarburst3d(
      center: apexStarCenter,
      normal: _cylNormal(0.0, 0.05),
      upAxis: const Vec3(0, 1, 0),
      rayCount: 8,
      outerRadius: 0.220,
      altOuterRadius: 0.155,
      innerRadius: 0.066,
      depthHalf: 0.038,
      primaryMaterial: CrownMaterial3d.silverPlatinum,
      altRayMaterial: CrownMaterial3d.goldPolished,
      centerBossMaterial: CrownMaterial3d.pearl,
      bossRadius: 0.036,
      layerBias: 0.005,
      addCenterSparkle: true,
    );

    // ── 7. Floating Radiant Rainbow-Halo Citrine Medallion Centerpiece ─────
    final medCenter = Vec3(0, 0.34, 0.74);
    final medNrm = _cylNormal(0.0, 0.04);

    // Supporting golden radial spokes linking medallion securely into halo & top crest
    b.addSweptTube(
      points: [Vec3(0, 0.02, 0.80), medCenter - const Vec3(0, 0.24, 0)],
      radii: const [0.022, 0.020],
      sides: 6,
      material: CrownMaterial3d.goldPolished,
    );
    b.addSweptTube(
      points: [medCenter + const Vec3(0, 0.25, 0), apexStarCenter - const Vec3(0, 0.10, 0)],
      radii: const [0.018, 0.018],
      sides: 6,
      material: CrownMaterial3d.goldPolished,
    );
    for (final side in [-1.0, 1.0]) {
      b.addSweptTube(
        points: [
          medCenter + Vec3(side * 0.22, -0.06, -0.02),
          haloPt(side * 1.15, 0.50, 0.0),
        ],
        radii: const [0.016, 0.016],
        sides: 6,
        material: CrownMaterial3d.goldRecessed,
      );
    }

    // Golden Filigree Backing Disc & Sunburst behind center Citrine (visible at 180° BACK!)
    b.addStarburst3d(
      center: medCenter - medNrm * 0.014,
      normal: -medNrm,
      upAxis: const Vec3(0, 1, 0),
      rayCount: 16,
      outerRadius: 0.26,
      altOuterRadius: 0.21,
      innerRadius: 0.12,
      depthHalf: 0.022,
      primaryMaterial: CrownMaterial3d.goldPolished,
      centerBossMaterial: CrownMaterial3d.citrineGold,
      bossRadius: 0.075,
      layerBias: 0.002,
    );

    // Center Brilliant-Cut Golden Citrine + Inner White Diamond/Pearl Ring
    b.addFacetedGemstone(
      center: medCenter + medNrm * 0.012,
      normal: medNrm,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.118,
      radiusY: 0.148,
      height: 0.060,
      material: CrownMaterial3d.citrineGold,
      facets: 12,
      paveBeads: 16,
      layerBias: 0.005,
    );

    // Outer 16-Gem Rainbow Celestial Floral Halo around Citrine Medallion!
    const rainbowPalette = <CrownMaterial3d>[
      CrownMaterial3d.rubyPink, // 12:00 top crimson
      CrownMaterial3d.sapphireBlue, // 12:45 royal blue
      CrownMaterial3d.emeraldGreen, // 1:30 emerald
      CrownMaterial3d.citrineGold, // 2:15 amber gold
      CrownMaterial3d.opalRainbow, // 3:00 iridescent opal East!
      CrownMaterial3d.rubyPink, // 3:45 ruby
      CrownMaterial3d.amethystPurple, // 4:30 amethyst
      CrownMaterial3d.citrineGold, // 5:15 gold
      CrownMaterial3d.opalRainbow, // 6:00 iridescent opal South!
      CrownMaterial3d.emeraldGreen, // 6:45 emerald
      CrownMaterial3d.amethystPurple, // 7:30 violet
      CrownMaterial3d.rubyPink, // 8:15 magenta
      CrownMaterial3d.opalRainbow, // 9:00 iridescent opal West!
      CrownMaterial3d.rubyPink, // 9:45 crimson
      CrownMaterial3d.sapphireBlue, // 10:30 sapphire
      CrownMaterial3d.amethystPurple, // 11:15 cobalt/violet
    ];

    for (int k = 0; k < 16; k++) {
      final a = math.pi * 2.0 * k / 16.0;
      final ox = math.sin(a) * 0.215;
      final oy = math.cos(a) * 0.245;
      // Gently curve medallion outer gem ring along frontal dome
      final oz = -0.025 * (math.sin(a) * math.sin(a));
      final gCenter = medCenter + Vec3(ox, oy, oz);
      final gUp = Vec3(math.sin(a), math.cos(a), 0).normalized();
      final isCard = (k == 0 || k == 4 || k == 8 || k == 12);
      b.addFacetedGemstone(
        center: gCenter,
        normal: medNrm,
        upAxis: gUp,
        radiusX: isCard ? 0.032 : 0.028,
        radiusY: isCard ? 0.052 : 0.042,
        height: 0.030,
        material: rainbowPalette[k],
        facets: 8,
        layerBias: 0.0045,
        addSparkle: isCard,
      );
    }

    // ── 8. Twin Wide-Fanning Swept 3D Celestial Filigree Wings ─────────────
    for (final side in [-1.0, 1.0]) {
      Vec3 wingSurface(double u, double v) {
        final thLead = side * (0.98 + 0.46 * math.sin(u * math.pi * 0.84));
        final rLead = 0.88 + 0.46 * math.pow(math.sin(u * math.pi * 0.68), 0.72);
        final yLead = -0.04 + 0.36 * u + 0.50 * u * u;

        final thTrail = side * (0.94 + 0.86 * math.sin(u * math.pi * 0.68));
        final rTrail = 0.85 + 0.16 * u;
        final yTrail = -0.06 + 0.34 * u + 0.48 * math.pow(u, 1.75);

        final chordFade = math.pow(1.0 - math.pow(u, 2.3), 0.75).toDouble();
        final th = ui.lerpDouble(thLead, thTrail, (1.0 - v) * (0.20 + 0.80 * chordFade))!;
        final r = ui.lerpDouble(rTrail, rLead, v)! + 0.065 * math.sin(v * math.pi) * chordFade;
        final y = ui.lerpDouble(yTrail, yLead, v)!;
        return _cyl(r, th, y);
      }

      // Primary Outer Crescent Spine tapering to point
      {
        final pts = <Vec3>[];
        final rads = <double>[];
        const steps = 20;
        for (int i = 0; i <= steps; i++) {
          final u = i / steps;
          pts.add(wingSurface(u, 1.0));
          rads.add(0.026 * (1.0 - math.pow(u, 2.2)) + 0.0025);
        }
        b.addSweptTube(
          points: pts,
          radii: rads,
          sides: 8,
          material: CrownMaterial3d.goldPolished,
          ao: 0.98,
        );
      }

      // Inner Border Rail + Eyelet Studs
      {
        final pts = <Vec3>[];
        final rads = <double>[];
        const steps = 18;
        for (int i = 0; i <= steps; i++) {
          final u = i / steps;
          pts.add(wingSurface(u, 0.84));
          rads.add(0.015 * (1.0 - math.pow(u, 2.0)) + 0.002);
          if (i >= 2 && i <= 15 && i.isEven) {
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

      // Trailing Wing Arch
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

      // 6 Arched Smooth Feather Ribs & Pierced Scrolls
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
          subdivs: 3,
          sides: 5,
          material: CrownMaterial3d.goldRecessed,
          ao: 0.88,
        );
      }
    }

    // ── 9. 360° Golden Chain Festoons & All-Gold 5-Petal Blossom Drops ────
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
          radius: 0.013,
          stacks: 4,
          slices: 5,
          material: CrownMaterial3d.goldPolished,
          aoBase: 0.72,
          aoTop: 1.0,
          layerBias: 0.002,
        );
      }
    }

    void addGoldDropStem(Vec3 topPt, double dropLen) {
      b.addSweptTube(
        points: [topPt, topPt - Vec3(0, dropLen, 0)],
        radii: const [0.008, 0.007],
        sides: 5,
        material: CrownMaterial3d.goldPolished,
      );
    }

    for (final side in [-1.0, 1.0]) {
      final pCenter = _cyl(rOut + 0.015, 0.0, -0.40);
      final pMid = _cyl(rOut + 0.020, side * 0.44, -0.35);
      final pCorner = _cyl(rOut + 0.020, side * 0.84, -0.32);

      // Double draped golden chain festoons across front
      addGoldenChainSwag(p0: pCenter, p1: pMid, sag: 0.18, beads: 11);
      addGoldenChainSwag(
          p0: _cyl(rOut + 0.015, 0.0, -0.38), p1: pMid, sag: 0.11, beads: 9);
      addGoldenChainSwag(p0: pMid, p1: pCorner, sag: 0.16, beads: 10);

      // Wing & side draped golden chains
      final pWingA = _cyl(0.92, side * 1.15, -0.10);
      final pWingB = _cyl(1.00, side * 1.44, 0.02);
      addGoldenChainSwag(p0: pCorner, p1: pWingA, sag: 0.14, beads: 9);
      addGoldenChainSwag(p0: pWingA, p1: pWingB, sag: 0.15, beads: 9);

      // Rear golden chains
      final pRear1 = _cyl(rOut + 0.018, side * 2.24, -0.34);
      final pRear2 = _cyl(rOut + 0.018, side * 2.74, -0.34);
      final pRear3 = _cyl(rOut + 0.018, side * 3.10, -0.34);
      addGoldenChainSwag(p0: pRear1, p1: pRear2, sag: 0.14, beads: 9);
      addGoldenChainSwag(p0: pRear2, p1: pRear3, sag: 0.13, beads: 8);

      // Hanging All-Gold 5-Petal Blossom Charms (Front ±25°, Outer ±48°, Side & Rear!)
      addGoldDropStem(_cyl(rOut + 0.018, side * 0.44, -0.35), 0.19);
      b.addFivePetalBlossomDrop(
        center: _cyl(rOut + 0.018, side * 0.44, -0.55),
        normal: _cylNormal(side * 0.44),
        upAxis: const Vec3(0, 1, 0),
        radius: 0.068,
        petalMaterial: CrownMaterial3d.goldPolished,
      );

      addGoldDropStem(_cyl(rOut + 0.018, side * 0.78, -0.33), 0.16);
      b.addFivePetalBlossomDrop(
        center: _cyl(rOut + 0.018, side * 0.78, -0.50),
        normal: _cylNormal(side * 0.78),
        upAxis: const Vec3(0, 1, 0),
        radius: 0.050,
        petalMaterial: CrownMaterial3d.goldPolished,
      );

      addGoldDropStem(_cyl(0.92, side * 1.04, -0.26), 0.15);
      b.addFivePetalBlossomDrop(
        center: _cyl(0.92, side * 1.04, -0.42),
        normal: _cylNormal(side * 1.04),
        upAxis: const Vec3(0, 1, 0),
        radius: 0.046,
        petalMaterial: CrownMaterial3d.goldPolished,
      );

      addGoldDropStem(_cyl(rOut + 0.018, side * 2.48, -0.34), 0.15);
      b.addFivePetalBlossomDrop(
        center: _cyl(rOut + 0.018, side * 2.48, -0.50),
        normal: _cylNormal(side * 2.48),
        upAxis: const Vec3(0, 1, 0),
        radius: 0.056,
        petalMaterial: CrownMaterial3d.goldPolished,
      );
    }

    // Center Double Stacked All-Gold 5-Petal Blossom Drop (`0°`)
    addGoldDropStem(_cyl(rOut + 0.015, 0.0, -0.40), 0.20);
    b.addFivePetalBlossomDrop(
      center: _cyl(rOut + 0.015, 0.0, -0.49),
      normal: _cylNormal(0.0),
      upAxis: const Vec3(0, 1, 0),
      radius: 0.048,
      petalMaterial: CrownMaterial3d.goldPolished,
    );
    b.addFivePetalBlossomDrop(
      center: _cyl(rOut + 0.015, 0.0, -0.60),
      normal: _cylNormal(0.0),
      upAxis: const Vec3(0, 1, 0),
      radius: 0.070,
      petalMaterial: CrownMaterial3d.goldPolished,
    );

    final mesh = b.build();
    assert(
      mesh.vertexCount < 65535,
      'CoreSupreme3dModel vertexCount (${mesh.vertexCount}) exceeds Uint16 limit 65535',
    );
    return mesh;
  }
}

/// CustomPainter rendering the true 3D Core Supreme Goddess crown model with full
/// yaw, pitch, zoom, bimetallic gold/silver reflections, rainbow opal gems & wireframe toggle.
class CoreSupreme3dCrownPainter extends CustomPainter {
  final double yaw;
  final double pitch;
  final Color glowColor;
  final bool enableShadow;
  final double zoom;
  final bool wireframeOverlay;

  const CoreSupreme3dCrownPainter({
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
      mesh: CoreSupreme3dModel.mesh,
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }

  @override
  bool shouldRepaint(covariant CoreSupreme3dCrownPainter old) =>
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.glowColor != glowColor ||
      old.enableShadow != enableShadow ||
      old.zoom != zoom ||
      old.wireframeOverlay != wireframeOverlay;
}
