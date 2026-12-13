import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';

/// Builds and caches the true 3D multi-part jewelry CAD mesh of the
/// **Mystique Crown** (`mystique.png`):
/// - Hollow solid 360° pale champagne-gold & silver-platinum milgrain circlet
///   studded with alternating faceted round amethysts (`amethystPurple`) and
///   luminous sky-blue rainbow moonstone cabochons (`moonstoneOpal`)
/// - Grand front Gothic ogee lancet arch (`0°`) framing an upright Pear-Cut
///   Faceted Hero Amethyst (`addTeardropGemMount`) ringed by filigree, four
///   compass amethyst points, sky-blue cabochons, and an upper oval moonstone
/// - Signature Summit Champagne Crescent Moon cradling a faceted 4-Pointed
///   Celestial Star above double-volute apex scrolls (`0°, y = +0.63`)
/// - Complete 360° alternating filigree gothic crownlet peaks: inner scrollwork
///   spires tipped with oval moonstones (`±37°, ±143°`) and cardinal/temple
///   ogee arches holding hero oval amethysts & marquise finials (`±60°, ±102°, 180°`).
class Mystique3dModel {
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
    const double botY = -0.37;
    const double topY = -0.17;

    // ── 1. Hollow Solid 360° Milgrain Champagne-Platinum Circlet Band ───────
    final bandRings = <List<int>>[];
    const int profPts = 12;
    for (int i = 0; i <= ringSegs; i++) {
      final theta = -math.pi + (math.pi * 2.0 * i / ringSegs);
      final midLow = ui.lerpDouble(botY, topY, 0.16)!;
      final midHi = ui.lerpDouble(botY, topY, 0.84)!;
      final rChannel = rOut - 0.014;
      final rLip = rOut + 0.007;
      final rRim = rOut + 0.002;

      final profile = <(double, double, double, double, CrownMaterial3d, double)>[
        (rIn + 0.015, topY + 0.006, 0.25, 0.96, CrownMaterial3d.champagneGold, 0.92),
        (rRim, topY + 0.013, 0.55, 0.84, CrownMaterial3d.champagneGold, 1.00),
        (rLip, topY - 0.019, 0.98, 0.18, CrownMaterial3d.champagneGold, 0.98),
        (rLip - 0.010, midHi, 0.96, -0.25, CrownMaterial3d.champagneRecessed, 0.70),
        (rChannel, midHi - 0.012, 0.99, 0.02, CrownMaterial3d.champagneRecessed, 0.65),
        (rChannel, midLow + 0.012, 0.99, -0.02, CrownMaterial3d.champagneRecessed, 0.64),
        (rLip - 0.010, midLow, 0.96, 0.25, CrownMaterial3d.champagneRecessed, 0.70),
        (rLip, botY + 0.019, 0.98, -0.18, CrownMaterial3d.champagneGold, 0.92),
        (rRim, botY - 0.012, 0.55, -0.84, CrownMaterial3d.champagneGold, 0.78),
        (rIn + 0.015, botY - 0.005, 0.25, -0.96, CrownMaterial3d.champagneRecessed, 0.50),
        (rIn, botY + 0.025, -0.99, -0.05, CrownMaterial3d.champagneRecessed, 0.34),
        (rIn, topY - 0.025, -0.99, 0.05, CrownMaterial3d.champagneRecessed, 0.42),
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

    // 360° Fine Milgrain Beaded Borders + S-Scroll Channel & Alternating Amethyst / Moonstones
    const double bandMidY = (botY + topY) * 0.5;
    const int milgrainCount = 44;
    for (int m = 0; m < milgrainCount; m++) {
      final th = (math.pi * 2.0 * m / milgrainCount);
      for (final yRim in [topY - 0.004, botY + 0.004]) {
        b.addSphere(
          center: _cyl(rOut + 0.011, th, yRim),
          radius: 0.013,
          stacks: 3,
          slices: 5,
          material: CrownMaterial3d.champagneGold,
          layerBias: 0.0045,
        );
      }
    }

    const int bandGems = 16; // 8 amethysts alternating cleanly with 8 milky-blue moonstones!
    for (int i = 0; i < bandGems; i++) {
      final th = (math.pi * 2.0 * i / bandGems);
      final isAmethyst = i.isEven;
      if (isAmethyst) {
        b.addFacetedGemstone(
          center: _cyl(rOut + 0.010, th, bandMidY),
          normal: _cylNormal(th),
          upAxis: const Vec3(0, 1, 0),
          radiusX: 0.044,
          radiusY: 0.044,
          height: 0.026,
          material: CrownMaterial3d.amethystPurple,
          facets: 10,
          bezelMaterial: CrownMaterial3d.champagneGold,
          layerBias: 0.0048,
        );
      } else {
        b.addCabochonGemstone(
          center: _cyl(rOut + 0.010, th, bandMidY),
          normal: _cylNormal(th),
          upAxis: const Vec3(0, 1, 0),
          radiusX: 0.040,
          radiusY: 0.040,
          height: 0.026,
          material: CrownMaterial3d.moonstoneOpal,
          stacks: 4,
          slices: 10,
          bezelMaterial: CrownMaterial3d.champagneGold,
          layerBias: 0.0048,
        );
      }

      // Graceful double C-scrolls in recessed band channel between gemstones
      final sTh = th + (math.pi / bandGems);
      for (final dir in [-1.0, 1.0]) {
        b.addSmoothTube(
          controlPoints: [
            _cyl(rOut + 0.004, sTh - dir * 0.08, bandMidY - 0.012),
            _cyl(rOut + 0.007, sTh - dir * 0.04, bandMidY - 0.032),
            _cyl(rOut + 0.008, sTh, bandMidY),
            _cyl(rOut + 0.007, sTh + dir * 0.04, bandMidY + 0.032),
            _cyl(rOut + 0.004, sTh + dir * 0.08, bandMidY + 0.012),
          ],
          controlRadii: const [0.007, 0.009, 0.009, 0.009, 0.007],
          subdivs: 2,
          sides: 5,
          material: CrownMaterial3d.champagneGold,
          layerBias: 0.0032,
        );
      }
    }

    // ── 2. Center Hero Ogee Lancet Crest, Upright Pear Amethyst & Crescent Moon
    {
      const double rFront = rOut + 0.004;
      // Double-beaded outer Gothic Ogee Arch rising cleanly from (±26°, -0.17) to Summit (±3°, +0.46)
      for (final side in [-1.0, 1.0]) {
        b.addSmoothTube(
          controlPoints: [
            _cyl(rFront, side * 0.44, -0.17),
            _cyl(rFront - 0.01, side * 0.42, 0.06),
            _cyl(rFront - 0.035, side * 0.28, 0.24),
            _cyl(rFront - 0.060, side * 0.07, 0.38),
            _cyl(rFront - 0.070, side * 0.03, 0.47),
          ],
          controlRadii: const [0.018, 0.019, 0.017, 0.015, 0.014],
          subdivs: 3,
          sides: 6,
          material: CrownMaterial3d.champagneGold,
          layerBias: 0.0055,
        );
        // Smooth circular champagne double-volute apex curl cradling Crescent pedestal (`y = +0.46`)
        b.addSmoothTube(
          controlPoints: [
            _cyl(rFront - 0.070, side * 0.03, 0.47),
            _cyl(rFront - 0.068, side * 0.08, 0.505),
            _cyl(rFront - 0.066, side * 0.14, 0.475),
            _cyl(rFront - 0.066, side * 0.13, 0.425),
            _cyl(rFront - 0.065, side * 0.085, 0.435),
          ],
          controlRadii: const [0.012, 0.012, 0.011, 0.010, 0.008],
          subdivs: 2,
          sides: 5,
          material: CrownMaterial3d.champagneGold,
          layerBias: 0.0058,
        );

        // Enclosed Baroque C-Scroll Lattice bridging Hero Pear bezel to Outer Ogee Arch
        b.addSmoothTube(
          controlPoints: [
            _cyl(rFront - 0.004, side * 0.15, -0.14),
            _cyl(rFront - 0.006, side * 0.29, -0.07),
            _cyl(rFront - 0.015, side * 0.30, 0.07),
            _cyl(rFront - 0.026, side * 0.20, 0.15),
            _cyl(rFront - 0.024, side * 0.13, 0.08),
          ],
          controlRadii: const [0.011, 0.013, 0.012, 0.010, 0.009],
          subdivs: 3,
          sides: 5,
          material: CrownMaterial3d.champagneRecessed,
          layerBias: 0.0045,
        );
        // Anchor round Sky-Blue Moonstone Cabochon on front ogee corner joint (±25°, y = -0.08)
        b.addCabochonGemstone(
          center: _cyl(rFront + 0.014, side * 0.43, -0.08),
          normal: _cylNormal(side * 0.43),
          upAxis: const Vec3(0, 1, 0),
          radiusX: 0.032,
          radiusY: 0.032,
          height: 0.022,
          material: CrownMaterial3d.moonstoneOpal,
          stacks: 3,
          slices: 10,
          bezelMaterial: CrownMaterial3d.champagneGold,
          layerBias: 0.0064,
        );
      }

      // Upright Faceted Pear-Cut Hero Amethyst (`0°, y = +0.02`) in Champagne Bezel
      final heroPearPos = _cyl(rFront + 0.005, 0.0, 0.02);
      final heroPearNrm = _cylNormal(0.0, 0.06);
      b.addTeardropGemMount(
        center: heroPearPos,
        normal: heroPearNrm,
        upAxis: const Vec3(0, 1, 0), // classic UPWARD-pointing pear tip!
        radiusX: 0.118,
        heightUp: 0.175,
        heightDown: 0.112,
        depthHalf: 0.048,
        material: CrownMaterial3d.amethystPurple,
        haloBeads: 16,
        bezelMaterial: CrownMaterial3d.champagneGold,
        haloMaterial: CrownMaterial3d.champagneGold,
        layerBias: 0.0068,
      );
      // Support pedestal welding Hero Pear base cleanly to upper circlet rim (`y = -0.17`)
      b.addSweptTube(
        points: [
          _cyl(rFront + 0.002, 0.0, -0.18),
          _cyl(rFront + 0.004, 0.0, -0.08),
        ],
        radii: const [0.022, 0.018],
        sides: 6,
        material: CrownMaterial3d.champagneGold,
        layerBias: 0.0052,
      );

      // 4 Compass Amethyst Studs + 2 Upper Sky-Blue Cabochons framing Hero Pear (`mystique_center_zoom`)
      for (final off in [
        (0.0, -0.125, CrownMaterial3d.amethystPurple, 0.022, 0.026),
        (0.0, 0.215, CrownMaterial3d.amethystPurple, 0.022, 0.026),
        (-0.145, 0.00, CrownMaterial3d.amethystPurple, 0.026, 0.018),
        (0.145, 0.00, CrownMaterial3d.amethystPurple, 0.026, 0.018),
        (-0.105, 0.135, CrownMaterial3d.moonstoneOpal, 0.018, 0.018),
        (0.105, 0.135, CrownMaterial3d.moonstoneOpal, 0.018, 0.018),
      ]) {
        b.addFacetedGemstone(
          center: heroPearPos + Vec3(off.$1, off.$2 - 0.02, 0.010),
          normal: heroPearNrm,
          upAxis: const Vec3(0, 1, 0),
          radiusX: off.$4,
          radiusY: off.$5,
          height: 0.018,
          material: off.$3,
          facets: 6,
          bezelMaterial: CrownMaterial3d.champagneGold,
          layerBias: 0.0074,
          addSparkle: false,
        );
      }

      // Upper Oval Milky-Blue Moonstone nestled under Apex Ogee Window (`0°, y = +0.295`) — double-sided!
      final upperMoonPos = _cyl(rFront - 0.042, 0.0, 0.295);
      final upperMoonNrm = _cylNormal(0.0, 0.14);
      b.addCabochonGemstone(
        center: upperMoonPos + upperMoonNrm * 0.004,
        normal: upperMoonNrm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.044,
        radiusY: 0.064,
        height: 0.032,
        material: CrownMaterial3d.moonstoneOpal,
        stacks: 4,
        slices: 12,
        bezelMaterial: CrownMaterial3d.champagneGold,
        layerBias: 0.0070,
      );
      b.addCabochonGemstone(
        center: upperMoonPos - upperMoonNrm * 0.004,
        normal: -upperMoonNrm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.038,
        radiusY: 0.056,
        height: 0.020,
        material: CrownMaterial3d.champagneGold,
        stacks: 3,
        slices: 10,
        bezelMaterial: CrownMaterial3d.champagneGold,
        layerBias: 0.0062,
        addSparkle: false,
      );
      b.addSweptTube(
        points: [
          _cyl(rFront - 0.030, 0.0, 0.20),
          _cyl(rFront - 0.045, 0.0, 0.37),
          _cyl(rFront - 0.070, 0.0, 0.47),
        ],
        radii: const [0.012, 0.014, 0.018],
        sides: 6,
        material: CrownMaterial3d.champagneGold,
        layerBias: 0.0056,
      );

      // Iconic Summit Waxing Crescent Moon + 4-Pointed Star Emblem (`0°, y = +0.63`)
      const double summitR = rFront - 0.070;
      b.addSweptTube(
        points: [
          _cyl(summitR, 0.0, 0.45),
          _cyl(summitR, 0.0, 0.51),
        ],
        radii: const [0.022, 0.018],
        sides: 6,
        material: CrownMaterial3d.champagneGold,
        layerBias: 0.006,
      );

      // Sculpted Champagne Crescent Moon opening smoothly toward upper-right (`+x`)
      final crescentCenter = _cyl(summitR, 0.0, 0.63);
      final moonPts = <Vec3>[];
      final moonRads = <double>[];
      const int moonSegs = 14;
      const double moonR = 0.125;
      for (int k = 0; k <= moonSegs; k++) {
        final t = k / moonSegs;
        // Spine at upper-left (`-0.24 rad`), upper horn at `~11 o'clock`, lower horn at `~4 o'clock`
        final ang = -0.35 + (t * 1.48 - 0.74) * math.pi;
        final cx = -math.cos(ang) * moonR;
        final cy = math.sin(ang) * moonR;
        moonPts.add(crescentCenter + Vec3(cx * 0.92, cy, 0.0));
        moonRads.add(0.004 + 0.032 * math.sin(t * math.pi));
      }
      b.addSweptTube(
        points: moonPts,
        radii: moonRads,
        sides: 8,
        material: CrownMaterial3d.champagneGold,
        layerBias: 0.0065,
      );

      // 4-Pointed Celestial North Star cradled neatly inside the Crescent Opening (`x = +0.055, y = 0.64`)
      final starCenter = crescentCenter + const Vec3(0.052, 0.012, 0.0);
      b.addStarburst3d(
        center: starCenter,
        normal: _cylNormal(0.0, 0.04),
        upAxis: const Vec3(0, 1, 0),
        rayCount: 4,
        outerRadius: 0.072,
        altOuterRadius: 0.068,
        innerRadius: 0.020,
        depthHalf: 0.024,
        primaryMaterial: CrownMaterial3d.champagneGold,
        centerBossMaterial: CrownMaterial3d.silverPlatinum,
        bossRadius: 0.016,
        layerBias: 0.007,
        addCenterSparkle: true,
      );
      // Subtle filigree tie-bar anchoring Star securely to the Crescent lower horn so it never floats
      b.addSweptTube(
        points: [
          moonPts[3],
          starCenter,
        ],
        radii: const [0.007, 0.006],
        sides: 5,
        material: CrownMaterial3d.champagneRecessed,
        layerBias: 0.0045,
      );
    }

    // ── 3. Full 360° Alternating Gothic Cathedral Spires & Temple Arches ───
    // Inner Sky-Moonstone Finial Spires at `±37°` & `±143°` (`4` spires)
    for (final spireTh in [-0.645, 0.645, -2.50, 2.50]) {
      final spireTip = _cyl(rOut - 0.015, spireTh, 0.36);
      // Vertical structural spire spine post welding all 3 inner gems tightly to the band!
      b.addSweptTube(
        points: [
          _cyl(rOut + 0.004, spireTh, -0.17),
          _cyl(rOut + 0.004, spireTh, 0.13),
          spireTip,
        ],
        radii: const [0.014, 0.012, 0.011],
        sides: 6,
        material: CrownMaterial3d.champagneGold,
        layerBias: 0.0046,
      );
      for (final dir in [-1.0, 1.0]) {
        b.addSmoothTube(
          controlPoints: [
            _cyl(rOut + 0.008, spireTh + dir * 0.21, -0.17),
            _cyl(rOut + 0.006, spireTh + dir * 0.16, 0.04),
            _cyl(rOut - 0.004, spireTh + dir * 0.08, 0.22),
            spireTip,
          ],
          controlRadii: const [0.015, 0.015, 0.014, 0.012],
          subdivs: 2,
          sides: 6,
          material: CrownMaterial3d.champagneGold,
          layerBias: 0.0048,
        );
        // Enclosed scroll trefoil interior touching central vertical spine
        b.addSmoothTube(
          controlPoints: [
            _cyl(rOut + 0.004, spireTh + dir * 0.02, 0.00),
            _cyl(rOut + 0.004, spireTh + dir * 0.13, 0.07),
            _cyl(rOut + 0.002, spireTh + dir * 0.11, 0.16),
            _cyl(rOut, spireTh + dir * 0.02, 0.18),
          ],
          controlRadii: const [0.009, 0.010, 0.009, 0.008],
          subdivs: 2,
          sides: 5,
          material: CrownMaterial3d.champagneRecessed,
          layerBias: 0.0042,
        );
      }
      // Double-sided Oval Amethyst mid-spire (`y = +0.13`), Round Amethyst (`y = +0.245`) & Moonstone Finial (`y = +0.365`)
      final spN = _cylNormal(spireTh);
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.008, spireTh, 0.13),
        normal: spN,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.026,
        radiusY: 0.042,
        height: 0.022,
        material: CrownMaterial3d.amethystPurple,
        facets: 8,
        marquisePointed: true,
        bezelMaterial: CrownMaterial3d.champagneGold,
        layerBias: 0.0056,
      );
      b.addFacetedGemstone(
        center: _cyl(rOut - 0.002, spireTh, 0.13),
        normal: -spN,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.022,
        radiusY: 0.036,
        height: 0.014,
        material: CrownMaterial3d.champagneGold,
        facets: 8,
        marquisePointed: true,
        bezelMaterial: CrownMaterial3d.champagneGold,
        layerBias: 0.0050,
        addSparkle: false,
      );
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.002, spireTh, 0.245),
        normal: spN,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.018,
        radiusY: 0.018,
        height: 0.014,
        material: CrownMaterial3d.amethystPurple,
        facets: 6,
        bezelMaterial: CrownMaterial3d.champagneGold,
        layerBias: 0.0056,
        addSparkle: false,
      );
      b.addCabochonGemstone(
        center: _cyl(rOut - 0.006, spireTh, 0.365),
        normal: spN,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.026,
        radiusY: 0.040,
        height: 0.022,
        material: CrownMaterial3d.moonstoneOpal,
        stacks: 3,
        slices: 10,
        bezelMaterial: CrownMaterial3d.champagneGold,
        layerBias: 0.006,
      );
      b.addCabochonGemstone(
        center: _cyl(rOut - 0.016, spireTh, 0.365),
        normal: -spN,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.022,
        radiusY: 0.034,
        height: 0.014,
        material: CrownMaterial3d.champagneGold,
        stacks: 3,
        slices: 8,
        bezelMaterial: CrownMaterial3d.champagneGold,
        layerBias: 0.0054,
        addSparkle: false,
      );
    }

    // Major Cardinal/Temple Hero Oval Amethyst & Pointed Ogee Arches (`±60°, ±104°, 180°`)
    const majorStations = <double>[-1.82, -1.045, 1.045, 1.82, math.pi];
    for (final stTh in majorStations) {
      final archApex = _cyl(rOut - 0.018, stTh, 0.42);
      // Welded center post anchoring oval hero jewel to headband (`-0.17 -> +0.42`)
      b.addSweptTube(
        points: [
          _cyl(rOut + 0.006, stTh, -0.17),
          _cyl(rOut + 0.006, stTh, 0.14),
          archApex,
        ],
        radii: const [0.016, 0.014, 0.012],
        sides: 6,
        material: CrownMaterial3d.champagneGold,
        layerBias: 0.0046,
      );
      for (final dir in [-1.0, 1.0]) {
        b.addSmoothTube(
          controlPoints: [
            _cyl(rOut + 0.010, stTh + dir * 0.28, -0.17),
            _cyl(rOut + 0.008, stTh + dir * 0.24, 0.06),
            _cyl(rOut, stTh + dir * 0.13, 0.25),
            archApex,
          ],
          controlRadii: const [0.016, 0.017, 0.015, 0.013],
          subdivs: 3,
          sides: 6,
          material: CrownMaterial3d.champagneGold,
          layerBias: 0.0052,
        );
        // C-scroll interior filigree anchored tightly between bezel ring and base
        b.addSmoothTube(
          controlPoints: [
            _cyl(rOut + 0.006, stTh + dir * 0.08, -0.14),
            _cyl(rOut + 0.010, stTh + dir * 0.20, -0.04),
            _cyl(rOut + 0.008, stTh + dir * 0.14, 0.11),
            _cyl(rOut + 0.006, stTh + dir * 0.04, 0.09),
          ],
          controlRadii: const [0.010, 0.012, 0.010, 0.008],
          subdivs: 2,
          sides: 5,
          material: CrownMaterial3d.champagneRecessed,
          layerBias: 0.0046,
        );
        // Sky-blue moonstone studs flanking upper shoulders (`y = +0.16` & `-0.08`)
        b.addCabochonGemstone(
          center: _cyl(rOut + 0.010, stTh + dir * 0.17, 0.16),
          normal: _cylNormal(stTh + dir * 0.17),
          upAxis: const Vec3(0, 1, 0),
          radiusX: 0.024,
          radiusY: 0.024,
          height: 0.018,
          material: CrownMaterial3d.moonstoneOpal,
          stacks: 3,
          slices: 8,
          bezelMaterial: CrownMaterial3d.champagneGold,
          layerBias: 0.006,
          addSparkle: false,
        );
      }

      // Temple Hero Pointed Oval Faceted Amethyst (`y = +0.01`) + Champagne Backplate
      final stNrm = _cylNormal(stTh);
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.014, stTh, 0.01),
        normal: stNrm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.060,
        radiusY: 0.098,
        height: 0.040,
        material: CrownMaterial3d.amethystPurple,
        facets: 10,
        marquisePointed: true,
        paveBeads: 12,
        bezelMaterial: CrownMaterial3d.champagneGold,
        paveMaterial: CrownMaterial3d.champagneGold,
        layerBias: 0.0064,
      );
      b.addFacetedGemstone(
        center: _cyl(rOut - 0.004, stTh, 0.01),
        normal: -stNrm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.052,
        radiusY: 0.086,
        height: 0.020,
        material: CrownMaterial3d.champagneGold,
        facets: 8,
        marquisePointed: true,
        bezelMaterial: CrownMaterial3d.champagneGold,
        layerBias: 0.0056,
        addSparkle: false,
      );

      // Spire-Tip Pointed Oval Amethyst Finial (`y = +0.34`) + Backplate
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.002, stTh, 0.34),
        normal: stNrm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.032,
        radiusY: 0.056,
        height: 0.026,
        material: CrownMaterial3d.amethystPurple,
        facets: 8,
        marquisePointed: true,
        bezelMaterial: CrownMaterial3d.champagneGold,
        layerBias: 0.0064,
      );
      b.addFacetedGemstone(
        center: _cyl(rOut - 0.012, stTh, 0.34),
        normal: -stNrm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.026,
        radiusY: 0.048,
        height: 0.014,
        material: CrownMaterial3d.champagneGold,
        facets: 8,
        marquisePointed: true,
        bezelMaterial: CrownMaterial3d.champagneGold,
        layerBias: 0.0058,
        addSparkle: false,
      );
      b.addSphere(
        center: archApex + const Vec3(0, 0.022, 0),
        radius: 0.022,
        stacks: 3,
        slices: 5,
        material: CrownMaterial3d.champagneGold,
        layerBias: 0.0062,
      );
    }

    final mesh = b.build();
    assert(
      mesh.vertexCount < 65535,
      'Mystique3dModel vertexCount (${mesh.vertexCount}) exceeds Uint16 limit 65535',
    );
    return mesh;
  }
}

/// CustomPainter rendering the true 3D Mystique crown model with full yaw,
/// pitch, zoom, champagne-platinum filigree, upright pear & oval amethysts,
/// rainbow moonstones, summit crescent-and-star emblem & wireframe toggle.
class Mystique3dCrownPainter extends CustomPainter {
  final double yaw;
  final double pitch;
  final Color glowColor;
  final bool enableShadow;
  final double zoom;
  final bool wireframeOverlay;

  const Mystique3dCrownPainter({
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
      mesh: Mystique3dModel.mesh,
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }

  @override
  bool shouldRepaint(covariant Mystique3dCrownPainter old) =>
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.glowColor != glowColor ||
      old.enableShadow != enableShadow ||
      old.zoom != zoom ||
      old.wireframeOverlay != wireframeOverlay;
}
