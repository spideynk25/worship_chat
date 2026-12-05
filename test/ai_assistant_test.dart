import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';
import 'package:worship_chat/features/assistant/screens/ai_assistant_screen.dart';
import 'package:worship_chat/features/assistant/services/ai_action_parser.dart';
import 'package:worship_chat/features/assistant/services/ai_assistant_service.dart';
import 'package:worship_chat/features/assistant/services/ai_context_service.dart';
import 'package:worship_chat/features/assistant/widgets/sakura_digital_avatar.dart';
import 'package:worship_chat/features/assistant/widgets/sakura_floating_overlay.dart';
import 'package:worship_chat/features/settings/screens/settings_screen.dart';
import 'package:worship_chat/models/event.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_chat_message_model.dart';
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
      expect(find.byType(SakuraDigitalAvatar), findsWidgets);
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
      expect(find.byType(SakuraMiniAvatar), findsWidgets);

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
      await tester.tap(find.byType(SakuraDigitalAvatar).first);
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
        'SakuraFloatingOverlay gives live quick chat over screens, expands to full screen, and toggles off in Settings',
        (tester) async {
      SakuraOverlayController.instance.resetForTests();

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
            navigatorObservers: [SakuraRouteObserver()],
            initialRoute: SettingsScreen.routeName,
            routes: {
              SettingsScreen.routeName: (_) => const SettingsScreen(),
              AiAssistantScreen.routeName: (_) => const AiAssistantScreen(),
            },
            builder: (context, child) => SakuraFloatingOverlay(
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
          find.byKey(const Key('sakura_floating_avatar_button'));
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
      final aiSwitch = find.byKey(const Key('sakura_ai_toggle_switch'));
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
        'SakuraFloatingOverlay stays wherever dropped (no edge snapping) and restores position',
        (tester) async {
      SakuraOverlayController.instance.resetForTests();

      Widget buildOverlayApp() {
        return ProviderScope(
          child: MaterialApp(
            home: const Scaffold(body: SizedBox.expand()),
            builder: (context, child) => SakuraFloatingOverlay(
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildOverlayApp());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      final floatingAvatar =
          find.byKey(const Key('sakura_floating_avatar_button'));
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
        'SakuraOverlayController.setBootGateActive inside initState never throws markNeedsBuild during build',
        (tester) async {
      SakuraOverlayController.instance.resetForTests();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            builder: (context, child) => SakuraFloatingOverlay(
              child: child ?? const SizedBox.shrink(),
            ),
            home: _BootGateInitTestWidget(
              onInit: () {
                SakuraOverlayController.instance.setBootGateActive(true);
              },
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'SakuraFloatingOverlay hides when AiAssistantScreen opens via app generateRoute and restores on pop',
        (tester) async {
      SakuraOverlayController.instance.resetForTests();
      final navKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            navigatorKey: navKey,
            navigatorObservers: [SakuraRouteObserver()],
            onGenerateRoute: generateRoute,
            builder: (context, child) => SakuraFloatingOverlay(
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
          find.byKey(const Key('sakura_floating_avatar_button'));
      expect(floatingAvatar, findsOneWidget);

      navKey.currentState!.pushNamed(AiAssistantScreen.routeName);
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(AiAssistantScreen), findsOneWidget);
      expect(SakuraOverlayController.instance.hideForRoute.value, isTrue);
      expect(SakuraOverlayController.instance.aiScreenOpen.value, isTrue);
      expect(floatingAvatar, findsNothing);

      navKey.currentState!.pop();
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(AiAssistantScreen), findsNothing);
      expect(SakuraOverlayController.instance.hideForRoute.value, isFalse);
      expect(SakuraOverlayController.instance.aiScreenOpen.value, isFalse);
      expect(floatingAvatar, findsOneWidget);
    });

    testWidgets(
        'SakuraFloatingOverlay hides when AiAssistantScreen opens via unnamed MaterialPageRoute without route observer',
        (tester) async {
      SakuraOverlayController.instance.resetForTests();
      final navKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            navigatorKey: navKey,
            builder: (context, child) => SakuraFloatingOverlay(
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
          find.byKey(const Key('sakura_floating_avatar_button'));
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
      SakuraOverlayController.instance.resetForTests();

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
            builder: (context, child) => SakuraFloatingOverlay(
              navigatorKey: navKey,
              child: child ?? const SizedBox.shrink(),
            ),
            home: const Scaffold(body: SizedBox.expand()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      await tester.tap(find.byKey(const Key('sakura_floating_avatar_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(latestFinder, findsOneWidget);
      expect(oldestFinder, findsNothing);
    });
  });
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
