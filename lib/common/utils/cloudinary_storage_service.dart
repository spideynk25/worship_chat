import 'dart:async';
import 'dart:convert';
import 'dart:developer';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Describes a configured Cloudinary account option selectable in Settings.
class CloudinaryAccountOption {
  final String cloudName;
  final String label;
  final String uploadPreset;

  const CloudinaryAccountOption({
    required this.cloudName,
    required this.label,
    this.uploadPreset = 'ml_default',
  });
}

/// Immutable snapshot of the selected Cloudinary account and tracked file counts.
class CloudinaryStorageConfig {
  static const String priyankaPoojaCloudName = 'debeuo9x0';
  static const String anuRashmikaCloudName = 'djr22nlx9';

  static const List<CloudinaryAccountOption> accounts = [
    CloudinaryAccountOption(
      cloudName: priyankaPoojaCloudName,
      label: 'Priyanka Pooja Cloudinary',
    ),
    CloudinaryAccountOption(
      cloudName: anuRashmikaCloudName,
      label: 'Anu Rashmika Cloudinary',
    ),
  ];

  final String activeCloudName;
  final Map<String, int> fileCounts;
  final bool isRemoteSynced;

  const CloudinaryStorageConfig({
    this.activeCloudName = priyankaPoojaCloudName,
    this.fileCounts = const {
      priyankaPoojaCloudName: 0,
      anuRashmikaCloudName: 0,
    },
    this.isRemoteSynced = false,
  });

  static bool isValidCloudName(String? value) {
    if (value == null || value.isEmpty) return false;
    return accounts.any((a) => a.cloudName == value);
  }

  static CloudinaryAccountOption accountFor(String cloudName) {
    return accounts.firstWhere(
      (a) => a.cloudName == cloudName,
      orElse: () => accounts.first,
    );
  }

  CloudinaryAccountOption get activeAccount => accountFor(activeCloudName);

  int countFor(String cloudName) => fileCounts[cloudName] ?? 0;

  int get totalFiles =>
      accounts.fold<int>(0, (total, a) => total + countFor(a.cloudName));

  /// Returns configured cloud names with the active selection first so
  /// fallback uploaders (such as statuses) try the chosen account first.
  List<String> get orderedCloudNames => [
        activeAccount.cloudName,
        for (final account in accounts)
          if (account.cloudName != activeAccount.cloudName) account.cloudName,
      ];

  CloudinaryStorageConfig copyWith({
    String? activeCloudName,
    Map<String, int>? fileCounts,
    bool? isRemoteSynced,
  }) {
    final nextCloud = isValidCloudName(activeCloudName)
        ? activeCloudName!
        : this.activeCloudName;
    final nextCounts = <String, int>{
      for (final account in accounts)
        account.cloudName: (fileCounts ?? this.fileCounts)[account.cloudName] ??
            this.fileCounts[account.cloudName] ??
            0,
    };
    return CloudinaryStorageConfig(
      activeCloudName: nextCloud,
      fileCounts: Map.unmodifiable(nextCounts),
      isRemoteSynced: isRemoteSynced ?? this.isRemoteSynced,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! CloudinaryStorageConfig) return false;
    return activeCloudName == other.activeCloudName &&
        isRemoteSynced == other.isRemoteSynced &&
        mapEquals(fileCounts, other.fileCounts);
  }

  @override
  int get hashCode => Object.hash(
        activeCloudName,
        isRemoteSynced,
        Object.hashAllUnordered(
          fileCounts.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );
}

/// Extracts the matching configured Cloudinary cloud name from a delivery URL
/// (e.g. `https://res.cloudinary.com/debeuo9x0/image/upload/...` → `debeuo9x0`),
/// or returns `null` if the URL does not belong to a known Cloudinary account.
String? extractCloudinaryCloudName(String? rawUrl) {
  final clean = rawUrl?.trim() ?? '';
  if (clean.isEmpty) return null;
  final uri = Uri.tryParse(clean);
  if (uri == null || uri.host.toLowerCase() != 'res.cloudinary.com') {
    return null;
  }
  if (uri.pathSegments.isEmpty) return null;
  final candidate = uri.pathSegments.first.trim();
  return CloudinaryStorageConfig.isValidCloudName(candidate) ? candidate : null;
}

/// Formats an integer count with thousands separators (e.g. `54970` → `54,970`).
String formatCloudinaryFileCount(int count) {
  final safe = count < 0 ? 0 : count;
  final raw = safe.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    final fromEnd = raw.length - i;
    if (i > 0 && fromEnd % 3 == 0) {
      buffer.write(',');
    }
    buffer.write(raw[i]);
  }
  return buffer.toString();
}

/// Manages the selected Cloudinary upload target and per-cloud file counters.
///
/// Uses a single Firestore document (`app_settings/cloudinary_storage`) cached
/// locally in [SharedPreferences] so reads and per-upload counter increments
/// remain O(1) and work offline or before Firestore connects.
class CloudinaryStorageService {
  CloudinaryStorageService._();

  static final CloudinaryStorageService instance = CloudinaryStorageService._();

  static const String collectionPath = 'app_settings';
  static const String documentId = 'cloudinary_storage';
  static const String _prefsActiveCloudKey = 'cloudinary_active_cloud';
  static const String _prefsCountsKey = 'cloudinary_file_counts_json';

  final ValueNotifier<CloudinaryStorageConfig> configNotifier =
      ValueNotifier<CloudinaryStorageConfig>(const CloudinaryStorageConfig());

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _docSub;
  bool _initialized = false;

  String get activeCloudName => configNotifier.value.activeAccount.cloudName;

  String get activeUploadPreset =>
      configNotifier.value.activeAccount.uploadPreset;

  List<String> get orderedCloudNames => configNotifier.value.orderedCloudNames;

  /// Builds the Cloudinary upload API endpoint for [resourcePath]
  /// (e.g. `'upload'`, `'auto/upload'`, `'image/upload'`).
  String uploadUrl(String resourcePath, {String? cloudName}) {
    final target = CloudinaryStorageConfig.isValidCloudName(cloudName)
        ? cloudName!
        : activeCloudName;
    final normalizedPath =
        resourcePath.startsWith('/') ? resourcePath.substring(1) : resourcePath;
    return 'https://api.cloudinary.com/v1_1/$target/$normalizedPath';
  }

  /// Loads cached selection/counts from [SharedPreferences] and attaches a
  /// single-document listener to `app_settings/cloudinary_storage`.
  Future<void> initialize({
    FirebaseFirestore? firestore,
    SharedPreferences? prefs,
  }) async {
    await _loadFromPrefs(prefsOverride: prefs);

    final db = _resolveFirestore(firestore);
    if (db == null) {
      _initialized = true;
      return;
    }

    await _docSub?.cancel();
    _docSub = db
        .collection(collectionPath)
        .doc(documentId)
        .snapshots()
        .listen(
      (snapshot) {
        final data = snapshot.data();
        if (data == null) {
          configNotifier.value =
              configNotifier.value.copyWith(isRemoteSynced: true);
          return;
        }
        _applyRemoteData(data);
        unawaited(_saveToPrefs(configNotifier.value, prefsOverride: prefs));
      },
      onError: (Object error) {
        log('⚠️ CloudinaryStorageService listener error: $error');
      },
    );
    _initialized = true;
  }

  /// Ensures local preferences are loaded when a caller opens Settings or
  /// uploads before startup initialization completes.
  Future<void> ensureLoaded({SharedPreferences? prefs}) async {
    if (_initialized) return;
    await initialize(prefs: prefs);
  }

  /// Switches the active upload cloud locally right away and persists the
  /// choice to `app_settings/cloudinary_storage`.
  ///
  /// Returns `true` when persisted to Firestore, or `false` if only saved
  /// locally (for example while offline or quota-limited).
  Future<bool> selectCloud(
    String cloudName, {
    FirebaseFirestore? firestore,
    SharedPreferences? prefs,
  }) async {
    if (!CloudinaryStorageConfig.isValidCloudName(cloudName)) {
      throw ArgumentError.value(
        cloudName,
        'cloudName',
        'Unsupported Cloudinary cloud name',
      );
    }

    final next = configNotifier.value.copyWith(activeCloudName: cloudName);
    configNotifier.value = next;
    await _saveToPrefs(next, prefsOverride: prefs);

    final db = _resolveFirestore(firestore);
    if (db == null) return false;

    try {
      await db.collection(collectionPath).doc(documentId).set(
        <String, dynamic>{
          'activeCloud': cloudName,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      configNotifier.value = configNotifier.value.copyWith(isRemoteSynced: true);
      return true;
    } catch (e) {
      log('⚠️ Failed to persist active Cloudinary cloud to Firestore: $e');
      return false;
    }
  }

  /// Atomically increments the tracked uploaded-file count for [cloudName].
  Future<bool> recordUploadSuccess(
    String cloudName, {
    int count = 1,
    FirebaseFirestore? firestore,
    SharedPreferences? prefs,
  }) async {
    if (!CloudinaryStorageConfig.isValidCloudName(cloudName) || count <= 0) {
      return false;
    }

    final current = configNotifier.value;
    final nextCounts = Map<String, int>.from(current.fileCounts);
    nextCounts[cloudName] = (nextCounts[cloudName] ?? 0) + count;
    final next = current.copyWith(fileCounts: nextCounts);
    configNotifier.value = next;
    await _saveToPrefs(next, prefsOverride: prefs);

    final db = _resolveFirestore(firestore);
    if (db == null) return false;

    try {
      await db.collection(collectionPath).doc(documentId).set(
        <String, dynamic>{
          'counts': <String, dynamic>{
            cloudName: FieldValue.increment(count),
          },
          'countsUpdatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      return true;
    } catch (e) {
      log('⚠️ Failed to increment Cloudinary count in Firestore: $e');
      return false;
    }
  }

  /// Sets the baseline/current file count for [cloudName] (e.g. matching the
  /// total displayed inside the Cloudinary Console).
  Future<bool> setFileCount(
    String cloudName,
    int fileCount, {
    FirebaseFirestore? firestore,
    SharedPreferences? prefs,
  }) async {
    if (!CloudinaryStorageConfig.isValidCloudName(cloudName)) {
      throw ArgumentError.value(
        cloudName,
        'cloudName',
        'Unsupported Cloudinary cloud name',
      );
    }

    final safeCount = fileCount < 0 ? 0 : fileCount;
    final current = configNotifier.value;
    final nextCounts = Map<String, int>.from(current.fileCounts);
    nextCounts[cloudName] = safeCount;
    final next = current.copyWith(fileCounts: nextCounts);
    configNotifier.value = next;
    await _saveToPrefs(next, prefsOverride: prefs);

    final db = _resolveFirestore(firestore);
    if (db == null) return false;

    try {
      await db.collection(collectionPath).doc(documentId).set(
        <String, dynamic>{
          'counts': <String, dynamic>{
            cloudName: safeCount,
          },
          'countsUpdatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      configNotifier.value = configNotifier.value.copyWith(isRemoteSynced: true);
      return true;
    } catch (e) {
      log('⚠️ Failed to update Cloudinary file count in Firestore: $e');
      return false;
    }
  }

  void _applyRemoteData(Map<String, dynamic> data) {
    final current = configNotifier.value;
    final rawCloud = data['activeCloud'] as String?;
    final rawCounts = data['counts'];
    final nextCounts = Map<String, int>.from(current.fileCounts);

    if (rawCounts is Map) {
      for (final account in CloudinaryStorageConfig.accounts) {
        final rawVal = rawCounts[account.cloudName];
        if (rawVal is int) {
          nextCounts[account.cloudName] = rawVal < 0 ? 0 : rawVal;
        } else if (rawVal is num) {
          final parsed = rawVal.toInt();
          nextCounts[account.cloudName] = parsed < 0 ? 0 : parsed;
        }
      }
    }

    configNotifier.value = current.copyWith(
      activeCloudName:
          CloudinaryStorageConfig.isValidCloudName(rawCloud) ? rawCloud : null,
      fileCounts: nextCounts,
      isRemoteSynced: true,
    );
  }

  Future<void> _loadFromPrefs({SharedPreferences? prefsOverride}) async {
    try {
      final prefs = prefsOverride ?? await SharedPreferences.getInstance();
      final savedCloud = prefs.getString(_prefsActiveCloudKey);
      final savedCountsRaw = prefs.getString(_prefsCountsKey);
      final nextCounts = <String, int>{
        for (final account in CloudinaryStorageConfig.accounts)
          account.cloudName: configNotifier.value.countFor(account.cloudName),
      };
      if (savedCountsRaw != null && savedCountsRaw.isNotEmpty) {
        final decoded = jsonDecode(savedCountsRaw);
        if (decoded is Map) {
          for (final account in CloudinaryStorageConfig.accounts) {
            final v = decoded[account.cloudName];
            if (v is num) {
              nextCounts[account.cloudName] = v.toInt().clamp(0, 1 << 31);
            }
          }
        }
      }
      configNotifier.value = configNotifier.value.copyWith(
        activeCloudName: CloudinaryStorageConfig.isValidCloudName(savedCloud)
            ? savedCloud
            : null,
        fileCounts: nextCounts,
      );
    } catch (e) {
      log('⚠️ Failed to load cached Cloudinary settings: $e');
    }
  }

  Future<void> _saveToPrefs(
    CloudinaryStorageConfig config, {
    SharedPreferences? prefsOverride,
  }) async {
    try {
      final prefs = prefsOverride ?? await SharedPreferences.getInstance();
      await prefs.setString(_prefsActiveCloudKey, config.activeCloudName);
      await prefs.setString(_prefsCountsKey, jsonEncode(config.fileCounts));
    } catch (e) {
      log('⚠️ Failed to cache Cloudinary settings locally: $e');
    }
  }

  FirebaseFirestore? _resolveFirestore(FirebaseFirestore? override) {
    if (override != null) return override;
    if (Firebase.apps.isEmpty) return null;
    try {
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }

  @visibleForTesting
  Future<void> disposeListener() async {
    await _docSub?.cancel();
    _docSub = null;
    _initialized = false;
  }

  @visibleForTesting
  void resetForTesting([
    CloudinaryStorageConfig initial = const CloudinaryStorageConfig(),
  ]) {
    _docSub?.cancel();
    _docSub = null;
    _initialized = false;
    configNotifier.value = initial;
  }
}
