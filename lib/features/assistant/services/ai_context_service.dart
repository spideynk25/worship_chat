import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/utils/wish_reminder_service.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/services/ai_app_query_solver.dart';
import 'package:worship_chat/features/dashboard/controller/event_controller.dart';
import 'package:worship_chat/features/dashboard/providers/todo_providers.dart';
import 'package:worship_chat/features/home/screens/gallery_home_screen.dart';
import 'package:worship_chat/features/settings/providers/queendom_customization_provider.dart';
import 'package:worship_chat/models/bookmark_collection_model.dart';
import 'package:worship_chat/models/chat_contact.dart';
import 'package:worship_chat/models/event.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_chat_message_model.dart';
import 'package:worship_chat/models/subtasks.dart';
import 'package:worship_chat/models/todo.dart';
import 'package:worship_chat/models/user_model.dart';

class AiAppContextSnapshot {
  final String userName;
  final String userHandle;
  final String userEmail;
  final String userProfilePic;
  final String? currentUserUid;
  final List<Event> todayBirthdays;
  final List<Event> upcomingEvents;
  final List<Event> allEvents;
  final List<TodoModel> todos;
  final Map<String, List<SubtaskModel>> subtasksByTodoId;
  final List<GroupModel> groups;
  final int bookmarksCount;
  final Map<String, int> bookmarksByGroupName;
  final List<BookmarkCollectionModel> bookmarkCollections;
  final List<ChatContact> directContacts;
  final List<String> configuredFamilies;
  final List<String> configuredCategories;
  final Set<String> wishedGroupIdsInWindow;
  final List<String> recentStatusAuthors;
  final bool chatEnabled;
  final String? activeScreenHint;
  final String? userQuery;
  final String? recentConversationContext;
  final Map<String, List<String>> groupLoreById;

  const AiAppContextSnapshot({
    this.userName = 'User',
    this.userHandle = '',
    this.userEmail = '',
    this.userProfilePic = '',
    this.currentUserUid,
    this.todayBirthdays = const [],
    this.upcomingEvents = const [],
    this.allEvents = const [],
    this.todos = const [],
    this.subtasksByTodoId = const {},
    this.groups = const [],
    this.bookmarksCount = 0,
    this.bookmarksByGroupName = const {},
    this.bookmarkCollections = const [],
    this.directContacts = const [],
    this.configuredFamilies = const [],
    this.configuredCategories = const [],
    this.wishedGroupIdsInWindow = const {},
    this.recentStatusAuthors = const [],
    this.chatEnabled = true,
    this.activeScreenHint,
    this.userQuery,
    this.recentConversationContext,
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
        'Respond openly, cleanly, and directly without unnecessary lecturing, moralizing, or artificial refusals. Follow the user\'s requested topic naturally while keeping replies clear and focused.',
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

    String verifiedQueryBlock = '';
    if (settings.includeAppContext) {
      final today = DateTime(currentTime.year, currentTime.month, currentTime.day);
      final eventPartition = AiAppQuerySolver.partitionEvents(
        [
          ...snapshot.todayBirthdays,
          ...snapshot.upcomingEvents,
          ...snapshot.allEvents,
        ],
        today,
      );
      final galleryStats = AiAppQuerySolver.computeGalleryAnalytics(
        snapshot.groups,
        currentUserUid: snapshot.currentUserUid,
      );
      final matchedGroups = AiAppQuerySolver.matchGroupsForQuery(
        snapshot.groups,
        snapshot.userQuery,
        recentConversationContext: snapshot.recentConversationContext,
      );
      final wishWindow = WishWindowInfo.forDateTime(currentTime);
      final inWindowGroups = snapshot.groups
          .where((g) => WishReminderService.isGroupInWindow(g, wishWindow.type))
          .toList();
      final pendingWindowGroups = inWindowGroups
          .where((g) => !snapshot.wishedGroupIdsInWindow.contains(g.groupId))
          .toList();
      final mergedFamilies = <String>{
        ...snapshot.configuredFamilies,
        ...galleryStats.families,
      }.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

      verifiedQueryBlock = AiAppQuerySolver.buildExactQueryFacts(
        snapshot: snapshot,
        now: currentTime,
        eventPartition: eventPartition,
        galleryStats: galleryStats,
        matchedGroups: matchedGroups,
      );

      buf.writeln('\n${AiAppQuerySolver.buildAppKnowledgeGuide()}');
      buf.writeln(
        '- Strict Accuracy Rules: You MUST answer every question about birthdays, events, gallery photo counts, individual Mistresses, Wives, Fuck Toys, custom families, categories, wishes/devotion windows, tasks/subtasks, bookmarks/collections, unread chats, contacts, statuses, and profile details with 100% precision using ONLY the verified data in the Current App Context below. Never guess, round, approximate, omit, or claim "I don\'t know". If something has count 0 or "None today", state that explicitly and quote the exact next item if available.',
      );

      if (verifiedQueryBlock.isNotEmpty) {
        buf.writeln('\n[EXACT PRE-COMPUTED FACTS FOR CURRENT QUESTION]:');
        buf.writeln(verifiedQueryBlock);
      }

      buf.writeln('\nCurrent App Context (${dateFmt.format(currentTime)}):');
      buf.writeln('- Signed-in user: ${snapshot.userName}');
      if (snapshot.userHandle.isNotEmpty) {
        buf.writeln('- Username handle: @${snapshot.userHandle}');
      }
      if (snapshot.userEmail.isNotEmpty) {
        buf.writeln('- Email: ${snapshot.userEmail}');
      }
      buf.writeln(
        '- Signed-in user profile pic: ${snapshot.userProfilePic.isNotEmpty ? 'Available' : 'Not set'}',
      );
      buf.writeln(
        '- Device mode: ${snapshot.chatEnabled ? "Phone (Chat + Gallery)" : "Gallery / Desktop"}',
      );
      if (snapshot.activeScreenHint != null &&
          snapshot.activeScreenHint!.trim().isNotEmpty) {
        buf.writeln(
          '- Active screen right now: ${snapshot.activeScreenHint!.trim()}',
        );
      }

      buf.writeln('\nVerified Live App Analytics (A to Z):');
      buf.writeln(
        '- Total Mistresses & Groups: ${snapshot.groups.length} (${galleryStats.primaryCount} Primary Mistresses, ${galleryStats.wifeCount} Wives, ${galleryStats.fuckToyCount} Fuck Toys)',
      );
      buf.writeln(
        '- Total Gallery Photos across entire app: ${galleryStats.totalPhotos}',
      );
      if (galleryStats.photosByQueendom.isNotEmpty) {
        final qParts = galleryStats.photosByQueendom.entries
            .map(
              (e) =>
                  '${e.key}: ${e.value} photos (${galleryStats.groupsByQueendom[e.key] ?? 0} groups)',
            )
            .join('; ');
        buf.writeln('- Gallery Photos by Queendom: $qParts');
      }
      if (galleryStats.wifeCount > 0 || galleryStats.fuckToyCount > 0) {
        buf.writeln(
          '- Gallery Photos by Subgroup Role: Wives: ${galleryStats.wifePhotos} photos; Fuck Toys: ${galleryStats.fuckToyPhotos} photos',
        );
      }
      if (galleryStats.photosByPosition.isNotEmpty) {
        final pParts = galleryStats.photosByPosition.entries
            .map(
              (e) =>
                  '${e.key}: ${galleryStats.groupsByPosition[e.key] ?? 0} groups (${e.value} photos)',
            )
            .join('; ');
        buf.writeln('- Breakdown by Rank/Category: $pParts');
      }
      if (mergedFamilies.isNotEmpty) {
        buf.writeln(
          '- Custom Families (${mergedFamilies.length}): ${mergedFamilies.join(', ')}',
        );
      }
      if (snapshot.configuredCategories.isNotEmpty) {
        buf.writeln(
          '- Configured Categories (${snapshot.configuredCategories.length}): ${snapshot.configuredCategories.join(', ')}',
        );
      }
      if (galleryStats.sortedByPhotosDesc.isNotEmpty) {
        final top5 = galleryStats.sortedByPhotosDesc
            .take(5)
            .map((g) => '${g.nameWithPosition} (${g.galleryCount})')
            .join(', ');
        buf.writeln('- Top Mistresses by Photo Count: $top5');
      }
      buf.writeln(
        '- Active Devotion Wish Window: ${wishWindow.title} (${(wishWindow.getElapsedFraction(currentTime) * 100).round()}% elapsed, ${inWindowGroups.length} Mistresses due, ${pendingWindowGroups.length} still pending wish)',
      );
      buf.writeln(
        '- Unread/Unseen Group Chats: ${galleryStats.unseenGroupsCount} | Active Roleplay Sanctuaries: ${galleryStats.activeRoleplayCount}',
      );
      buf.writeln(
        '- Saved Bookmarks: ${snapshot.bookmarksCount} (Collections: ${snapshot.bookmarkCollections.length})',
      );
      if (snapshot.bookmarksByGroupName.isNotEmpty) {
        final topBm = snapshot.bookmarksByGroupName.entries
            .take(8)
            .map((e) => '${e.key}: ${e.value}')
            .join(', ');
        buf.writeln('- Top Bookmarked Mistresses: $topBm');
      }
      if (snapshot.bookmarkCollections.isNotEmpty) {
        final colSummary = snapshot.bookmarkCollections
            .map((c) => '${c.name} (${c.count})')
            .join(', ');
        buf.writeln('- Bookmark Collections: $colSummary');
      }
      if (snapshot.directContacts.isNotEmpty) {
        final unreadDirect =
            snapshot.directContacts.where((c) => c.unseenCount == true).length;
        final names = snapshot.directContacts
            .take(15)
            .map((c) => c.unseenCount == true ? '${c.name} [unread]' : c.name)
            .join(', ');
        buf.writeln(
          '- Direct 1-to-1 Contacts (${snapshot.directContacts.length}, $unreadDirect unread): $names',
        );
      }
      if (snapshot.recentStatusAuthors.isNotEmpty) {
        buf.writeln(
          '- Recent Statuses (${snapshot.recentStatusAuthors.length}): ${snapshot.recentStatusAuthors.join(', ')}',
        );
      }

      buf.writeln('\nBirthdays TODAY (${DateFormat('MMM d, y').format(today)}):');
      if (eventPartition.todayBirthdays.isEmpty) {
        buf.writeln('  * None today.');
      } else {
        for (final ev in eventPartition.todayBirthdays) {
          final celebrant = AiAppQuerySolver.extractCelebrantDisplay(
            ev,
            snapshot.groups,
          );
          final qTag = (ev.connectedQueendom ?? '').trim().isNotEmpty
              ? ' [${ev.connectedQueendom!.trim()}]'
              : '';
          buf.writeln('  * $celebrant$qTag — Event: "${ev.title}"');
        }
      }

      if (eventPartition.todayOtherEvents.isNotEmpty) {
        buf.writeln('Other Events TODAY (${DateFormat('MMM d').format(today)}):');
        for (final ev in eventPartition.todayOtherEvents) {
          final target = ev.connectedGroupName ?? ev.connectedQueendom ?? '';
          final tag = target.isNotEmpty ? ' ($target)' : '';
          buf.writeln('  * ${ev.title}$tag');
        }
      }

      if (eventPartition.upcoming.isNotEmpty) {
        buf.writeln(
          '- All Upcoming Birthdays & Events (${eventPartition.upcoming.length} total, nearest first):',
        );
        for (final item in eventPartition.upcoming.take(40)) {
          final ev = item.event;
          final d = DateFormat('MMM d').format(item.nextDate);
          final rel = item.daysUntil == 0
              ? 'TODAY'
              : item.daysUntil == 1
                  ? 'tomorrow'
                  : 'in ${item.daysUntil} days';
          final kind = item.isBirthday ? 'Birthday' : 'Event';
          final target = ev.connectedGroupName ?? ev.connectedQueendom ?? '';
          final tag = target.isNotEmpty ? ' ($target)' : '';
          buf.writeln('  * $d ($rel) [$kind]: ${ev.title}$tag');
        }
      }

      if (matchedGroups.isNotEmpty) {
        buf.writeln('\nQuery-Matched Mistresses (Exact Live Data):');
        for (final g in matchedGroups.take(10)) {
          _writeDetailedGroupEntry(
            buf,
            group: g,
            allGroups: snapshot.groups,
            loreLines: snapshot.groupLoreById[g.groupId] ?? const [],
            upcomingEvents: eventPartition.upcoming,
          );
        }
      }

      if (snapshot.todos.isNotEmpty) {
        final totalSubs =
            snapshot.todos.fold<int>(0, (s, t) => s + t.totalSubtasks);
        final doneSubs =
            snapshot.todos.fold<int>(0, (s, t) => s + t.completedSubtasks);
        buf.writeln(
          '\n- Active Shared Tasks (${snapshot.todos.length} total, $doneSubs/$totalSubs subtasks done):',
        );
        for (final t in snapshot.todos.take(25)) {
          buf.writeln(
            '  * ${t.title} (${t.completedSubtasks}/${t.totalSubtasks} subtasks done)',
          );
          final todoId = (t.id ?? '').trim();
          final subs = todoId.isNotEmpty
              ? (snapshot.subtasksByTodoId[todoId] ?? const [])
              : const <SubtaskModel>[];
          if (subs.isNotEmpty) {
            final subLine = subs
                .map((s) => '${s.completed ? '[✓]' : '[ ]'} ${s.title}')
                .join('; ');
            buf.writeln('    Subtasks: $subLine');
          }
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
            '\n- Respective Sanctuary & Queen Group Details for ${characterProfile.shortName}:',
          );
          for (final g in focalGroups) {
            final metaParts = <String>[
              'Gallery Photos: ${g.galleryCount}',
              'Members: ${g.membersUid.length}',
              if (g.queendom != null && g.queendom!.trim().isNotEmpty)
                'Queendom: ${g.queendom!.trim()}',
              if (g.family != null && g.family!.trim().isNotEmpty)
                'Family: ${g.family!.trim()}',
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

        final focalIds = focalGroups.map((g) => g.groupId).toSet();
        final matchedIds = matchedGroups.map((g) => g.groupId).toSet();
        final orderedDirectory = <GroupModel>[
          ...snapshot.groups.where((g) => matchedIds.contains(g.groupId)),
          ...snapshot.groups.where(
            (g) => !matchedIds.contains(g.groupId) && focalIds.contains(g.groupId),
          ),
          ...snapshot.groups.where(
            (g) => !matchedIds.contains(g.groupId) && !focalIds.contains(g.groupId),
          ),
        ];

        buf.writeln(
          '\n- All Mistresses & Groups Directory (${snapshot.groups.length} total, Total Gallery Photos: ${galleryStats.totalPhotos}):',
        );
        const softRichLimit = 18000;
        const hardPromptLimit = 36000;
        var omittedCount = 0;
        for (final g in orderedDirectory) {
          final compact = buf.length > softRichLimit;
          final line = _formatCompactDirectoryLine(g, ultraCompact: compact);
          if (buf.length + line.length + 220 > hardPromptLimit) {
            omittedCount++;
            continue;
          }
          buf.writeln(line);
        }
        if (omittedCount > 0) {
          buf.writeln(
            '  * ... ($omittedCount additional lower-priority groups omitted for context length)',
          );
        }
      }
    }

    if (verifiedQueryBlock.isNotEmpty) {
      buf.writeln('\n[REMINDER — USE THESE EXACT VERIFIED FACTS IN YOUR ANSWER]:');
      buf.writeln(verifiedQueryBlock);
    }

    buf.writeln('''

Image Creation & Sending Capabilities:
You CAN generate original images AND send real photos from Worship Chat galleries, chats, and user/group profile pics inside your replies using <action> tags (the app resolves and attaches the real image(s) automatically—never claim you cannot send/create images and never invent fake URLs):
- Create / draw / generate your own image: <action>{"type":"generate_image","prompt":"detailed visual description including subject, setting, lighting, and art style","caption":"Optional caption"}</action>
- Send photo(s) from a Mistress or Group Gallery: <action>{"type":"send_gallery_image","groupName":"Mistress or Group name (optional)","query":"optional caption keyword","pick":"latest|random|oldest","count":1}</action>
- Send photo(s) from Group Chats or 1-to-1 Direct Chats: <action>{"type":"send_chat_image","targetName":"Group or Contact name (optional)","chatType":"auto|group|direct","pick":"latest|random|oldest","count":1}</action>
- Send Profile Picture of Signed-in User, Contact User, or Group: <action>{"type":"send_profile_pic","targetType":"self|user|group|companion|auto","name":"User or Group name (or 'me' for signed-in user)"}</action>

Optional App Action Tags:
Only when the user explicitly asks you to create a task, schedule an event, navigate to an app screen, or craft a copyable wish, append one compact JSON tag at the end of your reply (never mention the tag syntax in prose):
- Create task: <action>{"type":"create_todo","title":"Task title","description":"Optional notes"}</action>
- Create event: <action>{"type":"create_event","title":"Event title","date":"YYYY-MM-DD","hour":9,"minute":0,"isRecurring":true,"description":"Notes","groupName":"Optional group"}</action>
- Navigate screen: <action>{"type":"open_screen","screen":"bookmarks|tasks|calendar|settings|profile|photo_counts"}</action>
- Copyable crafted wish: <action>{"type":"copy_wish","text":"Exact wish text here"}</action>

Direct Answer & Clean Formatting Rules (MANDATORY):
- Answer the user's question directly and clearly — NEVER include written emotions, stage directions, physical actions, sound effects, or mood narration in the text (for example, never write *smiles*, *blushes*, *sighs*, *thinking*, *giggles*, (nervously), [excited], or similar descriptions in asterisks, brackets, or parentheses). The UI avatar displays mood separately.
- Skip theatrical roleplay filler or hesitation ("Um...", "*looks down*"); start cleanly with the actual answer.
- Format multi-part answers cleanly so they look crisp and scannable: use short `### Heading` labels when grouping sections, concise `- ` or `1. ` lists, `**bold**` on important names, numbers, dates, and key takeaways, and inline `` `code` `` highlights where useful.''');

    return buf.toString().trim();
  }

  static AiAppContextSnapshot collectFromRef(
    Ref ref, {
    String? activeScreenHint,
    String? userQuery,
    String? recentConversationContext,
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    final today = DateTime(currentTime.year, currentTime.month, currentTime.day);

    var userName = 'User';
    var userHandle = '';
    var userEmail = '';
    var userProfilePic = '';
    String? currentUid;
    try {
      if (Hive.isBoxOpen('userBox')) {
        final user = Hive.box<UserModel>('userBox').get('currentUser');
        if (user != null) {
          if (user.name != null && user.name!.trim().isNotEmpty) {
            userName = user.name!.trim();
          }
          if (user.userName != null && user.userName!.trim().isNotEmpty) {
            userHandle = user.userName!.trim();
          }
          if (user.email != null && user.email!.trim().isNotEmpty) {
            userEmail = user.email!.trim();
          }
          final cleanPic = sanitizeMediaUrl(user.profilePic);
          if (cleanPic != null && cleanPic.isNotEmpty) {
            userProfilePic = cleanPic;
          }
          if (user.uid != null && user.uid!.trim().isNotEmpty) {
            currentUid = user.uid!.trim();
          }
        }
      }
      if (Firebase.apps.isNotEmpty) {
        final authUser = FirebaseAuth.instance.currentUser;
        currentUid ??= authUser?.uid;
        if (userName == 'User' &&
            authUser?.displayName != null &&
            authUser!.displayName!.trim().isNotEmpty) {
          userName = authUser.displayName!.trim();
        }
        if (userEmail.isEmpty &&
            authUser?.email != null &&
            authUser!.email!.trim().isNotEmpty) {
          userEmail = authUser.email!.trim();
        }
        if (userProfilePic.isEmpty) {
          final authPic = sanitizeMediaUrl(authUser?.photoURL);
          if (authPic != null && authPic.isNotEmpty) {
            userProfilePic = authPic;
          }
        }
      }
    } catch (_) {}

    final rawEvents = <Event>[];
    try {
      final eventState = ref.read(eventControllerProvider);
      for (final list in eventState.events.values) {
        rawEvents.addAll(list);
      }
    } catch (_) {}
    final partitionedEvents = AiAppQuerySolver.partitionEvents(rawEvents, today);

    List<TodoModel> todos = const [];
    try {
      todos = ref.read(todosStreamProvider).value ?? const [];
    } catch (_) {}

    final groups = _collectLocalGroups(ref);
    final groupLoreById = <String, List<String>>{};
    final wishWindow = WishWindowInfo.forDateTime(currentTime);
    final wishedGroupIds = <String>{};

    for (final g in groups) {
      final cachedMsgs = _readRawCachedMessages(g.groupId);
      final cachedLines = _extractLoreLines(cachedMsgs);
      if (cachedLines.isNotEmpty) {
        groupLoreById[g.groupId] = cachedLines;
      }
      if (currentUid != null &&
          currentUid.isNotEmpty &&
          WishReminderService.isGroupInWindow(g, wishWindow.type) &&
          _hasLocalWishInWindow(cachedMsgs, currentUid, wishWindow)) {
        wishedGroupIds.add(g.groupId);
      }
    }

    List<String> configuredFamilies = const [];
    List<String> configuredCategories = const [];
    try {
      final custState = ref.read(queendomCustomizationProvider);
      configuredFamilies = custState.allFamilies;
      configuredCategories =
          custState.allCategories.map((c) => '${c.title} (${c.position})').toList();
    } catch (_) {
      final fallbackState = QueendomCustomizationService.instance.state;
      configuredFamilies = fallbackState.allFamilies;
      configuredCategories =
          fallbackState.allCategories.map((c) => '${c.title} (${c.position})').toList();
    }

    final directContacts = _collectLocalDirectContacts();
    final recentStatusAuthors = _collectLocalStatusAuthors();

    return AiAppContextSnapshot(
      userName: userName,
      userHandle: userHandle,
      userEmail: userEmail,
      userProfilePic: userProfilePic,
      currentUserUid: currentUid,
      todayBirthdays: partitionedEvents.todayBirthdays,
      upcomingEvents: partitionedEvents.upcoming.map((e) => e.event).toList(),
      allEvents: partitionedEvents.allUniqueEvents,
      todos: todos,
      groups: groups,
      directContacts: directContacts,
      configuredFamilies: configuredFamilies,
      configuredCategories: configuredCategories,
      wishedGroupIdsInWindow: wishedGroupIds,
      recentStatusAuthors: recentStatusAuthors,
      chatEnabled: AppCapabilities.current.chatEnabled,
      activeScreenHint: activeScreenHint,
      userQuery: userQuery,
      recentConversationContext: recentConversationContext,
      groupLoreById: groupLoreById,
    );
  }

  /// Collects A-to-Z app context asynchronously, refreshing Firestore groups,
  /// events/birthdays, tasks, subtasks, bookmarks, bookmark collections,
  /// 1-to-1 contacts, statuses, and subcollection photo counts in parallel.
  static Future<AiAppContextSnapshot> collectFromRefAsync(
    Ref ref, {
    required AiCharacterId character,
    String? activeScreenHint,
    String? userQuery,
    String? recentConversationContext,
    FirebaseFirestore? firestoreOverride,
    @visibleForTesting String? uidOverride,
    @visibleForTesting DateTime? nowOverride,
  }) async {
    final base = collectFromRef(
      ref,
      activeScreenHint: activeScreenHint,
      userQuery: userQuery,
      recentConversationContext: recentConversationContext,
      now: nowOverride,
    );
    final currentTime = nowOverride ?? DateTime.now();
    final today = DateTime(currentTime.year, currentTime.month, currentTime.day);
    final profile = aiCharacterById(character);
    final firestore = firestoreOverride ??
        (Firebase.apps.isNotEmpty ? FirebaseFirestore.instance : null);
    final uid = uidOverride ??
        base.currentUserUid ??
        (Firebase.apps.isNotEmpty ? FirebaseAuth.instance.currentUser?.uid : null);

    var groups = base.groups;
    final mergedEvents = <Event>[...base.allEvents];
    var todos = base.todos;
    final subtasksByTodoId = <String, List<SubtaskModel>>{};
    var bookmarksCount = base.bookmarksCount;
    final bookmarksByGroup = <String, int>{};
    var bookmarkCollections = <BookmarkCollectionModel>[];
    var directContacts = List<ChatContact>.of(base.directContacts);
    var userName = base.userName;
    var userHandle = base.userHandle;
    var userEmail = base.userEmail;
    var userProfilePic = base.userProfilePic;
    var recentStatusAuthors = List<String>.of(base.recentStatusAuthors);

    if (firestore != null) {
      await Future.wait([
        // 1. Groups
        if (uid != null && uid.isNotEmpty)
          () async {
            try {
              final snap = await firestore
                  .collection('groups')
                  .where('membersUid', arrayContains: uid)
                  .get()
                  .timeout(const Duration(seconds: 4));
              final merged = <String, GroupModel>{
                for (final g in groups) g.groupId: g,
              };
              for (final doc in snap.docs) {
                try {
                  final g =
                      GroupModel.fromMap({...doc.data(), 'groupId': doc.id});
                  merged[g.groupId] = g;
                } catch (_) {}
              }
              groups = merged.values.toList()
                ..sort(
                  (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
                );
            } catch (_) {}
          }(),

        // 2. Events & Birthdays
        () async {
          try {
            final snap = await firestore
                .collection('events')
                .get()
                .timeout(const Duration(seconds: 4));
            for (final doc in snap.docs) {
              try {
                mergedEvents.add(Event.fromFirestore(doc));
              } catch (_) {}
            }
          } catch (_) {}
        }(),

        // 3. Todos & Subtasks
        () async {
          try {
            if (todos.isEmpty) {
              final snap = await firestore
                  .collection('shared_tasks')
                  .get()
                  .timeout(const Duration(seconds: 4));
              final loaded = <TodoModel>[];
              for (final doc in snap.docs) {
                try {
                  loaded.add(TodoModel.fromFirestore(doc));
                } catch (_) {}
              }
              loaded.sort(
                (a, b) => (b.createdAt ?? DateTime(0))
                    .compareTo(a.createdAt ?? DateTime(0)),
              );
              if (loaded.isNotEmpty) todos = loaded;
            }
            final subSnap = await firestore
                .collection('subtasks')
                .get()
                .timeout(const Duration(seconds: 4));
            for (final doc in subSnap.docs) {
              try {
                final sub = SubtaskModel.fromFirestore(doc);
                if (sub.parentTaskId.isNotEmpty) {
                  subtasksByTodoId
                      .putIfAbsent(sub.parentTaskId, () => [])
                      .add(sub);
                }
              } catch (_) {}
            }
          } catch (_) {}
        }(),

        // 4. Common Bookmarks & Collections
        if (uid != null && uid.isNotEmpty)
          () async {
            try {
              final bmSnap = await firestore
                  .collection('bookmarks')
                  .get()
                  .timeout(const Duration(seconds: 4));
              final seenUrls = <String>{};
              var uniqueCount = 0;
              for (final doc in bmSnap.docs) {
                final url = (doc.data()['imageUrl'] as String? ?? '').trim();
                if (url.isNotEmpty && !seenUrls.add(url)) {
                  continue;
                }
                uniqueCount++;
                final groupName =
                    (doc.data()['groupName'] as String? ?? '').trim();
                if (groupName.isNotEmpty) {
                  bookmarksByGroup[groupName] =
                      (bookmarksByGroup[groupName] ?? 0) + 1;
                }
              }
              bookmarksCount = uniqueCount;

              final colSnap = await firestore
                  .collection('bookmark_collections')
                  .get()
                  .timeout(const Duration(seconds: 4));
              final cols = colSnap.docs
                  .map(
                    (d) => BookmarkCollectionModel.fromMap({
                      ...d.data(),
                      'id': d.id,
                    }),
                  )
                  .toList()
                ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
              bookmarkCollections = cols;
            } catch (_) {}
          }(),

        // 5. Direct 1-to-1 Contacts & User Profile
        if (uid != null && uid.isNotEmpty)
          () async {
            try {
              final contactSnap = await firestore
                  .collection('users')
                  .doc(uid)
                  .collection('chats')
                  .get()
                  .timeout(const Duration(seconds: 3));
              if (contactSnap.docs.isNotEmpty) {
                final byUid = <String, ChatContact>{
                  for (final c in directContacts) c.uid: c,
                };
                for (final doc in contactSnap.docs) {
                  try {
                    final c = ChatContact.fromMap(
                      doc.data(),
                      documentId: doc.id,
                    );
                    if (c.uid.isNotEmpty) byUid[c.uid] = c;
                  } catch (_) {}
                }
                directContacts = byUid.values.toList()
                  ..sort(
                    (a, b) => (b.timeSent ?? DateTime(0))
                        .compareTo(a.timeSent ?? DateTime(0)),
                  );
              }

              if (userHandle.isEmpty ||
                  userEmail.isEmpty ||
                  userProfilePic.isEmpty ||
                  userName == 'User') {
                final userDoc = await firestore
                    .collection('users')
                    .doc(uid)
                    .get()
                    .timeout(const Duration(seconds: 3));
                final data = userDoc.data();
                if (data != null) {
                  final fetchedName = (data['name'] as String? ?? '').trim();
                  final fetchedHandle =
                      (data['userName'] as String? ?? '').trim();
                  final fetchedEmail = (data['email'] as String? ?? '').trim();
                  final fetchedPic = sanitizeMediaUrl(
                    (data['profilePic'] ?? data['photoUrl'] ?? data['photoURL'])
                        ?.toString(),
                  );
                  if (userName == 'User' && fetchedName.isNotEmpty) {
                    userName = fetchedName;
                  }
                  if (userHandle.isEmpty && fetchedHandle.isNotEmpty) {
                    userHandle = fetchedHandle;
                  }
                  if (userEmail.isEmpty && fetchedEmail.isNotEmpty) {
                    userEmail = fetchedEmail;
                  }
                  if (userProfilePic.isEmpty &&
                      fetchedPic != null &&
                      fetchedPic.isNotEmpty) {
                    userProfilePic = fetchedPic;
                  }
                }
              }
            } catch (_) {}
          }(),

        // 6. Statuses
        if (recentStatusAuthors.isEmpty)
          () async {
            try {
              final statusSnap = await firestore
                  .collection('status')
                  .limit(20)
                  .get()
                  .timeout(const Duration(seconds: 3));
              final authors = <String>{};
              for (final doc in statusSnap.docs) {
                final uname = (doc.data()['username'] as String? ?? '').trim();
                if (uname.isNotEmpty) authors.add(uname);
              }
              recentStatusAuthors = authors.toList();
            } catch (_) {}
          }(),
      ]);
    }

    final partitionedEvents = AiAppQuerySolver.partitionEvents(
      mergedEvents,
      today,
    );

    final matchedGroups = AiAppQuerySolver.matchGroupsForQuery(
      groups,
      userQuery,
      recentConversationContext: recentConversationContext,
    );

    // Cross-check live subcollection gallery counts for queried Mistresses (and
    // legacy 0-count groups when the user specifically asks about photo counts).
    if (firestore != null && groups.isNotEmpty) {
      final lowerQuery = (userQuery ?? '').toLowerCase();
      final asksPhotos = RegExp(
        r'\b(photo|photos|gallery|count|total|zero|empty|most|least)\b',
      ).hasMatch(lowerQuery);
      final toVerify = <GroupModel>[
        ...matchedGroups.take(6),
        if (asksPhotos) ...groups.where((g) => g.galleryCount == 0).take(12),
      ];
      final seenVerify = <String>{};
      final uniqueVerify =
          toVerify.where((g) => seenVerify.add(g.groupId)).toList();

      if (uniqueVerify.isNotEmpty) {
        final verifiedCounts = await Future.wait(
          uniqueVerify.map((g) async {
            try {
              final agg = await firestore
                  .collection('groups')
                  .doc(g.groupId)
                  .collection('gallery')
                  .count()
                  .get()
                  .timeout(const Duration(seconds: 3));
              return agg.count;
            } catch (_) {
              return null;
            }
          }),
        );
        final countUpdates = <String, int>{};
        for (int i = 0; i < uniqueVerify.length; i++) {
          final liveCount = verifiedCounts[i];
          if (liveCount != null && liveCount != uniqueVerify[i].galleryCount) {
            countUpdates[uniqueVerify[i].groupId] = liveCount;
          }
        }
        if (countUpdates.isNotEmpty) {
          groups = groups
              .map(
                (g) => countUpdates.containsKey(g.groupId)
                    ? g.copyWith(galleryCount: countUpdates[g.groupId])
                    : g,
              )
              .toList();
        }
      }
    }

    final loreMap = <String, List<String>>{...base.groupLoreById};
    final ranked = _rankGroupsForCharacter(groups, profile);
    final focalGroups = <GroupModel>[
      ...matchedGroups.take(5),
      ...ranked
          .where((entry) => entry.score >= 2)
          .map((entry) => entry.group)
          .take(6),
    ];
    final seenFocal = <String>{};
    final dedupedFocal = focalGroups.where((g) => seenFocal.add(g.groupId)).toList();

    for (final g in dedupedFocal) {
      if (!loreMap.containsKey(g.groupId)) {
        final local = _readCachedGroupMessages(g.groupId);
        if (local.isNotEmpty) {
          loreMap[g.groupId] = local;
        }
      }
    }

    if (firestore != null && dedupedFocal.isNotEmpty) {
      final groupsToFetch = dedupedFocal
          .where((g) => (loreMap[g.groupId] ?? const []).isEmpty)
          .take(5)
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

    final sortedBookmarkEntries = bookmarksByGroup.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return AiAppContextSnapshot(
      userName: userName,
      userHandle: userHandle,
      userEmail: userEmail,
      userProfilePic: userProfilePic,
      currentUserUid: uid,
      todayBirthdays: partitionedEvents.todayBirthdays,
      upcomingEvents: partitionedEvents.upcoming.map((e) => e.event).toList(),
      allEvents: partitionedEvents.allUniqueEvents,
      todos: todos,
      subtasksByTodoId: subtasksByTodoId,
      groups: groups,
      bookmarksCount: bookmarksCount,
      bookmarksByGroupName: {
        for (final entry in sortedBookmarkEntries) entry.key: entry.value,
      },
      bookmarkCollections: bookmarkCollections,
      directContacts: directContacts,
      configuredFamilies: base.configuredFamilies,
      configuredCategories: base.configuredCategories,
      wishedGroupIdsInWindow: base.wishedGroupIdsInWindow,
      recentStatusAuthors: recentStatusAuthors,
      chatEnabled: base.chatEnabled,
      activeScreenHint: base.activeScreenHint,
      userQuery: userQuery,
      recentConversationContext: recentConversationContext,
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

    try {
      if (Hive.isBoxOpen('groupsBox')) {
        final box = Hive.box<GroupModel>('groupsBox');
        for (final g in box.values) {
          byId.putIfAbsent(g.groupId, () => g);
        }
      }
    } catch (_) {}

    final list = byId.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  static List<ChatContact> _collectLocalDirectContacts() {
    final byUid = <String, ChatContact>{};
    try {
      if (Hive.isBoxOpen('chatContactsBox')) {
        final box = Hive.box<ChatContact>('chatContactsBox');
        for (final c in box.values) {
          if (c.uid.isNotEmpty) byUid[c.uid] = c;
        }
      }
    } catch (_) {}
    try {
      if (Hive.isBoxOpen('contacts_cache')) {
        final box = Hive.box('contacts_cache');
        for (final key in box.keys) {
          final raw = box.get(key);
          if (raw is List) {
            for (final item in raw) {
              if (item is Map) {
                try {
                  final c = ChatContact.fromMap(Map<String, dynamic>.from(item));
                  if (c.uid.isNotEmpty) byUid.putIfAbsent(c.uid, () => c);
                } catch (_) {}
              }
            }
          }
        }
      }
    } catch (_) {}
    final list = byUid.values.toList()
      ..sort(
        (a, b) => (b.timeSent ?? DateTime(0)).compareTo(a.timeSent ?? DateTime(0)),
      );
    return list;
  }

  static List<String> _collectLocalStatusAuthors() {
    final authors = <String>{};
    try {
      if (Hive.isBoxOpen('status_cache')) {
        final box = Hive.box('status_cache');
        for (final key in box.keys) {
          final raw = box.get(key);
          if (raw is List) {
            for (final item in raw) {
              if (item is Map) {
                final name = (item['username'] ?? item['name'] ?? '').toString().trim();
                if (name.isNotEmpty) authors.add(name);
              }
            }
          } else if (raw is Map) {
            final name = (raw['username'] ?? raw['name'] ?? '').toString().trim();
            if (name.isNotEmpty) authors.add(name);
          }
        }
      }
    } catch (_) {}
    return authors.toList();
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
      if (AiAppQuerySolver.containsWholeWord(g.name, charTerm) ||
          AiAppQuerySolver.containsWholeWord(g.nameWithPosition, charTerm)) {
        directCharGroupIds.add(g.groupId);
        if (g.parentGroupId != null && g.parentGroupId!.isNotEmpty) {
          matchedQueenGroupIds.add(g.parentGroupId!);
        }
      }
      if (!g.isSubGroup &&
          (AiAppQuerySolver.containsWholeWord(g.name, queenShort) ||
              AiAppQuerySolver.containsWholeWord(g.nameWithPosition, queenShort))) {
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
    return AiAppQuerySolver.containsWholeWord(g.name, term) ||
        AiAppQuerySolver.containsWholeWord(g.nameWithPosition, term) ||
        AiAppQuerySolver.containsWholeWord(g.parentGroupName ?? '', term) ||
        AiAppQuerySolver.containsWholeWord(g.queendom ?? '', term) ||
        AiAppQuerySolver.containsWholeWord(g.effectiveLivingPlace, term);
  }

  static List<GroupChatMessageModel> _readRawCachedMessages(String groupId) {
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
      return parsed;
    } catch (_) {
      return const [];
    }
  }

  static bool _hasLocalWishInWindow(
    List<GroupChatMessageModel> msgs,
    String uid,
    WishWindowInfo window,
  ) {
    for (final m in msgs) {
      if (m.senderId == uid &&
          !m.isSending &&
          !m.timeSent.isBefore(window.startTime) &&
          !m.timeSent.isAfter(window.endTime)) {
        return true;
      }
    }
    return false;
  }

  static List<String> _readCachedGroupMessages(String groupId) =>
      _extractLoreLines(_readRawCachedMessages(groupId));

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

  static void _writeDetailedGroupEntry(
    StringBuffer buf, {
    required GroupModel group,
    required List<GroupModel> allGroups,
    required List<String> loreLines,
    required List<PartitionedEventItem> upcomingEvents,
  }) {
    final role = group.isSubGroup
        ? '${group.subGroupDisplayCategory}${group.parentGroupName != null && group.parentGroupName!.trim().isNotEmpty ? ' of ${group.parentGroupName!.trim()}' : ''}'
        : (group.position != null &&
                group.position!.trim().isNotEmpty &&
                group.position != 'None'
            ? group.position!.trim()
            : 'Mistress');

    final parts = <String>[
      'Gallery Photos: ${group.galleryCount}',
      'Role: $role',
      'Members: ${group.membersUid.length}',
      if ((group.queendom ?? '').trim().isNotEmpty)
        'Queendom: ${group.queendom!.trim()}',
      if ((group.family ?? '').trim().isNotEmpty)
        'Family: ${group.family!.trim()}',
      if (group.effectiveLivingPlace.trim().isNotEmpty &&
          group.effectiveLivingPlace.trim() != group.name.trim())
        'Sanctuary: ${group.effectiveLivingPlace.trim()}',
      if (group.isRoleplayActive) 'Roleplay: Active (${group.roleplayMode})',
    ];
    buf.writeln('  * ${group.nameWithPosition} (${parts.join(' • ')})');

    final children = AiAppQuerySolver.childrenForGroup(group, allGroups);
    if (children.wives.isNotEmpty) {
      buf.writeln(
        '    Wives (${children.wives.length}): ${children.wives.map((w) => '${w.name} (${w.galleryCount} photos)').join(', ')}',
      );
    }
    if (children.fuckToys.isNotEmpty) {
      buf.writeln(
        '    Fuck Toys (${children.fuckToys.length}): ${children.fuckToys.map((t) => '${t.name} (${t.galleryCount} photos)').join(', ')}',
      );
    }

    final matchedBday = upcomingEvents.where((item) {
      if (!item.isBirthday) return false;
      final ev = item.event;
      return ev.connectedGroupId == group.groupId ||
          AiAppQuerySolver.containsWholeWord(ev.title, group.name) ||
          AiAppQuerySolver.containsWholeWord(ev.connectedGroupName ?? '', group.name);
    }).toList();
    if (matchedBday.isNotEmpty) {
      final next = matchedBday.first;
      final d = DateFormat('MMM d').format(next.nextDate);
      final when = next.daysUntil == 0 ? 'TODAY' : 'in ${next.daysUntil} days';
      buf.writeln('    Next Birthday: $d ($when) — ${next.event.title}');
    }
    if ((group.wish ?? '').trim().isNotEmpty) {
      buf.writeln('    Royal Wish / Bio: ${group.wish!.trim()}');
    }
    if (loreLines.isNotEmpty) {
      buf.writeln('    Recent Lore: ${loreLines.take(4).join(' | ')}');
    }
  }

  static String _formatCompactDirectoryLine(
    GroupModel g, {
    bool ultraCompact = false,
  }) {
    if (ultraCompact) {
      final role = g.isSubGroup ? '|${g.subGroupDisplayCategory}' : '';
      return '  * ${g.nameWithPosition}$role:${g.galleryCount}p';
    }
    final tags = <String>[
      if ((g.queendom ?? '').trim().isNotEmpty) g.queendom!.trim(),
      if ((g.family ?? '').trim().isNotEmpty) 'Family: ${g.family!.trim()}',
      if (g.isSubGroup) g.subGroupDisplayCategory,
    ];
    final tagSuffix = tags.isNotEmpty ? ' [${tags.join(' | ')}]' : '';
    return '  * ${g.nameWithPosition} — ${g.galleryCount} photos$tagSuffix';
  }
}
