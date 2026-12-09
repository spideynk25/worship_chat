import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/features/settings/models/queendom_customization_model.dart';

/// Singleton service allowing synchronous access to customization state outside widget tree
class QueendomCustomizationService {
  static final QueendomCustomizationService instance = QueendomCustomizationService._internal();

  QueendomCustomizationService._internal();

  QueendomCustomizationState _state = const QueendomCustomizationState();

  QueendomCustomizationState get state => _state;

  void updateState(QueendomCustomizationState newState) {
    _state = newState;
  }

  bool categoryHasOtherFamilies(String position) {
    return _state.categoryHasOtherFamilies(position);
  }

  bool hasCategory(String position) {
    return _state.getCategoryByPosition(position) != null;
  }
}

/// StateNotifier managing Queendom Families and Categories (CRUD operations and persistence).
class QueendomCustomizationNotifier extends Notifier<QueendomCustomizationState> {
  static const String allFamiliesPrefKey = 'queendom_all_families_key';
  static const String allCategoriesPrefKey = 'queendom_all_categories_key';
  static const String suppressedFamiliesPrefKey = 'queendom_suppressed_families_key';
  static const String suppressedCategoriesPrefKey = 'queendom_suppressed_categories_key';

  // Legacy keys for backwards-compatibility
  static const String legacyCustomFamiliesPrefKey = 'queendom_custom_families_key';
  static const String legacyCustomCategoriesPrefKey = 'queendom_custom_categories_key';

  Future<void>? _initialLoadFuture;
  Set<String> _suppressedFamilies = {};
  Set<String> _suppressedCategories = {};
  int _mutationEpoch = 0;

  @override
  QueendomCustomizationState build() {
    _suppressedFamilies = {};
    _suppressedCategories = {};
    _mutationEpoch = 0;
    _initialLoadFuture = _loadFromPrefs();
    return const QueendomCustomizationState();
  }

  static const Map<String, String> _legacyShortTitlesByPosition = {
    'aura elixiria': 'Aura Goddesses',
    'core supreme goddess': 'Core Supreme',
    'supreme goddess': 'Supreme',
    'golden blossom goddess': 'Golden Blossom',
    'demi goddess': 'Demi',
    'first born princess': 'First Born Princess',
    'second born princess': 'Second Born Princess',
    'third born princess': 'Third Born Princess',
  };

  /// Migrates previously persisted short default category titles to full titles
  /// while leaving user-customized titles untouched.
  static QueendomCategory _migrateDefaultTitleIfNeeded(QueendomCategory cat) {
    if (cat.isCustom) return cat;
    final posLower = cat.position.toLowerCase();
    final legacyTitle = _legacyShortTitlesByPosition[posLower];
    if (legacyTitle == null || cat.title != legacyTitle) return cat;

    for (final def in QueendomCategory.defaultCategories) {
      if (def.position.toLowerCase() == posLower) {
        return cat.copyWith(title: def.title);
      }
    }
    return cat;
  }

  /// Promotes/inserts the built-in Mystique category directly between Elfwitch
  /// and Enchantress (even when previously saved as a trailing user category).
  static ({List<QueendomCategory> categories, bool changed}) _reconcileBuiltInCategories(
    List<QueendomCategory> source, {
    required Set<String> suppressedCategories,
  }) {
    final result = <QueendomCategory>[];
    final seenLower = <String>{};
    QueendomCategory? existingMystique;

    for (final raw in source) {
      final migrated = _migrateDefaultTitleIfNeeded(raw);
      final posLower = migrated.position.trim().toLowerCase();
      final titleLower = migrated.title.trim().toLowerCase();
      final isMystique = posLower == 'mystique' ||
          titleLower == 'mystique' ||
          titleLower == 'mystiques';
      if (isMystique) {
        existingMystique ??= migrated;
        continue;
      }
      if (posLower.isEmpty || !seenLower.add(posLower)) continue;
      result.add(migrated);
    }

    final elfIndex = result.indexWhere(
      (c) => c.position.trim().toLowerCase() == 'elfwitch',
    );
    final encIndex = result.indexWhere(
      (c) => c.position.trim().toLowerCase() == 'enchantress',
    );
    final mystiqueDefault = QueendomCategory.defaultCategories.firstWhere(
      (c) => c.position == 'Mystique',
    );

    if (existingMystique != null) {
      final promoted = existingMystique.copyWith(
        position: 'Mystique',
        title: existingMystique.title.trim().isNotEmpty
            ? existingMystique.title.trim()
            : mystiqueDefault.title,
        isCustom: false,
      );
      final insertIdx = elfIndex != -1
          ? elfIndex + 1
          : (encIndex != -1 ? encIndex : result.length);
      result.insert(insertIdx, promoted);
    } else if (!suppressedCategories.contains('mystique') &&
        (elfIndex != -1 || encIndex != -1)) {
      final insertIdx = elfIndex != -1 ? elfIndex + 1 : encIndex;
      result.insert(insertIdx, mystiqueDefault);
    }

    bool changed = result.length != source.length;
    if (!changed) {
      for (int i = 0; i < result.length; i++) {
        final a = result[i];
        final b = source[i];
        if (a.title != b.title ||
            a.position != b.position ||
            a.color.toARGB32() != b.color.toARGB32() ||
            a.emoji != b.emoji ||
            a.hasOtherFamilies != b.hasOtherFamilies ||
            a.isCustom != b.isCustom) {
          changed = true;
          break;
        }
      }
    }
    return (categories: result, changed: changed);
  }

  Future<void> _ensureInitialized() async {
    await (_initialLoadFuture ?? Future<void>.value());
  }

  Future<void> _loadFromPrefs() async {
    final startEpoch = _mutationEpoch;
    try {
      final prefs = await SharedPreferences.getInstance();

      final rawSuppressed = prefs.getStringList(suppressedFamiliesPrefKey) ?? [];
      final loadedSuppressed = rawSuppressed
          .map((s) => s.trim().toLowerCase())
          .where((s) => s.isNotEmpty)
          .toSet();
      final rawSuppressedCats =
          prefs.getStringList(suppressedCategoriesPrefKey) ?? [];
      final loadedSuppressedCategories = rawSuppressedCats
          .map((s) => s.trim().toLowerCase())
          .where((s) => s.isNotEmpty)
          .toSet();

      // 1. Load families (prefer allFamiliesPrefKey; fall back to legacy custom families)
      List<String> loadedFamilies;
      if (prefs.containsKey(allFamiliesPrefKey)) {
        final list = prefs.getStringList(allFamiliesPrefKey) ?? [];
        loadedFamilies = list.map((f) => f.trim()).where((f) => f.isNotEmpty).toList();
        if (loadedFamilies.isEmpty) {
          loadedFamilies = List.from(QueendomCategory.defaultFamilies);
        }
      } else if (prefs.containsKey(legacyCustomFamiliesPrefKey)) {
        final legacyCustom = prefs.getStringList(legacyCustomFamiliesPrefKey) ?? [];
        final cleanLegacy = legacyCustom
            .map((f) => f.trim())
            .where((f) => f.isNotEmpty && !QueendomCategory.defaultFamilies.contains(f))
            .toList();
        loadedFamilies = [...QueendomCategory.defaultFamilies, ...cleanLegacy];
      } else {
        loadedFamilies = List.from(QueendomCategory.defaultFamilies);
      }

      // Merge any family names already stored on locally cached Hive groups
      final hiveDiscovered = _readCachedGroupFamiliesFromHive();
      final mergedFamilies = _mergeUniqueFamilies(
        base: loadedFamilies,
        candidates: hiveDiscovered,
        suppressed: loadedSuppressed,
      );
      final discoveredNewFromHive = mergedFamilies.length > loadedFamilies.length;

      // 2. Load categories (prefer allCategoriesPrefKey; fall back to legacy custom categories)
      List<QueendomCategory> loadedCategories = [];
      bool saveReconciledCategories = false;
      if (prefs.containsKey(allCategoriesPrefKey)) {
        final rawList = prefs.getStringList(allCategoriesPrefKey) ?? [];
        for (final raw in rawList) {
          try {
            final map = jsonDecode(raw) as Map<String, dynamic>;
            final cat = QueendomCategory.fromJson(map);
            if (cat.position.isNotEmpty) {
              final migrated = _migrateDefaultTitleIfNeeded(cat);
              if (migrated.title != cat.title) {
                saveReconciledCategories = true;
              }
              loadedCategories.add(migrated);
            }
          } catch (_) {}
        }
        if (loadedCategories.isEmpty) {
          loadedCategories = List.from(QueendomCategory.defaultCategories);
        } else {
          final reconciled = _reconcileBuiltInCategories(
            loadedCategories,
            suppressedCategories: loadedSuppressedCategories,
          );
          if (reconciled.changed) {
            loadedCategories = reconciled.categories;
            saveReconciledCategories = true;
          }
          if (saveReconciledCategories) {
            await _saveCategories(loadedCategories, syncCloud: false);
          }
        }
      } else if (prefs.containsKey(legacyCustomCategoriesPrefKey)) {
        final legacyRaw = prefs.getStringList(legacyCustomCategoriesPrefKey) ?? [];
        final customCats = <QueendomCategory>[];
        for (final raw in legacyRaw) {
          try {
            final map = jsonDecode(raw) as Map<String, dynamic>;
            final cat = QueendomCategory.fromJson(map);
            if (cat.position.isNotEmpty) {
              customCats.add(cat);
            }
          } catch (_) {}
        }
        final reconciled = _reconcileBuiltInCategories(
          [...QueendomCategory.defaultCategories, ...customCats],
          suppressedCategories: loadedSuppressedCategories,
        );
        loadedCategories = reconciled.categories;
      } else {
        loadedCategories = List.from(QueendomCategory.defaultCategories);
      }

      if (!ref.mounted || startEpoch != _mutationEpoch) return;
      _suppressedFamilies = loadedSuppressed;
      _suppressedCategories = loadedSuppressedCategories;
      state = state.copyWith(
        families: mergedFamilies,
        categories: loadedCategories,
      );
      QueendomCustomizationService.instance.updateState(state);

      if (discoveredNewFromHive) {
        await _saveFamilies(mergedFamilies, syncCloud: false);
      }
      unawaited(syncFromCloudAndGroups());
    } catch (_) {}
  }

  static String _normalizeFamilyDisplay(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final isAllUpper = trimmed == trimmed.toUpperCase();
    final isAllLower = trimmed == trimmed.toLowerCase();
    if (!isAllUpper && !isAllLower) return trimmed;
    return _toTitleCase(trimmed);
  }

  static List<String> _mergeUniqueFamilies({
    required List<String> base,
    required Iterable<String?> candidates,
    required Set<String> suppressed,
  }) {
    final result = List<String>.from(base);
    final seenLower = result.map((f) => f.trim().toLowerCase()).toSet();
    for (final candidate in candidates) {
      if (candidate == null) continue;
      final normalized = _normalizeFamilyDisplay(candidate);
      if (normalized.isEmpty) continue;
      final lower = normalized.toLowerCase();
      if (lower == 'none' || suppressed.contains(lower) || seenLower.contains(lower)) {
        continue;
      }
      seenLower.add(lower);
      result.add(normalized);
    }
    return result;
  }

  List<String> _readCachedGroupFamiliesFromHive() {
    final discovered = <String>[];
    try {
      if (!Hive.isBoxOpen('groups_cache')) return discovered;
      final box = Hive.box('groups_cache');
      for (final key in box.keys) {
        final rawList = box.get(key);
        if (rawList is! List) continue;
        for (final item in rawList) {
          if (item is Map) {
            final fam = item['family']?.toString().trim();
            if (fam != null && fam.isNotEmpty && fam.toLowerCase() != 'none') {
              discovered.add(fam);
            }
          }
        }
      }
    } catch (_) {}
    return discovered;
  }

  /// Merges family names discovered from existing groups (e.g. Firestore or Hive
  /// group streams) into [state.families], skipping deleted/suppressed entries.
  Future<void> mergeDiscoveredFamilies(Iterable<String?> rawFamilies) async {
    await _ensureInitialized();
    if (!ref.mounted) return;
    final merged = _mergeUniqueFamilies(
      base: state.families,
      candidates: rawFamilies,
      suppressed: _suppressedFamilies,
    );
    if (merged.length == state.families.length) return;

    _mutationEpoch++;
    state = state.copyWith(families: merged);
    QueendomCustomizationService.instance.updateState(state);
    await _saveFamilies(merged);
  }

  /// Syncs Queendom families & categories with Firestore user backup and any
  /// existing groups so families created earlier or on other devices reappear.
  Future<void> syncFromCloudAndGroups() async {
    await _ensureInitialized();
    if (!ref.mounted || Firebase.apps.isEmpty) return;

    final String? uid;
    try {
      uid = FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return;
    }
    if (uid == null || uid.isEmpty) return;

    final startEpoch = _mutationEpoch;
    try {
      final firestore = FirebaseFirestore.instance;
      List<String> workingFamilies = List<String>.from(state.families);
      List<QueendomCategory> workingCategories = List<QueendomCategory>.from(state.categories);
      final workingSuppressed = Set<String>.from(_suppressedFamilies);
      final workingSuppressedCategories = Set<String>.from(_suppressedCategories);
      bool changed = false;

      // 1. Pull cloud customization backup from users/<uid>
      final userDoc = await firestore.collection('users').doc(uid).get();
      if (!ref.mounted || startEpoch != _mutationEpoch) return;

      final userData = userDoc.data();
      final rawCloud = userData?['queendomCustomization'];
      final bool hasCloudBackup = rawCloud is Map;
      if (rawCloud is Map) {
        final cloudSuppressed = rawCloud['suppressedFamilies'];
        if (cloudSuppressed is List) {
          for (final item in cloudSuppressed) {
            final s = item?.toString().trim().toLowerCase() ?? '';
            if (s.isNotEmpty && !workingFamilies.any((f) => f.toLowerCase() == s)) {
              if (workingSuppressed.add(s)) changed = true;
            }
          }
        }
        final cloudSuppressedCats = rawCloud['suppressedCategories'];
        if (cloudSuppressedCats is List) {
          for (final item in cloudSuppressedCats) {
            final s = item?.toString().trim().toLowerCase() ?? '';
            if (s.isNotEmpty &&
                !workingCategories.any((c) => c.position.toLowerCase() == s)) {
              if (workingSuppressedCategories.add(s)) changed = true;
            }
          }
        }

        final cloudFamilies = rawCloud['families'];
        if (cloudFamilies is List) {
          final mergedFromCloud = _mergeUniqueFamilies(
            base: workingFamilies,
            candidates: cloudFamilies.map((e) => e?.toString()),
            suppressed: workingSuppressed,
          );
          if (mergedFromCloud.length != workingFamilies.length) {
            workingFamilies = mergedFromCloud;
            changed = true;
          }
        }

        final cloudCategories = rawCloud['categories'];
        if (cloudCategories is List && cloudCategories.isNotEmpty) {
          final seenPos = workingCategories.map((c) => c.position.toLowerCase()).toSet();
          for (final rawCat in cloudCategories) {
            if (rawCat is! Map) continue;
            try {
              final cat = QueendomCategory.fromJson(Map<String, dynamic>.from(rawCat));
              if (cat.position.isNotEmpty && !seenPos.contains(cat.position.toLowerCase())) {
                seenPos.add(cat.position.toLowerCase());
                workingCategories.add(_migrateDefaultTitleIfNeeded(cat));
                changed = true;
              }
            } catch (_) {}
          }
        }
      }

      final reconciledCloud = _reconcileBuiltInCategories(
        workingCategories,
        suppressedCategories: workingSuppressedCategories,
      );
      if (reconciledCloud.changed) {
        workingCategories = reconciledCloud.categories;
        changed = true;
      }

      // 2. Discover any family names already stored on user's Firestore groups
      final groupsSnap = await firestore
          .collection('groups')
          .where('membersUid', arrayContains: uid)
          .get();
      if (!ref.mounted || startEpoch != _mutationEpoch) return;

      final groupFamilies = groupsSnap.docs
          .map((doc) => doc.data()['family']?.toString())
          .toList();
      final mergedWithGroups = _mergeUniqueFamilies(
        base: workingFamilies,
        candidates: groupFamilies,
        suppressed: workingSuppressed,
      );
      if (mergedWithGroups.length != workingFamilies.length) {
        workingFamilies = mergedWithGroups;
        changed = true;
      }

      if (changed) {
        _mutationEpoch++;
        _suppressedFamilies = workingSuppressed;
        _suppressedCategories = workingSuppressedCategories;
        state = state.copyWith(
          families: workingFamilies,
          categories: workingCategories,
        );
        QueendomCustomizationService.instance.updateState(state);
        await _saveSuppressedFamilies(workingSuppressed);
        await _saveSuppressedCategories(workingSuppressedCategories);
        await _saveFamilies(workingFamilies, syncCloud: false);
        await _saveCategories(workingCategories, syncCloud: false);
      }

      // Ensure Firestore backup exists / reflects latest merged customization
      final hasNonDefault = workingFamilies.any(
        (f) => !QueendomCategory.defaultFamilies.any(
          (d) => d.toLowerCase() == f.toLowerCase(),
        ),
      );
      if (changed || (!hasCloudBackup && hasNonDefault)) {
        await _backupToFirestore(
          families: workingFamilies,
          categories: workingCategories,
          suppressedFamilies: workingSuppressed,
        );
      }
    } catch (_) {}
  }

  Future<void> _saveSuppressedFamilies(Set<String> suppressed) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(suppressedFamiliesPrefKey, suppressed.toList());
    } catch (_) {}
  }

  Future<void> _saveSuppressedCategories(Set<String> suppressed) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(suppressedCategoriesPrefKey, suppressed.toList());
    } catch (_) {}
  }

  Future<void> _backupToFirestore({
    required List<String> families,
    required List<QueendomCategory> categories,
    required Set<String> suppressedFamilies,
  }) async {
    if (Firebase.apps.isEmpty) return;
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null || uid.isEmpty) return;
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'queendomCustomization': {
          'families': families,
          'suppressedFamilies': suppressedFamilies.toList(),
          'suppressedCategories': _suppressedCategories.toList(),
          'categories': categories.map((c) => c.toJson()).toList(),
        },
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  // ─────────────────────────────────────────────────────────────────────────
  // FAMILY OPERATIONS
  // ─────────────────────────────────────────────────────────────────────────

  /// Adds a new Queendom family. Returns true if added, false if already exists or invalid.
  Future<({bool success, String message})> addFamily(String rawName) async {
    await _ensureInitialized();
    final name = _normalizeFamilyDisplay(rawName);
    if (name.isEmpty) {
      return (success: false, message: 'Family name cannot be empty');
    }

    if (name.toLowerCase() == 'none') {
      return (success: false, message: 'Invalid family name');
    }

    // Check if already exists in active families
    final exists = state.families.any(
      (f) => f.toLowerCase() == name.toLowerCase(),
    );
    if (exists) {
      return (success: false, message: 'Family "$name" already exists');
    }

    _mutationEpoch++;
    final removedSuppression = _suppressedFamilies.remove(name.toLowerCase());
    if (removedSuppression) {
      await _saveSuppressedFamilies(_suppressedFamilies);
    }

    final updatedFamilies = [...state.families, name];
    state = state.copyWith(families: updatedFamilies);
    QueendomCustomizationService.instance.updateState(state);

    await _saveFamilies(updatedFamilies);
    return (success: true, message: 'Family "$name" added successfully');
  }

  /// Edits an existing family name.
  Future<({bool success, String message})> editFamily({
    required String originalName,
    required String updatedName,
  }) async {
    await _ensureInitialized();
    final cleanOriginal = originalName.trim();
    final cleanUpdated = _normalizeFamilyDisplay(updatedName);

    if (cleanUpdated.isEmpty) {
      return (success: false, message: 'Family name cannot be empty');
    }
    if (cleanUpdated.toLowerCase() == 'none') {
      return (success: false, message: 'Invalid family name');
    }

    final index = state.families.indexWhere(
      (f) => f.toLowerCase() == cleanOriginal.toLowerCase(),
    );
    if (index == -1) {
      return (success: false, message: 'Family "$cleanOriginal" not found');
    }

    // Check collision with another family
    if (cleanOriginal.toLowerCase() != cleanUpdated.toLowerCase()) {
      final duplicate = state.families.any(
        (f) => f.toLowerCase() == cleanUpdated.toLowerCase(),
      );
      if (duplicate) {
        return (success: false, message: 'Family "$cleanUpdated" already exists');
      }
      _suppressedFamilies.add(cleanOriginal.toLowerCase());
      _suppressedFamilies.remove(cleanUpdated.toLowerCase());
      await _saveSuppressedFamilies(_suppressedFamilies);
    }

    _mutationEpoch++;
    final updatedFamilies = List<String>.from(state.families);
    updatedFamilies[index] = cleanUpdated;

    state = state.copyWith(families: updatedFamilies);
    QueendomCustomizationService.instance.updateState(state);

    await _saveFamilies(updatedFamilies);
    return (success: true, message: 'Family renamed to "$cleanUpdated"');
  }

  /// Deletes a family from active families.
  Future<({bool success, String message})> deleteFamily(String name) async {
    await _ensureInitialized();
    final target = name.trim();
    final exists = state.families.any((f) => f.toLowerCase() == target.toLowerCase());
    if (!exists) {
      return (success: false, message: 'Family "$target" does not exist');
    }

    _mutationEpoch++;
    _suppressedFamilies.add(target.toLowerCase());
    await _saveSuppressedFamilies(_suppressedFamilies);

    final updatedFamilies = state.families
        .where((f) => f.toLowerCase() != target.toLowerCase())
        .toList();
    state = state.copyWith(families: updatedFamilies);
    QueendomCustomizationService.instance.updateState(state);

    await _saveFamilies(updatedFamilies);
    return (success: true, message: 'Family "$target" removed successfully');
  }

  /// Resets all families back to original 13 defaults.
  Future<({bool success, String message})> resetFamiliesToDefault() async {
    await _ensureInitialized();
    _mutationEpoch++;
    for (final existing in state.families) {
      final isDefault = QueendomCategory.defaultFamilies.any(
        (d) => d.toLowerCase() == existing.toLowerCase(),
      );
      if (!isDefault) {
        _suppressedFamilies.add(existing.toLowerCase());
      }
    }
    for (final def in QueendomCategory.defaultFamilies) {
      _suppressedFamilies.remove(def.toLowerCase());
    }
    await _saveSuppressedFamilies(_suppressedFamilies);

    final defaultFams = List<String>.from(QueendomCategory.defaultFamilies);
    state = state.copyWith(families: defaultFams);
    QueendomCustomizationService.instance.updateState(state);

    await _saveFamilies(defaultFams);
    return (success: true, message: 'Families reset to Queendom defaults');
  }

  Future<void> _saveFamilies(List<String> list, {bool syncCloud = true}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(allFamiliesPrefKey, list);
      // Also update legacy custom families key for backward compatibility
      final customList = list.where((f) => !QueendomCategory.defaultFamilies.contains(f)).toList();
      await prefs.setStringList(legacyCustomFamiliesPrefKey, customList);
    } catch (_) {}
    if (syncCloud) {
      await _backupToFirestore(
        families: list,
        categories: state.categories,
        suppressedFamilies: _suppressedFamilies,
      );
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // CATEGORY OPERATIONS
  // ─────────────────────────────────────────────────────────────────────────

  /// Adds a new Queendom Category / Position.
  Future<({bool success, String message})> addCategory(QueendomCategory newCategory) async {
    await _ensureInitialized();
    final cleanPos = _toTitleCase(newCategory.position.trim());
    final cleanTitle = newCategory.title.trim().isNotEmpty
        ? _toTitleCase(newCategory.title.trim())
        : cleanPos;

    if (cleanPos.isEmpty) {
      return (success: false, message: 'Category position cannot be empty');
    }

    if (cleanPos.toLowerCase() == 'none') {
      return (success: false, message: 'Invalid category position');
    }

    // Check if position already exists in active categories
    final exists = state.categories.any(
      (c) => c.position.toLowerCase() == cleanPos.toLowerCase(),
    );
    if (exists) {
      return (success: false, message: 'Category position "$cleanPos" already exists');
    }

    _mutationEpoch++;
    if (_suppressedCategories.remove(cleanPos.toLowerCase())) {
      await _saveSuppressedCategories(_suppressedCategories);
    }

    final isBuiltIn = state.isDefaultCategory(cleanPos);
    final categoryToSave = newCategory.copyWith(
      position: cleanPos,
      title: cleanTitle,
      isCustom: !isBuiltIn,
    );

    final reconciled = _reconcileBuiltInCategories(
      [...state.categories, categoryToSave],
      suppressedCategories: _suppressedCategories,
    );
    final updatedCategories = reconciled.categories;
    state = state.copyWith(categories: updatedCategories);
    QueendomCustomizationService.instance.updateState(state);

    await _saveCategories(updatedCategories);
    return (success: true, message: 'Category "$cleanTitle" added successfully');
  }

  /// Edits an existing category (title, position, color, emoji, hasOtherFamilies).
  Future<({bool success, String message})> editCategory({
    required String originalPosition,
    required QueendomCategory updatedCategory,
  }) async {
    await _ensureInitialized();
    final cleanOriginal = originalPosition.trim();
    final cleanNewPos = _toTitleCase(updatedCategory.position.trim());
    final cleanNewTitle = updatedCategory.title.trim().isNotEmpty
        ? _toTitleCase(updatedCategory.title.trim())
        : cleanNewPos;

    if (cleanNewPos.isEmpty) {
      return (success: false, message: 'Category position cannot be empty');
    }
    if (cleanNewPos.toLowerCase() == 'none') {
      return (success: false, message: 'Invalid category position');
    }

    final index = state.categories.indexWhere(
      (c) => c.position.toLowerCase() == cleanOriginal.toLowerCase(),
    );
    if (index == -1) {
      return (success: false, message: 'Category "$cleanOriginal" not found');
    }

    // Check position conflict if renamed
    if (cleanOriginal.toLowerCase() != cleanNewPos.toLowerCase()) {
      final conflict = state.categories.any(
        (c) => c.position.toLowerCase() == cleanNewPos.toLowerCase(),
      );
      if (conflict) {
        return (success: false, message: 'Category position "$cleanNewPos" already exists');
      }
    }

    _mutationEpoch++;
    final existingCat = state.categories[index];
    final savedCat = updatedCategory.copyWith(
      position: cleanNewPos,
      title: cleanNewTitle,
      isCustom: existingCat.isCustom,
    );

    final updatedCategories = List<QueendomCategory>.from(state.categories);
    updatedCategories[index] = savedCat;

    state = state.copyWith(categories: updatedCategories);
    QueendomCustomizationService.instance.updateState(state);

    await _saveCategories(updatedCategories);
    return (success: true, message: 'Category "$cleanNewTitle" updated successfully');
  }

  /// Deletes a category from active categories.
  Future<({bool success, String message})> deleteCategory(String position) async {
    await _ensureInitialized();
    final target = position.trim();
    final exists = state.categories.any((c) => c.position.toLowerCase() == target.toLowerCase());
    if (!exists) {
      return (success: false, message: 'Category "$target" does not exist');
    }

    _mutationEpoch++;
    if (_suppressedCategories.add(target.toLowerCase())) {
      await _saveSuppressedCategories(_suppressedCategories);
    }

    final updatedCategories = state.categories
        .where((c) => c.position.toLowerCase() != target.toLowerCase())
        .toList();
    state = state.copyWith(categories: updatedCategories);
    QueendomCustomizationService.instance.updateState(state);

    await _saveCategories(updatedCategories);
    return (success: true, message: 'Category "$target" removed successfully');
  }

  /// Resets all categories back to defaults.
  Future<({bool success, String message})> resetCategoriesToDefault() async {
    await _ensureInitialized();
    _mutationEpoch++;
    _suppressedCategories.clear();
    await _saveSuppressedCategories(_suppressedCategories);

    final defaultCats = List<QueendomCategory>.from(QueendomCategory.defaultCategories);
    state = state.copyWith(categories: defaultCats);
    QueendomCustomizationService.instance.updateState(state);

    await _saveCategories(defaultCats);
    return (success: true, message: 'Categories reset to Queendom defaults');
  }

  /// Resets both families and categories back to defaults.
  Future<({bool success, String message})> resetAllToDefault() async {
    await resetFamiliesToDefault();
    await resetCategoriesToDefault();
    return (success: true, message: 'All Queendom settings restored to defaults');
  }

  Future<void> _saveCategories(List<QueendomCategory> list, {bool syncCloud = true}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final fullList = list.map((c) => jsonEncode(c.toJson())).toList();
      await prefs.setStringList(allCategoriesPrefKey, fullList);

      // Also update legacy custom categories key
      final customList = list.where((c) => c.isCustom).map((c) => jsonEncode(c.toJson())).toList();
      await prefs.setStringList(legacyCustomCategoriesPrefKey, customList);
    } catch (_) {}
    if (syncCloud) {
      await _backupToFirestore(
        families: state.families,
        categories: list,
        suppressedFamilies: _suppressedFamilies,
      );
    }
  }

  static String _toTitleCase(String text) {
    if (text.isEmpty) return '';
    return text.split(' ').map((word) {
      if (word.isEmpty) return word;
      return word[0].toUpperCase() + word.substring(1).toLowerCase();
    }).join(' ');
  }
}

final queendomCustomizationProvider =
    NotifierProvider<QueendomCustomizationNotifier, QueendomCustomizationState>(
      QueendomCustomizationNotifier.new,
    );
