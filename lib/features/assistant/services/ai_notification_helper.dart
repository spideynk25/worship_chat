import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/notification_media_helper.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';

/// Formatted notification title, body, and summary produced for the active AI companion.
class AiNotificationCopy {
  final String title;
  final String body;
  final String? summaryText;

  const AiNotificationCopy({
    required this.title,
    required this.body,
    this.summaryText,
  });
}

/// Resolved AI companion state and circular notification avatar ready to attach
/// to Android & iOS system notifications without Riverpod.
class AiNotificationContext {
  final bool enabled;
  final AiCharacterProfile profile;
  final File? avatarFile;

  const AiNotificationContext({
    required this.enabled,
    required this.profile,
    this.avatarFile,
  });

  AndroidBitmap<Object>? get largeIconBitmap => enabled && avatarFile != null
      ? FilePathAndroidBitmap(avatarFile!.path)
      : null;

  List<DarwinNotificationAttachment> get darwinAttachments =>
      enabled && avatarFile != null
          ? [DarwinNotificationAttachment(avatarFile!.path)]
          : const [];

  Color? get accentColor => enabled ? profile.primaryColor : null;
}

class _CharacterNotifStyle {
  final String emoji;
  final String updateReadyTitle;
  final String updateRequiredTitle;
  final String updateReadyLine;
  final String updateRequiredLine;
  final String wishTitlePrefix;
  final String wishLeadIn;
  final String progressLeadIn;
  final String genericLeadIn;

  const _CharacterNotifStyle({
    required this.emoji,
    required this.updateReadyTitle,
    required this.updateRequiredTitle,
    required this.updateReadyLine,
    required this.updateRequiredLine,
    required this.wishTitlePrefix,
    required this.wishLeadIn,
    required this.progressLeadIn,
    required this.genericLeadIn,
  });
}

/// Shapes common app alerts (app updates, wish reminders, background transfer
/// progress bars, and general system announcements) so the selected anime AI
/// character informs the user with her respective circular portrait avatar.
class AiNotificationHelper {
  AiNotificationHelper._();

  static final Map<AiCharacterId, File> _avatarCache = {};
  static final Map<AiCharacterId, Future<File?>> _inFlightAvatars = {};

  static const Map<AiCharacterId, _CharacterNotifStyle> _styles = {
    AiCharacterId.sakura: _CharacterNotifStyle(
      emoji: '🌸',
      updateReadyTitle: '🌸 Sakura: Worship Chat v{ver} is ready!',
      updateRequiredTitle: '🌸 Sakura: Required Update v{ver}!',
      updateReadyLine:
          "Hey! Good news — Worship Chat v{ver} just arrived! Let's update!",
      updateRequiredLine:
          'Right away! Worship Chat v{ver} is an important required update — out now.',
      wishTitlePrefix: '🌸 Sakura: Wish Reminder',
      wishLeadIn: "Don't forget — ",
      progressLeadIn: 'Handling this right away — ',
      genericLeadIn: 'Hey! Sakura here — ',
    ),
    AiCharacterId.hinata: _CharacterNotifStyle(
      emoji: '💜',
      updateReadyTitle: '💜 Hinata: Update v{ver} Available',
      updateRequiredTitle: '💜 Hinata: Important Update v{ver}',
      updateReadyLine:
          "H-hello! Worship Chat v{ver} is ready whenever you'd like to update.",
      updateRequiredLine:
          'Um, excuse me... an important Worship Chat update (v{ver}) is needed right away.',
      wishTitlePrefix: '💜 Hinata: Wish Reminder',
      wishLeadIn: 'Um, gentle wish reminder... ',
      progressLeadIn: 'Carefully handling this — ',
      genericLeadIn: 'Um, excuse me... ',
    ),
    AiCharacterId.nami: _CharacterNotifStyle(
      emoji: '🍊',
      updateReadyTitle: '🍊 Nami: Worship Chat v{ver} Ready!',
      updateRequiredTitle: '🍊 Nami: Required Update v{ver}!',
      updateReadyLine:
          "Hey! Worship Chat v{ver} is out — let's grab the update!",
      updateRequiredLine:
          'Important update! Upgrade to Worship Chat v{ver} right now.',
      wishTitlePrefix: '🍊 Nami: Wish Reminder',
      wishLeadIn: 'Heads up on the clock! ',
      progressLeadIn: 'Taking care of this — ',
      genericLeadIn: 'Hey! Nami checking in — ',
    ),
    AiCharacterId.makima: _CharacterNotifStyle(
      emoji: '🦊',
      updateReadyTitle: '🦊 Makima: Update v{ver} Ready',
      updateRequiredTitle: '🦊 Makima: Mandatory Update v{ver}',
      updateReadyLine:
          "A quiet note — Worship Chat v{ver} is waiting whenever you're ready.",
      updateRequiredLine:
          'Worship Chat v{ver} is required now. Please allow me to apply this update.',
      wishTitlePrefix: '🦊 Makima: Wish Reminder',
      wishLeadIn: 'Allow me to remind you — ',
      progressLeadIn: 'Leave this to me — ',
      genericLeadIn: 'A quiet update for you — ',
    ),
  };

  @visibleForTesting
  static void resetForTests() {
    _avatarCache.clear();
    _inFlightAvatars.clear();
  }

  /// Reads the persisted [AiAssistantSettings] safely from [SharedPreferences]
  /// in either the main isolate or a background FCM isolate.
  static Future<AiAssistantSettings> loadSettings({
    SharedPreferences? prefsOverride,
    bool reloadPrefs = false,
  }) async {
    try {
      final prefs = prefsOverride ?? await SharedPreferences.getInstance();
      if (reloadPrefs) {
        try {
          await prefs.reload();
        } catch (_) {}
      }
      final raw = prefs.getString(kAiAssistantSettingsPrefKey);
      if (raw == null || raw.isEmpty) {
        return const AiAssistantSettings();
      }
      return AiAssistantSettings.fromJson(raw);
    } catch (_) {
      return const AiAssistantSettings();
    }
  }

  /// Resolves and caches a circular PNG portrait file for [profile].
  /// Uses an in-memory cache so rapid progress updates never re-decode assets.
  static Future<File?> resolveAvatarFile(
    AiCharacterProfile profile, {
    Directory? cacheDirOverride,
    AssetBundle? assetBundleOverride,
  }) async {
    if (cacheDirOverride == null && assetBundleOverride == null) {
      final cached = _avatarCache[profile.id];
      if (cached != null && cached.existsSync() && cached.lengthSync() > 0) {
        return cached;
      }
      final existingFuture = _inFlightAvatars[profile.id];
      if (existingFuture != null) {
        return existingFuture;
      }
    }

    final future = _createAndCacheAvatar(
      profile,
      cacheDirOverride: cacheDirOverride,
      assetBundleOverride: assetBundleOverride,
    );

    if (cacheDirOverride == null && assetBundleOverride == null) {
      _inFlightAvatars[profile.id] = future;
      future.whenComplete(() => _inFlightAvatars.remove(profile.id));
    }

    return future;
  }

  static Future<File?> _createAndCacheAvatar(
    AiCharacterProfile profile, {
    Directory? cacheDirOverride,
    AssetBundle? assetBundleOverride,
  }) async {
    final file = await NotificationMediaHelper.createCircularAvatarFromAsset(
      assetPath: profile.assetPath,
      cacheDirOverride: cacheDirOverride,
      assetBundleOverride: assetBundleOverride,
    );
    if (file != null && cacheDirOverride == null && assetBundleOverride == null) {
      _avatarCache[profile.id] = file;
    }
    return file;
  }

  /// Resolves the active companion context (enabled flag, character profile,
  /// and circular portrait bitmap file) for posting common notifications.
  static Future<AiNotificationContext> resolveActiveContext({
    bool includeAvatar = true,
    bool reloadPrefs = false,
    SharedPreferences? prefsOverride,
    Directory? cacheDirOverride,
    AssetBundle? assetBundleOverride,
  }) async {
    final settings = await loadSettings(
      prefsOverride: prefsOverride,
      reloadPrefs: reloadPrefs,
    );
    final profile = settings.character.profile;
    if (!settings.enabled) {
      return AiNotificationContext(
        enabled: false,
        profile: profile,
        avatarFile: null,
      );
    }

    final avatarFile = includeAvatar
        ? await resolveAvatarFile(
            profile,
            cacheDirOverride: cacheDirOverride,
            assetBundleOverride: assetBundleOverride,
          )
        : null;

    return AiNotificationContext(
      enabled: true,
      profile: profile,
      avatarFile: avatarFile,
    );
  }

  static _CharacterNotifStyle _styleFor(AiCharacterProfile profile) {
    return _styles[profile.id] ?? _styles[AiCharacterId.sakura]!;
  }

  /// Formats an App Update notification in the active character's voice,
  /// preserving standard copy when AI is turned off in Settings.
  static AiNotificationCopy formatAppUpdate({
    required AiNotificationContext context,
    required String versionName,
    required int versionCode,
    String? releaseNotes,
    bool forceUpdate = false,
  }) {
    final cleanVersion = versionName
        .trim()
        .replaceFirst(RegExp(r'^v', caseSensitive: false), '');
    final trimmedNotes = releaseNotes?.trim() ?? '';

    if (!context.enabled) {
      final title = forceUpdate
          ? '⚡ Required Update: Worship Chat v$cleanVersion'
          : '✨ Worship Chat v$cleanVersion Available';
      final body = trimmedNotes.isNotEmpty
          ? trimmedNotes
          : 'Tap to download and install Build $versionCode.';
      return AiNotificationCopy(
        title: title,
        body: body,
        summaryText: 'Worship Chat Update',
      );
    }

    final style = _styleFor(context.profile);
    final titleTemplate =
        forceUpdate ? style.updateRequiredTitle : style.updateReadyTitle;
    final lineTemplate =
        forceUpdate ? style.updateRequiredLine : style.updateReadyLine;

    final title = titleTemplate.replaceAll('{ver}', cleanVersion);
    final voiceLine = lineTemplate.replaceAll('{ver}', cleanVersion);
    final body = trimmedNotes.isNotEmpty
        ? '$voiceLine\n$trimmedNotes'
        : '$voiceLine Tap to install Build $versionCode.';

    return AiNotificationCopy(
      title: title,
      body: body,
      summaryText: '${context.profile.name} • App Update',
    );
  }

  /// Formats a Wish Reminder deadline alert in the active character's voice,
  /// preserving standard copy when AI is turned off in Settings.
  static AiNotificationCopy formatWishReminder({
    required AiNotificationContext context,
    required String rawTitle,
    required String rawBody,
  }) {
    if (!context.enabled) {
      return AiNotificationCopy(
        title: rawTitle,
        body: rawBody,
        summaryText: 'Royal Wish Reminder',
      );
    }

    final style = _styleFor(context.profile);
    final pctMatch = RegExp(r'(\d+%)').firstMatch(rawTitle);
    final pctSuffix = pctMatch != null ? ' (${pctMatch.group(1)})' : '';

    return AiNotificationCopy(
      title: '${style.wishTitlePrefix}$pctSuffix',
      body: '${style.wishLeadIn}$rawBody',
      summaryText: '${context.profile.name} • Wish Reminder',
    );
  }

  /// Formats a background progress notification (uploads, downloads, ZIPs,
  /// bulk wishes) so the active companion reports progress live.
  static AiNotificationCopy formatProgress({
    required AiNotificationContext context,
    required String rawTitle,
    required String rawMessage,
    int? progress,
    int? maxProgress,
  }) {
    if (!context.enabled) {
      return AiNotificationCopy(
        title: rawTitle,
        body: rawMessage,
        summaryText: 'Background Transfer',
      );
    }

    final style = _styleFor(context.profile);
    final hasDeterminate =
        progress != null && maxProgress != null && maxProgress > 0;
    final pctText = hasDeterminate
        ? ' (${((progress / maxProgress) * 100).round().clamp(0, 100)}%)'
        : '';

    return AiNotificationCopy(
      title: '${style.emoji} ${context.profile.shortName}: $rawTitle$pctText',
      body: '${style.progressLeadIn}$rawMessage',
      summaryText: '${context.profile.name} • Progress',
    );
  }

  /// Formats general system/common alerts without a chat sender or group.
  static AiNotificationCopy formatGenericNotification({
    required AiNotificationContext context,
    required String rawTitle,
    required String rawBody,
  }) {
    if (!context.enabled) {
      return AiNotificationCopy(
        title: rawTitle,
        body: rawBody,
      );
    }

    final style = _styleFor(context.profile);
    final trimmedTitle = rawTitle.trim();
    final hasCharacterPrefix = trimmedTitle
        .toLowerCase()
        .startsWith(context.profile.shortName.toLowerCase());
    final title = hasCharacterPrefix
        ? trimmedTitle
        : '${style.emoji} ${context.profile.shortName}: $trimmedTitle';

    return AiNotificationCopy(
      title: title,
      body: '${style.genericLeadIn}$rawBody',
      summaryText: '${context.profile.name} • Notice',
    );
  }
}
