import 'dart:async';
import 'dart:developer';
import 'dart:io';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/skeleton_loader.dart';
import 'package:worship_chat/features/chat/controller/chat_controller.dart';
import 'package:worship_chat/features/chat/screens/one_to_one_chat_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:worship_chat/features/status/controller/status_controller.dart';
import 'package:worship_chat/features/status/repository/status_repository.dart';
import 'package:worship_chat/features/status/screens/view_status_screen.dart';
import 'package:worship_chat/features/status/screens/confirm_status_screen.dart';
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

  /// Returns the index of the first status in [statuses] that the current
  /// user has NOT seen yet. Falls back to 0 if all are seen.
  int _firstUnseenIndex(
    List<Map<String, dynamic>> statuses,
    String currentUserUid,
  ) {
    for (int i = 0; i < statuses.length; i++) {
      final seenBy = Map<String, dynamic>.from(
        statuses[i]['seenBy'] as Map? ?? {},
      );
      if (!seenBy.containsKey(currentUserUid)) return i;
    }
    // All seen — start from the beginning so the user can re-watch
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final statusAsync = ref.watch(statusStreamProvider);
    final currentUserUid = _safeResolveCurrentUid();

    // Read current user's profile pic from Hive (same source as HomeScreen)
    final currentUserProfilePic = _safeResolveProfilePic();

    // Cache-first: prioritize stream data, or fallback instantly to memory/Hive cache
    final List<Map<String, dynamic>> statuses =
        statusAsync.value ?? StatusRepository.getCachedStatuses();
    final bool isInitialLoading = statusAsync.isLoading && statuses.isEmpty;

    // Group by uid
    final Map<String, List<Map<String, dynamic>>> userStatusMap = {};
    for (var s in statuses) {
      userStatusMap.putIfAbsent(s['uid'] as String, () => []).add(s);
    }

    // Sort: contacts with unseen stories first, then by most recent status
    final grouped = userStatusMap.entries.toList()
      ..sort((a, b) {
        final aStatuses = a.value;
        final bStatuses = b.value;
        final aAllSeen = aStatuses.every(
          (s) => (s['seenBy'] as Map? ?? {}).containsKey(currentUserUid),
        );
        final bAllSeen = bStatuses.every(
          (s) => (s['seenBy'] as Map? ?? {}).containsKey(currentUserUid),
        );
        // Unseen first
        if (!aAllSeen && bAllSeen) return -1;
        if (aAllSeen && !bAllSeen) return 1;
        // Then most recent last-status first
        final aTime = (aStatuses.last['timeCreated'] as Timestamp).toDate();
        final bTime = (bStatuses.last['timeCreated'] as Timestamp).toDate();
        return bTime.compareTo(aTime);
      });

    // Pull out the current user's own statuses if any
    final myStatuses = userStatusMap[currentUserUid] ?? [];
    final hasMyStatus = myStatuses.isNotEmpty;

    // Other contacts only (exclude current user from story strip)
    final otherStatuses =
        grouped.where((e) => e.key != currentUserUid).toList();

    final int extraItems =
        otherStatuses.isNotEmpty ? otherStatuses.length : 1;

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
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 108,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    itemCount: 1 + extraItems,
                    itemBuilder: (context, index) {
                      // ── Slot 0: My Status (ALWAYS interactive on frame 0) ──
                      if (index == 0) {
                        return _MyStatusCard(
                          hasStatus: hasMyStatus,
                          myStatuses: myStatuses,
                          currentUserProfilePic: currentUserProfilePic,
                          onAdd: () => _pickAndOpenMedia(context),
                          onView: () => Navigator.pushNamed(
                            context,
                            ViewStatusesScreen.routeName,
                            arguments: {
                              "statuses": myStatuses,
                              // Own statuses always start from 0
                              "initialIndex": 0,
                            },
                          ),
                        );
                      }

                      // ── Contact stories (if any) ────────────────────────
                      final contactIndex = index - 1;
                      if (contactIndex < otherStatuses.length) {
                        final entry = otherStatuses[contactIndex];
                        final userStatuses = entry.value;
                        final latest = userStatuses.last;
                        final total = userStatuses.length;
                        final seen = userStatuses.where((s) {
                          final seenBy = Map<String, dynamic>.from(
                            s['seenBy'] as Map? ?? {},
                          );
                          return seenBy.containsKey(currentUserUid);
                        }).length;

                        // ✅ Start from first unseen status
                        final initialIndex = _firstUnseenIndex(
                          userStatuses,
                          currentUserUid,
                        );

                        return _ContactStoryCard(
                          profilePic: latest['profilePic'] as String,
                          userName: latest['userName'] as String,
                          segmentCount: total,
                          seenCount: seen,
                          isVideo:
                              (latest['mediaType'] as String?) == 'video',
                          onTap: () => Navigator.pushNamed(
                            context,
                            ViewStatusesScreen.routeName,
                            arguments: {
                              "statuses": userStatuses,
                              // ✅ Jump straight to first unseen
                              "initialIndex": initialIndex,
                            },
                          ),
                        );
                      }

                      // ── Initial loading shimmer outline ─────────────────
                      if (isInitialLoading) {
                        return const _StorySkeletonPill();
                      }

                      // ── Clean empty state prompt when no contact stories ─
                      return _buildEmptyStoryPrompt(context, hasMyStatus);
                    },
                  ),
                ),
                Divider(
                  color: Colors.grey.withValues(alpha: 0.12),
                  thickness: 1,
                  indent: 14,
                  endIndent: 14,
                ),
              ],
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
                    final pic = chat.profilePic;
                    final hasUnread =
                        chat.unseenCount != null && chat.unseenCount != false;

                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => OneToOneChatScreen(
                              name: chat.name,
                              uid: chat.uid,
                              fcmToken: chat.fcmToken ?? "",
                              unseenCount: chat.unseenCount,
                              profilePic: chat.profilePic,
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
                              onTap: pic != null
                                  ? () => _showProfilePicDialog(
                                      context,
                                      pic,
                                      chat.name,
                                      chat.uid,
                                    )
                                  : null,
                              child: Hero(
                                tag: 'profile_pic_${chat.uid}',
                                child: UserAvatar(url: pic, radius: 27),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    chat.name,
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

  // ── WhatsApp-style media picker bottom sheet ─────────────────────────────

  Widget _buildEmptyStoryPrompt(BuildContext context, bool hasMyStatus) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(left: 6, right: 14),
        child: GestureDetector(
          onTap: () => _pickAndOpenMedia(context),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: tabColor.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.add_photo_alternate_outlined,
                    size: 16,
                    color: tabColor,
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasMyStatus
                          ? "Add another update"
                          : "Share your daily story",
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "Disappears after 24 hours",
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.white.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickAndOpenMedia(BuildContext context) async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _StatusPickerSheet(
        onFilesPicked: (List<File> files, bool isVideo) {
          if (!context.mounted || files.isEmpty) return;
          Navigator.pushNamed(
            context,
            ConfirmStatusScreen.routeName,
            arguments: {
              'files': files,
              'file': files.first,
              'isVideo': isVideo,
            },
          );
        },
      ),
    );
  }
}

// ── My Status card ──────────────────────────────────────────────────────────

class _MyStatusCard extends StatelessWidget {
  final bool hasStatus;
  final List<Map<String, dynamic>> myStatuses;
  final String currentUserProfilePic;
  final VoidCallback onAdd;
  final VoidCallback onView;

  const _MyStatusCard({
    required this.hasStatus,
    required this.myStatuses,
    required this.currentUserProfilePic,
    required this.onAdd,
    required this.onView,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPress: hasStatus ? onAdd : null,
      onTap: hasStatus ? onView : onAdd,
      child: Container(
        width: 72,
        margin: const EdgeInsets.only(right: 12),
        child: Column(
          children: [
            SizedBox(
              width: 68,
              height: 68,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: hasStatus
                          ? Border.all(color: tabColor, width: 2.5)
                          : Border.all(
                              color: Colors.grey.withValues(alpha: 0.35),
                              width: 1.5,
                            ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(3),
                    child: ClipOval(
                      child: hasStatus
                          ? CachedNetworkImage(
                              imageUrl: sanitizeMediaUrl(
                                    myStatuses.last['statusUrl']?.toString(),
                                  ) ??
                                  '',
                              width: 62,
                              height: 62,
                              fit: BoxFit.cover,
                              memCacheWidth: 160,
                              memCacheHeight: 160,
                              placeholder: (_, _) => _placeholder(),
                              errorWidget: (_, _, _) => _placeholder(),
                            )
                          : _placeholder(),
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: GestureDetector(
                      onTap: onAdd,
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: tabColor,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Theme.of(context).scaffoldBackgroundColor,
                            width: 2,
                          ),
                        ),
                        child: const Icon(
                          Icons.add,
                          color: Colors.white,
                          size: 14,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              "My Story",
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: tabColor,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder() {
    return UserAvatar(
      url: currentUserProfilePic.isNotEmpty ? currentUserProfilePic : null,
      radius: 31,
    );
  }
}

// ── Story skeleton placeholder for rare uncached loads ───────────────────────

class _StorySkeletonPill extends StatelessWidget {
  const _StorySkeletonPill();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(
          2,
          (i) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                      width: 2,
                    ),
                  ),
                  child: Center(
                    child: Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.04),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: 44,
                  height: 8,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Contact story card ──────────────────────────────────────────────────────

class _ContactStoryCard extends StatelessWidget {
  final String profilePic;
  final String userName;
  final int segmentCount;
  final int seenCount;
  final bool isVideo;
  final VoidCallback onTap;

  const _ContactStoryCard({
    required this.profilePic,
    required this.userName,
    required this.segmentCount,
    required this.seenCount,
    required this.isVideo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final allSeen = seenCount == segmentCount;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 72,
        margin: const EdgeInsets.only(right: 12),
        child: Column(
          children: [
            SizedBox(
              width: 68,
              height: 68,
              child: CustomPaint(
                painter: _RingPainter(
                  segments: segmentCount,
                  seen: seenCount,
                  unseenColor: tabColor,
                  seenColor: Colors.grey.shade400,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(3.5),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      ClipOval(
                        child: CachedNetworkImage(
                          imageUrl: profilePic,
                          width: 61,
                          height: 61,
                          fit: BoxFit.cover,
                          placeholder: (_, _) => Container(
                            width: 61,
                            height: 61,
                            color: tabColor.withValues(alpha: 0.08),
                          ),
                          errorWidget: (_, _, _) => Container(
                            width: 61,
                            height: 61,
                            color: tabColor.withValues(alpha: 0.1),
                            child: Icon(
                              Icons.person,
                              color: tabColor,
                              size: 28,
                            ),
                          ),
                        ),
                      ),
                      if (isVideo)
                        Positioned(
                          bottom: 2,
                          right: 2,
                          child: Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 11,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              userName,
              style: TextStyle(
                fontSize: 11,
                fontWeight: allSeen ? FontWeight.w400 : FontWeight.w600,
                color: allSeen ? Colors.grey : null,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// ── WhatsApp-style status picker sheet ─────────────────────────────────────

class _StatusPickerSheet extends StatelessWidget {
  final void Function(List<File> files, bool isVideo) onFilesPicked;

  const _StatusPickerSheet({required this.onFilesPicked});

  Future<void> _pickFromCamera(BuildContext context) async {
    Navigator.pop(context);
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _CameraTypeSheet(onFilesPicked: onFilesPicked),
    );
  }

  Future<void> _pickFromGallery(BuildContext context) async {
    Navigator.pop(context);
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _GalleryTypeSheet(onFilesPicked: onFilesPicked),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          color: Color(0xFF1F1F1F),
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Add to status',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _PickerOption(
                  icon: Icons.camera_alt_rounded,
                  label: 'Camera',
                  color: const Color(0xFF00BFA5),
                  onTap: () => _pickFromCamera(context),
                ),
                _PickerOption(
                  icon: Icons.photo_library_rounded,
                  label: 'Gallery',
                  color: const Color(0xFF7C4DFF),
                  onTap: () => _pickFromGallery(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

// ── Camera type picker (Photo vs Video) ────────────────────────────────────

class _CameraTypeSheet extends StatelessWidget {
  final void Function(List<File> files, bool isVideo) onFilesPicked;

  const _CameraTypeSheet({required this.onFilesPicked});

  Future<void> _takePhoto(BuildContext context) async {
    Navigator.pop(context);
    final picked = await ImagePicker().pickImage(
      source: ImageSource.camera,
      imageQuality: 90,
    );
    if (picked == null) return;
    onFilesPicked([File(picked.path)], false);
  }

  Future<void> _recordVideo(BuildContext context) async {
    Navigator.pop(context);
    final picked = await ImagePicker().pickVideo(source: ImageSource.camera);
    if (picked == null) return;
    onFilesPicked([File(picked.path)], true);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          color: Color(0xFF1F1F1F),
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Camera',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _PickerOption(
                  icon: Icons.photo_camera_rounded,
                  label: 'Photo',
                  color: const Color(0xFF00BFA5),
                  onTap: () => _takePhoto(context),
                ),
                _PickerOption(
                  icon: Icons.videocam_rounded,
                  label: 'Video',
                  color: const Color(0xFFE53935),
                  onTap: () => _recordVideo(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

// ── Gallery type picker (Photo vs Video) ───────────────────────────────────

class _GalleryTypeSheet extends StatelessWidget {
  final void Function(List<File> files, bool isVideo) onFilesPicked;

  const _GalleryTypeSheet({required this.onFilesPicked});

  Future<void> _pickPhoto(BuildContext context) async {
    Navigator.pop(context);
    try {
      final pickedList = await ImagePicker().pickMultiImage(
        imageQuality: 90,
      );
      if (pickedList.isEmpty) return;
      onFilesPicked(pickedList.map((x) => File(x.path)).toList(), false);
    } catch (e) {
      log('Error picking multiple photos: $e');
    }
  }

  Future<void> _pickVideo(BuildContext context) async {
    Navigator.pop(context);
    try {
      final picked = await ImagePicker().pickVideo(source: ImageSource.gallery);
      if (picked == null) return;
      onFilesPicked([File(picked.path)], true);
    } catch (e) {
      log('Error picking video: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          color: Color(0xFF1F1F1F),
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Gallery',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _PickerOption(
                  icon: Icons.photo_library_rounded,
                  label: 'Photo',
                  color: const Color(0xFF7C4DFF),
                  onTap: () => _pickPhoto(context),
                ),
                _PickerOption(
                  icon: Icons.video_library_rounded,
                  label: 'Video',
                  color: const Color(0xFFE53935),
                  onTap: () => _pickVideo(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

// ── Reusable picker option tile ─────────────────────────────────────────────

class _PickerOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _PickerOption({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
              border: Border.all(color: color.withValues(alpha: 0.4), width: 1.5),
            ),
            child: Icon(icon, color: color, size: 28),
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Segmented ring painter ──────────────────────────────────────────────────

class _RingPainter extends CustomPainter {
  final int segments;
  final int seen;
  final Color unseenColor;
  final Color seenColor;

  _RingPainter({
    required this.segments,
    required this.seen,
    required this.unseenColor,
    required this.seenColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 2;

    Paint p(Color col) => Paint()
      ..color = col
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    if (segments <= 1) {
      canvas.drawCircle(c, r, p(seen >= 1 ? seenColor : unseenColor));
      return;
    }
    final gap = 5.0 / r;
    final seg = (2 * math.pi - gap * segments) / segments;
    for (int i = 0; i < segments; i++) {
      final start = -math.pi / 2 + (seg + gap) * i;
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        start,
        seg,
        false,
        p(i < seen ? seenColor : unseenColor),
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.segments != segments || o.seen != seen;
}
