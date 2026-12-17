import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/media_cache_service.dart';
import 'package:worship_chat/common/utils/utils.dart';

/// Input descriptor for pinning or syncing an image or video into the Home / Desktop Widget.
class HomeWidgetPhotoInput {
  final String id;
  final String? imageUrl;
  final String? localPath;
  final String? thumbnailUrl;
  final String mediaType;
  final String title;
  final String subtitle;
  final String groupId;
  final String groupName;

  const HomeWidgetPhotoInput({
    required this.id,
    this.imageUrl,
    this.localPath,
    this.thumbnailUrl,
    this.mediaType = 'image',
    this.title = '',
    this.subtitle = '',
    this.groupId = '',
    this.groupName = '',
  });

  bool get isVideo =>
      mediaType == 'video' ||
      looksLikeVideoPathOrUrl(imageUrl) ||
      looksLikeVideoPathOrUrl(localPath);
}

/// Deep-link target emitted when tapping a widget photo, video, or birthday on
/// Android, macOS, or Windows.
class HomeWidgetGalleryTarget {
  final String photoId;
  final String groupId;
  final String groupName;
  final String title;
  final String slotId;
  final String mediaType;
  final String sourceUrl;
  final bool openSettings;
  final bool openBirthdays;
  final String launchNonce;

  const HomeWidgetGalleryTarget({
    this.photoId = '',
    this.groupId = '',
    this.groupName = '',
    this.title = '',
    this.slotId = '',
    this.mediaType = 'image',
    this.sourceUrl = '',
    this.openSettings = false,
    this.openBirthdays = false,
    this.launchNonce = '',
  });

  bool get hasGroup => groupId.trim().isNotEmpty;
  bool get isVideo =>
      mediaType == 'video' || looksLikeVideoPathOrUrl(sourceUrl);
}

/// Persisted photo or video entry cached on-disk for the Android & Desktop Widget.
class HomeWidgetPhoto {
  final String id;
  final String localPath;
  final String sourceUrl;
  final String mediaType;
  final String videoLocalPath;
  final String title;
  final String subtitle;
  final String groupId;
  final String groupName;

  const HomeWidgetPhoto({
    required this.id,
    required this.localPath,
    this.sourceUrl = '',
    this.mediaType = 'image',
    this.videoLocalPath = '',
    this.title = '',
    this.subtitle = '',
    this.groupId = '',
    this.groupName = '',
  });

  bool get isVideo =>
      mediaType == 'video' ||
      videoLocalPath.isNotEmpty ||
      looksLikeVideoPathOrUrl(sourceUrl) ||
      looksLikeVideoPathOrUrl(localPath);

  Map<String, dynamic> toJson() => {
        'id': id,
        'path': localPath,
        'url': sourceUrl,
        'mediaType': isVideo ? 'video' : 'image',
        if (videoLocalPath.isNotEmpty) 'videoPath': videoLocalPath,
        'title': title,
        'subtitle': subtitle,
        if (groupId.isNotEmpty) 'groupId': groupId,
        if (groupName.isNotEmpty) 'groupName': groupName,
      };

  Map<String, dynamic> toCloudJson() => {
        'id': id,
        'url': sourceUrl,
        'mediaType': isVideo ? 'video' : 'image',
        'title': title,
        'subtitle': subtitle,
        if (groupId.isNotEmpty) 'groupId': groupId,
        if (groupName.isNotEmpty) 'groupName': groupName,
      };

  static HomeWidgetPhoto? fromJson(
    Map<String, dynamic>? map, {
    bool allowEmptyPath = false,
  }) {
    if (map == null) return null;
    final path = map['path']?.toString().trim() ?? '';
    final url = map['url']?.toString().trim() ?? '';
    final videoPath = map['videoPath']?.toString().trim() ?? '';
    if (!allowEmptyPath && path.isEmpty && videoPath.isEmpty) return null;
    if (allowEmptyPath && path.isEmpty && url.isEmpty && videoPath.isEmpty) {
      return null;
    }
    final rawId = map['id']?.toString().trim() ?? '';
    final rawMediaType = map['mediaType']?.toString().trim().toLowerCase() ?? '';
    final detectedVideo = rawMediaType == 'video' ||
        videoPath.isNotEmpty ||
        looksLikeVideoPathOrUrl(url) ||
        looksLikeVideoPathOrUrl(path);
    return HomeWidgetPhoto(
      id: rawId.isNotEmpty ? rawId : (path.isNotEmpty ? path : url),
      localPath: path,
      sourceUrl: url,
      mediaType: detectedVideo ? 'video' : 'image',
      videoLocalPath: videoPath,
      title: map['title']?.toString().trim() ?? '',
      subtitle: map['subtitle']?.toString().trim() ?? '',
      groupId: map['groupId']?.toString().trim() ?? '',
      groupName: map['groupName']?.toString().trim() ?? '',
    );
  }
}

/// Kind of widget slot rendered by Android / macOS / Windows native widgets.
enum HomeWidgetKind {
  photo,
  video,
  birthday;

  static HomeWidgetKind fromRaw(String? raw) {
    final clean = raw?.trim().toLowerCase() ?? '';
    switch (clean) {
      case 'birthday':
        return HomeWidgetKind.birthday;
      case 'video':
        return HomeWidgetKind.video;
      case 'photo':
      case 'media':
      default:
        return HomeWidgetKind.photo;
    }
  }
}

/// Input descriptor for populating a Birthday Home Widget slot.
class HomeWidgetBirthdayInput {
  final String id;
  final String celebrantName;
  final String title;
  final int month;
  final int day;
  final int year;
  final bool isRecurring;
  final String groupId;
  final String groupName;
  final String queendom;
  final String? avatarUrl;
  final String? localAvatarPath;
  final String? fallbackAssetPath;

  const HomeWidgetBirthdayInput({
    required this.id,
    required this.celebrantName,
    required this.title,
    required this.month,
    required this.day,
    required this.year,
    this.isRecurring = true,
    this.groupId = '',
    this.groupName = '',
    this.queendom = '',
    this.avatarUrl,
    this.localAvatarPath,
    this.fallbackAssetPath,
  });
}

/// Persisted birthday entry for Birthday Home Widgets on Android, macOS, and Windows.
class HomeWidgetBirthdayEntry {
  final String id;
  final String celebrantName;
  final String title;
  final int month;
  final int day;
  final int year;
  final bool isRecurring;
  final int daysUntil;
  final String groupId;
  final String groupName;
  final String queendom;
  final String avatarUrl;
  final String localAvatarPath;

  const HomeWidgetBirthdayEntry({
    required this.id,
    required this.celebrantName,
    required this.title,
    required this.month,
    required this.day,
    required this.year,
    this.isRecurring = true,
    this.daysUntil = 0,
    this.groupId = '',
    this.groupName = '',
    this.queendom = '',
    this.avatarUrl = '',
    this.localAvatarPath = '',
  });

  static int calculateDaysUntil({
    required int month,
    required int day,
    required int year,
    required bool isRecurring,
    DateTime? reference,
  }) {
    final now = reference ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final safeMonth = month.clamp(1, 12);
    final safeDay = day.clamp(1, 31);
    if (!isRecurring) {
      final target = DateTime(year > 0 ? year : now.year, safeMonth, safeDay);
      return target.difference(today).inDays;
    }
    var next = DateTime(now.year, safeMonth, safeDay);
    if (next.isBefore(today)) {
      next = DateTime(now.year + 1, safeMonth, safeDay);
    }
    return next.difference(today).inDays;
  }

  int computeDaysUntil({DateTime? reference}) {
    if (month <= 0 || day <= 0) return daysUntil;
    return calculateDaysUntil(
      month: month,
      day: day,
      year: year,
      isRecurring: isRecurring,
      reference: reference,
    );
  }

  String countdownLabel({DateTime? reference}) {
    final d = computeDaysUntil(reference: reference);
    if (d == 0) return 'Today';
    if (d == 1) return 'Tomorrow';
    if (d > 1) return 'In $d days';
    return 'Passed';
  }

  String dateLabel({DateTime? reference}) {
    final ref = reference ?? DateTime.now();
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final mName = months[(month.clamp(1, 12)) - 1];
    if (isRecurring || year == ref.year || year <= 0) {
      return '$mName $day';
    }
    return '$mName $day, $year';
  }

  HomeWidgetBirthdayEntry copyWith({
    int? daysUntil,
    String? localAvatarPath,
  }) {
    return HomeWidgetBirthdayEntry(
      id: id,
      celebrantName: celebrantName,
      title: title,
      month: month,
      day: day,
      year: year,
      isRecurring: isRecurring,
      daysUntil: daysUntil ?? this.daysUntil,
      groupId: groupId,
      groupName: groupName,
      queendom: queendom,
      avatarUrl: avatarUrl,
      localAvatarPath: localAvatarPath ?? this.localAvatarPath,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'celebrantName': celebrantName,
        'title': title,
        'month': month,
        'day': day,
        'year': year,
        'isRecurring': isRecurring,
        'daysUntil': computeDaysUntil(),
        'groupId': groupId,
        'groupName': groupName,
        'queendom': queendom,
        'avatarUrl': avatarUrl,
        'avatarPath': localAvatarPath,
      };

  Map<String, dynamic> toCloudJson() => {
        'id': id,
        'celebrantName': celebrantName,
        'title': title,
        'month': month,
        'day': day,
        'year': year,
        'isRecurring': isRecurring,
        'daysUntil': daysUntil,
        'groupId': groupId,
        'groupName': groupName,
        'queendom': queendom,
        'avatarUrl': avatarUrl,
      };

  static HomeWidgetBirthdayEntry? fromJson(Map<String, dynamic>? map) {
    if (map == null) return null;
    final id = map['id']?.toString().trim() ?? '';
    final celebrant = map['celebrantName']?.toString().trim() ?? '';
    final title = map['title']?.toString().trim() ?? '';
    if (id.isEmpty && celebrant.isEmpty && title.isEmpty) return null;
    final month = (map['month'] as num?)?.toInt() ?? 1;
    final day = (map['day'] as num?)?.toInt() ?? 1;
    final year = (map['year'] as num?)?.toInt() ?? DateTime.now().year;
    final isRecurring = map['isRecurring'] != false;
    return HomeWidgetBirthdayEntry(
      id: id.isNotEmpty ? id : '${celebrant}_${month}_$day',
      celebrantName: celebrant.isNotEmpty ? celebrant : title,
      title: title.isNotEmpty ? title : "$celebrant's Birthday",
      month: month,
      day: day,
      year: year,
      isRecurring: isRecurring,
      daysUntil: (map['daysUntil'] as num?)?.toInt() ??
          calculateDaysUntil(
            month: month,
            day: day,
            year: year,
            isRecurring: isRecurring,
          ),
      groupId: map['groupId']?.toString().trim() ?? '',
      groupName: map['groupName']?.toString().trim() ?? '',
      queendom: map['queendom']?.toString().trim() ?? '',
      avatarUrl: map['avatarUrl']?.toString().trim() ?? '',
      localAvatarPath: map['avatarPath']?.toString().trim() ?? '',
    );
  }
}

/// Visual frame theme presets supported independently per widget slot.
class HomeWidgetThemePreset {
  static const String obsidian = 'obsidian';
  static const String glass = 'glass';
  static const String gold = 'gold';
  static const String rose = 'rose';
  static const String minimal = 'minimal';

  static const List<String> all = [obsidian, glass, gold, rose, minimal];

  static String normalize(String? raw) {
    final v = raw?.trim().toLowerCase() ?? '';
    return all.contains(v) ? v : obsidian;
  }
}

/// Action triggered when the user taps/clicks the widget body itself.
class HomeWidgetTapAction {
  static const String openGallery = 'open_gallery';
  static const String nextItem = 'next_item';
  static const String openBirthdays = 'open_birthdays';
  static const String openSettings = 'open_settings';
  static const String none = 'none';

  static const List<String> all = [
    openGallery,
    nextItem,
    openBirthdays,
    openSettings,
    none,
  ];

  static String normalize(String? raw) {
    final v = raw?.trim().toLowerCase() ?? '';
    return all.contains(v) ? v : openGallery;
  }
}

/// Normalized widget image scaling mode (`cover` = Fill & Crop, `contain` = Fit Full Image).
class HomeWidgetFitMode {
  static const String cover = 'cover';
  static const String contain = 'contain';

  static String normalize(String? raw) {
    return raw?.trim().toLowerCase() == contain ? contain : cover;
  }
}

String normalizeWidgetHexColor(String? raw, {String fallback = '#FFFF2D78'}) {
  final clean = raw?.trim().replaceAll('#', '').toUpperCase() ?? '';
  if (clean.length == 6 && int.tryParse(clean, radix: 16) != null) {
    return '#FF$clean';
  }
  if (clean.length == 8 && int.tryParse(clean, radix: 16) != null) {
    return '#$clean';
  }
  return fallback;
}

/// Independent configuration & playlist for a single Home / Desktop widget slot.
class HomeWidgetSlot {
  final String slotId;
  final String name;
  final HomeWidgetKind kind;
  final List<HomeWidgetPhoto> photos;
  final List<HomeWidgetBirthdayEntry> birthdays;
  final String birthdayFilter;
  final List<String> selectedBirthdayIds;
  final String selectedQueendomFilter;
  final bool showUpcomingList;
  final int currentIndex;
  final bool showTitle;
  final bool showCounter;
  final bool showControls;
  final bool showVideoBadge;
  final int intervalSeconds;
  final String sourceLabel;
  final bool shuffleOrder;
  final String themePreset;
  final String accentColorHex;
  final String fitMode;
  final double cornerRadius;
  final double borderWidth;
  final double backgroundOpacity;
  final double frameWidth;
  final double frameHeight;
  final String tapAction;
  final bool syncToCloud;
  final bool desktopWidgetVisible;
  final bool desktopAlwaysOnTop;
  final int updatedAtMs;

  const HomeWidgetSlot({
    required this.slotId,
    this.name = 'Widget 1',
    this.kind = HomeWidgetKind.photo,
    this.photos = const [],
    this.birthdays = const [],
    this.birthdayFilter = 'all',
    this.selectedBirthdayIds = const [],
    this.selectedQueendomFilter = '',
    this.showUpcomingList = true,
    this.currentIndex = 0,
    this.showTitle = true,
    this.showCounter = true,
    this.showControls = true,
    this.showVideoBadge = true,
    int? intervalSeconds,
    int intervalMinutes = 60,
    this.sourceLabel = 'Custom Pins',
    this.shuffleOrder = false,
    this.themePreset = HomeWidgetThemePreset.obsidian,
    this.accentColorHex = '#FFFF2D78',
    this.fitMode = HomeWidgetFitMode.cover,
    this.cornerRadius = 20.0,
    this.borderWidth = 1.2,
    this.backgroundOpacity = 1.0,
    this.frameWidth = 260.0,
    this.frameHeight = 320.0,
    this.tapAction = HomeWidgetTapAction.openGallery,
    this.syncToCloud = true,
    this.desktopWidgetVisible = false,
    this.desktopAlwaysOnTop = true,
    this.updatedAtMs = 0,
  }) : intervalSeconds =
            intervalSeconds ?? (intervalMinutes <= 0 ? 0 : intervalMinutes * 60);

  int get intervalMinutes => intervalSeconds <= 0
      ? 0
      : (intervalSeconds < 60 ? 1 : (intervalSeconds / 60).round());

  bool get isPhotoWidget => kind == HomeWidgetKind.photo;
  bool get isVideoWidget => kind == HomeWidgetKind.video;
  bool get isMediaWidget => isPhotoWidget || isVideoWidget;
  bool get isBirthdayWidget => kind == HomeWidgetKind.birthday;
  int get itemCount => isBirthdayWidget ? birthdays.length : photos.length;
  bool get isEmpty =>
      isBirthdayWidget ? birthdays.isEmpty : photos.isEmpty;

  /// Returns only entries whose birthday occurs TODAY (`daysUntil == 0`) using
  /// [reference] (defaults to local current time).
  List<HomeWidgetBirthdayEntry> todayBirthdays({DateTime? reference}) {
    if (!isBirthdayWidget) return const [];
    return birthdays
        .where((entry) => entry.computeDaysUntil(reference: reference) == 0)
        .toList();
  }

  HomeWidgetSlot copyWith({
    String? slotId,
    String? name,
    HomeWidgetKind? kind,
    List<HomeWidgetPhoto>? photos,
    List<HomeWidgetBirthdayEntry>? birthdays,
    String? birthdayFilter,
    List<String>? selectedBirthdayIds,
    String? selectedQueendomFilter,
    bool? showUpcomingList,
    int? currentIndex,
    bool? showTitle,
    bool? showCounter,
    bool? showControls,
    bool? showVideoBadge,
    int? intervalSeconds,
    int? intervalMinutes,
    String? sourceLabel,
    bool? shuffleOrder,
    String? themePreset,
    String? accentColorHex,
    String? fitMode,
    double? cornerRadius,
    double? borderWidth,
    double? backgroundOpacity,
    double? frameWidth,
    double? frameHeight,
    String? tapAction,
    bool? syncToCloud,
    bool? desktopWidgetVisible,
    bool? desktopAlwaysOnTop,
    int? updatedAtMs,
  }) {
    final nextKind = kind ?? this.kind;
    final nextPhotos = photos ?? this.photos;
    final nextBirthdays = birthdays ?? this.birthdays;
    final count =
        nextKind == HomeWidgetKind.birthday ? nextBirthdays.length : nextPhotos.length;
    final rawIndex = currentIndex ?? this.currentIndex;
    final safeIndex = count == 0 ? 0 : ((rawIndex % count) + count) % count;
    final nextSeconds = intervalSeconds ??
        (intervalMinutes != null
            ? (intervalMinutes <= 0 ? 0 : intervalMinutes * 60)
            : this.intervalSeconds);

    return HomeWidgetSlot(
      slotId: slotId ?? this.slotId,
      name: (name ?? this.name).trim().isNotEmpty
          ? (name ?? this.name).trim()
          : this.name,
      kind: nextKind,
      photos: nextPhotos,
      birthdays: nextBirthdays,
      birthdayFilter: birthdayFilter ?? this.birthdayFilter,
      selectedBirthdayIds: selectedBirthdayIds ?? this.selectedBirthdayIds,
      selectedQueendomFilter:
          selectedQueendomFilter ?? this.selectedQueendomFilter,
      showUpcomingList: showUpcomingList ?? this.showUpcomingList,
      currentIndex: safeIndex,
      showTitle: showTitle ?? this.showTitle,
      showCounter: showCounter ?? this.showCounter,
      showControls: showControls ?? this.showControls,
      showVideoBadge: showVideoBadge ?? this.showVideoBadge,
      intervalSeconds: nextSeconds < 0 ? 0 : nextSeconds,
      sourceLabel: sourceLabel ?? this.sourceLabel,
      shuffleOrder: shuffleOrder ?? this.shuffleOrder,
      themePreset: themePreset != null
          ? HomeWidgetThemePreset.normalize(themePreset)
          : this.themePreset,
      accentColorHex: accentColorHex != null
          ? normalizeWidgetHexColor(accentColorHex, fallback: this.accentColorHex)
          : this.accentColorHex,
      fitMode: fitMode != null
          ? HomeWidgetFitMode.normalize(fitMode)
          : this.fitMode,
      cornerRadius: (cornerRadius ?? this.cornerRadius).clamp(0.0, 36.0),
      borderWidth: (borderWidth ?? this.borderWidth).clamp(0.0, 4.0),
      backgroundOpacity:
          (backgroundOpacity ?? this.backgroundOpacity).clamp(0.25, 1.0),
      frameWidth: (frameWidth ?? this.frameWidth).clamp(160.0, 560.0),
      frameHeight: (frameHeight ?? this.frameHeight).clamp(160.0, 560.0),
      tapAction: tapAction != null
          ? HomeWidgetTapAction.normalize(tapAction)
          : this.tapAction,
      syncToCloud: syncToCloud ?? this.syncToCloud,
      desktopWidgetVisible: desktopWidgetVisible ?? this.desktopWidgetVisible,
      desktopAlwaysOnTop: desktopAlwaysOnTop ?? this.desktopAlwaysOnTop,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  Map<String, dynamic> _sharedStyleAndPrefsMap() => {
        'slotId': slotId,
        'name': name,
        'kind': kind.name,
        'birthdayFilter': birthdayFilter,
        'selectedBirthdayIds': selectedBirthdayIds,
        'selectedQueendomFilter': selectedQueendomFilter,
        'showUpcomingList': showUpcomingList,
        'currentIndex': currentIndex,
        'showTitle': showTitle,
        'showCounter': showCounter,
        'showControls': showControls,
        'showVideoBadge': showVideoBadge,
        'intervalSeconds': intervalSeconds,
        'intervalMinutes': intervalMinutes,
        'sourceLabel': sourceLabel,
        'shuffleOrder': shuffleOrder,
        'themePreset': themePreset,
        'accentColorHex': accentColorHex,
        'fitMode': fitMode,
        'cornerRadius': cornerRadius,
        'borderWidth': borderWidth,
        'backgroundOpacity': backgroundOpacity,
        'frameWidth': frameWidth,
        'frameHeight': frameHeight,
        'tapAction': tapAction,
        'syncToCloud': syncToCloud,
        'updatedAtMs': updatedAtMs,
      };

  Map<String, dynamic> toJson() => {
        ..._sharedStyleAndPrefsMap(),
        'photos': photos.map((p) => p.toJson()).toList(),
        'birthdays': birthdays.map((b) => b.toJson()).toList(),
        'desktopWidgetVisible': desktopWidgetVisible,
        'desktopAlwaysOnTop': desktopAlwaysOnTop,
      };

  Map<String, dynamic> toCloudJson() => {
        ..._sharedStyleAndPrefsMap(),
        'photos': photos
            .where((p) => p.sourceUrl.trim().isNotEmpty)
            .map((p) => p.toCloudJson())
            .toList(),
        'birthdays': birthdays.map((b) => b.toCloudJson()).toList(),
      };

  static HomeWidgetSlot? fromJson(
    Map<String, dynamic>? map, {
    bool allowEmptyPath = false,
    String fallbackSlotId = HomeWidgetConfig.defaultSlotId,
    String fallbackName = 'Widget 1',
  }) {
    if (map == null) return null;
    final rawId = map['slotId']?.toString().trim() ?? '';
    final slotId = rawId.isNotEmpty ? rawId : fallbackSlotId;
    final rawName = map['name']?.toString().trim() ?? '';
    final name = rawName.isNotEmpty ? rawName : fallbackName;
    final kind = HomeWidgetKind.fromRaw(map['kind']?.toString());

    final rawList = map['photos'];
    final photos = <HomeWidgetPhoto>[];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is Map) {
          final parsed = HomeWidgetPhoto.fromJson(
            Map<String, dynamic>.from(item),
            allowEmptyPath: allowEmptyPath,
          );
          if (parsed != null) photos.add(parsed);
        }
      }
    }

    final rawBirthdays = map['birthdays'];
    final birthdays = <HomeWidgetBirthdayEntry>[];
    if (rawBirthdays is List) {
      for (final item in rawBirthdays) {
        if (item is Map) {
          final parsed = HomeWidgetBirthdayEntry.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (parsed != null) birthdays.add(parsed);
        }
      }
    }

    final selectedIds = <String>[];
    final rawSelectedIds = map['selectedBirthdayIds'];
    if (rawSelectedIds is List) {
      for (final id in rawSelectedIds) {
        final s = id?.toString().trim() ?? '';
        if (s.isNotEmpty) selectedIds.add(s);
      }
    }

    final rawSec = (map['intervalSeconds'] as num?)?.toInt();
    final rawMin = (map['intervalMinutes'] as num?)?.toInt();
    final intervalSec = rawSec ??
        (rawMin != null ? (rawMin <= 0 ? 0 : rawMin * 60) : 3600);

    final itemCount =
        kind == HomeWidgetKind.birthday ? birthdays.length : photos.length;
    final rawIdx = (map['currentIndex'] as num?)?.toInt() ?? 0;
    final safeIdx = itemCount == 0 ? 0 : rawIdx.clamp(0, itemCount - 1);
    return HomeWidgetSlot(
      slotId: slotId,
      name: name,
      kind: kind,
      photos: photos,
      birthdays: birthdays,
      birthdayFilter: map['birthdayFilter']?.toString().trim().isNotEmpty == true
          ? map['birthdayFilter'].toString().trim()
          : 'all',
      selectedBirthdayIds: selectedIds,
      selectedQueendomFilter:
          map['selectedQueendomFilter']?.toString().trim() ?? '',
      showUpcomingList: map['showUpcomingList'] != false,
      currentIndex: safeIdx,
      showTitle: map['showTitle'] != false,
      showCounter: map['showCounter'] != false,
      showControls: map['showControls'] != false,
      showVideoBadge: map['showVideoBadge'] != false,
      intervalSeconds: intervalSec < 0 ? 0 : intervalSec,
      sourceLabel: map['sourceLabel']?.toString().trim().isNotEmpty == true
          ? map['sourceLabel'].toString().trim()
          : (kind == HomeWidgetKind.birthday ? 'Birthdays' : 'Custom Pins'),
      shuffleOrder: map['shuffleOrder'] == true,
      themePreset: HomeWidgetThemePreset.normalize(map['themePreset']?.toString()),
      accentColorHex: normalizeWidgetHexColor(map['accentColorHex']?.toString()),
      fitMode: HomeWidgetFitMode.normalize(map['fitMode']?.toString()),
      cornerRadius:
          ((map['cornerRadius'] as num?)?.toDouble() ?? 20.0).clamp(0.0, 36.0),
      borderWidth:
          ((map['borderWidth'] as num?)?.toDouble() ?? 1.2).clamp(0.0, 4.0),
      backgroundOpacity:
          ((map['backgroundOpacity'] as num?)?.toDouble() ?? 1.0).clamp(0.25, 1.0),
      frameWidth:
          ((map['frameWidth'] as num?)?.toDouble() ?? 260.0).clamp(160.0, 560.0),
      frameHeight:
          ((map['frameHeight'] as num?)?.toDouble() ?? 320.0).clamp(160.0, 560.0),
      tapAction: HomeWidgetTapAction.normalize(map['tapAction']?.toString()),
      syncToCloud: map['syncToCloud'] != false,
      desktopWidgetVisible: map['desktopWidgetVisible'] == true,
      desktopAlwaysOnTop: map['desktopAlwaysOnTop'] != false,
      updatedAtMs: (map['updatedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Persisted configuration for one or more independent Android & Desktop Photo Widgets.
class HomeWidgetConfig {
  static const String defaultSlotId = 'default';

  final List<HomeWidgetSlot> slots;
  final String selectedSlotId;
  final Map<int, String> androidBindings;

  final List<HomeWidgetPhoto> _legacyPhotos;
  final int _legacyCurrentIndex;
  final bool _legacyShowTitle;
  final int _legacyIntervalMinutes;
  final String _legacySourceLabel;
  final bool _legacyShuffleOrder;
  final bool _legacyDesktopWidgetVisible;
  final bool _legacyDesktopAlwaysOnTop;
  final int _legacyUpdatedAtMs;

  const HomeWidgetConfig({
    List<HomeWidgetPhoto> photos = const [],
    int currentIndex = 0,
    bool showTitle = true,
    int intervalMinutes = 60,
    String sourceLabel = 'Custom Pins',
    bool shuffleOrder = false,
    bool desktopWidgetVisible = false,
    bool desktopAlwaysOnTop = true,
    int updatedAtMs = 0,
    this.slots = const [],
    this.selectedSlotId = defaultSlotId,
    this.androidBindings = const {},
  })  : _legacyPhotos = photos,
        _legacyCurrentIndex = currentIndex,
        _legacyShowTitle = showTitle,
        _legacyIntervalMinutes = intervalMinutes,
        _legacySourceLabel = sourceLabel,
        _legacyShuffleOrder = shuffleOrder,
        _legacyDesktopWidgetVisible = desktopWidgetVisible,
        _legacyDesktopAlwaysOnTop = desktopAlwaysOnTop,
        _legacyUpdatedAtMs = updatedAtMs;

  List<HomeWidgetSlot> get effectiveSlots {
    if (slots.isNotEmpty) return slots;
    final safeIdx = _legacyPhotos.isEmpty
        ? 0
        : ((_legacyCurrentIndex % _legacyPhotos.length) +
                  _legacyPhotos.length) %
              _legacyPhotos.length;
    return [
      HomeWidgetSlot(
        slotId: selectedSlotId.trim().isNotEmpty
            ? selectedSlotId.trim()
            : defaultSlotId,
        name: 'Widget 1',
        photos: _legacyPhotos,
        currentIndex: safeIdx,
        showTitle: _legacyShowTitle,
        intervalMinutes: _legacyIntervalMinutes,
        sourceLabel: _legacySourceLabel,
        shuffleOrder: _legacyShuffleOrder,
        desktopWidgetVisible: _legacyDesktopWidgetVisible,
        desktopAlwaysOnTop: _legacyDesktopAlwaysOnTop,
        updatedAtMs: _legacyUpdatedAtMs,
      ),
    ];
  }

  HomeWidgetSlot slotById(String? slotId) {
    final all = effectiveSlots;
    final cleanId = slotId?.trim() ?? '';
    if (cleanId.isNotEmpty) {
      for (final s in all) {
        if (s.slotId == cleanId) return s;
      }
    }
    final sel = selectedSlotId.trim();
    for (final s in all) {
      if (s.slotId == sel) return s;
    }
    return all.first;
  }

  HomeWidgetSlot get activeSlot => slotById(selectedSlotId);

  List<HomeWidgetPhoto> get photos => activeSlot.photos;
  int get currentIndex => activeSlot.currentIndex;
  bool get showTitle => activeSlot.showTitle;
  int get intervalMinutes => activeSlot.intervalMinutes;
  String get sourceLabel => activeSlot.sourceLabel;
  bool get shuffleOrder => activeSlot.shuffleOrder;
  bool get desktopWidgetVisible => activeSlot.desktopWidgetVisible;
  bool get desktopAlwaysOnTop => activeSlot.desktopAlwaysOnTop;
  int get updatedAtMs {
    var maxTs = _legacyUpdatedAtMs;
    for (final s in effectiveSlots) {
      if (s.updatedAtMs > maxTs) maxTs = s.updatedAtMs;
    }
    return maxTs;
  }

  List<int> appWidgetIdsForSlot(String slotId) {
    final result = <int>[];
    androidBindings.forEach((appWidgetId, boundSlotId) {
      if (boundSlotId == slotId) result.add(appWidgetId);
    });
    return result;
  }

  HomeWidgetConfig copyWith({
    List<HomeWidgetSlot>? slots,
    String? selectedSlotId,
    Map<int, String>? androidBindings,
    List<HomeWidgetPhoto>? photos,
    int? currentIndex,
    bool? showTitle,
    int? intervalMinutes,
    String? sourceLabel,
    bool? shuffleOrder,
    bool? desktopWidgetVisible,
    bool? desktopAlwaysOnTop,
    int? updatedAtMs,
  }) {
    final baseSlots = List<HomeWidgetSlot>.from(slots ?? effectiveSlots);
    final nextSelected = selectedSlotId ??
        (baseSlots.any((s) => s.slotId == this.selectedSlotId)
            ? this.selectedSlotId
            : baseSlots.first.slotId);

    final hasLegacyOverrides = photos != null ||
        currentIndex != null ||
        showTitle != null ||
        intervalMinutes != null ||
        sourceLabel != null ||
        shuffleOrder != null ||
        desktopWidgetVisible != null ||
        desktopAlwaysOnTop != null ||
        updatedAtMs != null;

    if (hasLegacyOverrides && baseSlots.isNotEmpty) {
      final targetIdx = baseSlots.indexWhere((s) => s.slotId == nextSelected);
      final idx = targetIdx >= 0 ? targetIdx : 0;
      baseSlots[idx] = baseSlots[idx].copyWith(
        photos: photos,
        currentIndex: currentIndex,
        showTitle: showTitle,
        intervalMinutes: intervalMinutes,
        sourceLabel: sourceLabel,
        shuffleOrder: shuffleOrder,
        desktopWidgetVisible: desktopWidgetVisible,
        desktopAlwaysOnTop: desktopAlwaysOnTop,
        updatedAtMs: updatedAtMs,
      );
    }

    return HomeWidgetConfig(
      slots: baseSlots,
      selectedSlotId: nextSelected,
      androidBindings: androidBindings ?? this.androidBindings,
      updatedAtMs: updatedAtMs ?? _legacyUpdatedAtMs,
    );
  }

  Map<String, dynamic> toMap() {
    final all = effectiveSlots;
    final active = activeSlot;
    return {
      'selectedSlotId': active.slotId,
      'slots': all.map((s) => s.toJson()).toList(),
      'androidBindings': {
        for (final entry in androidBindings.entries)
          entry.key.toString(): entry.value,
      },
      'photos': active.photos.map((p) => p.toJson()).toList(),
      'currentIndex': active.currentIndex,
      'showTitle': active.showTitle,
      'intervalMinutes': active.intervalMinutes,
      'sourceLabel': active.sourceLabel,
      'shuffleOrder': active.shuffleOrder,
      'desktopWidgetVisible': active.desktopWidgetVisible,
      'desktopAlwaysOnTop': active.desktopAlwaysOnTop,
      'updatedAtMs': updatedAtMs,
    };
  }

  Map<String, dynamic> toCloudMap() {
    final all = effectiveSlots;
    final cloudSlots = all.where((s) => s.syncToCloud).toList();
    final primarySynced = cloudSlots.isNotEmpty ? cloudSlots.first : activeSlot;
    return {
      'slots': cloudSlots.map((s) => s.toCloudJson()).toList(),
      if (primarySynced.syncToCloud) ...{
        'photos': primarySynced.photos
            .where((p) => p.sourceUrl.trim().isNotEmpty)
            .map((p) => p.toCloudJson())
            .toList(),
        'currentIndex': primarySynced.currentIndex,
        'showTitle': primarySynced.showTitle,
        'intervalMinutes': primarySynced.intervalMinutes,
        'intervalSeconds': primarySynced.intervalSeconds,
        'sourceLabel': primarySynced.sourceLabel,
        'shuffleOrder': primarySynced.shuffleOrder,
      },
      'updatedAtMs': updatedAtMs,
    };
  }

  String toJsonString() => jsonEncode(toMap());

  static HomeWidgetConfig fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const HomeWidgetConfig();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const HomeWidgetConfig();
      final map = Map<String, dynamic>.from(decoded);

      final parsedBindings = <int, String>{};
      final rawBindings = map['androidBindings'];
      if (rawBindings is Map) {
        rawBindings.forEach((k, v) {
          final id = int.tryParse(k.toString());
          final slotId = v?.toString().trim() ?? '';
          if (id != null && slotId.isNotEmpty) {
            parsedBindings[id] = slotId;
          }
        });
      }

      final rawSlots = map['slots'];
      if (rawSlots is List && rawSlots.isNotEmpty) {
        final slots = <HomeWidgetSlot>[];
        for (int i = 0; i < rawSlots.length; i++) {
          final rawSlot = rawSlots[i];
          if (rawSlot is Map) {
            final parsed = HomeWidgetSlot.fromJson(
              Map<String, dynamic>.from(rawSlot),
              fallbackSlotId: i == 0 ? defaultSlotId : 'slot_${i + 1}',
              fallbackName: 'Widget ${i + 1}',
            );
            if (parsed != null) slots.add(parsed);
          }
        }
        if (slots.isNotEmpty) {
          final rawSel = map['selectedSlotId']?.toString().trim() ?? '';
          final selected = slots.any((s) => s.slotId == rawSel)
              ? rawSel
              : slots.first.slotId;
          return HomeWidgetConfig(
            slots: slots,
            selectedSlotId: selected,
            androidBindings: parsedBindings,
            updatedAtMs: (map['updatedAtMs'] as num?)?.toInt() ?? 0,
          );
        }
      }

      // Backward compatibility for single-slot JSON payloads.
      final legacySlot = HomeWidgetSlot.fromJson(
        map,
        fallbackSlotId: defaultSlotId,
        fallbackName: 'Widget 1',
      );
      if (legacySlot == null) return const HomeWidgetConfig();
      return HomeWidgetConfig(
        slots: [legacySlot],
        selectedSlotId: legacySlot.slotId,
        androidBindings: parsedBindings,
        updatedAtMs: legacySlot.updatedAtMs,
      );
    } catch (_) {
      return const HomeWidgetConfig();
    }
  }
}

/// Snapshot of native widget placement state reported by Android / macOS / Windows.
class HomeWidgetNativeStatus {
  final int installedCount;
  final bool canPin;
  final int videoInstalledCount;
  final bool videoCanPin;
  final int birthdayInstalledCount;
  final bool birthdayCanPin;
  final int currentIndex;
  final bool desktopSupported;
  final bool desktopVisible;
  final bool desktopAlwaysOnTop;
  final Map<int, String> bindings;
  final Map<int, String> videoBindings;
  final Map<int, String> birthdayBindings;
  final Map<String, int> slotIndexes;
  final Map<String, bool> slotDesktopVisible;
  final Map<String, bool> slotDesktopAlwaysOnTop;
  final List<String> installedSlotIds;
  final List<Map<String, dynamic>> nativeExtraSlots;

  const HomeWidgetNativeStatus({
    this.installedCount = 0,
    this.canPin = false,
    this.videoInstalledCount = 0,
    this.videoCanPin = false,
    this.birthdayInstalledCount = 0,
    this.birthdayCanPin = false,
    this.currentIndex = 0,
    this.desktopSupported = false,
    this.desktopVisible = false,
    this.desktopAlwaysOnTop = true,
    this.bindings = const {},
    this.videoBindings = const {},
    this.birthdayBindings = const {},
    this.slotIndexes = const {},
    this.slotDesktopVisible = const {},
    this.slotDesktopAlwaysOnTop = const {},
    this.installedSlotIds = const [],
    this.nativeExtraSlots = const [],
  });

  bool isSlotPlacedOnAndroid(String slotId) =>
      bindings.values.contains(slotId) ||
      videoBindings.values.contains(slotId) ||
      birthdayBindings.values.contains(slotId) ||
      installedSlotIds.contains(slotId);

  int androidCountForSlot(String slotId) =>
      bindings.values.where((s) => s == slotId).length +
      videoBindings.values.where((s) => s == slotId).length +
      birthdayBindings.values.where((s) => s == slotId).length;

  List<int> appWidgetIdsForSlot(
    String slotId, {
    bool birthday = false,
    bool video = false,
  }) {
    final source = birthday
        ? birthdayBindings
        : (video ? videoBindings : bindings);
    return [
      for (final entry in source.entries)
        if (entry.value == slotId) entry.key,
    ]..sort();
  }

  bool get isVideoPlacedOnAndroid => videoInstalledCount > 0;
  bool get isBirthdayPlacedOnAndroid => birthdayInstalledCount > 0;
}

typedef WidgetDirectoryProvider = Future<Directory> Function();
typedef WidgetMediaResolver = Future<String?> Function(String url);
typedef WidgetCloudWriter = Future<void> Function(Map<String, dynamic> payload);
typedef WidgetCloudReader = Future<Map<String, dynamic>?> Function();
typedef WidgetVideoThumbnailExtractor = Future<String?> Function(
  String videoPath,
  String outputPath,
);
typedef WidgetAssetBytesLoader = Future<Uint8List?> Function(String assetPath);

/// Manages cached widget photos & videos, birthday countdown widgets, cloud
/// sync across Android / macOS / Windows, rotation preferences, and native
/// AppWidget / Desktop Widget rendering.
class HomeWidgetService {
  HomeWidgetService({
    MethodChannel? channelOverride,
    MethodChannel? eventsChannelOverride,
    this._directoryProviderOverride,
    this._mediaResolverOverride,
    this._isAndroidOverride,
    this._isDesktopOverride,
    this._cloudWriterOverride,
    this._cloudReaderOverride,
    this._videoThumbnailExtractorOverride,
    this._assetBytesLoaderOverride,
    DateTime Function()? nowProvider,
  })  : _channel = channelOverride ?? const MethodChannel('worship_chat/device'),
        _eventsChannel = eventsChannelOverride ??
            const MethodChannel('worship_chat/home_widget_events'),
        _nowProvider = nowProvider ?? DateTime.now;

  static final HomeWidgetService instance = HomeWidgetService();

  static const String prefsKey = 'worship_photo_widget_config_v1';
  static const int maxPlaylistLength = 24;
  static const int maxBirthdayEntries = 16;

  final MethodChannel _channel;
  final MethodChannel _eventsChannel;
  final WidgetDirectoryProvider? _directoryProviderOverride;
  final WidgetMediaResolver? _mediaResolverOverride;
  final bool? _isAndroidOverride;
  final bool? _isDesktopOverride;
  final WidgetCloudWriter? _cloudWriterOverride;
  final WidgetCloudReader? _cloudReaderOverride;
  final WidgetVideoThumbnailExtractor? _videoThumbnailExtractorOverride;
  final WidgetAssetBytesLoader? _assetBytesLoaderOverride;
  final DateTime Function() _nowProvider;
  final math.Random _random = math.Random();

  final ValueNotifier<HomeWidgetConfig> configNotifier =
      ValueNotifier<HomeWidgetConfig>(const HomeWidgetConfig());

  void Function(HomeWidgetGalleryTarget target)? _onOpenGalleryRequested;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _cloudSub;
  StreamSubscription<User?>? _authSub;
  final Map<String, int> _lastDesktopStepAtMs = {};
  final Set<String> _handledLaunchNonces = <String>{};
  Timer? _desktopRotationTimer;
  bool _initialized = false;
  bool _isApplyingCloudSnapshot = false;

  HomeWidgetConfig get currentConfig => configNotifier.value;

  @visibleForTesting
  static WidgetDirectoryProvider? debugDirectoryProviderOverride;

  bool get isAndroidPlatform {
    if (_isAndroidOverride != null) return _isAndroidOverride;
    if (_isDesktopOverride != null) return false;
    final caps = AppCapabilities.current;
    return !caps.isWeb && caps.platform == TargetPlatform.android;
  }

  bool get isDesktopPlatform {
    if (_isDesktopOverride != null) return _isDesktopOverride;
    if (_isAndroidOverride != null) return false;
    final caps = AppCapabilities.current;
    return !caps.isWeb &&
        (caps.platform == TargetPlatform.macOS ||
            caps.platform == TargetPlatform.windows);
  }

  bool get isSupportedPlatform => isAndroidPlatform || isDesktopPlatform;

  /// Initializes native event bridge, loads cached playlist, starts desktop
  /// rotation timer (if applicable), and enables cross-device Firestore sync.
  Future<void> initialize({
    void Function(HomeWidgetGalleryTarget target)? onOpenGallery,
  }) async {
    if (onOpenGallery != null) {
      _onOpenGalleryRequested = onOpenGallery;
    }
    if (_initialized) {
      return;
    }
    _initialized = true;

    _eventsChannel.setMethodCallHandler(_handleNativeEvent);
    final config = await loadConfig();
    if (isDesktopPlatform &&
        config.effectiveSlots.any(
          (s) => s.itemCount > 0 || s.desktopWidgetVisible,
        )) {
      await _pushNativeUpdate(config);
      _rescheduleDesktopRotationTimer(config);
    }

    _attachCloudSync();
  }

  bool _claimLaunchNonce(String nonce) {
    final clean = nonce.trim();
    if (clean.isEmpty) return true;
    if (_handledLaunchNonces.contains(clean)) {
      return false;
    }
    _handledLaunchNonces.add(clean);
    while (_handledLaunchNonces.length > 40) {
      _handledLaunchNonces.remove(_handledLaunchNonces.first);
    }
    return true;
  }

  Future<void> _ensureSlotAdopted(String slotId) async {
    final clean = slotId.trim();
    if (clean.isEmpty) return;
    if (!configNotifier.value.effectiveSlots.any((s) => s.slotId == clean)) {
      await loadConfig();
    }
  }

  /// Checks quickly whether Android has a buffered widget launch payload.
  Future<bool> hasPendingWidgetLaunch() async {
    if (!isAndroidPlatform) return false;
    try {
      final res = await _channel.invokeMethod<bool>('hasPendingWidgetLaunch');
      return res == true;
    } catch (_) {
      return false;
    }
  }

  /// Checks whether the app was launched/resumed by tapping the native widget.
  Future<HomeWidgetGalleryTarget?> consumePendingLaunchTarget() async {
    if (!isSupportedPlatform) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'consumePendingWidgetLaunch',
      );
      if (raw == null) return null;
      final launchNonce = raw['launchNonce']?.toString().trim() ?? '';
      if (!_claimLaunchNonce(launchNonce)) {
        return null;
      }
      final groupId = raw['groupId']?.toString().trim() ?? '';
      final photoId = raw['photoId']?.toString().trim() ?? '';
      final slotId = raw['slotId']?.toString().trim() ?? '';
      final openSettings = raw['openSettings'] == true;
      final openBirthdays = raw['openBirthdays'] == true;
      if (groupId.isEmpty &&
          photoId.isEmpty &&
          slotId.isEmpty &&
          !openSettings &&
          !openBirthdays) {
        return null;
      }
      await _ensureSlotAdopted(slotId);
      final resolvedOpenSettings = openSettings ||
          (groupId.isEmpty && photoId.isEmpty && !openBirthdays);
      return HomeWidgetGalleryTarget(
        photoId: photoId,
        groupId: groupId,
        groupName: raw['groupName']?.toString().trim() ?? '',
        title: raw['title']?.toString().trim() ?? '',
        slotId: slotId,
        mediaType: raw['mediaType']?.toString().trim() ?? 'image',
        sourceUrl: raw['sourceUrl']?.toString().trim() ?? '',
        openSettings: resolvedOpenSettings,
        openBirthdays: openBirthdays,
        launchNonce: launchNonce,
      );
    } catch (_) {
      return null;
    }
  }

  /// Disposes runtime listeners and rotation timers cleanly.
  Future<void> disposeRuntime() async {
    _desktopRotationTimer?.cancel();
    _desktopRotationTimer = null;
    _lastDesktopStepAtMs.clear();
    _handledLaunchNonces.clear();
    await _cloudSub?.cancel();
    _cloudSub = null;
    await _authSub?.cancel();
    _authSub = null;
    _initialized = false;
  }

  Future<dynamic> _handleNativeEvent(MethodCall call) async {
    switch (call.method) {
      case 'onWidgetsChanged':
        await loadConfig();
        return true;
      case 'onDesktopWidgetAction':
      case 'onPhotoWidgetTapped':
        final args = (call.arguments is Map)
            ? Map<String, dynamic>.from(call.arguments as Map)
            : const <String, dynamic>{};
        final action = args['action']?.toString().trim().toLowerCase() ?? '';
        final rawSlotId = args['slotId']?.toString().trim() ?? '';
        final slotId = rawSlotId.isNotEmpty ? rawSlotId : null;
        final launchNonce = args['launchNonce']?.toString().trim() ?? '';
        switch (action) {
          case 'next':
            await nextPhoto(slotId: slotId);
            break;
          case 'prev':
          case 'previous':
            await previousPhoto(slotId: slotId);
            break;
          case 'shuffle':
            await shuffleNextPhoto(slotId: slotId);
            break;
          case 'toggle_pin':
            final curr = configNotifier.value;
            final targetSlot = curr.slotById(slotId);
            final nextPin = args['alwaysOnTop'] is bool
                ? args['alwaysOnTop'] as bool
                : !targetSlot.desktopAlwaysOnTop;
            await _persistLocalDesktopFlags(
              slotId: targetSlot.slotId,
              alwaysOnTop: nextPin,
            );
            break;
          case 'closed':
          case 'hide':
            await _persistLocalDesktopFlags(slotId: slotId, visible: false);
            break;
          case 'shown':
          case 'show':
            await _persistLocalDesktopFlags(slotId: slotId, visible: true);
            break;
          case 'open_settings':
            if (!_claimLaunchNonce(launchNonce)) return true;
            if (slotId != null) await _ensureSlotAdopted(slotId);
            _dispatchSettingsOpen(
              slotId: slotId ?? '',
              launchNonce: launchNonce,
            );
            break;
          case 'open_birthdays':
            if (!_claimLaunchNonce(launchNonce)) return true;
            if (slotId != null) await _ensureSlotAdopted(slotId);
            _dispatchBirthdaysOpen(
              slotId: slotId ?? '',
              launchNonce: launchNonce,
            );
            break;
          case 'none':
            break;
          case 'open_gallery':
          default:
            if (!_claimLaunchNonce(launchNonce)) return true;
            if (slotId != null) await _ensureSlotAdopted(slotId);
            if (args['openSettings'] == true) {
              _dispatchSettingsOpen(
                slotId: slotId ?? '',
                launchNonce: launchNonce,
              );
            } else if (args['openBirthdays'] == true) {
              _dispatchBirthdaysOpen(
                slotId: slotId ?? '',
                launchNonce: launchNonce,
              );
            } else {
              _dispatchGalleryOpen(
                args,
                slotId: slotId,
                launchNonce: launchNonce,
              );
            }
            break;
        }
        return true;
      default:
        return null;
    }
  }

  void _dispatchSettingsOpen({
    required String slotId,
    String launchNonce = '',
  }) {
    final cb = _onOpenGalleryRequested;
    if (cb == null) return;
    cb(
      HomeWidgetGalleryTarget(
        slotId: slotId,
        openSettings: true,
        launchNonce: launchNonce,
      ),
    );
  }

  void _dispatchBirthdaysOpen({
    required String slotId,
    String launchNonce = '',
  }) {
    final cb = _onOpenGalleryRequested;
    if (cb == null) return;
    cb(
      HomeWidgetGalleryTarget(
        slotId: slotId,
        openBirthdays: true,
        launchNonce: launchNonce,
      ),
    );
  }

  void _dispatchGalleryOpen(
    Map<String, dynamic> args, {
    String? slotId,
    String launchNonce = '',
  }) {
    final cb = _onOpenGalleryRequested;
    if (cb == null) return;
    var groupId = args['groupId']?.toString().trim() ?? '';
    var groupName = args['groupName']?.toString().trim() ?? '';
    var title = args['title']?.toString().trim() ?? '';
    var mediaType = args['mediaType']?.toString().trim() ?? 'image';
    var sourceUrl = args['sourceUrl']?.toString().trim() ?? '';
    final photoId = args['photoId']?.toString().trim() ?? '';

    final current = configNotifier.value;
    final targetSlot = current.slotById(slotId);
    if (targetSlot.isBirthdayWidget) {
      if (targetSlot.birthdays.isNotEmpty) {
        final idx =
            targetSlot.currentIndex.clamp(0, targetSlot.birthdays.length - 1);
        final activeBday = targetSlot.birthdays[idx];
        if (groupId.isEmpty) groupId = activeBday.groupId;
        if (groupName.isEmpty) groupName = activeBday.groupName;
        if (title.isEmpty) title = activeBday.celebrantName;
      }
      cb(
        HomeWidgetGalleryTarget(
          photoId: photoId,
          groupId: groupId,
          groupName: groupName.isNotEmpty ? groupName : title,
          title: title,
          slotId: targetSlot.slotId,
          openBirthdays: groupId.isEmpty,
          launchNonce: launchNonce,
        ),
      );
      return;
    }
    if (targetSlot.photos.isNotEmpty) {
      final idx = targetSlot.currentIndex.clamp(0, targetSlot.photos.length - 1);
      final active = targetSlot.photos[idx];
      if (groupId.isEmpty) groupId = active.groupId;
      if (groupName.isEmpty) groupName = active.groupName;
      if (title.isEmpty) title = active.title;
      if (sourceUrl.isEmpty) sourceUrl = active.sourceUrl;
      if (mediaType != 'video' && active.isVideo) mediaType = 'video';
    }
    cb(
      HomeWidgetGalleryTarget(
        photoId: photoId,
        groupId: groupId,
        groupName: groupName.isNotEmpty ? groupName : title,
        title: title,
        slotId: targetSlot.slotId,
        mediaType: mediaType,
        sourceUrl: sourceUrl,
        launchNonce: launchNonce,
      ),
    );
  }

  Future<void> _persistLocalDesktopFlags({
    String? slotId,
    bool? visible,
    bool? alwaysOnTop,
  }) async {
    final current = await loadConfig();
    final targetId = _resolveSlotId(current, slotId);
    final nextConfig = _updateSlot(
      current,
      targetId,
      (slot) => slot.copyWith(
        desktopWidgetVisible: visible ?? slot.desktopWidgetVisible,
        desktopAlwaysOnTop: alwaysOnTop ?? slot.desktopAlwaysOnTop,
      ),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, nextConfig.toJsonString());
    configNotifier.value = nextConfig;
  }

  Future<Directory> _getWidgetDirectory() async {
    final override = _directoryProviderOverride ?? debugDirectoryProviderOverride;
    final base = override != null
        ? await override()
        : await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/photo_widget');
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir;
  }

  String _resolveSlotId(HomeWidgetConfig config, String? slotId) {
    final clean = slotId?.trim() ?? '';
    if (clean.isNotEmpty &&
        config.effectiveSlots.any((s) => s.slotId == clean)) {
      return clean;
    }
    return config.activeSlot.slotId;
  }

  HomeWidgetConfig _updateSlot(
    HomeWidgetConfig config,
    String targetSlotId,
    HomeWidgetSlot Function(HomeWidgetSlot slot) transform, {
    int? configUpdatedAtMs,
    bool selectTarget = false,
  }) {
    final nextSlots = config.effectiveSlots.map((slot) {
      if (slot.slotId != targetSlotId) return slot;
      return transform(slot);
    }).toList();
    return config.copyWith(
      slots: nextSlots,
      selectedSlotId: selectTarget ? targetSlotId : config.selectedSlotId,
      updatedAtMs: configUpdatedAtMs,
    );
  }

  String _nextWidgetDisplayName(
    List<HomeWidgetSlot> slots, {
    HomeWidgetKind kind = HomeWidgetKind.photo,
  }) {
    final usedNames = slots.map((s) => s.name.trim().toLowerCase()).toSet();
    if (kind == HomeWidgetKind.birthday) {
      return _nextBirthdayWidgetDisplayName(slots);
    }
    if (kind == HomeWidgetKind.video) {
      var idx = 1;
      while (usedNames.contains('video widget $idx')) {
        idx++;
      }
      return 'Video Widget $idx';
    }
    var idx = 1;
    while (usedNames.contains('widget $idx') ||
        usedNames.contains('photo widget $idx')) {
      idx++;
    }
    return slots.isEmpty ? 'Widget $idx' : 'Photo Widget $idx';
  }

  /// Loads stored config, syncs current indices and launcher bindings from
  /// native widget state across all slots, and updates [configNotifier].
  Future<HomeWidgetConfig> loadConfig() async {
    final prefs = await SharedPreferences.getInstance();
    var config = HomeWidgetConfig.fromJsonString(prefs.getString(prefsKey));
    var dirty = false;

    final cleanedSlots = <HomeWidgetSlot>[];
    for (final slot in config.effectiveSlots) {
      var slotChanged = false;
      final valid = <HomeWidgetPhoto>[];
      for (final p in slot.photos) {
        final hasMain = p.localPath.isNotEmpty && File(p.localPath).existsSync();
        final hasVideo = p.videoLocalPath.isNotEmpty &&
            File(p.videoLocalPath).existsSync();
        if (hasMain || hasVideo) {
          if (hasVideo && !hasMain) {
            final fallbackPoster =
                await _createFallbackVideoPosterFile(idSeed: p.id);
            if (fallbackPoster != null) {
              valid.add(
                HomeWidgetPhoto(
                  id: p.id,
                  localPath: fallbackPoster,
                  sourceUrl: p.sourceUrl,
                  mediaType: p.mediaType,
                  videoLocalPath: p.videoLocalPath,
                  title: p.title,
                  subtitle: p.subtitle,
                  groupId: p.groupId,
                  groupName: p.groupName,
                ),
              );
              slotChanged = true;
              continue;
            }
          }
          valid.add(
            hasVideo || p.videoLocalPath.isEmpty
                ? p
                : HomeWidgetPhoto(
                    id: p.id,
                    localPath: p.localPath,
                    sourceUrl: p.sourceUrl,
                    mediaType: p.mediaType,
                    title: p.title,
                    subtitle: p.subtitle,
                    groupId: p.groupId,
                    groupName: p.groupName,
                  ),
          );
        } else {
          slotChanged = true;
        }
      }

      final validBirthdays = <HomeWidgetBirthdayEntry>[];
      for (final b in slot.birthdays) {
        if (b.localAvatarPath.isNotEmpty &&
            !File(b.localAvatarPath).existsSync()) {
          validBirthdays.add(b.copyWith(localAvatarPath: ''));
          slotChanged = true;
        } else {
          validBirthdays.add(b);
        }
      }

      if (slotChanged) {
        dirty = true;
        cleanedSlots.add(
          slot.copyWith(photos: valid, birthdays: validBirthdays),
        );
      } else {
        cleanedSlots.add(slot);
      }
    }
    if (dirty) {
      config = config.copyWith(slots: cleanedSlots);
    }

    if (isSupportedPlatform) {
      final nativeStatus = await getNativeStatus();
      var slots = List<HomeWidgetSlot>.from(config.effectiveSlots);
      var slotsModified = false;

      // Adopt any extra widgets placed directly via Android launcher.
      for (final rawExtra in nativeStatus.nativeExtraSlots) {
        final extraId = rawExtra['slotId']?.toString().trim() ?? '';
        if (extraId.isEmpty || slots.any((s) => s.slotId == extraId)) continue;
        final extraKind = HomeWidgetKind.fromRaw(rawExtra['kind']?.toString());
        final extraName = rawExtra['name']?.toString().trim() ?? '';
        slots.add(
          HomeWidgetSlot(
            slotId: extraId,
            kind: extraKind,
            name: extraName.isNotEmpty
                ? extraName
                : _nextWidgetDisplayName(slots, kind: extraKind),
            sourceLabel: extraKind == HomeWidgetKind.video
                ? 'No Video Selected'
                : (extraKind == HomeWidgetKind.birthday
                    ? 'Birthdays'
                    : 'No Photos Selected'),
            tapAction: extraKind == HomeWidgetKind.birthday
                ? HomeWidgetTapAction.openBirthdays
                : HomeWidgetTapAction.openGallery,
          ),
        );
        slotsModified = true;
      }

      for (final boundSlotId in nativeStatus.bindings.values) {
        if (boundSlotId.isEmpty || slots.any((s) => s.slotId == boundSlotId)) {
          continue;
        }
        slots.add(
          HomeWidgetSlot(
            slotId: boundSlotId,
            kind: HomeWidgetKind.photo,
            name: _nextWidgetDisplayName(slots, kind: HomeWidgetKind.photo),
            sourceLabel: 'No Photos Selected',
          ),
        );
        slotsModified = true;
      }

      for (final boundSlotId in nativeStatus.videoBindings.values) {
        if (boundSlotId.isEmpty || slots.any((s) => s.slotId == boundSlotId)) {
          continue;
        }
        slots.add(
          HomeWidgetSlot(
            slotId: boundSlotId,
            kind: HomeWidgetKind.video,
            name: _nextWidgetDisplayName(slots, kind: HomeWidgetKind.video),
            sourceLabel: 'No Video Selected',
          ),
        );
        slotsModified = true;
      }

      for (final boundSlotId in nativeStatus.birthdayBindings.values) {
        if (boundSlotId.isEmpty || slots.any((s) => s.slotId == boundSlotId)) {
          continue;
        }
        slots.add(
          HomeWidgetSlot(
            slotId: boundSlotId,
            kind: HomeWidgetKind.birthday,
            name: _nextBirthdayWidgetDisplayName(slots),
            sourceLabel: 'Birthdays',
            tapAction: HomeWidgetTapAction.openBirthdays,
          ),
        );
        slotsModified = true;
      }

      final primarySlotId = config.activeSlot.slotId;
      for (int i = 0; i < slots.length; i++) {
        var slot = slots[i];
        final nativeIdx = nativeStatus.slotIndexes[slot.slotId] ??
            (nativeStatus.slotIndexes.isEmpty && slot.slotId == primarySlotId
                ? nativeStatus.currentIndex
                : null);
        if (nativeIdx != null &&
            nativeIdx != slot.currentIndex &&
            nativeIdx >= 0 &&
            nativeIdx < slot.itemCount) {
          slot = slot.copyWith(currentIndex: nativeIdx);
          slotsModified = true;
        }
        if (isDesktopPlatform && nativeStatus.desktopSupported) {
          final nativeVis = nativeStatus.slotDesktopVisible[slot.slotId] ??
              (nativeStatus.slotDesktopVisible.isEmpty &&
                      slot.slotId == primarySlotId
                  ? nativeStatus.desktopVisible
                  : null);
          final nativePin = nativeStatus.slotDesktopAlwaysOnTop[slot.slotId] ??
              (nativeStatus.slotDesktopAlwaysOnTop.isEmpty &&
                      slot.slotId == primarySlotId
                  ? nativeStatus.desktopAlwaysOnTop
                  : null);
          if ((nativeVis != null && nativeVis != slot.desktopWidgetVisible) ||
              (nativePin != null && nativePin != slot.desktopAlwaysOnTop)) {
            slot = slot.copyWith(
              desktopWidgetVisible: nativeVis ?? slot.desktopWidgetVisible,
              desktopAlwaysOnTop: nativePin ?? slot.desktopAlwaysOnTop,
            );
            slotsModified = true;
          }
        }
        slots[i] = slot;
      }

      final bindingsChanged =
          !mapEquals(config.androidBindings, nativeStatus.bindings);
      if (slotsModified || bindingsChanged) {
        config = config.copyWith(
          slots: slots,
          androidBindings: nativeStatus.bindings,
        );
        dirty = true;
      }
    }

    if (dirty) {
      await prefs.setString(prefsKey, config.toJsonString());
    }

    configNotifier.value = config;
    return config;
  }

  Future<String?> _createFallbackVideoPosterFile({required String idSeed}) async {
    try {
      final widgetDir = await _getWidgetDirectory();
      final digest =
          sha1.convert(utf8.encode('vposter_$idSeed')).toString().substring(0, 16);
      final targetFile = File('${widgetDir.path}/widget_vthumb_$digest.png');
      if (targetFile.existsSync() && targetFile.lengthSync() > 0) {
        return targetFile.path;
      }

      final canvas = img.Image(width: 320, height: 320);
      img.fill(canvas, color: img.ColorRgb8(22, 20, 38));
      // Subtle radial-style dark vignette / accent border
      img.drawRect(
        canvas,
        x1: 6,
        y1: 6,
        x2: 313,
        y2: 313,
        color: img.ColorRgb8(255, 45, 120),
        thickness: 4,
      );
      img.fillCircle(
        canvas,
        x: 160,
        y: 160,
        radius: 54,
        color: img.ColorRgb8(36, 30, 56),
      );
      img.drawCircle(
        canvas,
        x: 160,
        y: 160,
        radius: 54,
        color: img.ColorRgb8(255, 215, 0),
      );
      // Center white play triangle
      for (int dx = -16; dx <= 24; dx++) {
        final progress = (dx + 16) / 40.0;
        final halfH = ((1.0 - progress) * 26).round();
        for (int dy = -halfH; dy <= halfH; dy++) {
          canvas.setPixelRgb(160 + dx, 160 + dy, 255, 255, 255);
        }
      }
      targetFile.writeAsBytesSync(img.encodePng(canvas));
      return targetFile.path;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _extractNativeVideoThumbnail(
    String videoPath,
    String outputPath,
  ) async {
    try {
      if (_videoThumbnailExtractorOverride != null) {
        return await _videoThumbnailExtractorOverride(videoPath, outputPath);
      }
      if (!isSupportedPlatform) return null;
      return await _channel.invokeMethod<String>('extractVideoThumbnail', {
        'videoPath': videoPath,
        'outputPath': outputPath,
      });
    } catch (_) {
      return null;
    }
  }

  /// Resolves a photo or video from local disk or network URL into
  /// `<appDocs>/photo_widget/` so Android & Desktop native widgets always have
  /// reliable offline access.
  Future<HomeWidgetPhoto?> _materializePhoto(HomeWidgetPhotoInput input) async {
    final cleanUrl = input.imageUrl?.trim() ?? '';
    final isVideo = input.isVideo;
    if (isVideo) {
      return _materializeVideo(input, cleanUrl);
    }

    String? sourcePath = input.localPath?.trim().replaceFirst('file://', '');
    final normalizedUrl =
        (cleanUrl.startsWith('http://') || cleanUrl.startsWith('https://'))
            ? getOriginalHighQualityImageUrl(cleanUrl)
            : cleanUrl;

    if ((sourcePath == null ||
            sourcePath.isEmpty ||
            !File(sourcePath).existsSync()) &&
        normalizedUrl.isNotEmpty) {
      if (normalizedUrl.startsWith('/') || normalizedUrl.startsWith('file://')) {
        sourcePath = normalizedUrl.replaceFirst('file://', '');
      } else {
        sourcePath = _mediaResolverOverride != null
            ? await _mediaResolverOverride(normalizedUrl)
            : await MediaCacheService().getMediaPath(normalizedUrl);
      }
    }

    if (sourcePath == null || sourcePath.isEmpty) return null;
    final sourceFile = File(sourcePath);
    if (!sourceFile.existsSync() || sourceFile.lengthSync() == 0) {
      return null;
    }

    final widgetDir = await _getWidgetDirectory();
    final keySource =
        normalizedUrl.isNotEmpty ? normalizedUrl : sourceFile.path;
    final digest =
        sha1.convert(utf8.encode(keySource)).toString().substring(0, 16);
    final ext = _extractExtension(sourceFile.path);
    final targetFile = File('${widgetDir.path}/widget_$digest.$ext');

    if (sourceFile.path != targetFile.path) {
      if (!targetFile.existsSync() || targetFile.lengthSync() == 0) {
        sourceFile.copySync(targetFile.path);
      }
    }

    return HomeWidgetPhoto(
      id: input.id.trim().isNotEmpty ? input.id.trim() : digest,
      localPath: targetFile.path,
      sourceUrl: normalizedUrl,
      mediaType: 'image',
      title: input.title.trim(),
      subtitle: input.subtitle.trim(),
      groupId: input.groupId.trim(),
      groupName: input.groupName.trim(),
    );
  }

  Future<HomeWidgetPhoto?> _materializeVideo(
    HomeWidgetPhotoInput input,
    String rawVideoUrl,
  ) async {
    final widgetDir = await _getWidgetDirectory();
    final normalizedUrl =
        (rawVideoUrl.startsWith('http://') || rawVideoUrl.startsWith('https://'))
            ? (sanitizeMediaUrl(rawVideoUrl) ?? rawVideoUrl)
            : rawVideoUrl;
    final rawLocal = input.localPath?.trim().replaceFirst('file://', '') ?? '';
    final keySource = normalizedUrl.isNotEmpty
        ? normalizedUrl
        : (rawLocal.isNotEmpty ? rawLocal : input.id);
    if (keySource.isEmpty) return null;

    final digest =
        sha1.convert(utf8.encode(keySource)).toString().substring(0, 16);

    // 1. Resolve offline video file (for macOS muted playback & frame extraction)
    String? sourceVideoPath;
    if (rawLocal.isNotEmpty &&
        looksLikeVideoPathOrUrl(rawLocal) &&
        File(rawLocal).existsSync() &&
        File(rawLocal).lengthSync() > 0) {
      sourceVideoPath = rawLocal;
    } else if (normalizedUrl.startsWith('/') ||
        normalizedUrl.startsWith('file://')) {
      final cleanLocal = normalizedUrl.replaceFirst('file://', '');
      if (File(cleanLocal).existsSync() && File(cleanLocal).lengthSync() > 0) {
        sourceVideoPath = cleanLocal;
      }
    } else if (normalizedUrl.startsWith('http://') ||
        normalizedUrl.startsWith('https://')) {
      try {
        final vExt = _extractVideoExtension(normalizedUrl);
        sourceVideoPath = _mediaResolverOverride != null
            ? await _mediaResolverOverride(normalizedUrl)
            : await MediaCacheService().getMediaPath(
                normalizedUrl,
                defaultExtension: vExt,
              );
      } catch (e) {
        log('HomeWidgetService: video download skipped ($e)');
      }
    }

    var persistedVideoPath = '';
    if (sourceVideoPath != null &&
        sourceVideoPath.isNotEmpty &&
        File(sourceVideoPath).existsSync() &&
        File(sourceVideoPath).lengthSync() > 0) {
      final vExt = _extractVideoExtension(sourceVideoPath);
      final targetVideo = File('${widgetDir.path}/widget_video_$digest.$vExt');
      if (sourceVideoPath != targetVideo.path) {
        if (!targetVideo.existsSync() || targetVideo.lengthSync() == 0) {
          File(sourceVideoPath).copySync(targetVideo.path);
        }
      }
      persistedVideoPath = targetVideo.path;
    }

    // 2. Resolve poster/thumbnail image for widget grid, Android & Windows
    String? posterSourcePath;
    if (rawLocal.isNotEmpty &&
        !looksLikeVideoPathOrUrl(rawLocal) &&
        File(rawLocal).existsSync() &&
        File(rawLocal).lengthSync() > 0) {
      posterSourcePath = rawLocal;
    } else {
      final explicitThumb = input.thumbnailUrl?.trim() ?? '';
      final resolvedThumbUrl = explicitThumb.isNotEmpty
          ? explicitThumb
          : (normalizedUrl.isNotEmpty
              ? getCloudinaryVideoThumbnailUrl(normalizedUrl)
              : null);
      if (resolvedThumbUrl != null && resolvedThumbUrl.isNotEmpty) {
        try {
          if (resolvedThumbUrl.startsWith('http://') ||
              resolvedThumbUrl.startsWith('https://')) {
            posterSourcePath = _mediaResolverOverride != null
                ? await _mediaResolverOverride(resolvedThumbUrl)
                : await MediaCacheService().getMediaPath(resolvedThumbUrl);
          } else if (File(resolvedThumbUrl).existsSync()) {
            posterSourcePath = resolvedThumbUrl;
          }
        } catch (_) {}
      }
    }

    var persistedPosterPath = '';
    final targetThumbJpg = File('${widgetDir.path}/widget_$digest.jpg');
    if (posterSourcePath != null &&
        posterSourcePath.isNotEmpty &&
        !looksLikeVideoPathOrUrl(posterSourcePath) &&
        File(posterSourcePath).existsSync() &&
        File(posterSourcePath).lengthSync() > 0) {
      final ext = _extractExtension(posterSourcePath);
      final targetThumb = File('${widgetDir.path}/widget_$digest.$ext');
      if (posterSourcePath != targetThumb.path) {
        if (!targetThumb.existsSync() || targetThumb.lengthSync() == 0) {
          File(posterSourcePath).copySync(targetThumb.path);
        }
      }
      persistedPosterPath = targetThumb.path;
    } else if (persistedVideoPath.isNotEmpty) {
      final extracted = await _extractNativeVideoThumbnail(
        persistedVideoPath,
        targetThumbJpg.path,
      );
      if (extracted != null &&
          File(extracted).existsSync() &&
          File(extracted).lengthSync() > 0) {
        persistedPosterPath = extracted;
      } else if (targetThumbJpg.existsSync() &&
          targetThumbJpg.lengthSync() > 0) {
        persistedPosterPath = targetThumbJpg.path;
      }
    }

    if (persistedPosterPath.isEmpty &&
        (persistedVideoPath.isNotEmpty || normalizedUrl.isNotEmpty)) {
      // Write a clean valid PNG poster fallback so native image views never
      // receive missing paths or attempt to decode raw .mp4 bytes as images.
      persistedPosterPath =
          await _createFallbackVideoPosterFile(idSeed: digest) ?? '';
    }

    if (persistedPosterPath.isEmpty && persistedVideoPath.isEmpty) {
      return null;
    }

    return HomeWidgetPhoto(
      id: input.id.trim().isNotEmpty ? input.id.trim() : digest,
      localPath: persistedPosterPath,
      sourceUrl: normalizedUrl,
      mediaType: 'video',
      videoLocalPath: persistedVideoPath,
      title: input.title.trim().isNotEmpty ? input.title.trim() : 'Video',
      subtitle: input.subtitle.trim(),
      groupId: input.groupId.trim(),
      groupName: input.groupName.trim(),
    );
  }

  Future<String> _materializeBirthdayAvatar({
    String? url,
    String? localPath,
    String? assetPath,
    required String seed,
  }) async {
    final widgetDir = await _getWidgetDirectory();
    final digest =
        sha1.convert(utf8.encode('bday_$seed')).toString().substring(0, 16);

    final cleanLocal = localPath?.trim().replaceFirst('file://', '') ?? '';
    if (cleanLocal.isNotEmpty &&
        File(cleanLocal).existsSync() &&
        File(cleanLocal).lengthSync() > 0) {
      final ext = _extractExtension(cleanLocal);
      final target = File('${widgetDir.path}/bday_$digest.$ext');
      if (cleanLocal != target.path &&
          (!target.existsSync() || target.lengthSync() == 0)) {
        File(cleanLocal).copySync(target.path);
      }
      return target.path;
    }

    final cleanUrl = url?.trim() ?? '';
    if (cleanUrl.startsWith('http://') || cleanUrl.startsWith('https://')) {
      try {
        final highUrl = getOriginalHighQualityImageUrl(cleanUrl);
        final resolved = _mediaResolverOverride != null
            ? await _mediaResolverOverride(highUrl)
            : await MediaCacheService().getMediaPath(highUrl);
        if (resolved != null &&
            resolved.isNotEmpty &&
            File(resolved).existsSync() &&
            File(resolved).lengthSync() > 0) {
          final ext = _extractExtension(resolved);
          final target = File('${widgetDir.path}/bday_$digest.$ext');
          if (resolved != target.path &&
              (!target.existsSync() || target.lengthSync() == 0)) {
            File(resolved).copySync(target.path);
          }
          return target.path;
        }
      } catch (_) {}
    }

    final cleanAsset = assetPath?.trim() ?? '';
    if (cleanAsset.isNotEmpty) {
      try {
        final ext = _extractExtension(cleanAsset);
        final target = File('${widgetDir.path}/bday_$digest.$ext');
        if (target.existsSync() && target.lengthSync() > 0) {
          return target.path;
        }
        Uint8List? bytes;
        if (_assetBytesLoaderOverride != null) {
          bytes = await _assetBytesLoaderOverride(cleanAsset);
        } else {
          final bd = await rootBundle.load(cleanAsset);
          bytes = bd.buffer.asUint8List();
        }
        if (bytes != null && bytes.isNotEmpty) {
          target.writeAsBytesSync(bytes);
          return target.path;
        }
      } catch (_) {}
    }

    return '';
  }

  String _extractExtension(String path) {
    final lower = path.split('?').first.toLowerCase();
    if (lower.endsWith('.png')) return 'png';
    if (lower.endsWith('.webp')) return 'webp';
    return 'jpg';
  }

  String _extractVideoExtension(String path) {
    final lower = path.split('?').first.toLowerCase();
    if (lower.endsWith('.mov')) return 'mov';
    if (lower.endsWith('.webm')) return 'webm';
    if (lower.endsWith('.m4v')) return 'm4v';
    if (lower.endsWith('.mkv')) return 'mkv';
    return 'mp4';
  }

  /// Creates a new independent empty Photo, Video, or Birthday widget slot so
  /// users can configure distinct content when tapping the widget.
  Future<HomeWidgetSlot> createWidgetSlot({
    String? name,
    HomeWidgetKind kind = HomeWidgetKind.photo,
    String birthdayFilter = 'all',
    String selectedQueendomFilter = '',
    List<String> selectedBirthdayIds = const [],
    bool syncToCloud = true,
    bool select = true,
  }) async {
    final current = await loadConfig();
    final nowMs = _nowProvider().millisecondsSinceEpoch;
    final cleanName = name?.trim() ?? '';
    final slotName = cleanName.isNotEmpty
        ? cleanName
        : _nextWidgetDisplayName(current.effectiveSlots, kind: kind);
    final slotPrefix = switch (kind) {
      HomeWidgetKind.birthday => 'slot_bday',
      HomeWidgetKind.video => 'slot_video',
      HomeWidgetKind.photo => 'slot',
    };
    final emptySourceLabel = switch (kind) {
      HomeWidgetKind.birthday => 'Birthdays',
      HomeWidgetKind.video => 'No Video Selected',
      HomeWidgetKind.photo => 'No Photos Selected',
    };
    final newSlot = HomeWidgetSlot(
      slotId: '${slotPrefix}_${nowMs}_${current.effectiveSlots.length + 1}',
      name: slotName,
      kind: kind,
      birthdayFilter: birthdayFilter,
      selectedQueendomFilter: selectedQueendomFilter,
      selectedBirthdayIds: selectedBirthdayIds,
      sourceLabel: emptySourceLabel,
      tapAction: kind == HomeWidgetKind.birthday
          ? HomeWidgetTapAction.openBirthdays
          : HomeWidgetTapAction.openGallery,
      syncToCloud: syncToCloud,
      desktopWidgetVisible: isDesktopPlatform,
      updatedAtMs: nowMs,
    );
    final nextSlots = [...current.effectiveSlots, newSlot];
    final nextConfig = current.copyWith(
      slots: nextSlots,
      selectedSlotId: select ? newSlot.slotId : current.selectedSlotId,
      updatedAtMs: nowMs,
    );
    await _persistAndPush(nextConfig, syncCloud: syncToCloud);
    return newSlot;
  }

  /// Creates a clean independent duplicate of [slotId] (copying its media,
  /// birthdays, visual style, timing, and behavior settings).
  Future<HomeWidgetSlot?> duplicateWidgetSlot(String slotId) async {
    final current = await loadConfig();
    final source = current.slotById(slotId);
    final nowMs = _nowProvider().millisecondsSinceEpoch;
    final usedNames =
        current.effectiveSlots.map((s) => s.name.trim().toLowerCase()).toSet();
    var copyName = '${source.name} Copy';
    var n = 2;
    while (usedNames.contains(copyName.toLowerCase())) {
      copyName = '${source.name} ($n)';
      n++;
    }
    final cloned = source.copyWith(
      slotId: source.isBirthdayWidget
          ? 'slot_bday_${nowMs}_${current.effectiveSlots.length + 1}'
          : 'slot_${nowMs}_${current.effectiveSlots.length + 1}',
      name: copyName,
      desktopWidgetVisible: isDesktopPlatform ? true : false,
      updatedAtMs: nowMs,
    );
    final nextConfig = current.copyWith(
      slots: [...current.effectiveSlots, cloned],
      selectedSlotId: cloned.slotId,
      updatedAtMs: nowMs,
    );
    await _persistAndPush(nextConfig, syncCloud: cloned.syncToCloud);
    return cloned;
  }

  String _nextBirthdayWidgetDisplayName(List<HomeWidgetSlot> slots) {
    final usedNames = slots.map((s) => s.name.trim().toLowerCase()).toSet();
    if (!usedNames.contains('birthdays')) return 'Birthdays';
    var idx = 2;
    while (usedNames.contains('birthdays $idx')) {
      idx++;
    }
    return 'Birthdays $idx';
  }

  /// Switches the active/selected widget slot edited in Flutter UI.
  Future<void> selectSlot(String slotId) async {
    final current = await loadConfig();
    if (!current.effectiveSlots.any((s) => s.slotId == slotId)) return;
    final nextConfig = current.copyWith(selectedSlotId: slotId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, nextConfig.toJsonString());
    configNotifier.value = nextConfig;
  }

  /// Renames an existing widget slot.
  Future<void> renameSlot(String slotId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final current = await loadConfig();
    final targetId = _resolveSlotId(current, slotId);
    final existing = current.slotById(targetId);
    final nowMs = _nowProvider().millisecondsSinceEpoch;
    final nextConfig = _updateSlot(
      current,
      targetId,
      (slot) => slot.copyWith(name: trimmed, updatedAtMs: nowMs),
      configUpdatedAtMs: nowMs,
    );
    await _persistAndPush(nextConfig, syncCloud: existing.syncToCloud);
  }

  /// Deletes an independent widget slot (or clears its photos if it's the only one).
  Future<void> deleteWidgetSlot(String slotId) async {
    final current = await loadConfig();
    final existing = current.effectiveSlots;
    final removedSlot = existing.where((s) => s.slotId == slotId).firstOrNull;
    final nowMs = _nowProvider().millisecondsSinceEpoch;
    if (existing.length <= 1) {
      await clearAll(slotId: existing.first.slotId);
      return;
    }
    final remaining = existing.where((s) => s.slotId != slotId).toList();
    if (remaining.isEmpty) return;
    final nextSelected = remaining.any((s) => s.slotId == current.selectedSlotId)
        ? current.selectedSlotId
        : remaining.first.slotId;
    final nextConfig = current.copyWith(
      slots: remaining,
      selectedSlotId: nextSelected,
      updatedAtMs: nowMs,
    );
    await _persistAndPush(
      nextConfig,
      syncCloud: removedSlot?.syncToCloud ?? true,
    );
  }

  /// Pins a single photo or video into [slotId] (or a brand-new slot when
  /// [createNewSlot] is true) and updates the native widgets (+ cloud).
  Future<bool> pinSinglePhoto(
    HomeWidgetPhotoInput input, {
    String? slotId,
    bool createNewSlot = false,
    String? newSlotName,
    bool exclusive = false,
  }) async {
    final materialized = await _materializePhoto(input);
    if (materialized == null) return false;

    final current = await loadConfig();
    final nowMs = _nowProvider().millisecondsSinceEpoch;
    final defaultLabel = input.isVideo ? 'Pinned Video' : 'Pinned Photo';

    if (createNewSlot || slotId == '__new__') {
      final cleanNewName = newSlotName?.trim() ?? '';
      final targetKind =
          input.isVideo ? HomeWidgetKind.video : HomeWidgetKind.photo;
      final slotPrefix = input.isVideo ? 'slot_video' : 'slot';
      final createdSlot = HomeWidgetSlot(
        slotId: '${slotPrefix}_${nowMs}_${current.effectiveSlots.length + 1}',
        kind: targetKind,
        name: cleanNewName.isNotEmpty
            ? cleanNewName
            : _nextWidgetDisplayName(current.effectiveSlots, kind: targetKind),
        photos: [materialized],
        currentIndex: 0,
        sourceLabel: input.subtitle.trim().isNotEmpty
            ? input.subtitle.trim()
            : defaultLabel,
        desktopWidgetVisible: isDesktopPlatform,
        updatedAtMs: nowMs,
      );
      final nextConfig = current.copyWith(
        slots: [...current.effectiveSlots, createdSlot],
        selectedSlotId: createdSlot.slotId,
        updatedAtMs: nowMs,
      );
      await _persistAndPush(nextConfig, syncCloud: true);
      return true;
    }

    var targetId = _resolveSlotId(current, slotId);
    if (slotId == null) {
      final currentSlot = current.slotById(targetId);
      if (input.isVideo && !currentSlot.isVideoWidget) {
        final videoSlot =
            current.effectiveSlots.where((s) => s.isVideoWidget).firstOrNull;
        if (videoSlot != null) {
          targetId = videoSlot.slotId;
        } else if (currentSlot.isBirthdayWidget) {
          final mediaSlot =
              current.effectiveSlots.where((s) => !s.isBirthdayWidget).firstOrNull;
          if (mediaSlot != null) targetId = mediaSlot.slotId;
        }
      } else if (!input.isVideo && !currentSlot.isPhotoWidget) {
        final photoSlot =
            current.effectiveSlots.where((s) => s.isPhotoWidget).firstOrNull;
        if (photoSlot != null) {
          targetId = photoSlot.slotId;
        } else if (currentSlot.isBirthdayWidget) {
          final mediaSlot =
              current.effectiveSlots.where((s) => !s.isBirthdayWidget).firstOrNull;
          if (mediaSlot != null) targetId = mediaSlot.slotId;
        }
      }
    }

    final targetSlot = current.slotById(targetId);
    final effectiveExclusive = exclusive || targetSlot.isVideoWidget;
    final nextConfig = _updateSlot(
      current,
      targetId,
      (slot) {
        final updatedList = effectiveExclusive
            ? <HomeWidgetPhoto>[materialized]
            : <HomeWidgetPhoto>[
                materialized,
                ...slot.photos.where(
                  (p) =>
                      p.localPath != materialized.localPath &&
                      p.id != materialized.id,
                ),
              ];
        if (updatedList.length > maxPlaylistLength) {
          updatedList.removeRange(maxPlaylistLength, updatedList.length);
        }
        final resolvedKind = slot.isVideoWidget ||
                (input.isVideo && effectiveExclusive)
            ? HomeWidgetKind.video
            : HomeWidgetKind.photo;
        return slot.copyWith(
          kind: resolvedKind,
          photos: updatedList,
          currentIndex: 0,
          sourceLabel: (effectiveExclusive || slot.photos.isEmpty)
              ? defaultLabel
              : slot.sourceLabel,
          desktopWidgetVisible:
              isDesktopPlatform ? true : slot.desktopWidgetVisible,
          updatedAtMs: nowMs,
        );
      },
      configUpdatedAtMs: nowMs,
      selectTarget: true,
    );
    await _persistAndPush(nextConfig, syncCloud: targetSlot.syncToCloud);
    return true;
  }

  /// Appends selected individual photos and/or videos from any gallery to [slotId]
  /// (preserving existing pinned items and deduplicating) or creates a new slot.
  Future<int> addItemsToSlot({
    required List<HomeWidgetPhotoInput> items,
    String? slotId,
    bool createNewSlot = false,
    String? newSlotName,
    String? sourceLabel,
  }) async {
    if (items.isEmpty) return 0;
    final current = await loadConfig();
    final materializedItems = <HomeWidgetPhoto>[];
    for (final item in items.take(maxPlaylistLength)) {
      try {
        final resolved = await _materializePhoto(item);
        if (resolved != null) {
          materializedItems.add(resolved);
        }
      } catch (e) {
        log('HomeWidgetService: skipped media ${item.id}: $e');
      }
    }
    if (materializedItems.isEmpty) return 0;

    final nowMs = _nowProvider().millisecondsSinceEpoch;
    final cleanLabel =
        (sourceLabel ?? '').trim().isNotEmpty ? sourceLabel!.trim() : 'Gallery Picks';

    if (createNewSlot || slotId == '__new__') {
      final cleanNewName = newSlotName?.trim() ?? '';
      final createdSlot = HomeWidgetSlot(
        slotId: 'slot_${nowMs}_${current.effectiveSlots.length + 1}',
        name: cleanNewName.isNotEmpty
            ? cleanNewName
            : _nextWidgetDisplayName(current.effectiveSlots),
        photos: materializedItems,
        currentIndex: 0,
        sourceLabel: cleanLabel,
        desktopWidgetVisible: isDesktopPlatform,
        updatedAtMs: nowMs,
      );
      final nextConfig = current.copyWith(
        slots: [...current.effectiveSlots, createdSlot],
        selectedSlotId: createdSlot.slotId,
        updatedAtMs: nowMs,
      );
      await _persistAndPush(nextConfig, syncCloud: true);
      return materializedItems.length;
    }

    final targetId = _resolveSlotId(current, slotId);
    final targetSlot = current.slotById(targetId);
    var addedCount = 0;
    final nextConfig = _updateSlot(
      current,
      targetId,
      (slot) {
        final combined = List<HomeWidgetPhoto>.from(slot.photos);
        final firstNewIdx = combined.length;
        for (final entry in materializedItems) {
          final isDuplicate = combined.any(
            (p) =>
                p.id == entry.id ||
                (entry.sourceUrl.isNotEmpty && p.sourceUrl == entry.sourceUrl) ||
                (entry.videoLocalPath.isNotEmpty &&
                    p.videoLocalPath == entry.videoLocalPath),
          );
          if (!isDuplicate) {
            combined.add(entry);
            addedCount++;
          }
        }
        if (combined.length > maxPlaylistLength) {
          combined.removeRange(
            0,
            combined.length - maxPlaylistLength,
          );
        }
        final nextIdx = combined.isEmpty
            ? 0
            : (addedCount > 0 && firstNewIdx < combined.length
                ? firstNewIdx
                : slot.currentIndex);
        return slot.copyWith(
          kind: slot.isVideoWidget ? HomeWidgetKind.video : HomeWidgetKind.photo,
          photos: combined,
          currentIndex: nextIdx,
          sourceLabel: slot.photos.isEmpty ? cleanLabel : slot.sourceLabel,
          desktopWidgetVisible:
              isDesktopPlatform ? true : slot.desktopWidgetVisible,
          updatedAtMs: nowMs,
        );
      },
      configUpdatedAtMs: nowMs,
      selectTarget: true,
    );
    await _persistAndPush(nextConfig, syncCloud: targetSlot.syncToCloud);
    return addedCount > 0 ? addedCount : materializedItems.length;
  }

  /// Replaces the widget playlist for [slotId] (or a new slot when
  /// [createNewSlot] is true) from a Collection or Queendom Group Gallery.
  Future<int> syncPlaylist({
    required List<HomeWidgetPhotoInput> items,
    required String sourceLabel,
    String? slotId,
    bool createNewSlot = false,
    String? newSlotName,
  }) async {
    final current = await loadConfig();
    final capped = items.take(maxPlaylistLength).toList();
    final savedPhotos = <HomeWidgetPhoto>[];

    for (final item in capped) {
      try {
        final photo = await _materializePhoto(item);
        if (photo != null) {
          savedPhotos.add(photo);
        }
      } catch (e) {
        log('HomeWidgetService: skipped photo ${item.id}: $e');
      }
    }

    if (savedPhotos.isEmpty) return 0;

    final nowMs = _nowProvider().millisecondsSinceEpoch;
    final cleanLabel =
        sourceLabel.trim().isNotEmpty ? sourceLabel.trim() : 'Gallery';

    if (createNewSlot || slotId == '__new__') {
      final cleanNewName = newSlotName?.trim() ?? '';
      final createdSlot = HomeWidgetSlot(
        slotId: 'slot_${nowMs}_${current.effectiveSlots.length + 1}',
        name: cleanNewName.isNotEmpty
            ? cleanNewName
            : _nextWidgetDisplayName(current.effectiveSlots),
        photos: savedPhotos,
        currentIndex: 0,
        sourceLabel: cleanLabel,
        desktopWidgetVisible: isDesktopPlatform,
        updatedAtMs: nowMs,
      );
      final nextConfig = current.copyWith(
        slots: [...current.effectiveSlots, createdSlot],
        selectedSlotId: createdSlot.slotId,
        updatedAtMs: nowMs,
      );
      await _persistAndPush(nextConfig, syncCloud: true);
      return savedPhotos.length;
    }

    final targetId = _resolveSlotId(current, slotId);
    final targetSlot = current.slotById(targetId);
    final nextConfig = _updateSlot(
      current,
      targetId,
      (slot) => slot.copyWith(
        kind: HomeWidgetKind.photo,
        photos: savedPhotos,
        currentIndex: 0,
        sourceLabel: cleanLabel,
        desktopWidgetVisible:
            isDesktopPlatform ? true : slot.desktopWidgetVisible,
        updatedAtMs: nowMs,
      ),
      configUpdatedAtMs: nowMs,
      selectTarget: true,
    );
    await _persistAndPush(nextConfig, syncCloud: targetSlot.syncToCloud);
    return savedPhotos.length;
  }

  /// Populates or updates Birthday Home Widget slots with upcoming & today's
  /// birthday entries and offline cached celebrant avatars.
  Future<int> syncBirthdayEntries({
    required List<HomeWidgetBirthdayInput> entries,
    String? slotId,
    bool createIfNone = false,
    String? slotName,
    String? filter,
  }) async {
    var current = await loadConfig();
    final birthdaySlots = slotId != null && slotId.trim().isNotEmpty
        ? current.effectiveSlots.where((s) => s.slotId == slotId).toList()
        : current.effectiveSlots.where((s) => s.isBirthdayWidget).toList();

    if (birthdaySlots.isEmpty && !createIfNone) {
      return 0;
    }

    final targetIds = <String>[];
    var nowMs = _nowProvider().millisecondsSinceEpoch;
    if (birthdaySlots.isEmpty && createIfNone) {
      final created = await createBirthdayWidgetSlot(
        name: slotName,
        birthdayFilter: filter ?? 'all',
        birthdays: entries,
        select: true,
      );
      return created.birthdays.length;
    } else {
      targetIds.addAll(birthdaySlots.map((s) => s.slotId));
    }

    final now = _nowProvider();
    final materializedById = <String, HomeWidgetBirthdayEntry>{};
    for (final raw in entries) {
      final daysUntil = HomeWidgetBirthdayEntry.calculateDaysUntil(
        month: raw.month,
        day: raw.day,
        year: raw.year,
        isRecurring: raw.isRecurring,
        reference: now,
      );
      if (daysUntil < 0) continue;
      final avatarPath = await _materializeBirthdayAvatar(
        url: raw.avatarUrl,
        localPath: raw.localAvatarPath,
        assetPath: raw.fallbackAssetPath,
        seed: raw.groupId.isNotEmpty ? raw.groupId : raw.id,
      );
      materializedById[raw.id] = HomeWidgetBirthdayEntry(
        id: raw.id,
        celebrantName: raw.celebrantName.trim().isNotEmpty
            ? raw.celebrantName.trim()
            : raw.title.trim(),
        title: raw.title.trim(),
        month: raw.month,
        day: raw.day,
        year: raw.year,
        isRecurring: raw.isRecurring,
        daysUntil: daysUntil,
        groupId: raw.groupId.trim(),
        groupName: raw.groupName.trim(),
        queendom: raw.queendom.trim(),
        avatarUrl: raw.avatarUrl?.trim() ?? '',
        localAvatarPath: avatarPath,
      );
    }

    final allSorted = materializedById.values.toList()
      ..sort((a, b) => a.daysUntil.compareTo(b.daysUntil));

    var updatedCount = 0;
    var pushedCloud = false;
    for (final targetId in targetIds) {
      current = _updateSlot(
        current,
        targetId,
        (slot) {
          final activeFilter =
              (filter != null && targetId == slotId) ? filter : slot.birthdayFilter;
          final filtered = _filterBirthdayEntries(
            allSorted,
            filter: activeFilter,
            queendomFilter: slot.selectedQueendomFilter,
            selectedIds: slot.selectedBirthdayIds,
          ).take(maxBirthdayEntries).toList();
          updatedCount = filtered.length;
          if (slot.syncToCloud) pushedCloud = true;
          return slot.copyWith(
            kind: HomeWidgetKind.birthday,
            birthdays: filtered,
            birthdayFilter: activeFilter,
            currentIndex: 0,
            sourceLabel: 'Birthdays',
            updatedAtMs: nowMs,
          );
        },
        configUpdatedAtMs: nowMs,
      );
    }

    await _persistAndPush(current, syncCloud: pushedCloud);
    return updatedCount;
  }

  /// Creates a dedicated Birthday Home / Desktop Widget slot pre-filled with
  /// [birthdays].
  Future<HomeWidgetSlot> createBirthdayWidgetSlot({
    String? name,
    String birthdayFilter = 'all',
    String selectedQueendomFilter = '',
    List<String> selectedBirthdayIds = const [],
    List<HomeWidgetBirthdayInput> birthdays = const [],
    bool syncToCloud = true,
    bool select = true,
  }) async {
    final created = await createWidgetSlot(
      name: name,
      kind: HomeWidgetKind.birthday,
      birthdayFilter: birthdayFilter,
      selectedQueendomFilter: selectedQueendomFilter,
      selectedBirthdayIds: selectedBirthdayIds,
      syncToCloud: syncToCloud,
      select: select,
    );
    if (birthdays.isNotEmpty) {
      await syncBirthdayEntries(
        entries: birthdays,
        slotId: created.slotId,
        filter: birthdayFilter,
      );
      return configNotifier.value.slotById(created.slotId);
    }
    return created;
  }

  /// Updates preferences specific to a Birthday widget slot.
  Future<void> updateBirthdayPreferences({
    required String slotId,
    String? birthdayFilter,
    String? selectedQueendomFilter,
    List<String>? selectedBirthdayIds,
    bool? showUpcomingList,
    List<HomeWidgetBirthdayInput>? refreshEntries,
  }) async {
    final current = await loadConfig();
    final targetId = _resolveSlotId(current, slotId);
    final existingSlot = current.slotById(targetId);
    final nowMs = _nowProvider().millisecondsSinceEpoch;
    final nextConfig = _updateSlot(
      current,
      targetId,
      (slot) => slot.copyWith(
        birthdayFilter: birthdayFilter ?? slot.birthdayFilter,
        selectedQueendomFilter:
            selectedQueendomFilter ?? slot.selectedQueendomFilter,
        selectedBirthdayIds: selectedBirthdayIds ?? slot.selectedBirthdayIds,
        showUpcomingList: showUpcomingList ?? slot.showUpcomingList,
        updatedAtMs: nowMs,
      ),
      configUpdatedAtMs: nowMs,
    );
    await _persistAndPush(nextConfig, syncCloud: existingSlot.syncToCloud);
    if (refreshEntries != null) {
      await syncBirthdayEntries(
        entries: refreshEntries,
        slotId: targetId,
        filter: birthdayFilter,
      );
    }
  }

  List<HomeWidgetBirthdayEntry> _filterBirthdayEntries(
    List<HomeWidgetBirthdayEntry> entries, {
    required String filter,
    String queendomFilter = '',
    List<String> selectedIds = const [],
  }) {
    final f = filter.trim().toLowerCase();
    if ((f == 'selected' || f == 'custom') && selectedIds.isNotEmpty) {
      final wanted = selectedIds.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
      final byId = entries.where((e) => wanted.contains(e.id)).toList();
      if (byId.isNotEmpty) return byId;
    }
    final qName = queendomFilter.trim().isNotEmpty
        ? queendomFilter.trim().toLowerCase()
        : (f.startsWith('queendom:') ? f.substring('queendom:'.length).trim() : '');
    if (qName.isNotEmpty && (f == 'queendom' || f.startsWith('queendom:'))) {
      return entries.where((e) {
        final q = e.queendom.trim().toLowerCase();
        final g = e.groupName.trim().toLowerCase();
        return q == qName || q.contains(qName) || g.contains(qName);
      }).toList();
    }
    if (f.isNotEmpty &&
        f != 'all' &&
        f != 'selected' &&
        f != 'custom' &&
        f != 'queendom') {
      return entries.where((e) {
        final hay = '${e.queendom} ${e.groupName} ${e.title} ${e.celebrantName}'.toLowerCase();
        return hay.contains(f);
      }).toList();
    }
    return entries;
  }

  /// Selects a specific photo or birthday index inside the specified widget slot.
  Future<void> selectIndex(int index, {String? slotId}) async {
    final current = await loadConfig();
    final targetId = _resolveSlotId(current, slotId);
    final targetSlot = current.slotById(targetId);
    if (targetSlot.itemCount == 0) return;
    final nowMs = _nowProvider().millisecondsSinceEpoch;
    _lastDesktopStepAtMs[targetId] = nowMs;
    await _persistAndPush(
      _updateSlot(
        current,
        targetId,
        (slot) => slot.copyWith(currentIndex: index, updatedAtMs: nowMs),
        configUpdatedAtMs: nowMs,
      ),
      syncCloud: false,
    );
  }

  /// Advances the active widget item (photo, video, or birthday) for [slotId].
  Future<void> nextPhoto({String? slotId}) async {
    final current = await loadConfig();
    final targetId = _resolveSlotId(current, slotId);
    final targetSlot = current.slotById(targetId);
    if (targetSlot.itemCount == 0) return;
    final nextIdx = targetSlot.shuffleOrder && targetSlot.itemCount > 1
        ? _pickDifferentIndex(targetSlot.currentIndex, targetSlot.itemCount)
        : (targetSlot.currentIndex + 1) % targetSlot.itemCount;
    final nowMs = _nowProvider().millisecondsSinceEpoch;
    _lastDesktopStepAtMs[targetId] = nowMs;
    await _persistAndPush(
      _updateSlot(
        current,
        targetId,
        (slot) => slot.copyWith(currentIndex: nextIdx, updatedAtMs: nowMs),
        configUpdatedAtMs: nowMs,
      ),
      syncCloud: false,
    );
  }

  /// Steps backwards to the previous widget item for [slotId].
  Future<void> previousPhoto({String? slotId}) async {
    final current = await loadConfig();
    final targetId = _resolveSlotId(current, slotId);
    final targetSlot = current.slotById(targetId);
    if (targetSlot.itemCount == 0) return;
    final prevIdx =
        (targetSlot.currentIndex - 1 + targetSlot.itemCount) %
        targetSlot.itemCount;
    final nowMs = _nowProvider().millisecondsSinceEpoch;
    _lastDesktopStepAtMs[targetId] = nowMs;
    await _persistAndPush(
      _updateSlot(
        current,
        targetId,
        (slot) => slot.copyWith(currentIndex: prevIdx, updatedAtMs: nowMs),
        configUpdatedAtMs: nowMs,
      ),
      syncCloud: false,
    );
  }

  /// Picks a random different widget item for [slotId] immediately.
  Future<void> shuffleNextPhoto({String? slotId, int? randomSeed}) async {
    final current = await loadConfig();
    final targetId = _resolveSlotId(current, slotId);
    final targetSlot = current.slotById(targetId);
    if (targetSlot.itemCount <= 1) return;
    final nextIdx = _pickDifferentIndex(
      targetSlot.currentIndex,
      targetSlot.itemCount,
      randomSeed: randomSeed,
    );
    final nowMs = _nowProvider().millisecondsSinceEpoch;
    _lastDesktopStepAtMs[targetId] = nowMs;
    await _persistAndPush(
      _updateSlot(
        current,
        targetId,
        (slot) => slot.copyWith(currentIndex: nextIdx, updatedAtMs: nowMs),
        configUpdatedAtMs: nowMs,
      ),
      syncCloud: false,
    );
  }

  int _pickDifferentIndex(
    int currentIndex,
    int length, {
    int? randomSeed,
  }) {
    if (length <= 1) return 0;
    final rng = randomSeed != null ? math.Random(randomSeed) : _random;
    var candidate = rng.nextInt(length);
    if (candidate == currentIndex) {
      candidate = (currentIndex + 1 + rng.nextInt(length - 1)) % length;
    }
    return candidate;
  }

  /// Removes a single photo from [slotId]'s playlist.
  Future<void> removePhoto(String id, {String? slotId}) async {
    final current = await loadConfig();
    final targetId = _resolveSlotId(current, slotId);
    final targetSlot = current.slotById(targetId);
    final nowMs = _nowProvider().millisecondsSinceEpoch;
    await _persistAndPush(
      _updateSlot(
        current,
        targetId,
        (slot) => slot.copyWith(
          photos: slot.photos.where((p) => p.id != id).toList(),
          updatedAtMs: nowMs,
        ),
        configUpdatedAtMs: nowMs,
      ),
      syncCloud: targetSlot.syncToCloud,
    );
  }

  /// Moves a photo inside [slotId] to the first position (cover / hero photo).
  Future<void> promotePhotoToFirst(String id, {String? slotId}) async {
    final current = await loadConfig();
    final targetId = _resolveSlotId(current, slotId);
    final targetSlot = current.slotById(targetId);
    final idx = targetSlot.photos.indexWhere((p) => p.id == id);
    if (idx <= 0) {
      await selectIndex(0, slotId: targetId);
      return;
    }
    final nextPhotos = List<HomeWidgetPhoto>.from(targetSlot.photos);
    final chosen = nextPhotos.removeAt(idx);
    nextPhotos.insert(0, chosen);
    final nowMs = _nowProvider().millisecondsSinceEpoch;
    await _persistAndPush(
      _updateSlot(
        current,
        targetId,
        (slot) => slot.copyWith(
          photos: nextPhotos,
          currentIndex: 0,
          updatedAtMs: nowMs,
        ),
        configUpdatedAtMs: nowMs,
      ),
      syncCloud: targetSlot.syncToCloud,
    );
  }

  /// Updates widget display, visual look, size, behavior, or cloud independence
  /// settings independently for [slotId].
  Future<void> updatePreferences({
    String? slotId,
    String? name,
    bool? showTitle,
    bool? showCounter,
    bool? showControls,
    bool? showVideoBadge,
    int? intervalSeconds,
    int? intervalMinutes,
    bool? shuffleOrder,
    String? themePreset,
    String? accentColorHex,
    String? fitMode,
    double? cornerRadius,
    double? borderWidth,
    double? backgroundOpacity,
    double? frameWidth,
    double? frameHeight,
    String? tapAction,
    bool? syncToCloud,
  }) async {
    final current = await loadConfig();
    final targetId = _resolveSlotId(current, slotId);
    final before = current.slotById(targetId);
    final nowMs = _nowProvider().millisecondsSinceEpoch;
    final nextConfig = _updateSlot(
      current,
      targetId,
      (slot) => slot.copyWith(
        name: name ?? slot.name,
        showTitle: showTitle ?? slot.showTitle,
        showCounter: showCounter ?? slot.showCounter,
        showControls: showControls ?? slot.showControls,
        showVideoBadge: showVideoBadge ?? slot.showVideoBadge,
        intervalSeconds: intervalSeconds,
        intervalMinutes: intervalMinutes,
        shuffleOrder: shuffleOrder ?? slot.shuffleOrder,
        themePreset: themePreset ?? slot.themePreset,
        accentColorHex: accentColorHex ?? slot.accentColorHex,
        fitMode: fitMode ?? slot.fitMode,
        cornerRadius: cornerRadius ?? slot.cornerRadius,
        borderWidth: borderWidth ?? slot.borderWidth,
        backgroundOpacity: backgroundOpacity ?? slot.backgroundOpacity,
        frameWidth: frameWidth ?? slot.frameWidth,
        frameHeight: frameHeight ?? slot.frameHeight,
        tapAction: tapAction ?? slot.tapAction,
        syncToCloud: syncToCloud ?? slot.syncToCloud,
        updatedAtMs: nowMs,
      ),
      configUpdatedAtMs: nowMs,
    );
    final after = nextConfig.slotById(targetId);
    final shouldPushCloud = after.syncToCloud || (before.syncToCloud != after.syncToCloud);
    await _persistAndPush(nextConfig, syncCloud: shouldPushCloud);
  }

  /// Restores visual style and behavior options on [slotId] without clearing its media.
  Future<void> resetSlotPreferences({String? slotId}) async {
    final current = await loadConfig();
    final targetId = _resolveSlotId(current, slotId);
    final slot = current.slotById(targetId);
    await updatePreferences(
      slotId: targetId,
      showTitle: true,
      showCounter: true,
      showControls: true,
      showVideoBadge: true,
      intervalSeconds: 3600,
      shuffleOrder: false,
      themePreset: HomeWidgetThemePreset.obsidian,
      accentColorHex: '#FFFF2D78',
      fitMode: HomeWidgetFitMode.cover,
      cornerRadius: 20.0,
      borderWidth: 1.2,
      backgroundOpacity: 1.0,
      frameWidth: 260.0,
      frameHeight: 320.0,
      tapAction: slot.isBirthdayWidget
          ? HomeWidgetTapAction.openBirthdays
          : HomeWidgetTapAction.openGallery,
    );
  }

  /// Binds a placed Android home-screen AppWidget instance to [slotId] so each
  /// launcher box independently follows whichever widget slot the user chooses.
  Future<bool> bindAndroidAppWidget({
    required int appWidgetId,
    required String slotId,
    bool isBirthday = false,
    bool isVideo = false,
  }) async {
    if (!isAndroidPlatform) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('bindAndroidWidgetSlot', {
        'appWidgetId': appWidgetId,
        'slotId': slotId,
        'isBirthday': isBirthday,
        'isVideo': isVideo,
      });
      if (ok == true) {
        await loadConfig();
      }
      return ok == true;
    } catch (e) {
      log('HomeWidgetService.bindAndroidAppWidget error: $e');
      return false;
    }
  }

  /// Updates Desktop Floating Widget visibility & window pin mode for [slotId].
  Future<bool> setDesktopWidgetOptions({
    String? slotId,
    bool? visible,
    bool? alwaysOnTop,
  }) async {
    final current = await loadConfig();
    final targetId = _resolveSlotId(current, slotId);
    final nextConfig = _updateSlot(
      current,
      targetId,
      (slot) => slot.copyWith(
        desktopWidgetVisible: visible ?? slot.desktopWidgetVisible,
        desktopAlwaysOnTop: alwaysOnTop ?? slot.desktopAlwaysOnTop,
      ),
    );
    await _persistAndPush(nextConfig, syncCloud: false);
    if (!isDesktopPlatform) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('setDesktopWidgetOptions', {
        'slotId': targetId,
        'visible': ?visible,
        'alwaysOnTop': ?alwaysOnTop,
      });
      return ok ?? true;
    } catch (e) {
      log('HomeWidgetService.setDesktopWidgetOptions error: $e');
      return false;
    }
  }

  /// Clears media from [slotId] and cleans up unused widget cache files.
  Future<void> clearAll({String? slotId}) async {
    final current = await loadConfig();
    final targetId = _resolveSlotId(current, slotId);
    final targetSlot = current.slotById(targetId);
    final nowMs = _nowProvider().millisecondsSinceEpoch;
    await _persistAndPush(
      _updateSlot(
        current,
        targetId,
        (slot) => slot.copyWith(
          photos: const [],
          currentIndex: 0,
          sourceLabel: slot.isVideoWidget
              ? 'No Video Selected'
              : (slot.isBirthdayWidget ? 'Birthdays' : 'No Photos Selected'),
          updatedAtMs: nowMs,
        ),
        configUpdatedAtMs: nowMs,
      ),
      syncCloud: targetSlot.syncToCloud,
    );
  }

  /// Requests Android 8+ launcher pin OR shows the Desktop Floating Widget for [slotId].
  Future<bool> requestPinWidget({String? slotId}) async {
    if (!isSupportedPlatform) return false;
    final current = configNotifier.value;
    final targetSlot = current.slotById(slotId);
    if (targetSlot.isBirthdayWidget) {
      return requestPinBirthdayWidget(slotId: targetSlot.slotId);
    }
    if (targetSlot.isVideoWidget) {
      return requestPinVideoWidget(slotId: targetSlot.slotId);
    }
    if (isDesktopPlatform) {
      await setDesktopWidgetOptions(slotId: targetSlot.slotId, visible: true);
      return true;
    }
    try {
      final result = await _channel.invokeMethod<bool>('requestPinPhotoWidget', {
        'slotId': targetSlot.slotId,
        'slotName': targetSlot.name,
      });
      return result == true;
    } catch (e) {
      log('HomeWidgetService.requestPinWidget error: $e');
      return false;
    }
  }

  /// Requests Android 8+ launcher pin for the dedicated Single-Video Home Widget
  /// OR displays the Desktop Floating Video Frame on macOS / Windows.
  Future<bool> requestPinVideoWidget({String? slotId}) async {
    if (!isSupportedPlatform) return false;
    final current = configNotifier.value;
    final targetSlot = current.slotById(slotId);
    if (isDesktopPlatform) {
      await setDesktopWidgetOptions(slotId: targetSlot.slotId, visible: true);
      return true;
    }
    try {
      final result = await _channel.invokeMethod<bool>('requestPinVideoWidget', {
        'slotId': targetSlot.slotId,
        'slotName': targetSlot.name,
      });
      return result == true;
    } catch (e) {
      log('HomeWidgetService.requestPinVideoWidget error: $e');
      return false;
    }
  }

  /// Requests Android 8+ launcher pin for the dedicated Birthday Home Widget OR
  /// displays the Desktop Floating Birthday Frame on macOS / Windows.
  Future<bool> requestPinBirthdayWidget({String? slotId}) async {
    if (!isSupportedPlatform) return false;
    final current = configNotifier.value;
    final targetSlot = current.slotById(slotId);
    if (isDesktopPlatform) {
      await setDesktopWidgetOptions(slotId: targetSlot.slotId, visible: true);
      return true;
    }
    try {
      final result =
          await _channel.invokeMethod<bool>('requestPinBirthdayWidget', {
        'slotId': targetSlot.slotId,
        'slotName': targetSlot.name,
      });
      return result == true;
    } catch (e) {
      log('HomeWidgetService.requestPinBirthdayWidget error: $e');
      return false;
    }
  }

  Future<HomeWidgetNativeStatus> getNativeStatus() async {
    if (!isSupportedPlatform) return const HomeWidgetNativeStatus();
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>(
        'getPhotoWidgetInfo',
      );
      if (map == null) return const HomeWidgetNativeStatus();

      final parsedBindings = <int, String>{};
      final rawBindings = map['bindings'];
      if (rawBindings is Map) {
        rawBindings.forEach((k, v) {
          final id = int.tryParse(k.toString());
          final s = v?.toString().trim() ?? '';
          if (id != null && s.isNotEmpty) parsedBindings[id] = s;
        });
      }

      final parsedVideoBindings = <int, String>{};
      final rawVideoBindings = map['videoBindings'];
      if (rawVideoBindings is Map) {
        rawVideoBindings.forEach((k, v) {
          final id = int.tryParse(k.toString());
          final s = v?.toString().trim() ?? '';
          if (id != null && s.isNotEmpty) parsedVideoBindings[id] = s;
        });
      }

      final parsedBirthdayBindings = <int, String>{};
      final rawBdayBindings = map['birthdayBindings'];
      if (rawBdayBindings is Map) {
        rawBdayBindings.forEach((k, v) {
          final id = int.tryParse(k.toString());
          final s = v?.toString().trim() ?? '';
          if (id != null && s.isNotEmpty) parsedBirthdayBindings[id] = s;
        });
      }

      final parsedSlotIndexes = <String, int>{};
      final rawSlotIndexes = map['slotIndexes'];
      if (rawSlotIndexes is Map) {
        rawSlotIndexes.forEach((k, v) {
          if (v is num) parsedSlotIndexes[k.toString()] = v.toInt();
        });
      }

      final parsedDesktopVisible = <String, bool>{};
      final rawVis = map['slotDesktopVisible'];
      if (rawVis is Map) {
        rawVis.forEach((k, v) {
          if (v is bool) parsedDesktopVisible[k.toString()] = v;
        });
      }

      final parsedDesktopPins = <String, bool>{};
      final rawPins = map['slotDesktopAlwaysOnTop'];
      if (rawPins is Map) {
        rawPins.forEach((k, v) {
          if (v is bool) parsedDesktopPins[k.toString()] = v;
        });
      }

      final rawInstalledIds = map['installedSlotIds'];
      final installedSlotIds = <String>[];
      if (rawInstalledIds is List) {
        for (final item in rawInstalledIds) {
          final s = item?.toString().trim() ?? '';
          if (s.isNotEmpty) installedSlotIds.add(s);
        }
      }

      final extraSlots = <Map<String, dynamic>>[];
      final rawExtra = map['nativeExtraSlots'];
      if (rawExtra is List) {
        for (final item in rawExtra) {
          if (item is Map) extraSlots.add(Map<String, dynamic>.from(item));
        }
      }

      return HomeWidgetNativeStatus(
        installedCount: (map['installedCount'] as num?)?.toInt() ?? 0,
        canPin: map['canPin'] == true,
        videoInstalledCount: (map['videoInstalledCount'] as num?)?.toInt() ?? 0,
        videoCanPin: map['videoCanPin'] == true,
        birthdayInstalledCount:
            (map['birthdayInstalledCount'] as num?)?.toInt() ?? 0,
        birthdayCanPin: map['birthdayCanPin'] == true,
        currentIndex: (map['currentIndex'] as num?)?.toInt() ?? 0,
        desktopSupported: map['desktopSupported'] == true,
        desktopVisible: map['desktopVisible'] == true,
        desktopAlwaysOnTop: map['desktopAlwaysOnTop'] != false,
        bindings: parsedBindings,
        videoBindings: parsedVideoBindings,
        birthdayBindings: parsedBirthdayBindings,
        slotIndexes: parsedSlotIndexes,
        slotDesktopVisible: parsedDesktopVisible,
        slotDesktopAlwaysOnTop: parsedDesktopPins,
        installedSlotIds: installedSlotIds,
        nativeExtraSlots: extraSlots,
      );
    } catch (e) {
      log('HomeWidgetService.getNativeStatus error: $e');
      return const HomeWidgetNativeStatus();
    }
  }

  /// Pulls newer shared cloud playlist/preferences from Firestore and caches
  /// photos locally onto this Android, macOS, or Windows device.
  Future<bool> syncFromCloud({bool force = false}) async {
    if (_isApplyingCloudSnapshot) return false;
    final remoteMap = await _fetchCloudDoc();
    if (remoteMap == null) return false;
    return applyCloudPayload(remoteMap, force: force);
  }

  /// Merges a cloud snapshot into local config when cloud is newer or forced.
  Future<bool> applyCloudPayload(
    Map<String, dynamic> remoteMap, {
    bool force = false,
  }) async {
    if (_isApplyingCloudSnapshot) return false;
    _isApplyingCloudSnapshot = true;
    try {
      final remoteUpdatedAt = (remoteMap['updatedAtMs'] as num?)?.toInt() ?? 0;
      final current = await loadConfig();
      if (!force &&
          remoteUpdatedAt > 0 &&
          current.updatedAtMs > 0 &&
          remoteUpdatedAt <= current.updatedAtMs) {
        return false;
      }
      if (!force &&
          remoteUpdatedAt == 0 &&
          current.photos.isNotEmpty) {
        return false;
      }

      final cachedById = <String, HomeWidgetPhoto>{};
      final cachedByUrl = <String, HomeWidgetPhoto>{};
      final localSlotFlags = <String, HomeWidgetSlot>{};
      for (final slot in current.effectiveSlots) {
        localSlotFlags[slot.slotId] = slot;
        for (final p in slot.photos) {
          cachedById[p.id] = p;
          if (p.sourceUrl.isNotEmpty) {
            cachedByUrl[p.sourceUrl] = p;
          }
        }
      }

      Future<List<HomeWidgetPhoto>> resolvePhotoList(dynamic rawList) async {
        final resolved = <HomeWidgetPhoto>[];
        if (rawList is! List) return resolved;
        for (final rawItem in rawList.take(maxPlaylistLength)) {
          if (rawItem is! Map) continue;
          final parsed = HomeWidgetPhoto.fromJson(
            Map<String, dynamic>.from(rawItem),
            allowEmptyPath: true,
          );
          if (parsed == null) continue;

          final existing =
              cachedById[parsed.id] ?? cachedByUrl[parsed.sourceUrl];
          final hasCachedImage = existing != null &&
              existing.localPath.isNotEmpty &&
              File(existing.localPath).existsSync();
          final hasCachedVideo = existing != null &&
              existing.videoLocalPath.isNotEmpty &&
              File(existing.videoLocalPath).existsSync();
          if (hasCachedImage && (!parsed.isVideo || hasCachedVideo || parsed.sourceUrl.isEmpty)) {
            resolved.add(
              HomeWidgetPhoto(
                id: parsed.id,
                localPath: existing.localPath,
                sourceUrl: parsed.sourceUrl,
                mediaType: parsed.mediaType,
                videoLocalPath: existing.videoLocalPath,
                title: parsed.title,
                subtitle: parsed.subtitle,
                groupId: parsed.groupId,
                groupName: parsed.groupName,
              ),
            );
            continue;
          }

          if (parsed.sourceUrl.isNotEmpty) {
            final materialized = await _materializePhoto(
              HomeWidgetPhotoInput(
                id: parsed.id,
                imageUrl: parsed.sourceUrl,
                mediaType: parsed.mediaType,
                title: parsed.title,
                subtitle: parsed.subtitle,
                groupId: parsed.groupId,
                groupName: parsed.groupName,
              ),
            );
            if (materialized != null) {
              cachedById[materialized.id] = materialized;
              if (materialized.sourceUrl.isNotEmpty) {
                cachedByUrl[materialized.sourceUrl] = materialized;
              }
              resolved.add(materialized);
            }
          }
        }
        return resolved;
      }

      Future<List<HomeWidgetBirthdayEntry>> resolveBirthdayList(
        dynamic rawList,
      ) async {
        final resolved = <HomeWidgetBirthdayEntry>[];
        if (rawList is! List) return resolved;
        for (final rawItem in rawList.take(maxBirthdayEntries)) {
          if (rawItem is! Map) continue;
          final parsed = HomeWidgetBirthdayEntry.fromJson(
            Map<String, dynamic>.from(rawItem),
          );
          if (parsed == null) continue;
          var avatarPath = parsed.localAvatarPath;
          if (avatarPath.isEmpty || !File(avatarPath).existsSync()) {
            avatarPath = await _materializeBirthdayAvatar(
              url: parsed.avatarUrl,
              seed: parsed.groupId.isNotEmpty ? parsed.groupId : parsed.id,
            );
          }
          resolved.add(parsed.copyWith(localAvatarPath: avatarPath));
        }
        return resolved;
      }

      final fallbackTs = remoteUpdatedAt > 0
          ? remoteUpdatedAt
          : _nowProvider().millisecondsSinceEpoch;
      final resolvedSlots = <HomeWidgetSlot>[];
      final localOnlySlots = current.effectiveSlots
          .where((s) => !s.syncToCloud)
          .toList();
      final localOnlyIds = localOnlySlots.map((s) => s.slotId).toSet();

      final rawSlots = remoteMap['slots'];
      if (rawSlots is List && rawSlots.isNotEmpty) {
        for (int i = 0; i < rawSlots.length; i++) {
          final rawSlot = rawSlots[i];
          if (rawSlot is! Map) continue;
          final slotMap = Map<String, dynamic>.from(rawSlot);
          final parsedMeta = HomeWidgetSlot.fromJson(
            slotMap,
            allowEmptyPath: true,
            fallbackSlotId:
                i == 0 ? HomeWidgetConfig.defaultSlotId : 'slot_${i + 1}',
            fallbackName: 'Widget ${i + 1}',
          );
          if (parsedMeta == null) continue;
          // Device-independent local slots must never be overwritten by cloud.
          if (localOnlyIds.contains(parsedMeta.slotId)) continue;

          final photos = await resolvePhotoList(slotMap['photos']);
          final birthdays = await resolveBirthdayList(slotMap['birthdays']);
          final localMeta = localSlotFlags[parsedMeta.slotId];
          final hasContent = photos.isNotEmpty || birthdays.isNotEmpty;
          final samePhotoPlaylist = localMeta != null &&
              localMeta.photos.length == photos.length &&
              listEquals(
                localMeta.photos.map((p) => p.id).toList(),
                photos.map((p) => p.id).toList(),
              );
          final sameBdayList = localMeta != null &&
              localMeta.birthdays.length == birthdays.length &&
              listEquals(
                localMeta.birthdays.map((b) => b.id).toList(),
                birthdays.map((b) => b.id).toList(),
              );
          final preservedIndex = (localMeta != null &&
                  samePhotoPlaylist &&
                  sameBdayList &&
                  !force &&
                  (localMeta.photos.isNotEmpty || localMeta.birthdays.isNotEmpty))
              ? localMeta.currentIndex
              : parsedMeta.currentIndex;

          resolvedSlots.add(
            parsedMeta.copyWith(
              photos: photos,
              birthdays: birthdays,
              currentIndex: preservedIndex,
              syncToCloud: true,
              desktopWidgetVisible:
                  localMeta?.desktopWidgetVisible ??
                  (isDesktopPlatform && hasContent && i == 0),
              desktopAlwaysOnTop: localMeta?.desktopAlwaysOnTop ?? true,
              updatedAtMs:
                  parsedMeta.updatedAtMs > 0 ? parsedMeta.updatedAtMs : fallbackTs,
            ),
          );
        }
      }

      if (resolvedSlots.isEmpty && rawSlots == null) {
        final legacyPhotos = await resolvePhotoList(remoteMap['photos']);
        final primaryLocal = localSlotFlags[HomeWidgetConfig.defaultSlotId] ??
            current.activeSlot;
        if (!localOnlyIds.contains(primaryLocal.slotId)) {
          final rawSec = (remoteMap['intervalSeconds'] as num?)?.toInt();
          final rawMin = (remoteMap['intervalMinutes'] as num?)?.toInt();
          final resolvedSec = rawSec ??
              (rawMin != null
                  ? (rawMin <= 0 ? 0 : rawMin * 60)
                  : primaryLocal.intervalSeconds);
          resolvedSlots.add(
            primaryLocal.copyWith(
              photos: legacyPhotos,
              currentIndex: (remoteMap['currentIndex'] as num?)?.toInt() ??
                  primaryLocal.currentIndex,
              showTitle: remoteMap['showTitle'] != false,
              intervalSeconds: resolvedSec,
              sourceLabel:
                  remoteMap['sourceLabel']?.toString().trim().isNotEmpty == true
                      ? remoteMap['sourceLabel'].toString().trim()
                      : primaryLocal.sourceLabel,
              shuffleOrder: remoteMap['shuffleOrder'] == true,
              desktopWidgetVisible: primaryLocal.desktopWidgetVisible,
              desktopAlwaysOnTop: primaryLocal.desktopAlwaysOnTop,
              updatedAtMs: fallbackTs,
            ),
          );
        }
      }

      for (final localOnly in localOnlySlots) {
        if (!resolvedSlots.any((s) => s.slotId == localOnly.slotId)) {
          resolvedSlots.add(localOnly);
        }
      }
      if (resolvedSlots.isEmpty) {
        resolvedSlots.addAll(current.effectiveSlots);
      }

      final remoteSelected =
          remoteMap['selectedSlotId']?.toString().trim() ?? '';
      final selectedSlotId =
          resolvedSlots.any((s) => s.slotId == current.selectedSlotId)
              ? current.selectedSlotId
              : (resolvedSlots.any((s) => s.slotId == remoteSelected)
                  ? remoteSelected
                  : resolvedSlots.first.slotId);

      final nextConfig = current.copyWith(
        slots: resolvedSlots,
        selectedSlotId: selectedSlotId,
        updatedAtMs: fallbackTs,
      );
      await _persistAndPush(nextConfig, syncCloud: false);
      return true;
    } finally {
      _isApplyingCloudSnapshot = false;
    }
  }

  void _attachCloudSync() {
    if (_cloudWriterOverride != null || _cloudReaderOverride != null) {
      unawaited(syncFromCloud());
      return;
    }
    if (Firebase.apps.isEmpty) return;

    _authSub?.cancel();
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      _subscribeCloudDoc(user?.uid);
    });
    _subscribeCloudDoc(FirebaseAuth.instance.currentUser?.uid);
  }

  void _subscribeCloudDoc(String? uid) {
    _cloudSub?.cancel();
    _cloudSub = null;
    if (uid == null || uid.trim().isEmpty || Firebase.apps.isEmpty) return;
    try {
      _cloudSub = FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('preferences')
          .doc('home_widget_v1')
          .snapshots()
          .listen((snap) {
        final data = snap.data();
        if (data != null && !_isApplyingCloudSnapshot) {
          unawaited(applyCloudPayload(data));
        }
      }, onError: (e) {
        log('HomeWidgetService cloud listener error: $e');
      });
    } catch (e) {
      log('HomeWidgetService cloud subscribe failed: $e');
    }
  }

  Future<Map<String, dynamic>?> _fetchCloudDoc() async {
    if (_cloudReaderOverride != null) {
      return await _cloudReaderOverride();
    }
    if (Firebase.apps.isEmpty) return null;
    final uid = safeCurrentUserId();
    if (uid == null || uid.isEmpty) return null;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('preferences')
          .doc('home_widget_v1')
          .get();
      return doc.data();
    } catch (e) {
      log('HomeWidgetService.syncFromCloud error: $e');
      return null;
    }
  }

  Future<void> _pushToCloud(HomeWidgetConfig config) async {
    final payload = config.toCloudMap();
    if (_cloudWriterOverride != null) {
      try {
        await _cloudWriterOverride(payload);
      } catch (e) {
        log('HomeWidgetService cloud writer override error: $e');
      }
      return;
    }
    if (Firebase.apps.isEmpty) return;
    final uid = safeCurrentUserId();
    if (uid == null || uid.isEmpty) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('preferences')
          .doc('home_widget_v1')
          .set(payload, SetOptions(merge: true));
    } catch (e) {
      log('HomeWidgetService._pushToCloud error: $e');
    }
  }

  void _rescheduleDesktopRotationTimer(HomeWidgetConfig config) {
    _desktopRotationTimer?.cancel();
    _desktopRotationTimer = null;
    if (!_initialized || !isDesktopPlatform) return;
    final rotatingSlots = config.effectiveSlots
        .where((s) => s.intervalSeconds > 0 && s.itemCount > 1)
        .toList();
    if (rotatingSlots.isEmpty) return;

    var minSeconds = rotatingSlots.first.intervalSeconds;
    for (final s in rotatingSlots) {
      if (s.intervalSeconds < minSeconds) minSeconds = s.intervalSeconds;
      _lastDesktopStepAtMs.putIfAbsent(
        s.slotId,
        () => _nowProvider().millisecondsSinceEpoch,
      );
    }

    final tickSeconds = minSeconds < 60
        ? math.max(5, math.min(10, minSeconds))
        : math.max(60, minSeconds);

    _desktopRotationTimer = Timer.periodic(
      Duration(seconds: tickSeconds),
      (_) {
        final nowMs = _nowProvider().millisecondsSinceEpoch;
        final latest = configNotifier.value;
        for (final slot in latest.effectiveSlots) {
          if (slot.intervalSeconds <= 0 || slot.itemCount <= 1) continue;
          final lastMs = _lastDesktopStepAtMs[slot.slotId] ?? 0;
          if ((nowMs - lastMs) >= slot.intervalSeconds * 1000) {
            _lastDesktopStepAtMs[slot.slotId] = nowMs;
            if (slot.shuffleOrder) {
              unawaited(shuffleNextPhoto(slotId: slot.slotId));
            } else {
              unawaited(nextPhoto(slotId: slot.slotId));
            }
          }
        }
      },
    );
  }

  Future<void> _persistAndPush(
    HomeWidgetConfig config, {
    required bool syncCloud,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, config.toJsonString());
    configNotifier.value = config;
    await _cleanupUnusedWidgetFiles(config);
    _rescheduleDesktopRotationTimer(config);
    await _pushNativeUpdate(config);
    if (syncCloud) {
      unawaited(_pushToCloud(config));
    }
  }

  Future<void> _pushNativeUpdate(HomeWidgetConfig config) async {
    if (!isSupportedPlatform) return;
    try {
      final active = config.activeSlot;
      await _channel.invokeMethod<bool>('updatePhotoWidget', {
        'selectedSlotId': active.slotId,
        'slots': config.effectiveSlots.map((s) => s.toJson()).toList(),
        'kind': active.kind.name,
        'photos': active.photos.map((p) => p.toJson()).toList(),
        'birthdays': active.birthdays.map((b) => b.toJson()).toList(),
        'showUpcomingList': active.showUpcomingList,
        'currentIndex': active.currentIndex,
        'showTitle': active.showTitle,
        'showCounter': active.showCounter,
        'showControls': active.showControls,
        'showVideoBadge': active.showVideoBadge,
        'intervalSeconds': active.intervalSeconds,
        'intervalMinutes': active.intervalMinutes,
        'sourceLabel': active.sourceLabel,
        'shuffleOrder': active.shuffleOrder,
        'themePreset': active.themePreset,
        'accentColorHex': active.accentColorHex,
        'fitMode': active.fitMode,
        'cornerRadius': active.cornerRadius,
        'borderWidth': active.borderWidth,
        'backgroundOpacity': active.backgroundOpacity,
        'frameWidth': active.frameWidth,
        'frameHeight': active.frameHeight,
        'tapAction': active.tapAction,
        'desktopWidgetVisible': active.desktopWidgetVisible,
        'desktopAlwaysOnTop': active.desktopAlwaysOnTop,
      });
    } catch (e) {
      log('HomeWidgetService.updatePhotoWidget error: $e');
    }
  }

  Future<void> _cleanupUnusedWidgetFiles(HomeWidgetConfig config) async {
    try {
      final widgetDir = await _getWidgetDirectory();
      final activePaths = <String>{
        for (final slot in config.effectiveSlots) ...[
          for (final p in slot.photos) ...[
            if (p.localPath.isNotEmpty) p.localPath,
            if (p.videoLocalPath.isNotEmpty) p.videoLocalPath,
          ],
          for (final b in slot.birthdays)
            if (b.localAvatarPath.isNotEmpty) b.localAvatarPath,
        ],
      };
      if (!widgetDir.existsSync()) return;
      for (final entity in widgetDir.listSync()) {
        if (entity is File && !activePaths.contains(entity.path)) {
          entity.deleteSync();
        }
      }
    } catch (_) {}
  }

  @visibleForTesting
  void disposeForTests() {
    unawaited(disposeRuntime());
  }
}

