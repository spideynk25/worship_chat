import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';

/// Builds and caches the true 3D multi-part jewelry CAD mesh of the
/// **Sovereign Imperial Queen's Tiara-Crown** (`queen.png`):
/// - Luminous 360° flared & scalloped 24K sovereign gold diadem circlet bordered
///   by dual white-diamond & pearl pavé rails and warm champagne-gold trim
/// - Front Hero Center (`0°`): Sovereign 10-Petal Lotus-Rose Crimson Ruby
///   Medallion in an 18-diamond pavé halo, crowned above by a soaring 5-petal
///   golden celestial lotus blossom cradling a Pear-Cut Imperial Ruby &
///   White-Diamond flame spire (zero crosses, hearts, or dome cages)
/// - Full 360° openwork royal tiara silhouette with glowing 24K gold &
///   champagne filigree lotus spires (`±50°, ±93°, ±137°, 180°`), arched diamond
///   bays, and a rear Imperial Ruby Rosette Clasp so 35°, 90°, and 180° shine
/// - Draped 360° Akoya pearl & gold chandelier festoons suspending faceted crimson
///   ruby crystal briolette teardrops around the lower circlet brim.
class Queen3dModel {
  static CrownMesh3dData? _cached;

  static CrownMesh3dData get mesh => _cached ??= _build();

  static Vec3 _cyl(double r, double theta, double y) =>
      Vec3(r * math.sin(theta), y, r * math.cos(theta));

  static Vec3 _cylNormal(double theta, [double yTilt = 0.0]) =>
      Vec3(math.sin(theta), yTilt, math.cos(theta)).normalized();

  static double _smoothstep(double e0, double e1, x) {
    final t = ((x - e0) / (e1 - e0)).clamp(0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
  }

  static double _bandBottomY(double absTheta) {
    final frontDip = _smoothstep(0.95, 0.0, absTheta);
    final templeLift = math.sin(_smoothstep(1.30, 0.45, absTheta) * math.pi);
    return -0.35 - 0.042 * frontDip + 0.014 * templeLift;
  }

  static double _bandTopY(double absTheta) {
    final shoulderArch =
        math.sin(_smoothstep(1.20, 0.16, absTheta) * math.pi) * 0.11;
    final frontPeak = _smoothstep(0.32, 0.0, absTheta) * 0.055;
    final rearCrest = _smoothstep(2.30, math.pi, absTheta) * 0.030;
    return -0.07 + shoulderArch + frontPeak + rearCrest;
  }

  static CrownMesh3dData _build() {
    final b = MeshBuilder3d();

    const int ringSegs = 72;

    // ── 1. Flared & Scalloped 360° 24K Sovereign Gold Diadem Circlet ───────
    final bandRings = <List<int>>[];
    const int profPts = 12;
    for (int i = 0; i <= ringSegs; i++) {
      final theta = -math.pi + (math.pi * 2.0 * i / ringSegs);
      final absT = theta.abs();
      final botY = _bandBottomY(absT);
      final topY = _bandTopY(absT);
      final midLow = ui.lerpDouble(botY, topY, 0.16)!;
      final midHi = ui.lerpDouble(botY, topY, 0.84)!;

      const double rBotOut = 0.84;
      const double rTopOut = 0.90;
      const double rBotIn = 0.75;
      const double rTopIn = 0.80;
      final rMidOut = ui.lerpDouble(rBotOut, rTopOut, 0.50)!;

      final profile = <(double, double, double, double, CrownMaterial3d, double)>[
        (rTopIn + 0.014, topY + 0.008, 0.28, 0.96, CrownMaterial3d.goldPolished, 0.98),
        (rTopOut - 0.002, topY + 0.016, 0.56, 0.83, CrownMaterial3d.goldPolished, 1.00),
        (rTopOut + 0.006, topY - 0.018, 0.98, 0.20, CrownMaterial3d.goldPolished, 0.96),
        (rMidOut + 0.004, midHi, 0.97, -0.20, CrownMaterial3d.goldPolished, 0.94),
        (rMidOut - 0.012, midHi - 0.014, 0.99, 0.02, CrownMaterial3d.goldPolished, 0.90),
        (rMidOut - 0.014, midLow + 0.014, 0.99, -0.02, CrownMaterial3d.goldPolished, 0.88),
        (rBotOut + 0.002, midLow, 0.97, 0.22, CrownMaterial3d.goldPolished, 0.92),
        (rBotOut + 0.006, botY + 0.018, 0.98, -0.18, CrownMaterial3d.goldPolished, 0.95),
        (rBotOut - 0.002, botY - 0.012, 0.55, -0.84, CrownMaterial3d.goldPolished, 0.86),
        (rBotIn + 0.014, botY - 0.006, 0.25, -0.96, CrownMaterial3d.goldRecessed, 0.74),
        (rBotIn, botY + 0.024, -0.99, -0.06, CrownMaterial3d.goldPolished, 0.78),
        (rTopIn, topY - 0.024, -0.99, 0.06, CrownMaterial3d.goldPolished, 0.84),
      ];

      final radOut = _cylNormal(theta);
      final ring = <int>[];
      for (int p = 0; p < profPts; p++) {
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

    // Dual Dense 360° Upper & Lower White-Diamond Pavé Circlet Borders
    const int paveCount = 72;
    for (int i = 0; i < paveCount; i++) {
      final th = -math.pi + (math.pi * 2.0 * i / paveCount);
      final absT = th.abs();
      final yBot = _bandBottomY(absT) + 0.014;
      final yTop = _bandTopY(absT) - 0.012;
      b.addSphere(
        center: _cyl(0.848, th, yBot),
        radius: 0.012,
        stacks: 4,
        slices: 5,
        material: CrownMaterial3d.diamondWhite,
        aoBase: 0.84,
        aoTop: 1.0,
        layerBias: 0.0046,
      );
      b.addSphere(
        center: _cyl(0.904, th, yTop),
        radius: 0.012,
        stacks: 4,
        slices: 5,
        material: CrownMaterial3d.diamondWhite,
        aoBase: 0.84,
        aoTop: 1.0,
        layerBias: 0.0046,
      );
    }

    // Shared 10-Petal Sovereign Lotus-Rose Ruby Medallion helper (Front Showcase & Rear Clasp)
    void addRubyLotusRosette({
      required double theta,
      required double y,
      required double radiusFromAxis,
      required double scale,
      bool addInteriorCollet = false,
    }) {
      final center = _cyl(radiusFromAxis, theta, y);
      final normal = _cylNormal(theta, 0.05);
      final tangentRight = const Vec3(0, 1, 0).cross(normal).normalized();
      final tangentUp = normal.cross(tangentRight).normalized();

      // 10-petal glowing gold lotus-rose wreath shifted 18 deg off cardinals (zero cross)
      const int petals = 10;
      for (int p = 0; p < petals; p++) {
        final a = (math.pi / petals) + math.pi * 2.0 * p / petals;
        final radialDir = (tangentRight * math.sin(a) + tangentUp * math.cos(a))
            .normalized();
        final perpDir = normal.cross(radialDir).normalized();
        final isMajor = p.isEven;
        final petalBase = center + radialDir * (0.095 * scale) - normal * (0.008 * scale);
        b.addSculptedPetal(
          baseCenter: petalBase,
          forwardDir: (radialDir + normal * 0.14).normalized(),
          rightDir: perpDir,
          outwardDir: normal,
          length: (isMajor ? 0.095 : 0.080) * scale,
          maxWidth: (isMajor ? 0.068 : 0.058) * scale,
          cupDepth: 0.010 * scale,
          thickness: 0.016 * scale,
          backBend: 0.008 * scale,
          lengthSteps: 4,
          widthSteps: 3,
          material: CrownMaterial3d.goldPolished,
          innerMaterial: CrownMaterial3d.goldPolished,
          aoBase: 0.88,
          aoTip: 1.0,
          layerBias: 0.0068 + (isMajor ? 0.0006 : 0.0),
        );
        // Alternating white-diamond & iridescent opal dewdrop tips on petals
        b.addFacetedGemstone(
          center: petalBase + radialDir * ((isMajor ? 0.062 : 0.052) * scale) + normal * (0.016 * scale),
          normal: normal,
          upAxis: radialDir,
          radiusX: 0.013 * scale,
          radiusY: 0.025 * scale,
          height: 0.014 * scale,
          material: isMajor
              ? CrownMaterial3d.diamondWhite
              : CrownMaterial3d.opalRainbow,
          facets: 6,
          marquisePointed: true,
          layerBias: 0.0082,
          addSparkle: isMajor && scale > 0.9,
        );
      }

      // 18-Diamond Pavé Halo Ring encircling the Central Crimson Ruby
      final int haloCount = (18 * scale).round().clamp(12, 20);
      for (int h = 0; h < haloCount; h++) {
        final a = math.pi * 2.0 * h / haloCount;
        final rDir = (tangentRight * math.sin(a) + tangentUp * math.cos(a))
            .normalized();
        b.addSphere(
          center: center + rDir * (0.118 * scale) + normal * (0.018 * scale),
          radius: 0.015 * scale,
          stacks: 4,
          slices: 6,
          material: CrownMaterial3d.diamondWhite,
          aoBase: 0.86,
          aoTop: 1.0,
          layerBias: 0.0084,
        );
      }

      // Central 12-Facet Sovereign Oval Pigeon-Blood Crimson Ruby
      b.addFacetedGemstone(
        center: center + normal * (0.012 * scale),
        normal: normal,
        upAxis: tangentUp,
        radiusX: 0.106 * scale,
        radiusY: 0.122 * scale,
        height: 0.064 * scale,
        material: CrownMaterial3d.royalCrimsonRuby,
        facets: 12,
        bezelMaterial: CrownMaterial3d.goldPolished,
        layerBias: 0.0086,
        addSparkle: scale > 0.9,
      );

      if (addInteriorCollet) {
        b.addFacetedGemstone(
          center: center - normal * 0.022,
          normal: -normal,
          upAxis: tangentUp,
          radiusX: 0.095 * scale,
          radiusY: 0.108 * scale,
          height: 0.024 * scale,
          material: CrownMaterial3d.goldPolished,
          facets: 12,
          bezelMaterial: CrownMaterial3d.goldRecessed,
          layerBias: 0.0052,
          addSparkle: false,
        );
      }
    }

    // Circlet Band Jewels (`16` Stations around 360°): Oval Rubies, Luminous Opals & Diamond Buds
    for (int i = 0; i < 8; i++) {
      final thMajor = -math.pi + (math.pi * 2.0 * i / 8.0);
      final absM = thMajor.abs();
      final bandMidY = (_bandBottomY(absM) + _bandTopY(absM)) * 0.5;
      final isFrontHero = absM < 0.08;
      final isRearClasp = absM > math.pi - 0.08;
      final rBay = ui.lerpDouble(0.845, 0.900, 0.5)! + 0.012;

      if (!isFrontHero) {
        if (isRearClasp) {
          addRubyLotusRosette(
            theta: thMajor,
            y: bandMidY,
            radiusFromAxis: rBay + 0.008,
            scale: 0.72,
          );
        } else {
          b.addOctagonStepGem(
            center: _cyl(rBay + 0.004, thMajor, bandMidY),
            normal: _cylNormal(thMajor),
            upAxis: const Vec3(0, 1, 0),
            halfW: 0.072,
            halfH: 0.058,
            height: 0.038,
            material: CrownMaterial3d.royalCrimsonRuby,
            layerBias: 0.0056,
          );
        }
      }

      // Alternating Iridescent Opal / Diamond Cabochons framed in Jeweled Leaf Triplets
      final thMid = thMajor + math.pi / 8.0;
      final midY = (_bandBottomY(thMid.abs()) + _bandTopY(thMid.abs())) * 0.5;
      final rHalf = ui.lerpDouble(0.845, 0.900, 0.5)! + 0.016;
      final nMid = _cylNormal(thMid);
      b.addFacetedGemstone(
        center: _cyl(rHalf, thMid, midY),
        normal: nMid,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.044,
        radiusY: 0.056,
        height: 0.030,
        material: i.isEven ? CrownMaterial3d.opalRainbow : CrownMaterial3d.diamondWhite,
        facets: 10,
        bezelMaterial: CrownMaterial3d.goldPolished,
        layerBias: 0.0058,
      );
      for (final side in [-1.0, 1.0]) {
        b.addSphere(
          center: _cyl(rHalf + 0.004, thMid + side * 0.088, midY),
          radius: 0.015,
          stacks: 4,
          slices: 6,
          material: CrownMaterial3d.diamondWhite,
          layerBias: 0.0056,
        );
        b.addSphere(
          center: _cyl(rHalf + 0.002, thMid + side * 0.064, midY + 0.046),
          radius: 0.011,
          stacks: 3,
          slices: 5,
          material: CrownMaterial3d.pearl,
          layerBias: 0.0056,
        );
        b.addSphere(
          center: _cyl(rHalf + 0.002, thMid + side * 0.064, midY - 0.046),
          radius: 0.011,
          stacks: 3,
          slices: 5,
          material: CrownMaterial3d.pearl,
          layerBias: 0.0056,
        );
      }
    }

    // ── 2. Front Hero Sovereign Lotus & Sun-Rose Ruby Medallion (0°) ────────
    {
      final heroRosetteY = (_bandBottomY(0.0) + _bandTopY(0.0)) * 0.5 + 0.042;
      addRubyLotusRosette(
        theta: 0.0,
        y: heroRosetteY,
        radiusFromAxis: 0.905,
        scale: 1.0,
        addInteriorCollet: true,
      );

      // Luminous 24K Gold & Champagne Cathedral Scroll Arch uniting cleanly under the Apex Lotus Base
      for (final side in [-1.0, 1.0]) {
        final archCurve = [
          _cyl(0.902, side * 0.62, _bandTopY(0.62) - 0.01),
          _cyl(0.928, side * 0.44, 0.24),
          _cyl(0.935, side * 0.22, 0.43),
          _cyl(0.924, side * 0.03, 0.46),
        ];
        b.addSmoothTube(
          controlPoints: archCurve,
          controlRadii: const [0.024, 0.030, 0.028, 0.024],
          subdivs: 4,
          sides: 8,
          material: CrownMaterial3d.goldPolished,
          layerBias: 0.0058,
        );
        // Inner braided filigree scroll ribbon + pearl/diamond rail along cathedral curve
        b.addSmoothTube(
          controlPoints: [
            _cyl(0.896, side * 0.44, _bandTopY(0.44)),
            _cyl(0.916, side * 0.28, 0.22),
            _cyl(0.922, side * 0.13, 0.34),
            _cyl(0.916, side * 0.03, 0.27),
          ],
          controlRadii: const [0.015, 0.018, 0.016, 0.012],
          subdivs: 4,
          sides: 6,
          material: CrownMaterial3d.goldPolished,
          layerBias: 0.0052,
        );
        for (int pIdx = 1; pIdx <= 3; pIdx++) {
          final frac = pIdx / 4.0;
          final thA = side * ui.lerpDouble(0.54, 0.14, frac)!;
          final yA = ui.lerpDouble(0.14, 0.45, frac)!;
          final ptA = _cyl(0.942, thA, yA);
          b.addSphere(
            center: ptA + _cylNormal(thA) * 0.018,
            radius: 0.030 - frac * 0.006,
            stacks: 5,
            slices: 8,
            material: pIdx.isEven
                ? CrownMaterial3d.diamondWhite
                : CrownMaterial3d.pearl,
            layerBias: 0.0070,
          );
        }
        // Flowing golden side scroll brackets & marquise crimson rubies above heart cleft
        b.addSmoothTube(
          controlPoints: [
            _cyl(0.908, side * 0.05, 0.14),
            _cyl(0.922, side * 0.19, 0.22),
            _cyl(0.914, side * 0.23, 0.08),
            _cyl(0.902, side * 0.15, 0.01),
          ],
          controlRadii: const [0.016, 0.018, 0.015, 0.011],
          subdivs: 3,
          sides: 6,
          material: CrownMaterial3d.goldPolished,
          layerBias: 0.0056,
        );
        b.addFacetedGemstone(
          center: _cyl(0.930, side * 0.16, 0.24),
          normal: _cylNormal(side * 0.16, 0.12),
          upAxis: Vec3(side * 0.52, 0.85, 0.0).normalized(),
          radiusX: 0.030,
          radiusY: 0.056,
          height: 0.024,
          material: CrownMaterial3d.royalCrimsonRuby,
          facets: 6,
          bezelMaterial: CrownMaterial3d.goldPolished,
          marquisePointed: true,
          layerBias: 0.0074,
        );
      }

      // Openwork Suspended White-Diamond Flame Pendant floating cleanly inside the Heart cleft (`0°, y = +0.19`)
      b.addTeardropGemMount(
        center: _cyl(0.925, 0.0, 0.20),
        normal: _cylNormal(0.0, 0.10),
        upAxis: const Vec3(0, -1, 0),
        radiusX: 0.050,
        heightUp: 0.082,
        heightDown: 0.058,
        depthHalf: 0.030,
        material: CrownMaterial3d.diamondWhite,
        bezelMaterial: CrownMaterial3d.goldPolished,
        haloBeads: 0,
        layerBias: 0.0076,
      );

      // Towering 5-Petal Illuminated 24K Gold Sovereign Lotus Crest (clean bright gold, zero cross)
      const lotusSpecs = <(double ang, double len, double wid)>[
        (-0.85, 0.23, 0.118),
        (-0.44, 0.31, 0.138),
        (0.0, 0.39, 0.180),
        (0.44, 0.31, 0.138),
        (0.85, 0.23, 0.118),
      ];
      final crownCrestOrigin = _cyl(0.922, 0.0, 0.45);
      final frontOut = _cylNormal(0.0, 0.22);
      const frontRight = Vec3(1, 0, 0);
      for (int p = 0; p < lotusSpecs.length; p++) {
        final (a, pLen, pWid) = lotusSpecs[p];
        final isCenter = p == 2;
        final dir = Vec3(math.sin(a), math.cos(a), 0.18).normalized();
        final basePt = crownCrestOrigin + Vec3(a * 0.05, 0.0, 0.0);
        b.addSculptedPetal(
          baseCenter: basePt,
          forwardDir: dir,
          rightDir: frontRight,
          outwardDir: frontOut,
          length: pLen,
          maxWidth: pWid,
          cupDepth: 0.018,
          thickness: 0.028,
          backBend: 0.014,
          lengthSteps: 5,
          widthSteps: 4,
          material: CrownMaterial3d.goldPolished,
          innerMaterial: CrownMaterial3d.goldPolished,
          aoBase: 0.88,
          aoTip: 1.0,
          layerBias: 0.0064 + (isCenter ? 0.001 : 0.0),
        );
      }

      // Grand Front & Rear Pear-Cut Imperial Ruby cradling inside Lotus Crest + Clean Diamond Flame Tip
      final apexCenter = _cyl(0.930, 0.0, 0.62);
      final apexNorm = _cylNormal(0.0, 0.14);
      b.addTeardropGemMount(
        center: apexCenter + apexNorm * 0.018,
        normal: apexNorm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.090,
        heightUp: 0.172,
        heightDown: 0.118,
        depthHalf: 0.044,
        material: CrownMaterial3d.royalCrimsonRuby,
        bezelMaterial: CrownMaterial3d.goldPolished,
        haloBeads: 14,
        haloMaterial: CrownMaterial3d.diamondWhite,
        layerBias: 0.0082,
      );
      b.addTeardropGemMount(
        center: apexCenter - apexNorm * 0.022,
        normal: -apexNorm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.078,
        heightUp: 0.148,
        heightDown: 0.100,
        depthHalf: 0.032,
        material: CrownMaterial3d.royalCrimsonRuby,
        bezelMaterial: CrownMaterial3d.goldPolished,
        haloBeads: 0,
        layerBias: 0.0074,
      );
      for (final side in [-1.0, 1.0]) {
        final sPos = _cyl(0.922, side * 0.16, 0.64);
        b.addFacetedGemstone(
          center: sPos,
          normal: _cylNormal(side * 0.16, 0.12),
          upAxis: Vec3(side * 0.42, 0.90, 0.0).normalized(),
          radiusX: 0.026,
          radiusY: 0.054,
          height: 0.024,
          material: CrownMaterial3d.diamondWhite,
          facets: 6,
          bezelMaterial: CrownMaterial3d.goldPolished,
          marquisePointed: true,
          layerBias: 0.0078,
        );
      }
      final tipCenter = _cyl(0.936, 0.0, 0.90);
      b.addFacetedGemstone(
        center: tipCenter + apexNorm * 0.014,
        normal: apexNorm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.046,
        radiusY: 0.094,
        height: 0.038,
        material: CrownMaterial3d.diamondWhite,
        facets: 8,
        bezelMaterial: CrownMaterial3d.goldPolished,
        marquisePointed: true,
        layerBias: 0.0088,
        addSparkle: true,
      );
    }

    // ── 3. Tall Graceful Sloping 360° Sovereign Sister Spires ──────────────
    // Elevated temple (±50°) and rear (180°) peaks yield a rich, noble queen silhouette from 35° & 90°!
    const sisterStations = <(double theta, double heightScale)>[
      (-0.873, 1.08), // -50° Grand Temple Spire
      (0.873, 1.08), // +50° Grand Temple Spire
      (-1.623, 0.92), // -93° Side Profile Spire
      (1.623, 0.92), // +93° Side Profile Spire
      (-2.391, 0.84), // -137° Rear Quarter Spire
      (2.391, 0.84), // +137° Rear Quarter Spire
      (math.pi, 1.04), // 180° Royal Back Spire
    ];
    for (final (th, hScale) in sisterStations) {
      final baseY = _bandTopY(th.abs()) - 0.015;
      final nOut = _cylNormal(th, 0.12);
      final rightD = const Vec3(0, 1, 0).cross(nOut).normalized();

      // Gleaming 24K Gold outer & Champagne-Gold inner Tulip-Lotus Spire (`zero muddy brown shading`)
      b.addSculptedPetal(
        baseCenter: _cyl(0.902, th, baseY),
        forwardDir: (const Vec3(0, 1, 0) + _cylNormal(th) * 0.14).normalized(),
        rightDir: rightD,
        outwardDir: nOut,
        length: 0.44 * hScale,
        maxWidth: 0.168 * hScale,
        cupDepth: 0.020,
        thickness: 0.028,
        backBend: 0.020,
        lengthSteps: 5,
        widthSteps: 3,
        material: CrownMaterial3d.goldPolished,
        innerMaterial: CrownMaterial3d.goldPolished,
        aoBase: 0.84,
        aoTip: 1.0,
        layerBias: 0.0058,
      );

      for (final side in [-1.0, 1.0]) {
        b.addSmoothTube(
          controlPoints: [
            _cyl(0.898, th + side * 0.17, baseY + 0.01),
            _cyl(0.916, th + side * 0.20, baseY + 0.17 * hScale),
            _cyl(0.928, th + side * 0.11, baseY + 0.30 * hScale),
            _cyl(0.924, th + side * 0.04, baseY + 0.24 * hScale),
          ],
          controlRadii: const [0.016, 0.020, 0.016, 0.010],
          subdivs: 3,
          sides: 6,
          material: CrownMaterial3d.goldPolished,
          layerBias: 0.0054,
        );
      }

      final rubyY = baseY + 0.19 * hScale;
      final nIn = -nOut;
      b.addFacetedGemstone(
        center: _cyl(0.930, th, rubyY),
        normal: nOut,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.040 * hScale,
        radiusY: 0.072 * hScale,
        height: 0.028,
        material: CrownMaterial3d.royalCrimsonRuby,
        facets: 8,
        bezelMaterial: CrownMaterial3d.goldPolished,
        marquisePointed: true,
        layerBias: 0.0070,
      );
      b.addFacetedGemstone(
        center: _cyl(0.888, th, rubyY),
        normal: nIn,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.032 * hScale,
        radiusY: 0.056 * hScale,
        height: 0.020,
        material: CrownMaterial3d.royalCrimsonRuby,
        facets: 6,
        bezelMaterial: CrownMaterial3d.goldPolished,
        marquisePointed: true,
        layerBias: 0.0060,
        addSparkle: false,
      );
      b.addSphere(
        center: _cyl(0.958, th, baseY + 0.44 * hScale),
        radius: 0.033 * hScale,
        stacks: 5,
        slices: 8,
        material: CrownMaterial3d.pearl,
        aoBase: 0.80,
        aoTop: 1.0,
        layerBias: 0.0072,
      );
    }

    // ── 4. Connecting Royal Filigree Diamond Gallery Arches ────────────────
    const bayAngles = <double>[
      -0.445,
      0.445,
      -1.248,
      1.248,
      -2.007,
      2.007,
      -2.775,
      2.775,
    ];
    for (int i = 0; i < bayAngles.length; i++) {
      final midTh = bayAngles[i];
      final baseY = _bandTopY(midTh.abs()) - 0.015;
      for (final side in [-1.0, 1.0]) {
        b.addSmoothTube(
          controlPoints: [
            _cyl(0.898, midTh + side * 0.14, baseY),
            _cyl(0.916, midTh + side * 0.12, baseY + 0.13),
            _cyl(0.924, midTh, baseY + 0.22),
          ],
          controlRadii: const [0.014, 0.017, 0.012],
          subdivs: 3,
          sides: 6,
          material: CrownMaterial3d.goldPolished,
          layerBias: 0.0048,
        );
      }
      b.addFacetedGemstone(
        center: _cyl(0.928, midTh, baseY + 0.22),
        normal: _cylNormal(midTh, 0.12),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.028,
        radiusY: 0.050,
        height: 0.024,
        material: CrownMaterial3d.diamondWhite,
        facets: 6,
        bezelMaterial: CrownMaterial3d.goldPolished,
        marquisePointed: true,
        layerBias: 0.0068,
      );
    }

    // ── 5. 360° Draped Akoya Pearl Festoons & Crimson Ruby Briolette Drops ─
    void addRubyBriolette(
      double theta,
      double topY,
      double dropStemLen,
      double dropLen,
      double dropRad,
    ) {
      final anchor = _cyl(0.858, theta, topY);
      b.addFacetedGemstone(
        center: anchor,
        normal: _cylNormal(theta),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.026,
        radiusY: 0.028,
        height: 0.020,
        material: CrownMaterial3d.royalCrimsonRuby,
        facets: 8,
        bezelMaterial: CrownMaterial3d.goldPolished,
        layerBias: 0.0056,
      );
      b.addSweptTube(
        points: [anchor, anchor - Vec3(0, dropStemLen, 0)],
        radii: const [0.007, 0.006],
        sides: 5,
        material: CrownMaterial3d.goldPolished,
      );
      b.addCrystalBriolette(
        topAttach: anchor - Vec3(0, dropStemLen, 0),
        length: dropLen,
        maxRadius: dropRad,
        material: CrownMaterial3d.royalCrimsonRuby,
      );
    }

    void addPearlSwag({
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
            rad * (math.sin(t * math.pi) * 0.020) -
            Vec3(0, sag * math.sin(t * math.pi), 0);
        b.addSphere(
          center: pt,
          radius: i.isOdd ? 0.018 : 0.013,
          stacks: 4,
          slices: 6,
          material: i.isOdd
              ? CrownMaterial3d.pearl
              : CrownMaterial3d.goldPolished,
          aoBase: 0.80,
          aoTop: 1.0,
          layerBias: 0.003,
        );
      }
    }

    addRubyBriolette(0.0, _bandBottomY(0.0) - 0.008, 0.11, 0.145, 0.036);
    addRubyBriolette(math.pi, _bandBottomY(math.pi) - 0.008, 0.09, 0.120, 0.030);

    const swagAnchors = [0.0, 0.628, 1.256, 1.885, 2.513, math.pi];
    for (final side in [-1.0, 1.0]) {
      for (int idx = 0; idx < swagAnchors.length - 1; idx++) {
        final th0 = side * swagAnchors[idx];
        final th1 = side * swagAnchors[idx + 1];
        addPearlSwag(
          p0: _cyl(0.854, th0, _bandBottomY(th0.abs()) - 0.006),
          p1: _cyl(0.854, th1, _bandBottomY(th1.abs()) - 0.006),
          sag: idx == 0 ? 0.14 : 0.11,
          beads: idx == 0 ? 11 : 9,
        );
      }
      for (final (th, stem, len, rad) in [
        (side * 0.628, 0.09, 0.125, 0.031),
        (side * 1.256, 0.08, 0.115, 0.029),
        (side * 1.885, 0.08, 0.110, 0.028),
        (side * 2.513, 0.08, 0.115, 0.029),
      ]) {
        addRubyBriolette(th, _bandBottomY(th.abs()) - 0.008, stem, len, rad);
      }
    }

    final mesh = b.build();
    assert(
      mesh.vertexCount < 65535,
      'Queen3dModel vertexCount (${mesh.vertexCount}) exceeds Uint16 limit 65535',
    );
    return mesh;
  }
}

/// CustomPainter rendering the true 3D **Sovereign Imperial Queen's Tiara-Crown**
/// with full yaw, pitch, zoom, flared 24K gold diadem circlet, lotus-rose ruby
/// rosette & celestial lotus spire centerpiece, full 360° sister spires, pearl
/// garlands & ruby briolette drops, and wireframe overlay toggle.
class Queen3dCrownPainter extends CustomPainter {
  final double yaw;
  final double pitch;
  final Color glowColor;
  final bool enableShadow;
  final double zoom;
  final bool wireframeOverlay;

  const Queen3dCrownPainter({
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
      mesh: Queen3dModel.mesh,
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }

  @override
  bool shouldRepaint(covariant Queen3dCrownPainter old) =>
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.glowColor != glowColor ||
      old.enableShadow != enableShadow ||
      old.zoom != zoom ||
      old.wireframeOverlay != wireframeOverlay;
}
