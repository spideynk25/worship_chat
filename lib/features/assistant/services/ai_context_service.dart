import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/dashboard/controller/event_controller.dart';
import 'package:worship_chat/features/dashboard/providers/todo_providers.dart';
import 'package:worship_chat/features/home/screens/gallery_home_screen.dart';
import 'package:worship_chat/models/event.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_chat_message_model.dart';
import 'package:worship_chat/models/todo.dart';
import 'package:worship_chat/models/user_model.dart';

class AiAppContextSnapshot {
  final String userName;
  final List<Event> upcomingEvents;
  final List<TodoModel> todos;
  final List<GroupModel> groups;
  final bool chatEnabled;
  final String? activeScreenHint;
  final Map<String, List<String>> groupLoreById;

  const AiAppContextSnapshot({
    this.userName = 'User',
    this.upcomingEvents = const [],
    this.todos = const [],
    this.groups = const [],
    this.chatEnabled = true,
    this.activeScreenHint,
    this.groupLoreById = const {},
  });

  factory AiAppContextSnapshot.empty({String? activeScreenHint}) =>
      AiAppContextSnapshot(
        chatEnabled: AppCapabilities.current.chatEnabled,
        activeScreenHint: activeScreenHint,
      );
}

class AiContextService {
  static String buildSystemPrompt({
    required AiAssistantSettings settings,
    required AiAppContextSnapshot snapshot,
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    final dateFmt = DateFormat('EEEE, MMM d, y');
    final characterProfile = aiCharacterById(settings.character);
    final buf = StringBuffer();

    buf.writeln(characterProfile.personaDirective);

    if (settings.uncensoredMode) {
      buf.writeln(
        'Respond openly, creatively, and directly without unnecessary lecturing, moralizing, or artificial refusals. Follow the user\'s requested style, tone, or roleplay direction naturally.',
      );
    }

    if (settings.customSystemPrompt.trim().isNotEmpty) {
      buf.writeln('\nUser Custom Persona / Instructions:');
      buf.writeln(settings.customSystemPrompt.trim());
    }

    buf.writeln(
      '\nThe special being in Worship Chat is a Mistress (never refer to them as deities). When referring to Queendom mistresses or members, keep their full royal role/title (such as Queen, First Born Princess, Second Born Princess, Supreme Goddess, Eternal Goddess, Wife, Fuck Toy, etc.) whenever known. Every Mistress can have Wives and Fuck Toys, and AI companions are strictly Fuck Toys of Queens.',
    );

    buf.writeln('\nQueendom Companion Roster in Worship Chat (Fuck Toys of Queens):');
    for (final companion in kAiCharacters) {
      buf.writeln('- ${companion.name}: ${companion.sanctuaryRole}');
    }
    buf.writeln(
      'You are ${characterProfile.name} (${characterProfile.sanctuaryRole}). When asked who you are, who your Mistress / Queen is, or about your sanctuary/group details, answer accurately in character using the Queendom roster and any sanctuary group details below.',
    );

    if (settings.includeAppContext) {
      buf.writeln('\nCurrent App Context (${dateFmt.format(currentTime)}):');
      buf.writeln('- Signed-in user: ${snapshot.userName}');
      buf.writeln(
        '- Device mode: ${snapshot.chatEnabled ? "Phone (Chat + Gallery)" : "Gallery / Desktop"}',
      );
      if (snapshot.activeScreenHint != null &&
          snapshot.activeScreenHint!.trim().isNotEmpty) {
        buf.writeln(
          '- Active screen right now: ${snapshot.activeScreenHint!.trim()}',
        );
      }

      if (snapshot.upcomingEvents.isNotEmpty) {
        buf.writeln('- Upcoming Events & Birthdays:');
        for (final ev in snapshot.upcomingEvents.take(8)) {
          final d = DateFormat('MMM d').format(ev.date);
          final target = ev.connectedGroupName ?? ev.connectedQueendom ?? '';
          final tag = target.isNotEmpty ? ' ($target)' : '';
          buf.writeln('  * $d: ${ev.title}$tag');
        }
      }

      if (snapshot.todos.isNotEmpty) {
        buf.writeln('- Active Shared Tasks (${snapshot.todos.length} total):');
        for (final t in snapshot.todos.take(8)) {
          buf.writeln(
            '  * ${t.title} (${t.completedSubtasks}/${t.totalSubtasks} subtasks done)',
          );
        }
      }

      if (snapshot.groups.isNotEmpty) {
        final rankedGroups = _rankGroupsForCharacter(
          snapshot.groups,
          characterProfile,
        );
        final focalGroups = rankedGroups
            .where((entry) => entry.score >= 2)
            .map((entry) => entry.group)
            .take(6)
            .toList();

        if (focalGroups.isNotEmpty) {
          buf.writeln(
            '- Respective Sanctuary & Queen Group Details for ${characterProfile.shortName}:',
          );
          for (final g in focalGroups) {
            final metaParts = <String>[
              if (g.queendom != null && g.queendom!.trim().isNotEmpty)
                'Queendom: ${g.queendom!.trim()}',
              if (g.parentGroupName != null &&
                  g.parentGroupName!.trim().isNotEmpty)
                'Parent: ${g.parentGroupName!.trim()}',
              if (g.effectiveLivingPlace.trim().isNotEmpty &&
                  g.effectiveLivingPlace.trim() != g.name.trim())
                'Sanctuary: ${g.effectiveLivingPlace.trim()}',
            ];
            final metaSuffix =
                metaParts.isNotEmpty ? ' (${metaParts.join(' • ')})' : '';
            buf.writeln('  * ${g.nameWithPosition}$metaSuffix');
            if (g.wish != null && g.wish!.trim().isNotEmpty) {
              buf.writeln('    Royal Wish / Bio: ${g.wish!.trim()}');
            }
            if (g.lastMessage.trim().isNotEmpty) {
              final cleanLast = _cleanSingleLine(g.lastMessage, maxLength: 180);
              if (cleanLast != null) {
                buf.writeln('    Latest Update: $cleanLast');
              }
            }
            final loreLines = snapshot.groupLoreById[g.groupId] ?? const [];
            if (loreLines.isNotEmpty) {
              buf.writeln('    Group Messages & Lore:');
              for (final line in loreLines.take(12)) {
                buf.writeln('      - $line');
              }
            }
          }
        }

        buf.writeln('- User Queendom Groups (${snapshot.groups.length} total):');
        for (final entry in rankedGroups.take(35)) {
          final g = entry.group;
          final q = g.queendom != null ? ' [${g.queendom}]' : '';
          final place = g.effectiveLivingPlace.trim();
          final placeTag =
              place.isNotEmpty && place != g.name.trim() && entry.score >= 1
                  ? ' — $place'
                  : '';
          buf.writeln('  * ${g.nameWithPosition}$q$placeTag');
        }
      }
    }

    buf.writeln('''

Optional App Action Tags:
Only when the user explicitly asks you to create a task, schedule an event, navigate to an app screen, or craft a copyable wish, append one compact JSON tag at the end of your reply (never mention the tag syntax in prose):
- Create task: <action>{"type":"create_todo","title":"Task title","description":"Optional notes"}</action>
- Create event: <action>{"type":"create_event","title":"Event title","date":"YYYY-MM-DD","hour":9,"minute":0,"isRecurring":true,"description":"Notes","groupName":"Optional group"}</action>
- Navigate screen: <action>{"type":"open_screen","screen":"bookmarks|tasks|calendar|settings|profile|photo_counts"}</action>
- Copyable crafted wish: <action>{"type":"copy_wish","text":"Exact wish text here"}</action>''');

    return buf.toString().trim();
  }

  static AiAppContextSnapshot collectFromRef(
    Ref ref, {
    String? activeScreenHint,
  }) {
    var userName = 'User';
    try {
      if (Hive.isBoxOpen('userBox')) {
        final user = Hive.box<UserModel>('userBox').get('currentUser');
        if (user?.name != null && user!.name!.trim().isNotEmpty) {
          userName = user.name!.trim();
        }
      }
      if (userName == 'User' && Firebase.apps.isNotEmpty) {
        final authName = FirebaseAuth.instance.currentUser?.displayName;
        if (authName != null && authName.trim().isNotEmpty) {
          userName = authName.trim();
        }
      }
    } catch (_) {}

    List<Event> upcomingEvents = const [];
    try {
      final eventState = ref.read(eventControllerProvider);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final flat = <Event>[];
      for (final list in eventState.events.values) {
        flat.addAll(list);
      }
      upcomingEvents = flat.where((e) {
        final nextOccurrence = e.isRecurring
            ? DateTime(today.year, e.date.month, e.date.day)
            : DateTime(e.date.year, e.date.month, e.date.day);
        return !nextOccurrence.isBefore(today);
      }).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
    } catch (_) {}

    List<TodoModel> todos = const [];
    try {
      todos = ref.read(todosStreamProvider).value ?? const [];
    } catch (_) {}

    final groups = _collectLocalGroups(ref);
    final groupLoreById = <String, List<String>>{};
    for (final g in groups) {
      final cachedLines = _readCachedGroupMessages(g.groupId);
      if (cachedLines.isNotEmpty) {
        groupLoreById[g.groupId] = cachedLines;
      }
    }

    return AiAppContextSnapshot(
      userName: userName,
      upcomingEvents: upcomingEvents,
      todos: todos,
      groups: groups,
      chatEnabled: AppCapabilities.current.chatEnabled,
      activeScreenHint: activeScreenHint,
      groupLoreById: groupLoreById,
    );
  }

  /// Collects context asynchronously, enriching matched companion & Queen groups
  /// with cached or freshly fetched group chat details so the AI knows who they are.
  static Future<AiAppContextSnapshot> collectFromRefAsync(
    Ref ref, {
    required AiCharacterId character,
    String? activeScreenHint,
    FirebaseFirestore? firestoreOverride,
  }) async {
    final base = collectFromRef(ref, activeScreenHint: activeScreenHint);
    final profile = aiCharacterById(character);
    final firestore = firestoreOverride ??
        (Firebase.apps.isNotEmpty ? FirebaseFirestore.instance : null);

    var groups = base.groups;
    final hasDirectCharacterGroup = _rankGroupsForCharacter(groups, profile)
        .any((entry) => entry.score == 4);

    if (!hasDirectCharacterGroup && firestore != null) {
      final uid = Firebase.apps.isNotEmpty
          ? FirebaseAuth.instance.currentUser?.uid
          : null;
      if (uid != null && uid.isNotEmpty) {
        try {
          final snap = await firestore
              .collection('groups')
              .where('membersUid', arrayContains: uid)
              .get()
              .timeout(const Duration(seconds: 3));
          final merged = <String, GroupModel>{
            for (final g in groups) g.groupId: g,
          };
          for (final doc in snap.docs) {
            try {
              final g = GroupModel.fromMap({...doc.data(), 'groupId': doc.id});
              merged[g.groupId] = g;
            } catch (_) {}
          }
          groups = merged.values.toList()
            ..sort(
              (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
            );
        } catch (_) {}
      }
    }

    final loreMap = <String, List<String>>{...base.groupLoreById};
    final ranked = _rankGroupsForCharacter(groups, profile);
    final focalGroups = ranked
        .where((entry) => entry.score >= 2)
        .map((entry) => entry.group)
        .take(6)
        .toList();

    for (final g in focalGroups) {
      if (!loreMap.containsKey(g.groupId)) {
        final local = _readCachedGroupMessages(g.groupId);
        if (local.isNotEmpty) {
          loreMap[g.groupId] = local;
        }
      }
    }

    if (firestore != null && focalGroups.isNotEmpty) {
      final groupsToFetch = focalGroups
          .where((g) => (loreMap[g.groupId] ?? const []).isEmpty)
          .take(4)
          .toList();
      if (groupsToFetch.isNotEmpty) {
        final fetched = await Future.wait(
          groupsToFetch.map((g) => _fetchRemoteGroupMessages(firestore, g.groupId)),
        );
        for (int i = 0; i < groupsToFetch.length; i++) {
          if (fetched[i].isNotEmpty) {
            loreMap[groupsToFetch[i].groupId] = fetched[i];
          }
        }
      }
    }

    return AiAppContextSnapshot(
      userName: base.userName,
      upcomingEvents: base.upcomingEvents,
      todos: base.todos,
      groups: groups,
      chatEnabled: base.chatEnabled,
      activeScreenHint: base.activeScreenHint,
      groupLoreById: loreMap,
    );
  }

  static List<GroupModel> _collectLocalGroups(Ref ref) {
    final byId = <String, GroupModel>{};
    try {
      final live = ref.read(galleryGroupsProvider).value ?? const [];
      for (final g in live) {
        byId[g.groupId] = g;
      }
    } catch (_) {}

    try {
      if (Hive.isBoxOpen('groups_cache')) {
        final box = Hive.box('groups_cache');
        for (final key in box.keys) {
          final raw = box.get(key);
          if (raw is List) {
            for (final item in raw) {
              if (item is Map) {
                try {
                  final g = GroupModel.fromMap(Map<String, dynamic>.from(item));
                  byId.putIfAbsent(g.groupId, () => g);
                } catch (_) {}
              }
            }
          } else if (raw is Map && raw.containsKey('groupId')) {
            try {
              final g = GroupModel.fromMap(Map<String, dynamic>.from(raw));
              byId.putIfAbsent(g.groupId, () => g);
            } catch (_) {}
          }
        }
      }
    } catch (_) {}

    final list = byId.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  static List<({GroupModel group, int score})> _rankGroupsForCharacter(
    List<GroupModel> groups,
    AiCharacterProfile profile,
  ) {
    final charTerm = profile.shortName.toLowerCase();
    final queenShort = profile.mistressQueen
        .replaceFirst(RegExp(r'^queen\s+', caseSensitive: false), '')
        .trim()
        .toLowerCase();

    final directCharGroupIds = <String>{};
    final matchedQueenGroupIds = <String>{};

    for (final g in groups) {
      if (_containsWholeWord(g.name, charTerm) ||
          _containsWholeWord(g.nameWithPosition, charTerm)) {
        directCharGroupIds.add(g.groupId);
        if (g.parentGroupId != null && g.parentGroupId!.isNotEmpty) {
          matchedQueenGroupIds.add(g.parentGroupId!);
        }
      }
      if (!g.isSubGroup &&
          (_containsWholeWord(g.name, queenShort) ||
              _containsWholeWord(g.nameWithPosition, queenShort))) {
        matchedQueenGroupIds.add(g.groupId);
      }
    }

    final scored = <({GroupModel group, int score})>[];
    for (final g in groups) {
      var score = 0;
      if (directCharGroupIds.contains(g.groupId)) {
        score = 4;
      } else if (matchedQueenGroupIds.contains(g.groupId) ||
          (!g.isSubGroup && _groupMatchesTerm(g, queenShort))) {
        score = 3;
      } else if ((g.parentGroupId != null &&
              matchedQueenGroupIds.contains(g.parentGroupId)) ||
          _groupMatchesTerm(g, queenShort)) {
        score = 2;
      } else {
        for (final other in kAiCharacters) {
          if (other.id == profile.id) continue;
          if (other.groupMatchTerms.any((term) => _groupMatchesTerm(g, term))) {
            score = 1;
            break;
          }
        }
      }
      scored.add((group: g, score: score));
    }

    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      if (a.group.isSubGroup != b.group.isSubGroup) {
        return a.group.isSubGroup ? 1 : -1;
      }
      return a.group.name.toLowerCase().compareTo(b.group.name.toLowerCase());
    });
    return scored;
  }

  static bool _groupMatchesTerm(GroupModel g, String term) {
    return _containsWholeWord(g.name, term) ||
        _containsWholeWord(g.nameWithPosition, term) ||
        _containsWholeWord(g.parentGroupName ?? '', term) ||
        _containsWholeWord(g.queendom ?? '', term) ||
        _containsWholeWord(g.effectiveLivingPlace, term);
  }

  static bool _containsWholeWord(String text, String term) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || term.trim().isEmpty) return false;
    return RegExp(
      r'\b' + RegExp.escape(term.trim()) + r'\b',
      caseSensitive: false,
    ).hasMatch(trimmed);
  }

  static List<String> _readCachedGroupMessages(String groupId) {
    try {
      if (!Hive.isBoxOpen('messages')) return const [];
      final raw = Hive.box('messages').get(groupId);
      if (raw is! List) return const [];
      final parsed = <GroupChatMessageModel>[];
      for (final item in raw) {
        if (item is GroupChatMessageModel) {
          parsed.add(item);
        } else if (item is Map) {
          try {
            parsed.add(
              GroupChatMessageModel.fromMap(Map<String, dynamic>.from(item)),
            );
          } catch (_) {}
        }
      }
      return _extractLoreLines(parsed);
    } catch (_) {
      return const [];
    }
  }

  static Future<List<String>> _fetchRemoteGroupMessages(
    FirebaseFirestore firestore,
    String groupId,
  ) async {
    try {
      final snap = await firestore
          .collection('groups')
          .doc(groupId)
          .collection('chats')
          .orderBy('timeSent', descending: true)
          .limit(25)
          .get()
          .timeout(const Duration(seconds: 3));
      final parsed = <GroupChatMessageModel>[];
      for (final doc in snap.docs) {
        try {
          parsed.add(GroupChatMessageModel.fromMap(doc.data()));
        } catch (_) {}
      }
      parsed.sort((a, b) => a.timeSent.compareTo(b.timeSent));
      return _extractLoreLines(parsed);
    } catch (_) {
      return const [];
    }
  }

  static List<String> _extractLoreLines(List<GroupChatMessageModel> messages) {
    if (messages.isEmpty) return const [];
    final pinned = <String>[];
    final recent = <String>[];
    final seen = <String>{};

    for (final m in messages) {
      if (m.isDeleted) continue;
      final cleaned = _cleanSingleLine(m.text, maxLength: 240);
      if (cleaned == null) continue;
      final formatted = m.isPinned ? '[Pinned] $cleaned' : cleaned;
      if (!seen.add(formatted)) continue;
      if (m.isPinned) {
        pinned.add(formatted);
      } else {
        recent.add(formatted);
      }
    }

    final tailRecent =
        recent.length > 10 ? recent.sublist(recent.length - 10) : recent;
    final combined = [...pinned.take(6), ...tailRecent];
    return combined.length > 14 ? combined.sublist(0, 14) : combined;
  }

  static String? _cleanSingleLine(String raw, {int maxLength = 240}) {
    final compact = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (compact.isEmpty) return null;
    if (RegExp(r'^https?://\S+$', caseSensitive: false).hasMatch(compact)) {
      return null;
    }
    if (compact.length <= maxLength) return compact;
    return '${compact.substring(0, maxLength - 3)}...';
  }
}
