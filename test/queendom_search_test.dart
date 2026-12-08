import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/features/chat/controller/chat_controller.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/features/group/screens/create_group_screen.dart';
import 'package:worship_chat/features/group/screens/edit_group_screen.dart';
import 'package:worship_chat/features/group/screens/group_info_screen.dart';
import 'package:worship_chat/features/group/widgets/queen_pooja_queendom_list.dart';
import 'package:worship_chat/features/group/widgets/queendom_family_dropdown_field.dart';
import 'package:worship_chat/features/group/widgets/queendom_search_view.dart';
import 'package:worship_chat/features/settings/providers/queendom_customization_provider.dart';
import 'package:worship_chat/models/chat_contact.dart';
import 'package:worship_chat/models/event.dart';
import 'package:worship_chat/models/group.dart';

class _FakeCreateGroupController implements GroupController {
  String? updatedGroupId;
  String? updatedFamily;
  String? updatedPosition;
  int? updatedPriority;

  @override
  Future<List<int>> getTakenPriorities({
    required String queendom,
    required String position,
    String? excludeGroupId,
  }) async =>
      const [];

  @override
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
    updatedGroupId = groupId;
    updatedFamily = selectedFamily;
    updatedPosition = selectedPosition;
    updatedPriority = priority;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeCreateChatController implements ChatController {
  @override
  List<ChatContact> getCachedContacts({required bool isAllChats}) => const [];

  @override
  Stream<List<ChatContact>> chatContacts() => Stream.value(const []);

  @override
  Stream<List<ChatContact>> fetchAllContacts() => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('QueendomGroupCard Tests', () {
    final testGroup = GroupModel(
      senderId: 'user1',
      name: 'Pooja Hegde',
      groupId: 'grp_pooja_1',
      lastMessage: 'All Hail Queen Pooja',
      groupPic: '',
      membersUid: ['user1'],
      timeSent: DateTime.now(),
      fcmTokens: [],
      unseenMessages: const {},
      position: 'Supreme Goddess',
      family: 'Main',
      livingPlace: 'SANCTUM OF SUPREME GODDESS POOJA',
    );

    testWidgets('QueendomGroupCard shows position badge when showPositionBadge is true', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: QueendomGroupCard(
                group: testGroup,
                accentColor: const Color(0xFFF59E0B),
                hasUnseen: false,
                showPositionBadge: true,
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      expect(find.text('Supreme Goddess'), findsOneWidget);
    });

    testWidgets('QueendomGroupCard hides position badge when showPositionBadge is false', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: QueendomGroupCard(
                group: testGroup,
                accentColor: const Color(0xFFF59E0B),
                hasUnseen: false,
                showPositionBadge: false,
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      expect(find.text('Supreme Goddess'), findsNothing);
    });

    testWidgets('QueendomGroupCard displays matchedSubGroupInfo banner when provided', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: QueendomGroupCard(
                group: testGroup,
                accentColor: const Color(0xFFF59E0B),
                hasUnseen: false,
                showPositionBadge: false,
                matchedSubGroupInfo: 'Sub-group match: "Golden Crown Ritual"',
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      expect(find.text('Sub-group match: "Golden Crown Ritual"'), findsOneWidget);
    });

    testWidgets(
        'QueendomGroupCard displays chosen family badge for Aura Elixiria Goddess groups',
        (tester) async {
      final auraCustomFamilyGroup = GroupModel(
        senderId: 'user1',
        name: 'Aishwarya',
        groupId: 'grp_aura_custom',
        lastMessage: '',
        groupPic: '',
        membersUid: ['user1'],
        fcmTokens: [],
        unseenMessages: const {},
        position: 'Aura Elixiria',
        family: 'Celestial',
        priority: 1,
        livingPlace: 'GOLDEN HEAVEN OF AURA ELIXIRIA GODDESS AISHWARYA',
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: QueendomGroupCard(
                group: auraCustomFamilyGroup,
                accentColor: const Color(0xFFFFD700),
                hasUnseen: false,
                showPositionBadge: false,
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      expect(find.text('Celestial Family'), findsOneWidget);
    });

    testWidgets(
        'CreateGroupScreen shows Family dropdown alongside Priority when Position is Aura Elixiria',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            groupControllerProvider
                .overrideWithValue(_FakeCreateGroupController()),
            chatControllerProvider
                .overrideWithValue(_FakeCreateChatController()),
          ],
          child: const MaterialApp(
            home: CreateGroupScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially Position is 'None' -> neither Family nor Priority shown.
      expect(find.byType(QueendomFamilyDropdownField), findsNothing);
      expect(find.text('Priority (Ordering in Category)'), findsNothing);

      // Select 'Aura Elixiria' Position
      await tester.tap(find.text('Position / Category'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aura Elixiria').last);
      await tester.pumpAndSettle();

      // Both Family dropdown AND Priority field are visible together.
      expect(find.byType(QueendomFamilyDropdownField), findsOneWidget);
      expect(find.text('Priority (Ordering in Category)'), findsOneWidget);

      // Add a new family dynamically and select it in the Family dropdown.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(CreateGroupScreen)),
      );
      await container.read(queendomCustomizationProvider.notifier).addFamily(
            'Celestial',
          );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(QueendomFamilyDropdownField));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Celestial').last,
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Celestial').last);
      await tester.pumpAndSettle();

      final dropdown = tester.widget<QueendomFamilyDropdownField>(
        find.byType(QueendomFamilyDropdownField),
      );
      expect(dropdown.selectedFamily, 'Celestial');

      // Switching to a priority-only position like Core Supreme Goddess hides Family again.
      await tester.tap(find.text('Position / Category'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Core Supreme Goddess').last);
      await tester.pumpAndSettle();
      expect(find.byType(QueendomFamilyDropdownField), findsNothing);
      expect(find.text('Priority (Ordering in Category)'), findsOneWidget);
    });

    Future<void> verifyEditGroupSavesFamilyAlongsidePriority(
      WidgetTester tester, {
      required GroupModel group,
      required String expectedPosition,
      required int expectedPriority,
    }) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final fakeGroupController = _FakeCreateGroupController();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            groupControllerProvider.overrideWithValue(fakeGroupController),
            chatControllerProvider
                .overrideWithValue(_FakeCreateChatController()),
          ],
          child: MaterialApp(
            home: EditGroupScreen(group: group, type: 'queenPooja'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Family dropdown AND Priority are both visible in EditGroupScreen.
      expect(find.byType(QueendomFamilyDropdownField), findsOneWidget);
      expect(find.text('Priority (Ordering in Category)'), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(EditGroupScreen)),
      );
      await container.read(queendomCustomizationProvider.notifier).addFamily(
            'Celestia',
          );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(QueendomFamilyDropdownField));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Celestia').last,
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Celestia').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(fakeGroupController.updatedGroupId, group.groupId);
      expect(fakeGroupController.updatedFamily, 'Celestia');
      expect(fakeGroupController.updatedPosition, expectedPosition);
      expect(fakeGroupController.updatedPriority, expectedPriority);
    }

    testWidgets(
        'EditGroupScreen shows Family dropdown alongside Priority for Aura Elixiria Goddess and saves selected family',
        (tester) async {
      final auraGroup = GroupModel(
        senderId: 'user1',
        name: 'Aishwarya',
        groupId: 'grp_aura_edit_1',
        lastMessage: '',
        groupPic: '',
        membersUid: ['user1'],
        fcmTokens: [],
        unseenMessages: const {},
        queendom: 'Queen Pooja',
        position: 'Aura Elixiria',
        family: 'None',
        priority: 1,
        order: 1,
        livingPlace: 'GOLDEN HEAVEN OF AURA ELIXIRIA GODDESS AISHWARYA',
        wish: 'Have Mercy on us Aura Elixiria Goddess Aishwarya',
      );

      await verifyEditGroupSavesFamilyAlongsidePriority(
        tester,
        group: auraGroup,
        expectedPosition: 'Aura Elixiria',
        expectedPriority: 1,
      );
    });

    testWidgets(
        'EditGroupScreen shows Family dropdown alongside Priority for Dark Angel and saves selected family',
        (tester) async {
      final darkAngelGroup = GroupModel(
        senderId: 'user1',
        name: 'Kajal',
        groupId: 'grp_dark_angel_edit_1',
        lastMessage: '',
        groupPic: '',
        membersUid: ['user1'],
        fcmTokens: [],
        unseenMessages: const {},
        queendom: 'Queen Pooja',
        position: 'Dark Angel',
        family: 'None',
        priority: 2,
        order: 2,
        livingPlace: 'DARK SHRINE OF DARK ANGEL KAJAL',
        wish: '🙇‍♀️🙇‍♀️ Dark Angel Kajal be praised 🙇‍♀️🙇‍♀️',
      );

      await verifyEditGroupSavesFamilyAlongsidePriority(
        tester,
        group: darkAngelGroup,
        expectedPosition: 'Dark Angel',
        expectedPriority: 2,
      );
    });

    testWidgets(
        'EditGroupScreen shows Family dropdown alongside Priority for Demi Goddess and saves selected family',
        (tester) async {
      final demiGoddessGroup = GroupModel(
        senderId: 'user1',
        name: 'Rakul',
        groupId: 'grp_demi_goddess_edit_1',
        lastMessage: '',
        groupPic: '',
        membersUid: ['user1'],
        fcmTokens: [],
        unseenMessages: const {},
        queendom: 'Queen Pooja',
        position: 'Demi Goddess',
        family: 'None',
        priority: 3,
        order: 3,
        livingPlace: 'SHRINE OF DEMI GODDESS RAKUL',
        wish: '🙇‍♀️🙇‍♀️ Demi Goddess Rakul be praised 🙇‍♀️🙇‍♀️',
      );

      await verifyEditGroupSavesFamilyAlongsidePriority(
        tester,
        group: demiGoddessGroup,
        expectedPosition: 'Demi Goddess',
        expectedPriority: 3,
      );
    });
  });

  group('QueendomSearchView Tests', () {
    final rashmikaParent = GroupModel(
      senderId: 'user1',
      name: 'Rashmika Mandanna',
      groupId: 'grp_rashmika_1',
      lastMessage: 'Crown of Radiance',
      groupPic: '',
      membersUid: ['user1'],
      timeSent: DateTime.now(),
      fcmTokens: [],
      unseenMessages: const {},
      position: 'Core Supreme Goddess',
      family: 'Main',
      livingPlace: 'PALACE OF QUEEN RASHMIKA',
    );

    final rashmikaSubGroup = GroupModel(
      senderId: 'user1',
      name: 'Rashmika Lotus Chambers',
      groupId: 'sub_rashmika_1',
      parentGroupId: 'grp_rashmika_1',
      lastMessage: 'Lotus prayer',
      groupPic: '',
      membersUid: ['user1'],
      timeSent: DateTime.now(),
      fcmTokens: [],
      unseenMessages: const {},
      position: 'Core Supreme Goddess',
      family: 'Main',
      livingPlace: 'PALACE OF QUEEN RASHMIKA',
      isSubGroup: true,
      subGroupType: 'Morning Worship',
    );

    final auraGoddessGroup = GroupModel(
      senderId: 'user1',
      name: 'Solar Aurelia',
      groupId: 'grp_aura_1',
      lastMessage: 'Golden dawn',
      groupPic: '',
      membersUid: ['user1'],
      timeSent: DateTime.now(),
      fcmTokens: [],
      unseenMessages: const {},
      position: 'Aura Elixiria',
      family: 'Royal Scent',
      livingPlace: 'SUN SHINE TEMPLE',
    );

    final testGroups = [rashmikaParent, rashmikaSubGroup, auraGoddessGroup];

    testWidgets('QueendomSearchView renders categories and filters, but NO Explore Realm headline or tags', (tester) async {
      bool closed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QueendomSearchView(
              realmName: 'Queen Rashmika',
              realmThemeColor: const Color(0xFFFF2D78),
              allGroups: testGroups,
              onClose: () => closed = true,
              cardBuilder: (context, group, accentColor, hasUnseen, subGroups, matchedSubGroupInfo) {
                return Text('CARD: ${group.name}');
              },
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Top search hint uses "mistresses"
      expect(find.text('Search Queen Rashmika mistresses, sanctums…'), findsOneWidget);

      // Top category carousel and filter row ARE present
      expect(find.text('All Mistresses'), findsOneWidget);
      expect(find.text('Aura Elixiria Goddesses'), findsOneWidget);
      expect(find.text('Filters:'), findsOneWidget);
      expect(find.text('Has Unseen'), findsOneWidget);
      expect(find.text('With Sub-groups'), findsOneWidget);

      // Status bar uses "mistresses"
      expect(find.textContaining('mistresses found'), findsOneWidget);

      // Verify "Explore Queen Rashmika's Realm" text is REMOVED
      expect(find.textContaining("Explore Queen Rashmika's Realm"), findsNothing);
      expect(find.textContaining("Explore Queen Pooja's Realm"), findsNothing);

      // Verify close button calls onClose
      final backButton = find.byIcon(Icons.arrow_back_ios_new_rounded);
      expect(backButton, findsOneWidget);
      await tester.tap(backButton);
      expect(closed, isTrue);
    });

    testWidgets('QueendomSearchView category carousel filters mistresses', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QueendomSearchView(
              realmName: 'Queen Rashmika',
              realmThemeColor: const Color(0xFFFF2D78),
              allGroups: testGroups,
              onClose: () {},
              cardBuilder: (context, group, accentColor, hasUnseen, subGroups, matchedSubGroupInfo) {
                return Text('CARD: ${group.name}');
              },
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Both initially visible in All Mistresses
      expect(find.text('CARD: Rashmika Mandanna'), findsOneWidget);
      expect(find.text('CARD: Solar Aurelia'), findsOneWidget);

      // Tap "Aura Elixiria Goddesses" category chip
      await tester.tap(find.text('Aura Elixiria Goddesses'));
      await tester.pumpAndSettle();

      // Only Aura mistress visible
      expect(find.text('CARD: Solar Aurelia'), findsOneWidget);
      expect(find.text('CARD: Rashmika Mandanna'), findsNothing);
    });

    testWidgets('QueendomSearchView filters mistresses by text query', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QueendomSearchView(
              realmName: 'Queen Rashmika',
              realmThemeColor: const Color(0xFFFF2D78),
              allGroups: testGroups,
              onClose: () {},
              cardBuilder: (context, group, accentColor, hasUnseen, subGroups, matchedSubGroupInfo) {
                return Text('CARD: ${group.name}');
              },
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Search for Solar
      await tester.enterText(find.byType(TextField), 'Solar');
      await tester.pumpAndSettle();

      expect(find.text('CARD: Rashmika Mandanna'), findsNothing);
      expect(find.text('CARD: Solar Aurelia'), findsOneWidget);
      expect(find.textContaining('1 mistress found'), findsOneWidget);
    });

    testWidgets('QueendomSearchView matches sub-groups and returns parent with matched info', (tester) async {
      String? receivedMatchedInfo;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QueendomSearchView(
              realmName: 'Queen Rashmika',
              realmThemeColor: const Color(0xFFFF2D78),
              allGroups: testGroups,
              onClose: () {},
              cardBuilder: (context, group, accentColor, hasUnseen, subGroups, matchedSubGroupInfo) {
                receivedMatchedInfo = matchedSubGroupInfo;
                return Text('CARD: ${group.name}');
              },
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Search for the sub-group name "Chambers"
      await tester.enterText(find.byType(TextField), 'Chambers');
      await tester.pumpAndSettle();

      // The parent group should be rendered
      expect(find.text('CARD: Rashmika Mandanna'), findsOneWidget);
      expect(find.text('CARD: Solar Aurelia'), findsNothing);

      // And it should have received the sub-group matched info
      expect(receivedMatchedInfo, contains('Rashmika Lotus Chambers'));
    });

    testWidgets('QueendomSearchView displays empty state with mistresses terminology when query yields no results', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QueendomSearchView(
              realmName: 'Queen Rashmika',
              realmThemeColor: const Color(0xFFFF2D78),
              allGroups: testGroups,
              onClose: () {},
              cardBuilder: (context, group, accentColor, hasUnseen, subGroups, matchedSubGroupInfo) {
                return Text('CARD: ${group.name}');
              },
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Nonexistent Mistress 9999');
      await tester.pumpAndSettle();

      expect(find.text('No Mistresses Found in Queen Rashmika'), findsOneWidget);
      expect(find.text('Clear Query'), findsOneWidget);

      // Tapping "Clear Query" restores the query
      await tester.tap(find.text('Clear Query'));
      await tester.pumpAndSettle();

      expect(find.text('CARD: Rashmika Mandanna'), findsOneWidget);
    });

    testWidgets(
        'showGroupInfoBirthdayDetailsModal and EditGroupScreen respect SafeArea insets',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(400, 720);
      tester.view.devicePixelRatio = 1.0;
      tester.view.padding = const FakeViewPadding(top: 48, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(top: 48, bottom: 34);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetPadding();
        tester.view.resetViewPadding();
      });

      final group = GroupModel(
        senderId: 'user1',
        name: 'Pooja',
        groupId: 'grp_bday_1',
        lastMessage: '',
        groupPic: '',
        membersUid: ['user1'],
        fcmTokens: [],
        unseenMessages: const {},
        queendom: 'Queen Pooja',
        position: 'Queen',
        wish: List.filled(18, 'Long live Queen Pooja forever and ever.').join(' '),
      );
      final event = Event(
        id: 'evt_bday_1',
        title: "Queen Pooja's Birthday",
        description: 'Royal Birthday',
        date: DateTime(2026, 10, 13),
        time: const TimeOfDay(hour: 0, minute: 0),
        createdBy: 'Admin',
        userId: 'user1',
        isRecurring: true,
        connectedGroupId: 'grp_bday_1',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showGroupInfoBirthdayDetailsModal(
                    context: context,
                    event: event,
                    group: group,
                    accentColor: const Color(0xFFFFD700),
                  ),
                  child: const Text('Open Birthday'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Birthday'));
      await tester.pumpAndSettle();

      final editButton = find.text('Edit Birthday in Group Settings');
      await tester.scrollUntilVisible(
        editButton,
        150,
        scrollable: find.byType(Scrollable).last,
      );
      final buttonBottom = tester.getRect(editButton).bottom;
      expect(buttonBottom, lessThanOrEqualTo(720 - 34));
      expect(tester.takeException(), isNull);

      // Verify EditGroupScreen scrollable body respects bottom SafeArea inset too.
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            groupControllerProvider
                .overrideWithValue(_FakeCreateGroupController()),
            chatControllerProvider
                .overrideWithValue(_FakeCreateChatController()),
          ],
          child: MaterialApp(
            home: EditGroupScreen(group: group, type: 'queenPooja'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final scrollBottom = tester.getRect(find.byType(SingleChildScrollView)).bottom;
      expect(scrollBottom, lessThanOrEqualTo(720 - 34));
    });
  });
}
