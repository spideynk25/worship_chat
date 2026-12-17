import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/common/utils/home_widget_service.dart';

/// Shared visual/formatting helpers for Home Widget Studio & Preview cards.
Color homeWidgetColorFromHex(
  String hex, {
  Color fallback = const Color(0xFFFF2D78),
}) {
  final clean = hex.trim().replaceAll('#', '');
  if (clean.length == 6) {
    final v = int.tryParse('FF$clean', radix: 16);
    if (v != null) return Color(v);
  }
  if (clean.length == 8) {
    final v = int.tryParse(clean, radix: 16);
    if (v != null) return Color(v);
  }
  return fallback;
}

String homeWidgetColorToHex(Color c) {
  return '#${c.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';
}

Color homeWidgetThemeBackground(String preset, double opacity) {
  final alpha = opacity.clamp(0.25, 1.0);
  switch (HomeWidgetThemePreset.normalize(preset)) {
    case HomeWidgetThemePreset.glass:
      return const Color(0xFF18162A).withValues(alpha: alpha.clamp(0.25, 0.72));
    case HomeWidgetThemePreset.gold:
      return const Color(0xFF20180E).withValues(alpha: alpha);
    case HomeWidgetThemePreset.rose:
      return const Color(0xFF251120).withValues(alpha: alpha);
    case HomeWidgetThemePreset.minimal:
      return const Color(0xFF0D0D14).withValues(alpha: alpha.clamp(0.18, 0.35));
    case HomeWidgetThemePreset.obsidian:
    default:
      return const Color(0xFF161426).withValues(alpha: alpha);
  }
}

String homeWidgetThemeLabel(String preset) {
  switch (HomeWidgetThemePreset.normalize(preset)) {
    case HomeWidgetThemePreset.glass:
      return 'Glass';
    case HomeWidgetThemePreset.gold:
      return 'Royal Gold';
    case HomeWidgetThemePreset.rose:
      return 'Rose Dusk';
    case HomeWidgetThemePreset.minimal:
      return 'Minimal';
    case HomeWidgetThemePreset.obsidian:
    default:
      return 'Obsidian';
  }
}

String formatWidgetIntervalLabel(int intervalSeconds) {
  if (intervalSeconds <= 0) return 'Manual Only';
  if (intervalSeconds < 60) return 'Every ${intervalSeconds}s';
  if (intervalSeconds % 86400 == 0) {
    final days = intervalSeconds ~/ 86400;
    return days == 1 ? 'Daily' : 'Every ${days}d';
  }
  if (intervalSeconds % 3600 == 0) {
    final hours = intervalSeconds ~/ 3600;
    return 'Every ${hours}h';
  }
  if (intervalSeconds % 60 == 0) {
    final mins = intervalSeconds ~/ 60;
    return 'Every ${mins}m';
  }
  final m = intervalSeconds ~/ 60;
  final s = intervalSeconds % 60;
  return 'Every ${m}m ${s}s';
}

String widgetTapActionLabel(String tapAction) {
  switch (HomeWidgetTapAction.normalize(tapAction)) {
    case HomeWidgetTapAction.nextItem:
      return 'Next Slide';
    case HomeWidgetTapAction.openBirthdays:
      return 'Open Birthdays';
    case HomeWidgetTapAction.openSettings:
      return 'Open Settings';
    case HomeWidgetTapAction.none:
      return 'Do Nothing';
    case HomeWidgetTapAction.openGallery:
    default:
      return 'Open Gallery';
  }
}

/// Live preview card reflecting a [HomeWidgetSlot]'s independent dimensions,
/// theme, accent color, corners, border, opacity, crop fit, overlays, and items.
class HomeWidgetPreviewCard extends StatelessWidget {
  final HomeWidgetSlot slot;
  final VoidCallback? onBodyTap;

  const HomeWidgetPreviewCard({
    super.key,
    required this.slot,
    this.onBodyTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = homeWidgetColorFromHex(slot.accentColorHex);
    final bg = homeWidgetThemeBackground(
      slot.themePreset,
      slot.backgroundOpacity,
    );

    // Proportionally fit chosen frameWidth x frameHeight inside a tidy preview stage.
    const double maxStageW = 248.0;
    const double maxStageH = 264.0;
    final rawW = slot.frameWidth.clamp(160.0, 560.0);
    final rawH = slot.frameHeight.clamp(160.0, 560.0);
    final scale = (maxStageW / rawW).clamp(0.0, 1.0) < (maxStageH / rawH).clamp(0.0, 1.0)
        ? (maxStageW / rawW)
        : (maxStageH / rawH);
    final previewW = (rawW * scale).clamp(145.0, maxStageW);
    final previewH = (rawH * scale).clamp(145.0, maxStageH);

    return Center(
      child: GestureDetector(
        onTap: onBodyTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: previewW,
          height: previewH,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(slot.cornerRadius),
            border: slot.borderWidth <= 0.05
                ? null
                : Border.all(
                    color: accent.withValues(alpha: 0.65),
                    width: slot.borderWidth,
                  ),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: 0.16),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: slot.isBirthdayWidget
              ? _buildBirthdayContent(accent)
              : _buildMediaContent(accent),
        ),
      ),
    );
  }

  Widget _buildBirthdayContent(Color accent) {
    final active = slot.birthdays.isEmpty
        ? null
        : slot.birthdays[slot.currentIndex.clamp(0, slot.birthdays.length - 1)];
    if (active == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cake_rounded, color: accent, size: 34),
              const SizedBox(height: 8),
              const Text(
                'No Birthdays Synced',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Use Content tab to filter or refresh ${slot.name}.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey[400], fontSize: 11),
              ),
            ],
          ),
        ),
      );
    }

    final hasAvatar =
        active.localAvatarPath.isNotEmpty &&
        File(active.localAvatarPath).existsSync();
    final days = active.computeDaysUntil();
    final badgeText = days == 0
        ? 'TODAY 🎂'
        : (days == 1 ? 'TOMORROW' : (days > 1 ? 'IN $days DAYS' : 'BIRTHDAYS'));

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (days == 0 ? const Color(0xFFFF2D78) : accent)
                      .withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    color: days == 0 ? const Color(0xFFFF6B9D) : accent,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Spacer(),
              if (slot.showControls && slot.birthdays.length > 1) ...[
                _CircleControlButton(
                  icon: Icons.chevron_left_rounded,
                  tooltip: 'Previous birthday',
                  accent: accent,
                  onTap: () => HomeWidgetService.instance
                      .previousPhoto(slotId: slot.slotId),
                ),
                const SizedBox(width: 5),
                _CircleControlButton(
                  icon: Icons.chevron_right_rounded,
                  tooltip: 'Next birthday',
                  accent: accent,
                  onTap: () =>
                      HomeWidgetService.instance.nextPhoto(slotId: slot.slotId),
                ),
              ],
            ],
          ),
          const Spacer(),
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: accent, width: 2),
            ),
            clipBehavior: Clip.antiAlias,
            child: hasAvatar
                ? Image.file(
                    File(active.localAvatarPath),
                    fit: BoxFit.cover,
                  )
                : Container(
                    color: const Color(0xFF282040),
                    child: Icon(Icons.cake_rounded, color: accent, size: 26),
                  ),
          ),
          const SizedBox(height: 8),
          Text(
            active.celebrantName,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            days == 0
                ? '${active.dateLabel()} • Celebrating Today 🎉'
                : active.dateLabel(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: accent,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (slot.showCounter && slot.birthdays.length > 1) ...[
            const SizedBox(height: 2),
            Text(
              '${slot.currentIndex + 1} / ${slot.birthdays.length}',
              style: TextStyle(color: Colors.grey[400], fontSize: 10),
            ),
          ],
          if (slot.showUpcomingList && slot.birthdays.length > 1) ...[
            const SizedBox(height: 8),
            Divider(height: 1, color: Colors.white.withValues(alpha: 0.1)),
            const SizedBox(height: 6),
            for (int off = 1; off <= 2; off++)
              if (slot.birthdays.length > off)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      () {
                        final u = slot.birthdays[(slot.currentIndex + off) %
                            slot.birthdays.length];
                        return '• ${u.celebrantName} — ${u.dateLabel()} (${u.countdownLabel()})';
                      }(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.grey[300], fontSize: 10.5),
                    ),
                  ),
                ),
          ],
          const Spacer(),
        ],
      ),
    );
  }

  Widget _buildMediaContent(Color accent) {
    final activePhoto = slot.photos.isEmpty
        ? null
        : slot.photos[slot.currentIndex.clamp(0, slot.photos.length - 1)];
    final hasFile =
        activePhoto != null && File(activePhoto.localPath).existsSync();
    final fit =
        slot.fitMode == HomeWidgetFitMode.contain ? BoxFit.contain : BoxFit.cover;
    final hasMultiple = slot.photos.length > 1;
    final showControls = slot.showControls && hasMultiple;
    final showFooter =
        activePhoto != null && (slot.showTitle || slot.showCounter || showControls);

    return Stack(
      fit: StackFit.expand,
      children: [
        if (hasFile)
          Image.file(
            File(activePhoto.localPath),
            fit: fit,
            errorBuilder: (_, _, _) => Container(
              color: const Color(0xFF161426),
              alignment: Alignment.center,
              child: Icon(
                activePhoto.isVideo
                    ? Icons.videocam_rounded
                    : Icons.broken_image_outlined,
                color: Colors.white38,
                size: 32,
              ),
            ),
          )
        else
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.widgets_rounded,
                    color: accent.withValues(alpha: 0.85),
                    size: 34,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'No Photos Pinned',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Add photos, videos, or a collection in the Content tab for ${slot.name}',
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.grey[400], fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        if (activePhoto != null && activePhoto.isVideo && slot.showVideoBadge)
          Positioned(
            top: 8,
            left: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xCC0F0E17),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: accent.withValues(alpha: 0.65),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.play_arrow_rounded, color: accent, size: 13),
                  const SizedBox(width: 2),
                  Text(
                    'VIDEO',
                    style: TextStyle(
                      color: accent,
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (showFooter)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 22, 10, 10),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Color(0xBB0F0E17),
                    Color(0xEE0F0E17),
                  ],
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (slot.showTitle)
                          Text(
                            activePhoto.title.isNotEmpty
                                ? activePhoto.title
                                : slot.sourceLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        if (slot.showCounter && hasMultiple)
                          Text(
                            '${slot.currentIndex + 1} / ${slot.photos.length}',
                            style: TextStyle(
                              color: accent,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (showControls)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _CircleControlButton(
                          icon: Icons.chevron_left_rounded,
                          tooltip: 'Previous photo',
                          accent: accent,
                          onTap: () => HomeWidgetService.instance
                              .previousPhoto(slotId: slot.slotId),
                        ),
                        const SizedBox(width: 5),
                        _CircleControlButton(
                          icon: Icons.shuffle_rounded,
                          tooltip: 'Shuffle photo',
                          accent: accent,
                          onTap: () => HomeWidgetService.instance
                              .shuffleNextPhoto(slotId: slot.slotId),
                        ),
                        const SizedBox(width: 5),
                        _CircleControlButton(
                          icon: Icons.chevron_right_rounded,
                          tooltip: 'Next photo',
                          accent: accent,
                          onTap: () => HomeWidgetService.instance
                              .nextPhoto(slotId: slot.slotId),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _CircleControlButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color accent;
  final VoidCallback onTap;

  const _CircleControlButton({
    required this.icon,
    required this.tooltip,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: const Color(0x90161426),
            shape: BoxShape.circle,
            border: Border.all(color: accent.withValues(alpha: 0.7)),
          ),
          child: Icon(icon, color: Colors.white, size: 15),
        ),
      ),
    );
  }
}
