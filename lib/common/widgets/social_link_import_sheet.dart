import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:worship_chat/common/utils/instagram_profile_downloader_service.dart';
import 'package:worship_chat/common/utils/social_media_link_extractor.dart';
import 'package:worship_chat/common/widgets/social_webview_extractor_sheet.dart';
import 'package:worship_chat/features/group/screens/instagram_profile_downloader_screen.dart';

typedef SocialLinkExtractorFn = Future<SocialLinkExtractionResult> Function(
  String url,
);

/// Modal bottom sheet / dialog for pasting any Instagram, X/Twitter, Reddit,
/// Pinterest, or web post URL, previewing extracted photos & videos, selecting
/// which slides to keep, and importing them via Cloudinary into a Group Gallery.
class SocialLinkImportSheet extends StatefulWidget {
  final Color accentColor;
  final String? groupName;
  final String? initialUrl;
  final SocialMediaLinkExtractor? extractor;
  final SocialLinkExtractorFn? extractOverride;
  final Future<void> Function(
    List<ExtractedMediaItem> selectedItems,
    String? caption,
  ) onImportConfirmed;

  const SocialLinkImportSheet({
    super.key,
    required this.accentColor,
    required this.onImportConfirmed,
    this.groupName,
    this.initialUrl,
    this.extractor,
    this.extractOverride,
  });

  static Future<void> show(
    BuildContext context, {
    required Color accentColor,
    required Future<void> Function(
      List<ExtractedMediaItem> selectedItems,
      String? caption,
    ) onImportConfirmed,
    String? groupName,
    String? initialUrl,
    SocialMediaLinkExtractor? extractor,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SocialLinkImportSheet(
        accentColor: accentColor,
        groupName: groupName,
        initialUrl: initialUrl,
        extractor: extractor,
        onImportConfirmed: onImportConfirmed,
      ),
    );
  }

  @override
  State<SocialLinkImportSheet> createState() => _SocialLinkImportSheetState();
}

class _SocialLinkImportSheetState extends State<SocialLinkImportSheet> {
  late final TextEditingController _urlController;
  late final SocialMediaLinkExtractor _extractor;
  SocialLinkExtractionResult? _result;
  final Set<String> _selectedIds = {};
  bool _isExtracting = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _extractor = widget.extractor ?? SocialMediaLinkExtractor();
    _urlController = TextEditingController(text: widget.initialUrl ?? '');
    if ((widget.initialUrl ?? '').trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _extract();
      });
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _pasteClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim() ?? '';
      if (!mounted || text.isEmpty) return;
      final url = SocialMediaLinkExtractor.extractFirstUrlFromText(text) ?? text;
      _urlController.text = url;
      setState(() {});
      if (SocialMediaLinkExtractor.extractFirstUrlFromText(url) != null) {
        await _extract();
      }
    } catch (_) {}
  }

  Future<void> _extract() async {
    final input = _urlController.text.trim();
    if (input.isEmpty || _isExtracting) return;
    FocusScope.of(context).unfocus();
    if (InstagramProfileDownloaderService.isInstagramProfileUrl(input)) {
      final username =
          InstagramProfileDownloaderService.normalizeUsername(input);
      setState(() {
        _isExtracting = false;
        _selectedIds.clear();
        _result = SocialLinkExtractionResult(
          sourceUrl: input,
          source: SocialMediaSource.instagram,
          errorMessage:
              'This looks like @$username profile page. Open Instagram Profile Downloader to browse and save full-quality photos & videos directly to your device.',
        );
      });
      return;
    }
    setState(() {
      _isExtracting = true;
      _result = null;
      _selectedIds.clear();
    });

    final res = await (widget.extractOverride != null
        ? widget.extractOverride!(input)
        : _extractor.extractFromUrl(input));
    if (!mounted) return;
    setState(() {
      _isExtracting = false;
      _result = res;
      _selectedIds
        ..clear()
        ..addAll(res.items.map((e) => e.id));
    });
  }

  Future<void> _openWebViewExtractor() async {
    final url = SocialMediaLinkExtractor.extractFirstUrlFromText(
          _urlController.text.trim(),
        ) ??
        _urlController.text.trim();
    if (url.isEmpty || !SocialWebExtractorScreen.isSupportedPlatform) return;

    final captured = await Navigator.of(context).push<List<ExtractedMediaItem>>(
      MaterialPageRoute(
        builder: (_) => SocialWebExtractorScreen(
          initialUrl: url,
          source: SocialMediaLinkExtractor.classifyUrl(url),
        ),
      ),
    );
    if (!mounted || captured == null || captured.isEmpty) return;

    setState(() {
      _result = SocialLinkExtractionResult(
        sourceUrl: url,
        source: SocialMediaLinkExtractor.classifyUrl(url),
        items: captured,
        caption: _result?.caption,
      );
      _selectedIds
        ..clear()
        ..addAll(captured.map((e) => e.id));
    });
  }

  Future<void> _confirmImport() async {
    final res = _result;
    if (res == null || _selectedIds.isEmpty || _isSubmitting) return;
    final selected =
        res.items.where((i) => _selectedIds.contains(i.id)).toList();
    if (selected.isEmpty) return;

    setState(() => _isSubmitting = true);
    Navigator.of(context).pop();
    await widget.onImportConfirmed(selected, res.caption);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final res = _result;
    final items = res?.items ?? const <ExtractedMediaItem>[];
    final selectedCount =
        items.where((i) => _selectedIds.contains(i.id)).length;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFF141122),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(18, 12, 18, bottomInset + 18),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: widget.accentColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.add_link_rounded,
                    color: widget.accentColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Import from Social / Web Link',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        widget.groupName != null
                            ? 'Extract photos/videos via Cloudinary to ${widget.groupName}'
                            : 'Instagram, X / Twitter, Reddit, Pinterest or direct links',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.grey[400], fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _urlController,
                    style: const TextStyle(color: Colors.white, fontSize: 13.5),
                    decoration: InputDecoration(
                      hintText: 'Paste Instagram, X, or image URL...',
                      hintStyle: TextStyle(color: Colors.grey[500], fontSize: 13),
                      filled: true,
                      fillColor: const Color(0xFF0A0912),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: widget.accentColor),
                      ),
                      suffixIcon: IconButton(
                        tooltip: 'Paste link',
                        icon: Icon(
                          Icons.content_paste_rounded,
                          size: 18,
                          color: widget.accentColor,
                        ),
                        onPressed: _pasteClipboard,
                      ),
                    ),
                    onSubmitted: (_) => _extract(),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _isExtracting ? null : _extract,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: widget.accentColor,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isExtracting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.black,
                          ),
                        )
                      : const Text(
                          'Extract',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                ),
              ],
            ),
            if (_isExtracting) ...[
              const SizedBox(height: 18),
              Center(
                child: Column(
                  children: [
                    CircularProgressIndicator(color: widget.accentColor),
                    const SizedBox(height: 10),
                    Text(
                      'Extracting photos & videos from post...',
                      style: TextStyle(color: Colors.grey[300], fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ] else if (res != null && !res.hasMedia) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF1F1A2C),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.orangeAccent.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      res.errorMessage ??
                          'Could not extract media automatically.',
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                    ),
                    if (InstagramProfileDownloaderService.isInstagramProfileUrl(
                      _urlController.text,
                    )) ...[
                      const SizedBox(height: 10),
                      ElevatedButton.icon(
                        onPressed: () {
                          final url = _urlController.text.trim();
                          Navigator.of(context).pop();
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => InstagramProfileDownloaderScreen(
                                initialUsernameOrUrl: url,
                              ),
                            ),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFE1306C),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(
                          Icons.download_for_offline_rounded,
                          size: 16,
                        ),
                        label: const Text('Open Instagram Profile Downloader'),
                      ),
                    ] else if (res.requiresLoginOrWebView &&
                        SocialWebExtractorScreen.isSupportedPlatform) ...[
                      const SizedBox(height: 10),
                      ElevatedButton.icon(
                        onPressed: _openWebViewExtractor,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFE1306C),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(Icons.open_in_browser_rounded, size: 16),
                        label: const Text('Open Built-in Instagram Viewer'),
                      ),
                    ],
                  ],
                ),
              ),
            ] else if (res != null && items.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    '${items.length} media found (${res.source.displayName})',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        if (selectedCount == items.length) {
                          _selectedIds.clear();
                        } else {
                          _selectedIds.addAll(items.map((e) => e.id));
                        }
                      });
                    },
                    child: Text(
                      selectedCount == items.length
                          ? 'Deselect All'
                          : 'Select All',
                      style: TextStyle(color: widget.accentColor, fontSize: 12),
                    ),
                  ),
                ],
              ),
              Flexible(
                child: GridView.builder(
                  shrinkWrap: true,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                    childAspectRatio: 0.85,
                  ),
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final item = items[i];
                    final selected = _selectedIds.contains(item.id);
                    final thumb = item.thumbnailUrl ?? item.url;
                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          if (selected) {
                            _selectedIds.remove(item.id);
                          } else {
                            _selectedIds.add(item.id);
                          }
                        });
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? widget.accentColor
                                : Colors.white.withValues(alpha: 0.14),
                            width: selected ? 2.2 : 1,
                          ),
                          color: const Color(0xFF0A0912),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (thumb.isNotEmpty)
                                Image.network(
                                  thumb,
                                  fit: BoxFit.cover,
                                  headers: item.headers,
                                  errorBuilder: (_, _, _) => Center(
                                    child: Icon(
                                      item.isVideo
                                          ? Icons.videocam_rounded
                                          : Icons.image_rounded,
                                      color: Colors.white38,
                                    ),
                                  ),
                                ),
                              Positioned(
                                top: 6,
                                right: 6,
                                child: Container(
                                  width: 22,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? widget.accentColor
                                        : Colors.black54,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white70),
                                  ),
                                  child: selected
                                      ? const Icon(
                                          Icons.check_rounded,
                                          size: 14,
                                          color: Colors.black,
                                        )
                                      : null,
                                ),
                              ),
                              Positioned(
                                left: 6,
                                bottom: 6,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.72),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    item.displayResolution,
                                    style: const TextStyle(
                                      color: Color(0xFFFFD700),
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: selectedCount == 0 || _isSubmitting
                    ? null
                    : _confirmImport,
                style: ElevatedButton.styleFrom(
                  backgroundColor: widget.accentColor,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.cloud_upload_rounded, size: 19),
                label: Text(
                  'Upload $selectedCount Item${selectedCount == 1 ? '' : 's'} to Gallery via Cloudinary',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
