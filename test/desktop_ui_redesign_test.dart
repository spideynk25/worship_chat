import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/widgets/ai_companion_bottom_sheet.dart';
import 'package:worship_chat/common/widgets/desktop_layout.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';
import 'package:worship_chat/features/assistant/screens/ai_assistant_screen.dart';
import 'package:worship_chat/features/auth/screens/login_screen.dart';
import 'package:worship_chat/features/bookmark/controller/bookmark_controller.dart';
import 'package:worship_chat/features/dashboard/providers/todo_providers.dart';
import 'package:worship_chat/features/dashboard/repositories/event_repository.dart';
import 'package:worship_chat/features/dashboard/screens/dashboard_page.dart';
import 'package:worship_chat/features/dashboard/screens/event_calender_page.dart';
import 'package:worship_chat/features/dashboard/widgets/todo_page.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/features/group/widgets/queen_pooja_queendom_list.dart';
import 'package:worship_chat/features/group/widgets/queendom_desktop_layout.dart';
import 'package:worship_chat/features/home/screens/gallery_home_screen.dart';
import 'package:worship_chat/features/home/screens/home_screen.dart';
import 'package:worship_chat/features/home/screens/profile_screen.dart';
import 'package:worship_chat/features/settings/screens/settings_screen.dart';
import 'package:worship_chat/models/bookmark_model.dart';
import 'package:worship_chat/models/event.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/todo.dart';
import 'package:worship_chat/models/user_model.dart';

class _FakeEventRepo implements EventRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #fetchEvents) {
      return Future.value(<Event>[]);
    }
    if (invocation.memberName == #eventsStream) {
      return Stream.value(<Event>[]);
    }
    return super.noSuchMethod(invocation);
  }
}

class _FakeGroupController extends Fake implements GroupController {
  final List<GroupModel> groups;
  _FakeGroupController(this.groups);

  @override
  List<GroupModel> getCachedGroups(String key) => groups;

  @override
  Stream<List<GroupModel>> getQueenPoojaStream() => Stream.value(groups);

  @override
  Stream<List<GroupModel>> getQueenRashmikaStream() => Stream.value(groups);
}

class _FakeBookmarkController extends Fake implements BookmarkController {
  final List<BookmarkModel> bookmarks;
  _FakeBookmarkController(this.bookmarks);

  @override
  Stream<List<BookmarkModel>> myBookmarks() => Stream.value(bookmarks);

  @override
  Stream<List<BookmarkModel>> allBookmarks() => Stream.value(bookmarks);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveDir;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('desktop_ui_redesign_test_');
    Hive.init(hiveDir.path);
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(UserModelAdapter());
    }
    await Hive.openBox<UserModel>('userBox');
  });

  tearDownAll(() async {
    await Hive.close();
    if (hiveDir.existsSync()) {
      hiveDir.deleteSync(recursive: true);
    }
  });

  setUp(() async {
    final userBox = Hive.box<UserModel>('userBox');
    await userBox.put(
      'currentUser',
      UserModel(
        uid: 'u_desktop',
        name: 'Desktop Devotee',
        userName: 'desktop_bhakt',
        email: 'desktop@example.com',
        profilePic: '',
        isOnline: true,
        groupId: const ['g1'],
      ),
    );
    AiLiveTaskController.instance.authenticatedNotifier.value = true;
  });

  tearDown(() {
    AppCapabilities.debugOverride = null;
    AiLiveTaskController.instance.authenticatedNotifier.value = true;
  });

  void configureDesktopViewport(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
  }) {
    AppCapabilities.debugOverride = const AppCapabilities(
      platform: TargetPlatform.macOS,
      isTablet: false,
    );
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('HomeScreen shows expanded collapsible desktop sidebar at 1440x900', (
    tester,
  ) async {
    configureDesktopViewport(tester);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          eventRepositoryProvider.overrideWithValue(_FakeEventRepo()),
          galleryGroupsProvider.overrideWith((_) => Stream.value(const [])),
        ],
        child: const MaterialApp(home: HomeScreen(initialIndex: 0)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(
      find.byKey(const ValueKey('desktop_expanded_sidebar')),
      findsOneWidget,
    );
    expect(find.text('Quick search'), findsOneWidget);
    expect(find.text('SANCTUARY'), findsOneWidget);
    expect(find.text('WORKSPACE'), findsOneWidget);
    expect(find.text('Worship Gallery'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Collapse sidebar cleanly to icon rail
    await tester.tap(find.byIcon(Icons.keyboard_double_arrow_left_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(
      find.byKey(const ValueKey('desktop_expanded_sidebar')),
      findsNothing,
    );
    expect(
      find.byIcon(Icons.keyboard_double_arrow_right_rounded),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('showAiModalBottomSheet renders as centered modal dialog on desktop >= 720px', (
    tester,
  ) async {
    configureDesktopViewport(tester, size: const Size(1280, 800));

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () {
                    showAiModalBottomSheet<void>(
                      context: context,
                      cueHint: 'testing desktop dialog',
                      builder: (_) => const Padding(
                        padding: EdgeInsets.all(20),
                        child: Text('Centered Desktop Modal'),
                      ),
                    );
                  },
                  child: const Text('Open Modal'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Modal'));
    await tester.pumpAndSettle();

    expect(find.text('Centered Desktop Modal'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    final dialogRect = tester.getRect(find.byType(AiCompanionBottomSheet));
    expect(dialogRect.width, lessThanOrEqualTo(560.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('QueenPoojaQueendomList renders desktop hierarchy sidebar and multi-column grid', (
    tester,
  ) async {
    configureDesktopViewport(tester, size: const Size(1360, 840));

    final groups = <GroupModel>[
      GroupModel(
        senderId: 'u1',
        name: 'Deity One',
        groupId: 'g_1',
        lastMessage: '',
        groupPic: '',
        membersUid: const ['u1'],
        fcmTokens: const [],
        unseenMessages: const {},
        queendom: 'Queen Pooja',
        position: 'Aura Elixiria',
      ),
      GroupModel(
        senderId: 'u1',
        name: 'Deity Two',
        groupId: 'g_2',
        lastMessage: '',
        groupPic: '',
        membersUid: const ['u1'],
        fcmTokens: const [],
        unseenMessages: const {},
        queendom: 'Queen Pooja',
        position: 'Aura Elixiria',
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          groupControllerProvider.overrideWithValue(_FakeGroupController(groups)),
        ],
        child: const MaterialApp(
          home: Scaffold(body: QueenPoojaQueendomList()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(QueendomDesktopCategorySidebar), findsOneWidget);
    expect(find.byType(ResponsiveQueendomCardList), findsOneWidget);
    expect(find.text('HIERARCHY'), findsOneWidget);
    expect(find.text('Search Realm'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DashboardPage renders desktop bento showcase at 1440x900', (
    tester,
  ) async {
    configureDesktopViewport(tester);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          eventRepositoryProvider.overrideWithValue(_FakeEventRepo()),
          galleryGroupsProvider.overrideWith((_) => Stream.value(const [])),
        ],
        child: const MaterialApp(
          home: Scaffold(body: DashboardPage()),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('IMPERIAL SANCTUARY'), findsNothing);
    expect(find.text('Sanctuary Overview'), findsNothing);
    final dropTitleFinder = find.text('Quick Desktop Drop');
    expect(dropTitleFinder, findsOneWidget);
    final heroImgFinder = find.byWidgetPredicate(
      (w) =>
          w is Image &&
          w.image is AssetImage &&
          (w.image as AssetImage).assetName == 'assets/images/img1.png',
    );
    expect(heroImgFinder, findsWidgets);
    expect(tester.widget<Image>(heroImgFinder.first).fit, BoxFit.contain);
    final heroRect = tester.getRect(heroImgFinder.first);
    expect(heroRect.width / heroRect.height, closeTo(12 / 7, 0.02));
    final dropRect = tester.getRect(dropTitleFinder);
    final bookmarksRect = tester.getRect(find.text('Bookmarks'));
    expect(dropRect.top, greaterThan(bookmarksRect.bottom));
    expect(dropRect.top, lessThan(heroRect.bottom));
    expect(dropRect.right, lessThan(heroRect.left));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'DashboardPage hero banner displays full uncropped image when maximized at 1920x1080',
    (tester) async {
      configureDesktopViewport(tester, size: const Size(1920, 1080));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            eventRepositoryProvider.overrideWithValue(_FakeEventRepo()),
            galleryGroupsProvider.overrideWith((_) => Stream.value(const [])),
          ],
          child: const MaterialApp(
            home: Scaffold(body: DashboardPage()),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('IMPERIAL SANCTUARY'), findsNothing);
      expect(find.text('Sanctuary Overview'), findsNothing);
      expect(find.text('Bookmarks'), findsOneWidget);
      expect(find.text('Tasks'), findsOneWidget);
      expect(find.text('Calendar'), findsOneWidget);

      final heroImgFinder = find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName == 'assets/images/img1.png',
      );
      expect(heroImgFinder, findsWidgets);
      final heroImg = tester.widget<Image>(heroImgFinder.first);
      expect(heroImg.fit, BoxFit.contain);

      final heroRect = tester.getRect(heroImgFinder.first);
      expect(heroRect.height, greaterThanOrEqualTo(240));
      expect(heroRect.width / heroRect.height, closeTo(12 / 7, 0.02));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Desktop Dashboard renders Recent Bookmarks above Recent Gallery Photos while keeping mobile order unchanged',
    (tester) async {
      final sampleBookmark = BookmarkModel(
        bookmarkId: 'bm_1',
        userId: 'u_desktop',
        userName: 'Pooja',
        userProfilePic: '',
        imageUrl: '',
        groupId: 'g1',
        groupName: 'Queen Pooja',
        bookmarkedAt: DateTime(2026, 12, 9),
      );

      configureDesktopViewport(tester, size: const Size(1440, 900));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            eventRepositoryProvider.overrideWithValue(_FakeEventRepo()),
            galleryGroupsProvider.overrideWith((_) => Stream.value(const [])),
            bookmarkControllerProvider.overrideWithValue(
              _FakeBookmarkController([sampleBookmark]),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: DashboardPage(
                overrideCurrentUserId: 'u_desktop',
                overrideStatuses: [],
                overrideGalleryGroups: [],
                overrideGalleryImages: [],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final bookmarksFinder = find.text('RECENT BOOKMARKS');
      final recentGalleryFinder = find.text('RECENT GALLERY PHOTOS');
      expect(bookmarksFinder, findsOneWidget);
      expect(recentGalleryFinder, findsOneWidget);
      expect(
        tester.getTopLeft(bookmarksFinder).dy,
        lessThan(tester.getTopLeft(recentGalleryFinder).dy),
      );

      // Below the desktop bento breakpoint (< 940px), Recent Bookmarks stays below Recent Gallery Photos.
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.android,
        isTablet: true,
      );
      tester.view.physicalSize = const Size(800, 900);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(bookmarksFinder, findsOneWidget);
      expect(recentGalleryFinder, findsOneWidget);
      expect(
        tester.getTopLeft(recentGalleryFinder).dy,
        lessThan(tester.getTopLeft(bookmarksFinder).dy),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('AiAssistantScreen renders 2-pane studio at 1440x900', (
    tester,
  ) async {
    configureDesktopViewport(tester);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: AiAssistantScreen()),
      ),
    );
    await tester.pump();

    expect(find.text('QUICK STARTS'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SettingsScreen and ProfileScreen render 2-column desktop grids at 1440x900', (
    tester,
  ) async {
    configureDesktopViewport(tester);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pump();
    expect(find.text('QUEENDOM CUSTOMIZATION'), findsOneWidget);
    expect(find.text('PERSONAL AI ASSISTANT'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        child: const MaterialApp(home: ProfileScreen()),
      ),
    );
    await tester.pump();
    expect(find.text('IDENTITY DETAILS'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('EventsCalendarPage, TodoPage, and LoginScreen render desktop layouts cleanly', (
    tester,
  ) async {
    configureDesktopViewport(tester);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          eventRepositoryProvider.overrideWithValue(_FakeEventRepo()),
        ],
        child: const MaterialApp(home: EventsCalendarPage()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Events Calendar'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          todosStreamProvider.overrideWith(
            (_) => Stream.value([
              TodoModel(
                id: 't1',
                title: 'Desktop Task 1',
                description: 'desc',
                createdBy: 'u_desktop',
              ),
              TodoModel(
                id: 't2',
                title: 'Desktop Task 2',
                description: 'desc',
                createdBy: 'u_desktop',
              ),
            ]),
          ),
        ],
        child: const MaterialApp(home: TodoPage()),
      ),
    );
    await tester.pump();
    expect(find.text('Desktop Task 1'), findsOneWidget);
    expect(find.text('Desktop Task 2'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    await tester.pump();
    expect(find.text('WORSHIP CHAT DESKTOP'), findsOneWidget);
    expect(find.text('Your Sanctuary, Reimagined'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('DesktopLayout gridColumnsForWidth scales cleanly across breakpoints', () {
    expect(DesktopLayout.gridColumnsForWidth(360), 3);
    expect(DesktopLayout.gridColumnsForWidth(900), 4);
    expect(DesktopLayout.gridColumnsForWidth(1440), 6);
    expect(DesktopLayout.gridColumnsForWidth(2200), 8);
  });
}
