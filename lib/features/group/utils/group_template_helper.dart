import 'package:worship_chat/features/settings/providers/queendom_customization_provider.dart';

class GroupTemplateResult {
  final String livingPlace;
  final String wish;

  const GroupTemplateResult({
    required this.livingPlace,
    required this.wish,
  });
}

class GroupTemplateHelper {
  /// Positions that do NOT have multiple families (and thus require Priority)
  static const List<String> positionsWithoutOtherFamilies = [
    'Aura Elixiria',
    'Aura Elixiria Goddess',
    'Core Supreme Goddess',
    'Golden Blossom Goddess',
    'Demi Goddess',
    'Dark Angel',
    'Queen',
  ];

  /// Check whether a category position has multiple families or not
  static bool categoryHasOtherFamilies(String position) {
    if (position == 'None' || position.isEmpty) return false;
    if (QueendomCustomizationService.instance.hasCategory(position)) {
      return QueendomCustomizationService.instance.categoryHasOtherFamilies(position);
    }
    return !positionsWithoutOtherFamilies.contains(position);
  }

  static bool _matchesPositionName(String? position, Set<String> names) {
    if (position == null) return false;
    return names.contains(position.trim().toLowerCase());
  }

  /// Whether [position] represents Aura Elixiria / Aura Elixiria Goddess.
  static bool isAuraElixiriaPosition(String? position) {
    if (position == null) return false;
    final lower = position.trim().toLowerCase();
    return lower.contains('aura elixiria') || lower.contains('aura elixieria');
  }

  /// Whether [position] represents Demi Goddess / Demi Goddesses.
  static bool isDemiGoddessPosition(String? position) =>
      _matchesPositionName(position, const {'demi goddess', 'demi goddesses'});

  /// Whether [position] represents Dark Angel / Dark Angels.
  static bool isDarkAngelPosition(String? position) =>
      _matchesPositionName(position, const {'dark angel', 'dark angels'});

  /// Whether Create / Edit Group should show the Family selector for [position].
  /// Supports multi-family categories as well as Aura Elixiria, Demi Goddess,
  /// and Dark Angel alongside Priority.
  static bool allowsFamilySelection(
    String position, {
    bool? hasOtherFamiliesOverride,
  }) {
    if (position == 'None' || position.isEmpty) return false;
    final hasOther =
        hasOtherFamiliesOverride ?? categoryHasOtherFamilies(position);
    return hasOther ||
        isAuraElixiriaPosition(position) ||
        isDemiGoddessPosition(position) ||
        isDarkAngelPosition(position);
  }

  /// Format and capitalize user/deity name to Title Case
  static String toTitleCase(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return '';

    // If mixed case (e.g. "Aishwarya Rai"), preserve unless all-upper or all-lower
    final isAllUpper = trimmed == trimmed.toUpperCase();
    final isAllLower = trimmed == trimmed.toLowerCase();

    if (!isAllUpper && !isAllLower) {
      return trimmed;
    }

    return trimmed.split(' ').map((word) {
      if (word.isEmpty) return word;
      return word[0].toUpperCase() + word.substring(1).toLowerCase();
    }).join(' ');
  }

  /// Extracts deity name and position title if the given string represents a living place.
  static ({String deityName, String? position}) parseLivingPlace(String text) {
    final parsed = parseLivingPlaceWithFamily(text);
    return (deityName: parsed.deityName, position: parsed.position);
  }

  static String? _normalizeParsedFamily(String rawFamily) {
    final trimmed = rawFamily.trim();
    if (trimmed.isEmpty) return null;
    final lower = trimmed.toLowerCase();
    if (lower == 'none' || lower == 'main') return null;
    return toTitleCase(trimmed);
  }

  /// Extracts deity name, position title, and optional family qualifier from a living place or prefixed title.
  static ({String deityName, String? position, String? family})
      parseLivingPlaceWithFamily(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return (deityName: '', position: null, family: null);
    }

    // Clean any legacy emoji markers from text if present
    final legacyEmojiRegex =
        RegExp(r'[☀️🌟🏮🍂🪷🏵🪻👑🍁🍀🌺🌸🌼]\uFE0F?', unicode: true);
    String cleanAfter = trimmed
        .replaceAll(legacyEmojiRegex, '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    // Strip living place prefix if present at the start (e.g. PALACE OF, TEMPLE OF, SANCTUARY OF, etc.)
    final stripPrefixRegex = RegExp(
      r'^(?:DARK\s+|GOLDEN\s+|ROYAL\s+|HOLY\s+|SACRED\s+|DIVINE\s+|GRAND\s+)?(?:PALACE|TEMPLE|SHRINE|SANCTUM|SANCTUARY|HEAVEN|FORTRESS|REALM|KINGDOM|QUEENDOM|ABODE|COURT|HAVEN|EMPIRE|DOMINION|CHAMBER|CITADEL|MANOR|CASTLE|HALL)\s+(?:OF|AT|of|at)\s+',
      caseSensitive: false,
    );
    while (stripPrefixRegex.hasMatch(cleanAfter)) {
      cleanAfter = cleanAfter.replaceFirst(stripPrefixRegex, '').trim();
    }
    final upper = cleanAfter.toUpperCase();

    if (upper.contains('AURA ELIXIRIA GODDESS ')) {
      final idx = upper.indexOf('AURA ELIXIRIA GODDESS ');
      return (
        deityName: toTitleCase(cleanAfter.substring(idx + 22).trim()),
        position: 'Aura Elixiria Goddess',
        family: null,
      );
    }
    if (upper.contains('CORE SUPREME GODDESS ')) {
      final idx = upper.indexOf('CORE SUPREME GODDESS ');
      return (
        deityName: toTitleCase(cleanAfter.substring(idx + 21).trim()),
        position: 'Core Supreme Goddess',
        family: null,
      );
    }
    if (upper.contains('GOLDEN BLOSSOM GODDESS ')) {
      final idx = upper.indexOf('GOLDEN BLOSSOM GODDESS ');
      return (
        deityName: toTitleCase(cleanAfter.substring(idx + 23).trim()),
        position: 'Golden Blossom Goddess',
        family: null,
      );
    }
    if (upper.contains('DEMI GODDESS ')) {
      final idx = upper.indexOf('DEMI GODDESS ');
      return (
        deityName: toTitleCase(cleanAfter.substring(idx + 13).trim()),
        position: 'Demi Goddess',
        family: null,
      );
    }
    if (upper.contains('DARK ANGEL ')) {
      final idx = upper.indexOf('DARK ANGEL ');
      return (
        deityName: toTitleCase(cleanAfter.substring(idx + 11).trim()),
        position: 'Dark Angel',
        family: null,
      );
    }
    for (final entry in const [
      ('FIRST BORN ', 'First Born Princess'),
      ('SECOND BORN ', 'Second Born Princess'),
      ('THIRD BORN ', 'Third Born Princess'),
    ]) {
      if (upper.contains(entry.$1) && upper.contains('PRINCESS ')) {
        final bornIdx = upper.indexOf(entry.$1);
        final princessIdx = upper.lastIndexOf('PRINCESS ');
        if (princessIdx >= bornIdx + entry.$1.length) {
          final familySegment = cleanAfter
              .substring(bornIdx + entry.$1.length, princessIdx)
              .trim();
          return (
            deityName: toTitleCase(cleanAfter.substring(princessIdx + 9).trim()),
            position: entry.$2,
            family: _normalizeParsedFamily(familySegment),
          );
        }
      }
    }
    if (upper.contains('PRINCESS ')) {
      final princessIdx = upper.lastIndexOf('PRINCESS ');
      final familySegment = cleanAfter.substring(0, princessIdx).trim();
      return (
        deityName: toTitleCase(cleanAfter.substring(princessIdx + 9).trim()),
        position: 'Princess',
        family: _normalizeParsedFamily(familySegment),
      );
    }
    if (upper.contains('SUPREME GODDESS ')) {
      final rem =
          cleanAfter.substring(upper.indexOf('SUPREME GODDESS ') + 16).trim();
      final remUpper = rem.toUpperCase();
      if (remUpper.contains(' GODDESS ')) {
        final gIdx = remUpper.lastIndexOf(' GODDESS ');
        return (
          deityName: toTitleCase(rem.substring(gIdx + 9).trim()),
          position: 'Supreme Goddess',
          family: _normalizeParsedFamily(rem.substring(0, gIdx)),
        );
      }
      return (
        deityName: toTitleCase(rem),
        position: 'Supreme Goddess',
        family: null,
      );
    }
    if (upper.contains('SUPREME ') && upper.contains(' GODDESS ')) {
      final supIdx = upper.indexOf('SUPREME ');
      final gIdx = upper.lastIndexOf(' GODDESS ');
      if (gIdx > supIdx + 8) {
        return (
          deityName: toTitleCase(cleanAfter.substring(gIdx + 9).trim()),
          position: 'Supreme Goddess',
          family: _normalizeParsedFamily(cleanAfter.substring(supIdx + 8, gIdx)),
        );
      }
    }
    if (upper.contains('ELFWITCH ')) {
      final idx = upper.lastIndexOf('ELFWITCH ');
      return (
        deityName: toTitleCase(cleanAfter.substring(idx + 9).trim()),
        position: 'Elfwitch',
        family: _normalizeParsedFamily(cleanAfter.substring(0, idx)),
      );
    }
    if (upper.contains('MYSTIQUE ')) {
      final idx = upper.lastIndexOf('MYSTIQUE ');
      return (
        deityName: toTitleCase(cleanAfter.substring(idx + 9).trim()),
        position: 'Mystique',
        family: _normalizeParsedFamily(cleanAfter.substring(0, idx)),
      );
    }
    if (upper.contains('ENCHANTRESS ')) {
      final idx = upper.lastIndexOf('ENCHANTRESS ');
      return (
        deityName: toTitleCase(cleanAfter.substring(idx + 12).trim()),
        position: 'Enchantress',
        family: _normalizeParsedFamily(cleanAfter.substring(0, idx)),
      );
    }
    if (upper.contains('QUEEN ')) {
      final idx = upper.lastIndexOf('QUEEN ');
      return (
        deityName: toTitleCase(cleanAfter.substring(idx + 6).trim()),
        position: 'Queen',
        family: null,
      );
    }
    if (upper.contains('GODDESS ')) {
      final idx = upper.lastIndexOf('GODDESS ');
      return (
        deityName: toTitleCase(cleanAfter.substring(idx + 8).trim()),
        position: 'Goddess',
        family: _normalizeParsedFamily(cleanAfter.substring(0, idx)),
      );
    }

    final customPositions = List<String>.from(
      QueendomCustomizationService.instance.state.allPositions,
    )..sort((a, b) => b.length.compareTo(a.length));
    for (final pos in customPositions) {
      final trimmedPos = pos.trim();
      if (trimmedPos.isEmpty) continue;
      final token = '${trimmedPos.toUpperCase()} ';
      final idx = upper.lastIndexOf(token);
      if (idx != -1 && (idx == 0 || upper[idx - 1] == ' ')) {
        final deityName =
            toTitleCase(cleanAfter.substring(idx + token.length).trim());
        if (deityName.isNotEmpty) {
          final familyPrefix = cleanAfter.substring(0, idx).trim();
          return (
            deityName: deityName,
            position: trimmedPos,
            family: familyPrefix.isEmpty
                ? null
                : _normalizeParsedFamily(familyPrefix),
          );
        }
      }
    }

    return (
      deityName: toTitleCase(cleanAfter),
      position: null,
      family: null,
    );
  }

  /// Builds the canonical celebrant display name (with family & position),
  /// e.g. `"Second Born Celestia Princess Medha Rana"`.
  static String buildCelebrantDisplayName({
    String? name,
    String? position,
    String? family,
    String? livingPlace,
    String? fallbackQueendom,
    bool isSubGroup = false,
    String? parentGroupName,
    String? subGroupType,
  }) {
    final trimmedName = (name ?? '').trim();
    final trimmedPos = (position ?? '').trim();
    final trimmedFam = (family ?? '').trim();
    final trimmedPlace = (livingPlace ?? '').trim();

    final rawToParse = trimmedPlace.isNotEmpty ? trimmedPlace : trimmedName;
    final parsed =
        rawToParse.isNotEmpty ? parseLivingPlaceWithFamily(rawToParse) : null;

    final effectivePosition =
        trimmedPos.isNotEmpty ? trimmedPos : parsed?.position;
    final effectiveFamily =
        trimmedFam.isNotEmpty ? trimmedFam : parsed?.family;

    String effectiveName = trimmedName;
    if (effectiveName.isEmpty ||
        cleanLivingPlace(effectiveName) != effectiveName) {
      final parsedName = (parsed?.deityName ?? '').trim();
      if (parsedName.isNotEmpty) {
        effectiveName = parsedName;
      }
    }

    String subject = effectiveName.isNotEmpty
        ? getNameWithPosition(
            name: effectiveName,
            position: effectivePosition,
            family: effectiveFamily,
            isSubGroup: isSubGroup,
            parentGroupName: parentGroupName,
            subGroupType: subGroupType,
          ).trim()
        : '';

    if (subject.isEmpty) {
      subject = (fallbackQueendom ?? '').trim();
    }
    return subject;
  }

  /// Builds the canonical default birthday event title for a group,
  /// e.g. `"Second Born Celestia Princess Medha Rana's Birthday"`.
  static String buildDefaultBirthdayTitle({
    String? name,
    String? position,
    String? family,
    String? livingPlace,
    String? fallbackQueendom,
    bool isSubGroup = false,
    String? parentGroupName,
    String? subGroupType,
  }) {
    final subject = buildCelebrantDisplayName(
      name: name,
      position: position,
      family: family,
      livingPlace: livingPlace,
      fallbackQueendom: fallbackQueendom,
      isSubGroup: isSubGroup,
      parentGroupName: parentGroupName,
      subGroupType: subGroupType,
    );
    if (subject.isEmpty) return "Queen's Birthday";

    final lower = subject.toLowerCase();
    if (lower.endsWith('birthday') || lower.endsWith('bday')) {
      return subject;
    }
    return "$subject's Birthday";
  }

  /// Builds the display name with position (e.g. "Queen Pooja", "Princess Krithi", "Wife of Queen Pooja - Samantha", "Fuck Toy of Queen Pooja - Samantha")
  static String getNameWithPosition({
    required String name,
    String? position,
    String? family,
    bool isSubGroup = false,
    String? parentGroupName,
    String? subGroupType,
  }) {
    String cleanName = name.trim();
    if (cleanName.isEmpty) return '';

    // Determine sub-group category: "fuckToy" vs "wife"
    final cleanLower = cleanName.toLowerCase();
    final bool isFuckToy = (subGroupType != null &&
            (subGroupType.toLowerCase() == 'fucktoy' ||
                subGroupType.toLowerCase() == 'fuck_toy' ||
                subGroupType.toLowerCase() == 'fuck toy')) ||
        (position != null &&
            position.toLowerCase().startsWith('fuck toy of ')) ||
        cleanLower.startsWith('fuck toy of ') ||
        cleanLower.startsWith('fuck toy ');

    final bool isWife = (subGroupType != null &&
            (subGroupType.toLowerCase() == 'wife')) ||
        (position != null && position.toLowerCase().startsWith('wife of ')) ||
        cleanLower.startsWith('wife of ') ||
        cleanLower.startsWith('wife ');

    final bool isAnySubGroup = isSubGroup ||
        isFuckToy ||
        isWife ||
        (parentGroupName != null && parentGroupName.isNotEmpty);

    if (isAnySubGroup) {
      final effectiveParent = (parentGroupName != null &&
              parentGroupName.isNotEmpty)
          ? parentGroupName
          : (position != null && position.toLowerCase().startsWith('wife of ')
              ? position.substring(8).trim()
              : (position != null &&
                      position.toLowerCase().startsWith('fuck toy of ')
                  ? position.substring(12).trim()
                  : ''));

      final categoryPrefix = isFuckToy ? 'Fuck Toy' : 'Wife';

      // Clean raw name from existing prefixes if any
      String rawMember = cleanName;
      final lowerRaw = rawMember.toLowerCase();
      if (lowerRaw.startsWith('fuck toy of ')) {
        final rest = rawMember.substring(12).trim();
        if (rest.contains(' - ')) {
          rawMember = rest.split(' - ').last.trim();
        } else {
          rawMember = rest;
        }
      } else if (lowerRaw.startsWith('fuck toy ')) {
        rawMember = rawMember.substring(9).trim();
      } else if (lowerRaw.startsWith('wife of ')) {
        final rest = rawMember.substring(8).trim();
        if (rest.contains(' - ')) {
          rawMember = rest.split(' - ').last.trim();
        } else {
          rawMember = rest;
        }
      } else if (lowerRaw.startsWith('wife ')) {
        rawMember = rawMember.substring(5).trim();
      }

      final formattedMemberName = toTitleCase(rawMember);

      if (effectiveParent.isNotEmpty) {
        return '$categoryPrefix of $effectiveParent - $formattedMemberName';
      }
      return '$categoryPrefix of Mistress - $formattedMemberName';
    }

    String? effectivePosition =
        (position != null && position != 'None' && position.isNotEmpty)
            ? position
            : null;

    // If name is a full living place string, extract the deity name, position, and family
    final parsed = parseLivingPlaceWithFamily(cleanName);
    if (parsed.position != null) {
      cleanName = parsed.deityName;
      effectivePosition ??= parsed.position;
    } else {
      cleanName = toTitleCase(cleanName);
    }

    if (effectivePosition == null) {
      return cleanName;
    }

    final cleanFamily = (family != null &&
            family != 'None' &&
            family.isNotEmpty &&
            family.toLowerCase() != 'main')
        ? toTitleCase(family)
        : parsed.family;

    switch (effectivePosition) {
      case 'Queen':
        if (cleanName.toLowerCase().startsWith('queen ')) {
          return cleanName;
        }
        return 'Queen $cleanName';

      case 'First Born Princess':
      case 'Second Born Princess':
      case 'Third Born Princess':
      case 'Princess':
        var stripped = cleanName;
        for (final bornPrefix in const [
          'first born ',
          'second born ',
          'third born ',
        ]) {
          if (stripped.toLowerCase().startsWith(bornPrefix)) {
            stripped = stripped.substring(bornPrefix.length).trim();
            break;
          }
        }
        if (cleanFamily != null &&
            stripped.toLowerCase().startsWith('${cleanFamily.toLowerCase()} ')) {
          stripped = stripped.substring(cleanFamily.length).trim();
        }
        if (stripped.toLowerCase().startsWith('princess ')) {
          stripped = stripped.substring(9).trim();
        }
        if (stripped.isNotEmpty) {
          cleanName = stripped;
        }

        final String rolePrefix;
        switch (effectivePosition) {
          case 'First Born Princess':
            rolePrefix = cleanFamily != null
                ? 'First Born $cleanFamily Princess'
                : 'First Born Princess';
            break;
          case 'Second Born Princess':
            rolePrefix = cleanFamily != null
                ? 'Second Born $cleanFamily Princess'
                : 'Second Born Princess';
            break;
          case 'Third Born Princess':
            rolePrefix = cleanFamily != null
                ? 'Third Born $cleanFamily Princess'
                : 'Third Born Princess';
            break;
          default:
            rolePrefix =
                cleanFamily != null ? '$cleanFamily Princess' : 'Princess';
            break;
        }
        return '$rolePrefix $cleanName';

      case 'Aura Elixiria':
      case 'Aura Elixiria Goddess':
        if (cleanName.toLowerCase().startsWith('aura elixiria goddess ')) {
          return cleanName;
        }
        return 'Aura Elixiria Goddess $cleanName';

      case 'Core Supreme Goddess':
        if (cleanName.toLowerCase().startsWith('core supreme goddess ')) {
          return cleanName;
        }
        return 'Core Supreme Goddess $cleanName';

      case 'Supreme Goddess':
        if (cleanFamily != null) {
          final prefix = 'Supreme $cleanFamily Goddess';
          if (cleanName.toLowerCase().startsWith(prefix.toLowerCase())) {
            return cleanName;
          }
          if (cleanName.toLowerCase().startsWith('supreme goddess ')) {
            cleanName = cleanName.substring(16).trim();
          }
          return '$prefix $cleanName';
        } else {
          if (cleanName.toLowerCase().startsWith('supreme goddess ')) {
            return cleanName;
          }
          return 'Supreme Goddess $cleanName';
        }

      case 'Golden Blossom Goddess':
        if (cleanName.toLowerCase().startsWith('golden blossom goddess ')) {
          return cleanName;
        }
        return 'Golden Blossom Goddess $cleanName';

      case 'Goddess':
        if (cleanFamily != null) {
          final prefix = '$cleanFamily Goddess';
          if (cleanName.toLowerCase().startsWith(prefix.toLowerCase())) {
            return cleanName;
          }
          if (cleanName.toLowerCase().startsWith('goddess ')) {
            cleanName = cleanName.substring(8).trim();
          }
          return '$prefix $cleanName';
        } else {
          if (cleanName.toLowerCase().startsWith('goddess ')) {
            return cleanName;
          }
          return 'Goddess $cleanName';
        }

      case 'Demi Goddess':
        if (cleanName.toLowerCase().startsWith('demi goddess ')) {
          return cleanName;
        }
        return 'Demi Goddess $cleanName';

      case 'Dark Angel':
        if (cleanName.toLowerCase().startsWith('dark angel ')) {
          return cleanName;
        }
        return 'Dark Angel $cleanName';

      case 'Elfwitch':
        if (cleanFamily != null) {
          final prefix = '$cleanFamily Elfwitch';
          if (cleanName.toLowerCase().startsWith(prefix.toLowerCase())) {
            return cleanName;
          }
          if (cleanName.toLowerCase().startsWith('elfwitch ')) {
            cleanName = cleanName.substring(9).trim();
          }
          return '$prefix $cleanName';
        } else {
          if (cleanName.toLowerCase().startsWith('elfwitch ')) {
            return cleanName;
          }
          return 'Elfwitch $cleanName';
        }

      case 'Mystique':
        if (cleanFamily != null) {
          final prefix = '$cleanFamily Mystique';
          if (cleanName.toLowerCase().startsWith(prefix.toLowerCase())) {
            return cleanName;
          }
          if (cleanName.toLowerCase().startsWith('mystique ')) {
            cleanName = cleanName.substring(9).trim();
          }
          return '$prefix $cleanName';
        } else {
          if (cleanName.toLowerCase().startsWith('mystique ')) {
            return cleanName;
          }
          return 'Mystique $cleanName';
        }

      case 'Enchantress':
        if (cleanFamily != null) {
          final prefix = '$cleanFamily Enchantress';
          if (cleanName.toLowerCase().startsWith(prefix.toLowerCase())) {
            return cleanName;
          }
          if (cleanName.toLowerCase().startsWith('enchantress ')) {
            cleanName = cleanName.substring(12).trim();
          }
          return '$prefix $cleanName';
        } else {
          if (cleanName.toLowerCase().startsWith('enchantress ')) {
            return cleanName;
          }
          return 'Enchantress $cleanName';
        }

      default:
        if (cleanFamily != null) {
          final prefix = '$cleanFamily $effectivePosition';
          if (cleanName.toLowerCase().startsWith(prefix.toLowerCase())) {
            return cleanName;
          }
          if (cleanName.toLowerCase().startsWith('${effectivePosition.toLowerCase()} ')) {
            cleanName = cleanName.substring(effectivePosition.length).trim();
          }
          return '$prefix $cleanName';
        } else {
          if (cleanName.toLowerCase().startsWith('${effectivePosition.toLowerCase()} ')) {
            return cleanName;
          }
          return '$effectivePosition $cleanName';
        }
    }
  }

  /// Cleans and deduplicates living place strings if corrupted or duplicated
  static String cleanLivingPlace(
    String text, {
    String? position,
    String? family,
  }) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return '';
    final upper = trimmed.toUpperCase();
    final duplicateCheck = RegExp(
      r'(PALACE\s+OF|TEMPLE\s+OF|SANCTUM\s+OF|FORTRESS\s+OF|SHRINE\s+OF|HEAVEN\s+OF|FIRST\s+BORN|SECOND\s+BORN|THIRD\s+BORN)',
      caseSensitive: false,
    );
    final matches = duplicateCheck.allMatches(upper).toList();
    final seen = <String>{};
    bool hasDuplicate = false;
    for (final m in matches) {
      final word = m.group(0)!.toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
      if (!seen.add(word)) {
        hasDuplicate = true;
        break;
      }
    }
    if (hasDuplicate) {
      final parsed = parseLivingPlace(trimmed);
      if (parsed.deityName.isNotEmpty) {
        final template = generateTemplate(
          position: position ?? parsed.position ?? 'First Born Princess',
          name: parsed.deityName,
          family: family ?? 'Main',
        );
        if (template.livingPlace.isNotEmpty) {
          return template.livingPlace;
        }
      }
    }
    return trimmed;
  }



  /// Formats living place as an elegant Title Case subtitle, stripping redundant deity name if present
  static String formatSanctuarySubtitle({
    required String livingPlace,
    String? deityName,
    String? family,
  }) {
    String lp = cleanLivingPlace(livingPlace).trim();
    if (lp.isEmpty) return '';

    // If lp ends with deityName (or parsed pure deity name), remove it so deity name is not redundantly repeated
    if (deityName != null && deityName.trim().isNotEmpty) {
      final parsed = parseLivingPlace(deityName);
      final pureName =
          parsed.deityName.isNotEmpty ? parsed.deityName : deityName.trim();
      final lpUpper = lp.toUpperCase();
      final dUpper = pureName.toUpperCase();
      if (lpUpper.endsWith(dUpper)) {
        lp = lp.substring(0, lp.length - pureName.length).trim();
      }
    }

    // Convert to elegant Title Case
    final words = lp.split(RegExp(r'\s+'));
    const lowerWords = {'of', 'the', 'in', 'and', 'at', 'by', 'for', 'to'};
    final titleCased = words.asMap().entries.map((entry) {
      final i = entry.key;
      final w = entry.value;
      if (w.isEmpty) return '';
      final lower = w.toLowerCase();
      if (i > 0 && lowerWords.contains(lower)) {
        return lower;
      }
      return w[0].toUpperCase() + w.substring(1).toLowerCase();
    }).join(' ');

    if (family != null &&
        family.isNotEmpty &&
        family != 'None') {
      return '$titleCased · $family Family';
    }
    return titleCased;
  }

  /// Capitalize helper for user name formatting in wish text
  static String _formatName(String rawName) {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty) return '';
    // If entered all lowercase, capitalize first letter
    if (trimmed == trimmed.toLowerCase()) {
      return trimmed[0].toUpperCase() + trimmed.substring(1);
    }
    return trimmed;
  }

  /// Generate Living Place and Wish from the template
  static GroupTemplateResult generateTemplate({
    required String position,
    required String name,
    required String family,
  }) {
    String cleanName = name.trim();
    if (cleanName.isEmpty || position == 'None' || position.isEmpty) {
      return const GroupTemplateResult(livingPlace: '', wish: '');
    }

    // Sanitize cleanName: extract pure deity name so we NEVER produce duplicated template prefixes
    final parsed = parseLivingPlace(cleanName);
    if (parsed.deityName.isNotEmpty) {
      cleanName = parsed.deityName;
    } else {
      cleanName = toTitleCase(cleanName);
    }

    final upperName = cleanName.toUpperCase();
    final wishName = _formatName(cleanName);
    final cleanFamily = family.trim();
    final isMainOrNoneFamily = cleanFamily == 'None' ||
        cleanFamily.isEmpty ||
        cleanFamily.toLowerCase() == 'main';
    final upperFamily = cleanFamily.toUpperCase();

    switch (position) {
      case 'Aura Elixiria':
      case 'Aura Elixiria Goddess':
        return GroupTemplateResult(
          livingPlace: 'GOLDEN HEAVEN OF AURA ELIXIRIA GODDESS $upperName',
          wish: '🙇‍♀️🙇‍♀️ Have Mercy on us Aura Elixiria Goddess $wishName 🙇‍♀️🙇‍♀️',
        );

      case 'Core Supreme Goddess':
        return GroupTemplateResult(
          livingPlace: 'HEAVEN OF CORE SUPREME GODDESS $upperName',
          wish: '🙇‍♀️🙇‍♀️ Have Mercy on us Core Supreme Goddess $wishName 🙇‍♀️🙇‍♀️',
        );

      case 'Supreme Goddess':
        if (isMainOrNoneFamily) {
          return GroupTemplateResult(
            livingPlace: 'SANCTUM OF SUPREME GODDESS $upperName',
            wish: '🙇‍♀️🙇‍♀️ Long live Supreme Goddess $wishName 🙇‍♀️🙇‍♀️',
          );
        } else {
          return GroupTemplateResult(
            livingPlace:
                'SANCTUM OF SUPREME GODDESS $upperFamily GODDESS $upperName',
            wish: '🙇‍♀️🙇‍♀️ Long live Supreme $cleanFamily Goddess $wishName 🙇‍♀️🙇‍♀️',
          );
        }

      case 'Golden Blossom Goddess':
        return GroupTemplateResult(
          livingPlace: 'GOLDEN SANCTUM OF GOLDEN BLOSSOM GODDESS $upperName',
          wish: '🙇‍♀️🙇‍♀️ Long live Golden Blossom Goddess $wishName 🙇‍♀️🙇‍♀️',
        );

      case 'Goddess':
        if (isMainOrNoneFamily) {
          return GroupTemplateResult(
            livingPlace: 'TEMPLE OF GODDESS $upperName',
            wish: '🙇‍♀️🙇‍♀️ Goddess $wishName be praised 🙇‍♀️🙇‍♀️',
          );
        } else {
          return GroupTemplateResult(
            livingPlace: 'TEMPLE OF $upperFamily GODDESS $upperName',
            wish: '🙇‍♀️🙇‍♀️ $cleanFamily Goddess $wishName be praised 🙇‍♀️🙇‍♀️',
          );
        }

      case 'Demi Goddess':
        return GroupTemplateResult(
          livingPlace: 'SHRINE OF DEMI GODDESS $upperName',
          wish: '🙇‍♀️🙇‍♀️ Demi Goddess $wishName be praised 🙇‍♀️🙇‍♀️',
        );

      case 'Dark Angel':
        return GroupTemplateResult(
          livingPlace: 'DARK SHRINE OF DARK ANGEL $upperName',
          wish: '🙇‍♀️🙇‍♀️ Dark Angel $wishName be praised 🙇‍♀️🙇‍♀️',
        );

      case 'Queen':
        return GroupTemplateResult(
          livingPlace: 'FORTRESS OF QUEEN $upperName',
          wish: '🙇‍♀️🙇‍♀️ Hail Queen $wishName 🙇‍♀️🙇‍♀️',
        );

      case 'Elfwitch':
        if (isMainOrNoneFamily) {
          return GroupTemplateResult(
            livingPlace: 'SHRINE OF ELFWITCH $upperName',
            wish: '🙇‍♀️🙇‍♀️ Hail Elfwitch $wishName 🙇‍♀️🙇‍♀️',
          );
        } else {
          return GroupTemplateResult(
            livingPlace: 'SHRINE OF $upperFamily ELFWITCH $upperName',
            wish: '🙇‍♀️🙇‍♀️ Hail $cleanFamily Elfwitch $wishName 🙇‍♀️🙇‍♀️',
          );
        }

      case 'Mystique':
        if (isMainOrNoneFamily) {
          return GroupTemplateResult(
            livingPlace: 'SHRINE OF MYSTIQUE $upperName',
            wish: '🙇‍♀️🙇‍♀️ Hail Mystique $wishName 🙇‍♀️🙇‍♀️',
          );
        } else {
          return GroupTemplateResult(
            livingPlace: 'SHRINE OF $upperFamily MYSTIQUE $upperName',
            wish: '🙇‍♀️🙇‍♀️ Hail $cleanFamily Mystique $wishName 🙇‍♀️🙇‍♀️',
          );
        }

      case 'Enchantress':
        if (isMainOrNoneFamily) {
          return GroupTemplateResult(
            livingPlace: 'SHRINE OF ENCHANTRESS $upperName',
            wish: '🙇‍♀️🙇‍♀️ Hail Enchantress $wishName 🙇‍♀️🙇‍♀️',
          );
        } else {
          return GroupTemplateResult(
            livingPlace: 'SHRINE OF $upperFamily ENCHANTRESS $upperName',
            wish: '🙇‍♀️🙇‍♀️ Hail $cleanFamily Enchantress $wishName 🙇‍♀️🙇‍♀️',
          );
        }

      case 'First Born Princess':
        if (isMainOrNoneFamily) {
          return GroupTemplateResult(
            livingPlace: 'PALACE OF FIRST BORN PRINCESS $upperName',
            wish: '🙇‍♀️🙇‍♀️ Hail First Born Princess $wishName 🙇‍♀️🙇‍♀️',
          );
        } else {
          return GroupTemplateResult(
            livingPlace:
                'PALACE OF FIRST BORN $upperFamily PRINCESS $upperName',
            wish: '🙇‍♀️🙇‍♀️ Hail First Born Princess $wishName 🙇‍♀️🙇‍♀️',
          );
        }

      case 'Second Born Princess':
        if (isMainOrNoneFamily) {
          return GroupTemplateResult(
            livingPlace: 'PALACE OF SECOND BORN PRINCESS $upperName',
            wish: '🙇‍♀️🙇‍♀️ Hail Second Born Princess $wishName 🙇‍♀️🙇‍♀️',
          );
        } else {
          return GroupTemplateResult(
            livingPlace:
                'PALACE OF SECOND BORN $upperFamily PRINCESS $upperName',
            wish: '🙇‍♀️🙇‍♀️ Hail Second Born Princess $wishName 🙇‍♀️🙇‍♀️',
          );
        }

      case 'Third Born Princess':
        if (isMainOrNoneFamily) {
          return GroupTemplateResult(
            livingPlace: 'PALACE OF THIRD BORN PRINCESS $upperName',
            wish: '🙇‍♀️🙇‍♀️ Hail Third Born Princess $wishName 🙇‍♀️🙇‍♀️',
          );
        } else {
          return GroupTemplateResult(
            livingPlace:
                'PALACE OF THIRD BORN $upperFamily PRINCESS $upperName',
            wish: '🙇‍♀️🙇‍♀️ Hail Third Born Princess $wishName 🙇‍♀️🙇‍♀️',
          );
        }

      default:
        final upperPosition = position.toUpperCase();
        if (!isMainOrNoneFamily) {
          return GroupTemplateResult(
            livingPlace: 'SANCTUM OF $upperFamily $upperPosition $upperName',
            wish: '🙇‍♀️🙇‍♀️ Hail $cleanFamily $position $wishName 🙇‍♀️🙇‍♀️',
          );
        } else {
          return GroupTemplateResult(
            livingPlace: 'SANCTUM OF $upperPosition $upperName',
            wish: '🙇‍♀️🙇‍♀️ Hail $position $wishName 🙇‍♀️🙇‍♀️',
          );
        }
    }
  }
}
