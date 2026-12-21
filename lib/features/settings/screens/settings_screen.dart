import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/app_update_service.dart';
import 'package:worship_chat/common/utils/cloudinary_storage_service.dart';
import 'package:worship_chat/common/utils/device_media_download_manager.dart';
import 'package:worship_chat/common/utils/diagnostics_service.dart';
import 'package:worship_chat/common/widgets/desktop_layout.dart';
import 'package:worship_chat/common/widgets/user_avatar.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';
import 'package:worship_chat/features/assistant/screens/ai_assistant_screen.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_avatar.dart';
import 'package:worship_chat/features/group/screens/instagram_profile_downloader_screen.dart';
import 'package:worship_chat/features/settings/screens/cloudinary_storage_screen.dart';
import 'package:worship_chat/features/settings/screens/development_screen.dart';
import 'package:worship_chat/features/settings/screens/display_settings_screen.dart';
import 'package:worship_chat/features/settings/screens/home_widget_settings_screen.dart';
import 'package:worship_chat/features/settings/screens/queendom_management_screen.dart';
import 'package:worship_chat/models/user_model.dart';

class SettingsScreen extends StatelessWidget {
  static const routeName = '/settings-screen';

  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0E17),
      appBar: AppBar(
        backgroundColor: const Color(0xFF161426),
        elevation: 0,
        title: const Text(
          'Settings',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF161426),
              Color(0xFF0F0E17),
            ],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: DesktopLayout.isWideViewport(context) ? 28 : 16,
              vertical: 20,
            ),
            child: Builder(
              builder: (context) {
                final queendomCard = _buildSettingsCard([
                  _buildSettingsRow(
                    icon: Icons.auto_awesome,
                    iconColor: const Color(0xFFFFD700),
                    title: 'Queendom Families & Categories',
                    subtitle: 'Add custom families, positions & group categories',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const QueendomManagementScreen(),
                        ),
                      );
                    },
                  ),
                ]);

                final appearanceCard = _buildSettingsCard([
                  _buildSettingsRow(
                    icon: Icons.palette_rounded,
                    iconColor: const Color(0xFF8B5CF6),
                    title: 'Display Settings',
                    subtitle: 'Chat bubble transparency, slider & preview',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const DisplaySettingsScreen(),
                        ),
                      );
                    },
                  ),
                  Divider(
                    height: 1,
                    thickness: 0.6,
                    indent: 68,
                    endIndent: 16,
                    color: Colors.white.withValues(alpha: 0.07),
                  ),
                  _buildSettingsRow(
                    icon: Icons.widgets_rounded,
                    iconColor: const Color(0xFFFF2D78),
                    title: 'Home Screen Widget',
                    subtitle: 'Photo widget playlist, desktop frame & cloud sync',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const HomeWidgetSettingsScreen(),
                        ),
                      );
                    },
                  ),
                  Divider(
                    height: 1,
                    thickness: 0.6,
                    indent: 68,
                    endIndent: 16,
                    color: Colors.white.withValues(alpha: 0.07),
                  ),
                  ValueListenableBuilder<DeviceDownloadJobSnapshot>(
                    valueListenable:
                        DeviceMediaDownloadManager.instance.stateNotifier,
                    builder: (context, job, _) {
                      final activeText = job.isActive
                          ? '${job.completedItems}/${job.totalItems}'
                          : null;
                      return _buildSettingsRow(
                        icon: Icons.download_for_offline_rounded,
                        iconColor: const Color(0xFFE1306C),
                        title: 'Instagram Profile Downloader',
                        subtitle:
                            'Save full-quality photos & videos directly to device',
                        trailing: activeText != null
                            ? Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE1306C)
                                      .withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  activeText,
                                  style: const TextStyle(
                                    color: Color(0xFFFF85A2),
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              )
                            : null,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  const InstagramProfileDownloaderScreen(),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ]);

                final cloudStorageCard = _buildSettingsCard([
                  ValueListenableBuilder<CloudinaryStorageConfig>(
                    valueListenable:
                        CloudinaryStorageService.instance.configNotifier,
                    builder: (context, config, _) {
                      return _buildSettingsRow(
                        icon: Icons.cloud_upload_rounded,
                        iconColor: const Color(0xFF38BDF8),
                        title: 'Cloudinary Storage',
                        subtitle:
                            'Active: ${config.activeAccount.label}',
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF38BDF8)
                                .withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${formatCloudinaryFileCount(config.totalFiles)} files',
                            style: const TextStyle(
                              color: Color(0xFF7DD3FC),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              settings: const RouteSettings(
                                name: CloudinaryStorageScreen.routeName,
                              ),
                              builder: (_) => const CloudinaryStorageScreen(),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ]);

                final updatesCard = _buildSettingsCard([
                  const _CheckForUpdatesRow(),
                ]);

                final devCard = _buildSettingsCard([
                  ValueListenableBuilder<List<DiagnosticReport>>(
                    valueListenable: DiagnosticsService.instance.reportsNotifier,
                    builder: (context, reports, _) {
                      final unresolvedCount = reports
                          .where(
                            (r) =>
                                !r.isResolved &&
                                (r.kind == DiagnosticReportKind.crash ||
                                    r.kind == DiagnosticReportKind.error),
                          )
                          .length;
                      return _buildSettingsRow(
                        icon: Icons.developer_mode_rounded,
                        iconColor: const Color(0xFF00E5FF),
                        title: 'Development',
                        subtitle:
                            'Crash reports, performance metrics & error logs',
                        trailing: unresolvedCount > 0
                            ? Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFF4D6D)
                                      .withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: const Color(0xFFFF4D6D)
                                        .withValues(alpha: 0.55),
                                  ),
                                ),
                                child: Text(
                                  '$unresolvedCount',
                                  style: const TextStyle(
                                    color: Color(0xFFFF4D6D),
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              )
                            : null,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              settings: const RouteSettings(
                                name: DevelopmentScreen.routeName,
                              ),
                              builder: (_) => const DevelopmentScreen(),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ]);

                final aboutCard = _buildSettingsCard([
                  _buildSettingsRow(
                    icon: Icons.workspace_premium_rounded,
                    iconColor: const Color(0xFFFFD700),
                    title: 'Worship Chat',
                    subtitle: 'Imperial Queendom Edition',
                    showArrow: false,
                    trailing: Image.asset(
                      'assets/emojis/queen.png',
                      width: 18,
                      height: 18,
                      fit: BoxFit.contain,
                    ),
                  ),
                ]);

                if (DesktopLayout.isWideViewport(context, minWidth: 880)) {
                  return DesktopConstrainedBody(
                    maxWidth: 1120,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 5,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildUserProfileTile(context),
                              const SizedBox(height: 22),
                              _buildSectionTitle('PERSONAL AI ASSISTANT'),
                              const SizedBox(height: 10),
                              const _AiCompanionSettingsCard(),
                              const SizedBox(height: 22),
                              _buildSectionTitle('ABOUT & VERSION'),
                              const SizedBox(height: 10),
                              aboutCard,
                            ],
                          ),
                        ),
                        const SizedBox(width: 24),
                        Expanded(
                          flex: 6,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSectionTitle('QUEENDOM CUSTOMIZATION'),
                              const SizedBox(height: 10),
                              queendomCard,
                              const SizedBox(height: 22),
                              _buildSectionTitle('PREFERENCES & APPEARANCE'),
                              const SizedBox(height: 10),
                              appearanceCard,
                              const SizedBox(height: 22),
                              _buildSectionTitle('CLOUD STORAGE'),
                              const SizedBox(height: 10),
                              cloudStorageCard,
                              const SizedBox(height: 22),
                              _buildSectionTitle('APP UPDATES'),
                              const SizedBox(height: 10),
                              updatesCard,
                              const SizedBox(height: 22),
                              _buildSectionTitle('DEVELOPMENT'),
                              const SizedBox(height: 10),
                              devCard,
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildUserProfileTile(context),
                    const SizedBox(height: 24),
                    _buildSectionTitle('QUEENDOM CUSTOMIZATION'),
                    const SizedBox(height: 10),
                    queendomCard,
                    const SizedBox(height: 24),
                    _buildSectionTitle('PREFERENCES & APPEARANCE'),
                    const SizedBox(height: 10),
                    appearanceCard,
                    const SizedBox(height: 24),
                    _buildSectionTitle('CLOUD STORAGE'),
                    const SizedBox(height: 10),
                    cloudStorageCard,
                    const SizedBox(height: 24),
                    _buildSectionTitle('PERSONAL AI ASSISTANT'),
                    const SizedBox(height: 10),
                    const _AiCompanionSettingsCard(),
                    const SizedBox(height: 24),
                    _buildSectionTitle('APP UPDATES'),
                    const SizedBox(height: 10),
                    updatesCard,
                    const SizedBox(height: 24),
                    _buildSectionTitle('DEVELOPMENT'),
                    const SizedBox(height: 10),
                    devCard,
                    const SizedBox(height: 24),
                    _buildSectionTitle('ABOUT & VERSION'),
                    const SizedBox(height: 10),
                    aboutCard,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUserProfileTile(BuildContext context) {
    if (!Hive.isBoxOpen('userBox')) {
      return _buildProfileContainer(
        context,
        displayName: 'Devotee',
        userName: '',
        email: '',
        profilePic: null,
      );
    }
    return ValueListenableBuilder(
      valueListenable: Hive.box<UserModel>('userBox').listenable(),
      builder: (context, Box<UserModel> box, _) {
        final user = box.get('currentUser');
        final displayName = user?.name ?? 'Devotee';
        final userName = user?.userName != null && user!.userName!.isNotEmpty
            ? '@${user.userName}'
            : '';
        final email = user?.email ?? '';

        return _buildProfileContainer(
          context,
          displayName: displayName,
          userName: userName,
          email: email,
          profilePic: user?.profilePic,
        );
      },
    );
  }

  Widget _buildProfileContainer(
    BuildContext context, {
    required String displayName,
    required String userName,
    required String email,
    required String? profilePic,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF161426),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.10),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: tabColor.withValues(alpha: 0.8),
                width: 1.5,
              ),
            ),
            child: UserAvatar(url: profilePic, radius: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (userName.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    userName,
                    style: TextStyle(
                      color: tabColor.withValues(alpha: 0.9),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (email.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    email,
                    style: TextStyle(
                      color: Colors.grey[400],
                      fontSize: 11,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) => buildSectionTitle(title);

  /// Shared uppercase section header matching the royal dark Settings styling.
  static Widget buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: TextStyle(
          color: Colors.grey[400],
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
        ),
      ),
    );
  }

  Widget _buildSettingsCard(List<Widget> children) => buildCard(children);

  /// Shared `#161426` card container with subtle border used across Settings & Profile.
  static Widget buildCard(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF161426),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.09),
          width: 0.8,
        ),
      ),
      child: Column(
        children: children,
      ),
    );
  }

  Widget _buildSettingsRow({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
    bool showArrow = true,
    Widget? trailing,
  }) =>
      buildRow(
        icon: icon,
        iconColor: iconColor,
        title: title,
        subtitle: subtitle,
        onTap: onTap,
        showArrow: showArrow,
        trailing: trailing,
      );

  /// Shared row layout used across static and stateful settings items.
  static Widget buildRow({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
    bool showArrow = true,
    Widget? trailing,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: iconColor.withValues(alpha: 0.35),
                  width: 0.8,
                ),
              ),
              child: Icon(icon, size: 19, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: Colors.grey[400],
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            ?trailing,
            if (showArrow && trailing == null)
              const Icon(
                Icons.arrow_forward_ios_rounded,
                color: Colors.white38,
                size: 13,
              ),
          ],
        ),
      ),
    );
  }
}

class _CheckForUpdatesRow extends StatefulWidget {
  const _CheckForUpdatesRow();

  @override
  State<_CheckForUpdatesRow> createState() => _CheckForUpdatesRowState();
}

class _CheckForUpdatesRowState extends State<_CheckForUpdatesRow> {
  InstalledAppVersion? _installed;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _loadInstalledVersion();
  }

  Future<void> _loadInstalledVersion() async {
    final ver = await AppUpdateService.instance.getInstalledVersion();
    if (mounted) {
      setState(() => _installed = ver);
    }
  }

  Future<void> _onCheckPressed() async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      await AppUpdateService.instance.checkManually(context);
    } finally {
      if (mounted) {
        setState(() => _checking = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = _installed == null
        ? 'Tap to check for new APK releases'
        : 'Installed: v${_installed!.versionName}+${_installed!.versionCode} • Tap to check';

    return SettingsScreen.buildRow(
      icon: Icons.system_update_rounded,
      iconColor: tabColor,
      title: 'Check for Updates',
      subtitle: subtitle,
      onTap: _checking ? null : _onCheckPressed,
      trailing: _checking
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: tabColor,
              ),
            )
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: tabColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: tabColor.withValues(alpha: 0.45),
                  width: 0.9,
                ),
              ),
              child: const Text(
                'Check',
                style: TextStyle(
                  color: tabColor,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
    );
  }
}

class _AiCompanionSettingsCard extends StatelessWidget {
  const _AiCompanionSettingsCard();

  @override
  Widget build(BuildContext context) {
    var hasScope = false;
    try {
      ProviderScope.containerOf(context, listen: false);
      hasScope = true;
    } catch (_) {
      hasScope = false;
    }

    if (hasScope) {
      return Consumer(
        builder: (context, ref, _) {
          final settings = ref.watch(aiAssistantSettingsProvider);
          final notifier = ref.read(aiAssistantSettingsProvider.notifier);
          return _buildCard(
            context: context,
            enabled: settings.enabled,
            character: settings.character,
            outfit: settings.outfit,
            onToggle: notifier.setEnabled,
            onSelectCharacter: notifier.setCharacter,
            onSelectOutfit: notifier.setOutfit,
          );
        },
      );
    }

    return ValueListenableBuilder<bool>(
      valueListenable: aiCompanionEnabledNotifier,
      builder: (context, enabled, _) => ValueListenableBuilder<AiCharacterId>(
        valueListenable: aiCompanionCharacterNotifier,
        builder: (context, character, _) =>
            ValueListenableBuilder<AiAvatarOutfit>(
          valueListenable: aiCompanionOutfitNotifier,
          builder: (context, outfit, _) => _buildCard(
            context: context,
            enabled: enabled,
            character: character,
            outfit: outfit,
            onToggle: (next) => aiCompanionEnabledNotifier.value = next,
            onSelectCharacter: (next) =>
                aiCompanionCharacterNotifier.value = next,
            onSelectOutfit: (next) => aiCompanionOutfitNotifier.value = next,
          ),
        ),
      ),
    );
  }

  Widget _buildCard({
    required BuildContext context,
    required bool enabled,
    required AiCharacterId character,
    required AiAvatarOutfit outfit,
    required ValueChanged<bool> onToggle,
    required ValueChanged<AiCharacterId> onSelectCharacter,
    required ValueChanged<AiAvatarOutfit> onSelectOutfit,
  }) {
    final profile = aiCharacterById(character);
    return SettingsScreen.buildCard([
      SettingsScreen.buildRow(
        icon: Icons.auto_awesome_rounded,
        iconColor: profile.primaryColor,
        title: '${profile.name} AI',
        subtitle: enabled
            ? 'Floating avatar active across screens (${profile.sanctuaryRole})'
            : 'Off — floating avatar & AI shortcuts are hidden',
        showArrow: false,
        onTap: () => onToggle(!enabled),
        trailing: Switch.adaptive(
          key: const Key('ai_companion_toggle_switch'),
          value: enabled,
          activeThumbColor: Colors.white,
          activeTrackColor: profile.primaryColor,
          inactiveThumbColor: Colors.white70,
          inactiveTrackColor: Colors.white.withValues(alpha: 0.14),
          onChanged: onToggle,
        ),
      ),
      if (enabled) ...[
        Divider(
          height: 1,
          thickness: 0.6,
          indent: 68,
          endIndent: 16,
          color: Colors.white.withValues(alpha: 0.07),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
                Text(
                  'AI COMPANIONS • FUCK TOYS OF QUEENS',
                  style: TextStyle(
                    color: Colors.grey[400],
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.85,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Only Fuck Toys of Queens serve as AI companions for Mistresses',
                  style: TextStyle(
                    color: Colors.grey[500],
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 10),
                for (int row = 0; row < kAiCharacters.length; row += 2) ...[
                  if (row > 0) const SizedBox(height: 8),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _buildCharacterOption(
                            profile: kAiCharacters[row],
                            selected: kAiCharacters[row].id == character,
                            onTap: () => onSelectCharacter(kAiCharacters[row].id),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: row + 1 < kAiCharacters.length
                              ? _buildCharacterOption(
                                  profile: kAiCharacters[row + 1],
                                  selected: kAiCharacters[row + 1].id == character,
                                  onTap: () => onSelectCharacter(
                                    kAiCharacters[row + 1].id,
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Text(
                  'AVATAR OUTFIT',
                  style: TextStyle(
                    color: Colors.grey[400],
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.85,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Applies live across chat, floating bubble, sheets & dialogs',
                  style: TextStyle(
                    color: Colors.grey[500],
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 9),
                AiOutfitSwitcherRow(
                  character: character,
                  activeOutfit: outfit,
                  onSelect: onSelectOutfit,
                ),
            ],
          ),
        ),
        Divider(
          height: 1,
          thickness: 0.6,
          indent: 68,
          endIndent: 16,
          color: Colors.white.withValues(alpha: 0.07),
        ),
        SettingsScreen.buildRow(
          icon: Icons.forum_rounded,
          iconColor: profile.softColor,
          title: 'Open Full Chat with ${profile.shortName}',
          subtitle: 'Craft wishes, get briefings, manage tasks & events',
          trailing: AiCompanionMiniAvatar(size: 24, character: profile.id),
          onTap: () => Navigator.pushNamed(context, AiAssistantScreen.routeName),
        ),
      ],
    ]);
  }

  Widget _buildCharacterOption({
    required AiCharacterProfile profile,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: Key('ai_character_option_${profile.id.name}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? profile.primaryColor.withValues(alpha: 0.16)
              : const Color(0xFF1E1B33),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? profile.primaryColor.withValues(alpha: 0.85)
                : Colors.white.withValues(alpha: 0.09),
            width: selected ? 1.4 : 0.9,
          ),
        ),
        child: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AiCompanionMiniAvatar(size: 36, character: profile.id),
                if (selected)
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      width: 15,
                      height: 15,
                      decoration: BoxDecoration(
                        color: profile.primaryColor,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFF161426),
                          width: 1.5,
                        ),
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        size: 10,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    profile.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '🖤 ${profile.sanctuaryRole}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? profile.softColor : Colors.grey[400],
                      fontSize: 10.0,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
