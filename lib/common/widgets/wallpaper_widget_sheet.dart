import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/home_widget_service.dart';
import 'package:worship_chat/common/utils/phone_wallpaper_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/utils/wallpaper_export_service.dart';
import 'package:worship_chat/features/settings/screens/home_widget_settings_screen.dart';

/// Shared bottom sheet for applying any photo as Wallpaper or pinning photos
/// and videos to the Android Home Screen Widget / Desktop Floating Widget.
class WallpaperAndWidgetSheet extends StatefulWidget {
  final String photoId;
  final String? imageUrl;
  final String? localPath;
  final String? thumbnailUrl;
  final bool isVideo;
  final String title;
  final String subtitle;
  final String groupId;
  final String groupName;

  const WallpaperAndWidgetSheet({
    super.key,
    required this.photoId,
    this.imageUrl,
    this.localPath,
    this.thumbnailUrl,
    this.isVideo = false,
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
    String? thumbnailUrl,
    bool isVideo = false,
    String title = '',
    String subtitle = '',
    String groupId = '',
    String groupName = '',
  }) {
    return showAiModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      accentColor: const Color(0xFFFFD700),
      badgeIcon: isVideo ? Icons.videocam_rounded : Icons.wallpaper_rounded,
      cueHint: isVideo
          ? 'pinning video to home widget'
          : 'customizing wallpaper and home widget',
      builder: (_) => WallpaperAndWidgetSheet(
        photoId: photoId,
        imageUrl: imageUrl,
        localPath: localPath,
        thumbnailUrl: thumbnailUrl,
        isVideo: isVideo,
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
  WallpaperExportFit _exportFit = WallpaperExportFit.blurFill;
  bool _isBusy = false;
  String? _busyMessage;
  String? _targetSlotId;

  bool get _effectiveIsVideo =>
      widget.isVideo ||
      looksLikeVideoPathOrUrl(widget.imageUrl) ||
      looksLikeVideoPathOrUrl(widget.localPath);

  List<HomeWidgetSlot> _mediaSlots(HomeWidgetConfig cfg) {
    return cfg.effectiveSlots
        .where((s) => _effectiveIsVideo ? s.isVideoWidget : s.isPhotoWidget)
        .toList();
  }

  @override
  void initState() {
    super.initState();
    final cfg = HomeWidgetService.instance.currentConfig;
    final mediaSlots = _mediaSlots(cfg);
    _targetSlotId = mediaSlots.any((s) => s.slotId == cfg.selectedSlotId)
        ? cfg.selectedSlotId
        : (mediaSlots.isNotEmpty ? mediaSlots.first.slotId : null);
    unawaited(
      HomeWidgetService.instance.loadConfig().then((loaded) {
        if (!mounted) return;
        final loadedMedia = _mediaSlots(loaded);
        if (loadedMedia.isEmpty) {
          if (_targetSlotId != null) setState(() => _targetSlotId = null);
          return;
        }
        if (_targetSlotId == null ||
            !loadedMedia.any((s) => s.slotId == _targetSlotId)) {
          final fallbackId =
              loadedMedia.any((s) => s.slotId == loaded.selectedSlotId)
                  ? loaded.selectedSlotId
                  : loadedMedia.first.slotId;
          setState(() => _targetSlotId = fallbackId);
        }
      }),
    );
  }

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

  Future<void> _downloadWallpaper(
    WallpaperExportResolution resolution,
  ) async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _busyMessage =
          'Converting to ${resolution.label} (${_exportFit.label})...';
    });

    final result = await WallpaperExportService.instance.exportAndDownload(
      imageUrl: widget.imageUrl,
      localPath: widget.localPath,
      baseName: widget.title.isNotEmpty ? widget.title : widget.groupName,
      resolution: resolution,
      fit: _exportFit,
    );

    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _busyMessage = null;
    });

    if (result.cancelled) return;
    if (result.success) {
      Navigator.pop(context);
      AppSnackBar.success(
        context,
        result.message,
        title: '${resolution.badge} Wallpaper Downloaded',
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

  Future<void> _pinToHomeWidget({bool createNewSlot = false}) async {
    if (_isBusy) return;
    final isVideo = _effectiveIsVideo;
    final currentCfg = HomeWidgetService.instance.currentConfig;
    final mediaSlots = _mediaSlots(currentCfg);
    final shouldCreateNew = createNewSlot || mediaSlots.isEmpty;

    setState(() {
      _isBusy = true;
      _busyMessage = shouldCreateNew
          ? 'Creating new Home Widget...'
          : (isVideo
              ? 'Preparing video for Home Widget...'
              : 'Preparing photo for Home Widget...');
    });

    final chosenSlotId = shouldCreateNew
        ? null
        : (mediaSlots.any((s) => s.slotId == _targetSlotId)
            ? _targetSlotId
            : mediaSlots.first.slotId);

    final ok = await HomeWidgetService.instance.pinSinglePhoto(
      HomeWidgetPhotoInput(
        id: widget.photoId,
        imageUrl: widget.imageUrl,
        localPath: widget.localPath,
        thumbnailUrl: widget.thumbnailUrl,
        mediaType: isVideo ? 'video' : 'image',
        title: widget.title,
        subtitle: widget.subtitle,
        groupId: widget.groupId,
        groupName: widget.groupName,
      ),
      slotId: chosenSlotId,
      createNewSlot: shouldCreateNew,
      exclusive: shouldCreateNew || isVideo,
    );

    if (!mounted) return;

    if (!ok) {
      setState(() {
        _isBusy = false;
        _busyMessage = null;
      });
      AppSnackBar.error(
        context,
        isVideo
            ? 'Could not cache video for Home Widget.'
            : 'Could not cache photo for Home Widget.',
      );
      return;
    }

    final targetSlot = HomeWidgetService.instance.currentConfig.activeSlot;
    final nativeStatus = await HomeWidgetService.instance.getNativeStatus();
    if (!mounted) return;

    setState(() {
      _isBusy = false;
      _busyMessage = null;
    });

    Navigator.pop(context);
    if (HomeWidgetService.instance.isDesktopPlatform) {
      final isVis = nativeStatus.slotDesktopVisible[targetSlot.slotId] ??
          targetSlot.desktopWidgetVisible;
      if (!isVis) {
        await HomeWidgetService.instance.requestPinWidget(
          slotId: targetSlot.slotId,
        );
      }
      if (mounted) {
        final isMac = AppCapabilities.current.platform == TargetPlatform.macOS;
        AppSnackBar.success(
          context,
          isMac
              ? 'Pinned to "${targetSlot.name}" Floating Desktop Frame & macOS Menu Bar!'
              : 'Pinned to "${targetSlot.name}" Floating Desktop Frame & Windows Tray!',
          title: 'Desktop Widget Updated',
        );
      }
      return;
    }

    final isPlaced = nativeStatus.isSlotPlacedOnAndroid(targetSlot.slotId);
    if (!isPlaced && nativeStatus.canPin) {
      final pinned = await HomeWidgetService.instance.requestPinWidget(
        slotId: targetSlot.slotId,
      );
      if (mounted) {
        AppSnackBar.success(
          context,
          pinned
              ? '${isVideo ? 'Video' : 'Photo'} pinned to "${targetSlot.name}"! Confirm adding the widget to your home screen.'
              : 'Saved to "${targetSlot.name}". Long-press Home Screen → Widgets → Worship Chat to place it.',
          title: 'Home Widget Ready',
        );
      }
    } else {
      AppSnackBar.success(
        context,
        isPlaced
            ? '"${targetSlot.name}" updated!'
            : 'Saved to "${targetSlot.name}". Long-press Home Screen → Widgets → Worship Chat to place it.',
        title: 'Home Widget Ready',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = AppCapabilities.current.isDesktop;
    final isMacOS = AppCapabilities.current.platform == TargetPlatform.macOS;
    final isVideo = _effectiveIsVideo;
    final cleanLocal = widget.localPath?.trim().replaceFirst('file://', '');
    final hasLocalFile =
        cleanLocal != null && cleanLocal.isNotEmpty && File(cleanLocal).existsSync();
    final hasLocalImageFile =
        hasLocalFile && !looksLikeVideoPathOrUrl(cleanLocal);
    final cleanUrl = widget.imageUrl?.trim() ?? '';
    final previewThumbUrl = isVideo
        ? (widget.thumbnailUrl?.trim().isNotEmpty == true
            ? widget.thumbnailUrl!.trim()
            : (getCloudinaryVideoThumbnailUrl(cleanUrl) ?? ''))
        : cleanUrl;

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
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (hasLocalImageFile)
                          Image.file(File(cleanLocal), fit: BoxFit.cover)
                        else if (previewThumbUrl.isNotEmpty)
                          CachedNetworkImage(
                            imageUrl: previewThumbUrl,
                            fit: BoxFit.cover,
                            errorWidget: (_, _, _) => Container(
                              color: const Color(0xFF242038),
                              child: Icon(
                                isVideo
                                    ? Icons.videocam_rounded
                                    : Icons.image_outlined,
                                color: Colors.white54,
                                size: 22,
                              ),
                            ),
                          )
                        else
                          Container(
                            color: const Color(0xFF242038),
                            child: Icon(
                              isVideo
                                  ? Icons.videocam_rounded
                                  : Icons.image_outlined,
                              color: Colors.white54,
                              size: 22,
                            ),
                          ),
                        if (isVideo)
                          Container(
                            color: Colors.black.withValues(alpha: 0.35),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.play_circle_filled_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isVideo
                            ? (isDesktop
                                ? 'Desktop Video Widget'
                                : 'Home Screen Video Widget')
                            : (isDesktop
                                ? 'Wallpaper & Desktop Widget'
                                : 'Wallpaper & Home Widget'),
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
              if (!isVideo) ...[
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
                _buildDownloadWallpaperSection(),
              ],
              const SizedBox(height: 16),
              _buildGroupLabel(
                isVideo ? 'DESKTOP VIDEO WIDGET' : 'DESKTOP PHOTO WIDGET',
              ),
              const SizedBox(height: 8),
              ValueListenableBuilder<HomeWidgetConfig>(
                valueListenable: HomeWidgetService.instance.configNotifier,
                builder: (_, cfg, _) {
                  final mediaSlots = _mediaSlots(cfg);
                  final targetSlot = mediaSlots.isNotEmpty
                      ? (mediaSlots
                              .where((s) => s.slotId == _targetSlotId)
                              .firstOrNull ??
                          mediaSlots.first)
                      : cfg.activeSlot;
                  return _buildCard([
                    if (mediaSlots.length > 1) ...[
                      _buildSlotTargetBar(mediaSlots, targetSlot),
                      _divider(),
                    ],
                    _buildActionRow(
                      icon: isVideo
                          ? Icons.video_library_rounded
                          : Icons.widgets_rounded,
                      color: const Color(0xFFFF2D78),
                      title: isVideo
                          ? 'Pin Video to Desktop Widget'
                          : 'Pin Photo to Desktop Widget',
                      subtitle: mediaSlots.length > 1
                          ? 'Add to "${targetSlot.name}" on your desktop'
                          : (isMacOS
                                ? (isVideo
                                      ? 'Plays muted in floating frame & shows in menu bar'
                                      : 'Shows on your floating frame, menu bar & synced devices')
                                : 'Shows on your floating frame, system tray & synced devices'),
                      onTap: _pinToHomeWidget,
                    ),
                    if (mediaSlots.isNotEmpty) ...[
                      _divider(),
                      _buildActionRow(
                        icon: Icons.add_to_photos_rounded,
                        color: const Color(0xFF38BDF8),
                        title: 'Pin as New Separate Widget',
                        subtitle: isVideo
                            ? 'Create an independent floating frame just for this video'
                            : 'Create a 2nd independent floating frame just for this photo',
                        onTap: () => _pinToHomeWidget(createNewSlot: true),
                      ),
                    ],
                    _divider(),
                    _buildActionRow(
                      icon: Icons.tune_rounded,
                      color: const Color(0xFF00E676),
                      title: 'Desktop Widget Settings & Sync',
                      subtitle:
                          'Manage floating frames, rotation interval & cloud sync',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => HomeWidgetSettingsScreen(
                              initialSlotId: targetSlot.slotId,
                            ),
                          ),
                        );
                      },
                    ),
                  ]);
                },
              ),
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
              if (!isVideo) ...[
                const SizedBox(height: 14),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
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
                        onChanged: (v) =>
                            setState(() => _cropBeforeSetting = v),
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
                _buildDownloadWallpaperSection(),
              ],
              const SizedBox(height: 16),
              _buildGroupLabel(
                isVideo ? 'HOME SCREEN VIDEO WIDGET' : 'HOME SCREEN PHOTO WIDGET',
              ),
              const SizedBox(height: 8),
              ValueListenableBuilder<HomeWidgetConfig>(
                valueListenable: HomeWidgetService.instance.configNotifier,
                builder: (_, cfg, _) {
                  final mediaSlots = _mediaSlots(cfg);
                  final targetSlot = mediaSlots.isNotEmpty
                      ? (mediaSlots
                              .where((s) => s.slotId == _targetSlotId)
                              .firstOrNull ??
                          mediaSlots.first)
                      : cfg.activeSlot;
                  return _buildCard([
                    if (mediaSlots.length > 1) ...[
                      _buildSlotTargetBar(mediaSlots, targetSlot),
                      _divider(),
                    ],
                    _buildActionRow(
                      icon: isVideo
                          ? Icons.video_library_rounded
                          : Icons.widgets_rounded,
                      color: const Color(0xFFFFD700),
                      title: isVideo
                          ? 'Pin Video to Home Widget'
                          : 'Pin Photo to Home Widget',
                      subtitle: mediaSlots.length > 1
                          ? 'Show on "${targetSlot.name}" (${targetSlot.sourceLabel})'
                          : (isVideo
                                ? 'Pin single video to Video Widget and tap to watch in-app'
                                : 'Show this photo on your Android home screen'),
                      onTap: _pinToHomeWidget,
                    ),
                    if (mediaSlots.isNotEmpty) ...[
                      _divider(),
                      _buildActionRow(
                        icon: Icons.add_to_photos_rounded,
                        color: const Color(0xFF38BDF8),
                        title: 'Pin as New Separate Widget',
                        subtitle: isVideo
                            ? 'Show this video on another Video Widget'
                            : 'Show a different photo on another Photo Widget',
                        onTap: () => _pinToHomeWidget(createNewSlot: true),
                      ),
                    ],
                    _divider(),
                    _buildActionRow(
                      icon: Icons.tune_rounded,
                      color: const Color(0xFF00E676),
                      title: 'Widget Settings & Collection Sync',
                      subtitle:
                          'Manage multiple widgets, rotation timer & playlists',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => HomeWidgetSettingsScreen(
                              initialSlotId: targetSlot.slotId,
                            ),
                          ),
                        );
                      },
                    ),
                  ]);
                },
              ),
            ],
          ],
        ),
    );
  }

  Widget _buildDownloadWallpaperSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildGroupLabel('DOWNLOAD AS WALLPAPER'),
        const SizedBox(height: 8),
        _buildCard([
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Framing Style',
                  style: TextStyle(
                    color: Colors.grey[400],
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final fit in WallpaperExportFit.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(fit.label),
                            selected: _exportFit == fit,
                            showCheckmark: false,
                            selectedColor:
                                const Color(0xFF38BDF8).withValues(alpha: 0.22),
                            backgroundColor: const Color(0xFF161426),
                            side: BorderSide(
                              color: _exportFit == fit
                                  ? const Color(0xFF38BDF8)
                                  : Colors.white.withValues(alpha: 0.12),
                            ),
                            labelStyle: TextStyle(
                              color: _exportFit == fit
                                  ? Colors.white
                                  : Colors.grey[400],
                              fontSize: 11.5,
                              fontWeight: _exportFit == fit
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                            ),
                            onSelected: (_) =>
                                setState(() => _exportFit = fit),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _exportFit.description,
                  style: TextStyle(color: Colors.grey[500], fontSize: 10.5),
                ),
              ],
            ),
          ),
          _divider(),
          _buildActionRow(
            icon: Icons.download_rounded,
            color: const Color(0xFF38BDF8),
            title:
                'Download ${WallpaperExportResolution.hd1900.label}',
            subtitle: WallpaperExportResolution.hd1900.subtitle,
            trailingBadge: WallpaperExportResolution.hd1900.badge,
            onTap: () => _downloadWallpaper(WallpaperExportResolution.hd1900),
          ),
          _divider(),
          _buildActionRow(
            icon: Icons.download_for_offline_rounded,
            color: const Color(0xFFFFD700),
            title:
                'Download ${WallpaperExportResolution.uhd4k.label}',
            subtitle: WallpaperExportResolution.uhd4k.subtitle,
            trailingBadge: WallpaperExportResolution.uhd4k.badge,
            onTap: () => _downloadWallpaper(WallpaperExportResolution.uhd4k),
          ),
        ]),
      ],
    );
  }

  Widget _buildSlotTargetBar(
    List<HomeWidgetSlot> mediaSlots,
    HomeWidgetSlot selectedSlot,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Target Widget',
            style: TextStyle(
              color: Colors.grey[400],
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final slot in mediaSlots)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(slot.name),
                      selected: slot.slotId == selectedSlot.slotId,
                      showCheckmark: false,
                      selectedColor: tabColor.withValues(alpha: 0.25),
                      backgroundColor: const Color(0xFF161426),
                      side: BorderSide(
                        color: slot.slotId == selectedSlot.slotId
                            ? tabColor
                            : Colors.white.withValues(alpha: 0.12),
                      ),
                      labelStyle: TextStyle(
                        color: slot.slotId == selectedSlot.slotId
                            ? Colors.white
                            : Colors.grey[400],
                        fontSize: 11.5,
                        fontWeight: slot.slotId == selectedSlot.slotId
                            ? FontWeight.bold
                            : FontWeight.w500,
                      ),
                      onSelected: (_) =>
                          setState(() => _targetSlotId = slot.slotId),
                    ),
                  ),
              ],
            ),
          ),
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
    String? trailingBadge,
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
            if (trailingBadge != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                margin: const EdgeInsets.only(right: 6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: color.withValues(alpha: 0.45),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  trailingBadge,
                  style: TextStyle(
                    color: color,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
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
