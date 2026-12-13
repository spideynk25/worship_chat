import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';

/// Builds and caches the true 3D multi-part jewelry CAD mesh of the
/// **Second Born Princess Crown** (`second_born_princess.png`):
/// - Closed 360° gleaming bright silver-platinum (`silverPlatinum`) & pale
///   champagne (`champagneGold`) graduated circlet studded with icy-crystal
///   octagon gems (`crystalBriolette`), silver pearls, and an interior
///   center-rear diamond medallion (`180°` inner wall)
/// - Elongated Pointed-Hexagon Radiant-Cut Hero Diamond (`0°, y = -0.02`) in a
///   sculpted champagne Gothic bezel & arched collar chevron
/// - Graduated front tiara silhouette crowning in an asymmetric 8-pointed
///   Apex White-Crystal Compass Star (`0°, y = +0.34`), flanking Shoulder Stars
///   (`±37°`), translucent crystal spearhead finials (`±51°`), and sculpted
///   flared gothic silver wing horns (`±73°, y = +0.27`)
/// - Graceful low-profile scalloped rear coronet scroll gallery (`±92°..180°`)
///   so rear geometry wraps seamlessly without protruding behind the front peak.
class SecondBornPrincess3dModel {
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

  static double _bandBotY(double absT) {
    final frontDip = _smoothstep(0.45, 0.0, absT) * 0.024;
    return -0.355 - frontDip;
  }

  static double _bandTopY(double absT) {
    final centerRise = _smoothstep(0.32, 0.0, absT) * 0.052;
    return -0.195 + centerRise;
  }

  /// Double-sided 6-sided Pointed-Hexagon Shield Radiant-Cut Crystal Stone.
  static void _addPointedHexGem({
    required MeshBuilder3d b,
    required Vec3 center,
    required Vec3 normal,
    required double radiusX,
    required double heightBody,
    required double tipHeight,
    required double depthHalf,
    required CrownMaterial3d material,
    required CrownMaterial3d bezelMaterial,
    double layerBias = 0.0068,
    bool addSparkle = true,
  }) {
    final n = normal.normalized();
    const up = Vec3(0, 1, 0);
    final right = up.cross(n).normalized();
    final halfB = heightBody * 0.5;
    final topTip = halfB + tipHeight;

    final hexOffsets = <Offset>[
      Offset(0, topTip),
      Offset(radiusX, halfB),
      Offset(radiusX, -halfB),
      Offset(0, -topTip),
      Offset(-radiusX, -halfB),
      Offset(-radiusX, halfB),
    ];

    final girdle = [
      for (final o in hexOffsets) center + right * o.dx + up * o.dy,
    ];
    final fTable = [
      for (final o in hexOffsets)
        center + n * depthHalf + right * (o.dx * 0.50) + up * (o.dy * 0.54),
    ];
    final bTable = [
      for (final o in hexOffsets)
        center - n * depthHalf + right * (o.dx * 0.50) + up * (o.dy * 0.54),
    ];
    final bezelF = [
      for (final o in hexOffsets)
        center + n * (depthHalf * 0.42) + right * (o.dx * 1.24) + up * (o.dy * 1.18),
    ];
    final bezelB = [
      for (final o in hexOffsets)
        center - n * (depthHalf * 0.42) + right * (o.dx * 1.24) + up * (o.dy * 1.18),
    ];

    final fApex = center + n * (depthHalf * 1.10);
    final bApex = center - n * (depthHalf * 1.10);

    for (int i = 0; i < 6; i++) {
      final nx = (i + 1) % 6;
      b.addOutwardFlatTriangle(fApex, fTable[i], fTable[nx], center, material,
          ao: 1.0, layerBias: layerBias);
      b.addOutwardFlatTriangle(fTable[i], girdle[i], girdle[nx], center, material,
          ao: 0.90, layerBias: layerBias);
      b.addOutwardFlatTriangle(fTable[i], girdle[nx], fTable[nx], center, material,
          ao: 0.94, layerBias: layerBias);

      b.addOutwardFlatTriangle(bApex, bTable[nx], bTable[i], center, material,
          ao: 0.96, layerBias: layerBias);
      b.addOutwardFlatTriangle(bTable[i], girdle[nx], girdle[i], center, material,
          ao: 0.86, layerBias: layerBias);
      b.addOutwardFlatTriangle(bTable[i], bTable[nx], girdle[nx], center, material,
          ao: 0.90, layerBias: layerBias);

      b.addOutwardFlatTriangle(girdle[i], bezelF[i], bezelF[nx], center, bezelMaterial,
          ao: 0.98, layerBias: layerBias * 0.6);
      b.addOutwardFlatTriangle(girdle[i], bezelF[nx], girdle[nx], center, bezelMaterial,
          ao: 0.98, layerBias: layerBias * 0.6);
      b.addOutwardFlatTriangle(bezelF[i], bezelB[i], bezelB[nx], center, bezelMaterial,
          ao: 0.90, layerBias: layerBias * 0.55);
      b.addOutwardFlatTriangle(bezelF[i], bezelB[nx], bezelF[nx], center, bezelMaterial,
          ao: 0.90, layerBias: layerBias * 0.55);
      b.addOutwardFlatTriangle(bezelB[i], girdle[i], girdle[nx], center, bezelMaterial,
          ao: 0.92, layerBias: layerBias * 0.6);
      b.addOutwardFlatTriangle(bezelB[i], girdle[nx], bezelB[nx], center, bezelMaterial,
          ao: 0.92, layerBias: layerBias * 0.6);
    }

    if (addSparkle) {
      b.addSparklePoint(fApex + n * 0.014, const Color(0xFFFFFFFF));
    }
  }

  /// Sharp 4-sided faceted crystal spearhead finial.
  static void _addCrystalSpearFinial({
    required MeshBuilder3d b,
    required Vec3 baseCenter,
    required Vec3 axisUp,
    required Vec3 normalOut,
    required double radius,
    required double heightUp,
    required double heightDown,
    required CrownMaterial3d material,
    double layerBias = 0.0065,
  }) {
    final up = axisUp.normalized();
    final n = normalOut.normalized();
    final right = up.cross(n).normalized();

    final tipTop = baseCenter + up * heightUp;
    final tipBot = baseCenter - up * heightDown;
    final ring = [
      baseCenter + right * radius,
      baseCenter + n * (radius * 0.85),
      baseCenter - right * radius,
      baseCenter - n * (radius * 0.85),
    ];

    for (int i = 0; i < 4; i++) {
      final nx = (i + 1) % 4;
      b.addOutwardFlatTriangle(tipTop, ring[i], ring[nx], baseCenter, material,
          ao: 1.0, layerBias: layerBias);
      b.addOutwardFlatTriangle(tipBot, ring[nx], ring[i], baseCenter, material,
          ao: 0.86, layerBias: layerBias);
    }
  }

  static CrownMesh3dData _build() {
    final b = MeshBuilder3d();

    const double rIn = 0.77;
    const double rOut = 0.87;
    const int ringSegs = 64;

    void addSymmetricTube({
      required List<(double rOff, double absTh, double y, double rad)> specs,
      int subdivs = 3,
      int sides = 6,
      CrownMaterial3d material = CrownMaterial3d.silverPlatinum,
      double layerBias = 0.005,
    }) {
      for (final side in [-1.0, 1.0]) {
        b.addSmoothTube(
          controlPoints: [
            for (final s in specs) _cyl(rOut + s.$1, side * s.$2, s.$3),
          ],
          controlRadii: [for (final s in specs) s.$4],
          subdivs: subdivs,
          sides: sides,
          material: material,
          layerBias: layerBias,
        );
      }
    }

    // ── 1. Hollow Closed 360° Luminous Silver-Platinum & Champagne Circlet ─
    final bandRings = <List<int>>[];
    const int profPts = 12;
    for (int i = 0; i <= ringSegs; i++) {
      final theta = -math.pi + (math.pi * 2.0 * i / ringSegs);
      final absT = theta.abs();
      final botY = _bandBotY(absT);
      final topY = _bandTopY(absT);
      final midLow = ui.lerpDouble(botY, topY, 0.16)!;
      final midHi = ui.lerpDouble(botY, topY, 0.84)!;
      final rChannel = rOut - 0.010;
      final rLip = rOut + 0.007;
      final rRim = rOut + 0.002;

      final profile = <(double, double, double, double, CrownMaterial3d, double)>[
        (rIn + 0.016, topY + 0.005, 0.25, 0.96, CrownMaterial3d.silverPlatinum, 0.95),
        (rRim, topY + 0.012, 0.55, 0.84, CrownMaterial3d.silverPlatinum, 1.00),
        (rLip, topY - 0.018, 0.98, 0.18, CrownMaterial3d.champagneGold, 0.98),
        (rLip - 0.010, midHi, 0.96, -0.25, CrownMaterial3d.silverPlatinum, 0.80),
        (rChannel, midHi - 0.012, 0.99, 0.02, CrownMaterial3d.silverPlatinum, 0.72),
        (rChannel, midLow + 0.012, 0.99, -0.02, CrownMaterial3d.silverPlatinum, 0.70),
        (rLip - 0.010, midLow, 0.96, 0.25, CrownMaterial3d.silverPlatinum, 0.80),
        (rLip, botY + 0.018, 0.98, -0.18, CrownMaterial3d.silverPlatinum, 0.95),
        (rRim, botY - 0.010, 0.55, -0.84, CrownMaterial3d.silverPlatinum, 0.86),
        (rIn + 0.016, botY - 0.005, 0.25, -0.96, CrownMaterial3d.champagneRecessed, 0.65),
        (rIn, botY + 0.024, -0.99, -0.05, CrownMaterial3d.silverPlatinum, 0.58),
        (rIn, topY - 0.024, -0.99, 0.05, CrownMaterial3d.silverPlatinum, 0.68),
      ];

      final radOut = _cylNormal(theta);
      final ring = <int>[];
      for (int p = 0; p < profPts; p++) {
        final spec = profile[p];
        final pt = _cyl(spec.$1, theta, spec.$2);
        final nrm = Vec3(radOut.x * spec.$3, spec.$4, radOut.z * spec.$3).normalized();
        ring.add(b.addVertex(pt, nrm, spec.$5, ao: spec.$6));
      }
      bandRings.add(ring);
    }
    b.stitchRings(bandRings, closeRing: true, flipWinding: false);

    // Interior Center-Rear Champagne-Bezel Diamond Medallion (`180°` inner wall) & inner tracery
    {
      final rearMedPos = _cyl(rIn - 0.006, math.pi, -0.285);
      final rearInnerNorm = -_cylNormal(math.pi);
      b.addFacetedGemstone(
        center: rearMedPos,
        normal: rearInnerNorm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.054,
        radiusY: 0.054,
        height: 0.024,
        material: CrownMaterial3d.crystalBriolette,
        facets: 8,
        bezelMaterial: CrownMaterial3d.champagneGold,
        layerBias: 0.0055,
      );
      b.addSmoothTube(
        controlPoints: [
          for (int i = 0; i <= 16; i++)
            () {
              final a = math.pi * 2.0 * i / 16;
              return _cyl(rIn - 0.008, math.pi + math.cos(a) * 0.14, -0.285 + math.sin(a) * 0.068);
            }(),
        ],
        controlRadii: List<double>.filled(17, 0.011),
        subdivs: 1,
        sides: 5,
        material: CrownMaterial3d.champagneGold,
        layerBias: 0.0050,
        capEnds: false,
      );
    }

    // Band Channel Jewels: Temple Ice-Diamond Octagons (`±73°, ±142°, 180°`) & Silver Pearl Beads
    for (final th in [-1.27, 1.27, -2.48, 2.48, math.pi]) {
      b.addOctagonStepGem(
        center: _cyl(rOut + 0.010, th, -0.275),
        normal: _cylNormal(th),
        upAxis: const Vec3(0, 1, 0),
        halfW: 0.064,
        halfH: 0.052,
        height: 0.036,
        material: CrownMaterial3d.crystalBriolette,
        layerBias: 0.0058,
      );
    }
    for (final pearlTh in [-0.66, 0.66, -1.88, 1.88]) {
      b.addSphere(
        center: _cyl(rOut + 0.014, pearlTh, -0.275),
        radius: 0.028,
        stacks: 4,
        slices: 6,
        material: CrownMaterial3d.silverPlatinum,
        aoBase: 0.72,
        aoTop: 1.0,
        layerBias: 0.0054,
      );
    }

    // ── 2. Hero Center Pointed-Hex Diamond, Tight Volutes & Apex Star ─────
    {
      const double rFront = rOut + 0.012;
      final frontNrm = _cylNormal(0.0, 0.03);

      // Elongated Pointed-Hexagon Radiant-Cut Hero Crystal (`0°, y = -0.02`)
      final hexPos = _cyl(rFront, 0.0, -0.02);
      _addPointedHexGem(
        b: b,
        center: hexPos,
        normal: frontNrm,
        radiusX: 0.105,
        heightBody: 0.145,
        tipHeight: 0.072,
        depthHalf: 0.048,
        material: CrownMaterial3d.crystalBriolette,
        bezelMaterial: CrownMaterial3d.champagneGold,
        layerBias: 0.0072,
      );

      // Bold Sculpted Front Chevron Collar Bridging Band to Hero Hexagon Waist & Temples
      addSymmetricTube(
        specs: const [
          (0.020, 0.035, -0.238, 0.017),
          (0.018, 0.240, -0.172, 0.017),
          (0.016, 0.560, -0.195, 0.016),
          (0.015, 0.980, -0.215, 0.015),
          (0.014, 1.240, -0.185, 0.016),
        ],
        material: CrownMaterial3d.silverPlatinum,
        layerBias: 0.0056,
      );

      // Champagne Arch hugging closely alongside Hero Hexagon Bezel (`±0.11..±0.16`)
      addSymmetricTube(
        specs: const [
          (0.016, 0.035, -0.180, 0.014),
          (0.015, 0.138, -0.045, 0.015),
          (0.014, 0.120, 0.105, 0.014),
          (0.012, 0.025, 0.195, 0.013),
        ],
        material: CrownMaterial3d.champagneGold,
        layerBias: 0.0058,
      );

      // Tight Decorative Champagne C-Curls beside Hero Lower Shoulder (`±0.18..0.38`)
      addSymmetricTube(
        specs: const [
          (0.014, 0.135, -0.140, 0.012),
          (0.014, 0.235, -0.020, 0.013),
          (0.013, 0.220, 0.110, 0.012),
          (0.012, 0.160, 0.075, 0.009),
        ],
        material: CrownMaterial3d.champagneGold,
        layerBias: 0.0054,
      );

      // Lower Front Band Champagne Snail Scrolls beneath chevron (`±10°..±54°`)
      addSymmetricTube(
        specs: const [
          (0.012, 0.160, -0.210, 0.012),
          (0.013, 0.340, -0.215, 0.013),
          (0.012, 0.440, -0.265, 0.012),
          (0.011, 0.370, -0.295, 0.010),
          (0.010, 0.310, -0.255, 0.008),
        ],
        material: CrownMaterial3d.champagneGold,
        layerBias: 0.0050,
      );

      // Twin High Center Gable Arches rising cleanly to Cradle the Apex Compass Star (`y = +0.34`)
      addSymmetricTube(
        specs: const [
          (0.015, 0.040, 0.340, 0.015),
          (0.014, 0.180, 0.320, 0.016),
          (0.014, 0.320, 0.235, 0.015),
          (0.014, 0.440, 0.095, 0.015),
          (0.015, 0.560, -0.175, 0.015),
        ],
        material: CrownMaterial3d.silverPlatinum,
        layerBias: 0.0060,
      );

      // Lush Inner-Upper Champagne Volute Curls inside Gable Window
      addSymmetricTube(
        specs: const [
          (0.012, 0.120, 0.145, 0.012),
          (0.012, 0.235, 0.245, 0.013),
          (0.012, 0.265, 0.130, 0.012),
          (0.011, 0.195, 0.105, 0.010),
        ],
        material: CrownMaterial3d.champagneGold,
        layerBias: 0.0056,
      );
      addSymmetricTube(
        specs: const [
          (0.012, 0.285, 0.025, 0.012),
          (0.012, 0.390, 0.155, 0.013),
          (0.012, 0.335, 0.235, 0.011),
          (0.011, 0.285, 0.190, 0.009),
        ],
        material: CrownMaterial3d.champagneGold,
        layerBias: 0.0055,
      );

      // Apex Summit 8-Pointed Asymmetric White-Crystal Celestial Compass Star (`0°, y = +0.34`)
      final starCenter = _cyl(rOut + 0.022, 0.0, 0.34);
      b.addStarburst3d(
        center: starCenter,
        normal: _cylNormal(0.0, 0.04),
        upAxis: const Vec3(0, 1, 0),
        rayCount: 8,
        outerRadius: 0.220,
        topOuterRadius: 0.265,
        bottomOuterRadius: 0.205,
        sideOuterRadius: 0.220,
        altOuterRadius: 0.145,
        innerRadius: 0.068,
        depthHalf: 0.052,
        primaryMaterial: CrownMaterial3d.diamondWhite,
        altRayMaterial: CrownMaterial3d.crystalBriolette,
        bossRadius: 0.0,
        layerBias: 0.0076,
        addCenterSparkle: true,
      );
      b.addSweptTube(
        points: [
          starCenter - frontNrm * 0.032 + const Vec3(0, 0.13, 0),
          starCenter - frontNrm * 0.032 - const Vec3(0, 0.12, 0),
        ],
        radii: const [0.013, 0.013],
        sides: 5,
        material: CrownMaterial3d.champagneGold,
        layerBias: 0.0054,
      );
    }

    // ── 3. Shoulder Stars, Crystal Spear Finials & Flared Wing Horns ─────
    {
      // Lower Sweeping Temple Bay Ribbon converging into the exact tip of the Wing Horn Blade (`±73°, y = +0.28`)
      addSymmetricTube(
        specs: const [
          (0.013, 0.560, -0.175, 0.014),
          (0.013, 0.720, 0.165, 0.015),
          (0.013, 0.900, 0.025, 0.014),
          (0.014, 1.070, 0.085, 0.014),
          (0.015, 1.240, 0.235, 0.014),
          (0.015, 1.285, 0.280, 0.008),
        ],
        material: CrownMaterial3d.silverPlatinum,
        layerBias: 0.0058,
      );

      // Single Welded Sculpted Silver Gothic Wing Horn Spear Blades converging strictly onto `(±1.285, +0.280)`
      for (final side in [-1.0, 1.0]) {
        final hornBase = _cyl(rOut + 0.015, side * 1.250, 0.050);
        final hornTip = _cyl(rOut + 0.015, side * 1.285, 0.280);
        final delta = hornTip - hornBase;
        final len = delta.length;
        final hornDir = delta.normalized();
        final radOut = _cylNormal(side * 1.265);
        final rightD = hornDir.cross(radOut).normalized();
        b.addSculptedPetal(
          baseCenter: hornBase,
          forwardDir: hornDir,
          rightDir: rightD,
          outwardDir: radOut,
          length: len,
          maxWidth: 0.086,
          cupDepth: 0.012,
          thickness: 0.018,
          backBend: 0.02,
          lengthSteps: 4,
          widthSteps: 2,
          material: CrownMaterial3d.silverPlatinum,
          innerMaterial: CrownMaterial3d.silverPlatinum,
          aoBase: 0.76,
          aoTip: 1.0,
          layerBias: 0.0060,
        );
        // Sturdy beveled side rib down into Temple Diamond Stone
        b.addSweptTube(
          points: [
            _cyl(rOut + 0.016, side * 1.265, 0.14),
            _cyl(rOut + 0.016, side * 1.275, -0.20),
          ],
          radii: const [0.015, 0.017],
          sides: 6,
          material: CrownMaterial3d.silverPlatinum,
          layerBias: 0.0058,
        );
      }

      // Champagne Temple Inner Filigree Scrolls (`±48°..±71°`)
      addSymmetricTube(
        specs: const [
          (0.012, 0.620, -0.160, 0.012),
          (0.012, 0.760, -0.025, 0.013),
          (0.012, 0.890, 0.045, 0.013),
          (0.012, 1.020, -0.065, 0.012),
          (0.011, 0.950, -0.145, 0.010),
        ],
        material: CrownMaterial3d.champagneGold,
        layerBias: 0.0054,
      );
      addSymmetricTube(
        specs: const [
          (0.014, 1.040, -0.170, 0.012),
          (0.014, 1.150, -0.060, 0.013),
          (0.014, 1.190, 0.125, 0.012),
          (0.013, 1.095, 0.115, 0.010),
        ],
        material: CrownMaterial3d.champagneGold,
        layerBias: 0.0054,
      );

      // Medium Shoulder 8-Pointed Silver Crystal Stars (`±37°` / `±0.65`, `y = +0.205`)
      // + Sharp Crystal Spearhead Diamond Finials inside Wing Bays (`±51°` / `±0.89`, `y = +0.055`)
      for (final side in [-1.0, 1.0]) {
        final sTh = side * 0.650;
        b.addStarburst3d(
          center: _cyl(rOut + 0.022, sTh, 0.205),
          normal: _cylNormal(side * 0.50, 0.04),
          upAxis: const Vec3(0, 1, 0),
          rayCount: 8,
          outerRadius: 0.110,
          topOuterRadius: 0.128,
          bottomOuterRadius: 0.114,
          sideOuterRadius: 0.114,
          altOuterRadius: 0.072,
          innerRadius: 0.038,
          depthHalf: 0.032,
          primaryMaterial: CrownMaterial3d.diamondWhite,
          altRayMaterial: CrownMaterial3d.crystalBriolette,
          bossRadius: 0.0,
          layerBias: 0.0072,
          addCenterSparkle: true,
        );

        final spearTh = side * 0.890;
        _addCrystalSpearFinial(
          b: b,
          baseCenter: _cyl(rOut + 0.015, spearTh, 0.055),
          axisUp: const Vec3(0, 1, 0),
          normalOut: _cylNormal(spearTh),
          radius: 0.038,
          heightUp: 0.092,
          heightDown: 0.032,
          material: CrownMaterial3d.crystalBriolette,
          layerBias: 0.0068,
        );
      }
    }

    // ── 4. Low-Profile Graduated 360° Rear Coronet Scroll Gallery (`±90°..180°`)
    // Kept strictly below `y <= -0.04` so rear arches frame the 180° view cleanly
    // without protruding above or behind the taller front diadem silhouette!
    {
      addSymmetricTube(
        specs: const [
          (0.015, 1.275, -0.020, 0.015),
          (0.014, 1.540, -0.090, 0.014),
          (0.014, 1.880, -0.140, 0.014),
          (0.013, 2.220, -0.075, 0.014),
          (0.013, 2.520, -0.125, 0.013),
          (0.013, 2.860, -0.055, 0.014),
          (0.014, 3.140, -0.035, 0.014),
        ],
        subdivs: 2,
        sides: 6,
        material: CrownMaterial3d.silverPlatinum,
        layerBias: 0.0054,
      );

      for (final pTh in [-1.88, 1.88, -2.52, 2.52, math.pi]) {
        b.addSweptTube(
          points: [
            _cyl(rOut + 0.012, pTh, -0.20),
            _cyl(rOut + 0.013, pTh, pTh == math.pi ? -0.04 : -0.13),
          ],
          radii: const [0.013, 0.011],
          sides: 5,
          material: CrownMaterial3d.silverPlatinum,
          layerBias: 0.0052,
        );
      }

      // Rear low champagne filigree curls along back gallery
      for (final sTh in [-1.58, 1.58, -2.18, 2.18, -2.84, 2.84]) {
        final dir = sTh.sign;
        b.addSmoothTube(
          controlPoints: [
            _cyl(rOut + 0.011, sTh - dir * 0.16, -0.19),
            _cyl(rOut + 0.011, sTh, -0.11),
            _cyl(rOut + 0.011, sTh + dir * 0.15, -0.16),
          ],
          controlRadii: const [0.010, 0.012, 0.010],
          subdivs: 2,
          sides: 5,
          material: CrownMaterial3d.champagneGold,
          layerBias: 0.0050,
        );
      }

      // Low Rear Summit Crystal Star Finial (`180°, y = -0.035`) + Side-Rear Pearls
      b.addStarburst3d(
        center: _cyl(rOut + 0.016, math.pi, -0.035),
        normal: _cylNormal(math.pi, 0.04),
        upAxis: const Vec3(0, 1, 0),
        rayCount: 8,
        outerRadius: 0.088,
        topOuterRadius: 0.105,
        bottomOuterRadius: 0.090,
        sideOuterRadius: 0.085,
        altOuterRadius: 0.056,
        innerRadius: 0.028,
        depthHalf: 0.026,
        primaryMaterial: CrownMaterial3d.diamondWhite,
        altRayMaterial: CrownMaterial3d.crystalBriolette,
        bossRadius: 0.0,
        layerBias: 0.0068,
        addCenterSparkle: true,
      );
      for (final side in [-1.0, 1.0]) {
        b.addSphere(
          center: _cyl(rOut + 0.014, side * 2.22, -0.068),
          radius: 0.026,
          stacks: 4,
          slices: 6,
          material: CrownMaterial3d.crystalBriolette,
          layerBias: 0.0062,
        );
      }
    }

    return b.build();
  }
}

/// Real-time hardware-accelerated 3D painter for the **Second Born Princess Crown**
/// featuring two-tone platinum & champagne filigree, shield-cut hexagon diamond,
/// asymmetric celestial compass stars, spire crystal finials, and graduated 360° gallery.
class SecondBornPrincess3dCrownPainter extends CustomPainter {
  final double yaw;
  final double pitch;
  final Color glowColor;
  final bool enableShadow;
  final double zoom;
  final bool wireframeOverlay;

  const SecondBornPrincess3dCrownPainter({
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
      mesh: SecondBornPrincess3dModel.mesh,
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }

  @override
  bool shouldRepaint(covariant SecondBornPrincess3dCrownPainter old) =>
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.glowColor != glowColor ||
      old.enableShadow != enableShadow ||
      old.zoom != zoom ||
      old.wireframeOverlay != wireframeOverlay;
}
