import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';

/// Distinctive sculptural heraldic silhouettes across the 14 Royal Houses.
enum FamilyCrestMotif3d {
  sunburst,
  orbitalCore,
  imperialAstralMedallion,
  eternalInfinityFlame,
  divineCelestialAureole,
  arcaneObsidianAmethyst,
  baroquePearl,
  enchantedMidnightLotus,
  flamingRubyHeart,
  sapphireFleurMedallion,
  emeraldTreeOfLife,
  arcanePrismNova,
  heirloomOrchidCameo,
  celestialAuroraAstrolabe,
}

/// Shield silhouette style for a family crest backing or medallion.
enum FamilyShieldShape3d {
  none,
  heater,
  octagonalEscutcheon,
  gothic,
  baroqueQuatrefoil,
  roundMedallion,
}

/// Data-driven specification describing one of the 14 Royal Family 3D Crests.
class FamilyCrestSpec3d {
  final String familyName;
  final String assetPath;
  final String title;
  final String subtitle;
  final Color accentColor;
  final CrownMaterial3d primaryMetal;
  final CrownMaterial3d recessedMetal;
  final CrownMaterial3d primaryGem;
  final CrownMaterial3d secondaryGem;
  final FamilyCrestMotif3d motif;
  final FamilyShieldShape3d shieldShape;
  final bool hasCrownlet;

  const FamilyCrestSpec3d({
    required this.familyName,
    required this.assetPath,
    required this.title,
    required this.subtitle,
    required this.accentColor,
    required this.primaryMetal,
    required this.recessedMetal,
    required this.primaryGem,
    required this.secondaryGem,
    required this.motif,
    required this.shieldShape,
    this.hasCrownlet = false,
  });
}

/// Builds and caches real-time flagship 3D sculpted heraldic crest meshes for
/// all 14 Royal Families (`Aura`, `Core`, `Main`, `Eternal`, `Divine`,
/// `Wicked`, `Lustra`, `Rumia`, `Erotica`, `Elegant`, `Elora`, `Zyra`,
/// `Velisse`, `Celestia`).
class FamilyCrest3dModel {
  static final Map<String, CrownMesh3dData> _cache = {};

  /// Canonical ordered catalog of all 14 Royal House Crests.
  static const List<FamilyCrestSpec3d> specs = [
    FamilyCrestSpec3d(
      familyName: 'Aura',
      assetPath: 'assets/emojis/family_aura.png',
      title: 'House of Aura',
      subtitle: 'Solar Blaze Lotus, Fire-Opal Core & Radiance Corona',
      accentColor: Color(0xFFFFB300),
      primaryMetal: CrownMaterial3d.goldPolished,
      recessedMetal: CrownMaterial3d.champagneGold,
      primaryGem: CrownMaterial3d.fireOpal,
      secondaryGem: CrownMaterial3d.diamondWhite,
      motif: FamilyCrestMotif3d.sunburst,
      shieldShape: FamilyShieldShape3d.none,
    ),
    FamilyCrestSpec3d(
      familyName: 'Core',
      assetPath: 'assets/emojis/family_core.png',
      title: 'House of Core',
      subtitle: 'Platinum Astral Tri-Orbits & Azure Sapphire Star-Lotus',
      accentColor: Color(0xFF4FC3F7),
      primaryMetal: CrownMaterial3d.silverPlatinum,
      recessedMetal: CrownMaterial3d.aquaBlue,
      primaryGem: CrownMaterial3d.sapphireBlue,
      secondaryGem: CrownMaterial3d.diamondWhite,
      motif: FamilyCrestMotif3d.orbitalCore,
      shieldShape: FamilyShieldShape3d.none,
    ),
    FamilyCrestSpec3d(
      familyName: 'Main',
      assetPath: 'assets/emojis/family_main.png',
      title: 'House of Main',
      subtitle: 'Imperial Ruby-Opal Aureole, Astral Rings & Lotus Spire',
      accentColor: Color(0xFFFFD54F),
      primaryMetal: CrownMaterial3d.goldPolished,
      recessedMetal: CrownMaterial3d.champagneGold,
      primaryGem: CrownMaterial3d.royalCrimsonRuby,
      secondaryGem: CrownMaterial3d.opalRainbow,
      motif: FamilyCrestMotif3d.imperialAstralMedallion,
      shieldShape: FamilyShieldShape3d.none,
      hasCrownlet: false,
    ),
    FamilyCrestSpec3d(
      familyName: 'Eternal',
      assetPath: 'assets/emojis/family_eternal.png',
      title: 'House of Eternal',
      subtitle: 'Ruby-Channelled Gold Infinity Ribbon & Eternal Flame Spire',
      accentColor: Color(0xFFFF5252),
      primaryMetal: CrownMaterial3d.goldPolished,
      recessedMetal: CrownMaterial3d.roseGold,
      primaryGem: CrownMaterial3d.royalCrimsonRuby,
      secondaryGem: CrownMaterial3d.fireOpal,
      motif: FamilyCrestMotif3d.eternalInfinityFlame,
      shieldShape: FamilyShieldShape3d.none,
    ),
    FamilyCrestSpec3d(
      familyName: 'Divine',
      assetPath: 'assets/emojis/family_divine.png',
      title: 'House of Divine',
      subtitle: 'Celestial Gold-Platinum Aurora Lotus & Crystal Briolette',
      accentColor: Color(0xFFE0E7FF),
      primaryMetal: CrownMaterial3d.goldPolished,
      recessedMetal: CrownMaterial3d.silverPlatinum,
      primaryGem: CrownMaterial3d.diamondWhite,
      secondaryGem: CrownMaterial3d.opalRainbow,
      motif: FamilyCrestMotif3d.divineCelestialAureole,
      shieldShape: FamilyShieldShape3d.none,
    ),
    FamilyCrestSpec3d(
      familyName: 'Wicked',
      assetPath: 'assets/emojis/family_wicked.png',
      title: 'House of Wicked',
      subtitle: 'Arcane Obsidian-Silver Thorn Filigree, Amethyst & Velvet Roses',
      accentColor: Color(0xFF9C4DCC),
      primaryMetal: CrownMaterial3d.silverPlatinum,
      recessedMetal: CrownMaterial3d.darkGunmetal,
      primaryGem: CrownMaterial3d.royalDarkAmethyst,
      secondaryGem: CrownMaterial3d.magentaGeode,
      motif: FamilyCrestMotif3d.arcaneObsidianAmethyst,
      shieldShape: FamilyShieldShape3d.none,
    ),
    FamilyCrestSpec3d(
      familyName: 'Lustra',
      assetPath: 'assets/emojis/family_lustra.png',
      title: 'House of Lustra',
      subtitle: 'Rose-Gold Baroque Filigree, Opal Cameo & Iridescent Pearl',
      accentColor: Color(0xFFF8BBD0),
      primaryMetal: CrownMaterial3d.roseGold,
      recessedMetal: CrownMaterial3d.petalPink,
      primaryGem: CrownMaterial3d.opalRainbow,
      secondaryGem: CrownMaterial3d.moonstoneOpal,
      motif: FamilyCrestMotif3d.baroquePearl,
      shieldShape: FamilyShieldShape3d.none,
    ),
    FamilyCrestSpec3d(
      familyName: 'Rumia',
      assetPath: 'assets/emojis/family_rumia.png',
      title: 'House of Rumia',
      subtitle: 'Enchanted Midnight Violet Lotus, Platinum Vines & Sapphire Dew',
      accentColor: Color(0xFF7C4DFF),
      primaryMetal: CrownMaterial3d.silverPlatinum,
      recessedMetal: CrownMaterial3d.darkVioletEnamel,
      primaryGem: CrownMaterial3d.amethystPurple,
      secondaryGem: CrownMaterial3d.sapphireBlue,
      motif: FamilyCrestMotif3d.enchantedMidnightLotus,
      shieldShape: FamilyShieldShape3d.none,
      hasCrownlet: false,
    ),
    FamilyCrestSpec3d(
      familyName: 'Erotica',
      assetPath: 'assets/emojis/family_erotica.png',
      title: 'House of Erotica',
      subtitle: 'Molten Rose-Gold Passion Embrace, Silk Flames & Crimson Heart',
      accentColor: Color(0xFFFF1744),
      primaryMetal: CrownMaterial3d.roseGold,
      recessedMetal: CrownMaterial3d.goldPolished,
      primaryGem: CrownMaterial3d.royalCrimsonRuby,
      secondaryGem: CrownMaterial3d.fireOpal,
      motif: FamilyCrestMotif3d.flamingRubyHeart,
      shieldShape: FamilyShieldShape3d.none,
    ),
    FamilyCrestSpec3d(
      familyName: 'Elegant',
      assetPath: 'assets/emojis/family_elegant.png',
      title: 'House of Elegant',
      subtitle: 'Platinum & Champagne Filigree Fleur, Sapphire Lotus & Drop',
      accentColor: Color(0xFF82B1FF),
      primaryMetal: CrownMaterial3d.silverPlatinum,
      recessedMetal: CrownMaterial3d.champagneGold,
      primaryGem: CrownMaterial3d.sapphireBlue,
      secondaryGem: CrownMaterial3d.diamondWhite,
      motif: FamilyCrestMotif3d.sapphireFleurMedallion,
      shieldShape: FamilyShieldShape3d.none,
    ),
    FamilyCrestSpec3d(
      familyName: 'Elora',
      assetPath: 'assets/emojis/family_elora.png',
      title: 'House of Elora',
      subtitle: 'Openwork Gold Sanctuary Wreath & Emerald World-Tree Canopy',
      accentColor: Color(0xFF2ECC71),
      primaryMetal: CrownMaterial3d.goldPolished,
      recessedMetal: CrownMaterial3d.champagneGold,
      primaryGem: CrownMaterial3d.emeraldGreen,
      secondaryGem: CrownMaterial3d.peridotGreen,
      motif: FamilyCrestMotif3d.emeraldTreeOfLife,
      shieldShape: FamilyShieldShape3d.none,
    ),
    FamilyCrestSpec3d(
      familyName: 'Zyra',
      assetPath: 'assets/emojis/family_zyra.png',
      title: 'House of Zyra',
      subtitle: 'Nine-Fold Platinum & Magenta Geode Arcane Nova',
      accentColor: Color(0xFFE040FB),
      primaryMetal: CrownMaterial3d.silverPlatinum,
      recessedMetal: CrownMaterial3d.darkVioletEnamel,
      primaryGem: CrownMaterial3d.magentaGeode,
      secondaryGem: CrownMaterial3d.amethystPurple,
      motif: FamilyCrestMotif3d.arcanePrismNova,
      shieldShape: FamilyShieldShape3d.none,
    ),
    FamilyCrestSpec3d(
      familyName: 'Velisse',
      assetPath: 'assets/emojis/family_velisse.png',
      title: 'House of Velisse',
      subtitle: 'Imperial Rose-Gold Silk Orchid Cameo, Sapphire & Amethyst Drop',
      accentColor: Color(0xFFF48FB1),
      primaryMetal: CrownMaterial3d.roseGold,
      recessedMetal: CrownMaterial3d.silverPlatinum,
      primaryGem: CrownMaterial3d.orchidCrystal,
      secondaryGem: CrownMaterial3d.sapphireBlue,
      motif: FamilyCrestMotif3d.heirloomOrchidCameo,
      shieldShape: FamilyShieldShape3d.none,
      hasCrownlet: false,
    ),
    FamilyCrestSpec3d(
      familyName: 'Celestia',
      assetPath: 'assets/emojis/family_celestia.png',
      title: 'House of Celestia',
      subtitle: 'Celestial Aurora Armillary, Sapphire Lotus & Starlight Spire',
      accentColor: Color(0xFF90CAF9),
      primaryMetal: CrownMaterial3d.champagneGold,
      recessedMetal: CrownMaterial3d.silverPlatinum,
      primaryGem: CrownMaterial3d.sapphireBlue,
      secondaryGem: CrownMaterial3d.skySapphire,
      motif: FamilyCrestMotif3d.celestialAuroraAstrolabe,
      shieldShape: FamilyShieldShape3d.none,
      hasCrownlet: false,
    ),
  ];

  /// Returns true when [assetPath] matches one of the 14 Royal Family Crests.
  static bool isFamilyCrestAsset(String assetPath) =>
      specForAsset(assetPath) != null;

  /// Looks up a family crest spec by PNG asset path.
  static FamilyCrestSpec3d? specForAsset(String assetPath) {
    final lower = assetPath.trim().toLowerCase();
    for (final spec in specs) {
      if (lower == spec.assetPath ||
          lower.endsWith('/${spec.familyName.toLowerCase()}.png') ||
          lower.contains('family_${spec.familyName.toLowerCase()}')) {
        return spec;
      }
    }
    return null;
  }

  /// Looks up a family crest spec by house name (e.g. `'Aura'`, `'Velisse'`).
  static FamilyCrestSpec3d? specForFamily(String? family) {
    if (family == null) return null;
    final norm = family.trim().toLowerCase();
    for (final spec in specs) {
      if (spec.familyName.toLowerCase() == norm) {
        return spec;
      }
    }
    return null;
  }

  /// Returns the cached 3D mesh for [assetPath], or null if unrecognized.
  static CrownMesh3dData? meshForAsset(String assetPath) {
    final spec = specForAsset(assetPath);
    if (spec == null) return null;
    return meshForSpec(spec);
  }

  /// Returns the cached 3D mesh for [spec].
  static CrownMesh3dData meshForSpec(FamilyCrestSpec3d spec) {
    return _cache.putIfAbsent(spec.familyName, () => _buildSpec(spec));
  }

  static CrownMesh3dData _buildSpec(FamilyCrestSpec3d spec) {
    final b = MeshBuilder3d();
    const centerY = 0.0;

    switch (spec.motif) {
      case FamilyCrestMotif3d.sunburst:
        _buildSunburst(b, spec, centerY);
        break;
      case FamilyCrestMotif3d.orbitalCore:
        _buildOrbitalCore(b, spec, centerY);
        break;
      case FamilyCrestMotif3d.imperialAstralMedallion:
        _buildImperialAstralMedallion(b, spec, centerY);
        break;
      case FamilyCrestMotif3d.eternalInfinityFlame:
        _buildEternalInfinityFlame(b, spec, centerY);
        break;
      case FamilyCrestMotif3d.divineCelestialAureole:
        _buildDivineCelestialAureole(b, spec, centerY);
        break;
      case FamilyCrestMotif3d.arcaneObsidianAmethyst:
        _buildArcaneObsidianAmethyst(b, spec, centerY);
        break;
      case FamilyCrestMotif3d.baroquePearl:
        _buildBaroquePearl(b, spec, centerY);
        break;
      case FamilyCrestMotif3d.enchantedMidnightLotus:
        _buildEnchantedMidnightLotus(b, spec, centerY);
        break;
      case FamilyCrestMotif3d.flamingRubyHeart:
        _buildFlamingRubyHeart(b, spec, centerY);
        break;
      case FamilyCrestMotif3d.sapphireFleurMedallion:
        _buildSapphireFleurMedallion(b, spec, centerY);
        break;
      case FamilyCrestMotif3d.emeraldTreeOfLife:
        _buildTreeOfLife(b, spec, centerY);
        break;
      case FamilyCrestMotif3d.arcanePrismNova:
        _buildArcanePrismNova(b, spec, centerY);
        break;
      case FamilyCrestMotif3d.heirloomOrchidCameo:
        _buildHeirloomOrchidCameo(b, spec, centerY);
        break;
      case FamilyCrestMotif3d.celestialAuroraAstrolabe:
        _buildCelestialAuroraAstrolabe(b, spec, centerY);
        break;
    }

    final mesh = b.build();
    assert(
      mesh.vertexCount < 65535,
      'FamilyCrest3dModel(${spec.familyName}) vertexCount (${mesh.vertexCount}) exceeds Uint16 limit 65535',
    );
    return mesh;
  }

  /// Places a matching faceted gemstone symmetrically on both +Z front and -Z back.
  static void _addDualGemstone(
    MeshBuilder3d b, {
    required Vec3 centerXY,
    double zFront = 0.042,
    double zRear = -0.042,
    required Vec3 upAxis,
    required double radiusX,
    required double radiusY,
    required double height,
    required CrownMaterial3d material,
    required CrownMaterial3d bezelMaterial,
    int facets = 10,
    bool marquisePointed = false,
    double layerBias = 0.008,
  }) {
    b.addFacetedGemstone(
      center: Vec3(centerXY.x, centerXY.y, zFront),
      normal: const Vec3(0, 0, 1),
      upAxis: upAxis,
      radiusX: radiusX,
      radiusY: radiusY,
      height: height,
      material: material,
      facets: facets,
      bezelMaterial: bezelMaterial,
      marquisePointed: marquisePointed,
      layerBias: layerBias,
    );
    b.addFacetedGemstone(
      center: Vec3(centerXY.x, centerXY.y, zRear),
      normal: const Vec3(0, 0, -1),
      upAxis: upAxis,
      radiusX: radiusX * 0.94,
      radiusY: radiusY * 0.94,
      height: height * 0.88,
      material: material,
      facets: facets,
      bezelMaterial: bezelMaterial,
      marquisePointed: marquisePointed,
      layerBias: layerBias,
      addSparkle: false,
    );
  }

  /// Adds a closed metallic halo ring optionally studded front & back with pavé beads.
  static void _addDualRingHalo(
    MeshBuilder3d b, {
    required Vec3 center,
    required double radiusX,
    required double radiusY,
    double tubeZ = 0.0,
    double tubeRadius = 0.024,
    required CrownMaterial3d metal,
    int segments = 28,
    int beadCount = 0,
    double beadZ = 0.036,
    double beadRadius = 0.017,
    CrownMaterial3d? beadMatA,
    CrownMaterial3d? beadMatB,
    double layerBias = 0.007,
  }) {
    final pts = <Vec3>[];
    final rads = <double>[];
    for (int i = 0; i <= segments; i++) {
      final a = math.pi * 2.0 * i / segments;
      pts.add(
        Vec3(
          center.x + math.sin(a) * radiusX,
          center.y + math.cos(a) * radiusY,
          tubeZ,
        ),
      );
      rads.add(tubeRadius);
    }
    b.addSweptTube(
      points: pts,
      radii: rads,
      sides: 7,
      material: metal,
      capEnds: false,
      layerBias: layerBias,
    );
    if (beadCount > 0 && beadMatA != null) {
      for (int i = 0; i < beadCount; i++) {
        final a = math.pi * 2.0 * i / beadCount;
        final px = center.x + math.sin(a) * radiusX;
        final py = center.y + math.cos(a) * radiusY;
        final mat = (i.isOdd && beadMatB != null) ? beadMatB : beadMatA;
        for (final zSign in [1.0, -1.0]) {
          b.addSphere(
            center: Vec3(px, py, tubeZ + zSign * beadZ),
            radius: beadRadius,
            stacks: 4,
            slices: 6,
            material: mat,
            layerBias: layerBias + 0.001,
          );
        }
      }
    }
  }

  /// Adds a sleek double-sided satin enamel medallion chamber disk bounded by a gold/silver rim.
  static void _addDualChamberPlate(
    MeshBuilder3d b, {
    required Vec3 center,
    required double radiusX,
    required double radiusY,
    required CrownMaterial3d enamelMat,
    CrownMaterial3d? bezelMat,
  }) {
    const int segs = 24;
    final frontApex = Vec3(center.x, center.y, 0.002);
    final rearApex = Vec3(center.x, center.y, -0.010);
    final refBack = Vec3(center.x, center.y, -1.5);
    final refFront = Vec3(center.x, center.y, 1.5);
    for (int i = 0; i < segs; i++) {
      final a0 = math.pi * 2.0 * i / segs;
      final a1 = math.pi * 2.0 * ((i + 1) % segs) / segs;
      final f0 = Vec3(
        center.x + math.sin(a0) * radiusX,
        center.y + math.cos(a0) * radiusY,
        -0.002,
      );
      final f1 = Vec3(
        center.x + math.sin(a1) * radiusX,
        center.y + math.cos(a1) * radiusY,
        -0.002,
      );
      final r0 = Vec3(f0.x, f0.y, -0.009);
      final r1 = Vec3(f1.x, f1.y, -0.009);
      b.addOutwardFlatTriangle(
        frontApex,
        f0,
        f1,
        refBack,
        enamelMat,
        ao: 0.90,
        layerBias: 0.001,
      );
      b.addOutwardFlatTriangle(
        rearApex,
        r1,
        r0,
        refFront,
        enamelMat,
        ao: 0.88,
        layerBias: 0.001,
      );
    }
    if (bezelMat != null) {
      _addDualRingHalo(
        b,
        center: center,
        radiusX: radiusX + 0.012,
        radiusY: radiusY + 0.012,
        tubeZ: -0.004,
        tubeRadius: 0.022,
        metal: bezelMat,
        layerBias: 0.005,
      );
    }
  }

  /// Adds a symmetric front & back sculpted petal corona with optional marquise crystal inlays.
  static void _addDualPetalAureole(
    MeshBuilder3d b, {
    required Vec3 center,
    required int count,
    double phaseShift = 0.0,
    required double baseRadiusX,
    required double baseRadiusY,
    required double majorLength,
    double? minorLength,
    required double maxWidth,
    required CrownMaterial3d petalMat,
    CrownMaterial3d? altPetalMat,
    CrownMaterial3d? crystalMat,
    CrownMaterial3d? altCrystalMat,
    required CrownMaterial3d bezelMat,
    double petalZ = 0.014,
    double crystalZ = 0.042,
  }) {
    final lenAlt = minorLength ?? majorLength;
    for (int i = 0; i < count; i++) {
      final a = phaseShift + math.pi * 2.0 * i / count;
      final dir = Vec3(math.sin(a), math.cos(a), 0.0).normalized();
      final right = Vec3(dir.y, -dir.x, 0.0);
      final isMajor = i.isEven;
      final len = isMajor ? majorLength : lenAlt;
      final wid = isMajor ? maxWidth : maxWidth * 0.88;
      final pMat = (altPetalMat != null && i.isOdd) ? altPetalMat : petalMat;
      final base = Vec3(
        center.x + math.sin(a) * baseRadiusX,
        center.y + math.cos(a) * baseRadiusY,
        petalZ,
      );
      b.addSculptedPetal(
        baseCenter: base,
        forwardDir: Vec3(dir.x, dir.y, 0.05).normalized(),
        rightDir: right,
        outwardDir: const Vec3(0, 0, 1),
        length: len,
        maxWidth: wid,
        cupDepth: 0.025,
        thickness: 0.022,
        backBend: 0.015,
        material: pMat,
        innerMaterial: pMat,
        lengthSteps: 5,
        widthSteps: 3,
        layerBias: 0.004 + (isMajor ? 0.0006 : 0.0),
      );
      b.addSculptedPetal(
        baseCenter: Vec3(base.x, base.y, -petalZ - 0.008),
        forwardDir: Vec3(dir.x, dir.y, -0.05).normalized(),
        rightDir: -right,
        outwardDir: const Vec3(0, 0, -1),
        length: len * 0.96,
        maxWidth: wid * 0.96,
        cupDepth: 0.022,
        thickness: 0.020,
        backBend: 0.013,
        material: pMat,
        innerMaterial: pMat,
        lengthSteps: 4,
        widthSteps: 3,
        layerBias: 0.004 + (isMajor ? 0.0006 : 0.0),
      );
      if (crystalMat != null) {
        final cMat = (altCrystalMat != null && i.isOdd)
            ? altCrystalMat
            : crystalMat;
        final cPos = Vec3(
          base.x + dir.x * (len * 0.48),
          base.y + dir.y * (len * 0.48),
          0.0,
        );
        _addDualGemstone(
          b,
          centerXY: cPos,
          zFront: crystalZ,
          zRear: -crystalZ - 0.006,
          upAxis: dir,
          radiusX: isMajor ? 0.027 : 0.022,
          radiusY: isMajor ? 0.054 : 0.044,
          height: 0.024,
          material: cMat,
          bezelMaterial: bezelMat,
          marquisePointed: true,
          layerBias: 0.008,
        );
      }
    }
  }

  /// Adds paired decorative S-scroll gold/silver filigree flourishes symmetrically on Z=0.
  static void _addScrollFlourishes(
    MeshBuilder3d b, {
    required double centerY,
    required double spanX,
    required double radius,
    required CrownMaterial3d metal,
    required CrownMaterial3d gem,
  }) {
    for (final sign in [-1.0, 1.0]) {
      b.addSmoothTube(
        controlPoints: [
          Vec3(sign * 0.06, centerY - 0.14, 0.0),
          Vec3(sign * 0.34 * spanX, centerY - 0.20, 0.014),
          Vec3(sign * 0.54 * spanX, centerY - 0.04, 0.0),
          Vec3(sign * 0.44 * spanX, centerY + 0.06, 0.0),
        ],
        controlRadii: [radius, radius * 1.1, radius * 0.85, radius * 0.5],
        sides: 6,
        material: metal,
        layerBias: 0.005,
      );
      for (final bz in [0.024, -0.024]) {
        b.addSphere(
          center: Vec3(sign * 0.44 * spanX, centerY + 0.06, bz),
          radius: 0.020,
          stacks: 4,
          slices: 6,
          material: gem,
          layerBias: 0.007,
        );
      }
    }
  }

  // ── 14 Distinct Royal Family Sculptural Relief Builders ────────────────────

  static void _buildSunburst(MeshBuilder3d b, FamilyCrestSpec3d s, double cy) {
    final c = Vec3(0.0, cy, 0.0);
    // Deep satin dark-violet twilight backing halo + twin 24K gold diamond-studded collars
    _addDualChamberPlate(
      b,
      center: c,
      radiusX: 0.44,
      radiusY: 0.44,
      enamelMat: CrownMaterial3d.darkVioletEnamel,
      bezelMat: s.primaryMetal,
    );
    _addDualRingHalo(
      b,
      center: c,
      radiusX: 0.28,
      radiusY: 0.28,
      tubeZ: 0.0,
      tubeRadius: 0.028,
      metal: s.primaryMetal,
      beadCount: 16,
      beadZ: 0.036,
      beadRadius: 0.018,
      beadMatA: CrownMaterial3d.diamondWhite,
      beadMatB: s.primaryGem,
      layerBias: 0.008,
    );
    // Blazing Dual-Sided 12-Facet Fire-Opal Solar Core
    _addDualGemstone(
      b,
      centerXY: c,
      zFront: 0.052,
      zRear: -0.052,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.22,
      radiusY: 0.22,
      height: 0.115,
      material: s.primaryGem,
      facets: 12,
      bezelMaterial: s.primaryMetal,
      layerBias: 0.010,
    );
    // 12 Sculpted 24K Gold Solar Lotus Petals (offset 15 deg -> zero cross silhouette)
    _addDualPetalAureole(
      b,
      center: c,
      count: 12,
      phaseShift: math.pi / 12.0,
      baseRadiusX: 0.23,
      baseRadiusY: 0.23,
      majorLength: 0.29,
      minorLength: 0.25,
      maxWidth: 0.145,
      petalMat: s.primaryMetal,
      crystalMat: s.primaryGem,
      altCrystalMat: CrownMaterial3d.diamondWhite,
      bezelMat: s.primaryMetal,
      petalZ: 0.014,
      crystalZ: 0.044,
    );
    // 12 Alternating Sculpted Flame Spikes & Sinuous Golden Rays radiating outside corona
    for (int i = 0; i < 12; i++) {
      final a = (math.pi / 12.0) + math.pi * 2.0 * i / 12.0;
      final dir = Vec3(math.sin(a), math.cos(a), 0.0);
      final tangent = Vec3(dir.y, -dir.x, 0.0);
      if (i.isEven) {
        final base = Vec3(dir.x * 0.44, cy + dir.y * 0.44, 0.0);
        final tip = Vec3(dir.x * 0.96, cy + dir.y * 0.96, 0.0);
        b.addSmoothTube(
          controlPoints: [base, (base + tip) * 0.5, tip],
          controlRadii: const [0.042, 0.024, 0.006],
          sides: 6,
          material: s.primaryMetal,
          layerBias: 0.006,
        );
        for (final rDot in [0.60, 0.74]) {
          for (final dz in [0.028, -0.028]) {
            b.addSphere(
              center: Vec3(dir.x * rDot, cy + dir.y * rDot, dz),
              radius: rDot < 0.65 ? 0.022 : 0.016,
              stacks: 4,
              slices: 6,
              material: CrownMaterial3d.diamondWhite,
              layerBias: 0.008,
            );
          }
        }
      } else {
        final p0 = Vec3(dir.x * 0.44, cy + dir.y * 0.44, 0.0);
        final p1 = Vec3(dir.x * 0.60, cy + dir.y * 0.60, 0.02) + tangent * 0.055;
        final p2 = Vec3(dir.x * 0.76, cy + dir.y * 0.76, -0.02) - tangent * 0.045;
        final p3 = Vec3(dir.x * 0.88, cy + dir.y * 0.88, 0.0);
        b.addSmoothTube(
          controlPoints: [p0, p1, p2, p3],
          controlRadii: const [0.034, 0.028, 0.020, 0.006],
          sides: 6,
          material: s.recessedMetal,
          layerBias: 0.005,
        );
        b.addSphere(
          center: p3,
          radius: 0.024,
          stacks: 4,
          slices: 6,
          material: s.primaryGem,
          layerBias: 0.008,
        );
      }
    }
  }

  static void _buildOrbitalCore(MeshBuilder3d b, FamilyCrestSpec3d s, double cy) {
    final c = Vec3(0.0, cy, 0.0);
    // Open-air 9-Fold Platinum & Sapphire Crystal Star-Lotus Heart (no gray slab pancake)
    _addDualChamberPlate(
      b,
      center: c,
      radiusX: 0.34,
      radiusY: 0.34,
      enamelMat: CrownMaterial3d.darkGunmetal,
      bezelMat: s.primaryMetal,
    );
    _addDualRingHalo(
      b,
      center: c,
      radiusX: 0.21,
      radiusY: 0.21,
      tubeZ: 0.0,
      tubeRadius: 0.024,
      metal: s.primaryMetal,
      beadCount: 14,
      beadZ: 0.034,
      beadRadius: 0.017,
      beadMatA: CrownMaterial3d.diamondWhite,
      beadMatB: CrownMaterial3d.aquaBlue,
      layerBias: 0.008,
    );
    _addDualPetalAureole(
      b,
      center: c,
      count: 9,
      phaseShift: 0.0,
      baseRadiusX: 0.18,
      baseRadiusY: 0.18,
      majorLength: 0.30,
      minorLength: 0.27,
      maxWidth: 0.132,
      petalMat: s.primaryMetal,
      crystalMat: s.primaryGem,
      altCrystalMat: CrownMaterial3d.aquaBlue,
      bezelMat: s.primaryMetal,
      petalZ: 0.014,
      crystalZ: 0.044,
    );
    // 12-Facet Royal Sapphire & Azure Heart Crystal (front & rear)
    _addDualGemstone(
      b,
      centerXY: c,
      zFront: 0.052,
      zRear: -0.052,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.165,
      radiusY: 0.165,
      height: 0.098,
      material: s.primaryGem,
      facets: 12,
      bezelMaterial: s.primaryMetal,
      layerBias: 0.010,
    );

    // Three Interlocking 3D Volumetric Astral Quantum Orbital Rings (tilted off cardinal cross)
    const tilts = [0.42, -0.66, 1.48];
    for (int tIdx = 0; tIdx < tilts.length; tIdx++) {
      final rot = tilts[tIdx];
      final cr = math.cos(rot);
      final sr = math.sin(rot);
      final zSign = tIdx.isEven ? 1.0 : -1.0;
      final ringPts = <Vec3>[];
      final rads = <double>[];
      const segs = 40;
      for (int i = 0; i <= segs; i++) {
        final a = math.pi * 2.0 * i / segs;
        final lx = math.cos(a) * 0.88;
        final ly = math.sin(a) * 0.44;
        final rx = lx * cr - ly * sr;
        final ry = lx * sr + ly * cr;
        final z = zSign * math.cos(a) * 0.19;
        ringPts.add(Vec3(rx, cy + ry, z));
        rads.add(tIdx == 2 ? 0.022 : 0.026);
      }
      b.addSweptTube(
        points: ringPts,
        radii: rads,
        sides: 8,
        material: tIdx == 1 ? s.recessedMetal : s.primaryMetal,
        capEnds: false,
        layerBias: 0.006,
      );
      for (final nodeIdx in [0, 10, 20, 30]) {
        final np = ringPts[nodeIdx];
        final isApex = nodeIdx == 0 || nodeIdx == 20;
        b.addSphere(
          center: np,
          radius: isApex ? 0.044 : 0.026,
          stacks: 5,
          slices: 8,
          material: isApex ? s.secondaryGem : CrownMaterial3d.skySapphire,
          layerBias: 0.009,
        );
      }
    }
  }

  /// Builds the magical & divine Imperial Astral Medallion (zero crosses, zero animals).
  static void _buildImperialAstralMedallion(
      MeshBuilder3d b, FamilyCrestSpec3d s, double cy) {
    final jewelCenter = Vec3(0.0, cy + 0.02, 0.0);

    // 0. Deep Velvety Cosmic Midnight-Violet Sacred Chamber Plate (unstriped satin backdrop)
    const int domeSegs = 24;
    final domeFrontCenter = Vec3(jewelCenter.x, jewelCenter.y, 0.002);
    final domeRearCenter = Vec3(jewelCenter.x, jewelCenter.y, -0.010);
    final domeRefBack = Vec3(jewelCenter.x, jewelCenter.y, -1.5);
    final domeRefFront = Vec3(jewelCenter.x, jewelCenter.y, 1.5);
    for (int i = 0; i < domeSegs; i++) {
      final a0 = math.pi * 2.0 * i / domeSegs;
      final a1 = math.pi * 2.0 * ((i + 1) % domeSegs) / domeSegs;
      final f0 = Vec3(
        jewelCenter.x + math.sin(a0) * 0.395,
        jewelCenter.y + math.cos(a0) * 0.455,
        -0.002,
      );
      final f1 = Vec3(
        jewelCenter.x + math.sin(a1) * 0.395,
        jewelCenter.y + math.cos(a1) * 0.455,
        -0.002,
      );
      final r0 = Vec3(f0.x, f0.y, -0.009);
      final r1 = Vec3(f1.x, f1.y, -0.009);
      const segMat = CrownMaterial3d.darkVioletEnamel;
      b.addOutwardFlatTriangle(
        domeFrontCenter,
        f0,
        f1,
        domeRefBack,
        segMat,
        ao: 0.90,
        layerBias: 0.001,
      );
      b.addOutwardFlatTriangle(
        domeRearCenter,
        r1,
        r0,
        domeRefFront,
        segMat,
        ao: 0.88,
        layerBias: 0.001,
      );
    }
    // Delicate diamond starlight micro-beads gleaming along the inner sacred chamber rim
    for (int i = 0; i < 12; i++) {
      final a = math.pi * 2.0 * i / 12.0;
      if (i % 3 == 0) continue; // Keep cardinal axes subtly understated
      final sx = jewelCenter.x + math.sin(a) * 0.375;
      final sy = jewelCenter.y + math.cos(a) * 0.432;
      for (final sz in [0.012, -0.022]) {
        b.addSphere(
          center: Vec3(sx, sy, sz),
          radius: 0.013,
          stacks: 3,
          slices: 5,
          material: CrownMaterial3d.diamondWhite,
          layerBias: 0.004,
        );
      }
    }

    // Inner beaded 24K gold chamber bezel ring framing the lotus sanctuary
    final chamberPts = <Vec3>[];
    final chamberRads = <double>[];
    for (int i = 0; i <= 28; i++) {
      final a = math.pi * 2.0 * i / 28.0;
      chamberPts.add(
        Vec3(
          jewelCenter.x + math.sin(a) * 0.405,
          jewelCenter.y + math.cos(a) * 0.465,
          -0.004,
        ),
      );
      chamberRads.add(0.022);
    }
    b.addSweptTube(
      points: chamberPts,
      radii: chamberRads,
      sides: 7,
      material: s.primaryMetal,
      capEnds: false,
      layerBias: 0.005,
    );

    // 1. Heart of Sovereign Radiance: Dual-Sided Faceted Crimson Ruby Core + Starlight Diamond Halo
    b.addFacetedGemstone(
      center: jewelCenter + const Vec3(0, 0, 0.048),
      normal: const Vec3(0, 0, 1),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.155,
      radiusY: 0.210,
      height: 0.100,
      material: s.primaryGem,
      facets: 12,
      bezelMaterial: s.primaryMetal,
      layerBias: 0.010,
    );
    b.addFacetedGemstone(
      center: jewelCenter + const Vec3(0, 0, -0.056),
      normal: const Vec3(0, 0, -1),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.148,
      radiusY: 0.198,
      height: 0.088,
      material: s.primaryGem,
      facets: 12,
      bezelMaterial: s.primaryMetal,
      layerBias: 0.010,
      addSparkle: false,
    );

    // 24-segment oval 24K gold + luminous opal/diamond halo collar encircling the ruby core
    final haloPts = <Vec3>[];
    final haloRads = <double>[];
    for (int i = 0; i <= 24; i++) {
      final a = math.pi * 2.0 * i / 24.0;
      haloPts.add(
        Vec3(
          jewelCenter.x + math.sin(a) * 0.205,
          jewelCenter.y + math.cos(a) * 0.265,
          -0.004,
        ),
      );
      haloRads.add(0.024);
    }
    b.addSweptTube(
      points: haloPts,
      radii: haloRads,
      sides: 7,
      material: s.primaryMetal,
      capEnds: false,
      layerBias: 0.008,
    );
    for (int i = 0; i < 16; i++) {
      final a = math.pi * 2.0 * i / 16.0;
      final px = jewelCenter.x + math.sin(a) * 0.205;
      final py = jewelCenter.y + math.cos(a) * 0.265;
      final beadMat = i.isEven
          ? CrownMaterial3d.diamondWhite
          : s.secondaryGem;
      for (final bz in [0.036, -0.044]) {
        b.addSphere(
          center: Vec3(px, py, bz),
          radius: i.isEven ? 0.019 : 0.016,
          stacks: 4,
          slices: 6,
          material: beadMat,
          layerBias: 0.009,
        );
      }
    }

    // 2. Full Lush Overlapping 12-Fold 24K Gold & Opal-Fire Divine Lotus Aureole (shifted 15 deg -> zero cross)
    // Built symmetrically front+back so 180 deg back displays golden sculpted lotus petals crisply!
    for (int i = 0; i < 12; i++) {
      final a = (i + 0.5) * math.pi * 2.0 / 12.0;
      final dir = Vec3(math.sin(a), math.cos(a), 0.0).normalized();
      final right = Vec3(dir.y, -dir.x, 0.0);
      final baseFront = Vec3(
        jewelCenter.x + math.sin(a) * 0.175,
        jewelCenter.y + math.cos(a) * 0.225,
        0.014,
      );
      final baseRear = Vec3(
        baseFront.x,
        baseFront.y,
        -0.022,
      );
      final isMajorPetal = i.isEven;
      final pLen = isMajorPetal ? 0.245 : 0.215;
      final pWid = isMajorPetal ? 0.145 : 0.125;

      // Front sculpted golden lotus petal
      b.addSculptedPetal(
        baseCenter: baseFront,
        forwardDir: Vec3(dir.x, dir.y, 0.05).normalized(),
        rightDir: right,
        outwardDir: const Vec3(0, 0, 1),
        length: pLen,
        maxWidth: pWid,
        cupDepth: 0.026,
        thickness: 0.024,
        backBend: 0.016,
        material: s.primaryMetal,
        innerMaterial: s.primaryMetal,
        lengthSteps: 5,
        widthSteps: 3,
        layerBias: 0.004 + (isMajorPetal ? 0.0008 : 0.0),
      );
      // Rear mirrored sculpted golden lotus petal for 360-degree jewelry finish
      b.addSculptedPetal(
        baseCenter: baseRear,
        forwardDir: Vec3(dir.x, dir.y, -0.05).normalized(),
        rightDir: -right,
        outwardDir: const Vec3(0, 0, -1),
        length: pLen * 0.96,
        maxWidth: pWid * 0.96,
        cupDepth: 0.022,
        thickness: 0.022,
        backBend: 0.014,
        material: s.primaryMetal,
        innerMaterial: s.primaryMetal,
        lengthSteps: 4,
        widthSteps: 3,
        layerBias: 0.004 + (isMajorPetal ? 0.0008 : 0.0),
      );

      final crystalMat = (i % 3 == 0)
          ? s.secondaryGem
          : (i % 3 == 1
                ? CrownMaterial3d.fireOpal
                : CrownMaterial3d.diamondWhite);
      final crystalPos = Vec3(
        baseFront.x + dir.x * (isMajorPetal ? 0.118 : 0.102),
        baseFront.y + dir.y * (isMajorPetal ? 0.118 : 0.102),
        0.044,
      );
      b.addFacetedGemstone(
        center: crystalPos,
        normal: const Vec3(0, 0, 1),
        upAxis: dir,
        radiusX: isMajorPetal ? 0.028 : 0.023,
        radiusY: isMajorPetal ? 0.055 : 0.045,
        height: 0.026,
        material: crystalMat,
        bezelMaterial: s.primaryMetal,
        marquisePointed: true,
        layerBias: 0.008,
      );
      b.addFacetedGemstone(
        center: Vec3(crystalPos.x, crystalPos.y, -0.050),
        normal: const Vec3(0, 0, -1),
        upAxis: dir,
        radiusX: isMajorPetal ? 0.026 : 0.022,
        radiusY: isMajorPetal ? 0.050 : 0.042,
        height: 0.024,
        material: crystalMat,
        bezelMaterial: s.primaryMetal,
        marquisePointed: true,
        layerBias: 0.008,
        addSparkle: false,
      );
    }

    // 3. Graceful Tapered Mandorla Filigree Scrollwork Frame (no boxy shoulders)
    for (final sign in [-1.0, 1.0]) {
      final outerScrollPts = [
        Vec3(sign * 0.22, cy + 0.56, 0.012),
        Vec3(sign * 0.36, cy + 0.48, 0.026),
        Vec3(sign * 0.49, cy + 0.26, 0.028),
        Vec3(sign * 0.54, cy + 0.02, 0.032),
        Vec3(sign * 0.48, cy - 0.24, 0.028),
        Vec3(sign * 0.32, cy - 0.45, 0.028),
        Vec3(sign * 0.11, cy - 0.57, 0.024),
      ];
      b.addSmoothTube(
        controlPoints: outerScrollPts,
        controlRadii: const [0.022, 0.032, 0.034, 0.036, 0.032, 0.028, 0.022],
        sides: 8,
        material: s.primaryMetal,
        layerBias: 0.006,
      );
      for (int pIdx = 1; pIdx < outerScrollPts.length - 1; pIdx++) {
        b.addSphere(
          center: outerScrollPts[pIdx] + const Vec3(0, 0, 0.028),
          radius: 0.017,
          stacks: 4,
          slices: 6,
          material: CrownMaterial3d.diamondWhite,
          layerBias: 0.008,
        );
      }

      // Inner curled champagne/gold botanical tendrils cradling jewel buds
      b.addSmoothTube(
        controlPoints: [
          Vec3(sign * 0.36, cy + 0.48, 0.026),
          Vec3(sign * 0.44, cy + 0.42, 0.034),
          Vec3(sign * 0.45, cy + 0.32, 0.032),
          Vec3(sign * 0.39, cy + 0.29, 0.026),
        ],
        controlRadii: const [0.024, 0.022, 0.018, 0.012],
        material: s.primaryMetal,
        layerBias: 0.006,
      );
      b.addSmoothTube(
        controlPoints: [
          Vec3(sign * 0.45, cy - 0.34, 0.026),
          Vec3(sign * 0.47, cy - 0.23, 0.034),
          Vec3(sign * 0.42, cy - 0.16, 0.032),
          Vec3(sign * 0.37, cy - 0.20, 0.026),
        ],
        controlRadii: const [0.022, 0.020, 0.016, 0.011],
        material: s.primaryMetal,
        layerBias: 0.006,
      );

      // Flanking crimson ruby, amethyst & opal marquise side jewels (front & rear)
      final sideGems = [
        (Vec3(sign * 0.47, cy + 0.32, 0.042), Vec3(sign * 0.25, 1.0, 0).normalized(), 0.038, 0.064, s.primaryGem),
        (Vec3(sign * 0.56, cy + 0.02, 0.046), const Vec3(0, 1, 0), 0.042, 0.072, CrownMaterial3d.amethystPurple),
        (Vec3(sign * 0.46, cy - 0.28, 0.042), Vec3(-sign * 0.25, 1.0, 0).normalized(), 0.038, 0.064, s.secondaryGem),
      ];
      for (final (gPos, gUp, rx, ry, gMat) in sideGems) {
        b.addFacetedGemstone(
          center: gPos,
          normal: const Vec3(0, 0, 1),
          upAxis: gUp,
          radiusX: rx,
          radiusY: ry,
          height: 0.034,
          material: gMat,
          bezelMaterial: s.primaryMetal,
          marquisePointed: true,
          layerBias: 0.008,
        );
        b.addFacetedGemstone(
          center: Vec3(gPos.x, gPos.y, -0.042),
          normal: const Vec3(0, 0, -1),
          upAxis: gUp,
          radiusX: rx * 0.92,
          radiusY: ry * 0.92,
          height: 0.030,
          material: gMat,
          bezelMaterial: s.primaryMetal,
          marquisePointed: true,
          layerBias: 0.008,
          addSparkle: false,
        );
      }
    }

    // 4. Sweeping 3D Diagonal Cosmic Astrolabe Orbits (symmetric 24K gold gliding cleanly OUTSIDE lotus & petals)
    for (final orbitIdx in [0, 1]) {
      final tilt = (orbitIdx == 0 ? 46.0 : -46.0) * math.pi / 180.0;
      final cosT = math.cos(tilt);
      final sinT = math.sin(tilt);
      final zSign = orbitIdx == 0 ? 1.0 : -1.0;
      final ringPts = <Vec3>[];
      final ringRads = <double>[];
      const segs = 48;
      for (int i = 0; i <= segs; i++) {
        final u = math.pi * 2.0 * i / segs;
        final lx = math.cos(u) * 0.80;
        final ly = math.sin(u) * 0.49;
        final px = lx * cosT - ly * sinT;
        final py = jewelCenter.y + lx * sinT + ly * cosT;
        // Dramatic volumetric 3D orbit depth (+/-0.185) clearly sculpted from 35 deg and 90 deg
        final pz = zSign * math.cos(u) * 0.185;
        ringPts.add(Vec3(px, py, pz));
        ringRads.add(0.022);
      }
      b.addSweptTube(
        points: ringPts,
        radii: ringRads,
        sides: 8,
        material: s.primaryMetal,
        capEnds: false,
        layerBias: 0.008,
      );

      // Luminous floating astral starlight beacons at the orbital tips and arcs
      for (int k = 0; k < 6; k++) {
        final u = k * math.pi * 2.0 / 6.0;
        final lx = math.cos(u) * 0.80;
        final ly = math.sin(u) * 0.49;
        final px = lx * cosT - ly * sinT;
        final py = jewelCenter.y + lx * sinT + ly * cosT;
        final pz = zSign * math.cos(u) * 0.185;
        final isApex = k == 0 || k == 3;
        final orbMat = isApex
            ? s.secondaryGem
            : (k.isOdd
                  ? CrownMaterial3d.orchidCrystal
                  : CrownMaterial3d.diamondWhite);
        b.addSphere(
          center: Vec3(px, py, pz),
          radius: isApex ? 0.044 : 0.025,
          stacks: 5,
          slices: 9,
          material: orbMat,
          layerBias: 0.009,
        );
      }
    }

    // 5. Tall Sovereign Enchanted Diadem Crest & Marquise Opal-Diamond Spire (zero crossbars)
    b.addSmoothTube(
      controlPoints: [
        Vec3(-0.24, cy + 0.56, 0.016),
        Vec3(-0.12, cy + 0.62, 0.024),
        Vec3(0.0, cy + 0.64, 0.028),
        Vec3(0.12, cy + 0.62, 0.024),
        Vec3(0.24, cy + 0.56, 0.016),
      ],
      controlRadii: const [0.020, 0.024, 0.028, 0.024, 0.020],
      material: s.primaryMetal,
      layerBias: 0.006,
    );
    for (int k = -2; k <= 2; k++) {
      final frac = k / 2.0;
      final bx = frac * 0.19;
      final by = cy + 0.64 - frac * frac * 0.06;
      for (final bz in [0.042, -0.036]) {
        b.addSphere(
          center: Vec3(bx, by, bz),
          radius: k == 0 ? 0.026 : 0.018,
          stacks: 4,
          slices: 7,
          material: k.isEven ? CrownMaterial3d.diamondWhite : s.secondaryGem,
          layerBias: 0.008,
        );
      }
    }

    // Tall tapered golden flame blade + grand luminous diamond-opal crest spire (front & rear)
    b.addSculptedPetal(
      baseCenter: Vec3(0, cy + 0.63, 0.014),
      forwardDir: const Vec3(0, 1, 0.02),
      rightDir: const Vec3(1, 0, 0),
      outwardDir: const Vec3(0, 0, 1),
      length: 0.40,
      maxWidth: 0.126,
      cupDepth: 0.024,
      thickness: 0.034,
      backBend: 0.008,
      material: s.primaryMetal,
      innerMaterial: s.primaryMetal,
      layerBias: 0.007,
    );
    b.addFacetedGemstone(
      center: Vec3(0, cy + 0.83, 0.048),
      normal: const Vec3(0, 0, 1),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.052,
      radiusY: 0.112,
      height: 0.040,
      material: CrownMaterial3d.diamondWhite,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.009,
    );
    b.addFacetedGemstone(
      center: Vec3(0, cy + 0.83, -0.044),
      normal: const Vec3(0, 0, -1),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.048,
      radiusY: 0.104,
      height: 0.034,
      material: CrownMaterial3d.diamondWhite,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.009,
      addSparkle: false,
    );
    for (final sign in [-1.0, 1.0]) {
      b.addSmoothTube(
        controlPoints: [
          Vec3(sign * 0.07, cy + 0.64, 0.018),
          Vec3(sign * 0.16, cy + 0.80, 0.024),
          Vec3(sign * 0.26, cy + 0.76, 0.020),
          Vec3(sign * 0.22, cy + 0.62, 0.016),
        ],
        controlRadii: const [0.020, 0.024, 0.018, 0.012],
        material: s.primaryMetal,
        layerBias: 0.006,
      );
      b.addFacetedGemstone(
        center: Vec3(sign * 0.20, cy + 0.70, 0.036),
        normal: const Vec3(0, 0, 1),
        upAxis: Vec3(sign * 0.35, 1.0, 0.0).normalized(),
        radiusX: 0.030,
        radiusY: 0.052,
        height: 0.026,
        material: CrownMaterial3d.fireOpal,
        bezelMaterial: s.primaryMetal,
        marquisePointed: true,
        layerBias: 0.008,
      );
      b.addFacetedGemstone(
        center: Vec3(sign * 0.20, cy + 0.70, -0.036),
        normal: const Vec3(0, 0, -1),
        upAxis: Vec3(sign * 0.35, 1.0, 0.0).normalized(),
        radiusX: 0.028,
        radiusY: 0.048,
        height: 0.024,
        material: CrownMaterial3d.fireOpal,
        bezelMaterial: s.primaryMetal,
        marquisePointed: true,
        layerBias: 0.008,
        addSparkle: false,
      );
      b.addSphere(
        center: Vec3(sign * 0.26, cy + 0.76, 0.018),
        radius: 0.024,
        stacks: 4,
        slices: 7,
        material: s.secondaryGem,
        layerBias: 0.008,
      );
    }

    // 6. Chalice Filigree Clasp & Dangling Teardrop Imperial Crimson Ruby Pendulum
    _addScrollFlourishes(
      b,
      centerY: cy - 0.56,
      spanX: 0.52,
      radius: 0.022,
      metal: s.primaryMetal,
      gem: CrownMaterial3d.diamondWhite,
    );
    b.addSphere(
      center: Vec3(0, cy - 0.58, 0.012),
      radius: 0.046,
      stacks: 5,
      slices: 8,
      scale: const Vec3(1.4, 0.76, 0.8),
      material: s.primaryMetal,
      layerBias: 0.007,
    );
    b.addFacetedGemstone(
      center: Vec3(0, cy - 0.67, 0.036),
      normal: const Vec3(0, 0, 1),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.030,
      radiusY: 0.042,
      height: 0.026,
      material: s.secondaryGem,
      bezelMaterial: s.primaryMetal,
      layerBias: 0.008,
    );
    b.addFacetedGemstone(
      center: Vec3(0, cy - 0.67, -0.028),
      normal: const Vec3(0, 0, -1),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.028,
      radiusY: 0.040,
      height: 0.024,
      material: s.secondaryGem,
      bezelMaterial: s.primaryMetal,
      layerBias: 0.008,
      addSparkle: false,
    );
    b.addFacetedGemstone(
      center: Vec3(0, cy - 0.85, 0.028),
      normal: const Vec3(0, 0, 1),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.098,
      radiusY: 0.155,
      height: 0.072,
      material: s.primaryGem,
      facets: 10,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.009,
    );
    b.addFacetedGemstone(
      center: Vec3(0, cy - 0.85, -0.028),
      normal: const Vec3(0, 0, -1),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.092,
      radiusY: 0.145,
      height: 0.060,
      material: s.primaryGem,
      facets: 10,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.009,
      addSparkle: false,
    );
    b.addSphere(
      center: Vec3(0, cy - 1.01, 0.0),
      radius: 0.024,
      stacks: 4,
      slices: 7,
      material: CrownMaterial3d.diamondWhite,
      layerBias: 0.008,
    );
  }

  /// House of Eternal: sculpted 3D infinity Möbius ribbon, rubies & eternal flame spire (zero snake).
  static void _buildEternalInfinityFlame(
      MeshBuilder3d b, FamilyCrestSpec3d s, double cy) {
    const int steps = 56;
    final pts = <Vec3>[];
    final rads = <double>[];
    for (int i = 0; i <= steps; i++) {
      final t = math.pi * 2.0 * i / steps;
      final denom = 1.0 + math.sin(t) * math.sin(t);
      final x = 0.80 * math.cos(t) / denom;
      final y = 0.68 * math.sin(t) * math.cos(t) / denom;
      final z = 0.11 * math.cos(t);
      pts.add(Vec3(x, cy + y, z));
      rads.add(0.066 + 0.018 * math.sin(t).abs());
    }
    b.addSweptTube(
      points: pts,
      radii: rads,
      sides: 10,
      material: s.primaryMetal,
      capEnds: false,
      layerBias: 0.004,
    );
    // Companion rose-gold filament tracing the outer Möbius crest + front/rear ruby pavé channel
    final trimPts = <Vec3>[];
    final trimRads = <double>[];
    for (int i = 0; i <= steps; i++) {
      final p = pts[i];
      trimPts.add(Vec3(p.x * 1.05, cy + (p.y - cy) * 1.08, p.z));
      trimRads.add(0.022);
    }
    b.addSweptTube(
      points: trimPts,
      radii: trimRads,
      sides: 6,
      material: s.recessedMetal,
      capEnds: false,
      layerBias: 0.005,
    );
    for (int i = 2; i < pts.length - 1; i += 3) {
      final p = pts[i];
      final gemMat = i.isEven ? s.primaryGem : CrownMaterial3d.diamondWhite;
      for (final zDir in [0.068, -0.068]) {
        b.addSphere(
          center: Vec3(p.x, p.y, p.z + zDir),
          radius: i.isEven ? 0.026 : 0.018,
          stacks: 4,
          slices: 6,
          material: gemMat,
          layerBias: 0.008,
        );
      }
    }
    // Central Eternity Nexus Seal (crimson ruby + diamond ring front & back)
    _addDualRingHalo(
      b,
      center: Vec3(0, cy, 0),
      radiusX: 0.16,
      radiusY: 0.16,
      tubeZ: 0.0,
      tubeRadius: 0.024,
      metal: s.primaryMetal,
      layerBias: 0.008,
    );
    _addDualGemstone(
      b,
      centerXY: Vec3(0, cy, 0),
      zFront: 0.095,
      zRear: -0.095,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.125,
      radiusY: 0.125,
      height: 0.065,
      material: s.primaryGem,
      bezelMaterial: s.primaryMetal,
      facets: 10,
      layerBias: 0.010,
    );

    // Tall Sculpted 3-Petal Eternal Flame Blossom above crossing (front & rear finish)
    for (final sign in [-1.0, 0.0, 1.0]) {
      for (final zSign in [1.0, -1.0]) {
        b.addSculptedPetal(
          baseCenter: Vec3(sign * 0.09, cy + 0.20, zSign * 0.022),
          forwardDir: Vec3(sign * 0.25, 1.0, zSign * 0.05).normalized(),
          rightDir: Vec3(zSign, 0, 0),
          outwardDir: Vec3(0, 0, zSign),
          length: sign == 0 ? 0.50 : 0.36,
          maxWidth: sign == 0 ? 0.145 : 0.092,
          cupDepth: 0.022,
          thickness: 0.024,
          backBend: 0.020,
          material: sign == 0 ? s.primaryMetal : s.recessedMetal,
          innerMaterial: s.primaryMetal,
          layerBias: 0.006,
        );
      }
    }
    _addDualGemstone(
      b,
      centerXY: Vec3(0, cy + 0.48, 0),
      zFront: 0.070,
      zRear: -0.070,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.088,
      radiusY: 0.185,
      height: 0.068,
      material: s.secondaryGem,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.010,
    );
    for (final sign in [-1.0, 1.0]) {
      _addDualGemstone(
        b,
        centerXY: Vec3(sign * 0.16, cy + 0.38, 0),
        zFront: 0.052,
        zRear: -0.052,
        upAxis: Vec3(sign * 0.3, 1.0, 0).normalized(),
        radiusX: 0.036,
        radiusY: 0.075,
        height: 0.032,
        material: s.primaryGem,
        bezelMaterial: s.primaryMetal,
        marquisePointed: true,
        layerBias: 0.009,
      );
    }

    // Chalice scroll cradle & dangling lozenge Crimson Ruby Drop beneath crossing
    _addScrollFlourishes(
      b,
      centerY: cy - 0.24,
      spanX: 0.62,
      radius: 0.026,
      metal: s.recessedMetal,
      gem: CrownMaterial3d.diamondWhite,
    );
    _addDualGemstone(
      b,
      centerXY: Vec3(0, cy - 0.54, 0),
      zFront: 0.055,
      zRear: -0.055,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.105,
      radiusY: 0.175,
      height: 0.072,
      material: s.primaryGem,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.010,
    );
    b.addSphere(
      center: Vec3(0, cy - 0.72, 0),
      radius: 0.028,
      stacks: 4,
      slices: 7,
      material: CrownMaterial3d.diamondWhite,
      layerBias: 0.009,
    );
  }

  /// House of Divine: Luminous Celestial Gold-Platinum Cloud-Nimbus & Aurora Rose (no cross, no wings).
  static void _buildDivineCelestialAureole(
      MeshBuilder3d b, FamilyCrestSpec3d s, double cy) {
    final c = Vec3(0.0, cy, 0.0);
    // Airy luminous pearl-diamond collar around radiant Crystal Briolette prism core
    _addDualRingHalo(
      b,
      center: c,
      radiusX: 0.23,
      radiusY: 0.23,
      tubeZ: 0.0,
      tubeRadius: 0.026,
      metal: s.primaryMetal,
      beadCount: 16,
      beadZ: 0.036,
      beadRadius: 0.018,
      beadMatA: CrownMaterial3d.diamondWhite,
      beadMatB: CrownMaterial3d.pearl,
      layerBias: 0.009,
    );
    _addDualGemstone(
      b,
      centerXY: c,
      zFront: 0.055,
      zRear: -0.055,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.185,
      radiusY: 0.185,
      height: 0.105,
      material: CrownMaterial3d.crystalBriolette,
      facets: 12,
      bezelMaterial: s.primaryMetal,
      layerBias: 0.010,
    );
    // 10-Fold Offset Luminous Gold & White-Platinum Aurora Lotus (shifted 18 deg -> zero + cross)
    _addDualPetalAureole(
      b,
      center: c,
      count: 10,
      phaseShift: math.pi / 10.0,
      baseRadiusX: 0.20,
      baseRadiusY: 0.20,
      majorLength: 0.34,
      minorLength: 0.28,
      maxWidth: 0.155,
      petalMat: s.primaryMetal,
      altPetalMat: s.recessedMetal,
      crystalMat: CrownMaterial3d.opalRainbow,
      altCrystalMat: CrownMaterial3d.diamondWhite,
      bezelMat: s.primaryMetal,
      petalZ: 0.014,
      crystalZ: 0.044,
    );
    // 10 Scalloped Openwork Nimbus Light Arches bridging the petal tips into a radiant flower-cloud halo
    for (int i = 0; i < 10; i++) {
      final a0 = (math.pi / 10.0) + math.pi * 2.0 * i / 10.0;
      final a1 = (math.pi / 10.0) + math.pi * 2.0 * ((i + 1) % 10) / 10.0;
      final aMid = (a0 + a1) * 0.5;
      final p0 = Vec3(math.sin(a0) * 0.46, cy + math.cos(a0) * 0.46, 0.0);
      final pMid = Vec3(math.sin(aMid) * 0.74, cy + math.cos(aMid) * 0.74, 0.0);
      final p1 = Vec3(math.sin(a1) * 0.46, cy + math.cos(a1) * 0.46, 0.0);
      b.addSmoothTube(
        controlPoints: [p0, pMid, p1],
        controlRadii: const [0.022, 0.030, 0.022],
        sides: 7,
        material: i.isEven ? s.primaryMetal : s.recessedMetal,
        layerBias: 0.006,
      );
      _addDualGemstone(
        b,
        centerXY: Vec3(math.sin(aMid) * 0.78, cy + math.cos(aMid) * 0.78, 0.0),
        zFront: 0.032,
        zRear: -0.032,
        upAxis: Vec3(math.sin(aMid), math.cos(aMid), 0).normalized(),
        radiusX: 0.028,
        radiusY: 0.056,
        height: 0.026,
        material: i.isEven
            ? CrownMaterial3d.diamondWhite
            : CrownMaterial3d.opalRainbow,
        bezelMaterial: s.primaryMetal,
        marquisePointed: true,
        layerBias: 0.008,
      );
    }
    // Ethereal Outer Gold Aura Rings bowing softly behind/in front + Top Spire & Drop
    _addDualRingHalo(
      b,
      center: c,
      radiusX: 0.62,
      radiusY: 0.62,
      tubeZ: 0.0,
      tubeRadius: 0.020,
      metal: s.recessedMetal,
      beadCount: 20,
      beadZ: 0.028,
      beadRadius: 0.015,
      beadMatA: CrownMaterial3d.pearl,
      beadMatB: CrownMaterial3d.diamondWhite,
      layerBias: 0.005,
    );
  }

  /// House of Wicked: Jagged Arcane Obsidian-Silver Thorn Fortress & Velvet Roses (zero bat wings).
  static void _buildArcaneObsidianAmethyst(
      MeshBuilder3d b, FamilyCrestSpec3d s, double cy) {
    final jewelCenter = Vec3(0.0, cy + 0.02, 0.0);
    // Dramatic Hexagonal Deep-Violet Enchanted Mirror Crystal Heart (front & rear)
    _addDualGemstone(
      b,
      centerXY: jewelCenter,
      zFront: 0.062,
      zRear: -0.062,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.21,
      radiusY: 0.31,
      height: 0.13,
      material: s.primaryGem,
      facets: 6,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.010,
    );
    // Dark Smoked Gunmetal 8-Thorn Arcane Shard Wreath (rotated 22.5 deg -> jagged dark star, zero cross)
    _addDualPetalAureole(
      b,
      center: jewelCenter,
      count: 8,
      phaseShift: math.pi / 8.0,
      baseRadiusX: 0.22,
      baseRadiusY: 0.29,
      majorLength: 0.30,
      minorLength: 0.25,
      maxWidth: 0.115,
      petalMat: s.recessedMetal,
      altPetalMat: CrownMaterial3d.darkVioletEnamel,
      crystalMat: s.secondaryGem,
      altCrystalMat: CrownMaterial3d.amethystPurple,
      bezelMat: s.primaryMetal,
      petalZ: 0.012,
      crystalZ: 0.042,
    );
    // Sharp Pointed Gothic-Arcane Silver & Obsidian Thorn-Vine Arch Frame
    for (final sign in [-1.0, 1.0]) {
      b.addSmoothTube(
        controlPoints: [
          Vec3(0.0, cy - 0.80, 0.0),
          Vec3(sign * 0.42, cy - 0.46, 0.02),
          Vec3(sign * 0.64, cy + 0.02, 0.03),
          Vec3(sign * 0.56, cy + 0.44, 0.02),
          Vec3(sign * 0.22, cy + 0.62, 0.01),
          Vec3(0.0, cy + 0.72, 0.0),
        ],
        controlRadii: const [0.028, 0.032, 0.036, 0.032, 0.026, 0.022],
        sides: 6,
        material: s.recessedMetal,
        layerBias: 0.006,
      );
      // Upward-curving silver-tipped arcane thorn tendrils flanking upper shoulders
      b.addSmoothTube(
        controlPoints: [
          Vec3(sign * 0.56, cy + 0.44, 0.02),
          Vec3(sign * 0.68, cy + 0.62, 0.025),
          Vec3(sign * 0.48, cy + 0.74, 0.01),
        ],
        controlRadii: const [0.026, 0.018, 0.007],
        sides: 6,
        material: s.primaryMetal,
        layerBias: 0.007,
      );
      // Flanking outward obsidian-silver thorn spurs
      for (final (yThorn, xReach) in [(cy + 0.22, 0.78), (cy - 0.14, 0.74)]) {
        b.addSmoothTube(
          controlPoints: [
            Vec3(sign * 0.54, yThorn, 0.01),
            Vec3(sign * xReach, yThorn + 0.10, 0.0),
          ],
          controlRadii: const [0.024, 0.006],
          sides: 5,
          material: s.primaryMetal,
          layerBias: 0.006,
        );
      }
      // Sculpted Twilight Velvet Obsidian-Rose at lower shoulders (front & rear)
      _addDualPetalAureole(
        b,
        center: Vec3(sign * 0.48, cy - 0.34, 0),
        count: 6,
        phaseShift: 0.26,
        baseRadiusX: 0.035,
        baseRadiusY: 0.035,
        majorLength: 0.145,
        minorLength: 0.125,
        maxWidth: 0.092,
        petalMat: CrownMaterial3d.darkGunmetal,
        altPetalMat: CrownMaterial3d.plumEnamel,
        crystalMat: null,
        bezelMat: s.primaryMetal,
        petalZ: 0.020,
      );
      _addDualGemstone(
        b,
        centerXY: Vec3(sign * 0.48, cy - 0.34, 0),
        zFront: 0.048,
        zRear: -0.048,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.048,
        radiusY: 0.048,
        height: 0.036,
        material: s.secondaryGem,
        bezelMaterial: s.primaryMetal,
        layerBias: 0.009,
      );
    }
    // Crown Amethyst Shard Top + Obsidian Crystal Drop Bottom
    _addDualGemstone(
      b,
      centerXY: Vec3(0, cy + 0.84, 0),
      zFront: 0.038,
      zRear: -0.038,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.062,
      radiusY: 0.135,
      height: 0.052,
      material: s.secondaryGem,
      facets: 6,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.009,
    );
    _addDualGemstone(
      b,
      centerXY: Vec3(0, cy - 0.88, 0),
      zFront: 0.038,
      zRear: -0.038,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.072,
      radiusY: 0.135,
      height: 0.055,
      material: s.primaryGem,
      facets: 6,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.009,
    );
  }

  /// House of Lustra: Wide Ornate Rose-Gold Baroque Quatrefoil Cameo & Mother-of-Pearl.
  static void _buildBaroquePearl(MeshBuilder3d b, FamilyCrestSpec3d s, double cy) {
    final c = Vec3(0.0, cy, 0.0);
    _addDualChamberPlate(
      b,
      center: c,
      radiusX: 0.39,
      radiusY: 0.39,
      enamelMat: CrownMaterial3d.plumEnamel,
      bezelMat: s.primaryMetal,
    );
    _addDualRingHalo(
      b,
      center: c,
      radiusX: 0.25,
      radiusY: 0.25,
      tubeZ: 0.0,
      tubeRadius: 0.026,
      metal: s.primaryMetal,
      beadCount: 18,
      beadZ: 0.044,
      beadRadius: 0.020,
      beadMatA: CrownMaterial3d.diamondWhite,
      beadMatB: s.primaryGem,
      layerBias: 0.009,
    );
    // Twin glowing Iridescent Mother-of-Pearl Baroque Cameos (front & rear)
    for (final zS in [0.078, -0.078]) {
      b.addSphere(
        center: Vec3(c.x, c.y, zS),
        radius: 0.215,
        stacks: 8,
        slices: 16,
        scale: const Vec3(1.0, 1.0, 0.56),
        material: CrownMaterial3d.pearl,
        layerBias: 0.010,
      );
    }
    // 8 Baroque Rose-Gold & Petal-Pink Silk Rosette Petals (offset 22.5 deg)
    _addDualPetalAureole(
      b,
      center: c,
      count: 8,
      phaseShift: math.pi / 8.0,
      baseRadiusX: 0.24,
      baseRadiusY: 0.24,
      majorLength: 0.24,
      minorLength: 0.22,
      maxWidth: 0.165,
      petalMat: s.primaryMetal,
      altPetalMat: s.recessedMetal,
      crystalMat: s.primaryGem,
      altCrystalMat: s.secondaryGem,
      bezelMat: s.primaryMetal,
      petalZ: 0.014,
      crystalZ: 0.042,
    );
    // 4 Wide Billowing Baroque Quatrefoil C-Scroll Cartouche Lobes (diagonals -> broad brooch)
    for (int q = 0; q < 4; q++) {
      final aCenter = math.pi * 0.25 + q * math.pi * 0.5;
      final rad = Vec3(math.sin(aCenter), math.cos(aCenter), 0.0);
      final perp = Vec3(rad.y, -rad.x, 0.0);
      for (final pSign in [-1.0, 1.0]) {
        b.addSmoothTube(
          controlPoints: [
            c + rad * 0.40 + perp * (pSign * 0.18),
            c + rad * 0.72 + perp * (pSign * 0.28),
            c + rad * 0.84 + perp * (pSign * 0.06),
            c + rad * 0.66 - perp * (pSign * 0.04),
          ],
          controlRadii: const [0.026, 0.036, 0.030, 0.016],
          sides: 8,
          material: s.primaryMetal,
          layerBias: 0.007,
        );
      }
      _addDualGemstone(
        b,
        centerXY: c + rad * 0.76,
        zFront: 0.038,
        zRear: -0.038,
        upAxis: rad,
        radiusX: 0.056,
        radiusY: 0.095,
        height: 0.045,
        material: s.primaryGem,
        bezelMaterial: s.primaryMetal,
        marquisePointed: true,
        layerBias: 0.009,
      );
      b.addSphere(
        center: c + rad * 0.90,
        radius: 0.026,
        stacks: 4,
        slices: 7,
        material: s.secondaryGem,
        layerBias: 0.009,
      );
    }
    // Delicate top & bottom Baroque pearl finials
    for (final ySign in [1.0, -1.0]) {
      _addDualGemstone(
        b,
        centerXY: Vec3(0, cy + ySign * 0.74, 0),
        zFront: 0.036,
        zRear: -0.036,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.062,
        radiusY: 0.110,
        height: 0.048,
        material: ySign > 0 ? CrownMaterial3d.moonstoneOpal : s.primaryGem,
        bezelMaterial: s.primaryMetal,
        marquisePointed: true,
        layerBias: 0.009,
      );
    }
  }

  /// House of Rumia: Open Blooming Midnight-Violet & Sapphire Crystal Lotus Flower (zero cage/moon).
  static void _buildEnchantedMidnightLotus(
      MeshBuilder3d b, FamilyCrestSpec3d s, double cy) {
    final c = Vec3(0.0, cy, 0.0);
    // Glowing Sapphire-Amethyst Heart + Opal Stamen Collar
    _addDualRingHalo(
      b,
      center: c,
      radiusX: 0.19,
      radiusY: 0.19,
      tubeZ: 0.0,
      tubeRadius: 0.022,
      metal: s.primaryMetal,
      beadCount: 16,
      beadZ: 0.038,
      beadRadius: 0.018,
      beadMatA: CrownMaterial3d.opalRainbow,
      beadMatB: CrownMaterial3d.diamondWhite,
      layerBias: 0.009,
    );
    _addDualGemstone(
      b,
      centerXY: c,
      zFront: 0.058,
      zRear: -0.058,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.16,
      radiusY: 0.16,
      height: 0.095,
      material: s.secondaryGem,
      facets: 12,
      bezelMaterial: s.primaryMetal,
      layerBias: 0.010,
    );
    // Outer Wide Blooming Tier (10 lush deep-violet/sapphire cupped petals reaching r=0.80, offset 18 deg)
    _addDualPetalAureole(
      b,
      center: c,
      count: 10,
      phaseShift: math.pi / 10.0,
      baseRadiusX: 0.22,
      baseRadiusY: 0.22,
      majorLength: 0.56,
      minorLength: 0.48,
      maxWidth: 0.225,
      petalMat: s.primaryGem,
      altPetalMat: s.recessedMetal,
      crystalMat: s.secondaryGem,
      altCrystalMat: CrownMaterial3d.orchidCrystal,
      bezelMat: s.primaryMetal,
      petalZ: 0.008,
      crystalZ: 0.036,
    );
    // Mid Lush Tier (9 Orchid Crystal petals nestled cleanly inside, reaching r=0.52)
    _addDualPetalAureole(
      b,
      center: c,
      count: 9,
      phaseShift: 0.0,
      baseRadiusX: 0.16,
      baseRadiusY: 0.16,
      majorLength: 0.34,
      minorLength: 0.30,
      maxWidth: 0.155,
      petalMat: CrownMaterial3d.orchidCrystal,
      altPetalMat: s.primaryGem,
      crystalMat: CrownMaterial3d.diamondWhite,
      bezelMat: s.primaryMetal,
      petalZ: 0.022,
      crystalZ: 0.050,
    );
    // Subtle platinum twilight stem scrollwork cradle + sapphire dewdrop beneath lotus blossom
    _addScrollFlourishes(
      b,
      centerY: cy - 0.58,
      spanX: 0.85,
      radius: 0.024,
      metal: s.primaryMetal,
      gem: CrownMaterial3d.opalRainbow,
    );
    _addDualGemstone(
      b,
      centerXY: Vec3(0, cy - 0.82, 0),
      zFront: 0.034,
      zRear: -0.034,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.068,
      radiusY: 0.125,
      height: 0.052,
      material: s.secondaryGem,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.009,
    );
  }

  /// House of Erotica: Faceted 3D Crimson Heart Wrapped in Pavé Rose-Gold Molten Flames.
  static void _buildFlamingRubyHeart(
      MeshBuilder3d b, FamilyCrestSpec3d s, double cy) {
    const int n = 36;
    final frontApex = Vec3(0, cy - 0.02, 0.25);
    final backApex = Vec3(0, cy - 0.02, -0.25);
    final midCenter = Vec3(0, cy - 0.02, 0.0);
    final girdleFront = <Vec3>[];
    final girdleRear = <Vec3>[];
    final tableFront = <Vec3>[];
    final tableRear = <Vec3>[];
    for (int i = 0; i < n; i++) {
      final t = math.pi * 2.0 * i / n;
      final hx = 16.0 * math.pow(math.sin(t), 3) * 0.032;
      final hy = (13.0 * math.cos(t) -
              5.0 * math.cos(2 * t) -
              2.0 * math.cos(3 * t) -
              math.cos(4 * t)) *
          0.033;
      final yPos = cy + hy + 0.01;
      girdleFront.add(Vec3(hx, yPos, 0.035));
      girdleRear.add(Vec3(hx, yPos, -0.035));
      tableFront.add(Vec3(hx * 0.56, cy + hy * 0.56 + 0.01, 0.18));
      tableRear.add(Vec3(hx * 0.56, cy + hy * 0.56 + 0.01, -0.18));
    }
    for (int i = 0; i < n; i++) {
      final j = (i + 1) % n;
      b.addOutwardFlatTriangle(
        frontApex,
        tableFront[i],
        tableFront[j],
        backApex,
        s.primaryGem,
        ao: 1.0,
        layerBias: 0.008,
      );
      b.addOutwardFlatTriangle(
        tableFront[i],
        girdleFront[i],
        girdleFront[j],
        backApex,
        s.primaryGem,
        ao: 0.94,
        layerBias: 0.007,
      );
      b.addOutwardFlatTriangle(
        tableFront[i],
        girdleFront[j],
        tableFront[j],
        backApex,
        s.primaryGem,
        ao: 0.94,
        layerBias: 0.007,
      );
      b.addOutwardFlatTriangle(
        backApex,
        tableRear[j],
        tableRear[i],
        frontApex,
        s.primaryGem,
        ao: 0.96,
        layerBias: 0.008,
      );
      b.addOutwardFlatTriangle(
        tableRear[j],
        girdleRear[j],
        girdleRear[i],
        frontApex,
        s.primaryGem,
        ao: 0.90,
        layerBias: 0.007,
      );
      b.addOutwardFlatTriangle(
        tableRear[i],
        tableRear[j],
        girdleRear[i],
        frontApex,
        s.primaryGem,
        ao: 0.90,
        layerBias: 0.007,
      );
      b.addOutwardFlatTriangle(
        girdleFront[i],
        girdleRear[i],
        girdleRear[j],
        midCenter,
        s.primaryMetal,
        ao: 0.95,
        layerBias: 0.006,
      );
      b.addOutwardFlatTriangle(
        girdleFront[i],
        girdleRear[j],
        girdleFront[j],
        midCenter,
        s.primaryMetal,
        ao: 0.95,
        layerBias: 0.006,
      );
    }

    // Thick sculpted sweeping rose-gold ribbon embraces wrapping front AND back + diamond pavé
    final frontRibbon = [
      Vec3(-0.66, cy - 0.08, 0.02),
      Vec3(-0.46, cy - 0.34, 0.18),
      Vec3(0.0, cy - 0.08, 0.27),
      Vec3(0.46, cy + 0.12, 0.18),
      Vec3(0.66, cy + 0.28, 0.02),
    ];
    final rearRibbon = [
      Vec3(0.66, cy + 0.28, 0.02),
      Vec3(0.44, cy + 0.02, -0.18),
      Vec3(0.0, cy - 0.14, -0.27),
      Vec3(-0.44, cy - 0.28, -0.18),
      Vec3(-0.66, cy - 0.08, 0.02),
    ];
    for (final ribbon in [frontRibbon, rearRibbon]) {
      b.addSmoothTube(
        controlPoints: ribbon,
        controlRadii: const [0.032, 0.054, 0.066, 0.054, 0.032],
        radialSquash: 0.48,
        sides: 8,
        material: s.primaryMetal,
        layerBias: 0.009,
      );
      for (int pIdx = 1; pIdx < ribbon.length - 1; pIdx++) {
        b.addSphere(
          center: ribbon[pIdx] + Vec3(0, 0, ribbon[pIdx].z.sign * 0.032),
          radius: 0.022,
          stacks: 4,
          slices: 6,
          material: CrownMaterial3d.diamondWhite,
          layerBias: 0.010,
        );
      }
    }
    for (int f = -4; f <= 4; f++) {
      final frac = f / 4.0;
      final dir = Vec3(frac * 0.65, 1.0, 0.0).normalized();
      final right = Vec3(dir.y, -dir.x, 0.0);
      final baseY = cy + 0.36 - f.abs() * 0.045;
      for (final zS in [1.0, -1.0]) {
        b.addSculptedPetal(
          baseCenter: Vec3(frac * 0.34, baseY, zS * 0.02),
          forwardDir: Vec3(dir.x, dir.y, zS * 0.04).normalized(),
          rightDir: right * zS,
          outwardDir: Vec3(0, 0, zS),
          length: 0.44 - f.abs() * 0.04,
          maxWidth: 0.105,
          cupDepth: 0.024,
          thickness: 0.024,
          backBend: 0.020,
          material: f.isEven ? s.primaryMetal : s.recessedMetal,
          innerMaterial: s.primaryMetal,
          layerBias: 0.006,
        );
      }
      if (f.abs() <= 2) {
        _addDualGemstone(
          b,
          centerXY: Vec3(frac * 0.32, baseY + 0.19, 0),
          zFront: 0.046,
          zRear: -0.046,
          upAxis: dir,
          radiusX: f == 0 ? 0.058 : 0.038,
          radiusY: f == 0 ? 0.130 : 0.078,
          height: 0.040,
          material: f == 0 ? s.secondaryGem : CrownMaterial3d.rubyPink,
          bezelMaterial: s.primaryMetal,
          marquisePointed: true,
          layerBias: 0.009,
        );
      }
    }
    _addDualGemstone(
      b,
      centerXY: Vec3(0, cy - 0.74, 0),
      zFront: 0.038,
      zRear: -0.038,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.076,
      radiusY: 0.132,
      height: 0.058,
      material: s.primaryGem,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.009,
    );
  }

  static void _buildSapphireFleurMedallion(
      MeshBuilder3d b, FamilyCrestSpec3d s, double cy) {
    final jewelCenter = Vec3(0, cy + 0.02, 0.02);

    // 1. Centerpiece Front & Rear Faceted Oval Royal Sapphire + Pavé Diamond Halo
    b.addFacetedGemstone(
      center: jewelCenter + const Vec3(0, 0, 0.04),
      normal: const Vec3(0, 0, 1),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.17,
      radiusY: 0.24,
      height: 0.11,
      material: s.primaryGem,
      facets: 14,
      bezelMaterial: s.primaryMetal,
      layerBias: 0.009,
    );
    b.addFacetedGemstone(
      center: jewelCenter - const Vec3(0, 0, 0.03),
      normal: const Vec3(0, 0, -1),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.16,
      radiusY: 0.22,
      height: 0.08,
      material: s.primaryGem,
      facets: 12,
      bezelMaterial: s.primaryMetal,
      layerBias: 0.008,
      addSparkle: false,
    );

    final haloPts = <Vec3>[];
    final haloRads = <double>[];
    for (int i = 0; i <= 24; i++) {
      final a = math.pi * 2.0 * i / 24.0;
      haloPts.add(
        Vec3(
          jewelCenter.x + math.sin(a) * 0.20,
          jewelCenter.y + math.cos(a) * 0.27,
          0.035,
        ),
      );
      haloRads.add(0.028);
    }
    b.addSweptTube(
      points: haloPts,
      radii: haloRads,
      sides: 7,
      material: s.primaryMetal,
      capEnds: false,
      layerBias: 0.007,
    );
    for (int i = 0; i < 16; i++) {
      final a = math.pi * 2.0 * i / 16.0;
      b.addSphere(
        center: Vec3(
          jewelCenter.x + math.sin(a) * 0.20,
          jewelCenter.y + math.cos(a) * 0.27,
          0.062,
        ),
        radius: 0.017,
        stacks: 4,
        slices: 6,
        material: s.secondaryGem,
        layerBias: 0.008,
      );
    }

    // 2. 12-Petal Full Lush Royal Sapphire Lotus Halo & Marquise Diamond Veins
    for (int i = 0; i < 12; i++) {
      final a = math.pi * 2.0 * i / 12.0;
      final dir = Vec3(math.sin(a), math.cos(a), 0.0).normalized();
      final right = Vec3(dir.y, -dir.x, 0.0);
      final base = Vec3(
        jewelCenter.x + dir.x * 0.18,
        jewelCenter.y + dir.y * 0.24,
        0.015,
      );
      b.addSculptedPetal(
        baseCenter: base,
        forwardDir: Vec3(dir.x, dir.y, 0.06).normalized(),
        rightDir: right,
        outwardDir: const Vec3(0, 0, 1),
        length: 0.26,
        maxWidth: 0.122,
        cupDepth: 0.028,
        thickness: 0.024,
        backBend: 0.025,
        material: CrownMaterial3d.sapphireBlue,
        innerMaterial: CrownMaterial3d.sapphireBlue,
        lengthSteps: 5,
        widthSteps: 3,
        layerBias: 0.004 + (i.isEven ? 0.0006 : 0.0),
      );
      if (i.isEven) {
        b.addFacetedGemstone(
          center: base + dir * 0.13 + const Vec3(0, 0, 0.042),
          normal: const Vec3(0, 0, 1),
          upAxis: dir,
          radiusX: 0.025,
          radiusY: 0.048,
          height: 0.024,
          material: s.secondaryGem,
          bezelMaterial: s.primaryMetal,
          marquisePointed: true,
          layerBias: 0.007,
        );
      }
    }

    // 3. Symmetrical Openwork Platinum & Champagne-Gold Lyre-Scroll Frame
    for (final sign in [-1.0, 1.0]) {
      // Main diamond-studded silver-platinum outer scroll sweep
      final outerScrollPts = [
        Vec3(sign * 0.34, cy + 0.50, 0.03),
        Vec3(sign * 0.44, cy + 0.57, 0.045),
        Vec3(sign * 0.56, cy + 0.46, 0.04),
        Vec3(sign * 0.54, cy + 0.24, 0.035),
        Vec3(sign * 0.67, cy - 0.02, 0.04),
        Vec3(sign * 0.59, cy - 0.28, 0.035),
        Vec3(sign * 0.36, cy - 0.46, 0.04),
        Vec3(sign * 0.08, cy - 0.56, 0.045),
      ];
      b.addSmoothTube(
        controlPoints: outerScrollPts,
        controlRadii: const [0.026, 0.038, 0.040, 0.034, 0.038, 0.036, 0.034, 0.028],
        sides: 8,
        material: s.primaryMetal,
        layerBias: 0.005,
      );
      for (int pIdx = 1; pIdx < outerScrollPts.length - 1; pIdx++) {
        b.addSphere(
          center: outerScrollPts[pIdx] + const Vec3(0, 0, 0.036),
          radius: 0.020,
          stacks: 4,
          slices: 6,
          material: s.secondaryGem,
          layerBias: 0.007,
        );
      }

      // Upper & lower curled volutes + silky champagne-gold botanical tendrils
      b.addSmoothTube(
        controlPoints: [
          Vec3(sign * 0.44, cy + 0.57, 0.045),
          Vec3(sign * 0.37, cy + 0.52, 0.05),
          Vec3(sign * 0.36, cy + 0.46, 0.045),
          Vec3(sign * 0.42, cy + 0.44, 0.04),
        ],
        controlRadii: const [0.032, 0.026, 0.022, 0.016],
        material: s.primaryMetal,
        layerBias: 0.006,
      );
      b.addSmoothTube(
        controlPoints: [
          Vec3(sign * 0.52, cy + 0.28, 0.025),
          Vec3(sign * 0.52, cy + 0.37, 0.035),
          Vec3(sign * 0.49, cy + 0.44, 0.035),
          Vec3(sign * 0.44, cy + 0.40, 0.03),
        ],
        controlRadii: const [0.022, 0.020, 0.016, 0.012],
        material: s.recessedMetal,
        layerBias: 0.005,
      );
      // Graceful curved champagne-gold Art-Nouveau botanical leaf scroll at waist
      b.addSmoothTube(
        controlPoints: [
          Vec3(sign * 0.64, cy - 0.14, 0.03),
          Vec3(sign * 0.69, cy - 0.04, 0.04),
          Vec3(sign * 0.76, cy + 0.03, 0.045),
          Vec3(sign * 0.72, cy + 0.11, 0.035),
          Vec3(sign * 0.65, cy + 0.14, 0.03),
        ],
        controlRadii: const [0.026, 0.028, 0.024, 0.016, 0.008],
        material: s.recessedMetal,
        layerBias: 0.006,
      );
      b.addSmoothTube(
        controlPoints: [
          Vec3(sign * 0.48, cy - 0.38, 0.035),
          Vec3(sign * 0.50, cy - 0.28, 0.045),
          Vec3(sign * 0.47, cy - 0.21, 0.045),
          Vec3(sign * 0.41, cy - 0.23, 0.04),
        ],
        controlRadii: const [0.024, 0.020, 0.016, 0.012],
        material: s.recessedMetal,
        layerBias: 0.006,
      );

      // Flanking sapphire teardrop + marquise diamond clusters (finished front & rear)
      final sideGems = [
        (Vec3(sign * 0.53, cy + 0.34, 0.055), const Vec3(0, 1, 0), 0.044, 0.074, s.primaryGem),
        (Vec3(sign * 0.61, cy + 0.22, 0.055), Vec3(sign * 0.3, 1.0, 0).normalized(), 0.042, 0.078, s.secondaryGem),
        (Vec3(sign * 0.58, cy - 0.04, 0.055), Vec3(-sign * 0.4, 1.0, 0).normalized(), 0.045, 0.068, s.primaryGem),
        (Vec3(sign * 0.51, cy - 0.18, 0.055), Vec3(sign * 0.4, 1.0, 0).normalized(), 0.042, 0.076, s.secondaryGem),
      ];
      for (final (gPos, gUp, rx, ry, gMat) in sideGems) {
        b.addFacetedGemstone(
          center: gPos,
          normal: const Vec3(0, 0, 1),
          upAxis: gUp,
          radiusX: rx,
          radiusY: ry,
          height: 0.036,
          material: gMat,
          bezelMaterial: s.primaryMetal,
          marquisePointed: true,
          layerBias: 0.007,
        );
        b.addFacetedGemstone(
          center: Vec3(gPos.x, gPos.y, -0.02),
          normal: const Vec3(0, 0, -1),
          upAxis: gUp,
          radiusX: rx * 0.9,
          radiusY: ry * 0.9,
          height: 0.028,
          material: gMat,
          bezelMaterial: s.primaryMetal,
          marquisePointed: true,
          layerBias: 0.007,
          addSparkle: false,
        );
      }
    }

    // 4. Upper Openwork Gallery Arch & Diamond Fleur-de-Lis Crest Spire
    b.addSmoothTube(
      controlPoints: [
        Vec3(-0.36, cy + 0.48, 0.03),
        Vec3(-0.18, cy + 0.56, 0.04),
        Vec3(0.0, cy + 0.58, 0.045),
        Vec3(0.18, cy + 0.56, 0.04),
        Vec3(0.36, cy + 0.48, 0.03),
      ],
      controlRadii: const [0.022, 0.026, 0.030, 0.026, 0.022],
      material: s.primaryMetal,
      layerBias: 0.006,
    );
    // Central Fleur-de-Lis spear + twin side scroll lobes + diamond finials
    b.addSculptedPetal(
      baseCenter: Vec3(0, cy + 0.60, 0.035),
      forwardDir: const Vec3(0, 1, 0.04),
      rightDir: const Vec3(1, 0, 0),
      outwardDir: const Vec3(0, 0, 1),
      length: 0.30,
      maxWidth: 0.085,
      cupDepth: 0.022,
      thickness: 0.026,
      backBend: 0.015,
      material: s.primaryMetal,
      layerBias: 0.007,
    );
    b.addFacetedGemstone(
      center: Vec3(0, cy + 0.76, 0.068),
      normal: const Vec3(0, 0, 1),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.038,
      radiusY: 0.072,
      height: 0.032,
      material: s.secondaryGem,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.008,
    );
    for (final sign in [-1.0, 1.0]) {
      b.addSmoothTube(
        controlPoints: [
          Vec3(0.0, cy + 0.62, 0.04),
          Vec3(sign * 0.14, cy + 0.72, 0.045),
          Vec3(sign * 0.16, cy + 0.63, 0.035),
        ],
        controlRadii: const [0.022, 0.024, 0.014],
        material: s.primaryMetal,
        layerBias: 0.006,
      );
      b.addFacetedGemstone(
        center: Vec3(sign * 0.24, cy + 0.64, 0.045),
        normal: const Vec3(0, 0, 1),
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.032,
        radiusY: 0.032,
        height: 0.026,
        material: s.secondaryGem,
        bezelMaterial: s.primaryMetal,
        layerBias: 0.008,
      );
    }

    // 5. Bottom Collar Clasp, Curled Ribbons & Teardrop Sapphire Drop
    _addScrollFlourishes(
      b,
      centerY: cy - 0.56,
      spanX: 0.58,
      radius: 0.024,
      metal: s.primaryMetal,
      gem: s.secondaryGem,
    );
    b.addSphere(
      center: Vec3(0, cy - 0.57, 0.04),
      radius: 0.048,
      stacks: 5,
      slices: 8,
      scale: const Vec3(1.4, 0.75, 0.8),
      material: s.primaryMetal,
      layerBias: 0.007,
    );
    b.addFacetedGemstone(
      center: Vec3(0, cy - 0.66, 0.045),
      normal: const Vec3(0, 0, 1),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.028,
      radiusY: 0.038,
      height: 0.026,
      material: s.secondaryGem,
      bezelMaterial: s.primaryMetal,
      layerBias: 0.008,
    );
    b.addFacetedGemstone(
      center: Vec3(0, cy - 0.82, 0.035),
      normal: const Vec3(0, 0, 1),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.090,
      radiusY: 0.145,
      height: 0.068,
      material: s.primaryGem,
      facets: 10,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.008,
    );
    b.addFacetedGemstone(
      center: Vec3(0, cy - 0.82, 0.0),
      normal: const Vec3(0, 0, -1),
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.084,
      radiusY: 0.135,
      height: 0.052,
      material: s.primaryGem,
      facets: 10,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.007,
      addSparkle: false,
    );
  }

  /// House of Elora: 3D Openwork Gold Sanctuary Wreath & Emerald World-Tree Canopy.
  static void _buildTreeOfLife(MeshBuilder3d b, FamilyCrestSpec3d s, double cy) {
    final c = Vec3(0.0, cy, 0.0);
    // Double open-air braided golden sanctuary torus wreath (zero flat coin slab)
    _addDualRingHalo(
      b,
      center: c,
      radiusX: 0.72,
      radiusY: 0.72,
      tubeZ: 0.0,
      tubeRadius: 0.036,
      metal: s.primaryMetal,
      segments: 36,
      beadCount: 18,
      beadZ: 0.040,
      beadRadius: 0.020,
      beadMatA: CrownMaterial3d.diamondWhite,
      beadMatB: s.secondaryGem,
      layerBias: 0.007,
    );
    _addDualRingHalo(
      b,
      center: c,
      radiusX: 0.64,
      radiusY: 0.64,
      tubeZ: 0.0,
      tubeRadius: 0.020,
      metal: s.recessedMetal,
      segments: 36,
      layerBias: 0.006,
    );
    // Organic swirling S-curved golden roots anchored cleanly into the lower sanctuary wreath
    for (final xSign in [-1.0, 1.0]) {
      b.addSmoothTube(
        controlPoints: [
          Vec3(xSign * 0.44, cy - 0.44, 0.0),
          Vec3(xSign * 0.24, cy - 0.38, 0.016),
          Vec3(xSign * 0.08, cy - 0.24, 0.020),
          Vec3(0.0, cy - 0.06, 0.0),
          Vec3(xSign * 0.04, cy + 0.10, 0.0),
        ],
        controlRadii: const [0.016, 0.026, 0.034, 0.044, 0.028],
        sides: 7,
        material: s.primaryMetal,
        layerBias: 0.006,
      );
      b.addSmoothTube(
        controlPoints: [
          Vec3(xSign * 0.24, cy - 0.60, 0.0),
          Vec3(xSign * 0.14, cy - 0.42, -0.018),
          Vec3(xSign * 0.04, cy - 0.22, 0.0),
          Vec3(0.0, cy - 0.02, 0.0),
        ],
        controlRadii: const [0.016, 0.024, 0.032, 0.036],
        sides: 7,
        material: s.recessedMetal,
        layerBias: 0.006,
      );
    }
    // Central trunk emerald heart jewel (front & rear)
    _addDualGemstone(
      b,
      centerXY: Vec3(0, cy - 0.12, 0),
      zFront: 0.046,
      zRear: -0.046,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.068,
      radiusY: 0.095,
      height: 0.045,
      material: s.primaryGem,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.009,
    );
    // 9 Golden Canopy Boughs bearing 22 faceted dual-sided Emerald & Peridot leaves
    for (int i = -4; i <= 4; i++) {
      final angle = i * 0.34;
      final bx = math.sin(angle) * 0.48;
      final by = cy + 0.14 + math.cos(angle) * 0.36;
      b.addSmoothTube(
        controlPoints: [
          Vec3(0, cy + 0.06, 0.0),
          Vec3(bx * 0.55, cy + 0.18, 0.015),
          Vec3(bx, by, 0.0),
        ],
        controlRadii: const [0.026, 0.019, 0.011],
        sides: 6,
        material: s.primaryMetal,
        layerBias: 0.006,
      );
      _addDualGemstone(
        b,
        centerXY: Vec3(bx * 1.12, by + 0.04, 0),
        zFront: 0.038,
        zRear: -0.038,
        upAxis: Vec3(bx, 0.45, 0.0).normalized(),
        radiusX: 0.056,
        radiusY: 0.106,
        height: 0.044,
        material: i.isEven ? s.primaryGem : s.secondaryGem,
        bezelMaterial: s.primaryMetal,
        marquisePointed: true,
        layerBias: 0.008,
      );
      if (i.isOdd) {
        _addDualGemstone(
          b,
          centerXY: Vec3(bx * 0.72, by - 0.07, 0),
          zFront: 0.042,
          zRear: -0.042,
          upAxis: Vec3(bx, 0.3, 0.0).normalized(),
          radiusX: 0.046,
          radiusY: 0.088,
          height: 0.038,
          material: s.primaryGem,
          bezelMaterial: s.primaryMetal,
          marquisePointed: true,
          layerBias: 0.009,
        );
      }
    }
    // Crown emerald-diamond blossom atop wreath + emerald teardrop dewdrop at root
    _addDualGemstone(
      b,
      centerXY: Vec3(0, cy + 0.80, 0),
      zFront: 0.038,
      zRear: -0.038,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.052,
      radiusY: 0.095,
      height: 0.042,
      material: CrownMaterial3d.diamondWhite,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.009,
    );
    _addDualGemstone(
      b,
      centerXY: Vec3(0, cy - 0.82, 0),
      zFront: 0.036,
      zRear: -0.036,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.068,
      radiusY: 0.115,
      height: 0.048,
      material: s.primaryGem,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.009,
    );
  }

  /// House of Zyra: 9-Fold Platinum & Magenta Geode Arcane Nova (zero + cross, 360-deg crystals).
  static void _buildArcanePrismNova(
      MeshBuilder3d b, FamilyCrestSpec3d s, double cy) {
    final c = Vec3(0.0, cy, 0.0);
    // Helper closure for symmetric 9-point crystal nova layers (front AND rear crystal facets!)
    void addNova9({
      required double zDepth,
      required double majorR,
      required double minorR,
      required double valleyR,
      required double rotOffset,
      required CrownMaterial3d facetMatA,
      required CrownMaterial3d facetMatB,
      double layerBias = 0.005,
    }) {
      final fApex = Vec3(c.x, c.y, zDepth);
      final bApex = Vec3(c.x, c.y, -zDepth);
      final pts = <Vec3>[];
      for (int i = 0; i < 18; i++) {
        final a = rotOffset + math.pi * 2.0 * i / 18.0;
        final double r;
        if (i.isOdd) {
          r = valleyR;
        } else {
          r = ((i ~/ 2) % 2 == 0) ? majorR : minorR;
        }
        pts.add(Vec3(c.x + math.sin(a) * r, c.y + math.cos(a) * r, 0.0));
      }
      for (int i = 0; i < 18; i++) {
        final j = (i + 1) % 18;
        final mat = (i.isEven) ? facetMatA : facetMatB;
        b.addOutwardFlatTriangle(
          fApex,
          pts[i],
          pts[j],
          bApex,
          mat,
          ao: 0.98,
          layerBias: layerBias,
        );
        b.addOutwardFlatTriangle(
          bApex,
          pts[j],
          pts[i],
          fApex,
          mat,
          ao: 0.95,
          layerBias: layerBias,
        );
      }
    }

    // Outer 9-fold Magenta & Amethyst Geode Nova shards (front & back full crystal color)
    addNova9(
      zDepth: 0.16,
      majorR: 0.90,
      minorR: 0.72,
      valleyR: 0.28,
      rotOffset: 0.0,
      facetMatA: s.primaryGem,
      facetMatB: s.secondaryGem,
      layerBias: 0.005,
    );
    // Crisp Silver-Platinum bevel spines tracing all 9 outer crystal ridges front & back
    for (int i = 0; i < 9; i++) {
      final a = math.pi * 2.0 * i / 9.0;
      final r = i.isEven ? 0.90 : 0.72;
      final tip = Vec3(math.sin(a) * r, cy + math.cos(a) * r, 0.0);
      b.addSmoothTube(
        controlPoints: [Vec3(math.sin(a) * 0.26, cy + math.cos(a) * 0.26, 0.0), tip],
        controlRadii: const [0.026, 0.012],
        sides: 6,
        material: s.primaryMetal,
        layerBias: 0.008,
      );
      b.addSphere(
        center: tip,
        radius: i.isEven ? 0.026 : 0.020,
        stacks: 4,
        slices: 6,
        material: CrownMaterial3d.diamondWhite,
        layerBias: 0.009,
      );
    }
    // Inner offset 9-fold Orchid & White-Diamond Crystal Flower
    addNova9(
      zDepth: 0.21,
      majorR: 0.50,
      minorR: 0.44,
      valleyR: 0.18,
      rotOffset: math.pi / 9.0,
      facetMatA: CrownMaterial3d.orchidCrystal,
      facetMatB: CrownMaterial3d.diamondWhite,
      layerBias: 0.007,
    );
    // Arcane Platinum Ring Collar + Central 12-Facet Magenta Geode Heart (front & rear)
    _addDualRingHalo(
      b,
      center: c,
      radiusX: 0.36,
      radiusY: 0.36,
      tubeZ: 0.0,
      tubeRadius: 0.022,
      metal: s.primaryMetal,
      beadCount: 18,
      beadZ: 0.032,
      beadRadius: 0.015,
      beadMatA: CrownMaterial3d.diamondWhite,
      beadMatB: CrownMaterial3d.orchidCrystal,
      layerBias: 0.008,
    );
    _addDualGemstone(
      b,
      centerXY: c,
      zFront: 0.15,
      zRear: -0.15,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.165,
      radiusY: 0.165,
      height: 0.09,
      material: s.primaryGem,
      facets: 12,
      bezelMaterial: s.primaryMetal,
      layerBias: 0.010,
    );
  }

  /// House of Velisse: Openwork Imperial Rose-Gold Silk Orchid Blossom & Botanical Tendrils (zero oval disc).
  static void _buildHeirloomOrchidCameo(
      MeshBuilder3d b, FamilyCrestSpec3d s, double cy) {
    final c = Vec3(0.0, cy + 0.02, 0.0);
    // Airy double openwork Rose-Gold & Silver Botanical Vine Wreath
    _addDualRingHalo(
      b,
      center: c,
      radiusX: 0.64,
      radiusY: 0.64,
      tubeZ: 0.0,
      tubeRadius: 0.028,
      metal: s.primaryMetal,
      segments: 36,
      beadCount: 14,
      beadZ: 0.034,
      beadRadius: 0.018,
      beadMatA: CrownMaterial3d.diamondWhite,
      beadMatB: s.secondaryGem,
      layerBias: 0.006,
    );
    _addDualRingHalo(
      b,
      center: c,
      radiusX: 0.56,
      radiusY: 0.56,
      tubeZ: 0.0,
      tubeRadius: 0.018,
      metal: s.recessedMetal,
      segments: 36,
      layerBias: 0.005,
    );
    // Lush Openwork 5-Petal 3D Royal Silk Orchid Blossom spanning across the airy medallion
    final orchidAngles = [0.0, 1.15, -1.15, 2.35, -2.35];
    for (int i = 0; i < orchidAngles.length; i++) {
      final a = orchidAngles[i];
      final dir = Vec3(math.sin(a), math.cos(a), 0.0).normalized();
      final right = Vec3(dir.y, -dir.x, 0.0);
      final isLip = i >= 3;
      final pMat = isLip ? CrownMaterial3d.amethystPurple : s.primaryGem;
      for (final zS in [1.0, -1.0]) {
        b.addSculptedPetal(
          baseCenter: Vec3(c.x + dir.x * 0.06, c.y + dir.y * 0.06, zS * 0.016),
          forwardDir: Vec3(dir.x, dir.y, zS * 0.08).normalized(),
          rightDir: right * zS,
          outwardDir: Vec3(0, 0, zS),
          length: isLip ? 0.44 : 0.48,
          maxWidth: isLip ? 0.26 : 0.23,
          cupDepth: 0.040,
          thickness: 0.026,
          backBend: 0.028,
          material: pMat,
          innerMaterial: CrownMaterial3d.petalPink,
          lengthSteps: 5,
          widthSteps: 4,
          layerBias: 0.007 + (isLip ? 0.001 : 0.0),
        );
      }
      _addDualGemstone(
        b,
        centerXY: Vec3(c.x + dir.x * 0.28, c.y + dir.y * 0.28, 0),
        zFront: 0.048,
        zRear: -0.048,
        upAxis: dir,
        radiusX: 0.032,
        radiusY: 0.064,
        height: 0.028,
        material: i == 0 ? CrownMaterial3d.diamondWhite : s.secondaryGem,
        bezelMaterial: s.primaryMetal,
        marquisePointed: true,
        layerBias: 0.009,
      );
    }
    // Luminous Sapphire & White-Diamond Orchid Heart
    _addDualRingHalo(
      b,
      center: c,
      radiusX: 0.145,
      radiusY: 0.145,
      tubeZ: 0.0,
      tubeRadius: 0.022,
      metal: s.primaryMetal,
      layerBias: 0.009,
    );
    _addDualGemstone(
      b,
      centerXY: c,
      zFront: 0.065,
      zRear: -0.065,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.115,
      radiusY: 0.115,
      height: 0.068,
      material: s.secondaryGem,
      facets: 10,
      bezelMaterial: s.primaryMetal,
      layerBias: 0.010,
    );
    // Flanking curved botanical rose-gold scrolls & top orchid bud + amethyst drop
    for (final sign in [-1.0, 1.0]) {
      b.addSmoothTube(
        controlPoints: [
          Vec3(sign * 0.56, cy + 0.34, 0.0),
          Vec3(sign * 0.72, cy + 0.16, 0.02),
          Vec3(sign * 0.72, cy - 0.12, -0.02),
          Vec3(sign * 0.56, cy - 0.32, 0.0),
        ],
        controlRadii: const [0.020, 0.028, 0.028, 0.020],
        sides: 7,
        material: s.primaryMetal,
        layerBias: 0.007,
      );
      _addDualGemstone(
        b,
        centerXY: Vec3(sign * 0.74, cy + 0.02, 0),
        zFront: 0.036,
        zRear: -0.036,
        upAxis: const Vec3(0, 1, 0),
        radiusX: 0.044,
        radiusY: 0.078,
        height: 0.036,
        material: CrownMaterial3d.amethystPurple,
        bezelMaterial: s.primaryMetal,
        marquisePointed: true,
        layerBias: 0.009,
      );
    }
    _addDualGemstone(
      b,
      centerXY: Vec3(0, cy + 0.76, 0),
      zFront: 0.038,
      zRear: -0.038,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.056,
      radiusY: 0.105,
      height: 0.044,
      material: CrownMaterial3d.diamondWhite,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.009,
    );
    _addDualGemstone(
      b,
      centerXY: Vec3(0, cy - 0.80, 0),
      zFront: 0.036,
      zRear: -0.036,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.082,
      radiusY: 0.135,
      height: 0.060,
      material: CrownMaterial3d.amethystPurple,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.009,
    );
  }

  /// House of Celestia: Airy Celestial Aurora Armillary & Sky-Sapphire Star-Flower (open sky silhouettes).
  static void _buildCelestialAuroraAstrolabe(
      MeshBuilder3d b, FamilyCrestSpec3d s, double cy) {
    final jewelCenter = Vec3(0.0, cy, 0.0);
    // Airy diamond-platinum halo ring encircling a sparkling sapphire heart (zero solid backing disc)
    _addDualRingHalo(
      b,
      center: jewelCenter,
      radiusX: 0.22,
      radiusY: 0.22,
      tubeZ: 0.0,
      tubeRadius: 0.026,
      metal: s.recessedMetal,
      beadCount: 16,
      beadZ: 0.038,
      beadRadius: 0.018,
      beadMatA: CrownMaterial3d.diamondWhite,
      beadMatB: s.secondaryGem,
      layerBias: 0.009,
    );
    _addDualGemstone(
      b,
      centerXY: jewelCenter,
      zFront: 0.056,
      zRear: -0.056,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.175,
      radiusY: 0.175,
      height: 0.105,
      material: s.primaryGem,
      facets: 12,
      bezelMaterial: s.primaryMetal,
      layerBias: 0.010,
    );
    // 10-Petal Open-Air Silver-Platinum & Sky-Sapphire Aurora Star-Flower (shifted 18 deg -> zero cross)
    _addDualPetalAureole(
      b,
      center: jewelCenter,
      count: 10,
      phaseShift: math.pi / 10.0,
      baseRadiusX: 0.20,
      baseRadiusY: 0.20,
      majorLength: 0.34,
      minorLength: 0.28,
      maxWidth: 0.138,
      petalMat: s.recessedMetal,
      altPetalMat: s.primaryMetal,
      crystalMat: s.secondaryGem,
      altCrystalMat: CrownMaterial3d.crystalBriolette,
      bezelMat: s.recessedMetal,
      petalZ: 0.014,
      crystalZ: 0.044,
    );
    // Twin Sweeping 3D Volumetric Champagne-Gold & Platinum Celestial Horizon Armillary Hoops
    for (final orbitIdx in [0, 1]) {
      final tilt = (orbitIdx == 0 ? 40.0 : -40.0) * math.pi / 180.0;
      final cosT = math.cos(tilt);
      final sinT = math.sin(tilt);
      final zSign = orbitIdx == 0 ? 1.0 : -1.0;
      final ringPts = <Vec3>[];
      final ringRads = <double>[];
      const segs = 44;
      for (int i = 0; i <= segs; i++) {
        final u = math.pi * 2.0 * i / segs;
        final lx = math.cos(u) * 0.86;
        final ly = math.sin(u) * 0.48;
        final px = lx * cosT - ly * sinT;
        final py = jewelCenter.y + lx * sinT + ly * cosT;
        final pz = zSign * math.cos(u) * 0.195;
        ringPts.add(Vec3(px, py, pz));
        ringRads.add(0.024);
      }
      b.addSweptTube(
        points: ringPts,
        radii: ringRads,
        sides: 8,
        material: orbitIdx == 0 ? s.primaryMetal : s.recessedMetal,
        capEnds: false,
        layerBias: 0.007,
      );
      for (int k = 0; k < 6; k++) {
        final u = k * math.pi * 2.0 / 6.0;
        final lx = math.cos(u) * 0.86;
        final ly = math.sin(u) * 0.48;
        final px = lx * cosT - ly * sinT;
        final py = jewelCenter.y + lx * sinT + ly * cosT;
        final pz = zSign * math.cos(u) * 0.195;
        final isApex = k == 0 || k == 3;
        b.addSphere(
          center: Vec3(px, py, pz),
          radius: isApex ? 0.045 : 0.026,
          stacks: 5,
          slices: 8,
          material: isApex ? s.secondaryGem : CrownMaterial3d.diamondWhite,
          layerBias: 0.009,
        );
      }
    }
    // Delicate outer sky-sapphire zenith spire & bottom sapphire teardrop pendulum
    _addDualGemstone(
      b,
      centerXY: Vec3(0, cy + 0.78, 0),
      zFront: 0.036,
      zRear: -0.036,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.056,
      radiusY: 0.115,
      height: 0.046,
      material: CrownMaterial3d.diamondWhite,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.009,
    );
    _addDualGemstone(
      b,
      centerXY: Vec3(0, cy - 0.80, 0),
      zFront: 0.036,
      zRear: -0.036,
      upAxis: const Vec3(0, 1, 0),
      radiusX: 0.082,
      radiusY: 0.135,
      height: 0.058,
      material: s.primaryGem,
      bezelMaterial: s.primaryMetal,
      marquisePointed: true,
      layerBias: 0.009,
    );
  }
}

/// CustomPainter rendering any of the 14 Royal Family 3D Crests via
/// [CrownMesh3dPainter].
class FamilyCrest3dPainter extends CrownMesh3dPainter {
  final FamilyCrestSpec3d spec;

  FamilyCrest3dPainter({
    required this.spec,
    required super.yaw,
    required super.pitch,
    required super.glowColor,
    super.enableShadow = true,
    super.zoom = 1.0,
    super.wireframeOverlay = false,
    super.lightingPreset = CrownLightingPreset3d.royalGold,
  }) : super(mesh: FamilyCrest3dModel.meshForSpec(spec));

  @override
  bool shouldRepaint(covariant FamilyCrest3dPainter old) =>
      old.spec.familyName != spec.familyName || super.shouldRepaint(old);
}
