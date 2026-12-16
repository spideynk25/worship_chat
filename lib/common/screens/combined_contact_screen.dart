import 'dart:async';
import 'dart:developer';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/skeleton_loader.dart';
import 'package:worship_chat/features/chat/controller/chat_controller.dart';
import 'package:worship_chat/features/chat/screens/one_to_one_chat_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:worship_chat/features/status/controller/status_controller.dart';
import 'package:worship_chat/features/status/widgets/status_stories_strip.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:worship_chat/models/chat_contact.dart';
import 'package:worship_chat/models/user_model.dart';
import 'package:worship_chat/common/widgets/user_avatar.dart';
import 'package:worship_chat/features/dashboard/widgets/group_shortcuts_grid.dart';
import 'package:worship_chat/features/dashboard/widgets/recent_gallery_photos_section.dart';

class CombinedContactsScreen extends ConsumerStatefulWidget {
  final bool isAllChats;
  const CombinedContactsScreen({super.key, required this.isAllChats});

  @override
  ConsumerState<CombinedContactsScreen> createState() =>
      _CombinedContactsScreenState();
}

class _CombinedContactsScreenState
    extends ConsumerState<CombinedContactsScreen> {
  final GlobalKey<RecentGalleryPhotosSectionState> _recentGalleryKey =
      GlobalKey<RecentGalleryPhotosSectionState>();
  Stream<List<ChatContact>>? _contactsStream;
  Completer<void>? _contactsRefreshCompleter;

  @override
  void initState() {
    super.initState();
    _initStream();
  }

  @override
  void didUpdateWidget(covariant CombinedContactsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isAllChats != widget.isAllChats) {
      _initStream();
    }
  }

  void _initStream() {
    _contactsStream = (widget.isAllChats
            ? ref.read(chatControllerProvider).fetchAllContacts()
            : ref.read(chatControllerProvider).chatContacts())
        .asBroadcastStream();
  }

  Future<void> _handleRefresh() async {
    try {
      HapticFeedback.lightImpact();

      // Reload statuses and 1:1 chats stream cleanly without double-subscribing.
      ref.invalidate(statusStreamProvider);
      final completer = Completer<void>();
      _contactsRefreshCompleter = completer;
      if (mounted) {
        setState(() => _initStream());
      } else {
        completer.complete();
      }

      final contactsRefreshFuture = completer.future.timeout(
        const Duration(milliseconds: 1500),
        onTimeout: () {
          if (identical(_contactsRefreshCompleter, completer)) {
            _contactsRefreshCompleter = null;
          }
        },
      );

      final galleryRefreshFuture =
          _recentGalleryKey.currentState?.refresh() ?? Future<void>.value();

      await Future.wait([
        contactsRefreshFuture,
        galleryRefreshFuture,
      ]);
    } catch (e) {
      log('❌ Error refreshing chats & recent gallery: $e');
    }
  }

  String _safeResolveCurrentUid() {
    final fromHive = safeCurrentUserId();
    if (fromHive != null && fromHive.isNotEmpty) return fromHive;
    if (Firebase.apps.isNotEmpty) {
      try {
        return FirebaseAuth.instance.currentUser?.uid ?? '';
      } catch (_) {}
    }
    return '';
  }

  String _safeResolveProfilePic() {
    try {
      if (Hive.isBoxOpen('userBox')) {
        return Hive.box<UserModel>('userBox').get('currentUser')?.profilePic ??
            '';
      }
    } catch (_) {}
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final currentUserUid = _safeResolveCurrentUid();
    final currentUserProfilePic = _safeResolveProfilePic();

    return RefreshIndicator(
      color: tabColor,
      backgroundColor: const Color(0xFF1B1528),
      onRefresh: _handleRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Status / Stories row ───────────────────────────────────
            LiveUserProfileBuilder(
              userId: currentUserUid,
              fallbackUrl: currentUserProfilePic,
              builder: (context, liveMyPic, _, _) => StatusStoriesStrip(
                currentUserUid: currentUserUid,
                currentUserProfilePic: liveMyPic ?? '',
              ),
            ),

            // ── Chats list ─────────────────────────────────────────────
            StreamBuilder<List<ChatContact>>(
              initialData: ref
                  .read(chatControllerProvider)
                  .getCachedContacts(isAllChats: widget.isAllChats),
              stream: _contactsStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.active ||
                    (snapshot.connectionState == ConnectionState.done &&
                        snapshot.hasData)) {
                  final pending = _contactsRefreshCompleter;
                  if (pending != null && !pending.isCompleted) {
                    _contactsRefreshCompleter = null;
                    pending.complete();
                  }
                }
                if (snapshot.connectionState == ConnectionState.waiting &&
                    (!snapshot.hasData || snapshot.data!.isEmpty)) {
                  return const ContactListSkeleton();
                }
                if (!snapshot.hasData ||
                    snapshot.data == null ||
                    snapshot.data!.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: Text("No Chats Found")),
                  );
                }

                return ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: snapshot.data!.length,
                  itemBuilder: (context, index) {
                    final chat = snapshot.data![index];
                    final hasUnread =
                        chat.unseenCount != null && chat.unseenCount != false;

                    return LiveUserProfileBuilder(
                      userId: chat.uid,
                      fallbackUrl: chat.profilePic,
                      fallbackName: chat.name,
                      builder: (context, livePic, liveName, _) => Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => OneToOneChatScreen(
                                name: liveName,
                                uid: chat.uid,
                                fcmToken: chat.fcmToken ?? "",
                                unseenCount: chat.unseenCount,
                                profilePic: livePic,
                                chatBackgroundUrl: chat.chatBackgroundUrl,
                              ),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                GestureDetector(
                                  onTap: livePic != null
                                      ? () => _showProfilePicDialog(
                                            context,
                                            livePic,
                                            liveName,
                                            chat.uid,
                                          )
                                      : null,
                                  child: Hero(
                                    tag: 'profile_pic_${chat.uid}',
                                    child: UserAvatar(url: livePic, radius: 27),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        liveName,
                                        style: TextStyle(
                                          fontWeight: hasUnread
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          fontSize: 15,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        chat.lastMessage ?? "",
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: hasUnread
                                              ? Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.color
                                                    ?.withValues(alpha: 0.7)
                                              : Colors.grey,
                                          fontWeight: hasUnread
                                              ? FontWeight.w500
                                              : FontWeight.normal,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      chat.timeSent != null
                                          ? DateFormat.jm().format(chat.timeSent!)
                                          : '',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: hasUnread ? tabColor : Colors.grey,
                                        fontWeight: hasUnread
                                            ? FontWeight.w600
                                            : FontWeight.normal,
                                      ),
                                    ),
                                    if (hasUnread) ...[
                                      const SizedBox(height: 5),
                                      Container(
                                        width: 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: tabColor,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),

            // ── Group Shortcuts (Down the one to one chats) ───────────────────
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 18),
              child: GroupShortcutsGrid(currentUserId: currentUserUid),
            ),

            // ── Recently Added Photos in Gallery ─────────────────────────────
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 32),
              child: RecentGalleryPhotosSection(
                key: _recentGalleryKey,
                currentUserId: currentUserUid,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Profile pic full-screen preview ────────────────────────────────────────

  void _showProfilePicDialog(
    BuildContext context,
    String url,
    String name,
    String uid,
  ) {
    showDialog(
      context: context,
      barrierColor: Colors.black87,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(
                name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Hero(
              tag: 'profile_pic_$uid',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: CachedNetworkImage(
                  imageUrl: sanitizeMediaUrl(url) ?? url,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => Container(
                    height: 300,
                    color: Colors.white10,
                    child: const Center(
                      child: CircularProgressIndicator(
                        color: Colors.white54,
                        strokeWidth: 1.5,
                      ),
                    ),
                  ),
                  errorWidget: (_, _, _) => Container(
                    height: 200,
                    color: Colors.white10,
                    child: const Icon(
                      Icons.person,
                      color: Colors.white30,
                      size: 60,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white12,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white24),
                ),
                child: const Text(
                  "Close",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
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
