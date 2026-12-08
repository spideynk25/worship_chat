import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/widgets/ai_chat_bubble_card.dart';
import 'package:worship_chat/common/widgets/custom_snackbar.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';
import 'package:worship_chat/features/assistant/screens/ai_assistant_screen.dart';
import 'package:worship_chat/features/assistant/services/ai_action_parser.dart';
import 'package:worship_chat/features/assistant/services/ai_app_query_solver.dart';
import 'package:worship_chat/features/assistant/services/ai_assistant_service.dart';
import 'package:worship_chat/features/assistant/services/ai_context_service.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_avatar.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_floating_overlay.dart';
import 'package:worship_chat/features/auth/screens/forget_password_screen.dart';
import 'package:worship_chat/features/auth/screens/login_screen.dart';
import 'package:worship_chat/features/auth/screens/register_screen.dart';
import 'package:worship_chat/features/landing/screens/landing_screen.dart';
import 'package:worship_chat/features/dashboard/controller/event_controller.dart';
import 'package:worship_chat/features/settings/screens/settings_screen.dart';
import 'package:worship_chat/models/bookmark_collection_model.dart';
import 'package:worship_chat/models/chat_contact.dart';
import 'package:worship_chat/models/event.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_chat_message_model.dart';
import 'package:worship_chat/models/subtasks.dart';
import 'package:worship_chat/models/todo.dart';
import 'package:worship_chat/router.dart';

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AiAssistantSettings', () {
    test('defaults to openrouter/free model and round-trips JSON', () {
      const defaults = AiAssistantSettings();
      expect(defaults.modelId, kDefaultOpenRouterModel);
      expect(defaults.connectionMode, AiConnectionMode.vercelProxy);
      expect(defaults.uncensoredMode, isTrue);
      expect(defaults.enabled, isTrue);
      expect(defaults.character, AiCharacterId.sakura);

      final custom = defaults.copyWith(
        connectionMode: AiConnectionMode.directOpenRouter,
        apiKey: 'sk-or-test',
        temperature: 1.1,
        uncensoredMode: false,
        enabled: false,
        character: AiCharacterId.makima,
      );
      final decoded = AiAssistantSettings.fromJson(custom.toJson());
      expect(decoded.connectionMode, AiConnectionMode.directOpenRouter);
      expect(decoded.apiKey, 'sk-or-test');
      expect(decoded.temperature, 1.1);
      expect(decoded.uncensoredMode, isFalse);
      expect(decoded.enabled, isFalse);
      expect(decoded.character, AiCharacterId.makima);
    });

    test('recovers safely from null, string-coerced, or malformed persisted JSON', () {
      final dirtyMap = AiAssistantSettings.fromMap({
        'connectionMode': 123,
        'character': null,
        'enabled': null,
        'includeAppContext': 'false',
        'uncensoredMode': 0,
        'temperature': '0.95',
        'vercelBaseUrl': null,
      });
      expect(dirtyMap.enabled, isTrue);
      expect(dirtyMap.includeAppContext, isFalse);
      expect(dirtyMap.uncensoredMode, isFalse);
      expect(dirtyMap.temperature, 0.95);
      expect(dirtyMap.character, AiCharacterId.sakura);
      expect(dirtyMap.connectionMode, AiConnectionMode.vercelProxy);

      final broken = AiAssistantSettings.fromJson('{not valid json');
      expect(broken.enabled, isTrue);
      expect(broken.character, AiCharacterId.sakura);
    });
  });

  group('AiActionParser', () {
    test('parses valid action tags and strips them cleanly from visible text', () {
      const reply = '''
Here is a birthday wish for Queen Pooja.
<action>{"type":"copy_wish","text":"Happy Birthday, Queen Pooja!"}</action>
<action>{"type":"create_todo","title":"Prepare Birthday Reel","description":"Use gold frame"}</action>
<action>{"type":"open_screen","screen":"calendar"}</action>
''';
      final parsed = AiActionParser.parse(reply, messageIdPrefix: 'msg1');
      expect(parsed.visibleText, 'Here is a birthday wish for Queen Pooja.');
      expect(parsed.actions, hasLength(3));
      expect(parsed.actions[0].type, AiActionType.copyWish);
      expect(parsed.actions[1].type, AiActionType.createTodo);
      expect(parsed.actions[1].params['title'], 'Prepare Birthday Reel');
      expect(parsed.actions[2].type, AiActionType.openScreen);
      expect(parsed.actions[2].params['screen'], 'calendar');
    });

    test('ignores invalid screen routes and malformed action tags safely', () {
      const reply = '''
Checking details now.
<action>{"type":"open_screen","screen":"unknown_route"}</action>
<action>{not valid json</action>
<action>{"type":"create_todo","title":"Clean"}
''';
      final parsed = AiActionParser.parse(reply, messageIdPrefix: 'msg2');
      expect(parsed.visibleText, 'Checking details now.');
      expect(parsed.actions, isEmpty);
    });
  });

  group('AiContextService', () {
    test('includes events, todos, Queendom roles, and uncensored directive', () {
      final prompt = AiContextService.buildSystemPrompt(
        settings: const AiAssistantSettings(
          customSystemPrompt: 'Keep replies vivid.',
        ),
        now: DateTime(2026, 12, 4),
        snapshot: AiAppContextSnapshot(
          userName: 'Nandha',
          upcomingEvents: [
            Event(
              id: 'ev1',
              title: "First Born Princess Krithi Shetty's Birthday",
              description: 'Celebration',
              date: DateTime(2026, 12, 5),
              time: const TimeOfDay(hour: 9, minute: 0),
              createdBy: 'Nandha',
              userId: 'u1',
              connectedGroupName: 'First Born Princess Krithi Shetty',
            ),
          ],
          todos: [
            TodoModel(
              id: 't1',
              title: 'Sort bookmarks',
              createdBy: 'u1',
              totalSubtasks: 3,
              completedSubtasks: 1,
            ),
          ],
          groups: [
            GroupModel(
              senderId: 'u1',
              name: 'Pooja',
              groupId: 'g1',
              lastMessage: '',
              groupPic: '',
              membersUid: const ['u1'],
              fcmTokens: const [],
              unseenMessages: const {},
              position: 'Queen',
              queendom: 'Queen Pooja',
            ),
          ],
        ),
      );

      expect(prompt, contains('Sakura Haruno'));
      expect(prompt, contains('Fuck Toy of Queen Anupama'));
      expect(prompt, contains('without unnecessary lecturing'));
      expect(prompt, contains('Keep replies vivid.'));
      expect(prompt, contains('Signed-in user: Nandha'));
      expect(prompt, contains('First Born Princess Krithi Shetty'));
      expect(prompt, contains('Sort bookmarks (1/3 subtasks done)'));
      expect(prompt, contains('Queen Pooja'));
    });

    test('uses Queen Fuck Toy roles and Mistress terminology for all AI companions without external anime canon', () {
      for (final charId in AiCharacterId.values) {
        final profile = aiCharacterById(charId);
        expect(profile.isQueenFuckToy, isTrue);
        expect(profile.mistressQueen, startsWith('Queen '));
        expect(profile.sanctuaryRole, startsWith('Fuck Toy of Queen '));

        final prompt = AiContextService.buildSystemPrompt(
          settings: AiAssistantSettings(character: charId),
          snapshot: const AiAppContextSnapshot(),
        );
        expect(prompt, contains(profile.name));
        expect(prompt, contains(profile.sanctuaryRole));
        expect(prompt, contains(profile.mistressQueen));
        expect(prompt, contains('Queendom mistresses'));
        expect(prompt, isNot(contains('Queendom deities')));
        expect(prompt, isNot(contains('Naruto')));
        expect(prompt, isNot(contains('Konoha')));
        expect(prompt, isNot(contains('One Piece')));
        expect(prompt, isNot(contains('Chainsaw Man')));
        expect(prompt, isNot(contains('Shannaro')));
      }
    });

    test('maps every AI companion to her Queen and injects respective group lore over 25+ groups', () {
      final expectedQueens = <AiCharacterId, String>{
        AiCharacterId.nami: 'Queen Pooja',
        AiCharacterId.hinata: 'Queen Priyanka',
        AiCharacterId.makima: 'Queen Rashmika',
        AiCharacterId.sakura: 'Queen Anupama',
      };

      // Add 20 alphabetical filler groups ("A..." to "A19...") that would have
      // hidden Queen Pooja / Queen Priyanka / Queen Rashmika / Queen Anupama
      // under an old alphabetical .take(10) slice.
      final fillerGroups = List.generate(
        20,
        (i) => GroupModel(
          senderId: 'u1',
          name: 'Aaa Filler Group $i',
          groupId: 'filler_$i',
          lastMessage: '',
          groupPic: '',
          membersUid: const ['u1'],
          fcmTokens: const [],
          unseenMessages: const {},
        ),
      );

      final allGroups = [
        ...fillerGroups,
        GroupModel(
          senderId: 'u1',
          name: 'Pooja',
          groupId: 'g_pooja',
          lastMessage: 'Nami tends the royal treasure logs.',
          groupPic: '',
          membersUid: const ['u1'],
          fcmTokens: const [],
          unseenMessages: const {},
          position: 'Queen',
          queendom: 'Queen Pooja',
          wish: 'All hail Queen Pooja',
        ),
        GroupModel(
          senderId: 'u1',
          name: 'Nami',
          groupId: 'g_nami',
          lastMessage: 'Navigator ready',
          groupPic: '',
          membersUid: const ['u1'],
          fcmTokens: const [],
          unseenMessages: const {},
          isSubGroup: true,
          subGroupType: 'fuckToy',
          parentGroupId: 'g_pooja',
          parentGroupName: 'Queen Pooja',
          queendom: 'Queen Pooja',
          wish: 'Devoted navigator toy of Queen Pooja',
        ),
        GroupModel(
          senderId: 'u1',
          name: 'Hinata',
          groupId: 'g_hinata',
          lastMessage: '',
          groupPic: '',
          membersUid: const ['u1'],
          fcmTokens: const [],
          unseenMessages: const {},
          isSubGroup: true,
          subGroupType: 'fuckToy',
          parentGroupName: 'Queen Priyanka',
          wish: 'Devoted Hyuga toy of Queen Priyanka',
        ),
        GroupModel(
          senderId: 'u1',
          name: 'Makima',
          groupId: 'g_makima',
          lastMessage: '',
          groupPic: '',
          membersUid: const ['u1'],
          fcmTokens: const [],
          unseenMessages: const {},
          isSubGroup: true,
          subGroupType: 'fuckToy',
          parentGroupName: 'Queen Rashmika',
          wish: 'Loyal control devil toy of Queen Rashmika',
        ),
        GroupModel(
          senderId: 'u1',
          name: 'Sakura',
          groupId: 'g_sakura',
          lastMessage: '',
          groupPic: '',
          membersUid: const ['u1'],
          fcmTokens: const [],
          unseenMessages: const {},
          isSubGroup: true,
          subGroupType: 'fuckToy',
          parentGroupName: 'Queen Anupama',
          wish: 'Devoted kunoichi toy of Queen Anupama',
        ),
      ];

      final snapshot = AiAppContextSnapshot(
        groups: allGroups,
        groupLoreById: const {
          'g_nami': [
            '[Pinned] Nami serves Queen Pooja in the Orange Grove Sanctum.',
            'Loves charting every anniversary on the Sea Chart.',
          ],
          'g_pooja': ['[Pinned] Queen Pooja oversees the Golden Court.'],
          'g_hinata': ['[Pinned] Hinata quietly guards Queen Priyanka\'s Pavilion.'],
          'g_makima': ['[Pinned] Makima obeys Queen Rashmika\'s Crimson Hall.'],
          'g_sakura': ['[Pinned] Sakura attends Queen Anupama\'s Blossom Chamber.'],
        },
      );

      for (final entry in expectedQueens.entries) {
        final profile = aiCharacterById(entry.key);
        final prompt = AiContextService.buildSystemPrompt(
          settings: AiAssistantSettings(character: entry.key),
          snapshot: snapshot,
        );
        expect(prompt, contains('Fuck Toy of ${entry.value}'));
        expect(
          prompt,
          contains('Respective Sanctuary & Queen Group Details for ${profile.shortName}'),
        );
        expect(prompt, contains(entry.value));
      }

      final namiPrompt = AiContextService.buildSystemPrompt(
        settings: const AiAssistantSettings(character: AiCharacterId.nami),
        snapshot: snapshot,
      );
      expect(namiPrompt, contains('Orange Grove Sanctum'));
      expect(namiPrompt, contains('Golden Court'));
    });

    test('collectFromRef reads cached Queendom groups and pinned/recent chat lore from Hive', () async {
      final tempHiveDir = Directory.systemTemp.createTempSync('ai_ctx_hive_');
      Hive.init(tempHiveDir.path);
      final groupsBox = await Hive.openBox('groups_cache');
      final messagesBox = await Hive.openBox('messages');

      addTearDown(() async {
        await Hive.close();
        if (tempHiveDir.existsSync()) {
          await tempHiveDir.delete(recursive: true);
        }
      });

      final sakuraGroup = GroupModel(
        senderId: 'u1',
        name: 'Sakura',
        groupId: 'grp_sakura',
        lastMessage: 'At your service, Queen Anupama',
        groupPic: '',
        membersUid: const ['u1'],
        fcmTokens: const [],
        unseenMessages: const {},
        isSubGroup: true,
        subGroupType: 'fuckToy',
        parentGroupName: 'Queen Anupama',
      );
      await groupsBox.put('groups_all_u1', [sakuraGroup.toMap()]);

      GroupChatMessageModel buildMsg({
        required String id,
        required String text,
        String type = 'text',
        bool isDeleted = false,
        bool isPinned = false,
        required int day,
      }) =>
          GroupChatMessageModel(
            senderId: 'u1',
            receiverIds: const [],
            groupId: 'grp_sakura',
            text: text,
            messageType: type,
            timeSent: DateTime(2026, 12, day),
            messageId: id,
            repliedMessage: '',
            repliedTo: '',
            repliedMessageType: '',
            isDeleted: isDeleted,
            isPinned: isPinned,
          );

      await messagesBox.put('grp_sakura', [
        buildMsg(id: 'm0', text: 'Deleted secret note', day: 1, isDeleted: true).toMap(),
        buildMsg(
          id: 'm1',
          text: 'Sakura serves Queen Anupama with healing herbs & loyalty.',
          day: 2,
          isPinned: true,
        ).toMap(),
        buildMsg(
          id: 'm2',
          text: 'https://firebasestorage.googleapis.com/v0/b/test/o/img.jpg',
          type: 'image',
          day: 3,
        ).toMap(),
      ]);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      late AiAppContextSnapshot collected;
      final helperProvider = Provider<AiAppContextSnapshot>((ref) {
        return AiContextService.collectFromRef(ref);
      });
      collected = container.read(helperProvider);

      expect(collected.groups.any((g) => g.groupId == 'grp_sakura'), isTrue);
      expect(
        collected.groupLoreById['grp_sakura'],
        equals(['[Pinned] Sakura serves Queen Anupama with healing herbs & loyalty.']),
      );
    });

    test('accurately highlights today birthdays, wraps recurring dates, and states None today when absent', () {
      final dec6Today = DateTime(2026, 12, 6);
      final promptWithToday = AiContextService.buildSystemPrompt(
        settings: const AiAssistantSettings(),
        now: dec6Today,
        snapshot: AiAppContextSnapshot(
          groups: [
            GroupModel(
              senderId: 'u1',
              name: 'Krithi Shetty',
              groupId: 'g_krithi',
              lastMessage: '',
              groupPic: '',
              membersUid: const ['u1'],
              fcmTokens: const [],
              unseenMessages: const {},
              position: 'First Born Princess',
              queendom: 'Queen Pooja',
              galleryCount: 84,
            ),
          ],
          upcomingEvents: [
            Event(
              id: 'bday_today',
              title: "Krithi Shetty's Birthday",
              description: 'Royal Birthday',
              date: DateTime(2003, 12, 6),
              time: const TimeOfDay(hour: 0, minute: 0),
              isRecurring: true,
              createdBy: 'u1',
              userId: 'u1',
              connectedGroupId: 'g_krithi',
              connectedQueendom: 'Queen Pooja',
            ),
            Event(
              id: 'bday_feb',
              title: "Queen Rashmika's Birthday",
              description: 'Annual celebration',
              date: DateTime(1996, 2, 14),
              time: const TimeOfDay(hour: 0, minute: 0),
              isRecurring: true,
              createdBy: 'u1',
              userId: 'u1',
              connectedQueendom: 'Queen Rashmika',
            ),
            Event(
              id: 'bday_next_week',
              title: "Anupama's Birthday",
              description: 'Upcoming celebration',
              date: DateTime(1996, 12, 12),
              time: const TimeOfDay(hour: 0, minute: 0),
              isRecurring: true,
              createdBy: 'u1',
              userId: 'u1',
              connectedQueendom: 'Queen Anupama',
            ),
          ],
        ),
      );

      expect(promptWithToday, contains('Birthdays TODAY (Dec 6, 2026):'));
      expect(
        promptWithToday,
        contains('First Born Princess Krithi Shetty [Queen Pooja] — Event: "Krithi Shetty\'s Birthday"'),
      );
      expect(promptWithToday, contains('Dec 12 (in 6 days) [Birthday]'));
      expect(promptWithToday, contains('Feb 14 (in 70 days) [Birthday]'));

      final dec7Prompt = AiContextService.buildSystemPrompt(
        settings: const AiAssistantSettings(),
        now: DateTime(2026, 12, 7),
        snapshot: AiAppContextSnapshot(
          upcomingEvents: [
            Event(
              id: 'bday_dec12',
              title: "Anupama's Birthday",
              description: 'Upcoming celebration',
              date: DateTime(1996, 12, 12),
              time: const TimeOfDay(hour: 0, minute: 0),
              isRecurring: true,
              createdBy: 'u1',
              userId: 'u1',
            ),
          ],
        ),
      );
      expect(dec7Prompt, contains('Birthdays TODAY (Dec 7, 2026):\n  * None today.'));
      expect(dec7Prompt, contains('Dec 12 (in 5 days) [Birthday]'));
    });

    test('includes total gallery photos, Queendom counts, bookmarks, custom families, >50 Mistresses, and query-matched Mistress details', () {
      final bulkMistresses = List.generate(
        54,
        (i) => GroupModel(
          senderId: 'u1',
          name: i == 53 ? 'Zara Celestia' : 'Mistress_${i.toString().padLeft(2, '0')}',
          groupId: 'grp_$i',
          lastMessage: '',
          groupPic: '',
          membersUid: const ['u1', 'u2'],
          fcmTokens: const [],
          unseenMessages: const {},
          queendom: i.isEven ? 'Queen Pooja' : 'Queen Rashmika',
          family: i == 53 ? 'Celestia' : null,
          galleryCount: i == 53 ? 127 : 10,
        ),
      );

      final krithiWife = GroupModel(
        senderId: 'u1',
        name: 'Krithi Shetty',
        groupId: 'grp_krithi',
        lastMessage: 'Devoted gallery ready',
        groupPic: '',
        membersUid: const ['u1', 'u2', 'u3'],
        fcmTokens: const [],
        unseenMessages: const {},
        queendom: 'Queen Pooja',
        family: 'Celestia',
        position: 'First Born Princess',
        galleryCount: 84,
      );

      final allGroups = [...bulkMistresses, krithiWife];
      // Total photos = 53 * 10 + 127 + 84 = 741
      final prompt = AiContextService.buildSystemPrompt(
        settings: const AiAssistantSettings(),
        now: DateTime(2026, 12, 6),
        snapshot: AiAppContextSnapshot(
          groups: allGroups,
          bookmarksCount: 19,
          bookmarksByGroupName: const {'Krithi Shetty': 11, 'Zara Celestia': 8},
          userQuery: 'how many photos does Krithi have in gallery?',
          upcomingEvents: [
            Event(
              id: 'ev_k',
              title: "Krithi Shetty's Birthday",
              description: '',
              date: DateTime(2003, 12, 20),
              time: const TimeOfDay(hour: 9, minute: 0),
              isRecurring: true,
              createdBy: 'u1',
              userId: 'u1',
              connectedGroupId: 'grp_krithi',
            ),
          ],
        ),
      );

      expect(prompt, contains('Total Gallery Photos across entire app: 741'));
      expect(prompt, contains('Saved Bookmarks: 19'));
      expect(prompt, contains('Top Bookmarked Mistresses: Krithi Shetty: 11, Zara Celestia: 8'));
      expect(prompt, contains('Custom Families (1): Celestia'));
      expect(prompt, contains('Query-Matched Mistresses (Exact Live Data):'));
      expect(prompt, contains('Gallery Photos: 84'));
      expect(prompt, contains('Members: 3'));
      expect(prompt, contains('Next Birthday: Dec 20 (in 14 days)'));
      expect(prompt, contains('Zara Celestia — 127 photos'));
      expect(prompt, contains('All Mistresses & Groups Directory (55 total, Total Gallery Photos: 741)'));
    });

    test('AiAssistantNotifier forwards userQuery so queried Mistress data enters system prompt', () async {
      final tempHiveDir = Directory.systemTemp.createTempSync('ai_query_hive_');
      Hive.init(tempHiveDir.path);
      final groupsBox = await Hive.openBox('groups_cache');
      addTearDown(() async {
        await Hive.close();
        if (tempHiveDir.existsSync()) {
          await tempHiveDir.delete(recursive: true);
        }
      });

      final targetedGroup = GroupModel(
        senderId: 'u1',
        name: 'Deepika Padukone',
        groupId: 'grp_deepika',
        lastMessage: '',
        groupPic: '',
        membersUid: const ['u1'],
        fcmTokens: const [],
        unseenMessages: const {},
        position: 'Supreme Goddess',
        queendom: 'Queen Rashmika',
        family: 'Celestia',
        galleryCount: 256,
      );
      await groupsBox.put('groups_all_u1', [targetedGroup.toMap()]);

      String? capturedSystemPrompt;
      final dio = Dio();
      dio.httpClientAdapter = _MockAdapter((options) async {
        final data = options.data as Map<String, dynamic>;
        final messages = data['messages'] as List<dynamic>;
        capturedSystemPrompt = messages.first['content'] as String?;
        return ResponseBody.fromString(
          jsonEncode({
            'reply': 'Supreme Goddess Deepika Padukone has 256 photos in her gallery.',
            'model': kDefaultOpenRouterModel,
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final container = ProviderContainer(
        overrides: [
          aiAssistantServiceProvider.overrideWithValue(
            AiAssistantService(
              dio: dio,
              idTokenProvider: () async => 'test-token',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(aiAssistantProvider.notifier)
          .sendMessage('How many photos does Deepika have?');

      expect(capturedSystemPrompt, isNotNull);
      expect(capturedSystemPrompt, contains('Query-Matched Mistresses (Exact Live Data):'));
      expect(
        capturedSystemPrompt,
        contains('Supreme Celestia Goddess Deepika Padukone'),
      );
      expect(capturedSystemPrompt, contains('Gallery Photos: 256'));
      expect(capturedSystemPrompt, contains('Total Gallery Photos across entire app: 256'));
    });

    test('computes A-to-Z pre-verified facts for subtasks, bookmark collections, wish windows, unread chats, contacts, rankings, and month birthdays', () {
      final nowEvening = DateTime(2026, 12, 6, 20, 0); // Evening & Night window
      final pooja = GroupModel(
        senderId: 'u1',
        name: 'Pooja',
        groupId: 'g_pooja',
        lastMessage: 'Blessings tonight',
        groupPic: '',
        membersUid: const ['u1'],
        fcmTokens: const [],
        unseenMessages: const {'u1': true},
        position: 'Queen',
        queendom: 'Queen Pooja',
        galleryCount: 310,
        isRoleplayActive: true,
        roleplayMode: 'manual',
      );
      final krithi = GroupModel(
        senderId: 'u1',
        name: 'Krithi Shetty',
        groupId: 'g_krithi',
        lastMessage: '',
        groupPic: '',
        membersUid: const ['u1'],
        fcmTokens: const [],
        unseenMessages: const {},
        position: 'First Born Princess',
        queendom: 'Queen Pooja',
        family: 'Celestia',
        galleryCount: 84,
      );
      final namiWife = GroupModel(
        senderId: 'u1',
        name: 'Ananya',
        groupId: 'g_wife',
        lastMessage: '',
        groupPic: '',
        membersUid: const ['u1'],
        fcmTokens: const [],
        unseenMessages: const {},
        isSubGroup: true,
        subGroupType: 'wife',
        parentGroupId: 'g_pooja',
        parentGroupName: 'Queen Pooja',
        queendom: 'Queen Pooja',
        galleryCount: 0,
      );

      final snapshot = AiAppContextSnapshot(
        userName: 'Nandha',
        userHandle: 'nandha_devotee',
        userEmail: 'nandha@example.com',
        currentUserUid: 'u1',
        groups: [pooja, krithi, namiWife],
        todos: [
          TodoModel(
            id: 't1',
            title: 'Festival Prep',
            createdBy: 'u1',
            totalSubtasks: 2,
            completedSubtasks: 1,
          ),
        ],
        subtasksByTodoId: {
          't1': [
            SubtaskModel(
              id: 's1',
              title: 'Buy flowers',
              completed: true,
              parentTaskId: 't1',
            ),
            SubtaskModel(
              id: 's2',
              title: 'Prepare lamp',
              completed: false,
              parentTaskId: 't1',
            ),
          ],
        },
        bookmarksCount: 15,
        bookmarksByGroupName: const {'Queen Pooja': 10, 'Krithi Shetty': 5},
        bookmarkCollections: [
          BookmarkCollectionModel(
            id: 'c1',
            userId: 'u1',
            name: 'Golden Favorites',
            bookmarkIds: const ['b1', 'b2', 'b3'],
            createdAt: DateTime(2026, 12, 1),
            updatedAt: DateTime(2026, 12, 6),
          ),
        ],
        directContacts: [
          ChatContact(
            name: 'Aria',
            profilePic: '',
            uid: 'u2',
            timeSent: DateTime(2026, 12, 6, 19, 30),
            lastMessage: 'See you soon',
            fcmToken: '',
            unseenCount: true,
            chatBackgroundUrl: '',
          ),
        ],
        configuredFamilies: const ['Aura', 'Celestia'],
        wishedGroupIdsInWindow: const {},
        allEvents: [
          Event(
            id: 'e1',
            title: "Krithi Shetty's Birthday",
            description: '',
            date: DateTime(2003, 12, 20),
            time: const TimeOfDay(hour: 9, minute: 0),
            isRecurring: true,
            createdBy: 'u1',
            userId: 'u1',
            connectedGroupId: 'g_krithi',
          ),
        ],
        userQuery:
            'Which mistresses have most or zero photos, pending wishes in window, subtasks, bookmarks, unread chats, and birthdays in December?',
      );

      final prompt = AiContextService.buildSystemPrompt(
        settings: const AiAssistantSettings(),
        snapshot: snapshot,
        now: nowEvening,
      );

      expect(prompt, contains('[EXACT PRE-COMPUTED FACTS FOR CURRENT QUESTION]:'));
      expect(prompt, contains('#1 Queen Pooja: 310 photos'));
      expect(prompt, contains('Groups with 0 photos (1): Wife of Queen Pooja - Ananya'));
      expect(prompt, contains('Evening & Night Celestial Devotion'));
      expect(
        prompt,
        contains('Pending = 1 -> First Born Celestia Princess Krithi Shetty'),
      );
      expect(prompt, contains('Task "Festival Prep": 1/2 subtasks done -> Subtasks: [✓] Buy flowers, [ ] Prepare lamp'));
      expect(prompt, contains('Collections Detail: Golden Favorites (3 items)'));
      expect(prompt, contains('Unread Group Chats (1): Queen Pooja'));
      expect(prompt, contains('Direct 1-to-1 Contacts (1 total, 1 unread): Aria [UNREAD]'));
      expect(prompt, contains('All Birthdays & Events in December (1): Dec 20: Krithi Shetty\'s Birthday'));
      expect(prompt, contains('Username handle: @nandha_devotee'));
    });

    test('resolves multi-turn follow-up pronouns and clamps temperature for factual data queries', () async {
      final tempHiveDir = Directory.systemTemp.createTempSync('ai_followup_hive_');
      Hive.init(tempHiveDir.path);
      final groupsBox = await Hive.openBox('groups_cache');
      addTearDown(() async {
        await Hive.close();
        if (tempHiveDir.existsSync()) {
          await tempHiveDir.delete(recursive: true);
        }
      });

      final krithiGroup = GroupModel(
        senderId: 'u1',
        name: 'Krithi Shetty',
        groupId: 'grp_krithi_follow',
        lastMessage: '',
        groupPic: '',
        membersUid: const ['u1'],
        fcmTokens: const [],
        unseenMessages: const {},
        position: 'First Born Princess',
        queendom: 'Queen Pooja',
        galleryCount: 92,
      );
      await groupsBox.put('groups_all_u1', [krithiGroup.toMap()]);

      final capturedPrompts = <String?>[];
      final capturedTemps = <double?>[];
      final dio = Dio();
      dio.httpClientAdapter = _MockAdapter((options) async {
        final data = options.data as Map<String, dynamic>;
        final messages = data['messages'] as List<dynamic>;
        capturedPrompts.add(messages.first['content'] as String?);
        capturedTemps.add((data['temperature'] as num?)?.toDouble());
        return ResponseBody.fromString(
          jsonEncode({
            'reply': 'First Born Princess Krithi Shetty has 92 photos.',
            'model': kDefaultOpenRouterModel,
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final container = ProviderContainer(
        overrides: [
          aiAssistantServiceProvider.overrideWithValue(
            AiAssistantService(
              dio: dio,
              idTokenProvider: () async => 'test-token',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Turn 1 mentions Krithi; Turn 2 asks with a pronoun ("she").
      await container
          .read(aiAssistantProvider.notifier)
          .sendMessage('Tell me about Krithi.');
      await container
          .read(aiAssistantProvider.notifier)
          .sendMessage('How many photos does she have?');

      expect(capturedPrompts, hasLength(2));
      expect(capturedPrompts[1], contains('First Born Princess Krithi Shetty'));
      expect(capturedPrompts[1], contains('EXACT galleryCount = 92 photos'));
      expect(AiAppQuerySolver.isFactualDataQuery('How many photos does she have?'), isTrue);
      expect(capturedTemps[1], 0.15);
    });
  });

  group('AiAssistantService', () {
    test('calls Vercel proxy /ai/chat with Firebase token and parses reply', () async {
      late RequestOptions captured;
      final dio = Dio();
      dio.httpClientAdapter = _MockAdapter((options) async {
        captured = options;
        return ResponseBody.fromString(
          jsonEncode({
            'reply': 'Hail Queen Pooja! Here is your summary.',
            'model': kDefaultOpenRouterModel,
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final service = AiAssistantService(
        dio: dio,
        idTokenProvider: () async => 'firebase-id-token',
      );

      final result = await service.sendChatCompletion(
        settings: const AiAssistantSettings(),
        systemPrompt: 'System',
        history: [
          AiChatMessage(
            id: '1',
            role: 'user',
            content: 'Summary please',
            createdAt: DateTime(2026, 12, 4),
          ),
        ],
      );

      expect(captured.uri.toString(), '$kDefaultVercelBackendUrl/ai/chat');
      expect(captured.headers['Authorization'], 'Bearer firebase-id-token');
      expect(result.reply, 'Hail Queen Pooja! Here is your summary.');
      expect(result.model, kDefaultOpenRouterModel);
    });

    test('calls OpenRouter directly when directOpenRouter mode selected', () async {
      late RequestOptions captured;
      final dio = Dio();
      dio.httpClientAdapter = _MockAdapter((options) async {
        captured = options;
        return ResponseBody.fromString(
          jsonEncode({
            'model': kDefaultOpenRouterModel,
            'choices': [
              {
                'message': {'content': 'Direct OpenRouter reply!'},
              },
            ],
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final service = AiAssistantService(dio: dio);
      final result = await service.sendChatCompletion(
        settings: const AiAssistantSettings(
          connectionMode: AiConnectionMode.directOpenRouter,
          apiKey: 'sk-or-direct',
        ),
        systemPrompt: 'System',
        history: [
          AiChatMessage(
            id: '1',
            role: 'user',
            content: 'Hello',
            createdAt: DateTime(2026, 12, 4),
          ),
        ],
      );

      expect(captured.uri.toString(), kDefaultOpenRouterChatUrl);
      expect(captured.headers['Authorization'], 'Bearer sk-or-direct');
      expect(result.reply, 'Direct OpenRouter reply!');
    });

    test('maps 429 rate limit to clear actionable message', () async {
      final dio = Dio();
      dio.httpClientAdapter = _MockAdapter((options) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return ResponseBody.fromString(
          jsonEncode({'code': 'rate_limited'}),
          429,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final service = AiAssistantService(
        dio: dio,
        idTokenProvider: () async => 'token',
      );

      expect(
        () => service.sendChatCompletion(
          settings: const AiAssistantSettings(),
          systemPrompt: 'System',
          history: [
            AiChatMessage(
              id: '1',
              role: 'user',
              content: 'Hello',
              createdAt: DateTime(2026, 12, 4),
            ),
          ],
        ),
        throwsA(
          isA<AiAssistantException>().having(
            (e) => e.statusCode,
            'statusCode',
            429,
          ),
        ),
      );
    });
  });

  group('AiAssistant UI Widgets', () {
    testWidgets('AiAssistantScreen sends prompt and runs copy_wish action card',
        (tester) async {
      final dio = Dio();
      dio.httpClientAdapter = _MockAdapter((options) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return ResponseBody.fromString(
          jsonEncode({
            'reply':
                'Crafted wish ready!\n<action>{"type":"copy_wish","text":"Long live Queen Pooja!"}</action>',
            'model': kDefaultOpenRouterModel,
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      String? copiedClipboard;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedClipboard =
              (call.arguments as Map<dynamic, dynamic>)['text'] as String?;
        }
        return null;
      });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            aiAssistantServiceProvider.overrideWithValue(
              AiAssistantService(
                dio: dio,
                idTokenProvider: () async => 'test-token',
              ),
            ),
          ],
          child: const MaterialApp(
            home: AiAssistantScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Sakura Haruno'), findsWidgets);
      expect(find.byType(AiCompanionAvatar), findsWidgets);
      expect(find.text('Daily briefing'), findsOneWidget);
      // Zero user-facing configuration UI
      expect(find.byIcon(Icons.tune_rounded), findsNothing);
      expect(find.textContaining('OpenRouter'), findsNothing);

      await tester.enterText(find.byType(TextField), 'Write a short wish');
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));

      // Animated wave typing indicator renders without traditional circular spinner.
      expect(find.byKey(const Key('ai_typing_wave_indicator')), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Devotedly thinking...'), findsWidgets);

      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byKey(const Key('ai_typing_wave_indicator')), findsNothing);
      expect(find.text('Crafted wish ready!'), findsOneWidget);
      expect(find.text('Copy crafted wish'), findsOneWidget);
      expect(find.byType(AiCompanionMiniAvatar), findsWidgets);

      await tester.ensureVisible(find.text('Confirm'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('Confirm'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(copiedClipboard, 'Long live Queen Pooja!');
      expect(find.text('Done ✓'), findsOneWidget);

      // Tapping Sakura's digital avatar cycles her interactive reaction line.
      expect(
        find.text('Queen Anupama\'s sanctuary and all your schedules are on my mind!'),
        findsOneWidget,
      );
      await tester.tap(find.byType(AiCompanionAvatar).first);
      await tester.pump();
      expect(
        find.text(
          'Need a royal birthday wish or a quick chat? I\'m right here!',
        ),
        findsOneWidget,
      );

      // Cancel pending mood timer cleanly before teardown.
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets(
        'AiCompanionFloatingOverlay gives live quick chat over screens, expands to full screen, and toggles off in Settings',
        (tester) async {
      AiCompanionOverlayController.instance.resetForTests();

      String? capturedPrompt;
      final dio = Dio();
      dio.httpClientAdapter = _MockAdapter((options) async {
        final data = options.data as Map<String, dynamic>;
        final messages = data['messages'] as List<dynamic>;
        capturedPrompt = messages.first['content'] as String?;
        return ResponseBody.fromString(
          jsonEncode({
            'reply': 'I am right here helping you in Settings.',
            'model': kDefaultOpenRouterModel,
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            aiAssistantServiceProvider.overrideWithValue(
              AiAssistantService(
                dio: dio,
                idTokenProvider: () async => 'test-token',
              ),
            ),
          ],
          child: MaterialApp(
            navigatorKey: navKey,
            navigatorObservers: [AiCompanionRouteObserver()],
            initialRoute: SettingsScreen.routeName,
            routes: {
              SettingsScreen.routeName: (_) => const SettingsScreen(),
              AiAssistantScreen.routeName: (_) => const AiAssistantScreen(),
            },
            builder: (context, child) => AiCompanionFloatingOverlay(
              navigatorKey: navKey,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      // Floating Sakura avatar is visible directly over the current screen.
      final floatingAvatar =
          find.byKey(const Key('ai_floating_avatar_button'));
      expect(floatingAvatar, findsOneWidget);

      // Tap floating avatar -> expands real-time quick panel without leaving Settings.
      await tester.tap(floatingAvatar);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('LIVE'), findsOneWidget);
      expect(find.text('Helping on Settings'), findsOneWidget);
      expect(find.text('Ask Sakura right here...'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Help me right here');
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(
        find.text('I am right here helping you in Settings.'),
        findsOneWidget,
      );
      expect(capturedPrompt, contains('Fuck Toy of Queen Anupama'));

      // Minimize back to the floating avatar, drag it across screen, and re-open.
      await tester.tap(find.byTooltip('Minimize floating avatar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(floatingAvatar, findsOneWidget);
      expect(find.text('LIVE'), findsNothing);

      final beforeDragCenter = tester.getCenter(floatingAvatar);
      await tester.drag(floatingAvatar, const Offset(-500, -120));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final afterDragCenter = tester.getCenter(floatingAvatar);
      expect(afterDragCenter.dx, lessThan(beforeDragCenter.dx));

      await tester.tap(floatingAvatar);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('LIVE'), findsOneWidget);

      // Expand into full-screen chat -> floating dock hides automatically on /ai-assistant.
      await tester.tap(find.byTooltip('Open full screen'));
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(AiAssistantScreen), findsOneWidget);
      expect(floatingAvatar, findsNothing);

      // Return to SettingsScreen -> floating avatar reappears cleanly after pop finishes.
      navKey.currentState!.pop();
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(floatingAvatar, findsOneWidget);

      // Toggle AI OFF in Settings -> floating avatar and full-chat link disappear.
      final aiSwitch = find.byKey(const Key('ai_companion_toggle_switch'));
      await tester.ensureVisible(aiSwitch);
      await tester.tap(aiSwitch);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(floatingAvatar, findsNothing);
      expect(find.text('Open Full Chat with Sakura'), findsNothing);
      expect(
        find.text('Off — floating avatar & AI shortcuts are hidden'),
        findsOneWidget,
      );

      // Toggle AI back ON -> floating avatar immediately returns.
      await tester.tap(aiSwitch);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(floatingAvatar, findsOneWidget);
      expect(find.text('Open Full Chat with Sakura'), findsOneWidget);

      // All 4 character options are selectable in Settings; switching to Makima
      // updates Settings, the floating avatar UI, and the active AI persona.
      expect(
        find.byKey(const Key('ai_character_option_sakura')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('ai_character_option_hinata')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('ai_character_option_nami')),
        findsOneWidget,
      );
      final makimaOption =
          find.byKey(const Key('ai_character_option_makima'));
      expect(makimaOption, findsOneWidget);

      await tester.ensureVisible(makimaOption);
      await tester.pump();
      await tester.tap(makimaOption);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Makima AI'), findsOneWidget);
      expect(find.text('Open Full Chat with Makima'), findsOneWidget);

      // Opening the floating avatar now chats with Makima using a fresh thread.
      await tester.tap(floatingAvatar);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Ask Makima right here...'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Good evening Makima');
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(capturedPrompt, contains('Makima'));
      expect(capturedPrompt, contains('Fuck Toy of Queen Rashmika'));
    });

    testWidgets(
        'AiCompanionFloatingOverlay stays wherever dropped (no edge snapping) and restores position',
        (tester) async {
      AiCompanionOverlayController.instance.resetForTests();

      Widget buildOverlayApp() {
        return ProviderScope(
          child: MaterialApp(
            home: const Scaffold(body: SizedBox.expand()),
            builder: (context, child) => AiCompanionFloatingOverlay(
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildOverlayApp());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      final floatingAvatar =
          find.byKey(const Key('ai_floating_avatar_button'));
      final initialCenter = tester.getCenter(floatingAvatar);

      // Drag 250px left & 160px up into the interior of the viewport.
      await tester.drag(floatingAvatar, const Offset(-250, -160));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      final settledCenter = tester.getCenter(floatingAvatar);
      // Stays near the exact drop location instead of snapping to left/right edge.
      expect(settledCenter.dx, closeTo(initialCenter.dx - 250, 28));
      expect(settledCenter.dy, closeTo(initialCenter.dy - 160, 28));
      expect(settledCenter.dx, greaterThan(80));
      expect(settledCenter.dx, lessThan(initialCenter.dx - 100));

      // Re-mount overlay cleanly (simulating app restart): restores saved position.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(buildOverlayApp());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final restoredCenter = tester.getCenter(floatingAvatar);
      expect(restoredCenter.dx, closeTo(settledCenter.dx, 2));
      expect(restoredCenter.dy, closeTo(settledCenter.dy, 2));
    });

    testWidgets(
        'AiCompanionOverlayController.setBootGateActive inside initState never throws markNeedsBuild during build',
        (tester) async {
      AiCompanionOverlayController.instance.resetForTests();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            builder: (context, child) => AiCompanionFloatingOverlay(
              child: child ?? const SizedBox.shrink(),
            ),
            home: _BootGateInitTestWidget(
              onInit: () {
                AiCompanionOverlayController.instance.setBootGateActive(true);
              },
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'AiCompanionFloatingOverlay hides when AiAssistantScreen opens via app generateRoute and restores on pop',
        (tester) async {
      AiCompanionOverlayController.instance.resetForTests();
      final navKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            navigatorKey: navKey,
            navigatorObservers: [AiCompanionRouteObserver()],
            onGenerateRoute: generateRoute,
            builder: (context, child) => AiCompanionFloatingOverlay(
              navigatorKey: navKey,
              child: child ?? const SizedBox.shrink(),
            ),
            home: const Scaffold(body: SizedBox.expand()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      final floatingAvatar =
          find.byKey(const Key('ai_floating_avatar_button'));
      expect(floatingAvatar, findsOneWidget);

      navKey.currentState!.pushNamed(AiAssistantScreen.routeName);
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(AiAssistantScreen), findsOneWidget);
      expect(AiCompanionOverlayController.instance.hideForRoute.value, isTrue);
      expect(AiCompanionOverlayController.instance.aiScreenOpen.value, isTrue);
      expect(floatingAvatar, findsNothing);

      navKey.currentState!.pop();
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(AiAssistantScreen), findsNothing);
      expect(AiCompanionOverlayController.instance.hideForRoute.value, isFalse);
      expect(AiCompanionOverlayController.instance.aiScreenOpen.value, isFalse);
      expect(floatingAvatar, findsOneWidget);
    });

    testWidgets(
        'AiCompanionFloatingOverlay hides when AiAssistantScreen opens via unnamed MaterialPageRoute without route observer',
        (tester) async {
      AiCompanionOverlayController.instance.resetForTests();
      final navKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            navigatorKey: navKey,
            builder: (context, child) => AiCompanionFloatingOverlay(
              navigatorKey: navKey,
              child: child ?? const SizedBox.shrink(),
            ),
            home: const Scaffold(body: SizedBox.expand()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      final floatingAvatar =
          find.byKey(const Key('ai_floating_avatar_button'));
      expect(floatingAvatar, findsOneWidget);

      navKey.currentState!.push(
        MaterialPageRoute(builder: (_) => const AiAssistantScreen()),
      );
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(AiAssistantScreen), findsOneWidget);
      expect(floatingAvatar, findsNothing);

      navKey.currentState!.pop();
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(AiAssistantScreen), findsNothing);
      expect(floatingAvatar, findsOneWidget);
    });

    testWidgets(
        'AiAssistantScreen and floating quick chat open at bottom showing most recent messages first',
        (tester) async {
      AiCompanionOverlayController.instance.resetForTests();

      final storedHistory = List.generate(
        25,
        (i) => AiChatMessage(
          id: 'hist_$i',
          role: i.isEven ? 'user' : 'assistant',
          content: 'Sakura message #$i — devotional history item $i',
          createdAt: DateTime(2026, 1, 1, 9, i),
        ).toMap(),
      );
      SharedPreferences.setMockInitialValues({
        'worship_ai_assistant_messages_v1': jsonEncode(storedHistory),
      });

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: AiAssistantScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Latest message renders immediately at bottom while oldest stays scrolled above.
      final latestFinder =
          find.text('Sakura message #24 — devotional history item 24');
      final prevFinder =
          find.text('Sakura message #23 — devotional history item 23');
      final oldestFinder =
          find.text('Sakura message #0 — devotional history item 0');

      expect(latestFinder, findsOneWidget);
      expect(prevFinder, findsOneWidget);
      expect(oldestFinder, findsNothing);
      expect(
        tester.getTopLeft(latestFinder).dy,
        greaterThan(tester.getTopLeft(prevFinder).dy),
      );

      // Verify quick-assist floating panel also opens at the bottom latest message.
      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            navigatorKey: navKey,
            builder: (context, child) => AiCompanionFloatingOverlay(
              navigatorKey: navKey,
              child: child ?? const SizedBox.shrink(),
            ),
            home: const Scaffold(body: SizedBox.expand()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      await tester.tap(find.byKey(const Key('ai_floating_avatar_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(latestFinder, findsOneWidget);
      expect(oldestFinder, findsNothing);
    });
  });

  group('Offline & Rate-Limit App Solver Fallback', () {
    test('answers factual app queries immediately from local data on 429 rate_limited',
        () async {
      final tempHiveDir = Directory.systemTemp.createTempSync('ai_offline_hive_');
      Hive.init(tempHiveDir.path);
      final groupsBox = await Hive.openBox('groups_cache');
      addTearDown(() async {
        await Hive.close();
        if (tempHiveDir.existsSync()) {
          await tempHiveDir.delete(recursive: true);
        }
      });

      final now = DateTime.now();
      final deepika = GroupModel(
        senderId: 'u1',
        name: 'Deepika Padukone',
        groupId: 'grp_deepika_offline',
        lastMessage: '',
        groupPic: '',
        membersUid: const ['u1'],
        fcmTokens: const [],
        unseenMessages: const {},
        position: 'Supreme Goddess',
        queendom: 'Queen Rashmika',
        family: 'Celestia',
        galleryCount: 256,
      );
      await groupsBox.put('groups_all_u1', [deepika.toMap()]);

      final events = [
        Event(
          id: 'ev_bday_today',
          title: "Deepika Padukone's Birthday",
          description: 'Celebrate today',
          date: DateTime(2000, now.month, now.day),
          time: const TimeOfDay(hour: 9, minute: 0),
          createdBy: 'u1',
          userId: 'u1',
          isRecurring: true,
          connectedGroupId: 'grp_deepika_offline',
          connectedGroupName: 'Deepika Padukone',
        ),
      ];

      final dio = Dio();
      dio.httpClientAdapter = _MockAdapter((options) async {
        return ResponseBody.fromString(
          jsonEncode({'code': 'rate_limited'}),
          429,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final container = ProviderContainer(
        overrides: [
          aiAssistantServiceProvider.overrideWithValue(
            AiAssistantService(
              dio: dio,
              idTokenProvider: () async => 'test-token',
            ),
          ),
          eventControllerProvider.overrideWith(
            () => _FakeEventController(events),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(aiAssistantProvider.notifier).sendMessage(
            'Whose birthday is today and how many photos does Deepika Padukone have?',
          );

      final chatState = container.read(aiAssistantProvider);
      expect(chatState.messages.length, 2);
      final reply = chatState.messages.last;
      expect(reply.isError, isFalse);
      expect(reply.modelUsed, 'offline-app-solver');
      expect(reply.content, contains('256'));
      expect(reply.content, contains('Deepika Padukone'));
      expect(reply.content, contains('rate-limited'));
    });

    test('crafts copyable wish action offline during network failure and errors cleanly on non-app chat',
        () async {
      final tempHiveDir = Directory.systemTemp.createTempSync('ai_wish_offline_');
      Hive.init(tempHiveDir.path);
      await Hive.openBox('groups_cache');
      addTearDown(() async {
        await Hive.close();
        if (tempHiveDir.existsSync()) {
          await tempHiveDir.delete(recursive: true);
        }
      });

      final dio = Dio();
      dio.httpClientAdapter = _MockAdapter((options) async {
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'Offline device',
        );
      });

      final container = ProviderContainer(
        overrides: [
          aiAssistantServiceProvider.overrideWithValue(
            AiAssistantService(
              dio: dio,
              idTokenProvider: () async => 'test-token',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(aiAssistantSettingsProvider.notifier)
          .setCharacter(AiCharacterId.makima);

      // 1) Wish prompt + companion question succeeds offline with copy_wish card
      await container.read(aiAssistantProvider.notifier).sendMessage(
            'Who are you and write a birthday wish for Queen Rashmika',
          );

      var state = container.read(aiAssistantProvider);
      expect(state.messages.length, 2);
      final wishReply = state.messages.last;
      expect(wishReply.isError, isFalse);
      expect(wishReply.modelUsed, 'offline-app-solver');
      expect(wishReply.content, contains('Fuck Toy of Queen Rashmika'));
      expect(wishReply.proposedActions.length, 1);
      expect(wishReply.proposedActions.first.type, AiActionType.copyWish);
      expect(
        wishReply.proposedActions.first.params['text'],
        contains('Queen Rashmika'),
      );

      // 2) Unrelated chitchat still surfaces network error honestly
      await container
          .read(aiAssistantProvider.notifier)
          .sendMessage('Compose an original sci-fi sonnet about Saturn rings');

      state = container.read(aiAssistantProvider);
      expect(state.messages.length, 4);
      final chitchatErr = state.messages.last;
      expect(chitchatErr.isError, isTrue);
      expect(chitchatErr.modelUsed, isNull);
    });

    testWidgets(
      'AI floating overlay, route, and snackbars stay locked on Login, Sign Up, Forgot Password, and Landing until authentication succeeds',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          AiLiveTaskController.instance.resetForTests();
          AiCompanionOverlayController.instance.resetForTests();
        });

        // 1. Unauthenticated startup state hides AI overlay and blocks AiAssistantScreen route
        AiCompanionOverlayController.instance.resetForTests();
        AiLiveTaskController.instance.setAuthenticated(false);

        final navKey = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('auth_login_gate'),
            child: MaterialApp(
              navigatorKey: navKey,
              navigatorObservers: [AiCompanionRouteObserver()],
              onGenerateRoute: generateRoute,
              builder: (context, child) => AiCompanionFloatingOverlay(
                navigatorKey: navKey,
                child: child ?? const SizedBox.shrink(),
              ),
              home: const LoginScreen(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byKey(const Key('ai_floating_avatar_button')), findsNothing);

        // Auth-screen error snackbars use plain non-AI styling (no companion avatar).
        final loginCtx = tester.element(find.byType(LoginScreen));
        AppSnackBar.error(loginCtx, 'Invalid credentials');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byType(AiBubbleProfileAvatar), findsNothing);
        expect(find.text('Invalid credentials'), findsOneWidget);

        // Directly requesting /ai-assistant while unauthenticated redirects to LoginScreen.
        navKey.currentState!.pushNamed(AiAssistantScreen.routeName);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(AiAssistantScreen), findsNothing);
        expect(find.byType(LoginScreen), findsWidgets);

        // 2. Navigating to Sign Up / Forgot Password / Landing via unnamed routes keeps AI hidden.
        for (final screen in const [
          RegisterScreen(),
          ForgetPasswordScreen(),
          LandingScreen(),
        ]) {
          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey('auth_${screen.runtimeType}'),
              child: MaterialApp(
                builder: (context, child) => AiCompanionFloatingOverlay(
                  child: child ?? const SizedBox.shrink(),
                ),
                home: screen,
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          expect(
            find.byKey(const Key('ai_floating_avatar_button')),
            findsNothing,
          );
        }

        // 3. Once authentication succeeds on an authenticated home screen, AI unlocks.
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('auth_home_unlocked'),
            child: MaterialApp(
              navigatorKey: navKey,
              navigatorObservers: [AiCompanionRouteObserver()],
              onGenerateRoute: generateRoute,
              builder: (context, child) => AiCompanionFloatingOverlay(
                navigatorKey: navKey,
                child: child ?? const SizedBox.shrink(),
              ),
              home: const Scaffold(body: Center(child: Text('Authenticated Home'))),
            ),
          ),
        );
        AiLiveTaskController.instance.setAuthenticated(true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          find.byKey(const Key('ai_floating_avatar_button')),
          findsOneWidget,
        );

        navKey.currentState!.pushNamed(AiAssistantScreen.routeName);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(AiAssistantScreen), findsOneWidget);
      },
    );
  });
}

class _FakeEventController extends EventController {
  final List<Event> initialEvents;

  _FakeEventController(this.initialEvents);

  @override
  EventState build() => EventState(
        events: {DateTime(2026, 12, 6): initialEvents},
      );
}

class _BootGateInitTestWidget extends StatefulWidget {
  final VoidCallback onInit;
  const _BootGateInitTestWidget({required this.onInit});

  @override
  State<_BootGateInitTestWidget> createState() =>
      _BootGateInitTestWidgetState();
}

class _BootGateInitTestWidgetState extends State<_BootGateInitTestWidget> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: SizedBox.expand());
  }
}
