import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/home_widget_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/features/bookmark/controller/bookmark_controller.dart';
import 'package:worship_chat/features/group/controller/group_gallery_controller.dart';
import 'package:worship_chat/features/home/screens/gallery_home_screen.dart';
import 'package:worship_chat/models/bookmark_collection_model.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_gallery_image.dart';

/// Result returned when the user creates a new independent widget slot.
typedef NewWidgetSpec = ({
  HomeWidgetKind kind,
  String name,
  bool syncToCloud,
});

/// Single clean creation dialog/sheet replacing split "Add Widget" / "Add Birthdays" actions.
Future<NewWidgetSpec?> showCreateWidgetSheet(BuildContext context) {
  var kind = HomeWidgetKind.media;
  var syncToCloud = true;
  final nameCtrl = TextEditingController();

  return showAiModalBottomSheet<NewWidgetSpec>(
    context: context,
    isScrollControlled: true,
    accentColor: tabColor,
    badgeIcon: Icons.add_box_rounded,
    cueHint: 'creating a new independent home widget',
    contentPadding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
    builder: (sheetCtx) {
      return StatefulBuilder(
        builder: (_, setSheetState) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Create Independent Widget',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Each widget has its own photos, look, timer & device sync.',
                style: TextStyle(color: Colors.grey[400], fontSize: 12),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _KindChoiceCard(
                      icon: Icons.photo_library_rounded,
                      color: const Color(0xFFFFD700),
                      title: 'Photo & Video',
                      subtitle: 'Photos, clips & collections',
                      selected: kind == HomeWidgetKind.media,
                      onTap: () =>
                          setSheetState(() => kind = HomeWidgetKind.media),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _KindChoiceCard(
                      icon: Icons.cake_rounded,
                      color: const Color(0xFFFF4D8D),
                      title: 'Birthdays',
                      subtitle: 'Countdowns & portraits',
                      selected: kind == HomeWidgetKind.birthday,
                      onTap: () =>
                          setSheetState(() => kind = HomeWidgetKind.birthday),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: nameCtrl,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: InputDecoration(
                  labelText: 'Widget Name (optional)',
                  hintText: kind == HomeWidgetKind.birthday
                      ? 'e.g., Royal Birthdays'
                      : 'e.g., Aesthetic Wall, Favorites',
                  labelStyle: TextStyle(color: Colors.grey[400], fontSize: 12),
                  hintStyle: TextStyle(color: Colors.grey[600], fontSize: 12),
                  filled: true,
                  fillColor: const Color(0xFF0F0E17),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F0E17),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.1),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      syncToCloud
                          ? Icons.cloud_sync_rounded
                          : Icons.phonelink_lock_rounded,
                      color: syncToCloud
                          ? const Color(0xFF38BDF8)
                          : const Color(0xFFFFD700),
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            syncToCloud
                                ? 'Sync Across My Devices'
                                : 'Only on This Device',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            syncToCloud
                                ? 'Share playlist & look via cloud'
                                : 'Keep independent & local only',
                            style: TextStyle(
                              color: Colors.grey[400],
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: syncToCloud,
                      activeTrackColor: tabColor.withValues(alpha: 0.55),
                      activeThumbColor: tabColor,
                      onChanged: (v) => setSheetState(() => syncToCloud = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tabColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  Navigator.pop(sheetCtx, (
                    kind: kind,
                    name: nameCtrl.text.trim(),
                    syncToCloud: syncToCloud,
                  ));
                },
                icon: const Icon(Icons.check_rounded, size: 18),
                label: Text(
                  kind == HomeWidgetKind.birthday
                      ? 'Create Birthday Widget'
                      : 'Create Photo/Video Widget',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          );
        },
      );
    },
  ).whenComplete(nameCtrl.dispose);
}

class _KindChoiceCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _KindChoiceCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.16)
              : const Color(0xFF0F0E17),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? color : Colors.white.withValues(alpha: 0.12),
            width: selected ? 1.5 : 0.9,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 8),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(color: Colors.grey[400], fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

/// Single-step gallery media browser: switch galleries inline + filter All/Photos/Videos + multi-select.
Future<({List<HomeWidgetPhotoInput> items, String sourceLabel})?>
showUnifiedGalleryMediaSheet(
  BuildContext context,
  WidgetRef ref, {
  required HomeWidgetSlot targetSlot,
}) async {
  final groupsFuture = ref.read(galleryGroupsProvider.future);
  String? selectedGroupId; // null = All Recent
  var mediaFilter = 'all'; // 'all' | 'photos' | 'videos'
  final selectedIds = <String>{};
  final itemsById = <String, GroupGalleryImage>{};
  Future<List<GroupGalleryImage>>? activeMediaFuture;
  String? cachedGroupKey = '__unset__';
  List<GroupModel> loadedGroups = const [];

  return showAiModalBottomSheet<
      ({List<HomeWidgetPhotoInput> items, String sourceLabel})>(
    context: context,
    isScrollControlled: true,
    accentColor: const Color(0xFFFFD700),
    badgeIcon: Icons.add_to_photos_rounded,
    cueHint: 'adding gallery photos and videos to home widget',
    contentPadding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
    builder: (sheetCtx) {
      return StatefulBuilder(
        builder: (_, setSheetState) {
          return SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.76,
            child: FutureBuilder<List<GroupModel>>(
              future: groupsFuture,
              builder: (_, groupSnap) {
                if (groupSnap.hasData) {
                  loadedGroups = groupSnap.data!;
                }
                if (loadedGroups.isEmpty &&
                    groupSnap.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: tabColor),
                  );
                }
                final key = selectedGroupId ?? '__recent__';
                if (cachedGroupKey != key) {
                  cachedGroupKey = key;
                  activeMediaFuture = selectedGroupId == null
                      ? ref.read(groupGalleryControllerProvider).getRecentGalleryPhotos(
                            groups: loadedGroups,
                            limit: 90,
                            limitPerGroup: 14,
                            maxGroupsToQuery: 24,
                            photosOnly: false,
                            saveCache: false,
                          )
                      : ref
                          .read(groupGalleryControllerProvider)
                          .getMultiGalleryImages([selectedGroupId!]);
                }

                final groupsById = {
                  for (final g in loadedGroups)
                    if (g.groupId.isNotEmpty) g.groupId: g,
                };

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Add Photos & Videos to ${targetSlot.name}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Inline Gallery Switcher Strip (replaces old 1st bottom sheet!)
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: const Text('Recent'),
                              selected: selectedGroupId == null,
                              showCheckmark: false,
                              selectedColor: const Color(0xFFFFD700)
                                  .withValues(alpha: 0.22),
                              backgroundColor: const Color(0xFF0F0E17),
                              side: BorderSide(
                                color: selectedGroupId == null
                                    ? const Color(0xFFFFD700)
                                    : Colors.white12,
                              ),
                              labelStyle: TextStyle(
                                color: selectedGroupId == null
                                    ? const Color(0xFFFFD700)
                                    : Colors.grey[300],
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                              onSelected: (_) => setSheetState(
                                () => selectedGroupId = null,
                              ),
                            ),
                          ),
                          for (final g in loadedGroups)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(
                                  g.nameWithPosition.isNotEmpty
                                      ? g.nameWithPosition
                                      : g.name,
                                ),
                                selected: selectedGroupId == g.groupId,
                                showCheckmark: false,
                                selectedColor:
                                    tabColor.withValues(alpha: 0.25),
                                backgroundColor: const Color(0xFF0F0E17),
                                side: BorderSide(
                                  color: selectedGroupId == g.groupId
                                      ? tabColor
                                      : Colors.white12,
                                ),
                                labelStyle: TextStyle(
                                  color: selectedGroupId == g.groupId
                                      ? Colors.white
                                      : Colors.grey[300],
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                                onSelected: (_) => setSheetState(
                                  () => selectedGroupId = g.groupId,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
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
                                fontSize: 11.5,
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
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: FutureBuilder<List<GroupGalleryImage>>(
                        future: activeMediaFuture,
                        builder: (_, mediaSnap) {
                          if (mediaSnap.connectionState ==
                              ConnectionState.waiting) {
                            return const Center(
                              child: CircularProgressIndicator(color: tabColor),
                            );
                          }
                          final all = mediaSnap.data ?? const [];
                          for (final m in all) {
                            itemsById[m.imageId] = m;
                          }
                          final filtered = all.where((m) {
                            if (mediaFilter == 'photos') return !m.isVideo;
                            if (mediaFilter == 'videos') return m.isVideo;
                            return true;
                          }).toList();
                          if (filtered.isEmpty) {
                            return Center(
                              child: Text(
                                mediaFilter == 'videos'
                                    ? 'No videos in this gallery.'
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
                                        errorWidget: (_, _, _) => Icon(
                                          item.isVideo
                                              ? Icons.videocam_rounded
                                              : Icons.broken_image_outlined,
                                          color: Colors.white30,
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
                                            child: const Text(
                                              '▶ VIDEO',
                                              style: TextStyle(
                                                color: Color(0xFFFFD700),
                                                fontSize: 8.5,
                                                fontWeight: FontWeight.bold,
                                              ),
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
                          : () {
                              final label = selectedGroupId == null
                                  ? 'Gallery Picks'
                                  : (groupsById[selectedGroupId!]
                                              ?.nameWithPosition
                                              .isNotEmpty ==
                                          true
                                      ? groupsById[selectedGroupId!]!
                                          .nameWithPosition
                                      : (groupsById[selectedGroupId!]?.name ??
                                          'Gallery'));
                              final inputs = selectedIds
                                  .map((id) => itemsById[id])
                                  .whereType<GroupGalleryImage>()
                                  .map((img) {
                                final g = groupsById[img.groupId];
                                final gName = g != null &&
                                        g.nameWithPosition.isNotEmpty
                                    ? g.nameWithPosition
                                    : (g?.name ?? label);
                                final cap = (img.caption ?? '').trim();
                                return HomeWidgetPhotoInput(
                                  id: 'gal_${img.imageId}',
                                  imageUrl: img.imageUrl,
                                  thumbnailUrl: img.isVideo
                                      ? getCloudinaryVideoThumbnailUrl(
                                          img.imageUrl,
                                        )
                                      : null,
                                  mediaType: img.isVideo ? 'video' : 'image',
                                  title: cap.isNotEmpty ? cap : gName,
                                  subtitle: img.isVideo
                                      ? 'Queendom Video'
                                      : 'Queendom Gallery',
                                  groupId: img.groupId,
                                  groupName: gName,
                                );
                              }).toList();
                              Navigator.pop(sheetCtx, (
                                items: inputs,
                                sourceLabel: label,
                              ));
                            },
                      icon: const Icon(Icons.widgets_rounded, size: 18),
                      label: Text(
                        selectedIds.isEmpty
                            ? 'Select Photos or Videos Above'
                            : 'Add ${selectedIds.length} Item${selectedIds.length == 1 ? '' : 's'} to ${targetSlot.name}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                );
              },
            ),
          );
        },
      );
    },
  );
}

Future<BookmarkCollectionModel?> showBookmarkCollectionPicker(
  BuildContext context,
  WidgetRef ref,
) {
  return showAiModalBottomSheet<BookmarkCollectionModel>(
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
              stream: ref.read(bookmarkControllerProvider).allCollections(),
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
                        style: TextStyle(color: Colors.grey[400], fontSize: 12),
                      ),
                      onTap: () => Navigator.pop(sheetCtx, col),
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

Future<GroupModel?> showGroupGalleryPicker(
  BuildContext context,
  WidgetRef ref,
) {
  final groupsFuture = ref.read(galleryGroupsProvider.future);
  return showAiModalBottomSheet<GroupModel>(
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
                      onTap: () => Navigator.pop(sheetCtx, grp),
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

/// Dynamic celebrant & queendom picker replacing static hardcoded Queen names.
Future<({String filter, String queendom, List<String> selectedIds})?>
showDynamicBirthdayFilterSheet(
  BuildContext context, {
  required HomeWidgetSlot slot,
  required List<HomeWidgetBirthdayInput> allBirthdays,
}) {
  final queendoms = <String>{
    for (final b in allBirthdays)
      if (b.queendom.trim().isNotEmpty) b.queendom.trim(),
  }.toList()
    ..sort();
  var mode = slot.birthdayFilter;
  var selectedQueendom = slot.selectedQueendomFilter;
  if (mode.startsWith('queendom:')) {
    selectedQueendom = mode.substring('queendom:'.length);
    mode = 'queendom';
  }
  final chosenIds = <String>{...slot.selectedBirthdayIds};

  return showAiModalBottomSheet<
      ({String filter, String queendom, List<String> selectedIds})>(
    context: context,
    isScrollControlled: true,
    accentColor: const Color(0xFFFF4D8D),
    badgeIcon: Icons.cake_rounded,
    cueHint: 'picking celebrants or queendoms for birthday widget',
    contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
    builder: (sheetCtx) {
      return StatefulBuilder(
        builder: (_, setSheetState) {
          return SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.7,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Choose Birthdays for ${slot.name}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('All Birthdays'),
                      selected: mode == 'all',
                      showCheckmark: false,
                      selectedColor: tabColor.withValues(alpha: 0.25),
                      backgroundColor: const Color(0xFF0F0E17),
                      side: BorderSide(
                        color: mode == 'all' ? tabColor : Colors.white12,
                      ),
                      labelStyle: const TextStyle(color: Colors.white, fontSize: 12),
                      onSelected: (_) => setSheetState(() => mode = 'all'),
                    ),
                    for (final q in queendoms)
                      ChoiceChip(
                        label: Text(q),
                        selected: mode == 'queendom' && selectedQueendom == q,
                        showCheckmark: false,
                        selectedColor: const Color(0xFFFFD700).withValues(alpha: 0.22),
                        backgroundColor: const Color(0xFF0F0E17),
                        side: BorderSide(
                          color: (mode == 'queendom' && selectedQueendom == q)
                              ? const Color(0xFFFFD700)
                              : Colors.white12,
                        ),
                        labelStyle: const TextStyle(color: Colors.white, fontSize: 12),
                        onSelected: (_) => setSheetState(() {
                          mode = 'queendom';
                          selectedQueendom = q;
                        }),
                      ),
                    ChoiceChip(
                      label: Text(
                        chosenIds.isEmpty
                            ? 'Pick People'
                            : 'Picked (${chosenIds.length})',
                      ),
                      selected: mode == 'selected',
                      showCheckmark: false,
                      selectedColor: const Color(0xFFFF4D8D).withValues(alpha: 0.25),
                      backgroundColor: const Color(0xFF0F0E17),
                      side: BorderSide(
                        color: mode == 'selected'
                            ? const Color(0xFFFF4D8D)
                            : Colors.white12,
                      ),
                      labelStyle: const TextStyle(color: Colors.white, fontSize: 12),
                      onSelected: (_) => setSheetState(() => mode = 'selected'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: allBirthdays.isEmpty
                      ? Center(
                          child: Text(
                            'No calendar birthdays loaded yet. Tap "Refresh Birthdays from Calendar" first.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey[400], fontSize: 12.5),
                          ),
                        )
                      : ListView.separated(
                          itemCount: allBirthdays.length,
                          separatorBuilder: (_, _) => Divider(
                            height: 1,
                            color: Colors.white.withValues(alpha: 0.06),
                          ),
                          itemBuilder: (_, idx) {
                            final b = allBirthdays[idx];
                            final checked = chosenIds.contains(b.id);
                            return CheckboxListTile(
                              value: checked,
                              activeColor: const Color(0xFFFF4D8D),
                              checkColor: Colors.white,
                              title: Text(
                                b.celebrantName,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                [
                                  if (b.queendom.isNotEmpty) b.queendom,
                                  if (b.groupName.isNotEmpty) b.groupName,
                                  '${b.month}/${b.day}',
                                ].join(' • '),
                                style: TextStyle(
                                  color: Colors.grey[400],
                                  fontSize: 11.5,
                                ),
                              ),
                              onChanged: (v) {
                                setSheetState(() {
                                  mode = 'selected';
                                  if (v == true) {
                                    chosenIds.add(b.id);
                                  } else {
                                    chosenIds.remove(b.id);
                                  }
                                });
                              },
                            );
                          },
                        ),
                ),
                const SizedBox(height: 10),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF4D8D),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () {
                    Navigator.pop(sheetCtx, (
                      filter: mode == 'queendom'
                          ? 'queendom'
                          : (mode == 'selected' && chosenIds.isNotEmpty
                              ? 'selected'
                              : 'all'),
                      queendom: mode == 'queendom' ? selectedQueendom : '',
                      selectedIds: chosenIds.toList(),
                    ));
                  },
                  child: const Text(
                    'Apply Birthday Filter',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

/// Custom numeric interval dialog supporting Seconds, Minutes, or Hours.
Future<int?> showCustomIntervalDialog(
  BuildContext context, {
  required int currentSeconds,
}) {
  var unit = 'min'; // 'sec' | 'min' | 'hr'
  var initialVal = 15;
  if (currentSeconds > 0 && currentSeconds < 60) {
    unit = 'sec';
    initialVal = currentSeconds;
  } else if (currentSeconds >= 3600 && currentSeconds % 3600 == 0) {
    unit = 'hr';
    initialVal = currentSeconds ~/ 3600;
  } else if (currentSeconds > 0) {
    unit = 'min';
    initialVal = (currentSeconds / 60).round().clamp(1, 1440);
  }
  final ctrl = TextEditingController(text: initialVal.toString());

  return showDialog<int>(
    context: context,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (_, setDialogState) {
          return AlertDialog(
            backgroundColor: const Color(0xFF161426),
            title: const Text(
              'Custom Rotation Interval',
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: ctrl,
                  keyboardType: TextInputType.number,
                  autofocus: true,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'Every...',
                    labelStyle: TextStyle(color: Colors.grey[400]),
                    filled: true,
                    fillColor: const Color(0xFF0F0E17),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final u in const [
                      ('sec', 'Seconds'),
                      ('min', 'Minutes'),
                      ('hr', 'Hours'),
                    ])
                      ChoiceChip(
                        label: Text(u.$2),
                        selected: unit == u.$1,
                        showCheckmark: false,
                        selectedColor: tabColor.withValues(alpha: 0.25),
                        backgroundColor: const Color(0xFF0F0E17),
                        labelStyle: const TextStyle(color: Colors.white, fontSize: 12),
                        onSelected: (_) => setDialogState(() => unit = u.$1),
                      ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () {
                  final raw = int.tryParse(ctrl.text.trim()) ?? 0;
                  if (raw <= 0) {
                    Navigator.pop(dialogCtx, 0);
                    return;
                  }
                  final multiplier =
                      unit == 'hr' ? 3600 : (unit == 'min' ? 60 : 1);
                  Navigator.pop(
                    dialogCtx,
                    (raw * multiplier).clamp(5, 604800),
                  );
                },
                child: const Text('Apply', style: TextStyle(color: tabColor)),
              ),
            ],
          );
        },
      );
    },
  ).whenComplete(ctrl.dispose);
}
