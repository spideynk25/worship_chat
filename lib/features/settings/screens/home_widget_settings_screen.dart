import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/home_widget_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/desktop_layout.dart';
import 'package:worship_chat/features/bookmark/controller/bookmark_controller.dart';
import 'package:worship_chat/features/dashboard/utils/birthday_widget_sync_helper.dart';
import 'package:worship_chat/features/group/controller/group_gallery_controller.dart';
import 'package:worship_chat/features/home/screens/gallery_home_screen.dart';
import 'package:worship_chat/features/settings/screens/settings_screen.dart';
import 'package:worship_chat/models/bookmark_collection_model.dart';
import 'package:worship_chat/models/bookmark_model.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_gallery_image.dart';

/// Configures the Android Home Screen Photo Widget: live preview, pin-to-home
/// button, Bookmark Collection / Group Gallery sync, and rotation interval.
class HomeWidgetSettingsScreen extends ConsumerStatefulWidget {
  static const String routeName = '/home-widget-settings';

  final String? initialSlotId;

  const HomeWidgetSettingsScreen({super.key, this.initialSlotId});

  @override
  ConsumerState<HomeWidgetSettingsScreen> createState() =>
      _HomeWidgetSettingsScreenState();
}

class _HomeWidgetSettingsScreenState
    extends ConsumerState<HomeWidgetSettingsScreen> {
  HomeWidgetNativeStatus _nativeStatus = const HomeWidgetNativeStatus();
  bool _isSyncing = false;
  bool _isCloudSyncing = false;
  String? _syncStatusText;

  static const _intervalOptions = <(int minutes, String label)>[
    (0, 'Manual Only'),
    (30, 'Every 30m'),
    (60, 'Every 1h'),
    (360, 'Every 6h'),
    (1440, 'Daily'),
  ];

  @override
  void initState() {
    super.initState();
    _refreshState();
  }

  Future<void> _refreshState() async {
    await HomeWidgetService.instance.loadConfig();
    final initialId = widget.initialSlotId?.trim();
    if (initialId != null && initialId.isNotEmpty) {
      await HomeWidgetService.instance.selectSlot(initialId);
    }
    if (Firebase.apps.isNotEmpty && (safeCurrentUserId() ?? '').isNotEmpty) {
      unawaited(HomeWidgetService.instance.syncFromCloud());
    }
    final status = await HomeWidgetService.instance.getNativeStatus();
    if (mounted) {
      setState(() => _nativeStatus = status);
    }
  }

  Future<void> _syncCloudNow() async {
    if (_isCloudSyncing) return;
    final uid = safeCurrentUserId() ?? '';
    if (uid.isEmpty || Firebase.apps.isEmpty) {
      AppSnackBar.warning(context, 'Sign in to sync your widget across devices.');
      return;
    }
    setState(() => _isCloudSyncing = true);
    try {
      await HomeWidgetService.instance.syncFromCloud(force: true);
      final status = await HomeWidgetService.instance.getNativeStatus();
      if (!mounted) return;
      setState(() => _nativeStatus = status);
      final count = HomeWidgetService.instance.currentConfig.photos.length;
      AppSnackBar.success(
        context,
        count > 0
            ? 'Synced $count widget photo${count == 1 ? '' : 's'} with your cloud profile.'
            : 'Widget cloud state is up to date.',
        title: 'Cloud Synced',
      );
    } finally {
      if (mounted) {
        setState(() => _isCloudSyncing = false);
      }
    }
  }

  Future<void> _updateDesktopOptions({
    String? slotId,
    bool? visible,
    bool? alwaysOnTop,
  }) async {
    final targetId =
        slotId ?? HomeWidgetService.instance.currentConfig.activeSlot.slotId;
    final ok = await HomeWidgetService.instance.setDesktopWidgetOptions(
      slotId: targetId,
      visible: visible,
      alwaysOnTop: alwaysOnTop,
    );
    final status = await HomeWidgetService.instance.getNativeStatus();
    if (!mounted) return;
    setState(() => _nativeStatus = status);
    if (!ok) {
      AppSnackBar.warning(
        context,
        'Could not update the desktop widget window right now.',
      );
    }
  }

  Future<void> _pinToHomeScreen({String? slotId}) async {
    if (!HomeWidgetService.instance.isSupportedPlatform) {
      AppSnackBar.info(
        context,
        'Photo widgets are supported on Android, macOS, and Windows.',
      );
      return;
    }
    final slot = HomeWidgetService.instance.currentConfig.slotById(slotId);
    if (HomeWidgetService.instance.isDesktopPlatform) {
      final shown = await HomeWidgetService.instance.requestPinWidget(
        slotId: slot.slotId,
      );
      if (!mounted) return;
      await _refreshState();
      if (!mounted) return;
      if (shown) {
        final isMac = AppCapabilities.current.platform == TargetPlatform.macOS;
        AppSnackBar.success(
          context,
          isMac
              ? '"${slot.name}" floating frame shown on your desktop & available in the macOS menu bar.'
              : '"${slot.name}" floating frame shown on your desktop & available in the Windows system tray.',
          title: 'Desktop Widget Active',
        );
      } else {
        AppSnackBar.info(
          context,
          'Desktop photo frame updated.',
        );
      }
      return;
    }
    final sent = await HomeWidgetService.instance.requestPinWidget(
      slotId: slot.slotId,
    );
    if (!mounted) return;
    if (sent) {
      AppSnackBar.success(
        context,
        'Follow your launcher prompt to place "${slot.name}" on your home screen.',
        title: 'Widget Pin Requested',
      );
      await _refreshState();
    } else {
      AppSnackBar.info(
        context,
        'Long-press your home screen → Widgets → Worship Chat Photo to add "${slot.name}".',
      );
    }
  }

  Future<void> _addNewWidgetSlot() async {
    final created = await HomeWidgetService.instance.createWidgetSlot();
    if (!mounted) return;
    final status = await HomeWidgetService.instance.getNativeStatus();
    if (!mounted) return;
    setState(() => _nativeStatus = status);
    AppSnackBar.success(
      context,
      'Created "${created.name}". Pin a bookmark, gallery video/photo, or sync a collection for it.',
      title: 'New Widget Ready',
    );
  }

  Future<void> _addBirthdayWidgetSlot() async {
    setState(() {
      _isSyncing = true;
      _syncStatusText = 'Loading royal birthdays & caching celebrant portraits...';
    });
    try {
      final created = await HomeWidgetService.instance.createBirthdayWidgetSlot();
      var count = 0;
      try {
        count = await syncBirthdaysFromWidgetRef(
          ref,
          slotId: created.slotId,
          filter: 'all',
        );
      } catch (_) {}
      final status = await HomeWidgetService.instance.getNativeStatus();
      if (!mounted) return;
      setState(() => _nativeStatus = status);
      AppSnackBar.success(
        context,
        count > 0
            ? 'Created "${created.name}" with $count birthday${count == 1 ? '' : 's'}!'
            : 'Created "${created.name}". Sync when connected to load birthdays.',
        title: 'Birthday Widget Ready',
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
          _syncStatusText = null;
        });
      }
    }
  }

  Future<void> _refreshBirthdaySlot(HomeWidgetSlot slot) async {
    setState(() {
      _isSyncing = true;
      _syncStatusText = 'Refreshing birthdays for "${slot.name}"...';
    });
    try {
      final count = await syncBirthdaysFromWidgetRef(
        ref,
        slotId: slot.slotId,
        filter: slot.birthdayFilter,
      );
      if (!mounted) return;
      final status = await HomeWidgetService.instance.getNativeStatus();
      if (!mounted) return;
      setState(() => _nativeStatus = status);
      AppSnackBar.success(
        context,
        count > 0
            ? 'Updated ${slot.name} with $count upcoming birthday${count == 1 ? '' : 's'}.'
            : 'No matching birthdays found in calendar.',
        title: 'Birthdays Updated',
      );
    } catch (e) {
      if (mounted) AppSnackBar.error(context, 'Could not refresh birthdays: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
          _syncStatusText = null;
        });
      }
    }
  }

  Future<void> _promptRenameSlot(HomeWidgetSlot slot) async {
    final ctrl = TextEditingController(text: slot.name);
    final nextName = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: const Color(0xFF161426),
        title: const Text(
          'Rename Widget',
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'Widget name',
            hintStyle: TextStyle(color: Colors.grey[500]),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, ctrl.text.trim()),
            child: const Text('Save', style: TextStyle(color: tabColor)),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (nextName != null && nextName.isNotEmpty) {
      await HomeWidgetService.instance.renameSlot(slot.slotId, nextName);
    }
  }

  Future<void> _pickCollectionToSync() async {
    final uid = safeCurrentUserId() ?? '';
    if (uid.isEmpty || Firebase.apps.isEmpty) {
      AppSnackBar.warning(context, 'Sign in to sync a bookmark collection.');
      return;
    }

    await showAiModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      accentColor: tabColor,
      badgeIcon: Icons.collections_bookmark_rounded,
      cueHint: 'picking a collection for your widget',
      contentPadding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
      builder: (sheetCtx) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Sync Bookmark Collection',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Flexible(
                  child: StreamBuilder<List<BookmarkCollectionModel>>(
                    stream: ref
                        .read(bookmarkControllerProvider)
                        .allCollections(),
                    builder: (_, snap) {
                      if (snap.connectionState == ConnectionState.waiting) {
                        return const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(
                            child: CircularProgressIndicator(color: tabColor),
                          ),
                        );
                      }
                      final collections = (snap.data ?? [])
                          .where((c) => c.bookmarkIds.isNotEmpty)
                          .toList();
                      if (collections.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Text(
                            'No bookmark collections with photos found yet.',
                            style: TextStyle(color: Colors.grey[400]),
                          ),
                        );
                      }
                      return ListView.separated(
                        shrinkWrap: true,
                        itemCount: collections.length,
                        separatorBuilder: (_, _) => Divider(
                          height: 1,
                          color: Colors.white.withValues(alpha: 0.06),
                        ),
                        itemBuilder: (_, idx) {
                          final col = collections[idx];
                          return ListTile(
                            leading: const Icon(
                              Icons.collections_bookmark_rounded,
                              color: Color(0xFFFFD700),
                            ),
                            title: Text(
                              col.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              '${col.bookmarkIds.length} photos',
                              style: TextStyle(
                                color: Colors.grey[400],
                                fontSize: 12,
                              ),
                            ),
                            onTap: () {
                              Navigator.pop(sheetCtx);
                              _syncCollection(
                                uid,
                                col,
                                HomeWidgetService
                                    .instance.currentConfig.activeSlot.slotId,
                              );
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            );
      },
    );
  }

  Future<void> _syncCollection(
    String uid,
    BookmarkCollectionModel col,
    String targetSlotId,
  ) async {
    final targetSlot =
        HomeWidgetService.instance.currentConfig.slotById(targetSlotId);
    setState(() {
      _isSyncing = true;
      _syncStatusText =
          'Caching photos from "${col.name}" for ${targetSlot.name}...';
    });

    try {
      final allBookmarks = await ref
          .read(bookmarkControllerProvider)
          .allBookmarks()
          .first;
      final items = deduplicateBookmarksByImageUrl(
        allBookmarks.where((bm) => col.containsBookmark(bm.bookmarkId)).toList(),
      )
          .map(
            (bm) => HomeWidgetPhotoInput(
              id: bm.bookmarkId,
              imageUrl: bm.imageUrl,
              title: bm.groupName.isNotEmpty ? bm.groupName : col.name,
              subtitle: col.name,
              groupId: bm.groupId,
              groupName: bm.groupName,
            ),
          )
          .toList();

      final count = await HomeWidgetService.instance.syncPlaylist(
        items: items,
        sourceLabel: col.name,
        slotId: targetSlotId,
      );
      if (!mounted) return;
      if (count > 0) {
        AppSnackBar.success(
          context,
          'Synced $count photo${count == 1 ? '' : 's'} from "${col.name}" to ${targetSlot.name}.',
        );
      } else {
        AppSnackBar.warning(
          context,
          'Could not cache any photos from "${col.name}".',
        );
      }
    } catch (e) {
      if (mounted) AppSnackBar.error(context, 'Sync failed: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
          _syncStatusText = null;
        });
      }
    }
  }

  Future<void> _pickGroupGalleryToSync() async {
    if (Firebase.apps.isEmpty) {
      AppSnackBar.warning(context, 'Connect to load group galleries.');
      return;
    }

    final groupsFuture = ref.read(galleryGroupsProvider.future);
    await showAiModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      accentColor: tabColor,
      badgeIcon: Icons.photo_library_rounded,
      cueHint: 'picking a gallery for your widget',
      contentPadding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
      builder: (sheetCtx) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Sync from Queendom / Group Gallery',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Flexible(
                  child: FutureBuilder<List<GroupModel>>(
                    future: groupsFuture,
                    builder: (_, snap) {
                      final groups = snap.data ?? const <GroupModel>[];
                      if (snap.connectionState == ConnectionState.waiting &&
                          groups.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(
                            child: CircularProgressIndicator(color: tabColor),
                          ),
                        );
                      }
                      if (groups.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Text(
                            'No galleries found.',
                            style: TextStyle(color: Colors.grey[400]),
                          ),
                        );
                      }
                      return ListView.separated(
                        shrinkWrap: true,
                        itemCount: groups.length,
                        separatorBuilder: (_, _) => Divider(
                          height: 1,
                          color: Colors.white.withValues(alpha: 0.06),
                        ),
                        itemBuilder: (_, idx) {
                          final grp = groups[idx];
                          return ListTile(
                            leading: const Icon(
                              Icons.photo_library_rounded,
                              color: tabColor,
                            ),
                            title: Text(
                              grp.nameWithPosition.isNotEmpty
                                  ? grp.nameWithPosition
                                  : grp.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onTap: () {
                              Navigator.pop(sheetCtx);
                              _syncGroupGallery(
                                grp,
                                HomeWidgetService
                                    .instance.currentConfig.activeSlot.slotId,
                              );
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            );
      },
    );
  }

  Future<void> _syncGroupGallery(
    GroupModel group,
    String targetSlotId,
  ) async {
    final targetSlot =
        HomeWidgetService.instance.currentConfig.slotById(targetSlotId);
    final groupDisplayName = group.nameWithPosition.isNotEmpty
        ? group.nameWithPosition
        : group.name;
    setState(() {
      _isSyncing = true;
      _syncStatusText =
          'Caching latest photos from "$groupDisplayName" for ${targetSlot.name}...';
    });

    try {
      final images = await ref
          .read(groupGalleryControllerProvider)
          .getMultiGalleryImages([group.groupId]);
      final photoInputs = images
          .where((img) => !img.isVideo && img.imageUrl.trim().isNotEmpty)
          .map(
            (img) => HomeWidgetPhotoInput(
              id: img.imageId,
              imageUrl: img.imageUrl,
              title: groupDisplayName,
              subtitle: img.caption?.trim().isNotEmpty == true
                  ? img.caption!.trim()
                  : 'Gallery',
              groupId: group.groupId,
              groupName: groupDisplayName,
            ),
          )
          .toList();

      final count = await HomeWidgetService.instance.syncPlaylist(
        items: photoInputs,
        sourceLabel: groupDisplayName,
        slotId: targetSlotId,
      );
      if (!mounted) return;
      if (count > 0) {
        AppSnackBar.success(
          context,
          'Synced $count photo${count == 1 ? '' : 's'} from "$groupDisplayName" to ${targetSlot.name}.',
        );
      } else {
        AppSnackBar.warning(
          context,
          'No downloadable photos found in "$groupDisplayName".',
        );
      }
    } catch (e) {
      if (mounted) AppSnackBar.error(context, 'Sync failed: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
          _syncStatusText = null;
        });
      }
    }
  }

  Future<void> _pickIndividualMediaFromGallery() async {
    if (Firebase.apps.isEmpty) {
      AppSnackBar.warning(context, 'Connect to browse Queendom galleries.');
      return;
    }

    final targetSlot = HomeWidgetService.instance.currentConfig.activeSlot;
    final groupsFuture = ref.read(galleryGroupsProvider.future);
    final selectedGroup = await showAiModalBottomSheet<({String? groupId, String label, List<GroupModel> groups})>(
      context: context,
      isScrollControlled: true,
      accentColor: tabColor,
      badgeIcon: Icons.perm_media_rounded,
      cueHint: 'picking a gallery to add individual photos and videos',
      contentPadding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
      builder: (sheetCtx) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Add Photos & Videos to ${targetSlot.name}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Choose a gallery to pick individual photos & videos',
              style: TextStyle(color: Colors.grey[400], fontSize: 12),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: FutureBuilder<List<GroupModel>>(
                future: groupsFuture,
                builder: (_, snap) {
                  final groups = snap.data ?? const <GroupModel>[];
                  if (snap.connectionState == ConnectionState.waiting &&
                      groups.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: CircularProgressIndicator(color: tabColor),
                      ),
                    );
                  }
                  if (groups.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        'No galleries found.',
                        style: TextStyle(color: Colors.grey[400]),
                      ),
                    );
                  }
                  return ListView.separated(
                    shrinkWrap: true,
                    itemCount: groups.length + 1,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      color: Colors.white.withValues(alpha: 0.06),
                    ),
                    itemBuilder: (_, idx) {
                      if (idx == 0) {
                        return ListTile(
                          leading: const Icon(
                            Icons.auto_awesome_rounded,
                            color: Color(0xFFFFD700),
                          ),
                          title: const Text(
                            'All Recent Photos & Videos',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(
                            'Browse latest photos & videos across all galleries',
                            style: TextStyle(
                              color: Colors.grey[400],
                              fontSize: 11.5,
                            ),
                          ),
                          onTap: () => Navigator.pop(sheetCtx, (
                            groupId: null,
                            label: 'Recent Gallery',
                            groups: groups,
                          )),
                        );
                      }
                      final grp = groups[idx - 1];
                      final label = grp.nameWithPosition.isNotEmpty
                          ? grp.nameWithPosition
                          : grp.name;
                      return ListTile(
                        leading: const Icon(
                          Icons.photo_library_rounded,
                          color: tabColor,
                        ),
                        title: Text(
                          label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onTap: () => Navigator.pop(sheetCtx, (
                          groupId: grp.groupId,
                          label: label,
                          groups: groups,
                        )),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        );
      },
    );

    if (!mounted || selectedGroup == null) return;
    await _showGalleryMediaItemPicker(
      targetSlotId: targetSlot.slotId,
      groupId: selectedGroup.groupId,
      sourceLabel: selectedGroup.label,
      groups: selectedGroup.groups,
    );
  }

  Future<void> _showGalleryMediaItemPicker({
    required String targetSlotId,
    required String? groupId,
    required String sourceLabel,
    required List<GroupModel> groups,
  }) async {
    final targetSlot =
        HomeWidgetService.instance.currentConfig.slotById(targetSlotId);
    final groupsById = {
      for (final g in groups)
        if (g.groupId.isNotEmpty) g.groupId: g,
    };
    final mediaFuture = groupId == null
        ? ref.read(groupGalleryControllerProvider).getRecentGalleryPhotos(
              groups: groups,
              limit: 80,
              limitPerGroup: 14,
              maxGroupsToQuery: 24,
              photosOnly: false,
              saveCache: false,
            )
        : ref
            .read(groupGalleryControllerProvider)
            .getMultiGalleryImages([groupId]);

    final selectedIds = <String>{};
    var mediaFilter = 'all'; // 'all' | 'photos' | 'videos'
    List<GroupGalleryImage> resolvedAll = const [];

    final confirmed = await showAiModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      accentColor: const Color(0xFFFFD700),
      badgeIcon: Icons.add_to_photos_rounded,
      cueHint: 'selecting individual photos and videos for home widget',
      contentPadding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (_, setSheetState) {
            return SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.72,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sourceLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Tap individual photos & videos to add to ${targetSlot.name}',
                              style: TextStyle(
                                color: Colors.grey[400],
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (final opt in const [
                        ('all', 'All'),
                        ('photos', 'Photos'),
                        ('videos', 'Videos'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(opt.$2),
                            selected: mediaFilter == opt.$1,
                            showCheckmark: false,
                            selectedColor: tabColor.withValues(alpha: 0.25),
                            backgroundColor: const Color(0xFF0F0E17),
                            side: BorderSide(
                              color: mediaFilter == opt.$1
                                  ? tabColor
                                  : Colors.white12,
                            ),
                            labelStyle: TextStyle(
                              color: mediaFilter == opt.$1
                                  ? Colors.white
                                  : Colors.grey[400],
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (_) =>
                                setSheetState(() => mediaFilter = opt.$1),
                          ),
                        ),
                      const Spacer(),
                      if (selectedIds.isNotEmpty)
                        TextButton(
                          onPressed: () =>
                              setSheetState(() => selectedIds.clear()),
                          child: const Text(
                            'Clear',
                            style: TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: FutureBuilder<List<GroupGalleryImage>>(
                      future: mediaFuture,
                      builder: (_, snap) {
                        if (snap.connectionState == ConnectionState.waiting &&
                            resolvedAll.isEmpty) {
                          return const Center(
                            child: CircularProgressIndicator(color: tabColor),
                          );
                        }
                        resolvedAll = snap.data ?? const [];
                        final filtered = resolvedAll.where((m) {
                          if (mediaFilter == 'photos') return !m.isVideo;
                          if (mediaFilter == 'videos') return m.isVideo;
                          return true;
                        }).toList();

                        if (filtered.isEmpty) {
                          return Center(
                            child: Text(
                              mediaFilter == 'videos'
                                  ? 'No videos in this gallery yet.'
                                  : 'No photos or videos found.',
                              style: TextStyle(color: Colors.grey[400]),
                            ),
                          );
                        }

                        return GridView.builder(
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                            childAspectRatio: 0.85,
                          ),
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final item = filtered[i];
                            final selected =
                                selectedIds.contains(item.imageId);
                            final thumbUrl = item.isVideo
                                ? (getCloudinaryVideoThumbnailUrl(
                                      item.imageUrl,
                                      width: 360,
                                    ) ??
                                    item.imageUrl)
                                : getOptimizedRoleplayImageUrl(
                                    item.imageUrl,
                                    width: 360,
                                  );

                            return GestureDetector(
                              onTap: () => setSheetState(() {
                                if (selected) {
                                  selectedIds.remove(item.imageId);
                                } else {
                                  selectedIds.add(item.imageId);
                                }
                              }),
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: selected
                                        ? const Color(0xFFFFD700)
                                        : Colors.white12,
                                    width: selected ? 2.2 : 0.8,
                                  ),
                                  color: const Color(0xFF1A1926),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    CachedNetworkImage(
                                      imageUrl: thumbUrl,
                                      fit: BoxFit.cover,
                                      errorWidget: (_, _, _) => Center(
                                        child: Icon(
                                          item.isVideo
                                              ? Icons.videocam_rounded
                                              : Icons.broken_image_outlined,
                                          color: Colors.white30,
                                        ),
                                      ),
                                    ),
                                    if (item.isVideo)
                                      Positioned(
                                        bottom: 5,
                                        left: 5,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 5,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.black87,
                                            borderRadius:
                                                BorderRadius.circular(5),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.play_arrow_rounded,
                                                color: Color(0xFFFFD700),
                                                size: 12,
                                              ),
                                              SizedBox(width: 2),
                                              Text(
                                                'VIDEO',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 9,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    Positioned(
                                      top: 5,
                                      right: 5,
                                      child: Container(
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? const Color(0xFFFFD700)
                                              : Colors.black54,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: Colors.white,
                                            width: 1.4,
                                          ),
                                        ),
                                        child: selected
                                            ? const Icon(
                                                Icons.check_rounded,
                                                size: 14,
                                                color: Colors.black,
                                              )
                                            : null,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tabColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: selectedIds.isEmpty
                        ? null
                        : () => Navigator.pop(sheetCtx, true),
                    icon: const Icon(Icons.widgets_rounded, size: 18),
                    label: Text(
                      selectedIds.isEmpty
                          ? 'Select Photos or Videos Above'
                          : 'Add ${selectedIds.length} Item${selectedIds.length == 1 ? '' : 's'} to ${targetSlot.name}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (!mounted || confirmed != true || selectedIds.isEmpty) return;
    final chosenItems = resolvedAll
        .where((img) => selectedIds.contains(img.imageId))
        .toList();
    if (chosenItems.isEmpty) return;

    setState(() {
      _isSyncing = true;
      _syncStatusText =
          'Adding ${chosenItems.length} gallery item${chosenItems.length == 1 ? '' : 's'} to ${targetSlot.name}...';
    });

    try {
      final inputs = chosenItems.map((img) {
        final originGroup = groupsById[img.groupId];
        final gName = originGroup != null && originGroup.nameWithPosition.isNotEmpty
            ? originGroup.nameWithPosition
            : sourceLabel;
        final cap = (img.caption ?? '').trim();
        return HomeWidgetPhotoInput(
          id: 'gal_${img.imageId}',
          imageUrl: img.imageUrl,
          thumbnailUrl: img.isVideo
              ? getCloudinaryVideoThumbnailUrl(img.imageUrl)
              : null,
          mediaType: img.isVideo ? 'video' : 'image',
          title: cap.isNotEmpty ? cap : gName,
          subtitle: img.isVideo ? 'Queendom Video' : 'Queendom Gallery',
          groupId: img.groupId,
          groupName: gName,
        );
      }).toList();

      final added = await HomeWidgetService.instance.addItemsToSlot(
        items: inputs,
        slotId: targetSlotId,
        sourceLabel: sourceLabel,
      );
      if (!mounted) return;
      if (added > 0) {
        AppSnackBar.success(
          context,
          'Added $added item${added == 1 ? '' : 's'} to "${targetSlot.name}".',
        );
      } else {
        AppSnackBar.warning(
          context,
          'Could not cache selected items for "${targetSlot.name}".',
        );
      }
    } catch (e) {
      if (mounted) AppSnackBar.error(context, 'Failed adding media: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
          _syncStatusText = null;
        });
      }
    }
  }

  Widget _buildWidgetSwitcher(HomeWidgetConfig config, HomeWidgetSlot activeSlot) {
    final slots = config.effectiveSlots;
    final isDesktop =
        HomeWidgetService.instance.isDesktopPlatform ||
        _nativeStatus.desktopSupported;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            SettingsScreen.buildSectionTitle(
              'YOUR WIDGETS (${slots.length})',
            ),
            Wrap(
              spacing: 2,
              children: [
                TextButton.icon(
                  onPressed: _isSyncing ? null : _addBirthdayWidgetSlot,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFFF4D8D),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  ),
                  icon: const Icon(Icons.cake_rounded, size: 15),
                  label: const Text(
                    'Add Birthdays',
                    style:
                        TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton.icon(
                  onPressed: _isSyncing ? null : _addNewWidgetSlot,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFFFD700),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  ),
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 15),
                  label: const Text(
                    'Add Widget',
                    style:
                        TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final slot in slots)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _buildSlotChip(
                    slot: slot,
                    selected: slot.slotId == activeSlot.slotId,
                    isActiveOnPlatform: isDesktop
                        ? (_nativeStatus.slotDesktopVisible[slot.slotId] ??
                            slot.desktopWidgetVisible)
                        : (slot.isBirthdayWidget
                            ? _nativeStatus.isBirthdayPlacedOnAndroid
                            : _nativeStatus.isSlotPlacedOnAndroid(slot.slotId)),
                    canDelete: slots.length > 1,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSlotChip({
    required HomeWidgetSlot slot,
    required bool selected,
    required bool isActiveOnPlatform,
    required bool canDelete,
  }) {
    final String countLabel;
    if (slot.isBirthdayWidget) {
      countLabel = slot.birthdays.isEmpty
          ? 'No birthdays'
          : (slot.birthdays.length == 1
              ? '1 birthday'
              : '${slot.birthdays.length} birthdays');
    } else {
      final videoCount = slot.photos.where((p) => p.isVideo).length;
      if (slot.photos.isEmpty) {
        countLabel = 'Empty';
      } else if (videoCount > 0) {
        countLabel =
            '${slot.photos.length} items ($videoCount vid${videoCount == 1 ? '' : 's'})';
      } else {
        countLabel = slot.photos.length == 1
            ? '1 photo'
            : '${slot.photos.length} photos';
      }
    }
    return GestureDetector(
      onTap: () => HomeWidgetService.instance.selectSlot(slot.slotId),
      onLongPress: () => _promptRenameSlot(slot),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? tabColor.withValues(alpha: 0.22)
              : const Color(0xFF161426),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? tabColor
                : Colors.white.withValues(alpha: 0.12),
            width: selected ? 1.4 : 0.9,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isActiveOnPlatform
                    ? const Color(0xFF00E676)
                    : Colors.white24,
              ),
            ),
            if (slot.isBirthdayWidget) ...[
              const SizedBox(width: 6),
              const Icon(
                Icons.cake_rounded,
                size: 14,
                color: Color(0xFFFF4D8D),
              ),
            ],
            const SizedBox(width: 6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  slot.name,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.bold : FontWeight.w600,
                  ),
                ),
                Text(
                  countLabel,
                  style: TextStyle(
                    color: selected ? const Color(0xFFFFD700) : Colors.grey[400],
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
            if (selected) ...[
              const SizedBox(width: 6),
              GestureDetector(
                onTap: () => _promptRenameSlot(slot),
                child: const Icon(
                  Icons.edit_rounded,
                  size: 14,
                  color: Colors.white70,
                ),
              ),
              if (canDelete) ...[
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () =>
                      HomeWidgetService.instance.deleteWidgetSlot(slot.slotId),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 15,
                    color: Colors.redAccent,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0E17),
      appBar: AppBar(
        backgroundColor: const Color(0xFF161426),
        elevation: 0,
        title: const Text(
          'Home Screen Widget',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ValueListenableBuilder<HomeWidgetConfig>(
        valueListenable: HomeWidgetService.instance.configNotifier,
        builder: (context, config, _) {
          final activeSlot = config.activeSlot;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildWidgetSwitcher(config, activeSlot),
                  const SizedBox(height: 16),
                  if (activeSlot.isBirthdayWidget)
                    _buildBirthdayPreviewCard(activeSlot)
                  else
                    _buildPreviewCard(activeSlot),
                  const SizedBox(height: 16),
                  _buildPinBanner(config, activeSlot),
                  if (_isSyncing) ...[
                    const SizedBox(height: 14),
                    SettingsScreen.buildCard([
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: tabColor,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _syncStatusText ?? 'Syncing widget media...',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ]),
                  ],
                  const SizedBox(height: 22),
                  if (activeSlot.isBirthdayWidget) ...[
                    SettingsScreen.buildSectionTitle('BIRTHDAY SOURCE & SYNC'),
                    const SizedBox(height: 10),
                    SettingsScreen.buildCard([
                      SettingsScreen.buildRow(
                        icon: Icons.cake_rounded,
                        iconColor: const Color(0xFFFF4D8D),
                        title: 'Refresh Birthdays from Calendar',
                        subtitle:
                            'Sync upcoming celebrations and portraits to ${activeSlot.name}',
                        onTap: _isSyncing
                            ? null
                            : () => _refreshBirthdaySlot(activeSlot),
                      ),
                      Divider(
                        height: 1,
                        indent: 62,
                        endIndent: 14,
                        color: Colors.white.withValues(alpha: 0.07),
                      ),
                      SettingsScreen.buildRow(
                        icon: Icons.cloud_sync_rounded,
                        iconColor: const Color(0xFF38BDF8),
                        title: _isCloudSyncing
                            ? 'Syncing Cloud Widget...'
                            : 'Sync Across Devices Now',
                        subtitle: config.updatedAtMs > 0
                            ? 'Shared across Android, macOS & Windows (${config.effectiveSlots.length} widget${config.effectiveSlots.length == 1 ? '' : 's'})'
                            : 'Pull & push widget slots & rotation settings via cloud',
                        onTap: _isCloudSyncing ? null : _syncCloudNow,
                      ),
                    ]),
                    const SizedBox(height: 22),
                    SettingsScreen.buildSectionTitle('BIRTHDAY PREFERENCES'),
                    const SizedBox(height: 10),
                    SettingsScreen.buildCard([
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Celebrant Filter',
                              style: TextStyle(
                                color: Colors.grey[300],
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: const [
                                ('all', 'All Birthdays'),
                                ('pooja', 'Queen Pooja'),
                                ('rashmika', 'Queen Rashmika'),
                              ].map((opt) {
                                final selected =
                                    activeSlot.birthdayFilter == opt.$1;
                                return ChoiceChip(
                                  label: Text(opt.$2),
                                  selected: selected,
                                  showCheckmark: false,
                                  selectedColor:
                                      tabColor.withValues(alpha: 0.25),
                                  backgroundColor: const Color(0xFF0F0E17),
                                  side: BorderSide(
                                    color: selected
                                        ? tabColor
                                        : Colors.white.withValues(alpha: 0.12),
                                  ),
                                  labelStyle: TextStyle(
                                    color:
                                        selected ? Colors.white : Colors.grey[400],
                                    fontSize: 12,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                  onSelected: (_) async {
                                    await HomeWidgetService.instance
                                        .updateBirthdayPreferences(
                                      slotId: activeSlot.slotId,
                                      birthdayFilter: opt.$1,
                                    );
                                    if (mounted &&
                                        Firebase.apps.isNotEmpty) {
                                      unawaited(_refreshBirthdaySlot(
                                        HomeWidgetService.instance.currentConfig
                                            .slotById(activeSlot.slotId),
                                      ));
                                    }
                                  },
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                      Divider(
                        height: 1,
                        indent: 14,
                        endIndent: 14,
                        color: Colors.white.withValues(alpha: 0.07),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Show Upcoming Birthdays List',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    'Display the next 2 upcoming celebrations below today\'s card',
                                    style: TextStyle(
                                      color: Colors.grey[400],
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              value: activeSlot.showUpcomingList,
                              activeTrackColor:
                                  tabColor.withValues(alpha: 0.55),
                              activeThumbColor: tabColor,
                              onChanged: (v) => HomeWidgetService.instance
                                  .updateBirthdayPreferences(
                                slotId: activeSlot.slotId,
                                showUpcomingList: v,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ]),
                    if (activeSlot.birthdays.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      SettingsScreen.buildSectionTitle(
                        'BIRTHDAY QUEUE (${activeSlot.birthdays.length})',
                      ),
                      const SizedBox(height: 8),
                      _buildBirthdayQueueList(activeSlot),
                    ],
                  ] else ...[
                  SettingsScreen.buildSectionTitle('SYNC SOURCE'),
                  const SizedBox(height: 10),
                  SettingsScreen.buildCard([
                    SettingsScreen.buildRow(
                      icon: Icons.add_to_photos_rounded,
                      iconColor: const Color(0xFF00E676),
                      title: 'Add Photos & Videos from Gallery',
                      subtitle:
                          'Pick individual photos and videos to add to ${activeSlot.name}',
                      onTap: _isSyncing ? null : _pickIndividualMediaFromGallery,
                    ),
                    Divider(
                      height: 1,
                      indent: 62,
                      endIndent: 14,
                      color: Colors.white.withValues(alpha: 0.07),
                    ),
                    SettingsScreen.buildRow(
                      icon: Icons.collections_bookmark_rounded,
                      iconColor: const Color(0xFFFFD700),
                      title: 'Sync Bookmark Collection',
                      subtitle:
                          'Rotate photos from any saved Bookmark collection on ${activeSlot.name}',
                      onTap: _isSyncing ? null : _pickCollectionToSync,
                    ),
                    Divider(
                      height: 1,
                      indent: 62,
                      endIndent: 14,
                      color: Colors.white.withValues(alpha: 0.07),
                    ),
                    SettingsScreen.buildRow(
                      icon: Icons.photo_library_rounded,
                      iconColor: tabColor,
                      title: 'Sync Group Gallery',
                      subtitle:
                          'Use the latest 24 photos from any Queendom gallery on ${activeSlot.name}',
                      onTap: _isSyncing ? null : _pickGroupGalleryToSync,
                    ),
                    Divider(
                      height: 1,
                      indent: 62,
                      endIndent: 14,
                      color: Colors.white.withValues(alpha: 0.07),
                    ),
                    SettingsScreen.buildRow(
                      icon: Icons.cloud_sync_rounded,
                      iconColor: const Color(0xFF38BDF8),
                      title: _isCloudSyncing
                          ? 'Syncing Cloud Widget...'
                          : 'Sync Across Devices Now',
                      subtitle: config.updatedAtMs > 0
                          ? 'Shared across Android, macOS & Windows (${config.effectiveSlots.length} widget${config.effectiveSlots.length == 1 ? '' : 's'})'
                          : 'Pull & push widget slots & rotation settings via cloud',
                      onTap: _isCloudSyncing ? null : _syncCloudNow,
                    ),
                  ]),
                  const SizedBox(height: 22),
                  SettingsScreen.buildSectionTitle('WIDGET PREFERENCES'),
                  const SizedBox(height: 10),
                  SettingsScreen.buildCard([
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Auto-Rotation Interval',
                            style: TextStyle(
                              color: Colors.grey[300],
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _intervalOptions.map((opt) {
                              final selected =
                                  activeSlot.intervalMinutes == opt.$1;
                              return ChoiceChip(
                                label: Text(opt.$2),
                                selected: selected,
                                showCheckmark: false,
                                selectedColor:
                                    tabColor.withValues(alpha: 0.25),
                                backgroundColor: const Color(0xFF0F0E17),
                                side: BorderSide(
                                  color: selected
                                      ? tabColor
                                      : Colors.white.withValues(alpha: 0.12),
                                ),
                                labelStyle: TextStyle(
                                  color: selected ? Colors.white : Colors.grey[400],
                                  fontSize: 12,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                                onSelected: (_) => HomeWidgetService.instance
                                    .updatePreferences(
                                      slotId: activeSlot.slotId,
                                      intervalMinutes: opt.$1,
                                    ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      indent: 14,
                      endIndent: 14,
                      color: Colors.white.withValues(alpha: 0.07),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Show Photo Caption',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'Display label and photo counter on widget',
                                  style: TextStyle(
                                    color: Colors.grey[400],
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: activeSlot.showTitle,
                            activeTrackColor: tabColor.withValues(alpha: 0.55),
                            activeThumbColor: tabColor,
                            onChanged: (v) => HomeWidgetService.instance
                                .updatePreferences(
                                  slotId: activeSlot.slotId,
                                  showTitle: v,
                                ),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      indent: 14,
                      endIndent: 14,
                      color: Colors.white.withValues(alpha: 0.07),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Shuffle Rotation Order',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'Pick a random photo instead of strict sequence',
                                  style: TextStyle(
                                    color: Colors.grey[400],
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: activeSlot.shuffleOrder,
                            activeTrackColor: tabColor.withValues(alpha: 0.55),
                            activeThumbColor: tabColor,
                            onChanged: (v) => HomeWidgetService.instance
                                .updatePreferences(
                                  slotId: activeSlot.slotId,
                                  shuffleOrder: v,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ]),
                  if (activeSlot.photos.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        SettingsScreen.buildSectionTitle(
                          'WIDGET PLAYLIST (${activeSlot.photos.length})',
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton.icon(
                              onPressed: _isSyncing
                                  ? null
                                  : _pickIndividualMediaFromGallery,
                              icon: const Icon(
                                Icons.add_rounded,
                                size: 15,
                                color: Color(0xFF00E676),
                              ),
                              label: const Text(
                                'Add Media',
                                style: TextStyle(
                                  color: Color(0xFF00E676),
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () =>
                                  HomeWidgetService.instance.clearAll(
                                slotId: activeSlot.slotId,
                              ),
                              child: const Text(
                                'Clear All',
                                style: TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _buildPlaylistGrid(activeSlot),
                  ],
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildBirthdayPreviewCard(HomeWidgetSlot slot) {
    final active = slot.birthdays.isEmpty
        ? null
        : slot.birthdays[slot.currentIndex.clamp(0, slot.birthdays.length - 1)];
    final hasAvatar = active != null &&
        active.localAvatarPath.isNotEmpty &&
        File(active.localAvatarPath).existsSync();
    final days = active?.computeDaysUntil() ?? -1;
    final badgeText = days == 0
        ? 'TODAY 🎂'
        : (days == 1 ? 'TOMORROW' : (days > 1 ? 'IN $days DAYS' : 'BIRTHDAYS'));

    return Center(
      child: Container(
        width: 244,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF211734), Color(0xFF161426)],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: const Color(0xFFFF4D8D).withValues(alpha: 0.5),
            width: 1.3,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFFF4D8D).withValues(alpha: 0.16),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: active == null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.cake_rounded,
                    color: Color(0xFFFF4D8D),
                    size: 36,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'No Birthdays Synced',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tap "Refresh Birthdays from Calendar" below to populate ${slot.name}.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey[400], fontSize: 11),
                  ),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: (days == 0
                                  ? const Color(0xFFFF2D78)
                                  : const Color(0xFFFFD700))
                              .withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          badgeText,
                          style: TextStyle(
                            color: days == 0
                                ? const Color(0xFFFF6B9D)
                                : const Color(0xFFFFD700),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (slot.birthdays.length > 1) ...[
                        _buildPreviewControlButton(
                          icon: Icons.chevron_left_rounded,
                          tooltip: 'Previous birthday',
                          onTap: () => HomeWidgetService.instance
                              .previousPhoto(slotId: slot.slotId),
                        ),
                        const SizedBox(width: 5),
                        _buildPreviewControlButton(
                          icon: Icons.chevron_right_rounded,
                          tooltip: 'Next birthday',
                          onTap: () => HomeWidgetService.instance
                              .nextPhoto(slotId: slot.slotId),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFFFFD700),
                        width: 2,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: hasAvatar
                        ? Image.file(
                            File(active.localAvatarPath),
                            fit: BoxFit.cover,
                          )
                        : Container(
                            color: const Color(0xFF282040),
                            child: const Icon(
                              Icons.cake_rounded,
                              color: Color(0xFFFFD700),
                              size: 28,
                            ),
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
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    days == 0
                        ? '${active.dateLabel()} • Celebrating Today 🎉'
                        : active.dateLabel(),
                    style: const TextStyle(
                      color: Color(0xFFFF6B9D),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (slot.showUpcomingList && slot.birthdays.length > 1) ...[
                    const SizedBox(height: 10),
                    Divider(
                      height: 1,
                      color: Colors.white.withValues(alpha: 0.1),
                    ),
                    const SizedBox(height: 8),
                    for (int off = 1; off <= 2; off++)
                      if (slot.birthdays.length > off)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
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
                              style: TextStyle(
                                color: Colors.grey[300],
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _buildBirthdayQueueList(HomeWidgetSlot slot) {
    return SettingsScreen.buildCard([
      for (int i = 0; i < slot.birthdays.length; i++) ...[
        if (i > 0)
          Divider(
            height: 1,
            indent: 58,
            endIndent: 14,
            color: Colors.white.withValues(alpha: 0.06),
          ),
        Material(
          type: MaterialType.transparency,
          child: ListTile(
            selected: i == slot.currentIndex,
            selectedTileColor: tabColor.withValues(alpha: 0.14),
            leading: CircleAvatar(
              radius: 18,
              backgroundColor: const Color(0xFF282040),
              backgroundImage: slot.birthdays[i].localAvatarPath.isNotEmpty &&
                      File(slot.birthdays[i].localAvatarPath).existsSync()
                  ? FileImage(File(slot.birthdays[i].localAvatarPath))
                  : null,
              child: slot.birthdays[i].localAvatarPath.isEmpty ||
                      !File(slot.birthdays[i].localAvatarPath).existsSync()
                  ? const Icon(
                      Icons.cake_rounded,
                      color: Color(0xFFFFD700),
                      size: 16,
                    )
                  : null,
            ),
            title: Text(
              slot.birthdays[i].celebrantName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              '${slot.birthdays[i].dateLabel()} • ${slot.birthdays[i].countdownLabel()}',
              style: TextStyle(color: Colors.grey[400], fontSize: 11.5),
            ),
            trailing: i == slot.currentIndex
                ? const Text(
                    'Showing',
                    style: TextStyle(
                      color: Color(0xFFFFD700),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  )
                : null,
            onTap: () => HomeWidgetService.instance.selectIndex(
              i,
              slotId: slot.slotId,
            ),
          ),
        ),
      ],
    ]);
  }

  Widget _buildPreviewCard(HomeWidgetSlot slot) {
    final activePhoto = slot.photos.isEmpty
        ? null
        : slot.photos[slot.currentIndex.clamp(0, slot.photos.length - 1)];
    final hasFile =
        activePhoto != null && File(activePhoto.localPath).existsSync();

    return Center(
      child: Container(
        width: 188,
        height: 236,
        decoration: BoxDecoration(
          color: const Color(0xFF161426),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: tabColor.withValues(alpha: 0.4),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: tabColor.withValues(alpha: 0.16),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (hasFile)
              Image.file(
                File(activePhoto.localPath),
                fit: BoxFit.cover,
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.widgets_rounded,
                        color: tabColor.withValues(alpha: 0.8),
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
                        'Sync a collection below or pin photos/videos from any viewer for ${slot.name}',
                        textAlign: TextAlign.center,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.grey[400],
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (activePhoto != null && activePhoto.isVideo)
              Positioned(
                top: 8,
                left: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xCC0F0E17),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0x80FFD700),
                      width: 0.8,
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.play_arrow_rounded,
                        color: Color(0xFFFFD700),
                        size: 13,
                      ),
                      SizedBox(width: 2),
                      Text(
                        'VIDEO',
                        style: TextStyle(
                          color: Color(0xFFFFD700),
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (activePhoto != null &&
                (slot.showTitle || slot.photos.length > 1))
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
                        child: slot.showTitle
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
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
                                  if (slot.photos.length > 1)
                                    Text(
                                      '${slot.currentIndex + 1} / ${slot.photos.length}',
                                      style: const TextStyle(
                                        color: Color(0xFFFFD700),
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                ],
                              )
                            : const SizedBox.shrink(),
                      ),
                      if (slot.photos.length > 1)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildPreviewControlButton(
                              icon: Icons.chevron_left_rounded,
                              tooltip: 'Previous photo',
                              onTap: () => HomeWidgetService.instance
                                  .previousPhoto(slotId: slot.slotId),
                            ),
                            const SizedBox(width: 6),
                            _buildPreviewControlButton(
                              icon: Icons.shuffle_rounded,
                              tooltip: 'Shuffle photo',
                              onTap: () => HomeWidgetService.instance
                                  .shuffleNextPhoto(slotId: slot.slotId),
                            ),
                            const SizedBox(width: 6),
                            _buildPreviewControlButton(
                              icon: Icons.chevron_right_rounded,
                              tooltip: 'Next photo',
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
        ),
      ),
    );
  }

  Widget _buildPreviewControlButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: const Color(0x90161426),
            shape: BoxShape.circle,
            border: Border.all(
              color: const Color(0x90FFD700),
            ),
          ),
          child: Icon(
            icon,
            color: Colors.white,
            size: 16,
          ),
        ),
      ),
    );
  }

  Widget _buildPinBanner(HomeWidgetConfig config, HomeWidgetSlot slot) {
    final isDesktop =
        HomeWidgetService.instance.isDesktopPlatform ||
        _nativeStatus.desktopSupported;
    if (isDesktop) {
      final isMac = AppCapabilities.current.platform == TargetPlatform.macOS;
      final isVisible = _nativeStatus.desktopSupported
          ? (_nativeStatus.slotDesktopVisible[slot.slotId] ??
              slot.desktopWidgetVisible)
          : slot.desktopWidgetVisible;
      final isTopMost = _nativeStatus.desktopSupported
          ? (_nativeStatus.slotDesktopAlwaysOnTop[slot.slotId] ??
              slot.desktopAlwaysOnTop)
          : slot.desktopAlwaysOnTop;
      return SettingsScreen.buildCard([
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    isVisible
                        ? Icons.picture_in_picture_alt_rounded
                        : Icons.desktop_windows_rounded,
                    color: isVisible ? const Color(0xFF00E676) : tabColor,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isMac
                          ? 'Floating Desktop Frame & macOS Menu Bar'
                          : 'Floating Desktop Frame & Windows Tray',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Show Floating Desktop Frame',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          isMac
                              ? 'Always quick-accessible in your menu bar even when hidden'
                              : 'Always quick-accessible from the Windows tray icon',
                          style: TextStyle(
                            color: Colors.grey[400],
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: isVisible,
                    activeTrackColor: tabColor.withValues(alpha: 0.55),
                    activeThumbColor: tabColor,
                    onChanged: (v) => _updateDesktopOptions(
                      slotId: slot.slotId,
                      visible: v,
                    ),
                  ),
                ],
              ),
              Divider(
                height: 14,
                color: Colors.white.withValues(alpha: 0.07),
              ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Keep Above Other Windows',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          'Turn off to rest on the desktop layer behind open windows',
                          style: TextStyle(
                            color: Colors.grey[400],
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: isTopMost,
                    activeTrackColor: tabColor.withValues(alpha: 0.55),
                    activeThumbColor: tabColor,
                    onChanged: (v) => _updateDesktopOptions(
                      slotId: slot.slotId,
                      alwaysOnTop: v,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tabColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => _pinToHomeScreen(slotId: slot.slotId),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: Text(
                  isVisible
                      ? 'Bring ${slot.name} Frame to Front'
                      : 'Show Floating Desktop Frame',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ]);
    }

    final placedCount = slot.isBirthdayWidget
        ? _nativeStatus.birthdayInstalledCount
        : _nativeStatus.installedCount;
    final slotPlacedCount = slot.isBirthdayWidget
        ? _nativeStatus.birthdayInstalledCount
        : _nativeStatus.androidCountForSlot(slot.slotId);
    final isSlotPlaced = slot.isBirthdayWidget
        ? _nativeStatus.isBirthdayPlacedOnAndroid
        : _nativeStatus.isSlotPlacedOnAndroid(slot.slotId);
    return SettingsScreen.buildCard([
      Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  isSlotPlaced
                      ? Icons.check_circle_rounded
                      : (slot.isBirthdayWidget
                          ? Icons.cake_rounded
                          : Icons.add_to_home_screen_rounded),
                  color: isSlotPlaced ? const Color(0xFF00E676) : tabColor,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isSlotPlaced
                        ? '${slot.name} active on Home Screen ($placedCount total widget${placedCount == 1 ? '' : 's'})'
                        : 'Place ${slot.name} on your Android Home Screen',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              slot.isBirthdayWidget
                  ? 'Shows today\'s birthday celebrations and live countdowns to upcoming mistress birthdays.'
                  : (slotPlacedCount > 0
                      ? 'Changes to ${slot.name} update independently without affecting your other widgets.'
                      : 'Each widget slot displays its own photo, video, bookmark, or collection independently.'),
              style: TextStyle(
                color: Colors.grey[400],
                fontSize: 11.5,
              ),
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: tabColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => _pinToHomeScreen(slotId: slot.slotId),
              icon: Icon(
                slot.isBirthdayWidget
                    ? Icons.cake_rounded
                    : Icons.add_to_home_screen_rounded,
                size: 18,
              ),
              label: Text(
                slot.isBirthdayWidget
                    ? 'Add Birthday Widget to Home Screen'
                    : 'Add Widget to Home Screen',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    ]);
  }

  Widget _buildPlaylistGrid(HomeWidgetSlot slot) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = DesktopLayout.isWideViewport(context, minWidth: 720)
            ? DesktopLayout.gridColumnsForWidth(
                constraints.maxWidth,
                targetTileWidth: 150,
                minCount: 3,
                maxCount: 6,
              )
            : 3;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 0.8,
          ),
          itemCount: slot.photos.length,
          itemBuilder: (_, idx) {
            final photo = slot.photos[idx];
            final isActive = idx == slot.currentIndex;
            final exists = File(photo.localPath).existsSync();
            return GestureDetector(
              onTap: () => HomeWidgetService.instance.selectIndex(
                idx,
                slotId: slot.slotId,
              ),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isActive ? const Color(0xFFFFD700) : Colors.white12,
                width: isActive ? 2.0 : 0.8,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (exists)
                  Image.file(
                    File(photo.localPath),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        Container(color: const Color(0xFF161426)),
                  )
                else
                  Container(color: const Color(0xFF161426)),
                if (photo.isVideo)
                  Positioned(
                    top: 4,
                    left: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xCC000000),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.play_arrow_rounded,
                            color: Color(0xFFFFD700),
                            size: 11,
                          ),
                          SizedBox(width: 1),
                          Text(
                            'VID',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 8.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Positioned(
                  top: 4,
                  right: 4,
                  child: GestureDetector(
                    onTap: () => HomeWidgetService.instance.removePhoto(
                      photo.id,
                      slotId: slot.slotId,
                    ),
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                        size: 14,
                      ),
                    ),
                  ),
                ),
                if (isActive)
                  Positioned(
                    bottom: 4,
                    left: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xCC000000),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Showing',
                        style: TextStyle(
                          color: Color(0xFFFFD700),
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
        );
      },
    );
  }
}
