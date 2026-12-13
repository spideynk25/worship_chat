import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';

/// Builds and caches the true 3D multi-part jewelry CAD mesh of the
/// **Demi Goddess Crown** (`demi_goddess.png`):
/// - Hollow solid 360° imperial yellow-gold circlet with gold-beaded pearl borders,
///   rear 3-knuckle hinged clasp, filigree scrolls, and side/rear sapphire &
///   moonstone medallions
/// - Adularescent Milky-Blue Rainbow Moonstone cabochons framed in granulated gold
///   bezels (center Hero oval, upper lancet cabochon, starburst core, inner-spire
///   ovals, and temple cabochons flanked by twin pearls)
/// - Deep Royal Cobalt Sapphires (lower center bezel notch, twin upper shoulders,
///   cheek ovals, and upper Gothic spire accents)
/// - Dual crescent motif: lower diamond-pavé silver crescents (`silverPlatinum`)
///   flanking the Hero Moonstone, paired with upper sculpted solid-gold crescents
///   framing the 14-ray solar sunburst
/// - Five-spired Gothic-celestial silhouette with summit & shepherd-crook dangling
///   8-pointed gold stars, lush 3D laurel foliage, openwork spire filigree & pearl
///   finials, and corner pearl-chain swags suspending faceted crystal briolettes.
class DemiGoddess3dModel {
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
    final centerPull = _smoothstep(0.32, 0.0, absTheta) * 0.015;
    return -0.35 - centerPull;
  }

  static double _bandTopY(double absTheta) {
    // Low contoured collar dipping smoothly so upper gold moons & filigree read cleanly
    final centerDip = _smoothstep(0.34, 0.0, absTheta) * 0.03;
    final shoulderRise = math.sin(_smoothstep(1.24, 0.44, absTheta) * math.pi) * 0.05;
    return -0.02 + centerDip + shoulderRise;
  }

  static CrownMesh3dData _build() {
    final b = MeshBuilder3d();

    const double rIn = 0.77;
    const double rOut = 0.87;
    const int ringSegs = 64;

    // ── 1. Hollow Solid 360° Imperial Gold Circlet Band ──────────────────────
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

    // Sculpted 3D Laurel Leaf Branch helper along arbitrary curve points
    void addLaurelBranch({
      required List<Vec3> spinePts,
      required List<double> spineRads,
      required int leafPairs,
      double leafLen = 0.095,
      double leafWidth = 0.044,
      double layerBias = 0.004,
      bool tipLeaf = false,
    }) {
      b.addSmoothTube(
        controlPoints: spinePts,
        controlRadii: spineRads,
        subdivs: 2,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: layerBias,
      );

      final (sampled, _) = MeshBuilder3d.sampleCatmullRom(
        spinePts,
        spineRads,
        subdivsPerSegment: 3,
      );
      if (sampled.length < 3) return;

      for (int k = 0; k < leafPairs; k++) {
        final frac = (k + 0.55) / (leafPairs + 0.3);
        final idx =
            (frac * (sampled.length - 2)).round().clamp(1, sampled.length - 2);
        final pt = sampled[idx];
        final tan = (sampled[idx + 1] - sampled[idx - 1]).normalized();
        final outN = Vec3(pt.x, 0.08, pt.z).normalized();
        final sidePerp = outN.cross(tan).normalized();
        final taper = 0.72 + 0.36 * math.sin(frac * math.pi);

        for (final lr in [-1.0, 1.0]) {
          final lDir =
              (tan * 0.62 + sidePerp * (lr * 0.76) + outN * 0.16).normalized();
          final rw = lDir.cross(outN).normalized();
          final pOut = rw.cross(lDir).normalized();
          b.addSculptedPetal(
            baseCenter: pt + sidePerp * (lr * 0.006),
            forwardDir: lDir,
            rightDir: rw,
            outwardDir: pOut,
            length: leafLen * taper,
            maxWidth: leafWidth * taper,
            cupDepth: 0.008,
            thickness: 0.013,
            backBend: 0.08,
            lengthSteps: 3,
            widthSteps: 2,
            material: CrownMaterial3d.goldPolished,
            aoBase: 0.72,
            aoTip: 1.0,
            layerBias: layerBias + 0.001,
          );
        }
      }
      if (tipLeaf) {
        final endPt = sampled.last;
        final tan = (sampled.last - sampled[sampled.length - 2]).normalized();
        final outN = Vec3(endPt.x, 0.08, endPt.z).normalized();
        final rw = outN.cross(tan).normalized();
        b.addSculptedPetal(
          baseCenter: endPt,
          forwardDir: tan,
          rightDir: rw,
          outwardDir: outN,
          length: leafLen * 0.84,
          maxWidth: leafWidth * 0.84,
          cupDepth: 0.008,
          thickness: 0.013,
          backBend: 0.08,
          lengthSteps: 3,
          widthSteps: 2,
          material: CrownMaterial3d.goldPolished,
          layerBias: layerBias + 0.001,
        );
      }
    }

    // Helper for cylindrically curved 3D Crescent Moons (silver pavé or sculpted gold)
    void addCrescentMoon({
      required double theta,
      required double y,
      required double radius,
      required double openSign, // +1 opens right, -1 opens left
      required CrownMaterial3d material,
      bool diamondPave = false,
      double moonR = 0.064,
      double maxThick = 0.021,
      double tiltAngle = 0.0,
    }) {
      final pts = <Vec3>[];
      final rads = <double>[];
      final cosT = math.cos(tiltAngle);
      final sinT = math.sin(tiltAngle);
      for (int k = 0; k <= 10; k++) {
        final t = k / 10.0;
        final ang = -1.26 + t * 2.52;
        final cx0 = -openSign * math.cos(ang) * (moonR * 0.72);
        final cy0 = math.sin(ang) * moonR;
        final rx = cx0 * cosT - cy0 * sinT;
        final ry = cx0 * sinT + cy0 * cosT;
        pts.add(_cyl(radius, theta + rx / radius, y + ry));
        rads.add(0.004 + maxThick * math.sin(t * math.pi));
      }
      b.addSweptTube(
        points: pts,
        radii: rads,
        sides: 6,
        material: material,
        layerBias: 0.0065,
      );
      if (diamondPave) {
        for (int p = 2; p <= 8; p += 2) {
          final n = Vec3(pts[p].x, 0.05, pts[p].z).normalized();
          b.addSphere(
            center: pts[p] + n * 0.015,
            radius: 0.011,
            stacks: 3,
            slices: 5,
            material: CrownMaterial3d.pearl,
            layerBias: 0.0070,
          );
        }
      }
    }

    // ── 2. Side/Rear Pearl-Beaded Borders & Openwork Gothic Cathedral Spires ──
    for (final side in [-1.0, 1.0]) {
      const int beadCount = 18;
      for (int i = 0; i < beadCount; i++) {
        final t = i / (beadCount - 1);
        final theta = side * (1.26 + t * (3.02 - 1.26));
        final absT = theta.abs();
        b.addSphere(
          center: _cyl(rOut + 0.015, theta, _bandTopY(absT) - 0.002),
          radius: 0.021,
          stacks: 3,
          slices: 5,
          material: CrownMaterial3d.pearl,
          layerBias: 0.002,
        );
        b.addSphere(
          center: _cyl(rOut + 0.015, theta, _bandBottomY(absT) + 0.002),
          radius: 0.021,
          stacks: 3,
          slices: 5,
          material: CrownMaterial3d.pearl,
          layerBias: 0.002,
        );
      }

      // Inner Gothic Cathedral Spire (±43°, apex y = +0.41) with Beaded Trim,
      // Filigree Scrolls, Moonstone Cabochon, Upper Cobalt Sapphire & Pearl Finial
      final innerPeakTip = _cyl(0.84, side * 0.76, 0.41);
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.008, side * 0.56, 0.02),
          _cyl(0.86, side * 0.64, 0.16),
          _cyl(0.85, side * 0.70, 0.30),
          innerPeakTip,
          _cyl(0.85, side * 0.83, 0.28),
          _cyl(0.86, side * 0.89, 0.15),
          _cyl(rOut + 0.008, side * 0.95, 0.02),
        ],
        controlRadii: const [0.015, 0.015, 0.014, 0.013, 0.014, 0.015, 0.015],
        subdivs: 2,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.003,
      );
      // Inner openwork S-scroll lace curving neatly along left/right walls of cathedral arch
      for (final dir in [-1.0, 1.0]) {
        b.addSmoothTube(
          controlPoints: [
            _cyl(0.85, side * (0.76 + dir * 0.11), 0.04),
            _cyl(0.85, side * (0.76 + dir * 0.09), 0.15),
            _cyl(0.84, side * (0.76 + dir * 0.05), 0.22),
          ],
          controlRadii: const [0.010, 0.011, 0.009],
          subdivs: 2,
          sides: 5,
          material: CrownMaterial3d.goldRecessed,
          layerBias: 0.0022,
        );
      }
      // Upper Royal Cobalt Sapphire tucked cleanly near inner spire apex (±43°)
      b.addFacetedGemstone(
        center: _cyl(0.855, side * 0.76, 0.275),
        normal: _cylNormal(side * 0.76),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.025,
        radiusY: 0.031,
        height: 0.022,
        material: CrownMaterial3d.sapphireBlue,
        facets: 8,
        layerBias: 0.006,
      );
      // Center Moonstone Cabochon nested inside Inner Cathedral Spire (±43°, y = +0.105)
      b.addCabochonGemstone(
        center: _cyl(0.865, side * 0.76, 0.105),
        normal: _cylNormal(side * 0.76),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.043,
        radiusY: 0.060,
        height: 0.036,
        material: CrownMaterial3d.moonstoneOpal,
        stacks: 4,
        slices: 12,
        paveBeads: 12,
        paveMaterial: CrownMaterial3d.goldPolished,
        layerBias: 0.0062,
      );
      // Pearl finial perched atop Inner Cathedral Peak
      b.addSphere(
        center: innerPeakTip + const Vec3(0, 0.026, 0),
        radius: 0.030,
        stacks: 4,
        slices: 6,
        material: CrownMaterial3d.pearl,
        layerBias: 0.0065,
      );

      // Swept Outer Temple Spire (±66°, apex y = +0.35) + Double Pearls
      final outerSpireTip = _cyl(0.90, side * 1.14, 0.35);
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.008, side * 0.94, 0.02),
          _cyl(0.88, side * 1.02, 0.16),
          _cyl(0.89, side * 1.08, 0.27),
          outerSpireTip,
          _cyl(0.88, side * 1.19, 0.22),
          _cyl(0.87, side * 1.23, 0.09),
          _cyl(rOut + 0.008, side * 1.26, -0.02),
        ],
        controlRadii: const [0.015, 0.015, 0.014, 0.013, 0.014, 0.014, 0.014],
        subdivs: 2,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.003,
      );
      b.addSphere(
        center: outerSpireTip + const Vec3(0, 0.024, 0),
        radius: 0.025,
        stacks: 4,
        slices: 6,
        material: CrownMaterial3d.pearl,
        layerBias: 0.0065,
      );
      // Center spine S-scroll inside outer temple spire so spire reads richly sculpted
      b.addSmoothTube(
        controlPoints: [
          _cyl(0.87, side * 1.11, 0.01),
          _cyl(0.89, side * 1.16, 0.14),
          _cyl(0.895, side * 1.14, 0.28),
        ],
        controlRadii: const [0.011, 0.011, 0.009],
        subdivs: 2,
        sides: 5,
        material: CrownMaterial3d.goldRecessed,
        layerBias: 0.0025,
      );
      b.addSphere(
        center: _cyl(0.89, side * 1.20, 0.19),
        radius: 0.021,
        stacks: 3,
        slices: 5,
        material: CrownMaterial3d.pearl,
        layerBias: 0.006,
      );
    }

    // ── 3. Rear 3-Knuckle Hinged Clasp (`180°`) & Side/Back Medallions ──────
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
        stacks: 3,
        slices: 5,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.005,
      );
      b.addSphere(
        center: _cyl(rOut + 0.024, pi, -0.335),
        radius: 0.020,
        stacks: 3,
        slices: 5,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.005,
      );
    }

    void addBandScrollPanel(
      double thetaCenter,
      double spanHalf, {
      required CrownMaterial3d? gemMaterial,
      bool cabochon = false,
    }) {
      for (final dir in [-1.0, 1.0]) {
        for (final yFlip in [-1.0, 1.0]) {
          final ctrl = <Vec3>[];
          final rads = <double>[];
          for (int k = 0; k <= 4; k++) {
            final t = k / 4.0;
            final a = t * math.pi * 1.40;
            final spiralR = 0.042 * (1.0 - t * 0.38);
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
      if (gemMaterial != null) {
        if (cabochon) {
          b.addCabochonGemstone(
            center: _cyl(rOut + 0.015, thetaCenter, -0.185),
            normal: _cylNormal(thetaCenter),
            upAxis: const Vec3(0, 1, 0),
            radiusX: 0.038,
            radiusY: 0.050,
            height: 0.026,
            material: gemMaterial,
            stacks: 4,
            slices: 10,
            layerBias: 0.004,
          );
        } else {
          b.addFacetedGemstone(
            center: _cyl(rOut + 0.015, thetaCenter, -0.185),
            normal: _cylNormal(thetaCenter),
            upAxis: const Vec3(0, 1, 0),
            radiusX: 0.036,
            radiusY: 0.048,
            height: 0.026,
            material: gemMaterial,
            facets: 8,
            layerBias: 0.004,
          );
        }
      }
    }

    for (final side in [-1.0, 1.0]) {
      // Side Silhouette Cabochon Moonstones (±82°) sandwiched by Upper & Lower Pearls
      final sideCabTh = side * 1.43;
      b.addCabochonGemstone(
        center: _cyl(rOut + 0.022, sideCabTh, -0.185),
        normal: _cylNormal(sideCabTh),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.048,
        radiusY: 0.068,
        height: 0.036,
        material: CrownMaterial3d.moonstoneOpal,
        stacks: 4,
        slices: 12,
        paveBeads: 12,
        paveMaterial: CrownMaterial3d.goldPolished,
        layerBias: 0.0055,
      );
      b.addSphere(
        center: _cyl(rOut + 0.024, sideCabTh, -0.08),
        radius: 0.024,
        stacks: 3,
        slices: 5,
        material: CrownMaterial3d.pearl,
        layerBias: 0.006,
      );
      b.addSphere(
        center: _cyl(rOut + 0.024, sideCabTh, -0.29),
        radius: 0.024,
        stacks: 3,
        slices: 5,
        material: CrownMaterial3d.pearl,
        layerBias: 0.006,
      );

      addBandScrollPanel(side * 1.80, 0.10, gemMaterial: CrownMaterial3d.sapphireBlue);
      addBandScrollPanel(side * 2.12, 0.10, gemMaterial: null);
      // Oval Moonstone Medallions at ±138°
      final medTh = side * 138.0 * math.pi / 180.0;
      b.addCabochonGemstone(
        center: _cyl(rOut + 0.022, medTh, -0.185),
        normal: _cylNormal(medTh),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.060,
        radiusY: 0.086,
        height: 0.042,
        material: CrownMaterial3d.moonstoneOpal,
        stacks: 4,
        slices: 14,
        paveBeads: 14,
        paveMaterial: CrownMaterial3d.goldPolished,
        layerBias: 0.0045,
      );
      addBandScrollPanel(
        side * 2.86,
        0.11,
        gemMaterial: CrownMaterial3d.sapphireBlue,
      );
    }

    // ── 4. Front Forehead Rails, Center Moonstone, Sapphires & Dual Crescents ─
    {
      final topArch = <Vec3>[];
      final topRad = <double>[];
      final botArch = <Vec3>[];
      final botRad = <double>[];
      const int nArch = 32;
      for (int i = 0; i <= nArch; i++) {
        final t = i / nArch;
        final th = -1.22 + t * 2.44;
        final absT = th.abs();
        topArch.add(_cyl(rOut + 0.016, th, _bandTopY(absT) - 0.002));
        topRad.add(0.014 + 0.004 * _smoothstep(1.1, 0.3, absT));
        botArch.add(_cyl(rOut + 0.018, th, _bandBottomY(absT) + 0.002));
        botRad.add(0.014 + 0.004 * (1.0 - absT));
      }
      b.addSweptTube(
        points: topArch,
        radii: topRad,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.006,
      );
      b.addSweptTube(
        points: botArch,
        radii: botRad,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.006,
      );
    }

    // Center Hero Oval Rainbow Moonstone Cabochon (0°, y = -0.165) in Gold-Beaded Halo
    b.addCabochonGemstone(
      center: _cyl(rOut + 0.032, 0.0, -0.165),
      normal: _cylNormal(0.0),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.106,
      radiusY: 0.125,
      height: 0.062,
      material: CrownMaterial3d.moonstoneOpal,
      stacks: 5,
      slices: 16,
      paveBeads: 20,
      paveMaterial: CrownMaterial3d.goldPolished,
      layerBias: 0.0065,
    );

    // Bottom-Center Cobalt Sapphire gleaming cleanly below Hero Moonstone halo (0°, y = -0.352)
    b.addFacetedGemstone(
      center: _cyl(rOut + 0.033, 0.0, -0.352),
      normal: _cylNormal(0.0),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.027,
      radiusY: 0.027,
      height: 0.026,
      material: CrownMaterial3d.sapphireBlue,
      facets: 8,
      layerBias: 0.0072,
    );

    for (final side in [-1.0, 1.0]) {
      // Lower Diamond-Pavé Silver Crescent Moons clear of Hero halo (`) O (`)
      addCrescentMoon(
        theta: side * 0.295,
        y: -0.165,
        radius: rOut + 0.036,
        openSign: side,
        material: CrownMaterial3d.silverPlatinum,
        diamondPave: true,
        moonR: 0.064,
        maxThick: 0.023,
      );
      // Upper Sculpted Solid Gold Crescent Moons gleaming cleanly above brow rail (`) ☼ (`)
      addCrescentMoon(
        theta: side * 0.23,
        y: 0.135,
        radius: 0.845,
        openSign: side,
        material: CrownMaterial3d.goldPolished,
        diamondPave: false,
        moonR: 0.056,
        maxThick: 0.020,
        tiltAngle: side * 0.24,
      );

      // Pair of small Upper Cobalt Sapphires cradling Hero Moonstone shoulders (±9.5°, y = -0.032)
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.030, side * 0.165, -0.032),
        normal: _cylNormal(side * 0.165),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.025,
        radiusY: 0.025,
        height: 0.024,
        material: CrownMaterial3d.sapphireBlue,
        facets: 8,
        layerBias: 0.0068,
      );

      // Pair of Oval Cobalt Sapphires tucked along lower diagonal temples (±52°, y = -0.22)
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.026, side * 0.90, -0.22),
        normal: _cylNormal(side * 0.90),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.030,
        radiusY: 0.042,
        height: 0.026,
        material: CrownMaterial3d.sapphireBlue,
        facets: 8,
        layerBias: 0.0062,
      );

      // Luminous Pearl Studs weaving center-lower rim, temple scroll & cheek wreath
      b.addSphere(
        center: _cyl(rOut + 0.024, side * 0.30, -0.31),
        radius: 0.024,
        stacks: 3,
        slices: 5,
        material: CrownMaterial3d.pearl,
        layerBias: 0.0065,
      );
      b.addSphere(
        center: _cyl(rOut + 0.024, side * 0.56, -0.25),
        radius: 0.023,
        stacks: 3,
        slices: 5,
        material: CrownMaterial3d.pearl,
        layerBias: 0.0062,
      );
      b.addSphere(
        center: _cyl(rOut + 0.024, side * 0.64, -0.05),
        radius: 0.020,
        stacks: 3,
        slices: 5,
        material: CrownMaterial3d.pearl,
        layerBias: 0.0062,
      );
      b.addSphere(
        center: _cyl(rOut + 0.022, side * 0.54, 0.05),
        radius: 0.020,
        stacks: 3,
        slices: 5,
        material: CrownMaterial3d.pearl,
        layerBias: 0.0062,
      );

      // Rich baroque filigree S-scrolls between center moonstone & cathedral arch
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.016, side * 0.28, -0.02),
          _cyl(rOut + 0.018, side * 0.44, 0.05),
          _cyl(rOut + 0.018, side * 0.60, 0.01),
          _cyl(rOut + 0.016, side * 0.56, -0.11),
        ],
        controlRadii: const [0.011, 0.012, 0.011, 0.009],
        subdivs: 2,
        sides: 5,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0045,
      );

      // Lower Cheek Diagonal Laurel Branch sweeping up toward Gothic spires
      addLaurelBranch(
        spinePts: [
          _cyl(rOut + 0.018, side * 0.14, -0.31),
          _cyl(rOut + 0.020, side * 0.38, -0.24),
          _cyl(rOut + 0.020, side * 0.62, -0.13),
          _cyl(rOut + 0.018, side * 0.88, -0.03),
        ],
        spineRads: const [0.014, 0.014, 0.013, 0.011],
        leafPairs: 6,
        leafLen: 0.088,
        leafWidth: 0.042,
        layerBias: 0.005,
      );
      // Upright Temple Laurel Branch climbing gracefully up outer Gothic spire (±60°)
      addLaurelBranch(
        spinePts: [
          _cyl(rOut + 0.015, side * 0.94, -0.24),
          _cyl(rOut + 0.016, side * 1.02, 0.02),
          _cyl(rOut + 0.015, side * 1.10, 0.27),
        ],
        spineRads: const [0.012, 0.012, 0.010],
        leafPairs: 5,
        leafLen: 0.080,
        leafWidth: 0.038,
        layerBias: 0.005,
        tipLeaf: true,
      );
    }

    // ── 5. Central 5-Part Celestial Lancet Superstructure ───────────────────
    // 14-Ray Solar Sunburst with Rainbow Moonstone Center Boss (0°, y = +0.16)
    b.addStarburst3d(
      center: _cyl(0.81, 0.0, 0.16),
      normal: _cylNormal(0.0, 0.05),
      upAxis: const Vec3(0, 1, 0),
      rayCount: 14,
      outerRadius: 0.140,
      altOuterRadius: 0.098,
      innerRadius: 0.048,
      depthHalf: 0.026,
      primaryMaterial: CrownMaterial3d.goldPolished,
      centerBossMaterial: CrownMaterial3d.moonstoneOpal,
      bossRadius: 0.043,
      layerBias: 0.005,
      addCenterSparkle: true,
    );

    // Suspended Upper Rainbow Moonstone Cabochon in Lancet Window (0°, y = +0.43)
    final upperMoonCenter = _cyl(0.76, 0.0, 0.43);
    b.addCabochonGemstone(
      center: upperMoonCenter + const Vec3(0, 0, 0.014),
      normal: _cylNormal(0.0, 0.04),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.072,
      radiusY: 0.078,
      height: 0.048,
      material: CrownMaterial3d.moonstoneOpal,
      stacks: 5,
      slices: 14,
      paveBeads: 16,
      paveMaterial: CrownMaterial3d.goldPolished,
      layerBias: 0.005,
    );
    // Double-sided finished cabochon back visible at 180° rotation
    b.addCabochonGemstone(
      center: upperMoonCenter - const Vec3(0, 0, 0.014),
      normal: -_cylNormal(0.0, 0.04),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.060,
      radiusY: 0.066,
      height: 0.034,
      material: CrownMaterial3d.moonstoneOpal,
      stacks: 4,
      slices: 12,
      layerBias: 0.005,
    );

    // Cradle stem connecting upper cabochon and solar sunburst
    b.addSweptTube(
      points: [
        _cyl(0.80, 0.0, 0.24),
        _cyl(0.76, 0.0, 0.35),
      ],
      radii: const [0.017, 0.015],
      sides: 6,
      material: CrownMaterial3d.goldPolished,
    );

    // Twin Towering Central Laurel Branches + Pointed Lancet Arch + Shepherd Crooks
    for (final side in [-1.0, 1.0]) {
      addLaurelBranch(
        spinePts: [
          _cyl(0.84, side * 0.38, -0.01),
          _cyl(0.80, side * 0.35, 0.22),
          _cyl(0.77, side * 0.24, 0.46),
          _cyl(0.75, side * 0.14, 0.62),
        ],
        spineRads: const [0.017, 0.015, 0.013, 0.008],
        leafPairs: 7,
        leafLen: 0.095,
        leafWidth: 0.044,
        layerBias: 0.004,
        tipLeaf: true,
      );

      // Lancet Arch ribs converging cleanly at Summit Apex (0°, y = +0.86)
      b.addSmoothTube(
        controlPoints: [
          _cyl(0.77, side * 0.24, 0.46),
          Vec3(side * 0.18, 0.68, 0.74),
          Vec3(0.0, 0.86, 0.74),
        ],
        controlRadii: const [0.018, 0.017, 0.014],
        subdivs: 2,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
      );

      // Side Shepherd-Crook Curl Arch (±28°, y = +0.54) + Hanging 8-Pointed Star Charm
      b.addSmoothTube(
        controlPoints: [
          _cyl(0.80, side * 0.35, 0.22),
          _cyl(0.78, side * 0.42, 0.48),
          _cyl(0.77, side * 0.51, 0.53),
          _cyl(0.78, side * 0.57, 0.48),
        ],
        controlRadii: const [0.015, 0.015, 0.013, 0.011],
        subdivs: 2,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
      );
      final hangAnchor = _cyl(0.78, side * 0.56, 0.48);
      final hangStarPos = hangAnchor - const Vec3(0, 0.13, 0);
      b.addSweptTube(
        points: [hangAnchor, hangStarPos],
        radii: const [0.007, 0.006],
        sides: 5,
        material: CrownMaterial3d.goldPolished,
      );
      b.addStarburst3d(
        center: hangStarPos,
        normal: _cylNormal(side * 0.56),
        upAxis: const Vec3(0, 1, 0),
        rayCount: 8,
        outerRadius: 0.072,
        altOuterRadius: 0.048,
        innerRadius: 0.020,
        depthHalf: 0.018,
        primaryMaterial: CrownMaterial3d.goldPolished,
        centerBossMaterial: CrownMaterial3d.pearl,
        bossRadius: 0.016,
        layerBias: 0.005,
        addCenterSparkle: true,
      );
    }

    // Dangling 8-Pointed Summit Star inside Center Lancet Apex Window (0°, y = +0.69)
    b.addSweptTube(
      points: [Vec3(0.0, 0.85, 0.74), Vec3(0.0, 0.71, 0.74)],
      radii: const [0.008, 0.007],
      sides: 5,
      material: CrownMaterial3d.goldPolished,
    );
    b.addStarburst3d(
      center: Vec3(0.0, 0.69, 0.74),
      normal: _cylNormal(0.0, 0.04),
      upAxis: const Vec3(0, 1, 0),
      rayCount: 8,
      outerRadius: 0.072,
      altOuterRadius: 0.048,
      innerRadius: 0.020,
      depthHalf: 0.020,
      primaryMaterial: CrownMaterial3d.goldPolished,
      centerBossMaterial: CrownMaterial3d.pearl,
      bossRadius: 0.016,
      layerBias: 0.006,
      addCenterSparkle: true,
    );
    b.addSphere(
      center: Vec3(0.0, 0.87, 0.74),
      radius: 0.022,
      stacks: 3,
      slices: 5,
      material: CrownMaterial3d.goldPolished,
    );

    // ── 6. Corner-Draped Pearl Chains & Faceted Clear Crystal Briolettes ────
    void addGoldenPearlSwag({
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
          radius: (i % 3 == 1) ? 0.017 : 0.012,
          stacks: 3,
          slices: 5,
          material: (i % 3 == 1)
              ? CrownMaterial3d.pearl
              : CrownMaterial3d.goldPolished,
          layerBias: 0.002,
        );
      }
    }

    for (final side in [-1.0, 1.0]) {
      final pCornerInner = _cyl(rOut + 0.018, side * 0.56, -0.35);
      final pCornerMid = _cyl(rOut + 0.020, side * 0.84, -0.36);
      final pCornerOuter = _cyl(rOut + 0.020, side * 1.12, -0.35);

      // Draped dual corner pearl-gold chains (center ±32° remains clear)
      addGoldenPearlSwag(p0: pCornerInner, p1: pCornerMid, sag: 0.14, beads: 9);
      addGoldenPearlSwag(p0: pCornerInner, p1: pCornerMid, sag: 0.08, beads: 8);
      addGoldenPearlSwag(p0: pCornerMid, p1: pCornerOuter, sag: 0.18, beads: 10);
      addGoldenPearlSwag(p0: pCornerMid, p1: pCornerOuter, sag: 0.11, beads: 9);

      // Matching rear festoons
      final pRear1 = _cyl(rOut + 0.018, side * 2.24, -0.34);
      final pRear2 = _cyl(rOut + 0.018, side * 2.74, -0.34);
      addGoldenPearlSwag(p0: pRear1, p1: pRear2, sag: 0.14, beads: 9);

      // Clear Iridescent Faceted Crystal Briolettes hanging under left & right temples
      void addCrystalDrop(double th, double yTop, double stem, double len, double rad) {
        final anchor = _cyl(rOut + 0.018, th, yTop);
        b.addSweptTube(
          points: [anchor, anchor - Vec3(0, stem, 0)],
          radii: const [0.008, 0.007],
          sides: 5,
          material: CrownMaterial3d.goldPolished,
        );
        b.addCrystalBriolette(
          topAttach: anchor - Vec3(0, stem, 0),
          length: len,
          maxRadius: rad,
          material: CrownMaterial3d.crystalBriolette,
        );
      }

      addCrystalDrop(side * 0.66, -0.35, 0.10, 0.125, 0.030);
      addCrystalDrop(side * 1.10, -0.35, 0.16, 0.140, 0.032);
      addCrystalDrop(side * 2.48, -0.34, 0.12, 0.125, 0.030);
    }

    final mesh = b.build();
    assert(
      mesh.vertexCount < 65535,
      'DemiGoddess3dModel vertexCount (${mesh.vertexCount}) exceeds Uint16 limit 65535',
    );
    return mesh;
  }
}

/// CustomPainter rendering the true 3D Demi Goddess crown model with full yaw,
/// pitch, zoom, iridescent moonstone cabochons, cobalt sapphires, dual gold/silver
/// crescents & wireframe toggle.
class DemiGoddess3dCrownPainter extends CustomPainter {
  final double yaw;
  final double pitch;
  final Color glowColor;
  final bool enableShadow;
  final double zoom;
  final bool wireframeOverlay;

  const DemiGoddess3dCrownPainter({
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
      mesh: DemiGoddess3dModel.mesh,
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }

  @override
  bool shouldRepaint(covariant DemiGoddess3dCrownPainter old) =>
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.glowColor != glowColor ||
      old.enableShadow != enableShadow ||
      old.zoom != zoom ||
      old.wireframeOverlay != wireframeOverlay;
}
