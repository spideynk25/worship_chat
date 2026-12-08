import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/features/dashboard/controller/event_controller.dart';
import 'package:worship_chat/features/dashboard/repositories/event_repository.dart';
import 'package:worship_chat/features/dashboard/widgets/today_birthdays_slideshow_widget.dart';
import 'package:worship_chat/features/group/screens/edit_group_screen.dart';
import 'package:worship_chat/features/group/utils/group_template_helper.dart';
import 'package:worship_chat/features/settings/models/queendom_customization_model.dart';
import 'package:worship_chat/features/settings/providers/queendom_customization_provider.dart';
import 'package:worship_chat/models/event.dart';
import 'package:worship_chat/models/group.dart';

class _RecordingFakeEventRepository extends EventRepository {
  final List<Event> initialEvents;
  final List<Event> updatedEvents = [];
  int fetchCount = 0;

  _RecordingFakeEventRepository(this.initialEvents);

  @override
  Future<List<Event>> fetchEvents() async {
    fetchCount++;
    return List<Event>.from(initialEvents);
  }

  @override
  Stream<List<Event>> eventsStream() => Stream.value(initialEvents);

  @override
  Future<void> updateEvent(Event event) async {
    updatedEvents.add(event);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Celestia & Custom Family Birthday Title Resolution', () {
    test(
      'Overrides stale Queen Rashmika and Queen Pooja placeholders using connected group or Celebration for description',
      () {
        final today = DateTime.now();

        final medhaEvent = Event(
          id: 'ev_medha_stale',
          title: "Queen Rashmika's Birthday",
          description:
              'Celebration for PALACE OF SECOND BORN CELESTIA PRINCESS MEDHA RANA',
          date: today,
          time: const TimeOfDay(hour: 0, minute: 0),
          createdBy: 'mrs_rashmika',
          userId: 'u_rashmika',
          isRecurring: true,
          connectedGroupId: 'grp_medha',
          connectedGroupName:
              'PALACE OF SECOND BORN CELESTIA PRINCESS MEDHA RANA',
          connectedQueendom: 'Queen Rashmika',
        );

        final athulyaaEvent = Event(
          id: 'ev_athulyaa_stale',
          title: "Queen Pooja's Birthday",
          description:
              'Celebration for TEMPLE OF CELESTIA GODDESS ATHULYAA RAVI',
          date: today,
          time: const TimeOfDay(hour: 0, minute: 0),
          createdBy: 'mrs_rashmika',
          userId: 'u_rashmika',
          isRecurring: true,
          connectedGroupId: 'grp_athulyaa',
          connectedGroupName: 'TEMPLE OF CELESTIA GODDESS ATHULYAA RAVI',
          connectedQueendom: 'Queen Pooja',
        );

        expect(
          TodayBirthdaysSlideshowWidget.formatBirthdayEventTitle(medhaEvent),
          "Second Born Celestia Princess Medha Rana's Birthday",
        );
        expect(
          TodayBirthdaysSlideshowWidget.extractCelebrantName(
            medhaEvent.title,
            connectedGroupName: medhaEvent.connectedGroupName,
            connectedGroupId: medhaEvent.connectedGroupId,
            description: medhaEvent.description,
          ),
          'Second Born Celestia Princess Medha Rana',
        );

        expect(
          TodayBirthdaysSlideshowWidget.formatBirthdayEventTitle(
            athulyaaEvent,
          ),
          "Celestia Goddess Athulyaa Ravi's Birthday",
        );
        expect(
          TodayBirthdaysSlideshowWidget.extractCelebrantName(
            athulyaaEvent.title,
            connectedGroupName: athulyaaEvent.connectedGroupName,
            connectedGroupId: athulyaaEvent.connectedGroupId,
            description: athulyaaEvent.description,
          ),
          'Celestia Goddess Athulyaa Ravi',
        );

        // Even when connectedGroupName is missing or plain, description still resolves it.
        final medhaDescOnly = medhaEvent.copyWith(clearConnectedGroup: true).copyWith(
          description:
              'Celebration for PALACE OF SECOND BORN CELESTIA PRINCESS MEDHA RANA',
          connectedGroupName: 'Medha Rana',
        );
        expect(
          TodayBirthdaysSlideshowWidget.formatBirthdayEventTitle(medhaDescOnly),
          "Second Born Celestia Princess Medha Rana's Birthday",
        );
      },
    );

    test(
      'Preserves legitimate Queen Pooja and Queen Rashmika birthday titles when connected group is actually the Queen',
      () {
        final today = DateTime.now();

        final genuinePooja = Event(
          id: 'ev_pooja_real',
          title: "Queen Pooja's Birthday",
          description: 'Celebration for FORTRESS OF QUEEN POOJA',
          date: today,
          time: const TimeOfDay(hour: 0, minute: 0),
          createdBy: 'Admin',
          userId: 'u1',
          isRecurring: true,
          connectedGroupId: 'grp_pooja',
          connectedGroupName: 'Queen Pooja',
          connectedQueendom: 'Queen Pooja',
        );

        final standaloneRashmika = Event(
          id: 'ev_rashmika_standalone',
          title: "Queen Rashmika's Birthday",
          description: '',
          date: today,
          time: const TimeOfDay(hour: 0, minute: 0),
          createdBy: 'Admin',
          userId: 'u1',
          isRecurring: true,
        );

        expect(
          TodayBirthdaysSlideshowWidget.formatBirthdayEventTitle(genuinePooja),
          "Queen Pooja's Birthday",
        );
        expect(
          TodayBirthdaysSlideshowWidget.isGenericQueenPlaceholderForOtherGroup(
            genuinePooja,
          ),
          isFalse,
        );
        expect(
          TodayBirthdaysSlideshowWidget.formatBirthdayEventTitle(
            standaloneRashmika,
          ),
          "Queen Rashmika's Birthday",
        );
      },
    );

    test(
      'Supports arbitrary new Settings custom families and custom positions cleanly',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(queendomCustomizationProvider.notifier);

        await notifier.addFamily('Astralis');
        await notifier.addCategory(
          const QueendomCategory(
            title: 'Archangels',
            position: 'Archangel',
            color: Color(0xFF00E5FF),
            emoji: '🪽',
            hasOtherFamilies: true,
          ),
        );

        addTearDown(() async {
          await notifier.deleteCategory('Archangel');
          await notifier.deleteFamily('Astralis');
        });

        expect(
          GroupTemplateHelper.buildDefaultBirthdayTitle(
            name: 'Tanya S Ravichandran',
            position: 'Archangel',
            family: 'Astralis',
            livingPlace:
                'SANCTUARY OF ASTRALIS ARCHANGEL TANYA S RAVICHANDRAN',
            fallbackQueendom: 'Queen Pooja',
          ),
          "Astralis Archangel Tanya S Ravichandran's Birthday",
        );

        final parsedCustom = GroupTemplateHelper.parseLivingPlaceWithFamily(
          'SANCTUARY OF ASTRALIS ARCHANGEL TANYA S RAVICHANDRAN',
        );
        expect(parsedCustom.position, 'Archangel');
        expect(parsedCustom.family, 'Astralis');
        expect(parsedCustom.deityName, 'Tanya S Ravichandran');

        // Even if the custom deity shares a Queen first name (e.g. Archangel Pooja),
        // stale "Queen Pooja's Birthday" must still be recognized as needing replacement.
        final archangelPoojaEvent = Event(
          id: 'ev_arch_pooja',
          title: "Queen Pooja's Birthday",
          description: 'Celebration for SANCTUARY OF ASTRALIS ARCHANGEL POOJA',
          date: DateTime.now(),
          time: const TimeOfDay(hour: 0, minute: 0),
          createdBy: 'Admin',
          userId: 'u1',
          isRecurring: true,
          connectedGroupId: 'grp_arch_pooja',
          connectedGroupName: 'Astralis Archangel Pooja',
          connectedQueendom: 'Queen Pooja',
        );

        expect(
          TodayBirthdaysSlideshowWidget.isGenericQueenPlaceholderForOtherGroup(
            archangelPoojaEvent,
          ),
          isTrue,
        );
        expect(
          TodayBirthdaysSlideshowWidget.formatBirthdayEventTitle(
            archangelPoojaEvent,
          ),
          "Astralis Archangel Pooja's Birthday",
        );
      },
    );

    test(
      'Finds groups across UID-scoped Hive cache keys and resolves pic + title',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('hive_bday_test');
        Hive.init(tempDir.path);
        final box = await Hive.openBox('groups_cache');

        addTearDown(() async {
          await Hive.close();
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final medhaGroup = GroupModel(
          senderId: 'u1',
          name: 'Medha Rana',
          groupId: 'grp_medha_uid',
          lastMessage: '',
          groupPic: 'https://cdn.example/medha.jpg',
          membersUid: const [],
          fcmTokens: const [],
          unseenMessages: const {},
          queendom: 'Queen Rashmika',
          position: 'Second Born Princess',
          family: 'Celestia',
          livingPlace: 'PALACE OF SECOND BORN CELESTIA PRINCESS MEDHA RANA',
        );

        await box.put('groups_rashmika_uid123', [medhaGroup.toMap()]);

        final staleMinimalEvent = Event(
          id: 'ev_uid_cache',
          title: "Queen Rashmika's Birthday",
          description: '',
          date: DateTime.now(),
          time: const TimeOfDay(hour: 0, minute: 0),
          createdBy: 'Admin',
          userId: 'u1',
          isRecurring: true,
          connectedGroupId: 'grp_medha_uid',
          connectedQueendom: 'Queen Rashmika',
        );

        expect(
          TodayBirthdaysSlideshowWidget.findCachedGroupById('grp_medha_uid')
              ?.name,
          'Medha Rana',
        );
        expect(
          TodayBirthdaysSlideshowWidget.resolveConnectedGroupPic(
            staleMinimalEvent,
          ),
          'https://cdn.example/medha.jpg',
        );
        expect(
          TodayBirthdaysSlideshowWidget.formatBirthdayEventTitle(
            staleMinimalEvent,
          ),
          "Second Born Celestia Princess Medha Rana's Birthday",
        );
      },
    );

    test(
      'EventController.loadEvents repairs stale generic Queen titles in state and repository once',
      () async {
        final today = DateTime(2026, 12, 8);
        final staleMedha = Event(
          id: 'ev_1',
          title: "Queen Rashmika's Birthday",
          description:
              'Celebration for PALACE OF SECOND BORN CELESTIA PRINCESS MEDHA RANA',
          date: today,
          time: const TimeOfDay(hour: 0, minute: 0),
          createdBy: 'mrs_rashmika',
          userId: 'u1',
          isRecurring: true,
          connectedGroupId: 'g1',
          connectedGroupName:
              'PALACE OF SECOND BORN CELESTIA PRINCESS MEDHA RANA',
          connectedQueendom: 'Queen Rashmika',
        );
        final realPooja = Event(
          id: 'ev_2',
          title: "Queen Pooja's Birthday",
          description: 'Celebration for Queen Pooja',
          date: today,
          time: const TimeOfDay(hour: 0, minute: 0),
          createdBy: 'Admin',
          userId: 'u1',
          isRecurring: true,
          connectedGroupId: 'g2',
          connectedGroupName: 'Queen Pooja',
          connectedQueendom: 'Queen Pooja',
        );

        final fakeRepo = _RecordingFakeEventRepository([staleMedha, realPooja]);
        final container = ProviderContainer(
          overrides: [
            eventRepositoryProvider.overrideWithValue(fakeRepo),
          ],
        );
        addTearDown(container.dispose);

        await container.read(eventControllerProvider.notifier).loadEvents();
        await Future<void>.delayed(Duration.zero);

        final dayEvents =
            container.read(eventControllerProvider.notifier).getEventsForDay(today);
        expect(dayEvents.length, 2);
        expect(
          dayEvents[0].title,
          "Second Born Celestia Princess Medha Rana's Birthday",
        );
        expect(dayEvents[1].title, "Queen Pooja's Birthday");

        expect(fakeRepo.updatedEvents.length, 1);
        expect(fakeRepo.updatedEvents.first.id, 'ev_1');
        expect(
          fakeRepo.updatedEvents.first.title,
          "Second Born Celestia Princess Medha Rana's Birthday",
        );

        // Reloading should not re-issue duplicate repair writes for ev_1.
        await container.read(eventControllerProvider.notifier).loadEvents();
        await Future<void>.delayed(Duration.zero);
        expect(fakeRepo.updatedEvents.length, 1);
      },
    );

    test(
      'applyGroupDefaultsToEventControllers fills default Celestia title & replaces stale Queen placeholders',
      () {
        final medhaGroup = GroupModel(
          senderId: 'u1',
          name: 'Medha Rana',
          groupId: 'grp_medha',
          lastMessage: '',
          groupPic: '',
          membersUid: const [],
          fcmTokens: const [],
          unseenMessages: const {},
          queendom: 'Queen Rashmika',
          position: 'Second Born Princess',
          family: 'Celestia',
          livingPlace: 'PALACE OF SECOND BORN CELESTIA PRINCESS MEDHA RANA',
        );

        final titleCtrl = TextEditingController();
        final descCtrl = TextEditingController();
        addTearDown(() {
          titleCtrl.dispose();
          descCtrl.dispose();
        });
        TodayBirthdaysSlideshowWidget.applyGroupDefaultsToEventControllers(
          group: medhaGroup,
          titleController: titleCtrl,
          descriptionController: descCtrl,
        );

        expect(
          titleCtrl.text,
          "Second Born Celestia Princess Medha Rana's Birthday",
        );
        expect(
          descCtrl.text,
          'Celebration for PALACE OF SECOND BORN CELESTIA PRINCESS MEDHA RANA',
        );

        titleCtrl.text = "Queen Rashmika's Birthday";
        TodayBirthdaysSlideshowWidget.applyGroupDefaultsToEventControllers(
          group: medhaGroup,
          titleController: titleCtrl,
          descriptionController: descCtrl,
          replaceStaleQueenTitle: true,
        );
        expect(
          titleCtrl.text,
          "Second Born Celestia Princess Medha Rana's Birthday",
        );
      },
    );
  });

  group('Celestia Birthday Widget Tests', () {
    testWidgets(
      'TodayBirthdaysSlideshowWidget renders Princess & Celestia title instead of Queen Rashmika on stale event',
      (tester) async {
        final today = DateTime.now();
        final staleEvent = Event(
          id: 'ev_widget_medha',
          title: "Queen Rashmika's Birthday",
          description:
              'Celebration for PALACE OF SECOND BORN CELESTIA PRINCESS MEDHA RANA',
          date: today,
          time: const TimeOfDay(hour: 0, minute: 0),
          createdBy: 'mrs_rashmika',
          userId: 'u1',
          isRecurring: true,
          connectedGroupId: 'grp_medha',
          connectedGroupName:
              'PALACE OF SECOND BORN CELESTIA PRINCESS MEDHA RANA',
          connectedQueendom: 'Queen Rashmika',
        );

        final fakeRepo = _RecordingFakeEventRepository([staleEvent]);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              eventRepositoryProvider.overrideWithValue(fakeRepo),
            ],
            child: const MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: TodayBirthdaysSlideshowWidget(),
                ),
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('PRINCESS BIRTHDAY CELEBRATION'), findsOneWidget);
        expect(
          find.text("Second Born Celestia Princess Medha Rana's Birthday ✨"),
          findsOneWidget,
        );
        expect(find.text('ROYAL BIRTHDAY CELEBRATION'), findsNothing);
      },
    );

    testWidgets(
      'EditGroupScreen Add Birthday populates Celestia & newly created Settings family titles accurately',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final fakeRepo = _RecordingFakeEventRepository(const []);
        final container = ProviderContainer(
          overrides: [
            eventRepositoryProvider.overrideWithValue(fakeRepo),
          ],
        );
        addTearDown(container.dispose);

        await tester.runAsync(() async {
          final notifier =
              container.read(queendomCustomizationProvider.notifier);
          await notifier.addFamily('Celestia');
          await notifier.addFamily('Zephyra');
        });
        addTearDown(() async {
          await tester.runAsync(() async {
            final notifier =
                container.read(queendomCustomizationProvider.notifier);
            await notifier.deleteFamily('Celestia');
            await notifier.deleteFamily('Zephyra');
          });
        });

        final athulyaaGroup = GroupModel(
          senderId: 'u1',
          name: 'Athulyaa Ravi',
          groupId: 'grp_athulyaa',
          lastMessage: '',
          groupPic: '',
          membersUid: const [],
          fcmTokens: const [],
          unseenMessages: const {},
          queendom: 'Queen Pooja',
          position: 'Goddess',
          family: 'Celestia',
          livingPlace: 'TEMPLE OF CELESTIA GODDESS ATHULYAA RAVI',
          wish: '🙇‍♀️🙇‍♀️ Celestia Goddess Athulyaa Ravi be praised 🙇‍♀️🙇‍♀️',
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: EditGroupScreen(
                group: athulyaaGroup,
                type: 'group',
              ),
            ),
          ),
        );

        // Let async _loadConnectedBirthday complete safely without Firebase.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        await tester.scrollUntilVisible(
          find.text('Add Birthday'),
          250,
          scrollable: find
              .byWidgetPredicate(
                (w) =>
                    w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .first,
        );
        await tester.pump();

        expect(find.text('Add Birthday'), findsOneWidget);
        await tester.tap(find.text('Add Birthday'));
        await tester.pump();

        expect(
          find.text("Celestia Goddess Athulyaa Ravi's Birthday"),
          findsOneWidget,
        );
        expect(find.text("Queen Pooja's Birthday"), findsNothing);

        // Changing Family dropdown to another newly created Settings family ('Zephyra')
        // dynamically updates the auto-populated birthday title too.
        await tester.scrollUntilVisible(
          find.text('Celestia'),
          -250,
          scrollable: find
              .byWidgetPredicate(
                (w) =>
                    w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .first,
        );
        await tester.pump();
        await tester.tap(find.text('Celestia').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(find.text('Zephyra').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          find.text("Zephyra Goddess Athulyaa Ravi's Birthday"),
          findsOneWidget,
        );
      },
    );
  });
}
