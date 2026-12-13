import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';

/// Builds and caches the true 3D multi-part jewelry CAD mesh of the
/// **Goddess Crown** (`goddess.png`):
/// - Hollow solid 360° burnished bronze-gold circlet with twin pearl rails, rear
///   3-knuckle hinged clasp, side fire-opal medallions, and carved laurel relief
/// - Five-spired Gothic-celestial silhouette: towering central pointed lancet
///   arch cradling a hanging apex 8-point star, suspended Fire-Opal, and 14-ray
///   solar starburst, flanked by twin shepherd-crook arches with hanging stars,
///   pointed inner peaks, and swept temple spires
/// - Lush sculpted 3D golden laurel leaf branches climbing every front & side vine
/// - Four silver diamond-pavé crescent moons flanking the giant central Fire-Opal
/// - Corner-draped dual pearl & gold chains with fiery amber-garnet briolette drops.
class Goddess3dModel {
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
    final cornerPull = _smoothstep(1.06, 0.72, absTheta) * 0.025;
    return -0.35 - cornerPull;
  }

  static double _bandTopY(double absTheta) {
    // Sleek undulating crown collar with low temples so upper moons & scrolls float cleanly
    final centerDip = _smoothstep(0.36, 0.0, absTheta) * 0.05;
    final shoulderArch = math.sin(_smoothstep(1.22, 0.42, absTheta) * math.pi) * 0.055;
    return -0.02 + centerDip + shoulderArch;
  }

  static CrownMesh3dData _build() {
    final b = MeshBuilder3d();

    const double rIn = 0.77;
    const double rOut = 0.87;
    const int ringSegs = 68;

    // ── 1. Hollow Solid 360° Circlet Band with Outer Gothic Temple Spires ───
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
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: layerBias,
      );

      final (sampled, _) = MeshBuilder3d.sampleCatmullRom(
        spinePts,
        spineRads,
        subdivsPerSegment: 4,
      );
      if (sampled.length < 3) return;

      for (int k = 0; k < leafPairs; k++) {
        final frac = (k + 0.55) / (leafPairs + 0.3);
        final idx = (frac * (sampled.length - 2)).round().clamp(1, sampled.length - 2);
        final pt = sampled[idx];
        final tan = (sampled[idx + 1] - sampled[idx - 1]).normalized();
        final outN = Vec3(pt.x, 0.08, pt.z).normalized();
        final sidePerp = outN.cross(tan).normalized();
        final taper = 0.72 + 0.38 * math.sin(frac * math.pi);

        for (final lr in [-1.0, 1.0]) {
          final lDir = (tan * 0.62 + sidePerp * (lr * 0.76) + outN * 0.16).normalized();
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
            thickness: 0.014,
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
          length: leafLen * 0.85,
          maxWidth: leafWidth * 0.85,
          cupDepth: 0.008,
          thickness: 0.014,
          backBend: 0.08,
          lengthSteps: 3,
          widthSteps: 2,
          material: CrownMaterial3d.goldPolished,
          layerBias: layerBias + 0.001,
        );
      }
    }

    // ── 2. Dual 360° Pearl Borders (Sides & Rear) & Top Finials ───────────
    for (final side in [-1.0, 1.0]) {
      const int beadCount = 20;
      for (int i = 0; i < beadCount; i++) {
        final t = i / (beadCount - 1);
        final theta = side * (1.24 + t * (3.02 - 1.24));
        final absT = theta.abs();
        b.addSphere(
          center: _cyl(rOut + 0.015, theta, _bandTopY(absT) - 0.002),
          radius: 0.022,
          stacks: 4,
          slices: 5,
          material: CrownMaterial3d.pearl,
          layerBias: 0.002,
        );
        b.addSphere(
          center: _cyl(rOut + 0.015, theta, _bandBottomY(absT) + 0.002),
          radius: 0.022,
          stacks: 4,
          slices: 5,
          material: CrownMaterial3d.pearl,
          layerBias: 0.002,
        );
      }

      // Pierced Open Gothic Cathedral Peak (±45°) & Swept Outer Temple Spire (±65°)
      final innerPeakTip = _cyl(0.84, side * 0.78, 0.35);
      final outerSpireTip = _cyl(0.90, side * 1.13, 0.42);
      // Graceful ogee Gothic arch frame + open curved trefoil scroll infill
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.008, side * 0.56, 0.03),
          _cyl(0.86, side * 0.65, 0.14),
          _cyl(0.85, side * 0.71, 0.25),
          innerPeakTip,
          _cyl(0.85, side * 0.85, 0.25),
          _cyl(0.86, side * 0.90, 0.14),
          _cyl(rOut + 0.008, side * 0.96, 0.03),
        ],
        controlRadii: const [0.015, 0.015, 0.015, 0.014, 0.015, 0.015, 0.015],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.003,
      );
      b.addSmoothTube(
        controlPoints: [
          _cyl(0.85, side * 0.64, 0.06),
          _cyl(0.85, side * 0.73, 0.17),
          _cyl(0.84, side * 0.78, 0.12),
          _cyl(0.85, side * 0.83, 0.17),
          _cyl(0.85, side * 0.92, 0.06),
        ],
        controlRadii: const [0.010, 0.011, 0.012, 0.011, 0.010],
        subdivs: 3,
        sides: 5,
        material: CrownMaterial3d.goldRecessed,
        layerBias: 0.0025,
      );
      b.addSphere(
        center: _cyl(0.84, side * 0.78, 0.22),
        radius: 0.020,
        stacks: 3,
        slices: 5,
        material: CrownMaterial3d.pearl,
        layerBias: 0.004,
      );

      // Swept Outer Temple Spire cradling temple laurel fan
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.008, side * 0.95, 0.03),
          _cyl(0.88, side * 1.02, 0.18),
          _cyl(0.89, side * 1.07, 0.31),
          outerSpireTip,
          _cyl(0.88, side * 1.18, 0.26),
          _cyl(0.87, side * 1.22, 0.12),
          _cyl(rOut + 0.008, side * 1.25, -0.01),
        ],
        controlRadii: const [0.015, 0.015, 0.015, 0.014, 0.015, 0.014, 0.014],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.003,
      );

      // Gothic Finial Pearls atop both side spires
      b.addSphere(
        center: innerPeakTip + const Vec3(0, 0.025, 0),
        radius: 0.028,
        stacks: 4,
        slices: 6,
        material: CrownMaterial3d.pearl,
        layerBias: 0.006,
      );
      b.addSphere(
        center: outerSpireTip + const Vec3(0, 0.025, 0),
        radius: 0.026,
        stacks: 4,
        slices: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.006,
      );
    }

    // ── 3. Rear 3-Knuckle Hinged Clasp (`180°`) & Side/Back Opal Medallions ──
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

    void addBandLaurelPanel(double thetaCenter, double spanHalf, {bool withOpal = false}) {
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
      if (withOpal) {
        b.addFacetedGemstone(
          center: _cyl(rOut + 0.015, thetaCenter, -0.185),
          normal: _cylNormal(thetaCenter),
          upAxis: const Vec3(0, 1, 0),
          radiusX: 0.036,
          radiusY: 0.048,
          height: 0.026,
          material: CrownMaterial3d.fireOpal,
          facets: 8,
          layerBias: 0.004,
        );
      }
    }

    for (final side in [-1.0, 1.0]) {
      addBandLaurelPanel(side * 1.50, 0.10, withOpal: true);
      addBandLaurelPanel(side * 1.84, 0.10, withOpal: false);
      addBandLaurelPanel(side * 2.18, 0.10, withOpal: true);
      addBandLaurelPanel(side * 2.62, 0.13, withOpal: false);
      addBandLaurelPanel(side * 2.94, 0.11, withOpal: true);

      // Oval Fire-Opal Temple Medallions at ±138°
      final medTh = side * 138.0 * math.pi / 180.0;
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.022, medTh, -0.185),
        normal: _cylNormal(medTh),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.060,
        radiusY: 0.088,
        height: 0.044,
        material: CrownMaterial3d.fireOpal,
        facets: 10,
        paveBeads: 14,
        layerBias: 0.0045,
      );
    }

    // ── 4. Forehead Rails, Center Fire-Opals & Four Silver Crescent Moons ──
    {
      final topArch = <Vec3>[];
      final topRad = <double>[];
      final botArch = <Vec3>[];
      final botRad = <double>[];
      const int nArch = 36;
      for (int i = 0; i <= nArch; i++) {
        final t = i / nArch;
        final th = -1.20 + t * 2.40;
        final absT = th.abs();
        topArch.add(_cyl(rOut + 0.016, th, _bandTopY(absT) - 0.002));
        topRad.add(0.015 + 0.004 * _smoothstep(1.1, 0.3, absT));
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

    // Center Hero Giant Fire-Opal (`0°, y = -0.175`) cleanly bordered inside rim
    b.addFacetedGemstone(
      center: _cyl(rOut + 0.032, 0.0, -0.175),
      normal: _cylNormal(0.0),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.110,
      radiusY: 0.132,
      height: 0.062,
      material: CrownMaterial3d.fireOpal,
      facets: 12,
      paveBeads: 20,
      layerBias: 0.0065,
    );

    // Four Diamond-Pavé Silver Crescent Moons curved cleanly along cylindrical radius
    void addSilverMoon({
      required double theta,
      required double y,
      required double radius,
      required double openSign, // +1 opens right, -1 opens left
      double moonR = 0.066,
    }) {
      final pts = <Vec3>[];
      final rads = <double>[];
      for (int k = 0; k <= 10; k++) {
        final t = k / 10.0;
        final ang = -1.26 + t * 2.52;
        final cx = -openSign * math.cos(ang) * (moonR * 0.72);
        final cy = math.sin(ang) * moonR;
        final ptTheta = theta + cx / radius;
        pts.add(_cyl(radius, ptTheta, y + cy));
        rads.add(0.004 + 0.022 * math.sin(t * math.pi));
      }
      b.addSweptTube(
        points: pts,
        radii: rads,
        sides: 6,
        material: CrownMaterial3d.silverPlatinum,
        layerBias: 0.0065,
      );
      // Diamond/pearl micro studs along crescent spine
      for (int p = 2; p <= 8; p += 2) {
        final n = Vec3(pts[p].x, 0.05, pts[p].z).normalized();
        b.addSphere(
          center: pts[p] + n * 0.015,
          radius: 0.012,
          stacks: 3,
          slices: 5,
          material: CrownMaterial3d.pearl,
          layerBias: 0.0070,
        );
      }
    }

    for (final side in [-1.0, 1.0]) {
      // Lower Silver Crescent Moon cradling Giant Center Opal (`±16.5°, y = -0.175`)
      addSilverMoon(
        theta: side * 0.285,
        y: -0.175,
        radius: rOut + 0.032,
        openSign: -side,
        moonR: 0.066,
      );
      // Upper Silver Crescent Moon floating clearly above brow rail beside Sunburst (`±14°, y = +0.20`)
      addSilverMoon(
        theta: side * 0.24,
        y: 0.20,
        radius: 0.825,
        openSign: -side,
        moonR: 0.062,
      );

      // Baroque S-scroll filigree weaving between center crescents & spires
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.016, side * 0.28, -0.02),
          _cyl(rOut + 0.018, side * 0.44, 0.06),
          _cyl(rOut + 0.018, side * 0.62, 0.02),
          _cyl(rOut + 0.016, side * 0.56, -0.10),
        ],
        controlRadii: const [0.012, 0.013, 0.012, 0.010],
        subdivs: 3,
        sides: 5,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0045,
      );

      // Small Round Fiery Opals tucked symmetrically near center & Gothic spires
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.026, side * 0.16, -0.05),
        normal: _cylNormal(side * 0.16),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.028,
        radiusY: 0.028,
        height: 0.024,
        material: CrownMaterial3d.fireOpal,
        facets: 8,
        layerBias: 0.0065,
      );
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.026, side * 0.36, -0.06),
        normal: _cylNormal(side * 0.36),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.028,
        radiusY: 0.028,
        height: 0.024,
        material: CrownMaterial3d.fireOpal,
        facets: 8,
        layerBias: 0.0065,
      );

      // Mid-Gothic Spire Hero Oval Fire-Opal (±45°, y = +0.03) & Outer Cheek Fire-Opal (±63°, y = -0.15)
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.026, side * 0.78, 0.02),
        normal: _cylNormal(side * 0.78),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.044,
        radiusY: 0.062,
        height: 0.036,
        material: CrownMaterial3d.fireOpal,
        facets: 10,
        paveBeads: 10,
        layerBias: 0.0062,
      );
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.024, side * 1.10, -0.15),
        normal: _cylNormal(side * 1.10),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.042,
        radiusY: 0.062,
        height: 0.034,
        material: CrownMaterial3d.fireOpal,
        facets: 10,
        layerBias: 0.006,
      );

      // Luminous Pearl Studs weaving lower forehead & temples
      b.addSphere(
        center: _cyl(rOut + 0.025, side * 0.30, -0.32),
        radius: 0.026,
        stacks: 4,
        slices: 6,
        material: CrownMaterial3d.pearl,
        layerBias: 0.0065,
      );
      b.addSphere(
        center: _cyl(rOut + 0.024, side * 0.56, -0.25),
        radius: 0.024,
        stacks: 4,
        slices: 6,
        material: CrownMaterial3d.pearl,
        layerBias: 0.0062,
      );

      // Lower Cheek Diagonal Laurel Leaf Garland sweeping out toward Gothic spires
      addLaurelBranch(
        spinePts: [
          _cyl(rOut + 0.018, side * 0.14, -0.31),
          _cyl(rOut + 0.020, side * 0.38, -0.25),
          _cyl(rOut + 0.020, side * 0.62, -0.14),
          _cyl(rOut + 0.018, side * 0.88, -0.04),
        ],
        spineRads: const [0.014, 0.014, 0.013, 0.011],
        leafPairs: 6,
        leafLen: 0.088,
        leafWidth: 0.042,
        layerBias: 0.005,
      );
      // Upright Temple Laurel Fan climbing the outer Gothic peak (`±59°`)
      addLaurelBranch(
        spinePts: [
          _cyl(rOut + 0.015, side * 0.94, -0.26),
          _cyl(rOut + 0.016, side * 1.02, 0.00),
          _cyl(rOut + 0.014, side * 1.07, 0.24),
        ],
        spineRads: const [0.012, 0.012, 0.010],
        leafPairs: 4,
        leafLen: 0.080,
        leafWidth: 0.038,
        layerBias: 0.005,
      );
    }

    // ── 5. Central 5-Part Celestial Lancet Superstructure ───────────────────
    // Lower Center 14-Ray Sunburst + Fire-Opal (`0°, r = 0.81, y = +0.14`)
    b.addStarburst3d(
      center: _cyl(0.81, 0.0, 0.14),
      normal: _cylNormal(0.0, 0.05),
      upAxis: const Vec3(0, 1, 0),
      rayCount: 14,
      outerRadius: 0.142,
      altOuterRadius: 0.100,
      innerRadius: 0.048,
      depthHalf: 0.026,
      primaryMaterial: CrownMaterial3d.goldPolished,
      centerBossMaterial: CrownMaterial3d.fireOpal,
      bossRadius: 0.042,
      layerBias: 0.005,
      addCenterSparkle: true,
    );

    // Suspended Hero Upper Fire-Opal inside Lancet Window (`0°, r = 0.76, y = +0.43`)
    final upperOpalCenter = _cyl(0.76, 0.0, 0.43);
    b.addFacetedGemstone(
      center: upperOpalCenter + const Vec3(0, 0, 0.014),
      normal: _cylNormal(0.0, 0.04),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.068,
      radiusY: 0.088,
      height: 0.044,
      material: CrownMaterial3d.fireOpal,
      facets: 10,
      paveBeads: 14,
      layerBias: 0.005,
    );
    // Double-sided back window so 180° view sees crisp golden & opal jewel back
    b.addFacetedGemstone(
      center: upperOpalCenter - const Vec3(0, 0, 0.014),
      normal: -_cylNormal(0.0, 0.04),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.056,
      radiusY: 0.072,
      height: 0.032,
      material: CrownMaterial3d.fireOpal,
      facets: 8,
      layerBias: 0.005,
    );

    // Cradle stem + flanking scroll collar connecting upper Opal & sunburst
    b.addSweptTube(
      points: [
        _cyl(0.78, 0.0, 0.22),
        _cyl(0.76, 0.0, 0.34),
      ],
      radii: const [0.018, 0.016],
      sides: 6,
      material: CrownMaterial3d.goldPolished,
    );

    // Twin Towering Central Laurel Branches + Pointed Lancet Peak Arch (`0°, y = +0.86`)
    for (final side in [-1.0, 1.0]) {
      // Climbing curved Laurel Branch framing upper silver moons & lancet opal
      addLaurelBranch(
        spinePts: [
          _cyl(0.85, side * 0.38, -0.01),
          _cyl(0.81, side * 0.36, 0.22),
          _cyl(0.77, side * 0.25, 0.46),
          _cyl(0.75, side * 0.14, 0.62),
        ],
        spineRads: const [0.017, 0.015, 0.013, 0.008],
        leafPairs: 7,
        leafLen: 0.095,
        leafWidth: 0.044,
        layerBias: 0.004,
        tipLeaf: true,
      );

      // Sweeping Lancet Gothic Top Arch ribs converging cleanly at Summit Point (`0°, y = +0.86`)
      b.addSmoothTube(
        controlPoints: [
          _cyl(0.77, side * 0.24, 0.46),
          Vec3(side * 0.18, 0.68, 0.74),
          Vec3(0.0, 0.86, 0.74),
        ],
        controlRadii: const [0.018, 0.017, 0.014],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
      );

      // Side Shepherd-Crook Curl Arch (`±28°, y = +0.54`) + Hanging 8-Pointed Star Charm (`y = +0.36`)
      b.addSmoothTube(
        controlPoints: [
          _cyl(0.81, side * 0.36, 0.22),
          _cyl(0.78, side * 0.42, 0.48),
          _cyl(0.77, side * 0.51, 0.53),
          _cyl(0.78, side * 0.57, 0.48),
        ],
        controlRadii: const [0.015, 0.015, 0.013, 0.011],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
      );
      final hangAnchor = _cyl(0.77, side * 0.54, 0.48);
      final hangStarPos = hangAnchor - const Vec3(0, 0.13, 0);
      b.addSweptTube(
        points: [hangAnchor, hangStarPos],
        radii: const [0.007, 0.006],
        sides: 5,
        material: CrownMaterial3d.goldPolished,
      );
      b.addStarburst3d(
        center: hangStarPos,
        normal: _cylNormal(side * 0.54),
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

    // Dangling 8-Pointed Summit Star inside Center Lancet Apex Window (`0°, y = +0.69`)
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
      stacks: 4,
      slices: 5,
      material: CrownMaterial3d.goldPolished,
    );

    // ── 6. Corner-Draped Pearl Chains & Fiery Carnelian Briolette Drops ────
    // Note: dead-center 0° bottom edge remains open & clean (only corner chains!)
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
          stacks: 4,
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

      // Triple graceful front-temple draped swags (center ±32° clear!)
      addGoldenPearlSwag(p0: pCornerInner, p1: pCornerMid, sag: 0.14, beads: 9);
      addGoldenPearlSwag(p0: pCornerInner, p1: pCornerMid, sag: 0.08, beads: 8);
      addGoldenPearlSwag(p0: pCornerMid, p1: pCornerOuter, sag: 0.18, beads: 10);
      addGoldenPearlSwag(p0: pCornerMid, p1: pCornerOuter, sag: 0.11, beads: 9);

      // Rear festoons matching front temple rhythm
      final pRear1 = _cyl(rOut + 0.018, side * 2.24, -0.34);
      final pRear2 = _cyl(rOut + 0.018, side * 2.74, -0.34);
      addGoldenPearlSwag(p0: pRear1, p1: pRear2, sag: 0.14, beads: 9);

      // Inner & Outer Faceted Burnt-Amber Fire-Opal Briolettes hanging under temples!
      void addCornerBriolette(double th, double yTop, double stem, double len, double rad) {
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
          material: CrownMaterial3d.fireOpal,
        );
      }

      addCornerBriolette(side * 0.66, -0.35, 0.10, 0.125, 0.030);
      addCornerBriolette(side * 1.08, -0.35, 0.16, 0.140, 0.032);
      addCornerBriolette(side * 2.48, -0.34, 0.12, 0.125, 0.030);
    }

    final mesh = b.build();
    assert(
      mesh.vertexCount < 65535,
      'Goddess3dModel vertexCount (${mesh.vertexCount}) exceeds Uint16 limit 65535',
    );
    return mesh;
  }
}

/// CustomPainter rendering the true 3D Goddess crown model with full yaw, pitch,
/// zoom, golden laurel wreaths, silver crescents, fire-opals & wireframe toggle.
class Goddess3dCrownPainter extends CustomPainter {
  final double yaw;
  final double pitch;
  final Color glowColor;
  final bool enableShadow;
  final double zoom;
  final bool wireframeOverlay;

  const Goddess3dCrownPainter({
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
      mesh: Goddess3dModel.mesh,
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }

  @override
  bool shouldRepaint(covariant Goddess3dCrownPainter old) =>
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.glowColor != glowColor ||
      old.enableShadow != enableShadow ||
      old.zoom != zoom ||
      old.wireframeOverlay != wireframeOverlay;
}
