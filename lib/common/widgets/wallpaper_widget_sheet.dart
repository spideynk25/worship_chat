import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/home_widget_service.dart';
import 'package:worship_chat/common/utils/phone_wallpaper_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/features/settings/screens/home_widget_settings_screen.dart';

/// Shared bottom sheet for applying any photo as Wallpaper or pinning it to the
/// Android Home Screen Widget / Desktop Floating Photo Frame.
class WallpaperAndWidgetSheet extends StatefulWidget {
  final String photoId;
  final String? imageUrl;
  final String? localPath;
  final String title;
  final String subtitle;
  final String groupId;
  final String groupName;

  const WallpaperAndWidgetSheet({
    super.key,
    required this.photoId,
    this.imageUrl,
    this.localPath,
    this.title = '',
    this.subtitle = '',
    this.groupId = '',
    this.groupName = '',
  });

  static Future<void> show(
    BuildContext context, {
    required String photoId,
    String? imageUrl,
    String? localPath,
    String title = '',
    String subtitle = '',
    String groupId = '',
    String groupName = '',
  }) {
    return showAiModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      accentColor: const Color(0xFFFFD700),
      badgeIcon: Icons.wallpaper_rounded,
      cueHint: 'customizing wallpaper and home widget',
      builder: (_) => WallpaperAndWidgetSheet(
        photoId: photoId,
        imageUrl: imageUrl,
        localPath: localPath,
        title: title,
        subtitle: subtitle,
        groupId: groupId,
        groupName: groupName,
      ),
    );
  }

  @override
  State<WallpaperAndWidgetSheet> createState() =>
      _WallpaperAndWidgetSheetState();
}

class _WallpaperAndWidgetSheetState extends State<WallpaperAndWidgetSheet> {
  bool _cropBeforeSetting = false;
  bool _isBusy = false;
  String? _busyMessage;

  Future<void> _applyWallpaper(WallpaperTarget target) async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _busyMessage = 'Applying to ${target.label}...';
    });

    final result = await PhoneWallpaperService.instance.applyWallpaper(
      context: context,
      imageUrl: widget.imageUrl,
      localPath: widget.localPath,
      target: target,
      cropFirst: _cropBeforeSetting,
    );

    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _busyMessage = null;
    });

    if (result.cancelled) return;
    if (result.success) {
      Navigator.pop(context);
      AppSnackBar.success(context, result.message, title: 'Wallpaper Updated');
    } else {
      AppSnackBar.error(context, result.message);
    }
  }

  Future<void> _applyDesktopWallpaper(DesktopWallpaperStyle style) async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _busyMessage = 'Setting desktop wallpaper (${style.label})...';
    });

    final result = await PhoneWallpaperService.instance.applyDesktopWallpaper(
      imageUrl: widget.imageUrl,
      localPath: widget.localPath,
      style: style,
    );

    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _busyMessage = null;
    });

    if (result.success) {
      Navigator.pop(context);
      AppSnackBar.success(
        context,
        result.message,
        title: 'Desktop Wallpaper Updated',
      );
    } else {
      AppSnackBar.error(context, result.message);
    }
  }

  Future<void> _revealLocalFile(String path) async {
    final ok = await PhoneWallpaperService.instance.revealInFileManager(path);
    if (!mounted) return;
    if (!ok) {
      AppSnackBar.error(context, 'Could not reveal file in file manager.');
    }
  }

  Future<void> _pinToHomeWidget() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _busyMessage = 'Preparing photo for Home Widget...';
    });

    final ok = await HomeWidgetService.instance.pinSinglePhoto(
      HomeWidgetPhotoInput(
        id: widget.photoId,
        imageUrl: widget.imageUrl,
        localPath: widget.localPath,
        title: widget.title,
        subtitle: widget.subtitle,
        groupId: widget.groupId,
        groupName: widget.groupName,
      ),
    );

    if (!mounted) return;

    if (!ok) {
      setState(() {
        _isBusy = false;
        _busyMessage = null;
      });
      AppSnackBar.error(context, 'Could not cache photo for Home Widget.');
      return;
    }

    final nativeStatus = await HomeWidgetService.instance.getNativeStatus();
    if (!mounted) return;

    setState(() {
      _isBusy = false;
      _busyMessage = null;
    });

    Navigator.pop(context);
    if (HomeWidgetService.instance.isDesktopPlatform) {
      if (!nativeStatus.desktopVisible) {
        await HomeWidgetService.instance.requestPinWidget();
      }
      if (mounted) {
        final isMac = AppCapabilities.current.platform == TargetPlatform.macOS;
        AppSnackBar.success(
          context,
          isMac
              ? 'Photo pinned to your Floating Desktop Widget & macOS Menu Bar!'
              : 'Photo pinned to your Floating Desktop Widget & Windows Tray!',
          title: 'Desktop Widget Updated',
        );
      }
      return;
    }

    if (nativeStatus.installedCount == 0 && nativeStatus.canPin) {
      final pinned = await HomeWidgetService.instance.requestPinWidget();
      if (mounted) {
        AppSnackBar.success(
          context,
          pinned
              ? 'Photo pinned! Confirm adding the widget to your home screen.'
              : 'Photo set on Home Widget. Long-press your home screen to add the widget.',
          title: 'Home Widget Ready',
        );
      }
    } else {
      AppSnackBar.success(
        context,
        nativeStatus.installedCount > 0
            ? 'Home Screen Widget updated!'
            : 'Saved to Home Widget. Long-press Home Screen → Widgets → Worship Chat to place it.',
        title: 'Home Widget Ready',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = AppCapabilities.current.isDesktop;
    final isMacOS = AppCapabilities.current.platform == TargetPlatform.macOS;
    final cleanLocal = widget.localPath?.trim().replaceFirst('file://', '');
    final hasLocalFile =
        cleanLocal != null && cleanLocal.isNotEmpty && File(cleanLocal).existsSync();
    final cleanUrl = widget.imageUrl?.trim() ?? '';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: hasLocalFile
                        ? Image.file(File(cleanLocal), fit: BoxFit.cover)
                        : (cleanUrl.isNotEmpty
                              ? CachedNetworkImage(
                                  imageUrl: cleanUrl,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, _, _) =>
                                      Container(color: const Color(0xFF242038)),
                                )
                              : Container(color: const Color(0xFF242038))),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isDesktop
                            ? 'Wallpaper & Desktop Widget'
                            : 'Wallpaper & Home Widget',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.title.isNotEmpty
                            ? widget.title
                            : (isDesktop
                                  ? 'Personalize your desktop screen'
                                  : 'Personalize your phone screen'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.grey[400],
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_isBusy) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F0E17),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: tabColor.withValues(alpha: 0.35),
                    width: 0.9,
                  ),
                ),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: tabColor,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _busyMessage ?? 'Processing...',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (isDesktop) ...[
              const SizedBox(height: 16),
              _buildGroupLabel('SET AS DESKTOP WALLPAPER'),
              const SizedBox(height: 8),
              _buildCard([
                _buildActionRow(
                  icon: Icons.wallpaper_rounded,
                  color: tabColor,
                  title: 'Fill Screen (Recommended)',
                  subtitle: 'Covers your desktop without black bars',
                  onTap: () =>
                      _applyDesktopWallpaper(DesktopWallpaperStyle.fill),
                ),
                _divider(),
                _buildActionRow(
                  icon: Icons.fit_screen_rounded,
                  color: const Color(0xFF38BDF8),
                  title: 'Fit to Screen',
                  subtitle: 'Shows the entire photo inside your display',
                  onTap: () =>
                      _applyDesktopWallpaper(DesktopWallpaperStyle.fit),
                ),
                _divider(),
                _buildActionRow(
                  icon: Icons.aspect_ratio_rounded,
                  color: const Color(0xFFA78BFA),
                  title: 'Stretch to Fill',
                  subtitle: 'Scales axes independently to fill display',
                  onTap: () =>
                      _applyDesktopWallpaper(DesktopWallpaperStyle.stretch),
                ),
                _divider(),
                _buildActionRow(
                  icon: Icons.center_focus_strong_rounded,
                  color: const Color(0xFFFFD700),
                  title: 'Center (Actual Size)',
                  subtitle: 'Keeps native pixel dimensions centered',
                  onTap: () =>
                      _applyDesktopWallpaper(DesktopWallpaperStyle.center),
                ),
              ]),
              const SizedBox(height: 16),
              _buildGroupLabel('DESKTOP PHOTO WIDGET'),
              const SizedBox(height: 8),
              _buildCard([
                _buildActionRow(
                  icon: Icons.widgets_rounded,
                  color: const Color(0xFFFF2D78),
                  title: 'Pin Photo to Desktop Widget',
                  subtitle: isMacOS
                      ? 'Shows on your floating frame, menu bar & synced devices'
                      : 'Shows on your floating frame, system tray & synced devices',
                  onTap: _pinToHomeWidget,
                ),
                _divider(),
                _buildActionRow(
                  icon: Icons.tune_rounded,
                  color: const Color(0xFF00E676),
                  title: 'Desktop Widget Settings & Sync',
                  subtitle:
                      'Manage floating frame, rotation interval & cloud sync',
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const HomeWidgetSettingsScreen(),
                      ),
                    );
                  },
                ),
              ]),
              if (hasLocalFile) ...[
                const SizedBox(height: 16),
                _buildGroupLabel('DESKTOP FILE'),
                const SizedBox(height: 8),
                _buildCard([
                  _buildActionRow(
                    icon: Icons.folder_open_rounded,
                    color: const Color(0xFF00E676),
                    title: isMacOS ? 'Reveal in Finder' : 'Show in Explorer',
                    subtitle: cleanLocal,
                    onTap: () => _revealLocalFile(cleanLocal),
                  ),
                ]),
              ],
            ] else ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.crop_rounded,
                      color: Color(0xFFFFD700),
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Crop to Screen Before Applying',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'Adjust framing to match your display ratio',
                            style: TextStyle(
                              color: Colors.grey[500],
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _cropBeforeSetting,
                      activeTrackColor: tabColor.withValues(alpha: 0.55),
                      activeThumbColor: tabColor,
                      onChanged: (v) => setState(() => _cropBeforeSetting = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _buildGroupLabel('SET AS PHONE WALLPAPER'),
              const SizedBox(height: 8),
              _buildCard([
                _buildActionRow(
                  icon: Icons.home_rounded,
                  color: const Color(0xFF38BDF8),
                  title: 'Home Screen Wallpaper',
                  onTap: () => _applyWallpaper(WallpaperTarget.home),
                ),
                _divider(),
                _buildActionRow(
                  icon: Icons.lock_rounded,
                  color: const Color(0xFFA78BFA),
                  title: 'Lock Screen Wallpaper',
                  onTap: () => _applyWallpaper(WallpaperTarget.lock),
                ),
                _divider(),
                _buildActionRow(
                  icon: Icons.wallpaper_rounded,
                  color: tabColor,
                  title: 'Both Home & Lock Screens',
                  onTap: () => _applyWallpaper(WallpaperTarget.both),
                ),
              ]),
              const SizedBox(height: 16),
              _buildGroupLabel('HOME SCREEN PHOTO WIDGET'),
              const SizedBox(height: 8),
              _buildCard([
                _buildActionRow(
                  icon: Icons.widgets_rounded,
                  color: const Color(0xFFFFD700),
                  title: 'Pin Photo to Home Widget',
                  subtitle: 'Show this photo on your Android home screen',
                  onTap: _pinToHomeWidget,
                ),
                _divider(),
                _buildActionRow(
                  icon: Icons.tune_rounded,
                  color: const Color(0xFF00E676),
                  title: 'Widget Settings & Collection Sync',
                  subtitle: 'Rotation timer, captions & playlist manager',
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const HomeWidgetSettingsScreen(),
                      ),
                    );
                  },
                ),
              ]),
            ],
          ],
        ),
    );
  }

  Widget _buildGroupLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text,
        style: TextStyle(
          color: Colors.grey[400],
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
        ),
      ),
    );
  }

  Widget _buildCard(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0F0E17),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
          width: 0.8,
        ),
      ),
      child: Column(children: children),
    );
  }

  Widget _divider() => Divider(
        height: 1,
        indent: 54,
        endIndent: 12,
        color: Colors.white.withValues(alpha: 0.06),
      );

  Widget _buildActionRow({
    required IconData icon,
    required Color color,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: color.withValues(alpha: 0.35),
                  width: 0.8,
                ),
              ),
              child: Icon(icon, size: 18, color: color),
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
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null && subtitle.isNotEmpty) ...[
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      style: TextStyle(color: Colors.grey[400], fontSize: 11),
                    ),
                  ],
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward_ios_rounded,
              color: Colors.white30,
              size: 13,
            ),
          ],
        ),
      ),
    );
  }
}
