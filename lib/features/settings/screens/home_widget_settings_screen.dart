import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/home_widget_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/desktop_layout.dart';
import 'package:worship_chat/features/dashboard/controller/event_controller.dart';
import 'package:worship_chat/features/dashboard/utils/birthday_widget_sync_helper.dart';
import 'package:worship_chat/features/group/controller/group_gallery_controller.dart';
import 'package:worship_chat/features/home/screens/gallery_home_screen.dart';
import 'package:worship_chat/features/settings/screens/settings_screen.dart';
import 'package:worship_chat/features/settings/widgets/home_widget_pickers.dart';
import 'package:worship_chat/features/settings/widgets/home_widget_preview_card.dart';
import 'package:worship_chat/features/settings/widgets/queendom_color_picker.dart';
import 'package:worship_chat/models/bookmark_model.dart';
import 'package:worship_chat/models/group.dart';

/// Clean 3-tab Home & Desktop Widget Studio with separate Photo, Video, and
/// Birthday Home Widgets, empty-on-creation Configure flows, and per-widget
/// independent look, timing, tap behavior, and sync.
class HomeWidgetSettingsScreen extends ConsumerStatefulWidget {
  static const String routeName = '/home-widget-settings';
  static final List<Route<dynamic>> _activeRoutes = <Route<dynamic>>[];

  /// Returns the most recently pushed live route hosting this screen, if any.
  static Route<dynamic>? get latestActiveRoute {
    _activeRoutes.removeWhere((r) => !r.isActive);
    return _activeRoutes.isEmpty ? null : _activeRoutes.last;
  }

  final String? initialSlotId;
  final bool openConfigureOnOpen;

  const HomeWidgetSettingsScreen({
    super.key,
    this.initialSlotId,
    this.openConfigureOnOpen = false,
  });

  @override
  ConsumerState<HomeWidgetSettingsScreen> createState() =>
      _HomeWidgetSettingsScreenState();
}

enum _WidgetStudioTab { content, look, behavior }

class _HomeWidgetSettingsScreenState
    extends ConsumerState<HomeWidgetSettingsScreen> {
  HomeWidgetNativeStatus _nativeStatus = const HomeWidgetNativeStatus();
  _WidgetStudioTab _activeTab = _WidgetStudioTab.content;
  bool _isSyncing = false;
  bool _isCloudSyncing = false;
  bool _didAutoOpenConfigure = false;
  String? _syncStatusText;
  List<HomeWidgetBirthdayInput> _cachedCalendarBirthdays = const [];
  Route<dynamic>? _trackedRoute;

  static const _sizePresets = <({String label, double w, double h})>[
    (label: 'Compact', w: 200, h: 240),
    (label: 'Portrait', w: 260, h: 320),
    (label: 'Square', w: 260, h: 260),
    (label: 'Wide', w: 360, h: 220),
    (label: 'Large', w: 340, h: 420),
  ];

  static const _accentSwatches = <Color>[
    Color(0xFFFF2D78),
    Color(0xFFFFD700),
    Color(0xFF38BDF8),
    Color(0xFFA78BFA),
    Color(0xFF00E676),
    Color(0xFFFF7043),
    Color(0xFFFFFFFF),
  ];

  static const _intervalPresets = <(int seconds, String label)>[
    (0, 'Manual Only'),
    (15, '15s'),
    (60, '1m'),
    (300, '5m'),
    (900, '15m'),
    (1800, 'Every 30m'),
    (3600, 'Every 1h'),
    (21600, 'Every 6h'),
    (86400, 'Daily'),
  ];

  @override
  void initState() {
    super.initState();
    _refreshState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null && route != _trackedRoute) {
      if (_trackedRoute != null) {
        HomeWidgetSettingsScreen._activeRoutes.remove(_trackedRoute);
      }
      _trackedRoute = route;
      if (!HomeWidgetSettingsScreen._activeRoutes.contains(route)) {
        HomeWidgetSettingsScreen._activeRoutes.add(route);
      }
    }
  }

  @override
  void dispose() {
    if (_trackedRoute != null) {
      HomeWidgetSettingsScreen._activeRoutes.remove(_trackedRoute);
      _trackedRoute = null;
    }
    super.dispose();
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
    if (!mounted) return;
    setState(() => _nativeStatus = status);

    if (widget.openConfigureOnOpen && !_didAutoOpenConfigure) {
      _didAutoOpenConfigure = true;
      final active = HomeWidgetService.instance.currentConfig.activeSlot;
      if (!active.isBirthdayWidget && active.photos.isEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            unawaited(_openConfigureSheet(active));
          }
        });
      }
    }
  }

  Future<void> _syncCloudNow() async {
    if (_isCloudSyncing) return;
    final uid = safeCurrentUserId() ?? '';
    if (uid.isEmpty || Firebase.apps.isEmpty) {
      AppSnackBar.warning(context, 'Sign in to sync widgets across devices.');
      return;
    }
    setState(() => _isCloudSyncing = true);
    try {
      await HomeWidgetService.instance.syncFromCloud(force: true);
      final status = await HomeWidgetService.instance.getNativeStatus();
      if (!mounted) return;
      setState(() => _nativeStatus = status);
      final syncedSlots = HomeWidgetService.instance.currentConfig.effectiveSlots
          .where((s) => s.syncToCloud)
          .length;
      AppSnackBar.success(
        context,
        'Synced $syncedSlots cloud-enabled widget${syncedSlots == 1 ? '' : 's'}.',
        title: 'Cloud Synced',
      );
    } finally {
      if (mounted) setState(() => _isCloudSyncing = false);
    }
  }

  Future<void> _createNewWidget() async {
    final spec = await showCreateWidgetSheet(context);
    if (!mounted || spec == null) return;

    if (spec.kind == HomeWidgetKind.birthday) {
      setState(() {
        _isSyncing = true;
        _syncStatusText = 'Loading calendar birthdays & portraits...';
      });
      try {
        final created = await HomeWidgetService.instance.createBirthdayWidgetSlot(
          name: spec.name.isNotEmpty ? spec.name : null,
          syncToCloud: spec.syncToCloud,
        );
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
              ? 'Created "${created.name}" with $count birthday${count == 1 ? '' : 's'}.'
              : 'Created "${created.name}".',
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
      return;
    }

    final created = await HomeWidgetService.instance.createWidgetSlot(
      name: spec.name.isNotEmpty ? spec.name : null,
      kind: spec.kind,
      syncToCloud: spec.syncToCloud,
    );
    if (!mounted) return;
    final status = await HomeWidgetService.instance.getNativeStatus();
    if (!mounted) return;
    setState(() {
      _nativeStatus = status;
      _activeTab = _WidgetStudioTab.content;
    });
    AppSnackBar.success(
      context,
      spec.kind == HomeWidgetKind.video
          ? 'Created empty "${created.name}". Tap the widget to add a single video.'
          : 'Created empty "${created.name}". Tap the widget to add photos, a bookmark, or galleries.',
      title: 'Empty Widget Created',
    );
  }

  Future<void> _openConfigureSheet(HomeWidgetSlot slot) async {
    if (slot.isBirthdayWidget || _isSyncing) return;
    if (slot.isVideoWidget) {
      final chosen = await showVideoWidgetConfigureSheet(context, slot: slot);
      if (!mounted || chosen == null) return;
      switch (chosen) {
        case VideoWidgetConfigureOption.deviceSingleVideo:
          await _pickSingleVideoFromDevice(slot);
          break;
        case VideoWidgetConfigureOption.gallerySingleVideo:
          await _pickSingleVideoFromGallery(slot);
          break;
      }
      return;
    }

    final chosen = await showPhotoWidgetConfigureSheet(context, slot: slot);
    if (!mounted || chosen == null) return;
    switch (chosen) {
      case PhotoWidgetConfigureOption.devicePhotos:
        await _pickLocalPhotos(slot);
        break;
      case PhotoWidgetConfigureOption.galleryPhotos:
        await _addPhotosFromGallery(slot);
        break;
      case PhotoWidgetConfigureOption.bookmark:
        await _addSingleBookmark(slot);
        break;
      case PhotoWidgetConfigureOption.wholeSingleGallery:
        await _pickGroupGallery(slot);
        break;
      case PhotoWidgetConfigureOption.wholeMultipleGalleries:
        await _pickMultipleGroupGalleries(slot);
        break;
    }
  }

  Future<void> _updateDesktopOptions({
    required String slotId,
    bool? visible,
    bool? alwaysOnTop,
  }) async {
    final ok = await HomeWidgetService.instance.setDesktopWidgetOptions(
      slotId: slotId,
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
        'Home widgets are supported on Android, macOS, and Windows.',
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
      final isMac = AppCapabilities.current.platform == TargetPlatform.macOS;
      if (shown) {
        AppSnackBar.success(
          context,
          isMac
              ? '"${slot.name}" frame is now active on your desktop & macOS menu bar.'
              : '"${slot.name}" frame is now active on your desktop & Windows tray.',
          title: 'Desktop Widget Active',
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
        'Long-press your home screen → Widgets → Worship Chat to add "${slot.name}".',
      );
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

  Future<void> _addPhotosFromGallery(HomeWidgetSlot slot) async {
    if (Firebase.apps.isEmpty) {
      AppSnackBar.warning(context, 'Connect to browse Queendom galleries.');
      return;
    }
    final picked = await showUnifiedGalleryMediaSheet(
      context,
      ref,
      targetSlot: slot,
      photosOnly: true,
    );
    if (!mounted || picked == null || picked.items.isEmpty) return;

    setState(() {
      _isSyncing = true;
      _syncStatusText =
          'Adding ${picked.items.length} photo${picked.items.length == 1 ? '' : 's'} to ${slot.name}...';
    });
    try {
      final added = await HomeWidgetService.instance.addItemsToSlot(
        items: picked.items,
        slotId: slot.slotId,
        sourceLabel: picked.sourceLabel,
      );
      if (!mounted) return;
      if (added > 0) {
        AppSnackBar.success(
          context,
          'Added $added photo${added == 1 ? '' : 's'} to "${slot.name}".',
        );
      } else {
        AppSnackBar.warning(
          context,
          'Could not cache selected photos for "${slot.name}".',
        );
      }
    } catch (e) {
      if (mounted) AppSnackBar.error(context, 'Failed adding photos: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
          _syncStatusText = null;
        });
      }
    }
  }

  Future<void> _addSingleBookmark(HomeWidgetSlot slot) async {
    final uid = safeCurrentUserId() ?? '';
    if (uid.isEmpty || Firebase.apps.isEmpty) {
      AppSnackBar.warning(context, 'Sign in to add a saved bookmark.');
      return;
    }
    final BookmarkModel? bm = await showSingleBookmarkPicker(context, ref);
    if (!mounted || bm == null) return;

    setState(() {
      _isSyncing = true;
      _syncStatusText = 'Adding bookmark photo to ${slot.name}...';
    });
    try {
      final ok = await HomeWidgetService.instance.pinSinglePhoto(
        HomeWidgetPhotoInput(
          id: bm.bookmarkId,
          imageUrl: bm.imageUrl,
          title: bm.groupName.isNotEmpty ? bm.groupName : 'Bookmark',
          subtitle: 'Bookmark',
          groupId: bm.groupId,
          groupName: bm.groupName,
        ),
        slotId: slot.slotId,
      );
      if (!mounted) return;
      if (ok) {
        AppSnackBar.success(
          context,
          'Added bookmark photo to "${slot.name}".',
        );
      } else {
        AppSnackBar.warning(
          context,
          'Could not cache bookmark photo for "${slot.name}".',
        );
      }
    } catch (e) {
      if (mounted) AppSnackBar.error(context, 'Add bookmark failed: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
          _syncStatusText = null;
        });
      }
    }
  }

  Future<void> _pickGroupGallery(HomeWidgetSlot slot) async {
    if (Firebase.apps.isEmpty) {
      AppSnackBar.warning(context, 'Connect to load group galleries.');
      return;
    }
    final GroupModel? grp = await showGroupGalleryPicker(context, ref);
    if (!mounted || grp == null) return;

    final groupDisplayName = grp.nameWithPosition.isNotEmpty
        ? grp.nameWithPosition
        : grp.name;
    setState(() {
      _isSyncing = true;
      _syncStatusText = 'Caching "$groupDisplayName" for ${slot.name}...';
    });
    try {
      final images = await ref
          .read(groupGalleryControllerProvider)
          .getMultiGalleryImages([grp.groupId]);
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
              groupId: grp.groupId,
              groupName: groupDisplayName,
            ),
          )
          .toList();

      final count = await HomeWidgetService.instance.syncPlaylist(
        items: photoInputs,
        sourceLabel: groupDisplayName,
        slotId: slot.slotId,
      );
      if (!mounted) return;
      if (count > 0) {
        AppSnackBar.success(
          context,
          'Synced $count photo${count == 1 ? '' : 's'} from "$groupDisplayName" to ${slot.name}.',
        );
      } else {
        AppSnackBar.warning(
          context,
          'No downloadable photos in "$groupDisplayName".',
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

  Future<void> _pickMultipleGroupGalleries(HomeWidgetSlot slot) async {
    if (Firebase.apps.isEmpty) {
      AppSnackBar.warning(context, 'Connect to load group galleries.');
      return;
    }
    final List<GroupModel>? pickedGroups =
        await showMultiGroupGalleryPicker(context, ref);
    if (!mounted || pickedGroups == null || pickedGroups.isEmpty) return;

    final groupNamesById = <String, String>{
      for (final g in pickedGroups)
        g.groupId:
            g.nameWithPosition.isNotEmpty ? g.nameWithPosition : g.name,
    };
    final groupIds = pickedGroups.map((g) => g.groupId).toList();
    final sourceLabel = pickedGroups.length == 1
        ? groupNamesById.values.first
        : '${pickedGroups.length} Galleries';

    setState(() {
      _isSyncing = true;
      _syncStatusText =
          'Caching ${pickedGroups.length} ${pickedGroups.length == 1 ? 'gallery' : 'galleries'} for ${slot.name}...';
    });
    try {
      final images = await ref
          .read(groupGalleryControllerProvider)
          .getMultiGalleryImages(groupIds);
      final photoInputs = images
          .where((img) => !img.isVideo && img.imageUrl.trim().isNotEmpty)
          .map((img) {
        final gName = groupNamesById[img.groupId] ?? 'Gallery';
        return HomeWidgetPhotoInput(
          id: img.imageId,
          imageUrl: img.imageUrl,
          title: gName,
          subtitle: img.caption?.trim().isNotEmpty == true
              ? img.caption!.trim()
              : 'Gallery',
          groupId: img.groupId,
          groupName: gName,
        );
      }).toList();

      final count = await HomeWidgetService.instance.syncPlaylist(
        items: photoInputs,
        sourceLabel: sourceLabel,
        slotId: slot.slotId,
      );
      if (!mounted) return;
      if (count > 0) {
        AppSnackBar.success(
          context,
          'Added $count photo${count == 1 ? '' : 's'} from $sourceLabel to ${slot.name}.',
        );
      } else {
        AppSnackBar.warning(
          context,
          'No downloadable photos found in selected galleries.',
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

  Future<void> _pickLocalPhotos(HomeWidgetSlot slot) async {
    try {
      final List<({String path, String name})> selectedFiles = [];
      if (Platform.isAndroid || Platform.isIOS) {
        final picked = await ImagePicker().pickMultiImage();
        for (final xf in picked) {
          selectedFiles.add((path: xf.path, name: xf.name));
        }
      } else {
        final picked = await FilePicker.pickFiles(
          dialogTitle: 'Add Photo(s) from Device',
          type: FileType.image,
        );
        for (final f in picked) {
          final p = f.path?.trim() ?? '';
          if (p.isNotEmpty) selectedFiles.add((path: p, name: f.name));
        }
      }
      if (!mounted || selectedFiles.isEmpty) return;

      final inputs = <HomeWidgetPhotoInput>[];
      for (final file in selectedFiles) {
        final path = file.path.trim();
        if (path.isEmpty || looksLikeVideoPathOrUrl(path)) continue;
        final fileObj = File(path);
        if (!fileObj.existsSync()) continue;
        final fileName = file.name.replaceAll(RegExp(r'\.[^.]+$'), '');
        inputs.add(
          HomeWidgetPhotoInput(
            id: 'local_${file.name}_${fileObj.lengthSync()}',
            localPath: path,
            mediaType: 'image',
            title: fileName.isNotEmpty ? fileName : 'Local Photo',
            subtitle: 'This Device',
          ),
        );
      }
      if (inputs.isEmpty) return;

      setState(() {
        _isSyncing = true;
        _syncStatusText = 'Adding local photo(s) to ${slot.name}...';
      });
      final added = await HomeWidgetService.instance.addItemsToSlot(
        items: inputs,
        slotId: slot.slotId,
        sourceLabel: 'Device Photos',
      );
      if (!mounted) return;
      AppSnackBar.success(
        context,
        'Added $added photo${added == 1 ? '' : 's'} to "${slot.name}".',
      );
    } catch (e) {
      if (mounted) AppSnackBar.error(context, 'Could not add local photos: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
          _syncStatusText = null;
        });
      }
    }
  }

  Future<void> _pickSingleVideoFromDevice(HomeWidgetSlot slot) async {
    try {
      String? videoPath;
      String fileName = 'Video';
      if (Platform.isAndroid || Platform.isIOS) {
        final picked =
            await ImagePicker().pickVideo(source: ImageSource.gallery);
        if (picked != null) {
          videoPath = picked.path;
          fileName = picked.name;
        }
      } else {
        final picked = await FilePicker.pickFile(
          dialogTitle: 'Add Single Video from Device',
          type: FileType.video,
        );
        if (picked != null) {
          videoPath = picked.path;
          fileName = picked.name;
        }
      }
      final cleanPath = videoPath?.trim() ?? '';
      if (!mounted || cleanPath.isEmpty) return;
      final fileObj = File(cleanPath);
      if (!fileObj.existsSync()) return;

      final cleanTitle = fileName.replaceAll(RegExp(r'\.[^.]+$'), '').trim();
      setState(() {
        _isSyncing = true;
        _syncStatusText = 'Preparing video for ${slot.name}...';
      });
      final ok = await HomeWidgetService.instance.pinSinglePhoto(
        HomeWidgetPhotoInput(
          id: 'vid_${fileName}_${fileObj.lengthSync()}',
          localPath: cleanPath,
          mediaType: 'video',
          title: cleanTitle.isNotEmpty ? cleanTitle : 'Device Video',
          subtitle: 'This Device',
        ),
        slotId: slot.slotId,
        exclusive: true,
      );
      if (!mounted) return;
      if (ok) {
        AppSnackBar.success(
          context,
          'Set single video on "${slot.name}".',
        );
      } else {
        AppSnackBar.warning(
          context,
          'Could not add that video to "${slot.name}".',
        );
      }
    } catch (e) {
      if (mounted) AppSnackBar.error(context, 'Could not pick video: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
          _syncStatusText = null;
        });
      }
    }
  }

  Future<void> _pickSingleVideoFromGallery(HomeWidgetSlot slot) async {
    if (Firebase.apps.isEmpty) {
      AppSnackBar.warning(context, 'Connect to browse Queendom galleries.');
      return;
    }
    final picked = await showUnifiedGalleryMediaSheet(
      context,
      ref,
      targetSlot: slot,
      videosOnly: true,
      singleSelection: true,
    );
    if (!mounted || picked == null || picked.items.isEmpty) return;

    setState(() {
      _isSyncing = true;
      _syncStatusText = 'Caching video for ${slot.name}...';
    });
    try {
      final ok = await HomeWidgetService.instance.pinSinglePhoto(
        picked.items.first,
        slotId: slot.slotId,
        exclusive: true,
      );
      if (!mounted) return;
      if (ok) {
        AppSnackBar.success(
          context,
          'Set single gallery video on "${slot.name}".',
        );
      } else {
        AppSnackBar.warning(
          context,
          'Could not cache video for "${slot.name}".',
        );
      }
    } catch (e) {
      if (mounted) AppSnackBar.error(context, 'Failed setting video: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
          _syncStatusText = null;
        });
      }
    }
  }

  Future<List<HomeWidgetBirthdayInput>> _loadAllCalendarBirthdays() async {
    if (Firebase.apps.isEmpty) return _cachedCalendarBirthdays;
    try {
      var eventState = ref.read(eventControllerProvider);
      if (eventState.events.isEmpty && !eventState.isLoading) {
        await ref.read(eventControllerProvider.notifier).loadEvents();
        eventState = ref.read(eventControllerProvider);
      }
      final allEvents =
          eventState.events.values.expand((list) => list).toSet().toList();
      final groups = ref.read(galleryGroupsProvider).value ?? const <GroupModel>[];
      final inputs = buildBirthdayWidgetInputs(events: allEvents, groups: groups);
      _cachedCalendarBirthdays = inputs;
      return inputs;
    } catch (_) {
      return _cachedCalendarBirthdays;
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
      await _loadAllCalendarBirthdays();
      if (!mounted) return;
      final status = await HomeWidgetService.instance.getNativeStatus();
      if (!mounted) return;
      setState(() => _nativeStatus = status);
      AppSnackBar.success(
        context,
        count > 0
            ? 'Updated ${slot.name} with $count birthday${count == 1 ? '' : 's'}.'
            : 'No matching birthdays found for current filter.',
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

  Future<void> _openDynamicBirthdayFilter(HomeWidgetSlot slot) async {
    setState(() {
      _isSyncing = true;
      _syncStatusText = 'Loading celebrants & queendoms...';
    });
    final all = await _loadAllCalendarBirthdays();
    if (!mounted) return;
    setState(() {
      _isSyncing = false;
      _syncStatusText = null;
    });

    final fallbackFromSlot = slot.birthdays
        .map(
          (b) => HomeWidgetBirthdayInput(
            id: b.id,
            celebrantName: b.celebrantName,
            title: b.title,
            month: b.month,
            day: b.day,
            year: b.year,
            isRecurring: b.isRecurring,
            groupId: b.groupId,
            groupName: b.groupName,
            queendom: b.queendom,
            avatarUrl: b.avatarUrl,
            localAvatarPath: b.localAvatarPath,
          ),
        )
        .toList();

    final result = await showDynamicBirthdayFilterSheet(
      context,
      slot: slot,
      allBirthdays: all.isNotEmpty ? all : fallbackFromSlot,
    );
    if (!mounted || result == null) return;

    await HomeWidgetService.instance.updateBirthdayPreferences(
      slotId: slot.slotId,
      birthdayFilter: result.filter,
      selectedQueendomFilter: result.queendom,
      selectedBirthdayIds: result.selectedIds,
      refreshEntries: all.isNotEmpty ? all : fallbackFromSlot,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide = DesktopLayout.isWideViewport(context, minWidth: 760);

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
        actions: [
          IconButton(
            tooltip: 'Sync Across Devices Now',
            onPressed: _isCloudSyncing ? null : _syncCloudNow,
            icon: _isCloudSyncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFF38BDF8),
                    ),
                  )
                : const Icon(
                    Icons.cloud_sync_rounded,
                    color: Color(0xFF38BDF8),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: TextButton.icon(
              onPressed: _isSyncing ? null : _createNewWidget,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFFFD700),
                backgroundColor:
                    const Color(0xFFFFD700).withValues(alpha: 0.12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              ),
              icon: const Icon(Icons.add_rounded, size: 17),
              label: const Text(
                'New Widget',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
      body: ValueListenableBuilder<HomeWidgetConfig>(
        valueListenable: HomeWidgetService.instance.configNotifier,
        builder: (context, config, _) {
          final activeSlot = config.activeSlot;
          return SafeArea(
            child: isWide
                ? _buildWideStudio(config, activeSlot)
                : _buildNarrowStudio(config, activeSlot),
          );
        },
      ),
    );
  }

  Widget _buildWideStudio(HomeWidgetConfig config, HomeWidgetSlot activeSlot) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 356,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 10, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildWidgetDeck(config, activeSlot, vertical: true),
                const SizedBox(height: 16),
                _buildLivePreviewSection(activeSlot),
                const SizedBox(height: 14),
                _buildPlacementCard(config, activeSlot),
              ],
            ),
          ),
        ),
        VerticalDivider(
          width: 1,
          color: Colors.white.withValues(alpha: 0.08),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildStudioHeaderRow(activeSlot),
                const SizedBox(height: 14),
                _buildStudioTabBar(activeSlot),
                if (_isSyncing) _buildSyncBanner(),
                const SizedBox(height: 16),
                _buildActiveTabBody(config, activeSlot),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNarrowStudio(HomeWidgetConfig config, HomeWidgetSlot activeSlot) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildWidgetDeck(config, activeSlot, vertical: false),
          const SizedBox(height: 16),
          _buildLivePreviewSection(activeSlot),
          const SizedBox(height: 14),
          _buildPlacementCard(config, activeSlot),
          if (_isSyncing) _buildSyncBanner(),
          const SizedBox(height: 18),
          _buildStudioHeaderRow(activeSlot),
          const SizedBox(height: 10),
          _buildStudioTabBar(activeSlot),
          const SizedBox(height: 16),
          _buildActiveTabBody(config, activeSlot),
        ],
      ),
    );
  }

  Widget _buildSyncBanner() {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SettingsScreen.buildCard([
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
                  _syncStatusText ?? 'Updating widget...',
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _buildWidgetDeck(
    HomeWidgetConfig config,
    HomeWidgetSlot activeSlot, {
    required bool vertical,
  }) {
    final slots = config.effectiveSlots;
    final isDesktop =
        HomeWidgetService.instance.isDesktopPlatform ||
        _nativeStatus.desktopSupported;

    Widget buildTile(HomeWidgetSlot slot) {
      final selected = slot.slotId == activeSlot.slotId;
      final isLive = isDesktop
          ? (_nativeStatus.slotDesktopVisible[slot.slotId] ??
              slot.desktopWidgetVisible)
          : _nativeStatus.isSlotPlacedOnAndroid(slot.slotId);
      final countLabel = slot.isBirthdayWidget
          ? () {
              final todayCount = slot.todayBirthdays().length;
              return todayCount == 0
                  ? 'No Birthday Today'
                  : '$todayCount birthday${todayCount == 1 ? '' : 's'} today';
            }()
          : (slot.photos.isEmpty
              ? 'Empty'
              : (slot.isVideoWidget
                  ? '1 video'
                  : '${slot.photos.length} photo${slot.photos.length == 1 ? '' : 's'}'));

      return GestureDetector(
        onTap: () => HomeWidgetService.instance.selectSlot(slot.slotId),
        onLongPress: () => _promptRenameSlot(slot),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: selected
                ? tabColor.withValues(alpha: 0.2)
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
            mainAxisSize: vertical ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isLive ? const Color(0xFF00E676) : Colors.white24,
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                slot.isBirthdayWidget
                    ? Icons.cake_rounded
                    : (slot.isVideoWidget
                        ? Icons.videocam_rounded
                        : Icons.photo_library_rounded),
                size: 16,
                color: slot.isBirthdayWidget
                    ? const Color(0xFFFF4D8D)
                    : homeWidgetColorFromHex(slot.accentColorHex),
              ),
              const SizedBox(width: 8),
              if (vertical)
                Expanded(
                  child: _SlotLabelCol(
                    slot: slot,
                    countLabel: countLabel,
                    selected: selected,
                  ),
                )
              else
                _SlotLabelCol(
                  slot: slot,
                  countLabel: countLabel,
                  selected: selected,
                ),
              const SizedBox(width: 6),
              if (isDesktop)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: isLive ? 'Hide desktop frame' : 'Show desktop frame',
                  onPressed: () => _updateDesktopOptions(
                    slotId: slot.slotId,
                    visible: !isLive,
                  ),
                  icon: Icon(
                    isLive
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded,
                    size: 16,
                    color: isLive ? const Color(0xFF00E676) : Colors.white38,
                  ),
                ),
              if (selected)
                _buildSlotPopupMenu(slot, canDelete: slots.length > 1),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingsScreen.buildSectionTitle('YOUR WIDGETS (${slots.length})'),
        const SizedBox(height: 8),
        if (vertical)
          Column(
            children: [
              for (final s in slots) ...[
                buildTile(s),
                const SizedBox(height: 8),
              ],
            ],
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final s in slots)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: buildTile(s),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildSlotPopupMenu(
    HomeWidgetSlot slot, {
    required bool canDelete,
  }) {
    return PopupMenuButton<String>(
      padding: EdgeInsets.zero,
      icon: const Icon(Icons.more_vert_rounded, size: 17, color: Colors.white70),
      color: const Color(0xFF1D1A30),
      onSelected: (value) async {
        switch (value) {
          case 'rename':
            await _promptRenameSlot(slot);
            break;
          case 'duplicate':
            final cloned =
                await HomeWidgetService.instance.duplicateWidgetSlot(slot.slotId);
            if (mounted && cloned != null) {
              AppSnackBar.success(
                context,
                'Duplicated "${slot.name}" as "${cloned.name}".',
              );
            }
            break;
          case 'reset':
            await HomeWidgetService.instance.resetSlotPreferences(
              slotId: slot.slotId,
            );
            if (mounted) {
              AppSnackBar.info(context, 'Reset look & timing for "${slot.name}".');
            }
            break;
          case 'delete':
            await HomeWidgetService.instance.deleteWidgetSlot(slot.slotId);
            break;
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: 'rename',
          child: Text('Rename', style: TextStyle(color: Colors.white)),
        ),
        const PopupMenuItem(
          value: 'duplicate',
          child: Text('Duplicate Widget', style: TextStyle(color: Colors.white)),
        ),
        const PopupMenuItem(
          value: 'reset',
          child: Text('Reset Style', style: TextStyle(color: Colors.white)),
        ),
        if (canDelete)
          const PopupMenuItem(
            value: 'delete',
            child: Text('Delete', style: TextStyle(color: Colors.redAccent)),
          ),
      ],
    );
  }

  Widget _buildLivePreviewSection(HomeWidgetSlot slot) {
    final isDesktop =
        HomeWidgetService.instance.isDesktopPlatform ||
        _nativeStatus.desktopSupported;
    return Column(
      children: [
        HomeWidgetPreviewCard(
          slot: slot,
          onBodyTap:
              slot.isBirthdayWidget ? null : () => _openConfigureSheet(slot),
        ),
        const SizedBox(height: 8),
        if (!slot.isBirthdayWidget)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: BorderSide(
                  color: homeWidgetColorFromHex(slot.accentColorHex)
                      .withValues(alpha: 0.55),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _isSyncing ? null : () => _openConfigureSheet(slot),
              icon: Icon(
                slot.isVideoWidget
                    ? Icons.video_settings_rounded
                    : Icons.tune_rounded,
                size: 15,
              ),
              label: Text(
                slot.isVideoWidget ? 'Configure Video' : 'Configure Photos',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          runSpacing: 6,
          children: [
            _MiniMetaBadge(
              icon: slot.syncToCloud
                  ? Icons.cloud_done_rounded
                  : Icons.phonelink_lock_rounded,
              color: slot.syncToCloud
                  ? const Color(0xFF38BDF8)
                  : const Color(0xFFFFD700),
              label: slot.syncToCloud ? 'Synced' : 'Local Only',
            ),
            _MiniMetaBadge(
              icon: Icons.timer_outlined,
              color: Colors.white70,
              label: formatWidgetIntervalLabel(slot.intervalSeconds),
            ),
            if (isDesktop)
              _MiniMetaBadge(
                icon: Icons.aspect_ratio_rounded,
                color: Colors.white70,
                label: '${slot.frameWidth.round()}×${slot.frameHeight.round()}',
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildPlacementCard(HomeWidgetConfig config, HomeWidgetSlot slot) {
    final isDesktop =
        HomeWidgetService.instance.isDesktopPlatform ||
        _nativeStatus.desktopSupported;
    if (isDesktop) {
      final isVisible = _nativeStatus.desktopSupported
          ? (_nativeStatus.slotDesktopVisible[slot.slotId] ??
              slot.desktopWidgetVisible)
          : slot.desktopWidgetVisible;
      final isTopMost = _nativeStatus.desktopSupported
          ? (_nativeStatus.slotDesktopAlwaysOnTop[slot.slotId] ??
              slot.desktopAlwaysOnTop)
          : slot.desktopAlwaysOnTop;
      return SettingsScreen.buildCard([
        _cardSwitchRow(
          value: isVisible,
          title: 'Show Floating Desktop Frame',
          subtitle: isVisible ? 'Visible on desktop now' : 'Hidden from desktop',
          onChanged: (v) => _updateDesktopOptions(
            slotId: slot.slotId,
            visible: v,
          ),
        ),
        Divider(height: 1, color: Colors.white.withValues(alpha: 0.07)),
        _cardSwitchRow(
          value: isTopMost,
          title: 'Keep Above Other Windows',
          subtitle: 'Turn off to rest on your wallpaper layer',
          onChanged: (v) => _updateDesktopOptions(
            slotId: slot.slotId,
            alwaysOnTop: v,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: tabColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => _pinToHomeScreen(slotId: slot.slotId),
              icon: const Icon(Icons.open_in_new_rounded, size: 17),
              label: Text(
                isVisible
                    ? 'Bring ${slot.name} to Front'
                    : 'Show ${slot.name} on Desktop',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ),
      ]);
    }

    final placedForSlot = _nativeStatus.androidCountForSlot(slot.slotId);
    final isPlaced = _nativeStatus.isSlotPlacedOnAndroid(slot.slotId);
    return SettingsScreen.buildCard([
      Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  isPlaced
                      ? Icons.check_circle_rounded
                      : (slot.isBirthdayWidget
                          ? Icons.cake_rounded
                          : (slot.isVideoWidget
                              ? Icons.videocam_rounded
                              : Icons.add_to_home_screen_rounded)),
                  color: isPlaced ? const Color(0xFF00E676) : tabColor,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isPlaced
                        ? '${slot.name} active ($placedForSlot placed on Home Screen)'
                        : 'Add ${slot.name} to your Android Home Screen',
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
                    : (slot.isVideoWidget
                        ? Icons.videocam_rounded
                        : Icons.add_to_home_screen_rounded),
                size: 18,
              ),
              label: Text(
                slot.isBirthdayWidget
                    ? 'Add Birthday Widget to Home Screen'
                    : (slot.isVideoWidget
                        ? 'Add Video Widget to Home Screen'
                        : 'Add Photo Widget to Home Screen'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    ]);
  }

  Widget _buildStudioHeaderRow(HomeWidgetSlot slot) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Customize "${slot.name}"',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        TextButton.icon(
          onPressed: () => _promptRenameSlot(slot),
          icon: const Icon(Icons.edit_rounded, size: 15, color: Colors.white70),
          label: const Text(
            'Rename',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ),
      ],
    );
  }

  Widget _buildStudioTabBar(HomeWidgetSlot slot) {
    final accent = homeWidgetColorFromHex(slot.accentColorHex);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF161426),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          for (final entry in const [
            (_WidgetStudioTab.content, 'Content', Icons.collections_rounded),
            (_WidgetStudioTab.look, 'Look & Feel', Icons.palette_rounded),
            (_WidgetStudioTab.behavior, 'Behavior', Icons.tune_rounded),
          ])
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _activeTab = entry.$1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding:
                      const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
                  decoration: BoxDecoration(
                    color: _activeTab == entry.$1
                        ? accent.withValues(alpha: 0.22)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    border: _activeTab == entry.$1
                        ? Border.all(color: accent.withValues(alpha: 0.7))
                        : null,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          entry.$3,
                          size: 15,
                          color: _activeTab == entry.$1
                              ? Colors.white
                              : Colors.grey[400],
                        ),
                        const SizedBox(width: 5),
                        Text(
                          entry.$2,
                          style: TextStyle(
                            color: _activeTab == entry.$1
                                ? Colors.white
                                : Colors.grey[400],
                            fontSize: 12.5,
                            fontWeight: _activeTab == entry.$1
                                ? FontWeight.bold
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildActiveTabBody(
    HomeWidgetConfig config,
    HomeWidgetSlot activeSlot,
  ) {
    switch (_activeTab) {
      case _WidgetStudioTab.content:
        if (activeSlot.isBirthdayWidget) {
          return _buildBirthdayContentTab(activeSlot);
        }
        if (activeSlot.isVideoWidget) {
          return _buildVideoContentTab(activeSlot);
        }
        return _buildPhotoContentTab(activeSlot);
      case _WidgetStudioTab.look:
        return _buildLookTab(activeSlot);
      case _WidgetStudioTab.behavior:
        return _buildBehaviorTab(config, activeSlot);
    }
  }

  // ---------------------------------------------------------------------------
  // TAB 1: CONTENT
  // ---------------------------------------------------------------------------

  Widget _buildPhotoContentTab(HomeWidgetSlot slot) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsScreen.buildSectionTitle('ADD TO ${slot.name.toUpperCase()}'),
        const SizedBox(height: 10),
        SettingsScreen.buildCard([
          SettingsScreen.buildRow(
            icon: Icons.folder_open_rounded,
            iconColor: const Color(0xFF38BDF8),
            title: 'Add Photo from Device',
            subtitle: 'Single or multiple photos stored on this device',
            onTap: _isSyncing ? null : () => _pickLocalPhotos(slot),
          ),
          _rowDivider(),
          SettingsScreen.buildRow(
            icon: Icons.add_photo_alternate_rounded,
            iconColor: const Color(0xFF00E676),
            title: 'Add Photo from Galleries',
            subtitle: 'Pick single or multiple photos from any gallery',
            onTap: _isSyncing ? null : () => _addPhotosFromGallery(slot),
          ),
          _rowDivider(),
          SettingsScreen.buildRow(
            icon: Icons.bookmark_rounded,
            iconColor: const Color(0xFFFFD700),
            title: 'Add a Bookmark',
            subtitle: 'Choose a photo from your saved bookmarks',
            onTap: _isSyncing ? null : () => _addSingleBookmark(slot),
          ),
          _rowDivider(),
          SettingsScreen.buildRow(
            icon: Icons.photo_library_rounded,
            iconColor: tabColor,
            title: 'Add a Whole Single Gallery',
            subtitle: 'Load photos from one Queendom / Group gallery',
            onTap: _isSyncing ? null : () => _pickGroupGallery(slot),
          ),
          _rowDivider(),
          SettingsScreen.buildRow(
            icon: Icons.collections_rounded,
            iconColor: const Color(0xFFA78BFA),
            title: 'Add Whole Multiple Galleries',
            subtitle: 'Combine photos from multiple Queendom galleries',
            onTap: _isSyncing ? null : () => _pickMultipleGroupGalleries(slot),
          ),
        ]),
        if (slot.photos.isNotEmpty) ...[
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SettingsScreen.buildSectionTitle(
                'PHOTOS (${slot.photos.length})',
              ),
              TextButton(
                onPressed: () => HomeWidgetService.instance.clearAll(
                  slotId: slot.slotId,
                ),
                child: const Text(
                  'Clear All',
                  style: TextStyle(color: Colors.redAccent, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _buildPlaylistGrid(slot),
        ],
      ],
    );
  }

  Widget _buildVideoContentTab(HomeWidgetSlot slot) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsScreen.buildSectionTitle(
          'SELECT SINGLE VIDEO FOR ${slot.name.toUpperCase()}',
        ),
        const SizedBox(height: 10),
        SettingsScreen.buildCard([
          SettingsScreen.buildRow(
            icon: Icons.video_file_rounded,
            iconColor: const Color(0xFF38BDF8),
            title: 'Add Single Video from Device',
            subtitle: 'Pick 1 video stored on this device',
            onTap: _isSyncing ? null : () => _pickSingleVideoFromDevice(slot),
          ),
          _rowDivider(),
          SettingsScreen.buildRow(
            icon: Icons.video_library_rounded,
            iconColor: tabColor,
            title: 'Add Single Video from Gallery',
            subtitle: 'Pick 1 video from any Queendom gallery',
            onTap: _isSyncing ? null : () => _pickSingleVideoFromGallery(slot),
          ),
        ]),
        if (slot.photos.isNotEmpty) ...[
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SettingsScreen.buildSectionTitle('SELECTED VIDEO'),
              TextButton(
                onPressed: () => HomeWidgetService.instance.clearAll(
                  slotId: slot.slotId,
                ),
                child: const Text(
                  'Clear Video',
                  style: TextStyle(color: Colors.redAccent, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _buildPlaylistGrid(slot),
        ],
      ],
    );
  }

  Widget _buildBirthdayContentTab(HomeWidgetSlot slot) {
    final filterDesc = switch (slot.birthdayFilter) {
      'selected' =>
        '${slot.selectedBirthdayIds.length} picked celebrant${slot.selectedBirthdayIds.length == 1 ? '' : 's'}',
      'queendom' =>
        slot.selectedQueendomFilter.isNotEmpty
            ? 'Queendom: ${slot.selectedQueendomFilter}'
            : 'Filtered by Queendom',
      'all' => 'All upcoming calendar birthdays',
      _ => 'Filter: ${slot.birthdayFilter}',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsScreen.buildSectionTitle('TODAY BIRTHDAY DISPLAY'),
        const SizedBox(height: 10),
        SettingsScreen.buildCard([
          SettingsScreen.buildRow(
            icon: Icons.cake_rounded,
            iconColor: const Color(0xFFFF4D8D),
            title: 'Refresh Birthdays from Calendar',
            subtitle:
                'Shows today\'s birthday mistress photo, or "No Birthday Today"',
            onTap: _isSyncing ? null : () => _refreshBirthdaySlot(slot),
          ),
          _rowDivider(),
          SettingsScreen.buildRow(
            icon: Icons.filter_alt_rounded,
            iconColor: const Color(0xFFFFD700),
            title: 'Choose Queendom or Celebrants',
            subtitle: filterDesc,
            onTap: _isSyncing ? null : () => _openDynamicBirthdayFilter(slot),
          ),
        ]),
        if (slot.birthdays.isNotEmpty) ...[
          const SizedBox(height: 20),
          SettingsScreen.buildSectionTitle(
            'BIRTHDAY QUEUE (${slot.birthdays.length})',
          ),
          const SizedBox(height: 8),
          SettingsScreen.buildCard([
            for (int i = 0; i < slot.birthdays.length; i++) ...[
              if (i > 0) _rowDivider(indent: 58),
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  selected: i == slot.currentIndex,
                  selectedTileColor: tabColor.withValues(alpha: 0.14),
                  leading: CircleAvatar(
                    radius: 18,
                    backgroundColor: const Color(0xFF282040),
                    backgroundImage:
                        slot.birthdays[i].localAvatarPath.isNotEmpty &&
                                File(slot.birthdays[i].localAvatarPath)
                                    .existsSync()
                            ? FileImage(File(slot.birthdays[i].localAvatarPath))
                            : null,
                    child: slot.birthdays[i].localAvatarPath.isEmpty ||
                            !File(slot.birthdays[i].localAvatarPath)
                                .existsSync()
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
          ]),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // TAB 2: LOOK & FEEL
  // ---------------------------------------------------------------------------

  Widget _buildLookTab(HomeWidgetSlot slot) {
    final accent = homeWidgetColorFromHex(slot.accentColorHex);
    final isDesktop =
        HomeWidgetService.instance.isDesktopPlatform ||
        _nativeStatus.desktopSupported;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsScreen.buildSectionTitle('THEME & ACCENT'),
        const SizedBox(height: 10),
        SettingsScreen.buildCard([
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Frame Style',
                  style: TextStyle(
                    color: Colors.grey[300],
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: HomeWidgetThemePreset.all.map((preset) {
                    final selected = slot.themePreset == preset;
                    return ChoiceChip(
                      label: Text(homeWidgetThemeLabel(preset)),
                      selected: selected,
                      showCheckmark: false,
                      selectedColor: accent.withValues(alpha: 0.24),
                      backgroundColor: const Color(0xFF0F0E17),
                      side: BorderSide(
                        color: selected ? accent : Colors.white12,
                      ),
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : Colors.grey[400],
                        fontSize: 12,
                        fontWeight:
                            selected ? FontWeight.bold : FontWeight.w500,
                      ),
                      onSelected: (_) =>
                          HomeWidgetService.instance.updatePreferences(
                        slotId: slot.slotId,
                        themePreset: preset,
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Text(
                  'Accent & Border Color',
                  style: TextStyle(
                    color: Colors.grey[300],
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final c in _accentSwatches)
                      GestureDetector(
                        onTap: () =>
                            HomeWidgetService.instance.updatePreferences(
                          slotId: slot.slotId,
                          accentColorHex: homeWidgetColorToHex(c),
                        ),
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: c.toARGB32() == accent.toARGB32()
                                  ? Colors.white
                                  : Colors.white24,
                              width: c.toARGB32() == accent.toARGB32()
                                  ? 2.4
                                  : 1,
                            ),
                          ),
                        ),
                      ),
                    ActionChip(
                      avatar: const Icon(
                        Icons.colorize_rounded,
                        size: 15,
                        color: Colors.white,
                      ),
                      label: const Text('Custom'),
                      backgroundColor: const Color(0xFF0F0E17),
                      side: const BorderSide(color: Colors.white24),
                      labelStyle: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                      ),
                      onPressed: () async {
                        final picked =
                            await QueendomColorPicker.showColorPickerDialog(
                          context,
                          currentColor: accent,
                          title: 'Widget Accent Color',
                        );
                        if (picked != null) {
                          await HomeWidgetService.instance.updatePreferences(
                            slotId: slot.slotId,
                            accentColorHex: homeWidgetColorToHex(picked),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ]),
        const SizedBox(height: 18),
        SettingsScreen.buildSectionTitle('LAYOUT & SHAPE'),
        const SizedBox(height: 10),
        SettingsScreen.buildCard([
          if (!slot.isBirthdayWidget) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Image Framing',
                    style: TextStyle(
                      color: Colors.grey[300],
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final opt in const [
                        (HomeWidgetFitMode.cover, 'Fill (Crop)'),
                        (HomeWidgetFitMode.contain, 'Fit Full Image'),
                      ])
                        ChoiceChip(
                          label: Text(opt.$2),
                          selected: slot.fitMode == opt.$1,
                          showCheckmark: false,
                          selectedColor: accent.withValues(alpha: 0.24),
                          backgroundColor: const Color(0xFF0F0E17),
                          side: BorderSide(
                            color: slot.fitMode == opt.$1
                                ? accent
                                : Colors.white12,
                          ),
                          labelStyle: TextStyle(
                            color: slot.fitMode == opt.$1
                                ? Colors.white
                                : Colors.grey[400],
                            fontSize: 12,
                          ),
                          onSelected: (_) =>
                              HomeWidgetService.instance.updatePreferences(
                            slotId: slot.slotId,
                            fitMode: opt.$1,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            _rowDivider(indent: 14),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isDesktop
                      ? 'Desktop Frame Size (${slot.frameWidth.round()}×${slot.frameHeight.round()})'
                      : 'Preview Aspect Ratio (${slot.frameWidth.round()}×${slot.frameHeight.round()})',
                  style: TextStyle(
                    color: Colors.grey[300],
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _sizePresets.map((preset) {
                    final matched =
                        (slot.frameWidth - preset.w).abs() < 2 &&
                        (slot.frameHeight - preset.h).abs() < 2;
                    return ChoiceChip(
                      label: Text(preset.label),
                      selected: matched,
                      showCheckmark: false,
                      selectedColor: accent.withValues(alpha: 0.24),
                      backgroundColor: const Color(0xFF0F0E17),
                      side: BorderSide(
                        color: matched ? accent : Colors.white12,
                      ),
                      labelStyle: TextStyle(
                        color: matched ? Colors.white : Colors.grey[400],
                        fontSize: 11.5,
                      ),
                      onSelected: (_) =>
                          HomeWidgetService.instance.updatePreferences(
                        slotId: slot.slotId,
                        frameWidth: preset.w,
                        frameHeight: preset.h,
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 6),
                _LabeledSlider(
                  label: 'Width',
                  valueText: '${slot.frameWidth.round()} px',
                  value: slot.frameWidth,
                  min: 160,
                  max: 520,
                  accent: accent,
                  onChanged: (v) =>
                      HomeWidgetService.instance.updatePreferences(
                    slotId: slot.slotId,
                    frameWidth: v.roundToDouble(),
                  ),
                ),
                _LabeledSlider(
                  label: 'Height',
                  valueText: '${slot.frameHeight.round()} px',
                  value: slot.frameHeight,
                  min: 160,
                  max: 520,
                  accent: accent,
                  onChanged: (v) =>
                      HomeWidgetService.instance.updatePreferences(
                    slotId: slot.slotId,
                    frameHeight: v.roundToDouble(),
                  ),
                ),
              ],
            ),
          ),
          _rowDivider(indent: 14),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Column(
              children: [
                _LabeledSlider(
                  label: 'Corner Radius',
                  valueText: '${slot.cornerRadius.round()} px',
                  value: slot.cornerRadius,
                  min: 0,
                  max: 36,
                  accent: accent,
                  onChanged: (v) =>
                      HomeWidgetService.instance.updatePreferences(
                    slotId: slot.slotId,
                    cornerRadius: v.roundToDouble(),
                  ),
                ),
                _LabeledSlider(
                  label: 'Border Width',
                  valueText: slot.borderWidth <= 0.05
                      ? 'Off'
                      : '${slot.borderWidth.toStringAsFixed(1)} px',
                  value: slot.borderWidth,
                  min: 0,
                  max: 3.5,
                  accent: accent,
                  onChanged: (v) =>
                      HomeWidgetService.instance.updatePreferences(
                    slotId: slot.slotId,
                    borderWidth: (v * 10).round() / 10.0,
                  ),
                ),
                _LabeledSlider(
                  label: 'Background Opacity',
                  valueText: '${(slot.backgroundOpacity * 100).round()}%',
                  value: slot.backgroundOpacity,
                  min: 0.25,
                  max: 1.0,
                  accent: accent,
                  onChanged: (v) =>
                      HomeWidgetService.instance.updatePreferences(
                    slotId: slot.slotId,
                    backgroundOpacity: (v * 20).round() / 20.0,
                  ),
                ),
              ],
            ),
          ),
        ]),
        const SizedBox(height: 18),
        SettingsScreen.buildSectionTitle('VISIBLE OVERLAYS'),
        const SizedBox(height: 10),
        SettingsScreen.buildCard([
          _cardSwitchRow(
            value: slot.showTitle,
            title: slot.isBirthdayWidget
                ? 'Show Widget Header'
                : 'Show Photo Caption',
            subtitle: 'Display label or source title on ${slot.name}',
            onChanged: (v) => HomeWidgetService.instance.updatePreferences(
              slotId: slot.slotId,
              showTitle: v,
            ),
          ),
          _rowDivider(indent: 14),
          _cardSwitchRow(
            value: slot.showCounter,
            title: 'Show Item Counter',
            subtitle: 'Show "1 / N" position when playlist has multiple items',
            onChanged: (v) => HomeWidgetService.instance.updatePreferences(
              slotId: slot.slotId,
              showCounter: v,
            ),
          ),
          _rowDivider(indent: 14),
          _cardSwitchRow(
            value: slot.showControls,
            title: 'Show Prev / Shuffle / Next Buttons',
            subtitle: 'Turn off for a clean minimal photo frame',
            onChanged: (v) => HomeWidgetService.instance.updatePreferences(
              slotId: slot.slotId,
              showControls: v,
            ),
          ),
          if (!slot.isBirthdayWidget) ...[
            _rowDivider(indent: 14),
            _cardSwitchRow(
              value: slot.showVideoBadge,
              title: 'Show Video Badge',
              subtitle: 'Display ▶ VIDEO pill on video items',
              onChanged: (v) => HomeWidgetService.instance.updatePreferences(
                slotId: slot.slotId,
                showVideoBadge: v,
              ),
            ),
          ],
        ]),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // TAB 3: BEHAVIOR & INDEPENDENCE
  // ---------------------------------------------------------------------------

  Widget _buildBehaviorTab(HomeWidgetConfig config, HomeWidgetSlot slot) {
    final accent = homeWidgetColorFromHex(slot.accentColorHex);
    final matchesPreset =
        _intervalPresets.any((p) => p.$1 == slot.intervalSeconds);
    final placedAndroidIds = _nativeStatus.appWidgetIdsForSlot(
      slot.slotId,
      birthday: slot.isBirthdayWidget,
      video: slot.isVideoWidget,
    );
    final allCompatibleAndroidIds = (slot.isBirthdayWidget
            ? _nativeStatus.birthdayBindings
            : (slot.isVideoWidget
                ? _nativeStatus.videoBindings
                : _nativeStatus.bindings))
        .keys
        .toList()
      ..sort();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsScreen.buildSectionTitle('AUTO-ROTATION & ORDER'),
        const SizedBox(height: 10),
        SettingsScreen.buildCard([
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Slide Timer',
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
                  children: [
                    for (final opt in _intervalPresets)
                      ChoiceChip(
                        label: Text(opt.$2),
                        selected: slot.intervalSeconds == opt.$1,
                        showCheckmark: false,
                        selectedColor: accent.withValues(alpha: 0.25),
                        backgroundColor: const Color(0xFF0F0E17),
                        side: BorderSide(
                          color: slot.intervalSeconds == opt.$1
                              ? accent
                              : Colors.white12,
                        ),
                        labelStyle: TextStyle(
                          color: slot.intervalSeconds == opt.$1
                              ? Colors.white
                              : Colors.grey[400],
                          fontSize: 12,
                          fontWeight: slot.intervalSeconds == opt.$1
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                        onSelected: (_) =>
                            HomeWidgetService.instance.updatePreferences(
                          slotId: slot.slotId,
                          intervalSeconds: opt.$1,
                        ),
                      ),
                    ActionChip(
                      avatar: Icon(
                        Icons.tune_rounded,
                        size: 14,
                        color: !matchesPreset ? accent : Colors.white70,
                      ),
                      label: Text(
                        !matchesPreset
                            ? formatWidgetIntervalLabel(slot.intervalSeconds)
                            : 'Custom...',
                      ),
                      backgroundColor: !matchesPreset
                          ? accent.withValues(alpha: 0.22)
                          : const Color(0xFF0F0E17),
                      side: BorderSide(
                        color: !matchesPreset ? accent : Colors.white24,
                      ),
                      labelStyle: TextStyle(
                        color: !matchesPreset ? Colors.white : Colors.grey[300],
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      onPressed: () async {
                        final customSec = await showCustomIntervalDialog(
                          context,
                          currentSeconds: slot.intervalSeconds,
                        );
                        if (customSec != null) {
                          await HomeWidgetService.instance.updatePreferences(
                            slotId: slot.slotId,
                            intervalSeconds: customSec,
                          );
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          _rowDivider(indent: 14),
          _cardSwitchRow(
            value: slot.shuffleOrder,
            title: 'Shuffle Rotation Order',
            subtitle: 'Pick a random item instead of sequential order',
            onChanged: (v) => HomeWidgetService.instance.updatePreferences(
              slotId: slot.slotId,
              shuffleOrder: v,
            ),
          ),
        ]),
        const SizedBox(height: 18),
        SettingsScreen.buildSectionTitle('TAP / CLICK ACTION'),
        const SizedBox(height: 10),
        SettingsScreen.buildCard([
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'When tapping ${slot.name} on your home screen or desktop',
                  style: TextStyle(color: Colors.grey[400], fontSize: 12),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: HomeWidgetTapAction.all.map((action) {
                    final selected = slot.tapAction == action;
                    return ChoiceChip(
                      label: Text(widgetTapActionLabel(action)),
                      selected: selected,
                      showCheckmark: false,
                      selectedColor: accent.withValues(alpha: 0.25),
                      backgroundColor: const Color(0xFF0F0E17),
                      side: BorderSide(
                        color: selected ? accent : Colors.white12,
                      ),
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : Colors.grey[400],
                        fontSize: 12,
                        fontWeight:
                            selected ? FontWeight.bold : FontWeight.w500,
                      ),
                      onSelected: (_) =>
                          HomeWidgetService.instance.updatePreferences(
                        slotId: slot.slotId,
                        tapAction: action,
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ]),
        const SizedBox(height: 18),
        SettingsScreen.buildSectionTitle('INDEPENDENCE & DEVICE SYNC'),
        const SizedBox(height: 10),
        SettingsScreen.buildCard([
          _cardSwitchRow(
            value: slot.syncToCloud,
            activeColor: const Color(0xFF38BDF8),
            title: 'Sync This Widget Across Devices',
            subtitle: slot.syncToCloud
                ? 'Playlist, theme & settings sync to your signed-in devices (current slide stays independent)'
                : 'Local-only on this device — completely isolated from other devices',
            onChanged: (v) => HomeWidgetService.instance.updatePreferences(
              slotId: slot.slotId,
              syncToCloud: v,
            ),
          ),
          _rowDivider(indent: 14),
          SettingsScreen.buildRow(
            icon: Icons.cloud_sync_rounded,
            iconColor: const Color(0xFF38BDF8),
            title: _isCloudSyncing
                ? 'Syncing Cloud Widget...'
                : 'Sync Across Devices Now',
            subtitle:
                '${config.effectiveSlots.where((s) => s.syncToCloud).length} cloud-synced • ${config.effectiveSlots.where((s) => !s.syncToCloud).length} local-only',
            onTap: _isCloudSyncing ? null : _syncCloudNow,
          ),
          _rowDivider(indent: 14),
          SettingsScreen.buildRow(
            icon: Icons.copy_rounded,
            iconColor: const Color(0xFFFFD700),
            title: 'Duplicate Widget',
            subtitle: 'Clone "${slot.name}" as a separate independent widget',
            onTap: () async {
              final cloned =
                  await HomeWidgetService.instance.duplicateWidgetSlot(
                slot.slotId,
              );
              if (mounted && cloned != null) {
                AppSnackBar.success(
                  context,
                  'Created "${cloned.name}".',
                );
              }
            },
          ),
        ]),
        if (allCompatibleAndroidIds.isNotEmpty) ...[
          const SizedBox(height: 18),
          SettingsScreen.buildSectionTitle('ANDROID HOME SCREEN BINDINGS'),
          const SizedBox(height: 10),
          SettingsScreen.buildCard([
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
              child: Text(
                placedAndroidIds.isEmpty
                    ? 'Tap an active launcher widget below to assign it to "${slot.name}":'
                    : 'Reassign which slot each placed Android Home Screen widget displays:',
                style: TextStyle(color: Colors.grey[400], fontSize: 11.5),
              ),
            ),
            for (final appWidgetId in allCompatibleAndroidIds) ...[
              _rowDivider(indent: 14),
              Builder(
                builder: (_) {
                  final map = slot.isBirthdayWidget
                      ? _nativeStatus.birthdayBindings
                      : (slot.isVideoWidget
                          ? _nativeStatus.videoBindings
                          : _nativeStatus.bindings);
                  final currentSlotId = map[appWidgetId] ?? '';
                  final matchingSlots = config.effectiveSlots
                      .where((s) => s.kind == slot.kind)
                      .toList();
                  return Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      leading: Icon(
                        Icons.widgets_outlined,
                        color: currentSlotId == slot.slotId
                            ? const Color(0xFF00E676)
                            : Colors.white54,
                      ),
                      title: Text(
                        'Home Widget #$appWidgetId',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: DropdownButton<String>(
                        value: matchingSlots.any((s) => s.slotId == currentSlotId)
                            ? currentSlotId
                            : matchingSlots.first.slotId,
                        dropdownColor: const Color(0xFF1D1A30),
                        underline: const SizedBox.shrink(),
                        style:
                            const TextStyle(color: Colors.white, fontSize: 12),
                        items: matchingSlots
                            .map(
                              (s) => DropdownMenuItem(
                                value: s.slotId,
                                child: Text(s.name),
                              ),
                            )
                            .toList(),
                        onChanged: (nextId) async {
                          if (nextId == null) return;
                          await HomeWidgetService.instance.bindAndroidAppWidget(
                            appWidgetId: appWidgetId,
                            slotId: nextId,
                            isBirthday: slot.isBirthdayWidget,
                            isVideo: slot.isVideoWidget,
                          );
                          final st = await HomeWidgetService.instance
                              .getNativeStatus();
                          if (mounted) setState(() => _nativeStatus = st);
                        },
                      ),
                    ),
                  );
                },
              ),
            ],
          ]),
        ],
      ],
    );
  }

  Widget _buildPlaylistGrid(HomeWidgetSlot slot) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = DesktopLayout.isWideViewport(context, minWidth: 720)
            ? DesktopLayout.gridColumnsForWidth(
                constraints.maxWidth,
                targetTileWidth: 140,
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
                          child: const Text(
                            '▶ VID',
                            style: TextStyle(
                              color: Color(0xFFFFD700),
                              fontSize: 8.5,
                              fontWeight: FontWeight.bold,
                            ),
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

  Widget _cardSwitchRow({
    required bool value,
    required String title,
    required String subtitle,
    required ValueChanged<bool> onChanged,
    Color activeColor = tabColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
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
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(color: Colors.grey[400], fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch(
            value: value,
            activeTrackColor: activeColor.withValues(alpha: 0.55),
            activeThumbColor: activeColor,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _rowDivider({double indent = 62}) {
    return Divider(
      height: 1,
      indent: indent,
      endIndent: 14,
      color: Colors.white.withValues(alpha: 0.07),
    );
  }
}

class _SlotLabelCol extends StatelessWidget {
  final HomeWidgetSlot slot;
  final String countLabel;
  final bool selected;

  const _SlotLabelCol({
    required this.slot,
    required this.countLabel,
    required this.selected,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          slot.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.bold : FontWeight.w600,
          ),
        ),
        Text(
          '$countLabel • ${slot.syncToCloud ? 'Synced' : 'Local'}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: selected ? const Color(0xFFFFD700) : Colors.grey[400],
            fontSize: 10.5,
          ),
        ),
      ],
    );
  }
}

class _MiniMetaBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;

  const _MiniMetaBadge({
    required this.icon,
    required this.color,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF161426),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _LabeledSlider extends StatelessWidget {
  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final Color accent;
  final ValueChanged<double> onChanged;

  const _LabeledSlider({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.accent,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(color: Colors.grey[300], fontSize: 12),
            ),
            Text(
              valueText,
              style: TextStyle(
                color: accent,
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: accent,
            inactiveTrackColor: Colors.white12,
            thumbColor: accent,
            overlayColor: accent.withValues(alpha: 0.18),
            trackHeight: 2.5,
          ),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
