import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:worship_chat/common/providers/message_reply_provider.dart';
import 'package:worship_chat/common/utils/background_chat_state_sync.dart';
import 'package:worship_chat/common/utils/background_task_service.dart';
import 'package:worship_chat/common/utils/fcm_token_manager.dart';
import 'package:worship_chat/common/utils/file_messages.dart';
import 'package:worship_chat/common/utils/firebase_notification_service.dart';
import 'package:worship_chat/common/utils/media_cache_service.dart';
import 'package:worship_chat/common/utils/notification_media_helper.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/utils/wish_helper.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';
import 'package:worship_chat/models/chat_contact.dart';
import 'package:worship_chat/models/group.dart' as model;
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_chat_message_model.dart';
import 'package:worship_chat/models/user_model.dart';

final groupRepositoryProvider = Provider(
  (ref) => GroupRepository(
    firestore: FirebaseFirestore.instance,
    auth: FirebaseAuth.instance,
    ref: ref,
  ),
);

class GroupRepository {
  final FirebaseFirestore firestore;
  final FirebaseAuth auth;
  final Ref ref;
  static final Map<String, List<void Function(List<GroupChatMessageModel>)>> _activeGroupChatListeners = {};
  static final List<VoidCallback> _activeGroupListListeners = [];
  final Set<String> _markGroupAsSeenInFlight = {};
  final Set<String> _markGroupAsSeenPending = {};

  /// Returns true when [next] differs from [prev] in any field that can change
  /// the visible group chat list. Delivery/sending/seen flags are compared only
  /// for outgoing messages ([currentUserId]) so incoming open-chat optimistic
  /// seen updates never cause duplicate rebuild loops.
  static bool hasGroupMessageListChanged(
    List<GroupChatMessageModel> prev,
    List<GroupChatMessageModel> next, {
    required String? currentUserId,
  }) {
    if (identical(prev, next)) return false;
    if (prev.length != next.length) return true;
    for (int i = 0; i < prev.length; i++) {
      final p = prev[i];
      final n = next[i];
      if (p.messageId != n.messageId ||
          p.senderId != n.senderId ||
          p.messageType != n.messageType ||
          p.text != n.text ||
          p.isEdited != n.isEdited ||
          p.isDeleted != n.isDeleted ||
          p.isPinned != n.isPinned ||
          p.pinnedAt != n.pinnedAt ||
          p.pinnedBy != n.pinnedBy ||
          p.fileMessageData != n.fileMessageData ||
          !mapEquals(p.reactions, n.reactions)) {
        return true;
      }
      if (currentUserId != null && p.senderId == currentUserId) {
        if (p.isSeen != n.isSeen ||
            p.isDelivered != n.isDelivered ||
            p.isSending != n.isSending) {
          return true;
        }
      }
    }
    return false;
  }

  static void notifyGroupChatListeners(String groupId, List<GroupChatMessageModel> messages) {
    final listeners = _activeGroupChatListeners[groupId];
    if (listeners != null) {
      final msgsCopy = List<GroupChatMessageModel>.from(messages);
      for (final listener in List.from(listeners)) {
        try {
          listener(msgsCopy);
        } catch (_) {}
      }
    }
  }

  /// Notifies all active Queendom group lists and bottom-nav streams to
  /// re-read `'groups_cache'` immediately (0ms).
  static void notifyGroupListsChanged() {
    if (_activeGroupListListeners.isEmpty) return;
    for (final listener in List<VoidCallback>.from(_activeGroupListListeners)) {
      try {
        listener();
      } catch (_) {}
    }
  }

  static bool _areGroupListsEqual(List<GroupModel> a, List<GroupModel> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      final x = a[i];
      final y = b[i];
      if (x.groupId != y.groupId ||
          x.senderId != y.senderId ||
          x.name != y.name ||
          x.lastMessage != y.lastMessage ||
          x.groupPic != y.groupPic ||
          x.timeSent?.millisecondsSinceEpoch !=
              y.timeSent?.millisecondsSinceEpoch ||
          x.queendom != y.queendom ||
          x.position != y.position ||
          x.family != y.family ||
          x.priority != y.priority ||
          x.order != y.order ||
          x.galleryCount != y.galleryCount ||
          x.parentGroupId != y.parentGroupId ||
          x.isSubGroup != y.isSubGroup ||
          x.subGroupType != y.subGroupType ||
          x.isRoleplayActive != y.isRoleplayActive ||
          !mapEquals(x.unseenMessages, y.unseenMessages)) {
        return false;
      }
    }
    return true;
  }

  GroupModel _mergeGroupWithLocalCacheAndWatermark({
    required GroupModel remote,
    GroupModel? cached,
    required String uid,
  }) {
    final remoteMs = remote.timeSent?.millisecondsSinceEpoch ?? 0;
    final cachedMs = cached?.timeSent?.millisecondsSinceEpoch ?? 0;
    var merged = remote;
    var mergedUnseen = Map<String, dynamic>.from(remote.unseenMessages);
    var effectiveMs = remoteMs;

    if (cached != null && cachedMs > remoteMs) {
      mergedUnseen[uid] = cached.unseenMessages[uid] == true;
      merged = merged.copyWith(
        senderId: cached.senderId.isNotEmpty ? cached.senderId : remote.senderId,
        lastMessage: cached.lastMessage.isNotEmpty
            ? cached.lastMessage
            : remote.lastMessage,
        timeSent: cached.timeSent,
        unseenMessages: mergedUnseen,
      );
      effectiveMs = cachedMs;
    }

    final readAtMs =
        BackgroundChatStateSync.getGroupReadWatermark(uid, remote.groupId);
    if (readAtMs >= effectiveMs && mergedUnseen[uid] == true) {
      mergedUnseen[uid] = false;
      merged = merged.copyWith(unseenMessages: mergedUnseen);
    }

    return merged;
  }

  GroupRepository({
    required this.firestore,
    required this.auth,
    required this.ref,
  });

  String? _normalizeHttpsUrl(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://')) {
      return trimmed.replaceFirst('http://', 'https://');
    }
    return trimmed;
  }

  Future<void> _updateGroupFieldsInHiveCache(
    String groupId,
    Map<String, dynamic> fields,
  ) async {
    try {
      if (!Hive.isBoxOpen('groups_cache')) return;
      final box = Hive.box('groups_cache');
      for (final key in box.keys.toList()) {
        final rawList = box.get(key);
        if (rawList is! List || rawList.isEmpty) continue;
        bool modified = false;
        final updated = rawList.map((item) {
          if (item is Map && item['groupId'] == groupId) {
            modified = true;
            final copy = Map<String, dynamic>.from(item);
            copy.addAll(fields);
            return copy;
          }
          return item;
        }).toList();
        if (modified) {
          await box.put(key, updated);
        }
      }
      notifyGroupListsChanged();
    } catch (e) {
      log('❌ Error updating groups_cache in Hive: $e');
    }
  }

  Future<void> updateGroup(
    BuildContext context,
    String groupId,
    String name,
    String? wish,
    String selectedQueendom,
    String selectedFamily,
    String selectedPosition,
    File? groupProfilePic,
    String type, {
    String? groupProfilePicUrl,
    String? livingPlace,
    int? priority,
    String? parentGroupId,
    String? parentGroupName,
    bool? isSubGroup,
    String? subGroupType,
  }) async {
    try {
      Map<String, dynamic> updateData = {
        'name': name,
        'wish': wish,
        'queendom': selectedQueendom,
        'family': selectedFamily,
        'position': selectedPosition,
        'livingPlace': livingPlace ?? '',
        'priority': priority,
        'order': priority,
        'parentGroupId': ?parentGroupId,
        'parentGroupName': ?parentGroupName,
        'isSubGroup': ?isSubGroup,
        'subGroupType': ?subGroupType,
      };

      if (groupProfilePic != null) {
        final groupProfileUrl = await uploadImageToCloudinary(
          groupProfilePic,
          type,
        );
        if (groupProfileUrl != null) {
          updateData['groupPic'] = _normalizeHttpsUrl(groupProfileUrl);
        }
      } else {
        final normalizedUrl = _normalizeHttpsUrl(groupProfilePicUrl);
        if (normalizedUrl != null) {
          updateData['groupPic'] = normalizedUrl;
        }
      }

      await firestore.collection('groups').doc(groupId).update(updateData);
      await _updateGroupFieldsInHiveCache(groupId, updateData);
      log('✅ Group updated successfully');
    } catch (e) {
      log('❌ Error updating group: $e');
      if (context.mounted) showSnackBar(context: context, content: e.toString());
    }
  }

  /// Updates only a group's profile picture (`groupPic`) from a local/cropped
  /// [imageFile] or directly from an already-hosted [imageUrl], keeping Firestore
  /// and Hive `'groups_cache'` in sync.
  Future<bool> updateGroupProfilePic({
    required String groupId,
    File? imageFile,
    String? imageUrl,
    String type = 'group',
  }) async {
    try {
      String? resolvedUrl;
      if (imageFile != null) {
        resolvedUrl = _normalizeHttpsUrl(
          await uploadImageToCloudinary(imageFile, type),
        );
      } else {
        resolvedUrl = _normalizeHttpsUrl(imageUrl);
      }
      if (resolvedUrl == null || resolvedUrl.isEmpty) {
        return false;
      }

      await firestore.collection('groups').doc(groupId).update({
        'groupPic': resolvedUrl,
      });
      await _updateGroupFieldsInHiveCache(groupId, {'groupPic': resolvedUrl});
      log('✅ Updated groupPic for $groupId');
      return true;
    } catch (e) {
      log('❌ Error updating groupPic for $groupId: $e');
      return false;
    }
  }

  /// Fetches all groups (including main Queendoms, Others, and sub-groups) for
  /// picker UIs, merging Hive cache and live Firestore results.
  Future<List<GroupModel>> getAllGroupsForPicker() async {
    final uid = _getEffectiveUserId();
    final Map<String, GroupModel> byId = {};

    for (final cacheKey in ['groups_pooja', 'groups_rashmika', 'groups_all']) {
      for (final g in getCachedGroups(cacheKey)) {
        byId[g.groupId] = g;
      }
    }

    if (uid != null) {
      try {
        final snap = await firestore
            .collection('groups')
            .where('membersUid', arrayContains: uid)
            .get();
        for (final doc in snap.docs) {
          try {
            final group = GroupModel.fromMap({...doc.data(), 'groupId': doc.id});
            byId[group.groupId] = group;
          } catch (_) {}
        }
      } catch (e) {
        log('⚠️ Could not fetch groups for picker from Firestore: $e');
      }
    }

    final list = byId.values.toList()
      ..sort((a, b) {
        if (a.isSubGroup != b.isSubGroup) {
          return a.isSubGroup ? 1 : -1;
        }
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return list;
  }

  Future<List<int>> getTakenPriorities({
    required String queendom,
    required String position,
    String? excludeGroupId,
  }) async {
    try {
      final snapshot = await firestore
          .collection('groups')
          .where('queendom', isEqualTo: queendom)
          .where('position', isEqualTo: position)
          .get();

      List<int> priorities = [];
      for (var doc in snapshot.docs) {
        if (excludeGroupId != null && doc.id == excludeGroupId) continue;
        final data = doc.data();
        final p = (data['priority'] as num?)?.toInt() ??
            (data['order'] as num?)?.toInt();
        if (p != null) {
          priorities.add(p);
        }
      }
      priorities.sort();
      return priorities;
    } catch (e) {
      log('Error getting taken priorities: $e');
      return [];
    }
  }

  void createGroup(
    BuildContext context,
    String name,
    String? wish,
    String selectedQueendom,
    String selectedFamily,
    String selectedPosition,
    File? groupProfilePic,
    List<ChatContact> selectedContact,
    String type, {
    String? groupProfilePicUrl,
    String? livingPlace,
    int? priority,
    String? parentGroupId,
    String? parentGroupName,
    bool isSubGroup = false,
    String? subGroupType,
  }) async {
    try {
      List<String> uids = [];
      List<String> fcmTokens = [];

      log('🔍 Creating group with ${selectedContact.length} contacts');

      final userFutures = selectedContact.map((contact) async {
        try {
          final userCollection = await firestore
              .collection('users')
              .where("uid", isEqualTo: contact.uid)
              .get();

          if (userCollection.docs.isNotEmpty && userCollection.docs[0].exists) {
            final userData = userCollection.docs[0].data();
            final uid = userData['uid'];
            final fcmToken = userData['fcmToken'];

            if (fcmToken != null && fcmToken.isNotEmpty) {
              return {'uid': uid, 'fcmToken': fcmToken};
            } else {
              return {'uid': uid, 'fcmToken': null};
            }
          }
        } catch (e) {
          log('❌ Error fetching user ${contact.uid}: $e');
        }
        return null;
      }).toList();

      final results = await Future.wait(userFutures);

      for (var result in results) {
        if (result != null) {
          uids.add(result['uid']);
          if (result['fcmToken'] != null) {
            fcmTokens.add(result['fcmToken']);
          }
        }
      }

      var groupId = const Uuid().v1();
      final String? groupProfileUrl;
      if (groupProfilePic != null) {
        groupProfileUrl = _normalizeHttpsUrl(
          await uploadImageToCloudinary(groupProfilePic, type),
        );
      } else {
        groupProfileUrl = _normalizeHttpsUrl(groupProfilePicUrl);
      }
      // Backend notify/index.js targets FCM registration tokens rather than FIDs.
      String currentUserFcmToken =
          // ignore: deprecated_member_use
          await FirebaseMessaging.instance.getToken() ?? "";

      final currentUserId = auth.currentUser?.uid;
      if (currentUserId == null) {
        log('❌ createGroup: no signed-in user');
        return;
      }

      Map<String, bool> unseenMessages = {};
      for (var uid in [currentUserId, ...uids]) {
        unseenMessages[uid] = false;
      }

      final allFcmTokens = [
        if (currentUserFcmToken.isNotEmpty) currentUserFcmToken,
        ...fcmTokens,
      ];

      model.GroupModel group = model.GroupModel(
        senderId: currentUserId,
        name: name,
        groupId: groupId,
        lastMessage: '',
        groupPic: groupProfileUrl ?? '',
        membersUid: [currentUserId, ...uids],
        timeSent: DateTime.now(),
        fcmTokens: allFcmTokens,
        unseenMessages: unseenMessages,
        queendom: selectedQueendom,
        family: selectedFamily,
        position: selectedPosition,
        wish: wish,
        livingPlace: livingPlace,
        priority: priority,
        order: priority,
        parentGroupId: parentGroupId,
        parentGroupName: parentGroupName,
        isSubGroup: isSubGroup,
        subGroupType: subGroupType,
      );

      await firestore.collection('groups').doc(groupId).set(group.toMap());
      log('✅ Group created successfully');
    } catch (e) {
      log('❌ Error creating group: $e');
      if (context.mounted) showSnackBar(context: context, content: e.toString());
    }
  }

  /// Streams all sub groups under a given parent group ID
  Stream<List<GroupModel>> getSubGroupsStream(String parentGroupId) {
    final currentUser = auth.currentUser;
    if (currentUser == null) return const Stream.empty();

    return firestore
        .collection('groups')
        .where('parentGroupId', isEqualTo: parentGroupId)
        .snapshots()
        .map((snapshot) {
      List<GroupModel> subGroups = [];
      for (var doc in snapshot.docs) {
        try {
          final group = GroupModel.fromMap(doc.data());
          if (group.membersUid.contains(currentUser.uid)) {
            subGroups.add(group);
          }
        } catch (e) {
          log('Error parsing sub-group: $e');
        }
      }
      return subGroups;
    });
  }

  Stream<Map<String, String>> getGroupTypingStatus(String groupId) {
    return firestore
        .collection('groups')
        .doc(groupId)
        .collection('typing')
        .snapshots()
        .asyncMap((snapshot) async {
          Map<String, String> typingUsers = {};
          final currentUserId = auth.currentUser?.uid;

          for (var doc in snapshot.docs) {
            if (doc.exists && doc.data().isNotEmpty) {
              final data = doc.data();
              final userId = doc.id;
              final isTyping = data['isTyping'] ?? false;
              final timestamp = (data['timestamp'] as Timestamp?)?.toDate();
              final userName = data['userName'] ?? '';

              if (userId == currentUserId) continue;

              if (timestamp != null && isTyping && userName.isNotEmpty) {
                final difference = DateTime.now().difference(timestamp);
                if (difference.inSeconds < 5) {
                  typingUsers[userId] = userName;
                }
              }
            }
          }

          return typingUsers;
        });
  }

  void setGroupTypingStatus(String groupId, bool isTyping) async {
    try {
      final currentUserId = auth.currentUser?.uid;
      if (currentUserId == null) return;

      final userDoc = await firestore
          .collection('users')
          .doc(currentUserId)
          .get();
      final userName = userDoc.data()?['name'] ?? 'Unknown';

      await firestore
          .collection('groups')
          .doc(groupId)
          .collection('typing')
          .doc(currentUserId)
          .set({
            'isTyping': isTyping,
            'userName': isTyping ? userName : '',
            'timestamp': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
    } catch (e) {
      log('Error updating group typing status: $e');
    }
  }

  void updateChatBackground(String groupId, String backgroundUrl) async {
    try {
      await firestore.collection('groups').doc(groupId).set({
        'chatBackgroundUrl': backgroundUrl,
      }, SetOptions(merge: true));
    } catch (e) {
      log('Error updating chat background: $e');
    }
  }

  Future<void> saveUserFcmToken(String userId) async {
    try {
      // Backend notify/index.js targets FCM registration tokens rather than FIDs.
      // ignore: deprecated_member_use
      final fcmToken = await FirebaseMessaging.instance.getToken();
      if (fcmToken != null && fcmToken.isNotEmpty) {
        await FirebaseFirestore.instance.collection('users').doc(userId).update(
          {'fcmToken': fcmToken},
        );
      }
    } catch (e) {
      log('❌ Error saving FCM token: $e');
    }
  }

  Stream<List<GroupChatMessageModel>> getGroupChatStream(String groupId) {
    final localKey = groupId;
    final controller = StreamController<List<GroupChatMessageModel>>();
    final currentUserId = auth.currentUser?.uid;

    List<GroupChatMessageModel>? lastEmitted;

    void emitGroupMessages(List<GroupChatMessageModel> msgs) {
      if (controller.isClosed) return;
      if (lastEmitted != null &&
          !hasGroupMessageListChanged(
            lastEmitted!,
            msgs,
            currentUserId: currentUserId,
          )) {
        return; // identical — skip duplicate initial build
      }
      lastEmitted = msgs;
      controller.add(msgs);
    }

    // 1. Immediately emit cached messages from Hive (0ms)
    try {
      if (Hive.isBoxOpen('messages')) {
        final box = Hive.box('messages');
        final cachedData = box.get(localKey, defaultValue: []);
        var cachedMessages = _safeCastGroupMessages(cachedData);
        if (cachedMessages.isNotEmpty) {
          // Optimistically mark incoming messages as seen in cachedMessages
          if (currentUserId != null) {
            cachedMessages = cachedMessages.map((m) {
              if (m.senderId != currentUserId && (!m.isSeen || !m.isDelivered)) {
                return m.copyWith(isSeen: true, isDelivered: true);
              }
              return m;
            }).toList();
          }
          log('⚡ [Instant Cache] Emitted ${cachedMessages.length} cached group messages for $groupId');
          emitGroupMessages(cachedMessages);
        }
      }
    } catch (e) {
      log('❌ Error emitting cached group messages: $e');
    }

    // Sync any pending background notification replies into Hive
    FirebaseNotificationService.syncPendingBackgroundRepliesToHive(
      specificChatId: localKey,
    );

    _activeGroupChatListeners.putIfAbsent(localKey, () => []).add(emitGroupMessages);

    // 2. Stream updates from Firestore and keep Hive in sync
    final firestoreSubscription = firestore
        .collection('groups')
        .doc(groupId)
        .collection('chats')
        .snapshots()
        .asyncMap((event) async {
          try {
            return await _processGroupMessages(event, groupId);
          } catch (e) {
            log('❌ Error processing group messages: $e');
            return <GroupChatMessageModel>[];
          }
        })
        .listen(
          (msgs) {
            emitGroupMessages(msgs);
          },
          onError: (e) {
            if (!controller.isClosed) controller.addError(e);
          },
          onDone: () {
            if (!controller.isClosed) controller.close();
          },
        );

    controller.onCancel = () {
      _activeGroupChatListeners[localKey]?.remove(emitGroupMessages);
      if (_activeGroupChatListeners[localKey]?.isEmpty ?? false) {
        _activeGroupChatListeners.remove(localKey);
      }
      firestoreSubscription.cancel();
    };

    return controller.stream;
  }

  List<GroupChatMessageModel> _safeCastGroupMessages(dynamic cachedData) {
    if (cachedData is! List) return [];
    final List<GroupChatMessageModel> result = [];
    for (var item in cachedData) {
      if (item is GroupChatMessageModel) {
        result.add(item);
      } else if (item is Map) {
        try {
          result.add(
            GroupChatMessageModel.fromMap(Map<String, dynamic>.from(item)),
          );
        } catch (e) {
          log('❌ Error parsing group message map from Hive: $e');
        }
      }
    }
    return result;
  }

  Future<List<GroupChatMessageModel>> _processGroupMessages(
    QuerySnapshot<Map<String, dynamic>> snapshot,
    String groupId,
  ) async {
    final localKey = groupId;

    // Parse Firestore messages — source of truth
    List<GroupChatMessageModel> firestoreMessages = snapshot.docs.map((doc) {
      final data = doc.data();
      data['isSeen'] = data['isSeen'] ?? false;
      return GroupChatMessageModel.fromMap(data);
    }).toList();

    log('🔥 Loaded ${firestoreMessages.length} messages from Firestore');

    // Open Hive
    Box? box;
    try {
      box = Hive.isBoxOpen('messages')
          ? Hive.box('messages')
          : await Hive.openBox('messages');
    } catch (e) {
      log('❌ Error opening Hive box: $e');
    }

    // Build map starting from Firestore (wins on conflict)
    final currentUserId = auth.currentUser?.uid;
    final Set<String> firestoreIds =
        firestoreMessages.map((m) => m.messageId).toSet();

    // Build map starting from cached messages
    final Map<String, GroupChatMessageModel> allMessagesMap = {};
    final Map<String, GroupChatMessageModel> cachedMap = {};

    // Load cached messages safely
    if (box != null) {
      try {
        final cachedData = box.get(localKey, defaultValue: []);
        final localMessages = _safeCastGroupMessages(cachedData);
        for (var m in localMessages) {
          cachedMap[m.messageId] = m;
          if (currentUserId != null && m.deletedFor.contains(currentUserId)) {
            continue;
          }
          if (firestoreMessages.isNotEmpty) {
            // Keep outgoing messages that are still sending or recent
            if (m.senderId == currentUserId &&
                (m.isSending || !firestoreIds.contains(m.messageId))) {
              if (DateTime.now().difference(m.timeSent).inMinutes < 5) {
                allMessagesMap[m.messageId] = m;
              }
            }
          } else {
            allMessagesMap[m.messageId] = m;
          }
        }
        log('📦 Loaded ${localMessages.length} messages from cache');
      } catch (e) {
        log('❌ Error loading from Hive: $e');
      }
    }

    // Firestore overwrites cache (newer data wins, but preserve local delivery confirmation & seen state)
    for (var m in firestoreMessages) {
      if (currentUserId != null && m.deletedFor.contains(currentUserId)) {
        continue;
      }
      final cached = cachedMap[m.messageId];
      final bool isSeen = m.isSeen || (cached?.isSeen ?? false);
      final bool isDelivered =
          isSeen || m.isDelivered || (cached?.isDelivered ?? false);
      if (isSeen != m.isSeen || isDelivered != m.isDelivered) {
        allMessagesMap[m.messageId] = m.copyWith(
          isSeen: isSeen,
          isDelivered: isDelivered,
        );
      } else {
        allMessagesMap[m.messageId] = m;
      }
    }

    final rawMerged = allMessagesMap.values.toList()
      ..sort((a, b) => a.timeSent.compareTo(b.timeSent));

    // Deduplicate any consecutive phantom duplicates
    final List<GroupChatMessageModel> allMessages = [];
    for (final msg in rawMerged) {
      if (allMessages.isEmpty) {
        allMessages.add(msg);
        continue;
      }
      final prev = allMessages.last;
      final isSameSender = prev.senderId == msg.senderId;
      final timeDiffSec =
          msg.timeSent.difference(prev.timeSent).inSeconds.abs();

      final isIdenticalText = isSameSender &&
          prev.text.trim() == msg.text.trim() &&
          prev.text.trim().isNotEmpty &&
          timeDiffSec <= 60;

      final isPhantomMediaMsg = isSameSender &&
          timeDiffSec <= 60 &&
          ((prev.messageType == 'image' && msg.text == '📷 Photo') ||
              (prev.messageType == 'video' && msg.text == '🎥 Video'));

      final isPhantomMediaPrev = isSameSender &&
          timeDiffSec <= 60 &&
          ((msg.messageType == 'image' && prev.text == '📷 Photo') ||
              (msg.messageType == 'video' && prev.text == '🎥 Video'));

      final isDuplicateRoleplay = (prev.messageType == 'roleplay' ||
              prev.senderId == 'roleplay') &&
          (msg.messageType == 'roleplay' || msg.senderId == 'roleplay') &&
          (prev.fileMessageData == msg.fileMessageData ||
              prev.messageId == msg.messageId) &&
          timeDiffSec <= 30;

      if (isIdenticalText || isPhantomMediaMsg || isDuplicateRoleplay) {
        continue;
      }
      if (isPhantomMediaPrev) {
        allMessages.removeLast();
        allMessages.add(msg);
        continue;
      }

      allMessages.add(msg);
    }

    log('📊 Total unique messages: ${allMessages.length}');

    // Save merged list to Hive immediately
    if (box != null) {
      _saveToHiveAsync(box, localKey, allMessages, groupId, firestoreMessages);
    }

    return allMessages;
  }

  void _saveToHiveAsync(
    Box box,
    String key,
    List<GroupChatMessageModel> messages,
    String groupId,
    List<GroupChatMessageModel> firestoreMessages,
  ) {
    Future.microtask(() async {
      try {
        await box.put(key, messages);
        log('💾 Saved ${messages.length} group messages to Hive');
      } catch (e) {
        log('❌ Error saving to Hive: $e');
      }
    });
  }



  String? _getEffectiveUserId() {
    final authUid = auth.currentUser?.uid;
    if (authUid != null && authUid.isNotEmpty) return authUid;
    return safeCurrentUserId();
  }

  List<GroupModel> getCachedGroups(String category) {
    final uid = _getEffectiveUserId();
    if (uid == null) return [];
    try {
      if (Hive.isBoxOpen('groups_cache')) {
        final box = Hive.box('groups_cache');
        final cachedRaw =
            box.get('${category}_$uid', defaultValue: []);
        if (cachedRaw is List && cachedRaw.isNotEmpty) {
          return cachedRaw
              .map((item) {
                final group =
                    GroupModel.fromMap(Map<String, dynamic>.from(item as Map));
                final readAtMs = BackgroundChatStateSync.getGroupReadWatermark(
                  uid,
                  group.groupId,
                );
                final timeMs = group.timeSent?.millisecondsSinceEpoch ?? 0;
                if (readAtMs >= timeMs && group.hasUnseenForUser(uid)) {
                  final unseen =
                      Map<String, dynamic>.from(group.unseenMessages);
                  unseen[uid] = false;
                  return group.copyWith(unseenMessages: unseen);
                }
                return group;
              })
              .toList();
        }
      }
    } catch (e) {
      log('Error reading cached groups: $e');
    }
    return [];
  }

  Stream<List<GroupModel>> _watchGroupsStream({
    required String cacheCategory,
    required Query<Map<String, dynamic>> query,
    required List<GroupModel> Function() readLocalCache,
    void Function(List<GroupModel>)? sort,
  }) {
    final uid = _getEffectiveUserId();
    if (uid == null) return const Stream.empty();

    final controller = StreamController<List<GroupModel>>();
    List<GroupModel>? lastEmitted;

    void emitIfChanged(List<GroupModel> next) {
      if (controller.isClosed) return;
      if (lastEmitted != null && _areGroupListsEqual(lastEmitted!, next)) {
        return;
      }
      lastEmitted = next;
      controller.add(next);
    }

    // 1. Immediately emit cached groups from Hive (0ms)
    final initialCached = readLocalCache();
    if (initialCached.isNotEmpty) {
      log('⚡ [Instant Cache] Emitted ${initialCached.length} groups ($cacheCategory) from Hive');
      emitIfChanged(initialCached);
    }

    // 2. React immediately whenever local/background sync updates groups_cache
    void onLocalCacheChanged() {
      final updated = readLocalCache();
      if (updated.isNotEmpty) {
        emitIfChanged(updated);
      }
    }

    _activeGroupListListeners.add(onLocalCacheChanged);

    // 3. Stream from Firestore, preserving newer local summaries & read watermarks
    final firestoreSub = query.snapshots().map((event) {
      final cachedById = <String, GroupModel>{
        for (final g in readLocalCache()) g.groupId: g,
      };
      final List<GroupModel> groups = [];
      for (var document in event.docs) {
        try {
          final remote = GroupModel.fromMap(document.data());
          if (remote.membersUid.contains(uid)) {
            groups.add(
              _mergeGroupWithLocalCacheAndWatermark(
                remote: remote,
                cached: cachedById[remote.groupId],
                uid: uid,
              ),
            );
          }
        } catch (e) {
          log("Error parsing group ${document.id}: $e");
        }
      }

      if (sort != null) {
        sort(groups);
      }

      try {
        if (Hive.isBoxOpen('groups_cache')) {
          Hive.box('groups_cache').put(
            '${cacheCategory}_$uid',
            groups.map((g) => g.toMap()).toList(),
          );
        }
      } catch (e) {
        log('Error saving $cacheCategory groups to Hive: $e');
      }

      return groups;
    }).listen(
      emitIfChanged,
      onError: (e) {
        if (!controller.isClosed) controller.addError(e);
      },
      onDone: () {
        if (!controller.isClosed) controller.close();
      },
    );

    controller.onCancel = () {
      _activeGroupListListeners.remove(onLocalCacheChanged);
      firestoreSub.cancel();
    };

    return controller.stream;
  }

  Stream<List<GroupModel>> getQueenPoojaStream() {
    return _watchGroupsStream(
      cacheCategory: 'groups_pooja',
      query: firestore
          .collection('groups')
          .where('queendom', isEqualTo: 'Queen Pooja')
          .orderBy('order'),
      readLocalCache: () => getCachedGroups('groups_pooja'),
    );
  }

  Stream<List<GroupModel>> getQueenRashmikaStream() {
    return _watchGroupsStream(
      cacheCategory: 'groups_rashmika',
      query: firestore
          .collection('groups')
          .where('queendom', isEqualTo: 'Queen Rashmika')
          .orderBy('order'),
      readLocalCache: () => getCachedGroups('groups_rashmika'),
    );
  }

  Stream<List<GroupModel>> getChatGroups() {
    // Return all groups (Queen Pooja and Queen Rashmika queendoms) where user is a member
    return getAllUserGroups();
  }

  List<GroupModel> _readAllCachedUserGroups() {
    try {
      final pooja = getCachedGroups('groups_pooja');
      final rashmika = getCachedGroups('groups_rashmika');
      final allCached = getCachedGroups('groups_all');

      final Map<String, GroupModel> mergedMap = {};
      for (final g in allCached) {
        if (g.queendom == 'Queen Pooja' || g.queendom == 'Queen Rashmika') {
          mergedMap[g.groupId] = g;
        }
      }
      for (final g in pooja) {
        final prev = mergedMap[g.groupId];
        if (prev == null ||
            (g.timeSent?.millisecondsSinceEpoch ?? 0) >=
                (prev.timeSent?.millisecondsSinceEpoch ?? 0)) {
          mergedMap[g.groupId] = g;
        }
      }
      for (final g in rashmika) {
        final prev = mergedMap[g.groupId];
        if (prev == null ||
            (g.timeSent?.millisecondsSinceEpoch ?? 0) >=
                (prev.timeSent?.millisecondsSinceEpoch ?? 0)) {
          mergedMap[g.groupId] = g;
        }
      }

      if (mergedMap.isNotEmpty) {
        return mergedMap.values.toList()
          ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      }
    } catch (e) {
      log('Error reading cached all groups: $e');
    }
    return [];
  }

  /// Returns all groups (Queen Pooja and Queen Rashmika queendoms) where the user is a member.
  Stream<List<GroupModel>> getAllUserGroups() {
    return _watchGroupsStream(
      cacheCategory: 'groups_all',
      query: firestore
          .collection('groups')
          .where('queendom', whereIn: ['Queen Pooja', 'Queen Rashmika']),
      readLocalCache: _readAllCachedUserGroups,
      sort: (groups) =>
          groups.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
    );
  }

  Future<void> setChatMessageSeen(
    BuildContext context,
    String groupId,
    String messageId,
  ) async {
    try {
      final currentUserId = auth.currentUser?.uid;
      if (currentUserId == null) return;

      log('👁️ Marking group message as seen: $messageId');

      // ✅ Check if message still exists in Firestore before updating
      final messageDoc = await firestore
          .collection('groups')
          .doc(groupId)
          .collection('chats')
          .doc(messageId)
          .get();

      if (messageDoc.exists) {
        await firestore
            .collection('groups')
            .doc(groupId)
            .collection('chats')
            .doc(messageId)
            .update({'isSeen': true, 'isDelivered': true});

        log('✅ Marked message $messageId as seen in Firestore');

        // ✅ Update Hive cache immediately so UI reflects change
        await _updateSeenInHive(groupId, messageId);
      } else {
        log('⚠️ Message $messageId not in Firestore — updating Hive only');
        await _updateSeenInHive(groupId, messageId);
      }

      // ✅ Always clear unseen count for current user
      await firestore.collection('groups').doc(groupId).update({
        'unseenMessages.$currentUserId': false,
      });

      log('✅ Cleared unseen count for user $currentUserId');
    } catch (e) {
      log('❌ Error in setChatMessageSeen: $e');
    }
  }

  /// Mark all unread group messages as seen and clear the group badge for current user
  Future<void> markGroupAsSeen(String groupId) async {
    final currentUserId = auth.currentUser?.uid;
    if (currentUserId == null || groupId.isEmpty) return;

    if (_markGroupAsSeenInFlight.contains(groupId)) {
      _markGroupAsSeenPending.add(groupId);
      return;
    }
    _markGroupAsSeenInFlight.add(groupId);

    try {
      FirebaseNotificationService.cancelNotificationsForChat(groupId);

      // 0. Clear local badge & record cross-isolate read watermark immediately (0ms)
      unawaited(
        BackgroundChatStateSync.recordGroupMarkedRead(
          currentUserId: currentUserId,
          groupId: groupId,
        ),
      );
      await BackgroundChatStateSync.markGroupSeenInGroupsCache(
        currentUserId: currentUserId,
        groupId: groupId,
      );
      notifyGroupListsChanged();

      // 1. Immediately clear unseen badge on the group document for current user
      try {
        await firestore.collection('groups').doc(groupId).update({
          'unseenMessages.$currentUserId': false,
        });
        log('✅ Cleared unseen badge on group $groupId for user $currentUserId');
      } catch (e) {
        log('Note: could not update group unseenMessages: $e');
      }

      // 2. Find any unseen messages not sent by current user and mark them as seen
      try {
        final unreadDocs = await firestore
            .collection('groups')
            .doc(groupId)
            .collection('chats')
            .where('isSeen', isEqualTo: false)
            .get();

        final toUpdate = unreadDocs.docs.where((doc) {
          final data = doc.data();
          return data['senderId'] != currentUserId;
        }).toList();

        if (toUpdate.isNotEmpty) {
          log('👁️ Found ${toUpdate.length} unread group messages to mark seen');
          final batch = firestore.batch();
          for (var doc in toUpdate) {
            batch.update(doc.reference, {'isSeen': true, 'isDelivered': true});
          }
          await batch.commit();
          log('✅ Batch marked ${toUpdate.length} group messages as seen in Firestore');
        }
      } catch (e) {
        log('❌ Error batch marking group messages seen in Firestore: $e');
      }

      // 3. Update Hive cache
      await _markGroupSeenInHive(groupId, currentUserId);
    } finally {
      _markGroupAsSeenInFlight.remove(groupId);
      if (_markGroupAsSeenPending.remove(groupId)) {
        unawaited(markGroupAsSeen(groupId));
      }
    }
  }

  Future<void> _markGroupSeenInHive(String groupId, String currentUserId) async {
    try {
      final box = Hive.isBoxOpen('messages')
          ? Hive.box('messages')
          : await Hive.openBox('messages');

      final cachedData = box.get(groupId, defaultValue: []);
      if (cachedData is List) {
        final messages = cachedData.cast<GroupChatMessageModel>();
        bool changed = false;
        final updated = messages.map((m) {
          if (m.senderId != currentUserId && (!m.isSeen || !m.isDelivered)) {
            changed = true;
            return m.copyWith(isSeen: true, isDelivered: true);
          }
          return m;
        }).toList();

        if (changed) {
          await box.put(groupId, updated);
          log('✅ Hive cache updated: all messages marked seen for group $groupId');
        }
      }
    } catch (e) {
      log('❌ Error updating Hive cache for seen group: $e');
    }
  }

  // ✅ Awaitable Hive update (was fire-and-forget before)
  Future<void> _updateSeenInHive(String groupId, String messageId) async {
    try {
      final box = Hive.isBoxOpen('messages')
          ? Hive.box('messages')
          : await Hive.openBox('messages');

      final cachedData = box.get(groupId, defaultValue: []);
      if (cachedData is List) {
        final messages = cachedData.cast<GroupChatMessageModel>();
        final updated = messages.map((m) {
          return m.messageId == messageId ? m.copyWith(isSeen: true, isDelivered: true) : m;
        }).toList();
        await box.put(groupId, updated);
        log('💾 Updated message $messageId as seen in Hive');
      }
    } catch (e) {
      log('❌ Error updating Hive: $e');
    }
  }

  Future<void> _saveMessageToMessageSubcollection({
    required String senderId,
    required List<String> receiverIds,
    required String groupId,
    required String text,
    required DateTime timeSent,
    required String messageId,
    required String username,
    required String name,
    required String messageType,
    String? fileMessageData,
    required MessageReply? messageReply,
    required String senderUsername,
    required String? receiverUserName,
    required String messageReplyType,
    required List<String> fcmToken,
    required String groupName,
    String senderProfilePic = '',
    bool sendNotification = true,
  }) async {
    final message = GroupChatMessageModel(
      senderId: senderId,
      groupId: groupId,
      receiverIds: receiverIds,
      text: text,
      messageType: messageType,
      timeSent: timeSent,
      messageId: messageId,
      isSeen: false,
      isSending: false,
      fileMessageData: fileMessageData,
      repliedMessage: messageReply == null
          ? ''
          : (messageReply.messageType == 'text' || messageReply.messageType == 'wish')
          ? messageReply.message
          : (messageReply.message.isNotEmpty && messageReply.fileMessageData.isEmpty)
          ? messageReply.message
          : messageReply.fileMessageData,
      repliedTo: messageReply == null
          ? ''
          : messageReply.isMe
          ? senderUsername
          : receiverUserName ?? '',
      repliedMessageType: messageReplyType,
    );

    try {
      await firestore
          .collection('groups')
          .doc(groupId)
          .collection('chats')
          .doc(messageId)
          .set(message.toMap());

      await saveGroupMessageToHive(groupId, message);

      if (sendNotification) {
        _sendGroupNotificationAsync(
          fcmToken: fcmToken,
          name: name,
          groupName: groupName,
          groupId: groupId,
          messageType: messageType,
          text: text,
          messageReply: messageReply,
          senderId: senderId,
          messageId: messageId,
          timeSent: timeSent,
          fileMessageData: fileMessageData,
          receiverIds: receiverIds,
          senderUsername: senderUsername,
          receiverUserName: receiverUserName,
          messageReplyType: messageReplyType,
          senderProfilePic: senderProfilePic,
        );
      }
    } catch (e) {
      log('❌ Error saving message: $e');
    }
  }

  void _sendGroupNotificationAsync({
    required List<String> fcmToken,
    required String name,
    required String groupName,
    required String groupId,
    required String messageType,
    required String text,
    required MessageReply? messageReply,
    required String senderId,
    required String messageId,
    required DateTime timeSent,
    String? fileMessageData,
    List<String> receiverIds = const [],
    String? senderUsername,
    String? receiverUserName,
    String? messageReplyType,
    String senderProfilePic = '',
  }) {
    Future.microtask(() async {
      try {
        log('📢 _sendGroupNotificationAsync called with ${fcmToken.length} candidate tokens for group "$groupName" ($groupId)');
        // Backend notify/index.js targets FCM registration tokens rather than FIDs.
        String? currentUserToken;
        try {
          // ignore: deprecated_member_use
          currentUserToken = await FirebaseMessaging.instance.getToken();
        } catch (_) {}

        List<String> validTokens = fcmToken
            .map((token) => token.trim())
            .where((token) => token.isNotEmpty && token != currentUserToken)
            .toSet()
            .toList();

        String? fetchedGroupPic;

        // If candidate tokens empty, attempt emergency fallback from group document in Firestore
        if (validTokens.isEmpty) {
          log('⚠️ Candidate tokens empty/filtered, checking group document in Firestore as emergency fallback...');
          try {
            final groupDoc =
                await firestore.collection('groups').doc(groupId).get();
            if (groupDoc.exists && groupDoc.data() != null) {
              fetchedGroupPic = groupDoc.data()!['groupPic']?.toString();
              final storedTokens =
                  List<String>.from(groupDoc.data()!['fcmTokens'] ?? []);
              validTokens = storedTokens
                  .where((t) => t.isNotEmpty && t != currentUserToken)
                  .toSet()
                  .toList();
              log('🔄 Fallback found ${validTokens.length} stored tokens from group doc');
            }
          } catch (e) {
            log('❌ Fallback failed: $e');
          }
        }

        if (validTokens.isEmpty) {
          log('⚠️ No recipient tokens found for group $groupId. Skipping notification.');
          return;
        }

        log('🚀 Sending group notification to ${validTokens.length} recipients for group: "$groupName"');

        final resolvedAvatars = await Future.wait<String?>([
          NotificationMediaHelper.resolveGroupAvatarUrl(
            directGroupPic: fetchedGroupPic,
            groupId: groupId,
            firestoreOverride: firestore,
          ),
          NotificationMediaHelper.resolveUserAvatarUrl(
            directProfilePic: senderProfilePic,
            uid: senderId,
            firestoreOverride: firestore,
          ),
        ]);
        final resolvedGroupPic = resolvedAvatars[0];
        final resolvedSenderPic = resolvedAvatars[1];

        String body;
        if (messageReply != null) {
          switch (messageReply.messageType) {
            case 'text':
              body = 'Replying to: "${messageReply.message}"';
              break;
            case 'image':
              body = '📷 Replying to an image';
              break;
            case 'video':
              body = '🎥 Replying to a video';
              break;
            case 'gif':
              body = '🎞️ Replying to a GIF';
              break;
            default:
              body = '↩️ Replying to a message';
          }
        } else {
          switch (messageType) {
            case 'text':
              body = text;
              break;
            case 'image':
              body = '📷 Photo';
              break;
            case 'video':
              body = '🎥 Video';
              break;
            case 'gif':
              body = '🎞️ GIF';
              break;
            case 'document':
              body = '📄 ${text.isNotEmpty ? text : 'Document'}';
              break;
            default:
              body = '📎 Media message';
          }
        }

        final isWish = messageReply == null &&
            WishHelper.isWish(messageType: messageType, text: text);

        final String finalTitle = isWish
            ? WishHelper.getNotificationTitle(
                senderName: name,
                groupName: groupName,
                text: text,
              )
            : groupName;

        final String finalBody = isWish
            ? WishHelper.getNotificationBody(senderName: name, text: text)
            : "$name: $body";

        await sendMultipleNotification(
          validTokens,
          finalTitle,
          finalBody,
          data: {
            'type': 'group',
            'groupId': groupId,
            'groupName': groupName,
            if (resolvedGroupPic != null && resolvedGroupPic.isNotEmpty)
              'groupPic': resolvedGroupPic,
            if (resolvedSenderPic != null && resolvedSenderPic.isNotEmpty)
              'profilePic': resolvedSenderPic,
            'tag': groupId,
            'name': name,
            'senderId': senderId,
            'senderUid': senderId,
            'messageId': messageId,
            'messageType': messageType,
            'text': text,
            'timeSent': timeSent.toIso8601String(),
            if (fileMessageData != null && fileMessageData.isNotEmpty)
              'fileMessageData': fileMessageData,
            if (receiverIds.isNotEmpty)
              'receiverIds': receiverIds.join(','),
            if (messageReply != null) ...{
              'repliedMessage': messageReply.message,
              'repliedTo': messageReply.isMe
                  ? (senderUsername ?? '')
                  : (receiverUserName ?? ''),
              'repliedMessageType':
                  messageReplyType ?? messageReply.messageType,
            },
            if (isWish) 'isWish': 'true',
            if (isWish) 'wishCategory': WishHelper.getWishCategory(text).name,
          },
        );
        log('✅ Group notification sent successfully (isWish: $isWish)');
      } catch (e) {
        log("❌ Error in _sendGroupNotificationAsync: $e");
      }
    });
  }

  Future<void> _saveDataToContactsSubCollection(
    UserModel senderUserData,
    String text,
    DateTime timeSent,
    String groupId,
    String messageType,
    List<String> token,
  ) async {
    try {
      String lastMessage;
      switch (messageType) {
        case "image":
          lastMessage = "📷 Photo";
          break;
        case "video":
          lastMessage = "📽️ Video";
          break;
        case "gif":
          lastMessage = "🎮 Gif";
          break;
        case "document":
          lastMessage = "📄 ${text.isNotEmpty ? text : 'Document'}";
          break;
        default:
          lastMessage = text;
      }

      final currentUserId = auth.currentUser?.uid ?? senderUserData.uid;
      if (currentUserId == null || currentUserId.isEmpty) return;

      await updateGroupCacheSummaryInHive(
        groupId: groupId,
        senderId: currentUserId,
        lastMessage: lastMessage,
        timeSent: timeSent,
      );

      final groupDoc = await firestore.collection('groups').doc(groupId).get();
      if (!groupDoc.exists) return;

      final groupData = groupDoc.data()!;
      final membersUid = List<String>.from(groupData['membersUid'] ?? []);

      final tokenFutures = membersUid.map((uid) async {
        try {
          final userDoc = await firestore.collection('users').doc(uid).get();
          if (userDoc.exists) {
            final token = userDoc.data()?['fcmToken'];
            if (token != null && token.isNotEmpty) return token as String;
          }
        } catch (e) {
          log('❌ Error fetching token for user $uid: $e');
        }
        return null;
      }).toList();

      final tokenResults = await Future.wait(tokenFutures);
      final freshFcmTokens = tokenResults
          .where((token) => token != null)
          .cast<String>()
          .toList();

      final currentStoredTokens =
          List<String>.from(groupData['fcmTokens'] ?? []);
      final updatedFcmTokens =
          freshFcmTokens.isNotEmpty ? freshFcmTokens : currentStoredTokens;

      Map<String, bool> unseenMessages = {};
      for (var uid in membersUid) {
        unseenMessages[uid] = (uid != currentUserId);
      }

      await updateGroupCacheSummaryInHive(
        groupId: groupId,
        senderId: currentUserId,
        lastMessage: lastMessage,
        timeSent: timeSent,
        unseenMessages: unseenMessages,
      );

      await firestore.collection('groups').doc(groupId).update({
        'senderId': currentUserId,
        'lastMessage': lastMessage,
        'timeSent': timeSent.millisecondsSinceEpoch,
        'unseenMessages': unseenMessages,
        'fcmTokens': updatedFcmTokens,
      });
    } catch (e) {
      log('❌ Error updating group: $e');
    }
  }

  Future<void> sendTextMessage({
    BuildContext? context,
    required String text,
    required List<String> receiverIds,
    required String groupId,
    required UserModel senderUser,
    required String messageType,
    required MessageReply? messageReply,
    required List<String> fcmToken,
    required String groupName,
    required String type,
    dynamic file,
    String? mediaGroupId,
    bool sendNotification = true,
  }) async {
    try {
      String? fileData;
      var timeSent = DateTime.now();
      var messageId = const Uuid().v1();

      final currentUserId = auth.currentUser?.uid ?? senderUser.uid ?? '';
      if (currentUserId.isEmpty) {
        log('❌ Error: currentUserId is empty');
        return;
      }
      final senderName = senderUser.name ?? senderUser.userName ?? 'User';
      final senderUsername = senderUser.userName ?? senderUser.name ?? 'User';

      String? optimisticFileData;
      if (mediaGroupId != null && mediaGroupId.isNotEmpty && file is File) {
        optimisticFileData = jsonEncode({'url': file.path, 'groupId': mediaGroupId});
      } else if (file is File) {
        optimisticFileData = file.path;
      } else if (file is String) {
        optimisticFileData = file;
      }

      final optimisticMessage = GroupChatMessageModel(
        senderId: currentUserId,
        receiverIds: receiverIds,
        groupId: groupId,
        text: text,
        messageType: messageType,
        timeSent: timeSent,
        messageId: messageId,
        isSeen: false,
        isDelivered: false,
        isSending: true,
        fileMessageData: optimisticFileData,
        repliedMessage: messageReply == null
            ? ''
            : (messageReply.messageType == 'text' || messageReply.messageType == 'wish')
            ? messageReply.message
            : (messageReply.message.isNotEmpty && messageReply.fileMessageData.isEmpty)
            ? messageReply.message
            : messageReply.fileMessageData,
        repliedTo: messageReply == null
            ? ''
            : messageReply.isMe
            ? senderName
            : '',
        repliedMessageType: messageReply == null ? 'text' : messageReply.messageType,
      );
      await saveGroupMessageToHive(groupId, optimisticMessage);

      Future<void> performSend(
        void Function(String message, {int? progress, int? maxProgress}) updateProgress,
      ) async {
        if (messageType == "image" && file != null) {
          if (file is File) {
            fileData = await uploadImageToCloudinary(
              file,
              type,
              onProgress: (sent, total) {
                final pct = total > 0 ? (sent / total * 100).toInt() : 0;
                updateProgress('Uploading image ($pct%)...', progress: sent, maxProgress: total);
              },
            );
            if (fileData != null && fileData!.isNotEmpty) {
              MediaCacheService().registerLocalMapping(fileData!, file.path);
            }
          } else if (file is String) {
            fileData = file;
          }
        } else if (messageType == "video" && file != null) {
          if (file is File) {
            fileData = await uploadVideoToCloudinary(
              file,
              type,
              onProgress: (sent, total) {
                final pct = total > 0 ? (sent / total * 100).toInt() : 0;
                updateProgress('Uploading video ($pct%)...', progress: sent, maxProgress: total);
              },
            );
            if (fileData != null && fileData!.isNotEmpty) {
              MediaCacheService().registerLocalMapping(fileData!, file.path);
            }
          } else if (file is String) {
            fileData = file;
          }
        } else if (messageType == "gif" && file != null) {
          if (file is File) {
            log("📤 Uploading GIF for group message: $messageId");
            fileData = await uploadImageToCloudinary(
              file,
              type,
              onProgress: (sent, total) {
                final pct = total > 0 ? (sent / total * 100).toInt() : 0;
                updateProgress('Uploading GIF ($pct%)...', progress: sent, maxProgress: total);
              },
            );
            log("✅ GIF uploaded for group: $fileData");
            if (fileData != null && fileData!.isNotEmpty) {
              MediaCacheService().registerLocalMapping(fileData!, file.path);
            }
          } else if (file is String) {
            fileData = file;
          }
        } else if (messageType == "url" && file != null) {
          fileData = file;
        } else if (messageType == "document" && file != null) {
          if (file is File) {
            log("📤 Uploading document for group message: $messageId");
            fileData = await uploadDocumentToCloudinary(
              file,
              type,
              onProgress: (sent, total) {
                final pct = total > 0 ? (sent / total * 100).toInt() : 0;
                updateProgress('Uploading document ($pct%)...', progress: sent, maxProgress: total);
              },
            );
            log("✅ Document uploaded for group: $fileData");
            if (fileData != null && fileData!.isNotEmpty) {
              MediaCacheService().registerLocalMapping(fileData!, file.path);
            }
          } else if (file is String) {
            fileData = file;
          }
        } else if (file is String) {
          fileData = file;
        }

        if (file is File && (fileData == null || fileData!.isEmpty)) {
          throw Exception(
            'Failed to upload $messageType. Please check your connection and try again.',
          );
        }

        // Embed mediaGroupId into fileMessageData for grouped-media support
        if (mediaGroupId != null && mediaGroupId.isNotEmpty && fileData != null) {
          try {
            final existing = jsonDecode(fileData!);
            if (existing is Map<String, dynamic>) {
              final map = Map<String, dynamic>.from(existing);
              map['groupId'] = mediaGroupId;
              fileData = jsonEncode(map);
            } else {
              fileData = jsonEncode({'url': fileData, 'groupId': mediaGroupId});
            }
          } catch (_) {
            fileData = jsonEncode({'url': fileData, 'groupId': mediaGroupId});
          }
        } else if (mediaGroupId != null && mediaGroupId.isNotEmpty && file is File) {
          fileData = jsonEncode({'url': file.path, 'groupId': mediaGroupId});
        }

        List<String> freshFcmTokens = const [];
        if (sendNotification) {
          freshFcmTokens = await FCMTokenManager.getGroupMemberTokens(
            groupId,
          );

          // Fall back to passed fcmToken from widget if fresh lookup returned empty
          if (freshFcmTokens.isEmpty && fcmToken.isNotEmpty) {
            log('⚠️ freshFcmTokens was empty in sendTextMessage, using passed fcmToken (${fcmToken.length} tokens)');
            freshFcmTokens = List<String>.from(fcmToken);
          }
        }

        updateProgress('Saving message...');

        await Future.wait([
          _saveDataToContactsSubCollection(
            senderUser,
            text,
            timeSent,
            groupId,
            messageType,
            freshFcmTokens,
          ),
          _saveMessageToMessageSubcollection(
            senderId: currentUserId,
            groupId: groupId,
            text: text,
            timeSent: timeSent,
            messageType: messageType,
            messageId: messageId,
            name: senderName,
            username: senderUsername,
            fileMessageData: fileData,
            receiverUserName: "",
            senderUsername: senderName,
            messageReplyType: messageReply == null
                ? "text"
                : messageReply.messageType,
            messageReply: messageReply,
            fcmToken: freshFcmTokens,
            receiverIds: receiverIds,
            groupName: groupName,
            senderProfilePic: senderUser.profilePic ?? '',
            sendNotification: sendNotification,
          ),
        ]);
      }

      final isMediaUpload = file is File;
      if (isMediaUpload) {
        await BackgroundTaskService.instance.runWithBackgroundTask(
          title: 'Sending $messageType to $groupName',
          initialMessage: 'Uploading $messageType...',
          successMessage: '${messageType[0].toUpperCase()}${messageType.substring(1)} sent',
          kind: AiLiveTaskKind.mediaSend,
          targetLabel: groupName,
          currentItemLabel: 'Group $messageType',
          previewFile: messageType == 'image' ? file : null,
          task: (updateProgress) => performSend(updateProgress),
        );
      } else {
        await performSend((_, {progress, maxProgress}) {});
      }
    } catch (e) {
      log("❌ Error sending message: $e");
      _removeOptimisticGroupMessageFromHive(groupId);
      try {
        if (context != null && context.mounted) {
          showSnackBar(context: context, content: e.toString());
        }
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> sendRoleplayMessage({
    required String groupId,
    required String imageUrl,
    String? caption,
    required List<String> receiverIds,
  }) async {
    try {
      final messageId = const Uuid().v1();
      final timeSent = DateTime.now();

      final message = GroupChatMessageModel(
        senderId: 'roleplay',
        receiverIds: receiverIds,
        groupId: groupId,
        text: caption ?? '',
        messageType: 'roleplay',
        timeSent: timeSent,
        messageId: messageId,
        isSeen: true,
        isDelivered: true,
        fileMessageData: imageUrl,
        repliedMessage: '',
        repliedTo: '',
        repliedMessageType: 'text',
      );

      await saveGroupMessageToHive(groupId, message);

      await firestore
          .collection('groups')
          .doc(groupId)
          .collection('chats')
          .doc(messageId)
          .set(message.toMap());

      await firestore.collection('groups').doc(groupId).update({
        'lastMessage': '🎭 Roleplay photo',
        'timeSent': timeSent.millisecondsSinceEpoch,
      });
    } catch (e) {
      log('❌ Error posting roleplay message: $e');
    }
  }

  /// Persists or updates a group message in Hive `'messages'` storage and notifies listeners.
  Future<void> saveGroupMessageToHive(
    String groupId,
    GroupChatMessageModel message,
  ) async {
    try {
      final box = Hive.isBoxOpen('messages')
          ? Hive.box('messages')
          : await Hive.openBox('messages');

      final cachedData = box.get(groupId, defaultValue: []);
      final messages = _safeCastGroupMessages(cachedData);
      final existingIndex =
          messages.indexWhere((m) => m.messageId == message.messageId);
      if (existingIndex >= 0) {
        messages[existingIndex] = message;
      } else {
        messages.add(message);
        messages.sort((a, b) => a.timeSent.compareTo(b.timeSent));
      }
      await box.put(groupId, messages);
      log(
        '💾 Saved group message to Hive: ${message.messageId} (isSending=${message.isSending})',
      );

      notifyGroupChatListeners(groupId, messages);
    } catch (e) {
      log('❌ Error saving group message to Hive: $e');
    }
  }

  /// Updates the cached preview (`lastMessage`, `timeSent`, `unseenMessages`) in `'groups_cache'`.
  Future<void> updateGroupCacheSummaryInHive({
    required String groupId,
    required String senderId,
    required String lastMessage,
    required DateTime timeSent,
    Map<String, bool>? unseenMessages,
  }) async {
    await _updateGroupFieldsInHiveCache(groupId, {
      'senderId': senderId,
      'lastMessage': lastMessage,
      'timeSent': timeSent.millisecondsSinceEpoch,
      'unseenMessages': ?unseenMessages,
    });
  }

  void _removeOptimisticGroupMessageFromHive(String groupId) async {
    try {
      if (Hive.isBoxOpen('messages')) {
        final box = Hive.box('messages');
        final cachedData = box.get(groupId, defaultValue: []);
        if (cachedData is List) {
          final messages = _safeCastGroupMessages(cachedData);
          messages.removeWhere((m) => m.isSending);
          await box.put(groupId, messages);

          notifyGroupChatListeners(groupId, messages);
        }
      }
    } catch (_) {}
  }

  Future<List<GroupChatMessageModel>> getSharedGroupMedia(
    String groupId,
  ) async {
    final List<GroupChatMessageModel> allMedia = [];
    final Set<String> seenIds = {};

    // Step 1: Load from Hive (contains all seen/deleted messages)
    try {
      final box = Hive.isBoxOpen('messages')
          ? Hive.box('messages')
          : await Hive.openBox('messages');

      final cachedData = box.get(groupId, defaultValue: []);
      if (cachedData is List) {
        final messages = cachedData.cast<GroupChatMessageModel>();
        for (var m in messages) {
          if (['image', 'video', 'gif', 'roleplay'].contains(m.messageType) &&
              m.fileMessageData != null &&
              m.fileMessageData!.isNotEmpty) {
            allMedia.add(m);
            seenIds.add(m.messageId);
          }
        }
      }
      log('📦 Hive group media count: ${allMedia.length}');
    } catch (e) {
      log('❌ Hive group media error: $e');
    }

    // Step 2: Fetch from Firestore (recent unseen messages)
    try {
      final snapshot = await firestore
          .collection('groups')
          .doc(groupId)
          .collection('chats')
          .where('messageType', whereIn: ['image', 'video', 'gif', 'roleplay'])
          .orderBy('timeSent', descending: true)
          .get();

      for (var doc in snapshot.docs) {
        final data = doc.data();
        data['isSeen'] = data['isSeen'] ?? false;
        final msg = GroupChatMessageModel.fromMap(data);
        if (!seenIds.contains(msg.messageId) &&
            msg.fileMessageData != null &&
            msg.fileMessageData!.isNotEmpty) {
          allMedia.add(msg);
        }
      }
      log('🔥 Total group media after merge: ${allMedia.length}');
    } catch (e) {
      log('❌ Firestore group media error: $e');
    }

    allMedia.sort((a, b) => b.timeSent.compareTo(a.timeSent));
    return allMedia;
  }

  Future<List<GroupChatMessageModel>> getSharedGroupLinks(
    String groupId,
  ) async {
    final List<GroupChatMessageModel> allLinks = [];
    final Set<String> seenIds = {};

    // Step 1: Load from Hive
    try {
      final box = Hive.isBoxOpen('messages')
          ? Hive.box('messages')
          : await Hive.openBox('messages');

      final cachedData = box.get(groupId, defaultValue: []);
      if (cachedData is List) {
        final messages = cachedData.cast<GroupChatMessageModel>();
        for (var m in messages) {
          if (m.messageType == 'text' && _containsUrl(m.text)) {
            allLinks.add(m);
            seenIds.add(m.messageId);
          }
        }
      }
      log('📦 Hive group links count: ${allLinks.length}');
    } catch (e) {
      log('❌ Hive group links error: $e');
    }

    // Step 2: Fetch from Firestore
    try {
      final snapshot = await firestore
          .collection('groups')
          .doc(groupId)
          .collection('chats')
          .where('messageType', isEqualTo: 'text')
          .orderBy('timeSent', descending: true)
          .get();

      for (var doc in snapshot.docs) {
        final data = doc.data();
        data['isSeen'] = data['isSeen'] ?? false;
        final msg = GroupChatMessageModel.fromMap(data);
        if (!seenIds.contains(msg.messageId) && _containsUrl(msg.text)) {
          allLinks.add(msg);
        }
      }
      log('🔥 Total group links after merge: ${allLinks.length}');
    } catch (e) {
      log('❌ Firestore group links error: $e');
    }

    allLinks.sort((a, b) => b.timeSent.compareTo(a.timeSent));
    return allLinks;
  }

  bool _containsUrl(String text) {
    return RegExp(r'https?://[^\s]+', caseSensitive: false).hasMatch(text);
  }

  Future<void> toggleGroupReaction({
    required String groupId,
    required String messageId,
    required String emoji,
  }) async {
    final currentUserId = auth.currentUser?.uid;
    if (currentUserId == null) return;

    // 1. Optimistically update local Hive cache for instant 0ms UI feedback
    try {
      if (Hive.isBoxOpen('messages')) {
        final box = Hive.box('messages');
        final cachedData = box.get(groupId, defaultValue: []);
        final messages = _safeCastGroupMessages(cachedData);
        final idx = messages.indexWhere((m) => m.messageId == messageId);
        if (idx >= 0) {
          final oldMsg = messages[idx];
          final updatedReactions = Map<String, String>.from(oldMsg.reactions);
          if (updatedReactions[currentUserId] == emoji) {
            updatedReactions.remove(currentUserId);
          } else {
            updatedReactions[currentUserId] = emoji;
          }
          messages[idx] = oldMsg.copyWith(reactions: updatedReactions);
          await box.put(groupId, messages);
        }
      }
    } catch (e) {
      log('Error optimistically updating group reaction in Hive: $e');
    }

    // 2. Persist to Firestore
    try {
      final msgRef = firestore
          .collection('groups')
          .doc(groupId)
          .collection('chats')
          .doc(messageId);

      final snapshot = await msgRef.get();
      if (!snapshot.exists) return;

      final data = snapshot.data();
      final reactions = (data?['reactions'] is Map)
          ? Map<String, dynamic>.from(data!['reactions'] as Map)
          : <String, dynamic>{};

      if (reactions[currentUserId] == emoji) {
        // Toggle OFF (remove reaction)
        await msgRef.update({'reactions.$currentUserId': FieldValue.delete()});
      } else {
        // Add or change reaction
        await msgRef.update({'reactions.$currentUserId': emoji});
      }

      log('✅ Group reaction updated: $emoji on message $messageId in group $groupId');
    } catch (e) {
      log('❌ Error toggling group reaction: $e');
    }
  }

  Future<void> editGroupMessage({
    required String groupId,
    required String messageId,
    required String newText,
  }) async {
    final currentUserId = auth.currentUser?.uid;
    if (currentUserId == null || newText.trim().isEmpty) return;

    final trimmedText = newText.trim();

    // 1. Optimistically update local Hive cache (0ms)
    try {
      if (Hive.isBoxOpen('messages')) {
        final box = Hive.box('messages');
        final cachedData = box.get(groupId, defaultValue: []);
        final messages = _safeCastGroupMessages(cachedData);
        final idx = messages.indexWhere((m) => m.messageId == messageId);
        if (idx >= 0) {
          messages[idx] = messages[idx].copyWith(
            text: trimmedText,
            isEdited: true,
          );
          await box.put(groupId, messages);
          notifyGroupChatListeners(groupId, messages);
        }
      }
    } catch (e) {
      log('❌ Error updating Hive cache for edited group message: $e');
    }

    // 2. Persist to Firestore
    try {
      final msgRef = firestore
          .collection('groups')
          .doc(groupId)
          .collection('chats')
          .doc(messageId);

      await msgRef.update({
        'text': trimmedText,
        'isEdited': true,
      });
    } catch (e) {
      log('❌ Error editing group message in Firestore: $e');
    }
  }

  Future<void> togglePinGroupMessage({
    required String groupId,
    required String messageId,
    required bool pin,
  }) async {
    final currentUserId = auth.currentUser?.uid;
    if (currentUserId == null) return;

    final now = DateTime.now();

    // 1. Optimistically update local Hive cache for instant banner/badge feedback
    try {
      if (Hive.isBoxOpen('messages')) {
        final box = Hive.box('messages');
        final cachedData = box.get(groupId, defaultValue: []);
        final messages = _safeCastGroupMessages(cachedData);
        final idx = messages.indexWhere((m) => m.messageId == messageId);
        if (idx >= 0) {
          messages[idx] = pin
              ? messages[idx].copyWith(
                  isPinned: true,
                  pinnedAt: now,
                  pinnedBy: currentUserId,
                )
              : messages[idx].copyWith(clearPin: true);
          await box.put(groupId, messages);
          notifyGroupChatListeners(groupId, messages);
        }
      }
    } catch (e) {
      log('❌ Error updating Hive cache for pinned group message: $e');
    }

    // 2. Persist to Firestore
    try {
      final msgRef = firestore
          .collection('groups')
          .doc(groupId)
          .collection('chats')
          .doc(messageId);
      await msgRef.update({
        'isPinned': pin,
        'pinnedAt': pin ? now.millisecondsSinceEpoch : null,
        'pinnedBy': pin ? currentUserId : null,
      });
    } catch (e) {
      log('❌ Error updating group pin state in Firestore: $e');
    }
  }

  Future<void> deleteGroupMessageForMe({
    required String groupId,
    required String messageId,
  }) async {
    final currentUserId = auth.currentUser?.uid;
    if (currentUserId == null) return;

    // 1. Optimistically remove from Hive cache
    try {
      if (Hive.isBoxOpen('messages')) {
        final box = Hive.box('messages');
        final cachedData = box.get(groupId, defaultValue: []);
        final messages = _safeCastGroupMessages(cachedData);
        messages.removeWhere((m) => m.messageId == messageId);
        await box.put(groupId, messages);
        notifyGroupChatListeners(groupId, messages);
      }
    } catch (e) {
      log('❌ Error removing from Hive cache for group deleteForMe: $e');
    }

    // 2. Add currentUserId to deletedFor in Firestore
    try {
      final msgRef = firestore
          .collection('groups')
          .doc(groupId)
          .collection('chats')
          .doc(messageId);

      await msgRef.update({
        'deletedFor': FieldValue.arrayUnion([currentUserId]),
      });
    } catch (e) {
      log('❌ Error updating group deletedFor in Firestore: $e');
    }
  }

  Future<void> deleteGroupMessageForEveryone({
    required String groupId,
    required String messageId,
  }) async {
    final currentUserId = auth.currentUser?.uid;
    if (currentUserId == null) return;

    // 1. Optimistically update local Hive cache
    try {
      if (Hive.isBoxOpen('messages')) {
        final box = Hive.box('messages');
        final cachedData = box.get(groupId, defaultValue: []);
        final messages = _safeCastGroupMessages(cachedData);
        final idx = messages.indexWhere((m) => m.messageId == messageId);
        if (idx >= 0) {
          messages[idx] = messages[idx].copyWith(
            text: 'This message was deleted',
            isDeleted: true,
            reactions: {},
          );
          await box.put(groupId, messages);
          notifyGroupChatListeners(groupId, messages);
        }
      }
    } catch (e) {
      log('❌ Error updating Hive cache for group deleteForEveryone: $e');
    }

    // 2. Persist to Firestore
    try {
      final msgRef = firestore
          .collection('groups')
          .doc(groupId)
          .collection('chats')
          .doc(messageId);

      await msgRef.update({
        'text': 'This message was deleted',
        'isDeleted': true,
        'reactions': {},
        'fileMessageData': null,
      });
    } catch (e) {
      log('❌ Error updating group deleteForEveryone in Firestore: $e');
    }
  }
}
