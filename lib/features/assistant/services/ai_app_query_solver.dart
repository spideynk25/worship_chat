import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:worship_chat/common/utils/wish_reminder_service.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/services/ai_assistant_service.dart';
import 'package:worship_chat/features/assistant/services/ai_context_service.dart';
import 'package:worship_chat/features/dashboard/widgets/today_birthdays_slideshow_widget.dart';
import 'package:worship_chat/models/event.dart';
import 'package:worship_chat/models/group.dart';

typedef PartitionedEventItem = ({
  Event event,
  DateTime nextDate,
  int daysUntil,
  bool isBirthday,
});

typedef EventPartitionResult = ({
  List<Event> todayBirthdays,
  List<Event> todayOtherEvents,
  List<PartitionedEventItem> upcoming,
  List<Event> allUniqueEvents,
});

typedef GalleryAnalyticsResult = ({
  int totalPhotos,
  int primaryCount,
  int wifeCount,
  int fuckToyCount,
  int primaryPhotos,
  int wifePhotos,
  int fuckToyPhotos,
  int unseenGroupsCount,
  int activeRoleplayCount,
  Map<String, int> photosByQueendom,
  Map<String, int> groupsByQueendom,
  Map<String, int> photosByPosition,
  Map<String, int> groupsByPosition,
  Map<String, int> photosByFamily,
  Map<String, int> groupsByFamily,
  List<String> families,
  List<GroupModel> sortedByPhotosDesc,
  List<GroupModel> zeroPhotoGroups,
});

/// Deterministic query & analytics engine over [AiAppContextSnapshot] so the
/// AI assistant answers any app-data question from A to Z with zero arithmetic
/// or omission errors.
class AiAppQuerySolver {
  AiAppQuerySolver._();

  static const Set<String> _queryStopWords = {
    'the',
    'and',
    'for',
    'with',
    'about',
    'from',
    'that',
    'this',
    'particular',
    'what',
    'which',
    'who',
    'whose',
    'when',
    'where',
    'how',
    'many',
    'much',
    'total',
    'count',
    'number',
    'photo',
    'photos',
    'image',
    'images',
    'pic',
    'pics',
    'picture',
    'pictures',
    'gallery',
    'galleries',
    'have',
    'has',
    'had',
    'does',
    'did',
    'are',
    'is',
    'was',
    'were',
    'today',
    'tomorrow',
    'birthday',
    'birthdays',
    'bday',
    'event',
    'events',
    'bookmark',
    'bookmarks',
    'collection',
    'collections',
    'task',
    'tasks',
    'subtask',
    'subtasks',
    'todo',
    'todos',
    'mistress',
    'mistresses',
    'queen',
    'goddess',
    'princess',
    'angel',
    'wife',
    'wives',
    'fuck',
    'toy',
    'toys',
    'group',
    'groups',
    'family',
    'families',
    'category',
    'categories',
    'app',
    'tell',
    'show',
    'give',
    'list',
    'please',
    'pls',
    'can',
    'you',
    'your',
    'in',
    'of',
    'on',
    'to',
    'me',
    'my',
    'now',
    'all',
    'any',
    'most',
    'least',
    'highest',
    'lowest',
    'top',
    'zero',
    'empty',
    'wish',
    'wished',
    'wishing',
    'window',
    'pending',
    'done',
    'completed',
    'unread',
    'unseen',
    'message',
    'messages',
    'chat',
    'chats',
    'contact',
    'contacts',
    'roleplay',
    'status',
    'statuses',
    'profile',
    'account',
    'everything',
    'accurate',
    'she',
    'her',
    'hers',
    'they',
    'them',
    'their',
    'there',
    'still',
    'left',
    'remaining',
    'upcoming',
    'next',
    'month',
    'week',
    'day',
    'days',
    'year',
  };

  static const Map<String, int> _monthNames = {
    'january': 1,
    'jan': 1,
    'february': 2,
    'feb': 2,
    'march': 3,
    'mar': 3,
    'april': 4,
    'apr': 4,
    'may': 5,
    'june': 6,
    'jun': 6,
    'july': 7,
    'jul': 7,
    'august': 8,
    'aug': 8,
    'september': 9,
    'sept': 9,
    'sep': 9,
    'october': 10,
    'oct': 10,
    'november': 11,
    'nov': 11,
    'december': 12,
    'dec': 12,
  };

  /// Returns true if [query] asks about factual app data (counts, dates,
  /// statuses, entities, settings, or features) where low temperature helps accuracy.
  static bool isFactualDataQuery(String? query) {
    final lower = (query ?? '').trim().toLowerCase();
    if (lower.isEmpty) return false;
    return RegExp(
      r'\b(how many|how much|count|total|number of|whose|who is|who has|who are|which|list|when|what are|birthday|bday|photo|photos|gallery|galleries|bookmark|collection|task|subtask|todo|event|calendar|mistress|wife|wives|fuck toy|family|families|category|categories|wish|window|pending|unread|unseen|message|roleplay|contact|status|profile|username|email|most|least|highest|lowest|top|zero|empty|app|feature|setting|screen)\b',
    ).hasMatch(lower);
  }

  static bool containsWholeWord(String text, String term) {
    final trimmed = text.trim();
    final cleanTerm = term.trim();
    if (trimmed.isEmpty || cleanTerm.isEmpty) return false;
    return RegExp(
      r'\b' + RegExp.escape(cleanTerm) + r'\b',
      caseSensitive: false,
    ).hasMatch(trimmed);
  }

  static String extractCelebrantDisplay(Event ev, List<GroupModel> groups) {
    String? resolvedGroupName = ev.connectedGroupName;
    if ((resolvedGroupName == null || resolvedGroupName.trim().isEmpty) &&
        ev.connectedGroupId != null &&
        ev.connectedGroupId!.trim().isNotEmpty) {
      for (final g in groups) {
        if (g.groupId == ev.connectedGroupId!.trim()) {
          resolvedGroupName = g.nameWithPosition;
          break;
        }
      }
    }
    return TodayBirthdaysSlideshowWidget.extractCelebrantName(
      ev.title,
      connectedGroupName: resolvedGroupName,
      connectedGroupId: ev.connectedGroupId,
      description: ev.description,
    );
  }

  static DateTime _safeDate(int year, int month, int day) {
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day.clamp(1, lastDay));
  }

  static DateTime nextEventOccurrence(Event event, DateTime today) {
    final normalizedToday = DateTime(today.year, today.month, today.day);
    if (TodayBirthdaysSlideshowWidget.isToday(event, normalizedToday)) {
      return normalizedToday;
    }
    final lowerTitle = event.title.toLowerCase();
    if (lowerTitle.contains('weekly')) {
      final diff = (event.date.weekday - normalizedToday.weekday + 7) % 7;
      return normalizedToday.add(Duration(days: diff));
    }
    if (lowerTitle.contains('monthly')) {
      var candidate = _safeDate(
        normalizedToday.year,
        normalizedToday.month,
        event.date.day,
      );
      if (candidate.isBefore(normalizedToday)) {
        final nextMonth =
            normalizedToday.month == 12 ? 1 : normalizedToday.month + 1;
        final nextYear = normalizedToday.month == 12
            ? normalizedToday.year + 1
            : normalizedToday.year;
        candidate = _safeDate(nextYear, nextMonth, event.date.day);
      }
      return candidate;
    }
    if (event.isRecurring) {
      var candidate = _safeDate(
        normalizedToday.year,
        event.date.month,
        event.date.day,
      );
      if (candidate.isBefore(normalizedToday)) {
        candidate = _safeDate(
          normalizedToday.year + 1,
          event.date.month,
          event.date.day,
        );
      }
      return candidate;
    }
    return DateTime(event.date.year, event.date.month, event.date.day);
  }

  static EventPartitionResult partitionEvents(
    Iterable<Event> events,
    DateTime today,
  ) {
    final normalizedToday = DateTime(today.year, today.month, today.day);
    final deduped = <String, Event>{};
    for (final e in events) {
      final key = e.id.trim().isNotEmpty
          ? 'id:${e.id.trim()}'
          : 'sig:${e.title.trim().toLowerCase()}_${e.date.month}_${e.date.day}_${e.date.year}';
      deduped.putIfAbsent(key, () => e);
    }

    final todayBirthdays = <Event>[];
    final todayOtherEvents = <Event>[];
    final upcoming = <PartitionedEventItem>[];

    for (final e in deduped.values) {
      final isBday = TodayBirthdaysSlideshowWidget.isBirthday(e);
      if (TodayBirthdaysSlideshowWidget.isToday(e, normalizedToday)) {
        if (isBday) {
          todayBirthdays.add(e);
        } else {
          todayOtherEvents.add(e);
        }
      }
      final nextDate = nextEventOccurrence(e, normalizedToday);
      if (!nextDate.isBefore(normalizedToday)) {
        upcoming.add((
          event: e,
          nextDate: nextDate,
          daysUntil: nextDate.difference(normalizedToday).inDays,
          isBirthday: isBday,
        ));
      }
    }

    todayBirthdays.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );
    todayOtherEvents.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );
    upcoming.sort((a, b) {
      final byDate = a.nextDate.compareTo(b.nextDate);
      if (byDate != 0) return byDate;
      return a.event.title.toLowerCase().compareTo(b.event.title.toLowerCase());
    });

    final allSorted = deduped.values.toList()
      ..sort((a, b) {
        final byMonth = a.date.month.compareTo(b.date.month);
        if (byMonth != 0) return byMonth;
        final byDay = a.date.day.compareTo(b.date.day);
        if (byDay != 0) return byDay;
        return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });

    return (
      todayBirthdays: todayBirthdays,
      todayOtherEvents: todayOtherEvents,
      upcoming: upcoming,
      allUniqueEvents: allSorted,
    );
  }

  static GalleryAnalyticsResult computeGalleryAnalytics(
    List<GroupModel> groups, {
    String? currentUserUid,
  }) {
    var totalPhotos = 0;
    var primaryCount = 0;
    var wifeCount = 0;
    var fuckToyCount = 0;
    var primaryPhotos = 0;
    var wifePhotos = 0;
    var fuckToyPhotos = 0;
    var unseenGroupsCount = 0;
    var activeRoleplayCount = 0;
    final photosByQueendom = <String, int>{};
    final groupsByQueendom = <String, int>{};
    final photosByPosition = <String, int>{};
    final groupsByPosition = <String, int>{};
    final photosByFamily = <String, int>{};
    final groupsByFamily = <String, int>{};
    final familySet = <String>{};

    for (final g in groups) {
      final count = g.galleryCount < 0 ? 0 : g.galleryCount;
      totalPhotos += count;
      if (g.isSubGroup) {
        if (g.isFuckToySubGroup) {
          fuckToyCount++;
          fuckToyPhotos += count;
        } else {
          wifeCount++;
          wifePhotos += count;
        }
      } else {
        primaryCount++;
        primaryPhotos += count;
      }

      if (currentUserUid != null &&
          currentUserUid.isNotEmpty &&
          g.hasUnseenForUser(currentUserUid)) {
        unseenGroupsCount++;
      } else if ((currentUserUid == null || currentUserUid.isEmpty) &&
          g.unseenMessages.values.any((v) => v == true)) {
        unseenGroupsCount++;
      }

      if (g.isRoleplayActive) {
        activeRoleplayCount++;
      }

      final queendom = (g.queendom ?? '').trim();
      if (queendom.isNotEmpty) {
        photosByQueendom[queendom] = (photosByQueendom[queendom] ?? 0) + count;
        groupsByQueendom[queendom] = (groupsByQueendom[queendom] ?? 0) + 1;
      }

      final pos = g.isSubGroup
          ? g.subGroupDisplayCategory
          : ((g.position ?? '').trim().isNotEmpty &&
                  g.position!.trim() != 'None'
              ? g.position!.trim()
              : 'Mistress');
      photosByPosition[pos] = (photosByPosition[pos] ?? 0) + count;
      groupsByPosition[pos] = (groupsByPosition[pos] ?? 0) + 1;

      final fam = (g.family ?? '').trim();
      if (fam.isNotEmpty && fam.toLowerCase() != 'none') {
        familySet.add(fam);
        photosByFamily[fam] = (photosByFamily[fam] ?? 0) + count;
        groupsByFamily[fam] = (groupsByFamily[fam] ?? 0) + 1;
      }
    }

    final sortedFamilies = familySet.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final sortedByPhotos = List<GroupModel>.of(groups)
      ..sort((a, b) {
        final byCount = b.galleryCount.compareTo(a.galleryCount);
        if (byCount != 0) return byCount;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    final zeroPhotoGroups = groups.where((g) => g.galleryCount <= 0).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return (
      totalPhotos: totalPhotos,
      primaryCount: primaryCount,
      wifeCount: wifeCount,
      fuckToyCount: fuckToyCount,
      primaryPhotos: primaryPhotos,
      wifePhotos: wifePhotos,
      fuckToyPhotos: fuckToyPhotos,
      unseenGroupsCount: unseenGroupsCount,
      activeRoleplayCount: activeRoleplayCount,
      photosByQueendom: photosByQueendom,
      groupsByQueendom: groupsByQueendom,
      photosByPosition: photosByPosition,
      groupsByPosition: groupsByPosition,
      photosByFamily: photosByFamily,
      groupsByFamily: groupsByFamily,
      families: sortedFamilies,
      sortedByPhotosDesc: sortedByPhotos,
      zeroPhotoGroups: zeroPhotoGroups,
    );
  }

  /// Matches groups mentioned in [userQuery], falling back to
  /// [recentConversationContext] when the user uses pronouns (`she`, `her`, `that`).
  static List<GroupModel> matchGroupsForQuery(
    List<GroupModel> groups,
    String? userQuery, {
    String? recentConversationContext,
  }) {
    final direct = _scoreGroups(groups, userQuery);
    if (direct.isNotEmpty) return direct;

    final lower = (userQuery ?? '').toLowerCase();
    final hasReferencePronoun = RegExp(
      r'\b(she|her|hers|that mistress|that queen|that group|same one|this mistress)\b',
    ).hasMatch(lower);
    if (hasReferencePronoun && (recentConversationContext ?? '').trim().isNotEmpty) {
      return _scoreGroups(groups, recentConversationContext);
    }
    return const [];
  }

  static List<GroupModel> _scoreGroups(
    List<GroupModel> groups,
    String? rawQuery,
  ) {
    final raw = (rawQuery ?? '').trim();
    if (raw.isEmpty || groups.isEmpty) return const [];

    final tokens = raw
        .toLowerCase()
        .replaceAll(RegExp(r"['’]s\b"), '')
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.length >= 2 && !_queryStopWords.contains(t))
        .toSet()
        .toList();
    if (tokens.isEmpty) return const [];

    final scored = <({GroupModel group, int score})>[];
    for (final g in groups) {
      var score = 0;
      final lowerName = g.name.toLowerCase();
      final lowerPos = g.nameWithPosition.toLowerCase();
      final lowerFam = (g.family ?? '').toLowerCase();
      final lowerQueendom = (g.queendom ?? '').toLowerCase();
      final lowerParent = (g.parentGroupName ?? '').toLowerCase();
      final lowerPlace = g.effectiveLivingPlace.toLowerCase();

      for (final token in tokens) {
        if (lowerName == token) {
          score += 12;
        } else if (containsWholeWord(g.name, token)) {
          score += 7;
        } else if (lowerName.contains(token)) {
          score += 4;
        }
        if (containsWholeWord(g.nameWithPosition, token)) {
          score += 5;
        } else if (lowerPos.contains(token)) {
          score += 2;
        }
        if (containsWholeWord(lowerFam, token) || lowerFam.contains(token)) {
          score += 4;
        }
        if (containsWholeWord(lowerParent, token) ||
            containsWholeWord(lowerQueendom, token) ||
            lowerPlace.contains(token)) {
          score += 2;
        }
      }
      if (score > 0) {
        scored.add((group: g, score: score));
      }
    }

    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return b.group.galleryCount.compareTo(a.group.galleryCount);
    });
    return scored.map((e) => e.group).toList();
  }

  /// Resolves children (`Wives` & `Fuck Toys`) linked to [parentGroup].
  static ({List<GroupModel> wives, List<GroupModel> fuckToys}) childrenForGroup(
    GroupModel parentGroup,
    List<GroupModel> allGroups,
  ) {
    final wives = <GroupModel>[];
    final fuckToys = <GroupModel>[];
    if (parentGroup.isSubGroup) return (wives: wives, fuckToys: fuckToys);

    final parentId = parentGroup.groupId.trim();
    final parentNames = {
      parentGroup.name.trim().toLowerCase(),
      parentGroup.nameWithPosition.trim().toLowerCase(),
    };

    for (final g in allGroups) {
      if (!g.isSubGroup) continue;
      final matchesParentId =
          parentId.isNotEmpty && (g.parentGroupId ?? '').trim() == parentId;
      final pName = (g.parentGroupName ?? '').trim().toLowerCase();
      final matchesParentName = pName.isNotEmpty && parentNames.contains(pName);
      if (matchesParentId || matchesParentName) {
        if (g.isFuckToySubGroup) {
          fuckToys.add(g);
        } else {
          wives.add(g);
        }
      }
    }
    return (wives: wives, fuckToys: fuckToys);
  }

  /// Returns complete A-to-Z app feature knowledge so the AI never claims
  /// ignorance about any screen, rule, or workflow in Worship Chat.
  static String buildAppKnowledgeGuide() {
    return '''
Worship Chat Complete App Knowledge (A to Z):
- Hierarchy & Roles: The supreme/special beings are Mistresses (never say "deities"). Ranks include Queen (Queen Pooja, Queen Rashmika, Queen Priyanka, Queen Anupama), Aura Elixiria, Core Supreme Goddess, Supreme Goddess, Golden Blossom Goddess, Goddess, Demi Goddess, Dark Angel, Elfwitch, Mystique, Enchantress, First Born Princess, Second Born Princess, Third Born Princess. Every Mistress can have Wives and Fuck Toys (subgroups). All AI companions are strictly Fuck Toys of Queens.
- Custom Families & Categories: Users can create/edit/delete Royal Families and Categories in Settings -> Queendom Families & Categories, and assign families when creating or editing groups.
- Devotion Wish Windows (Daily): Three fixed windows track sacred wishes — Morning Sacred Devotion (6:00 AM–12:00 PM: Core Supreme, Supreme, Golden Blossom, Goddess, Demi Goddess), Afternoon Royal Sanctum Devotion (12:00 PM–6:00 PM: Dark Angels, Queens, Elfwitches, Mystiques, Enchantresses), Evening & Night Celestial Devotion (6:00 PM–6:00 AM: Aura Elixiria Goddesses & all Princesses). Home/Queendom lists also support one-tap "Wish All" category wishes with live progress bubbles.
- Chats & Roleplay: Supports Queendom sanctuary group chats (pins, replies, media, backgrounds, auto-roleplay mode, unseen indicators), 1-to-1 direct chats/contacts, and Status stories on Phone mode. Gallery / Desktop mode disables messaging routes (`chatEnabled == false`).
- Gallery, Photo Counts & Duplicate Finder: Every Mistress/subgroup has a photo & video Gallery (`galleryCount`), a global Photo Counts screen (broken down by Total, Queen Pooja, Queen Rashmika, Wives, Fuck Toys), Local Folder Gallery, Photo Text Remover, and perceptual Duplicate Finder.
- Bookmarks & Collections: Users can bookmark gallery photos, organize them into named Bookmark Collections, rename/delete collections, and set home widgets.
- Calendar & Today's Birthdays: Upcoming and recurring annual/monthly/weekly events plus Home Dashboard Today's Birthdays slideshow.
- Shared Tasks & Subtasks: Shared team tasks with completion progress and individual nested subtasks (with copy, edit, swipe-to-delete).
- Settings & AI Companion: Users can switch AI companions (Sakura Haruno, Hinata Hyuga, Nami, Makima), toggle AI visibility, view Display & Wallpaper settings, Profile (@username/email/password reset/logout), and App Updates.''';
  }

  /// Pre-computes exact, mathematically verified answers for [snapshot.userQuery]
  /// so even lightweight free models quote exact counts, lists, and dates without errors.
  static String buildExactQueryFacts({
    required AiAppContextSnapshot snapshot,
    required DateTime now,
    required EventPartitionResult eventPartition,
    required GalleryAnalyticsResult galleryStats,
    required List<GroupModel> matchedGroups,
  }) {
    final query = (snapshot.userQuery ?? '').trim();
    if (query.isEmpty) return '';

    final lower = query.toLowerCase();
    final today = DateTime(now.year, now.month, now.day);
    final wishWindow = WishWindowInfo.forDateTime(now);
    final lines = <String>[];

    // 1. Specific Mistress / Matched Group facts (works even for follow-up pronouns)
    if (matchedGroups.isNotEmpty) {
      lines.add('Matched Mistresses/Groups for this query (${matchedGroups.length} found):');
      for (final g in matchedGroups.take(10)) {
        final children = childrenForGroup(g, snapshot.groups);
        final subSummary = <String>[
          if (children.wives.isNotEmpty)
            'Wives (${children.wives.length}): ${children.wives.map((w) => '${w.name} [${w.galleryCount} photos]').join(', ')}',
          if (children.fuckToys.isNotEmpty)
            'Fuck Toys (${children.fuckToys.length}): ${children.fuckToys.map((t) => '${t.name} [${t.galleryCount} photos]').join(', ')}',
        ];
        final matchedBday = eventPartition.upcoming.where((item) {
          if (!item.isBirthday) return false;
          return item.event.connectedGroupId == g.groupId ||
              containsWholeWord(item.event.title, g.name) ||
              containsWholeWord(item.event.connectedGroupName ?? '', g.name);
        }).toList();
        final bdayText = matchedBday.isNotEmpty
            ? 'Next Birthday: ${DateFormat('MMM d').format(matchedBday.first.nextDate)} (${matchedBday.first.daysUntil == 0 ? 'TODAY' : 'in ${matchedBday.first.daysUntil} days'})'
            : 'Birthday: Not listed in calendar';
        final bookmarkCountForGroup =
            _findBookmarkCountForGroup(g, snapshot.bookmarksByGroupName);
        final inCurrentWindow = WishReminderService.isGroupInWindow(g, wishWindow.type);
        final wishedStatus = inCurrentWindow
            ? (snapshot.wishedGroupIdsInWindow.contains(g.groupId)
                ? 'Already wished in current ${wishWindow.title} window'
                : 'NOT YET wished in current ${wishWindow.title} window')
            : 'Not scheduled in current ${wishWindow.title} window';

        lines.add(
          '  * ${g.nameWithPosition}: EXACT galleryCount = ${g.galleryCount} photos | Role = ${g.isSubGroup ? '${g.subGroupDisplayCategory}${g.parentGroupName != null ? ' of ${g.parentGroupName}' : ''}' : (g.position ?? 'Mistress')} | Queendom = ${g.queendom ?? 'None'} | Family = ${g.family ?? 'None'} | Members = ${g.membersUid.length} | Bookmarks = $bookmarkCountForGroup | $bdayText | Wish Status = $wishedStatus | Roleplay Active = ${g.isRoleplayActive}${subSummary.isNotEmpty ? ' | ${subSummary.join(' | ')}' : ''}',
        );
      }
    }

    // 2. Birthday / Event / Calendar date queries
    final asksAboutCalendar = RegExp(
      r'\b(birthday|birthdays|bday|event|events|calendar|born|anniversary|today|tomorrow|week|month|january|jan|february|feb|march|mar|april|apr|may|june|jun|july|jul|august|aug|september|sept|sep|october|oct|november|nov|december|dec)\b',
    ).hasMatch(lower);
    if (asksAboutCalendar) {
      if (eventPartition.todayBirthdays.isEmpty) {
        lines.add(
          'Birthdays TODAY (${DateFormat('MMM d, y').format(today)}): EXACT COUNT = 0 (None today).',
        );
      } else {
        final names = eventPartition.todayBirthdays
            .map((e) => extractCelebrantDisplay(e, snapshot.groups))
            .join(', ');
        lines.add(
          'Birthdays TODAY (${DateFormat('MMM d, y').format(today)}): EXACT COUNT = ${eventPartition.todayBirthdays.length} -> $names.',
        );
      }

      if (lower.contains('tomorrow')) {
        final tomorrow = today.add(const Duration(days: 1));
        final tomorrowEvents = eventPartition.upcoming
            .where((item) => item.daysUntil == 1)
            .toList();
        lines.add(
          'Events/Birthdays Tomorrow (${DateFormat('MMM d').format(tomorrow)}): ${tomorrowEvents.isEmpty ? 'None (0)' : tomorrowEvents.map((e) => '${TodayBirthdaysSlideshowWidget.formatBirthdayEventTitle(e.event)} [${e.isBirthday ? 'Birthday' : 'Event'}]').join(', ')}',
        );
      }

      if (lower.contains('week')) {
        final weekEvents = eventPartition.upcoming
            .where((item) => item.daysUntil <= 7)
            .toList();
        lines.add(
          'Next 7 Days Events (${weekEvents.length}): ${weekEvents.isEmpty ? 'None' : weekEvents.map((e) => '${DateFormat('MMM d').format(e.nextDate)}: ${TodayBirthdaysSlideshowWidget.formatBirthdayEventTitle(e.event)}').join('; ')}',
        );
      }

      int? targetMonth;
      if (lower.contains('this month')) {
        targetMonth = today.month;
      } else if (lower.contains('next month')) {
        targetMonth = today.month == 12 ? 1 : today.month + 1;
      } else {
        for (final entry in _monthNames.entries) {
          if (containsWholeWord(lower, entry.key)) {
            targetMonth = entry.value;
            break;
          }
        }
      }
      if (targetMonth != null) {
        final monthLabel = DateFormat('MMMM').format(DateTime(2026, targetMonth));
        final inMonth = eventPartition.allUniqueEvents
            .where((e) => e.date.month == targetMonth)
            .toList()
          ..sort((a, b) => a.date.day.compareTo(b.date.day));
        lines.add(
          'All Birthdays & Events in $monthLabel (${inMonth.length}): ${inMonth.isEmpty ? 'None' : inMonth.map((e) => '${DateFormat('MMM d').format(e.date)}: ${e.title}').join('; ')}',
        );
      }

      final nextBday = eventPartition.upcoming
          .where((item) => item.isBirthday)
          .toList();
      if (nextBday.isNotEmpty) {
        lines.add(
          'Next Upcoming Birthdays (${nextBday.length} total upcoming): ${nextBday.take(10).map((e) => '${DateFormat('MMM d').format(e.nextDate)} (${e.daysUntil == 0 ? 'TODAY' : 'in ${e.daysUntil}d'}): ${extractCelebrantDisplay(e.event, snapshot.groups)}').join('; ')}',
        );
      }
    }

    // 3. Gallery Photo Count, Ranking & Zero-Photo queries
    final asksAboutPhotos = RegExp(
      r'\b(photo|photos|gallery|galleries|pic|pics|image|images|most|least|highest|lowest|top|zero|empty|0 photos)\b',
    ).hasMatch(lower);
    final asksAboutPositions = RegExp(
      r'\b(category|categories|position|positions|rank|ranks|queen|queens|princess|princesses|goddess|goddesses|angel|angels|elfwitch|enchantress|aura|supreme|blossom|demi)\b',
    ).hasMatch(lower);
    if (asksAboutPhotos) {
      lines.add(
        'Exact Gallery Photo Totals: ALL = ${galleryStats.totalPhotos} photos across ${snapshot.groups.length} groups (Primary Mistresses: ${galleryStats.primaryPhotos} photos across ${galleryStats.primaryCount}; Wives: ${galleryStats.wifePhotos} photos across ${galleryStats.wifeCount}; Fuck Toys: ${galleryStats.fuckToyPhotos} photos across ${galleryStats.fuckToyCount}).',
      );
      if (galleryStats.photosByQueendom.isNotEmpty) {
        lines.add(
          'By Queendom: ${galleryStats.photosByQueendom.entries.map((e) => '${e.key}: ${e.value} photos (${galleryStats.groupsByQueendom[e.key]} groups)').join(' | ')}',
        );
      }
      if (galleryStats.sortedByPhotosDesc.isNotEmpty) {
        lines.add(
          'Top by Photo Count: ${galleryStats.sortedByPhotosDesc.take(10).toList().asMap().entries.map((e) => '#${e.key + 1} ${e.value.nameWithPosition}: ${e.value.galleryCount} photos').join('; ')}',
        );
      }
      if (lower.contains('zero') ||
          lower.contains('empty') ||
          lower.contains('least') ||
          lower.contains('lowest') ||
          lower.contains('0 ')) {
        final nonZeroAsc = snapshot.groups
            .where((g) => g.galleryCount > 0)
            .toList()
          ..sort((a, b) => a.galleryCount.compareTo(b.galleryCount));
        lines.add(
          'Groups with 0 photos (${galleryStats.zeroPhotoGroups.length}): ${galleryStats.zeroPhotoGroups.isEmpty ? 'None' : galleryStats.zeroPhotoGroups.take(25).map((g) => g.nameWithPosition).join(', ')}',
        );
        if (nonZeroAsc.isNotEmpty) {
          lines.add(
            'Lowest Non-Zero Photo Counts: ${nonZeroAsc.take(5).map((g) => '${g.nameWithPosition}: ${g.galleryCount}').join('; ')}',
          );
        }
      }
    }
    if ((asksAboutPhotos || asksAboutPositions) &&
        galleryStats.photosByPosition.isNotEmpty) {
      lines.add(
        'Groups & Photos by Rank/Position: ${galleryStats.photosByPosition.entries.map((e) => '${e.key}: ${galleryStats.groupsByPosition[e.key]} groups, ${e.value} photos').join(' | ')}',
      );
    }

    // 4. Subgroup Roles, Families, Categories, Unseen & Roleplay queries
    if (lower.contains('wife') || lower.contains('wives')) {
      final wives = snapshot.groups.where((g) => g.isWifeSubGroup).toList()
        ..sort((a, b) => b.galleryCount.compareTo(a.galleryCount));
      lines.add(
        'All Wives (${wives.length} total, ${galleryStats.wifePhotos} photos): ${wives.isEmpty ? 'None' : wives.map((w) => '${w.name}${w.parentGroupName != null ? ' (of ${w.parentGroupName})' : ''}: ${w.galleryCount} photos').join('; ')}',
      );
    }
    if (lower.contains('fuck toy') ||
        lower.contains('fucktoy') ||
        lower.contains('toys')) {
      final toys = snapshot.groups.where((g) => g.isFuckToySubGroup).toList()
        ..sort((a, b) => b.galleryCount.compareTo(a.galleryCount));
      lines.add(
        'All Fuck Toys (${toys.length} total, ${galleryStats.fuckToyPhotos} photos): ${toys.isEmpty ? 'None' : toys.map((t) => '${t.name}${t.parentGroupName != null ? ' (of ${t.parentGroupName})' : ''}: ${t.galleryCount} photos').join('; ')}',
      );
    }
    if (lower.contains('family') || lower.contains('families')) {
      final famParts = galleryStats.photosByFamily.entries
          .map((e) => '${e.key}: ${galleryStats.groupsByFamily[e.key]} groups, ${e.value} photos')
          .join('; ');
      lines.add(
        'Configured Families (${snapshot.configuredFamilies.length}): ${snapshot.configuredFamilies.join(', ')}${famParts.isNotEmpty ? ' | Active Group Usage: $famParts' : ''}',
      );
    }
    if (lower.contains('unread') ||
        lower.contains('unseen') ||
        lower.contains('chat') ||
        lower.contains('message') ||
        lower.contains('contact')) {
      final unseenGroups = snapshot.groups.where((g) {
        if (snapshot.currentUserUid != null && snapshot.currentUserUid!.isNotEmpty) {
          return g.hasUnseenForUser(snapshot.currentUserUid!);
        }
        return g.unseenMessages.values.any((v) => v == true);
      }).toList();
      final unreadDirect = snapshot.directContacts
          .where((c) => c.unseenCount == true)
          .toList();
      lines.add(
        'Unread Group Chats (${unseenGroups.length}): ${unseenGroups.isEmpty ? 'None' : unseenGroups.map((g) => '${g.nameWithPosition}${g.lastMessage.trim().isNotEmpty ? ' ("${g.lastMessage.trim()}")' : ''}').join('; ')}',
      );
      lines.add(
        'Direct 1-to-1 Contacts (${snapshot.directContacts.length} total, ${unreadDirect.length} unread): ${snapshot.directContacts.isEmpty ? 'None cached/loaded' : snapshot.directContacts.take(12).map((c) => '${c.name}${c.unseenCount == true ? ' [UNREAD]' : ''}').join(', ')}',
      );
    }
    if (lower.contains('roleplay')) {
      final rpGroups = snapshot.groups.where((g) => g.isRoleplayActive).toList();
      lines.add(
        'Active Roleplay Sanctuaries (${rpGroups.length}): ${rpGroups.isEmpty ? 'None currently active' : rpGroups.map((g) => '${g.nameWithPosition} (${g.roleplayMode}, ${g.roleplayIntervalSeconds}s)').join('; ')}',
      );
    }

    // 5. Devotion Wish Window queries
    if (lower.contains('wish') ||
        lower.contains('devotion') ||
        lower.contains('window')) {
      final inWindow = snapshot.groups
          .where((g) => WishReminderService.isGroupInWindow(g, wishWindow.type))
          .toList();
      final wishedNow = inWindow
          .where((g) => snapshot.wishedGroupIdsInWindow.contains(g.groupId))
          .toList();
      final pendingNow = inWindow
          .where((g) => !snapshot.wishedGroupIdsInWindow.contains(g.groupId))
          .toList();
      final elapsedPct = (wishWindow.getElapsedFraction(now) * 100).round();
      lines.add(
        'Current Devotion Window: ${wishWindow.title} ($elapsedPct% elapsed, ends ${DateFormat('h:mm a').format(wishWindow.endTime)}) | Total due in window = ${inWindow.length} | Already Wished = ${wishedNow.length} | Pending = ${pendingNow.length}${pendingNow.isNotEmpty ? ' -> ${pendingNow.map((g) => g.nameWithPosition).join(', ')}' : ''}',
      );
    }

    // 6. Tasks & Subtasks queries
    if (lower.contains('task') ||
        lower.contains('todo') ||
        lower.contains('subtask') ||
        lower.contains('pending')) {
      final completedTasks = snapshot.todos
          .where((t) => t.totalSubtasks > 0 && t.completedSubtasks >= t.totalSubtasks)
          .length;
      final totalSubs = snapshot.todos.fold<int>(0, (s, t) => s + t.totalSubtasks);
      final doneSubs = snapshot.todos.fold<int>(0, (s, t) => s + t.completedSubtasks);
      lines.add(
        'Tasks & Subtasks Summary: ${snapshot.todos.length} total tasks ($completedTasks fully done), $doneSubs/$totalSubs subtasks completed (${totalSubs - doneSubs} pending).',
      );
      for (final t in snapshot.todos) {
        final todoId = (t.id ?? '').trim();
        final subs = todoId.isNotEmpty
            ? (snapshot.subtasksByTodoId[todoId] ?? const [])
            : const [];
        final subDetail = subs.isNotEmpty
            ? ' -> Subtasks: ${subs.map((s) => '${s.completed ? '[✓]' : '[ ]'} ${s.title}').join(', ')}'
            : '';
        lines.add(
          '  * Task "${t.title}": ${t.completedSubtasks}/${t.totalSubtasks} subtasks done$subDetail',
        );
      }
    }

    // 7. Bookmarks & Collections queries
    if (lower.contains('bookmark') || lower.contains('collection')) {
      lines.add(
        'Bookmarks Summary: ${snapshot.bookmarksCount} saved bookmarks, ${snapshot.bookmarkCollections.length} collections.',
      );
      if (snapshot.bookmarksByGroupName.isNotEmpty) {
        lines.add(
          'Bookmarks per Mistress: ${snapshot.bookmarksByGroupName.entries.map((e) => '${e.key}: ${e.value}').join('; ')}',
        );
      }
      if (snapshot.bookmarkCollections.isNotEmpty) {
        lines.add(
          'Collections Detail: ${snapshot.bookmarkCollections.map((c) => '${c.name} (${c.count} items)').join('; ')}',
        );
      }
    }

    // 8. Profile / Account / Status / App Settings queries
    if (lower.contains('profile') ||
        lower.contains('account') ||
        lower.contains('email') ||
        lower.contains('username') ||
        lower.contains('who am i') ||
        lower.contains('my name')) {
      lines.add(
        'User Account: Name = ${snapshot.userName}, Username = ${snapshot.userHandle.isNotEmpty ? '@${snapshot.userHandle}' : 'not set'}, Email = ${snapshot.userEmail.isNotEmpty ? snapshot.userEmail : 'not set'}, Mode = ${snapshot.chatEnabled ? 'Phone (Chat + Gallery)' : 'Gallery / Desktop'}',
      );
    }
    if (lower.contains('status') || lower.contains('story') || lower.contains('stories')) {
      lines.add(
        'Statuses: ${snapshot.recentStatusAuthors.length} active status entries${snapshot.recentStatusAuthors.isNotEmpty ? ' by ${snapshot.recentStatusAuthors.join(', ')}' : ''}.',
      );
    }

    if (lines.isEmpty) return '';
    return lines.join('\n');
  }

  static int _findBookmarkCountForGroup(
    GroupModel g,
    Map<String, int> bookmarksByGroupName,
  ) {
    if (bookmarksByGroupName.isEmpty) return 0;
    var total = 0;
    final candidates = {
      g.name.trim().toLowerCase(),
      g.nameWithPosition.trim().toLowerCase(),
    };
    for (final entry in bookmarksByGroupName.entries) {
      final k = entry.key.trim().toLowerCase();
      if (candidates.contains(k) || containsWholeWord(entry.key, g.name)) {
        total += entry.value;
      }
    }
    return total;
  }

  /// Returns `true` when [error] is an offline/rate-limit/transient backend failure
  /// where local app-data solving should step in cleanly.
  static bool canFallbackForError(Object error) {
    if (error is AiAssistantException) {
      if (error.code == 'unauthorized' || error.code == 'auth_required') {
        return false;
      }
      if (error.code == 'rate_limited' ||
          error.code == 'network_error' ||
          error.code == 'timeout' ||
          error.code == 'proxy_not_deployed' ||
          error.code == 'empty_reply' ||
          error.code == 'missing_api_key' ||
          error.code == 'missing_endpoint') {
        return true;
      }
      final status = error.statusCode;
      return status != null && (status == 429 || status >= 500);
    }
    return true;
  }

  /// Resolves app-data, companion-identity, app-guide, or wish-drafting prompts
  /// deterministically from [snapshot] when the cloud model is rate-limited or offline.
  /// Returns `null` for general chitchat unrelated to Worship Chat data.
  static String? tryBuildOfflineReply({
    required AiAppContextSnapshot snapshot,
    required AiCharacterId character,
    required String userQuery,
    DateTime? now,
    String? errorCode,
    String? recentConversationContext,
  }) {
    final trimmed = userQuery.trim();
    if (trimmed.isEmpty) return null;

    final currentTime = now ?? DateTime.now();
    final lower = trimmed.toLowerCase();
    final profile = aiCharacterById(character);
    final wishWindow = WishWindowInfo.forDateTime(currentTime);

    final effectiveSnapshot = (snapshot.userQuery ?? '').trim() == trimmed
        ? snapshot
        : AiAppContextSnapshot(
            userName: snapshot.userName,
            userHandle: snapshot.userHandle,
            userEmail: snapshot.userEmail,
            currentUserUid: snapshot.currentUserUid,
            todayBirthdays: snapshot.todayBirthdays,
            upcomingEvents: snapshot.upcomingEvents,
            allEvents: snapshot.allEvents,
            todos: snapshot.todos,
            subtasksByTodoId: snapshot.subtasksByTodoId,
            groups: snapshot.groups,
            bookmarksCount: snapshot.bookmarksCount,
            bookmarksByGroupName: snapshot.bookmarksByGroupName,
            bookmarkCollections: snapshot.bookmarkCollections,
            directContacts: snapshot.directContacts,
            configuredFamilies: snapshot.configuredFamilies,
            configuredCategories: snapshot.configuredCategories,
            wishedGroupIdsInWindow: snapshot.wishedGroupIdsInWindow,
            recentStatusAuthors: snapshot.recentStatusAuthors,
            chatEnabled: snapshot.chatEnabled,
            activeScreenHint: snapshot.activeScreenHint,
            userQuery: trimmed,
            recentConversationContext:
                recentConversationContext ?? snapshot.recentConversationContext,
            groupLoreById: snapshot.groupLoreById,
          );

    final eventPartition = partitionEvents(
      [
        ...effectiveSnapshot.todayBirthdays,
        ...effectiveSnapshot.upcomingEvents,
        ...effectiveSnapshot.allEvents,
      ],
      DateTime(currentTime.year, currentTime.month, currentTime.day),
    );
    final galleryStats = computeGalleryAnalytics(effectiveSnapshot.groups);
    final matchedGroups = matchGroupsForQuery(
      effectiveSnapshot.groups,
      trimmed,
      recentConversationContext: effectiveSnapshot.recentConversationContext,
    );

    final asksCompanionIdentity = RegExp(
      r'\b(who are you|your name|your queen|your mistress|what are you|your role|tell me about yourself)\b',
    ).hasMatch(lower);
    final asksAppGuide = RegExp(
      r'\b(how do i|how to|what can this app|features|app guide|how does .* work|help me use|queendom system)\b',
    ).hasMatch(lower);
    final asksWishDraft = RegExp(
      r'\b(write|draft|craft|create|compose|generate|make|give me)\b.*\b(wish|wishes|blessing|prayer|devotion|birthday message)\b',
    ).hasMatch(lower);
    final asksOverview = RegExp(
      r'\b(summary|overview|everything|all mistresses|all groups|list mistresses|list groups|app stats|dashboard stats|how many mistresses|how many groups|total mistresses|total groups)\b',
    ).hasMatch(lower);
    final asksCategories = RegExp(
      r'\b(category|categories|configured categories)\b',
    ).hasMatch(lower);

    final exactFacts = buildExactQueryFacts(
      snapshot: effectiveSnapshot,
      now: currentTime,
      eventPartition: eventPartition,
      galleryStats: galleryStats,
      matchedGroups: matchedGroups,
    );

    if (exactFacts.isEmpty &&
        !asksCompanionIdentity &&
        !asksAppGuide &&
        !asksWishDraft &&
        !asksOverview &&
        !asksCategories) {
      return null;
    }

    final intro = switch (character) {
      AiCharacterId.sakura =>
        '${profile.shortName} here for ${profile.mistressQueen} — I pulled the exact details straight from your Worship Chat data:',
      AiCharacterId.hinata =>
        'Um, ${profile.shortName} here for ${profile.mistressQueen}... I checked your Worship Chat records carefully:',
      AiCharacterId.nami =>
        '${profile.shortName} on duty for ${profile.mistressQueen}! The cloud model is busy, so I tallied your exact local records myself:',
      AiCharacterId.makima =>
        'Very well. Here are the exact verified figures from your Worship Chat records for ${profile.mistressQueen}:',
    };

    final reasonNote = errorCode == 'rate_limited'
        ? 'Cloud AI is rate-limited right now — answered instantly from verified local app data.'
        : 'Answered offline from verified Worship Chat data.';

    final sections = <String>[intro];

    if (asksCompanionIdentity) {
      final ownGroups = effectiveSnapshot.groups.where((g) {
        final combined =
            '${g.name} ${g.parentGroupName ?? ''} ${g.queendom ?? ''}'.toLowerCase();
        return profile.groupMatchTerms.any(combined.contains);
      }).toList();
      final ownSummary = ownGroups.isEmpty
          ? 'No separate group cached yet.'
          : ownGroups
              .take(4)
              .map((g) => '${g.nameWithPosition} (${g.galleryCount} photos)')
              .join('; ');
      sections.add(
        'I am **${profile.name}**, **${profile.sanctuaryRole}** inside Worship Chat.\n'
        'Associated sanctuary groups: $ownSummary',
      );
    }

    if (asksWishDraft) {
      final targetName = matchedGroups.isNotEmpty
          ? matchedGroups.first.nameWithPosition
          : (eventPartition.todayBirthdays.isNotEmpty
              ? extractCelebrantDisplay(
                  eventPartition.todayBirthdays.first,
                  effectiveSnapshot.groups,
                )
              : profile.mistressQueen);
      final isBirthdayWish = lower.contains('birthday') ||
          lower.contains('bday') ||
          (eventPartition.todayBirthdays.isNotEmpty &&
              matchedGroups.isEmpty);
      final wishText = isBirthdayWish
          ? 'Happy Birthday, $targetName! May today overflow with devotion, reverence, and endless radiant moments at your feet.'
          : 'Devoted ${wishWindow.title.toLowerCase()} wishes to you, $targetName. My heart and attention stay respectfully anchored in your sanctuary.';
      final actionPayload = jsonEncode({
        'type': 'copy_wish',
        'text': wishText,
      });
      sections.add(
        'Drafted ${isBirthdayWish ? 'Birthday' : wishWindow.title} Wish for **$targetName**:\n'
        '"$wishText"\n\n'
        '<action>$actionPayload</action>',
      );
    }

    if (exactFacts.isNotEmpty) {
      sections.add(exactFacts);
    }

    if (asksCategories && effectiveSnapshot.configuredCategories.isNotEmpty) {
      sections.add(
        'Configured Categories (${effectiveSnapshot.configuredCategories.length}): ${effectiveSnapshot.configuredCategories.join(', ')}',
      );
    }

    if (asksOverview || (asksAppGuide && exactFacts.isEmpty)) {
      if (asksOverview) {
        final primaries = effectiveSnapshot.groups
            .where((g) => !g.isSubGroup)
            .toList()
          ..sort((a, b) => b.galleryCount.compareTo(a.galleryCount));
        sections.add(
          'Complete App Overview:\n'
          '• Groups: ${effectiveSnapshot.groups.length} total (${galleryStats.primaryCount} Mistresses, ${galleryStats.wifeCount} Wives, ${galleryStats.fuckToyCount} Fuck Toys)\n'
          '• Gallery Photos: ${galleryStats.totalPhotos} total (Mistresses: ${galleryStats.primaryPhotos}, Wives: ${galleryStats.wifePhotos}, Fuck Toys: ${galleryStats.fuckToyPhotos})\n'
          '• Today\'s Birthdays: ${eventPartition.todayBirthdays.length} | Upcoming Events: ${eventPartition.upcoming.length}\n'
          '• Tasks: ${effectiveSnapshot.todos.length} | Bookmarks: ${effectiveSnapshot.bookmarksCount} across ${effectiveSnapshot.bookmarkCollections.length} collections\n'
          '• Top Mistresses: ${primaries.take(8).map((g) => '${g.nameWithPosition} (${g.galleryCount} photos)').join(', ')}',
        );
      }
      if (asksAppGuide) {
        sections.add(buildAppKnowledgeGuide());
      }
    }

    sections.add('_($reasonNote)_');
    return sections.join('\n\n');
  }
}
