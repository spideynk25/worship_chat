import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/features/bookmark/widgets/save_to_collection_sheet.dart';
import 'package:worship_chat/features/group/screens/group_gallery_screen.dart';
import 'package:worship_chat/features/group/screens/recent_gallery_photos_screen.dart'
    show resolveGroupAccentColor;
import 'package:worship_chat/features/home/screens/gallery_home_screen.dart'
    show galleryGroupsProvider;
import 'package:worship_chat/features/settings/providers/queendom_customization_provider.dart';
import 'package:worship_chat/models/bookmark_collection_model.dart';
import 'package:worship_chat/models/bookmark_model.dart';
import 'package:worship_chat/models/group.dart';

GroupModel? _matchGroupById(List<GroupModel>? groups, String groupId) {
  if (groups == null) return null;
  for (final group in groups) {
    if (group.groupId == groupId) return group;
  }
  return null;
}

/// Looks up the in-memory [GroupModel] matching [bookmark.groupId], if loaded.
GroupModel? findBookmarkOriginGroup(BookmarkModel bookmark, WidgetRef ref) {
  final groupId = bookmark.groupId.trim();
  if (groupId.isEmpty) return null;
  try {
    return _matchGroupById(ref.read(galleryGroupsProvider).value, groupId);
  } catch (_) {
    // Ignore when auth/Firebase providers are not initialized (e.g. minimal widget tests).
  }
  return null;
}

/// Resolves the accent color for a bookmark's originating gallery.
Color resolveBookmarkGalleryAccentColor({
  required BookmarkModel bookmark,
  required WidgetRef ref,
  GroupModel? matchedGroup,
}) {
  final group = matchedGroup ?? findBookmarkOriginGroup(bookmark, ref);
  try {
    final customization = ref.read(queendomCustomizationProvider);
    return resolveGroupAccentColor(group, customization);
  } catch (_) {
    return group == null ? tabColor : resolveGroupAccentColor(group, null);
  }
}

/// Navigates from a bookmark to its originating [GroupGalleryScreen].
Future<bool> openBookmarkOriginGallery({
  required BuildContext context,
  required WidgetRef ref,
  required BookmarkModel bookmark,
}) async {
  final groupId = bookmark.groupId.trim();
  if (groupId.isEmpty) {
    if (context.mounted) {
      AppSnackBar.show(
        context,
        message: 'No linked gallery for this bookmark',
        type: SnackBarType.info,
      );
    }
    return false;
  }

  GroupModel? matchedGroup = findBookmarkOriginGroup(bookmark, ref);
  if (matchedGroup == null) {
    ProviderSubscription<AsyncValue<List<GroupModel>>>? sub;
    try {
      sub = ref.listenManual(galleryGroupsProvider, (_, _) {});
      matchedGroup = _matchGroupById(sub.read().value, groupId);
      if (matchedGroup == null) {
        final groups = await ref
            .read(galleryGroupsProvider.future)
            .timeout(const Duration(milliseconds: 250));
        matchedGroup = _matchGroupById(groups, groupId);
      }
    } catch (_) {
      // Ignore when auth/Firebase providers are not initialized or offline.
    } finally {
      sub?.close();
    }
  }
  if (matchedGroup == null && Firebase.apps.isNotEmpty) {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('groups')
          .doc(groupId)
          .get();
      if (!doc.exists || doc.data() == null) {
        if (context.mounted) {
          AppSnackBar.show(
            context,
            message: 'This gallery is no longer available',
            type: SnackBarType.info,
          );
        }
        return false;
      }
      matchedGroup = GroupModel.fromMap({...doc.data()!, 'groupId': doc.id});
    } catch (_) {
      // Fall through so GroupGalleryScreen can stream/handle offline state.
    }
  }

  if (!context.mounted) return false;
  final accent = resolveBookmarkGalleryAccentColor(
    bookmark: bookmark,
    ref: ref,
    matchedGroup: matchedGroup,
  );
  final liveName = matchedGroup?.nameWithPosition.trim() ?? '';
  final fallbackName = bookmark.groupName.trim();
  final resolvedName = liveName.isNotEmpty
      ? liveName
      : (fallbackName.isNotEmpty ? fallbackName : 'Group Gallery');

  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => GroupGalleryScreen(
        groupId: groupId,
        groupName: resolvedName,
        accentColor: accent,
        initialGroup: matchedGroup,
      ),
    ),
  );
  return true;
}

/// Shared bottom-sheet option tile to open the bookmark's originating gallery.
Widget buildGoToGalleryOptionTile({
  required BuildContext sheetContext,
  required BuildContext hostContext,
  required WidgetRef ref,
  required BookmarkModel bookmark,
}) {
  final galleryLabel = bookmark.groupName.trim();
  return ListTile(
    leading: const Icon(Icons.photo_library_rounded, color: tabColor),
    title: const Text(
      'Go to Gallery',
      style: TextStyle(color: Colors.white),
    ),
    subtitle: Text(
      galleryLabel.isNotEmpty
          ? 'Open $galleryLabel gallery'
          : 'Open originating gallery',
      style: const TextStyle(color: Colors.white54, fontSize: 12),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    onTap: () {
      Navigator.pop(sheetContext);
      openBookmarkOriginGallery(
        context: hostContext,
        ref: ref,
        bookmark: bookmark,
      );
    },
  );
}

/// Shared bottom-sheet option tile to move a bookmark to another collection.
Widget buildMoveToCollectionOptionTile({
  required BuildContext sheetContext,
  required BuildContext hostContext,
  required BookmarkModel bookmark,
  required String userId,
  String? sourceCollectionId,
  String? sourceCollectionName,
  ValueChanged<BookmarkCollectionModel?>? onMoved,
}) {
  final hasSourceName =
      sourceCollectionName != null && sourceCollectionName.trim().isNotEmpty;
  return ListTile(
    leading: const Icon(Icons.drive_file_move_rounded, color: tabColor),
    title: const Text(
      'Move to Other Collection',
      style: TextStyle(color: Colors.white),
    ),
    subtitle: Text(
      hasSourceName
          ? 'Move from "${sourceCollectionName.trim()}" to another folder'
          : 'Move this bookmark to another collection',
      style: const TextStyle(color: Colors.white54, fontSize: 12),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    onTap: () async {
      Navigator.pop(sheetContext);
      final moved = await SaveToCollectionSheet.showMove(
        context: hostContext,
        bookmarkId: bookmark.bookmarkId,
        imageUrl: bookmark.imageUrl,
        userId: userId,
        sourceCollectionId: sourceCollectionId,
        sourceCollectionName: sourceCollectionName,
      );
      onMoved?.call(moved);
    },
  );
}
