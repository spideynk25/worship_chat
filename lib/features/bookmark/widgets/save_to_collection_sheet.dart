import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/desktop_layout.dart';
import 'package:worship_chat/features/bookmark/controller/bookmark_controller.dart';
import 'package:worship_chat/models/bookmark_collection_model.dart';

/// Modal bottom sheet to save/organize or move a bookmark across collections.
class SaveToCollectionSheet extends ConsumerStatefulWidget {
  final String bookmarkId;
  final String imageUrl;
  final String userId;
  final bool isMoveMode;
  final String? sourceCollectionId;
  final String? sourceCollectionName;

  const SaveToCollectionSheet({
    super.key,
    required this.bookmarkId,
    required this.imageUrl,
    required this.userId,
    this.isMoveMode = false,
    this.sourceCollectionId,
    this.sourceCollectionName,
  });

  static Future<void> show({
    required BuildContext context,
    required String bookmarkId,
    required String imageUrl,
    required String userId,
  }) {
    return showAdaptiveModalDialogOrSheet<void>(
      context: context,
      maxDialogWidth: 520,
      builder: (_) => SaveToCollectionSheet(
        bookmarkId: bookmarkId,
        imageUrl: imageUrl,
        userId: userId,
      ),
    );
  }

  /// Opens the sheet in move mode and returns the destination collection if moved.
  static Future<BookmarkCollectionModel?> showMove({
    required BuildContext context,
    required String bookmarkId,
    required String imageUrl,
    required String userId,
    String? sourceCollectionId,
    String? sourceCollectionName,
  }) {
    return showAdaptiveModalDialogOrSheet<BookmarkCollectionModel?>(
      context: context,
      maxDialogWidth: 520,
      builder: (_) => SaveToCollectionSheet(
        bookmarkId: bookmarkId,
        imageUrl: imageUrl,
        userId: userId,
        isMoveMode: true,
        sourceCollectionId: sourceCollectionId,
        sourceCollectionName: sourceCollectionName,
      ),
    );
  }

  @override
  ConsumerState<SaveToCollectionSheet> createState() =>
      _SaveToCollectionSheetState();
}

class _SaveToCollectionSheetState extends ConsumerState<SaveToCollectionSheet> {
  final TextEditingController _newCollectionCtrl = TextEditingController();
  bool _isCreating = false;
  bool _isMoving = false;
  List<BookmarkCollectionModel> _latestCollections = const [];

  @override
  void dispose() {
    _newCollectionCtrl.dispose();
    super.dispose();
  }

  List<String> _sourceIdsForMove(
    List<BookmarkCollectionModel> allCollections, {
    required String excludeTargetId,
  }) {
    final explicitSource = widget.sourceCollectionId?.trim();
    if (explicitSource != null && explicitSource.isNotEmpty) {
      return explicitSource == excludeTargetId ? const [] : [explicitSource];
    }
    return allCollections
        .where(
          (c) => c.containsBookmark(widget.bookmarkId) && c.id != excludeTargetId,
        )
        .map((c) => c.id)
        .toList();
  }

  Future<void> _moveToExistingCollection(
    BookmarkCollectionModel target,
    List<BookmarkCollectionModel> allCollections,
  ) async {
    if (_isMoving || _isCreating) return;
    final currentMemberIds = allCollections
        .where((c) => c.containsBookmark(widget.bookmarkId))
        .map((c) => c.id)
        .toList();

    if (widget.sourceCollectionId == null &&
        target.containsBookmark(widget.bookmarkId) &&
        currentMemberIds.length == 1) {
      AppSnackBar.show(
        context,
        message: 'Already in "${target.name}"',
        type: SnackBarType.info,
      );
      return;
    }

    setState(() => _isMoving = true);
    final removeIds = _sourceIdsForMove(
      allCollections,
      excludeTargetId: target.id,
    );
    final ok = await ref
        .read(bookmarkControllerProvider)
        .moveBookmarkToCollection(
          bookmarkId: widget.bookmarkId,
          targetCollectionId: target.id,
          removeFromCollectionIds: removeIds,
        );
    if (!mounted) return;
    setState(() => _isMoving = false);

    if (ok) {
      AppSnackBar.show(context, message: 'Moved to "${target.name}"');
      Navigator.pop(context, target);
    } else {
      AppSnackBar.show(
        context,
        message: 'Could not move bookmark to "${target.name}"',
        type: SnackBarType.error,
      );
    }
  }

  Future<void> _createNewCollection() async {
    final name = _newCollectionCtrl.text.trim();
    if (name.isEmpty) return;

    setState(() => _isCreating = true);
    final ctrl = ref.read(bookmarkControllerProvider);
    final col = await ctrl.createCollection(
          name: name,
          initialBookmarkIds: [widget.bookmarkId],
          coverImageUrl: widget.imageUrl,
        );

    if (col != null && widget.isMoveMode) {
      final removeIds = _sourceIdsForMove(
        _latestCollections,
        excludeTargetId: col.id,
      );
      if (removeIds.isNotEmpty) {
        await ctrl.moveBookmarkToCollection(
          bookmarkId: widget.bookmarkId,
          targetCollectionId: col.id,
          removeFromCollectionIds: removeIds,
        );
      }
    }

    if (mounted) {
      setState(() {
        _isCreating = false;
        _newCollectionCtrl.clear();
      });
      if (col != null) {
        if (widget.isMoveMode) {
          AppSnackBar.show(context, message: 'Moved to "${col.name}"');
          Navigator.pop(context, col);
        } else {
          AppSnackBar.show(context, message: 'Created collection "${col.name}"');
        }
      }
    }
  }

  void _showCreateDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AiAlertDialog(
        backgroundColor: const Color(0xFF1E1A2D),
        accentColor: tabColor,
        badgeIcon: Icons.create_new_folder_outlined,
        title: const Text(
          'New Collection',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: _newCollectionCtrl,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'Collection name',
            hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.4)),
            enabledBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
            ),
            focusedBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: tabColor, width: 2),
            ),
          ),
          onSubmitted: (_) {
            Navigator.pop(ctx);
            _createNewCollection();
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: tabColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              _createNewCollection();
            },
            child: const Text('Create', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasSourceName = widget.sourceCollectionName?.trim().isNotEmpty == true;
    final headerTitle =
        widget.isMoveMode ? 'Move to Collection' : 'Save to Collection';
    final headerSubtitle = widget.isMoveMode
        ? (hasSourceName
            ? 'Move from "${widget.sourceCollectionName!.trim()}" to another folder'
            : 'Choose a destination collection')
        : 'Tap to add or remove from folders';

    return AiCompanionBottomSheet(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.78,
      ),
      accentColor: tabColor,
      badgeIcon: widget.isMoveMode
          ? Icons.drive_file_move_rounded
          : Icons.bookmark_add_rounded,
      cueHint: widget.isMoveMode
          ? 'moving bookmark to another collection'
          : 'saving to your collections',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: CachedNetworkImage(
                      imageUrl:
                          getOriginalHighQualityImageUrl(widget.imageUrl),
                      width: 44,
                      height: 44,
                      fit: BoxFit.cover,
                      memCacheWidth: 144,
                      memCacheHeight: 144,
                      errorWidget: (_, _, _) => Container(
                        width: 44,
                        height: 44,
                        color: Colors.grey[900],
                        child: const Icon(
                          Icons.broken_image_outlined,
                          color: Colors.white38,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          headerTitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          headerSubtitle,
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            const Divider(color: Colors.white12, height: 1),

            // "+ New Collection" Button Row
            ListTile(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tabColor.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: tabColor.withValues(alpha: 0.4),
                    width: 1.5,
                  ),
                ),
                child: const Icon(Icons.add_rounded, color: tabColor, size: 24),
              ),
              title: const Text(
                'New Collection',
                style: TextStyle(
                  color: tabColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              subtitle: Text(
                widget.isMoveMode
                    ? 'Create a new folder and move this photo there'
                    : 'Create a new folder for this photo',
                style: const TextStyle(color: Colors.white54, fontSize: 11),
              ),
              trailing: _isCreating
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: tabColor,
                      ),
                    )
                  : null,
              onTap: (_isCreating || _isMoving) ? null : _showCreateDialog,
            ),

            const Divider(color: Colors.white10, height: 1),

            // Collections List
            Flexible(
              child: StreamBuilder<List<BookmarkCollectionModel>>(
                stream: ref
                    .watch(bookmarkControllerProvider)
                    .collectionsForUser(widget.userId),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: CircularProgressIndicator(color: tabColor),
                      ),
                    );
                  }

                  final collections = snapshot.data ?? [];
                  _latestCollections = collections;
                  final visibleCollections =
                      (widget.isMoveMode && widget.sourceCollectionId != null)
                          ? collections
                              .where((c) => c.id != widget.sourceCollectionId)
                              .toList()
                          : collections;

                  if (visibleCollections.isEmpty) {
                    final noOtherCollections = widget.isMoveMode &&
                        widget.sourceCollectionId != null &&
                        collections.isNotEmpty;
                    return Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.folder_open_rounded,
                            size: 48,
                            color: Colors.white.withValues(alpha: 0.3),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            noOtherCollections
                                ? 'No other collections yet'
                                : 'No collections yet',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            noOtherCollections
                                ? 'Tap "New Collection" above to create another folder.'
                                : 'Tap "New Collection" above to create your first folder.',
                            style: const TextStyle(
                              color: Colors.white38,
                              fontSize: 12,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.builder(
                    shrinkWrap: true,
                    itemCount: visibleCollections.length,
                    itemBuilder: (context, index) {
                      final col = visibleCollections[index];
                      final isSelected =
                          col.containsBookmark(widget.bookmarkId);

                      return ListTile(
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFF242036),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.1),
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: col.coverImageUrl != null &&
                                  col.coverImageUrl!.isNotEmpty
                              ? CachedNetworkImage(
                                  imageUrl: getOriginalHighQualityImageUrl(
                                      col.coverImageUrl!),
                                  fit: BoxFit.cover,
                                  memCacheWidth: 128,
                                  memCacheHeight: 128,
                                  errorWidget: (_, _, _) => const Icon(
                                    Icons.folder_rounded,
                                    color: accentOrange,
                                    size: 20,
                                  ),
                                )
                              : const Icon(
                                  Icons.folder_rounded,
                                  color: accentOrange,
                                  size: 20,
                                ),
                        ),
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(
                                col.name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (widget.isMoveMode && isSelected) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: tabColor.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'Current',
                                  style: TextStyle(
                                    color: tabColor,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        subtitle: Text(
                          '${col.count} item${col.count == 1 ? '' : 's'}',
                          style: TextStyle(
                            color: Colors.grey[400],
                            fontSize: 12,
                          ),
                        ),
                        trailing: widget.isMoveMode
                            ? Icon(
                                Icons.drive_file_move_outlined,
                                color: isSelected ? Colors.white38 : tabColor,
                                size: 22,
                              )
                            : Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isSelected
                                      ? tabColor
                                      : Colors.transparent,
                                  border: Border.all(
                                    color: isSelected
                                        ? tabColor
                                        : Colors.white.withValues(alpha: 0.3),
                                    width: 2,
                                  ),
                                ),
                                child: isSelected
                                    ? const Icon(
                                        Icons.check,
                                        color: Colors.white,
                                        size: 16,
                                      )
                                    : null,
                              ),
                        onTap: () async {
                          if (widget.isMoveMode) {
                            await _moveToExistingCollection(col, collections);
                            return;
                          }
                          await ref
                              .read(bookmarkControllerProvider)
                              .toggleBookmarkInCollection(
                                collectionId: col.id,
                                bookmarkId: widget.bookmarkId,
                                isInCollection: isSelected,
                              );
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
    );
  }
}

