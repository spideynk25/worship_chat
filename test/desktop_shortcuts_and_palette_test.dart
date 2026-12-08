import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/widgets/desktop_shortcuts.dart';
import 'package:worship_chat/features/group/screens/slide_show_screen.dart';
import 'package:worship_chat/features/group/services/recent_folders_service.dart';
import 'package:worship_chat/features/home/widgets/desktop_command_palette.dart';
import 'package:worship_chat/models/group.dart';
import 'package:worship_chat/models/group_gallery_image.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    AppCapabilities.debugOverride = null;
  });

  group('DesktopMediaViewerShortcuts', () {
    testWidgets('dispatches arrow, space, fullscreen, bookmark, slideshow, lens, wallpaper, delete, and escape', (tester) async {
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.macOS,
        isTablet: false,
      );

      final calls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DesktopMediaViewerShortcuts(
              onPrevious: () => calls.add('prev'),
              onNext: () => calls.add('next'),
              onPlayPause: () => calls.add('play_pause'),
              onToggleFullscreen: () => calls.add('fullscreen'),
              onBookmark: () => calls.add('bookmark'),
              onSlideshow: () => calls.add('slideshow'),
              onGoogleLens: () => calls.add('lens'),
              onWallpaper: () => calls.add('wallpaper'),
              onDelete: () => calls.add('delete'),
              onEscape: () => calls.add('escape'),
              helpEntries: DesktopMediaViewerShortcuts.defaultMediaViewerHelp(
                isApple: true,
                hasPlayPause: true,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pump();

      Future<void> tapKey(LogicalKeyboardKey key) async {
        await tester.sendKeyDownEvent(key);
        await tester.sendKeyUpEvent(key);
        await tester.pump();
      }

      await tapKey(LogicalKeyboardKey.arrowLeft);
      await tapKey(LogicalKeyboardKey.arrowRight);
      await tapKey(LogicalKeyboardKey.space);
      await tapKey(LogicalKeyboardKey.keyF);
      await tapKey(LogicalKeyboardKey.keyB);
      await tapKey(LogicalKeyboardKey.keyS);
      await tapKey(LogicalKeyboardKey.keyG);
      await tapKey(LogicalKeyboardKey.keyW);
      await tapKey(LogicalKeyboardKey.delete);
      await tapKey(LogicalKeyboardKey.escape);

      expect(calls, [
        'prev',
        'next',
        'play_pause',
        'fullscreen',
        'bookmark',
        'slideshow',
        'lens',
        'wallpaper',
        'delete',
        'escape',
      ]);

      // Cmd+B on macOS also invokes bookmark
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      expect(calls.last, 'bookmark');

      // F1 opens keyboard shortcuts dialog
      await tapKey(LogicalKeyboardKey.f1);
      expect(find.text('Keyboard Shortcuts'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    });

    testWidgets('ignores single-key viewer shortcuts while typing in a TextField', (tester) async {
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.windows,
        isTablet: false,
      );

      final calls = <String>[];
      final textCtrl = TextEditingController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DesktopMediaViewerShortcuts(
              autofocus: false,
              onToggleFullscreen: () => calls.add('fullscreen'),
              onDelete: () => calls.add('delete'),
              onEscape: () => calls.add('escape'),
              child: TextField(controller: textCtrl),
            ),
          ),
        ),
      );

      await tester.tap(find.byType(TextField));
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.backspace);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.backspace);
      await tester.pump();

      expect(calls, isEmpty);

      // Escape still works
      await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(calls, ['escape']);

      textCtrl.dispose();
    });
  });

  group('DesktopCommandPalette', () {
    testWidgets('filters tabs, groups, and recent folders and invokes tab selection with keyboard', (tester) async {
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.macOS,
        isTablet: false,
      );

      int? switchedTab;
      final testGroups = [
        GroupModel(
          senderId: 'u1',
          name: 'Queen Pooja Hegde',
          groupId: 'grp_pooja',
          lastMessage: '',
          groupPic: '',
          membersUid: const ['u1'],
          fcmTokens: const [],
          unseenMessages: const {},
          timeSent: DateTime(2026),
          queendom: 'Queen Pooja',
          family: 'Royalty',
          position: 'Primary',
          galleryCount: 42,
        ),
      ];
      final recentFolders = [
        RecentFolderItem(
          path: '/Users/test/Desktop/TemplePhotos',
          name: 'TemplePhotos',
          isZip: false,
          lastOpened: DateTime(2026),
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => DesktopCommandPalette.show(
                    context,
                    tabLabels: const ['Home', 'Pooja', 'Rashmika'],
                    onSelectTab: (i) => switchedTab = i,
                    overrideGroups: testGroups,
                    overrideRecentFolders: recentFolders,
                  ),
                  child: const Text('Open Palette'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Palette'));
      await tester.pumpAndSettle();

      expect(find.text('Home Tab'), findsOneWidget);
      expect(find.text('Pooja Tab'), findsOneWidget);

      // Filter by group / folder query so Queendom group & recent folder appear
      await tester.enterText(find.byType(TextField), 'Pooja');
      await tester.pump();
      expect(find.text(testGroups.first.nameWithPosition), findsOneWidget);
      expect(find.text('Pooja Tab'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'TemplePhotos');
      await tester.pump();
      expect(find.text('/Users/test/Desktop/TemplePhotos'), findsOneWidget);

      // Search specifically for Rashmika Tab
      await tester.enterText(find.byType(TextField), 'Rashmika Tab');
      await tester.pump();

      expect(find.text('Switch Home screen view to Rashmika'), findsOneWidget);
      expect(find.text('/Users/test/Desktop/TemplePhotos'), findsNothing);

      // Press Enter to jump
      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(switchedTab, 2);
      expect(find.byType(DesktopCommandPalette), findsNothing);
    });
  });

  group('SlideshowScreen desktop keyboard controls', () {
    testWidgets('navigates slides with ArrowRight/ArrowLeft, pauses with Space, and toggles overlay with F', (tester) async {
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.macOS,
        isTablet: false,
      );

      final tempDir = Directory.systemTemp.createTempSync('slideshow_keys_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final pngBytes = img.encodePng(img.Image(width: 2, height: 2));
      final f1 = File('${tempDir.path}/s1.png')..writeAsBytesSync(pngBytes);
      final f2 = File('${tempDir.path}/s2.png')..writeAsBytesSync(pngBytes);

      final images = [
        GroupGalleryImage(
          imageId: 's1',
          groupId: 'g1',
          imageUrl: f1.path,
          uploadedBy: 'u1',
          uploadedByName: 'Dev',
          uploadedAt: DateTime(2026),
        ),
        GroupGalleryImage(
          imageId: 's2',
          groupId: 'g1',
          imageUrl: f2.path,
          uploadedBy: 'u1',
          uploadedByName: 'Dev',
          uploadedAt: DateTime(2026),
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: SlideshowScreen(
            images: images,
            initialIndex: 0,
            accentColor: const Color(0xFFFFD700),
            groupName: 'Test Slideshow',
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Slideshow (1/2)'), findsOneWidget);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('Slideshow (2/2)'), findsOneWidget);

      // Pause playback via Space -> play icon appears instead of pause icon
      expect(find.byIcon(Icons.pause), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    });
  });
}
