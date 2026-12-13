import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';

/// Builds and caches the true 3D multi-part jewelry CAD mesh of the
/// **Openwork Sovereign Imperial Queen's Crown** (`queen.png`):
/// - Gleaming hollow 360° beveled 24K sovereign gold circlet bordered by dual
///   upper & lower white diamond pavé rails and studded with alternating
///   cushion-cut pigeon-blood rubies (`royalCrimsonRuby`) and lustrous Akoya
///   pearls (`pearl`)
/// - Pure openwork radial cage (no velvet cap) allowing clean sightlines across
///   the glowing interior gold rim and opposite arches from every 360° angle
/// - Front Hero Gallery (`0°`): faceted Heart-Cut Crimson Ruby framed inside a
///   diamond-pavé heart halo, crowned in the cleft by a Pear-Cut White Diamond
///   and twin marquise rubies, flanked by twin marquise ruby spire buds (`±22.5°`)
/// - Seven Sculpted Diamond-Set Fleur-de-lis Stations (`±45°, ±90°, ±135°, 180°`)
///   and eight graceful undulating pearl-and-diamond Imperial Arches dipping into
///   a diamond-belted Gold Monde Orb (`y = +0.57`)
/// - Commanding 3D Sovereign Starburst-Maltese Diamond & Ruby Cross Finial
///   mounted cleanly above the Monde Orb (`y = +0.84`).
class Queen3dModel {
  static CrownMesh3dData? _cached;

  static CrownMesh3dData get mesh => _cached ??= _build();

  static Vec3 _cyl(double r, double theta, double y) =>
      Vec3(r * math.sin(theta), y, r * math.cos(theta));

  static Vec3 _cylNormal(double theta, [double yTilt = 0.0]) =>
      Vec3(math.sin(theta), yTilt, math.cos(theta)).normalized();

  static CrownMesh3dData _build() {
    final b = MeshBuilder3d();

    const double rIn = 0.77;
    const double rOut = 0.87;
    const int ringSegs = 64;
    const double botY = -0.39;
    const double topY = -0.17;

    // ── 1. Hollow Solid 360° 24K Gold & Pavé-Diamond Sovereign Circlet ──────
    final bandRings = <List<int>>[];
    const int profPts = 12;
    for (int i = 0; i <= ringSegs; i++) {
      final theta = -math.pi + (math.pi * 2.0 * i / ringSegs);
      final midLow = ui.lerpDouble(botY, topY, 0.16)!;
      final midHi = ui.lerpDouble(botY, topY, 0.84)!;
      final rChannel = rOut - 0.015;
      final rLip = rOut + 0.008;
      final rRim = rOut + 0.003;

      final profile = <(double, double, double, double, CrownMaterial3d, double)>[
        (rIn + 0.015, topY + 0.006, 0.25, 0.96, CrownMaterial3d.goldPolished, 0.96),
        (rRim, topY + 0.014, 0.55, 0.84, CrownMaterial3d.goldPolished, 1.00),
        (rLip, topY - 0.020, 0.98, 0.18, CrownMaterial3d.goldPolished, 0.98),
        (rLip - 0.010, midHi, 0.96, -0.25, CrownMaterial3d.goldPolished, 0.84),
        (rChannel, midHi - 0.012, 0.99, 0.02, CrownMaterial3d.goldRecessed, 0.80),
        (rChannel, midLow + 0.012, 0.99, -0.02, CrownMaterial3d.goldRecessed, 0.78),
        (rLip - 0.010, midLow, 0.96, 0.25, CrownMaterial3d.goldPolished, 0.84),
        (rLip, botY + 0.020, 0.98, -0.18, CrownMaterial3d.goldPolished, 0.96),
        (rRim, botY - 0.012, 0.55, -0.84, CrownMaterial3d.goldPolished, 0.86),
        (rIn + 0.015, botY - 0.005, 0.25, -0.96, CrownMaterial3d.goldRecessed, 0.66),
        // Warm bright inner brushed gold lining visible clearly across open arches
        (rIn, botY + 0.025, -0.99, -0.05, CrownMaterial3d.goldPolished, 0.70),
        (rIn, topY - 0.025, -0.99, 0.05, CrownMaterial3d.goldPolished, 0.78),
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

    // Dual Dense Upper & Lower 360° White Diamond-Pavé Circlet Trim Borders (`queen.png`)
    const int paveCount = 64;
    for (int i = 0; i < paveCount; i++) {
      final th = -math.pi + (math.pi * 2.0 * i / paveCount);
      for (final yEdge in [botY + 0.010, topY - 0.010]) {
        b.addSphere(
          center: _cyl(rOut + 0.014, th, yEdge),
          radius: 0.011,
          stacks: 3,
          slices: 5,
          material: CrownMaterial3d.diamondWhite,
          aoBase: 0.82,
          aoTop: 1.0,
          layerBias: 0.0046,
        );
      }
    }

    // Alternating Band Cushion Step-Cut Rubies & Large Luminous Akoya Pearls (`8 + 8 = 16` stations)
    const int bayPairs = 8;
    const double bandMidY = (botY + topY) * 0.5;
    for (int i = 0; i < bayPairs; i++) {
      final thRuby = -math.pi + (math.pi * 2.0 * i / bayPairs);
      final isCard = i % 2 == 0;
      b.addOctagonStepGem(
        center: _cyl(rOut + 0.012, thRuby, bandMidY),
        normal: _cylNormal(thRuby),
        upAxis: const Vec3(0, 1, 0),
        halfW: isCard ? 0.068 : 0.056,
        halfH: isCard ? 0.052 : 0.044,
        height: isCard ? 0.034 : 0.028,
        material: CrownMaterial3d.royalCrimsonRuby,
        layerBias: 0.0048,
      );

      final thPearl = thRuby + (math.pi / bayPairs);
      b.addSphere(
        center: _cyl(rOut + 0.020, thPearl, bandMidY),
        radius: 0.042,
        stacks: 5,
        slices: 8,
        material: CrownMaterial3d.pearl,
        aoBase: 0.75,
        aoTop: 1.0,
        layerBias: 0.0052,
      );
      // Leaf C-scroll brackets embracing each Akoya pearl
      for (final side in [-1.0, 1.0]) {
        b.addSmoothTube(
          controlPoints: [
            _cyl(rOut + 0.006, thPearl + side * 0.09, bandMidY - 0.048),
            _cyl(rOut + 0.010, thPearl + side * 0.05, bandMidY),
            _cyl(rOut + 0.006, thPearl + side * 0.09, bandMidY + 0.048),
          ],
          controlRadii: const [0.008, 0.010, 0.008],
          subdivs: 2,
          sides: 5,
          material: CrownMaterial3d.goldPolished,
          layerBias: 0.0032,
        );
      }
    }

    // ── 2. Shared Imperial S-Ogee Pearl-Diamond Arch Builder (`8` Arches) ────
    void addImperialArchStrap({
      required double theta,
      required double startY,
      required double startR,
      int pearlSteps = 6,
    }) {
      final archPts = <Vec3>[];
      final archRads = <double>[];
      const int steps = 14;
      for (int k = 0; k <= steps; k++) {
        final u = k / steps;
        // Classic Imperial Sovereign S-ogee curve: billows up, crests past shoulder,
        // and dips slightly into the Monde Orb collar at y = +0.55!
        final r = ui.lerpDouble(startR, 0.040, math.pow(u, 1.25).toDouble())! +
            0.135 * math.sin(u * math.pi * 0.90);
        final crestBoost = math.sin(u * math.pi) * 0.22;
        final mondeDip = math.pow(u, 3.0) * 0.045;
        final y = ui.lerpDouble(startY, 0.54, math.pow(u, 0.72).toDouble())! +
            crestBoost -
            mondeDip;
        archPts.add(_cyl(r, theta, y));
        archRads.add(0.024 - 0.005 * u);
      }
      b.addSweptTube(
        points: archPts,
        radii: archRads,
        sides: 7,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0046,
      );
      // Inner parallel gold arch edge trim for thick wrought openwork filigree relief
      b.addSweptTube(
        points: [
          for (int k = 0; k <= steps; k++)
            archPts[k] - Vec3(0, 0.016 * math.sin((k / steps) * math.pi), 0),
        ],
        radii: [for (final rd in archRads) rd * 0.65],
        sides: 5,
        material: CrownMaterial3d.goldRecessed,
        layerBias: 0.0040,
      );

      // Graded Akoya Pearls alternating cleanly with Faceted White Diamonds along the Arch Ridge!
      for (int idx = 2; idx <= steps - 2; idx++) {
        final pt = archPts[idx];
        final outN = Vec3(pt.x, 0.45, pt.z).normalized();
        final frac = idx / steps;
        if (idx.isEven) {
          b.addSphere(
            center: pt + outN * 0.022,
            radius: 0.036 - frac * 0.010,
            stacks: 4,
            slices: 7,
            material: CrownMaterial3d.pearl,
            aoBase: 0.76,
            aoTop: 1.0,
            layerBias: 0.0062,
          );
        } else {
          b.addFacetedGemstone(
            center: pt + outN * 0.020,
            normal: outN,
            upAxis: const Vec3(0, 1, 0),
            radiusX: 0.024 - frac * 0.005,
            radiusY: 0.024 - frac * 0.005,
            height: 0.018,
            material: CrownMaterial3d.diamondWhite,
            facets: 6,
            layerBias: 0.0064,
            addSparkle: idx == 3,
          );
        }
      }
    }

    // ── 3. Seven Fleur-de-Lis Spires (±45°, ±90°, ±135°, 180°) ────────────
    const stationAngles = <double>[
      -2.3562, // -135°
      -1.5708, // -90°
      -0.7854, // -45°
      0.7854, // +45°
      1.5708, // +90°
      2.3562, // +135°
      math.pi, // 180°
    ];
    for (final th in stationAngles) {
      final nOut = _cylNormal(th, 0.05);
      final rightD = const Vec3(0, 1, 0).cross(nOut).normalized();

      // Central Fleur-de-lis spearhead petal rising from `-0.16` to `+0.17`
      b.addSculptedPetal(
        baseCenter: _cyl(rOut + 0.008, th, -0.155),
        forwardDir: const Vec3(0, 1, 0),
        rightDir: rightD,
        outwardDir: nOut,
        length: 0.34,
        maxWidth: 0.110,
        cupDepth: 0.015,
        thickness: 0.022,
        backBend: 0.02,
        lengthSteps: 4,
        widthSteps: 3,
        material: CrownMaterial3d.goldPolished,
        innerMaterial: CrownMaterial3d.goldRecessed,
        aoBase: 0.72,
        aoTip: 1.0,
        layerBias: 0.0052,
      );

      // Left & Right curling Fleur-de-lis side leaves + horizontal tie collar band
      for (final side in [-1.0, 1.0]) {
        b.addSmoothTube(
          controlPoints: [
            _cyl(rOut + 0.010, th + side * 0.03, -0.155),
            _cyl(rOut + 0.014, th + side * 0.15, -0.055),
            _cyl(rOut + 0.016, th + side * 0.19, 0.075),
            _cyl(rOut + 0.014, th + side * 0.11, 0.105),
            _cyl(rOut + 0.012, th + side * 0.06, 0.035),
          ],
          controlRadii: const [0.015, 0.017, 0.015, 0.013, 0.010],
          subdivs: 2,
          sides: 6,
          material: CrownMaterial3d.goldPolished,
          layerBias: 0.0056,
        );
      }
      b.addSweptTube(
        points: [
          _cyl(rOut + 0.018, th - 0.10, -0.035),
          _cyl(rOut + 0.020, th + 0.10, -0.035),
        ],
        radii: const [0.015, 0.015],
        sides: 5,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0060,
      );

      // Diamond studs inlaying each Fleur-de-Lis center spear + Cushion Ruby accent
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.022, th, 0.065),
        normal: _cylNormal(th),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.032,
        radiusY: 0.044,
        height: 0.024,
        material: CrownMaterial3d.diamondWhite,
        facets: 8,
        marquisePointed: true,
        layerBias: 0.0066,
      );
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.022, th, -0.085),
        normal: _cylNormal(th),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.028,
        radiusY: 0.032,
        height: 0.022,
        material: CrownMaterial3d.royalCrimsonRuby,
        facets: 8,
        layerBias: 0.0066,
      );

      addImperialArchStrap(
        theta: th,
        startY: 0.165,
        startR: rOut + 0.008,
      );
    }

    // Eight Intermediate Openwork Scalloped C-Scrolls & Ruby/Diamond Buds (`±22.5°`, `±67.5°`, `±112.5°`, `±157.5°`)
    for (int i = 0; i < 8; i++) {
      final midTh = -math.pi + math.pi * 0.125 + (math.pi * 0.25 * i);
      final isFrontFlank = i == 3 || i == 4; // ±22.5° flanking Hero Heart
      for (final side in [-1.0, 1.0]) {
        b.addSmoothTube(
          controlPoints: [
            _cyl(rOut + 0.008, midTh, -0.160),
            _cyl(rOut + 0.012, midTh + side * 0.11, -0.130),
            _cyl(rOut + 0.014, midTh + side * 0.14, -0.045),
            _cyl(rOut + 0.012, midTh + side * 0.07, -0.015),
          ],
          controlRadii: const [0.012, 0.013, 0.012, 0.009],
          subdivs: 2,
          sides: 5,
          material: CrownMaterial3d.goldPolished,
          layerBias: 0.0044,
        );
      }
      b.addSweptTube(
        points: [
          _cyl(rOut + 0.010, midTh, -0.165),
          _cyl(rOut + 0.012, midTh, -0.015),
        ],
        radii: const [0.013, 0.010],
        sides: 5,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0046,
      );
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.016, midTh, -0.005),
        normal: _cylNormal(midTh),
        upAxis: const Vec3(0, 1, 0),
        radiusX: isFrontFlank ? 0.028 : 0.022,
        radiusY: isFrontFlank ? 0.052 : 0.036,
        height: 0.022,
        material: isFrontFlank
            ? CrownMaterial3d.royalCrimsonRuby
            : CrownMaterial3d.diamondWhite,
        facets: 6,
        marquisePointed: true,
        layerBias: 0.0062,
      );
    }

    // ── 4. Front Hero Gallery: Heart Ruby in Diamond Halo, Pear Diamond & Front Arch (`0°`)
    {
      // Openwork C-Scroll Cradle Frames around Hero Heart Crest (`0°, y = -0.17..+0.20`)
      for (final side in [-1.0, 1.0]) {
        b.addSmoothTube(
          controlPoints: [
            _cyl(rOut + 0.012, side * 0.04, -0.165),
            _cyl(rOut + 0.014, side * 0.20, -0.105),
            _cyl(rOut + 0.014, side * 0.24, 0.045),
            _cyl(rOut + 0.012, side * 0.14, 0.185),
            _cyl(rOut + 0.010, side * 0.03, 0.195),
          ],
          controlRadii: const [0.014, 0.015, 0.015, 0.014, 0.012],
          subdivs: 2,
          sides: 6,
          material: CrownMaterial3d.goldPolished,
          layerBias: 0.0054,
        );
      }

      // Giant Faceted Heart-Cut Pigeon-Blood Ruby inside Diamond Pavé Halo (`0°, y = +0.02`)
      final heartPos = _cyl(rOut + 0.016, 0.0, 0.02);
      final heartNorm = _cylNormal(0.0, 0.05);
      b.addHeartGemstone(
        center: heartPos,
        normal: heartNorm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.125,
        radiusY: 0.132,
        height: 0.056,
        material: CrownMaterial3d.royalCrimsonRuby,
        bezelMaterial: CrownMaterial3d.goldPolished,
        haloBeads: 16,
        haloMaterial: CrownMaterial3d.diamondWhite,
        layerBias: 0.0072,
      );
      // Finished reverse gold heart collet + diamond center visible cleanly from interior (`180°` look-through!)
      b.addHeartGemstone(
        center: heartPos - heartNorm * 0.014,
        normal: -heartNorm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.112,
        radiusY: 0.118,
        height: 0.026,
        material: CrownMaterial3d.goldRecessed,
        bezelMaterial: CrownMaterial3d.goldPolished,
        haloBeads: 0,
        layerBias: 0.0046,
      );

      // Pear-Cut White Diamond in Heart Cleft (`0°, y = +0.205`) flanked by Twin Diagonal Marquise Rubies!
      final pearPos = _cyl(rOut + 0.016, 0.0, 0.205);
      final pearNorm = _cylNormal(0.0, 0.10);
      b.addTeardropGemMount(
        center: pearPos,
        normal: pearNorm,
        upAxis: const Vec3(0, -1, 0),
        radiusX: 0.052,
        heightUp: 0.080,
        heightDown: 0.056,
        depthHalf: 0.030,
        material: CrownMaterial3d.diamondWhite,
        bezelMaterial: CrownMaterial3d.goldPolished,
        haloBeads: 0,
        layerBias: 0.0074,
      );
      for (final side in [-1.0, 1.0]) {
        final rPos = _cyl(rOut + 0.016, side * 0.105, 0.215);
        b.addSweptTube(
          points: [
            _cyl(rOut + 0.012, side * 0.055, 0.175),
            rPos,
          ],
          radii: const [0.010, 0.008],
          sides: 5,
          material: CrownMaterial3d.goldPolished,
          layerBias: 0.0062,
        );
        b.addFacetedGemstone(
          center: rPos,
          normal: _cylNormal(side * 0.105, 0.08),
          upAxis: Vec3(side * 0.65, 0.76, 0.0).normalized(),
          radiusX: 0.022,
          radiusY: 0.044,
          height: 0.018,
          material: CrownMaterial3d.royalCrimsonRuby,
          facets: 6,
          marquisePointed: true,
          layerBias: 0.0070,
        );
      }
      // Lower center round bezel diamond anchoring Heart Point onto circlet rim (`0°, y = -0.145`)
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.018, 0.0, -0.145),
        normal: _cylNormal(0.0),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.022,
        radiusY: 0.022,
        height: 0.018,
        material: CrownMaterial3d.diamondWhite,
        facets: 8,
        bezelMaterial: CrownMaterial3d.goldPolished,
        layerBias: 0.0074,
      );

      // Front Center Pearl & Diamond Imperial Arch rising cleanly behind Pear Diamond into Monde!
      addImperialArchStrap(
        theta: 0.0,
        startY: 0.240,
        startR: rOut + 0.004,
      );
    }

    // ── 5. Sovereign Gold Monde Orb (Diamond-Belted) & 3D Starburst Cross ───
    {
      const double mondeY = 0.57;
      const double mondeR = 0.095;
      const mondeCenter = Vec3(0.0, mondeY, 0.0);

      // Pierced 24K Gold Sovereign Orb where all 8 Imperial Arches meet
      b.addSphere(
        center: mondeCenter,
        radius: mondeR,
        stacks: 6,
        slices: 12,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0054,
      );

      // Equatorial & Orthogonal Crossed Meridian White Diamond-Pavé Belts (`queen.png`)
      const int beltCount = 16;
      for (int i = 0; i < beltCount; i++) {
        final a = math.pi * 2.0 * i / beltCount;
        // Horizontal equatorial belt
        b.addSphere(
          center: mondeCenter + Vec3(math.cos(a), 0.0, math.sin(a)) * (mondeR + 0.008),
          radius: 0.014,
          stacks: 3,
          slices: 5,
          material: CrownMaterial3d.diamondWhite,
          layerBias: 0.0064,
        );
        // Front/Back meridian diamond belt
        b.addSphere(
          center: mondeCenter + Vec3(0.0, math.cos(a), math.sin(a)) * (mondeR + 0.008),
          radius: 0.014,
          stacks: 3,
          slices: 5,
          material: CrownMaterial3d.diamondWhite,
          layerBias: 0.0064,
        );
        // Left/Right side meridian diamond belt so 90° profile matches 0°!
        b.addSphere(
          center: mondeCenter + Vec3(math.sin(a), math.cos(a), 0.0) * (mondeR + 0.008),
          radius: 0.014,
          stacks: 3,
          slices: 5,
          material: CrownMaterial3d.diamondWhite,
          layerBias: 0.0064,
        );
      }

      // Pedestal collar joining Monde Orb to Summit Starburst Cross (`y = +0.66..+0.84`)
      const starCenter = Vec3(0.0, 0.84, 0.0);
      b.addSweptTube(
        points: const [Vec3(0.0, mondeY + 0.06, 0.0), starCenter],
        radii: const [0.026, 0.022],
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0058,
      );

      // Commanding 8-Pointed Silver-Platinum & White-Diamond Sovereign Starburst Cross
      b.addStarburst3d(
        center: starCenter,
        normal: const Vec3(0, 0, 1),
        upAxis: const Vec3(0, 1, 0),
        rayCount: 8,
        outerRadius: 0.215,
        topOuterRadius: 0.235,
        bottomOuterRadius: 0.195,
        sideOuterRadius: 0.215,
        altOuterRadius: 0.155,
        innerRadius: 0.068,
        depthHalf: 0.044,
        primaryMaterial: CrownMaterial3d.silverPlatinum,
        altRayMaterial: CrownMaterial3d.diamondWhite,
        bossRadius: 0.0,
        layerBias: 0.0070,
        addCenterSparkle: true,
      );

      // Interlocking perpendicular X-profile diamond cross rib so 90° profile looks sculpturally volumetric!
      b.addStarburst3d(
        center: starCenter,
        normal: const Vec3(1, 0, 0),
        upAxis: const Vec3(0, 1, 0),
        rayCount: 4,
        outerRadius: 0.195,
        altOuterRadius: 0.110,
        innerRadius: 0.048,
        depthHalf: 0.028,
        primaryMaterial: CrownMaterial3d.silverPlatinum,
        altRayMaterial: CrownMaterial3d.diamondWhite,
        bossRadius: 0.0,
        layerBias: 0.0066,
      );

      // Blazing Oval Pigeon-Blood Crimson Ruby Center Cabochons + Cardinal Diamonds & Diagonal Rubies
      for (final zSign in [-1.0, 1.0]) {
        b.addFacetedGemstone(
          center: starCenter + Vec3(0.0, 0.0, zSign * 0.022),
          normal: Vec3(0, 0, zSign),
          upAxis: const Vec3(0, 1, 0),
          radiusX: 0.044,
          radiusY: 0.056,
          height: 0.032,
          material: CrownMaterial3d.royalCrimsonRuby,
          facets: 10,
          bezelMaterial: CrownMaterial3d.goldPolished,
          layerBias: 0.0080,
          addSparkle: zSign > 0,
        );
        // 4 Cardinal Marquise White Diamonds + 4 Diagonal Mini Ruby Teardrops inlaid on Cross Arms
        for (int k = 0; k < 8; k++) {
          final a = math.pi * 0.25 * k;
          final isMainArm = k.isEven;
          final armDist = isMainArm ? 0.118 : 0.095;
          final dir = Vec3(math.sin(a), math.cos(a), 0.0);
          b.addFacetedGemstone(
            center: starCenter + dir * armDist + Vec3(0.0, 0.0, zSign * 0.024),
            normal: Vec3(0, 0, zSign),
            upAxis: dir,
            radiusX: isMainArm ? 0.020 : 0.015,
            radiusY: isMainArm ? 0.038 : 0.026,
            height: 0.016,
            material: isMainArm
                ? CrownMaterial3d.diamondWhite
                : CrownMaterial3d.royalCrimsonRuby,
            facets: 6,
            marquisePointed: true,
            layerBias: 0.0076,
            addSparkle: false,
          );
        }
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

/// CustomPainter rendering the true 3D **Openwork Sovereign Imperial Queen's Crown**
/// with full yaw, pitch, zoom, dual diamond-pavé gold circlet, openwork ruby heart
/// & pear diamond crest, diamond-set fleur-de-lis spires, pearl-and-diamond open arches,
/// diamond-belted gold monde, sovereign starburst cross & wireframe toggle.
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
