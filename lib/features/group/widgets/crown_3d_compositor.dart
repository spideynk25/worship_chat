import 'dart:math' as math;
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';
import 'package:worship_chat/features/group/widgets/family_crest_3d.dart';

/// Per-crown 3D mounting socket specification so any of the 14 Royal Family
/// Crests can be fused flush onto the hero centerpiece of any of the 14 Rank Crowns.
class CrownFamilyMountSpec3d {
  final String crownKey;
  final Vec3 center;
  final double crestRadius;
  final double tiltRad;
  final CrownMaterial3d bezelMetal;
  final bool pearlAccent;

  const CrownFamilyMountSpec3d({
    required this.crownKey,
    required this.center,
    this.crestRadius = 0.140,
    this.tiltRad = -0.045,
    this.bezelMetal = CrownMaterial3d.goldPolished,
    this.pearlAccent = false,
  });

  static const Map<String, CrownFamilyMountSpec3d> socketsByKey = {
    'aura_elixiria': CrownFamilyMountSpec3d(
      crownKey: 'aura_elixiria',
      center: Vec3(0, -0.15, 0.980),
      crestRadius: 0.162,
      tiltRad: -0.04,
      bezelMetal: CrownMaterial3d.goldPolished,
      pearlAccent: true,
    ),
    'core_supreme': CrownFamilyMountSpec3d(
      crownKey: 'core_supreme',
      center: Vec3(0, -0.19, 0.950),
      crestRadius: 0.160,
      tiltRad: -0.04,
      bezelMetal: CrownMaterial3d.goldPolished,
    ),
    'supreme_goddess': CrownFamilyMountSpec3d(
      crownKey: 'supreme_goddess',
      center: Vec3(0, -0.19, 0.960),
      crestRadius: 0.154,
      tiltRad: -0.04,
      bezelMetal: CrownMaterial3d.goldPolished,
      pearlAccent: true,
    ),
    'golden_blossom': CrownFamilyMountSpec3d(
      crownKey: 'golden_blossom',
      center: Vec3(0, -0.20, 0.962),
      crestRadius: 0.148,
      tiltRad: -0.04,
      bezelMetal: CrownMaterial3d.goldPolished,
      pearlAccent: true,
    ),
    'goddess': CrownFamilyMountSpec3d(
      crownKey: 'goddess',
      center: Vec3(0, -0.175, 0.968),
      crestRadius: 0.154,
      tiltRad: -0.04,
      bezelMetal: CrownMaterial3d.goldPolished,
      pearlAccent: true,
    ),
    'demi_goddess': CrownFamilyMountSpec3d(
      crownKey: 'demi_goddess',
      center: Vec3(0, -0.165, 0.968),
      crestRadius: 0.152,
      tiltRad: -0.04,
      bezelMetal: CrownMaterial3d.goldPolished,
      pearlAccent: true,
    ),
    'dark_angel': CrownFamilyMountSpec3d(
      crownKey: 'dark_angel',
      center: Vec3(0, -0.02, 0.968),
      crestRadius: 0.162,
      tiltRad: -0.04,
      bezelMetal: CrownMaterial3d.silverPlatinum,
    ),
    'queen': CrownFamilyMountSpec3d(
      crownKey: 'queen',
      center: Vec3(0, -0.16, 0.986),
      crestRadius: 0.158,
      tiltRad: -0.05,
      bezelMetal: CrownMaterial3d.goldPolished,
    ),
    'elfwitch': CrownFamilyMountSpec3d(
      crownKey: 'elfwitch',
      center: Vec3(0, -0.02, 0.964),
      crestRadius: 0.158,
      tiltRad: -0.04,
      bezelMetal: CrownMaterial3d.goldPolished,
    ),
    'mystique': CrownFamilyMountSpec3d(
      crownKey: 'mystique',
      center: Vec3(0, 0.01, 0.936),
      crestRadius: 0.156,
      tiltRad: -0.05,
      bezelMetal: CrownMaterial3d.champagneGold,
    ),
    'enchantress': CrownFamilyMountSpec3d(
      crownKey: 'enchantress',
      center: Vec3(0, 0.025, 0.966),
      crestRadius: 0.156,
      tiltRad: -0.04,
      bezelMetal: CrownMaterial3d.roseGold,
    ),
    'first_born_princess': CrownFamilyMountSpec3d(
      crownKey: 'first_born_princess',
      center: Vec3(0, 0.43, 0.942),
      crestRadius: 0.152,
      tiltRad: -0.05,
      bezelMetal: CrownMaterial3d.blushRoseSilver,
    ),
    'second_born_princess': CrownFamilyMountSpec3d(
      crownKey: 'second_born_princess',
      center: Vec3(0, -0.02, 0.942),
      crestRadius: 0.154,
      tiltRad: -0.04,
      bezelMetal: CrownMaterial3d.champagneGold,
    ),
    'third_born_princess': CrownFamilyMountSpec3d(
      crownKey: 'third_born_princess',
      center: Vec3(0, -0.01, 0.992),
      crestRadius: 0.150,
      tiltRad: -0.05,
      bezelMetal: CrownMaterial3d.roseGold,
    ),
  };

  /// Extracts canonical rank crown key (e.g. `'queen'`) from [assetPath].
  static String crownKeyFromAsset(String assetPath) {
    final file = assetPath.split('/').last.toLowerCase();
    final dot = file.lastIndexOf('.');
    return dot == -1 ? file : file.substring(0, dot);
  }

  /// Looks up the mounting socket for any of the 14 rank crowns, or null.
  static CrownFamilyMountSpec3d? forAsset(String assetPath) =>
      socketsByKey[crownKeyFromAsset(assetPath)];

  /// Returns true when [assetPath] refers to one of the 14 rank crowns.
  static bool isRankCrownAsset(String assetPath) => forAsset(assetPath) != null;

  /// Resolves [family] into a matching canonical [FamilyCrestSpec3d], or null
  /// when empty, `'None'`, or unrecognized.
  static FamilyCrestSpec3d? resolveFamily(String? family) =>
      FamilyCrest3dModel.specForFamily(family);
}

/// Fuses any 3D Rank Crown mesh with any of the 14 3D Royal Family Crests into a
/// single statically cached [CrownMesh3dData] with a sculpted Cameo Collet Bezel.
class CrownWithFamily3dModel {
  static final Map<String, CrownMesh3dData> _cache = {};

  /// Clears cached composite meshes (used on hot reload).
  static void clearCache() => _cache.clear();

  /// Returns the fused 3D mesh for [crownAssetPath] + [family], or null if
  /// either does not resolve to a supported rank crown and family crest.
  static CrownMesh3dData? compose({
    required String crownAssetPath,
    required CrownMesh3dData? baseCrownMesh,
    required String? family,
  }) {
    if (baseCrownMesh == null) return null;
    final socket = CrownFamilyMountSpec3d.forAsset(crownAssetPath);
    final familySpec = CrownFamilyMountSpec3d.resolveFamily(family);
    if (socket == null || familySpec == null) return null;

    final cacheKey = '${socket.crownKey}__${familySpec.familyName.toLowerCase()}';
    return _cache.putIfAbsent(
      cacheKey,
      () => _buildComposite(baseCrownMesh, socket, familySpec),
    );
  }

  static Vec3 _mapSurfacePoint(
    CrownFamilyMountSpec3d socket,
    double lx,
    double ly,
    double lz, {
    double wrapFactor = 0.72,
  }) {
    final cosT = math.cos(socket.tiltRad);
    final sinT = math.sin(socket.tiltRad);
    final yt = ly * cosT - lz * sinT;
    final zt = ly * sinT + lz * cosT;

    final rCyl = socket.center.z;
    final dTheta = (lx * wrapFactor) / rCyl;
    final rTotal = rCyl + zt;
    return Vec3(
      rTotal * math.sin(dTheta),
      socket.center.y + yt,
      rTotal * math.cos(dTheta),
    );
  }

  static Vec3 _mapSurfaceNormal(
    CrownFamilyMountSpec3d socket,
    double lx,
    double nx,
    double ny,
    double nz, {
    double wrapFactor = 0.72,
  }) {
    final cosT = math.cos(socket.tiltRad);
    final sinT = math.sin(socket.tiltRad);
    final ny1 = ny * cosT - nz * sinT;
    final nz1 = ny * sinT + nz * cosT;

    final dTheta = (lx * wrapFactor) / socket.center.z;
    final cosY = math.cos(dTheta);
    final sinY = math.sin(dTheta);
    return Vec3(
      nx * cosY + nz1 * sinY,
      ny1,
      -nx * sinY + nz1 * cosY,
    ).normalized();
  }

  static CrownMesh3dData _buildComposite(
    CrownMesh3dData crownMesh,
    CrownFamilyMountSpec3d socket,
    FamilyCrestSpec3d familySpec,
  ) {
    final double bezelR = socket.crestRadius * 1.04;
    final b = MeshBuilder3d()
      ..addMeshData(
        crownMesh,
        sparkleFilter: (pt) {
          if (pt.z < 0.70) return true;
          final dx = pt.x - socket.center.x;
          final dy = pt.y - socket.center.y;
          return dx * dx + dy * dy > bezelR * bezelR * 1.06;
        },
      );
    final crestMesh = FamilyCrest3dModel.meshForSpec(familySpec);

    // 1. Sculpt the fused Cameo Collet Setting & Deep Obsidian Onyx Contrast Bed
    const CrownMaterial3d bedMaterial = CrownMaterial3d.obsidianOnyx;

    const int rimSegs = 28;
    final ringSpecs = <(double rScale, double z, CrownMaterial3d mat, double ao, double ny, double nz)>[
      (1.00, -0.068, socket.bezelMetal, 0.45, 0.0, -1.0),
      (1.06, -0.012, socket.bezelMetal, 0.80, 0.96, 0.25),
      (1.01, 0.008, socket.bezelMetal, 0.98, 0.35, 0.94),
      (0.90, -0.002, bedMaterial, 0.72, 0.0, 1.0),
    ];

    final rings = <List<int>>[];
    for (final spec in ringSpecs) {
      final ring = <int>[];
      final rr = bezelR * spec.$1;
      for (int i = 0; i <= rimSegs; i++) {
        final ang = math.pi * 2.0 * i / rimSegs;
        final cx = math.cos(ang);
        final cy = math.sin(ang);
        final lx = cx * rr;
        final ly = cy * rr;
        final pt = _mapSurfacePoint(socket, lx, ly, spec.$2);
        final localNx = cx * spec.$5.abs();
        final localNy = cy * spec.$5.abs();
        final nrm = spec.$1 > 0.95 && spec.$2 > -0.05
            ? _mapSurfaceNormal(socket, lx, localNx, localNy, spec.$6)
            : _mapSurfaceNormal(socket, lx, 0, 0, spec.$6);
        ring.add(b.addVertex(pt, nrm, spec.$3, ao: spec.$4));
      }
      rings.add(ring);
    }
    b.stitchRings(
      rings,
      closeRing: false,
      flipWinding: false,
      layerBias: 0.0086,
    );

    // Front contrast cameo disc center + rear collet closure cap
    final frontCenterIdx = b.addVertex(
      _mapSurfacePoint(socket, 0, 0, 0.003),
      _mapSurfaceNormal(socket, 0, 0, 0, 1),
      bedMaterial,
      ao: 0.88,
    );
    final bedRing = rings.last;
    for (int i = 0; i < rimSegs; i++) {
      b.addTriangle(
        frontCenterIdx,
        bedRing[i],
        bedRing[i + 1],
        layerBias: 0.0088,
      );
    }

    final rearCenterIdx = b.addVertex(
      _mapSurfacePoint(socket, 0, 0, -0.068),
      _mapSurfaceNormal(socket, 0, 0, 0, -1),
      socket.bezelMetal,
      ao: 0.42,
    );
    final rearRing = rings.first;
    for (int i = 0; i < rimSegs; i++) {
      b.addTriangle(
        rearCenterIdx,
        rearRing[i + 1],
        rearRing[i],
        layerBias: 0.0020,
      );
    }

    // Bezel halo torus rim + 12 pavé micro-gem accents anchoring the Royal House Crest
    final bezelRingPts = <Vec3>[];
    final bezelRadii = <double>[];
    for (int i = 0; i <= rimSegs; i++) {
      final ang = math.pi * 2.0 * i / rimSegs;
      bezelRingPts.add(
        _mapSurfacePoint(
          socket,
          math.cos(ang) * bezelR * 0.975,
          math.sin(ang) * bezelR * 0.975,
          0.009,
        ),
      );
      bezelRadii.add(0.012);
    }
    b.addSweptTube(
      points: bezelRingPts,
      radii: bezelRadii,
      sides: 6,
      material: socket.bezelMetal,
      capEnds: false,
      layerBias: 0.0092,
    );

    const int studCount = 12;
    final studMat =
        socket.pearlAccent ? CrownMaterial3d.pearl : CrownMaterial3d.diamondWhite;
    for (int i = 0; i < studCount; i++) {
      final ang = math.pi * 2.0 * i / studCount;
      b.addSphere(
        center: _mapSurfacePoint(
          socket,
          math.cos(ang) * bezelR * 0.985,
          math.sin(ang) * bezelR * 0.985,
          0.017,
        ),
        radius: 0.0095,
        stacks: 3,
        slices: 5,
        material: studMat,
        aoBase: 0.85,
        aoTop: 1.0,
        layerBias: 0.0096,
      );
    }

    // 2. Fit & Fuse the Sculpted 3D Family Crest mesh into the front inlay bed
    double minX = 9.0, maxX = -9.0;
    double minY = 9.0, maxY = -9.0;
    double maxFrontZ = 0.0;
    double maxBackZ = 0.0;
    final cPos = crestMesh.positions;
    for (int i = 0; i < crestMesh.vertexCount; i++) {
      final i3 = i * 3;
      final vx = cPos[i3];
      final vy = cPos[i3 + 1];
      final vz = cPos[i3 + 2];
      if (vx < minX) minX = vx;
      if (vx > maxX) maxX = vx;
      if (vy < minY) minY = vy;
      if (vy > maxY) maxY = vy;
      if (vz > maxFrontZ) maxFrontZ = vz;
      if (-vz > maxBackZ) maxBackZ = -vz;
    }
    final double crestCenterX =
        crestMesh.vertexCount > 0 ? (minX + maxX) * 0.5 : 0.0;
    final double crestCenterY =
        crestMesh.vertexCount > 0 ? (minY + maxY) * 0.5 : 0.0;
    double maxPlanarR = 0.0;
    for (int i = 0; i < crestMesh.vertexCount; i++) {
      final i3 = i * 3;
      final dx = cPos[i3] - crestCenterX;
      final dy = cPos[i3 + 1] - crestCenterY;
      final pr = math.sqrt(dx * dx + dy * dy);
      if (pr > maxPlanarR) maxPlanarR = pr;
    }
    final double xyScale =
        maxPlanarR > 1e-4 ? (socket.crestRadius * 0.87) / maxPlanarR : 0.15;
    final double zHalf = math.max(maxFrontZ, maxBackZ).clamp(0.08, 0.5);
    final double frontZScale = 0.044 / zHalf;

    final int baseVertexOffset = b.vertexCount;
    final cNorm = crestMesh.normals;
    final cAo = crestMesh.ao;
    final cMat = crestMesh.vertexMaterials;
    for (int i = 0; i < crestMesh.vertexCount; i++) {
      final i3 = i * 3;
      final lx = (cPos[i3] - crestCenterX) * xyScale;
      final ly = (cPos[i3 + 1] - crestCenterY) * xyScale;
      final vz = cPos[i3 + 2];
      final lz = vz >= 0.0
          ? 0.006 + vz * frontZScale
          : 0.006 + vz * frontZScale * 0.22;

      final mappedPt = _mapSurfacePoint(socket, lx, ly, lz);
      final mappedNrm = _mapSurfaceNormal(
        socket,
        lx,
        cNorm[i3],
        cNorm[i3 + 1],
        cNorm[i3 + 2],
      );
      b.addVertex(
        mappedPt,
        mappedNrm,
        CrownMaterial3d.values[cMat[i]],
        ao: cAo[i],
      );
    }

    final cIdx = crestMesh.indices;
    final cBias = crestMesh.triLayerBias;
    final cDs = crestMesh.triDoubleSided;
    for (int t = 0; t < crestMesh.triCount; t++) {
      final t3 = t * 3;
      b.addTriangle(
        baseVertexOffset + cIdx[t3],
        baseVertexOffset + cIdx[t3 + 1],
        baseVertexOffset + cIdx[t3 + 2],
        layerBias: math.max(0.0102, 0.0102 + cBias[t]),
        doubleSided: cDs[t] != 0,
      );
    }

    // Omit miniature crest clusters that would pile into white glare blobs,
    // letting PBR specular facets highlight the miniature 3D crest details cleanly.

    final composite = b.build();
    assert(
      composite.vertexCount < 65535,
      'Composite (${socket.crownKey}/${familySpec.familyName}) vertexCount (${composite.vertexCount}) exceeds Uint16 limit 65535',
    );
    return composite;
  }
}
