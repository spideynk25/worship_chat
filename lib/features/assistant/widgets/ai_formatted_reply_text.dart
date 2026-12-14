import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/services/ai_reply_formatter.dart';

/// Renders cleaned, richly highlighted AI answers with headings, lists,
/// inline code/keyword highlights, callout quotes, links, and code blocks.
class AiFormattedReplyText extends StatefulWidget {
  final String text;
  final AiCharacterProfile profile;
  final bool isError;
  final bool cleanEmotes;

  const AiFormattedReplyText({
    super.key,
    required this.text,
    required this.profile,
    this.isError = false,
    this.cleanEmotes = true,
  });

  @override
  State<AiFormattedReplyText> createState() => _AiFormattedReplyTextState();
}

class _AiFormattedReplyTextState extends State<AiFormattedReplyText> {
  final List<TapGestureRecognizer> _recognizers = [];

  void _clearRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  void didUpdateWidget(covariant AiFormattedReplyText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text ||
        oldWidget.isError != widget.isError ||
        oldWidget.cleanEmotes != widget.cleanEmotes) {
      _clearRecognizers();
    }
  }

  @override
  void dispose() {
    _clearRecognizers();
    super.dispose();
  }

  Color get _bodyColor => widget.isError
      ? const Color(0xFFFFC1C1)
      : Colors.white.withValues(alpha: 0.94);

  Color get _highlightColor => widget.isError
      ? const Color(0xFFFFE5E5)
      : Color.lerp(Colors.white, widget.profile.softColor, 0.48)!;

  TextStyle get _baseStyle => TextStyle(
        color: _bodyColor,
        fontSize: 14.2,
        height: 1.5,
      );

  List<InlineSpan> _buildInlineSpans(
    String line, {
    required TextStyle baseStyle,
    bool highlightKeyLabels = true,
  }) {
    final tokens = AiReplyFormatter.parseInlineTokens(
      line,
      highlightLeadingKeyLabel: highlightKeyLabels,
    );
    if (tokens.isEmpty) {
      return [TextSpan(text: line, style: baseStyle)];
    }

    return tokens.map<InlineSpan>((token) {
      switch (token.kind) {
        case AiInlineTokenKind.plain:
          return TextSpan(text: token.text, style: baseStyle);

        case AiInlineTokenKind.bold:
          return TextSpan(
            text: token.text,
            style: baseStyle.copyWith(
              color: _highlightColor,
              fontWeight: FontWeight.w700,
            ),
          );

        case AiInlineTokenKind.italic:
          return TextSpan(
            text: token.text,
            style: baseStyle.copyWith(
              fontStyle: FontStyle.italic,
              color: Colors.white.withValues(alpha: 0.72),
            ),
          );

        case AiInlineTokenKind.boldItalic:
          return TextSpan(
            text: token.text,
            style: baseStyle.copyWith(
              color: _highlightColor,
              fontWeight: FontWeight.w700,
              fontStyle: FontStyle.italic,
            ),
          );

        case AiInlineTokenKind.code:
          return WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: widget.profile.primaryColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: widget.profile.primaryColor.withValues(alpha: 0.36),
                  width: 0.8,
                ),
              ),
              child: Text(
                token.text,
                style: TextStyle(
                  color: widget.profile.softColor,
                  fontSize: 12.6,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'monospace',
                  height: 1.25,
                ),
              ),
            ),
          );

        case AiInlineTokenKind.badge:
          return WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              margin: const EdgeInsets.only(right: 3),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: widget.profile.thinkingColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: widget.profile.thinkingColor.withValues(alpha: 0.38),
                  width: 0.8,
                ),
              ),
              child: Text(
                token.text.startsWith('[') && token.text.endsWith(']')
                    ? token.text.substring(1, token.text.length - 1)
                    : token.text,
                style: TextStyle(
                  color: widget.profile.thinkingColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
            ),
          );

        case AiInlineTokenKind.link:
          final uri = Uri.tryParse(token.url ?? '');
          TapGestureRecognizer? recognizer;
          if (uri != null) {
            recognizer = TapGestureRecognizer()
              ..onTap = () {
                launchUrl(uri, mode: LaunchMode.externalApplication);
              };
            _recognizers.add(recognizer);
          }
          return TextSpan(
            text: token.text,
            recognizer: recognizer,
            style: baseStyle.copyWith(
              color: const Color(0xFF7DD3FC),
              decoration: TextDecoration.underline,
              decorationColor: const Color(0xFF7DD3FC).withValues(alpha: 0.7),
              fontWeight: FontWeight.w600,
            ),
          );
      }
    }).toList(growable: false);
  }

  Widget _buildHeading(AiReplyBlock block) {
    final fontSize = block.level == 1
        ? 16.0
        : block.level == 2
            ? 15.2
            : 14.5;
    final style = _baseStyle.copyWith(
      fontSize: fontSize,
      fontWeight: FontWeight.w800,
      color: _highlightColor,
      height: 1.35,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 3.5,
          height: fontSize + 2,
          decoration: BoxDecoration(
            color: widget.profile.primaryColor,
            borderRadius: BorderRadius.circular(2),
            boxShadow: [
              BoxShadow(
                color: widget.profile.primaryColor.withValues(alpha: 0.45),
                blurRadius: 6,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SelectableText.rich(
            TextSpan(
              children: _buildInlineSpans(
                block.text,
                baseStyle: style,
                highlightKeyLabels: false,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBulletItem(AiReplyBlock block) {
    return Padding(
      padding: EdgeInsets.only(left: block.indentLevel * 14.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8.5, right: 9, left: 2),
            child: Container(
              width: block.indentLevel > 0 ? 4.5 : 5.5,
              height: block.indentLevel > 0 ? 4.5 : 5.5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: block.indentLevel > 0
                    ? widget.profile.softColor.withValues(alpha: 0.85)
                    : widget.profile.primaryColor,
              ),
            ),
          ),
          Expanded(
            child: SelectableText.rich(
              TextSpan(
                children: _buildInlineSpans(block.text, baseStyle: _baseStyle),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNumberedItem(AiReplyBlock block) {
    return Padding(
      padding: EdgeInsets.only(left: block.indentLevel * 14.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2.5, right: 8),
            child: Container(
              constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: widget.profile.primaryColor.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: widget.profile.primaryColor.withValues(alpha: 0.4),
                  width: 0.8,
                ),
              ),
              child: Text(
                block.label ?? '1',
                style: TextStyle(
                  color: widget.profile.softColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          Expanded(
            child: SelectableText.rich(
              TextSpan(
                children: _buildInlineSpans(block.text, baseStyle: _baseStyle),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBlockquote(AiReplyBlock block) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      decoration: BoxDecoration(
        color: widget.profile.primaryColor.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(10),
        border: Border(
          left: BorderSide(
            color: widget.profile.primaryColor,
            width: 3,
          ),
        ),
      ),
      child: SelectableText.rich(
        TextSpan(
          children: _buildInlineSpans(
            block.text,
            baseStyle: _baseStyle.copyWith(
              color: Colors.white.withValues(alpha: 0.96),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCodeBlock(AiReplyBlock block) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF0B0915),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: widget.profile.primaryColor.withValues(alpha: 0.25),
          width: 0.9,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.04),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(10),
              ),
            ),
            child: Row(
              children: [
                Text(
                  (block.label ?? 'code').toUpperCase(),
                  style: TextStyle(
                    color: widget.profile.softColor.withValues(alpha: 0.85),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                const Spacer(),
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => Clipboard.setData(ClipboardData(text: block.text)),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Icon(
                      Icons.content_copy_rounded,
                      size: 12.5,
                      color: Colors.white60,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(10),
            child: SelectableText(
              block.text,
              style: const TextStyle(
                color: Color(0xFFE2E8F0),
                fontSize: 12.5,
                fontFamily: 'monospace',
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _clearRecognizers();

    final blocks = AiReplyFormatter.parseBlocks(
      widget.text,
      clean: widget.cleanEmotes && !widget.isError,
    );
    if (blocks.isEmpty) {
      return const SizedBox.shrink();
    }

    if (blocks.length == 1 && blocks.first.kind == AiReplyBlockKind.paragraph) {
      return SelectableText.rich(
        TextSpan(
          children: _buildInlineSpans(
            blocks.first.text,
            baseStyle: _baseStyle,
          ),
        ),
      );
    }

    final children = <Widget>[];
    for (var i = 0; i < blocks.length; i++) {
      final block = blocks[i];
      if (i > 0) {
        final tightListGap =
            (blocks[i - 1].kind == AiReplyBlockKind.bulletItem &&
                    block.kind == AiReplyBlockKind.bulletItem) ||
                (blocks[i - 1].kind == AiReplyBlockKind.numberedItem &&
                    block.kind == AiReplyBlockKind.numberedItem);
        children.add(SizedBox(height: tightListGap ? 5 : 9));
      }

      switch (block.kind) {
        case AiReplyBlockKind.heading:
          children.add(_buildHeading(block));
          break;
        case AiReplyBlockKind.bulletItem:
          children.add(_buildBulletItem(block));
          break;
        case AiReplyBlockKind.numberedItem:
          children.add(_buildNumberedItem(block));
          break;
        case AiReplyBlockKind.blockquote:
          children.add(_buildBlockquote(block));
          break;
        case AiReplyBlockKind.codeBlock:
          children.add(_buildCodeBlock(block));
          break;
        case AiReplyBlockKind.divider:
          children.add(
            Container(
              height: 1,
              margin: const EdgeInsets.symmetric(vertical: 2),
              color: Colors.white.withValues(alpha: 0.10),
            ),
          );
          break;
        case AiReplyBlockKind.paragraph:
          children.add(
            SelectableText.rich(
              TextSpan(
                children: _buildInlineSpans(
                  block.text,
                  baseStyle: _baseStyle,
                ),
              ),
            ),
          );
          break;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }
}
