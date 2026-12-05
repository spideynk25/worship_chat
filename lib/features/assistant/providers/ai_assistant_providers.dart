import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/services/ai_action_parser.dart';
import 'package:worship_chat/features/assistant/services/ai_app_query_solver.dart';
import 'package:worship_chat/features/assistant/services/ai_assistant_service.dart';
import 'package:worship_chat/features/assistant/services/ai_context_service.dart';
import 'package:worship_chat/features/bookmark/screens/bookmark_screen.dart';
import 'package:worship_chat/features/dashboard/controller/event_controller.dart';
import 'package:worship_chat/features/dashboard/controller/todo_controller.dart';
import 'package:worship_chat/features/dashboard/screens/event_calender_page.dart';
import 'package:worship_chat/features/dashboard/widgets/todo_page.dart';
import 'package:worship_chat/features/home/screens/gallery_home_screen.dart';
import 'package:worship_chat/features/home/screens/photo_count_screen.dart';
import 'package:worship_chat/features/home/screens/profile_screen.dart';
import 'package:worship_chat/features/settings/screens/settings_screen.dart';

const String _kAiMessagesPrefKey = 'worship_ai_assistant_messages_v1';

/// Standalone fallback notifiers kept in sync with [aiAssistantSettingsProvider]
/// so UI without a [ProviderScope] ancestor (e.g. isolated unit tests) stays reactive.
final ValueNotifier<bool> aiCompanionEnabledNotifier = ValueNotifier<bool>(true);
final ValueNotifier<AiCharacterId> aiCompanionCharacterNotifier =
    ValueNotifier<AiCharacterId>(AiCharacterId.sakura);

final aiAssistantServiceProvider = Provider<AiAssistantService>((ref) {
  return AiAssistantService();
});

final aiAssistantSettingsProvider =
    NotifierProvider<AiAssistantSettingsNotifier, AiAssistantSettings>(
  AiAssistantSettingsNotifier.new,
);

class AiAssistantSettingsNotifier extends Notifier<AiAssistantSettings> {
  @override
  AiAssistantSettings build() {
    _load();
    return const AiAssistantSettings();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(kAiAssistantSettingsPrefKey);
      if (raw != null && raw.isNotEmpty && ref.mounted) {
        final loaded = AiAssistantSettings.fromJson(raw);
        if (!ref.mounted) return;
        state = loaded;
        aiCompanionEnabledNotifier.value = loaded.enabled;
        aiCompanionCharacterNotifier.value = loaded.character;
      }
    } catch (_) {
      if (ref.mounted) {
        state = const AiAssistantSettings();
      }
    }
  }

  Future<void> updateSettings(AiAssistantSettings updated) async {
    state = updated;
    aiCompanionEnabledNotifier.value = updated.enabled;
    aiCompanionCharacterNotifier.value = updated.character;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kAiAssistantSettingsPrefKey, updated.toJson());
    } catch (_) {}
  }

  Future<void> setEnabled(bool enabled) async {
    await updateSettings(state.copyWith(enabled: enabled));
  }

  Future<void> setCharacter(AiCharacterId character) async {
    await updateSettings(state.copyWith(character: character));
  }

  Future<void> resetToDefaults() async {
    await updateSettings(const AiAssistantSettings());
  }
}

class AiAssistantState {
  final List<AiChatMessage> messages;
  final bool isSending;
  final bool isLoaded;
  final String? lastModelUsed;

  const AiAssistantState({
    this.messages = const [],
    this.isSending = false,
    this.isLoaded = false,
    this.lastModelUsed,
  });

  AiAssistantState copyWith({
    List<AiChatMessage>? messages,
    bool? isSending,
    bool? isLoaded,
    String? lastModelUsed,
  }) {
    return AiAssistantState(
      messages: messages ?? this.messages,
      isSending: isSending ?? this.isSending,
      isLoaded: isLoaded ?? this.isLoaded,
      lastModelUsed: lastModelUsed ?? this.lastModelUsed,
    );
  }
}

final aiAssistantProvider =
    NotifierProvider<AiAssistantNotifier, AiAssistantState>(
  AiAssistantNotifier.new,
);

class AiAssistantNotifier extends Notifier<AiAssistantState> {
  static const int _maxStoredMessages = 80;
  final _uuid = const Uuid();

  String _prefKeyFor(AiCharacterId character) =>
      character == AiCharacterId.sakura
          ? _kAiMessagesPrefKey
          : '${_kAiMessagesPrefKey}_${character.name}';

  @override
  AiAssistantState build() {
    final character = ref.watch(
      aiAssistantSettingsProvider.select((s) => s.character),
    );
    _loadHistory(character);
    return const AiAssistantState();
  }

  Future<void> _loadHistory(AiCharacterId character) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKeyFor(character));
      if (!ref.mounted ||
          ref.read(aiAssistantSettingsProvider).character != character) {
        return;
      }
      if (raw == null || raw.isEmpty) {
        state = state.copyWith(isLoaded: true);
        return;
      }
      final list = jsonDecode(raw) as List<dynamic>;
      final parsed = list
          .whereType<Map>()
          .map((m) => AiChatMessage.fromMap(Map<String, dynamic>.from(m)))
          .toList();
      state = state.copyWith(messages: parsed, isLoaded: true);
    } catch (_) {
      if (ref.mounted &&
          ref.read(aiAssistantSettingsProvider).character == character) {
        state = state.copyWith(isLoaded: true);
      }
    }
  }

  Future<void> _persistHistory(
    List<AiChatMessage> messages, {
    required AiCharacterId character,
  }) async {
    try {
      final trimmed = messages.length > _maxStoredMessages
          ? messages.sublist(messages.length - _maxStoredMessages)
          : messages;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefKeyFor(character),
        jsonEncode(trimmed.map((m) => m.toMap()).toList()),
      );
    } catch (_) {}
  }

  Future<void> sendMessage(
    String text, {
    String? activeScreenHint,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || state.isSending) return;

    final settings = ref.read(aiAssistantSettingsProvider);
    final activeCharacter = settings.character;
    final userMessage = AiChatMessage(
      id: _uuid.v4(),
      role: 'user',
      content: trimmed,
      createdAt: DateTime.now(),
    );

    final updatedMessages = [...state.messages, userMessage];
    state = state.copyWith(messages: updatedMessages, isSending: true);
    await _persistHistory(updatedMessages, character: activeCharacter);

    final priorNonError = state.messages
        .where((m) => !m.isError && m.content.trim().isNotEmpty)
        .toList();
    final recentContext = priorNonError.isEmpty
        ? null
        : priorNonError
            .skip(math.max(0, priorNonError.length - 3))
            .map((m) => m.content.trim())
            .join(' ');
    AiAppContextSnapshot? snapshot;

    try {
      final service = ref.read(aiAssistantServiceProvider);
      snapshot = settings.includeAppContext
          ? await AiContextService.collectFromRefAsync(
              ref,
              character: activeCharacter,
              activeScreenHint: activeScreenHint,
              userQuery: trimmed,
              recentConversationContext: recentContext,
            )
          : AiAppContextSnapshot.empty(activeScreenHint: activeScreenHint);
      final systemPrompt = AiContextService.buildSystemPrompt(
        settings: settings,
        snapshot: snapshot,
      );
      final requestTemp = AiAppQuerySolver.isFactualDataQuery(trimmed)
          ? math.min(settings.temperature, 0.15)
          : settings.temperature;

      final result = await service.sendChatCompletion(
        settings: settings,
        systemPrompt: systemPrompt,
        history: updatedMessages,
        temperatureOverride: requestTemp,
      );

      if (!ref.mounted) return;
      final assistantId = _uuid.v4();
      final parsed = AiActionParser.parse(
        result.reply,
        messageIdPrefix: assistantId,
      );

      final assistantMsg = AiChatMessage(
        id: assistantId,
        role: 'assistant',
        content: parsed.visibleText,
        createdAt: DateTime.now(),
        modelUsed: result.model,
        proposedActions: parsed.actions,
      );

      final finalList = [...updatedMessages, assistantMsg];
      await _persistHistory(finalList, character: activeCharacter);
      if (ref.read(aiAssistantSettingsProvider).character == activeCharacter) {
        state = state.copyWith(
          messages: finalList,
          isSending: false,
          lastModelUsed: result.model,
        );
      }
    } catch (e) {
      if (!ref.mounted) return;

      String? offlineReply;
      if (settings.includeAppContext &&
          AiAppQuerySolver.canFallbackForError(e)) {
        try {
          snapshot ??= AiContextService.collectFromRef(
            ref,
            activeScreenHint: activeScreenHint,
            userQuery: trimmed,
            recentConversationContext: recentContext,
          );
          final errorCode = e is AiAssistantException ? e.code : 'network_error';
          offlineReply = AiAppQuerySolver.tryBuildOfflineReply(
            snapshot: snapshot,
            character: activeCharacter,
            userQuery: trimmed,
            errorCode: errorCode,
            recentConversationContext: recentContext,
          );
        } catch (_) {}
      }

      if (offlineReply != null && offlineReply.trim().isNotEmpty) {
        final assistantId = _uuid.v4();
        final parsed = AiActionParser.parse(
          offlineReply,
          messageIdPrefix: assistantId,
        );
        const fallbackModel = 'offline-app-solver';
        final offlineMsg = AiChatMessage(
          id: assistantId,
          role: 'assistant',
          content: parsed.visibleText,
          createdAt: DateTime.now(),
          modelUsed: fallbackModel,
          proposedActions: parsed.actions,
        );
        final finalList = [...updatedMessages, offlineMsg];
        await _persistHistory(finalList, character: activeCharacter);
        if (ref.read(aiAssistantSettingsProvider).character == activeCharacter) {
          state = state.copyWith(
            messages: finalList,
            isSending: false,
            lastModelUsed: fallbackModel,
          );
        }
        return;
      }

      final errMsg = AiChatMessage(
        id: _uuid.v4(),
        role: 'assistant',
        content: e.toString(),
        createdAt: DateTime.now(),
        isError: true,
      );
      final finalList = [...updatedMessages, errMsg];
      await _persistHistory(finalList, character: activeCharacter);
      if (ref.read(aiAssistantSettingsProvider).character == activeCharacter) {
        state = state.copyWith(messages: finalList, isSending: false);
      }
    }
  }

  Future<void> clearHistory() async {
    final activeCharacter = ref.read(aiAssistantSettingsProvider).character;
    state = const AiAssistantState(isLoaded: true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefKeyFor(activeCharacter));
    } catch (_) {}
  }

  Future<String?> executeProposedAction({
    required BuildContext context,
    required String messageId,
    required AiProposedAction action,
  }) async {
    switch (action.type) {
      case AiActionType.createTodo:
        final title = (action.params['title'] as String? ?? '').trim();
        final description =
            (action.params['description'] as String? ?? '').trim();
        await ref.read(todoControllerProvider.notifier).createTodo(
              title: title,
              description: description,
            );
        await _markActionStatus(
          messageId: messageId,
          actionId: action.id,
          status: AiActionStatus.completed,
        );
        return 'Created task "$title"';

      case AiActionType.createEvent:
        final title = (action.params['title'] as String? ?? '').trim();
        final description =
            (action.params['description'] as String? ?? '').trim();
        final date = DateTime.tryParse(
              action.params['date'] as String? ?? '',
            ) ??
            DateTime.now();
        final hour = (action.params['hour'] as num?)?.toInt() ?? 9;
        final minute = (action.params['minute'] as num?)?.toInt() ?? 0;
        final isRecurring = action.params['isRecurring'] as bool? ?? false;
        final requestedGroup =
            (action.params['groupName'] as String? ?? '').trim().toLowerCase();

        String? groupId;
        String? groupName;
        String? groupPic;
        String? queendom;
        if (requestedGroup.isNotEmpty) {
          try {
            final groups = ref.read(galleryGroupsProvider).value ?? const [];
            for (final g in groups) {
              if (g.name.toLowerCase().contains(requestedGroup) ||
                  g.nameWithPosition.toLowerCase().contains(requestedGroup)) {
                groupId = g.groupId;
                groupName = g.nameWithPosition;
                groupPic = g.groupPic;
                queendom = g.queendom;
                break;
              }
            }
          } catch (_) {}
        }

        await ref.read(eventControllerProvider.notifier).createEvent(
              title: title,
              description: description,
              date: date,
              time: TimeOfDay(hour: hour, minute: minute),
              isRecurring: isRecurring,
              connectedGroupId: groupId,
              connectedGroupName: groupName,
              connectedGroupPic: groupPic,
              connectedQueendom: queendom,
            );
        await _markActionStatus(
          messageId: messageId,
          actionId: action.id,
          status: AiActionStatus.completed,
        );
        return 'Scheduled event "$title"';

      case AiActionType.copyWish:
        final wishText = (action.params['text'] as String? ?? '').trim();
        await Clipboard.setData(ClipboardData(text: wishText));
        await _markActionStatus(
          messageId: messageId,
          actionId: action.id,
          status: AiActionStatus.completed,
        );
        return 'Copied wish to clipboard';

      case AiActionType.openScreen:
        final screen = (action.params['screen'] as String? ?? '').trim();
        await _markActionStatus(
          messageId: messageId,
          actionId: action.id,
          status: AiActionStatus.completed,
        );
        if (!context.mounted) return null;
        _navigateToScreen(context, screen);
        return null;
    }
  }

  Future<void> dismissAction({
    required String messageId,
    required String actionId,
  }) async {
    await _markActionStatus(
      messageId: messageId,
      actionId: actionId,
      status: AiActionStatus.dismissed,
    );
  }

  Future<void> _markActionStatus({
    required String messageId,
    required String actionId,
    required AiActionStatus status,
  }) async {
    final nextMessages = [
      for (final msg in state.messages)
        if (msg.id == messageId)
          msg.copyWith(
            proposedActions: [
              for (final a in msg.proposedActions)
                if (a.id == actionId) a.copyWith(status: status) else a,
            ],
          )
        else
          msg,
    ];
    final activeCharacter = ref.read(aiAssistantSettingsProvider).character;
    state = state.copyWith(messages: nextMessages);
    await _persistHistory(nextMessages, character: activeCharacter);
  }

  void _navigateToScreen(BuildContext context, String screen) {
    switch (screen) {
      case 'bookmarks':
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const BookmarkScreen()),
        );
      case 'tasks':
        Navigator.pushNamed(context, TodoPage.routeName);
      case 'calendar':
        Navigator.pushNamed(context, EventsCalendarPage.routeName);
      case 'settings':
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SettingsScreen()),
        );
      case 'profile':
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ProfileScreen()),
        );
      case 'photo_counts':
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const PhotoCountScreen()),
        );
    }
  }
}
