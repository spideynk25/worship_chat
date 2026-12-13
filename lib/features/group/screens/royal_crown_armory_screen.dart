import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/features/group/widgets/crown_3d_engine.dart';
import 'package:worship_chat/features/group/widgets/crown_turntable.dart';
import 'package:worship_chat/features/group/widgets/family_crest_3d.dart';
import 'package:worship_chat/features/group/widgets/royal_3d_crown_widget.dart';

/// Descriptor for a single showcase artifact inside [RoyalCrownArmoryScreen].
class ArmoryArtifactSpec {
  final String id;
  final String title;
  final String subtitle;
  final String badgeLabel;
  final String assetPath;
  final Color accentColor;
  final String metalwork;
  final String gemstones;
  final bool isFamilyCrest;

  const ArmoryArtifactSpec({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.badgeLabel,
    required this.assetPath,
    required this.accentColor,
    required this.metalwork,
    required this.gemstones,
    this.isFamilyCrest = false,
  });

  /// Canonical ordered catalog of all 14 Queendom Rank Crowns.
  static const List<ArmoryArtifactSpec> rankCrowns = [
    ArmoryArtifactSpec(
      id: 'crown_aura_elixiria',
      title: 'Aura Elixiria',
      subtitle: 'Supreme Celestial Sovereign Diadem',
      badgeLabel: 'RANK 1',
      assetPath: 'assets/emojis/aura_elixiria.png',
      accentColor: Color(0xFFFFD700),
      metalwork: '24K Hammered Sovereign Gold & Seraph Wings',
      gemstones: 'Citrine Sunburst, Rubies, Emeralds & Sky Sapphires',
    ),
    ArmoryArtifactSpec(
      id: 'crown_core_supreme',
      title: 'Core Supreme Goddess',
      subtitle: 'Imperial Arch & Star Finial Crown',
      badgeLabel: 'RANK 2',
      assetPath: 'assets/emojis/core_supreme.png',
      accentColor: Color(0xFF4A90E2),
      metalwork: 'Dual Platinum & 24K Gold Crossed Arches',
      gemstones: 'Cobalt Sapphires, Diamond Briolettes & Pearls',
    ),
    ArmoryArtifactSpec(
      id: 'crown_supreme_goddess',
      title: 'Supreme Goddess',
      subtitle: 'High Regency Fire-Gem Tiara',
      badgeLabel: 'RANK 3',
      assetPath: 'assets/emojis/supreme_goddess.png',
      accentColor: Color(0xFFE74C3C),
      metalwork: 'Sculpted Filigree Gold Spires & Gallery Band',
      gemstones: 'Fire Labradorite, Ruby Baguettes & Peridots',
    ),
    ArmoryArtifactSpec(
      id: 'crown_golden_blossom',
      title: 'Golden Blossom Goddess',
      subtitle: 'Botanical 24K Floral Blossom Crown',
      badgeLabel: 'RANK 4',
      assetPath: 'assets/emojis/golden_blossom.png',
      accentColor: Color(0xFFCFAB09),
      metalwork: '24K Petal Relief & Engraved Scroll Band',
      gemstones: 'Fire Opal, Enamel Blossoms & Pendant Pearls',
    ),
    ArmoryArtifactSpec(
      id: 'crown_goddess',
      title: 'Goddess',
      subtitle: 'Divine Amethyst Lotus Arch Tiara',
      badgeLabel: 'RANK 5',
      assetPath: 'assets/emojis/goddess.png',
      accentColor: Color(0xFF9B59B6),
      metalwork: 'Filigree Lotus Arches & White Gold Rim',
      gemstones: 'Royal Amethysts, Emeralds & Moonstones',
    ),
    ArmoryArtifactSpec(
      id: 'crown_demi_goddess',
      title: 'Demi Goddess',
      subtitle: 'Moonstone Rainbow Filigree Circlet',
      badgeLabel: 'RANK 6',
      assetPath: 'assets/emojis/demi_goddess.png',
      accentColor: Color(0xFFFF69B4),
      metalwork: 'Silver-Platinum & Warm Gold Lacework',
      gemstones: 'Rainbow Moonstone Cabochons & Aquamarines',
    ),
    ArmoryArtifactSpec(
      id: 'crown_dark_angel',
      title: 'Dark Angel',
      subtitle: 'Obsidian Seraphim Gothic Crown',
      badgeLabel: 'RANK 7',
      assetPath: 'assets/emojis/dark_angel.png',
      accentColor: Color(0xFF8E63C8),
      metalwork: 'Smoked Gunmetal Wing Spires & Violet Enamel',
      gemstones: 'Dark Amethyst Prisms & Tahitian Pearls',
    ),
    ArmoryArtifactSpec(
      id: 'crown_queen',
      title: 'Queen',
      subtitle: 'Openwork Sovereign Imperial Crown',
      badgeLabel: 'RANK 8',
      assetPath: 'assets/emojis/queen.png',
      accentColor: Color(0xFFFF6347),
      metalwork: '24K Openwork Cage, Fleur-de-lis & Diamond Monde',
      gemstones: 'Heart-Cut Pigeon-Blood Ruby & Akoya Pearls',
    ),
    ArmoryArtifactSpec(
      id: 'crown_elfwitch',
      title: 'Elfwitch',
      subtitle: 'Arcane Sylphid Emerald Leaf Tiara',
      badgeLabel: 'RANK 9',
      assetPath: 'assets/emojis/elfwitch.png',
      accentColor: Color(0xFF2ECC71),
      metalwork: 'Intertwined Leaf-Vined Gold & Platinum Filigree',
      gemstones: 'Teardrop Emeralds & Marquise White Diamonds',
    ),
    ArmoryArtifactSpec(
      id: 'crown_mystique',
      title: 'Mystique',
      subtitle: 'Arcane Violet Geode Diadem',
      badgeLabel: 'RANK 10',
      assetPath: 'assets/emojis/mystique.png',
      accentColor: Color(0xFF8A5CFF),
      metalwork: 'Champagne-Gold Scrolls & Arcane Enamel Medallions',
      gemstones: 'Magenta Geodes & Violet Amethyst Marquises',
    ),
    ArmoryArtifactSpec(
      id: 'crown_enchantress',
      title: 'Enchantress',
      subtitle: 'Rose-Gold & Plum Sovereign Tiara',
      badgeLabel: 'RANK 11',
      assetPath: 'assets/emojis/enchantress.png',
      accentColor: Color(0xFF1ABC9C),
      metalwork: 'Warm Rose-Gold Scrollwork & Plum Enamel Fields',
      gemstones: 'Cushion Amethysts & Pavé White Diamonds',
    ),
    ArmoryArtifactSpec(
      id: 'crown_first_born',
      title: 'First Born Princess',
      subtitle: 'Heir Apparent Rose-Gold Coronet',
      badgeLabel: 'RANK 12',
      assetPath: 'assets/emojis/first_born_princess.png',
      accentColor: Color(0xFFBA68C8),
      metalwork: 'Pink-Gold Beveled Gallery & Scalloped Band',
      gemstones: 'Akoya Pearl Tips & Marquise Ruby Accents',
    ),
    ArmoryArtifactSpec(
      id: 'crown_second_born',
      title: 'Second Born Princess',
      subtitle: 'Blush Rose-Silver Orchid Tiara',
      badgeLabel: 'RANK 13',
      assetPath: 'assets/emojis/second_born_princess.png',
      accentColor: Color(0xFFE082C3),
      metalwork: 'Blush Rose-Silver Filigree & Pavé Rails',
      gemstones: 'Faceted Orchid Crystals & Soft Pearls',
    ),
    ArmoryArtifactSpec(
      id: 'crown_third_born',
      title: 'Third Born Princess',
      subtitle: 'Petal-Pink Imperial Youth Diadem',
      badgeLabel: 'RANK 14',
      assetPath: 'assets/emojis/third_born_princess.png',
      accentColor: Color(0xFFCE93D8),
      metalwork: 'Silver-Platinum Arches & Delicate Floral Scrolls',
      gemstones: 'Petal-Pink Pearls & Brilliant Cut Diamonds',
    ),
  ];

  /// All 14 sculpted 3D Royal House Crests mapped from [FamilyCrest3dModel.specs].
  static final List<ArmoryArtifactSpec> familyCrests = [
    for (int i = 0; i < FamilyCrest3dModel.specs.length; i++)
      ArmoryArtifactSpec(
        id: 'family_${FamilyCrest3dModel.specs[i].familyName.toLowerCase()}',
        title: FamilyCrest3dModel.specs[i].title,
        subtitle: FamilyCrest3dModel.specs[i].subtitle,
        badgeLabel: 'HOUSE ${i + 1}',
        assetPath: FamilyCrest3dModel.specs[i].assetPath,
        accentColor: FamilyCrest3dModel.specs[i].accentColor,
        metalwork:
            '${_materialLabel(FamilyCrest3dModel.specs[i].primaryMetal)} & ${_materialLabel(FamilyCrest3dModel.specs[i].recessedMetal)}',
        gemstones:
            '${_materialLabel(FamilyCrest3dModel.specs[i].primaryGem)} & ${_materialLabel(FamilyCrest3dModel.specs[i].secondaryGem)}',
        isFamilyCrest: true,
      ),
  ];

  static String _materialLabel(CrownMaterial3d mat) {
    return switch (mat) {
      CrownMaterial3d.goldPolished => '24K Sovereign Gold',
      CrownMaterial3d.goldRecessed => 'Antique Gold Relief',
      CrownMaterial3d.champagneGold => 'Champagne Gold',
      CrownMaterial3d.champagneRecessed => 'Champagne Relief',
      CrownMaterial3d.roseGold => 'Warm Rose Gold',
      CrownMaterial3d.roseGoldRecessed => 'Brushed Rose Gold',
      CrownMaterial3d.silverPlatinum => 'Silver Platinum',
      CrownMaterial3d.darkGunmetal => 'Smoked Gunmetal',
      CrownMaterial3d.darkVioletEnamel => 'Midnight Violet Enamel',
      CrownMaterial3d.plumEnamel => 'Royal Plum Enamel',
      CrownMaterial3d.fireOpal => 'Blazing Fire Opal',
      CrownMaterial3d.sapphireBlue => 'Royal Sapphire',
      CrownMaterial3d.royalCrimsonRuby => 'Pigeon-Blood Ruby',
      CrownMaterial3d.rubyPink => 'Pink Ruby',
      CrownMaterial3d.diamondWhite => 'White Diamond',
      CrownMaterial3d.crystalBriolette => 'Clear Crystal Briolette',
      CrownMaterial3d.royalDarkAmethyst => 'Imperial Dark Amethyst',
      CrownMaterial3d.amethystPurple => 'Violet Amethyst',
      CrownMaterial3d.opalRainbow => 'Rainbow Opal',
      CrownMaterial3d.moonstoneOpal => 'Adularescent Moonstone',
      CrownMaterial3d.emeraldGreen => 'Colombian Emerald',
      CrownMaterial3d.peridotGreen => 'Spring Peridot',
      CrownMaterial3d.magentaGeode => 'Magenta Geode',
      _ => 'Precious Royal Work',
    };
  }
}

/// Interactive 3D Showroom displaying all 14 Queendom Rank Crowns and all 14
/// Sculpted Royal Family Crests with live studio lighting, wireframe CAD view,
/// Coronation 360° Spin, and side-by-side synchronized Compare Mode.
class RoyalCrownArmoryScreen extends StatefulWidget {
  final int initialTabIndex;
  final String? initialArtifactId;

  const RoyalCrownArmoryScreen({
    super.key,
    this.initialTabIndex = 0,
    this.initialArtifactId,
  });

  @override
  State<RoyalCrownArmoryScreen> createState() => _RoyalCrownArmoryScreenState();
}

class _RoyalCrownArmoryScreenState extends State<RoyalCrownArmoryScreen>
    with TickerProviderStateMixin {
  late final TabController _tabController;
  late final AnimationController _turntableController;
  late final AnimationController _inertiaController;
  late final AnimationController _coronationController;

  late ArmoryArtifactSpec _primaryArtifact;
  late ArmoryArtifactSpec _compareArtifact;
  CrownLightingPreset3d _lightingPreset = CrownLightingPreset3d.royalGold;

  bool _autoTurntable = true;
  bool _wireframeOverlay = false;
  bool _compareMode = false;
  bool _assignToCompareSlot = false;
  bool _isDragging = false;

  double _manualYaw = 0.28;
  double _manualPitch = -0.22;
  double _zoom = 1.0;
  double _baseZoom = 1.0;
  double _velYaw = 0.0;
  double _velPitch = 0.0;
  double _lastInertiaTick = 0.0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
    )..addListener(() {
        if (!_tabController.indexIsChanging && mounted) {
          setState(() {});
        }
      });

    final all = [
      ...ArmoryArtifactSpec.rankCrowns,
      ...ArmoryArtifactSpec.familyCrests,
    ];
    _primaryArtifact = all.firstWhere(
      (a) => a.id == widget.initialArtifactId,
      orElse: () => _tabController.index == 1
          ? ArmoryArtifactSpec.familyCrests.first
          : ArmoryArtifactSpec.rankCrowns.first,
    );
    _compareArtifact = ArmoryArtifactSpec.rankCrowns[7]; // Queen Imperial Crown

    _turntableController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();

    _inertiaController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..addListener(_onInertiaTick);

    _coronationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    )..addListener(() => setState(() {}));
  }

  void _onInertiaTick() {
    final t = _inertiaController.value;
    final dt = (t - _lastInertiaTick).clamp(0.0, 0.1);
    _lastInertiaTick = t;
    if (dt <= 0) return;
    final decay = math.pow(1.0 - t, 1.8).toDouble();
    setState(() {
      _manualYaw += _velYaw * dt * decay;
      _manualPitch = (_manualPitch - _velPitch * dt * decay).clamp(-0.95, 0.72);
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _turntableController.dispose();
    _inertiaController.dispose();
    _coronationController.dispose();
    super.dispose();
  }

  void _setAnglePreset(double yaw, double pitch) {
    _inertiaController.stop();
    setState(() {
      _autoTurntable = false;
      _manualYaw = yaw;
      _manualPitch = pitch;
    });
  }

  void _triggerCoronationSpin() {
    _inertiaController.stop();
    setState(() => _autoTurntable = false);
    _coronationController.forward(from: 0.0);
  }

  void _selectArtifact(ArmoryArtifactSpec spec) {
    setState(() {
      if (_compareMode && _assignToCompareSlot) {
        _compareArtifact = spec;
      } else {
        _primaryArtifact = spec;
      }
    });
  }

  double _currentTotalYaw() {
    final spin = (_autoTurntable && !_isDragging)
        ? _turntableController.value * math.pi * 2.0
        : 0.0;
    final coronation = _coronationController.isAnimating
        ? Curves.easeInOutCubic.transform(_coronationController.value) *
            math.pi *
            2.0
        : 0.0;
    return _manualYaw + spin + coronation;
  }

  @override
  Widget build(BuildContext context) {
    final activeItems = _tabController.index == 0
        ? ArmoryArtifactSpec.rankCrowns
        : ArmoryArtifactSpec.familyCrests;

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: appBarColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFFFFD700).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFFFFD700).withValues(alpha: 0.4),
                ),
              ),
              child: const Icon(
                Icons.workspace_premium_rounded,
                color: Color(0xFFFFD700),
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Royal 3D Crown Armory',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16.5,
                    ),
                  ),
                  Text(
                    '14 Hierarchy Crowns • 14 House Crests',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white60,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ChoiceChip(
              label: Text(
                _compareMode ? 'Compare: ON' : 'Compare 2',
                style: TextStyle(
                  color: _compareMode ? Colors.black : Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
              selected: _compareMode,
              selectedColor: const Color(0xFFFFD700),
              backgroundColor: const Color(0xFF1E1A2E),
              side: BorderSide(
                color: _compareMode
                    ? const Color(0xFFFFD700)
                    : Colors.white.withValues(alpha: 0.16),
              ),
              onSelected: (val) => setState(() {
                _compareMode = val;
                _assignToCompareSlot = val;
              }),
            ),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF161426),
              Color(0xFF0A0A0F),
            ],
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 960;
            if (isWide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 5,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 18, 12, 24),
                      child: _buildHeroStage(isWide: true),
                    ),
                  ),
                  Expanded(
                    flex: 7,
                    child: Column(
                      children: [
                        _buildCollectionHeader(),
                        Expanded(
                          child: _buildArtifactGrid(
                            activeItems,
                            crossAxisCount:
                                constraints.maxWidth >= 1320 ? 3 : 2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }

            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                    child: _buildHeroStage(isWide: false),
                  ),
                ),
                SliverToBoxAdapter(
                  child: _buildCollectionHeader(),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: constraints.maxWidth >= 600 ? 3 : 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.84,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => _buildGridCard(activeItems[index]),
                      childCount: activeItems.length,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildCollectionHeader() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: const Color(0xFF141222),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        children: [
          TabBar(
            controller: _tabController,
            indicator: BoxDecoration(
              color: tabColor.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tabColor.withValues(alpha: 0.6)),
            ),
            indicatorSize: TabBarIndicatorSize.tab,
            dividerColor: Colors.transparent,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white60,
            labelStyle: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 12.5,
            ),
            tabs: [
              Tab(
                text: 'Crowns (${ArmoryArtifactSpec.rankCrowns.length})',
              ),
              Tab(
                text:
                    'Royal Houses (${ArmoryArtifactSpec.familyCrests.length})',
              ),
            ],
          ),
          if (_compareMode) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _buildCompareSlotPill(
                    slotLabel: 'SLOT A',
                    artifact: _primaryArtifact,
                    active: !_assignToCompareSlot,
                    onTap: () => setState(() => _assignToCompareSlot = false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildCompareSlotPill(
                    slotLabel: 'SLOT B',
                    artifact: _compareArtifact,
                    active: _assignToCompareSlot,
                    onTap: () => setState(() => _assignToCompareSlot = true),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCompareSlotPill({
    required String slotLabel,
    required ArmoryArtifactSpec artifact,
    required bool active,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: active
              ? artifact.accentColor.withValues(alpha: 0.18)
              : Colors.black.withValues(alpha: 0.28),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active
                ? artifact.accentColor
                : Colors.white.withValues(alpha: 0.14),
            width: active ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Text(
              '$slotLabel:',
              style: TextStyle(
                color: artifact.accentColor,
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                artifact.title,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildArtifactGrid(
    List<ArmoryArtifactSpec> items, {
    required int crossAxisCount,
  }) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 10, 20, 28),
      itemCount: items.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.86,
      ),
      itemBuilder: (context, index) => _buildGridCard(items[index]),
    );
  }

  Widget _buildGridCard(ArmoryArtifactSpec spec) {
    final isPrimary = spec.id == _primaryArtifact.id;
    final isCompared = _compareMode && spec.id == _compareArtifact.id;
    final activeBorder = isPrimary || isCompared;
    return _ArmoryArtifactCard(
      spec: spec,
      isPrimary: isPrimary,
      isCompared: isCompared,
      lightingPreset: activeBorder
          ? _lightingPreset
          : CrownLightingPreset3d.royalGold,
      onTap: () => _selectArtifact(spec),
    );
  }

  Widget _buildHeroStage({required bool isWide}) {
    final accent = _primaryArtifact.accentColor;
    final stageHeight = _compareMode
        ? (isWide ? 310.0 : 230.0)
        : (isWide ? 340.0 : 250.0);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF141222),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: accent.withValues(alpha: 0.36),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.12),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header banner + open full vault button
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: accent.withValues(alpha: 0.5)),
                ),
                child: Text(
                  _compareMode
                      ? 'SYNC COMPARE'
                      : _primaryArtifact.badgeLabel,
                  style: TextStyle(
                    color: accent,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _compareMode
                          ? '${_primaryArtifact.title} vs ${_compareArtifact.title}'
                          : _primaryArtifact.title,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      _compareMode
                          ? 'Drag either crown to orbit both 3D silhouettes together'
                          : _primaryArtifact.subtitle,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.65),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Open in 3D Vault Sheet',
                icon: Icon(Icons.open_in_full_rounded, color: accent, size: 18),
                onPressed: () => Royal3dCrownWidget.showVault(
                  context: context,
                  assetPath: _primaryArtifact.assetPath,
                  title: _primaryArtifact.title,
                  glowColor: _primaryArtifact.accentColor,
                  initialLighting: _lightingPreset,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Interactive 3D Viewport
          Listener(
            onPointerSignal: (event) {
              if (event is PointerScrollEvent) {
                setState(() {
                  _zoom = (_zoom - event.scrollDelta.dy * 0.0018)
                      .clamp(0.75, 1.80);
                });
              }
            },
            child: GestureDetector(
              onDoubleTap: () {
                _inertiaController.stop();
                setState(() {
                  _manualYaw = 0.28;
                  _manualPitch = -0.22;
                  _zoom = 1.0;
                });
              },
              onScaleStart: (_) {
                _inertiaController.stop();
                _baseZoom = _zoom;
                setState(() {
                  _isDragging = true;
                  _autoTurntable = false;
                });
              },
              onScaleUpdate: (d) {
                setState(() {
                  _manualYaw += d.focalPointDelta.dx * 0.015;
                  _manualPitch = (_manualPitch - d.focalPointDelta.dy * 0.015)
                      .clamp(-0.95, 0.72);
                  if (d.scale != 1.0) {
                    _zoom = (_baseZoom * d.scale).clamp(0.75, 1.80);
                  }
                });
              },
              onScaleEnd: (d) {
                final v = d.velocity.pixelsPerSecond;
                setState(() => _isDragging = false);
                if (v.distance > 120) {
                  _velYaw = (v.dx * 0.008).clamp(-10.0, 10.0);
                  _velPitch = (v.dy * 0.006).clamp(-6.0, 6.0);
                  _lastInertiaTick = 0.0;
                  _inertiaController.forward(from: 0.0);
                }
              },
              child: Container(
                height: stageHeight,
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: [
                      _lightingPreset.accentColor.withValues(alpha: 0.16),
                      accent.withValues(alpha: 0.06),
                      Colors.black.withValues(alpha: 0.45),
                    ],
                    radius: 0.9,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: _lightingPreset.accentColor.withValues(alpha: 0.26),
                  ),
                ),
                child: AnimatedBuilder(
                  animation: Listenable.merge([
                    _turntableController,
                    _coronationController,
                  ]),
                  builder: (context, _) {
                    final totalYaw = _currentTotalYaw();
                    final yawDeg =
                        ((totalYaw * 180 / math.pi) % 360 + 360).round() % 360;

                    if (_compareMode) {
                      return Row(
                        children: [
                          Expanded(
                            child: _buildStageViewportTile(
                              artifact: _primaryArtifact,
                              label: 'A • ${_primaryArtifact.title}',
                              yaw: totalYaw,
                              yawDeg: yawDeg,
                            ),
                          ),
                          Container(
                            width: 1,
                            margin: const EdgeInsets.symmetric(vertical: 16),
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                          Expanded(
                            child: _buildStageViewportTile(
                              artifact: _compareArtifact,
                              label: 'B • ${_compareArtifact.title}',
                              yaw: totalYaw,
                              yawDeg: yawDeg,
                            ),
                          ),
                        ],
                      );
                    }

                    final mesh = resolveCrown3dMesh(_primaryArtifact.assetPath);
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        RepaintBoundary(
                          child: CustomPaint(
                            size: Size(stageHeight * 1.1, stageHeight - 16),
                            painter: buildCrownPainter(
                              assetPath: _primaryArtifact.assetPath,
                              yaw: totalYaw,
                              pitch: _manualPitch,
                              glowColor: accent,
                              zoom: _zoom,
                              wireframeOverlay: _wireframeOverlay,
                              lightingPreset: _lightingPreset,
                            ),
                          ),
                        ),
                        Positioned(
                          top: 10,
                          left: 12,
                          child: _stageOverlayBadge(
                            '${_lightingPreset.shortLabel} • $yawDeg°',
                            _lightingPreset.accentColor,
                          ),
                        ),
                        if (mesh != null)
                          Positioned(
                            bottom: 10,
                            left: 12,
                            child: _stageOverlayBadge(
                              '${mesh.vertexCount} verts • ${mesh.triCount} tris',
                              Colors.white70,
                            ),
                          ),
                        Positioned(
                          top: 10,
                          right: 12,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => setState(
                                () => _wireframeOverlay = !_wireframeOverlay),
                            child: _stageOverlayBadge(
                              'MESH',
                              _wireframeOverlay ? accent : Colors.white70,
                              highlighted: _wireframeOverlay,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Camera & Animation Presets
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              _controlChip('0° FRONT', () => _setAnglePreset(0.0, -0.22), accent),
              _controlChip('45° TILT', () => _setAnglePreset(0.78, -0.22), accent),
              _controlChip('90° SIDE', () => _setAnglePreset(1.57, -0.22), accent),
              _controlChip('180° BACK', () => _setAnglePreset(math.pi, -0.22), accent),
              _controlChip('TOP VIEW', () => _setAnglePreset(0.45, -0.68), accent),
              _controlChip(
                _autoTurntable ? 'AUTO: 360°' : 'AUTO-SPIN',
                () => setState(() => _autoTurntable = !_autoTurntable),
                accent,
                active: _autoTurntable,
              ),
              _controlChip(
                'CORONATION',
                _triggerCoronationSpin,
                const Color(0xFFFFD700),
                active: _coronationController.isAnimating,
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Studio Lighting Switcher
          Wrap(
            spacing: 7,
            runSpacing: 7,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'LIGHTING:',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                ),
              ),
              for (final preset in CrownLightingPreset3d.values)
                _controlChip(
                  preset.label,
                  () => setState(() => _lightingPreset = preset),
                  preset.accentColor,
                  active: _lightingPreset == preset,
                ),
            ],
          ),

          if (!_compareMode) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _specLine(
                    icon: Icons.architecture_rounded,
                    label: 'Metalwork',
                    value: _primaryArtifact.metalwork,
                    accent: accent,
                  ),
                  const SizedBox(height: 6),
                  _specLine(
                    icon: Icons.diamond_outlined,
                    label: 'Gemstones',
                    value: _primaryArtifact.gemstones,
                    accent: accent,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStageViewportTile({
    required ArmoryArtifactSpec artifact,
    required String label,
    required double yaw,
    required int yawDeg,
  }) {
    final mesh = resolveCrown3dMesh(artifact.assetPath);
    return Stack(
      alignment: Alignment.center,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 18),
          child: RepaintBoundary(
            child: CustomPaint(
              size: const Size(180, 180),
              painter: buildCrownPainter(
                assetPath: artifact.assetPath,
                yaw: yaw,
                pitch: _manualPitch,
                glowColor: artifact.accentColor,
                zoom: _zoom,
                wireframeOverlay: _wireframeOverlay,
                lightingPreset: _lightingPreset,
              ),
            ),
          ),
        ),
        Positioned(
          top: 8,
          left: 8,
          right: 8,
          child: Center(
            child: _stageOverlayBadge(label, artifact.accentColor),
          ),
        ),
        if (mesh != null)
          Positioned(
            bottom: 8,
            child: _stageOverlayBadge(
              '${mesh.triCount} tris • $yawDeg°',
              Colors.white60,
            ),
          ),
      ],
    );
  }

  Widget _stageOverlayBadge(
    String label,
    Color color, {
    bool highlighted = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: highlighted
            ? color.withValues(alpha: 0.25)
            : Colors.black.withValues(alpha: 0.52),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  Widget _controlChip(
    String label,
    VoidCallback onTap,
    Color color, {
    bool active = false,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? color.withValues(alpha: 0.24)
              : Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: active ? color : color.withValues(alpha: 0.28),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? color : Colors.white.withValues(alpha: 0.85),
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
      ),
    );
  }

  Widget _specLine({
    required IconData icon,
    required String label,
    required String value,
    required Color accent,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: accent),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

/// Performance-isolated Armory collection tile. Uses static 3D angle until
/// hovered or selected so scrolling smoothly renders 14 cards with zero frame drops.
class _ArmoryArtifactCard extends StatefulWidget {
  final ArmoryArtifactSpec spec;
  final bool isPrimary;
  final bool isCompared;
  final CrownLightingPreset3d lightingPreset;
  final VoidCallback onTap;

  const _ArmoryArtifactCard({
    required this.spec,
    required this.isPrimary,
    required this.isCompared,
    required this.lightingPreset,
    required this.onTap,
  });

  @override
  State<_ArmoryArtifactCard> createState() => _ArmoryArtifactCardState();
}

class _ArmoryArtifactCardState extends State<_ArmoryArtifactCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
    final active = widget.isPrimary || widget.isCompared;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: RepaintBoundary(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: active
                  ? spec.accentColor.withValues(alpha: 0.14)
                  : const Color(0xFF141222),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: active
                    ? spec.accentColor
                    : (_hovered
                        ? spec.accentColor.withValues(alpha: 0.55)
                        : Colors.white.withValues(alpha: 0.08)),
                width: active ? 1.6 : 1.0,
              ),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: spec.accentColor.withValues(alpha: 0.22),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : const [],
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: spec.accentColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        spec.badgeLabel,
                        style: TextStyle(
                          color: spec.accentColor,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (widget.isPrimary || widget.isCompared)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: spec.accentColor,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          widget.isPrimary ? 'A' : 'B',
                          style: const TextStyle(
                            color: Colors.black,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                  ],
                ),
                Expanded(
                  child: Center(
                    child: Royal3dCrownWidget(
                      assetPath: spec.assetPath,
                      position: spec.title,
                      size: 86,
                      interactive: false,
                      idleFloating: _hovered || active,
                      enableInspect: false,
                      enableShadow: false,
                      glowColor: spec.accentColor,
                      lightingPreset: widget.lightingPreset,
                    ),
                  ),
                ),
                Text(
                  spec.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  spec.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.58),
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
