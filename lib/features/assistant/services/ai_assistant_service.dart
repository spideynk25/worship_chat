import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';

class AiCompletionResult {
  final String reply;
  final String model;
  final Map<String, dynamic>? usage;

  const AiCompletionResult({
    required this.reply,
    required this.model,
    this.usage,
  });
}

class AiAssistantException implements Exception {
  final String message;
  final String? code;
  final int? statusCode;

  const AiAssistantException(this.message, {this.code, this.statusCode});

  @override
  String toString() => message;
}

class AiAssistantService {
  final Dio _dio;
  final Future<String?> Function()? idTokenProvider;

  AiAssistantService({
    Dio? dio,
    this.idTokenProvider,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 20),
                receiveTimeout: const Duration(seconds: 60),
                sendTimeout: const Duration(seconds: 20),
              ),
            );

  Future<String?> _getFirebaseIdToken() async {
    if (idTokenProvider != null) {
      return await idTokenProvider!();
    }
    try {
      return await FirebaseAuth.instance.currentUser?.getIdToken();
    } catch (_) {
      return null;
    }
  }

  String _formatHistoryContent(AiChatMessage message) {
    final text = message.content.trim();
    if (message.attachments.isEmpty) return text;
    final summary = message.attachments
        .map((a) => a.effectiveBadgeLabel)
        .join(', ');
    if (text.isEmpty) return '[Sent image(s): $summary]';
    return '$text\n[Sent image(s): $summary]';
  }

  Future<AiCompletionResult> sendChatCompletion({
    required AiAssistantSettings settings,
    required String systemPrompt,
    required List<AiChatMessage> history,
    int maxHistoryMessages = 14,
    double? temperatureOverride,
  }) async {
    final effectiveTemperature = temperatureOverride ?? settings.temperature;
    final trimmedHistory = history
        .where(
          (m) =>
              !m.isError &&
              (m.content.trim().isNotEmpty || m.attachments.isNotEmpty),
        )
        .toList();
    final recentHistory = trimmedHistory.length > maxHistoryMessages
        ? trimmedHistory.sublist(trimmedHistory.length - maxHistoryMessages)
        : trimmedHistory;

    final payloadMessages = <Map<String, String>>[
      if (systemPrompt.trim().isNotEmpty)
        {'role': 'system', 'content': systemPrompt.trim()},
      for (final m in recentHistory)
        {'role': m.role, 'content': _formatHistoryContent(m)},
    ];

    switch (settings.connectionMode) {
      case AiConnectionMode.vercelProxy:
        return _callVercelProxy(
          settings,
          payloadMessages,
          temperature: effectiveTemperature,
        );
      case AiConnectionMode.directOpenRouter:
        return _callOpenAiCompatibleEndpoint(
          url: kDefaultOpenRouterChatUrl,
          apiKey: settings.apiKey.trim(),
          modelId: settings.effectiveModelId,
          temperature: effectiveTemperature,
          messages: payloadMessages,
          requireApiKey: true,
        );
      case AiConnectionMode.customEndpoint:
        final customUrl = settings.customEndpointUrl.trim();
        if (customUrl.isEmpty) {
          throw const AiAssistantException(
            'Enter a custom OpenAI-compatible URL in AI Assistant Settings.',
            code: 'missing_endpoint',
          );
        }
        return _callOpenAiCompatibleEndpoint(
          url: customUrl,
          apiKey: settings.apiKey.trim(),
          modelId: settings.effectiveModelId,
          temperature: effectiveTemperature,
          messages: payloadMessages,
          requireApiKey: false,
        );
    }
  }

  Future<Map<String, dynamic>> fetchProxyConfig(String baseUrl) async {
    final normalized = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    try {
      final response = await _dio.get<dynamic>('$normalized/ai/config');
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
      throw const AiAssistantException('Unexpected /ai/config response.');
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<AiCompletionResult> _callVercelProxy(
    AiAssistantSettings settings,
    List<Map<String, String>> messages, {
    double? temperature,
  }) async {
    final effectiveTemp = temperature ?? settings.temperature;
    final base = (settings.vercelBaseUrl.trim().isEmpty
            ? kDefaultVercelBackendUrl
            : settings.vercelBaseUrl.trim())
        .replaceAll(RegExp(r'/+$'), '');
    final idToken = await _getFirebaseIdToken();
    final userKey = settings.apiKey.trim();

    if ((idToken == null || idToken.isEmpty) && userKey.isEmpty) {
      throw const AiAssistantException(
        'Please sign in to Worship Chat to chat with your Personal AI.',
        code: 'auth_required',
        statusCode: 401,
      );
    }

    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (idToken != null && idToken.isNotEmpty)
        'Authorization': 'Bearer $idToken',
    };

    try {
      final response = await _dio.post<dynamic>(
        '$base/ai/chat',
        options: Options(headers: headers),
        data: {
          'model': settings.effectiveModelId,
          'messages': messages,
          'temperature': effectiveTemp,
          if (userKey.isNotEmpty) 'userApiKey': userKey,
        },
      );

      final data = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};
      final reply = (data['reply'] as String? ?? '').trim();
      if (reply.isEmpty) {
        throw const AiAssistantException(
          'Assistant returned an empty reply.',
          code: 'empty_reply',
        );
      }

      return AiCompletionResult(
        reply: reply,
        model: (data['model'] as String?) ?? settings.effectiveModelId,
        usage: data['usage'] is Map
            ? Map<String, dynamic>.from(data['usage'] as Map)
            : null,
      );
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<AiCompletionResult> _callOpenAiCompatibleEndpoint({
    required String url,
    required String apiKey,
    required String modelId,
    required double temperature,
    required List<Map<String, String>> messages,
    required bool requireApiKey,
  }) async {
    if (requireApiKey && apiKey.isEmpty) {
      throw const AiAssistantException(
        'Enter your free OpenRouter API key in AI Assistant Settings, or switch back to the Worship Chat Cloud Proxy.',
        code: 'missing_api_key',
        statusCode: 401,
      );
    }

    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey',
      if (url.contains('openrouter.ai')) ...{
        'HTTP-Referer': kDefaultVercelBackendUrl,
        'X-Title': 'Worship Chat Assistant',
      },
    };

    try {
      final response = await _dio.post<dynamic>(
        url,
        options: Options(headers: headers),
        data: {
          'model': modelId,
          'messages': messages,
          'temperature': temperature,
          'max_tokens': 1200,
        },
      );

      final data = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};
      final choices = data['choices'] as List? ?? const [];
      String reply = '';
      if (choices.isNotEmpty && choices.first is Map) {
        final msg = (choices.first as Map)['message'];
        if (msg is Map) {
          final rawContent = msg['content'];
          if (rawContent is String) {
            reply = rawContent.trim();
          } else if (rawContent is List) {
            reply = rawContent
                .whereType<Map>()
                .map((p) => p['text']?.toString() ?? '')
                .join()
                .trim();
          }
        }
      }

      if (reply.isEmpty) {
        throw const AiAssistantException(
          'Model returned an empty reply.',
          code: 'empty_reply',
        );
      }

      return AiCompletionResult(
        reply: reply,
        model: (data['model'] as String?) ?? modelId,
        usage: data['usage'] is Map
            ? Map<String, dynamic>.from(data['usage'] as Map)
            : null,
      );
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  AiAssistantException _mapDioError(DioException e) {
    final status = e.response?.statusCode;
    final body = e.response?.data;
    String? serverMsg;
    String? code;

    if (body is Map) {
      code = body['code']?.toString();
      final errObj = body['error'];
      if (errObj is Map) {
        serverMsg = errObj['message']?.toString();
      } else if (errObj != null) {
        serverMsg = errObj.toString();
      } else if (body['message'] != null) {
        serverMsg = body['message'].toString();
      }
    } else if (body is String && body.trim().isNotEmpty) {
      serverMsg = body.trim();
    }

    if (status == 404 && serverMsg != null && serverMsg.contains('Cannot POST')) {
      return const AiAssistantException(
        'Personal AI service is not live on the backend yet. Please try again after setup completes.',
        code: 'proxy_not_deployed',
        statusCode: 404,
      );
    }

    if (status == 429) {
      return const AiAssistantException(
        'Personal AI is busy right now. Please wait a moment and try again.',
        code: 'rate_limited',
        statusCode: 429,
      );
    }

    if (status == 401 || status == 403) {
      return const AiAssistantException(
        'Please sign in to Worship Chat to use Personal AI.',
        code: 'unauthorized',
        statusCode: 401,
      );
    }

    if (status == 503) {
      return const AiAssistantException(
        'Personal AI backend configuration is still pending. Please try again shortly.',
        code: 'missing_api_key',
        statusCode: 503,
      );
    }

    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      return const AiAssistantException(
        'Request timed out waiting for the AI model. Try again.',
        code: 'timeout',
      );
    }

    return AiAssistantException(
      serverMsg ??
          e.message ??
          'Unable to reach AI service. Check your internet connection.',
      code: code ?? 'network_error',
      statusCode: status,
    );
  }
}
