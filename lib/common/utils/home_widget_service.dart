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
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/media_cache_service.dart';
import 'package:worship_chat/common/utils/utils.dart';

/// Input descriptor for pinning or syncing an image into the Home / Desktop Widget.
class HomeWidgetPhotoInput {
  final String id;
  final String? imageUrl;
  final String? localPath;
  final String title;
  final String subtitle;
  final String groupId;
  final String groupName;

  const HomeWidgetPhotoInput({
    required this.id,
    this.imageUrl,
    this.localPath,
    this.title = '',
    this.subtitle = '',
    this.groupId = '',
    this.groupName = '',
  });
}

/// Deep-link target emitted when tapping a widget photo on Android, macOS, or Windows.
class HomeWidgetGalleryTarget {
  final String photoId;
  final String groupId;
  final String groupName;
  final String title;

  const HomeWidgetGalleryTarget({
    this.photoId = '',
    this.groupId = '',
    this.groupName = '',
    this.title = '',
  });

  bool get hasGroup => groupId.trim().isNotEmpty;
}

/// Persisted photo entry cached on-disk for the Android & Desktop Photo Widget.
class HomeWidgetPhoto {
  final String id;
  final String localPath;
  final String sourceUrl;
  final String title;
  final String subtitle;
  final String groupId;
  final String groupName;

  const HomeWidgetPhoto({
    required this.id,
    required this.localPath,
    this.sourceUrl = '',
    this.title = '',
    this.subtitle = '',
    this.groupId = '',
    this.groupName = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'path': localPath,
        'url': sourceUrl,
        'title': title,
        'subtitle': subtitle,
        if (groupId.isNotEmpty) 'groupId': groupId,
        if (groupName.isNotEmpty) 'groupName': groupName,
      };

  Map<String, dynamic> toCloudJson() => {
        'id': id,
        'url': sourceUrl,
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
    if (!allowEmptyPath && path.isEmpty) return null;
    if (allowEmptyPath && path.isEmpty && url.isEmpty) return null;
    final rawId = map['id']?.toString().trim() ?? '';
    return HomeWidgetPhoto(
      id: rawId.isNotEmpty ? rawId : (path.isNotEmpty ? path : url),
      localPath: path,
      sourceUrl: url,
      title: map['title']?.toString().trim() ?? '',
      subtitle: map['subtitle']?.toString().trim() ?? '',
      groupId: map['groupId']?.toString().trim() ?? '',
      groupName: map['groupName']?.toString().trim() ?? '',
    );
  }
}

/// Persisted configuration for the Android & Desktop Home Photo Widget.
class HomeWidgetConfig {
  final List<HomeWidgetPhoto> photos;
  final int currentIndex;
  final bool showTitle;
  final int intervalMinutes;
  final String sourceLabel;
  final bool shuffleOrder;
  final bool desktopWidgetVisible;
  final bool desktopAlwaysOnTop;
  final int updatedAtMs;

  const HomeWidgetConfig({
    this.photos = const [],
    this.currentIndex = 0,
    this.showTitle = true,
    this.intervalMinutes = 60,
    this.sourceLabel = 'Custom Pins',
    this.shuffleOrder = false,
    this.desktopWidgetVisible = false,
    this.desktopAlwaysOnTop = true,
    this.updatedAtMs = 0,
  });

  HomeWidgetConfig copyWith({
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
    final nextPhotos = photos ?? this.photos;
    final rawIndex = currentIndex ?? this.currentIndex;
    final safeIndex = nextPhotos.isEmpty
        ? 0
        : ((rawIndex % nextPhotos.length) + nextPhotos.length) %
              nextPhotos.length;

    return HomeWidgetConfig(
      photos: nextPhotos,
      currentIndex: safeIndex,
      showTitle: showTitle ?? this.showTitle,
      intervalMinutes: intervalMinutes ?? this.intervalMinutes,
      sourceLabel: sourceLabel ?? this.sourceLabel,
      shuffleOrder: shuffleOrder ?? this.shuffleOrder,
      desktopWidgetVisible: desktopWidgetVisible ?? this.desktopWidgetVisible,
      desktopAlwaysOnTop: desktopAlwaysOnTop ?? this.desktopAlwaysOnTop,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  Map<String, dynamic> toMap() => {
        'photos': photos.map((p) => p.toJson()).toList(),
        'currentIndex': currentIndex,
        'showTitle': showTitle,
        'intervalMinutes': intervalMinutes,
        'sourceLabel': sourceLabel,
        'shuffleOrder': shuffleOrder,
        'desktopWidgetVisible': desktopWidgetVisible,
        'desktopAlwaysOnTop': desktopAlwaysOnTop,
        'updatedAtMs': updatedAtMs,
      };

  Map<String, dynamic> toCloudMap() => {
        'photos': photos
            .where((p) => p.sourceUrl.trim().isNotEmpty)
            .map((p) => p.toCloudJson())
            .toList(),
        'currentIndex': currentIndex,
        'showTitle': showTitle,
        'intervalMinutes': intervalMinutes,
        'sourceLabel': sourceLabel,
        'shuffleOrder': shuffleOrder,
        'updatedAtMs': updatedAtMs,
      };

  String toJsonString() => jsonEncode(toMap());

  static HomeWidgetConfig fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const HomeWidgetConfig();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const HomeWidgetConfig();
      final map = Map<String, dynamic>.from(decoded);
      final rawList = map['photos'];
      final photos = <HomeWidgetPhoto>[];
      if (rawList is List) {
        for (final item in rawList) {
          if (item is Map) {
            final parsed = HomeWidgetPhoto.fromJson(
              Map<String, dynamic>.from(item),
            );
            if (parsed != null) photos.add(parsed);
          }
        }
      }
      final rawIdx = (map['currentIndex'] as num?)?.toInt() ?? 0;
      final safeIdx = photos.isEmpty ? 0 : rawIdx.clamp(0, photos.length - 1);
      return HomeWidgetConfig(
        photos: photos,
        currentIndex: safeIdx,
        showTitle: map['showTitle'] != false,
        intervalMinutes: (map['intervalMinutes'] as num?)?.toInt() ?? 60,
        sourceLabel:
            map['sourceLabel']?.toString().trim().isNotEmpty == true
                ? map['sourceLabel'].toString().trim()
                : 'Custom Pins',
        shuffleOrder: map['shuffleOrder'] == true,
        desktopWidgetVisible: map['desktopWidgetVisible'] == true,
        desktopAlwaysOnTop: map['desktopAlwaysOnTop'] != false,
        updatedAtMs: (map['updatedAtMs'] as num?)?.toInt() ?? 0,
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
  final int currentIndex;
  final bool desktopSupported;
  final bool desktopVisible;
  final bool desktopAlwaysOnTop;

  const HomeWidgetNativeStatus({
    this.installedCount = 0,
    this.canPin = false,
    this.currentIndex = 0,
    this.desktopSupported = false,
    this.desktopVisible = false,
    this.desktopAlwaysOnTop = true,
  });
}

typedef WidgetDirectoryProvider = Future<Directory> Function();
typedef WidgetMediaResolver = Future<String?> Function(String url);
typedef WidgetCloudWriter = Future<void> Function(Map<String, dynamic> payload);
typedef WidgetCloudReader = Future<Map<String, dynamic>?> Function();

/// Manages cached widget photos, cloud sync across Android / macOS / Windows,
/// rotation preferences, and native AppWidget / Desktop Widget rendering.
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
    DateTime Function()? nowProvider,
  })  : _channel = channelOverride ?? const MethodChannel('worship_chat/device'),
        _eventsChannel = eventsChannelOverride ??
            const MethodChannel('worship_chat/home_widget_events'),
        _nowProvider = nowProvider ?? DateTime.now;

  static final HomeWidgetService instance = HomeWidgetService();

  static const String prefsKey = 'worship_photo_widget_config_v1';
  static const int maxPlaylistLength = 24;

  final MethodChannel _channel;
  final MethodChannel _eventsChannel;
  final WidgetDirectoryProvider? _directoryProviderOverride;
  final WidgetMediaResolver? _mediaResolverOverride;
  final bool? _isAndroidOverride;
  final bool? _isDesktopOverride;
  final WidgetCloudWriter? _cloudWriterOverride;
  final WidgetCloudReader? _cloudReaderOverride;
  final DateTime Function() _nowProvider;
  final math.Random _random = math.Random();

  final ValueNotifier<HomeWidgetConfig> configNotifier =
      ValueNotifier<HomeWidgetConfig>(const HomeWidgetConfig());

  void Function(HomeWidgetGalleryTarget target)? _onOpenGalleryRequested;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _cloudSub;
  StreamSubscription<User?>? _authSub;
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
        (config.photos.isNotEmpty || config.desktopWidgetVisible)) {
      await _pushNativeUpdate(config);
      _rescheduleDesktopRotationTimer(config);
    }

    _attachCloudSync();
  }

  /// Checks whether the app was cold-launched by tapping the native widget.
  Future<HomeWidgetGalleryTarget?> consumePendingLaunchTarget() async {
    if (!isSupportedPlatform) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'consumePendingWidgetLaunch',
      );
      if (raw == null) return null;
      final groupId = raw['groupId']?.toString().trim() ?? '';
      final photoId = raw['photoId']?.toString().trim() ?? '';
      if (groupId.isEmpty && photoId.isEmpty) return null;
      return HomeWidgetGalleryTarget(
        photoId: photoId,
        groupId: groupId,
        groupName: raw['groupName']?.toString().trim() ?? '',
        title: raw['title']?.toString().trim() ?? '',
      );
    } catch (_) {
      return null;
    }
  }

  /// Disposes runtime listeners and rotation timers cleanly.
  Future<void> disposeRuntime() async {
    _desktopRotationTimer?.cancel();
    _desktopRotationTimer = null;
    await _cloudSub?.cancel();
    _cloudSub = null;
    await _authSub?.cancel();
    _authSub = null;
    _initialized = false;
  }

  Future<dynamic> _handleNativeEvent(MethodCall call) async {
    switch (call.method) {
      case 'onDesktopWidgetAction':
      case 'onPhotoWidgetTapped':
        final args = (call.arguments is Map)
            ? Map<String, dynamic>.from(call.arguments as Map)
            : const <String, dynamic>{};
        final action = args['action']?.toString().trim().toLowerCase() ?? '';
        switch (action) {
          case 'next':
            await nextPhoto();
            break;
          case 'prev':
          case 'previous':
            await previousPhoto();
            break;
          case 'shuffle':
            await shuffleNextPhoto();
            break;
          case 'toggle_pin':
            final curr = configNotifier.value;
            final nextPin = args['alwaysOnTop'] is bool
                ? args['alwaysOnTop'] as bool
                : !curr.desktopAlwaysOnTop;
            await _persistLocalDesktopFlags(alwaysOnTop: nextPin);
            break;
          case 'closed':
          case 'hide':
            await _persistLocalDesktopFlags(visible: false);
            break;
          case 'shown':
          case 'show':
            await _persistLocalDesktopFlags(visible: true);
            break;
          case 'open_gallery':
          default:
            _dispatchGalleryOpen(args);
            break;
        }
        return true;
      default:
        return null;
    }
  }

  void _dispatchGalleryOpen(Map<String, dynamic> args) {
    final cb = _onOpenGalleryRequested;
    if (cb == null) return;
    var groupId = args['groupId']?.toString().trim() ?? '';
    var groupName = args['groupName']?.toString().trim() ?? '';
    var title = args['title']?.toString().trim() ?? '';
    final photoId = args['photoId']?.toString().trim() ?? '';

    final current = configNotifier.value;
    if (groupId.isEmpty && current.photos.isNotEmpty) {
      final idx = current.currentIndex.clamp(0, current.photos.length - 1);
      final active = current.photos[idx];
      groupId = active.groupId;
      if (groupName.isEmpty) groupName = active.groupName;
      if (title.isEmpty) title = active.title;
    }
    cb(
      HomeWidgetGalleryTarget(
        photoId: photoId,
        groupId: groupId,
        groupName: groupName.isNotEmpty ? groupName : title,
        title: title,
      ),
    );
  }

  Future<void> _persistLocalDesktopFlags({
    bool? visible,
    bool? alwaysOnTop,
  }) async {
    final current = await loadConfig();
    final nextConfig = current.copyWith(
      desktopWidgetVisible: visible ?? current.desktopWidgetVisible,
      desktopAlwaysOnTop: alwaysOnTop ?? current.desktopAlwaysOnTop,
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

  /// Loads stored config, syncs current index from native widget state
  /// (if advanced via the home/desktop Next/Prev/Shuffle controls), and updates [configNotifier].
  Future<HomeWidgetConfig> loadConfig() async {
    final prefs = await SharedPreferences.getInstance();
    var config = HomeWidgetConfig.fromJsonString(prefs.getString(prefsKey));

    // Keep only photos whose local files still exist on disk.
    final valid = <HomeWidgetPhoto>[];
    for (final p in config.photos) {
      if (File(p.localPath).existsSync()) {
        valid.add(p);
      }
    }
    if (valid.length != config.photos.length) {
      config = config.copyWith(photos: valid);
      await prefs.setString(prefsKey, config.toJsonString());
    }

    if (isSupportedPlatform && config.photos.isNotEmpty) {
      final nativeStatus = await getNativeStatus();
      var dirty = false;
      if (nativeStatus.currentIndex != config.currentIndex &&
          nativeStatus.currentIndex >= 0 &&
          nativeStatus.currentIndex < config.photos.length) {
        config = config.copyWith(currentIndex: nativeStatus.currentIndex);
        dirty = true;
      }
      if (isDesktopPlatform && nativeStatus.desktopSupported) {
        if (nativeStatus.desktopVisible != config.desktopWidgetVisible ||
            nativeStatus.desktopAlwaysOnTop != config.desktopAlwaysOnTop) {
          config = config.copyWith(
            desktopWidgetVisible: nativeStatus.desktopVisible,
            desktopAlwaysOnTop: nativeStatus.desktopAlwaysOnTop,
          );
          dirty = true;
        }
      }
      if (dirty) {
        await prefs.setString(prefsKey, config.toJsonString());
      }
    }

    configNotifier.value = config;
    return config;
  }

  /// Resolves a photo from local disk or network URL into `<appDocs>/photo_widget/`
  /// so Android & Desktop native widgets always have reliable offline access.
  Future<HomeWidgetPhoto?> _materializePhoto(HomeWidgetPhotoInput input) async {
    String? sourcePath = input.localPath?.trim().replaceFirst('file://', '');
    final cleanUrl = input.imageUrl?.trim() ?? '';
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
      title: input.title.trim(),
      subtitle: input.subtitle.trim(),
      groupId: input.groupId.trim(),
      groupName: input.groupName.trim(),
    );
  }

  String _extractExtension(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return 'png';
    if (lower.endsWith('.webp')) return 'webp';
    return 'jpg';
  }

  /// Adds or moves a single photo to the front of the widget playlist and
  /// updates the Home / Desktop Widget immediately (+ syncs to cloud).
  Future<bool> pinSinglePhoto(HomeWidgetPhotoInput input) async {
    final materialized = await _materializePhoto(input);
    if (materialized == null) return false;

    final current = await loadConfig();
    final updatedList = <HomeWidgetPhoto>[
      materialized,
      ...current.photos.where(
        (p) =>
            p.localPath != materialized.localPath &&
            p.id != materialized.id,
      ),
    ];
    if (updatedList.length > maxPlaylistLength) {
      updatedList.removeRange(maxPlaylistLength, updatedList.length);
    }

    final nextConfig = current.copyWith(
      photos: updatedList,
      currentIndex: 0,
      sourceLabel: current.photos.isEmpty ? 'Pinned Photo' : current.sourceLabel,
      desktopWidgetVisible: isDesktopPlatform ? true : current.desktopWidgetVisible,
      updatedAtMs: _nowProvider().millisecondsSinceEpoch,
    );
    await _persistAndPush(nextConfig, syncCloud: true);
    return true;
  }

  /// Replaces the widget playlist from a Collection or Queendom Group Gallery
  /// (caching up to [maxPlaylistLength] photos locally and syncing to cloud).
  Future<int> syncPlaylist({
    required List<HomeWidgetPhotoInput> items,
    required String sourceLabel,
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

    final nextConfig = current.copyWith(
      photos: savedPhotos,
      currentIndex: 0,
      sourceLabel:
          sourceLabel.trim().isNotEmpty ? sourceLabel.trim() : 'Gallery',
      desktopWidgetVisible:
          isDesktopPlatform ? true : current.desktopWidgetVisible,
      updatedAtMs: _nowProvider().millisecondsSinceEpoch,
    );
    await _persistAndPush(nextConfig, syncCloud: true);
    return savedPhotos.length;
  }

  /// Selects a specific photo index inside the existing playlist to show now.
  Future<void> selectIndex(int index) async {
    final current = await loadConfig();
    if (current.photos.isEmpty) return;
    await _persistAndPush(
      current.copyWith(
        currentIndex: index,
        updatedAtMs: _nowProvider().millisecondsSinceEpoch,
      ),
      syncCloud: true,
    );
  }

  /// Advances the active widget photo immediately.
  Future<void> nextPhoto() async {
    final current = await loadConfig();
    if (current.photos.isEmpty) return;
    final nextIdx = current.shuffleOrder && current.photos.length > 1
        ? _pickDifferentIndex(current.currentIndex, current.photos.length)
        : (current.currentIndex + 1) % current.photos.length;
    await _persistAndPush(
      current.copyWith(
        currentIndex: nextIdx,
        updatedAtMs: _nowProvider().millisecondsSinceEpoch,
      ),
      syncCloud: true,
    );
  }

  /// Steps backwards to the previous photo in the widget playlist.
  Future<void> previousPhoto() async {
    final current = await loadConfig();
    if (current.photos.isEmpty) return;
    final prevIdx =
        (current.currentIndex - 1 + current.photos.length) %
        current.photos.length;
    await _persistAndPush(
      current.copyWith(
        currentIndex: prevIdx,
        updatedAtMs: _nowProvider().millisecondsSinceEpoch,
      ),
      syncCloud: true,
    );
  }

  /// Picks a random different photo in the playlist immediately.
  Future<void> shuffleNextPhoto({int? randomSeed}) async {
    final current = await loadConfig();
    if (current.photos.length <= 1) return;
    final nextIdx = _pickDifferentIndex(
      current.currentIndex,
      current.photos.length,
      randomSeed: randomSeed,
    );
    await _persistAndPush(
      current.copyWith(
        currentIndex: nextIdx,
        updatedAtMs: _nowProvider().millisecondsSinceEpoch,
      ),
      syncCloud: true,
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

  /// Removes a single photo from the widget playlist.
  Future<void> removePhoto(String id) async {
    final current = await loadConfig();
    final nextPhotos = current.photos.where((p) => p.id != id).toList();
    await _persistAndPush(
      current.copyWith(
        photos: nextPhotos,
        updatedAtMs: _nowProvider().millisecondsSinceEpoch,
      ),
      syncCloud: true,
    );
  }

  /// Updates widget display / rotation settings and refreshes widgets across devices.
  Future<void> updatePreferences({
    bool? showTitle,
    int? intervalMinutes,
    bool? shuffleOrder,
  }) async {
    final current = await loadConfig();
    final nextConfig = current.copyWith(
      showTitle: showTitle ?? current.showTitle,
      intervalMinutes: intervalMinutes ?? current.intervalMinutes,
      shuffleOrder: shuffleOrder ?? current.shuffleOrder,
      updatedAtMs: _nowProvider().millisecondsSinceEpoch,
    );
    await _persistAndPush(nextConfig, syncCloud: true);
  }

  /// Updates Desktop Floating Widget visibility & window pin mode (macOS/Windows).
  Future<bool> setDesktopWidgetOptions({
    bool? visible,
    bool? alwaysOnTop,
  }) async {
    final current = await loadConfig();
    final nextConfig = current.copyWith(
      desktopWidgetVisible: visible ?? current.desktopWidgetVisible,
      desktopAlwaysOnTop: alwaysOnTop ?? current.desktopAlwaysOnTop,
    );
    await _persistAndPush(nextConfig, syncCloud: false);
    if (!isDesktopPlatform) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('setDesktopWidgetOptions', {
        'visible': ?visible,
        'alwaysOnTop': ?alwaysOnTop,
      });
      return ok ?? true;
    } catch (e) {
      log('HomeWidgetService.setDesktopWidgetOptions error: $e');
      return false;
    }
  }

  /// Clears the entire widget playlist and removes local widget cache files.
  Future<void> clearAll() async {
    final current = await loadConfig();
    await _persistAndPush(
      current.copyWith(
        photos: const [],
        currentIndex: 0,
        sourceLabel: 'Custom Pins',
        updatedAtMs: _nowProvider().millisecondsSinceEpoch,
      ),
      syncCloud: true,
    );
  }

  /// Requests Android 8+ launcher pin OR shows the Desktop Floating Widget.
  Future<bool> requestPinWidget() async {
    if (!isSupportedPlatform) return false;
    if (isDesktopPlatform) {
      await setDesktopWidgetOptions(visible: true);
      return true;
    }
    try {
      final result = await _channel.invokeMethod<bool>('requestPinPhotoWidget');
      return result == true;
    } catch (e) {
      log('HomeWidgetService.requestPinWidget error: $e');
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
      return HomeWidgetNativeStatus(
        installedCount: (map['installedCount'] as num?)?.toInt() ?? 0,
        canPin: map['canPin'] == true,
        currentIndex: (map['currentIndex'] as num?)?.toInt() ?? 0,
        desktopSupported: map['desktopSupported'] == true,
        desktopVisible: map['desktopVisible'] == true,
        desktopAlwaysOnTop: map['desktopAlwaysOnTop'] != false,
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

      final rawPhotos = remoteMap['photos'];
      final cachedById = <String, HomeWidgetPhoto>{
        for (final p in current.photos) p.id: p,
      };
      final cachedByUrl = <String, HomeWidgetPhoto>{
        for (final p in current.photos)
          if (p.sourceUrl.isNotEmpty) p.sourceUrl: p,
      };

      final resolvedPhotos = <HomeWidgetPhoto>[];
      if (rawPhotos is List) {
        for (final rawItem in rawPhotos.take(maxPlaylistLength)) {
          if (rawItem is! Map) continue;
          final parsed = HomeWidgetPhoto.fromJson(
            Map<String, dynamic>.from(rawItem),
            allowEmptyPath: true,
          );
          if (parsed == null) continue;

          final existing =
              cachedById[parsed.id] ?? cachedByUrl[parsed.sourceUrl];
          if (existing != null && File(existing.localPath).existsSync()) {
            resolvedPhotos.add(
              HomeWidgetPhoto(
                id: parsed.id,
                localPath: existing.localPath,
                sourceUrl: parsed.sourceUrl,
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
                title: parsed.title,
                subtitle: parsed.subtitle,
                groupId: parsed.groupId,
                groupName: parsed.groupName,
              ),
            );
            if (materialized != null) {
              resolvedPhotos.add(materialized);
            }
          }
        }
      }

      final nextConfig = current.copyWith(
        photos: resolvedPhotos,
        currentIndex: (remoteMap['currentIndex'] as num?)?.toInt() ?? 0,
        showTitle: remoteMap['showTitle'] != false,
        intervalMinutes:
            (remoteMap['intervalMinutes'] as num?)?.toInt() ??
            current.intervalMinutes,
        sourceLabel:
            remoteMap['sourceLabel']?.toString().trim().isNotEmpty == true
                ? remoteMap['sourceLabel'].toString().trim()
                : current.sourceLabel,
        shuffleOrder: remoteMap['shuffleOrder'] == true,
        updatedAtMs: remoteUpdatedAt > 0
            ? remoteUpdatedAt
            : _nowProvider().millisecondsSinceEpoch,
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
    if (!_initialized ||
        !isDesktopPlatform ||
        config.intervalMinutes <= 0 ||
        config.photos.length <= 1) {
      return;
    }
    _desktopRotationTimer = Timer.periodic(
      Duration(minutes: config.intervalMinutes),
      (_) {
        if (configNotifier.value.shuffleOrder) {
          unawaited(shuffleNextPhoto());
        } else {
          unawaited(nextPhoto());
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
      await _channel.invokeMethod<bool>('updatePhotoWidget', {
        'photos': config.photos.map((p) => p.toJson()).toList(),
        'currentIndex': config.currentIndex,
        'showTitle': config.showTitle,
        'intervalMinutes': config.intervalMinutes,
        'sourceLabel': config.sourceLabel,
        'shuffleOrder': config.shuffleOrder,
        'desktopWidgetVisible': config.desktopWidgetVisible,
        'desktopAlwaysOnTop': config.desktopAlwaysOnTop,
      });
    } catch (e) {
      log('HomeWidgetService.updatePhotoWidget error: $e');
    }
  }

  Future<void> _cleanupUnusedWidgetFiles(HomeWidgetConfig config) async {
    try {
      final widgetDir = await _getWidgetDirectory();
      final activePaths = config.photos.map((p) => p.localPath).toSet();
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

