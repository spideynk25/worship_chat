import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';

/// Builds and caches the true 3D multi-part jewelry CAD mesh of the
/// **Enchantress Crown** (`enchantress.png`):
/// - Sleek open-backed 18K Rose-Gold (`roseGold`) beveled tiara headband wrapping
///   around the temples (`±142°`) with a bolder front collar bevel and smooth
///   tapered rounded rear terminals
/// - Finely recessed mulberry-plum enamel inner liner shield (`plumEnamel`) tucked
///   strictly behind the outermost rose-gold filigree arches and framed on its
///   concave rear with a complete rose-gold cathedral scroll gallery
/// - Bold, thick sculpted 18K rose-gold Baroque spiral volutes, leaf tendrils,
///   and temple scroll waves sitting proudly forward in deep 3D relief
/// - Faceted vertical Marquise turquoise-cyan center hero & summit crown
///   gemstones (`aquaBlue`), vibrant faceted magenta-ruby front focal stone
///   (`rubyPink`), and 6 domed turquoise cabochon temple orbs.
class Enchantress3dModel {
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

  /// Tight inner silhouette of the recessed plum enamel shield so bare enamel
  /// stays strictly tucked beneath the proud rose-gold scroll contour.
  static double _linerTopY(double absTheta) {
    if (absTheta < 0.14) {
      final t = absTheta / 0.14;
      return ui.lerpDouble(0.50, 0.34, math.pow(t, 0.90).toDouble())!;
    }
    if (absTheta < 0.28) {
      final t = _smoothstep(0.14, 0.28, absTheta);
      return ui.lerpDouble(0.34, 0.25, t)!;
    }
    if (absTheta < 0.42) {
      final t = _smoothstep(0.28, 0.42, absTheta);
      return ui.lerpDouble(0.25, 0.16, t)!;
    }
    if (absTheta < 0.62) {
      final t = _smoothstep(0.42, 0.62, absTheta);
      return ui.lerpDouble(0.16, 0.03, t)!;
    }
    if (absTheta < 0.88) {
      final t = _smoothstep(0.62, 0.88, absTheta);
      return ui.lerpDouble(0.03, 0.02, t)!;
    }
    final t = _smoothstep(0.88, 1.12, absTheta);
    return ui.lerpDouble(0.02, -0.28, t)!;
  }

  static double _bandY(double absTheta) {
    final frontDip = _smoothstep(0.58, 0.0, absTheta) * 0.032;
    final rearTaper = _smoothstep(1.30, 2.48, absTheta) * 0.015;
    return -0.328 - frontDip + rearTaper;
  }

  static CrownMesh3dData _build() {
    final b = MeshBuilder3d();

    const double rBand = 0.85;
    const double maxTheta = 2.48; // ~142° open-backed tiara headband wrap
    const int bandSegs = 60;

    void addSymmetricScroll({
      required List<(double rOff, double absTh, double y, double rad)> specs,
      int subdivs = 3,
      int sides = 6,
      CrownMaterial3d material = CrownMaterial3d.roseGold,
      double layerBias = 0.006,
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

    // ── 1. Open-Backed 18K Rose-Gold Contoured Tiara Headband (±142°) ─────
    final bandRings = <List<int>>[];
    const int profPts = 8;
    for (int i = 0; i <= bandSegs; i++) {
      final t = i / bandSegs;
      final theta = -maxTheta + t * (maxTheta * 2.0);
      final absT = theta.abs();
      final yc = _bandY(absT);
      // Broader beveled front collar across ±68° tapering smoothly into sleek rear headband arms
      final frontFull = _smoothstep(1.40, 0.90, absT);
      final taper = 0.42 + 0.30 * _smoothstep(maxTheta, 0.92, absT) + 0.38 * frontFull;
      final halfH = 0.038 * taper;
      final radThick = 0.028 * (0.45 + 0.55 * _smoothstep(maxTheta, 0.92, absT));
      final radOut = _cylNormal(theta);

      final prof = <(double, double, double, double, CrownMaterial3d, double)>[
        (rBand + radThick * 0.22, yc + halfH, 0.18, 0.98, CrownMaterial3d.roseGold, 0.96),
        (rBand + radThick * 0.95, yc + halfH * 0.46, 0.88, 0.48, CrownMaterial3d.roseGold, 1.00),
        (rBand + radThick * 1.02, yc, 1.0, 0.0, CrownMaterial3d.roseGold, 1.00),
        (rBand + radThick * 0.95, yc - halfH * 0.46, 0.88, -0.48, CrownMaterial3d.roseGoldRecessed, 0.84),
        (rBand + radThick * 0.22, yc - halfH, 0.18, -0.98, CrownMaterial3d.roseGoldRecessed, 0.68),
        (rBand - radThick * 0.72, yc - halfH * 0.55, -0.82, -0.55, CrownMaterial3d.roseGoldRecessed, 0.48),
        (rBand - radThick * 0.82, yc, -1.0, 0.0, CrownMaterial3d.roseGoldRecessed, 0.42),
        (rBand - radThick * 0.72, yc + halfH * 0.55, -0.82, 0.55, CrownMaterial3d.roseGoldRecessed, 0.52),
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

    // Rounded rose-gold caps closing open-back temple ends
    for (final side in [-1.0, 1.0]) {
      final tipTh = side * maxTheta;
      b.addSphere(
        center: _cyl(rBand, tipTh, _bandY(tipTh.abs())),
        radius: 0.017,
        stacks: 4,
        slices: 6,
        material: CrownMaterial3d.roseGold,
        aoBase: 0.68,
        aoTop: 0.98,
      );
    }

    // Crisp gleaming upper & lower collar trim rails cleanly proud of band rim (±72°)
    for (final yOff in [0.028, -0.028]) {
      b.addSmoothTube(
        controlPoints: [
          for (int i = 0; i <= 26; i++)
            () {
              final th = -1.24 + (2.48 * i / 26);
              return _cyl(rBand + 0.032, th, _bandY(th.abs()) + yOff);
            }(),
        ],
        controlRadii: List<double>.filled(27, 0.011),
        subdivs: 1,
        sides: 6,
        material: yOff > 0 ? CrownMaterial3d.roseGold : CrownMaterial3d.roseGoldRecessed,
        layerBias: 0.0056,
      );
    }

    // ── 2. Finely Subdivided Recessed Plum Enamel Liner & Rear Gallery ───
    {
      const double shieldMaxTh = 1.12;
      const int uSteps = 44;
      const int vSteps = 9;
      // Kept strictly recessed behind rBand - 0.008 so proud rose-gold scrolls never z-clip!
      const double rOuterFace = rBand - 0.015;
      const double rInnerFace = rBand - 0.031;

      final frontGrid = <List<int>>[];
      final backGrid = <List<int>>[];

      for (int i = 0; i <= uSteps; i++) {
        final th = -shieldMaxTh + (2.0 * shieldMaxTh * i / uSteps);
        final absT = th.abs();
        final yBot = _bandY(absT) + 0.014;
        final yTop = math.max(yBot + 0.005, _linerTopY(absT));
        final outN = _cylNormal(th);
        final edgeFade = _smoothstep(shieldMaxTh, 0.90, absT);

        final fCol = <int>[];
        final bCol = <int>[];
        for (int j = 0; j <= vSteps; j++) {
          final v = j / vSteps;
          final y = ui.lerpDouble(yBot, yTop, v)!;
          final archCurve = math.sin(v * math.pi) * 0.005 * edgeFade;
          final pFront = _cyl(rOuterFace + archCurve, th, y);
          final pBack = _cyl(rInnerFace + archCurve, th, y);
          final aoFront = ui.lerpDouble(0.72, 0.96, v)!;
          final aoBack = ui.lerpDouble(0.56, 0.85, v)!;
          fCol.add(b.addVertex(pFront, outN, CrownMaterial3d.plumEnamel, ao: aoFront));
          bCol.add(b.addVertex(pBack, -outN, CrownMaterial3d.plumEnamel, ao: aoBack));
        }
        frontGrid.add(fCol);
        backGrid.add(bCol);
      }

      for (int i = 0; i < uSteps; i++) {
        for (int j = 0; j < vSteps; j++) {
          final fA = frontGrid[i][j];
          final fB = frontGrid[i + 1][j];
          final fC = frontGrid[i + 1][j + 1];
          final fD = frontGrid[i][j + 1];
          b.addTriangle(fA, fB, fC, layerBias: 0.0002);
          b.addTriangle(fA, fC, fD, layerBias: 0.0002);

          final bA = backGrid[i][j];
          final bB = backGrid[i + 1][j];
          final bC = backGrid[i + 1][j + 1];
          final bD = backGrid[i][j + 1];
          b.addTriangle(bA, bC, bB, layerBias: 0.0002);
          b.addTriangle(bA, bD, bC, layerBias: 0.0002);
        }
      }

      // Rose-gold sculpted top edge bezel tucked cleanly along the plum liner silhouette
      addSymmetricScroll(
        specs: [
          for (int k = 0; k <= 12; k++)
            () {
              final absT = shieldMaxTh * (k / 12);
              return (-0.015, absT, _linerTopY(absT) - 0.004, 0.011);
            }(),
        ],
        subdivs: 1,
        sides: 5,
        material: CrownMaterial3d.roseGold,
        layerBias: 0.0038,
      );

      // Ornate Proud Concave Rear Rose-Gold Filigree Gallery (clear of rInnerFace at rBand - 0.048!)
      b.addSmoothTube(
        controlPoints: [
          _cyl(rBand - 0.049, 0.0, -0.31),
          _cyl(rBand - 0.048, 0.0, 0.02),
          _cyl(rBand - 0.046, 0.0, 0.48),
        ],
        controlRadii: const [0.017, 0.017, 0.013],
        subdivs: 2,
        sides: 6,
        material: CrownMaterial3d.roseGold,
        layerBias: 0.0048,
      );
      addSymmetricScroll(
        specs: const [
          (-0.049, 0.05, -0.25, 0.015),
          (-0.048, 0.28, -0.15, 0.016),
          (-0.048, 0.44, -0.02, 0.015),
          (-0.048, 0.32, 0.16, 0.014),
          (-0.047, 0.15, 0.30, 0.013),
        ],
        subdivs: 2,
        sides: 5,
        material: CrownMaterial3d.roseGold,
        layerBias: 0.0046,
      );
      addSymmetricScroll(
        specs: const [
          (-0.048, 0.42, -0.24, 0.015),
          (-0.047, 0.67, -0.06, 0.015),
          (-0.046, 0.88, 0.06, 0.014),
          (-0.046, 1.12, -0.12, 0.013),
        ],
        subdivs: 2,
        sides: 5,
        material: CrownMaterial3d.roseGold,
        layerBias: 0.0046,
      );
    }

    // ── 3. Center Axis: Magenta Ruby, Hero Marquise, Leaf Sprigs & Apex ──
    {
      const double rFront = rBand + 0.030;
      final frontNorm = _cylNormal(0.0, 0.04);

      // Front Band Hot-Magenta Ruby Stone (`0°, y = -0.305`)
      final rubyCenter = _cyl(rBand + 0.034, 0.0, -0.302);
      b.addFacetedGemstone(
        center: rubyCenter,
        normal: _cylNormal(0.0),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.056,
        radiusY: 0.060,
        height: 0.038,
        material: CrownMaterial3d.rubyPink,
        facets: 12,
        bezelMaterial: CrownMaterial3d.roseGold,
        layerBias: 0.0080,
      );
      b.addSmoothTube(
        controlPoints: [
          for (int i = 0; i <= 16; i++)
            () {
              final a = math.pi * 2.0 * i / 16;
              return _cyl(rBand + 0.034, math.cos(a) * 0.078, -0.302 + math.sin(a) * 0.072);
            }(),
        ],
        controlRadii: List<double>.filled(17, 0.014),
        subdivs: 1,
        sides: 6,
        material: CrownMaterial3d.roseGold,
        layerBias: 0.0074,
        capEnds: false,
      );

      // Bold Central Lyre / Gothic Lancet Cage rising smoothly around Hero Marquise to Upper Volutes
      addSymmetricScroll(
        specs: const [
          (0.028, 0.034, -0.240, 0.020),
          (0.031, 0.142, -0.015, 0.022),
          (0.027, 0.092, 0.165, 0.021),
          (0.024, 0.032, 0.265, 0.020),
          (0.023, 0.132, 0.395, 0.020),
          (0.022, 0.215, 0.365, 0.018),
          (0.021, 0.190, 0.275, 0.015),
          (0.020, 0.118, 0.302, 0.012),
        ],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.roseGold,
        layerBias: 0.0068,
      );

      // Twin Lower Side Leaf Tendrils flanking Hero Marquise lower waist
      for (final side in [-1.0, 1.0]) {
        b.addSmoothTube(
          controlPoints: [
            _cyl(rBand + 0.027, side * 0.060, -0.235),
            _cyl(rBand + 0.028, side * 0.132, -0.145),
            _cyl(rBand + 0.026, side * 0.195, -0.015),
          ],
          controlRadii: const [0.016, 0.016, 0.010],
          subdivs: 2,
          sides: 6,
          material: CrownMaterial3d.roseGold,
          layerBias: 0.0064,
        );
        final leafBase = _cyl(rBand + 0.028, side * 0.180, -0.030);
        final leafDir = Vec3(side * 0.44, 0.88, -0.14).normalized();
        final outN = _cylNormal(side * 0.180);
        b.addSculptedPetal(
          baseCenter: leafBase,
          forwardDir: leafDir,
          rightDir: leafDir.cross(outN).normalized(),
          outwardDir: outN,
          length: 0.098,
          maxWidth: 0.044,
          cupDepth: 0.008,
          thickness: 0.016,
          backBend: 0.05,
          lengthSteps: 4,
          widthSteps: 2,
          material: CrownMaterial3d.roseGold,
          aoBase: 0.72,
          aoTip: 1.0,
          layerBias: 0.0066,
        );
      }

      // Hero Vertical Marquise Faceted Turquoise-Cyan Stone (`0°, y = +0.025`)
      final heroPos = _cyl(rFront, 0.0, 0.025);
      b.addFacetedGemstone(
        center: heroPos + frontNorm * 0.008,
        normal: frontNorm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.098,
        radiusY: 0.172,
        height: 0.072,
        material: CrownMaterial3d.aquaBlue,
        facets: 12,
        bezelMaterial: CrownMaterial3d.roseGold,
        marquisePointed: true,
        layerBias: 0.0078,
      );
      b.addFacetedGemstone(
        center: heroPos - frontNorm * 0.068,
        normal: -frontNorm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.082,
        radiusY: 0.145,
        height: 0.032,
        material: CrownMaterial3d.aquaBlue,
        facets: 10,
        bezelMaterial: CrownMaterial3d.roseGoldRecessed,
        marquisePointed: true,
        layerBias: 0.0050,
        addSparkle: false,
      );

      // Apex Summit Turquoise Marquise Gemstone (`0°, y = +0.49`) & Bold Rose-Gold Gable Rim
      final apexPos = _cyl(rBand + 0.024, 0.0, 0.49);
      b.addFacetedGemstone(
        center: apexPos + frontNorm * 0.008,
        normal: frontNorm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.062,
        radiusY: 0.112,
        height: 0.048,
        material: CrownMaterial3d.aquaBlue,
        facets: 12,
        bezelMaterial: CrownMaterial3d.roseGold,
        marquisePointed: true,
        layerBias: 0.0080,
      );
      b.addFacetedGemstone(
        center: apexPos - frontNorm * 0.060,
        normal: -frontNorm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.052,
        radiusY: 0.095,
        height: 0.026,
        material: CrownMaterial3d.aquaBlue,
        facets: 10,
        bezelMaterial: CrownMaterial3d.roseGoldRecessed,
        marquisePointed: true,
        layerBias: 0.0050,
        addSparkle: false,
      );

      addSymmetricScroll(
        specs: const [
          (0.022, 0.105, 0.390, 0.017),
          (0.022, 0.080, 0.520, 0.018),
          (0.022, 0.010, 0.630, 0.013),
        ],
        subdivs: 2,
        sides: 6,
        material: CrownMaterial3d.roseGold,
        layerBias: 0.0072,
      );
      b.addSphere(
        center: _cyl(rBand + 0.022, 0.0, 0.635),
        radius: 0.014,
        stacks: 3,
        slices: 5,
        material: CrownMaterial3d.roseGold,
        layerBias: 0.0074,
      );
    }

    // ── 4. Plush Bold Baroque Filigree Scrolls & Temple Turquoise Orbs ──
    {
      // Upper-Shoulder Grand S-Scroll (`tier 2` flanking upper volutes, crest y = +0.325)
      addSymmetricScroll(
        specs: const [
          (0.024, 0.158, 0.155, 0.019),
          (0.025, 0.265, 0.300, 0.022),
          (0.024, 0.380, 0.320, 0.021),
          (0.023, 0.440, 0.220, 0.020),
          (0.022, 0.365, 0.125, 0.017),
          (0.021, 0.265, 0.165, 0.014),
          (0.020, 0.305, 0.230, 0.011),
        ],
        layerBias: 0.0064,
      );

      // Lower-Front Sweeping Snail Scroll rising cleanly above front band rail
      addSymmetricScroll(
        specs: const [
          (0.027, 0.072, -0.280, 0.020),
          (0.028, 0.255, -0.255, 0.022),
          (0.027, 0.460, -0.185, 0.021),
          (0.026, 0.435, -0.048, 0.019),
          (0.025, 0.285, -0.025, 0.017),
          (0.024, 0.205, -0.120, 0.015),
          (0.023, 0.285, -0.185, 0.013),
          (0.022, 0.325, -0.130, 0.010),
        ],
        layerBias: 0.0065,
      );

      // Sweeping Diagonal Structural Arch connecting center waist to Temple Horn Gem B
      addSymmetricScroll(
        specs: const [
          (0.026, 0.085, -0.215, 0.018),
          (0.026, 0.245, -0.010, 0.019),
          (0.025, 0.450, 0.078, 0.019),
          (0.024, 0.660, 0.068, 0.018),
          (0.024, 0.860, 0.115, 0.016),
        ],
        layerBias: 0.0066,
      );

      // Mid-Temple Pocket Curl cradling Temple Gem A (`±0.67`, `y = -0.055`)
      addSymmetricScroll(
        specs: const [
          (0.024, 0.460, 0.068, 0.017),
          (0.025, 0.650, 0.042, 0.018),
          (0.025, 0.780, -0.055, 0.017),
          (0.024, 0.680, -0.155, 0.015),
          (0.023, 0.560, -0.095, 0.013),
        ],
        layerBias: 0.0062,
      );

      // Lower-Outer Temple C-Scroll resting cleanly along collar (`±45°..±88°`)
      addSymmetricScroll(
        specs: const [
          (0.027, 0.455, -0.278, 0.018),
          (0.027, 0.675, -0.268, 0.019),
          (0.026, 0.865, -0.190, 0.017),
          (0.025, 0.805, -0.110, 0.015),
          (0.024, 0.720, -0.150, 0.012),
        ],
        layerBias: 0.0061,
      );

      // Outer Temple Wing Arch supporting Temple Gem C (`±1.18`, `y = -0.065`)
      addSymmetricScroll(
        specs: const [
          (0.024, 0.865, 0.095, 0.017),
          (0.025, 1.035, 0.012, 0.018),
          (0.025, 1.185, -0.060, 0.017),
          (0.026, 1.160, -0.195, 0.017),
          (0.026, 1.025, -0.270, 0.016),
          (0.025, 0.935, -0.210, 0.013),
        ],
        layerBias: 0.0062,
      );

      // Outer Border Transition Stem anchoring Temple Wing cleanly to Band
      addSymmetricScroll(
        specs: const [
          (0.025, 1.180, -0.080, 0.017),
          (0.026, 1.245, -0.210, 0.017),
          (0.026, 1.275, -0.312, 0.017),
        ],
        subdivs: 2,
        layerBias: 0.0064,
      );

      // 6 Glowing Turquoise-Cyan Cabochon Orbs (`3` symmetric pairs across wings!)
      const templeGems = [
        (0.665, -0.055, 0.046, 0.048, 0.038, 0.0076), // Temple Gem A: inner scroll pocket bead
        (0.880, 0.105, 0.058, 0.058, 0.046, 0.0080),  // Temple Gem B: hero horn finial orb
        (1.190, -0.055, 0.046, 0.048, 0.038, 0.0078), // Temple Gem C: outer corner orb
      ];
      for (final side in [-1.0, 1.0]) {
        for (final g in templeGems) {
          final th = side * g.$1;
          final nrm = _cylNormal(th, 0.04);
          final pos = _cyl(rBand + 0.030, th, g.$2);
          b.addCabochonGemstone(
            center: pos,
            normal: nrm,
            upAxis: const Vec3(0, 1, 0),
            radiusX: g.$3,
            radiusY: g.$4,
            height: g.$5,
            material: CrownMaterial3d.aquaBlue,
            stacks: 5,
            slices: 14,
            bezelMaterial: CrownMaterial3d.roseGold,
            layerBias: g.$6,
          );
          // Finished convex rose-gold bezel collet cup visible cleanly from 135° / 180°
          b.addCabochonGemstone(
            center: pos - nrm * 0.064,
            normal: -nrm,
            upAxis: const Vec3(0, 1, 0),
            radiusX: g.$3 * 1.02,
            radiusY: g.$4 * 1.02,
            height: g.$5 * 0.55,
            material: CrownMaterial3d.roseGoldRecessed,
            stacks: 3,
            slices: 10,
            withBezel: false,
            layerBias: 0.0048,
            addSparkle: false,
          );
        }
      }
    }

    return b.build();
  }
}

/// Real-time hardware-accelerated 3D painter for the **Enchantress Crown** with
/// interactive yaw/pitch, zoom, warm 18K rose-gold filigree, plum enamel,
/// marquise turquoise gems, ruby front accent, temple turquoise orbs, & MESH toggle.
class Enchantress3dCrownPainter extends CustomPainter {
  final double yaw;
  final double pitch;
  final Color glowColor;
  final bool enableShadow;
  final double zoom;
  final bool wireframeOverlay;

  const Enchantress3dCrownPainter({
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
      mesh: Enchantress3dModel.mesh,
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }

  @override
  bool shouldRepaint(covariant Enchantress3dCrownPainter old) =>
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.glowColor != glowColor ||
      old.enableShadow != enableShadow ||
      old.zoom != zoom ||
      old.wireframeOverlay != wireframeOverlay;
}
