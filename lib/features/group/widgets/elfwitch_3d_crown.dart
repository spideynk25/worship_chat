import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';

/// Builds and caches the true 3D multi-part jewelry CAD mesh of the
/// **Elfwitch Crown** (`elfwitch.png`):
/// - Hollow solid 360° antique bronze-gold circlet studded with step-cut amethysts
///   separated by columns of dark charcoal-grey Tahitian pearls (`tahitianPearl`)
///   and intertwined pale-silver & bronze-gold thorny twigs
/// - Central faceted Magenta Geode Heart (`magentaGeode`, `addHeartGemstone`)
///   rimmed with a jagged ring of raw amethyst crystal points (`addQuartzCrystalPrism`)
///   and crowned cleanly in its cleft by an inverted diamond-haloed amethyst pear
/// - Braided gnarled gold woodland branches rising from behind the pear diamond to
///   cradle a towering 14-ray frosted silver celestial starburst (`silverPlatinum`)
/// - Flanking and temple clusters of terminated hexagonal purple amethyst spires,
///   fresh lime-green Peridot crystals & cushion gems (`peridotGreen`), and
///   bifurcating golden woodland antler peaks wrapping cleanly across 360°.
class Elfwitch3dModel {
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
    const double botY = -0.38;
    const double topY = -0.17;

    // ── 1. Hollow Solid 360° Antique Bark-Gold Circlet Band ────────────────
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
        (rIn + 0.015, topY + 0.006, 0.25, 0.96, CrownMaterial3d.goldPolished, 0.92),
        (rRim, topY + 0.013, 0.55, 0.84, CrownMaterial3d.goldPolished, 1.00),
        (rLip, topY - 0.019, 0.98, 0.18, CrownMaterial3d.goldPolished, 0.98),
        (rLip - 0.010, midHi, 0.96, -0.25, CrownMaterial3d.goldRecessed, 0.70),
        (rChannel, midHi - 0.012, 0.99, 0.02, CrownMaterial3d.goldRecessed, 0.65),
        (rChannel, midLow + 0.012, 0.99, -0.02, CrownMaterial3d.goldRecessed, 0.64),
        (rLip - 0.010, midLow, 0.96, 0.25, CrownMaterial3d.goldRecessed, 0.70),
        (rLip, botY + 0.019, 0.98, -0.18, CrownMaterial3d.goldPolished, 0.92),
        (rRim, botY - 0.012, 0.55, -0.84, CrownMaterial3d.goldPolished, 0.78),
        (rIn + 0.015, botY - 0.005, 0.25, -0.96, CrownMaterial3d.goldRecessed, 0.50),
        (rIn, botY + 0.025, -0.99, -0.05, CrownMaterial3d.goldRecessed, 0.34),
        (rIn, topY - 0.025, -0.99, 0.05, CrownMaterial3d.goldRecessed, 0.42),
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

    // Cushion Step-Cut Amethysts & Twin Dark Charcoal-Grey Tahitian Pearls (`10` stations)
    const double bandMidY = (botY + topY) * 0.5;
    for (int i = 0; i < 10; i++) {
      final th = -math.pi + (math.pi * 2.0 * i / 10);
      // Center 0° band bay sits directly beneath the Geode Heart so hosts a single dark pearl
      if (i != 5) {
        final isRearCard = i == 0;
        b.addOctagonStepGem(
          center: _cyl(rOut + 0.010, th, bandMidY),
          normal: _cylNormal(th),
          upAxis: const Vec3(0, 1, 0),
          halfW: isRearCard ? 0.068 : 0.054,
          halfH: isRearCard ? 0.050 : 0.042,
          height: 0.032,
          material: CrownMaterial3d.amethystPurple,
          layerBias: 0.004,
        );
      }

      final divTh = th + (math.pi / 10);
      for (final yOff in [-0.040, 0.040]) {
        b.addSphere(
          center: _cyl(rOut + 0.015, divTh, bandMidY + yOff),
          radius: 0.032,
          stacks: 4,
          slices: 6,
          material: CrownMaterial3d.tahitianPearl,
          layerBias: 0.0045,
        );
      }
    }

    // Center bottom Tahitian grey pearl tucked cleanly beneath the Geode Heart
    b.addSphere(
      center: _cyl(rOut + 0.018, 0.0, -0.34),
      radius: 0.028,
      stacks: 4,
      slices: 6,
      material: CrownMaterial3d.tahitianPearl,
      layerBias: 0.006,
    );

    // Interwoven silver & bark-gold thorny vine twigs wrapping along upper gallery rim
    for (final side in [-1.0, 1.0]) {
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.020, side * 0.05, -0.35),
          _cyl(rOut + 0.018, side * 0.14, -0.22),
          _cyl(rOut + 0.015, side * 0.09, -0.09),
        ],
        controlRadii: const [0.011, 0.012, 0.006],
        subdivs: 2,
        sides: 5,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0066,
      );
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.014, side * 0.36, -0.17),
          _cyl(rOut + 0.018, side * 0.54, -0.09),
          _cyl(rOut + 0.017, side * 0.74, -0.16),
          _cyl(rOut + 0.015, side * 0.94, -0.11),
        ],
        controlRadii: const [0.008, 0.010, 0.009, 0.007],
        subdivs: 3,
        sides: 5,
        material: CrownMaterial3d.silverPlatinum,
        layerBias: 0.0052,
      );
    }

    // ── 2. Central Magenta Geode Heart, Druzy Ring & Diamond-Halo Pear ──────
    {
      final heartPos = _cyl(rOut + 0.018, 0.0, -0.02);
      final heartNrm = _cylNormal(0.0, 0.04);

      // Core Vivid Magenta-Violet Heart Crystal + Double-Sided Backplate
      b.addHeartGemstone(
        center: heartPos,
        normal: heartNrm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.148,
        radiusY: 0.155,
        height: 0.068,
        material: CrownMaterial3d.magentaGeode,
        withBezel: false,
        haloBeads: 0,
        layerBias: 0.0068,
      );
      b.addHeartGemstone(
        center: heartPos - heartNrm * 0.012,
        normal: -heartNrm,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.140,
        radiusY: 0.148,
        height: 0.032,
        material: CrownMaterial3d.goldRecessed,
        withBezel: true,
        haloBeads: 0,
        layerBias: 0.0052,
      );

      // Jagged Druzy Quartz Crystal Seam surrounding the Geode Heart (leaving cleft clear!)
      const int druzyCount = 16;
      for (int i = 0; i < druzyCount; i++) {
        // Leave top cleft open so diamond-haloed Pear Amethyst nests cleanly without overlap
        if (i <= 1 || i == druzyCount - 1) continue;
        final a = (math.pi * 2.0 * i / druzyCount);
        final sa = math.sin(a);
        final rawX = sa * sa * sa;
        final rawY = (13.0 * math.cos(a) -
                5.0 * math.cos(2.0 * a) -
                2.0 * math.cos(3.0 * a) -
                math.cos(4.0 * a)) /
            16.0;
        final px = rawX * 0.162;
        final py = (0.08 + (rawY - 0.08) * 1.06) * 0.168;
        final crystalBase = heartPos + Vec3(px, py, -0.015);
        final radDir = Vec3(px * 1.1, py + 0.03, 0.22).normalized();
        b.addQuartzCrystalPrism(
          baseCenter: crystalBase,
          axisDir: radDir,
          radius: 0.023,
          columnLength: 0.044,
          totalLength: 0.076,
          material: i.isEven
              ? CrownMaterial3d.amethystPurple
              : CrownMaterial3d.royalDarkAmethyst,
          layerBias: 0.0058,
        );
      }

      // Inverted Pear-Cut Violet Amethyst in White Diamond Halo (`0°, y = +0.205`)
      final pearPos = _cyl(rOut + 0.022, 0.0, 0.205);
      final pearNorm = _cylNormal(0.0, 0.14);
      b.addTeardropGemMount(
        center: pearPos,
        normal: pearNorm,
        upAxis: const Vec3(0, -1, 0), // tip nestles snugly down into heart cleft
        radiusX: 0.062,
        heightUp: 0.095,
        heightDown: 0.064,
        depthHalf: 0.034,
        material: CrownMaterial3d.amethystPurple,
        haloBeads: 16,
        layerBias: 0.0074,
      );

      // Symmetrical Baroque Vine Filigree C-Scrolls flanking Heart & Pear (`±16°..±38°`)
      for (final side in [-1.0, 1.0]) {
        b.addSmoothTube(
          controlPoints: [
            _cyl(rOut + 0.010, side * 0.18, -0.15),
            _cyl(rOut + 0.014, side * 0.34, -0.10),
            _cyl(rOut + 0.014, side * 0.42, 0.04),
            _cyl(rOut + 0.012, side * 0.32, 0.18),
            _cyl(rOut + 0.008, side * 0.18, 0.22),
          ],
          controlRadii: const [0.013, 0.015, 0.014, 0.012, 0.010],
          subdivs: 3,
          sides: 6,
          material: CrownMaterial3d.goldPolished,
          layerBias: 0.005,
        );
        b.addSmoothTube(
          controlPoints: [
            _cyl(rOut + 0.010, side * 0.44, -0.15),
            _cyl(rOut + 0.012, side * 0.56, -0.02),
            _cyl(rOut + 0.010, side * 0.50, 0.14),
            _cyl(rOut + 0.008, side * 0.36, 0.11),
          ],
          controlRadii: const [0.012, 0.013, 0.011, 0.008],
          subdivs: 2,
          sides: 5,
          material: CrownMaterial3d.goldRecessed,
          layerBias: 0.0044,
        );
      }
    }

    // ── 3. Entwined Bark-Gold Woodland Branch Spire & 14-Ray Silver Starburst
    {
      const double rSpire = 0.80;
      // Frosted Pale-Silver 14-Ray Celestial Starburst (`0°, y = +0.69`)
      final starCenter = _cyl(rSpire, 0.0, 0.69);
      b.addStarburst3d(
        center: starCenter,
        normal: _cylNormal(0.0, 0.04),
        upAxis: const Vec3(0, 1, 0),
        rayCount: 14,
        outerRadius: 0.21,
        altOuterRadius: 0.145,
        innerRadius: 0.055,
        depthHalf: 0.032,
        primaryMaterial: CrownMaterial3d.silverPlatinum,
        centerBossMaterial: CrownMaterial3d.amethystPurple,
        bossRadius: 0.042,
        layerBias: 0.0055,
        addCenterSparkle: true,
      );

      // Organic Braided Woodland Oak Trunks curving closely above Pear into Forked Antler Twigs
      // weaving symmetrically around & into the Silver Starburst (zero disconnected boughs!)
      for (final side in [-1.0, 1.0]) {
        b.addSmoothTube(
          controlPoints: [
            _cyl(rSpire + 0.025, side * 0.14, 0.21),
            _cyl(rSpire + 0.018, side * 0.05, 0.36),
            _cyl(rSpire + 0.014, side * 0.02, 0.48),
            _cyl(rSpire + 0.024, side * 0.13, 0.62),
            _cyl(rSpire + 0.010, side * 0.18, 0.78),
          ],
          controlRadii: const [0.017, 0.020, 0.018, 0.013, 0.006],
          subdivs: 3,
          sides: 6,
          material: CrownMaterial3d.goldPolished,
          layerBias: 0.0062,
        );
        // Secondary twisted twig sprouting from central braided waist up beside the star
        b.addSmoothTube(
          controlPoints: [
            _cyl(rSpire + 0.010, side * 0.03, 0.40),
            _cyl(rSpire - 0.020, -side * 0.04, 0.54),
            _cyl(rSpire - 0.018, -side * 0.10, 0.68),
            _cyl(rSpire - 0.006, -side * 0.11, 0.82),
          ],
          controlRadii: const [0.014, 0.013, 0.010, 0.005],
          subdivs: 3,
          sides: 5,
          material: CrownMaterial3d.goldRecessed,
          layerBias: 0.0058,
        );
        // Welded side vine bridge connecting heart-shoulder C-scroll (`±17°`) cleanly back into trunk!
        b.addSmoothTube(
          controlPoints: [
            _cyl(rOut + 0.010, side * 0.30, 0.18),
            _cyl(rSpire + 0.024, side * 0.22, 0.32),
            _cyl(rSpire + 0.016, side * 0.07, 0.42),
          ],
          controlRadii: const [0.012, 0.012, 0.012],
          subdivs: 2,
          sides: 5,
          material: CrownMaterial3d.goldPolished,
          layerBias: 0.0054,
        );
      }
    }

    // ── 4. Raw Hexagonal Amethyst Crystal Clusters, Peridot Jewels & Antlers
    for (final side in [-1.0, 1.0]) {
      // ALL crystal prisms root firmly inside the solid circlet rim (`y0 = -0.19`) or mounted socket!
      final crystals = <(double th, double y0, double rOff, double axY, double axTh, double axR, double rad, double colLen, double totLen, CrownMaterial3d mat, bool sparkle)>[
        // Inner tall violet crystal spire flanking heart filigree (`±38°`)
        (side * 0.68, -0.19, -0.04, 0.97, side * 0.08, 0.04, 0.046, 0.38, 0.50, CrownMaterial3d.amethystPurple, true),
        // Mid towering hero amethyst crystal spire (`±54°`)
        (side * 0.94, -0.19, -0.05, 0.96, side * 0.14, 0.06, 0.052, 0.46, 0.60, CrownMaterial3d.amethystPurple, true),
        // High Peridot crystal spear tucked snugly beside hero amethyst spire (`±47°`)
        (side * 0.82, -0.18, -0.01, 0.98, side * 0.10, 0.05, 0.034, 0.36, 0.46, CrownMaterial3d.peridotGreen, true),
        // Side mid violet spire (`±70°`)
        (side * 1.22, -0.19, -0.04, 0.94, side * 0.18, 0.07, 0.046, 0.35, 0.46, CrownMaterial3d.royalDarkAmethyst, false),
        // Outer corner amethyst spire (`±86°`)
        (side * 1.50, -0.19, -0.03, 0.90, side * 0.24, 0.09, 0.042, 0.30, 0.41, CrownMaterial3d.amethystPurple, true),
        // Rear crystal clusters (`±126°` and `±162°`) rooted directly into rear band (`y0 = -0.19`)
        (side * 2.20, -0.19, -0.04, 0.95, side * 0.14, 0.05, 0.044, 0.32, 0.43, CrownMaterial3d.amethystPurple, true),
        (side * 2.80, -0.19, -0.04, 0.96, -side * 0.10, 0.04, 0.040, 0.28, 0.38, CrownMaterial3d.royalDarkAmethyst, false),
      ];

      for (final c in crystals) {
        final base = _cyl(rOut + c.$3, c.$1, c.$2);
        final outN = _cylNormal(c.$1);
        final tang = Vec3(math.cos(c.$1), 0, -math.sin(c.$1));
        final dir = (Vec3(0, c.$4, 0) + tang * c.$5 + outN * c.$6).normalized();
        b.addQuartzCrystalPrism(
          baseCenter: base,
          axisDir: dir,
          radius: c.$7,
          columnLength: c.$8,
          totalLength: c.$9,
          material: c.$10,
          addTipSparkle: c.$11,
          layerBias: 0.0035,
        );
        // Gold crystal bezel socket welding each prism smoothly onto the upper rim (`y = -0.17`)
        b.addSphere(
          center: _cyl(rOut + c.$3, c.$1, -0.17),
          radius: c.$7 * 1.18,
          stacks: 3,
          slices: 6,
          material: CrownMaterial3d.goldPolished,
          scale: const Vec3(1.0, 0.65, 1.0),
          layerBias: 0.0042,
        );
      }

      // Fleur-de-lis Scroll & Cushion Peridot stations at Front-Temples (`±56°`) and Rear-Sides (`±135°`)
      for (final periTh in [side * 0.98, side * 2.36]) {
        b.addSweptTube(
          points: [
            _cyl(rOut + 0.010, periTh, -0.18),
            _cyl(rOut + 0.012, periTh, 0.08),
          ],
          radii: const [0.018, 0.012],
          sides: 6,
          material: CrownMaterial3d.goldPolished,
          layerBias: 0.0046,
        );
        for (final dir in [-1.0, 1.0]) {
          b.addSmoothTube(
            controlPoints: [
              _cyl(rOut + 0.006, periTh + dir * 0.04, -0.16),
              _cyl(rOut + 0.014, periTh + dir * 0.12, -0.04),
              _cyl(rOut + 0.015, periTh + dir * 0.09, 0.07),
            ],
            controlRadii: const [0.013, 0.015, 0.011],
            subdivs: 2,
            sides: 6,
            material: CrownMaterial3d.goldPolished,
            layerBias: 0.005,
          );
        }
        b.addOctagonStepGem(
          center: _cyl(rOut + 0.018, periTh, -0.02),
          normal: _cylNormal(periTh),
          upAxis: const Vec3(0, 1, 0),
          halfW: 0.050,
          halfH: 0.052,
          height: 0.032,
          material: CrownMaterial3d.peridotGreen,
          layerBias: 0.0062,
        );
        // Tahitian pearl & small Peridot accent flanking temple scroll (`elfwitch_left_zoom.png`)
        b.addSphere(
          center: _cyl(rOut + 0.020, periTh - side * 0.14, -0.10),
          radius: 0.026,
          stacks: 3,
          slices: 5,
          material: CrownMaterial3d.tahitianPearl,
          layerBias: 0.0064,
        );
      }

      // Outer Temple Peridot Cushion (`±80°, y = -0.06`) + Bifurcating Gnarled Gold Antler Peak (`±76°, y -> +0.48`)
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.022, side * 1.40, -0.06),
        normal: _cylNormal(side * 1.40),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.042,
        radiusY: 0.046,
        height: 0.030,
        material: CrownMaterial3d.peridotGreen,
        facets: 8,
        layerBias: 0.0064,
      );
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.010, side * 1.32, -0.17),
          _cyl(rOut + 0.016, side * 1.38, 0.06),
          _cyl(rOut + 0.018, side * 1.36, 0.28),
          _cyl(rOut + 0.014, side * 1.40, 0.46),
        ],
        controlRadii: const [0.017, 0.018, 0.014, 0.007],
        subdivs: 3,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.0056,
      );
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.016, side * 1.38, 0.16),
          _cyl(rOut + 0.020, side * 1.24, 0.30),
          _cyl(rOut + 0.014, side * 1.26, 0.42),
        ],
        controlRadii: const [0.013, 0.011, 0.005],
        subdivs: 2,
        sides: 5,
        material: CrownMaterial3d.goldRecessed,
        layerBias: 0.0054,
      );
      // Small faceted Peridot tip jewel nested snugly in antler fork (`±72°, y = +0.28`)
      b.addFacetedGemstone(
        center: _cyl(rOut + 0.018, side * 1.25, 0.28),
        normal: _cylNormal(side * 1.25),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.024,
        radiusY: 0.042,
        height: 0.022,
        material: CrownMaterial3d.peridotGreen,
        facets: 8,
        marquisePointed: true,
        layerBias: 0.0062,
      );
    }

    // Rear 180° Center Peridot Fleur-de-lis Medallion & Rooted Crystal Spire (`180°`)
    for (final dir in [-1.0, 1.0]) {
      b.addSmoothTube(
        controlPoints: [
          _cyl(rOut + 0.006, math.pi + dir * 0.04, -0.16),
          _cyl(rOut + 0.014, math.pi + dir * 0.14, -0.04),
          _cyl(rOut + 0.015, math.pi + dir * 0.10, 0.08),
        ],
        controlRadii: const [0.013, 0.015, 0.011],
        subdivs: 2,
        sides: 6,
        material: CrownMaterial3d.goldPolished,
        layerBias: 0.005,
      );
    }
    b.addOctagonStepGem(
      center: _cyl(rOut + 0.016, math.pi, -0.02),
      normal: _cylNormal(math.pi),
      upAxis: const Vec3(0, 1, 0),
      halfW: 0.052,
      halfH: 0.056,
      height: 0.032,
      material: CrownMaterial3d.peridotGreen,
      layerBias: 0.006,
    );
    b.addQuartzCrystalPrism(
      baseCenter: _cyl(rOut - 0.04, math.pi, -0.19),
      axisDir: _cylNormal(math.pi, 14.0),
      radius: 0.046,
      columnLength: 0.42,
      totalLength: 0.56,
      material: CrownMaterial3d.amethystPurple,
      addTipSparkle: true,
      layerBias: 0.005,
    );

    final mesh = b.build();
    assert(
      mesh.vertexCount < 65535,
      'Elfwitch3dModel vertexCount (${mesh.vertexCount}) exceeds Uint16 limit 65535',
    );
    return mesh;
  }
}

/// CustomPainter rendering the true 3D Elfwitch crown model with full yaw,
/// pitch, zoom, geode amethyst heart, raw amethyst & peridot crystal spires,
/// Tahitian grey pearls, braided gold twigs & wireframe toggle.
class Elfwitch3dCrownPainter extends CustomPainter {
  final double yaw;
  final double pitch;
  final Color glowColor;
  final bool enableShadow;
  final double zoom;
  final bool wireframeOverlay;

  const Elfwitch3dCrownPainter({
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
      mesh: Elfwitch3dModel.mesh,
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
    );
  }

  @override
  bool shouldRepaint(covariant Elfwitch3dCrownPainter old) =>
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.glowColor != glowColor ||
      old.enableShadow != enableShadow ||
      old.zoom != zoom ||
      old.wireframeOverlay != wireframeOverlay;
}
