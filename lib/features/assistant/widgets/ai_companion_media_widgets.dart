import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:gallery_saver_plus/gallery_saver.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:photo_view/photo_view.dart';
import 'package:worship_chat/common/utils/file_messages.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/chat/widgets/forward_message_sheet.dart';

typedef AiMediaActionSubmit = void Function(
  String displayPrompt,
  List<AiMediaRequest> requests,
);

/// Materializes an [AiChatMediaAttachment] into a local temp file when possible
/// so saving to gallery or uploading for forwarding shares one code path.
Future<File?> _materializeAttachmentTempFile(
  AiChatMediaAttachment attachment,
) async {
  final dir = await getTemporaryDirectory();
  final ts = DateTime.now().millisecondsSinceEpoch;

  if (attachment.isAsset) {
    final assetPath = attachment.imageUrl.substring(6);
    final ext = assetPath.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
    final data = await rootBundle.load(assetPath);
    final file = File('${dir.path}/ai_asset_$ts.$ext');
    await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
    return file;
  }

  if (attachment.isLocalFile) {
    final src = File(attachment.imageUrl);
    if (!await src.exists()) return null;
    final lower = attachment.imageUrl.toLowerCase();
    final ext = lower.endsWith('.png')
        ? 'png'
        : lower.endsWith('.webp')
            ? 'webp'
            : 'jpg';
    final copy = File('${dir.path}/ai_local_$ts.$ext');
    await src.copy(copy.path);
    return copy;
  }

  final highUrl = getOriginalHighQualityImageUrl(attachment.imageUrl);
  final ext = getImageExtensionFromUrl(highUrl);
  final outPath = '${dir.path}/ai_remote_$ts.$ext';
  await Dio().download(
    highUrl,
    outPath,
    options: Options(
      responseType: ResponseType.bytes,
      followRedirects: true,
    ),
  );
  return File(outPath);
}

/// Saves [attachment] to the device's `Worship Chat` gallery album.
Future<void> saveAiAttachmentToDevice({
  required BuildContext context,
  required AiChatMediaAttachment attachment,
}) async {
  File? tempFile;
  try {
    tempFile = await _materializeAttachmentTempFile(attachment);
    if (tempFile == null) {
      if (context.mounted) {
        showSnackBar(context: context, content: 'Image file is unavailable.');
      }
      return;
    }
    final saved = await GallerySaver.saveImage(
      tempFile.path,
      albumName: 'Worship Chat',
      toDcim: false,
    );
    if (context.mounted) {
      showSnackBar(
        context: context,
        content: saved == true
            ? 'Saved image to Worship Chat album'
            : 'Could not save image to gallery',
      );
    }
  } catch (e) {
    if (context.mounted) {
      showSnackBar(context: context, content: 'Save failed: $e');
    }
  } finally {
    if (tempFile != null && await tempFile.exists()) {
      try {
        await tempFile.delete();
      } catch (_) {}
    }
  }
}

/// Opens [ForwardMessageSheet] for [attachment], uploading local/asset images
/// to Cloudinary first if needed so any Group or 1-to-1 chat receives an HTTPS URL.
Future<void> forwardAiAttachment({
  required BuildContext context,
  required AiChatMediaAttachment attachment,
  VoidCallback? onBeforeOpenSheet,
}) async {
  String shareUrl = attachment.imageUrl.trim();
  File? tempFile;
  try {
    if (!attachment.isRemote) {
      if (context.mounted) {
        showSnackBar(context: context, content: 'Preparing image...');
      }
      if (attachment.isLocalFile) {
        final localFile = File(shareUrl);
        if (!await localFile.exists()) {
          if (context.mounted) {
            showSnackBar(context: context, content: 'Local image not found.');
          }
          return;
        }
        shareUrl =
            await uploadImageToCloudinary(localFile, 'ai_generated') ?? '';
      } else {
        tempFile = await _materializeAttachmentTempFile(attachment);
        if (tempFile != null) {
          shareUrl =
              await uploadImageToCloudinary(tempFile, 'ai_generated') ?? '';
        }
      }
    }

    if (shareUrl.isEmpty) {
      if (context.mounted) {
        showSnackBar(
          context: context,
          content: 'Could not upload image for forwarding.',
        );
      }
      return;
    }

    onBeforeOpenSheet?.call();
    if (!context.mounted) return;
    await ForwardMessageSheet.show(
      context,
      ForwardMessagePayload(
        text: attachment.caption?.trim().isNotEmpty == true
            ? attachment.caption!.trim()
            : attachment.effectiveBadgeLabel,
        messageType: 'image',
        fileMessageData: shareUrl,
        caption: attachment.caption,
        isFromGallery: attachment.sourceType == AiMediaSourceType.gallery,
        sourceGroupId: attachment.groupId,
        sourceGroupName: attachment.groupName,
      ),
    );
  } catch (e) {
    if (context.mounted) {
      showSnackBar(context: context, content: 'Forward failed: $e');
    }
  } finally {
    if (tempFile != null && await tempFile.exists()) {
      try {
        await tempFile.delete();
      } catch (_) {}
    }
  }
}

Widget buildAiAttachmentImageWidget(
  AiChatMediaAttachment attachment, {
  BoxFit fit = BoxFit.cover,
  double? width,
  double? height,
  Color accentColor = const Color(0xFFFF6B9D),
}) {
  Widget errorBox() => Container(
        width: width,
        height: height ?? 150,
        color: const Color(0xFF1D1932),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.broken_image_outlined,
                color: accentColor.withValues(alpha: 0.7), size: 28),
            const SizedBox(height: 6),
            const Text(
              'Image unavailable',
              style: TextStyle(color: Colors.white54, fontSize: 11),
            ),
          ],
        ),
      );

  if (attachment.isAsset) {
    return Image.asset(
      attachment.imageUrl.substring(6),
      fit: fit,
      width: width,
      height: height,
      errorBuilder: (_, _, _) => errorBox(),
    );
  }
  if (attachment.isLocalFile) {
    return Image.file(
      File(attachment.imageUrl),
      fit: fit,
      width: width,
      height: height,
      errorBuilder: (_, _, _) => errorBox(),
    );
  }
  return CachedNetworkImage(
    imageUrl: attachment.imageUrl,
    fit: fit,
    width: width,
    height: height,
    placeholder: (_, _) => Container(
      width: width,
      height: height ?? 170,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF1F1B35),
            accentColor.withValues(alpha: 0.14),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.image_outlined,
        color: accentColor.withValues(alpha: 0.65),
        size: 28,
      ),
    ),
    errorWidget: (_, _, _) => errorBox(),
  );
}

/// Renders one or more attached images inside an AI chat message bubble.
class AiCompanionMediaGrid extends StatelessWidget {
  final List<AiChatMediaAttachment> attachments;
  final AiCharacterProfile profile;
  final BuildContext? navigationContext;
  final VoidCallback? onBeforeNavigate;

  const AiCompanionMediaGrid({
    super.key,
    required this.attachments,
    required this.profile,
    this.navigationContext,
    this.onBeforeNavigate,
  });

  @override
  Widget build(BuildContext context) {
    if (attachments.isEmpty) return const SizedBox.shrink();
    if (attachments.length == 1) {
      return _AiMediaAttachmentCard(
        attachment: attachments.first,
        profile: profile,
        imageHeight: 215,
        navigationContext: navigationContext,
        onBeforeNavigate: onBeforeNavigate,
      );
    }

    return Column(
      children: [
        for (int i = 0; i < attachments.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _AiMediaAttachmentCard(
                  attachment: attachments[i],
                  profile: profile,
                  imageHeight: 138,
                  compact: true,
                  navigationContext: navigationContext,
                  onBeforeNavigate: onBeforeNavigate,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: i + 1 < attachments.length
                    ? _AiMediaAttachmentCard(
                        attachment: attachments[i + 1],
                        profile: profile,
                        imageHeight: 138,
                        compact: true,
                        navigationContext: navigationContext,
                        onBeforeNavigate: onBeforeNavigate,
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _AiMediaAttachmentCard extends StatelessWidget {
  final AiChatMediaAttachment attachment;
  final AiCharacterProfile profile;
  final double imageHeight;
  final bool compact;
  final BuildContext? navigationContext;
  final VoidCallback? onBeforeNavigate;

  const _AiMediaAttachmentCard({
    required this.attachment,
    required this.profile,
    required this.imageHeight,
    this.compact = false,
    this.navigationContext,
    this.onBeforeNavigate,
  });

  IconData _sourceIcon(AiMediaSourceType type) {
    switch (type) {
      case AiMediaSourceType.generated:
        return Icons.auto_awesome_rounded;
      case AiMediaSourceType.gallery:
        return Icons.collections_rounded;
      case AiMediaSourceType.chat:
        return Icons.chat_bubble_outline_rounded;
      case AiMediaSourceType.groupProfile:
        return Icons.groups_rounded;
      case AiMediaSourceType.userProfile:
      case AiMediaSourceType.companionAvatar:
        return Icons.account_circle_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final actionContext = navigationContext ?? context;
    final caption = attachment.caption?.trim() ?? '';
    final showCaption = !compact &&
        caption.isNotEmpty &&
        caption.toLowerCase() != attachment.effectiveBadgeLabel.toLowerCase();

    return Container(
      key: Key('ai_media_card_${attachment.id}'),
      decoration: BoxDecoration(
        color: const Color(0xFF100E1D),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: profile.primaryColor.withValues(alpha: 0.34),
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () {
              onBeforeNavigate?.call();
              Navigator.of(actionContext).push(
                MaterialPageRoute<void>(
                  builder: (_) => AiMediaFullScreenViewer(
                    attachment: attachment,
                    profile: profile,
                  ),
                ),
              );
            },
            child: Stack(
              children: [
                SizedBox(
                  height: imageHeight,
                  width: double.infinity,
                  child: buildAiAttachmentImageWidget(
                    attachment,
                    fit: BoxFit.cover,
                    width: double.infinity,
                    height: imageHeight,
                    accentColor: profile.primaryColor,
                  ),
                ),
                Positioned(
                  left: 8,
                  top: 8,
                  right: 8,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xCC110F1D),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: profile.primaryColor.withValues(alpha: 0.45),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _sourceIcon(attachment.sourceType),
                            size: 12,
                            color: profile.softColor,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              attachment.effectiveBadgeLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            color: const Color(0xFF151226),
            child: Row(
              children: [
                if (showCaption)
                  Expanded(
                    child: Text(
                      caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                      ),
                    ),
                  )
                else
                  const Spacer(),
                _CompactMediaButton(
                  icon: Icons.forward_to_inbox_rounded,
                  tooltip: 'Forward image',
                  label: compact ? null : 'Forward',
                  color: profile.softColor,
                  onTap: () => forwardAiAttachment(
                    context: actionContext,
                    attachment: attachment,
                    onBeforeOpenSheet: onBeforeNavigate,
                  ),
                ),
                const SizedBox(width: 6),
                _CompactMediaButton(
                  icon: Icons.download_rounded,
                  tooltip: 'Save image',
                  label: compact ? null : 'Save',
                  color: Colors.white70,
                  onTap: () => saveAiAttachmentToDevice(
                    context: actionContext,
                    attachment: attachment,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactMediaButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final String? label;
  final Color color;
  final VoidCallback onTap;

  const _CompactMediaButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
    this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: label != null ? 8 : 6,
              vertical: 4,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 13.5, color: color),
                if (label != null) ...[
                  const SizedBox(width: 4),
                  Text(
                    label!,
                    style: TextStyle(
                      color: color,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AiMediaFullScreenViewer extends StatelessWidget {
  final AiChatMediaAttachment attachment;
  final AiCharacterProfile profile;

  const AiMediaFullScreenViewer({
    super.key,
    required this.attachment,
    required this.profile,
  });

  ImageProvider _imageProvider() {
    if (attachment.isAsset) {
      return AssetImage(attachment.imageUrl.substring(6));
    }
    if (attachment.isLocalFile) {
      return FileImage(File(attachment.imageUrl));
    }
    return CachedNetworkImageProvider(
      getOriginalHighQualityImageUrl(attachment.imageUrl),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: const Color(0xCC12101E),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              attachment.effectiveBadgeLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            if ((attachment.caption?.trim().isNotEmpty ?? false) &&
                attachment.caption!.trim().toLowerCase() !=
                    attachment.effectiveBadgeLabel.toLowerCase())
              Text(
                attachment.caption!.trim(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: profile.softColor.withValues(alpha: 0.9),
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Forward image',
            icon: const Icon(Icons.forward_to_inbox_rounded),
            onPressed: () => forwardAiAttachment(
              context: context,
              attachment: attachment,
            ),
          ),
          IconButton(
            tooltip: 'Save image',
            icon: const Icon(Icons.download_rounded),
            onPressed: () => saveAiAttachmentToDevice(
              context: context,
              attachment: attachment,
            ),
          ),
        ],
      ),
      body: PhotoView(
        imageProvider: _imageProvider(),
        minScale: PhotoViewComputedScale.contained,
        maxScale: PhotoViewComputedScale.covered * 4,
        backgroundDecoration: const BoxDecoration(color: Colors.black),
        errorBuilder: (_, _, _) => Center(
          child: Text(
            'Could not load image',
            style: TextStyle(color: profile.softColor),
          ),
        ),
      ),
    );
  }
}

/// Shared bottom sheet for triggering AI image creation or fetching photos
/// from Worship Chat galleries, chats, and user/group profile pictures.
Future<void> showAiMediaQuickActionsSheet({
  required BuildContext context,
  required AiCharacterProfile profile,
  required AiMediaActionSubmit onSubmit,
}) async {
  final promptCtrl = TextEditingController();
  try {
    await showAiModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      scrollable: true,
      accentColor: profile.primaryColor,
      badgeIcon: Icons.add_photo_alternate_rounded,
      cueHint: 'creating or sending an image',
      contentPadding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      builder: (sheetCtx) {
        void pick(String displayPrompt, List<AiMediaRequest> reqs) {
          Navigator.pop(sheetCtx);
          onSubmit(displayPrompt, reqs);
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  color: profile.softColor,
                  size: 19,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Ask ${profile.shortName} for Images',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'CREATE AI ARTWORK',
              style: TextStyle(
                color: profile.softColor.withValues(alpha: 0.8),
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: promptCtrl,
                    style: const TextStyle(color: Colors.white, fontSize: 13.5),
                    decoration: InputDecoration(
                      hintText: 'Describe an image to create...',
                      hintStyle: const TextStyle(
                        color: Colors.white38,
                        fontSize: 13,
                      ),
                      filled: true,
                      fillColor: const Color(0xFF1A172D),
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: profile.primaryColor.withValues(alpha: 0.35),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: profile.primaryColor.withValues(alpha: 0.25),
                        ),
                      ),
                    ),
                    onSubmitted: (val) {
                      final trimmed = val.trim();
                      pick(
                        trimmed.isEmpty
                            ? 'Create an image of your own choice'
                            : 'Create an image: $trimmed',
                        [
                          AiMediaRequest(
                            type: AiMediaRequestType.generateImage,
                            prompt: trimmed.isEmpty ? null : trimmed,
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () {
                    final trimmed = promptCtrl.text.trim();
                    pick(
                      trimmed.isEmpty
                          ? 'Create an image of your own choice'
                          : 'Create an image: $trimmed',
                      [
                        AiMediaRequest(
                          type: AiMediaRequestType.generateImage,
                          prompt: trimmed.isEmpty ? null : trimmed,
                        ),
                      ],
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: profile.primaryColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Create',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _QuickMediaSection(
              title: 'FROM GALLERIES & CHATS',
              profile: profile,
              chips: [
                (
                  label: 'Latest Gallery Photo',
                  icon: Icons.collections_rounded,
                  onTap: () => pick(
                    'Send me the latest photo from gallery',
                    const [
                      AiMediaRequest(
                        type: AiMediaRequestType.galleryImage,
                        pick: AiMediaPickStrategy.latest,
                      ),
                    ],
                  ),
                ),
                (
                  label: 'Random Gallery Photo',
                  icon: Icons.shuffle_rounded,
                  onTap: () => pick(
                    'Send me a random photo from gallery',
                    const [
                      AiMediaRequest(
                        type: AiMediaRequestType.galleryImage,
                        pick: AiMediaPickStrategy.random,
                      ),
                    ],
                  ),
                ),
                (
                  label: 'Latest Chat Photo',
                  icon: Icons.chat_bubble_outline_rounded,
                  onTap: () => pick(
                    'Send me the latest photo from chats',
                    const [
                      AiMediaRequest(
                        type: AiMediaRequestType.chatImage,
                        targetType: 'auto',
                        pick: AiMediaPickStrategy.latest,
                      ),
                    ],
                  ),
                ),
                (
                  label: 'Random Chat Photo',
                  icon: Icons.forum_outlined,
                  onTap: () => pick(
                    'Send me a random photo from chats',
                    const [
                      AiMediaRequest(
                        type: AiMediaRequestType.chatImage,
                        targetType: 'auto',
                        pick: AiMediaPickStrategy.random,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _QuickMediaSection(
              title: 'PROFILE PICTURES',
              profile: profile,
              chips: [
                (
                  label: 'My Profile Pic',
                  icon: Icons.person_outline_rounded,
                  onTap: () => pick(
                    'Send my profile pic',
                    const [
                      AiMediaRequest(
                        type: AiMediaRequestType.profilePic,
                        targetType: 'self',
                        targetName: 'me',
                      ),
                    ],
                  ),
                ),
                (
                  label: 'Group Profile Pics',
                  icon: Icons.groups_outlined,
                  onTap: () => pick(
                    'Send group profile pics',
                    const [
                      AiMediaRequest(
                        type: AiMediaRequestType.profilePic,
                        targetType: 'group',
                        count: 3,
                      ),
                    ],
                  ),
                ),
                (
                  label: 'User Profile Pics',
                  icon: Icons.badge_outlined,
                  onTap: () => pick(
                    'Send user profile pics',
                    const [
                      AiMediaRequest(
                        type: AiMediaRequestType.profilePic,
                        targetType: 'user',
                        count: 3,
                      ),
                    ],
                  ),
                ),
                (
                  label: '${profile.shortName} Avatar',
                  icon: Icons.auto_awesome_outlined,
                  onTap: () => pick(
                    'Send your avatar pic',
                    const [
                      AiMediaRequest(
                        type: AiMediaRequestType.profilePic,
                        targetType: 'companion',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  } finally {
    promptCtrl.dispose();
  }
}

class _QuickMediaSection extends StatelessWidget {
  final String title;
  final AiCharacterProfile profile;
  final List<({String label, IconData icon, VoidCallback onTap})> chips;

  const _QuickMediaSection({
    required this.title,
    required this.profile,
    required this.chips,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: profile.softColor.withValues(alpha: 0.8),
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.9,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: chips
              .map(
                (c) => ActionChip(
                  avatar: Icon(c.icon, size: 15, color: profile.softColor),
                  label: Text(
                    c.label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  backgroundColor: const Color(0xFF1F1B35),
                  side: BorderSide(
                    color: profile.primaryColor.withValues(alpha: 0.35),
                  ),
                  onPressed: c.onTap,
                ),
              )
              .toList(),
        ),
      ],
    );
  }
}
