import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/desktop_layout.dart';
import 'package:worship_chat/common/widgets/user_avatar.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';
import 'package:worship_chat/features/auth/controller/auth_controller.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/features/group/controller/group_gallery_controller.dart';
import 'package:worship_chat/features/group/screens/group_gallery_screen.dart';
import 'package:worship_chat/features/group/screens/recent_gallery_photos_screen.dart';
import 'package:worship_chat/features/settings/providers/queendom_customization_provider.dart';
import 'package:worship_chat/features/status/screens/confirm_status_screen.dart';
import 'package:worship_chat/models/group.dart';

/// Modal bottom sheet presented on Desktop Dashboard when the user drops or
/// pastes photos/videos so they can post a Status or upload directly to any
/// Group Gallery.
class DesktopMediaTargetSheet extends ConsumerStatefulWidget {
  final List<File> imageFiles;
  final List<File> videoFiles;
  final int unsupportedCount;
  final List<GroupModel>? overrideGroups;
  final Future<void> Function(
    GroupModel group,
    List<File> images,
    List<File> videos,
  )? onUploadToGroupOverride;
  final Future<void> Function()? onPostStatusOverride;

  const DesktopMediaTargetSheet({
    super.key,
    required this.imageFiles,
    required this.videoFiles,
    this.unsupportedCount = 0,
    this.overrideGroups,
    this.onUploadToGroupOverride,
    this.onPostStatusOverride,
  });

  static Future<void> show(
    BuildContext context, {
    required List<File> imageFiles,
    required List<File> videoFiles,
    int unsupportedCount = 0,
    List<GroupModel>? overrideGroups,
    Future<void> Function(
      GroupModel group,
      List<File> images,
      List<File> videos,
    )? onUploadToGroupOverride,
    Future<void> Function()? onPostStatusOverride,
  }) {
    return showAdaptiveModalDialogOrSheet<void>(
      context: context,
      maxDialogWidth: 580,
      builder: (_) => DesktopMediaTargetSheet(
        imageFiles: imageFiles,
        videoFiles: videoFiles,
        unsupportedCount: unsupportedCount,
        overrideGroups: overrideGroups,
        onUploadToGroupOverride: onUploadToGroupOverride,
        onPostStatusOverride: onPostStatusOverride,
      ),
    );
  }

  @override
  ConsumerState<DesktopMediaTargetSheet> createState() =>
      _DesktopMediaTargetSheetState();
}

class _DesktopMediaTargetSheetState
    extends ConsumerState<DesktopMediaTargetSheet> {
  final TextEditingController _searchController = TextEditingController();
  List<GroupModel> _groups = const [];
  bool _isLoadingGroups = true;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadGroups();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadGroups() async {
    if (widget.overrideGroups != null) {
      setState(() {
        _groups = widget.overrideGroups!;
        _isLoadingGroups = false;
      });
      return;
    }

    try {
      final groups =
          await ref.read(groupControllerProvider).getAllGroupsForPicker();
      if (!mounted) return;
      setState(() {
        _groups = groups;
        _isLoadingGroups = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _groups = const [];
        _isLoadingGroups = false;
      });
    }
  }

  Future<void> _postAsStatus() async {
    if (_isSubmitting) return;
    if (widget.onPostStatusOverride != null) {
      Navigator.pop(context);
      await widget.onPostStatusOverride!();
      return;
    }

    final navigator = Navigator.of(context, rootNavigator: false);
    navigator.pop();
    if (widget.imageFiles.isNotEmpty) {
      await navigator.pushNamed(
        ConfirmStatusScreen.routeName,
        arguments: {
          'files': widget.imageFiles,
          'file': widget.imageFiles.first,
          'isVideo': false,
        },
      );
    } else if (widget.videoFiles.isNotEmpty) {
      await navigator.pushNamed(
        ConfirmStatusScreen.routeName,
        arguments: {
          'files': widget.videoFiles,
          'file': widget.videoFiles.first,
          'isVideo': true,
        },
      );
    }
  }

  Future<void> _uploadToGroup(GroupModel group) async {
    if (_isSubmitting) return;
    if (widget.onUploadToGroupOverride != null) {
      Navigator.pop(context);
      await widget.onUploadToGroupOverride!(
        group,
        widget.imageFiles,
        widget.videoFiles,
      );
      return;
    }

    setState(() => _isSubmitting = true);
    final rootNav = Navigator.of(context);
    final galleryCtrl = ref.read(groupGalleryControllerProvider);
    final userData = await ref.read(userDataAuthProvider.future);
    final customization = ref.read(queendomCustomizationProvider);
    final groupAccent = resolveGroupAccentColor(group, customization);
    final groupTitle = group.nameWithPosition;

    if (mounted) {
      rootNav.pop();
    }

    if (userData == null) {
      return;
    }

    AiLiveTaskController.instance.setNextTaskTarget(groupTitle);
    final uploaderName = userData.name ?? 'Unknown';
    var uploadedImages = 0;
    var uploadedVideos = 0;

    if (widget.imageFiles.isNotEmpty) {
      uploadedImages = await galleryCtrl.uploadImages(
        groupId: group.groupId,
        imageFiles: widget.imageFiles,
        uploaderName: uploaderName,
        caption: null,
      );
    }

    if (widget.videoFiles.isNotEmpty) {
      uploadedVideos = await galleryCtrl.uploadVideos(
        groupId: group.groupId,
        videoFiles: widget.videoFiles,
        uploaderName: uploaderName,
        caption: null,
      );
    }

    final navCtx = rootNav.context;
    if (!navCtx.mounted) return;
    final total = uploadedImages + uploadedVideos;
    if (total <= 0) {
      AppSnackBar.show(
        navCtx,
        message: 'Could not upload dropped media to $groupTitle.',
        type: SnackBarType.error,
      );
      return;
    }

    AppSnackBar.show(
      navCtx,
      message: 'Uploaded $total item${total == 1 ? '' : 's'} to $groupTitle',
      type: SnackBarType.success,
      actionLabel: 'Open',
      onAction: () {
        if (!navCtx.mounted) return;
        Navigator.push(
          navCtx,
          MaterialPageRoute(
            builder: (_) => GroupGalleryScreen(
              groupId: group.groupId,
              groupName: groupTitle,
              accentColor: groupAccent,
              initialGroup: group,
            ),
          ),
        );
      },
    );
  }

  String _summaryText() {
    final imgCount = widget.imageFiles.length;
    final vidCount = widget.videoFiles.length;
    final parts = <String>[
      if (imgCount > 0) '$imgCount photo${imgCount == 1 ? '' : 's'}',
      if (vidCount > 0) '$vidCount video${vidCount == 1 ? '' : 's'}',
    ];
    return parts.join(' & ');
  }

  @override
  Widget build(BuildContext context) {
    final customization = ref.watch(queendomCustomizationProvider);
    final query = _searchController.text.trim().toLowerCase();
    final filteredGroups = query.isEmpty
        ? _groups
        : _groups.where((g) {
            final blob =
                '${g.name} ${g.queendom} ${g.family} ${g.position}'.toLowerCase();
            return blob.contains(query);
          }).toList();

    final previewItems = <({File file, bool isVideo})>[
      for (final f in widget.imageFiles) (file: f, isVideo: false),
      for (final f in widget.videoFiles) (file: f, isVideo: true),
    ];

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.82,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFF171426),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: Colors.white12, width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag Handle & Header
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: tabColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: tabColor.withValues(alpha: 0.4),
                      ),
                    ),
                    child: const Icon(
                      Icons.add_photo_alternate_rounded,
                      color: tabColor,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Add Dropped Media To...',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.unsupportedCount > 0
                              ? '${_summaryText()} (${widget.unsupportedCount} unsupported skipped)'
                              : _summaryText(),
                          style: TextStyle(
                            color: Colors.grey[400],
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white54),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // Thumbnails Strip
            if (previewItems.isNotEmpty)
              SizedBox(
                height: 66,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  itemCount: previewItems.length.clamp(0, 12),
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final item = previewItems[idx];
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 66,
                        height: 66,
                        color: const Color(0xFF231F36),
                        child: item.isVideo
                            ? Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.videocam_rounded,
                                    color: tabColor,
                                    size: 22,
                                  ),
                                  const SizedBox(height: 2),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    child: Text(
                                      p.basename(item.file.path),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 9,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : Image.file(
                                item.file,
                                fit: BoxFit.cover,
                                cacheWidth: 160,
                                errorBuilder: (_, _, _) => const Icon(
                                  Icons.image_outlined,
                                  color: Colors.white38,
                                ),
                              ),
                      ),
                    );
                  },
                ),
              ),

            const SizedBox(height: 12),

            // Status Story Option
            if (widget.imageFiles.isNotEmpty || widget.videoFiles.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Material(
                  color: const Color(0xFF231F36),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _postAsStatus,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: const Color(0xFF7C4DFF)
                                  .withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xFF7C4DFF)
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                            child: const Icon(
                              Icons.auto_awesome_motion_rounded,
                              color: Color(0xFFB388FF),
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Post as Status / Story',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'Open status preview & publish to My Story',
                                  style: TextStyle(
                                    color: Colors.grey[400],
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.arrow_forward_ios_rounded,
                            color: Colors.white38,
                            size: 14,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            const SizedBox(height: 12),

            // Group Picker Search
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: TextField(
                controller: _searchController,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'Search Queendom group gallery...',
                  hintStyle: TextStyle(color: Colors.grey[500], fontSize: 13),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: Colors.white54,
                    size: 19,
                  ),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.06),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),

            const SizedBox(height: 8),

            // Group List
            Flexible(
              child: _isLoadingGroups
                  ? const Padding(
                      padding: EdgeInsets.all(28),
                      child: Center(
                        child: CircularProgressIndicator(color: tabColor),
                      ),
                    )
                  : filteredGroups.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(28),
                          child: Center(
                            child: Text(
                              'No matching groups found',
                              style: TextStyle(
                                color: Colors.grey[500],
                                fontSize: 13,
                              ),
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
                          itemCount: filteredGroups.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 6),
                          itemBuilder: (_, idx) {
                            final group = filteredGroups[idx];
                            final accent = resolveGroupAccentColor(
                              group,
                              customization,
                            );
                            return Material(
                              color: Colors.white.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => _uploadToGroup(group),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 9,
                                  ),
                                  child: Row(
                                    children: [
                                      UserAvatar(
                                        url: group.groupPic,
                                        radius: 19,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              group.nameWithPosition,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            Text(
                                              '${group.queendom}${group.galleryCount > 0 ? ' • ${group.galleryCount} photos' : ''}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: Colors.grey[400],
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Icon(
                                        Icons.cloud_upload_rounded,
                                        color: accent,
                                        size: 19,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
