import 'dart:convert';

import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/services/ai_reply_formatter.dart';

class ParsedAiReply {
  final String visibleText;
  final List<AiProposedAction> actions;
  final List<AiMediaRequest> mediaRequests;

  const ParsedAiReply({
    required this.visibleText,
    required this.actions,
    this.mediaRequests = const [],
  });
}

/// Parses optional structured `<action>{...}</action>` blocks emitted by the LLM
/// and strips all action/media tags cleanly from the displayed chat bubble text.
class AiActionParser {
  static final RegExp _actionTagPattern = RegExp(
    r'<(?:action|media|image)>\s*([\s\S]*?)\s*</(?:action|media|image)>',
    caseSensitive: false,
  );
  static final RegExp _danglingActionTagPattern = RegExp(
    r'<(?:action|media|image)>[\s\S]*$',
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
    final mediaRequests = <AiMediaRequest>[];
    var actionIndex = 0;
    var hadTag = false;

    final cleaned = AiReplyFormatter.cleanReply(
      rawText
          .replaceAllMapped(_actionTagPattern, (match) {
            hadTag = true;
            final jsonBody = (match.group(1) ?? '').trim();
            final parsed = _tryParseTag(
              jsonBody,
              id: '${messageIdPrefix}_act_$actionIndex',
            );
            if (parsed.action != null) {
              actions.add(parsed.action!);
              actionIndex++;
            }
            if (parsed.media != null) {
              mediaRequests.add(parsed.media!);
            }
            return '';
          })
          .replaceAllMapped(_danglingActionTagPattern, (_) {
            hadTag = true;
            return '';
          }),
    );

    final effectiveText = cleaned.isNotEmpty
        ? cleaned
        : ((actions.isNotEmpty || mediaRequests.isNotEmpty || hadTag)
            ? ''
            : AiReplyFormatter.cleanReply(rawText));

    return ParsedAiReply(
      visibleText: effectiveText,
      actions: actions,
      mediaRequests: mediaRequests,
    );
  }

  static AiMediaPickStrategy _parsePickStrategy(dynamic raw) {
    final lower = (raw?.toString() ?? '').trim().toLowerCase();
    switch (lower) {
      case 'random':
      case 'any':
        return AiMediaPickStrategy.random;
      case 'oldest':
      case 'first':
        return AiMediaPickStrategy.oldest;
      default:
        return AiMediaPickStrategy.latest;
    }
  }

  static String? _cleanOptString(dynamic value) {
    if (value == null) return null;
    final trimmed = value.toString().trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static ({AiProposedAction? action, AiMediaRequest? media}) _tryParseTag(
    String rawJson, {
    required String id,
  }) {
    if (rawJson.isEmpty) return (action: null, media: null);
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map) return (action: null, media: null);
      final map = Map<String, dynamic>.from(decoded);
      final rawType = (map['type'] as String? ?? '').trim().toLowerCase();

      switch (rawType) {
        case 'generate_image':
        case 'create_image':
        case 'draw_image':
        case 'ai_image':
          final prompt = _cleanOptString(map['prompt']) ??
              _cleanOptString(map['description']) ??
              _cleanOptString(map['caption']);
          if (prompt == null) return (action: null, media: null);
          return (
            action: null,
            media: AiMediaRequest(
              type: AiMediaRequestType.generateImage,
              prompt: prompt,
              caption: _cleanOptString(map['caption']),
            ),
          );

        case 'send_gallery_image':
        case 'gallery_image':
        case 'fetch_gallery_image':
        case 'get_gallery_image':
          final count = ((map['count'] as num?)?.toInt() ?? 1).clamp(1, 4);
          return (
            action: null,
            media: AiMediaRequest(
              type: AiMediaRequestType.galleryImage,
              targetName: _cleanOptString(map['groupName']) ??
                  _cleanOptString(map['targetName']) ??
                  _cleanOptString(map['name']),
              query: _cleanOptString(map['query']) ??
                  _cleanOptString(map['keyword']),
              targetType: _cleanOptString(map['source']),
              pick: _parsePickStrategy(map['pick']),
              count: count,
            ),
          );

        case 'send_chat_image':
        case 'chat_image':
        case 'fetch_chat_image':
        case 'get_chat_image':
          final count = ((map['count'] as num?)?.toInt() ?? 1).clamp(1, 4);
          return (
            action: null,
            media: AiMediaRequest(
              type: AiMediaRequestType.chatImage,
              targetName: _cleanOptString(map['targetName']) ??
                  _cleanOptString(map['groupName']) ??
                  _cleanOptString(map['contactName']) ??
                  _cleanOptString(map['name']),
              targetType: _cleanOptString(map['chatType']) ??
                  _cleanOptString(map['targetType']) ??
                  'auto',
              query: _cleanOptString(map['query']),
              pick: _parsePickStrategy(map['pick']),
              count: count,
            ),
          );

        case 'send_profile_pic':
        case 'profile_pic':
        case 'send_avatar':
        case 'avatar':
        case 'user_profile_pic':
        case 'group_profile_pic':
          final inferredType = rawType == 'user_profile_pic'
              ? 'user'
              : rawType == 'group_profile_pic'
                  ? 'group'
                  : (_cleanOptString(map['targetType']) ?? 'auto');
          final count = ((map['count'] as num?)?.toInt() ?? 1).clamp(1, 4);
          return (
            action: null,
            media: AiMediaRequest(
              type: AiMediaRequestType.profilePic,
              targetType: inferredType,
              targetName: _cleanOptString(map['name']) ??
                  _cleanOptString(map['targetName']) ??
                  _cleanOptString(map['groupName']),
              pick: _parsePickStrategy(map['pick']),
              count: count,
            ),
          );

        case 'create_todo':
          final title = (map['title'] as String? ?? '').trim();
          if (title.isEmpty) return (action: null, media: null);
          final description = (map['description'] as String? ?? '').trim();
          return (
            media: null,
            action: AiProposedAction(
              id: id,
              type: AiActionType.createTodo,
              label: 'Create task: $title',
              params: {
                'title': title,
                'description': description,
              },
            ),
          );

        case 'create_event':
          final title = (map['title'] as String? ?? '').trim();
          final dateStr = (map['date'] as String? ?? '').trim();
          if (title.isEmpty || dateStr.isEmpty) {
            return (action: null, media: null);
          }
          final parsedDate = DateTime.tryParse(dateStr);
          if (parsedDate == null) return (action: null, media: null);
          final hour = ((map['hour'] as num?)?.toInt() ?? 9).clamp(0, 23);
          final minute = ((map['minute'] as num?)?.toInt() ?? 0).clamp(0, 59);
          final description = (map['description'] as String? ?? '').trim();
          final isRecurring = map['isRecurring'] as bool? ?? false;
          final groupName = (map['groupName'] as String? ?? '').trim();
          return (
            media: null,
            action: AiProposedAction(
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
            ),
          );

        case 'open_screen':
          final screen = (map['screen'] as String? ?? '').trim().toLowerCase();
          if (!allowedScreens.contains(screen)) {
            return (action: null, media: null);
          }
          final prettyName = _screenDisplayName(screen);
          return (
            media: null,
            action: AiProposedAction(
              id: id,
              type: AiActionType.openScreen,
              label: 'Open $prettyName',
              params: {'screen': screen},
            ),
          );

        case 'copy_wish':
          final text = (map['text'] as String? ?? '').trim();
          if (text.isEmpty) return (action: null, media: null);
          return (
            media: null,
            action: AiProposedAction(
              id: id,
              type: AiActionType.copyWish,
              label: 'Copy crafted wish',
              params: {'text': text},
            ),
          );

        default:
          return (action: null, media: null);
      }
    } catch (_) {
      return (action: null, media: null);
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
