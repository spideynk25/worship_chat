import 'dart:async';
import 'dart:developer';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gallery_saver_plus/gallery_saver.dart';
import 'package:path_provider/path_provider.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';
import 'package:video_player/video_player.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/chat_video_loader.dart';
import 'package:worship_chat/common/utils/google_lens_service.dart';
import 'package:worship_chat/common/utils/home_widget_service.dart';
import 'package:worship_chat/common/utils/image_print_service.dart';
import 'package:worship_chat/common/utils/social_media_link_extractor.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/desktop_layout.dart';
import 'package:worship_chat/common/widgets/desktop_shortcuts.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';
import 'package:worship_chat/common/widgets/loader.dart';
import 'package:worship_chat/common/widgets/photo_text_remover_sheet.dart';
import 'package:worship_chat/common/widgets/set_as_profile_pic_sheet.dart';
import 'package:worship_chat/common/widgets/social_link_import_sheet.dart';
import 'package:worship_chat/common/widgets/wallpaper_widget_sheet.dart';
import 'package:worship_chat/features/auth/controller/auth_controller.dart';
import 'package:worship_chat/features/bookmark/controller/bookmark_controller.dart';
import 'package:worship_chat/features/bookmark/widgets/save_to_collection_sheet.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/features/group/controller/group_gallery_controller.dart';
import 'package:worship_chat/features/group/screens/duplicate_finder_screen.dart';
import 'package:worship_chat/features/group/screens/slide_show_screen.dart';
import 'package:worship_chat/features/group/services/desktop_media_intake_service.dart';
import 'package:worship_chat/features/group/services/duplicate_detection_service.dart';
import 'package:worship_chat/features/group/utils/queendom_emblem_helper.dart';
import 'package:worship_chat/features/group/utils/queendom_group_helper.dart';
import 'package:worship_chat/features/chat/widgets/forward_message_sheet.dart';
import 'package:worship_chat/features/group/services/gallery_media_service.dart';
import 'package:worship_chat/features/group/widgets/gallery_navigation_controls.dart';
import 'package:worship_chat/features/group/widgets/multi_gallery_shuffle_sheet.dart';
import 'package:worship_chat/features/home/screens/home_screen.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_gallery_image.dart';

// ─────────────────────────────────────────────────────────────────────────────
// GroupGalleryScreen
// ─────────────────────────────────────────────────────────────────────────────

class GroupGalleryScreen extends ConsumerStatefulWidget {
  final String groupId;
  final String groupName;
  final Color accentColor;
  final GroupModel? initialGroup;

  const GroupGalleryScreen({
    super.key,
    required this.groupId,
    required this.groupName,
    required this.accentColor,
    this.initialGroup,
  });

  @override
  ConsumerState<GroupGalleryScreen> createState() => _GroupGalleryScreenState();
}

class _GroupGalleryScreenState extends ConsumerState<GroupGalleryScreen>
    with TickerProviderStateMixin {
  final ValueNotifier<bool> _isUploadingNotifier = ValueNotifier(false);
  final ValueNotifier<int> _uploadedCountNotifier = ValueNotifier(0);
  final ValueNotifier<int> _totalToUploadNotifier = ValueNotifier(0);
  final ValueNotifier<String?> _intakeStatusNotifier = ValueNotifier(null);

  List<GroupGalleryImage>? _shuffledImages;
  List<GroupGalleryImage> _currentGalleryImages = [];
  bool _isShuffled = false;
  GroupModel? _group;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
      _groupDocSubscription;
  bool _isOpeningEditGroup = false;
  bool _isDragHovering = false;
  bool _isProcessingIntake = false;
  bool _acquiredDesktopIntake = false;
  bool _isWidgetSelectMode = false;
  bool _isAddingSelectionToWidget = false;
  final Set<String> _selectedWidgetMediaIds = {};
  StreamSubscription<bool>? _dragHoverSubscription;
  StreamSubscription<List<String>>? _droppedPathsSubscription;
  StreamSubscription<void>? _pasteTriggerSubscription;
  DateTime? _lastShortcutPasteAt;

  late TabController _tabController;
  late final AnimationController _fabAnimController;
  late final Animation<double> _fabScaleAnim;
  GroupGalleryController? _lastGalleryController;
  Stream<List<GroupGalleryImage>>? _galleryStream;

  String get _displayGroupName {
    final liveName = _group?.nameWithPosition.trim() ?? '';
    return liveName.isNotEmpty ? liveName : widget.groupName;
  }

  Color get _accent {
    final hsl = HSLColor.fromColor(widget.accentColor);
    return hsl.lightness < 0.25
        ? hsl.withLightness(0.55).withSaturation(0.7).toColor()
        : widget.accentColor;
  }

  @override
  void initState() {
    super.initState();
    _group = widget.initialGroup;
    try {
      _groupDocSubscription = FirebaseFirestore.instance
          .collection('groups')
          .doc(widget.groupId)
          .snapshots()
          .listen((doc) {
        if (!mounted || !doc.exists || doc.data() == null) return;
        setState(() {
          _group = GroupModel.fromMap({
            ...doc.data()!,
            'groupId': doc.id,
          });
        });
      });
    } catch (_) {
      // Skip Firestore group stream when Firebase is not initialized (e.g. widget tests).
    }
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    _fabAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _fabScaleAnim = CurvedAnimation(
      parent: _fabAnimController,
      curve: Curves.elasticOut,
    );
    _fabAnimController.forward();
    if (_group == null) {
      Future.microtask(() async {
        final resolved = await _resolveGroupForEdit();
        if (mounted && _group == null && resolved != null) {
          setState(() => _group = resolved);
        }
      });
    }
    if (AppCapabilities.current.isDesktop) {
      _setupDesktopMediaIntake();
    }
  }

  void _setupDesktopMediaIntake() {
    final intake = DesktopMediaIntakeService.instance;
    _acquiredDesktopIntake = true;
    intake.acquireNativePaste();
    _dragHoverSubscription = intake.dragHoverStream.listen((hovering) {
      if (!mounted) return;
      final isActive = hovering && _isCurrentRoute;
      if (_isDragHovering != isActive) {
        setState(() => _isDragHovering = isActive);
      }
    });
    _droppedPathsSubscription = intake.droppedPathsStream.listen((paths) {
      if (!mounted || !_isCurrentRoute) return;
      if (_isDragHovering) {
        setState(() => _isDragHovering = false);
      }
      _handleDesktopMediaPaths(paths, fromDrop: true);
    });
    _pasteTriggerSubscription = intake.pasteTriggerStream.listen((_) {
      if (!mounted || !_isCurrentRoute) return;
      _handleDesktopPaste(isShortcut: true);
    });
  }

  @override
  void dispose() {
    _dragHoverSubscription?.cancel();
    _droppedPathsSubscription?.cancel();
    _pasteTriggerSubscription?.cancel();
    if (_acquiredDesktopIntake) {
      DesktopMediaIntakeService.instance.releaseNativePaste();
    }
    _groupDocSubscription?.cancel();
    _tabController.dispose();
    _fabAnimController.dispose();
    _isUploadingNotifier.dispose();
    _uploadedCountNotifier.dispose();
    _totalToUploadNotifier.dispose();
    _intakeStatusNotifier.dispose();
    super.dispose();
  }

  bool get _isCurrentRoute => ModalRoute.of(context)?.isCurrent ?? true;

  bool _isEditableTextFocused() {
    final focusCtx = FocusManager.instance.primaryFocus?.context;
    if (focusCtx == null) return false;
    if (focusCtx.widget is EditableText) return true;
    return focusCtx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  Future<GroupModel?> _resolveGroupForEdit({bool preferFresh = false}) async {
    if (!preferFresh && _group != null) return _group;

    try {
      final controller = ref.read(groupControllerProvider);
      for (final key in const ['groups_all', 'groups_pooja', 'groups_rashmika']) {
        for (final cached in controller.getCachedGroups(key)) {
          if (cached.groupId == widget.groupId) {
            if (!preferFresh) return cached;
            _group = cached;
          }
        }
      }
    } catch (_) {}

    try {
      final doc = await FirebaseFirestore.instance
          .collection('groups')
          .doc(widget.groupId)
          .get();
      if (doc.exists && doc.data() != null) {
        return GroupModel.fromMap({
          ...doc.data()!,
          'groupId': doc.id,
        });
      }
    } catch (e) {
      log('Error resolving group for edit: $e');
    }

    return _group;
  }

  Future<void> _openEditGroup() async {
    if (_isOpeningEditGroup) return;
    setState(() => _isOpeningEditGroup = true);
    try {
      final group = await _resolveGroupForEdit();
      if (!mounted) return;
      if (group == null) {
        _snack('Unable to load group details for editing.');
        return;
      }
      _group = group;
      await openEditGroupScreen(context, group: group);
      if (!mounted) return;
      final refreshed = await _resolveGroupForEdit(preferFresh: true);
      if (mounted && refreshed != null) {
        setState(() => _group = refreshed);
      }
    } finally {
      if (mounted) {
        setState(() => _isOpeningEditGroup = false);
      }
    }
  }

  // ── Shuffle ───────────────────────────────────────────────────────────────

  void _shuffleImages(List<GroupGalleryImage> original) {
    final shuffled = List.of(original)..shuffle();
    setState(() {
      _shuffledImages = shuffled;
      _isShuffled = true;
    });
  }

  void _restoreOrder() {
    setState(() {
      _shuffledImages = null;
      _isShuffled = false;
    });
  }

  void _handleBack() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          settings: const RouteSettings(name: HomeScreen.routeName),
          builder: (_) => const HomeScreen(),
        ),
      );
    }
  }

  // ── Upload ────────────────────────────────────────────────────────────────

  Future<List<File>?> _filterDuplicateImagesIfNeeded(List<File> files) async {
    if (files.isEmpty || _currentGalleryImages.isEmpty) {
      return files;
    }

    final duplicateFiles =
        await DuplicateDetectionService.findDuplicatesForLocalFiles(
      files: files,
      existingImages: _currentGalleryImages,
    );

    if (duplicateFiles.isEmpty || !mounted) {
      return files;
    }

    final skipDuplicates = await showDialog<bool>(
      context: context,
      builder: (ctx) => AiAlertDialog(
        backgroundColor: const Color(0xFF1B1827),
        accentColor: Colors.orangeAccent,
        badgeIcon: Icons.copy_rounded,
        title: const Row(
          children: [
            Icon(Icons.copy_rounded, color: Colors.orangeAccent, size: 20),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Duplicate Photos Detected',
                style: TextStyle(fontSize: 16),
              ),
            ),
          ],
        ),
        content: Text(
          '${duplicateFiles.length} of the ${files.length} selected photos appear to already exist in this gallery.\n\nWould you like to skip uploading them?',
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Upload All', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: _accent,
              foregroundColor: Colors.white,
            ),
            child: const Text('Skip Duplicates'),
          ),
        ],
      ),
    );

    if (!mounted) return null;
    if (skipDuplicates == true) {
      final dupPaths = duplicateFiles.map((f) => f.path).toSet();
      final filtered =
          files.where((f) => !dupPaths.contains(f.path)).toList();
      if (filtered.isEmpty) {
        _snack('All selected photos were duplicates and skipped.');
        return null;
      }
      return filtered;
    }
    return files;
  }

  Future<void> _handleDesktopPaste({bool isShortcut = false}) async {
    if (!mounted || !_isCurrentRoute || _isEditableTextFocused()) return;
    final now = DateTime.now();
    if (_isProcessingIntake) return;
    if (isShortcut &&
        _lastShortcutPasteAt != null &&
        now.difference(_lastShortcutPasteAt!).inMilliseconds < 80) {
      return;
    }
    if (isShortcut) {
      _lastShortcutPasteAt = now;
    }

    if (_isUploadingNotifier.value) {
      _snack('An upload is already in progress.');
      return;
    }

    _isProcessingIntake = true;
    _intakeStatusNotifier.value = 'Reading clipboard...';
    try {
      final paths =
          await DesktopMediaIntakeService.instance.readClipboardMediaPaths();
      if (!mounted) return;
      if (paths.isEmpty) {
        String? clipboardUrl;
        try {
          final textData = await Clipboard.getData(Clipboard.kTextPlain);
          clipboardUrl =
              SocialMediaLinkExtractor.extractFirstUrlFromText(textData?.text);
        } catch (_) {}
        _intakeStatusNotifier.value = null;
        if (!mounted) return;
        if (clipboardUrl != null) {
          _openImportFromLinkSheet(initialUrl: clipboardUrl);
          return;
        }
        _snack('Clipboard does not contain an image, video, or media link.');
        return;
      }
      await _processDesktopMediaPaths(paths, fromDrop: false);
    } finally {
      _intakeStatusNotifier.value = null;
      _isProcessingIntake = false;
    }
  }

  Future<void> _handleDesktopMediaPaths(
    List<String> rawPaths, {
    required bool fromDrop,
  }) async {
    if (!mounted || !_isCurrentRoute) return;
    if (_isProcessingIntake) return;
    if (_isUploadingNotifier.value) {
      _snack('An upload is already in progress.');
      return;
    }

    _isProcessingIntake = true;
    try {
      await _processDesktopMediaPaths(rawPaths, fromDrop: fromDrop);
    } finally {
      _intakeStatusNotifier.value = null;
      _isProcessingIntake = false;
    }
  }

  Future<void> _processDesktopMediaPaths(
    List<String> rawPaths, {
    required bool fromDrop,
  }) async {
    _intakeStatusNotifier.value =
        fromDrop ? 'Preparing dropped media...' : 'Preparing pasted media...';
    final batch =
        await DesktopMediaIntakeService.instance.classifyPaths(rawPaths);
    if (!mounted) return;
    if (batch.isEmpty) {
      _intakeStatusNotifier.value = null;
      _snack(
        fromDrop
            ? 'No supported photos or videos found in dropped files.'
            : 'Clipboard does not contain an image or video.',
      );
      return;
    }

    var imagesToUpload = batch.imageFiles;
    if (imagesToUpload.isNotEmpty) {
      final filtered = await _filterDuplicateImagesIfNeeded(imagesToUpload);
      if (!mounted) return;
      if (filtered == null) {
        if (batch.videoFiles.isEmpty) return;
        imagesToUpload = const [];
      } else {
        imagesToUpload = filtered;
      }
    }

    _intakeStatusNotifier.value = null;
    if (imagesToUpload.isEmpty && batch.videoFiles.isEmpty) return;

    _showMediaUploadBatchSheet(
      imageFiles: imagesToUpload,
      videoFiles: batch.videoFiles,
      unsupportedCount: batch.unsupportedCount,
    );
  }

  Future<void> _pickImages() async {
    try {
      final selected = await GalleryMediaService().pickImages();
      if (selected.isEmpty) return;
      final filtered = await _filterDuplicateImagesIfNeeded(selected);
      if (!mounted || filtered == null || filtered.isEmpty) return;

      _showUploadSheet(filtered);
    } catch (e) {
      log('image picker error: $e');
      _snack('Could not open gallery.');
    }
  }

  void _showUploadSheet(List<File> files) {
    _showMediaUploadBatchSheet(imageFiles: files, videoFiles: const []);
  }

  Future<void> _pickVideos() async {
    try {
      final files = await GalleryMediaService().pickVideos();
      if (files.isEmpty) return;
      _showVideoUploadSheet(files);
    } catch (e) {
      log('video picker error: $e');
      _snack('Could not open video picker.');
    }
  }

  void _showVideoUploadSheet(List<File> files) {
    _showMediaUploadBatchSheet(imageFiles: const [], videoFiles: files);
  }

  void _showMediaUploadBatchSheet({
    required List<File> imageFiles,
    required List<File> videoFiles,
    int unsupportedCount = 0,
  }) {
    if (imageFiles.isEmpty && videoFiles.isEmpty) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _UploadSheet(
        imageFiles: imageFiles,
        videoFiles: videoFiles,
        unsupportedCount: unsupportedCount,
        accentColor: _accent,
        onConfirm: () => _startMediaUploadBatch(
          imageFiles: imageFiles,
          videoFiles: videoFiles,
        ),
        onCancel: () {},
      ),
    );
  }

  Future<void> _startMediaUploadBatch({
    required List<File> imageFiles,
    required List<File> videoFiles,
  }) async {
    if (imageFiles.isEmpty && videoFiles.isEmpty) return;
    final galleryController = ref.read(groupGalleryControllerProvider);
    final userData = await ref.read(userDataAuthProvider.future);
    if (!mounted || userData == null) return;

    final totalCount = imageFiles.length + videoFiles.length;
    final uploaderName = userData.name ?? 'Unknown';
    _isUploadingNotifier.value = true;
    _uploadedCountNotifier.value = 0;
    _totalToUploadNotifier.value = totalCount;
    AiLiveTaskController.instance.setNextTaskTarget(_displayGroupName);

    int uploadedImages = 0;
    int uploadedVideos = 0;
    try {
      if (imageFiles.isNotEmpty) {
        uploadedImages = await galleryController.uploadImages(
          groupId: widget.groupId,
          imageFiles: imageFiles,
          uploaderName: uploaderName,
          caption: null,
          onProgress: (uploaded, _) {
            _uploadedCountNotifier.value = uploaded;
          },
        );
      }

      if (mounted && videoFiles.isNotEmpty) {
        if (imageFiles.isEmpty && _tabController.index != 1) {
          _tabController.animateTo(1);
        }
        uploadedVideos = await galleryController.uploadVideos(
          groupId: widget.groupId,
          videoFiles: videoFiles,
          uploaderName: uploaderName,
          caption: null,
          onProgress: (uploaded, _) {
            _uploadedCountNotifier.value = imageFiles.length + uploaded;
          },
        );
      }
    } finally {
      if (mounted) {
        _isUploadingNotifier.value = false;
      }
    }

    if (!mounted) return;
    final totalUploaded = uploadedImages + uploadedVideos;
    if (totalUploaded <= 0) {
      _snack(
        videoFiles.isNotEmpty && imageFiles.isEmpty
            ? '⚠️ Video upload failed.'
            : '⚠️ Upload failed.',
      );
    } else if (uploadedImages > 0 && uploadedVideos > 0) {
      _snack(
        '✅ $uploadedImages photo${uploadedImages == 1 ? '' : 's'} & $uploadedVideos video${uploadedVideos == 1 ? '' : 's'} uploaded!',
      );
    } else if (uploadedVideos > 0) {
      _snack('✅ $uploadedVideos video${uploadedVideos == 1 ? '' : 's'} uploaded!');
    } else {
      _snack('✅ $uploadedImages images uploaded!');
    }
  }

  void _openImportFromLinkSheet({String? initialUrl}) {
    if (_isUploadingNotifier.value) {
      _snack('An upload is already in progress.');
      return;
    }
    SocialLinkImportSheet.show(
      context,
      accentColor: _accent,
      groupName: _displayGroupName,
      initialUrl: initialUrl,
      onImportConfirmed: _startExtractedLinkUpload,
    );
  }

  Future<void> _startExtractedLinkUpload(
    List<ExtractedMediaItem> selectedItems,
    String? caption,
  ) async {
    if (selectedItems.isEmpty || !mounted) return;
    final galleryController = ref.read(groupGalleryControllerProvider);
    final userData = await ref.read(userDataAuthProvider.future);
    if (!mounted || userData == null) return;

    _isUploadingNotifier.value = true;
    _uploadedCountNotifier.value = 0;
    _totalToUploadNotifier.value = selectedItems.length;
    if (AppCapabilities.current.isDesktop) {
      _intakeStatusNotifier.value = 'Uploading extracted media...';
    }
    AiLiveTaskController.instance.setNextTaskTarget(_displayGroupName);

    ({int photosUploaded, int videosUploaded}) result =
        (photosUploaded: 0, videosUploaded: 0);
    try {
      result = await galleryController.uploadExtractedMedia(
        groupId: widget.groupId,
        items: selectedItems,
        uploaderName: userData.name ?? 'Unknown',
        caption: caption,
        onPhase: (phase) {
          if (mounted && AppCapabilities.current.isDesktop) {
            _intakeStatusNotifier.value = phase;
          }
        },
        onProgress: (done, total) {
          _uploadedCountNotifier.value = done;
          _totalToUploadNotifier.value = total;
        },
      );
    } finally {
      if (mounted) {
        _isUploadingNotifier.value = false;
        _intakeStatusNotifier.value = null;
      }
    }

    if (!mounted) return;
    final totalUploaded = result.photosUploaded + result.videosUploaded;
    if (totalUploaded <= 0) {
      _snack('⚠️ Could not upload extracted media to Cloudinary.');
      return;
    }
    if (result.photosUploaded > 0 && result.videosUploaded > 0) {
      _snack(
        '✅ Imported ${result.photosUploaded} photo(s) & ${result.videosUploaded} video(s) via Cloudinary!',
      );
    } else if (result.videosUploaded > 0) {
      if (_tabController.index != 1) _tabController.animateTo(1);
      _snack(
        '✅ Imported ${result.videosUploaded} video${result.videosUploaded == 1 ? '' : 's'} via Cloudinary!',
      );
    } else {
      _snack(
        '✅ Imported ${result.photosUploaded} photo${result.photosUploaded == 1 ? '' : 's'} via Cloudinary!',
      );
    }
  }

  bool _isDownloadingZip = false;

  void _startSlideshow(List<GroupGalleryImage> images) {
    final photos = images.where((m) => m.isImage).toList();
    final activeImages = _isShuffled && _shuffledImages != null
        ? _shuffledImages!.where((m) => m.isImage).toList()
        : photos;
    if (activeImages.isEmpty) {
      _snack('No photos available for slideshow');
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SlideshowScreen(
          images: activeImages,
          initialIndex: 0,
          accentColor: _accent,
          groupName: _displayGroupName,
        ),
      ),
    );
  }

  void _showDownloadZipDialog(List<GroupGalleryImage> images) {
    if (images.isEmpty) return;
    showDialog(
      context: context,
      builder: (ctx) => AiAlertDialog(
        backgroundColor: const Color(0xFF1E1A2E),
        accentColor: _accent,
        badgeIcon: Icons.downloading_rounded,
        title: const Text(
          'Download Gallery',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Download all ${images.length} photos from $_displayGroupName as a ZIP archive?',
              style: const TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 8),
            const Text(
              'Includes original high-quality photos',
              style: TextStyle(color: Colors.white38, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _downloadAllAsZip(images);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: _accent,
              foregroundColor: Colors.white,
            ),
            child: const Text('Download ZIP'),
          ),
        ],
      ),
    );
  }

  Future<void> _downloadAllAsZip(List<GroupGalleryImage> images) async {
    if (_isDownloadingZip || images.isEmpty) return;
    setState(() => _isDownloadingZip = true);
    AiLiveTaskController.instance.setNextTaskTarget(_displayGroupName);
    AppSnackBar.liveProgress(context);

    try {
      final result = await GalleryMediaService().downloadGalleryAsZip(
        groupName: _displayGroupName,
        images: images,
      );

      if (!mounted) return;
      if (result.status == GalleryZipStatus.saved) {
        _snack('✅ ZIP saved to ${result.displayLocation ?? "Downloads"}!');
      } else if (result.status == GalleryZipStatus.cancelled) {
        _snack('ZIP download cancelled');
      } else {
        _snack('⚠️ ${result.errorMessage ?? "Failed to download ZIP"}');
      }
    } catch (e) {
      log('Error downloading ZIP: $e');
      if (mounted) _snack('⚠️ ZIP download error: $e');
    } finally {
      if (mounted) setState(() => _isDownloadingZip = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    AppSnackBar.show(context, message: msg);
  }

  void _toggleWidgetSelectMode() {
    setState(() {
      _isWidgetSelectMode = !_isWidgetSelectMode;
      _selectedWidgetMediaIds.clear();
    });
  }

  void _toggleWidgetMediaItem(String imageId) {
    setState(() {
      if (_selectedWidgetMediaIds.contains(imageId)) {
        _selectedWidgetMediaIds.remove(imageId);
      } else {
        _selectedWidgetMediaIds.add(imageId);
      }
    });
  }

  Future<void> _addSelectedMediaToWidget(
    List<GroupGalleryImage> allMedia,
  ) async {
    if (_isAddingSelectionToWidget || _selectedWidgetMediaIds.isEmpty) return;
    final selected = allMedia
        .where((img) => _selectedWidgetMediaIds.contains(img.imageId))
        .toList();
    if (selected.isEmpty) return;

    final hasVideoOnly = selected.length == 1 && selected.first.isVideo;
    final filteredSelected = hasVideoOnly
        ? selected
        : selected.where((img) => !img.isVideo).toList();
    if (filteredSelected.isEmpty) {
      _snack('Videos belong in a Single-Video Widget (select 1 video at a time).');
      return;
    }

    await HomeWidgetService.instance.loadConfig();
    if (!mounted) return;
    final cfg = HomeWidgetService.instance.currentConfig;
    final mediaSlots = cfg.effectiveSlots
        .where((s) => hasVideoOnly ? s.isVideoWidget : s.isPhotoWidget)
        .toList();

    String? chosenSlotId;
    bool createNewSlot = false;
    if (mediaSlots.isEmpty) {
      createNewSlot = true;
    } else if (mediaSlots.length == 1 && mediaSlots.first.photos.isEmpty) {
      chosenSlotId = mediaSlots.first.slotId;
    } else {
      final pick = await showAiModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        accentColor: _accent,
        badgeIcon: Icons.widgets_rounded,
        cueHint: hasVideoOnly
            ? 'picking a video widget for the selected video'
            : 'picking a photo widget for selected gallery photos',
        contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        builder: (sheetCtx) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              hasVideoOnly
                  ? 'Add Video to Which Video Widget?'
                  : 'Add ${filteredSelected.length} Photo${filteredSelected.length == 1 ? '' : 's'} to Which Photo Widget?',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              hasVideoOnly
                  ? 'Video widgets show a single selected video.'
                  : 'Selected photos will be added to your Photo Widget.',
              style: TextStyle(color: Colors.grey[400], fontSize: 12),
            ),
            const SizedBox(height: 12),
            for (final slot in mediaSlots)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                leading: const Icon(
                  Icons.widgets_rounded,
                  color: Color(0xFFFFD700),
                ),
                title: Text(
                  slot.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  slot.photos.isEmpty
                      ? 'Empty widget'
                      : '${slot.photos.length} item${slot.photos.length == 1 ? '' : 's'} • ${slot.sourceLabel}',
                  style: TextStyle(color: Colors.grey[400], fontSize: 12),
                ),
                onTap: () => Navigator.pop(sheetCtx, slot.slotId),
              ),
            const Divider(color: Colors.white12),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 6),
              leading: const Icon(
                Icons.add_circle_outline_rounded,
                color: Color(0xFF38BDF8),
              ),
              title: Text(
                'Create New Widget for $_displayGroupName',
                style: const TextStyle(
                  color: Color(0xFF38BDF8),
                  fontWeight: FontWeight.w700,
                ),
              ),
              onTap: () => Navigator.pop(sheetCtx, '__new__'),
            ),
          ],
        ),
      );
      if (!mounted || pick == null) return;
      if (pick == '__new__') {
        createNewSlot = true;
      } else {
        chosenSlotId = pick;
      }
    }

    setState(() => _isAddingSelectionToWidget = true);
    try {
      final inputs = filteredSelected.map((img) {
        final isVideo = img.isVideo;
        final caption = (img.caption ?? '').trim();
        return HomeWidgetPhotoInput(
          id: 'gal_${img.imageId}',
          imageUrl: img.imageUrl,
          thumbnailUrl:
              isVideo ? getCloudinaryVideoThumbnailUrl(img.imageUrl) : null,
          mediaType: isVideo ? 'video' : 'image',
          title: caption.isNotEmpty ? caption : _displayGroupName,
          subtitle: isVideo ? 'Queendom Video' : 'Queendom Gallery',
          groupId: widget.groupId,
          groupName: _displayGroupName,
        );
      }).toList();

      final added = hasVideoOnly
          ? (await HomeWidgetService.instance.pinSinglePhoto(
                inputs.first,
                slotId: chosenSlotId,
                createNewSlot: createNewSlot,
                newSlotName: createNewSlot ? _displayGroupName : null,
                exclusive: true,
              )
              ? 1
              : 0)
          : await HomeWidgetService.instance.addItemsToSlot(
              items: inputs,
              slotId: chosenSlotId,
              createNewSlot: createNewSlot,
              newSlotName: createNewSlot ? _displayGroupName : null,
              sourceLabel: _displayGroupName,
            );
      if (!mounted) return;
      final activeSlot = HomeWidgetService.instance.currentConfig.activeSlot;
      if (added > 0) {
        final status = await HomeWidgetService.instance.getNativeStatus();
        if (HomeWidgetService.instance.isDesktopPlatform) {
          final isVis = status.slotDesktopVisible[activeSlot.slotId] ??
              activeSlot.desktopWidgetVisible;
          if (!isVis) {
            await HomeWidgetService.instance.requestPinWidget(
              slotId: activeSlot.slotId,
            );
          }
        } else if (createNewSlot &&
            status.canPin &&
            !status.isSlotPlacedOnAndroid(activeSlot.slotId)) {
          await HomeWidgetService.instance.requestPinWidget(
            slotId: activeSlot.slotId,
          );
        }
        if (!mounted) return;
        setState(() {
          _isWidgetSelectMode = false;
          _selectedWidgetMediaIds.clear();
        });
        _snack(
          '✅ Added $added item${added == 1 ? '' : 's'} to "${activeSlot.name}"!',
        );
      } else {
        _snack('⚠️ Could not cache selected media for Home Widget.');
      }
    } finally {
      if (mounted) setState(() => _isAddingSelectionToWidget = false);
    }
  }

  Widget _buildWidgetSelectionBar(List<GroupGalleryImage> allMedia) {
    final selectedItems = allMedia
        .where((img) => _selectedWidgetMediaIds.contains(img.imageId))
        .toList();
    final photoCount = selectedItems.where((m) => !m.isVideo).length;
    final videoCount = selectedItems.where((m) => m.isVideo).length;
    final breakdown = selectedItems.isEmpty
        ? 'Tap photos or videos to pick'
        : [
            if (photoCount > 0)
              '$photoCount photo${photoCount == 1 ? '' : 's'}',
            if (videoCount > 0)
              '$videoCount video${videoCount == 1 ? '' : 's'}',
          ].join(' & ');

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        decoration: BoxDecoration(
          color: const Color(0xFF161426),
          border: Border(
            top: BorderSide(color: _accent.withValues(alpha: 0.4)),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Widget Picker (${selectedItems.length} selected)',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    breakdown,
                    style: TextStyle(color: Colors.grey[400], fontSize: 11.5),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: _isAddingSelectionToWidget
                  ? null
                  : _toggleWidgetSelectMode,
              child: const Text('Cancel', style: TextStyle(color: Colors.white70)),
            ),
            const SizedBox(width: 6),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFFD700),
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: (selectedItems.isEmpty || _isAddingSelectionToWidget)
                  ? null
                  : () => _addSelectedMediaToWidget(allMedia),
              icon: _isAddingSelectionToWidget
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : const Icon(Icons.widgets_rounded, size: 17),
              label: const Text(
                'Add to Widget',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    String currentUserId = '';
    try {
      currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
    } catch (_) {}

    final galleryController = ref.watch(groupGalleryControllerProvider);
    if (_galleryStream == null || !identical(_lastGalleryController, galleryController)) {
      _lastGalleryController = galleryController;
      _galleryStream =
          galleryController.getGalleryStream(widget.groupId).asBroadcastStream();
    }

    return StreamBuilder<List<GroupGalleryImage>>(
      stream: _galleryStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return Scaffold(
            backgroundColor: backgroundColor,
            appBar: _buildAppBar([], [], []),
            body: const Loader(),
          );
        }

        final originalImages = snapshot.data ?? [];
        _currentGalleryImages = originalImages;
        final photos = originalImages.where((m) => m.isImage).toList();
        final videos = originalImages.where((m) => m.isVideo).toList();

        final displayPhotos = _isShuffled && _shuffledImages != null
            ? _shuffledImages!.where((m) => m.isImage).toList()
            : photos;
        final displayVideos = _isShuffled && _shuffledImages != null
            ? _shuffledImages!.where((m) => m.isVideo).toList()
            : videos;

        final isVideoTab = _tabController.index == 1;
        final isDesktop = AppCapabilities.current.isDesktop;

        Widget scaffold = PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _handleBack();
          },
          child: Scaffold(
            backgroundColor: backgroundColor,
          appBar: _buildAppBar(originalImages, photos, videos),
          bottomNavigationBar:
              _isWidgetSelectMode ? _buildWidgetSelectionBar(originalImages) : null,
          floatingActionButton: _isWidgetSelectMode
              ? null
              : ScaleTransition(
            scale: _fabScaleAnim,
            child: ValueListenableBuilder<bool>(
              valueListenable: _isUploadingNotifier,
              builder: (context, isUploading, _) {
                return ValueListenableBuilder<int>(
                  valueListenable: _uploadedCountNotifier,
                  builder: (context, uploaded, _) {
                    return ValueListenableBuilder<int>(
                      valueListenable: _totalToUploadNotifier,
                      builder: (context, total, _) {
                        return FloatingActionButton.extended(
                          onPressed: isUploading
                              ? null
                              : (isVideoTab ? _pickVideos : _pickImages),
                          backgroundColor: _accent,
                          icon: isUploading
                              ? SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    value: total > 0 ? uploaded / total : null,
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(isVideoTab
                                  ? Icons.videocam_rounded
                                  : Icons.add_photo_alternate_outlined),
                          label: Text(
                            isUploading
                                ? '$uploaded / $total'
                                : (isVideoTab ? 'Add Videos' : 'Add Photos'),
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
          body: Stack(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onSecondaryTapDown: isDesktop
                    ? (details) => _showDesktopGalleryContextMenu(
                          details.globalPosition,
                          isVideoTab: isVideoTab,
                        )
                    : null,
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _GalleryGrid(
                      images: displayPhotos,
                      isVideo: false,
                      groupId: widget.groupId,
                      groupName: _displayGroupName,
                      accentColor: _accent,
                      currentUserId: currentUserId,
                      isSelectionMode: _isWidgetSelectMode,
                      selectedIds: _selectedWidgetMediaIds,
                      onToggleSelect: _toggleWidgetMediaItem,
                      onUpload: _pickImages,
                      onPaste: isDesktop ? _handleDesktopPaste : null,
                      onDelete: (id) => ref
                          .read(groupGalleryControllerProvider)
                          .deleteImage(widget.groupId, id),
                    ),
                    _GalleryGrid(
                      images: displayVideos,
                      isVideo: true,
                      groupId: widget.groupId,
                      groupName: _displayGroupName,
                      accentColor: _accent,
                      currentUserId: currentUserId,
                      isSelectionMode: _isWidgetSelectMode,
                      selectedIds: _selectedWidgetMediaIds,
                      onToggleSelect: _toggleWidgetMediaItem,
                      onUpload: _pickVideos,
                      onPaste: isDesktop ? _handleDesktopPaste : null,
                      onDelete: (id) => ref
                          .read(groupGalleryControllerProvider)
                          .deleteImage(widget.groupId, id),
                    ),
                  ],
                ),
              ),
              if (isDesktop && _isDragHovering)
                DesktopDropOverlay(
                  accentColor: _accent,
                  title: 'Drop photos or videos to upload',
                  subtitle: 'Add directly to $_displayGroupName',
                ),
              if (isDesktop)
                ValueListenableBuilder<String?>(
                  valueListenable: _intakeStatusNotifier,
                  builder: (context, status, _) {
                    if (status == null) return const SizedBox.shrink();
                    return Positioned(
                      top: 14,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xEE181426),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: _accent.withValues(alpha: 0.45),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.35),
                                  blurRadius: 12,
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: _accent,
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Text(
                                  status,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        );

        if (isDesktop) {
          final isApple = isAppleDesktopPlatform();
          scaffold = CallbackShortcuts(
            bindings: {
              SingleActivator(
                LogicalKeyboardKey.keyV,
                meta: isApple,
                control: !isApple,
              ): () => _handleDesktopPaste(isShortcut: true),
            },
            child: Focus(
              autofocus: true,
              child: scaffold,
            ),
          );
        }

        return scaffold;
      },
    );
  }

  Future<void> _showDesktopGalleryContextMenu(
    Offset globalPosition, {
    required bool isVideoTab,
  }) async {
    final overlay =
        Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
    if (overlay == null) return;

    final action = await showMenu<String>(
      context: context,
      color: const Color(0xFF1E1B2E),
      elevation: 10,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: _accent.withValues(alpha: 0.35), width: 1),
      ),
      position: RelativeRect.fromRect(
        Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem<String>(
          value: 'paste',
          height: 40,
          child: Row(
            children: [
              Icon(Icons.content_paste_rounded, size: 18, color: _accent),
              const SizedBox(width: 10),
              const Flexible(
                child: Text(
                  'Paste from Clipboard',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white, fontSize: 13.5),
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'upload',
          height: 40,
          child: Row(
            children: [
              Icon(
                isVideoTab
                    ? Icons.videocam_rounded
                    : Icons.add_photo_alternate_outlined,
                size: 18,
                color: _accent,
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  isVideoTab ? 'Add Videos...' : 'Add Photos...',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 13.5),
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'import_link',
          height: 40,
          child: Row(
            children: [
              Icon(Icons.add_link_rounded, size: 18, color: _accent),
              const SizedBox(width: 10),
              const Flexible(
                child: Text(
                  'Import from Link...',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white, fontSize: 13.5),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    if (!mounted || action == null) return;
    if (action == 'paste') {
      await _handleDesktopPaste();
    } else if (action == 'import_link') {
      _openImportFromLinkSheet();
    } else if (action == 'upload') {
      if (isVideoTab) {
        await _pickVideos();
      } else {
        await _pickImages();
      }
    }
  }

  PreferredSizeWidget _buildAppBar(
    List<GroupGalleryImage> images,
    List<GroupGalleryImage> photos,
    List<GroupGalleryImage> videos,
  ) {
    final hasMedia = images.isNotEmpty;
    return AppBar(
      backgroundColor: appBarColor,
      elevation: 0,
      titleSpacing: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
        onPressed: _handleBack,
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  'Gallery',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _accent,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
              if (images.isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: _accent.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _accent.withValues(alpha: 0.35),
                      width: 1,
                    ),
                  ),
                  child: Text(
                    '${images.length}',
                    style: TextStyle(
                      color: _accent,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
          Text(
            _displayGroupName,
            style: TextStyle(color: Colors.grey[400], fontSize: 12),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
      actions: [
        // ── Upload progress ────────────────────────────────
        ValueListenableBuilder<bool>(
          valueListenable: _isUploadingNotifier,
          builder: (context, isUploading, _) {
            if (!isUploading) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(
                child: ValueListenableBuilder<int>(
                  valueListenable: _uploadedCountNotifier,
                  builder: (context, uploaded, _) {
                    return ValueListenableBuilder<int>(
                      valueListenable: _totalToUploadNotifier,
                      builder: (context, total, _) {
                        return SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            value: total > 0 ? uploaded / total : null,
                            color: _accent,
                            strokeWidth: 2,
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            );
          },
        ),
        if (AppCapabilities.current.isDesktop)
          IconButton(
            tooltip: 'Paste from Clipboard',
            icon: const Icon(
              Icons.content_paste_rounded,
              color: Colors.white,
              size: 20,
            ),
            onPressed: _handleDesktopPaste,
          ),
        IconButton(
          key: const ValueKey('gallery_import_link_button'),
          tooltip: 'Import photos/videos from link',
          visualDensity: VisualDensity.compact,
          icon: const Icon(
            Icons.add_link_rounded,
            color: Colors.white,
            size: 20,
          ),
          onPressed: _openImportFromLinkSheet,
        ),
        if (_group != null)
          Builder(
            builder: (context) {
              final group = _group!;
              final crownTitle =
                  QueendomEmblemHelper.resolveCrownTitleForGroup(group);
              if (crownTitle == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Center(
                  child: Tooltip(
                    message: 'Preview $crownTitle Crown',
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: const ValueKey('gallery_crown_preview_button'),
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => QueendomEmblemHelper.showMistressCrownVault(
                          context: context,
                          group: group,
                          glowColor: _accent,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _accent.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: _accent.withValues(alpha: 0.55),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              QueendomEmblemWidget(
                                position: group.position,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.sizeOf(context).width >= 680
                                          ? 180
                                          : 96,
                                ),
                                child: Text(
                                  '$crownTitle Crown',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: _accent,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.threed_rotation_rounded,
                                size: 13,
                                color: _accent,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        if (!AppCapabilities.current.chatEnabled)
          IconButton(
            tooltip: 'Edit Group',
            icon: _isOpeningEditGroup
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      color: _accent,
                      strokeWidth: 2,
                    ),
                  )
                : const Icon(
                    Icons.edit_outlined,
                    color: Colors.white,
                    size: 21,
                  ),
            onPressed: _isOpeningEditGroup ? null : _openEditGroup,
          ),
      ],
      bottom: PreferredSize(
        preferredSize: Size.fromHeight(hasMedia ? 94.0 : 46.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasMedia) _buildActionBar(images),
            TabBar(
              controller: _tabController,
              indicatorColor: _accent,
              indicatorWeight: 3,
              labelColor: _accent,
              unselectedLabelColor: Colors.grey[400],
              dividerColor: Colors.transparent,
              tabs: [
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('Photos'),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: _tabController.index == 0
                              ? _accent.withValues(alpha: 0.2)
                              : Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${photos.length}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('Videos'),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: _tabController.index == 1
                              ? _accent.withValues(alpha: 0.2)
                              : Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${videos.length}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionBar(List<GroupGalleryImage> images) {
    final isWideDesktop = AppCapabilities.current.isDesktop &&
        MediaQuery.sizeOf(context).width >= 900;

    if (isWideDesktop) {
      return Padding(
        padding: const EdgeInsets.only(top: 2, bottom: 10),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildDesktopToolbarPill(
                icon: Icon(
                  Icons.shuffle_rounded,
                  color: _isShuffled ? _accent : Colors.white70,
                  size: 17,
                ),
                label: _isShuffled ? 'Multi-Shuffle' : 'Shuffle',
                isActive: _isShuffled,
                onPressed: () {
                  HapticFeedback.lightImpact();
                  _shuffleImages(images);
                },
              ),
              if (_isShuffled) ...[
                const SizedBox(width: 8),
                _buildDesktopToolbarPill(
                  icon: const Icon(
                    Icons.format_list_numbered_rounded,
                    color: Colors.white70,
                    size: 17,
                  ),
                  label: 'Restore Order',
                  onPressed: _restoreOrder,
                ),
              ],
              const SizedBox(width: 8),
              _buildDesktopToolbarPill(
                icon: const Icon(
                  Icons.auto_awesome_motion_rounded,
                  color: Colors.white70,
                  size: 17,
                ),
                label: 'Multi-Gallery',
                onPressed: () => MultiGalleryShuffleSheet.show(
                  context,
                  initialGroupId: widget.groupId,
                  accentColor: _accent,
                ),
              ),
              const SizedBox(width: 8),
              _buildDesktopToolbarPill(
                icon: const Icon(
                  Icons.slideshow_rounded,
                  color: Colors.white70,
                  size: 17,
                ),
                label: 'Slideshow',
                onPressed: () => _startSlideshow(images),
              ),
              const SizedBox(width: 8),
              _buildDesktopToolbarPill(
                icon: _isDownloadingZip
                    ? SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          color: _accent,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(
                        Icons.download_rounded,
                        color: Colors.white70,
                        size: 17,
                      ),
                label: 'Export ZIP',
                onPressed:
                    _isDownloadingZip ? null : () => _showDownloadZipDialog(images),
              ),
              const SizedBox(width: 8),
              _buildDesktopToolbarPill(
                icon: Icon(
                  Icons.widgets_rounded,
                  color: _isWidgetSelectMode
                      ? const Color(0xFFFFD700)
                      : Colors.white70,
                  size: 17,
                ),
                label: _isWidgetSelectMode ? 'Done Picking' : 'Add to Widget',
                isActive: _isWidgetSelectMode,
                onPressed: _toggleWidgetSelectMode,
              ),
              const SizedBox(width: 8),
              _buildDesktopToolbarPill(
                icon: const Icon(
                  Icons.add_link_rounded,
                  color: Colors.white70,
                  size: 17,
                ),
                label: 'Import Link',
                onPressed: _openImportFromLinkSheet,
              ),
              const SizedBox(width: 8),
              _buildDesktopToolbarPill(
                icon: const Icon(
                  Icons.copy_rounded,
                  color: Colors.white70,
                  size: 17,
                ),
                label: 'Duplicates',
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DuplicateFinderScreen(
                        initialImages: images,
                        groupId: widget.groupId,
                        groupName: _displayGroupName,
                        accentColor: _accent,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // ── Shuffle ─────────────────────────
          _buildActionIconButton(
            icon: Icon(
              Icons.shuffle_rounded,
              color: _isShuffled ? _accent : Colors.white70,
              size: 19,
            ),
            tooltip: _isShuffled
                ? 'Shuffle again (multi-shuffle)'
                : 'Shuffle',
            isActive: _isShuffled,
            onPressed: () {
              HapticFeedback.lightImpact();
              _shuffleImages(images);
            },
          ),

          if (_isShuffled) ...[
            const SizedBox(width: 14),
            _buildActionIconButton(
              icon: const Icon(
                Icons.format_list_numbered_rounded,
                color: Colors.white70,
                size: 19,
              ),
              tooltip: 'Restore order',
              onPressed: _restoreOrder,
            ),
          ],

          const SizedBox(width: 14),

          // ── Multi-Gallery Shuffle ─────────────────────
          _buildActionIconButton(
            icon: const Icon(
              Icons.auto_awesome_motion_rounded,
              color: Colors.white70,
              size: 19,
            ),
            tooltip: 'Multi-Gallery Shuffle',
            onPressed: () => MultiGalleryShuffleSheet.show(
              context,
              initialGroupId: widget.groupId,
              accentColor: _accent,
            ),
          ),

          const SizedBox(width: 14),

          // ── Slideshow ─────────────────────────────────
          _buildActionIconButton(
            icon: const Icon(
              Icons.slideshow_rounded,
              color: Colors.white70,
              size: 20,
            ),
            tooltip: 'Slideshow',
            onPressed: () => _startSlideshow(images),
          ),

          const SizedBox(width: 14),

          // ── Download all as ZIP ─────────────────────────
          _buildActionIconButton(
            icon: _isDownloadingZip
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      color: _accent,
                      strokeWidth: 2,
                    ),
                  )
                : const Icon(
                    Icons.download_rounded,
                    color: Colors.white70,
                    size: 19,
                  ),
            tooltip: 'Download all as ZIP',
            onPressed: _isDownloadingZip
                ? null
                : () => _showDownloadZipDialog(images),
          ),

          const SizedBox(width: 14),

          // ── Select Individual Photos & Videos for Home Widget ──
          _buildActionIconButton(
            icon: Icon(
              Icons.widgets_rounded,
              color: _isWidgetSelectMode
                  ? const Color(0xFFFFD700)
                  : Colors.white70,
              size: 19,
            ),
            tooltip: _isWidgetSelectMode
                ? 'Exit widget picker'
                : 'Pick photos & videos for widget',
            isActive: _isWidgetSelectMode,
            onPressed: _toggleWidgetSelectMode,
          ),

          const SizedBox(width: 14),

          // ── Smart Duplicate Finder ────────────────────────
          _buildActionIconButton(
            icon: const Icon(
              Icons.copy_rounded,
              color: Colors.white70,
              size: 19,
            ),
            tooltip: 'Smart Duplicate Finder',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => DuplicateFinderScreen(
                    initialImages: images,
                    groupId: widget.groupId,
                    groupName: _displayGroupName,
                    accentColor: _accent,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopToolbarPill({
    required Widget icon,
    required String label,
    required VoidCallback? onPressed,
    bool isActive = false,
  }) {
    return MouseRegion(
      cursor: onPressed != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: isActive
                  ? _accent.withValues(alpha: 0.22)
                  : Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isActive
                    ? _accent.withValues(alpha: 0.6)
                    : Colors.white.withValues(alpha: 0.13),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                icon,
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    color: isActive ? Colors.white : Colors.white70,
                    fontSize: 12,
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionIconButton({
    required Widget icon,
    required String tooltip,
    required VoidCallback? onPressed,
    bool isActive = false,
  }) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: isActive
            ? _accent.withValues(alpha: 0.22)
            : Colors.white.withValues(alpha: 0.06),
        shape: BoxShape.circle,
        border: Border.all(
          color: isActive
              ? _accent.withValues(alpha: 0.6)
              : Colors.white.withValues(alpha: 0.12),
          width: 1,
        ),
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: _accent.withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 1),
                ),
              ]
            : null,
      ),
      child: IconButton(
        icon: icon,
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
        onPressed: onPressed,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Fullscreen viewer
// ─────────────────────────────────────────────────────────────────────────────

class _FullscreenViewer extends ConsumerStatefulWidget {
  final List<GroupGalleryImage> images;
  final int initialIndex;
  final Color accentColor;
  final String currentUserId;
  final String groupName;
  final String groupId;
  final Future<void> Function(String imageId) onDelete;

  const _FullscreenViewer({
    required this.images,
    required this.initialIndex,
    required this.accentColor,
    required this.currentUserId,
    required this.groupName,
    required this.groupId,
    required this.onDelete,
  });

  @override
  ConsumerState<_FullscreenViewer> createState() => _FullscreenViewerState();
}

class _FullscreenViewerState extends ConsumerState<_FullscreenViewer> {
  late PageController _pageCtrl;
  late int _index;
  bool _overlayOn = true;
  bool _isDownloading = false;
  bool _isPrinting = false;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _pageCtrl = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  // ── Download ──────────────────────────────────────────────────────────────

  Future<void> _downloadCurrent() async {
    if (_isDownloading) return;
    setState(() => _isDownloading = true);

    try {
      final img = widget.images[_index];
      final originalUrl = getOriginalHighQualityImageUrl(img.imageUrl);
      final ext = getImageExtensionFromUrl(originalUrl);
      final dir = await getTemporaryDirectory();
      final filePath =
          '${dir.path}/${img.imageId}_${DateTime.now().millisecondsSinceEpoch}.$ext';

      final dio = Dio();
      await dio.download(
        originalUrl,
        filePath,
        options: Options(
          responseType: ResponseType.bytes,
          followRedirects: true,
        ),
      );
      final saved = await GallerySaver.saveImage(
        filePath,
        albumName: 'Worship Chat', // ← custom album, not DCIM
        toDcim: false,
      );
      final tempFile = File(filePath);
      if (await tempFile.exists()) {
        await tempFile.delete();
      }

      if (mounted) {
        _snack(
          saved == true
              ? '✅ Saved in high quality to Worship Chat album'
              : '⚠️ Could not save',
          saved == true ? Colors.green[700]! : Colors.redAccent,
        );
      }
    } catch (e) {
      log('Download error: $e');
      if (mounted) _snack('⚠️ Download failed: $e', Colors.redAccent);
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  Future<void> _printCurrent() async {
    if (_isPrinting) return;
    final img = widget.images[_index];
    if (img.isVideo) return;
    setState(() => _isPrinting = true);
    try {
      final title = (img.caption?.trim().isNotEmpty ?? false)
          ? img.caption!.trim()
          : widget.groupName;
      await ImagePrintService.printImageWithFeedback(
        context,
        img.imageUrl,
        title: title,
      );
    } finally {
      if (mounted) {
        setState(() => _isPrinting = false);
      }
    }
  }

  // ── Bookmark & Collection ──────────────────────────────────────────────────

  Future<void> _openSaveToCollection({String? bookmarkId}) async {
    final userData = await ref.read(userDataAuthProvider.future);
    if (!mounted) return;
    final uid = userData?.uid ?? widget.currentUserId;
    if (uid.isEmpty) return;
    final img = widget.images[_index];

    String? bId = bookmarkId;
    bId ??= await ref.read(bookmarkControllerProvider).ensureBookmarked(
          imageUrl: img.imageUrl,
          groupId: widget.groupId,
          groupName: widget.groupName,
          userName: userData?.name ?? 'Unknown',
          userProfilePic: userData?.profilePic ?? '',
        );

    if (bId != null && mounted) {
      await SaveToCollectionSheet.show(
        context: context,
        bookmarkId: bId,
        imageUrl: img.imageUrl,
        userId: uid,
      );
    }
  }

  Future<void> _handleBookmarkPress(bool isCurrentlyBookmarked) async {
    if (isCurrentlyBookmarked) {
      _showBookmarkActionSheet();
    } else {
      await _toggleBookmark();
    }
  }

  Future<void> _toggleBookmark() async {
    final bookmarkController = ref.read(bookmarkControllerProvider);
    final userData = await ref.read(userDataAuthProvider.future);
    if (!mounted || userData == null) return;
    final img = widget.images[_index];
    final result = await bookmarkController.toggleBookmarkWithResult(
      imageUrl: img.imageUrl,
      groupId: widget.groupId,
      groupName: widget.groupName,
      userName: userData.name ?? 'Unknown',
      userProfilePic: userData.profilePic ?? '',
    );

    if (!mounted) return;

    if (result.isBookmarked && result.bookmarkId != null) {
      // Auto-open SaveToCollectionSheet to give the user immediate choice of collection
      _openSaveToCollection(bookmarkId: result.bookmarkId);
      AppSnackBar.show(
        context,
        message: 'Saved to bookmarks',
        type: SnackBarType.success,
        actionLabel: 'Collections',
        onAction: () => _openSaveToCollection(bookmarkId: result.bookmarkId),
      );
    } else {
      AppSnackBar.show(
        context,
        message: 'Bookmark removed',
        type: SnackBarType.info,
      );
    }
  }

  void _showBookmarkActionSheet() {
    showAiModalBottomSheet(
      context: context,
      isScrollControlled: true,
      accentColor: tabColor,
      badgeIcon: Icons.bookmark_rounded,
      cueHint: 'managing bookmark options',
      contentPadding: const EdgeInsets.only(top: 4, bottom: 12),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
            ListTile(
              leading:
                  const Icon(Icons.folder_special_rounded, color: tabColor),
              title: const Text('Save to Collection',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
              subtitle: const Text('Choose or change collection folder',
                  style: TextStyle(color: Colors.white54, fontSize: 12)),
              onTap: () {
                Navigator.pop(ctx);
                _openSaveToCollection();
              },
            ),
            ListTile(
              leading: const Icon(Icons.bookmark_remove_rounded,
                  color: Colors.redAccent),
              title: const Text('Remove Bookmark',
                  style: TextStyle(color: Colors.redAccent)),
              subtitle: const Text('Delete from all bookmarks and collections',
                  style: TextStyle(color: Colors.white54, fontSize: 12)),
              onTap: () {
                Navigator.pop(ctx);
                _toggleBookmark();
              },
            ),
          ],
        ),
    );
  }

  void _snack(String msg, [Color? color]) {
    if (!mounted) return;
    AppSnackBar.show(context, message: msg);
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (widget.images.isEmpty) {
      return const Scaffold(backgroundColor: Colors.black);
    }

    final img = widget.images[_index];

    // Watch bookmark state reactively
    final isBookmarked = ref
        .watch(bookmarkControllerProvider)
        .isBookmarked(img.imageUrl);

    void goPrev() {
      if (_index > 0) {
        _pageCtrl.previousPage(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOut,
        );
      }
    }

    void goNext() {
      if (_index < widget.images.length - 1) {
        _pageCtrl.nextPage(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOut,
        );
      }
    }

    return DesktopMediaViewerShortcuts(
      onPrevious: goPrev,
      onNext: goNext,
      onToggleFullscreen: () => setState(() => _overlayOn = !_overlayOn),
      onBookmark: _toggleBookmark,
      onSlideshow: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SlideshowScreen(
            images: widget.images,
            initialIndex: _index,
            accentColor: widget.accentColor,
            groupName: widget.groupName,
          ),
        ),
      ),
      onGoogleLens: img.isVideo
          ? null
          : () => GoogleLensService.search(
                context: context,
                imageUrl: img.imageUrl,
              ),
      onWallpaper: () => WallpaperAndWidgetSheet.show(
        context,
        photoId: 'gal_${img.imageId}',
        imageUrl: img.imageUrl,
        thumbnailUrl:
            img.isVideo ? getCloudinaryVideoThumbnailUrl(img.imageUrl) : null,
        isVideo: img.isVideo,
        title: (img.caption?.trim().isNotEmpty ?? false)
            ? img.caption!.trim()
            : widget.groupName,
        subtitle: 'Queendom Gallery',
        groupId: widget.groupId,
        groupName: widget.groupName,
      ),
      onDelete: () async {
        final ok = await _confirmDelete();
        if (ok == true) {
          await widget.onDelete(img.imageId);
          if (context.mounted) Navigator.pop(context);
        }
      },
      onEscape: () => Navigator.pop(context),
      accentColor: widget.accentColor,
      helpEntries: DesktopMediaViewerShortcuts.defaultMediaViewerHelp(
        isApple: isAppleDesktopPlatform(),
        hasLens: !img.isVideo,
        hasWallpaper: true,
      ),
      child: Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ── Photo gallery ──────────────────────────────────────────────
          PhotoViewGallery.builder(
            pageController: _pageCtrl,
            itemCount: widget.images.length,
            onPageChanged: (i) => setState(() => _index = i),
            scrollPhysics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            backgroundDecoration: const BoxDecoration(color: Colors.black),
            builder: (context, i) => PhotoViewGalleryPageOptions(
              imageProvider: CachedNetworkImageProvider(
                getOriginalHighQualityImageUrl(widget.images[i].imageUrl),
              ),
              minScale: PhotoViewComputedScale.contained,
              maxScale: PhotoViewComputedScale.covered * 4,
              onTapUp: (_, _, _) => setState(() => _overlayOn = !_overlayOn),
              heroAttributes: PhotoViewHeroAttributes(
                tag: 'gallery_${widget.images[i].imageId}',
              ),
            ),
            loadingBuilder: (context, event) =>
                const Center(child: CircularProgressIndicator()),
          ),

          GalleryNavigationControls(
            controller: _pageCtrl,
            currentIndex: _index,
            imageCount: widget.images.length,
          ),

          // ── Overlay ────────────────────────────────────────────────────
          IgnorePointer(
            ignoring: !_overlayOn,
            child: AnimatedOpacity(
              opacity: _overlayOn ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 200),
              child: Stack(
                children: [
                  // Top bar
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.black87, Colors.transparent],
                        ),
                      ),
                      child: SafeArea(
                        bottom: false,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              child: Row(
                                children: [
                                  IconButton(
                                    icon: const Icon(
                                      Icons.arrow_back_ios_new_rounded,
                                      color: Colors.white,
                                    ),
                                    onPressed: () => Navigator.pop(context),
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '${_index + 1} of ${widget.images.length}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 14,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          widget.groupName,
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 11,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minWidth:
                                        MediaQuery.sizeOf(context).width - 16,
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceEvenly,
                                    children: [
                                  // ── Bookmark & Collection ─────────────
                                  StreamBuilder<bool>(
                                    stream: isBookmarked,
                                    builder: (context, snap) {
                                      final bookmarked = snap.data ?? false;
                                      return GestureDetector(
                                        onLongPress: () =>
                                            _openSaveToCollection(),
                                        child: IconButton(
                                          icon: Icon(
                                            bookmarked
                                                ? Icons.bookmark
                                                : Icons.bookmark_outline,
                                            color: bookmarked
                                                ? Colors.amber
                                                : Colors.white,
                                          ),
                                          tooltip: bookmarked
                                              ? 'Bookmark options / Collections'
                                              : 'Bookmark & Save to collection',
                                          onPressed: () =>
                                              _handleBookmarkPress(bookmarked),
                                        ),
                                      );
                                    },
                                  ),

                                  // ── Download ───────────────────────────
                                  IconButton(
                                    icon: _isDownloading
                                        ? SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: widget.accentColor,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.download_rounded,
                                            color: Colors.white,
                                          ),
                                    tooltip: 'Save photo (HD)',
                                    onPressed: _isDownloading
                                        ? null
                                        : _downloadCurrent,
                                  ),

                                  // ── Print ──────────────────────────────
                                  if (!img.isVideo)
                                    IconButton(
                                      icon: _isPrinting
                                          ? SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: widget.accentColor,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.print_rounded,
                                              color: Colors.white,
                                            ),
                                      tooltip: 'Print photo',
                                      onPressed:
                                          _isPrinting ? null : _printCurrent,
                                    ),

                                  // ── Forward ────────────────────────────
                                  IconButton(
                                    icon: const Icon(
                                      Icons.forward_rounded,
                                      color: Colors.white,
                                    ),
                                    tooltip: 'Forward photo',
                                    onPressed: () {
                                      ForwardMessageSheet.show(
                                        context,
                                        ForwardMessagePayload(
                                          text: img.caption ?? '',
                                          messageType: 'image',
                                          fileMessageData: img.imageUrl,
                                          caption: img.caption,
                                          isFromGallery: true,
                                          sourceGroupId: widget.groupId,
                                          sourceGroupName: widget.groupName,
                                        ),
                                      );
                                    },
                                  ),

                                  // ── Slideshow ──────────────────────────
                                  IconButton(
                                    icon: const Icon(
                                      Icons.slideshow_rounded,
                                      color: Colors.white,
                                    ),
                                    tooltip: 'Slideshow',
                                    onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => SlideshowScreen(
                                          images: widget.images,
                                          initialIndex: _index,
                                          accentColor: widget.accentColor,
                                          groupName: widget.groupName,
                                        ),
                                      ),
                                    ),
                                  ),

                                  // ── Google Lens ────────────────────────
                                  if (!img.isVideo)
                                    IconButton(
                                      icon: const GoogleLensIcon(),
                                      tooltip: 'Search with Google Lens',
                                      onPressed: () => GoogleLensService.search(
                                        context: context,
                                        imageUrl: img.imageUrl,
                                      ),
                                    ),

                                  // ── Remove Text ────────────────────────
                                  if (!img.isVideo)
                                    IconButton(
                                      icon: const Icon(
                                        Icons.text_fields_rounded,
                                        color: Color(0xFF00E5FF),
                                      ),
                                      tooltip: 'Remove Text',
                                      onPressed: () =>
                                          PhotoTextRemoverSheet.open(
                                        context,
                                        origin:
                                            PhotoTextRemoverOrigin.groupGallery,
                                        imageUrl: img.imageUrl,
                                        groupId: widget.groupId,
                                        groupName: widget.groupName,
                                        sourceImageId: img.imageId,
                                        title: (img.caption?.trim().isNotEmpty ??
                                                false)
                                            ? img.caption!.trim()
                                            : widget.groupName,
                                      ),
                                    ),

                                  // ── Wallpaper & Home Widget ─────────────
                                  IconButton(
                                    icon: Icon(
                                      img.isVideo
                                          ? Icons.widgets_rounded
                                          : Icons.wallpaper_rounded,
                                      color: Colors.white,
                                    ),
                                    tooltip: img.isVideo
                                        ? 'Add Video to Home Widget'
                                        : 'Wallpaper & Home Widget',
                                    onPressed: () =>
                                        WallpaperAndWidgetSheet.show(
                                      context,
                                      photoId: 'gal_${img.imageId}',
                                      imageUrl: img.imageUrl,
                                      thumbnailUrl: img.isVideo
                                          ? getCloudinaryVideoThumbnailUrl(
                                              img.imageUrl,
                                            )
                                          : null,
                                      isVideo: img.isVideo,
                                      title: (img.caption?.trim().isNotEmpty ??
                                              false)
                                          ? img.caption!.trim()
                                          : widget.groupName,
                                      subtitle: 'Queendom Gallery',
                                      groupId: widget.groupId,
                                      groupName: widget.groupName,
                                    ),
                                  ),

                                  // ── Set as Profile Pic ─────────────────
                                  if (!img.isVideo)
                                    IconButton(
                                      icon: const Icon(
                                        Icons.account_circle_outlined,
                                        color: Colors.white,
                                      ),
                                      tooltip: 'Set as Profile Pic',
                                      onPressed: () =>
                                          SetAsProfilePicSheet.show(
                                        context,
                                        imageUrl: img.imageUrl,
                                        sourceGroupId: widget.groupId,
                                        sourceGroupName: widget.groupName,
                                        title: (img.caption?.trim().isNotEmpty ??
                                                false)
                                            ? img.caption!.trim()
                                            : widget.groupName,
                                      ),
                                    ),

                                  // ── Delete ─────────────────────────────
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: Colors.redAccent,
                                    ),
                                    tooltip: 'Delete photo',
                                    onPressed: () async {
                                      final ok = await _confirmDelete();
                                      if (ok == true) {
                                        await widget.onDelete(img.imageId);
                                        if (context.mounted) Navigator.pop(context);
                                      }
                                    },
                                  ),
                                ],
                              ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // ── Bottom Counter ───────────────────────────────────────
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [Colors.black87, Colors.transparent],
                        ),
                      ),
                      child: SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 40, 20, 20),
                          child: Text(
                            '${_index + 1} / ${widget.images.length}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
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

  Future<bool?> _confirmDelete() {
    return showDialog<bool>(
      context: context,
      builder: (_) => AiAlertDialog(
        backgroundColor: const Color(0xFF1E1A2E),
        accentColor: Colors.redAccent,
        badgeIcon: Icons.delete_outline_rounded,
        title: const Text(
          'Delete Photo?',
          style: TextStyle(color: Colors.white),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Upload Bottom Sheet
// ─────────────────────────────────────────────────────────────────────────────

class _UploadSheet extends StatelessWidget {
  final List<File> imageFiles;
  final List<File> videoFiles;
  final int unsupportedCount;
  final Color accentColor;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  const _UploadSheet({
    required this.imageFiles,
    required this.videoFiles,
    this.unsupportedCount = 0,
    required this.accentColor,
    required this.onConfirm,
    required this.onCancel,
  });

  bool get _hasImages => imageFiles.isNotEmpty;
  bool get _hasVideos => videoFiles.isNotEmpty;
  bool get _isMixed => _hasImages && _hasVideos;
  int get _totalCount => imageFiles.length + videoFiles.length;

  @override
  Widget build(BuildContext context) {
    final previewItems = <({File file, bool isVideo})>[
      for (final f in imageFiles) (file: f, isVideo: false),
      for (final f in videoFiles) (file: f, isVideo: true),
    ];

    final headerTitle = _isMixed
        ? 'Upload ${imageFiles.length} photo${imageFiles.length == 1 ? '' : 's'} & ${videoFiles.length} video${videoFiles.length == 1 ? '' : 's'}'
        : _hasVideos
            ? 'Upload ${videoFiles.length} video${videoFiles.length == 1 ? '' : 's'}'
            : 'Upload ${imageFiles.length} photo${imageFiles.length == 1 ? '' : 's'}';

    final confirmLabel = _isMixed
        ? 'Upload $_totalCount Items'
        : _hasVideos
            ? 'Upload ${videoFiles.length} Video${videoFiles.length == 1 ? '' : 's'}'
            : 'Upload ${imageFiles.length} Photo${imageFiles.length == 1 ? '' : 's'}';

    final qualityBadgeText = _isMixed
        ? 'Media HD'
        : _hasVideos
            ? 'Video HD'
            : 'Original HD';

    return AiCompanionBottomSheet(
      avoidKeyboard: true,
      accentColor: accentColor,
      badgeIcon: _hasVideos && !_hasImages
          ? Icons.videocam_rounded
          : Icons.cloud_upload_rounded,
      cueHint: _isMixed
          ? 'ready to upload selected media'
          : _hasVideos
              ? 'ready to upload selected videos'
              : 'ready to upload selected photos',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Icon(
                    _isMixed
                        ? Icons.perm_media_rounded
                        : _hasVideos
                            ? Icons.videocam_rounded
                            : Icons.photo_library_outlined,
                    color: accentColor,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      headerTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _hasVideos && !_hasImages
                              ? Icons.videocam_rounded
                              : Icons.hd_outlined,
                          size: 14,
                          color: accentColor,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          qualityBadgeText,
                          style: TextStyle(
                            color: accentColor,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (unsupportedCount > 0) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '$unsupportedCount unsupported file${unsupportedCount == 1 ? '' : 's'} ignored',
                    style: const TextStyle(color: Colors.white54, fontSize: 11.5),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              height: 90,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: previewItems.length,
                itemBuilder: (context, index) {
                  final item = previewItems[index];
                  return Container(
                    width: 80,
                    height: 80,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.4),
                        width: 1.5,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(9),
                      child: item.isVideo
                          ? Container(
                              color: Colors.black54,
                              child: const Center(
                                child: Icon(
                                  Icons.videocam_rounded,
                                  color: Colors.white70,
                                  size: 32,
                                ),
                              ),
                            )
                          : Image.file(
                              item.file,
                              fit: BoxFit.cover,
                              cacheWidth: 200,
                              filterQuality: FilterQuality.medium,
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
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        onCancel();
                      },
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: Colors.grey[700]!),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        onConfirm();
                      },
                      icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                      label: Text(confirmLabel),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accentColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty state
// ─────────────────────────────────────────────────────────────────────────────

class _EmptyGallery extends StatelessWidget {
  final Color accentColor;
  final bool isVideo;
  final VoidCallback onUpload;
  final VoidCallback? onPaste;

  const _EmptyGallery({
    required this.accentColor,
    this.isVideo = false,
    required this.onUpload,
    this.onPaste,
  });

  @override
  Widget build(BuildContext context) {
    final isDesktop = AppCapabilities.current.isDesktop;
    final pasteShortcutLabel =
        AppCapabilities.current.platform == TargetPlatform.macOS
            ? '⌘V'
            : 'Ctrl+V';

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isVideo
                  ? Icons.videocam_outlined
                  : Icons.photo_library_outlined,
              size: 52,
              color: accentColor.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 20),
            Text(
              isVideo ? 'No videos yet' : 'No photos yet',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            if (isDesktop) ...[
              const SizedBox(height: 8),
              Text(
                'Drag & drop photos or videos here, or press $pasteShortcutLabel to paste',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: Colors.white54,
                ),
              ),
            ],
            const SizedBox(height: 28),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton(
                  onPressed: onUpload,
                  style: ElevatedButton.styleFrom(backgroundColor: accentColor),
                  child: Text(isVideo ? 'Add Videos' : 'Add Photos'),
                ),
                if (isDesktop && onPaste != null)
                  OutlinedButton.icon(
                    onPressed: onPaste,
                    icon: const Icon(Icons.content_paste_rounded, size: 18),
                    label: const Text('Paste from Clipboard'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: accentColor,
                      side: BorderSide(color: accentColor.withValues(alpha: 0.6)),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Gallery Grid
// ─────────────────────────────────────────────────────────────────────────────

class _GalleryGrid extends ConsumerWidget {
  final List<GroupGalleryImage> images;
  final bool isVideo;
  final String groupId;
  final String groupName;
  final Color accentColor;
  final String currentUserId;
  final bool isSelectionMode;
  final Set<String> selectedIds;
  final ValueChanged<String>? onToggleSelect;
  final VoidCallback onUpload;
  final VoidCallback? onPaste;
  final Future<void> Function(String imageId) onDelete;

  const _GalleryGrid({
    required this.images,
    this.isVideo = false,
    required this.groupId,
    required this.groupName,
    required this.accentColor,
    required this.currentUserId,
    this.isSelectionMode = false,
    this.selectedIds = const {},
    this.onToggleSelect,
    required this.onUpload,
    this.onPaste,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (images.isEmpty) {
      return _EmptyGallery(
        accentColor: accentColor,
        isVideo: isVideo,
        onUpload: onUpload,
        onPaste: onPaste,
      );
    }

    final screenWidth = MediaQuery.sizeOf(context).width;
    final useDesktopGrid = screenWidth >= DesktopLayout.compactRailBreakpoint;
    final desktopHorizontalPad = useDesktopGrid ? 24.0 : 0.0;
    final availableWidth =
        (screenWidth - desktopHorizontalPad * 2).clamp(320.0, 1500.0);
    final gridCrossAxisCount = useDesktopGrid
        ? DesktopLayout.gridColumnsForWidth(
            availableWidth,
            targetTileWidth: 205,
            minCount: 3,
            maxCount: 7,
          )
        : 3;
    final gridSpacing = useDesktopGrid ? 10.0 : 0.0;

    return DesktopConstrainedBody(
      maxWidth: 1500,
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              desktopHorizontalPad,
              useDesktopGrid ? 18 : 0,
              desktopHorizontalPad,
              MediaQuery.paddingOf(context).bottom + 80,
            ),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: gridCrossAxisCount,
                crossAxisSpacing: gridSpacing,
                mainAxisSpacing: gridSpacing,
                childAspectRatio: useDesktopGrid ? 0.92 : 1.0,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final img = images[index];
                  void openOptionsSheet() {
                    showAiModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      scrollable: true,
                      accentColor: tabColor,
                      badgeIcon: Icons.photo_outlined,
                      cueHint: 'showing gallery photo options',
                      contentPadding: const EdgeInsets.only(top: 4, bottom: 12),
                      builder: (ctx) => Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                            ListTile(
                              leading: const Icon(Icons.forward_rounded,
                                  color: tabColor),
                              title: const Text('Forward Photo',
                                  style: TextStyle(color: Colors.white)),
                              subtitle: const Text(
                                  'Send to chat or another gallery',
                                  style: TextStyle(
                                      color: Colors.white54, fontSize: 12)),
                              onTap: () {
                                Navigator.pop(ctx);
                                ForwardMessageSheet.show(
                                  context,
                                  ForwardMessagePayload(
                                    text: img.caption ?? '',
                                    messageType:
                                        img.isVideo ? 'video' : 'image',
                                    fileMessageData: img.imageUrl,
                                    caption: img.caption,
                                    isFromGallery: true,
                                    sourceGroupId: groupId,
                                    sourceGroupName: groupName,
                                  ),
                                );
                              },
                            ),
                            if (!img.isVideo)
                              ListTile(
                                leading: const Icon(Icons.bookmark_add_rounded,
                                    color: Colors.amber),
                                title: const Text('Save to Collection',
                                    style: TextStyle(color: Colors.white)),
                                subtitle: const Text(
                                    'Bookmark and organize into collections',
                                    style: TextStyle(
                                        color: Colors.white54, fontSize: 12)),
                                onTap: () async {
                                  Navigator.pop(ctx);
                                  final userData = await ref
                                      .read(userDataAuthProvider.future);
                                  final bId = await ref
                                      .read(bookmarkControllerProvider)
                                      .ensureBookmarked(
                                        imageUrl: img.imageUrl,
                                        groupId: groupId,
                                        groupName: groupName,
                                        userName: userData?.name ?? 'Unknown',
                                        userProfilePic:
                                            userData?.profilePic ?? '',
                                      );
                                  if (bId != null && context.mounted) {
                                    SaveToCollectionSheet.show(
                                      context: context,
                                      bookmarkId: bId,
                                      imageUrl: img.imageUrl,
                                      userId: currentUserId,
                                    );
                                  }
                                },
                              ),
                            if (!img.isVideo)
                              ListTile(
                                leading: Icon(Icons.slideshow_rounded,
                                    color: accentColor),
                                title: const Text('Start Slideshow',
                                    style: TextStyle(color: Colors.white)),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => SlideshowScreen(
                                        images: images,
                                        initialIndex: index,
                                        accentColor: accentColor,
                                        groupName: groupName,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            if (!img.isVideo)
                              ListTile(
                                leading: const GoogleLensIcon(size: 22),
                                title: const Text('Search with Google Lens',
                                    style: TextStyle(color: Colors.white)),
                                subtitle: const Text(
                                    'Find visual matches with Google Lens',
                                    style: TextStyle(
                                        color: Colors.white54, fontSize: 12)),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  GoogleLensService.search(
                                    context: context,
                                    imageUrl: img.imageUrl,
                                  );
                                },
                              ),
                            if (!img.isVideo)
                              ListTile(
                                leading: const Icon(
                                  Icons.text_fields_rounded,
                                  color: Color(0xFF00E5FF),
                                ),
                                title: const Text('Remove Text',
                                    style: TextStyle(color: Colors.white)),
                                subtitle: const Text(
                                    'Erase captions, watermarks & overlaid text',
                                    style: TextStyle(
                                        color: Colors.white54, fontSize: 12)),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  PhotoTextRemoverSheet.open(
                                    context,
                                    origin:
                                        PhotoTextRemoverOrigin.groupGallery,
                                    imageUrl: img.imageUrl,
                                    groupId: groupId,
                                    groupName: groupName,
                                    sourceImageId: img.imageId,
                                    title:
                                        (img.caption?.trim().isNotEmpty ?? false)
                                            ? img.caption!.trim()
                                            : groupName,
                                  );
                                },
                              ),
                            ListTile(
                              leading: Icon(
                                img.isVideo
                                    ? Icons.widgets_rounded
                                    : Icons.wallpaper_rounded,
                                color: const Color(0xFFFFD700),
                              ),
                              title: Text(
                                img.isVideo
                                    ? 'Add Video to Home Widget'
                                    : 'Wallpaper & Home Widget',
                                style: const TextStyle(color: Colors.white),
                              ),
                              subtitle: Text(
                                img.isVideo
                                    ? 'Pin this video to Home or Desktop Widget'
                                    : 'Set phone wallpaper or pin to widget',
                                style: const TextStyle(
                                    color: Colors.white54, fontSize: 12),
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                WallpaperAndWidgetSheet.show(
                                  context,
                                  photoId: 'gal_${img.imageId}',
                                  imageUrl: img.imageUrl,
                                  thumbnailUrl: img.isVideo
                                      ? getCloudinaryVideoThumbnailUrl(
                                          img.imageUrl,
                                        )
                                      : null,
                                  isVideo: img.isVideo,
                                  title:
                                      (img.caption?.trim().isNotEmpty ?? false)
                                          ? img.caption!.trim()
                                          : groupName,
                                  subtitle: 'Queendom Gallery',
                                  groupId: groupId,
                                  groupName: groupName,
                                );
                              },
                            ),
                            if (!img.isVideo)
                              ListTile(
                                leading: const Icon(
                                  Icons.account_circle_outlined,
                                  color: tabColor,
                                ),
                                title: const Text('Set as Profile Pic',
                                    style: TextStyle(color: Colors.white)),
                                subtitle: const Text(
                                    'Use for your profile or any group',
                                    style: TextStyle(
                                        color: Colors.white54, fontSize: 12)),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  SetAsProfilePicSheet.show(
                                    context,
                                    imageUrl: img.imageUrl,
                                    sourceGroupId: groupId,
                                    sourceGroupName: groupName,
                                    title:
                                        (img.caption?.trim().isNotEmpty ?? false)
                                            ? img.caption!.trim()
                                            : groupName,
                                  );
                                },
                              ),
                          ],
                          ),
                    );
                  }

                  final isTileSelected =
                      isSelectionMode && selectedIds.contains(img.imageId);
                  final tileImageUrl = img.isVideo
                      ? (getCloudinaryVideoThumbnailUrl(img.imageUrl) ??
                          img.imageUrl)
                      : img.effectiveThumbnailUrl;

                  final tileVisual = ClipRRect(
                    borderRadius:
                        BorderRadius.circular(useDesktopGrid ? 12 : 0),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.grey[900],
                        borderRadius:
                            BorderRadius.circular(useDesktopGrid ? 12 : 0),
                        border: isTileSelected
                            ? Border.all(
                                color: const Color(0xFFFFD700),
                                width: 2.5,
                              )
                            : (useDesktopGrid
                                ? Border.all(
                                    color:
                                        Colors.white.withValues(alpha: 0.08),
                                  )
                                : null),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CachedNetworkImage(
                            imageUrl: tileImageUrl,
                            fit: BoxFit.cover,
                            memCacheWidth: 400,
                            errorWidget: (context, url, error) => Container(
                              color: Colors.grey[900],
                              child: Center(
                                child: Icon(
                                  img.isVideo
                                      ? Icons.videocam_rounded
                                      : Icons.broken_image_rounded,
                                  color: Colors.white24,
                                ),
                              ),
                            ),
                          ),
                          if (img.isVideo) ...[
                            Positioned(
                              top: 6,
                              left: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.75),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.videocam_rounded,
                                        size: 12, color: Colors.white),
                                    SizedBox(width: 4),
                                    Text(
                                      'VIDEO',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Center(
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.5),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.play_arrow_rounded,
                                  color: Colors.white,
                                  size: 26,
                                ),
                              ),
                            ),
                          ],
                          if (isSelectionMode)
                            Positioned(
                              top: 6,
                              right: 6,
                              child: Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: isTileSelected
                                      ? const Color(0xFFFFD700)
                                      : Colors.black54,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 1.5,
                                  ),
                                ),
                                child: isTileSelected
                                    ? const Icon(
                                        Icons.check_rounded,
                                        size: 16,
                                        color: Colors.black,
                                      )
                                    : null,
                              ),
                            ),
                        ],
                      ),
                    ),
                  );

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (isSelectionMode) {
                        onToggleSelect?.call(img.imageId);
                        return;
                      }
                      if (img.isVideo) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => _FullscreenVideoViewer(
                              video: img,
                              accentColor: accentColor,
                              currentUserId: currentUserId,
                              groupName: groupName,
                              groupId: groupId,
                              onDelete: onDelete,
                            ),
                          ),
                        );
                      } else {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => _FullscreenViewer(
                              images: images,
                              initialIndex: index,
                              accentColor: accentColor,
                              currentUserId: currentUserId,
                              groupName: groupName,
                              groupId: groupId,
                              onDelete: onDelete,
                            ),
                          ),
                        );
                      }
                    },
                    onLongPress: openOptionsSheet,
                    onSecondaryTap: AppCapabilities.current.isDesktop
                        ? openOptionsSheet
                        : null,
                    child: useDesktopGrid
                        ? MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: tileVisual,
                          )
                        : Hero(
                            tag: 'gallery_${img.imageId}',
                            child: tileVisual,
                          ),
                  );
                },
                childCount: images.length,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24.0),
              child: Center(
                child: Text(
                  isVideo
                      ? '${images.length} ${images.length == 1 ? 'Video' : 'Videos'}'
                      : '${images.length} ${images.length == 1 ? 'Photo' : 'Photos'}',
                  style: TextStyle(
                    color: Colors.grey[500],
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ),
          ),
          const SliverToBoxAdapter(
            child: SizedBox(height: 70),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Fullscreen Video Viewer
// ─────────────────────────────────────────────────────────────────────────────

class _FullscreenVideoViewer extends StatefulWidget {
  final GroupGalleryImage video;
  final Color accentColor;
  final String currentUserId;
  final String groupName;
  final String groupId;
  final Future<void> Function(String imageId) onDelete;

  const _FullscreenVideoViewer({
    required this.video,
    required this.accentColor,
    required this.currentUserId,
    required this.groupName,
    required this.groupId,
    required this.onDelete,
  });

  @override
  State<_FullscreenVideoViewer> createState() => _FullscreenVideoViewerState();
}

class _FullscreenVideoViewerState extends State<_FullscreenVideoViewer> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _isPlaying = false;
  bool _hasError = false;
  bool _overlayOn = true;
  bool _isDownloading = false;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _loadVideo(fromInitState: true);
  }

  Future<void> _loadVideo({bool fromInitState = false}) async {
    final generation = ++_loadGeneration;
    if (!fromInitState && mounted) {
      setState(() {
        _isInitialized = false;
        _hasError = false;
      });
    } else {
      _isInitialized = false;
      _hasError = false;
    }
    final loaded = await ChatVideoLoader.loadVideo(
      rawMediaData: widget.video.imageUrl,
      useCachedMedia: true,
      isCancelled: () => !mounted || generation != _loadGeneration,
    );
    if (!mounted || generation != _loadGeneration) {
      loaded?.controller.dispose();
      return;
    }
    if (loaded == null) {
      setState(() => _hasError = true);
      return;
    }

    final controller = loaded.controller;
    controller.addListener(() {
      if (mounted && generation == _loadGeneration) {
        final isPlaying = controller.value.isPlaying;
        if (isPlaying != _isPlaying) {
          setState(() => _isPlaying = isPlaying);
        }
      }
    });

    final old = _controller;
    setState(() {
      _controller = controller;
      _isInitialized = true;
      _hasError = false;
      controller.play();
      _isPlaying = true;
    });
    old?.dispose();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _togglePlay() {
    final controller = _controller;
    if (!_isInitialized || controller == null) return;
    setState(() {
      if (controller.value.isPlaying) {
        controller.pause();
        _isPlaying = false;
      } else {
        controller.play();
        _isPlaying = true;
      }
    });
  }

  Future<void> _downloadVideo() async {
    if (_isDownloading) return;
    setState(() => _isDownloading = true);
    AppSnackBar.show(context, message: '📥 Downloading video...');
    try {
      final dir = await getTemporaryDirectory();
      final ext = widget.video.imageUrl.split('?').first.split('.').last;
      final fileExt = ext.isNotEmpty && ext.length <= 4 ? ext : 'mp4';
      final path =
          '${dir.path}/gallery_video_${widget.video.imageId}.$fileExt';
      await Dio().download(widget.video.imageUrl, path);
      final saved = await GallerySaver.saveVideo(path);
      if (mounted) {
        AppSnackBar.show(
          context,
          message: saved == true
              ? '✅ Video saved to gallery!'
              : '⚠️ Failed to save video.',
        );
      }
    } catch (e) {
      log('Video download error: $e');
      if (mounted) {
        AppSnackBar.show(context, message: '⚠️ Could not download video.');
      }
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  Future<bool?> _confirmDelete() {
    return showDialog<bool>(
      context: context,
      builder: (_) => AiAlertDialog(
        backgroundColor: const Color(0xFF1E1A2E),
        accentColor: Colors.redAccent,
        badgeIcon: Icons.delete_outline_rounded,
        title: const Text(
          'Delete Video?',
          style: TextStyle(color: Colors.white),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DesktopMediaViewerShortcuts(
      onPlayPause: _togglePlay,
      onToggleFullscreen: () => setState(() => _overlayOn = !_overlayOn),
      onDelete: () async {
        final ok = await _confirmDelete();
        if (ok == true) {
          await widget.onDelete(widget.video.imageId);
          if (context.mounted) {
            Navigator.pop(context);
          }
        }
      },
      onEscape: () => Navigator.pop(context),
      accentColor: widget.accentColor,
      helpEntries: DesktopMediaViewerShortcuts.defaultMediaViewerHelp(
        isApple: isAppleDesktopPlatform(),
        hasPlayPause: true,
        hasSlideshow: false,
        hasBookmark: false,
        hasLens: false,
        hasWallpaper: false,
      ),
      child: Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _overlayOn = !_overlayOn),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Center(
              child: _isInitialized && _controller != null
                  ? AspectRatio(
                      aspectRatio: _controller!.value.aspectRatio,
                      child: VideoPlayer(_controller!),
                    )
                  : _hasError
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          color: Colors.redAccent,
                          size: 46,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Failed to load video',
                          style: TextStyle(color: Colors.white70, fontSize: 15),
                        ),
                        const SizedBox(height: 12),
                        TextButton.icon(
                          onPressed: _loadVideo,
                          icon: const Icon(
                            Icons.refresh_rounded,
                            color: Colors.white,
                          ),
                          label: const Text(
                            'Retry',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                      ],
                    )
                  : const CircularProgressIndicator(color: Colors.white),
            ),
            if (_isInitialized)
              GestureDetector(
                onTap: _togglePlay,
                child: AnimatedOpacity(
                  opacity: _overlayOn || !_isPlaying ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.5),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 48,
                    ),
                  ),
                ),
              ),

            // Top overlay bar
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AnimatedOpacity(
                opacity: _overlayOn ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.black87, Colors.transparent],
                    ),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              IconButton(
                                icon: const Icon(Icons.arrow_back_ios_new_rounded,
                                    color: Colors.white, size: 20),
                                onPressed: () => Navigator.pop(context),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      widget.video.uploadedByName,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      widget.groupName,
                                      style: const TextStyle(
                                          color: Colors.white60, fontSize: 11),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 2),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                IconButton(
                                  icon: const Icon(
                                    Icons.widgets_rounded,
                                    color: Color(0xFFFFD700),
                                  ),
                                  tooltip: 'Add Video to Home Widget',
                                  onPressed: () => WallpaperAndWidgetSheet.show(
                                    context,
                                    photoId: 'gal_${widget.video.imageId}',
                                    imageUrl: widget.video.imageUrl,
                                    thumbnailUrl:
                                        getCloudinaryVideoThumbnailUrl(
                                      widget.video.imageUrl,
                                    ),
                                    isVideo: true,
                                    title: (widget.video.caption
                                                ?.trim()
                                                .isNotEmpty ??
                                            false)
                                        ? widget.video.caption!.trim()
                                        : widget.groupName,
                                    subtitle: 'Queendom Gallery',
                                    groupId: widget.groupId,
                                    groupName: widget.groupName,
                                  ),
                                ),
                                IconButton(
                                  icon: _isDownloading
                                      ? SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: widget.accentColor),
                                        )
                                      : const Icon(Icons.download_rounded,
                                          color: Colors.white),
                                  tooltip: 'Download video',
                                  onPressed:
                                      _isDownloading ? null : _downloadVideo,
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline,
                                      color: Colors.redAccent),
                                  tooltip: 'Delete video',
                                  onPressed: () async {
                                    final ok = await _confirmDelete();
                                    if (ok == true) {
                                      await widget.onDelete(widget.video.imageId);
                                      if (context.mounted) {
                                        Navigator.pop(context);
                                      }
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
