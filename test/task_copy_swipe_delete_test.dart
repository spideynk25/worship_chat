import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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

  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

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
}
