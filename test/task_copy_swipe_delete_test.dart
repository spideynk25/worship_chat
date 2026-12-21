import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/common/utils/image_clipboard_service.dart';
import 'package:worship_chat/features/dashboard/controller/todo_controller.dart';
import 'package:worship_chat/features/dashboard/providers/todo_providers.dart';
import 'package:worship_chat/features/dashboard/screens/subtask_page.dart';
import 'package:worship_chat/features/dashboard/widgets/task_item_actions_helper.dart';
import 'package:worship_chat/features/dashboard/widgets/todo_page.dart';
import 'package:worship_chat/models/subtasks.dart';
import 'package:worship_chat/models/todo.dart';

class _FakeTodoController extends TodoController {
  final List<String> deletedTodoIds = [];
  final List<String> deletedSubtaskIds = [];
  final List<({String parentTaskId, String title, String description, List<String> photoUrls})>
      createdSubtasks = [];
  final List<({String id, String title, String? description, List<String>? photoUrls, String parentTaskId})>
      updatedSubtasks = [];
  List<String> nextUploadUrls = const [];

  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  @override
  Future<List<String>> uploadSubtaskPhotos(List<File> files) async {
    if (nextUploadUrls.isNotEmpty) return nextUploadUrls;
    return files.map((f) => f.path).toList();
  }

  @override
  Future<void> createSubtask({
    required String parentTaskId,
    required String title,
    String description = '',
    List<String> photoUrls = const [],
  }) async {
    createdSubtasks.add((
      parentTaskId: parentTaskId,
      title: title,
      description: description,
      photoUrls: photoUrls,
    ));
  }

  @override
  Future<void> updateSubtask({
    required String id,
    required String title,
    String? description,
    bool? completed,
    List<String>? photoUrls,
    required String parentTaskId,
  }) async {
    updatedSubtasks.add((
      id: id,
      title: title,
      description: description,
      photoUrls: photoUrls,
      parentTaskId: parentTaskId,
    ));
  }

  @override
  Future<void> deleteTodo(String id) async {
    deletedTodoIds.add(id);
  }

  @override
  Future<void> deleteSubtask(String id, String parentTaskId) async {
    deletedSubtaskIds.add('$parentTaskId:$id');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('formatTaskCopyText', () {
    test('formats title alone or title with description cleanly', () {
      expect(formatTaskCopyText(title: '  Offer flowers  '), 'Offer flowers');
      expect(
        formatTaskCopyText(
          title: '  Morning Wish  ',
          description: '  Send before 11 AM  ',
        ),
        'Morning Wish\nSend before 11 AM',
      );
      expect(
        formatTaskCopyText(title: '', description: '  Only notes  '),
        'Only notes',
      );
    });
  });

  group('TodoPage long-press copy & swipe-to-delete', () {
    testWidgets('long press copies task title and description to clipboard',
        (tester) async {
      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = (call.arguments as Map)['text'] as String?;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final todosController = StreamController<List<TodoModel>>.broadcast();
      addTearDown(todosController.close);
      final fakeController = _FakeTodoController();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            todoControllerProvider.overrideWith(() => fakeController),
            todosStreamProvider.overrideWith((ref) => todosController.stream),
          ],
          child: const MaterialApp(home: TodoPage()),
        ),
      );

      todosController.add([
        TodoModel(
          id: 'todo_1',
          title: 'Royal Decoration',
          description: 'Gold lamps and roses',
          createdBy: 'u1',
        ),
      ]);
      await tester.pumpAndSettle();

      await tester.longPress(find.text('Royal Decoration'));
      await tester.pumpAndSettle();

      expect(copiedText, 'Royal Decoration\nGold lamps and roses');
      expect(find.text('Task copied'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'swipe to delete prompts confirmation, cancels safely, and deletes cleanly on confirm',
        (tester) async {
      final todosController = StreamController<List<TodoModel>>.broadcast();
      addTearDown(todosController.close);
      final fakeController = _FakeTodoController();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            todoControllerProvider.overrideWith(() => fakeController),
            todosStreamProvider.overrideWith((ref) => todosController.stream),
          ],
          child: const MaterialApp(home: TodoPage()),
        ),
      );

      todosController.add([
        TodoModel(
          id: 'todo_1',
          title: 'Prepare Garland',
          description: 'Jasmine',
          createdBy: 'u1',
        ),
      ]);
      await tester.pumpAndSettle();

      // Swipe end-to-start -> opens confirmation dialog
      await tester.drag(
        find.byKey(const ValueKey('todo_todo_1')),
        const Offset(-500, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text('Delete Task'), findsOneWidget);

      // Cancel restores item without calling deleteTodo
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(fakeController.deletedTodoIds, isEmpty);
      expect(find.text('Prepare Garland'), findsOneWidget);

      // Swipe again and confirm deletion (stream hasn't emitted yet -> must not throw)
      await tester.drag(
        find.byKey(const ValueKey('todo_todo_1')),
        const Offset(-500, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.bySubtype<AlertDialog>(),
          matching: find.text('Delete'),
        ),
      );
      await tester.pumpAndSettle();

      expect(fakeController.deletedTodoIds, ['todo_1']);
      expect(find.text('Prepare Garland'), findsNothing);
      expect(find.text('Task deleted'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('SubtasksPage long-press copy & swipe-to-delete', () {
    testWidgets(
        'long press copies subtask, popup menu Copy copies, and swipe deletes cleanly',
        (tester) async {
      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = (call.arguments as Map)['text'] as String?;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final subtasksController =
          StreamController<List<SubtaskModel>>.broadcast();
      addTearDown(subtasksController.close);
      final fakeController = _FakeTodoController();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            todoControllerProvider.overrideWith(() => fakeController),
            subtasksStreamProvider('todo_1')
                .overrideWith((ref) => subtasksController.stream),
          ],
          child: const MaterialApp(
            home: SubtasksPage(taskId: 'todo_1', taskTitle: 'Festival Prep'),
          ),
        ),
      );

      subtasksController.add([
        SubtaskModel(
          id: 'sub_1',
          title: 'Light Diyas',
          description: 'By 6:30 PM',
          parentTaskId: 'todo_1',
        ),
      ]);
      await tester.pumpAndSettle();

      // Long press copies subtask
      await tester.longPress(find.text('Light Diyas'));
      await tester.pumpAndSettle();
      expect(copiedText, 'Light Diyas\nBy 6:30 PM');
      expect(find.text('Subtask copied'), findsOneWidget);

      // PopupMenu Copy also copies cleanly
      copiedText = null;
      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(copiedText, 'Light Diyas\nBy 6:30 PM');

      // Swipe end-to-start -> confirm dialog -> Delete removes immediately & calls controller
      await tester.drag(
        find.byKey(const ValueKey('subtask_sub_1')),
        const Offset(-500, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text('Delete Subtask'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.bySubtype<AlertDialog>(),
          matching: find.text('Delete'),
        ),
      );
      await tester.pumpAndSettle();

      expect(fakeController.deletedSubtaskIds, ['todo_1:sub_1']);
      expect(find.text('Light Diyas'), findsNothing);
      expect(find.text('Subtask deleted'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('SubtasksPage photo attachments', () {
    File createSamplePng(Directory dir, String name) {
      const pngBytes = <int>[
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
        0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
        0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
        0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
        0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
        0x42, 0x60, 0x82,
      ];
      return File('${dir.path}/$name')..writeAsBytesSync(pngBytes);
    }

    test('SubtaskModel serializes photoUrls in toFirestore and copyWith', () {
      final base = SubtaskModel(
        id: 's1',
        title: 'Arrange flowers',
        parentTaskId: 't1',
        photoUrls: const ['https://example.com/a.jpg'],
      );
      expect(base.toFirestore()['photoUrls'], ['https://example.com/a.jpg']);

      final updated = base.copyWith(
        photoUrls: const ['https://example.com/a.jpg', 'https://example.com/b.jpg'],
      );
      expect(updated.photoUrls.length, 2);
      expect(updated.title, 'Arrange flowers');
    });

    testWidgets(
        'can attach photo when creating a subtask, quick-attach on existing subtask, view full screen, and remove in edit',
        (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('subtask_photo_test_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));
      final sample1 = createSamplePng(tmpDir, 'altar_1.png');
      final sample2 = createSamplePng(tmpDir, 'altar_2.png');

      final subtasksController =
          StreamController<List<SubtaskModel>>.broadcast();
      addTearDown(subtasksController.close);
      final fakeController = _FakeTodoController();

      var pickRound = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            todoControllerProvider.overrideWith(() => fakeController),
            subtasksStreamProvider('todo_1')
                .overrideWith((ref) => subtasksController.stream),
          ],
          child: MaterialApp(
            home: SubtasksPage(
              taskId: 'todo_1',
              taskTitle: 'Temple Decor',
              imagePickerOverride: (_) async {
                pickRound++;
                return pickRound == 1 ? [sample1] : [sample2];
              },
            ),
          ),
        ),
      );

      subtasksController.add(const []);
      await tester.pumpAndSettle();

      // 1. Add subtask with an attached photo
      await tester.tap(find.text('Add Subtask').first);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Subtask Title'),
        'Set flowers',
      );
      await tester.tap(find.text('Attach Photo'));
      await tester.pumpAndSettle();

      final submitBtn = find
          .descendant(
            of: find.byType(ElevatedButton),
            matching: find.text('Add Subtask'),
          )
          .last;
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(fakeController.createdSubtasks.length, 1);
      expect(fakeController.createdSubtasks.single.title, 'Set flowers');
      expect(fakeController.createdSubtasks.single.photoUrls, [sample1.path]);

      // Emit created subtask into stream -> card displays thumbnail
      subtasksController.add([
        SubtaskModel(
          id: 'sub_1',
          title: 'Set flowers',
          parentTaskId: 'todo_1',
          photoUrls: [sample1.path],
        ),
      ]);
      await tester.pumpAndSettle();

      // 2. Quick-attach a 2nd photo from the card action button
      await tester.tap(find.byTooltip('Attach Photo'));
      await tester.pumpAndSettle();

      expect(fakeController.updatedSubtasks.length, 1);
      expect(
        fakeController.updatedSubtasks.single.photoUrls,
        [sample1.path, sample2.path],
      );

      subtasksController.add([
        SubtaskModel(
          id: 'sub_1',
          title: 'Set flowers',
          parentTaskId: 'todo_1',
          photoUrls: [sample1.path, sample2.path],
        ),
      ]);
      await tester.pumpAndSettle();

      // 3. Copy attached photo directly from thumbnail & from full-screen viewer
      final copiedPaths = <String>[];
      const deviceChannel = MethodChannel('worship_chat/device');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(deviceChannel, (call) async {
        if (call.method == 'copyImageToClipboard') {
          final args = Map<String, dynamic>.from(call.arguments as Map);
          copiedPaths.add(args['path']?.toString() ?? '');
          return true;
        }
        return null;
      });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(deviceChannel, null),
      );

      expect(find.byIcon(Icons.copy_rounded), findsNWidgets(2));
      await tester.tap(find.byIcon(Icons.copy_rounded).first);
      await tester.pumpAndSettle();
      expect(copiedPaths, [sample1.path]);
      expect(find.text('Image copied to clipboard'), findsOneWidget);

      // Dismiss snackbar cleanly before testing viewer copy button
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      // 4. Tap thumbnail to open full-screen viewer, verify counter, & copy image
      await tester.tap(find.byType(Image).first);
      await tester.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);

      await tester.tap(find.text('Copy Image'));
      await tester.pumpAndSettle();
      expect(copiedPaths, [sample1.path, sample1.path]);

      await tester.tap(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byIcon(Icons.close_rounded),
        ),
      );
      await tester.pumpAndSettle();

      // 5. Open Edit sheet and remove one attached photo
      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.close_rounded).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(fakeController.updatedSubtasks.last.photoUrls, [sample2.path]);
      expect(tester.takeException(), isNull);
    });

    test('ImageClipboardService resolves remote image via resolver and invokes native clipboard', () async {
      final tempDir = Directory.systemTemp.createTempSync('img_clip_unit_');
      addTearDown(() => tempDir.deleteSync(recursive: true));
      final cachedFile = File('${tempDir.path}/remote_subtask.png')
        ..writeAsBytesSync(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);

      final invokedPaths = <String>[];
      const deviceChannel = MethodChannel('worship_chat/device');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(deviceChannel, (call) async {
        if (call.method == 'copyImageToClipboard') {
          final args = Map<String, dynamic>.from(call.arguments as Map);
          invokedPaths.add(args['path']?.toString() ?? '');
          return true;
        }
        return null;
      });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(deviceChannel, null),
      );

      final ok = await ImageClipboardService.copyImage(
        'https://res.cloudinary.com/demo/image/upload/sample.png',
        pathResolverOverride: (_) async => cachedFile.path,
      );
      expect(ok, isTrue);
      expect(invokedPaths, [cachedFile.path]);
    });
  });
}
