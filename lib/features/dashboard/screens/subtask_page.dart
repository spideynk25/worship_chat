import 'dart:developer';
import 'dart:io';

import 'package:any_link_preview/any_link_preview.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/image_clipboard_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/flutter_material_bridge.dart';
import 'package:worship_chat/common/widgets/skeleton_loader.dart';
import 'package:worship_chat/features/dashboard/controller/todo_controller.dart';
import 'package:worship_chat/features/dashboard/providers/todo_providers.dart';
import 'package:worship_chat/features/dashboard/widgets/task_item_actions_helper.dart';
import 'package:worship_chat/models/subtasks.dart';

class SubtasksPage extends ConsumerStatefulWidget {
  final String taskId;
  final String taskTitle;
  final Future<List<File>> Function(BuildContext context)? imagePickerOverride;

  const SubtasksPage({
    super.key,
    required this.taskId,
    required this.taskTitle,
    this.imagePickerOverride,
  });

  @override
  ConsumerState<SubtasksPage> createState() => _SubtasksPageState();
}

class _SubtasksPageState extends ConsumerState<SubtasksPage> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final Set<String> _pendingDeletedIds = <String>{};

  final Set<String> _attachingSubtaskIds = <String>{};

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<List<File>> _pickPhotosForSubtask() async {
    if (widget.imagePickerOverride != null) {
      return widget.imagePickerOverride!(context);
    }
    return pickMultipleImagesFromGallery(context);
  }

  Future<void> _quickAttachPhotosToSubtask(SubtaskModel subtask) async {
    final subtaskId = subtask.id;
    if (subtaskId == null || _attachingSubtaskIds.contains(subtaskId)) return;

    final picked = await _pickPhotosForSubtask();
    if (!mounted || picked.isEmpty) return;

    setState(() => _attachingSubtaskIds.add(subtaskId));
    try {
      final controller = ref.read(todoControllerProvider.notifier);
      final uploadedUrls = await controller.uploadSubtaskPhotos(picked);
      if (!mounted) return;
      if (uploadedUrls.isEmpty) {
        AppSnackBar.error(
          context,
          'Could not upload photo(s). Please try again.',
        );
        return;
      }

      final mergedUrls = <String>[
        ...subtask.photoUrls,
        for (final url in uploadedUrls)
          if (!subtask.photoUrls.contains(url)) url,
      ];
      await controller.updateSubtask(
        id: subtaskId,
        title: subtask.title,
        description: subtask.description,
        completed: subtask.completed,
        photoUrls: mergedUrls,
        parentTaskId: widget.taskId,
      );
      if (!mounted) return;
      AppSnackBar.success(
        context,
        uploadedUrls.length == 1
            ? 'Photo attached to subtask'
            : '${uploadedUrls.length} photos attached to subtask',
      );
    } catch (e) {
      if (mounted) AppSnackBar.error(context, 'Failed attaching photo: $e');
    } finally {
      if (mounted) {
        setState(() => _attachingSubtaskIds.remove(subtaskId));
      }
    }
  }

  void _openPhotoViewer(SubtaskModel subtask, int initialIndex) {
    if (subtask.photoUrls.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _SubtaskPhotoViewerScreen(
          subtask: subtask,
          initialIndex: initialIndex,
          onDeletePhoto: subtask.id == null
              ? null
              : (url) async {
                  final nextUrls =
                      subtask.photoUrls.where((u) => u != url).toList();
                  await ref.read(todoControllerProvider.notifier).updateSubtask(
                        id: subtask.id!,
                        title: subtask.title,
                        description: subtask.description,
                        completed: subtask.completed,
                        photoUrls: nextUrls,
                        parentTaskId: widget.taskId,
                      );
                },
        ),
      ),
    );
  }

  Future<void> _copySubtaskPhoto(String url) async {
    await ImageClipboardService.copyImageWithFeedback(context, url);
  }

  void _showAddDialog() => _showSubtaskEditorDialog();

  void _showEditDialog(SubtaskModel subtask) =>
      _showSubtaskEditorDialog(existing: subtask);

  void _showSubtaskEditorDialog({SubtaskModel? existing}) {
    final isEdit = existing != null;
    if (isEdit) {
      _titleController.text = existing.title;
      _descriptionController.text = existing.description;
    } else {
      _titleController.clear();
      _descriptionController.clear();
    }

    final remoteUrls = List<String>.from(existing?.photoUrls ?? const []);
    final localFiles = <File>[];
    var isSaving = false;

    showAiModalBottomSheet(
      context: context,
      isScrollControlled: true,
      avoidKeyboard: true,
      scrollable: true,
      accentColor: isEdit ? accentOrange : tabColor,
      badgeIcon: isEdit ? Icons.edit_note_rounded : Icons.add_task_rounded,
      cueHint: isEdit ? 'editing this subtask' : 'adding a new subtask',
      contentPadding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
      builder: (bottomSheetContext) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          Future<void> addGalleryPhotos() async {
            if (isSaving) return;
            final picked = await _pickPhotosForSubtask();
            if (!sheetCtx.mounted || picked.isEmpty) return;
            setSheetState(() {
              for (final file in picked) {
                if (!localFiles.any((f) => f.path == file.path)) {
                  localFiles.add(file);
                }
              }
            });
          }

          Future<void> addCameraPhoto() async {
            if (isSaving) return;
            final file = await pickImageFromSource(
              sheetCtx,
              source: ImageSource.camera,
            );
            if (!sheetCtx.mounted || file == null) return;
            setSheetState(() {
              if (!localFiles.any((f) => f.path == file.path)) {
                localFiles.add(file);
              }
            });
          }

          final totalAttached = remoteUrls.length + localFiles.length;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: isEdit
                          ? null
                          : const LinearGradient(
                              colors: [tabColor, accentOrange],
                            ),
                      color: isEdit
                          ? accentOrange.withValues(alpha: 0.15)
                          : null,
                      borderRadius: BorderRadius.circular(12),
                      border: isEdit
                          ? Border.all(
                              color: accentOrange.withValues(alpha: 0.3),
                            )
                          : null,
                    ),
                    child: Icon(
                      isEdit ? Icons.edit_note_rounded : Icons.add_task_rounded,
                      color: isEdit ? accentOrange : Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isEdit ? 'Edit Subtask' : 'Add Subtask',
                        style: const TextStyle(
                          color: textColor,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        isEdit
                            ? 'Update title, notes, links, or photos'
                            : 'Add items with optional links or photos',
                        style: const TextStyle(color: greyColor, fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _titleController,
                autofocus: !isEdit,
                style: const TextStyle(color: textColor, fontSize: 15),
                decoration: InputDecoration(
                  labelText: 'Subtask Title',
                  hintText: isEdit
                      ? null
                      : 'e.g., Check microphones & sound check',
                  labelStyle: const TextStyle(color: greyColor),
                  hintStyle: TextStyle(
                    color: greyColor.withValues(alpha: 0.5),
                    fontSize: 13,
                  ),
                  filled: true,
                  fillColor: backgroundColor,
                  prefixIcon: Icon(
                    isEdit
                        ? Icons.edit_rounded
                        : Icons.check_circle_outline_rounded,
                    color: tabColor,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: dividerColor),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: tabColor, width: 1.6),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _descriptionController,
                maxLines: 2,
                style: const TextStyle(color: textColor, fontSize: 14),
                decoration: InputDecoration(
                  labelText: isEdit
                      ? 'Description / Links'
                      : 'Description / Links (Optional)',
                  hintText: isEdit
                      ? null
                      : 'Include details or paste URLs (https://...)',
                  labelStyle: const TextStyle(color: greyColor),
                  hintStyle: TextStyle(
                    color: greyColor.withValues(alpha: 0.5),
                    fontSize: 13,
                  ),
                  filled: true,
                  fillColor: backgroundColor,
                  prefixIcon: const Padding(
                    padding: EdgeInsets.only(bottom: 20),
                    child: Icon(Icons.link_rounded, color: accentOrange),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: dividerColor),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: accentOrange,
                      width: 1.6,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Text(
                    'Photos (Optional)',
                    style: TextStyle(
                      color: greyColor,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  if (!AppCapabilities.current.isDesktop)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: OutlinedButton.icon(
                        onPressed: isSaving ? null : addCameraPhoto,
                        icon: const Icon(Icons.photo_camera_rounded, size: 15),
                        label: const Text('Camera'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: accentOrange,
                          side: BorderSide(
                            color: accentOrange.withValues(alpha: 0.45),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  OutlinedButton.icon(
                    onPressed: isSaving ? null : addGalleryPhotos,
                    icon: const Icon(
                      Icons.add_photo_alternate_rounded,
                      size: 16,
                    ),
                    label: Text(
                      totalAttached == 0 ? 'Attach Photo' : 'Add More',
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: tabColor,
                      side: BorderSide(
                        color: tabColor.withValues(alpha: 0.5),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
              ),
              if (totalAttached > 0) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (int i = 0; i < remoteUrls.length; i++)
                      _AttachedPhotoDraftTile(
                        onCopy: () => _copySubtaskPhoto(remoteUrls[i]),
                        onRemove: isSaving
                            ? null
                            : () => setSheetState(
                                  () => remoteUrls.removeAt(i),
                                ),
                        child: _buildSubtaskPhotoImage(remoteUrls[i]),
                      ),
                    for (int i = 0; i < localFiles.length; i++)
                      _AttachedPhotoDraftTile(
                        onCopy: () => _copySubtaskPhoto(localFiles[i].path),
                        onRemove: isSaving
                            ? null
                            : () => setSheetState(
                                  () => localFiles.removeAt(i),
                                ),
                        child: Image.file(localFiles[i], fit: BoxFit.cover),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: isSaving
                          ? null
                          : () => Navigator.pop(bottomSheetContext),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: dividerColor),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                          color: greyColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [tabColor, accentOrange],
                        ),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: tabColor.withValues(alpha: 0.35),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ElevatedButton(
                        onPressed: isSaving
                            ? null
                            : () async {
                                final title = _titleController.text.trim();
                                final description =
                                    _descriptionController.text.trim();
                                if (title.isEmpty) return;

                                final navigator =
                                    Navigator.of(bottomSheetContext);
                                final controller =
                                    ref.read(todoControllerProvider.notifier);

                                setSheetState(() => isSaving = true);
                                try {
                                  final uploadedUrls = localFiles.isEmpty
                                      ? const <String>[]
                                      : await controller
                                          .uploadSubtaskPhotos(localFiles);
                                  if (localFiles.isNotEmpty &&
                                      uploadedUrls.isEmpty) {
                                    if (sheetCtx.mounted) {
                                      setSheetState(() => isSaving = false);
                                    }
                                    if (mounted) {
                                      AppSnackBar.error(
                                        context,
                                        'Could not upload photo(s). Please try again.',
                                      );
                                    }
                                    return;
                                  }

                                  final finalUrls = <String>[
                                    ...remoteUrls,
                                    for (final u in uploadedUrls)
                                      if (!remoteUrls.contains(u)) u,
                                  ];

                                  if (isEdit) {
                                    await controller.updateSubtask(
                                      id: existing.id!,
                                      title: title,
                                      description: description,
                                      completed: existing.completed,
                                      photoUrls: finalUrls,
                                      parentTaskId: widget.taskId,
                                    );
                                  } else {
                                    await controller.createSubtask(
                                      parentTaskId: widget.taskId,
                                      title: title,
                                      description: description,
                                      photoUrls: finalUrls,
                                    );
                                  }
                                  navigator.pop();
                                  if (!mounted) return;
                                  AppSnackBar.success(
                                    context,
                                    isEdit
                                        ? 'Subtask updated'
                                        : 'Subtask added',
                                  );
                                } catch (e) {
                                  if (sheetCtx.mounted) {
                                    setSheetState(() => isSaving = false);
                                  }
                                  if (!mounted) return;
                                  AppSnackBar.error(context, 'Error: $e');
                                }
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: isSaving
                            ? const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Saving...',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              )
                            : Text(
                                isEdit ? 'Save Changes' : 'Add Subtask',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          );
        },
      ),
    );
  }

  Future<bool> _confirmDeleteSubtaskDialog(SubtaskModel subtask) {
    return showTaskDeleteConfirmDialog(
      context,
      dialogTitle: 'Delete Subtask',
      message: 'Delete "${subtask.title}"?',
    );
  }

  Future<void> _deleteSubtaskConfirmed(SubtaskModel subtask) async {
    final id = subtask.id;
    if (id == null || id.isEmpty) return;

    if (mounted) {
      setState(() => _pendingDeletedIds.add(id));
    }
    try {
      await ref
          .read(todoControllerProvider.notifier)
          .deleteSubtask(id, widget.taskId);
      if (!mounted) return;
      final controllerState = ref.read(todoControllerProvider);
      if (controllerState.hasError) {
        setState(() => _pendingDeletedIds.remove(id));
        AppSnackBar.error(context, 'Failed to delete: ${controllerState.error}');
        return;
      }
      AppSnackBar.success(context, 'Subtask deleted');
    } catch (e) {
      if (mounted) {
        setState(() => _pendingDeletedIds.remove(id));
        AppSnackBar.error(context, 'Failed to delete: $e');
      }
    }
  }

  Future<void> _confirmDeleteSubtask(SubtaskModel subtask) async {
    final confirm = await _confirmDeleteSubtaskDialog(subtask);
    if (confirm && mounted) {
      await _deleteSubtaskConfirmed(subtask);
    }
  }

  Future<void> _launchURL(String url) async {
    try {
      String cleanUrl = url.trim();
      if (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://')) {
        cleanUrl = 'https://$cleanUrl';
      }
      log('Attempting to open URL: $cleanUrl');
      final uri = Uri.parse(cleanUrl);

      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (e) {
      log('Launch error: $e');
      if (mounted) {
        AppSnackBar.error(context, 'Could not open link: $url');
      }
    }
  }

  List<String> _extractUrls(String text) {
    final urlPattern = RegExp(
      r'(?:(?:https?|ftp):\/\/)?(?:www\.)?[-a-zA-Z0-9@:%._\+~#=]{1,256}\.[a-zA-Z0-9()]{1,6}\b(?:[-a-zA-Z0-9()@:%_\+.~#?&\/=]*)',
      caseSensitive: false,
    );
    return urlPattern.allMatches(text).map((m) => m.group(0)!).toList();
  }

  Widget _buildTextWithLinks(
    String text, {
    required bool isCompleted,
    required bool isDescription,
  }) {
    final urlPattern = RegExp(
      r'(?:(?:https?|ftp):\/\/)?(?:www\.)?[-a-zA-Z0-9@:%._\+~#=]{1,256}\.[a-zA-Z0-9()]{1,6}\b(?:[-a-zA-Z0-9()@:%_\+.~#?&\/=]*)',
      caseSensitive: false,
    );

    final matches = urlPattern.allMatches(text);

    if (matches.isEmpty) {
      return Text(
        text,
        style: TextStyle(
          fontSize: isDescription ? 13 : 15,
          color: isCompleted
              ? greyColor
              : (isDescription ? greyColor : textColor),
          fontWeight: isDescription ? FontWeight.normal : FontWeight.w600,
          decoration: isCompleted ? TextDecoration.lineThrough : null,
          decorationColor: greyColor,
          height: 1.35,
        ),
      );
    }

    final spans = <TextSpan>[];
    int currentPosition = 0;

    for (final match in matches) {
      if (match.start > currentPosition) {
        spans.add(
          TextSpan(
            text: text.substring(currentPosition, match.start),
            style: TextStyle(
              fontSize: isDescription ? 13 : 15,
              color: isCompleted
                  ? greyColor
                  : (isDescription ? greyColor : textColor),
              fontWeight: isDescription ? FontWeight.normal : FontWeight.w600,
              decoration: isCompleted ? TextDecoration.lineThrough : null,
              decorationColor: greyColor,
            ),
          ),
        );
      }

      final url = match.group(0)!;
      spans.add(
        TextSpan(
          text: url,
          style: TextStyle(
            fontSize: isDescription ? 13 : 15,
            color: tabColor,
            fontWeight: FontWeight.w600,
            decoration: isCompleted
                ? TextDecoration.lineThrough
                : TextDecoration.underline,
            decorationColor: tabColor,
          ),
          recognizer: TapGestureRecognizer()..onTap = () => _launchURL(url),
        ),
      );

      currentPosition = match.end;
    }

    if (currentPosition < text.length) {
      spans.add(
        TextSpan(
          text: text.substring(currentPosition),
          style: TextStyle(
            fontSize: isDescription ? 13 : 15,
            color: isCompleted
                ? greyColor
                : (isDescription ? greyColor : textColor),
            fontWeight: isDescription ? FontWeight.normal : FontWeight.w600,
            decoration: isCompleted ? TextDecoration.lineThrough : null,
            decorationColor: greyColor,
          ),
        ),
      );
    }

    return RichText(text: TextSpan(children: spans));
  }

  @override
  Widget build(BuildContext context) {
    final subtasksAsync = ref.watch(subtasksStreamProvider(widget.taskId));

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: appBarColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: textColor,
            size: 19,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.taskTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: textColor,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Text(
              'Subtasks & Links',
              style: TextStyle(color: greyColor, fontSize: 11),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: subtasksAsync.when(
          data: (subtasks) {
            final visibleSubtasks = subtasks
                .where((s) => s.id == null || !_pendingDeletedIds.contains(s.id))
                .toList();
            final total = visibleSubtasks.length;
            final completedCount =
                visibleSubtasks.where((s) => s.completed).length;
            final progress = total > 0 ? completedCount / total : 0.0;
            final percent = (progress * 100).toInt();

            return Column(
              children: [
                // ── Sleek Task Header Card ──────────────────────────────────
                if (total > 0)
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: mobileChatBoxColor,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: dividerColor),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  progress == 1.0
                                      ? Icons.check_circle_rounded
                                      : Icons.pie_chart_outline_rounded,
                                  size: 16,
                                  color: progress == 1.0
                                      ? Colors.greenAccent
                                      : tabColor,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '$completedCount of $total completed',
                                  style: const TextStyle(
                                    color: textColor,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: progress == 1.0
                                    ? Colors.greenAccent
                                        .withValues(alpha: 0.15)
                                    : tabColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: progress == 1.0
                                      ? Colors.greenAccent
                                          .withValues(alpha: 0.4)
                                      : tabColor.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Text(
                                '$percent%',
                                style: TextStyle(
                                  color: progress == 1.0
                                      ? Colors.greenAccent
                                      : tabColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: Container(
                            height: 6,
                            color: dividerColor,
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                return Stack(
                                  children: [
                                    AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 300),
                                      width: constraints.maxWidth * progress,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: progress == 1.0
                                              ? [Colors.green, Colors.teal]
                                              : [tabColor, accentOrange],
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // ── Subtask List ────────────────────────────────────────────
                Expanded(
                  child: visibleSubtasks.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32.0),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 76,
                                  height: 76,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        tabColor.withValues(alpha: 0.15),
                                        accentOrange.withValues(alpha: 0.15),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: tabColor.withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.checklist_rounded,
                                    size: 38,
                                    color: tabColor,
                                  ),
                                ),
                                const SizedBox(height: 18),
                                const Text(
                                  'No Subtasks Yet',
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'Add subtasks or paste links to organize this task.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: greyColor,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                ElevatedButton.icon(
                                  onPressed: _showAddDialog,
                                  icon: const Icon(
                                    Icons.add_rounded,
                                    color: Colors.white,
                                  ),
                                  label: const Text('Add Subtask'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: tabColor,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 12,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 85),
                          itemCount: visibleSubtasks.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final subtask = visibleSubtasks[index];
                            final isDone = subtask.completed;
                            final detectedUrls = [
                              ..._extractUrls(subtask.title),
                              ..._extractUrls(subtask.description),
                            ];

                            return SwipeToDeleteCard(
                              itemKey: ValueKey(
                                'subtask_${subtask.id ?? index}',
                              ),
                              onConfirmDelete: () =>
                                  _confirmDeleteSubtaskDialog(subtask),
                              onDeleted: () => _deleteSubtaskConfirmed(subtask),
                              child: Container(
                              decoration: BoxDecoration(
                                color: mobileChatBoxColor,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isDone
                                      ? Colors.greenAccent
                                          .withValues(alpha: 0.3)
                                      : dividerColor,
                                  width: isDone ? 1.2 : 1,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.2),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () {
                                    ref
                                        .read(todoControllerProvider.notifier)
                                        .toggleSubtaskCompletion(
                                          subtask.id!,
                                          subtask.completed,
                                          widget.taskId,
                                        );
                                  },
                                  onLongPress: () => copyTaskOrSubtaskText(
                                    context,
                                    title: subtask.title,
                                    description: subtask.description,
                                    itemLabel: 'Subtask',
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            // Checkbox
                                            GestureDetector(
                                              onTap: () {
                                                ref
                                                    .read(
                                                      todoControllerProvider
                                                          .notifier,
                                                    )
                                                    .toggleSubtaskCompletion(
                                                      subtask.id!,
                                                      subtask.completed,
                                                      widget.taskId,
                                                    );
                                              },
                                              child: AnimatedContainer(
                                                duration: const Duration(
                                                  milliseconds: 200,
                                                ),
                                                width: 24,
                                                height: 24,
                                                margin: const EdgeInsets.only(
                                                  top: 1,
                                                  right: 12,
                                                ),
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  gradient: isDone
                                                      ? const LinearGradient(
                                                          colors: [
                                                            tabColor,
                                                            accentOrange,
                                                          ],
                                                          begin:
                                                              Alignment.topLeft,
                                                          end: Alignment
                                                              .bottomRight,
                                                        )
                                                      : null,
                                                  color: isDone
                                                      ? null
                                                      : backgroundColor,
                                                  border: Border.all(
                                                    color: isDone
                                                        ? Colors.transparent
                                                        : dividerColor,
                                                    width: 1.8,
                                                  ),
                                                ),
                                                child: isDone
                                                    ? const Icon(
                                                        Icons.check_rounded,
                                                        size: 16,
                                                        color: Colors.white,
                                                      )
                                                    : null,
                                              ),
                                            ),

                                            // Text
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  _buildTextWithLinks(
                                                    subtask.title,
                                                    isCompleted: isDone,
                                                    isDescription: false,
                                                  ),
                                                  if (subtask
                                                      .description
                                                      .isNotEmpty) ...[
                                                    const SizedBox(height: 4),
                                                    _buildTextWithLinks(
                                                      subtask.description,
                                                      isCompleted: isDone,
                                                      isDescription: true,
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),

                                            if (subtask.id != null)
                                              _attachingSubtaskIds
                                                      .contains(subtask.id)
                                                  ? const Padding(
                                                      padding:
                                                          EdgeInsets.all(10),
                                                      child: SizedBox(
                                                        width: 18,
                                                        height: 18,
                                                        child:
                                                            CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                          color: tabColor,
                                                        ),
                                                      ),
                                                    )
                                                  : IconButton(
                                                      tooltip: 'Attach Photo',
                                                      visualDensity:
                                                          VisualDensity.compact,
                                                      icon: const Icon(
                                                        Icons
                                                            .add_photo_alternate_outlined,
                                                        color: greyColor,
                                                        size: 20,
                                                      ),
                                                      onPressed: () =>
                                                          _quickAttachPhotosToSubtask(
                                                        subtask,
                                                      ),
                                                    ),

                                            // More Menu
                                            PopupMenuButton<String>(
                                              icon: const Icon(
                                                Icons.more_vert_rounded,
                                                color: greyColor,
                                                size: 20,
                                              ),
                                              color: mobileChatBoxColor,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                side: const BorderSide(
                                                  color: dividerColor,
                                                ),
                                              ),
                                              itemBuilder: (context) => [
                                                const PopupMenuItem(
                                                  value: 'copy',
                                                  child: Row(
                                                    children: [
                                                      Icon(
                                                        Icons.copy_rounded,
                                                        size: 18,
                                                        color: textColor,
                                                      ),
                                                      SizedBox(width: 8),
                                                      Text(
                                                        'Copy',
                                                        style: TextStyle(
                                                          color: textColor,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const PopupMenuItem(
                                                  value: 'attach_photo',
                                                  child: Row(
                                                    children: [
                                                      Icon(
                                                        Icons
                                                            .add_photo_alternate_rounded,
                                                        size: 18,
                                                        color: tabColor,
                                                      ),
                                                      SizedBox(width: 8),
                                                      Text(
                                                        'Attach Photo',
                                                        style: TextStyle(
                                                          color: textColor,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const PopupMenuItem(
                                                  value: 'edit',
                                                  child: Row(
                                                    children: [
                                                      Icon(
                                                        Icons.edit_outlined,
                                                        size: 18,
                                                        color: textColor,
                                                      ),
                                                      SizedBox(width: 8),
                                                      Text(
                                                        'Edit',
                                                        style: TextStyle(
                                                          color: textColor,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const PopupMenuItem(
                                                  value: 'delete',
                                                  child: Row(
                                                    children: [
                                                      Icon(
                                                        Icons
                                                            .delete_outline_rounded,
                                                        size: 18,
                                                        color:
                                                            Colors.redAccent,
                                                      ),
                                                      SizedBox(width: 8),
                                                      Text(
                                                        'Delete',
                                                        style: TextStyle(
                                                          color:
                                                              Colors.redAccent,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                              onSelected: (val) {
                                                if (val == 'copy') {
                                                  copyTaskOrSubtaskText(
                                                    context,
                                                    title: subtask.title,
                                                    description:
                                                        subtask.description,
                                                    itemLabel: 'Subtask',
                                                  );
                                                } else if (val ==
                                                    'attach_photo') {
                                                  _quickAttachPhotosToSubtask(
                                                    subtask,
                                                  );
                                                } else if (val == 'edit') {
                                                  _showEditDialog(subtask);
                                                } else if (val == 'delete') {
                                                  _confirmDeleteSubtask(
                                                    subtask,
                                                  );
                                                }
                                              },
                                            ),
                                          ],
                                        ),

                                        // ── Attached Photos ─────────────────
                                        if (subtask.photoUrls.isNotEmpty) ...[
                                          const SizedBox(height: 10),
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              left: 36,
                                            ),
                                            child: Wrap(
                                              spacing: 8,
                                              runSpacing: 8,
                                              children: [
                                                for (int pIdx = 0;
                                                    pIdx <
                                                        subtask
                                                            .photoUrls.length;
                                                    pIdx++)
                                                  _SubtaskAttachedPhotoTile(
                                                    url: subtask
                                                        .photoUrls[pIdx],
                                                    onTap: () =>
                                                        _openPhotoViewer(
                                                      subtask,
                                                      pIdx,
                                                    ),
                                                    onCopy: () =>
                                                        _copySubtaskPhoto(
                                                      subtask.photoUrls[pIdx],
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ],

                                        // ── Link Preview (Restored!) ────────
                                        if (detectedUrls.isNotEmpty) ...[
                                          const SizedBox(height: 10),
                                          ...detectedUrls.map((url) {
                                            return Container(
                                              margin: const EdgeInsets.only(
                                                left: 36,
                                                top: 6,
                                              ),
                                              decoration: BoxDecoration(
                                                color: backgroundColor,
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                border: Border.all(
                                                  color: dividerColor,
                                                ),
                                              ),
                                              clipBehavior: Clip.antiAlias,
                                              child: FlutterMaterialBridge(
                                                child: AnyLinkPreview(
                                                link: url,
                                                displayDirection:
                                                    UIDirection
                                                        .uiDirectionHorizontal,
                                                showMultimedia: true,
                                                bodyMaxLines: 2,
                                                previewHeight: 100,
                                                bodyTextOverflow:
                                                    TextOverflow.ellipsis,
                                                backgroundColor:
                                                    backgroundColor,
                                                titleStyle: const TextStyle(
                                                  color: tabColor,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 12,
                                                ),
                                                bodyStyle: const TextStyle(
                                                  color: greyColor,
                                                  fontSize: 11,
                                                ),
                                                errorWidget: Container(
                                                  padding:
                                                      const EdgeInsets.all(10),
                                                  child: Row(
                                                    children: [
                                                      const Icon(
                                                        Icons.link_rounded,
                                                        size: 16,
                                                        color: tabColor,
                                                      ),
                                                      const SizedBox(width: 8),
                                                      Expanded(
                                                        child: Text(
                                                          url,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style:
                                                              const TextStyle(
                                                            color: tabColor,
                                                            fontSize: 12,
                                                            decoration:
                                                                TextDecoration
                                                                    .underline,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              ),
                                            );
                                          }),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
          loading: () => const SubtasksPageSkeleton(),
          error: (error, stack) => Center(
            child: Text(
              'Error: $error',
              style: const TextStyle(color: Colors.redAccent),
            ),
          ),
        ),
      ),
      floatingActionButton: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [tabColor, accentOrange],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: tabColor.withValues(alpha: 0.4),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(30),
            onTap: _showAddDialog,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20, vertical: 13),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_rounded, color: Colors.white, size: 22),
                  SizedBox(width: 8),
                  Text(
                    'Add Subtask',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _buildSubtaskPhotoImage(String url, {BoxFit fit = BoxFit.cover}) {
  final clean = url.trim();
  if (!clean.startsWith('http://') && !clean.startsWith('https://')) {
    final localFile = File(clean.replaceFirst('file://', ''));
    if (localFile.existsSync()) {
      return Image.file(
        localFile,
        fit: fit,
        errorBuilder: (_, _, _) => const Icon(
          Icons.broken_image_outlined,
          color: greyColor,
          size: 24,
        ),
      );
    }
  }
  return CachedNetworkImage(
    imageUrl: clean,
    fit: fit,
    placeholder: (_, _) => const Center(
      child: SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2, color: tabColor),
      ),
    ),
    errorWidget: (_, _, _) => const Center(
      child: Icon(
        Icons.broken_image_outlined,
        color: greyColor,
        size: 24,
      ),
    ),
  );
}

class _SubtaskAttachedPhotoTile extends StatelessWidget {
  final String url;
  final VoidCallback onTap;
  final VoidCallback onCopy;

  const _SubtaskAttachedPhotoTile({
    required this.url,
    required this.onTap,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Container(
        width: 76,
        height: 76,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: tabColor.withValues(alpha: 0.35)),
          color: backgroundColor,
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              onLongPress: onCopy,
              onSecondaryTap: onCopy,
              child: _buildSubtaskPhotoImage(url),
            ),
            Positioned(
              right: 3,
              bottom: 3,
              child: Tooltip(
                message: 'Copy Photo',
                child: Material(
                  color: Colors.black.withValues(alpha: 0.72),
                  shape: CircleBorder(
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.25),
                      width: 0.8,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onCopy,
                    child: const SizedBox(
                      width: 26,
                      height: 26,
                      child: Icon(
                        Icons.copy_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AttachedPhotoDraftTile extends StatelessWidget {
  final Widget child;
  final VoidCallback? onRemove;
  final VoidCallback? onCopy;

  const _AttachedPhotoDraftTile({
    required this.child,
    this.onRemove,
    this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 72,
      height: 72,
      child: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            onLongPress: onCopy,
            onSecondaryTap: onCopy,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: dividerColor),
                color: backgroundColor,
              ),
              clipBehavior: Clip.antiAlias,
              child: child,
            ),
          ),
          if (onRemove != null)
            Positioned(
              top: 3,
              right: 3,
              child: GestureDetector(
                onTap: onRemove,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: const BoxDecoration(
                    color: Colors.black87,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    color: Colors.white,
                    size: 13,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SubtaskPhotoViewerScreen extends StatefulWidget {
  final SubtaskModel subtask;
  final int initialIndex;
  final Future<void> Function(String url)? onDeletePhoto;

  const _SubtaskPhotoViewerScreen({
    required this.subtask,
    required this.initialIndex,
    this.onDeletePhoto,
  });

  @override
  State<_SubtaskPhotoViewerScreen> createState() =>
      _SubtaskPhotoViewerScreenState();
}

class _SubtaskPhotoViewerScreenState extends State<_SubtaskPhotoViewerScreen> {
  late final PageController _pageController;
  late List<String> _urls;
  late int _index;
  bool _isCopying = false;

  @override
  void initState() {
    super.initState();
    _urls = List<String>.from(widget.subtask.photoUrls);
    _index = _urls.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, _urls.length - 1);
    _pageController = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _copyCurrent() async {
    if (_urls.isEmpty || _isCopying) return;
    setState(() => _isCopying = true);
    try {
      await ImageClipboardService.copyImageWithFeedback(
        context,
        _urls[_index],
      );
    } finally {
      if (mounted) {
        setState(() => _isCopying = false);
      }
    }
  }

  Future<void> _deleteCurrent() async {
    if (_urls.isEmpty || widget.onDeletePhoto == null) return;
    final targetUrl = _urls[_index];
    final confirmed = await showTaskDeleteConfirmDialog(
      context,
      dialogTitle: 'Remove Photo',
      message: 'Remove this photo from "${widget.subtask.title}"?',
    );
    if (!confirmed || !mounted) return;
    await widget.onDeletePhoto!(targetUrl);
    if (!mounted) return;
    setState(() {
      _urls.removeAt(_index);
      if (_index >= _urls.length && _urls.isNotEmpty) {
        _index = _urls.length - 1;
      }
    });
    if (_urls.isEmpty) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.75),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.subtask.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
            if (_urls.length > 1)
              Text(
                '${_index + 1} / ${_urls.length}',
                style: const TextStyle(color: Colors.white70, fontSize: 11.5),
              ),
          ],
        ),
        actions: [
          if (_urls.isNotEmpty)
            IconButton(
              tooltip: 'Copy Image',
              icon: _isCopying
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.copy_rounded, color: Colors.white),
              onPressed: _isCopying ? null : _copyCurrent,
            ),
          if (widget.onDeletePhoto != null && _urls.isNotEmpty)
            IconButton(
              tooltip: 'Remove Photo',
              icon: const Icon(
                Icons.delete_outline_rounded,
                color: Colors.redAccent,
              ),
              onPressed: _deleteCurrent,
            ),
        ],
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: _urls.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (_, idx) => GestureDetector(
          onLongPress: _copyCurrent,
          onSecondaryTap: _copyCurrent,
          child: InteractiveViewer(
            minScale: 0.8,
            maxScale: 4.0,
            child: Center(
              child: _buildSubtaskPhotoImage(_urls[idx], fit: BoxFit.contain),
            ),
          ),
        ),
      ),
      bottomNavigationBar: _urls.isEmpty
          ? null
          : Container(
              color: Colors.black.withValues(alpha: 0.78),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Center(
                    heightFactor: 1,
                    child: OutlinedButton.icon(
                      onPressed: _isCopying ? null : _copyCurrent,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.28),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                      icon: const Icon(Icons.copy_rounded, size: 17),
                      label: const Text(
                        'Copy Image',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
