import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';

/// Material classes supported by the 3D crown vertex shader & rasterizer.
enum CrownMaterial3d {
  goldPolished,
  goldRecessed,
  pearl,
  skySapphire,
  citrineGold,
  emeraldGreen,
  rubyPink,
  amethystPurple,
  sapphireBlue,
  aquaBlue,
  garnetRed,
  crystalBriolette,
  enamelBlossom,
  silverPlatinum,
  opalRainbow,
  fireLabradorite,
  peridotGreen,
  fireOpal,
  moonstoneOpal,
  darkGunmetal,
  darkVioletEnamel,
  royalDarkAmethyst,
  royalCrimsonRuby,
  crimsonVelvet,
  diamondWhite,
  tahitianPearl,
  magentaGeode,
  champagneGold,
  champagneRecessed,
  roseGold,
  roseGoldRecessed,
  plumEnamel,
  blushRoseSilver,
  blushRoseRecessed,
  orchidCrystal,
  petalPink,
  obsidianOnyx,
}

/// Immutable 3D vector helper used during mesh sculpting.
class Vec3 {
  final double x;
  final double y;
  final double z;

  const Vec3(this.x, this.y, this.z);

  Vec3 operator +(Vec3 o) => Vec3(x + o.x, y + o.y, z + o.z);
  Vec3 operator -(Vec3 o) => Vec3(x - o.x, y - o.y, z - o.z);
  Vec3 operator *(double s) => Vec3(x * s, y * s, z * s);
  Vec3 operator -() => Vec3(-x, -y, -z);

  double dot(Vec3 o) => x * o.x + y * o.y + z * o.z;

  Vec3 cross(Vec3 o) => Vec3(
        y * o.z - z * o.y,
        z * o.x - x * o.z,
        x * o.y - y * o.x,
      );

  double get lengthSq => x * x + y * y + z * z;
  double get length => math.sqrt(lengthSq);

  Vec3 normalized([Vec3 fallback = const Vec3(0, 1, 0)]) {
    final len = length;
    if (len < 1e-8) return fallback;
    final inv = 1.0 / len;
    return Vec3(x * inv, y * inv, z * inv);
  }
}

/// Static baked 3D mesh asset ready for zero-allocation per-frame rendering.
class CrownMesh3dData {
  final Float32List positions; // 3 * vertexCount
  final Float32List normals; // 3 * vertexCount
  final Float32List ao; // vertexCount
  final Uint8List vertexMaterials; // vertexCount
  final Uint16List indices; // 3 * triCount
  final Float32List triLayerBias; // triCount
  final Uint8List triDoubleSided; // triCount (0 = backface cull, 1 = double-sided)
  final Float32List sparklePoints; // 3 * sparkleCount (optional gem centers)
  final Int32List sparkleColors; // sparkleCount

  final int vertexCount;
  final int triCount;
  final int sparkleCount;

  const CrownMesh3dData({
    required this.positions,
    required this.normals,
    required this.ao,
    required this.vertexMaterials,
    required this.indices,
    required this.triLayerBias,
    required this.triDoubleSided,
    required this.sparklePoints,
    required this.sparkleColors,
    required this.vertexCount,
    required this.triCount,
    required this.sparkleCount,
  });
}

/// Builder for sculpting smooth, watertight 3D jewelry meshes (bands, filigree
/// tubes, curved wings, multi-tier petals, pearls, and flat-faceted gemstones).
class MeshBuilder3d {
  final List<double> _pos = <double>[];
  final List<double> _norm = <double>[];
  final List<double> _ao = <double>[];
  final List<int> _mat = <int>[];
  final List<int> _idx = <int>[];
  final List<double> _bias = <double>[];
  final List<int> _doubleSided = <int>[];
  final List<double> _sparkles = <double>[];
  final List<int> _sparkleColors = <int>[];

  int get vertexCount => _ao.length;
  int get triCount => _bias.length;

  int addVertex(
    Vec3 p,
    Vec3 n,
    CrownMaterial3d material, {
    double ao = 1.0,
  }) {
    final idx = vertexCount;
    final nn = n.normalized();
    _pos.add(p.x);
    _pos.add(p.y);
    _pos.add(p.z);
    _norm.add(nn.x);
    _norm.add(nn.y);
    _norm.add(nn.z);
    _ao.add(ao.clamp(0.15, 1.0));
    _mat.add(material.index);
    return idx;
  }

  void addTriangle(
    int a,
    int b,
    int c, {
    double layerBias = 0.0,
    bool doubleSided = false,
  }) {
    _idx.add(a);
    _idx.add(b);
    _idx.add(c);
    _bias.add(layerBias);
    _doubleSided.add(doubleSided ? 1 : 0);
  }

  /// Adds an independent flat-shaded triangle whose winding is automatically
  /// verified to face outward away from [refCenter].
  void addOutwardFlatTriangle(
    Vec3 a,
    Vec3 b,
    Vec3 c,
    Vec3 refCenter,
    CrownMaterial3d material, {
    double ao = 1.0,
    double layerBias = 0.0,
    bool doubleSided = false,
  }) {
    var n = (b - a).cross(c - a);
    final centroid = (a + b + c) * (1.0 / 3.0);
    var p0 = a;
    var p1 = b;
    var p2 = c;
    if (n.dot(centroid - refCenter) < 0) {
      p1 = c;
      p2 = b;
      n = -n;
    }
    final nn = n.normalized();
    final ia = addVertex(p0, nn, material, ao: ao);
    final ib = addVertex(p1, nn, material, ao: ao);
    final ic = addVertex(p2, nn, material, ao: ao);
    addTriangle(ia, ib, ic, layerBias: layerBias, doubleSided: doubleSided);
  }

  void addSparklePoint(Vec3 p, Color color) {
    _sparkles.add(p.x);
    _sparkles.add(p.y);
    _sparkles.add(p.z);
    _sparkleColors.add(color.toARGB32());
  }

  /// Appends all vertices, triangles, layer biases, and sparkles from an
  /// existing immutable [source] mesh into this builder.
  void addMeshData(
    CrownMesh3dData source, {
    double layerBiasOffset = 0.0,
    bool Function(Vec3)? sparkleFilter,
  }) {
    final baseVertexOffset = vertexCount;
    final srcPos = source.positions;
    final srcNorm = source.normals;
    final srcAo = source.ao;
    final srcMat = source.vertexMaterials;
    for (int i = 0; i < source.vertexCount; i++) {
      final i3 = i * 3;
      _pos.add(srcPos[i3]);
      _pos.add(srcPos[i3 + 1]);
      _pos.add(srcPos[i3 + 2]);
      _norm.add(srcNorm[i3]);
      _norm.add(srcNorm[i3 + 1]);
      _norm.add(srcNorm[i3 + 2]);
      _ao.add(srcAo[i]);
      _mat.add(srcMat[i]);
    }

    final srcIdx = source.indices;
    final srcBias = source.triLayerBias;
    final srcDs = source.triDoubleSided;
    for (int t = 0; t < source.triCount; t++) {
      final t3 = t * 3;
      _idx.add(baseVertexOffset + srcIdx[t3]);
      _idx.add(baseVertexOffset + srcIdx[t3 + 1]);
      _idx.add(baseVertexOffset + srcIdx[t3 + 2]);
      _bias.add(srcBias[t] + layerBiasOffset);
      _doubleSided.add(srcDs[t]);
    }

    final srcSparkles = source.sparklePoints;
    final srcSparkleCols = source.sparkleColors;
    for (int s = 0; s < source.sparkleCount; s++) {
      final s3 = s * 3;
      final pt = Vec3(srcSparkles[s3], srcSparkles[s3 + 1], srcSparkles[s3 + 2]);
      if (sparkleFilter != null && !sparkleFilter(pt)) continue;
      _sparkles.add(pt.x);
      _sparkles.add(pt.y);
      _sparkles.add(pt.z);
      _sparkleColors.add(srcSparkleCols[s]);
    }
  }

  /// Evaluates a smooth Catmull-Rom spline through [ctrlPoints] and corresponding
  /// [ctrlRadii], generating [subdivsPerSegment] samples per span for silky
  /// filigree curves and tapered wing feather spines.
  static (List<Vec3>, List<double>) sampleCatmullRom(
    List<Vec3> ctrlPoints,
    List<double> ctrlRadii, {
    int subdivsPerSegment = 4,
  }) {
    if (ctrlPoints.length < 2) return (ctrlPoints, ctrlRadii);
    final n = ctrlPoints.length;
    final outPts = <Vec3>[];
    final outRads = <double>[];

    Vec3 ptAt(int i) => ctrlPoints[i.clamp(0, n - 1)];
    double radAt(int i) => ctrlRadii[i.clamp(0, n - 1)];

    for (int i = 0; i < n - 1; i++) {
      final p0 = ptAt(i - 1);
      final p1 = ptAt(i);
      final p2 = ptAt(i + 1);
      final p3 = ptAt(i + 2);
      final r1 = radAt(i);
      final r2 = radAt(i + 1);

      final steps = (i == n - 2) ? subdivsPerSegment + 1 : subdivsPerSegment;
      for (int s = 0; s < steps; s++) {
        final t = s / subdivsPerSegment;
        final t2 = t * t;
        final t3 = t2 * t;
        final x = 0.5 *
            ((2.0 * p1.x) +
                (-p0.x + p2.x) * t +
                (2.0 * p0.x - 5.0 * p1.x + 4.0 * p2.x - p3.x) * t2 +
                (-p0.x + 3.0 * p1.x - 3.0 * p2.x + p3.x) * t3);
        final y = 0.5 *
            ((2.0 * p1.y) +
                (-p0.y + p2.y) * t +
                (2.0 * p0.y - 5.0 * p1.y + 4.0 * p2.y - p3.y) * t2 +
                (-p0.y + 3.0 * p1.y - 3.0 * p2.y + p3.y) * t3);
        final z = 0.5 *
            ((2.0 * p1.z) +
                (-p0.z + p2.z) * t +
                (2.0 * p0.z - 5.0 * p1.z + 4.0 * p2.z - p3.z) * t2 +
                (-p0.z + 3.0 * p1.z - 3.0 * p2.z + p3.z) * t3);
        outPts.add(Vec3(x, y, z));
        outRads.add(ui.lerpDouble(r1, r2, t) ?? r1);
      }
    }
    return (outPts, outRads);
  }

  /// Sweeps a smooth Catmull-Rom spline tube with optional micro subdivision.
  void addSmoothTube({
    required List<Vec3> controlPoints,
    required List<double> controlRadii,
    int subdivs = 4,
    int sides = 7,
    double radialSquash = 1.0,
    CrownMaterial3d material = CrownMaterial3d.goldPolished,
    double ao = 0.95,
    double layerBias = 0.0,
    bool capEnds = true,
  }) {
    final (pts, rads) = sampleCatmullRom(
      controlPoints,
      controlRadii,
      subdivsPerSegment: subdivs,
    );
    addSweptTube(
      points: pts,
      radii: rads,
      sides: sides,
      radialSquash: radialSquash,
      material: material,
      ao: ao,
      layerBias: layerBias,
      capEnds: capEnds,
    );
  }

  /// Connects consecutive rings of [ringSize] vertices where each ring vertex `j`
  /// progresses CCW when viewed looking down `+tangent` (`(ring[i+1] - ring[i])`).
  void stitchRings(
    List<List<int>> rings, {
    bool closeRing = true,
    double layerBias = 0.0,
    bool flipWinding = false,
  }) {
    if (rings.length < 2) return;
    final k = rings.first.length;
    final limit = closeRing ? k : k - 1;
    for (int i = 0; i < rings.length - 1; i++) {
      final r0 = rings[i];
      final r1 = rings[i + 1];
      for (int j = 0; j < limit; j++) {
        final jn = (j + 1) % k;
        final a = r0[j];
        final b = r0[jn];
        final c = r1[jn];
        final d = r1[j];
        if (!flipWinding) {
          addTriangle(a, b, c, layerBias: layerBias);
          addTriangle(a, c, d, layerBias: layerBias);
        } else {
          addTriangle(a, c, b, layerBias: layerBias);
          addTriangle(a, d, c, layerBias: layerBias);
        }
      }
    }
  }

  /// Adds a smooth 3D sphere (pearls, filigree studs, dome accents).
  void addSphere({
    required Vec3 center,
    required double radius,
    int stacks = 6,
    int slices = 10,
    CrownMaterial3d material = CrownMaterial3d.pearl,
    double aoBase = 0.72,
    double aoTop = 1.0,
    double layerBias = 0.0,
    Vec3 scale = const Vec3(1, 1, 1),
  }) {
    final grid = <List<int>>[];
    for (int i = 0; i <= stacks; i++) {
      final theta = math.pi * i / stacks;
      final sinT = math.sin(theta);
      final cosT = math.cos(theta);
      final row = <int>[];
      final aoVal = ui.lerpDouble(aoBase, aoTop, (cosT + 1.0) * 0.5) ?? 1.0;
      for (int j = 0; j < slices; j++) {
        final phi = math.pi * 2.0 * j / slices;
        final nx = sinT * math.cos(phi);
        final ny = cosT;
        final nz = sinT * math.sin(phi);
        final p = Vec3(
          center.x + nx * radius * scale.x,
          center.y + ny * radius * scale.y,
          center.z + nz * radius * scale.z,
        );
        final n = Vec3(
          nx / scale.x,
          ny / scale.y,
          nz / scale.z,
        ).normalized();
        row.add(addVertex(p, n, material, ao: aoVal));
      }
      grid.add(row);
    }

    for (int i = 0; i < stacks; i++) {
      final r0 = grid[i];
      final r1 = grid[i + 1];
      for (int j = 0; j < slices; j++) {
        final jn = (j + 1) % slices;
        // For x=sinT*cosP, y=cosT, z=sinT*sinP, outward = (+phi x +theta)
        addTriangle(r0[j], r0[jn], r1[jn], layerBias: layerBias);
        addTriangle(r0[j], r1[jn], r1[j], layerBias: layerBias);
      }
    }
  }

  /// Sweeps a circular or elliptical 3D gold wire/tube along [points].
  /// Uses a twist-free parallel transport frame so scroll curves never pinch.
  void addSweptTube({
    required List<Vec3> points,
    required List<double> radii,
    int sides = 8,
    double radialSquash = 1.0,
    CrownMaterial3d material = CrownMaterial3d.goldPolished,
    double ao = 0.95,
    double layerBias = 0.0,
    bool capEnds = true,
  }) {
    if (points.length < 2) return;
    final nPts = points.length;

    Vec3 tangentAt(int i) {
      if (i == 0) return (points[1] - points[0]).normalized();
      if (i == nPts - 1) return (points[nPts - 1] - points[nPts - 2]).normalized();
      return (points[i + 1] - points[i - 1]).normalized();
    }

    var t0 = tangentAt(0);
    var ref = (t0.x.abs() < 0.85) ? const Vec3(1, 0, 0) : const Vec3(0, 1, 0);
    var nVec = (ref - t0 * ref.dot(t0)).normalized();
    var bVec = nVec.cross(t0).normalized();

    final rings = <List<int>>[];
    for (int i = 0; i < nPts; i++) {
      final ti = tangentAt(i);
      if (i > 0) {
        final rotAxis = t0.cross(ti);
        final sinA = rotAxis.length;
        if (sinA > 1e-6) {
          final k = rotAxis * (1.0 / sinA);
          final cosA = t0.dot(ti).clamp(-1.0, 1.0);
          // Rodrigues rotation of nVec around k
          nVec = nVec * cosA +
              k.cross(nVec) * sinA +
              k * (k.dot(nVec) * (1.0 - cosA));
          nVec = (nVec - ti * nVec.dot(ti)).normalized();
        }
        bVec = nVec.cross(ti).normalized();
        t0 = ti;
      }

      final r = radii[i];
      final ring = <int>[];
      for (int s = 0; s < sides; s++) {
        final a = math.pi * 2.0 * s / sides;
        final ca = math.cos(a);
        final sa = math.sin(a) * radialSquash;
        final normal = (nVec * ca + bVec * sa).normalized();
        final pt = points[i] + nVec * (ca * r) + bVec * (sa * r);
        ring.add(addVertex(pt, normal, material, ao: ao));
      }
      rings.add(ring);
    }

    // Notice nVec x bVec = ti -> stitchRings produces outward normals automatically!
    stitchRings(rings, closeRing: true, layerBias: layerBias);

    if (capEnds && radii.first > 1e-4) {
      final startTan = -tangentAt(0);
      final centerIdx = addVertex(points.first, startTan, material, ao: ao);
      final rFirst = rings.first;
      for (int s = 0; s < sides; s++) {
        final sn = (s + 1) % sides;
        // Winding facing -t0: center -> rFirst[sn] -> rFirst[s]
        addTriangle(centerIdx, rFirst[sn], rFirst[s], layerBias: layerBias);
      }
    }
    if (capEnds && radii.last > 1e-4) {
      final endTan = tangentAt(nPts - 1);
      final centerIdx = addVertex(points.last, endTan, material, ao: ao);
      final rLast = rings.last;
      for (int s = 0; s < sides; s++) {
        final sn = (s + 1) % sides;
        addTriangle(centerIdx, rLast[s], rLast[sn], layerBias: layerBias);
      }
    }
  }

  /// Adds a closed sculpted 3D lotus/blossom petal from a spine curve, half-widths,
  /// cup curvature, and thickness. Both outer (convex) and inner (concave) faces
  /// are properly wound as a solid thin shell with a central keel crest!
  void addSculptedPetal({
    required Vec3 baseCenter,
    required Vec3 forwardDir,
    required Vec3 rightDir,
    required Vec3 outwardDir,
    required double length,
    required double maxWidth,
    required double cupDepth,
    required double thickness,
    required double backBend,
    int lengthSteps = 6,
    int widthSteps = 4,
    CrownMaterial3d material = CrownMaterial3d.goldPolished,
    CrownMaterial3d? innerMaterial,
    double aoBase = 0.50,
    double aoTip = 1.0,
    double layerBias = 0.0,
  }) {
    final f = forwardDir.normalized();
    final r = rightDir.normalized();
    final u = r.cross(f).normalized(); // perpendicular normal to petal plane
    final effOut = outwardDir.dot(u) >= 0 ? u : -u;

    // Build closed cross-section rings from t=0..1 around the petal width & thickness.
    // Width profile tapers smoothly at base, billows near t=0.45, and meets a crisp point at t=1.
    final gridTop = <List<int>>[];
    final gridBot = <List<int>>[];

    for (int i = 0; i <= lengthSteps; i++) {
      final t = i / lengthSteps;
      // S-curve longitudinal arch: gently tilts forward & cups upward at tip
      final axial = length * t;
      final arch = length * backBend * (t * t) * (1.0 - 0.15 * t);
      final wFactor =
          math.pow(math.sin(t * math.pi).clamp(0.0, 1.0), 0.56).toDouble();
      final halfW = math.max(maxWidth * 0.5 * wFactor, 0.0025);
      final centerPt = baseCenter + f * axial + effOut * arch;
      final ao = ui.lerpDouble(aoBase, aoTip, math.pow(t, 0.65).toDouble()) ?? 1.0;

      // Smooth tangent along spine for surface normal bending
      final dArchDt = 2.0 * length * backBend * t;
      final spineT = (f * length + effOut * dArchDt).normalized();
      final spineOut = r.cross(spineT).normalized();
      final normalUp = spineOut.dot(effOut) >= 0 ? spineOut : -spineOut;

      final rowTop = <int>[];
      final rowBot = <int>[];
      for (int j = 0; j <= widthSteps; j++) {
        final s = (j / widthSteps) * 2.0 - 1.0; // -1..+1 across petal width
        final edgeWeight = 1.0 - s * s; // 1 at center keel, 0 at sharp edges
        final cup = cupDepth * (s * s - 0.35) * math.sin(t * math.pi * 0.9);
        final thick = thickness * (0.28 + 0.72 * edgeWeight) * (1.0 - 0.65 * t * t);

        final pMid = centerPt + r * (s * halfW) + normalUp * cup;
        final pTop = pMid + normalUp * (thick * 0.5);
        final pBot = pMid - normalUp * (thick * 0.5);

        // Tilted transverse normals give gorgeous sculptural lotus midrib crease!
        final slope = s * (cupDepth * 2.2 / math.max(halfW, 0.02)) +
            (s.sign * 0.18 * (1.0 - edgeWeight));
        final nTop = (normalUp - r * (slope * 0.45) - spineT * 0.08).normalized();
        final nBot = (-normalUp + r * (slope * 0.45) + spineT * 0.08).normalized();

        rowTop.add(addVertex(pTop, nTop, innerMaterial ?? material, ao: ao));
        rowBot.add(addVertex(pBot, nBot, material, ao: ao * 0.94));
      }
      gridTop.add(rowTop);
      gridBot.add(rowBot);
    }

    // Ensure top surface faces +normalUp and bottom faces -normalUp using outward check
    final sampleRef = baseCenter + f * (length * 0.45) - effOut * 0.25;
    for (int i = 0; i < lengthSteps; i++) {
      for (int j = 0; j < widthSteps; j++) {
        final tA = gridTop[i][j];
        final tB = gridTop[i][j + 1];
        final tC = gridTop[i + 1][j + 1];
        final tD = gridTop[i + 1][j];

        // Check orientation once at center of patch via positions
        final pA = Vec3(_pos[tA * 3], _pos[tA * 3 + 1], _pos[tA * 3 + 2]);
        final pB = Vec3(_pos[tB * 3], _pos[tB * 3 + 1], _pos[tB * 3 + 2]);
        final pC = Vec3(_pos[tC * 3], _pos[tC * 3 + 1], _pos[tC * 3 + 2]);
        final nCheck = (pB - pA).cross(pC - pA);
        final pCentroid = (pA + pB + pC) * (1.0 / 3.0);
        if (nCheck.dot(pCentroid - sampleRef) >= 0) {
          addTriangle(tA, tB, tC, layerBias: layerBias);
          addTriangle(tA, tC, tD, layerBias: layerBias);
        } else {
          addTriangle(tA, tC, tB, layerBias: layerBias);
          addTriangle(tA, tD, tC, layerBias: layerBias);
        }

        // Bottom (convex back) faces opposite normalUp!
        final bA = gridBot[i][j];
        final bB = gridBot[i][j + 1];
        final bC = gridBot[i + 1][j + 1];
        final bD = gridBot[i + 1][j];
        if (nCheck.dot(pCentroid - sampleRef) >= 0) {
          addTriangle(bA, bC, bB, layerBias: layerBias);
          addTriangle(bA, bD, bC, layerBias: layerBias);
        } else {
          addTriangle(bA, bB, bC, layerBias: layerBias);
          addTriangle(bA, bC, bD, layerBias: layerBias);
        }
      }
    }

    // Seal left & right thin rim edges so profile view looks solidly metallic
    for (int i = 0; i < lengthSteps; i++) {
      final tl0 = gridTop[i][0];
      final tl1 = gridTop[i + 1][0];
      final bl0 = gridBot[i][0];
      final bl1 = gridBot[i + 1][0];
      final pl0 = Vec3(_pos[tl0 * 3], _pos[tl0 * 3 + 1], _pos[tl0 * 3 + 2]);
      final pl1 = Vec3(_pos[tl1 * 3], _pos[tl1 * 3 + 1], _pos[tl1 * 3 + 2]);
      final pbl = Vec3(_pos[bl0 * 3], _pos[bl0 * 3 + 1], _pos[bl0 * 3 + 2]);
      if ((pl1 - pl0).cross(pbl - pl0).dot(-r) >= 0) {
        addTriangle(tl0, tl1, bl1, layerBias: layerBias);
        addTriangle(tl0, bl1, bl0, layerBias: layerBias);
      } else {
        addTriangle(tl0, bl1, tl1, layerBias: layerBias);
        addTriangle(tl0, bl0, bl1, layerBias: layerBias);
      }

      final tr0 = gridTop[i][widthSteps];
      final tr1 = gridTop[i + 1][widthSteps];
      final br0 = gridBot[i][widthSteps];
      final br1 = gridBot[i + 1][widthSteps];
      final pr0 = Vec3(_pos[tr0 * 3], _pos[tr0 * 3 + 1], _pos[tr0 * 3 + 2]);
      final pr1 = Vec3(_pos[tr1 * 3], _pos[tr1 * 3 + 1], _pos[tr1 * 3 + 2]);
      final pbr = Vec3(_pos[br0 * 3], _pos[br0 * 3 + 1], _pos[br0 * 3 + 2]);
      if ((pr1 - pr0).cross(pbr - pr0).dot(r) >= 0) {
        addTriangle(tr0, tr1, br1, layerBias: layerBias);
        addTriangle(tr0, br1, br0, layerBias: layerBias);
      } else {
        addTriangle(tr0, br1, tr1, layerBias: layerBias);
        addTriangle(tr0, br0, br1, layerBias: layerBias);
      }
    }
  }

  /// Adds a crisp multi-faceted oval or round gemstone mounted outward along [normal].
  /// Includes an optional sculpted gold collet/bezel base behind the girdle.
  void addFacetedGemstone({
    required Vec3 center,
    required Vec3 normal,
    required Vec3 upAxis,
    required double radiusX,
    required double radiusY,
    required double height,
    required CrownMaterial3d material,
    int facets = 10,
    bool withBezel = true,
    CrownMaterial3d bezelMaterial = CrownMaterial3d.goldPolished,
    int paveBeads = 0,
    CrownMaterial3d paveMaterial = CrownMaterial3d.pearl,
    bool marquisePointed = false,
    double layerBias = 0.004,
    bool addSparkle = true,
  }) {
    final n = normal.normalized();
    final up = (upAxis - n * upAxis.dot(n)).normalized();
    final right = up.cross(n).normalized();

    double mx(double ca) =>
        marquisePointed ? ca.sign * math.pow(ca.abs(), 1.45).toDouble() : ca;

    final tableScale = 0.38;
    final starScale = 0.68;
    final tablePt = center + n * height;
    final starHeight = height * 0.64;
    final bezelCenter = center - n * (height * 0.25);

    final girdlePts = <Vec3>[];
    final starPts = <Vec3>[];
    final crownPts = <Vec3>[];
    for (int i = 0; i < facets; i++) {
      final a = math.pi * 2.0 * i / facets;
      final aMid = a + math.pi / facets;
      final ca = mx(math.cos(a));
      final sa = math.sin(a);
      final cm = mx(math.cos(aMid));
      final sm = math.sin(aMid);
      girdlePts.add(center + right * (ca * radiusX) + up * (sa * radiusY));
      crownPts.add(
        tablePt + right * (ca * radiusX * tableScale) + up * (sa * radiusY * tableScale),
      );
      starPts.add(
        center +
            n * starHeight +
            right * (cm * radiusX * starScale) +
            up * (sm * radiusY * starScale),
      );
    }

    // Center table + brilliant star/kite facets (crisp alternating light reflections!)
    for (int i = 0; i < facets; i++) {
      final inx = (i + 1) % facets;
      addOutwardFlatTriangle(
        tablePt,
        crownPts[i],
        crownPts[inx],
        bezelCenter,
        material,
        ao: 1.0,
        layerBias: layerBias,
      );
      addOutwardFlatTriangle(
        crownPts[i],
        starPts[i],
        crownPts[inx],
        bezelCenter,
        material,
        ao: 0.96,
        layerBias: layerBias,
      );
      addOutwardFlatTriangle(
        crownPts[i],
        girdlePts[i],
        starPts[i],
        bezelCenter,
        material,
        ao: 0.90,
        layerBias: layerBias,
      );
      addOutwardFlatTriangle(
        starPts[i],
        girdlePts[i],
        girdlePts[inx],
        bezelCenter,
        material,
        ao: 0.88,
        layerBias: layerBias,
      );
      addOutwardFlatTriangle(
        starPts[i],
        girdlePts[inx],
        crownPts[inx],
        bezelCenter,
        material,
        ao: 0.94,
        layerBias: layerBias,
      );
    }

    if (addSparkle) {
      addSparklePoint(tablePt + n * 0.015, const Color(0xFFFFFFFF));
    }

    if (withBezel || paveBeads > 0) {
      _addGemMountRing(
        center: center,
        n: n,
        right: right,
        up: up,
        radiusX: radiusX,
        radiusY: radiusY,
        height: height,
        girdlePts: girdlePts,
        bezelCenter: bezelCenter,
        facets: facets,
        withBezel: withBezel,
        bezelMaterial: bezelMaterial,
        paveBeads: paveBeads,
        paveMaterial: paveMaterial,
        marquisePointed: marquisePointed,
        layerBias: layerBias,
      );
    }
  }

  /// Adds a smooth domed ellipsoid cabochon gem (e.g. iridescent moonstone).
  void addCabochonGemstone({
    required Vec3 center,
    required Vec3 normal,
    required Vec3 upAxis,
    required double radiusX,
    required double radiusY,
    required double height,
    CrownMaterial3d material = CrownMaterial3d.moonstoneOpal,
    int stacks = 5,
    int slices = 16,
    bool withBezel = true,
    CrownMaterial3d bezelMaterial = CrownMaterial3d.goldPolished,
    int paveBeads = 0,
    CrownMaterial3d paveMaterial = CrownMaterial3d.goldPolished,
    double layerBias = 0.004,
    bool addSparkle = true,
  }) {
    final n = normal.normalized();
    final up = (upAxis - n * upAxis.dot(n)).normalized();
    final right = up.cross(n).normalized();
    final bezelCenter = center - n * (height * 0.25);

    final rings = <List<int>>[];
    final girdlePts = <Vec3>[];
    for (int st = 0; st < stacks; st++) {
      final phi = (math.pi * 0.44) * (st / stacks); // 0 at base -> ~80° shoulder
      final cPhi = math.cos(phi);
      final sPhi = math.sin(phi);
      final ring = <int>[];
      for (int sl = 0; sl <= slices; sl++) {
        final a = math.pi * 2.0 * sl / slices;
        final ca = math.cos(a);
        final sa = math.sin(a);
        final pt = center +
            right * (ca * radiusX * cPhi) +
            up * (sa * radiusY * cPhi) +
            n * (height * sPhi);
        final domN = (right * (ca * cPhi / radiusX) +
                up * (sa * cPhi / radiusY) +
                n * (sPhi / height))
            .normalized();
        final ao = 0.84 + 0.16 * (st / stacks);
        ring.add(addVertex(pt, domN, material, ao: ao));
        if (st == 0 && sl < slices) {
          girdlePts.add(pt);
        }
      }
      rings.add(ring);
    }
    stitchRings(rings, closeRing: false, layerBias: layerBias, flipWinding: false);

    // Apex dome cap
    final apexPt = center + n * height;
    final apexIdx = addVertex(apexPt, n, material, ao: 1.0);
    final topRing = rings.last;
    for (int sl = 0; sl < slices; sl++) {
      addTriangle(
        topRing[sl],
        topRing[sl + 1],
        apexIdx,
        layerBias: layerBias,
      );
    }

    if (addSparkle) {
      addSparklePoint(
        apexPt - right * (radiusX * 0.22) + up * (radiusY * 0.24) + n * 0.014,
        const Color(0xFFFFFFFF),
      );
    }

    if (withBezel || paveBeads > 0) {
      _addGemMountRing(
        center: center,
        n: n,
        right: right,
        up: up,
        radiusX: radiusX,
        radiusY: radiusY,
        height: height,
        girdlePts: girdlePts,
        bezelCenter: bezelCenter,
        facets: slices,
        withBezel: withBezel,
        bezelMaterial: bezelMaterial,
        paveBeads: paveBeads,
        paveMaterial: paveMaterial,
        layerBias: layerBias,
      );
    }
  }

  void _addGemMountRing({
    required Vec3 center,
    required Vec3 n,
    required Vec3 right,
    required Vec3 up,
    required double radiusX,
    required double radiusY,
    required double height,
    required List<Vec3> girdlePts,
    required Vec3 bezelCenter,
    required int facets,
    required bool withBezel,
    CrownMaterial3d bezelMaterial = CrownMaterial3d.goldPolished,
    required int paveBeads,
    required CrownMaterial3d paveMaterial,
    bool marquisePointed = false,
    required double layerBias,
  }) {
    double mx(double ca) =>
        marquisePointed ? ca.sign * math.pow(ca.abs(), 1.45).toDouble() : ca;

    if (withBezel) {
      final rimThick = math.min(radiusX, radiusY) * 0.24;
      final outerBezel = <Vec3>[];
      final backBezel = <Vec3>[];
      for (int i = 0; i < facets; i++) {
        final a = math.pi * 2.0 * i / facets;
        final ca = mx(math.cos(a));
        final sa = math.sin(a);
        outerBezel.add(
          center +
              right * (ca * (radiusX + rimThick)) +
              up * (sa * (radiusY + rimThick)) +
              n * (height * 0.14),
        );
        backBezel.add(
          center +
              right * (ca * (radiusX + rimThick * 1.15)) +
              up * (sa * (radiusY + rimThick * 1.15)) -
              n * (height * 0.85),
        );
      }

      for (int i = 0; i < facets; i++) {
        final inx = (i + 1) % facets;
        addOutwardFlatTriangle(
          girdlePts[i],
          outerBezel[i],
          outerBezel[inx],
          bezelCenter,
          bezelMaterial,
          ao: 0.96,
          layerBias: layerBias * 0.6,
        );
        addOutwardFlatTriangle(
          girdlePts[i],
          outerBezel[inx],
          girdlePts[inx],
          bezelCenter,
          bezelMaterial,
          ao: 0.96,
          layerBias: layerBias * 0.6,
        );
        addOutwardFlatTriangle(
          outerBezel[i],
          backBezel[i],
          backBezel[inx],
          bezelCenter,
          bezelMaterial,
          ao: 0.72,
          layerBias: layerBias * 0.5,
        );
        addOutwardFlatTriangle(
          outerBezel[i],
          backBezel[inx],
          outerBezel[inx],
          bezelCenter,
          bezelMaterial,
          ao: 0.72,
          layerBias: layerBias * 0.5,
        );
      }
    }

    if (paveBeads > 0) {
      final beadOrbitR = math.min(radiusX, radiusY) * 0.165;
      final haloRx = radiusX + beadOrbitR * 1.32;
      final haloRy = radiusY + beadOrbitR * 1.32;
      // Continuous sculpted bezel track ring beneath the pavé beads
      final trackPts = <Vec3>[];
      final trackRads = <double>[];
      const trackSegs = 28;
      for (int i = 0; i <= trackSegs; i++) {
        final a = math.pi * 2.0 * i / trackSegs;
        trackPts.add(
          center +
              right * (mx(math.cos(a)) * haloRx) +
              up * (math.sin(a) * haloRy) +
              n * (height * 0.08),
        );
        trackRads.add(beadOrbitR * 0.92);
      }
      addSweptTube(
        points: trackPts,
        radii: trackRads,
        sides: 6,
        material: bezelMaterial,
        layerBias: layerBias * 0.95,
        capEnds: false,
      );
      for (int i = 0; i < paveBeads; i++) {
        final a = math.pi * 2.0 * i / paveBeads;
        final pos = center +
            right * (mx(math.cos(a)) * haloRx) +
            up * (math.sin(a) * haloRy) +
            n * (height * 0.16);
        addSphere(
          center: pos,
          radius: beadOrbitR * 0.84,
          stacks: 4,
          slices: 6,
          material: paveMaterial,
          aoBase: 0.78,
          aoTop: 1.0,
          layerBias: layerBias * 1.15,
        );
      }
    }
  }

  /// Adds a rectangular step/emerald-cut faceted stone (e.g. profile band sapphires).
  void addOctagonStepGem({
    required Vec3 center,
    required Vec3 normal,
    required Vec3 upAxis,
    required double halfW,
    required double halfH,
    required double height,
    required CrownMaterial3d material,
    double layerBias = 0.004,
  }) {
    final n = normal.normalized();
    final up = (upAxis - n * upAxis.dot(n)).normalized();
    final right = up.cross(n).normalized();

    final chamferX = halfW * 0.70;
    final chamferY = halfH * 0.72;
    final pts = <Offset>[
      Offset(chamferX, halfH),
      Offset(halfW, chamferY),
      Offset(halfW, -chamferY),
      Offset(chamferX, -halfH),
      Offset(-chamferX, -halfH),
      Offset(-halfW, -chamferY),
      Offset(-halfW, chamferY),
      Offset(-chamferX, halfH),
    ];

    final girdle = pts.map((o) => center + right * o.dx + up * o.dy).toList();
    final table = pts
        .map((o) => center + n * height + right * (o.dx * 0.62) + up * (o.dy * 0.62))
        .toList();
    final bezelOuter = pts
        .map((o) =>
            center +
            n * (height * 0.12) +
            right * (o.dx * 1.24) +
            up * (o.dy * 1.22))
        .toList();
    final bezelBack = pts
        .map((o) =>
            center -
            n * (height * 0.65) +
            right * (o.dx * 1.30) +
            up * (o.dy * 1.28))
        .toList();

    final ref = center - n * (height * 0.4);
    final topMid = center + n * height;

    for (int i = 0; i < 8; i++) {
      final inx = (i + 1) % 8;
      addOutwardFlatTriangle(topMid, table[i], table[inx], ref, material,
          ao: 1.0, layerBias: layerBias);
      addOutwardFlatTriangle(table[i], girdle[i], girdle[inx], ref, material,
          ao: 0.92, layerBias: layerBias);
      addOutwardFlatTriangle(table[i], girdle[inx], table[inx], ref, material,
          ao: 0.95, layerBias: layerBias);
      addOutwardFlatTriangle(girdle[i], bezelOuter[i], bezelOuter[inx], ref,
          CrownMaterial3d.goldPolished,
          ao: 0.95, layerBias: layerBias * 0.6);
      addOutwardFlatTriangle(girdle[i], bezelOuter[inx], girdle[inx], ref,
          CrownMaterial3d.goldPolished,
          ao: 0.95, layerBias: layerBias * 0.6);
      addOutwardFlatTriangle(bezelOuter[i], bezelBack[i], bezelBack[inx], ref,
          CrownMaterial3d.goldPolished,
          ao: 0.70, layerBias: layerBias * 0.5);
      addOutwardFlatTriangle(bezelOuter[i], bezelBack[inx], bezelOuter[inx], ref,
          CrownMaterial3d.goldPolished,
          ao: 0.70, layerBias: layerBias * 0.5);
    }

    // Corner gold prongs gripping the step-cut stone
    for (final ci in [0, 2, 4, 6]) {
      final prongPos = girdle[ci] + n * (height * 0.35);
      addSphere(
        center: prongPos,
        radius: math.min(halfW, halfH) * 0.16,
        stacks: 4,
        slices: 5,
        material: CrownMaterial3d.goldPolished,
        layerBias: layerBias * 1.2,
      );
    }
    addSparklePoint(topMid + n * 0.012, const Color(0xFFFFFFFF));
  }

  /// Adds a pear/teardrop brilliant gemstone faceted cleanly on both FRONT & BACK
  /// inside a sculptural pavé halo mount (used for the apex sky-blue sapphire).
  void addTeardropGemMount({
    required Vec3 center,
    required Vec3 normal,
    required Vec3 upAxis,
    required double radiusX,
    required double heightUp,
    required double heightDown,
    required double depthHalf,
    required CrownMaterial3d material,
    int segments = 16,
    int haloBeads = 22,
    CrownMaterial3d bezelMaterial = CrownMaterial3d.goldPolished,
    CrownMaterial3d haloMaterial = CrownMaterial3d.pearl,
    double layerBias = 0.002,
  }) {
    final n = normal.normalized();
    final up = (upAxis - n * upAxis.dot(n)).normalized();
    final right = up.cross(n).normalized();

    Offset pearOutline(double theta, double scale) {
      // Classic pear curve: pointed tip at theta=0 (+Y), plump belly at bottom (-Y)
      final c = math.cos(theta);
      final s = math.sin(theta);
      final squeeze = c > 0 ? math.pow(1.0 - c * 0.72, 0.70).toDouble() : (1.0 - 0.12 * c);
      final px = s * squeeze * radiusX * scale;
      final py = (c >= 0 ? c * heightUp : c * heightDown) * scale;
      return Offset(px, py);
    }

    final girdle = <Vec3>[];
    final frontStar = <Vec3>[];
    final frontTable = <Vec3>[];
    final backStar = <Vec3>[];
    final backTable = <Vec3>[];
    final bezelOuterF = <Vec3>[];
    final bezelOuterB = <Vec3>[];

    for (int i = 0; i < segments; i++) {
      final th = math.pi * 2.0 * i / segments;
      final thMid = th + math.pi / segments;
      final gO = pearOutline(th, 1.0);
      final sO = pearOutline(thMid, 0.70);
      final tO = pearOutline(th, 0.40);
      final bO = pearOutline(th, 1.24);
      girdle.add(center + right * gO.dx + up * gO.dy);
      frontStar.add(center + n * (depthHalf * 0.66) + right * sO.dx + up * sO.dy);
      frontTable.add(center + n * depthHalf + right * tO.dx + up * tO.dy);
      backStar.add(center - n * (depthHalf * 0.66) + right * sO.dx + up * sO.dy);
      backTable.add(center - n * depthHalf + right * tO.dx + up * tO.dy);
      bezelOuterF.add(center + n * (depthHalf * 0.45) + right * bO.dx + up * bO.dy);
      bezelOuterB.add(center - n * (depthHalf * 0.45) + right * bO.dx + up * bO.dy);
    }

    final frontMid = center + n * depthHalf + up * ((heightUp - heightDown) * 0.08);
    final backMid = center - n * depthHalf + up * ((heightUp - heightDown) * 0.08);
    final ref = center;

    for (int i = 0; i < segments; i++) {
      final inx = (i + 1) % segments;
      // Front brilliant pear facets
      addOutwardFlatTriangle(frontMid, frontTable[i], frontTable[inx], ref, material,
          ao: 1.0, layerBias: layerBias);
      addOutwardFlatTriangle(frontTable[i], frontStar[i], frontTable[inx], ref, material,
          ao: 0.96, layerBias: layerBias);
      addOutwardFlatTriangle(frontTable[i], girdle[i], frontStar[i], ref, material,
          ao: 0.90, layerBias: layerBias);
      addOutwardFlatTriangle(frontStar[i], girdle[i], girdle[inx], ref, material,
          ao: 0.88, layerBias: layerBias);
      addOutwardFlatTriangle(frontStar[i], girdle[inx], frontTable[inx], ref, material,
          ao: 0.95, layerBias: layerBias);

      // Rear brilliant pear facets (visible from 180° back!)
      addOutwardFlatTriangle(backMid, backTable[i], backTable[inx], ref, material,
          ao: 0.94, layerBias: layerBias);
      addOutwardFlatTriangle(backTable[i], backStar[i], backTable[inx], ref, material,
          ao: 0.90, layerBias: layerBias);
      addOutwardFlatTriangle(backTable[i], girdle[i], backStar[i], ref, material,
          ao: 0.85, layerBias: layerBias);
      addOutwardFlatTriangle(backStar[i], girdle[i], girdle[inx], ref, material,
          ao: 0.84, layerBias: layerBias);
      addOutwardFlatTriangle(backStar[i], girdle[inx], backTable[inx], ref, material,
          ao: 0.88, layerBias: layerBias);

      // Solid metallic double-bezel wall
      addOutwardFlatTriangle(girdle[i], bezelOuterF[i], bezelOuterF[inx], ref,
          bezelMaterial,
          ao: 0.96, layerBias: layerBias * 0.5);
      addOutwardFlatTriangle(girdle[i], bezelOuterF[inx], girdle[inx], ref,
          bezelMaterial,
          ao: 0.96, layerBias: layerBias * 0.5);

      addOutwardFlatTriangle(bezelOuterF[i], bezelOuterB[i], bezelOuterB[inx], ref,
          bezelMaterial,
          ao: 0.90, layerBias: layerBias * 0.5);
      addOutwardFlatTriangle(bezelOuterF[i], bezelOuterB[inx], bezelOuterF[inx], ref,
          bezelMaterial,
          ao: 0.90, layerBias: layerBias * 0.5);

      addOutwardFlatTriangle(bezelOuterB[i], girdle[i], girdle[inx], ref,
          bezelMaterial,
          ao: 0.92, layerBias: layerBias * 0.5);
      addOutwardFlatTriangle(bezelOuterB[i], girdle[inx], bezelOuterB[inx], ref,
          bezelMaterial,
          ao: 0.92, layerBias: layerBias * 0.5);
    }

    // Continuous metallic pavé gallery ring + dense micro beads encircling front pear bezel
    final trackPts = <Vec3>[];
    final trackRads = <double>[];
    for (int i = 0; i <= 32; i++) {
      final th = math.pi * 2.0 * i / 32;
      final o = pearOutline(th, 1.13);
      trackPts.add(center + n * (depthHalf * 0.34) + right * o.dx + up * o.dy);
      trackRads.add(radiusX * 0.088);
    }
    addSweptTube(
      points: trackPts,
      radii: trackRads,
      sides: 6,
      material: bezelMaterial,
      layerBias: layerBias * 0.95,
      capEnds: false,
    );
    for (int i = 0; i < haloBeads; i++) {
      final th = math.pi * 2.0 * i / haloBeads;
      final o = pearOutline(th, 1.13);
      final pt = center + n * (depthHalf * 0.44) + right * o.dx + up * o.dy;
      addSphere(
        center: pt,
        radius: radiusX * 0.080,
        stacks: 4,
        slices: 5,
        material: haloMaterial,
        aoBase: 0.82,
        aoTop: 1.0,
        layerBias: layerBias * 1.1,
      );
    }
    addSparklePoint(frontMid + n * 0.015, const Color(0xFFFFFFFF));
  }

  /// Adds a true star-shaped multi-faceted Heart-Cut gemstone (e.g. the Queen's
  /// imperial center pigeon-blood ruby) with gold collet & optional gem halo.
  void addHeartGemstone({
    required Vec3 center,
    required Vec3 normal,
    required Vec3 upAxis,
    required double radiusX,
    required double radiusY,
    required double height,
    required CrownMaterial3d material,
    int segments = 18,
    bool withBezel = true,
    CrownMaterial3d bezelMaterial = CrownMaterial3d.goldPolished,
    int haloBeads = 18,
    CrownMaterial3d haloMaterial = CrownMaterial3d.royalCrimsonRuby,
    double layerBias = 0.004,
  }) {
    final n = normal.normalized();
    final up = (upAxis - n * upAxis.dot(n)).normalized();
    final right = up.cross(n).normalized();
    const double starCenterY = 0.08;

    Offset heartPt(double a, double scale) {
      final sa = math.sin(a);
      final rawX = sa * sa * sa;
      final rawY = (13.0 * math.cos(a) -
              5.0 * math.cos(2.0 * a) -
              2.0 * math.cos(3.0 * a) -
              math.cos(4.0 * a)) /
          16.0;
      final px = rawX * scale * radiusX;
      final py = (starCenterY + (rawY - starCenterY) * scale) * radiusY;
      return Offset(px, py);
    }

    final girdle = <Vec3>[];
    final star = <Vec3>[];
    final crown = <Vec3>[];
    final outerBezel = <Vec3>[];
    final backBezel = <Vec3>[];
    for (int i = 0; i < segments; i++) {
      final a = math.pi * 2.0 * i / segments;
      final aMid = a + math.pi / segments;
      final gO = heartPt(a, 1.0);
      final sO = heartPt(aMid, 0.70);
      final cO = heartPt(a, 0.40);
      final oO = heartPt(a, 1.22);
      girdle.add(center + right * gO.dx + up * gO.dy);
      star.add(center + n * (height * 0.66) + right * sO.dx + up * sO.dy);
      crown.add(center + n * height + right * cO.dx + up * cO.dy);
      outerBezel.add(center + n * (height * 0.14) + right * oO.dx + up * oO.dy);
      backBezel.add(center - n * (height * 0.75) + right * oO.dx + up * oO.dy);
    }

    final tablePt = center + n * height + up * (starCenterY * radiusY);
    final ref = center - n * (height * 0.35) + up * (starCenterY * radiusY);
    for (int i = 0; i < segments; i++) {
      final inx = (i + 1) % segments;
      addOutwardFlatTriangle(tablePt, crown[i], crown[inx], ref, material,
          ao: 1.0, layerBias: layerBias);
      addOutwardFlatTriangle(crown[i], star[i], crown[inx], ref, material,
          ao: 0.96, layerBias: layerBias);
      addOutwardFlatTriangle(crown[i], girdle[i], star[i], ref, material,
          ao: 0.90, layerBias: layerBias);
      addOutwardFlatTriangle(star[i], girdle[i], girdle[inx], ref, material,
          ao: 0.88, layerBias: layerBias);
      addOutwardFlatTriangle(star[i], girdle[inx], crown[inx], ref, material,
          ao: 0.94, layerBias: layerBias);
      if (withBezel) {
        addOutwardFlatTriangle(girdle[i], outerBezel[i], outerBezel[inx], ref,
            bezelMaterial,
            ao: 0.96, layerBias: layerBias * 0.6);
        addOutwardFlatTriangle(girdle[i], outerBezel[inx], girdle[inx], ref,
            bezelMaterial,
            ao: 0.96, layerBias: layerBias * 0.6);
        addOutwardFlatTriangle(outerBezel[i], backBezel[i], backBezel[inx], ref,
            bezelMaterial,
            ao: 0.72, layerBias: layerBias * 0.5);
        addOutwardFlatTriangle(outerBezel[i], backBezel[inx], outerBezel[inx],
            ref, bezelMaterial,
            ao: 0.72, layerBias: layerBias * 0.5);
      }
    }

    if (haloBeads > 0) {
      final trackPts = <Vec3>[];
      final trackRads = <double>[];
      const int segs = 32;
      final beadR = math.min(radiusX, radiusY) * 0.135;
      for (int i = 0; i <= segs; i++) {
        final a = math.pi * 2.0 * i / segs;
        final o = heartPt(a, 1.18);
        trackPts.add(center + n * (height * 0.08) + right * o.dx + up * o.dy);
        trackRads.add(beadR * 0.85);
      }
      addSweptTube(
        points: trackPts,
        radii: trackRads,
        sides: 6,
        material: bezelMaterial,
        layerBias: layerBias * 0.95,
        capEnds: false,
      );
      for (int i = 0; i < haloBeads; i++) {
        final a = math.pi * 2.0 * i / haloBeads;
        final o = heartPt(a, 1.18);
        addSphere(
          center: center + n * (height * 0.16) + right * o.dx + up * o.dy,
          radius: beadR * 0.88,
          stacks: 3,
          slices: 5,
          material: haloMaterial,
          aoBase: 0.75,
          aoTop: 1.0,
          layerBias: layerBias * 1.12,
        );
      }
    }
    addSparklePoint(tablePt + n * 0.016, const Color(0xFFFFFFFF));
  }

  /// Adds a dangling 5-petal blossom charm with configurable petal & center materials.
  void addFivePetalBlossomDrop({
    required Vec3 center,
    required Vec3 normal,
    required Vec3 upAxis,
    required double radius,
    CrownMaterial3d petalMaterial = CrownMaterial3d.enamelBlossom,
    CrownMaterial3d centerMaterial = CrownMaterial3d.goldPolished,
    double layerBias = 0.002,
  }) {
    final n = normal.normalized();
    final up = (upAxis - n * upAxis.dot(n)).normalized();
    final right = up.cross(n).normalized();

    for (int k = 0; k < 5; k++) {
      final a = math.pi * 2.0 * k / 5.0;
      final dir = up * math.cos(a) + right * math.sin(a);
      final sideDir = -up * math.sin(a) + right * math.cos(a);
      final pCenter = center + dir * (radius * 0.56);
      addSphere(
        center: pCenter,
        radius: radius * 0.34,
        stacks: 4,
        slices: 6,
        material: petalMaterial,
        scale: Vec3(
          0.75 + 0.35 * sideDir.x.abs(),
          0.75 + 0.35 * dir.y.abs(),
          0.55 + 0.35 * sideDir.z.abs(),
        ),
        aoBase: 0.78,
        aoTop: 1.0,
        layerBias: layerBias,
      );
    }

    addSphere(
      center: center + n * (radius * 0.16),
      radius: radius * 0.24,
      stacks: 4,
      slices: 6,
      material: centerMaterial,
      aoBase: 0.85,
      aoTop: 1.0,
      layerBias: layerBias * 1.2,
    );
  }

  /// Adds a solid double-sided beveled 3D starburst (e.g. apex celestial star
  /// or embossed sunburst medallion) with alternating long/short rays and center boss.
  void addStarburst3d({
    required Vec3 center,
    required Vec3 normal,
    required Vec3 upAxis,
    required int rayCount,
    required double outerRadius,
    required double altOuterRadius,
    required double innerRadius,
    required double depthHalf,
    required CrownMaterial3d primaryMaterial,
    CrownMaterial3d? altRayMaterial,
    CrownMaterial3d centerBossMaterial = CrownMaterial3d.pearl,
    double bossRadius = 0.0,
    double? topOuterRadius,
    double? bottomOuterRadius,
    double? sideOuterRadius,
    double layerBias = 0.003,
    bool addCenterSparkle = false,
  }) {
    final n = normal.normalized();
    final up = (upAxis - n * upAxis.dot(n)).normalized();
    final right = up.cross(n).normalized();

    final frontApex = center + n * depthHalf;
    final backApex = center - n * depthHalf;
    final totalVerts = rayCount * 2;
    final pts = <Vec3>[];
    for (int i = 0; i < totalVerts; i++) {
      final a = math.pi * 2.0 * i / totalVerts;
      final bool isTip = i.isEven;
      final rayIdx = i ~/ 2;
      double r;
      if (!isTip) {
        r = innerRadius;
      } else if (rayIdx.isOdd) {
        r = altOuterRadius;
      } else if (rayCount == 8 && rayIdx == 0 && topOuterRadius != null) {
        r = topOuterRadius;
      } else if (rayCount == 8 && rayIdx == 4 && bottomOuterRadius != null) {
        r = bottomOuterRadius;
      } else if (rayCount == 8 &&
          (rayIdx == 2 || rayIdx == 6) &&
          sideOuterRadius != null) {
        r = sideOuterRadius;
      } else {
        r = outerRadius;
      }
      pts.add(center + up * (math.cos(a) * r) + right * (math.sin(a) * r));
    }

    for (int i = 0; i < totalVerts; i++) {
      final next = (i + 1) % totalVerts;
      final rayPairIdx = i ~/ 2;
      final mat = (altRayMaterial != null && rayPairIdx.isOdd)
          ? altRayMaterial
          : primaryMaterial;
      addOutwardFlatTriangle(
        frontApex,
        pts[i],
        pts[next],
        center - n * 0.05,
        mat,
        ao: i.isEven ? 1.0 : 0.84,
        layerBias: layerBias,
      );
      addOutwardFlatTriangle(
        backApex,
        pts[next],
        pts[i],
        center + n * 0.05,
        mat,
        ao: 0.90,
        layerBias: layerBias,
      );
    }

    if (bossRadius > 0) {
      addSphere(
        center: center + n * (depthHalf * 0.72),
        radius: bossRadius,
        stacks: 4,
        slices: 6,
        material: centerBossMaterial,
        aoBase: 0.78,
        aoTop: 1.0,
        layerBias: layerBias * 1.3,
      );
      addSphere(
        center: center - n * (depthHalf * 0.65),
        radius: bossRadius * 0.85,
        stacks: 4,
        slices: 6,
        material: centerBossMaterial,
        aoBase: 0.72,
        aoTop: 0.96,
        layerBias: layerBias * 1.3,
      );
    }
    if (addCenterSparkle) {
      addSparklePoint(frontApex + n * 0.015, const Color(0xFFFFFFFF));
    }
  }

  /// Adds a faceted translucent briolette teardrop drop hanging downward.
  void addCrystalBriolette({
    required Vec3 topAttach,
    required double length,
    required double maxRadius,
    int facets = 7,
    CrownMaterial3d material = CrownMaterial3d.crystalBriolette,
    double layerBias = 0.002,
  }) {
    final cap = topAttach;
    final waistY = topAttach.y - length * 0.62;
    final tip = Vec3(topAttach.x, topAttach.y - length, topAttach.z);
    final midCenter = Vec3(topAttach.x, topAttach.y - length * 0.55, topAttach.z);

    final waist = <Vec3>[];
    final upper = <Vec3>[];
    for (int i = 0; i < facets; i++) {
      final a = math.pi * 2.0 * i / facets;
      final ca = math.cos(a);
      final sa = math.sin(a);
      waist.add(Vec3(topAttach.x + ca * maxRadius, waistY, topAttach.z + sa * maxRadius));
      upper.add(
        Vec3(
          topAttach.x + ca * (maxRadius * 0.56),
          topAttach.y - length * 0.28,
          topAttach.z + sa * (maxRadius * 0.56),
        ),
      );
    }

    for (int i = 0; i < facets; i++) {
      final inx = (i + 1) % facets;
      addOutwardFlatTriangle(cap, upper[i], upper[inx], midCenter,
          material,
          ao: 0.96, layerBias: layerBias);
      addOutwardFlatTriangle(upper[i], waist[i], waist[inx], midCenter,
          material,
          ao: 1.0, layerBias: layerBias);
      addOutwardFlatTriangle(upper[i], waist[inx], upper[inx], midCenter,
          material,
          ao: 0.98, layerBias: layerBias);
      addOutwardFlatTriangle(waist[i], tip, waist[inx], midCenter,
          material,
          ao: 0.92, layerBias: layerBias);
    }

    // Gold bail ring at top
    addSphere(
      center: topAttach + const Vec3(0, 0.014, 0),
      radius: maxRadius * 0.45,
      stacks: 4,
      slices: 6,
      material: CrownMaterial3d.goldPolished,
      layerBias: layerBias * 1.1,
    );
  }

  /// Adds a natural hexagonal (or [sides]-sided) terminated crystal prism growing
  /// outward from [baseCenter] along [axisDir] to [totalLength] (sharp apex tip).
  void addQuartzCrystalPrism({
    required Vec3 baseCenter,
    required Vec3 axisDir,
    required double radius,
    required double columnLength,
    required double totalLength,
    required CrownMaterial3d material,
    int sides = 6,
    double taperRatio = 0.78,
    double layerBias = 0.004,
    bool addTipSparkle = false,
  }) {
    final ax = axisDir.normalized();
    final refUp = ax.y.abs() > 0.92 ? const Vec3(1, 0, 0) : const Vec3(0, 1, 0);
    final right = refUp.cross(ax).normalized();
    final fwd = ax.cross(right).normalized();

    final basePts = <Vec3>[];
    final shoulderPts = <Vec3>[];
    for (int i = 0; i < sides; i++) {
      final a = math.pi * 2.0 * i / sides;
      final offset = right * (math.cos(a) * radius) + fwd * (math.sin(a) * radius);
      basePts.add(baseCenter + offset);
      shoulderPts.add(baseCenter + ax * columnLength + offset * taperRatio);
    }
    final tipPt = baseCenter + ax * totalLength;
    final refMid = baseCenter + ax * (columnLength * 0.55);

    for (int i = 0; i < sides; i++) {
      final inx = (i + 1) % sides;
      addOutwardFlatTriangle(
        basePts[i],
        basePts[inx],
        shoulderPts[inx],
        refMid,
        material,
        ao: 0.78,
        layerBias: layerBias,
      );
      addOutwardFlatTriangle(
        basePts[i],
        shoulderPts[inx],
        shoulderPts[i],
        refMid,
        material,
        ao: 0.84,
        layerBias: layerBias,
      );
      addOutwardFlatTriangle(
        shoulderPts[i],
        shoulderPts[inx],
        tipPt,
        refMid,
        material,
        ao: 1.0,
        layerBias: layerBias,
      );
      addOutwardFlatTriangle(
        baseCenter,
        basePts[inx],
        basePts[i],
        refMid,
        material,
        ao: 0.65,
        layerBias: layerBias,
      );
    }
    if (addTipSparkle) {
      addSparklePoint(tipPt, const Color(0xFFFFFFFF));
    }
  }

  CrownMesh3dData build() {
    return CrownMesh3dData(
      positions: Float32List.fromList(_pos),
      normals: Float32List.fromList(_norm),
      ao: Float32List.fromList(_ao),
      vertexMaterials: Uint8List.fromList(_mat),
      indices: Uint16List.fromList(_idx),
      triLayerBias: Float32List.fromList(_bias),
      triDoubleSided: Uint8List.fromList(_doubleSided),
      sparklePoints: Float32List.fromList(_sparkles),
      sparkleColors: Int32List.fromList(_sparkleColors),
      vertexCount: vertexCount,
      triCount: triCount,
      sparkleCount: _sparkleColors.length,
    );
  }
}

/// High-speed GPU triangle rasterizer with PBR-inspired metallic studio
/// reflections, faceted gemstone dispersion, radix depth sort, and zero-GC buffers.
class Crown3dRasterizer {
  static const int _depthBuckets = 2048;

  // Reusable per-isolate scratch buffers sized up dynamically if needed.
  static Float32List _vx = Float32List(0);
  static Float32List _vy = Float32List(0);
  static Float32List _vz = Float32List(0);
  static Float32List _sx = Float32List(0);
  static Float32List _sy = Float32List(0);
  static Float32List _pos2d = Float32List(0);
  static Int32List _colors = Int32List(0);

  static Uint16List _visTriIdx = Uint16List(0);
  static Float32List _visTriDepth = Float32List(0);
  static Uint16List _sortedTriIds = Uint16List(0);
  static Uint16List _sortedIndices = Uint16List(0);
  static final Int32List _bucketCounts = Int32List(_depthBuckets);
  static final Int32List _bucketOffsets = Int32List(_depthBuckets);

  static void _ensureVertexBuffers(int vCount) {
    if (_vx.length >= vCount) return;
    _vx = Float32List(vCount);
    _vy = Float32List(vCount);
    _vz = Float32List(vCount);
    _sx = Float32List(vCount);
    _sy = Float32List(vCount);
    _pos2d = Float32List(vCount * 2);
    _colors = Int32List(vCount);
  }

  static void _ensureTriBuffers(int tCount) {
    if (_visTriIdx.length >= tCount) return;
    _visTriIdx = Uint16List(tCount);
    _visTriDepth = Float32List(tCount);
    _sortedTriIds = Uint16List(tCount);
    _sortedIndices = Uint16List(tCount * 3);
  }

  static int _packRgb(int r, int g, int b, [int a = 255]) =>
      ((a & 0xFF) << 24) |
      ((r.clamp(0, 255)) << 16) |
      ((g.clamp(0, 255)) << 8) |
      (b.clamp(0, 255));

  static int _lerpArgb(int c0, int c1, double t) {
    final f = t.clamp(0.0, 1.0);
    final r0 = (c0 >> 16) & 0xFF;
    final g0 = (c0 >> 8) & 0xFF;
    final b0 = c0 & 0xFF;
    final r1 = (c1 >> 16) & 0xFF;
    final g1 = (c1 >> 8) & 0xFF;
    final b1 = c1 & 0xFF;
    return _packRgb(
      (r0 + (r1 - r0) * f).round(),
      (g0 + (g1 - g0) * f).round(),
      (b0 + (b1 - b0) * f).round(),
    );
  }

  static double _smoothstep(double e0, double e1, double x) {
    final t = ((x - e0) / (e1 - e0)).clamp(0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
  }

  /// Shades a single transformed vertex in view space (+X right, +Y up, +Z cam),
  /// optionally modulating with a studio [lightingPreset].
  static int _shadeVertex(
    int matIdx,
    double x,
    double y,
    double z,
    double nx,
    double ny,
    double nz,
    double ao,
    double camDist,
    CrownLightingPreset3d lightingPreset,
  ) {
    final baseCol = _shadeVertexBase(
      matIdx,
      x,
      y,
      z,
      nx,
      ny,
      nz,
      ao,
      camDist,
    );
    if (lightingPreset == CrownLightingPreset3d.royalGold) {
      return baseCol;
    }
    return _applyLightingPreset(baseCol, nx, ny, nz, ao, lightingPreset);
  }

  static int _applyLightingPreset(
    int col,
    double nx,
    double ny,
    double nz,
    double ao,
    CrownLightingPreset3d preset,
  ) {
    final facing = nz.clamp(0.0, 1.0);
    final rim = math.pow(1.0 - facing, 2.0).toDouble();
    final topKey = (ny * 0.5 + 0.5).clamp(0.0, 1.0);
    final sideBias = (nx * 0.5 + 0.5).clamp(0.0, 1.0);
    switch (preset) {
      case CrownLightingPreset3d.royalGold:
        return col;
      case CrownLightingPreset3d.moonlitViolet:
        // Cool silvery-violet moonlight key + amethyst rim wash
        final coolWash = _lerpArgb(col, 0xFF9E7BFF, (0.14 + 0.12 * topKey) * ao);
        return _lerpArgb(coolWash, 0xFFD9C4FF, (rim * 0.42).clamp(0.0, 0.5));
      case CrownLightingPreset3d.imperialRuby:
        // Warm candlelit rose-ruby glow with fiery crimson edge rim
        final rubyWash = _lerpArgb(col, 0xFFFF3864, (0.12 + 0.14 * sideBias) * ao);
        return _lerpArgb(rubyWash, 0xFFFFB2C8, (rim * 0.40).clamp(0.0, 0.48));
      case CrownLightingPreset3d.obsidianGallery:
        // Dramatic museum contrast: deepened mid-tones + crisp ice-cyan silhouette rim
        final shadowPull = _lerpArgb(0xFF0A0D16, col, 0.68 + 0.32 * topKey);
        return _lerpArgb(shadowPull, 0xFF8BE9FF, (rim * 0.48).clamp(0.0, 0.54));
    }
  }

  static int _shadeVertexBase(
    int matIdx,
    double x,
    double y,
    double z,
    double nx,
    double ny,
    double nz,
    double ao,
    double camDist,
  ) {
    // Perspective view direction toward camera at (0, 0, camDist)
    final vdx = -x;
    final vdy = -y;
    final vdz = camDist - z;
    final vLen = math.sqrt(vdx * vdx + vdy * vdy + vdz * vdz);
    final invV = vLen > 1e-6 ? (1.0 / vLen) : 1.0;
    final vx = vdx * invV;
    final vy = vdy * invV;
    final vz = vdz * invV;

    final nDotV = (nx * vx + ny * vy + nz * vz).clamp(0.0, 1.0);
    final fresnel = math.pow(1.0 - nDotV, 2.3).toDouble();

    // Reflection vector R = 2*(N·V)*N - V
    final twoNV = 2.0 * nDotV;
    final rx = twoNV * nx - vx;
    final ry = twoNV * ny - vy;
    final rz = twoNV * nz - vz;

    // Three-point jewelry studio lighting
    // Key light: upper-left-front warm studio softbox (-0.42, 0.72, 0.55)
    const lx1 = -0.421, ly1 = 0.721, lz1 = 0.551;
    // Fill light: right-front (-warm/champagne) (0.68, 0.34, 0.65)
    const lx2 = 0.680, ly2 = 0.340, lz2 = 0.649;
    // Cool back rim: (0.0, 0.74, -0.67)
    const lx3 = 0.0, ly3 = 0.740, lz3 = -0.672;

    final ndl1 = (nx * lx1 + ny * ly1 + nz * lz1).clamp(0.0, 1.0);
    final ndl2 = (nx * lx2 + ny * ly2 + nz * lz2).clamp(0.0, 1.0);
    final ndl3 = (nx * lx3 + ny * ly3 + nz * lz3).clamp(0.0, 1.0);

    // Halfway vectors for Blinn-Phong specular
    var hx1 = lx1 + vx, hy1 = ly1 + vy, hz1 = lz1 + vz;
    final hl1 = math.sqrt(hx1 * hx1 + hy1 * hy1 + hz1 * hz1);
    final nDotH1 = hl1 > 1e-6
        ? ((nx * hx1 + ny * hy1 + nz * hz1) / hl1).clamp(0.0, 1.0)
        : 0.0;

    var hx2 = lx2 + vx, hy2 = ly2 + vy, hz2 = lz2 + vz;
    final hl2 = math.sqrt(hx2 * hx2 + hy2 * hy2 + hz2 * hz2);
    final nDotH2 = hl2 > 1e-6
        ? ((nx * hx2 + ny * hy2 + nz * hz2) / hl2).clamp(0.0, 1.0)
        : 0.0;

    final double sNx = nx, sNy = ny, sNz = nz;

    final mat = CrownMaterial3d.values[matIdx];

    if (mat == CrownMaterial3d.goldPolished ||
        mat == CrownMaterial3d.goldRecessed ||
        mat == CrownMaterial3d.champagneGold ||
        mat == CrownMaterial3d.champagneRecessed ||
        mat == CrownMaterial3d.roseGold ||
        mat == CrownMaterial3d.roseGoldRecessed ||
        mat == CrownMaterial3d.blushRoseSilver ||
        mat == CrownMaterial3d.blushRoseRecessed) {
      // Analytical HDRI studio environment reflection for 24K gold, champagne, rose gold, or blush pink-silver
      final isRecessed = mat == CrownMaterial3d.goldRecessed ||
          mat == CrownMaterial3d.champagneRecessed ||
          mat == CrownMaterial3d.roseGoldRecessed ||
          mat == CrownMaterial3d.blushRoseRecessed;
      final horizonBand = _smoothstep(-0.14, 0.16, ry);
      final skySoftbox =
          math.pow((rx * -0.35 + ry * 0.75 + rz * 0.56).clamp(0.0, 1.0), 7.0)
              .toDouble();
      final sideStrip =
          math.pow((rx * 0.75 + ry * 0.28 + rz * 0.60).clamp(0.0, 1.0), 10.0)
              .toDouble();
      final backHalo =
          math.pow((ry * 0.65 - rz * 0.76).clamp(0.0, 1.0), 5.0).toDouble();

      final specMain = math.pow(nDotH1, isRecessed ? 28.0 : 48.0).toDouble();
      final specFill = math.pow(nDotH2, isRecessed ? 22.0 : 34.0).toDouble();

      double energy = 0.22 +
          horizonBand * 0.34 +
          ndl1 * 0.26 +
          ndl2 * 0.14 +
          ndl3 * 0.10 +
          skySoftbox * 0.42 +
          sideStrip * 0.28 +
          backHalo * 0.16 +
          fresnel * 0.24;

      if (isRecessed) {
        energy *= 0.66;
      }
      energy *= (0.30 + 0.70 * ao);

      final (int shadowCol, int midCol, int brightCol, int paleSpec) = switch (mat) {
        CrownMaterial3d.champagneGold => (0xFF453A30, 0xFF9C8B76, 0xFFE3D3BB, 0xFFFFF8EF),
        CrownMaterial3d.champagneRecessed => (0xFF2B231D, 0xFF9C8B76, 0xFFE3D3BB, 0xFFFFF8EF),
        CrownMaterial3d.roseGold => (0xFF562319, 0xFFB86952, 0xFFF3AC93, 0xFFFFECE5),
        CrownMaterial3d.roseGoldRecessed => (0xFF33140E, 0xFFB86952, 0xFFF3AC93, 0xFFFFECE5),
        CrownMaterial3d.blushRoseSilver => (0xFF5E2F49, 0xFFB97696, 0xFFF7CBE0, 0xFFFFF6FB),
        CrownMaterial3d.blushRoseRecessed => (0xFF3B1A2D, 0xFFB97696, 0xFFF7CBE0, 0xFFFFF6FB),
        CrownMaterial3d.goldRecessed => (0xFF281301, 0xFFC2800E, 0xFFF7D04D, 0xFFFFF8D2),
        _ => (0xFF422102, 0xFFC2800E, 0xFFF7D04D, 0xFFFFF8D2),
      };

      int col;
      if (energy < 0.40) {
        col = _lerpArgb(shadowCol, midCol, energy / 0.40);
      } else if (energy < 0.78) {
        col = _lerpArgb(midCol, brightCol, (energy - 0.40) / 0.38);
      } else {
        col = _lerpArgb(brightCol, paleSpec, (energy - 0.78) / 0.42);
      }

      final hotSpec = (specMain * 0.92 + specFill * 0.55) * (isRecessed ? 0.35 : 1.0) * ao;
      if (hotSpec > 0.02) {
        col = _lerpArgb(col, 0xFFFFFFFF, (hotSpec * 0.90).clamp(0.0, 0.95));
      }
      return col;
    }

    if (mat == CrownMaterial3d.silverPlatinum ||
        mat == CrownMaterial3d.darkGunmetal) {
      // Bright cool silvery-white platinum OR dark gothic smoked gunmetal steel
      final isGunmetal = mat == CrownMaterial3d.darkGunmetal;
      final horizonBand = _smoothstep(-0.14, 0.16, ry);
      final skySoftbox =
          math.pow((rx * -0.35 + ry * 0.75 + rz * 0.56).clamp(0.0, 1.0), 7.0)
              .toDouble();
      final sideStrip =
          math.pow((rx * 0.75 + ry * 0.28 + rz * 0.60).clamp(0.0, 1.0), 10.0)
              .toDouble();
      final specMain = math.pow(nDotH1, 56.0).toDouble();
      final specFill = math.pow(nDotH2, 36.0).toDouble();
      final energy = (0.24 +
              horizonBand * 0.36 +
              ndl1 * 0.26 +
              ndl2 * 0.16 +
              ndl3 * 0.14 +
              skySoftbox * 0.42 +
              sideStrip * 0.28 +
              fresnel * 0.28) *
          (0.32 + 0.68 * ao);

      final int shadowCol = isGunmetal ? 0xFF1A1E2A : 0xFF4A5362;
      final int midSilver = isGunmetal ? 0xFF5D667B : 0xFFB8C4D4;
      final int brightSilver = isGunmetal ? 0xFFBFCADB : 0xFFEAF2FA;
      int col;
      if (energy < 0.42) {
        col = _lerpArgb(shadowCol, midSilver, energy / 0.42);
      } else if (energy < 0.80) {
        col = _lerpArgb(midSilver, brightSilver, (energy - 0.42) / 0.38);
      } else {
        col = _lerpArgb(
          brightSilver,
          isGunmetal ? 0xFFE6ECF7 : 0xFFFFFFFF,
          (energy - 0.80) / 0.35,
        );
      }
      final hotSpec = (specMain * (isGunmetal ? 0.68 : 0.95) + specFill * 0.48) * ao;
      if (hotSpec > 0.02) {
        col = _lerpArgb(col, 0xFFFFFFFF, hotSpec.clamp(0.0, 0.96));
      }
      return col;
    }

    if (mat == CrownMaterial3d.obsidianOnyx) {
      // Deep velvet-satin jet onyx cabochon plaque maximizing jewel contrast
      final wrap = ((sNx * lx1 + sNy * ly1 + sNz * lz1) * 0.5 + 0.5).clamp(0.0, 1.0);
      final spec = math.pow(nDotH1, 42.0).toDouble() * 0.22;
      final shade = ((0.20 + wrap * 0.65) * ao).clamp(0.0, 1.0);
      int col = shade < 0.55
          ? _lerpArgb(0xFF06060B, 0xFF0F101A, shade / 0.55)
          : _lerpArgb(0xFF0F101A, 0xFF1D2030, (shade - 0.55) / 0.45);
      col = _lerpArgb(col, 0xFF3E4463, (fresnel * 0.24).clamp(0.0, 0.28));
      if (spec > 0.02) {
        col = _lerpArgb(col, 0xFFCFD8EE, spec.clamp(0.0, 0.35));
      }
      return col;
    }

    if (mat == CrownMaterial3d.darkVioletEnamel ||
        mat == CrownMaterial3d.plumEnamel) {
      // Deep enamel infill behind dark silver or rose-gold scroll webbing
      final isPlum = mat == CrownMaterial3d.plumEnamel;
      final wrap = ((sNx * lx1 + sNy * ly1 + sNz * lz1) * 0.5 + 0.5).clamp(0.0, 1.0);
      final spec = math.pow(nDotH1, 24.0).toDouble() * 0.42;
      final shade = ((0.22 + wrap * 0.68 + ndl3 * 0.14) * ao).clamp(0.0, 1.1);
      final shadow = isPlum ? 0xFF24041D : 0xFF15042B;
      final mid = isPlum ? 0xFF581247 : 0xFF3E106B;
      final bright = isPlum ? 0xFF912E78 : 0xFF7B2BC2;
      final rim = isPlum ? 0xFFC766AF : 0xFFAE68E8;
      final specCol = isPlum ? 0xFFFFD8F4 : 0xFFEAD4FF;
      int col = shade < 0.55
          ? _lerpArgb(shadow, mid, shade / 0.55)
          : _lerpArgb(mid, bright, (shade - 0.55) / 0.45);
      col = _lerpArgb(col, rim, (fresnel * 0.28).clamp(0.0, 0.35));
      if (spec > 0.02) {
        col = _lerpArgb(col, specCol, spec.clamp(0.0, 0.75));
      }
      return col;
    }

    if (mat == CrownMaterial3d.pearl ||
        mat == CrownMaterial3d.enamelBlossom ||
        mat == CrownMaterial3d.tahitianPearl ||
        mat == CrownMaterial3d.petalPink) {
      final wrap = ((sNx * lx1 + sNy * ly1 + sNz * lz1) * 0.5 + 0.5).clamp(0.0, 1.0);
      final spec = math.pow(nDotH1, 28.0).toDouble() * 0.72 +
          math.pow(nDotH2, 20.0).toDouble() * 0.34;
      final (int shadow, int mid, int lit, int rimTint) = switch (mat) {
        CrownMaterial3d.tahitianPearl => (0xFF20252E, 0xFF6D7688, 0xFFC8D2E3, 0xFF98A9C6),
        CrownMaterial3d.pearl => (0xFF9C8470, 0xFFF4E8D8, 0xFFFFFCF7, 0xFFFDE4D8),
        CrownMaterial3d.petalPink => (0xFF7B1F34, 0xFFE57E92, 0xFFFFD8E2, 0xFFFFB2C2),
        _ => (0xFFAC9578, 0xFFFDF3E2, 0xFFFFFFFF, 0xFFFDE4D8),
      };
      final shade = ((0.22 + wrap * 0.72 + ndl3 * 0.14) * ao).clamp(0.0, 1.15);
      int col = shade < 0.52
          ? _lerpArgb(shadow, mid, shade / 0.52)
          : _lerpArgb(mid, lit, (shade - 0.52) / 0.48);
      col = _lerpArgb(
        col,
        rimTint,
        (fresnel * 0.28).clamp(0.0, 0.32),
      );
      if (spec > 0.02) {
        col = _lerpArgb(col, 0xFFFFFFFF, spec.clamp(0.0, 0.94));
      }
      return col;
    }

    if (mat == CrownMaterial3d.moonstoneOpal) {
      // Adularescent milky rainbow moonstone cabochon: cool sky-blue belly flash,
      // milky white core, warm peach-gold fire near grazing edges, crisp catchlight
      final blueFlash =
          math.pow((sNx * 0.35 - sNy * 0.40 + sNz * 0.84).clamp(0.0, 1.0), 2.4).toDouble();
      final warmFire =
          math.pow((-sNx * 0.62 - sNy * 0.25 + sNz * 0.74).clamp(0.0, 1.0), 3.6).toDouble();
      final spec = math.pow(nDotH1, 56.0).toDouble() * 0.98 +
          math.pow(nDotH2, 34.0).toDouble() * 0.45;
      final base = ((0.35 + ndl1 * 0.45 + ndl3 * 0.18) * ao).clamp(0.0, 1.0);
      int col = base < 0.45
          ? _lerpArgb(0xFF83B1D8, 0xFFD9EEFF, base / 0.45)
          : _lerpArgb(0xFFD9EEFF, 0xFFF7FAFF, (base - 0.45) / 0.55);
      col = _lerpArgb(col, 0xFF66B3FF, (blueFlash * 0.48 + fresnel * 0.22).clamp(0.0, 0.62));
      col = _lerpArgb(col, 0xFFFFE5CA, (warmFire * 0.42).clamp(0.0, 0.42));
      if (spec > 0.02) {
        col = _lerpArgb(col, 0xFFFFFFFF, spec.clamp(0.0, 0.98));
      }
      return col;
    }

    if (mat == CrownMaterial3d.crimsonVelvet) {
      // Plush royal crimson velvet cap: deep burgundy shadows + soft fibrous grazing sheen
      final wrap = ((sNx * lx1 + sNy * ly1 + sNz * lz1) * 0.5 + 0.5).clamp(0.0, 1.0);
      final shade = ((0.18 + wrap * 0.68 + ndl3 * 0.16) * ao).clamp(0.0, 1.05);
      int col = shade < 0.55
          ? _lerpArgb(0xFF1F0006, 0xFF560211, shade / 0.55)
          : _lerpArgb(0xFF560211, 0xFF8C0E24, (shade - 0.55) / 0.45);
      col = _lerpArgb(col, 0xFFB82B40, (fresnel * 0.55).clamp(0.0, 0.52));
      return col;
    }

    // Faceted translucent gemstones & briolette crystals
    final int darkCore;
    final int midBody;
    final int brightBounce;
    switch (mat) {
      case CrownMaterial3d.skySapphire:
        darkCore = 0xFF0E3E99;
        midBody = 0xFF56AAF9;
        brightBounce = 0xFFE5F7FF;
        break;
      case CrownMaterial3d.citrineGold:
        darkCore = 0xFF6B2400;
        midBody = 0xFFF29204;
        brightBounce = 0xFFFFF59C;
        break;
      case CrownMaterial3d.emeraldGreen:
        darkCore = 0xFF034424;
        midBody = 0xFF0FA95E;
        brightBounce = 0xFF83F7B5;
        break;
      case CrownMaterial3d.rubyPink:
        darkCore = 0xFF5F0330;
        midBody = 0xFFD91776;
        brightBounce = 0xFFFF9BD2;
        break;
      case CrownMaterial3d.amethystPurple:
        darkCore = 0xFF3E076E;
        midBody = 0xFF8D32DF;
        brightBounce = 0xFFE3AFFF;
        break;
      case CrownMaterial3d.royalDarkAmethyst:
        darkCore = 0xFF1A0234;
        midBody = 0xFF6B11B8;
        brightBounce = 0xFFE39BFF;
        break;
      case CrownMaterial3d.magentaGeode:
        darkCore = 0xFF3E0059;
        midBody = 0xFFC51BD2;
        brightBounce = 0xFFFF9CFF;
        break;
      case CrownMaterial3d.orchidCrystal:
        darkCore = 0xFF4D1066;
        midBody = 0xFFCC68E6;
        brightBounce = 0xFFFFF8FF;
        break;
      case CrownMaterial3d.sapphireBlue:
        darkCore = 0xFF081A63;
        midBody = 0xFF1E52D4;
        brightBounce = 0xFF85B7FF;
        break;
      case CrownMaterial3d.aquaBlue:
        darkCore = 0xFF064C63;
        midBody = 0xFF14B4D8;
        brightBounce = 0xFF9CF8FF;
        break;
      case CrownMaterial3d.garnetRed:
        darkCore = 0xFF5D0802;
        midBody = 0xFFD8250D;
        brightBounce = 0xFFFF946C;
        break;
      case CrownMaterial3d.royalCrimsonRuby:
        darkCore = 0xFF3A0008;
        midBody = 0xFFB8071E;
        brightBounce = 0xFFFF727A;
        break;
      case CrownMaterial3d.diamondWhite:
        darkCore = 0xFF7D90A8;
        midBody = 0xFFE3EEF9;
        brightBounce = 0xFFFFFFFF;
        break;
      case CrownMaterial3d.crystalBriolette:
        darkCore = 0xFF7B9AB8;
        midBody = 0xFFCDE6F7;
        brightBounce = 0xFFFFFFFF;
        break;
      case CrownMaterial3d.opalRainbow:
        darkCore = 0xFF5FA2C4;
        midBody = 0xFFD9F3F8;
        brightBounce = 0xFFFFF4EA;
        break;
      case CrownMaterial3d.fireLabradorite:
        darkCore = 0xFF0A144D;
        midBody = 0xFF285CE8;
        brightBounce = 0xFFFFAE28;
        break;
      case CrownMaterial3d.peridotGreen:
        darkCore = 0xFF3E6800;
        midBody = 0xFFAEE20C;
        brightBounce = 0xFFF4FF9A;
        break;
      case CrownMaterial3d.fireOpal:
        darkCore = 0xFFB82A00;
        midBody = 0xFFFF7806;
        brightBounce = 0xFFFFEE72;
        break;
      default:
        darkCore = 0xFF4F2C04;
        midBody = 0xFFD4AF37;
        brightBounce = 0xFFFFF5C0;
    }

    // Internal pavilion bounce opposes direct reflection to create lively facet contrast
    final facetTilt = (ndl1 * 0.65 + (1.0 - ndl2) * 0.25 + (rx * 0.5 + 0.5) * 0.35);
    final glint = math.pow(nDotH1, 88.0).toDouble() * 1.15 +
        math.pow(nDotH2, 70.0).toDouble() * 0.70 +
        math.pow((sNx * rx + sNy * ry + sNz * rz).clamp(0.0, 1.0), 22.0) * 0.25;

    final tone = (0.18 + facetTilt * 0.72 * ao).clamp(0.0, 1.1);
    int col = tone < 0.45
        ? _lerpArgb(darkCore, midBody, tone / 0.45)
        : _lerpArgb(midBody, brightBounce, (tone - 0.45) / 0.55);
    col = _lerpArgb(col, brightBounce, (fresnel * 0.40).clamp(0.0, 0.45));
    if (glint > 0.03) {
      col = _lerpArgb(col, 0xFFFFFFFF, glint.clamp(0.0, 0.98));
    }
    return col;
  }

  /// Renders [mesh] onto [canvas] inside [size] at Euler camera angles ([yaw], [pitch]).
  static void paint({
    required Canvas canvas,
    required Size size,
    required CrownMesh3dData mesh,
    required double yaw,
    required double pitch,
    required Color glowColor,
    bool enableShadow = true,
    double zoom = 1.0,
    bool wireframeOverlay = false,
    CrownLightingPreset3d lightingPreset = CrownLightingPreset3d.royalGold,
  }) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.5;
    final cy = h * 0.5 + (enableShadow ? (-h * 0.02) : 0.0);

    // Subtle grounded contact shadow & royal halo beneath the 3D object
    if (enableShadow) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx + math.sin(yaw) * w * 0.02, cy + h * 0.385),
          width: w * 0.66 * zoom.clamp(0.8, 1.2),
          height: (w * 0.14 * (1.0 - pitch * 0.30)).clamp(w * 0.06, w * 0.24),
        ),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.48)
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            (w * 0.042).clamp(1.5, 11.0),
          ),
      );
    }

    if (glowColor.a > 0) {
      final auraRect = Rect.fromCenter(
        center: Offset(cx, cy),
        width: w * 0.96,
        height: h * 0.86,
      );
      canvas.drawOval(
        auraRect,
        Paint()
          ..shader = RadialGradient(
            colors: [
              glowColor.withValues(alpha: enableShadow ? 0.16 : 0.10),
              glowColor.withValues(alpha: 0.03),
              Colors.transparent,
            ],
            stops: const [0.0, 0.55, 1.0],
          ).createShader(auraRect),
      );
    }

    final vCount = mesh.vertexCount;
    final tCount = mesh.triCount;
    _ensureVertexBuffers(vCount);
    _ensureTriBuffers(tCount);

    final cosY = math.cos(yaw);
    final sinY = math.sin(yaw);
    final cosP = math.cos(pitch);
    final sinP = math.sin(pitch);

    const double camDist = 4.9;
    final minDim = math.min(w, h);
    final projScale = minDim * (enableShadow ? 0.365 : 0.385) * zoom * camDist;

    final pos = mesh.positions;
    final nrm = mesh.normals;
    final aoArr = mesh.ao;
    final matArr = mesh.vertexMaterials;

    double minZ = 1e9;
    double maxZ = -1e9;

    // 1. Transform vertices & evaluate metallic/gem shader in view space
    for (int i = 0; i < vCount; i++) {
      final i3 = i * 3;
      final px = pos[i3];
      final py = pos[i3 + 1];
      final pz = pos[i3 + 2];

      final x1 = px * cosY + pz * sinY;
      final z1 = -px * sinY + pz * cosY;
      final y2 = py * cosP + z1 * sinP;
      final z2 = z1 * cosP - py * sinP;
      final x2 = x1;

      _vx[i] = x2;
      _vy[i] = y2;
      _vz[i] = z2;

      if (z2 < minZ) minZ = z2;
      if (z2 > maxZ) maxZ = z2;

      final invDz = 1.0 / (camDist - z2);
      final sx = cx + x2 * projScale * invDz;
      final sy = cy - y2 * projScale * invDz;
      _sx[i] = sx;
      _sy[i] = sy;
      _pos2d[i * 2] = sx;
      _pos2d[i * 2 + 1] = sy;

      final onx = nrm[i3];
      final ony = nrm[i3 + 1];
      final onz = nrm[i3 + 2];

      final nx1 = onx * cosY + onz * sinY;
      final nz1 = -onx * sinY + onz * cosY;
      final ny2 = ony * cosP + nz1 * sinP;
      final nz2 = nz1 * cosP - ony * sinP;
      final nx2 = nx1;

      _colors[i] = _shadeVertex(
        matArr[i],
        x2,
        y2,
        z2,
        nx2,
        ny2,
        nz2,
        aoArr[i],
        camDist,
        lightingPreset,
      );
    }

    // 2. Cull back-faces & collect visible triangles with Painter depth key
    final indices = mesh.indices;
    final biasArr = mesh.triLayerBias;
    final dsArr = mesh.triDoubleSided;

    int visCount = 0;
    double visMinZ = 1e9;
    double visMaxZ = -1e9;

    for (int t = 0; t < tCount; t++) {
      final t3 = t * 3;
      final a = indices[t3];
      final b = indices[t3 + 1];
      final c = indices[t3 + 2];

      final ax = _sx[a], ay = _sy[a];
      final bx = _sx[b], by = _sy[b];
      final cx2 = _sx[c], cy2 = _sy[c];

      // Screen cross product (positive-Y down): CCW outward in 3D yields cross < 0
      final cross2d = (bx - ax) * (cy2 - ay) - (by - ay) * (cx2 - ax);
      if (dsArr[t] == 0 && cross2d >= -1e-4) continue;
      if (cross2d.abs() < 1e-4) continue;

      final depth = (_vz[a] + _vz[b] + _vz[c]) * (1.0 / 3.0) + biasArr[t];
      _visTriIdx[visCount] = t;
      _visTriDepth[visCount] = depth;
      if (depth < visMinZ) visMinZ = depth;
      if (depth > visMaxZ) visMaxZ = depth;
      visCount++;
    }

    if (visCount == 0) return;

    // 3. Linear-time radix counting sort back-to-front (smaller Z drawn first)
    _bucketCounts.fillRange(0, _depthBuckets, 0);
    final zRange = (visMaxZ - visMinZ).clamp(1e-5, 100.0);
    final zScale = (_depthBuckets - 1) / zRange;

    for (int k = 0; k < visCount; k++) {
      final bucket = ((_visTriDepth[k] - visMinZ) * zScale)
          .round()
          .clamp(0, _depthBuckets - 1);
      _bucketCounts[bucket]++;
    }

    int accum = 0;
    for (int b = 0; b < _depthBuckets; b++) {
      _bucketOffsets[b] = accum;
      accum += _bucketCounts[b];
    }

    for (int k = 0; k < visCount; k++) {
      final bucket = ((_visTriDepth[k] - visMinZ) * zScale)
          .round()
          .clamp(0, _depthBuckets - 1);
      final dest = _bucketOffsets[bucket]++;
      _sortedTriIds[dest] = _visTriIdx[k];
    }

    // 4. Write sorted index slice and submit single GPU drawVertices call
    for (int k = 0; k < visCount; k++) {
      final t3 = _sortedTriIds[k] * 3;
      final k3 = k * 3;
      _sortedIndices[k3] = indices[t3];
      _sortedIndices[k3 + 1] = indices[t3 + 1];
      _sortedIndices[k3 + 2] = indices[t3 + 2];
    }

    final drawIndices = Uint16List.sublistView(_sortedIndices, 0, visCount * 3);
    final drawPos = Float32List.sublistView(_pos2d, 0, vCount * 2);
    final drawCols = Int32List.sublistView(_colors, 0, vCount);

    final vertices = ui.Vertices.raw(
      VertexMode.triangles,
      drawPos,
      colors: drawCols,
      indices: drawIndices,
    );

    canvas.drawVertices(
      vertices,
      BlendMode.dst,
      Paint()..isAntiAlias = true,
    );

    if (wireframeOverlay) {
      final wfPaint = Paint()
        ..color = Colors.amberAccent.withValues(alpha: 0.25)
        ..strokeWidth = 0.6
        ..style = PaintingStyle.stroke;
      for (int k = 0; k < visCount; k += 2) {
        final k3 = k * 3;
        final a = drawIndices[k3];
        final b = drawIndices[k3 + 1];
        final c = drawIndices[k3 + 2];
        final path = Path()
          ..moveTo(_sx[a], _sy[a])
          ..lineTo(_sx[b], _sy[b])
          ..lineTo(_sx[c], _sy[c])
          ..close();
        canvas.drawPath(path, wfPaint);
      }
    }

    // 5. Crisp starlight specular glints on front-facing hero gemstones
    if (minDim >= 96 && mesh.sparkleCount > 0) {
      final sp = mesh.sparklePoints;
      final sc = mesh.sparkleColors;
      for (int s = 0; s < mesh.sparkleCount; s++) {
        final s3 = s * 3;
        final x1 = sp[s3] * cosY + sp[s3 + 2] * sinY;
        final z1 = -sp[s3] * sinY + sp[s3 + 2] * cosY;
        final y2 = sp[s3 + 1] * cosP + z1 * sinP;
        final z2 = z1 * cosP - sp[s3 + 1] * sinP;
        if (z2 < 0.15) continue;
        final invDz = 1.0 / (camDist - z2);
        final px = cx + x1 * projScale * invDz;
        final py = cy - y2 * projScale * invDz;
        final flare = (0.35 + 0.65 * z2).clamp(0.0, 1.0);
        final arm = (minDim * 0.024 * flare).clamp(2.0, 7.0);
        final col = Color(sc[s]).withValues(alpha: 0.55 * flare);
        final starPaint = Paint()
          ..color = col
          ..strokeWidth = 1.1
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(px - arm, py), Offset(px + arm, py), starPaint);
        canvas.drawLine(Offset(px, py - arm), Offset(px, py + arm), starPaint);
        canvas.drawCircle(
          Offset(px, py),
          arm * 0.28,
          Paint()..color = Colors.white.withValues(alpha: 0.68 * flare),
        );
      }
    }

    vertices.dispose();
  }
}

/// Studio lighting presets available across the 3D Crown Armory & Inspect Vault.
enum CrownLightingPreset3d {
  royalGold(
    id: 'royalGold',
    label: 'Studio Gold',
    shortLabel: 'GOLD',
    accentColor: Color(0xFFFFD700),
  ),
  moonlitViolet(
    id: 'moonlitViolet',
    label: 'Moonlit Violet',
    shortLabel: 'MOONLIT',
    accentColor: Color(0xFFB388FF),
  ),
  imperialRuby(
    id: 'imperialRuby',
    label: 'Imperial Ruby',
    shortLabel: 'RUBY',
    accentColor: Color(0xFFFF4081),
  ),
  obsidianGallery(
    id: 'obsidianGallery',
    label: 'Obsidian Gallery',
    shortLabel: 'OBSIDIAN',
    accentColor: Color(0xFF40E0FF),
  );

  final String id;
  final String label;
  final String shortLabel;
  final Color accentColor;

  const CrownLightingPreset3d({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.accentColor,
  });
}

/// Reusable CustomPainter that renders any [CrownMesh3dData] with full yaw,
/// pitch, zoom, wireframe overlay, and studio [lightingPreset].
class CrownMesh3dPainter extends CustomPainter {
  final CrownMesh3dData mesh;
  final double yaw;
  final double pitch;
  final Color glowColor;
  final bool enableShadow;
  final double zoom;
  final bool wireframeOverlay;
  final CrownLightingPreset3d lightingPreset;

  const CrownMesh3dPainter({
    required this.mesh,
    required this.yaw,
    required this.pitch,
    required this.glowColor,
    this.enableShadow = true,
    this.zoom = 1.0,
    this.wireframeOverlay = false,
    this.lightingPreset = CrownLightingPreset3d.royalGold,
  });

  @override
  void paint(Canvas canvas, Size size) {
    Crown3dRasterizer.paint(
      canvas: canvas,
      size: size,
      mesh: mesh,
      yaw: yaw,
      pitch: pitch,
      glowColor: glowColor,
      enableShadow: enableShadow,
      zoom: zoom,
      wireframeOverlay: wireframeOverlay,
      lightingPreset: lightingPreset,
    );
  }

  @override
  bool shouldRepaint(covariant CrownMesh3dPainter old) =>
      !identical(old.mesh, mesh) ||
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.glowColor != glowColor ||
      old.enableShadow != enableShadow ||
      old.zoom != zoom ||
      old.wireframeOverlay != wireframeOverlay ||
      old.lightingPreset != lightingPreset;
}
