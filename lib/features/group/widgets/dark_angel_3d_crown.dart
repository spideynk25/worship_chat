import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';

/// Builds and caches the true 3D multi-part jewelry CAD mesh of the
/// **Dark Angel Crown** (`dark_angel.png`):
/// - Sleek open-backed smoked-silver & dark-gunmetal chrome tiara headband (`±142°`)
///   terminating in smooth tapered temple ends at the rear
/// - Sculpted feathered dark angel wings anchored behind the center crest shoulder,
///   sweeping upward and curling inward into towering crescent pinions (`y ≈ +0.74`)
///   with tangent-swept chrome outer flight feathers (`silverPlatinum`) and layered
///   dark-gunmetal inner wing coverts (`darkGunmetal`)
/// - Pointed gothic center crest housing a tall Hero Marquise Faceted Amethyst
///   (`royalDarkAmethyst`) in silver gothic prongs, an apex marquise amethyst spire,
///   and a lower forehead diamond amethyst nestled in a V-bezel notch
/// - Deep violet-obsidian filigree scrollwork pockets (`darkVioletEnamel`)
/// - Pierced curved-acanthus temple galleries terminating in hooked gothic horn peaks
///   cradling pointed marquise amethyst gems (`±62°`).
class DarkAngel3dModel {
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

  static CrownMesh3dData _build() {
    final b = MeshBuilder3d();

    const double rBand = 0.85;
    const double maxTheta = 2.48; // ~142° open-backed tiara wrap
    const int bandSegs = 56;

    double bandY(double theta) {
      final absT = theta.abs();
      final frontDip = _smoothstep(0.55, 0.0, absT) * 0.025;
      final rearTaper = _smoothstep(1.30, maxTheta, absT) * 0.015;
      return -0.34 - frontDip + rearTaper;
    }

    // ── 1. Open-Backed Sculpted Chrome & Gunmetal Tiara Headband ────────────
    final bandRings = <List<int>>[];
    const int profPts = 8;
    for (int i = 0; i <= bandSegs; i++) {
      final t = i / bandSegs;
      final theta = -maxTheta + t * (maxTheta * 2.0);
      final absT = theta.abs();
      final yc = bandY(theta);
      final taper = 0.45 + 0.55 * _smoothstep(maxTheta, 0.90, absT);
      final halfH = 0.032 * taper;
      final radThick = 0.026 * taper;
      final radOut = _cylNormal(theta);

      final prof = <(double, double, double, double, CrownMaterial3d, double)>[
        (rBand + radThick * 0.15, yc + halfH, 0.15, 0.98, CrownMaterial3d.silverPlatinum, 0.96),
        (rBand + radThick * 0.92, yc + halfH * 0.48, 0.85, 0.52, CrownMaterial3d.silverPlatinum, 1.00),
        (rBand + radThick, yc, 1.0, 0.0, CrownMaterial3d.silverPlatinum, 1.00),
        (rBand + radThick * 0.92, yc - halfH * 0.48, 0.85, -0.52, CrownMaterial3d.darkGunmetal, 0.85),
        (rBand + radThick * 0.15, yc - halfH, 0.15, -0.98, CrownMaterial3d.darkGunmetal, 0.70),
        (rBand - radThick * 0.72, yc - halfH * 0.55, -0.82, -0.55, CrownMaterial3d.darkGunmetal, 0.48),
        (rBand - radThick * 0.82, yc, -1.0, 0.0, CrownMaterial3d.darkGunmetal, 0.42),
        (rBand - radThick * 0.72, yc + halfH * 0.55, -0.82, 0.55, CrownMaterial3d.darkGunmetal, 0.52),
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

    // Smooth rounded temple terminal caps closing the open-back tiara ends
    for (final side in [-1.0, 1.0]) {
      final tipTh = side * maxTheta;
      b.addSphere(
        center: _cyl(rBand, tipTh, bandY(tipTh)),
        radius: 0.017,
        stacks: 4,
        slices: 6,
        material: CrownMaterial3d.darkGunmetal,
        aoBase: 0.65,
        aoTop: 0.95,
      );
    }

    // ── 2. Pointed Center Gothic Crest, Hero Marquise Amethysts & Dark Aura ──
    final vMid = _cyl(rBand + 0.028, 0.0, -0.31);
    final vTip = _cyl(rBand + 0.032, 0.0, -0.40);
    for (final side in [-1.0, 1.0]) {
      b.addSmoothTube(
        controlPoints: [
          _cyl(rBand + 0.024, side * 0.14, bandY(side * 0.14)),
          _cyl(rBand + 0.030, side * 0.06, -0.365),
          vTip,
        ],
        controlRadii: const [0.014, 0.015, 0.008],
        subdivs: 2,
        sides: 6,
        material: CrownMaterial3d.silverPlatinum,
        layerBias: 0.005,
      );
    }

    // Bottom Center Marquise Amethyst (`0°, y = -0.305`)
    b.addFacetedGemstone(
      center: vMid,
      normal: _cylNormal(0.0),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.030,
      radiusY: 0.052,
      height: 0.026,
      material: CrownMaterial3d.royalDarkAmethyst,
      facets: 8,
      bezelMaterial: CrownMaterial3d.darkGunmetal,
      marquisePointed: true,
      layerBias: 0.007,
    );

    // Hero Tall Marquise Amethyst Gem (`0°, y = -0.02`, deep gothic violet)
    final heroCenter = _cyl(rBand + 0.018, 0.0, -0.02);
    final heroNrm = _cylNormal(0.0, 0.03);
    b.addFacetedGemstone(
      center: heroCenter + heroNrm * 0.010,
      normal: heroNrm,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.115,
      radiusY: 0.184,
      height: 0.082,
      material: CrownMaterial3d.royalDarkAmethyst,
      facets: 12,
      bezelMaterial: CrownMaterial3d.silverPlatinum,
      marquisePointed: true,
      layerBias: 0.0065,
    );
    // Double-sided dark violet enamel back jewel visible at 180° rotation
    b.addFacetedGemstone(
      center: heroCenter - heroNrm * 0.012,
      normal: -heroNrm,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.102,
      radiusY: 0.165,
      height: 0.040,
      material: CrownMaterial3d.darkVioletEnamel,
      facets: 10,
      bezelMaterial: CrownMaterial3d.darkGunmetal,
      marquisePointed: true,
      layerBias: 0.0055,
      addSparkle: false,
    );

    // Upper Crown Apex Marquise Amethyst Finial (`0°, y = +0.34`) + Spear Cage
    final apexGemCenter = _cyl(rBand - 0.01, 0.0, 0.34);
    b.addFacetedGemstone(
      center: apexGemCenter + heroNrm * 0.008,
      normal: heroNrm,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.036,
      radiusY: 0.068,
      height: 0.032,
      material: CrownMaterial3d.royalDarkAmethyst,
      facets: 8,
      bezelMaterial: CrownMaterial3d.silverPlatinum,
      marquisePointed: true,
      layerBias: 0.0068,
    );
    b.addFacetedGemstone(
      center: apexGemCenter - heroNrm * 0.008,
      normal: -heroNrm,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.030,
      radiusY: 0.056,
      height: 0.020,
      material: CrownMaterial3d.darkVioletEnamel,
      facets: 8,
      bezelMaterial: CrownMaterial3d.darkGunmetal,
      marquisePointed: true,
      layerBias: 0.006,
      addSparkle: false,
    );
    final crestPeak = _cyl(rBand - 0.015, 0.0, 0.445);
    for (final side in [-1.0, 1.0]) {
      b.addSmoothTube(
        controlPoints: [
          _cyl(rBand + 0.012, side * 0.06, -0.22),
          _cyl(rBand + 0.022, side * 0.14, -0.02),
          _cyl(rBand + 0.012, side * 0.06, 0.18),
          _cyl(rBand - 0.005, side * 0.058, 0.34),
          crestPeak,
        ],
        controlRadii: const [0.014, 0.018, 0.015, 0.013, 0.005],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.silverPlatinum,
        layerBias: 0.006,
      );

      // Sculpted Gothic Acanthus Scrolls framing Hero Amethyst
      b.addSmoothTube(
        controlPoints: [
          _cyl(rBand + 0.012, side * 0.10, -0.14),
          _cyl(rBand + 0.020, side * 0.24, 0.05),
          _cyl(rBand + 0.014, side * 0.19, 0.23),
          _cyl(rBand + 0.006, side * 0.09, 0.15),
        ],
        controlRadii: const [0.015, 0.019, 0.014, 0.007],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.silverPlatinum,
        layerBias: 0.005,
      );
      // Tucked Dark-Violet Enamel Gothic Backing strictly inside the center scroll arches
      final bayPt = _cyl(rBand - 0.008, side * 0.14, -0.04);
      final bayDir = Vec3(side * 0.24, 0.95, -0.15).normalized();
      final bayOut = _cylNormal(side * 0.14);
      b.addSculptedPetal(
        baseCenter: bayPt,
        forwardDir: bayDir,
        rightDir: bayDir.cross(bayOut).normalized(),
        outwardDir: bayOut,
        length: 0.17,
        maxWidth: 0.062,
        cupDepth: 0.010,
        thickness: 0.014,
        backBend: -0.03,
        lengthSteps: 4,
        widthSteps: 2,
        material: CrownMaterial3d.darkVioletEnamel,
        aoBase: 0.66,
        aoTip: 0.96,
        layerBias: 0.0012,
      );

      // Lower Sweeping Forehead S-Scroll Bolster filled with Dark Violet Enamel
      b.addSmoothTube(
        controlPoints: [
          _cyl(rBand + 0.026, side * 0.05, -0.25),
          _cyl(rBand + 0.024, side * 0.21, -0.18),
          _cyl(rBand + 0.022, side * 0.34, -0.22),
          _cyl(rBand + 0.020, side * 0.28, -0.28),
        ],
        controlRadii: const [0.016, 0.020, 0.015, 0.009],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.silverPlatinum,
        layerBias: 0.0055,
      );
      final bolsterPt = _cyl(rBand + 0.012, side * 0.16, -0.27);
      final bDir = Vec3(side * 0.88, 0.32, -0.25).normalized();
      final bOut = _cylNormal(side * 0.21);
      b.addSculptedPetal(
        baseCenter: bolsterPt,
        forwardDir: bDir,
        rightDir: bDir.cross(bOut).normalized(),
        outwardDir: bOut,
        length: 0.145,
        maxWidth: 0.056,
        cupDepth: 0.008,
        thickness: 0.012,
        backBend: -0.04,
        lengthSteps: 3,
        widthSteps: 2,
        material: CrownMaterial3d.darkVioletEnamel,
        aoBase: 0.65,
        aoTip: 0.95,
        layerBias: 0.002,
      );
    }

    // ── 3. Towering Sculpted Feathered Dark Angel Wings ─────────────────────
    for (final side in [-1.0, 1.0]) {
      // Sweeping leading inner-upper wing spar anchored behind Hero Amethyst shoulder
      Vec3 wingBone(double u) {
        final th = side *
            (0.22 +
                0.70 * math.sin(u * math.pi * 0.62) -
                0.20 * math.pow(u, 2.2));
        final r = rBand +
            0.01 +
            0.13 * math.pow(math.sin(u * math.pi * 0.72), 0.80);
        final y = -0.02 + 0.42 * u + 0.30 * u * u;
        return _cyl(r, th, y);
      }

      // Continuous sculptural dark-gunmetal trailing wing web anchored at Hero bolster root (`±16°`)
      Vec3 wingTrailEdge(double u) {
        final th = side *
            (0.28 +
                0.78 * math.sin(u * math.pi * 0.68) -
                0.18 * math.pow(u, 2.0));
        final r = rBand + 0.02 + 0.13 * math.sin(u * math.pi * 0.76);
        final y = -0.14 + 0.42 * u + 0.40 * u * u;
        return _cyl(r, th, y);
      }

      // Chrome Outer Leading Bone + Dark Gunmetal Inner Under-Rib
      {
        final bonePts = <Vec3>[];
        final boneRads = <double>[];
        final innerPts = <Vec3>[];
        final innerRads = <double>[];
        final trailPts = <Vec3>[];
        final trailRads = <double>[];
        const int segs = 24;
        for (int i = 0; i <= segs; i++) {
          final u = i / segs;
          final pt = wingBone(u);
          bonePts.add(pt);
          boneRads.add(0.021 * (1.0 - 0.78 * math.pow(u, 1.8)) + 0.004);
          innerPts.add(
            pt + Vec3(side * 0.016 * (1.0 - 0.4 * u), -0.016 * (1.0 - 0.3 * u), -0.014),
          );
          innerRads.add(0.014 * (1.0 - 0.76 * math.pow(u, 1.8)) + 0.003);
          final tp = wingTrailEdge(u);
          trailPts.add(tp);
          trailRads.add(0.012 * (1.0 - 0.72 * math.pow(u, 1.6)) + 0.003);
        }
        b.addSweptTube(
          points: bonePts,
          radii: boneRads,
          sides: 7,
          material: CrownMaterial3d.silverPlatinum,
          layerBias: 0.006,
        );
        b.addSweptTube(
          points: innerPts,
          radii: innerRads,
          sides: 6,
          material: CrownMaterial3d.darkGunmetal,
          layerBias: 0.0045,
        );
        b.addSweptTube(
          points: trailPts,
          radii: trailRads,
          sides: 6,
          material: CrownMaterial3d.darkGunmetal,
          layerBias: 0.004,
        );
      }

      // 11 Overlapping Sculpted Wing Flight Feathers spanning cleanly from leading wing bone
      // across the dark gunmetal wing web and shooting up into layered crescent wingtips!
      // Uses twist-free addSculptedPetal aligned smoothly along the curved wing fan trajectory.
      const int totalFeathers = 11;
      for (int p = 0; p < totalFeathers; p++) {
        final t = p / (totalFeathers - 1);
        final uRoot = 0.06 + t * 0.84;
        final root = wingBone(uRoot);
        final trailPt = wingTrailEdge((uRoot + 0.06).clamp(0.0, 1.0));
        final chord = (trailPt - root);
        final chordLen = chord.length;
        final tanUp = (wingBone((uRoot + 0.04).clamp(0.0, 1.0)) -
                wingBone((uRoot - 0.04).clamp(0.0, 1.0)))
            .normalized();
        final radOut = Vec3(root.x, 0.0, root.z).normalized();

        // Smooth angular progression: lower feathers sweep gently out across the bay toward
        // temple peak (`t=0..0.4`), middle fan up-out (`t=0.4..0.7`), tips soar vertical/in (`t>0.7`)!
        final tipWeight = 0.25 + 0.72 * math.pow(t, 1.45);
        final rawDir = (chord.normalized() * (1.0 - tipWeight * 0.45) +
                tanUp * tipWeight +
                Vec3(side * (0.28 - 0.42 * math.pow(t, 1.8)), 0.35 + 0.45 * t, -0.08 * (1.0 - t)))
            .normalized();
        final rw = rawDir.cross(radOut).normalized();
        final pOut = rw.cross(rawDir).normalized();
        final fLen = chordLen * 0.78 + 0.125 + 0.095 * math.pow(t, 1.35);
        final fWid = 0.056 + 0.012 * math.sin(t * math.pi);

        b.addSculptedPetal(
          baseCenter: root - rawDir * 0.014,
          forwardDir: rawDir,
          rightDir: rw,
          outwardDir: pOut,
          length: fLen,
          maxWidth: fWid,
          cupDepth: 0.010,
          thickness: 0.014,
          backBend: 0.035,
          lengthSteps: 4,
          widthSteps: 2,
          material: p.isEven ? CrownMaterial3d.silverPlatinum : CrownMaterial3d.darkGunmetal,
          innerMaterial: CrownMaterial3d.darkGunmetal,
          aoBase: 0.62,
          aoTip: 1.0,
          layerBias: 0.0035 + (p % 2) * 0.0005,
        );
      }

      // ── 4. Flowing Gothic Filigree Temple Gallery & Hooked Side Peak Amethysts
      final sideHornTip = _cyl(rBand + 0.025, side * 1.12, 0.04);
      b.addSmoothTube(
        controlPoints: [
          _cyl(rBand + 0.018, side * 0.40, bandY(side * 0.40) + 0.01),
          _cyl(rBand + 0.020, side * 0.68, -0.14),
          _cyl(rBand + 0.022, side * 0.96, -0.06),
          sideHornTip,
          _cyl(rBand + 0.020, side * 1.18, -0.12),
          _cyl(rBand + 0.016, side * 1.22, bandY(side * 1.22)),
        ],
        controlRadii: const [0.012, 0.013, 0.014, 0.009, 0.014, 0.012],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.silverPlatinum,
        layerBias: 0.0055,
      );

      // Soft graceful lower scroll arch + curled gothic filigree leaves anchored end-to-end
      final wavePts = <Vec3>[];
      final waveRads = <double>[];
      for (int i = 0; i <= 12; i++) {
        final f = i / 12.0;
        final th = side * (0.38 + f * 0.64);
        final waveY = bandY(th) + 0.015 + math.sin(f * math.pi) * 0.14;
        wavePts.add(_cyl(rBand + 0.020, th, waveY));
        waveRads.add(0.010);
      }
      b.addSweptTube(
        points: wavePts,
        radii: waveRads,
        sides: 5,
        material: CrownMaterial3d.darkGunmetal,
        layerBias: 0.0042,
      );
      for (int s = 0; s < 3; s++) {
        final st = side * (0.48 + s * 0.18);
        final rootPt = _cyl(rBand + 0.018, st, bandY(st) + 0.015);
        final outN = _cylNormal(st);
        final lDir = (Vec3(side * 0.58, 0.78, -0.14) + outN * 0.14).normalized();
        final rw = lDir.cross(outN).normalized();
        b.addSculptedPetal(
          baseCenter: rootPt,
          forwardDir: lDir,
          rightDir: rw,
          outwardDir: rw.cross(lDir).normalized(),
          length: 0.105 + s * 0.012,
          maxWidth: 0.032,
          cupDepth: 0.007,
          thickness: 0.010,
          backBend: 0.03,
          lengthSteps: 3,
          widthSteps: 2,
          material: s.isEven ? CrownMaterial3d.silverPlatinum : CrownMaterial3d.darkGunmetal,
          aoBase: 0.65,
          aoTip: 0.98,
          layerBias: 0.0046,
        );
      }

      // Temple Pointed Marquise Amethyst nested inside Hooked Side Peak (`±62°, y = -0.155`)
      final templeGemTh = side * 1.09;
      b.addFacetedGemstone(
        center: _cyl(rBand + 0.026, templeGemTh, -0.155),
        normal: _cylNormal(templeGemTh),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.036,
        radiusY: 0.068,
        height: 0.032,
        material: CrownMaterial3d.royalDarkAmethyst,
        facets: 8,
        bezelMaterial: CrownMaterial3d.silverPlatinum,
        marquisePointed: true,
        layerBias: 0.0068,
      );

      // Sleek Tapered Temple Scroll & Rear Accent Amethyst (`±102°`) so 90° profile flows cleanly
      b.addSmoothTube(
        controlPoints: [
          _cyl(rBand + 0.014, side * 1.22, -0.28),
          _cyl(rBand + 0.016, side * 1.50, -0.25),
          _cyl(rBand + 0.014, side * 1.78, -0.32),
        ],
        controlRadii: const [0.011, 0.012, 0.006],
        subdivs: 2,
        sides: 5,
        material: CrownMaterial3d.silverPlatinum,
        layerBias: 0.0045,
      );
      final rearAccentTh = side * 1.86;
      b.addFacetedGemstone(
        center: _cyl(rBand + 0.020, rearAccentTh, bandY(rearAccentTh)),
        normal: _cylNormal(rearAccentTh),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.025,
        radiusY: 0.036,
        height: 0.022,
        material: CrownMaterial3d.royalDarkAmethyst,
        facets: 8,
        bezelMaterial: CrownMaterial3d.darkGunmetal,
        marquisePointed: true,
        layerBias: 0.006,
      );
    }

    final mesh = b.build();
    assert(
      mesh.vertexCount < 65535,
      'DarkAngel3dModel vertexCount (${mesh.vertexCount}) exceeds Uint16 limit 65535',
    );
    return mesh;
  }
}

/// CustomPainter rendering the true 3D Dark Angel crown model with full yaw,
/// pitch, zoom, feathered gunmetal/chrome wings, marquise amethysts & wireframe toggle.
class DarkAngel3dCrownPainter extends CustomPainter {
  final double yaw;
  final double pitch;
  final Color glowColor;
  final bool enableShadow;
  final double zoom;
  final bool wireframeOverlay;

  const DarkAngel3dCrownPainter({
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
      mesh: DarkAngel3dModel.mesh,
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }

  @override
  bool shouldRepaint(covariant DarkAngel3dCrownPainter old) =>
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.glowColor != glowColor ||
      old.enableShadow != enableShadow ||
      old.zoom != zoom ||
      old.wireframeOverlay != wireframeOverlay;
}
