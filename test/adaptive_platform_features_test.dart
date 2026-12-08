import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/features/dashboard/repositories/event_repository.dart';
import 'package:worship_chat/features/dashboard/screens/dashboard_page.dart';
import 'package:worship_chat/features/dashboard/widgets/recent_gallery_photos_section.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/features/group/screens/edit_group_screen.dart';
import 'package:worship_chat/features/group/widgets/queen_pooja_queendom_list.dart';
import 'package:worship_chat/features/group/widgets/queendom_search_view.dart';
import 'package:worship_chat/features/home/screens/gallery_home_screen.dart';
import 'package:worship_chat/features/home/screens/home_screen.dart';
import 'package:worship_chat/features/status/controller/status_controller.dart';
import 'package:worship_chat/features/status/screens/view_status_screen.dart';
import 'package:worship_chat/features/status/widgets/status_stories_strip.dart';
import 'package:worship_chat/models/event.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_gallery_image.dart';
import 'package:worship_chat/router.dart';

class _FakeEditTestGroupController extends Fake implements GroupController {
  @override
  Future<List<int>> getTakenPriorities({
    required String queendom,
    required String position,
    String? excludeGroupId,
  }) async =>
      const [];
}

class _FakeDashboardEventRepository implements EventRepository {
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

class _FakeStatusController extends Fake implements StatusController {
  @override
  Future<void> markStatusAsSeen({
    required String statusId,
    required String viewerUid,
    required String viewerName,
    String? viewerProfilePic,
  }) async {}

  @override
  Future<bool> toggleLike({
    required String statusId,
    required String likerUid,
    required String likerName,
    String? likerProfilePic,
  }) async =>
      true;

  @override
  Stream<Map<String, dynamic>> getLikesStream(String statusId) =>
      Stream.value(const {});

  @override
  Stream<List<Map<String, dynamic>>> getStatusViewers(String statusId) =>
      Stream.value(const []);
}

void main() {
  tearDown(() => AppCapabilities.debugOverride = null);

  group('Adaptive Platform Features & Navigation Tests', () {
    test('AppCapabilities correctly sets chatEnabled to false for macOS, Windows, and Tablets', () {
      // macOS desktop
      final macosCap = AppCapabilities(platform: TargetPlatform.macOS, isTablet: false);
      expect(macosCap.chatEnabled, isFalse);
      expect(macosCap.notificationsEnabled, isFalse);
      expect(macosCap.isDesktop, isTrue);

      // Windows desktop
      final winCap = AppCapabilities(platform: TargetPlatform.windows, isTablet: false);
      expect(winCap.chatEnabled, isFalse);
      expect(winCap.notificationsEnabled, isFalse);
      expect(winCap.isDesktop, isTrue);

      // Android tablet
      final androidTabletCap = AppCapabilities(platform: TargetPlatform.android, isTablet: true);
      expect(androidTabletCap.chatEnabled, isFalse);
      expect(androidTabletCap.notificationsEnabled, isFalse);
      expect(androidTabletCap.isTablet, isTrue);

      // iOS iPad / tablet
      final iosTabletCap = AppCapabilities(platform: TargetPlatform.iOS, isTablet: true);
      expect(iosTabletCap.chatEnabled, isFalse);
      expect(iosTabletCap.notificationsEnabled, isFalse);
      expect(iosTabletCap.isTablet, isTrue);

      // Android mobile phone retains chat
      final androidPhoneCap = AppCapabilities(platform: TargetPlatform.android, isTablet: false);
      expect(androidPhoneCap.chatEnabled, isTrue);
      expect(androidPhoneCap.notificationsEnabled, isTrue);
    });

    testWidgets('HomeScreen on desktop/tablet presents 3 tabs without Chats, Groups, or Chat FAB', (tester) async {
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.macOS,
        isTablet: false,
      );

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            galleryGroupsProvider.overrideWith((_) => Stream.value(<GroupModel>[])),
          ],
          child: const MaterialApp(
            home: HomeScreen(initialIndex: 0),
          ),
        ),
      );
      await tester.pump();

      // Header indicates Worship Gallery
      expect(find.text('Worship Gallery'), findsOneWidget);

      // Core 3 tabs exist in side navigation rail
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Pooja'), findsWidgets);
      expect(find.text('Rashmika'), findsWidgets);
      expect(find.text('Groups'), findsNothing);
      expect(find.text('Gallery'), findsNothing);

      // Chat tab and chat action button are absent
      expect(find.text('Chats'), findsNothing);
      expect(find.byIcon(Icons.comment), findsNothing);
    });

    testWidgets('HomeScreen wide layout (>= 720px) uses royal Side Navigation Rail', (tester) async {
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.windows,
        isTablet: false,
      );

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            galleryGroupsProvider.overrideWith((_) => Stream.value(<GroupModel>[])),
          ],
          child: const MaterialApp(
            home: HomeScreen(initialIndex: 0),
          ),
        ),
      );
      await tester.pump();

      // Wide layout displays the royal Side Navigation Rail without crown crest icon
      expect(find.text('Worship Gallery'), findsWidgets);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Groups'), findsNothing);
      expect(find.text('Gallery'), findsNothing);
      expect(find.byType(FaIcon), findsNothing);
    });

    testWidgets('HomeScreen compact layout (< 720px) uses modern Bottom Navigation Bar', (tester) async {
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.android,
        isTablet: true,
      );

      tester.view.physicalSize = const Size(600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            galleryGroupsProvider.overrideWith((_) => Stream.value(<GroupModel>[])),
          ],
          child: const MaterialApp(
            home: HomeScreen(initialIndex: 0),
          ),
        ),
      );
      await tester.pump();

      // Compact layout renders all 3 tabs in the modern bottom bar (icon & photo only)
      expect(find.text('Home'), findsNothing); // icon/photo-only without text labels
      expect(find.bySemanticsLabel('Home'), findsOneWidget);
      expect(find.byIcon(Icons.groups_rounded), findsNothing);
      expect(find.byIcon(Icons.photo_library_rounded), findsNothing);
      expect(find.text('Gallery'), findsNothing);
      expect(find.text('Chats'), findsNothing);
    });

    testWidgets('HomeScreen defaults to index 0 on desktop/tablet when initialIndex is omitted', (tester) async {
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.macOS,
        isTablet: false,
      );

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            galleryGroupsProvider.overrideWith((_) => Stream.value(<GroupModel>[])),
          ],
          child: const MaterialApp(
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Chats'), findsNothing);
    });

    test('HomeScreen tab index logic selects Chats (index 1) for mobile and Home (index 0) for gallery', () {
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.android,
        isTablet: false,
      );
      expect(AppCapabilities.current.chatEnabled ? 1 : 0, equals(1));

      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.macOS,
        isTablet: false,
      );
      expect(AppCapabilities.current.chatEnabled ? 1 : 0, equals(0));
    });

    testWidgets(
      'QueendomGroupCard and QueendomSearchView hide unread badges and Has Unseen filter on desktop',
      (tester) async {
        final testGroup = GroupModel(
          senderId: 'user1',
          name: 'Shilpa Shetty',
          groupId: 'grp_shilpa',
          lastMessage: 'All Hail',
          groupPic: '',
          membersUid: const ['user1'],
          fcmTokens: const [],
          unseenMessages: const {'user1': true},
          position: 'Golden Blossom Goddess',
          family: 'None',
          livingPlace: 'GOLDEN SANCTUM OF GOLDEN BLOSSOM GODDESS SHILPA SHETTY',
        );

        Finder redDotFinder() => find.byWidgetPredicate((widget) {
              if (widget is Container) {
                final deco = widget.decoration;
                if (deco is BoxDecoration) {
                  return deco.shape == BoxShape.circle &&
                      (deco.color == Colors.redAccent ||
                          deco.color == Colors.red);
                }
              }
              return false;
            });

        // 1. Mobile phone shows the unread dot on QueendomGroupCard and Has Unseen chip
        AppCapabilities.debugOverride = const AppCapabilities(
          platform: TargetPlatform.android,
          isTablet: false,
        );
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    QueendomGroupCard(
                      group: testGroup,
                      accentColor: const Color(0xFFFFD700),
                      hasUnseen: true,
                    ),
                    Expanded(
                      child: QueendomSearchView(
                        realmName: 'Queen Pooja',
                        realmThemeColor: const Color(0xFFFFD700),
                        allGroups: [testGroup],
                        onClose: () {},
                        cardBuilder: (_, g, color, hasUnseen, _, _) =>
                            QueendomGroupCard(
                          group: g,
                          accentColor: color,
                          hasUnseen: hasUnseen,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(redDotFinder(), findsAtLeastNWidgets(1));
        expect(find.text('Has Unseen'), findsOneWidget);

        // 2. macOS and Windows hide unread dots and Has Unseen chip
        for (final desktopPlatform in const [
          TargetPlatform.macOS,
          TargetPlatform.windows,
        ]) {
          AppCapabilities.debugOverride = AppCapabilities(
            platform: desktopPlatform,
            isTablet: false,
          );
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(
                home: Scaffold(
                  body: Column(
                    children: [
                      QueendomGroupCard(
                        group: testGroup,
                        accentColor: const Color(0xFFFFD700),
                        hasUnseen: true,
                      ),
                      Expanded(
                        child: QueendomSearchView(
                          realmName: 'Queen Pooja',
                          realmThemeColor: const Color(0xFFFFD700),
                          allGroups: [testGroup],
                          onClose: () {},
                          cardBuilder: (_, g, color, hasUnseen, _, _) =>
                              QueendomGroupCard(
                            group: g,
                            accentColor: color,
                            hasUnseen: hasUnseen,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(redDotFinder(), findsNothing);
          expect(find.text('Has Unseen'), findsNothing);
        }
      },
    );

    testWidgets(
      'QueendomGroupCard exposes Edit Group option on desktop apps too',
      (tester) async {
        final parentGroup = GroupModel(
          senderId: 'user1',
          name: 'Shilpa Shetty',
          groupId: 'grp_shilpa_edit',
          lastMessage: 'All Hail',
          groupPic: '',
          membersUid: const ['user1'],
          fcmTokens: const [],
          unseenMessages: const {},
          queendom: 'Queen Pooja',
          position: 'Golden Blossom Goddess',
          family: 'None',
          priority: 1,
          order: 1,
          livingPlace: 'GOLDEN SANCTUM OF GOLDEN BLOSSOM GODDESS SHILPA SHETTY',
          wish: 'All Hail Golden Blossom Goddess Shilpa Shetty',
        );
        final subGroup = GroupModel(
          senderId: 'user1',
          name: 'Nora Fatehi',
          groupId: 'grp_nora_sub',
          lastMessage: '',
          groupPic: '',
          membersUid: const ['user1'],
          fcmTokens: const [],
          unseenMessages: const {},
          queendom: 'Queen Pooja',
          position: 'Queen',
          family: 'None',
          parentGroupId: 'grp_shilpa_edit',
          parentGroupName: 'Shilpa Shetty',
          isSubGroup: true,
          subGroupType: 'wife',
          livingPlace: 'GOLDEN SANCTUM OF GOLDEN BLOSSOM GODDESS SHILPA SHETTY',
        );

        // Mobile phone hides the desktop Edit Group card button
        AppCapabilities.debugOverride = const AppCapabilities(
          platform: TargetPlatform.android,
          isTablet: false,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              groupControllerProvider
                  .overrideWithValue(_FakeEditTestGroupController()),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: QueendomGroupCard(
                  group: parentGroup,
                  accentColor: const Color(0xFFFFD700),
                  hasUnseen: false,
                  subGroups: [subGroup],
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.byTooltip('Edit Group'), findsNothing);

        // macOS desktop shows Edit Group button on QueendomGroupCard and opens EditGroupScreen
        AppCapabilities.debugOverride = const AppCapabilities(
          platform: TargetPlatform.macOS,
          isTablet: false,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              groupControllerProvider
                  .overrideWithValue(_FakeEditTestGroupController()),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: QueendomGroupCard(
                  group: parentGroup,
                  accentColor: const Color(0xFFFFD700),
                  hasUnseen: false,
                  subGroups: [subGroup],
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.byTooltip('Edit Group'), findsOneWidget);

        await tester.tap(find.byTooltip('Edit Group'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(EditGroupScreen), findsOneWidget);
        expect(find.text('Shilpa Shetty'), findsOneWidget);

        // Pop back to card via Back button
        await tester.tap(find.byTooltip('Back'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.byType(EditGroupScreen), findsNothing);

        // Right-clicking sub-group bubble opens desktop context menu with Edit Group
        final subFinder = find.text('Nora Fatehi');
        final subCenter = tester.getCenter(subFinder);
        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await gesture.addPointer(location: subCenter);
        await gesture.down(subCenter);
        await gesture.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Open Gallery'), findsOneWidget);
        expect(find.text('Edit Group'), findsOneWidget);

        await tester.tap(find.text('Edit Group'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.byType(EditGroupScreen), findsOneWidget);
        expect(find.text('Nora Fatehi'), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.byType(EditGroupScreen), findsNothing);
      },
    );

    testWidgets(
      'GalleryHomeScreen cards expose Edit Group option on desktop apps too',
      (tester) async {
        final parentGroup = GroupModel(
          senderId: 'user1',
          name: 'Shilpa Shetty',
          groupId: 'grp_shilpa_edit_gallery',
          lastMessage: 'All Hail',
          groupPic: '',
          membersUid: const ['user1'],
          fcmTokens: const [],
          unseenMessages: const {},
          queendom: 'Queen Pooja',
          position: 'Golden Blossom Goddess',
          family: 'None',
          priority: 1,
          order: 1,
          livingPlace: 'GOLDEN SANCTUM OF GOLDEN BLOSSOM GODDESS SHILPA SHETTY',
          wish: 'All Hail Golden Blossom Goddess Shilpa Shetty',
        );

        AppCapabilities.debugOverride = const AppCapabilities(
          platform: TargetPlatform.windows,
          isTablet: false,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              galleryGroupsProvider
                  .overrideWith((_) => Stream.value([parentGroup])),
              groupControllerProvider
                  .overrideWithValue(_FakeEditTestGroupController()),
            ],
            child: const MaterialApp(
              home: Scaffold(
                body: GalleryHomeScreen(showAppBar: false),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byTooltip('Edit Group'), findsOneWidget);

        await tester.tap(find.byTooltip('Edit Group'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(EditGroupScreen), findsOneWidget);
        expect(find.text('Shilpa Shetty'), findsOneWidget);
      },
    );

    testWidgets(
      'DashboardPage shows Status and Recent Gallery Photos on macOS & Windows, but not on mobile phone',
      (tester) async {
        final testGroup = GroupModel(
          senderId: 'user1',
          name: 'Rashmika Mandanna',
          groupId: 'grp_rashmika_dash',
          lastMessage: 'All Hail',
          groupPic: '',
          membersUid: const ['user1'],
          fcmTokens: const [],
          unseenMessages: const {},
          queendom: 'Queen Rashmika',
          position: 'Queen',
          family: 'None',
          priority: 1,
          order: 1,
          livingPlace: 'ROYAL PALACE',
          wish: 'All Hail Queen Rashmika',
        );
        final recentImage = GroupGalleryImage(
          imageId: 'img_recent_1',
          groupId: testGroup.groupId,
          imageUrl: '',
          uploadedBy: 'user1',
          uploadedByName: 'Devotee',
          uploadedAt: DateTime(2026, 12, 8, 12, 0),
        );
        final sampleStatuses = [
          <String, dynamic>{
            'uid': 'other_uid',
            'statusId': 'st_1',
            'userName': 'Temple Chronicle',
            'profilePic': '',
            'statusUrl': '',
            'mediaType': 'image',
            'timeCreated': DateTime.now().millisecondsSinceEpoch,
            'seenBy': <String, dynamic>{},
          },
        ];

        for (final platform in [
          TargetPlatform.macOS,
          TargetPlatform.windows,
        ]) {
          AppCapabilities.debugOverride = AppCapabilities(
            platform: platform,
            isTablet: false,
          );

          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey(platform),
              overrides: [
                eventRepositoryProvider
                    .overrideWithValue(_FakeDashboardEventRepository()),
                statusControllerProvider
                    .overrideWithValue(_FakeStatusController()),
              ],
              child: MaterialApp(
                onGenerateRoute: generateRoute,
                home: Scaffold(
                  body: DashboardPage(
                    overrideStatuses: sampleStatuses,
                    overrideGalleryGroups: [testGroup],
                    overrideGalleryImages: [recentImage],
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          expect(find.text('STATUS'), findsOneWidget);
          expect(find.byType(StatusStoriesStrip), findsOneWidget);
          expect(find.text('My Story'), findsOneWidget);
          expect(find.text('Temple Chronicle'), findsOneWidget);

          expect(find.text('RECENT GALLERY PHOTOS'), findsOneWidget);
          expect(find.byType(RecentGalleryPhotosSection), findsOneWidget);
          expect(
            find.byWidgetPredicate(
              (w) => w is Hero && w.tag == 'recent_gallery_${recentImage.imageId}',
            ),
            findsOneWidget,
          );
        }

        // Mobile phone keeps Status & Recent Gallery Photos on the Chats tab.
        AppCapabilities.debugOverride = const AppCapabilities(
          platform: TargetPlatform.android,
          isTablet: false,
        );
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('android_phone'),
            overrides: [
              eventRepositoryProvider
                  .overrideWithValue(_FakeDashboardEventRepository()),
            ],
            child: MaterialApp(
              onGenerateRoute: generateRoute,
              home: Scaffold(
                body: DashboardPage(
                  overrideStatuses: sampleStatuses,
                  overrideGalleryGroups: [testGroup],
                  overrideGalleryImages: [recentImage],
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('STATUS'), findsNothing);
        expect(find.byType(StatusStoriesStrip), findsNothing);
        expect(find.text('RECENT GALLERY PHOTOS'), findsNothing);
        expect(find.byType(RecentGalleryPhotosSection), findsNothing);
      },
    );

    testWidgets(
      'Desktop Dashboard Status opens Add Story desktop sheet without Camera and opens ViewStatusesScreen without chat reply controls',
      (tester) async {
        final sampleStatuses = [
          <String, dynamic>{
            'uid': 'other_uid',
            'statusId': 'st_desktop_1',
            'userName': 'Sakura Haruno',
            'profilePic': '',
            'statusUrl': '',
            'mediaType': 'image',
            'timeCreated': DateTime.now().millisecondsSinceEpoch,
            'seenBy': <String, dynamic>{},
          },
        ];

        AppCapabilities.debugOverride = const AppCapabilities(
          platform: TargetPlatform.macOS,
          isTablet: false,
        );

        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('macos_status_viewer'),
            overrides: [
              eventRepositoryProvider
                  .overrideWithValue(_FakeDashboardEventRepository()),
              statusControllerProvider
                  .overrideWithValue(_FakeStatusController()),
            ],
            child: MaterialApp(
              onGenerateRoute: generateRoute,
              home: Scaffold(
                body: DashboardPage(
                  overrideStatuses: sampleStatuses,
                  overrideGalleryGroups: const [],
                  overrideGalleryImages: const [],
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // 1. Desktop Add Story picker hides Camera and offers Photo & Video.
        await tester.tap(find.text('Add Story'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text('Add to status'), findsOneWidget);
        expect(find.text('Photo'), findsOneWidget);
        expect(find.text('Video'), findsOneWidget);
        expect(find.text('Camera'), findsNothing);

        // Dismiss modal bottom sheet.
        Navigator.of(tester.element(find.text('Add to status'))).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // 2. Tapping a story opens ViewStatusesScreen via generateRoute and hides reply controls.
        await tester.tap(find.text('Sakura Haruno'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byType(ViewStatusesScreen), findsOneWidget);
        expect(find.textContaining('Reply to '), findsNothing);
        expect(find.byIcon(Icons.reply_rounded), findsNothing);
        expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
      },
    );
  });
}
