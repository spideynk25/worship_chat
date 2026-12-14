enum AiReplyBlockKind {
  heading,
  paragraph,
  bulletItem,
  numberedItem,
  blockquote,
  codeBlock,
  divider,
}

class AiReplyBlock {
  final AiReplyBlockKind kind;
  final String text;
  final int level;
  final int indentLevel;
  final String? label;

  const AiReplyBlock({
    required this.kind,
    this.text = '',
    this.level = 1,
    this.indentLevel = 0,
    this.label,
  });
}

enum AiInlineTokenKind {
  plain,
  bold,
  italic,
  boldItalic,
  code,
  link,
  badge,
}

class AiInlineToken {
  final AiInlineTokenKind kind;
  final String text;
  final String? url;

  const AiInlineToken({
    required this.kind,
    required this.text,
    this.url,
  });
}

/// Cleans written emotions / stage directions out of AI replies and parses
/// lightweight structured markdown for highlighted visual rendering.
class AiReplyFormatter {
  AiReplyFormatter._();

  static final RegExp _thinkBlockPattern = RegExp(
    r'<think>[\s\S]*?</think>',
    caseSensitive: false,
  );
  static final RegExp _danglingThinkPattern = RegExp(
    r'<think>[\s\S]*$',
    caseSensitive: false,
  );
  static final RegExp _metaTagPattern = RegExp(
    r'\[(?:mood|emotion|expression|tone|feeling|action_state|status)\s*:\s*[^\]\n]{1,60}\]',
    caseSensitive: false,
  );
  static final RegExp _fencedCodePattern = RegExp(
    r'```([a-zA-Z0-9_-]*)[ \t]*\n?([\s\S]*?)```',
  );
  static final RegExp _inlineCodePattern = RegExp(r'`([^`\n]+)`');
  static final RegExp _singleAsteriskPattern = RegExp(
    r'(?<!\*)\*([^*\n]{1,100})\*(?!\*)',
  );
  static final RegExp _underscoreWrapPattern = RegExp(
    r'(?<![\w])_([^_\n]{1,100})_(?![\w])',
  );
  static final RegExp _parenWrapPattern = RegExp(r'\(([^()\n]{1,100})\)');
  static final RegExp _bracketWrapPattern = RegExp(r'\[([^\]\n]{1,80})\]');
  static final RegExp _hesitationPrefixPattern = RegExp(
    r'^(?:um+|uh+|erm+|hmm+)[,.!\s]+',
    caseSensitive: false,
  );

  // Verbs, expressions, and adverbs that describe roleplay/emotional stage
  // cues when wrapped inside *...*, (...), [...], or _..._.
  static final RegExp _emoteContentPattern = RegExp(
    r'\b('
    r'smiles?|smiled|smiling|grins?|grinned|grinning|blush(?:es|ed|ing)?|'
    r'sighs?|sighed|sighing|laughs?|laughed|laughing|giggles?|giggled|giggling|'
    r'chuckles?|chuckled|chuckling|smirks?|smirked|smirking|winks?|winked|winking|'
    r'nods?|nodded|nodding|fidgets?|fidgeted|fidgeting|shrugs?|shrugged|shrugging|'
    r'gasps?|gasped|gasping|whispers?|whispered|whispering|murmurs?|murmured|'
    r'stammers?|stammered|stammering|hesitates?|hesitated|hesitating|'
    r'pouts?|pouted|pouting|sobs?|sobbing|cries|crying|tears up|'
    r'yawns?|yawned|stretches?|ponders?|pondered|hums?|hummed|humming|'
    r'beams?|beamed|beaming|shivers?|trembles?|trembling|waves?|waving|'
    r'bows?|bowed|bowing|hugs?|hugged|pats?|patted|frowns?|frowned|flinches?|'
    r'sweats?|sweating|sweatdrop|'
    r'tilts?\s+(?:my\s+|her\s+|his\s+)?head|shakes?\s+(?:my\s+|her\s+|his\s+)?head|'
    r'looks?\s+(?:away|down|up|aside|shyly|nervously|warmly|softly|happily|sadly|excitedly|thoughtfully|earnestly)|'
    r'leans?\s+(?:in|forward|back|closer)|steps?\s+(?:closer|back|forward)|'
    r'taps?\s+chin|clasps?\s+hands|crosses?\s+arms|clears?\s+throat|takes?\s+a\s+deep\s+breath|'
    r'eyes\s+(?:widen|sparkle|shine|narrow|light\s+up|gleam|soften)|'
    r'cheeks?\s+(?:flush|redden|heat\s+up|burn|warm)|'
    r'heart\s+(?:races|pounds|skips|flutters)|'
    r'voice\s+(?:softens|trembles|quivers)|'
    r'smilingly|nervously|shyly|softly|warmly|happily|sadly|excitedly|playfully|'
    r'bashfully|sheepishly|eagerly|thoughtfully|devotedly|calmly|gently|quietly|'
    r'cheerfully|affectionately|teasingly|wistfully|earnestly|anxiously|awkwardly|'
    r'flustered|embarrassed|excited|nervous|cheerful|playful|bashful|affectionate|'
    r'thinking|happy|sad|angry|concerned'
    r')\b',
    caseSensitive: false,
  );

  static final RegExp _preservedBracketPattern = RegExp(
    r'^(?:pinned|unread|✓|\s*|sent image.*)$',
    caseSensitive: false,
  );

  /// Returns `true` when [inner] inside `*...*`, `(...)`, or `[...]` reads
  /// as an emotional expression or stage action rather than informational prose.
  static bool isEmotionOrStageCue(String inner) {
    final trimmed = inner.trim();
    if (trimmed.isEmpty) return false;
    // Preserve factual metadata tags like "(256 photos)" or dates/time counts.
    if (RegExp(r'\d').hasMatch(trimmed)) return false;
    return _emoteContentPattern.hasMatch(trimmed);
  }

  /// Strips leaked thinking traces, mood tags, and written emotion/stage cues
  /// while keeping answers and clean markdown formatting intact.
  static String cleanReply(String rawText) {
    if (rawText.trim().isEmpty) return '';

    final protected = <String>[];
    String stash(String value) {
      final idx = protected.length;
      protected.add(value);
      return '\u0000P$idx\u0000';
    }

    var text = rawText
        .replaceAll(_thinkBlockPattern, '')
        .replaceAll(_danglingThinkPattern, '')
        .replaceAll(_metaTagPattern, '');

    // Protect fenced & inline code blocks from stage-direction cleanup.
    text = text.replaceAllMapped(_fencedCodePattern, (m) => stash(m.group(0)!));
    text = text.replaceAllMapped(_inlineCodePattern, (m) => stash(m.group(0)!));

    String stripIfEmote(Match m, {bool checkPreservedBracket = false}) {
      final inner = m.group(1) ?? '';
      if (checkPreservedBracket && _preservedBracketPattern.hasMatch(inner.trim())) {
        return m.group(0)!;
      }
      if (!isEmotionOrStageCue(inner)) {
        return m.group(0)!;
      }
      return '';
    }

    // Do not treat line-start Markdown bullets ("* Item") as paired *...* cues.
    text = text.replaceAllMapped(_singleAsteriskPattern, (m) {
      final start = m.start;
      final atLineStart = start == 0 || text[start - 1] == '\n';
      final afterOpen = (m.group(1) ?? '');
      if (atLineStart && afterOpen.startsWith(' ')) return m.group(0)!;
      return stripIfEmote(m);
    });
    text = text.replaceAllMapped(
      _underscoreWrapPattern,
      (m) => stripIfEmote(m),
    );
    text = text.replaceAllMapped(
      _parenWrapPattern,
      (m) => stripIfEmote(m),
    );
    text = text.replaceAllMapped(
      _bracketWrapPattern,
      (m) => stripIfEmote(m, checkPreservedBracket: true),
    );

    // Clean line-by-line punctuation leftovers without collapsing newlines.
    final cleanedLines = <String>[];
    for (var line in text.split('\n')) {
      final indentMatch = RegExp(r'^([ \t]*)').firstMatch(line);
      final indent = indentMatch?.group(1) ?? '';
      var body = line.substring(indent.length);
      final beforeStartTrim = body;
      body = body
          .replaceAll(RegExp(r' {2,}'), ' ')
          .replaceAllMapped(
            RegExp(r' +([,.!?;:])'),
            (m) => m.group(1)!,
          )
          .trimRight();
      if (cleanedLines.isEmpty || cleanedLines.last.isEmpty) {
        final withoutHesitation = body.replaceFirst(_hesitationPrefixPattern, '');
        if (withoutHesitation != body && withoutHesitation.isNotEmpty) {
          body = withoutHesitation[0].toUpperCase() +
              withoutHesitation.substring(1);
        }
      }
      body = body.replaceFirst(RegExp(r'^[,;:\s]+(?=[A-Za-z0-9#>*`\-])'), '');
      if (beforeStartTrim.startsWith(' ') &&
          body.isNotEmpty &&
          RegExp(r'^[a-z]').hasMatch(body) &&
          (cleanedLines.isEmpty || cleanedLines.last.isEmpty)) {
        body = body[0].toUpperCase() + body.substring(1);
      }
      cleanedLines.add('$indent$body'.trimRight());
    }

    text = cleanedLines
        .join('\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();

    for (var i = 0; i < protected.length; i++) {
      text = text.replaceAll('\u0000P$i\u0000', protected[i]);
    }
    return text.trim();
  }

  /// Produces clean, readable plain text for clipboard copy without raw markdown.
  static String toPlainCopyText(String rawText) {
    var text = cleanReply(rawText);
    text = text
        .replaceAllMapped(_fencedCodePattern, (m) => (m.group(2) ?? '').trim())
        .replaceAll(RegExp(r'^#{1,6}\s+', multiLine: true), '')
        .replaceAll(RegExp(r'^>\s?', multiLine: true), '')
        .replaceAllMapped(
          RegExp(r'\[([^\]\n]+)\]\((https?://[^\s)]+)\)'),
          (m) => '${m.group(1)} (${m.group(2)})',
        )
        .replaceAllMapped(
          RegExp(r'\*\*\*([^\n*]+)\*\*\*'),
          (m) => m.group(1) ?? '',
        )
        .replaceAllMapped(
          RegExp(r'\*\*([^\n*]+)\*\*'),
          (m) => m.group(1) ?? '',
        )
        .replaceAllMapped(
          RegExp(r'`([^`\n]+)`'),
          (m) => m.group(1) ?? '',
        )
        .replaceAllMapped(
          RegExp(r'(?<!\*)\*([^*\n]+)\*(?!\*)'),
          (m) => m.group(1) ?? '',
        )
        .replaceAllMapped(
          RegExp(r'(?<!\w)_([^_\n]+)_(?!\w)'),
          (m) => m.group(1) ?? '',
        )
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    return text;
  }

  /// Splits cleaned markdown text into structured blocks for rendering.
  static List<AiReplyBlock> parseBlocks(
    String rawText, {
    bool clean = true,
  }) {
    final source = clean ? cleanReply(rawText) : rawText.trim();
    if (source.isEmpty) return const [];

    final blocks = <AiReplyBlock>[];
    final lines = source.split('\n');
    final paragraphBuffer = <String>[];

    void flushParagraph() {
      if (paragraphBuffer.isEmpty) return;
      final joined = paragraphBuffer.join('\n').trim();
      paragraphBuffer.clear();
      if (joined.isNotEmpty) {
        blocks.add(AiReplyBlock(kind: AiReplyBlockKind.paragraph, text: joined));
      }
    }

    var inCode = false;
    var codeLang = '';
    final codeBuffer = <String>[];

    for (final rawLine in lines) {
      final trimmed = rawLine.trim();

      if (trimmed.startsWith('```')) {
        if (!inCode) {
          flushParagraph();
          inCode = true;
          codeLang = trimmed.substring(3).trim();
          codeBuffer.clear();
        } else {
          blocks.add(
            AiReplyBlock(
              kind: AiReplyBlockKind.codeBlock,
              label: codeLang.isEmpty ? null : codeLang,
              text: codeBuffer.join('\n'),
            ),
          );
          inCode = false;
          codeLang = '';
          codeBuffer.clear();
        }
        continue;
      }

      if (inCode) {
        codeBuffer.add(rawLine);
        continue;
      }

      if (trimmed.isEmpty) {
        flushParagraph();
        continue;
      }

      if (RegExp(r'^(?:[-*_]){3,}$').hasMatch(trimmed)) {
        flushParagraph();
        blocks.add(const AiReplyBlock(kind: AiReplyBlockKind.divider));
        continue;
      }

      final headingMatch = RegExp(r'^(#{1,4})\s+(.+)$').firstMatch(trimmed);
      if (headingMatch != null) {
        flushParagraph();
        blocks.add(
          AiReplyBlock(
            kind: AiReplyBlockKind.heading,
            level: headingMatch.group(1)!.length,
            text: headingMatch.group(2)!.trim(),
          ),
        );
        continue;
      }

      final quoteMatch = RegExp(r'^>\s?(.*)$').firstMatch(trimmed);
      if (quoteMatch != null) {
        flushParagraph();
        final quoteText = quoteMatch.group(1)!.trim();
        if (blocks.isNotEmpty &&
            blocks.last.kind == AiReplyBlockKind.blockquote) {
          final prev = blocks.removeLast();
          blocks.add(
            AiReplyBlock(
              kind: AiReplyBlockKind.blockquote,
              text: prev.text.isEmpty ? quoteText : '${prev.text}\n$quoteText',
            ),
          );
        } else {
          blocks.add(
            AiReplyBlock(kind: AiReplyBlockKind.blockquote, text: quoteText),
          );
        }
        continue;
      }

      final leadingSpaces = rawLine.length - rawLine.trimLeft().length;
      final indentLevel = leadingSpaces >= 2 ? 1 : 0;

      final bulletMatch = RegExp(r'^[-*•]\s+(.+)$').firstMatch(trimmed);
      if (bulletMatch != null) {
        flushParagraph();
        blocks.add(
          AiReplyBlock(
            kind: AiReplyBlockKind.bulletItem,
            text: bulletMatch.group(1)!.trim(),
            indentLevel: indentLevel,
          ),
        );
        continue;
      }

      final numberMatch =
          RegExp(r'^(\d{1,3})[.)]\s+(.+)$').firstMatch(trimmed);
      if (numberMatch != null) {
        flushParagraph();
        blocks.add(
          AiReplyBlock(
            kind: AiReplyBlockKind.numberedItem,
            label: numberMatch.group(1),
            text: numberMatch.group(2)!.trim(),
            indentLevel: indentLevel,
          ),
        );
        continue;
      }

      paragraphBuffer.add(rawLine.trimRight());
    }

    if (inCode && codeBuffer.isNotEmpty) {
      blocks.add(
        AiReplyBlock(
          kind: AiReplyBlockKind.codeBlock,
          label: codeLang.isEmpty ? null : codeLang,
          text: codeBuffer.join('\n'),
        ),
      );
    }
    flushParagraph();

    return blocks;
  }

  static final RegExp _inlinePattern = RegExp(
    r'\*\*\*([^\n*]+?)\*\*\*'
    r'|\*\*([^\n*]+?)\*\*'
    r'|`([^`\n]+?)`'
    r'|\[([^\]\n]+?)\]\((https?://[^\s)]+?)\)'
    r'|(?<!\*)\*([^*\n]+?)\*(?!\*)'
    r'|(?<![\w])_([^_\n]+?)_(?![\w])'
    r'|(\[(?:Pinned|unread)\])',
  );

  /// Tokenizes inline spans (`**bold**`, `*italic*`, `` `code` ``, `[link](url)`, `[Pinned]`).
  static List<AiInlineToken> parseInlineTokens(
    String line, {
    bool highlightLeadingKeyLabel = true,
  }) {
    if (line.isEmpty) return const [];

    // Highlight leading "Key Label: value" on plain structured lines when no
    // explicit markdown wrapper starts the label.
    if (highlightLeadingKeyLabel &&
        !line.startsWith('**') &&
        !line.startsWith('`') &&
        !line.startsWith('http')) {
      final kvMatch =
          RegExp(r'^([A-Za-z0-9 /&\-]{2,34}:)(\s+.*)$').firstMatch(line);
      if (kvMatch != null) {
        final keyLabel = kvMatch.group(1)!;
        final rest = kvMatch.group(2)!;
        return [
          AiInlineToken(kind: AiInlineTokenKind.bold, text: keyLabel),
          ...parseInlineTokens(rest, highlightLeadingKeyLabel: false),
        ];
      }
    }

    final tokens = <AiInlineToken>[];
    var cursor = 0;

    for (final match in _inlinePattern.allMatches(line)) {
      if (match.start > cursor) {
        tokens.add(
          AiInlineToken(
            kind: AiInlineTokenKind.plain,
            text: line.substring(cursor, match.start),
          ),
        );
      }

      if (match.group(1) != null) {
        tokens.add(
          AiInlineToken(
            kind: AiInlineTokenKind.boldItalic,
            text: match.group(1)!,
          ),
        );
      } else if (match.group(2) != null) {
        tokens.add(
          AiInlineToken(kind: AiInlineTokenKind.bold, text: match.group(2)!),
        );
      } else if (match.group(3) != null) {
        tokens.add(
          AiInlineToken(kind: AiInlineTokenKind.code, text: match.group(3)!),
        );
      } else if (match.group(4) != null && match.group(5) != null) {
        tokens.add(
          AiInlineToken(
            kind: AiInlineTokenKind.link,
            text: match.group(4)!,
            url: match.group(5),
          ),
        );
      } else if (match.group(6) != null) {
        tokens.add(
          AiInlineToken(
            kind: AiInlineTokenKind.italic,
            text: match.group(6)!,
          ),
        );
      } else if (match.group(7) != null) {
        tokens.add(
          AiInlineToken(
            kind: AiInlineTokenKind.italic,
            text: match.group(7)!,
          ),
        );
      } else if (match.group(8) != null) {
        tokens.add(
          AiInlineToken(
            kind: AiInlineTokenKind.badge,
            text: match.group(8)!,
          ),
        );
      }
      cursor = match.end;
    }

    if (cursor < line.length) {
      tokens.add(
        AiInlineToken(
          kind: AiInlineTokenKind.plain,
          text: line.substring(cursor),
        ),
      );
    }
    return tokens;
  }
}
