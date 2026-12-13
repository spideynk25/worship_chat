import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';

/// Builds and caches the true 3D multi-part jewelry CAD mesh of the
/// **Third Born Princess Crown** (`third_born_princess.png`):
/// - Open-backed warm burnished rose-bronze gold (`roseGold` / `roseGoldRecessed`)
///   beveled tiara headband (`±142°`) descending to a center diamond V-notch
///   (`0°, y = -0.35`) and sweeping back into botanical leaf-lace openwork arms
/// - Grand sculpted Rose-Gold Heart Frame (`0°`) housing a multi-tier 18-petal
///   sculpted pink Cabbage Rose (`petalPink`) centered by a bezel-set faceted
///   Heart-Cut White Diamond (`diamondWhite`), inner round bezel diamonds, and
///   pointed plum-violet Apex Marquise cabochon spire (`plumEnamel`) with
///   flanking faceted diamond leaves
/// - Twin 6-petal starry pink temple Blossoms (`±48°`) set with diamond pistils,
///   radiating marquise diamond leaf spears, rose-gold calyx backing settings,
///   and swept floral temple scroll horns (`±71°`).
class ThirdBornPrincess3dModel {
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

  static double _bandY(double absTheta) {
    final vDip = _smoothstep(0.32, 0.0, absTheta) * 0.042;
    final rearDrop = _smoothstep(1.30, 2.48, absTheta) * 0.025;
    return -0.312 - vDip - rearDrop;
  }

  static CrownMesh3dData _build() {
    final b = MeshBuilder3d();

    const double rBand = 0.85;
    const double maxTheta = 2.48; // ~142° open-backed botanical tiara wrap
    const int bandSegs = 60;

    void addSymmetricTube({
      required List<(double rOff, double absTh, double y, double rad)> specs,
      int subdivs = 3,
      int sides = 6,
      CrownMaterial3d material = CrownMaterial3d.roseGold,
      double layerBias = 0.005,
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

    // ── 1. Open-Backed Rose-Bronze Botanical Headband & Leaf-Lace Arms ─────
    final bandRings = <List<int>>[];
    const int profPts = 8;
    for (int i = 0; i <= bandSegs; i++) {
      final t = i / bandSegs;
      final theta = -maxTheta + t * (maxTheta * 2.0);
      final absT = theta.abs();
      final yc = _bandY(absT);
      final taper = 0.44 + 0.56 * _smoothstep(maxTheta, 0.92, absT);
      final halfH = 0.030 * taper;
      final radThick = 0.025 * taper;
      final radOut = _cylNormal(theta);

      final prof = <(double, double, double, double, CrownMaterial3d, double)>[
        (rBand + radThick * 0.20, yc + halfH, 0.18, 0.98, CrownMaterial3d.roseGold, 0.96),
        (rBand + radThick * 0.94, yc + halfH * 0.46, 0.88, 0.48, CrownMaterial3d.roseGold, 1.00),
        (rBand + radThick * 1.02, yc, 1.0, 0.0, CrownMaterial3d.roseGold, 1.00),
        (rBand + radThick * 0.94, yc - halfH * 0.46, 0.88, -0.48, CrownMaterial3d.roseGoldRecessed, 0.84),
        (rBand + radThick * 0.20, yc - halfH, 0.18, -0.98, CrownMaterial3d.roseGoldRecessed, 0.68),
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

    // Botanical Leaf-Lace Openwork Side-Arm Ribbon beneath Temple Band (±76°..±142°)
    addSymmetricTube(
      specs: const [
        (0.004, 1.32, -0.320, 0.012),
        (0.004, 1.56, -0.415, 0.012),
        (0.003, 1.88, -0.435, 0.012),
        (0.002, 2.22, -0.395, 0.011),
        (0.000, 2.48, -0.337, 0.010),
      ],
      subdivs: 3,
      sides: 5,
      material: CrownMaterial3d.roseGoldRecessed,
      layerBias: 0.0044,
    );
    // Veined diagonal leaf struts linking lower leaf lace arm back up to main rail
    for (final vPair in [
      (1.48, 1.62),
      (1.74, 1.90),
      (2.02, 2.18),
    ]) {
      addSymmetricTube(
        specs: [
          (0.004, vPair.$1, -0.325, 0.009),
          (0.004, vPair.$2, -0.415, 0.009),
        ],
        subdivs: 2,
        sides: 5,
        material: CrownMaterial3d.roseGold,
        layerBias: 0.0046,
      );
    }

    // Sleek sculpted front upper trim rail cleanly clear of band rim (±72°)
    b.addSmoothTube(
      controlPoints: [
        for (int i = 0; i <= 26; i++)
          () {
            final th = -1.26 + (2.52 * i / 26);
            return _cyl(rBand + 0.028, th, _bandY(th.abs()) + 0.028);
          }(),
      ],
      controlRadii: List<double>.filled(27, 0.008),
      subdivs: 1,
      sides: 6,
      material: CrownMaterial3d.roseGold,
      layerBias: 0.0058,
    );

    // Center Front V-Notch Diamond Gem (`0°, y = -0.352`)
    b.addFacetedGemstone(
      center: _cyl(rBand + 0.032, 0.0, -0.352),
      normal: _cylNormal(0.0),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.034,
      radiusY: 0.056,
      height: 0.024,
      material: CrownMaterial3d.diamondWhite,
      facets: 8,
      bezelMaterial: CrownMaterial3d.roseGold,
      marquisePointed: true,
      layerBias: 0.0074,
    );

    // ── 2. Center Heart Shrine Frame, Sculpted Pink Rose & Plum Apex Spire ─
    {
      const double rHeart = rBand + 0.016;
      final frontNrm = _cylNormal(0.0, 0.04);

      // Grand Sculpted Outer Heart Frame cradling the Center Cabbage Rose
      addSymmetricTube(
        specs: const [
          (0.022, 0.015, -0.275, 0.016),
          (0.019, 0.210, -0.155, 0.017),
          (0.016, 0.305, 0.045, 0.017),
          (0.014, 0.235, 0.225, 0.017),
          (0.012, 0.115, 0.275, 0.016),
          (0.012, 0.010, 0.185, 0.015),
        ],
        material: CrownMaterial3d.roseGold,
        layerBias: 0.0060,
      );

      // Inner Concentric Beaded Arch Wire & Flanking Round Diamond Collets (`±0.21, +0.12`)
      addSymmetricTube(
        specs: const [
          (0.012, 0.245, -0.055, 0.010),
          (0.011, 0.230, 0.125, 0.011),
          (0.010, 0.135, 0.225, 0.010),
          (0.010, 0.020, 0.180, 0.010),
        ],
        material: CrownMaterial3d.roseGoldRecessed,
        layerBias: 0.0052,
      );
      for (final side in [-1.0, 1.0]) {
        b.addFacetedGemstone(
          center: _cyl(rBand + 0.018, side * 0.220, 0.125),
          normal: _cylNormal(side * 0.220, 0.04),
          upAxis: const Vec3(0, 1, 0),
          radiusX: 0.026,
          radiusY: 0.026,
          height: 0.018,
          material: CrownMaterial3d.diamondWhite,
          facets: 8,
          bezelMaterial: CrownMaterial3d.roseGold,
          layerBias: 0.0068,
        );
      }

      // Multi-Layer 18-Petal Sculpted 3D Cabbage Rose (`0°, y = -0.01`) + Heart Diamond Center
      final roseCenter = _cyl(rHeart, 0.0, -0.01);
      final roseN = _cylNormal(0.0, 0.06);
      final roseRight = const Vec3(0, 1, 0).cross(roseN).normalized();
      final roseUp = roseN.cross(roseRight).normalized();

      // Rear sculpted rose calyx star tying Rose securely into Heart Frame for `135°/180°` views
      for (int k = 0; k < 6; k++) {
        final a = math.pi * 2.0 * k / 6.0;
        final dir = roseUp * math.cos(a) + roseRight * math.sin(a);
        b.addSweptTube(
          points: [
            roseCenter - roseN * 0.022,
            roseCenter - roseN * 0.012 + dir * 0.165,
          ],
          radii: const [0.016, 0.012],
          sides: 5,
          material: CrownMaterial3d.roseGoldRecessed,
          layerBias: 0.0044,
        );
      }

      // Outer 7 lushly cupped rose petals
      for (int k = 0; k < 7; k++) {
        final a = math.pi * 2.0 * k / 7.0;
        final dir = roseUp * math.cos(a) + roseRight * math.sin(a);
        final rw = roseRight * math.cos(a) - roseUp * math.sin(a);
        final fwd = (dir * 0.78 + roseN * 0.62).normalized();
        final pOut = rw.cross(fwd).normalized();
        b.addSculptedPetal(
          baseCenter: roseCenter + dir * 0.032,
          forwardDir: fwd,
          rightDir: rw,
          outwardDir: pOut,
          length: 0.148,
          maxWidth: 0.145,
          cupDepth: 0.038,
          thickness: 0.020,
          backBend: -0.32,
          lengthSteps: 4,
          widthSteps: 3,
          material: CrownMaterial3d.petalPink,
          innerMaterial: CrownMaterial3d.petalPink,
          aoBase: 0.42,
          aoTip: 1.0,
          layerBias: 0.0058,
        );
      }
      // Middle 6 overlapping rose petals
      for (int k = 0; k < 6; k++) {
        final a = 0.45 + math.pi * 2.0 * k / 6.0;
        final dir = roseUp * math.cos(a) + roseRight * math.sin(a);
        final rw = roseRight * math.cos(a) - roseUp * math.sin(a);
        final fwd = (dir * 0.60 + roseN * 0.80).normalized();
        final pOut = rw.cross(fwd).normalized();
        b.addSculptedPetal(
          baseCenter: roseCenter + roseN * 0.018 + dir * 0.024,
          forwardDir: fwd,
          rightDir: rw,
          outwardDir: pOut,
          length: 0.114,
          maxWidth: 0.118,
          cupDepth: 0.034,
          thickness: 0.018,
          backBend: -0.40,
          lengthSteps: 4,
          widthSteps: 3,
          material: CrownMaterial3d.petalPink,
          innerMaterial: CrownMaterial3d.petalPink,
          aoBase: 0.46,
          aoTip: 1.0,
          layerBias: 0.0064,
        );
      }
      // Inner 5 tight heart-cradling bud petals
      for (int k = 0; k < 5; k++) {
        final a = 0.20 + math.pi * 2.0 * k / 5.0;
        final dir = roseUp * math.cos(a) + roseRight * math.sin(a);
        final rw = roseRight * math.cos(a) - roseUp * math.sin(a);
        final fwd = (dir * 0.44 + roseN * 0.89).normalized();
        final pOut = rw.cross(fwd).normalized();
        b.addSculptedPetal(
          baseCenter: roseCenter + roseN * 0.034 + dir * 0.014,
          forwardDir: fwd,
          rightDir: rw,
          outwardDir: pOut,
          length: 0.082,
          maxWidth: 0.086,
          cupDepth: 0.026,
          thickness: 0.016,
          backBend: -0.48,
          lengthSteps: 3,
          widthSteps: 2,
          material: CrownMaterial3d.petalPink,
          innerMaterial: CrownMaterial3d.petalPink,
          aoBase: 0.52,
          aoTip: 1.0,
          layerBias: 0.0069,
        );
      }

      // Heart-Cut White Diamond in Bold Warm Gold Heart Bezel nestled in Rose Core
      b.addHeartGemstone(
        center: roseCenter + roseN * 0.082,
        normal: roseN,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.048,
        radiusY: 0.052,
        height: 0.030,
        material: CrownMaterial3d.diamondWhite,
        bezelMaterial: CrownMaterial3d.goldPolished,
        haloBeads: 12,
        haloMaterial: CrownMaterial3d.goldPolished,
        layerBias: 0.0082,
      );

      // Apex Pointed Plum Lancet Medallion above Heart Cleft (`0°, y = +0.365`) — Double-Sided!
      final apexPos = _cyl(rBand + 0.014, 0.0, 0.365);
      b.addFacetedGemstone(
        center: apexPos + frontNrm * 0.004,
        normal: frontNrm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.064,
        radiusY: 0.118,
        height: 0.038,
        material: CrownMaterial3d.plumEnamel,
        facets: 8,
        bezelMaterial: CrownMaterial3d.roseGold,
        marquisePointed: true,
        layerBias: 0.0070,
        addSparkle: false,
      );
      b.addFacetedGemstone(
        center: apexPos - frontNrm * 0.016,
        normal: -frontNrm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.056,
        radiusY: 0.104,
        height: 0.024,
        material: CrownMaterial3d.plumEnamel,
        facets: 8,
        bezelMaterial: CrownMaterial3d.roseGoldRecessed,
        marquisePointed: true,
        layerBias: 0.0050,
        addSparkle: false,
      );

      // Rose-Gold Gothic Lancet Frame & Flanking Diamond Leaf Spears (`±0.11, +0.36`, `±0.26, +0.25`)
      addSymmetricTube(
        specs: const [
          (0.012, 0.015, 0.200, 0.014),
          (0.013, 0.085, 0.355, 0.014),
          (0.013, 0.008, 0.515, 0.011),
        ],
        subdivs: 2,
        material: CrownMaterial3d.roseGold,
        layerBias: 0.0062,
      );
      b.addSphere(
        center: _cyl(rBand + 0.013, 0.0, 0.520),
        radius: 0.012,
        stacks: 3,
        slices: 5,
        material: CrownMaterial3d.roseGold,
        layerBias: 0.0064,
      );

      // Pointed Diamond Leaf Buds welded cleanly with short bezel stalks
      for (final side in [-1.0, 1.0]) {
        for (final bud in [
          (0.110, 0.365, 0.52, 0.022, 0.044, 0.070, 0.340),  // Apex left/right diamond bud
          (0.295, 0.235, 0.72, 0.020, 0.042, 0.255, 0.165),  // Outer heart shoulder leaf bud
          (0.390, 0.155, 0.85, 0.022, 0.044, 0.335, 0.135),  // Inner blossom shoulder leaf bud
        ]) {
          final bTh = side * bud.$1;
          final budPos = _cyl(rBand + 0.016, bTh, bud.$2);
          b.addSweptTube(
            points: [
              _cyl(rBand + 0.015, side * bud.$6, bud.$7),
              budPos,
            ],
            radii: const [0.011, 0.009],
            sides: 5,
            material: CrownMaterial3d.roseGold,
            layerBias: 0.0060,
          );
          final upDir = Vec3(side * bud.$3, 0.82, 0.0).normalized();
          b.addFacetedGemstone(
            center: budPos,
            normal: _cylNormal(bTh, 0.04),
            upAxis: upDir,
            radiusX: bud.$4,
            radiusY: bud.$5,
            height: 0.018,
            material: CrownMaterial3d.diamondWhite,
            facets: 6,
            bezelMaterial: CrownMaterial3d.roseGold,
            marquisePointed: true,
            layerBias: 0.0072,
          );
        }
      }
    }

    // ── 3. Symmetrical Baroque Scroll Bays, Twin 6-Petal Blossoms & Wings ─
    {
      // Inner Cheek Baroque S-Scrolls beside Heart Base (`±0.16..0.58`)
      addSymmetricTube(
        specs: const [
          (0.018, 0.065, -0.280, 0.014),
          (0.018, 0.250, -0.245, 0.015),
          (0.016, 0.440, -0.130, 0.014),
          (0.015, 0.395, 0.025, 0.013),
          (0.014, 0.310, 0.005, 0.010),
        ],
        layerBias: 0.0056,
      );
      addSymmetricTube(
        specs: const [
          (0.016, 0.310, -0.285, 0.014),
          (0.015, 0.490, -0.235, 0.015),
          (0.014, 0.625, -0.105, 0.014),
          (0.014, 0.540, 0.035, 0.013),
          (0.013, 0.455, -0.045, 0.011),
          (0.013, 0.500, -0.115, 0.008),
        ],
        layerBias: 0.0056,
      );

      // Sweeping Shoulder Arch bridging Center Heart (`±0.26`) smoothly around Blossom to Temple Band
      addSymmetricTube(
        specs: const [
          (0.015, 0.265, 0.165, 0.015),
          (0.015, 0.490, 0.110, 0.015),
          (0.015, 0.780, -0.020, 0.015),
          (0.015, 1.060, 0.040, 0.015),
          (0.015, 1.215, 0.095, 0.013),
          (0.016, 1.255, -0.080, 0.014),
          (0.017, 1.290, -0.295, 0.014),
        ],
        layerBias: 0.0058,
      );

      // Outer Scroll Beneath Temple Flower (`±0.86..±1.22`)
      addSymmetricTube(
        specs: const [
          (0.016, 0.860, -0.285, 0.013),
          (0.016, 1.050, -0.260, 0.014),
          (0.015, 1.185, -0.170, 0.013),
          (0.015, 1.105, -0.105, 0.011),
        ],
        layerBias: 0.0054,
      );

      // Front Band Small Marquise Diamond Leaf Accents (`±0.24, -0.255`)
      for (final side in [-1.0, 1.0]) {
        final dTh = side * 0.245;
        b.addFacetedGemstone(
          center: _cyl(rBand + 0.024, dTh, -0.255),
          normal: _cylNormal(dTh),
          upAxis: Vec3(side * 0.45, 0.89, 0.0).normalized(),
          radiusX: 0.020,
          radiusY: 0.042,
          height: 0.018,
          material: CrownMaterial3d.diamondWhite,
          facets: 6,
          bezelMaterial: CrownMaterial3d.roseGold,
          marquisePointed: true,
          layerBias: 0.0070,
        );
      }

      // Twin 6-Petal Sculpted Pink Temple Blossoms (`±48°` / `±0.84` rad, `y = -0.015`)
      for (final side in [-1.0, 1.0]) {
        final fTh = side * 0.840;
        final fN = _cylNormal(side * 0.72, 0.04); // slight forward cant for natural front flower face
        final fCenter = _cyl(rBand + 0.022, fTh, -0.015);
        final fRight = const Vec3(0, 1, 0).cross(fN).normalized();
        final fUp = fN.cross(fRight).normalized();

        // Sculpted rose-gold 6-ray rear calyx backing behind each blossom (`135°/180°` finish)
        for (int k = 0; k < 6; k++) {
          final a = math.pi * 2.0 * k / 6.0;
          final dir = fUp * math.cos(a) + fRight * math.sin(a);
          b.addSweptTube(
            points: [
              fCenter - fN * 0.016,
              fCenter - fN * 0.010 + dir * 0.145,
            ],
            radii: const [0.014, 0.010],
            sides: 5,
            material: CrownMaterial3d.roseGoldRecessed,
            layerBias: 0.0046,
          );

          // Lush Creased Pink Petal (`petalPink` with deep base shading for sharp flower separation)
          final rw = fRight * math.cos(a) - fUp * math.sin(a);
          final fwd = (dir * 0.90 + fN * 0.42).normalized();
          final pOut = rw.cross(fwd).normalized();
          b.addSculptedPetal(
            baseCenter: fCenter + fN * 0.004 + dir * 0.022,
            forwardDir: fwd,
            rightDir: rw,
            outwardDir: pOut,
            length: 0.160,
            maxWidth: 0.095,
            cupDepth: 0.026,
            thickness: 0.018,
            backBend: -0.14,
            lengthSteps: 4,
            widthSteps: 3,
            material: CrownMaterial3d.petalPink,
            innerMaterial: CrownMaterial3d.petalPink,
            aoBase: 0.44,
            aoTip: 1.0,
            layerBias: 0.0062,
          );
        }

        // Gleaming Bezel-Set Round Diamond Center Pistil
        b.addFacetedGemstone(
          center: fCenter + fN * 0.036,
          normal: fN,
          upAxis: fUp,
          radiusX: 0.036,
          radiusY: 0.036,
          height: 0.024,
          material: CrownMaterial3d.diamondWhite,
          facets: 10,
          bezelMaterial: CrownMaterial3d.roseGold,
          layerBias: 0.0076,
        );

        // Diagonal Marquise Diamond Leaf-Spears Peeking Between Blossom Petals (`upper-outer`, `lower-inner`, `lower-outer`)
        for (final leaf in [
          (0.68, -0.145, -0.45, 0.89),
          (1.01, 0.065, 0.62, 0.78),
          (1.02, -0.145, 0.45, -0.89),
        ]) {
          final lTh = side * leaf.$1;
          b.addFacetedGemstone(
            center: _cyl(rBand + 0.018, lTh, leaf.$2),
            normal: _cylNormal(lTh, 0.04),
            upAxis: Vec3(side * leaf.$3, leaf.$4, 0.0).normalized(),
            radiusX: 0.020,
            radiusY: 0.044,
            height: 0.018,
            material: CrownMaterial3d.diamondWhite,
            facets: 6,
            bezelMaterial: CrownMaterial3d.roseGold,
            marquisePointed: true,
            layerBias: 0.0070,
          );
        }

        // Outer Temple Wing Petal Horn (`±71°`) sweeping smoothly along cylinder perimeter curve
        final wingCenter = _cyl(rBand + 0.016, side * 1.21, -0.02);
        final wOut = _cylNormal(side * 1.21);
        final wTip = _cyl(rBand + 0.016, side * 1.275, 0.115);
        final wVec = wTip - wingCenter;
        final wDir = wVec.normalized();
        b.addSculptedPetal(
          baseCenter: wingCenter,
          forwardDir: wDir,
          rightDir: wDir.cross(wOut).normalized(),
          outwardDir: wOut,
          length: wVec.length,
          maxWidth: 0.060,
          cupDepth: 0.012,
          thickness: 0.016,
          backBend: 0.04,
          lengthSteps: 4,
          widthSteps: 2,
          material: CrownMaterial3d.roseGold,
          aoBase: 0.74,
          aoTip: 1.0,
          layerBias: 0.0060,
        );
        b.addFacetedGemstone(
          center: _cyl(rBand + 0.024, side * 1.20, -0.220),
          normal: _cylNormal(side * 1.20),
          upAxis: const Vec3(0, 1, 0),
          radiusX: 0.024,
          radiusY: 0.024,
          height: 0.018,
          material: CrownMaterial3d.diamondWhite,
          facets: 8,
          bezelMaterial: CrownMaterial3d.roseGold,
          layerBias: 0.0072,
        );
      }
    }

    return b.build();
  }
}

/// Real-time hardware-accelerated 3D painter for the **Third Born Princess Crown**
/// featuring open-backed botanical leaf lace, multi-tier sculpted cabbage rose,
/// twin 6-petal pink blossoms, heart diamond core, plum apex lancet & diamond leaves.
class ThirdBornPrincess3dCrownPainter extends CustomPainter {
  final double yaw;
  final double pitch;
  final Color glowColor;
  final bool enableShadow;
  final double zoom;
  final bool wireframeOverlay;

  const ThirdBornPrincess3dCrownPainter({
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
      mesh: ThirdBornPrincess3dModel.mesh,
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }

  @override
  bool shouldRepaint(covariant ThirdBornPrincess3dCrownPainter old) =>
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.glowColor != glowColor ||
      old.enableShadow != enableShadow ||
      old.zoom != zoom ||
      old.wireframeOverlay != wireframeOverlay;
}
