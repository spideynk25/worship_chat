import 'dart:convert';
import 'dart:developer';

import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/features/chat/repositories/chat_repository.dart';
import 'package:worship_chat/features/group/repository/group_repository.dart';

/// Cross-isolate safe summary buffer and read-watermark store for keeping
/// 1-to-1 chat previews, group previews, group badges, and bottom nav bar
/// badges immediately up to date across background FCM isolates, notification
/// action isolates (`Reply` / `Mark as read`), and the live UI isolate.
class BackgroundChatStateSync {
  static const String _pendingOneToOnePrefKey =
      'pending_bg_chat_summaries_v1';
  static const String _pendingGroupPrefKey =
      'pending_bg_group_summaries_v1';
  static const String _chatReadWatermarksPrefKey =
      'chat_read_watermarks_v1';
  static const String _groupReadWatermarksPrefKey =
      'group_read_watermarks_v1';
  static const int _maxWatermarkEntries = 120;

  static final Map<String, ({String userId, String targetId, int readAtMs})>
      _chatReadWatermarks = {};
  static final Map<String, ({String userId, String targetId, int readAtMs})>
      _groupReadWatermarks = {};

  static bool _syncInProgress = false;

  static String _pairKey(String currentUserId, String targetId) =>
      jsonEncode([currentUserId, targetId]);

  /// Clears in-memory watermark state for unit tests.
  static void resetForTests() {
    _chatReadWatermarks.clear();
    _groupReadWatermarks.clear();
    _syncInProgress = false;
  }

  /// Formats a human-readable chat list preview matching the app's existing
  /// conventions for text and media messages.
  static String formatLastMessagePreview({
    required String messageType,
    required String text,
    String? fileMessageData,
    bool isDeleted = false,
  }) {
    if (isDeleted) return 'This message was deleted';
    final trimmedText = text.trim();
    switch (messageType.trim().toLowerCase()) {
      case 'image':
        return '📷 Photo';
      case 'video':
        return '🎥 Video';
      case 'gif':
        return '🎞️ GIF';
      case 'document':
        return '📄 ${trimmedText.isNotEmpty ? trimmedText : 'Document'}';
      case 'location':
        return '📍 Location';
      case 'live_location':
        return '📡 Live Location';
      case 'roleplay':
        return '🎭 Roleplay photo';
      default:
        if (trimmedText.isNotEmpty) return trimmedText;
        if (fileMessageData != null && fileMessageData.trim().isNotEmpty) {
          return '📎 Media';
        }
        return 'New message';
    }
  }

  /// Records an incoming or replied 1-to-1 message summary in SharedPreferences
  /// so the main UI isolate picks it up immediately on resume (and even offline).
  static Future<void> recordOneToOneSummary({
    required String currentUserId,
    required String partnerUid,
    required String name,
    String? profilePic,
    required String lastMessage,
    required DateTime timeSent,
    required bool unseenCount,
  }) async {
    if (currentUserId.isEmpty || partnerUid.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await _reloadPrefs(prefs);
      final map = _readJsonMap(prefs, _pendingOneToOnePrefKey);
      final key = _pairKey(currentUserId, partnerUid);
      final incomingMs = timeSent.millisecondsSinceEpoch;
      final existing = map[key] is Map
          ? Map<String, dynamic>.from(map[key] as Map)
          : <String, dynamic>{};

      final existingMs = (existing['timeSentMs'] as num?)?.toInt() ?? 0;
      final existingReadAt = (existing['readAtMs'] as num?)?.toInt() ?? 0;
      final readWatermarks = _readWatermarkMap(prefs, _chatReadWatermarksPrefKey);
      final persistedReadAt = readWatermarks[key]?.readAtMs ?? 0;
      final memReadAt = _chatReadWatermarks[key]?.readAtMs ?? 0;
      final maxReadAt =
          existingReadAt > persistedReadAt ? existingReadAt : persistedReadAt;
      final effectiveReadAt = maxReadAt > memReadAt ? maxReadAt : memReadAt;

      if (incomingMs >= existingMs) {
        final effectiveUnseen =
            unseenCount && incomingMs > effectiveReadAt;
        map[key] = <String, dynamic>{
          'currentUserId': currentUserId,
          'uid': partnerUid,
          'name': name.trim().isNotEmpty
              ? name.trim()
              : (existing['name']?.toString() ?? ''),
          if (profilePic != null && profilePic.trim().isNotEmpty)
            'profilePic': profilePic.trim()
          else if ((existing['profilePic']?.toString() ?? '').isNotEmpty)
            'profilePic': existing['profilePic'].toString(),
          'lastMessage': lastMessage.trim().isNotEmpty
              ? lastMessage.trim()
              : (existing['lastMessage']?.toString() ?? ''),
          'timeSentMs': incomingMs,
          'unseenCount': effectiveUnseen,
          'readAtMs': effectiveReadAt,
        };
        await prefs.setString(_pendingOneToOnePrefKey, jsonEncode(map));
      }
    } catch (e) {
      log('⚠️ [BackgroundChatStateSync] recordOneToOneSummary error: $e');
    }
  }

  /// Records a 1-to-1 mark-as-read (or self-reply) event so unread badges clear
  /// immediately across isolates and do not flicker back on stale snapshots.
  static Future<void> recordOneToOneMarkedRead({
    required String currentUserId,
    required String partnerUid,
    DateTime? readAt,
  }) async {
    if (currentUserId.isEmpty || partnerUid.isEmpty) return;
    final key = _pairKey(currentUserId, partnerUid);
    final readAtMs = (readAt ?? DateTime.now()).millisecondsSinceEpoch;
    final prevMem = _chatReadWatermarks[key]?.readAtMs ?? 0;
    if (readAtMs > prevMem) {
      _chatReadWatermarks[key] = (
        userId: currentUserId,
        targetId: partnerUid,
        readAtMs: readAtMs,
      );
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await _reloadPrefs(prefs);
      final watermarks = _readWatermarkMap(prefs, _chatReadWatermarksPrefKey);
      if (readAtMs > (watermarks[key]?.readAtMs ?? 0)) {
        watermarks[key] = (
          userId: currentUserId,
          targetId: partnerUid,
          readAtMs: readAtMs,
        );
        await _writeWatermarkMap(prefs, _chatReadWatermarksPrefKey, watermarks);
      }

      final pending = _readJsonMap(prefs, _pendingOneToOnePrefKey);
      if (pending[key] is Map) {
        final existing = Map<String, dynamic>.from(pending[key] as Map);
        final msgMs = (existing['timeSentMs'] as num?)?.toInt() ?? 0;
        final prevReadAt = (existing['readAtMs'] as num?)?.toInt() ?? 0;
        if (readAtMs > prevReadAt) {
          existing['readAtMs'] = readAtMs;
        }
        if (readAtMs >= msgMs) {
          existing['unseenCount'] = false;
        }
        pending[key] = existing;
        await prefs.setString(_pendingOneToOnePrefKey, jsonEncode(pending));
      }
    } catch (e) {
      log('⚠️ [BackgroundChatStateSync] recordOneToOneMarkedRead error: $e');
    }
  }

  /// Records an incoming or replied group message summary in SharedPreferences.
  static Future<void> recordGroupSummary({
    required String currentUserId,
    required String groupId,
    required String senderId,
    required String lastMessage,
    required DateTime timeSent,
    required bool hasUnseen,
  }) async {
    if (currentUserId.isEmpty || groupId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await _reloadPrefs(prefs);
      final map = _readJsonMap(prefs, _pendingGroupPrefKey);
      final key = _pairKey(currentUserId, groupId);
      final incomingMs = timeSent.millisecondsSinceEpoch;
      final existing = map[key] is Map
          ? Map<String, dynamic>.from(map[key] as Map)
          : <String, dynamic>{};

      final existingMs = (existing['timeSentMs'] as num?)?.toInt() ?? 0;
      final existingReadAt = (existing['readAtMs'] as num?)?.toInt() ?? 0;
      final readWatermarks = _readWatermarkMap(prefs, _groupReadWatermarksPrefKey);
      final persistedReadAt = readWatermarks[key]?.readAtMs ?? 0;
      final memReadAt = _groupReadWatermarks[key]?.readAtMs ?? 0;
      final maxReadAt =
          existingReadAt > persistedReadAt ? existingReadAt : persistedReadAt;
      final effectiveReadAt = maxReadAt > memReadAt ? maxReadAt : memReadAt;

      if (incomingMs >= existingMs) {
        final effectiveUnseen = hasUnseen && incomingMs > effectiveReadAt;
        map[key] = <String, dynamic>{
          'currentUserId': currentUserId,
          'groupId': groupId,
          'senderId': senderId,
          'lastMessage': lastMessage.trim().isNotEmpty
              ? lastMessage.trim()
              : (existing['lastMessage']?.toString() ?? ''),
          'timeSentMs': incomingMs,
          'hasUnseen': effectiveUnseen,
          'readAtMs': effectiveReadAt,
        };
        await prefs.setString(_pendingGroupPrefKey, jsonEncode(map));
      }
    } catch (e) {
      log('⚠️ [BackgroundChatStateSync] recordGroupSummary error: $e');
    }
  }

  /// Records a group mark-as-read (or self-reply) event across isolates.
  static Future<void> recordGroupMarkedRead({
    required String currentUserId,
    required String groupId,
    DateTime? readAt,
  }) async {
    if (currentUserId.isEmpty || groupId.isEmpty) return;
    final key = _pairKey(currentUserId, groupId);
    final readAtMs = (readAt ?? DateTime.now()).millisecondsSinceEpoch;
    final prevMem = _groupReadWatermarks[key]?.readAtMs ?? 0;
    if (readAtMs > prevMem) {
      _groupReadWatermarks[key] = (
        userId: currentUserId,
        targetId: groupId,
        readAtMs: readAtMs,
      );
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await _reloadPrefs(prefs);
      final watermarks = _readWatermarkMap(prefs, _groupReadWatermarksPrefKey);
      if (readAtMs > (watermarks[key]?.readAtMs ?? 0)) {
        watermarks[key] = (
          userId: currentUserId,
          targetId: groupId,
          readAtMs: readAtMs,
        );
        await _writeWatermarkMap(
          prefs,
          _groupReadWatermarksPrefKey,
          watermarks,
        );
      }

      final pending = _readJsonMap(prefs, _pendingGroupPrefKey);
      if (pending[key] is Map) {
        final existing = Map<String, dynamic>.from(pending[key] as Map);
        final msgMs = (existing['timeSentMs'] as num?)?.toInt() ?? 0;
        final prevReadAt = (existing['readAtMs'] as num?)?.toInt() ?? 0;
        if (readAtMs > prevReadAt) {
          existing['readAtMs'] = readAtMs;
        }
        if (readAtMs >= msgMs) {
          existing['hasUnseen'] = false;
        }
        pending[key] = existing;
        await prefs.setString(_pendingGroupPrefKey, jsonEncode(pending));
      }
    } catch (e) {
      log('⚠️ [BackgroundChatStateSync] recordGroupMarkedRead error: $e');
    }
  }

  /// Returns the latest known read timestamp (epoch ms) for a 1-to-1 chat.
  static int getChatReadWatermark(String currentUserId, String partnerUid) {
    return _chatReadWatermarks[_pairKey(currentUserId, partnerUid)]?.readAtMs ??
        0;
  }

  /// Returns the latest known read timestamp (epoch ms) for a group chat.
  static int getGroupReadWatermark(String currentUserId, String groupId) {
    return _groupReadWatermarks[_pairKey(currentUserId, groupId)]?.readAtMs ??
        0;
  }

  /// Applies a 1-to-1 read update directly into Hive `'contacts_cache'` and
  /// returns true if an entry changed.
  static Future<bool> markOneToOneSeenInContactsCache({
    required String currentUserId,
    required String partnerUid,
  }) async {
    if (currentUserId.isEmpty || partnerUid.isEmpty) return false;
    try {
      if (!Hive.isBoxOpen('contacts_cache')) return false;
      final box = Hive.box('contacts_cache');
      final cacheKey = 'user_chats_$currentUserId';
      final raw = box.get(cacheKey, defaultValue: []);
      if (raw is! List || raw.isEmpty) return false;

      bool modified = false;
      final updated = <Map<String, dynamic>>[];
      for (final item in raw) {
        if (item is Map) {
          final copy = Map<String, dynamic>.from(item);
          if (copy['uid']?.toString() == partnerUid &&
              copy['unseenCount'] != false) {
            copy['unseenCount'] = false;
            modified = true;
          }
          updated.add(copy);
        }
      }
      if (modified) {
        await box.put(cacheKey, updated);
      }
      return modified;
    } catch (e) {
      log('⚠️ [BackgroundChatStateSync] markOneToOneSeenInContactsCache: $e');
      return false;
    }
  }

  /// Applies a group read update directly into Hive `'groups_cache'` and
  /// returns true if any cached list changed.
  static Future<bool> markGroupSeenInGroupsCache({
    required String currentUserId,
    required String groupId,
  }) async {
    if (currentUserId.isEmpty || groupId.isEmpty) return false;
    try {
      if (!Hive.isBoxOpen('groups_cache')) return false;
      final box = Hive.box('groups_cache');
      bool anyModified = false;
      for (final key in box.keys.toList()) {
        final rawList = box.get(key);
        if (rawList is! List || rawList.isEmpty) continue;
        bool modified = false;
        final updated = rawList.map((item) {
          if (item is Map && item['groupId']?.toString() == groupId) {
            final copy = Map<String, dynamic>.from(item);
            final unseenMap = copy['unseenMessages'] is Map
                ? Map<String, dynamic>.from(copy['unseenMessages'] as Map)
                : <String, dynamic>{};
            if (unseenMap[currentUserId] != false) {
              unseenMap[currentUserId] = false;
              copy['unseenMessages'] = unseenMap;
              modified = true;
            }
            return copy;
          }
          return item;
        }).toList();
        if (modified) {
          await box.put(key, updated);
          anyModified = true;
        }
      }
      return anyModified;
    } catch (e) {
      log('⚠️ [BackgroundChatStateSync] markGroupSeenInGroupsCache: $e');
      return false;
    }
  }

  /// Applies a group message summary directly into Hive `'groups_cache'`.
  /// Returns true if any cached entry was updated.
  static Future<bool> applyGroupSummaryToGroupsCache({
    required String currentUserId,
    required String groupId,
    required String senderId,
    required String lastMessage,
    required DateTime timeSent,
    required bool hasUnseen,
  }) async {
    if (currentUserId.isEmpty || groupId.isEmpty) return false;
    try {
      if (!Hive.isBoxOpen('groups_cache')) return false;
      final box = Hive.box('groups_cache');
      final incomingMs = timeSent.millisecondsSinceEpoch;
      final readAtMs = getGroupReadWatermark(currentUserId, groupId);
      bool anyModified = false;

      for (final key in box.keys.toList()) {
        final rawList = box.get(key);
        if (rawList is! List || rawList.isEmpty) continue;
        bool modified = false;
        final updated = rawList.map((item) {
          if (item is Map && item['groupId']?.toString() == groupId) {
            final copy = Map<String, dynamic>.from(item);
            final existingMs = (copy['timeSent'] as num?)?.toInt() ?? 0;
            if (incomingMs >= existingMs) {
              if (senderId.isNotEmpty) {
                copy['senderId'] = senderId;
              }
              if (lastMessage.trim().isNotEmpty) {
                copy['lastMessage'] = lastMessage.trim();
              }
              copy['timeSent'] = incomingMs;
              final unseenMap = copy['unseenMessages'] is Map
                  ? Map<String, dynamic>.from(copy['unseenMessages'] as Map)
                  : <String, dynamic>{};
              unseenMap[currentUserId] = hasUnseen && incomingMs > readAtMs;
              copy['unseenMessages'] = unseenMap;
              modified = true;
            }
            return copy;
          }
          return item;
        }).toList();
        if (modified) {
          await box.put(key, updated);
          anyModified = true;
        }
      }
      return anyModified;
    } catch (e) {
      log('⚠️ [BackgroundChatStateSync] applyGroupSummaryToGroupsCache: $e');
      return false;
    }
  }

  /// Synchronizes cross-isolate SharedPreferences read watermarks and pending
  /// background FCM summaries into Hive (`contacts_cache` and `groups_cache`),
  /// then notifies live chat-list, group-list, and bottom-nav listeners.
  static Future<void> syncPendingBackgroundSummariesToHive({
    bool notifyListeners = true,
  }) async {
    if (_syncInProgress) return;
    _syncInProgress = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await _reloadPrefs(prefs);

      // 1. Hydrate read watermarks written by background notification actions.
      final persistedChatWatermarks =
          _readWatermarkMap(prefs, _chatReadWatermarksPrefKey);
      for (final entry in persistedChatWatermarks.entries) {
        if (entry.value.readAtMs >
            (_chatReadWatermarks[entry.key]?.readAtMs ?? 0)) {
          _chatReadWatermarks[entry.key] = entry.value;
        }
      }

      final persistedGroupWatermarks =
          _readWatermarkMap(prefs, _groupReadWatermarksPrefKey);
      for (final entry in persistedGroupWatermarks.entries) {
        if (entry.value.readAtMs >
            (_groupReadWatermarks[entry.key]?.readAtMs ?? 0)) {
          _groupReadWatermarks[entry.key] = entry.value;
        }
      }

      bool contactsChanged = false;
      bool groupsChanged = false;

      // 2. Apply pending 1-to-1 summaries into Hive contacts_cache.
      final pendingChats = _readJsonMap(prefs, _pendingOneToOnePrefKey);
      if (pendingChats.isNotEmpty && Hive.isBoxOpen('contacts_cache')) {
        final box = Hive.box('contacts_cache');
        final processedKeys = <String>[];
        final groupedByUser = <String, List<Map<String, dynamic>>>{};

        for (final entry in pendingChats.entries) {
          if (entry.value is! Map) {
            processedKeys.add(entry.key);
            continue;
          }
          final item = Map<String, dynamic>.from(entry.value as Map);
          final currentUserId = item['currentUserId']?.toString() ?? '';
          if (currentUserId.isEmpty) {
            processedKeys.add(entry.key);
            continue;
          }
          groupedByUser.putIfAbsent(currentUserId, () => []).add(item);
          processedKeys.add(entry.key);
        }

        for (final userEntry in groupedByUser.entries) {
          final currentUserId = userEntry.key;
          final cacheKey = 'user_chats_$currentUserId';
          final cachedRaw = box.get(cacheKey, defaultValue: []);
          final contactMaps = <Map<String, dynamic>>[];
          if (cachedRaw is List) {
            for (final raw in cachedRaw) {
              if (raw is Map) {
                contactMaps.add(Map<String, dynamic>.from(raw));
              }
            }
          }

          bool userModified = false;
          for (final summary in userEntry.value) {
            final uid = summary['uid']?.toString() ?? '';
            if (uid.isEmpty) continue;
            final incomingMs = (summary['timeSentMs'] as num?)?.toInt() ?? 0;
            final readAtMs =
                getChatReadWatermark(currentUserId, uid) >
                        ((summary['readAtMs'] as num?)?.toInt() ?? 0)
                    ? getChatReadWatermark(currentUserId, uid)
                    : ((summary['readAtMs'] as num?)?.toInt() ?? 0);
            final rawUnseen = summary['unseenCount'] == true;
            final effectiveUnseen = rawUnseen && incomingMs > readAtMs;
            final name = summary['name']?.toString() ?? '';
            final profilePic = summary['profilePic']?.toString();
            final lastMessage = summary['lastMessage']?.toString() ?? '';

            final existingIndex =
                contactMaps.indexWhere((c) => c['uid']?.toString() == uid);
            if (existingIndex >= 0) {
              final existing = contactMaps[existingIndex];
              final existingMs = (existing['timeSent'] as num?)?.toInt() ?? 0;
              if (incomingMs > existingMs) {
                existing['lastMessage'] = lastMessage;
                existing['timeSent'] = incomingMs;
                existing['unseenCount'] = effectiveUnseen;
                if (name.isNotEmpty) existing['name'] = name;
                if (profilePic != null && profilePic.isNotEmpty) {
                  existing['profilePic'] = profilePic;
                }
                userModified = true;
              } else if (incomingMs == existingMs &&
                  existing['unseenCount'] != effectiveUnseen) {
                if (lastMessage.isNotEmpty &&
                    (existing['lastMessage']?.toString().isEmpty ?? true)) {
                  existing['lastMessage'] = lastMessage;
                }
                existing['unseenCount'] = effectiveUnseen;
                userModified = true;
              } else if (readAtMs >= existingMs &&
                  existing['unseenCount'] != false) {
                existing['unseenCount'] = false;
                userModified = true;
              }
            } else if (name.isNotEmpty && incomingMs > 0) {
              contactMaps.add(<String, dynamic>{
                'name': name,
                'profilePic': profilePic,
                'uid': uid,
                'timeSent': incomingMs,
                'lastMessage': lastMessage,
                'fcmToken': '',
                'unseenCount': effectiveUnseen,
                'chatBackgroundUrl': '',
              });
              userModified = true;
            }
          }

          if (userModified) {
            contactMaps.sort((a, b) {
              final tA = (a['timeSent'] as num?)?.toInt() ?? 0;
              final tB = (b['timeSent'] as num?)?.toInt() ?? 0;
              return tB.compareTo(tA);
            });
            await box.put(cacheKey, contactMaps);
            contactsChanged = true;
          }
        }

        if (processedKeys.isNotEmpty) {
          for (final k in processedKeys) {
            pendingChats.remove(k);
          }
          if (pendingChats.isEmpty) {
            await prefs.remove(_pendingOneToOnePrefKey);
          } else {
            await prefs.setString(
              _pendingOneToOnePrefKey,
              jsonEncode(pendingChats),
            );
          }
        }
      }

      // 3. Apply persisted chat read watermarks against any cached entry.
      if (persistedChatWatermarks.isNotEmpty &&
          Hive.isBoxOpen('contacts_cache')) {
        final box = Hive.box('contacts_cache');
        for (final wm in persistedChatWatermarks.values) {
          final currentUserId = wm.userId;
          final partnerUid = wm.targetId;
          final cacheKey = 'user_chats_$currentUserId';
          final cachedRaw = box.get(cacheKey, defaultValue: []);
          if (cachedRaw is! List || cachedRaw.isEmpty) continue;
          bool modified = false;
          final updated = <Map<String, dynamic>>[];
          for (final raw in cachedRaw) {
            if (raw is Map) {
              final copy = Map<String, dynamic>.from(raw);
              final timeMs = (copy['timeSent'] as num?)?.toInt() ?? 0;
              if (copy['uid']?.toString() == partnerUid &&
                  wm.readAtMs >= timeMs &&
                  copy['unseenCount'] != false) {
                copy['unseenCount'] = false;
                modified = true;
              }
              updated.add(copy);
            }
          }
          if (modified) {
            await box.put(cacheKey, updated);
            contactsChanged = true;
          }
        }
      }

      // 4. Apply pending group summaries into Hive groups_cache.
      final pendingGroups = _readJsonMap(prefs, _pendingGroupPrefKey);
      if (pendingGroups.isNotEmpty && Hive.isBoxOpen('groups_cache')) {
        final processedKeys = <String>[];
        for (final entry in pendingGroups.entries) {
          if (entry.value is! Map) {
            processedKeys.add(entry.key);
            continue;
          }
          final item = Map<String, dynamic>.from(entry.value as Map);
          final currentUserId = item['currentUserId']?.toString() ?? '';
          final groupId = item['groupId']?.toString() ?? '';
          final senderId = item['senderId']?.toString() ?? '';
          final lastMessage = item['lastMessage']?.toString() ?? '';
          final timeSentMs = (item['timeSentMs'] as num?)?.toInt() ?? 0;
          final hasUnseen = item['hasUnseen'] == true;
          if (currentUserId.isNotEmpty && groupId.isNotEmpty && timeSentMs > 0) {
            final changed = await applyGroupSummaryToGroupsCache(
              currentUserId: currentUserId,
              groupId: groupId,
              senderId: senderId,
              lastMessage: lastMessage,
              timeSent: DateTime.fromMillisecondsSinceEpoch(timeSentMs),
              hasUnseen: hasUnseen,
            );
            if (changed) groupsChanged = true;
          }
          processedKeys.add(entry.key);
        }

        if (processedKeys.isNotEmpty) {
          for (final k in processedKeys) {
            pendingGroups.remove(k);
          }
          if (pendingGroups.isEmpty) {
            await prefs.remove(_pendingGroupPrefKey);
          } else {
            await prefs.setString(
              _pendingGroupPrefKey,
              jsonEncode(pendingGroups),
            );
          }
        }
      }

      // 5. Apply persisted group read watermarks against any cached entry.
      if (persistedGroupWatermarks.isNotEmpty &&
          Hive.isBoxOpen('groups_cache')) {
        final box = Hive.box('groups_cache');
        for (final wm in persistedGroupWatermarks.values) {
          final currentUserId = wm.userId;
          final groupId = wm.targetId;
          for (final key in box.keys.toList()) {
            final rawList = box.get(key);
            if (rawList is! List || rawList.isEmpty) continue;
            bool modified = false;
            final updated = rawList.map((item) {
              if (item is Map && item['groupId']?.toString() == groupId) {
                final copy = Map<String, dynamic>.from(item);
                final timeMs = (copy['timeSent'] as num?)?.toInt() ?? 0;
                final unseenMap = copy['unseenMessages'] is Map
                    ? Map<String, dynamic>.from(copy['unseenMessages'] as Map)
                    : <String, dynamic>{};
                if (wm.readAtMs >= timeMs &&
                    unseenMap[currentUserId] != false) {
                  unseenMap[currentUserId] = false;
                  copy['unseenMessages'] = unseenMap;
                  modified = true;
                }
                return copy;
              }
              return item;
            }).toList();
            if (modified) {
              await box.put(key, updated);
              groupsChanged = true;
            }
          }
        }
      }

      if (notifyListeners) {
        if (contactsChanged) {
          ChatRepository.notifyContactListChanged();
        }
        if (groupsChanged) {
          GroupRepository.notifyGroupListsChanged();
        }
      }
    } catch (e) {
      log('⚠️ [BackgroundChatStateSync] syncPendingBackgroundSummariesToHive: $e');
    } finally {
      _syncInProgress = false;
    }
  }

  static Future<void> _reloadPrefs(SharedPreferences prefs) async {
    try {
      await prefs.reload();
    } catch (_) {}
  }

  static Map<String, dynamic> _readJsonMap(
    SharedPreferences prefs,
    String key,
  ) {
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return <String, dynamic>{};
  }

  static Map<String, ({String userId, String targetId, int readAtMs})>
      _readWatermarkMap(
    SharedPreferences prefs,
    String key,
  ) {
    final rawMap = _readJsonMap(prefs, key);
    final result = <String, ({String userId, String targetId, int readAtMs})>{};
    for (final entry in rawMap.entries) {
      final val = entry.value;
      if (val is Map) {
        final userId = val['u']?.toString() ?? '';
        final targetId = val['t']?.toString() ?? '';
        final ts = (val['ts'] as num?)?.toInt() ?? 0;
        if (userId.isNotEmpty && targetId.isNotEmpty && ts > 0) {
          result[_pairKey(userId, targetId)] = (
            userId: userId,
            targetId: targetId,
            readAtMs: ts,
          );
        }
      }
    }
    return result;
  }

  static Future<void> _writeWatermarkMap(
    SharedPreferences prefs,
    String key,
    Map<String, ({String userId, String targetId, int readAtMs})> map,
  ) async {
    final entries = map.entries.toList();
    if (entries.length > _maxWatermarkEntries) {
      entries.sort((a, b) => a.value.readAtMs.compareTo(b.value.readAtMs));
      entries.removeRange(0, entries.length - _maxWatermarkEntries);
    }
    final encoded = <String, Map<String, dynamic>>{
      for (final entry in entries)
        entry.key: {
          'u': entry.value.userId,
          't': entry.value.targetId,
          'ts': entry.value.readAtMs,
        },
    };
    await prefs.setString(key, jsonEncode(encoded));
  }
}
