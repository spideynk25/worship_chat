import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/home_widget_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/features/bookmark/widgets/save_to_collection_sheet.dart';
import 'package:worship_chat/features/dashboard/screens/event_calender_page.dart';
import 'package:worship_chat/features/group/screens/group_gallery_screen.dart';
import 'package:worship_chat/features/group/screens/recent_gallery_photos_screen.dart'
    show resolveGroupAccentColor;
import 'package:worship_chat/features/home/screens/gallery_home_screen.dart'
    show galleryGroupsProvider;
import 'package:worship_chat/features/settings/providers/queendom_customization_provider.dart';
import 'package:worship_chat/features/settings/screens/home_widget_settings_screen.dart';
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

ProviderContainer? _tryProviderContainer(BuildContext context) {
  try {
    return ProviderScope.containerOf(context, listen: false);
  } catch (_) {
    return null;
  }
}

/// Looks up the in-memory [GroupModel] matching [groupId], if loaded.
GroupModel? findGroupById(
  String rawGroupId, {
  WidgetRef? ref,
  ProviderContainer? container,
}) {
  final groupId = rawGroupId.trim();
  if (groupId.isEmpty) return null;
  try {
    final groups = ref != null
        ? ref.read(galleryGroupsProvider).value
        : container?.read(galleryGroupsProvider).value;
    return _matchGroupById(groups, groupId);
  } catch (_) {
    // Ignore when auth/Firebase providers are not initialized (e.g. minimal widget tests).
  }
  return null;
}

/// Looks up the in-memory [GroupModel] matching [bookmark.groupId], if loaded.
GroupModel? findBookmarkOriginGroup(BookmarkModel bookmark, WidgetRef ref) {
  return findGroupById(bookmark.groupId, ref: ref);
}

Color _resolveGalleryAccentColor({
  WidgetRef? ref,
  ProviderContainer? container,
  GroupModel? group,
}) {
  try {
    final customization = ref != null
        ? ref.read(queendomCustomizationProvider)
        : container?.read(queendomCustomizationProvider);
    return resolveGroupAccentColor(group, customization);
  } catch (_) {
    return group == null ? tabColor : resolveGroupAccentColor(group, null);
  }
}

/// Resolves the accent color for a bookmark's originating gallery.
Color resolveBookmarkGalleryAccentColor({
  required BookmarkModel bookmark,
  required WidgetRef ref,
  GroupModel? matchedGroup,
}) {
  final group = matchedGroup ?? findBookmarkOriginGroup(bookmark, ref);
  return _resolveGalleryAccentColor(ref: ref, group: group);
}

/// Navigates to [GroupGalleryScreen] for [rawGroupId] using cached Riverpod
/// groups first, falling back to Firestore, and preserving offline resilience.
Future<bool> openGroupGalleryById({
  required BuildContext context,
  required String rawGroupId,
  String fallbackName = '',
  WidgetRef? ref,
  NavigatorState? navigator,
}) async {
  final groupId = rawGroupId.trim();
  if (groupId.isEmpty) return false;

  final container = ref == null ? _tryProviderContainer(context) : null;
  GroupModel? matchedGroup = findGroupById(
    groupId,
    ref: ref,
    container: container,
  );

  if (matchedGroup == null && (ref != null || container != null)) {
    ProviderSubscription<AsyncValue<List<GroupModel>>>? sub;
    try {
      if (ref != null) {
        sub = ref.listenManual(galleryGroupsProvider, (_, _) {});
        matchedGroup = _matchGroupById(sub.read().value, groupId);
        if (matchedGroup == null) {
          final groups = await ref
              .read(galleryGroupsProvider.future)
              .timeout(const Duration(milliseconds: 250));
          matchedGroup = _matchGroupById(groups, groupId);
        }
      } else if (container != null) {
        sub = container.listen(galleryGroupsProvider, (_, _) {});
        matchedGroup = _matchGroupById(sub.read().value, groupId);
        if (matchedGroup == null) {
          final groups = await container
              .read(galleryGroupsProvider.future)
              .timeout(const Duration(milliseconds: 250));
          matchedGroup = _matchGroupById(groups, groupId);
        }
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

  final nav = navigator ?? (context.mounted ? Navigator.maybeOf(context) : null);
  if (nav == null) return false;
  final accent = _resolveGalleryAccentColor(
    ref: ref,
    container: container,
    group: matchedGroup,
  );
  final liveName = matchedGroup?.nameWithPosition.trim() ?? '';
  final cleanFallback = fallbackName.trim();
  final resolvedName = liveName.isNotEmpty
      ? liveName
      : (cleanFallback.isNotEmpty ? cleanFallback : 'Group Gallery');

  await nav.push(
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

Future<bool> _openWidgetSettingsScreen({
  required BuildContext context,
  required HomeWidgetGalleryTarget target,
  NavigatorState? navigator,
}) async {
  final nav = navigator ?? (context.mounted ? Navigator.maybeOf(context) : null);
  if (nav == null) return false;
  final slotId = target.slotId.trim();
  final route = MaterialPageRoute<void>(
    settings: const RouteSettings(name: HomeWidgetSettingsScreen.routeName),
    builder: (_) => HomeWidgetSettingsScreen(
      initialSlotId: slotId.isNotEmpty ? slotId : null,
      openConfigureOnOpen: true,
    ),
  );
  final existing = HomeWidgetSettingsScreen.latestActiveRoute;
  if (existing != null && existing.isActive && existing.navigator == nav) {
    nav.popUntil((r) => r.isFirst || r == existing);
    if (existing.isCurrent) {
      await nav.pushReplacement(route);
    } else {
      await nav.push(route);
    }
  } else {
    await nav.push(route);
  }
  return true;
}

/// Opens the [GroupGalleryScreen], [EventsCalendarPage], or
/// [HomeWidgetSettingsScreen] linked to a tapped Home/Desktop widget.
Future<bool> openWidgetGalleryTarget({
  required BuildContext context,
  required HomeWidgetGalleryTarget target,
  WidgetRef? ref,
  NavigatorState? navigator,
}) async {
  final cleanSlotId = target.slotId.trim();
  final matchedSlot = cleanSlotId.isNotEmpty
      ? HomeWidgetService.instance.currentConfig.effectiveSlots
          .where((s) => s.slotId == cleanSlotId)
          .firstOrNull
      : null;
  if (target.openSettings || (matchedSlot != null && matchedSlot.isPhotoWidget)) {
    return _openWidgetSettingsScreen(
      context: context,
      target: target,
      navigator: navigator,
    );
  }
  if (target.openBirthdays) {
    final nav = navigator ?? (context.mounted ? Navigator.maybeOf(context) : null);
    if (nav == null) return false;
    await nav.push(
      MaterialPageRoute(
        builder: (_) => const EventsCalendarPage(),
      ),
    );
    return true;
  }
  if (!target.hasGroup) {
    return _openWidgetSettingsScreen(
      context: context,
      target: target,
      navigator: navigator,
    );
  }
  return openGroupGalleryById(
    context: context,
    rawGroupId: target.groupId,
    fallbackName:
        target.groupName.isNotEmpty ? target.groupName : target.title,
    ref: ref,
    navigator: navigator,
  );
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
  return openGroupGalleryById(
    context: context,
    rawGroupId: groupId,
    fallbackName: bookmark.groupName.trim(),
    ref: ref,
  );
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
