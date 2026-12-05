import 'dart:convert';

import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';

class ParsedAiReply {
  final String visibleText;
  final List<AiProposedAction> actions;

  const ParsedAiReply({
    required this.visibleText,
    required this.actions,
  });
}

/// Parses optional structured `<action>{...}</action>` blocks emitted by the LLM
/// and strips all action tags cleanly from the displayed chat bubble text.
class AiActionParser {
  static final RegExp _actionTagPattern = RegExp(
    r'<action>\s*([\s\S]*?)\s*</action>',
    caseSensitive: false,
  );
  static final RegExp _danglingActionTagPattern = RegExp(
    r'<action>[\s\S]*$',
    caseSensitive: false,
  );

  static const Set<String> allowedScreens = {
    'bookmarks',
    'tasks',
    'calendar',
    'settings',
    'profile',
    'photo_counts',
  };

  static ParsedAiReply parse(
    String rawText, {
    required String messageIdPrefix,
  }) {
    final actions = <AiProposedAction>[];
    var actionIndex = 0;

    final cleaned = rawText
        .replaceAllMapped(_actionTagPattern, (match) {
          final jsonBody = (match.group(1) ?? '').trim();
          final parsed = _tryParseAction(
            jsonBody,
            id: '${messageIdPrefix}_act_$actionIndex',
          );
          if (parsed != null) {
            actions.add(parsed);
            actionIndex++;
          }
          return '';
        })
        .replaceAll(_danglingActionTagPattern, '')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();

    return ParsedAiReply(
      visibleText: cleaned.isEmpty ? rawText.trim() : cleaned,
      actions: actions,
    );
  }

  static AiProposedAction? _tryParseAction(
    String rawJson, {
    required String id,
  }) {
    if (rawJson.isEmpty) return null;
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map) return null;
      final map = Map<String, dynamic>.from(decoded);
      final rawType = (map['type'] as String? ?? '').trim().toLowerCase();

      switch (rawType) {
        case 'create_todo':
          final title = (map['title'] as String? ?? '').trim();
          if (title.isEmpty) return null;
          final description = (map['description'] as String? ?? '').trim();
          return AiProposedAction(
            id: id,
            type: AiActionType.createTodo,
            label: 'Create task: $title',
            params: {
              'title': title,
              'description': description,
            },
          );

        case 'create_event':
          final title = (map['title'] as String? ?? '').trim();
          final dateStr = (map['date'] as String? ?? '').trim();
          if (title.isEmpty || dateStr.isEmpty) return null;
          final parsedDate = DateTime.tryParse(dateStr);
          if (parsedDate == null) return null;
          final hour = ((map['hour'] as num?)?.toInt() ?? 9).clamp(0, 23);
          final minute = ((map['minute'] as num?)?.toInt() ?? 0).clamp(0, 59);
          final description = (map['description'] as String? ?? '').trim();
          final isRecurring = map['isRecurring'] as bool? ?? false;
          final groupName = (map['groupName'] as String? ?? '').trim();
          return AiProposedAction(
            id: id,
            type: AiActionType.createEvent,
            label: 'Schedule event: $title',
            params: {
              'title': title,
              'description': description,
              'date': parsedDate.toIso8601String(),
              'hour': hour,
              'minute': minute,
              'isRecurring': isRecurring,
              if (groupName.isNotEmpty) 'groupName': groupName,
            },
          );

        case 'open_screen':
          final screen = (map['screen'] as String? ?? '').trim().toLowerCase();
          if (!allowedScreens.contains(screen)) return null;
          final prettyName = _screenDisplayName(screen);
          return AiProposedAction(
            id: id,
            type: AiActionType.openScreen,
            label: 'Open $prettyName',
            params: {'screen': screen},
          );

        case 'copy_wish':
          final text = (map['text'] as String? ?? '').trim();
          if (text.isEmpty) return null;
          return AiProposedAction(
            id: id,
            type: AiActionType.copyWish,
            label: 'Copy crafted wish',
            params: {'text': text},
          );

        default:
          return null;
      }
    } catch (_) {
      return null;
    }
  }

  static String _screenDisplayName(String screen) {
    switch (screen) {
      case 'bookmarks':
        return 'Bookmarks';
      case 'tasks':
        return 'Tasks';
      case 'calendar':
        return 'Calendar';
      case 'settings':
        return 'Settings';
      case 'profile':
        return 'Profile';
      case 'photo_counts':
        return 'Photo Counts';
      default:
        return screen;
    }
  }
}
