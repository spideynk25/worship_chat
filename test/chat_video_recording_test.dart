import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/camera_screen.dart';
import 'package:worship_chat/features/chat/controller/chat_controller.dart';
import 'package:worship_chat/features/chat/widgets/one_to_one_bottom_chat_field_widget.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/features/group/widgets/group_bottom_chat_field_widget.dart';

class _FakeChatController extends Fake implements ChatController {}

class _FakeGroupController extends Fake implements GroupController {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('chat_video_rec_test_');
  });

  tearDown(() async {
    AppCapabilities.debugOverride = null;
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets(
    'CameraScreen keeps video type for non-.mp4 recordings (.temp / .mov) from system video fallback',
    (tester) async {
      final recordedFile = File(p.join(tempDir.path, 'REC_12345.temp'))
        ..writeAsBytesSync(const [0, 0, 0, 24, 102, 116, 121, 112]);

      Map<String, dynamic>? poppedResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  poppedResult = await Navigator.push<Map<String, dynamic>>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CameraScreen(
                        camerasLoader: () async => const [],
                        systemVideoFallback: () async => XFile(recordedFile.path),
                      ),
                    ),
                  );
                },
                child: const Text('Open Camera'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Camera'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // In VM tests where the camera controller cannot initialize natively,
      // fallback exposes the 'Record Video' button cleanly.
      expect(find.text('Record Video'), findsOneWidget);
      await tester.tap(find.text('Record Video'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byIcon(Icons.send), findsOneWidget);
      await tester.tap(find.byIcon(Icons.send));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(poppedResult, isNotNull);
      expect(poppedResult!['type'], 'video');
      expect((poppedResult!['file'] as File).path, recordedFile.path);
    },
  );

  testWidgets('recordVideoFromCamera rejects missing or zero-byte video files', (
    tester,
  ) async {
    final emptyFile = File(p.join(tempDir.path, 'empty.mp4'))
      ..writeAsBytesSync(const []);
    final missingPath = p.join(tempDir.path, 'missing.mp4');

    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    final ctx = tester.element(find.byType(Scaffold));

    final emptyResult = await recordVideoFromCamera(
      ctx,
      pickerOverride: () async => XFile(emptyFile.path),
    );
    expect(emptyResult, isNull);

    final missingResult = await recordVideoFromCamera(
      ctx,
      pickerOverride: () async => XFile(missingPath),
    );
    expect(missingResult, isNull);
  });

  testWidgets(
    'OneToOne & Group chat Share Content sheets expose Record Video option on mobile',
    (tester) async {
      AppCapabilities.debugOverride = const AppCapabilities(
        platform: TargetPlatform.android,
        isTablet: false,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            chatControllerProvider.overrideWithValue(_FakeChatController()),
            groupControllerProvider.overrideWithValue(_FakeGroupController()),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OneToOneBottomChatFieldWidget(
                    receiverUserId: 'r1',
                    fcmToken: '',
                    unseenCount: false,
                    chatBackgroundUrl: '',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byIcon(Icons.attach_file_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Record Video'), findsOneWidget);
      expect(find.text('Video'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            chatControllerProvider.overrideWithValue(_FakeChatController()),
            groupControllerProvider.overrideWithValue(_FakeGroupController()),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  GroupBottomChatFieldWidget(
                    groupId: 'g1',
                    fcmToken: [],
                    receiverIds: ['u1'],
                    groupName: 'Test Group',
                    type: 'group',
                    queendom: 'Queen Pooja',
                    wish: '',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byIcon(Icons.attach_file_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Record Video'), findsOneWidget);
      expect(find.text('Video'), findsOneWidget);
    },
  );
}
