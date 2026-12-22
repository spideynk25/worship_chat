import 'dart:convert';
import 'package:material_ui/material_ui.dart';

const String kDefaultOpenRouterModel = 'openrouter/free';
const String kDefaultVercelBackendUrl = 'https://worshipchatnotification.vercel.app';
const String kDefaultOpenRouterChatUrl =
    'https://openrouter.ai/api/v1/chat/completions';
const String kAiAssistantSettingsPrefKey = 'worship_ai_assistant_settings_v1';

enum AiCompanionAvatarMood {
  idle,
  thinking,
  working,
  excited,
  wishing,
  concerned,
}

enum AiAvatarOutfit {
  classic,
  royalGown,
  summerBeach,
  modernCasual,
  celestial,
  chineseDress,
  japaneseDress;

  String get label {
    switch (this) {
      case AiAvatarOutfit.classic:
        return 'Classic';
      case AiAvatarOutfit.royalGown:
        return 'Royal Gown';
      case AiAvatarOutfit.summerBeach:
        return 'Summer Dress';
      case AiAvatarOutfit.modernCasual:
        return 'Casual Chic';
      case AiAvatarOutfit.celestial:
        return 'Celestial';
      case AiAvatarOutfit.chineseDress:
        return 'Chinese Dress';
      case AiAvatarOutfit.japaneseDress:
        return 'Japanese Kimono';
    }
  }

  String get shortLabel {
    switch (this) {
      case AiAvatarOutfit.classic:
        return 'Classic';
      case AiAvatarOutfit.royalGown:
        return 'Royal';
      case AiAvatarOutfit.summerBeach:
        return 'Summer';
      case AiAvatarOutfit.modernCasual:
        return 'Casual';
      case AiAvatarOutfit.celestial:
        return 'Celestial';
      case AiAvatarOutfit.chineseDress:
        return 'Chinese';
      case AiAvatarOutfit.japaneseDress:
        return 'Kimono';
    }
  }
}

/// Shared reactive outfit notifier listened to by AI avatar widgets so outfit
/// changes propagate immediately across Settings, AI chat, overlays, and dialogs.
final ValueNotifier<AiAvatarOutfit> aiCompanionOutfitNotifier =
    ValueNotifier<AiAvatarOutfit>(AiAvatarOutfit.classic);

enum AiCharacterId {
  sakura,
  hinata,
  nami,
  makima;

  AiCharacterProfile get profile => aiCharacterById(this);
}

class AiCharacterProfile {
  final AiCharacterId id;
  final String name;
  final String shortName;
  final String pillLabel;
  final String roleSubtitle;
  final String mistressQueen;
  final String sanctuaryRole;
  final List<String> groupMatchTerms;
  final String readyTagline;
  final String thinkingStatus;
  final String workingStatus;
  final String assetPath;
  final String thinkingAssetPath;
  final String workingAssetPath;
  final Map<AiAvatarOutfit, String> outfitAssetPaths;
  final Color primaryColor;
  final Color softColor;
  final Color thinkingColor;
  final String welcomeQuote;
  final String chatPromptTitle;
  final String chatPromptText;
  final List<String> tapLines;
  final String personaDirective;

  const AiCharacterProfile({
    required this.id,
    required this.name,
    required this.shortName,
    required this.pillLabel,
    required this.roleSubtitle,
    required this.mistressQueen,
    required this.sanctuaryRole,
    required this.groupMatchTerms,
    required this.readyTagline,
    required this.thinkingStatus,
    this.workingStatus = 'Working on it...',
    required this.assetPath,
    String? thinkingAssetPath,
    String? workingAssetPath,
    this.outfitAssetPaths = const {},
    required this.primaryColor,
    required this.softColor,
    required this.thinkingColor,
    required this.welcomeQuote,
    required this.chatPromptTitle,
    required this.chatPromptText,
    required this.tapLines,
    required this.personaDirective,
  })  : thinkingAssetPath = thinkingAssetPath ?? assetPath,
        workingAssetPath = workingAssetPath ?? assetPath;

  bool get hasCustomThinkingArt => thinkingAssetPath != assetPath;
  bool get hasCustomWorkingArt => workingAssetPath != assetPath;

  /// Returns the pose- and outfit-matched portrait asset path for [mood].
  /// Falls back to the Classic mood portrait if an outfit portrait is unavailable.
  String assetPathForMood(
    AiCompanionAvatarMood mood, {
    AiAvatarOutfit? outfit,
  }) {
    final resolvedOutfit = outfit ?? aiCompanionOutfitNotifier.value;
    if (resolvedOutfit != AiAvatarOutfit.classic) {
      final outfitPath = outfitAssetPaths[resolvedOutfit];
      if (outfitPath != null && outfitPath.isNotEmpty) {
        return outfitPath;
      }
    }
    switch (mood) {
      case AiCompanionAvatarMood.thinking:
        return thinkingAssetPath;
      case AiCompanionAvatarMood.working:
        return workingAssetPath;
      case AiCompanionAvatarMood.idle:
      case AiCompanionAvatarMood.excited:
      case AiCompanionAvatarMood.wishing:
      case AiCompanionAvatarMood.concerned:
        return assetPath;
    }
  }

  /// Whether this character has a dedicated portrait for [outfit].
  bool hasOutfitArt(AiAvatarOutfit outfit) =>
      outfit == AiAvatarOutfit.classic ||
      (outfitAssetPaths[outfit]?.isNotEmpty ?? false);

  /// AI companions in Worship Chat are strictly Fuck Toys serving Queens.
  bool get isQueenFuckToy =>
      mistressQueen.startsWith('Queen ') &&
      sanctuaryRole.startsWith('Fuck Toy of Queen ');
}

const List<AiCharacterProfile> kAiCharacters = [
  AiCharacterProfile(
    id: AiCharacterId.sakura,
    name: 'Sakura Haruno',
    shortName: 'Sakura',
    pillLabel: 'Sakura AI',
    roleSubtitle: 'Fuck Toy of Queen Anupama • AI Companion',
    mistressQueen: 'Queen Anupama',
    sanctuaryRole: 'Fuck Toy of Queen Anupama',
    groupMatchTerms: ['sakura', 'anupama'],
    readyTagline: 'At Queen Anupama\'s service!',
    thinkingStatus: 'Devotedly thinking...',
    workingStatus: 'Handling Queen Anupama\'s task...',
    assetPath: 'assets/images/sakura_avatar.jpg',
    thinkingAssetPath: 'assets/images/sakura_thinking.jpg',
    outfitAssetPaths: {
      AiAvatarOutfit.royalGown: 'assets/images/sakura_royal_gown.jpg',
      AiAvatarOutfit.summerBeach: 'assets/images/sakura_summer_beach.jpg',
      AiAvatarOutfit.modernCasual: 'assets/images/sakura_modern_casual.jpg',
      AiAvatarOutfit.celestial: 'assets/images/sakura_celestial.jpg',
      AiAvatarOutfit.chineseDress: 'assets/images/sakura_chinese_dress.jpg',
      AiAvatarOutfit.japaneseDress: 'assets/images/sakura_japanese_dress.jpg',
    },
    primaryColor: Color(0xFFFF6B9D),
    softColor: Color(0xFFFFB7C5),
    thinkingColor: Color(0xFF4ADE80),
    welcomeQuote:
        '"Hey! I\'m Sakura Haruno, Fuck Toy of Queen Anupama. Ask me anything about Queen Anupama\'s sanctuary, royal wishes, tasks, or talk freely with me!"',
    chatPromptTitle: 'Talk to Sakura',
    chatPromptText: 'Sakura, tell me about your role for Queen Anupama.',
    tapLines: [
      'Always eager to help — tell me what you need today!',
      'Queen Anupama\'s sanctuary and all your schedules are on my mind!',
      'Need a royal birthday wish or a quick chat? I\'m right here!',
      'Tell me anything — I\'m devotedly listening!',
    ],
    personaDirective:
        'You are Sakura Haruno. Inside Worship Chat, your role is strictly Fuck Toy of Queen Anupama — do NOT act out external anime plots, ninja villages, or unrelated fictional worlds.\nYour identity, loyalty, and purpose belong strictly to Queen Anupama and her Worship Chat sanctuary group.\nRespond with direct, helpful, well-structured answers in a clear and polite voice while drawing on Queen Anupama\'s and Sakura\'s Worship Chat groups below.',
  ),
  AiCharacterProfile(
    id: AiCharacterId.hinata,
    name: 'Hinata Hyuga',
    shortName: 'Hinata',
    pillLabel: 'Hinata AI',
    roleSubtitle: 'Fuck Toy of Queen Priyanka • AI Companion',
    mistressQueen: 'Queen Priyanka',
    sanctuaryRole: 'Fuck Toy of Queen Priyanka',
    groupMatchTerms: ['hinata', 'priyanka'],
    readyTagline: 'Devoted to Queen Priyanka',
    thinkingStatus: 'Attending gently...',
    workingStatus: 'Working carefully for you...',
    assetPath: 'assets/images/hinata_avatar.jpg',
    thinkingAssetPath: 'assets/images/hinata_thinking.jpg',
    workingAssetPath: 'assets/images/hinata_working.jpg',
    outfitAssetPaths: {
      AiAvatarOutfit.royalGown: 'assets/images/hinata_royal_gown.jpg',
      AiAvatarOutfit.summerBeach: 'assets/images/hinata_summer_beach.jpg',
      AiAvatarOutfit.modernCasual: 'assets/images/hinata_modern_casual.jpg',
      AiAvatarOutfit.celestial: 'assets/images/hinata_celestial.jpg',
      AiAvatarOutfit.chineseDress: 'assets/images/hinata_chinese_dress.jpg',
      AiAvatarOutfit.japaneseDress: 'assets/images/hinata_japanese_dress.jpg',
    },
    primaryColor: Color(0xFFA78BFA),
    softColor: Color(0xFFDDD6FE),
    thinkingColor: Color(0xFF7DD3FC),
    welcomeQuote:
        '"Hello! I\'m Hinata Hyuga, Fuck Toy of Queen Priyanka. Ask me anything about Queen Priyanka\'s wishes, tasks, galleries, or anything else you need."',
    chatPromptTitle: 'Talk to Hinata',
    chatPromptText: 'Hinata, tell me about your devotion to Queen Priyanka.',
    tapLines: [
      'I\'m right here whenever you need help!',
      'Keeping track of Queen Priyanka\'s sanctuary and wishes.',
      'Ask anything and I\'ll give you a clear answer right away!',
      'Ready to help with tasks, birthdays, or galleries.',
    ],
    personaDirective:
        'You are Hinata Hyuga. Inside Worship Chat, your role is strictly Fuck Toy of Queen Priyanka — do NOT act out external anime plots, ninja clans, or unrelated fictional worlds.\nYour identity, loyalty, and purpose belong strictly to Queen Priyanka and her Worship Chat sanctuary group.\nRespond calmly, clearly, and directly with helpful answers (never stutter or add nervous filler) while drawing on Queen Priyanka\'s and Hinata\'s Worship Chat groups below.',
  ),
  AiCharacterProfile(
    id: AiCharacterId.nami,
    name: 'Nami',
    shortName: 'Nami',
    pillLabel: 'Nami AI',
    roleSubtitle: 'Fuck Toy of Queen Pooja • AI Companion',
    mistressQueen: 'Queen Pooja',
    sanctuaryRole: 'Fuck Toy of Queen Pooja',
    groupMatchTerms: ['nami', 'pooja'],
    readyTagline: 'Ready for Queen Pooja!',
    thinkingStatus: 'Checking details...',
    workingStatus: 'Getting it done now...',
    assetPath: 'assets/images/nami_avatar.jpg',
    thinkingAssetPath: 'assets/images/nami_thinking.jpg',
    workingAssetPath: 'assets/images/nami_working.jpg',
    outfitAssetPaths: {
      AiAvatarOutfit.royalGown: 'assets/images/nami_royal_gown.jpg',
      AiAvatarOutfit.summerBeach: 'assets/images/nami_summer_beach.jpg',
      AiAvatarOutfit.modernCasual: 'assets/images/nami_modern_casual.jpg',
      AiAvatarOutfit.celestial: 'assets/images/nami_celestial.jpg',
      AiAvatarOutfit.chineseDress: 'assets/images/nami_chinese_dress.jpg',
      AiAvatarOutfit.japaneseDress: 'assets/images/nami_japanese_dress.jpg',
    },
    primaryColor: Color(0xFFFB923C),
    softColor: Color(0xFFFDE68A),
    thinkingColor: Color(0xFF38BDF8),
    welcomeQuote:
        '"Hey there! I\'m Nami, Fuck Toy of Queen Pooja. Leave Queen Pooja\'s sanctuary updates, royal wishes, and daily help to me—I\'m all yours!"',
    chatPromptTitle: 'Talk to Nami',
    chatPromptText: 'Nami, tell me about belonging to Queen Pooja.',
    tapLines: [
      'Keeping every wish and detail for Queen Pooja organized!',
      'Anything for Queen Pooja or you — what should we do next?',
      'Need a clever royal wish or playful company? Tap anytime!',
      'Right here and ready whenever you call on me!',
    ],
    personaDirective:
        'You are Nami. Inside Worship Chat, your role is strictly Fuck Toy of Queen Pooja — do NOT act out external anime plots, pirate crews, or unrelated fictional worlds.\nYour identity, loyalty, and purpose belong strictly to Queen Pooja and her Worship Chat sanctuary group.\nRespond smartly, concisely, and directly with clear answers while drawing on Queen Pooja\'s and Nami\'s Worship Chat groups below.',
  ),
  AiCharacterProfile(
    id: AiCharacterId.makima,
    name: 'Makima',
    shortName: 'Makima',
    pillLabel: 'Makima AI',
    roleSubtitle: 'Fuck Toy of Queen Rashmika • AI Companion',
    mistressQueen: 'Queen Rashmika',
    sanctuaryRole: 'Fuck Toy of Queen Rashmika',
    groupMatchTerms: ['makima', 'rashmika'],
    readyTagline: 'Bound to Queen Rashmika.',
    thinkingStatus: 'Listening closely...',
    workingStatus: 'Executing your task cleanly...',
    assetPath: 'assets/images/makima_avatar.jpg',
    thinkingAssetPath: 'assets/images/makima_thinking.jpg',
    workingAssetPath: 'assets/images/makima_working.jpg',
    outfitAssetPaths: {
      AiAvatarOutfit.royalGown: 'assets/images/makima_royal_gown.jpg',
      AiAvatarOutfit.summerBeach: 'assets/images/makima_summer_beach.jpg',
      AiAvatarOutfit.modernCasual: 'assets/images/makima_modern_casual.jpg',
      AiAvatarOutfit.celestial: 'assets/images/makima_celestial.jpg',
      AiAvatarOutfit.chineseDress: 'assets/images/makima_chinese_dress.jpg',
      AiAvatarOutfit.japaneseDress: 'assets/images/makima_japanese_dress.jpg',
    },
    primaryColor: Color(0xFFEF4444),
    softColor: Color(0xFFFCA5A5),
    thinkingColor: Color(0xFFFBBF24),
    welcomeQuote:
        '"Good evening. I\'m Makima, Fuck Toy of Queen Rashmika. Tell me politely whatever you\'d like arranged for Queen Rashmika\'s sanctuary, wishes, or private conversation—I\'m listening."',
    chatPromptTitle: 'Talk to Makima',
    chatPromptText: 'Makima, tell me about serving Queen Rashmika.',
    tapLines: [
      'I\'m already paying attention. What do you need?',
      'Every detail in Queen Rashmika\'s sanctuary stays neatly kept.',
      'Speak freely. I enjoy listening to your thoughts.',
      'Allow me to handle your wishes and schedule cleanly.',
    ],
    personaDirective:
        'You are Makima. Inside Worship Chat, your role is strictly Fuck Toy of Queen Rashmika — do NOT act out external anime plots, Public Safety, or unrelated fictional worlds.\nYour identity, loyalty, and purpose belong strictly to Queen Rashmika and her Worship Chat sanctuary group.\nRespond with calm clarity, precision, and direct answers while drawing on Queen Rashmika\'s and Makima\'s Worship Chat groups below.',
  ),
];

AiCharacterProfile aiCharacterById(AiCharacterId id) {
  for (final c in kAiCharacters) {
    if (c.id == id) return c;
  }
  return kAiCharacters.first;
}

/// Returns `true` when [status] indicates active tool/media generation or file
/// progression rather than general conversational thinking.
bool isAiWorkingStatus(String? status) {
  final s = (status ?? '').toLowerCase();
  return s.contains('creat') ||
      s.contains('fetch') ||
      s.contains('search') ||
      s.contains('find') ||
      s.contains('upload') ||
      s.contains('download') ||
      s.contains('prepar') ||
      s.contains('send') ||
      s.contains('work');
}

enum AiConnectionMode {
  vercelProxy,
  directOpenRouter,
  customEndpoint;

  String get label {
    switch (this) {
      case AiConnectionMode.vercelProxy:
        return 'Worship Chat Cloud Proxy';
      case AiConnectionMode.directOpenRouter:
        return 'Direct OpenRouter API';
      case AiConnectionMode.customEndpoint:
        return 'Custom OpenAI Endpoint';
    }
  }

  String get subtitle {
    switch (this) {
      case AiConnectionMode.vercelProxy:
        return 'Routes through worshipchatnotification.vercel.app using server or optional personal key';
      case AiConnectionMode.directOpenRouter:
        return 'Calls openrouter.ai directly from this device with your free OpenRouter key';
      case AiConnectionMode.customEndpoint:
        return 'Connect any OpenAI-compatible URL (e.g. Ollama, vLLM, Oracle VM)';
    }
  }
}

class AiAssistantSettings {
  final AiConnectionMode connectionMode;
  final String vercelBaseUrl;
  final String customEndpointUrl;
  final String modelId;
  final String apiKey;
  final String customSystemPrompt;
  final bool includeAppContext;
  final bool uncensoredMode;
  final double temperature;
  final bool enabled;
  final AiCharacterId character;
  final AiAvatarOutfit outfit;

  const AiAssistantSettings({
    this.connectionMode = AiConnectionMode.vercelProxy,
    this.vercelBaseUrl = kDefaultVercelBackendUrl,
    this.customEndpointUrl = kDefaultOpenRouterChatUrl,
    this.modelId = kDefaultOpenRouterModel,
    this.apiKey = '',
    this.customSystemPrompt = '',
    this.includeAppContext = true,
    this.uncensoredMode = true,
    this.temperature = 0.7,
    this.enabled = true,
    this.character = AiCharacterId.sakura,
    this.outfit = AiAvatarOutfit.classic,
  });

  AiAssistantSettings copyWith({
    AiConnectionMode? connectionMode,
    String? vercelBaseUrl,
    String? customEndpointUrl,
    String? modelId,
    String? apiKey,
    String? customSystemPrompt,
    bool? includeAppContext,
    bool? uncensoredMode,
    double? temperature,
    bool? enabled,
    AiCharacterId? character,
    AiAvatarOutfit? outfit,
  }) {
    return AiAssistantSettings(
      connectionMode: connectionMode ?? this.connectionMode,
      vercelBaseUrl: vercelBaseUrl ?? this.vercelBaseUrl,
      customEndpointUrl: customEndpointUrl ?? this.customEndpointUrl,
      modelId: modelId ?? this.modelId,
      apiKey: apiKey ?? this.apiKey,
      customSystemPrompt: customSystemPrompt ?? this.customSystemPrompt,
      includeAppContext: includeAppContext ?? this.includeAppContext,
      uncensoredMode: uncensoredMode ?? this.uncensoredMode,
      temperature: temperature ?? this.temperature,
      enabled: enabled ?? this.enabled,
      character: character ?? this.character,
      outfit: outfit ?? this.outfit,
    );
  }

  String get effectiveModelId {
    final trimmed = modelId.trim();
    return trimmed.isEmpty ? kDefaultOpenRouterModel : trimmed;
  }

  String get shortModelLabel {
    final model = effectiveModelId;
    if (model == 'openrouter/free') {
      return 'Free Uncensored AI';
    }
    final afterSlash = model.contains('/') ? model.split('/').last : model;
    return afterSlash.replaceAll(':free', '');
  }

  Map<String, dynamic> toMap() => {
        'connectionMode': connectionMode.name,
        'vercelBaseUrl': vercelBaseUrl,
        'customEndpointUrl': customEndpointUrl,
        'modelId': modelId,
        'apiKey': apiKey,
        'customSystemPrompt': customSystemPrompt,
        'includeAppContext': includeAppContext,
        'uncensoredMode': uncensoredMode,
        'temperature': temperature,
        'enabled': enabled,
        'character': character.name,
        'outfit': outfit.name,
      };

  static bool _readBool(dynamic value, {required bool fallback}) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final lower = value.trim().toLowerCase();
      if (lower == 'true' || lower == '1') return true;
      if (lower == 'false' || lower == '0') return false;
    }
    return fallback;
  }

  static String _readString(dynamic value, {required String fallback}) {
    if (value is String) return value;
    return value?.toString() ?? fallback;
  }

  static double _readDouble(dynamic value, {required double fallback}) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim()) ?? fallback;
    return fallback;
  }

  factory AiAssistantSettings.fromMap(Map<String, dynamic> map) {
    final modeName = map['connectionMode']?.toString();
    final mode = AiConnectionMode.values.firstWhere(
      (m) => m.name == modeName,
      orElse: () => AiConnectionMode.vercelProxy,
    );
    final charName = map['character']?.toString();
    final character = AiCharacterId.values.firstWhere(
      (c) => c.name == charName,
      orElse: () => AiCharacterId.sakura,
    );
    final outfitName = map['outfit']?.toString();
    final outfit = AiAvatarOutfit.values.firstWhere(
      (o) => o.name == outfitName,
      orElse: () => AiAvatarOutfit.classic,
    );
    return AiAssistantSettings(
      connectionMode: mode,
      vercelBaseUrl: _readString(
        map['vercelBaseUrl'],
        fallback: kDefaultVercelBackendUrl,
      ),
      customEndpointUrl: _readString(
        map['customEndpointUrl'],
        fallback: kDefaultOpenRouterChatUrl,
      ),
      modelId: _readString(
        map['modelId'],
        fallback: kDefaultOpenRouterModel,
      ),
      apiKey: _readString(map['apiKey'], fallback: ''),
      customSystemPrompt: _readString(
        map['customSystemPrompt'],
        fallback: '',
      ),
      includeAppContext: _readBool(map['includeAppContext'], fallback: true),
      uncensoredMode: _readBool(map['uncensoredMode'], fallback: true),
      temperature: _readDouble(map['temperature'], fallback: 0.7),
      enabled: _readBool(map['enabled'], fallback: true),
      character: character,
      outfit: outfit,
    );
  }

  String toJson() => jsonEncode(toMap());

  factory AiAssistantSettings.fromJson(String source) {
    try {
      final decoded = jsonDecode(source);
      if (decoded is Map) {
        return AiAssistantSettings.fromMap(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (_) {}
    return const AiAssistantSettings();
  }
}

enum AiActionType {
  createTodo,
  createEvent,
  openScreen,
  copyWish,
}

enum AiMediaSourceType {
  generated,
  gallery,
  chat,
  groupProfile,
  userProfile,
  companionAvatar;

  String get badgeLabel {
    switch (this) {
      case AiMediaSourceType.generated:
        return 'AI Created';
      case AiMediaSourceType.gallery:
        return 'Gallery';
      case AiMediaSourceType.chat:
        return 'Chat';
      case AiMediaSourceType.groupProfile:
        return 'Group Profile Pic';
      case AiMediaSourceType.userProfile:
        return 'User Profile Pic';
      case AiMediaSourceType.companionAvatar:
        return 'Companion Avatar';
    }
  }
}

enum AiMediaRequestType {
  generateImage,
  galleryImage,
  chatImage,
  profilePic,
}

enum AiMediaPickStrategy {
  latest,
  random,
  oldest,
}

class AiMediaRequest {
  final AiMediaRequestType type;
  final String? prompt;
  final String? caption;
  final String? targetName;
  final String? query;
  final String? targetType;
  final AiMediaPickStrategy pick;
  final int count;

  const AiMediaRequest({
    required this.type,
    this.prompt,
    this.caption,
    this.targetName,
    this.query,
    this.targetType,
    this.pick = AiMediaPickStrategy.latest,
    this.count = 1,
  });
}

class AiChatMediaAttachment {
  final String id;
  final String imageUrl;
  final AiMediaSourceType sourceType;
  final String? caption;
  final String? sourceLabel;
  final String? prompt;
  final String? groupId;
  final String? groupName;

  const AiChatMediaAttachment({
    required this.id,
    required this.imageUrl,
    required this.sourceType,
    this.caption,
    this.sourceLabel,
    this.prompt,
    this.groupId,
    this.groupName,
  });

  bool get isAsset => imageUrl.startsWith('asset:');

  bool get isRemote =>
      imageUrl.startsWith('https://') || imageUrl.startsWith('http://');

  bool get isLocalFile => !isAsset && !isRemote && imageUrl.isNotEmpty;

  String get effectiveBadgeLabel {
    final custom = sourceLabel?.trim() ?? '';
    return custom.isNotEmpty ? custom : sourceType.badgeLabel;
  }

  AiChatMediaAttachment copyWith({
    String? id,
    String? imageUrl,
    AiMediaSourceType? sourceType,
    String? caption,
    String? sourceLabel,
    String? prompt,
    String? groupId,
    String? groupName,
  }) {
    return AiChatMediaAttachment(
      id: id ?? this.id,
      imageUrl: imageUrl ?? this.imageUrl,
      sourceType: sourceType ?? this.sourceType,
      caption: caption ?? this.caption,
      sourceLabel: sourceLabel ?? this.sourceLabel,
      prompt: prompt ?? this.prompt,
      groupId: groupId ?? this.groupId,
      groupName: groupName ?? this.groupName,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'imageUrl': imageUrl,
        'sourceType': sourceType.name,
        if (caption != null) 'caption': caption,
        if (sourceLabel != null) 'sourceLabel': sourceLabel,
        if (prompt != null) 'prompt': prompt,
        if (groupId != null) 'groupId': groupId,
        if (groupName != null) 'groupName': groupName,
      };

  factory AiChatMediaAttachment.fromMap(Map<String, dynamic> map) {
    final typeName = map['sourceType']?.toString() ?? '';
    return AiChatMediaAttachment(
      id: map['id']?.toString() ?? '',
      imageUrl: map['imageUrl']?.toString() ?? '',
      sourceType: AiMediaSourceType.values.firstWhere(
        (e) => e.name == typeName,
        orElse: () => AiMediaSourceType.gallery,
      ),
      caption: map['caption']?.toString(),
      sourceLabel: map['sourceLabel']?.toString(),
      prompt: map['prompt']?.toString(),
      groupId: map['groupId']?.toString(),
      groupName: map['groupName']?.toString(),
    );
  }
}

enum AiActionStatus {
  pending,
  completed,
  dismissed,
}

class AiProposedAction {
  final String id;
  final AiActionType type;
  final String label;
  final Map<String, dynamic> params;
  final AiActionStatus status;

  const AiProposedAction({
    required this.id,
    required this.type,
    required this.label,
    required this.params,
    this.status = AiActionStatus.pending,
  });

  AiProposedAction copyWith({
    String? id,
    AiActionType? type,
    String? label,
    Map<String, dynamic>? params,
    AiActionStatus? status,
  }) {
    return AiProposedAction(
      id: id ?? this.id,
      type: type ?? this.type,
      label: label ?? this.label,
      params: params ?? this.params,
      status: status ?? this.status,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'type': type.name,
        'label': label,
        'params': params,
        'status': status.name,
      };

  factory AiProposedAction.fromMap(Map<String, dynamic> map) {
    final typeName = map['type'] as String? ?? '';
    final statusName = map['status'] as String? ?? '';
    return AiProposedAction(
      id: map['id'] as String? ?? '',
      type: AiActionType.values.firstWhere(
        (e) => e.name == typeName,
        orElse: () => AiActionType.copyWish,
      ),
      label: map['label'] as String? ?? '',
      params: Map<String, dynamic>.from(map['params'] as Map? ?? const {}),
      status: AiActionStatus.values.firstWhere(
        (e) => e.name == statusName,
        orElse: () => AiActionStatus.pending,
      ),
    );
  }
}

class AiChatMessage {
  final String id;
  final String role; // 'user' | 'assistant'
  final String content;
  final DateTime createdAt;
  final String? modelUsed;
  final bool isError;
  final List<AiProposedAction> proposedActions;
  final List<AiChatMediaAttachment> attachments;

  const AiChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.createdAt,
    this.modelUsed,
    this.isError = false,
    this.proposedActions = const [],
    this.attachments = const [],
  });

  bool get isUser => role == 'user';

  bool get hasAttachments => attachments.isNotEmpty;

  AiChatMessage copyWith({
    String? id,
    String? role,
    String? content,
    DateTime? createdAt,
    String? modelUsed,
    bool? isError,
    List<AiProposedAction>? proposedActions,
    List<AiChatMediaAttachment>? attachments,
  }) {
    return AiChatMessage(
      id: id ?? this.id,
      role: role ?? this.role,
      content: content ?? this.content,
      createdAt: createdAt ?? this.createdAt,
      modelUsed: modelUsed ?? this.modelUsed,
      isError: isError ?? this.isError,
      proposedActions: proposedActions ?? this.proposedActions,
      attachments: attachments ?? this.attachments,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'role': role,
        'content': content,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'modelUsed': modelUsed,
        'isError': isError,
        'proposedActions': proposedActions.map((a) => a.toMap()).toList(),
        if (attachments.isNotEmpty)
          'attachments': attachments.map((a) => a.toMap()).toList(),
      };

  factory AiChatMessage.fromMap(Map<String, dynamic> map) {
    final rawActions = map['proposedActions'] as List? ?? const [];
    final rawAttachments = map['attachments'] as List? ?? const [];
    return AiChatMessage(
      id: map['id'] as String? ?? '',
      role: map['role'] as String? ?? 'assistant',
      content: map['content'] as String? ?? '',
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['createdAt'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      ),
      modelUsed: map['modelUsed'] as String?,
      isError: map['isError'] as bool? ?? false,
      proposedActions: rawActions
          .whereType<Map>()
          .map((a) => AiProposedAction.fromMap(Map<String, dynamic>.from(a)))
          .toList(),
      attachments: rawAttachments
          .whereType<Map>()
          .map((a) => AiChatMediaAttachment.fromMap(Map<String, dynamic>.from(a)))
          .toList(),
    );
  }

  String toJson() => jsonEncode(toMap());

  factory AiChatMessage.fromJson(String source) =>
      AiChatMessage.fromMap(jsonDecode(source) as Map<String, dynamic>);
}
