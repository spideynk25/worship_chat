import 'dart:developer';
import 'dart:io';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/user_avatar.dart';
import 'package:worship_chat/features/group/services/gallery_media_service.dart';
import 'package:worship_chat/features/status/controller/status_controller.dart';
import 'package:worship_chat/features/status/repository/status_repository.dart';
import 'package:worship_chat/features/status/screens/confirm_status_screen.dart';
import 'package:worship_chat/features/status/screens/view_status_screen.dart';
import 'package:worship_chat/models/user_model.dart';

/// Displays the interactive horizontal Status / Stories strip (`My Story` +
/// contact stories sorted unseen-first with segmented rings).
///
/// Used on both mobile (`CombinedContactsScreen`) and desktop/tablet dashboards
/// (`DashboardPage`).
class StatusStoriesStrip extends ConsumerWidget {
  final String currentUserUid;
  final String currentUserProfilePic;
  final bool showSectionHeader;
  final bool showBottomDivider;

  /// Optional override for widget tests without Firebase initialization.
  @visibleForTesting
  final List<Map<String, dynamic>>? overrideStatuses;

  const StatusStoriesStrip({
    super.key,
    required this.currentUserUid,
    this.currentUserProfilePic = '',
    this.showSectionHeader = false,
    this.showBottomDivider = true,
    this.overrideStatuses,
  });

  String _resolveEffectiveUid() {
    if (currentUserUid.trim().isNotEmpty) return currentUserUid.trim();
    final fromHive = safeCurrentUserId();
    if (fromHive != null && fromHive.isNotEmpty) return fromHive;
    if (Firebase.apps.isNotEmpty) {
      try {
        return FirebaseAuth.instance.currentUser?.uid ?? '';
      } catch (_) {}
    }
    return '';
  }

  String _resolveEffectiveProfilePic() {
    if (currentUserProfilePic.trim().isNotEmpty) {
      return currentUserProfilePic.trim();
    }
    try {
      if (Hive.isBoxOpen('userBox')) {
        return Hive.box<UserModel>('userBox').get('currentUser')?.profilePic ??
            '';
      }
    } catch (_) {}
    return '';
  }

  int _firstUnseenIndex(
    List<Map<String, dynamic>> statuses,
    String uid,
  ) {
    for (int i = 0; i < statuses.length; i++) {
      final seenBy = Map<String, dynamic>.from(
        statuses[i]['seenBy'] as Map? ?? {},
      );
      if (!seenBy.containsKey(uid)) return i;
    }
    return 0;
  }

  Future<void> _pickAndOpenMedia(BuildContext context) async {
    final isDesktop = AppCapabilities.current.isDesktop;

    void onPicked(List<File> files, bool isVideo) {
      if (!context.mounted || files.isEmpty) return;
      Navigator.pushNamed(
        context,
        ConfirmStatusScreen.routeName,
        arguments: {
          'files': files,
          'file': files.first,
          'isVideo': isVideo,
        },
      );
    }

    if (isDesktop) {
      await showAiModalBottomSheet(
        context: context,
        isScrollControlled: true,
        accentColor: const Color(0xFF7C4DFF),
        badgeIcon: Icons.auto_awesome_motion_rounded,
        cueHint: 'adding a new status update',
        contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
        builder: (_) => _GalleryTypeSheet(
          title: 'Add to status',
          onFilesPicked: onPicked,
        ),
      );
      return;
    }

    await showAiModalBottomSheet(
      context: context,
      isScrollControlled: true,
      accentColor: const Color(0xFF00BFA5),
      badgeIcon: Icons.auto_awesome_motion_rounded,
      cueHint: 'adding a new status update',
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
      builder: (_) => _StatusPickerSheet(onFilesPicked: onPicked),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    AsyncValue<List<Map<String, dynamic>>>? statusAsync;
    if (overrideStatuses == null) {
      try {
        statusAsync = ref.watch(statusStreamProvider);
      } catch (_) {}
    }

    final resolvedUid = _resolveEffectiveUid();
    final resolvedProfilePic = _resolveEffectiveProfilePic();

    final List<Map<String, dynamic>> statuses =
        overrideStatuses ??
        statusAsync?.value ??
        StatusRepository.getCachedStatuses();
    final bool isInitialLoading =
        overrideStatuses == null &&
        (statusAsync?.isLoading ?? false) &&
        statuses.isEmpty;

    final Map<String, List<Map<String, dynamic>>> userStatusMap = {};
    for (final s in statuses) {
      final uid = (s['uid'] as String?)?.trim() ?? '';
      if (uid.isEmpty) continue;
      userStatusMap.putIfAbsent(uid, () => []).add(s);
    }

    final grouped = userStatusMap.entries.toList()
      ..sort((a, b) {
        final aStatuses = a.value;
        final bStatuses = b.value;
        final aAllSeen = aStatuses.every(
          (s) => (s['seenBy'] as Map? ?? {}).containsKey(resolvedUid),
        );
        final bAllSeen = bStatuses.every(
          (s) => (s['seenBy'] as Map? ?? {}).containsKey(resolvedUid),
        );
        if (!aAllSeen && bAllSeen) return -1;
        if (aAllSeen && !bAllSeen) return 1;
        final aTime = parseFirestoreTimestamp(aStatuses.last['timeCreated']);
        final bTime = parseFirestoreTimestamp(bStatuses.last['timeCreated']);
        return bTime.compareTo(aTime);
      });

    final myStatuses = userStatusMap[resolvedUid] ?? const [];
    final hasMyStatus = myStatuses.isNotEmpty;
    final otherStatuses =
        grouped.where((e) => e.key != resolvedUid).toList();
    final int extraItems =
        otherStatuses.isNotEmpty ? otherStatuses.length : 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showSectionHeader)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Row(
              children: [
                Text(
                  'STATUS',
                  style: TextStyle(
                    color: Colors.grey[500],
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
                if (otherStatuses.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${otherStatuses.length}',
                      style: TextStyle(
                        color: Colors.grey[400],
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _pickAndOpenMedia(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.add_circle_outline_rounded,
                          size: 14,
                          color: tabColor,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Add Story',
                          style: TextStyle(
                            color: tabColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        SizedBox(
          height: 108,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: 1 + extraItems,
            itemBuilder: (context, index) {
              if (index == 0) {
                return _MyStatusCard(
                  hasStatus: hasMyStatus,
                  myStatuses: myStatuses,
                  currentUserProfilePic: resolvedProfilePic,
                  onAdd: () => _pickAndOpenMedia(context),
                  onView: () => Navigator.pushNamed(
                    context,
                    ViewStatusesScreen.routeName,
                    arguments: {
                      'statuses': myStatuses,
                      'initialIndex': 0,
                    },
                  ),
                );
              }

              final contactIndex = index - 1;
              if (contactIndex < otherStatuses.length) {
                final entry = otherStatuses[contactIndex];
                final userStatuses = entry.value;
                final latest = userStatuses.last;
                final total = userStatuses.length;
                final seen = userStatuses.where((s) {
                  final seenBy = Map<String, dynamic>.from(
                    s['seenBy'] as Map? ?? {},
                  );
                  return seenBy.containsKey(resolvedUid);
                }).length;

                final initialIndex = _firstUnseenIndex(
                  userStatuses,
                  resolvedUid,
                );

                return _ContactStoryCard(
                  userId: entry.key,
                  profilePic: (latest['profilePic'] as String?) ?? '',
                  userName: (latest['userName'] as String?) ?? 'Contact',
                  segmentCount: total,
                  seenCount: seen,
                  isVideo: (latest['mediaType'] as String?) == 'video',
                  onTap: () => Navigator.pushNamed(
                    context,
                    ViewStatusesScreen.routeName,
                    arguments: {
                      'statuses': userStatuses,
                      'initialIndex': initialIndex,
                    },
                  ),
                );
              }

              if (isInitialLoading) {
                return const _StorySkeletonPill();
              }

              return _buildEmptyStoryPrompt(context, hasMyStatus);
            },
          ),
        ),
        if (showBottomDivider)
          Divider(
            color: Colors.grey.withValues(alpha: 0.12),
            thickness: 1,
            indent: 14,
            endIndent: 14,
          ),
      ],
    );
  }

  Widget _buildEmptyStoryPrompt(BuildContext context, bool hasMyStatus) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(left: 6, right: 14),
        child: GestureDetector(
          onTap: () => _pickAndOpenMedia(context),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: tabColor.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.add_photo_alternate_outlined,
                    size: 16,
                    color: tabColor,
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasMyStatus
                          ? 'Add another update'
                          : 'Share your daily story',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Disappears after 24 hours',
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.white.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MyStatusCard extends StatelessWidget {
  final bool hasStatus;
  final List<Map<String, dynamic>> myStatuses;
  final String currentUserProfilePic;
  final VoidCallback onAdd;
  final VoidCallback onView;

  const _MyStatusCard({
    required this.hasStatus,
    required this.myStatuses,
    required this.currentUserProfilePic,
    required this.onAdd,
    required this.onView,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPress: hasStatus ? onAdd : null,
      onTap: hasStatus ? onView : onAdd,
      child: Container(
        width: 72,
        margin: const EdgeInsets.only(right: 12),
        child: Column(
          children: [
            SizedBox(
              width: 68,
              height: 68,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: hasStatus
                          ? Border.all(color: tabColor, width: 2.5)
                          : Border.all(
                              color: Colors.grey.withValues(alpha: 0.35),
                              width: 1.5,
                            ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(3),
                    child: ClipOval(
                      child: hasStatus
                          ? CachedNetworkImage(
                              imageUrl: sanitizeMediaUrl(
                                    myStatuses.last['statusUrl']?.toString(),
                                  ) ??
                                  '',
                              width: 62,
                              height: 62,
                              fit: BoxFit.cover,
                              memCacheWidth: 160,
                              memCacheHeight: 160,
                              placeholder: (_, _) => _placeholder(),
                              errorWidget: (_, _, _) => _placeholder(),
                            )
                          : _placeholder(),
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: GestureDetector(
                      onTap: onAdd,
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: tabColor,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Theme.of(context).scaffoldBackgroundColor,
                            width: 2,
                          ),
                        ),
                        child: const Icon(
                          Icons.add,
                          color: Colors.white,
                          size: 14,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'My Story',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: tabColor,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder() {
    return UserAvatar(
      url: currentUserProfilePic.isNotEmpty ? currentUserProfilePic : null,
      radius: 31,
    );
  }
}

class _StorySkeletonPill extends StatelessWidget {
  const _StorySkeletonPill();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(
          2,
          (i) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                      width: 2,
                    ),
                  ),
                  child: Center(
                    child: Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.04),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: 44,
                  height: 8,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(4),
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

class _ContactStoryCard extends StatelessWidget {
  final String userId;
  final String profilePic;
  final String userName;
  final int segmentCount;
  final int seenCount;
  final bool isVideo;
  final VoidCallback onTap;

  const _ContactStoryCard({
    required this.userId,
    required this.profilePic,
    required this.userName,
    required this.segmentCount,
    required this.seenCount,
    required this.isVideo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final allSeen = seenCount == segmentCount;
    return LiveUserProfileBuilder(
      userId: userId,
      fallbackUrl: profilePic,
      fallbackName: userName,
      builder: (context, livePic, liveName, _) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 72,
          margin: const EdgeInsets.only(right: 12),
          child: Column(
            children: [
              SizedBox(
                width: 68,
                height: 68,
                child: CustomPaint(
                  painter: _RingPainter(
                    segments: segmentCount,
                    seen: seenCount,
                    unseenColor: tabColor,
                    seenColor: Colors.grey.shade400,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(3.5),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        ClipOval(
                          child: (livePic != null && livePic.isNotEmpty)
                              ? CachedNetworkImage(
                                  imageUrl: livePic,
                                  width: 61,
                                  height: 61,
                                  fit: BoxFit.cover,
                                  placeholder: (_, _) => Container(
                                    width: 61,
                                    height: 61,
                                    color: tabColor.withValues(alpha: 0.08),
                                  ),
                                  errorWidget: (_, _, _) => _fallbackAvatar(),
                                )
                              : _fallbackAvatar(),
                        ),
                        if (isVideo)
                          Positioned(
                            bottom: 2,
                            right: 2,
                            child: Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 11,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                liveName,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: allSeen ? FontWeight.w400 : FontWeight.w600,
                  color: allSeen ? Colors.grey : null,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fallbackAvatar() {
    return Container(
      width: 61,
      height: 61,
      color: tabColor.withValues(alpha: 0.1),
      child: const Icon(
        Icons.person,
        color: tabColor,
        size: 28,
      ),
    );
  }
}

class _StatusPickerSheet extends StatelessWidget {
  final void Function(List<File> files, bool isVideo) onFilesPicked;

  const _StatusPickerSheet({required this.onFilesPicked});

  Future<void> _pickFromCamera(BuildContext context) async {
    Navigator.pop(context);
    await showAiModalBottomSheet(
      context: context,
      isScrollControlled: true,
      accentColor: const Color(0xFF00BFA5),
      badgeIcon: Icons.camera_alt_rounded,
      cueHint: 'choosing camera photo or video',
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
      builder: (_) => _CameraTypeSheet(onFilesPicked: onFilesPicked),
    );
  }

  Future<void> _pickFromGallery(BuildContext context) async {
    Navigator.pop(context);
    await showAiModalBottomSheet(
      context: context,
      isScrollControlled: true,
      accentColor: const Color(0xFF7C4DFF),
      badgeIcon: Icons.photo_library_rounded,
      cueHint: 'choosing gallery photo or video',
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
      builder: (_) => _GalleryTypeSheet(onFilesPicked: onFilesPicked),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Add to status',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _PickerOption(
              icon: Icons.camera_alt_rounded,
              label: 'Camera',
              color: const Color(0xFF00BFA5),
              onTap: () => _pickFromCamera(context),
            ),
            _PickerOption(
              icon: Icons.photo_library_rounded,
              label: 'Gallery',
              color: const Color(0xFF7C4DFF),
              onTap: () => _pickFromGallery(context),
            ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _CameraTypeSheet extends StatelessWidget {
  final void Function(List<File> files, bool isVideo) onFilesPicked;

  const _CameraTypeSheet({required this.onFilesPicked});

  Future<void> _takePhoto(BuildContext context) async {
    Navigator.pop(context);
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 90,
      );
      if (picked == null) return;
      final file = File(picked.path);
      if (!file.existsSync() || file.lengthSync() <= 0) return;
      onFilesPicked([file], false);
    } catch (e) {
      log('Error taking status photo: $e');
    }
  }

  Future<void> _recordVideo(BuildContext context) async {
    Navigator.pop(context);
    final picked = await ImagePicker().pickVideo(source: ImageSource.camera);
    if (picked == null) return;
    onFilesPicked([File(picked.path)], true);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Camera',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _PickerOption(
              icon: Icons.photo_camera_rounded,
              label: 'Photo',
              color: const Color(0xFF00BFA5),
              onTap: () => _takePhoto(context),
            ),
            _PickerOption(
              icon: Icons.videocam_rounded,
              label: 'Video',
              color: const Color(0xFFE53935),
              onTap: () => _recordVideo(context),
            ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _GalleryTypeSheet extends StatelessWidget {
  final void Function(List<File> files, bool isVideo) onFilesPicked;
  final String title;

  const _GalleryTypeSheet({
    required this.onFilesPicked,
    this.title = 'Gallery',
  });

  Future<void> _pickPhoto(BuildContext context) async {
    Navigator.pop(context);
    try {
      final files = await GalleryMediaService().pickImages();
      if (files.isEmpty) return;
      onFilesPicked(files, false);
    } catch (e) {
      log('Error picking multiple photos: $e');
    }
  }

  Future<void> _pickVideo(BuildContext context) async {
    Navigator.pop(context);
    try {
      final files = await GalleryMediaService().pickVideos();
      if (files.isEmpty) return;
      onFilesPicked(files, true);
    } catch (e) {
      log('Error picking video: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _PickerOption(
              icon: Icons.photo_library_rounded,
              label: 'Photo',
              color: const Color(0xFF7C4DFF),
              onTap: () => _pickPhoto(context),
            ),
            _PickerOption(
              icon: Icons.video_library_rounded,
              label: 'Video',
              color: const Color(0xFFE53935),
              onTap: () => _pickVideo(context),
            ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _PickerOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _PickerOption({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
              border: Border.all(color: color.withValues(alpha: 0.4), width: 1.5),
            ),
            child: Icon(icon, color: color, size: 28),
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final int segments;
  final int seen;
  final Color unseenColor;
  final Color seenColor;

  _RingPainter({
    required this.segments,
    required this.seen,
    required this.unseenColor,
    required this.seenColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 2;

    Paint p(Color col) => Paint()
      ..color = col
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    if (segments <= 1) {
      canvas.drawCircle(c, r, p(seen >= 1 ? seenColor : unseenColor));
      return;
    }
    final gap = 5.0 / r;
    final seg = (2 * math.pi - gap * segments) / segments;
    for (int i = 0; i < segments; i++) {
      final start = -math.pi / 2 + (seg + gap) * i;
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        start,
        seg,
        false,
        p(i < seen ? seenColor : unseenColor),
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.segments != segments || o.seen != seen;
}
