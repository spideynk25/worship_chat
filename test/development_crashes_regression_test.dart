import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:worship_chat/common/providers/mutable_state_notifier.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/sliver_icon_tab_bar.dart';
import 'package:worship_chat/features/home/widgets/home_birthday_deities_app_bar_bottom.dart';
import 'package:worship_chat/models/event.dart';
import 'package:worship_chat/models/user_model.dart';

final _testDisplayImageProvider =
    NotifierProvider<MutableStateNotifier<bool>, bool>(
  () => MutableStateNotifier<bool>(() => true),
);

class _InitStateProviderGuardWidget extends ConsumerStatefulWidget {
  const _InitStateProviderGuardWidget();

  @override
  ConsumerState<_InitStateProviderGuardWidget> createState() =>
      _InitStateProviderGuardWidgetState();
}

class _InitStateProviderGuardWidgetState
    extends ConsumerState<_InitStateProviderGuardWidget> {
  Future<void> _loadPreference() async {
    final displayImage = await readDisplayImagePreference();
    if (!mounted) return;
    runSafelyAfterBuild(
      () => mounted,
      () => ref.read(_testDisplayImageProvider.notifier).set(displayImage),
    );
  }

  @override
  void initState() {
    super.initState();
    // Exercise both direct initState() call AND post-frame call with an
    // already-open Hive 'displayImage' box.
    _loadPreference();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadPreference();
    });
  }

  @override
  Widget build(BuildContext context) {
    final visible = ref.watch(_testDisplayImageProvider);
    return Text('display:$visible');
  }
}

class _MockUserBox implements Box<UserModel> {
  final Map<dynamic, UserModel> store = {};
  int putCount = 0;
  int deleteCount = 0;
  bool throwPathNotFoundOnPut = false;
  bool throwPathNotFoundOnDelete = false;

  @override
  UserModel? get(key, {UserModel? defaultValue}) => store[key] ?? defaultValue;

  @override
  bool containsKey(key) => store.containsKey(key);

  @override
  Future<void> put(key, UserModel value) async {
    putCount++;
    if (throwPathNotFoundOnPut) {
      throw const PathNotFoundException(
        '/data/user/0/com.app/app_flutter/userbox.hivec',
        OSError('No such file or directory', 2),
      );
    }
    store[key] = value;
  }

  @override
  Future<void> delete(key) async {
    deleteCount++;
    if (throwPathNotFoundOnDelete) {
      throw const PathNotFoundException(
        '/data/user/0/com.app/app_flutter/userbox.hivec',
        OSError('No such file or directory', 2),
      );
    }
    store.remove(key);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SliverTabHost extends StatefulWidget {
  const _SliverTabHost();

  @override
  State<_SliverTabHost> createState() => _SliverTabHostState();
}

class _SliverTabHostState extends State<_SliverTabHost>
    with SingleTickerProviderStateMixin {
  late final TabController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const tabs = <IconTabItem>[
      (
        icon: Icons.perm_media_outlined,
        activeIcon: Icons.perm_media_rounded,
        label: 'Media',
      ),
      (
        icon: Icons.link_outlined,
        activeIcon: Icons.link_rounded,
        label: 'Links',
      ),
      (
        icon: Icons.group_outlined,
        activeIcon: Icons.group_rounded,
        label: 'Members',
      ),
    ];

    return CustomScrollView(
      slivers: [
        SliverPersistentHeader(
          pinned: true,
          delegate: SliverIconTabBarDelegate(
            controller: _controller,
            color: const Color(0xFFFFD700),
            tabs: tabs,
            textScaleFactor: MediaQuery.textScalerOf(context).scale(11) / 11,
          ),
        ),
      ],
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Development screen crash regression suite', () {
    testWidgets(
      'runSafelyAfterBuild prevents Riverpod provider modification during initState even with pre-opened Hive box',
      (tester) async {
        Directory? tempDir;
        await tester.runAsync(() async {
          tempDir = await Directory.systemTemp.createTemp('wc_crash_reg_');
          Hive.init(tempDir!.path);
          final box = await Hive.openBox('displayImage');
          await box.put('displayImage', false);
        });

        try {
          expect(
            SchedulerBinding.instance.schedulerPhase,
            SchedulerPhase.idle,
          );

          await tester.pumpWidget(
            const ProviderScope(
              child: MaterialApp(
                home: Scaffold(body: _InitStateProviderGuardWidget()),
              ),
            ),
          );
          await tester.pump();

          expect(tester.takeException(), isNull);
          expect(find.text('display:false'), findsOneWidget);
        } finally {
          await tester.runAsync(() async {
            await Hive.close();
            if (tempDir != null && await tempDir!.exists()) {
              await tempDir!.delete(recursive: true);
            }
          });
        }
      },
    );

    test(
      'userBox safe cache helpers deduplicate identical profiles, serialize writes, and absorb PathNotFoundException',
      () async {
        expect(userBoxCompactionStrategy(1, 50), isFalse);
        expect(userBoxCompactionStrategy(1, 500), isFalse);
        expect(userBoxCompactionStrategy(1, 501), isTrue);

        final box = _MockUserBox();
        final userA = UserModel(
          uid: 'u1',
          name: 'Priya',
          userName: 'priya',
          email: 'priya@example.com',
          profilePic: 'https://example.com/p.jpg',
          isOnline: true,
          groupId: const ['g1', 'g2'],
          fcmToken: 'tok1',
          lastSeen: DateTime.utc(2026, 12, 10, 12),
        );
        final userADuplicate = UserModel(
          uid: 'u1',
          name: 'Priya',
          userName: 'priya',
          email: 'priya@example.com',
          profilePic: 'https://example.com/p.jpg',
          isOnline: true,
          groupId: const ['g1', 'g2'],
          fcmToken: 'tok1',
          lastSeen: DateTime.utc(2026, 12, 10, 12),
        );

        final wroteFirst =
            await cacheCurrentUserSafely(userA, boxOverride: box);
        final wroteDuplicate =
            await cacheCurrentUserSafely(userADuplicate, boxOverride: box);

        expect(wroteFirst, isTrue);
        expect(wroteDuplicate, isFalse);
        expect(box.putCount, 1);

        // Simulate missing .hivec temp file error during Hive compaction.
        box.throwPathNotFoundOnPut = true;
        final userUpdated = UserModel(
          uid: 'u1',
          name: 'Priya Updated',
          userName: 'priya',
          email: 'priya@example.com',
          profilePic: 'https://example.com/p.jpg',
          isOnline: true,
          groupId: const ['g1', 'g2'],
          fcmToken: 'tok2',
        );

        final wroteOnCompactionErr =
            await cacheCurrentUserSafely(userUpdated, boxOverride: box);
        expect(wroteOnCompactionErr, isFalse);

        // Recovery after transient error still succeeds.
        box.throwPathNotFoundOnPut = false;
        final recovered =
            await cacheCurrentUserSafely(userUpdated, boxOverride: box);
        expect(recovered, isTrue);
        expect(box.get('currentUser')?.name, 'Priya Updated');

        box.throwPathNotFoundOnDelete = true;
        await clearCachedCurrentUserSafely(boxOverride: box);
        expect(box.deleteCount, 1);

        box.throwPathNotFoundOnDelete = false;
        await clearCachedCurrentUserSafely(boxOverride: box);
        expect(box.containsKey('currentUser'), isFalse);
      },
    );

    testWidgets(
      'SliverIconTabBar does not overflow vertically even at 1.35x and 1.8x accessibility text scale',
      (tester) async {
        for (final scale in [1.0, 1.35, 1.8]) {
          await tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: const Scaffold(body: _SliverTabHost()),
              ),
            ),
          );
          await tester.pump();
          expect(
            tester.takeException(),
            isNull,
            reason: 'Expected zero RenderFlex overflow at scale $scale',
          );
        }

        await tester.tap(find.text('Members'));
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ListTile wrapped in Material surface renders cleanly without DecoratedBox background FlutterError',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Material(
                color: const Color(0xFF120E1C),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                ),
                clipBehavior: Clip.antiAlias,
                child: const ListTile(
                  leading: Icon(Icons.calendar_month),
                  title: Text('Date'),
                  subtitle: Text('Fri, Dec 05, 2026'),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.byType(ListTile), findsOneWidget);
      },
    );

    testWidgets(
      'Birthday avatar widgets register onBackgroundImageError for network photos',
      (tester) async {
        final celebrant = Event(
          id: 'bday_net',
          title: "Queen Rashmika's Birthday",
          description: 'Birthday celebration',
          date: DateTime.now(),
          time: const TimeOfDay(hour: 0, minute: 0),
          createdBy: 'admin',
          userId: 'admin',
          isRecurring: true,
          connectedGroupPic: 'https://scontent.cdninstagram.com/v/test.jpg',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              appBar: AppBar(
                bottom: HomeBirthdayDeitiesAppBarBottom(
                  celebrants: [celebrant],
                ),
              ),
              body: AnimatedBirthdayDeityAvatar(
                celebrant: celebrant,
                radius: 24,
              ),
            ),
          ),
        );
        await tester.pump();

        final avatars = tester.widgetList<CircleAvatar>(
          find.byType(CircleAvatar),
        );
        expect(avatars.length, greaterThanOrEqualTo(2));
        for (final avatar in avatars) {
          expect(
            avatar.onBackgroundImageError,
            isNotNull,
            reason:
                'Every CircleAvatar with network image must guard decode errors',
          );
        }
      },
    );
  });
}
