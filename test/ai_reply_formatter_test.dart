import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/services/ai_action_parser.dart';
import 'package:worship_chat/features/assistant/services/ai_context_service.dart';
import 'package:worship_chat/features/assistant/services/ai_reply_formatter.dart';
import 'package:worship_chat/features/assistant/widgets/ai_companion_chat_components.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AiContextService anti-emote and formatting rules', () {
    test('system prompt instructs AI to skip text emotions and use clean formatting',
        () {
      for (final charId in AiCharacterId.values) {
        final prompt = AiContextService.buildSystemPrompt(
          settings: AiAssistantSettings(character: charId),
          snapshot: const AiAppContextSnapshot(),
        );
        expect(prompt, contains('NEVER include written emotions'));
        expect(prompt, contains('Direct Answer & Clean Formatting Rules'));
        expect(prompt, contains('**bold**'));
      }
    });
  });

  group('AiReplyFormatter cleaning and parsing', () {
    test('strips written emotions, stage directions, mood tags, and think blocks',
        () {
      const raw = '''
<think>internal reasoning that should never appear</think>
[MOOD: thinking]
*smiles warmly* Um, here is your answer for **Queen Pooja**!
*tilts head* She has 256 photos (updated today). (nervously)
[happy] Check `Calendar` next.
''';

      final cleaned = AiReplyFormatter.cleanReply(raw);
      expect(cleaned, isNot(contains('internal reasoning')));
      expect(cleaned, isNot(contains('MOOD')));
      expect(cleaned, isNot(contains('*smiles warmly*')));
      expect(cleaned, isNot(contains('*tilts head*')));
      expect(cleaned, isNot(contains('(nervously)')));
      expect(cleaned, isNot(contains('[happy]')));
      expect(cleaned, isNot(startsWith('Um,')));
      expect(cleaned, contains('Here is your answer for **Queen Pooja**!'));
      expect(cleaned, contains('She has 256 photos (updated today).'));
      expect(cleaned, contains('Check `Calendar` next.'));
      expect(
        AiReplyFormatter.cleanReply('Here *smiles warmly* , take this !'),
        'Here, take this!',
      );
    });

    test('preserves legitimate markdown bullets, counts, pinned tags, and code',
        () {
      const raw = '''
### Sanctuary Summary
* **Queen Pooja**: 140 photos (Main Family)
- Next Birthday: Dec 5 (in 1 day) [Pinned]
```dart
final status = "*smiles* inside code stays intact";
```
''';

      final cleaned = AiReplyFormatter.cleanReply(raw);
      expect(cleaned, contains('### Sanctuary Summary'));
      expect(cleaned, contains('* **Queen Pooja**: 140 photos (Main Family)'));
      expect(cleaned, contains('- Next Birthday: Dec 5 (in 1 day) [Pinned]'));
      expect(cleaned, contains('"*smiles* inside code stays intact"'));
    });

    test('AiActionParser scrubs emotions while extracting action tags', () {
      const raw = '''
*nods happily* Task queued for **Queen Rashmika**.
<action>{"type":"create_todo","title":"Update Gallery"}</action>
''';
      final parsed = AiActionParser.parse(raw, messageIdPrefix: 'msg_clean');
      expect(parsed.actions, hasLength(1));
      expect(parsed.visibleText, 'Task queued for **Queen Rashmika**.');
    });

    test('toPlainCopyText strips markdown markers and emotions for clipboard',
        () {
      const raw =
          '*beams cheerfully* ### Daily Overview\n- **Total Photos**: `256`\n> Happy Birthday **Queen**!';
      final plain = AiReplyFormatter.toPlainCopyText(raw);
      expect(plain, isNot(contains('*beams')));
      expect(plain, isNot(contains('###')));
      expect(plain, isNot(contains('**')));
      expect(plain, isNot(contains('`')));
      expect(plain, contains('Daily Overview'));
      expect(plain, contains('Total Photos: 256'));
      expect(plain, contains('Happy Birthday Queen!'));
    });
  });

  group('AiCompanionMessageBubble formatted rendering', () {
    testWidgets(
        'renders headings, highlights, lists, code pills cleanly without raw emotes or markdown clutter',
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

      final assistantMsg = AiChatMessage(
        id: 'fmt_1',
        role: 'assistant',
        content: '''
*smiles softly* ### Quick Briefing
Here is the update for **Queen Anupama**:
- Gallery Photos: `312` [Pinned]
1. Open `Bookmarks` for shared photos
> Stay focused on today's schedule.
''',
        createdAt: DateTime(2026, 12, 14, 21, 0),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: AiCompanionMessageBubble(
                  message: assistantMsg,
                  character: AiCharacterId.sakura,
                  bubbleMaxWidth: 360,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('smiles softly'), findsNothing);
      expect(find.textContaining('###'), findsNothing);
      expect(find.textContaining('**'), findsNothing);
      expect(find.textContaining('Quick Briefing'), findsOneWidget);
      expect(
        find.textContaining('Here is the update for Queen Anupama:'),
        findsOneWidget,
      );
      expect(find.text('312'), findsOneWidget);
      expect(find.text('Pinned'), findsOneWidget);
      expect(find.text('Bookmarks'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(
        find.textContaining("Stay focused on today's schedule."),
        findsOneWidget,
      );

      await tester.tap(find.text('Copy'));
      await tester.pump();
      expect(copiedText, isNotNull);
      expect(copiedText, isNot(contains('*smiles')));
      expect(copiedText, isNot(contains('**')));
      expect(copiedText, contains('Quick Briefing'));
    });

    testWidgets('renders user messages untouched without emote stripping',
        (tester) async {
      final userMsg = AiChatMessage(
        id: 'user_1',
        role: 'user',
        content: 'Give me *smiles* test literally',
        createdAt: DateTime(2026, 12, 14, 21, 5),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: AiCompanionMessageBubble(
                message: userMsg,
                character: AiCharacterId.nami,
                bubbleMaxWidth: 320,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Give me *smiles* test literally'), findsOneWidget);
    });
  });
}
