import 'dart:developer';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/background_task_service.dart';
import 'package:worship_chat/common/utils/fcm_token_manager.dart';
import 'package:worship_chat/common/utils/firebase_notification_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/desktop_layout.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_floating_overlay.dart';
import 'package:worship_chat/features/auth/controller/auth_controller.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/features/group/screens/edit_group_screen.dart';
import 'package:worship_chat/features/group/screens/group_chat_screen.dart';
import 'package:worship_chat/features/group/screens/group_gallery_screen.dart';
import 'package:worship_chat/features/group/utils/group_template_helper.dart';
import 'package:worship_chat/features/group/utils/queendom_emblem_helper.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/user_model.dart';

/// Returns the normalized queendom category key expected by `EditGroupScreen`
/// and `GroupRepository.updateGroup`.
String queendomTypeForGroup(GroupModel group) {
  if (group.queendom == 'Queen Pooja') return 'queenPooja';
  if (group.queendom == 'Queen Rashmika') return 'queenRashmika';
  return 'others';
}

/// Resolves the theme accent color for [group].
Color queendomAccentColorForGroup(
  GroupModel group, {
  Color fallback = tabColor,
}) {
  if (group.queendom == 'Queen Pooja') return const Color(0xFFFFD700);
  if (group.queendom == 'Queen Rashmika') return const Color(0xFFFF4081);
  return fallback;
}

/// Opens [EditGroupScreen] for [group].
Future<void> openEditGroupScreen(
  BuildContext context, {
  required GroupModel group,
}) {
  return Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => EditGroupScreen(
        group: group,
        type: queendomTypeForGroup(group),
      ),
    ),
  );
}

/// Compact edit button shown on desktop Queendom group cards.
class DesktopEditGroupButton extends StatelessWidget {
  final GroupModel group;
  final Color color;

  const DesktopEditGroupButton({
    super.key,
    required this.group,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Edit Group',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => openEditGroupScreen(context, group: group),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(
              Icons.edit_outlined,
              size: 17,
              color: color.withValues(alpha: 0.85),
            ),
          ),
        ),
      ),
    );
  }
}

/// Desktop secondary-click context menu offering gallery & edit actions.
Future<void> showDesktopGroupContextMenu(
  BuildContext context, {
  required Offset globalPosition,
  required GroupModel group,
  required Color accentColor,
  required VoidCallback onOpenGallery,
}) async {
  final overlay = Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
  if (overlay == null) return;

  final action = await showMenu<String>(
    context: context,
    color: const Color(0xFF1E1B2E),
    elevation: 10,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: accentColor.withValues(alpha: 0.35), width: 1),
    ),
    position: RelativeRect.fromRect(
      Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1),
      Offset.zero & overlay.size,
    ),
    items: [
      PopupMenuItem<String>(
        value: 'open_gallery',
        height: 40,
        child: Row(
          children: [
            Icon(Icons.photo_library_outlined, size: 18, color: accentColor),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'Open Gallery',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.white, fontSize: 13.5),
              ),
            ),
          ],
        ),
      ),
      PopupMenuItem<String>(
        value: 'edit_group',
        height: 40,
        child: Row(
          children: [
            Icon(Icons.edit_outlined, size: 18, color: accentColor),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'Edit Group',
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

  if (!context.mounted || action == null) return;
  if (action == 'open_gallery') {
    onOpenGallery();
  } else if (action == 'edit_group') {
    await openEditGroupScreen(context, group: group);
  }
}

/// Helper to navigate directly to a Queendom group chat
Future<void> navigateToQueendomGroup(
  BuildContext context, {
  required String groupId,
  required String name,
  String? groupPic,
  String? queendom,
  String? wish,
}) async {
  HapticFeedback.selectionClick();

  String type = "others";
  Color? accentColor;
  if (queendom == 'Queen Pooja') {
    type = "queenPooja";
    accentColor = const Color(0xFFFFD700);
  } else if (queendom == 'Queen Rashmika') {
    type = "queenRashmika";
    accentColor = const Color(0xFFFF4081);
  }

  if (!AppCapabilities.current.chatEnabled) {
    if (context.mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => GroupGalleryScreen(
            groupId: groupId,
            groupName: GroupTemplateHelper.getNameWithPosition(name: name),
            accentColor: accentColor ?? tabColor,
          ),
        ),
      );
    }
    return;
  }

  // Try fetching complete group model from Firestore
  try {
    final doc = await FirebaseFirestore.instance
        .collection('groups')
        .doc(groupId)
        .get();
    if (doc.exists && doc.data() != null && context.mounted) {
      final group = GroupModel.fromMap(doc.data()!);
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => GroupChatScreen(
            groupPic: group.groupPic,
            chatBackgroundUrl: group.chatBackgroundUrl,
            name: group.nameWithPosition,
            groupId: group.groupId,
            fcmToken: List<String>.from(group.fcmTokens),
            membersUid: List<String>.from(group.membersUid),
            wish: group.wish,
            queendom: group.queendom,
            color: accentColor,
            type: type,
          ),
        ),
      );
      return;
    }
  } catch (e) {
    log('Error fetching group details: $e');
  }

  // Fallback if fetch fails
  if (context.mounted) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => GroupChatScreen(
          groupPic: groupPic,
          chatBackgroundUrl: null,
          name: GroupTemplateHelper.getNameWithPosition(name: name),
          groupId: groupId,
          fcmToken: const [],
          membersUid: const [],
          wish: wish,
          queendom: queendom,
          color: accentColor,
          type: type,
        ),
      ),
    );
  }
}

/// Opens an interactive modal to pick ONLY Queen Pooja or Queen Rashmika groups
Future<GroupModel?> showQueendomGroupPicker(
  BuildContext context, {
  required WidgetRef ref,
  String? currentSelectedGroupId,
}) async {
  HapticFeedback.lightImpact();
  final groupCtrl = ref.read(groupControllerProvider);
  String currentUserId = '';
  try {
    currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
  } catch (_) {}

  // Cached groups
  final cachedPooja = groupCtrl.getCachedGroups('groups_pooja_$currentUserId');
  final cachedRashmika =
      groupCtrl.getCachedGroups('groups_rashmika_$currentUserId');

  return showAdaptiveModalDialogOrSheet<GroupModel?>(
    context: context,
    maxDialogWidth: 620,
    builder: (context) {
      return _QueendomGroupPickerSheet(
        groupCtrl: groupCtrl,
        cachedPooja: cachedPooja,
        cachedRashmika: cachedRashmika,
        currentSelectedGroupId: currentSelectedGroupId,
      );
    },
  );
}

class _QueendomGroupPickerSheet extends StatefulWidget {
  final GroupController groupCtrl;
  final List<GroupModel> cachedPooja;
  final List<GroupModel> cachedRashmika;
  final String? currentSelectedGroupId;

  const _QueendomGroupPickerSheet({
    required this.groupCtrl,
    required this.cachedPooja,
    required this.cachedRashmika,
    this.currentSelectedGroupId,
  });

  @override
  State<_QueendomGroupPickerSheet> createState() =>
      _QueendomGroupPickerSheetState();
}

class _QueendomGroupPickerSheetState extends State<_QueendomGroupPickerSheet>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);

    return AiCompanionBottomSheet(
      height: mediaQuery.size.height * 0.78,
      expandChild: true,
      accentColor: const Color(0xFFFFD700),
      badgeIcon: Icons.groups_rounded,
      cueHint: 'picking a Queendom group',
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFFD700), Color(0xFFFF4081)],
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const QueendomEmblemWidget(position: 'Queen', size: 22),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Connect to Queendom Group',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Only Queen Pooja & Queen Rashmika groups',
                        style: TextStyle(fontSize: 11.5, color: Colors.white54),
                      ),
                    ],
                  ),
                ),
                // Disconnect / Clear button
                if (widget.currentSelectedGroupId != null)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: () {
                      Navigator.pop(context, null); // Return null to disconnect
                    },
                    icon: const Icon(Icons.link_off, size: 16),
                    label: const Text('Clear', style: TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ),

          // Search Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Container(
              height: 42,
              decoration: BoxDecoration(
                color: const Color(0xFF201B34),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
              ),
              child: TextField(
                controller: _searchController,
                textAlignVertical: TextAlignVertical.center,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                onChanged: (val) => setState(() => _searchQuery = val.trim()),
                decoration: InputDecoration(
                  hintText: 'Search Queendom group...',
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                  prefixIcon: const Icon(Icons.search, color: Colors.white38, size: 18),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 42,
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(
                            Icons.clear,
                            color: Colors.white54,
                            size: 16,
                          ),
                          splashRadius: 16,
                          padding: EdgeInsets.zero,
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  suffixIconConstraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 42,
                  ),
                  isDense: true,
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
          ),

          // Tab Bar (Pooja vs Rashmika)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFF201B34),
              borderRadius: BorderRadius.circular(12),
            ),
            child: TabBar(
              controller: _tabController,
              indicator: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                gradient: LinearGradient(
                  colors: _tabController.index == 0
                      ? const [Color(0xFFFFD700), Color(0xFFFF9E00)]
                      : const [Color(0xFFFF4081), Color(0xFFFF007A)],
                ),
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              labelColor: Colors.black,
              unselectedLabelColor: Colors.white70,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
              onTap: (_) => setState(() {}),
              tabs: const [
                Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      QueendomEmblemWidget(position: 'Queen', size: 16),
                      SizedBox(width: 6),
                      Text('Queen Pooja'),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      QueendomEmblemWidget(position: 'Queen', size: 16),
                      SizedBox(width: 6),
                      Text('Queen Rashmika'),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Tab Views
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _QueendomGroupListView(
                  streamBuilder: () => widget.groupCtrl.getQueenPoojaStream(),
                  cached: widget.cachedPooja,
                  queendomName: 'Queen Pooja',
                  accentColor: const Color(0xFFFFD700),
                  searchQuery: _searchQuery,
                  currentSelectedGroupId: widget.currentSelectedGroupId,
                ),
                _QueendomGroupListView(
                  streamBuilder: () => widget.groupCtrl.getQueenRashmikaStream(),
                  cached: widget.cachedRashmika,
                  queendomName: 'Queen Rashmika',
                  accentColor: const Color(0xFFFF4081),
                  searchQuery: _searchQuery,
                  currentSelectedGroupId: widget.currentSelectedGroupId,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QueendomGroupListView extends StatefulWidget {
  final Stream<List<GroupModel>> Function() streamBuilder;
  final List<GroupModel> cached;
  final String queendomName;
  final Color accentColor;
  final String searchQuery;
  final String? currentSelectedGroupId;

  const _QueendomGroupListView({
    required this.streamBuilder,
    required this.cached,
    required this.queendomName,
    required this.accentColor,
    required this.searchQuery,
    this.currentSelectedGroupId,
  });

  @override
  State<_QueendomGroupListView> createState() => _QueendomGroupListViewState();
}

class _QueendomGroupListViewState extends State<_QueendomGroupListView>
    with AutomaticKeepAliveClientMixin {
  late final Stream<List<GroupModel>> _stream;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _stream = widget.streamBuilder();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final query = widget.searchQuery.toLowerCase();
    final queendomName = widget.queendomName;
    final accentColor = widget.accentColor;

    return StreamBuilder<List<GroupModel>>(
      initialData: widget.cached.isNotEmpty ? widget.cached : null,
      stream: _stream,
      builder: (context, snapshot) {
        final groups = (snapshot.data ?? widget.cached)
            .where((g) =>
                g.queendom == queendomName &&
                (query.isEmpty ||
                    g.nameWithPosition.toLowerCase().contains(query) ||
                    g.name.toLowerCase().contains(query) ||
                    g.effectiveLivingPlace.toLowerCase().contains(query)))
            .toList();

        if (groups.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.group_outlined, size: 40, color: Colors.white24),
                const SizedBox(height: 8),
                Text(
                  widget.searchQuery.isEmpty
                      ? 'No $queendomName groups found'
                      : 'No groups match "${widget.searchQuery}"',
                  style: const TextStyle(color: Colors.white38, fontSize: 13),
                ),
              ],
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          itemCount: groups.length,
          separatorBuilder: (_, _) =>
              Divider(color: Colors.white.withValues(alpha: 0.05), height: 1),
          itemBuilder: (context, index) {
            final group = groups[index];
            final isSelected = widget.currentSelectedGroupId == group.groupId;

            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                HapticFeedback.mediumImpact();
                Navigator.pop(context, group);
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: isSelected
                      ? accentColor.withValues(alpha: 0.12)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  border: isSelected
                      ? Border.all(color: accentColor.withValues(alpha: 0.4))
                      : null,
                ),
                child: Row(
                  children: [
                    // Group Avatar with Queendom ring
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isSelected ? accentColor : Colors.white24,
                          width: 1.5,
                        ),
                      ),
                      child: Builder(
                        builder: (_) {
                          final bgImage =
                              safeNetworkImageProvider(group.groupPic);
                          return CircleAvatar(
                            radius: 20,
                            backgroundColor: const Color(0xFF221E36),
                            backgroundImage: bgImage,
                            onBackgroundImageError:
                                bgImage != null ? (_, _) {} : null,
                            child: bgImage == null
                                ? Text(
                                    group.name.isNotEmpty
                                        ? group.name[0].toUpperCase()
                                        : '?',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  )
                                : null,
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Details
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: QueendomEmblemHelper.buildRichTitle(
                                  title: group.effectiveLivingPlace,
                                  family: group.family,
                                  fallbackFamily: 'Main',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  emblemSize: 18,
                                ),
                              ),
                              if (isSelected) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accentColor.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'CONNECTED',
                                    style: TextStyle(
                                      color: accentColor,
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            group.family != null && group.family != 'None'
                                ? '${group.family} • ${group.position ?? queendomName}'
                                : queendomName,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.5),
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Selection radio/check
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected
                            ? accentColor
                            : Colors.white.withValues(alpha: 0.08),
                        border: Border.all(
                          color: isSelected
                              ? accentColor
                              : Colors.white.withValues(alpha: 0.2),
                        ),
                      ),
                      child: isSelected
                          ? const Icon(Icons.check, size: 16, color: Colors.black)
                          : null,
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
}

/// Resolves the devotion wish message for a group, falling back to position template.
String resolveQueendomGroupWish(GroupModel group) {
  if (group.wish != null && group.wish!.trim().isNotEmpty) {
    return group.wish!.trim();
  }
  final template = GroupTemplateHelper.generateTemplate(
    position: group.position ?? '',
    name: group.name,
    family: group.family ?? '',
  );
  if (template.wish.trim().isNotEmpty) {
    return template.wish.trim();
  }
  final fullName = group.nameWithPosition.trim().isNotEmpty
      ? group.nameWithPosition.trim()
      : group.name.trim();
  return '🙇‍♀️🙇‍♀️ Praise $fullName 🙇‍♀️🙇‍♀️';
}

/// Builds the single summary notification body sent after a category "Wish All"
/// run, e.g. `"anurashmika wished all the demi goddesses"`.
String buildCategoryWishSummaryBody({
  required String senderName,
  required String categoryTitle,
}) {
  final cleanSender =
      senderName.trim().isNotEmpty ? senderName.trim() : 'Someone';
  final cleanRole = categoryTitle.trim().isNotEmpty
      ? categoryTitle.trim().toLowerCase()
      : 'mistresses';
  return '$cleanSender wished all the $cleanRole';
}

/// Optional test hook capturing the single summary notification emitted by
/// [confirmAndWishCategoryGroups].
@visibleForTesting
Future<void> Function({
  required List<String> tokens,
  required String title,
  required String body,
  required Map<String, String> data,
})? debugCategoryWishSummarySender;

Future<void> _sendCategoryWishSummaryNotification({
  required String senderName,
  required String senderUid,
  required String senderProfilePic,
  required String categoryTitle,
  required int sentCount,
  required List<GroupModel> wishedGroups,
}) async {
  final body = buildCategoryWishSummaryBody(
    senderName: senderName,
    categoryTitle: categoryTitle,
  );
  final slug = categoryTitle
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  final safeSlug = slug.isEmpty ? 'all' : slug;
  const title = '🙇🏻‍♂️ Royal Wishes';
  final data = <String, String>{
    'type': 'wish_summary',
    'isWish': 'true',
    'categoryTitle': categoryTitle,
    'role': categoryTitle.trim().toLowerCase(),
    'senderName': senderName,
    if (senderUid.isNotEmpty) 'wishSenderUid': senderUid,
    if (senderProfilePic.isNotEmpty) 'profilePic': senderProfilePic,
    'count': '$sentCount',
    'tag': 'wish_summary_$safeSlug',
    'messageId': 'wish_summary_${DateTime.now().millisecondsSinceEpoch}_$safeSlug',
  };

  final candidateTokens = <String>{
    for (final g in wishedGroups)
      for (final token in g.fcmTokens)
        if (token.trim().isNotEmpty) token.trim(),
  };

  final testSender = debugCategoryWishSummarySender;
  if (testSender != null) {
    await testSender(
      tokens: candidateTokens.toList(),
      title: title,
      body: body,
      data: data,
    );
    return;
  }

  if (!AppCapabilities.current.notificationsEnabled) return;

  try {
    final otherMemberIds = <String>{
      for (final g in wishedGroups)
        for (final uid in g.membersUid)
          if (uid.trim().isNotEmpty && uid.trim() != senderUid) uid.trim(),
    }.toList();

    List<String> recipientTokens = const [];
    if (Firebase.apps.isNotEmpty && otherMemberIds.isNotEmpty) {
      recipientTokens = await FCMTokenManager.getFreshFCMTokens(otherMemberIds);
    }

    final mergedTokens = recipientTokens.isNotEmpty
        ? recipientTokens
        : candidateTokens.toList();

    String? currentUserToken;
    if (Firebase.apps.isNotEmpty) {
      try {
        // ignore: deprecated_member_use
        currentUserToken = await FirebaseMessaging.instance.getToken();
      } catch (_) {}
    }

    final validTokens = mergedTokens
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty && t != currentUserToken)
        .toSet()
        .toList();

    if (validTokens.isEmpty) {
      log('⚠️ No recipient tokens found for wish summary ($categoryTitle)');
      return;
    }

    await sendMultipleNotification(
      validTokens,
      title,
      body,
      data: data,
    );
  } catch (e) {
    log('⚠️ Error sending category wish summary notification: $e');
  }
}

/// Confirms and sends wishes to all [groupsToWish] inside [BackgroundTaskService],
/// persisting finalized wish messages in local Hive storage and Firestore even if
/// the user navigates away before completion.
Future<void> confirmAndWishCategoryGroups({
  required BuildContext context,
  required WidgetRef ref,
  required String categoryTitle,
  required Color accentColor,
  required String queendomType,
  required List<GroupModel> groupsToWish,
  required ValueNotifier<bool> isWishingNotifier,
  required bool Function() isMounted,
  VoidCallback? onComplete,
}) async {
  if (AppCapabilities.current.isDesktop) {
    return;
  }
  if (groupsToWish.isEmpty) {
    if (context.mounted) {
      showSnackBar(
        context: context,
        content: 'No mistresses found in $categoryTitle',
      );
    }
    return;
  }

  HapticFeedback.lightImpact();

  final count = groupsToWish.length;
  final confirm = await showDialog<bool>(
    context: context,
    builder: (ctx) => AiAlertDialog(
      backgroundColor: const Color(0xFF1E1A2E),
      accentColor: accentColor,
      badgeIcon: Icons.favorite_rounded,
      title: Row(
        children: [
          const Text('🙇🏻‍♂️', style: TextStyle(fontSize: 22)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Wish All $categoryTitle?',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      content: Text(
        'Send royal devotion wishes to all $count ${count == 1 ? 'mistress' : 'mistresses'} in $categoryTitle?',
        style: const TextStyle(color: Colors.white70, fontSize: 13),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: accentColor,
            foregroundColor: Colors.black,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text(
            'Wish All 🙇🏻‍♂️',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );

  if (confirm != true || !isMounted()) return;

  HapticFeedback.mediumImpact();
  isWishingNotifier.value = true;

  // Capture controller, sender metadata, and snapshot list before running so
  // background completion never touches a disposed WidgetRef.
  final controller = ref.read(groupControllerProvider);
  UserModel? cachedUser;
  if (Hive.isBoxOpen('userBox')) {
    cachedUser = Hive.box<UserModel>('userBox').get('currentUser');
  }
  cachedUser ??= ref.read(userDataAuthProvider).asData?.value;
  final authUser =
      Firebase.apps.isNotEmpty ? FirebaseAuth.instance.currentUser : null;
  final senderUid = (cachedUser?.uid ?? authUser?.uid ?? '').trim();
  final senderUserName = (cachedUser?.userName ?? '').trim();
  final senderDisplayName = (cachedUser?.name ?? '').trim();
  final senderLabel = senderUserName.isNotEmpty
      ? senderUserName
      : (senderDisplayName.isNotEmpty
          ? senderDisplayName
          : ((authUser?.displayName ?? '').trim().isNotEmpty
              ? authUser!.displayName!.trim()
              : 'Someone'));
  final senderProfilePic = (cachedUser?.profilePic ?? authUser?.photoURL ?? '')
      .trim();

  final wishEntries = <({GroupModel group, String wishText, String displayName})>[
    for (final g in groupsToWish)
      if (resolveQueendomGroupWish(g).isNotEmpty)
        (
          group: g,
          wishText: resolveQueendomGroupWish(g),
          displayName: g.nameWithPosition.trim().isNotEmpty
              ? g.nameWithPosition.trim()
              : g.name,
        ),
  ];

  if (wishEntries.isEmpty) {
    isWishingNotifier.value = false;
    return;
  }

  try {
    int? activeTaskId;
    final firstEntry = wishEntries.first;
    final total = wishEntries.length;
    final sentCount =
        await BackgroundTaskService.instance.runWithBackgroundTask<int>(
      title: 'Wishing $categoryTitle',
      initialMessage: 'Wishing ${firstEntry.displayName} (1/$total)...',
      successMessage: 'Sent royal wishes to $categoryTitle',
      kind: AiLiveTaskKind.wish,
      targetLabel: categoryTitle,
      currentItemLabel: firstEntry.displayName,
      previewUrl: firstEntry.group.groupPic,
      maxProgress: total,
      onTaskStarted: (id) => activeTaskId = id,
      task: (updateProgress) async {
        int sent = 0;
        for (var i = 0; i < total; i++) {
          final entry = wishEntries[i];
          if (i > 0 && activeTaskId != null) {
            // Single atomic update: thumbnail + current mistress + message + progress move together.
            BackgroundTaskService.instance.updateLiveContext(
              activeTaskId!,
              message: 'Wishing ${entry.displayName} (${i + 1}/$total)...',
              progress: sent,
              maxProgress: total,
              currentItemLabel: entry.displayName,
              previewUrl: entry.group.groupPic,
            );
          }

          await controller.sendTextMessage(
            // Intentionally keep caller context for signature compatibility;
            // GroupRepository checks context.mounted so unmounting never aborts.
            // ignore: use_build_context_synchronously
            context,
            entry.wishText,
            entry.group.groupId,
            'wish',
            null,
            List<String>.from(entry.group.fcmTokens),
            List<String>.from(entry.group.membersUid),
            entry.group.nameWithPosition,
            queendomType,
            clearReply: true,
            sendNotification: false,
          );
          sent++;

          if (sent >= total) {
            updateProgress(
              'Sent wishes to $sent/$total mistresses',
              progress: sent,
              maxProgress: total,
            );
          }
          await Future<void>.delayed(Duration.zero);
        }
        if (sent > 0) {
          await _sendCategoryWishSummaryNotification(
            senderName: senderLabel,
            senderUid: senderUid,
            senderProfilePic: senderProfilePic,
            categoryTitle: categoryTitle,
            sentCount: sent,
            wishedGroups: [for (final entry in wishEntries) entry.group],
          );
        }
        return sent;
      },
    );

    if (context.mounted &&
        !AiCompanionOverlayController.instance.isOverlayCurrentlyVisible) {
      showSnackBar(
        context: context,
        content:
            'Sent royal wishes to $sentCount ${sentCount == 1 ? 'mistress' : 'mistresses'} in $categoryTitle! 🙇🏻‍♂️✨',
      );
    }
  } catch (e) {
    log('❌ Error wishing category: $e');
    if (context.mounted) {
      showSnackBar(
        context: context,
        content: 'Failed to send wishes: $e',
      );
    }
  } finally {
    if (isMounted()) {
      isWishingNotifier.value = false;
      onComplete?.call();
    }
  }
}
