import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';

/// Returns `true` when running on an Apple platform (`macOS` / `iOS`) so
/// keyboard shortcuts prefer `Cmd` (`meta`) over `Ctrl`.
bool isAppleDesktopPlatform() {
  final platform = AppCapabilities.current.platform;
  return platform == TargetPlatform.macOS || platform == TargetPlatform.iOS;
}

/// Returns `true` when an editable text input currently holds focus so
/// single-key viewer shortcuts do not interfere with typing.
bool isEditableTextFocused() {
  final focusCtx = FocusManager.instance.primaryFocus?.context;
  if (focusCtx == null) return false;
  if (focusCtx.widget is EditableText) return true;
  return focusCtx.findAncestorWidgetOfExactType<EditableText>() != null;
}

/// Describes a keyboard shortcut displayed in the desktop shortcuts help dialog.
class DesktopShortcutEntry {
  final String keys;
  final String description;

  const DesktopShortcutEntry({
    required this.keys,
    required this.description,
  });
}

/// Wraps any desktop media viewer, gallery grid, or slideshow with consistent
/// keyboard shortcuts (`ArrowLeft`/`ArrowRight`, `Space`, `F`, `Cmd/Ctrl+B`,
/// `S`, `G`, `W`, `Delete`/`Backspace`, `Escape`, `F1`/`?`).
class DesktopMediaViewerShortcuts extends StatefulWidget {
  final Widget child;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onPlayPause;
  final VoidCallback? onToggleFullscreen;
  final VoidCallback? onBookmark;
  final VoidCallback? onSlideshow;
  final VoidCallback? onGoogleLens;
  final VoidCallback? onWallpaper;
  final VoidCallback? onDelete;
  final VoidCallback? onEscape;
  final VoidCallback? onReload;
  final VoidCallback? onSelectAll;
  final VoidCallback? onPaste;
  final List<DesktopShortcutEntry> helpEntries;
  final Color accentColor;
  final bool enabled;
  final bool autofocus;

  const DesktopMediaViewerShortcuts({
    super.key,
    required this.child,
    this.onPrevious,
    this.onNext,
    this.onPlayPause,
    this.onToggleFullscreen,
    this.onBookmark,
    this.onSlideshow,
    this.onGoogleLens,
    this.onWallpaper,
    this.onDelete,
    this.onEscape,
    this.onReload,
    this.onSelectAll,
    this.onPaste,
    this.helpEntries = const [],
    this.accentColor = const Color(0xFFFF4081),
    this.enabled = true,
    this.autofocus = true,
  });

  static List<DesktopShortcutEntry> defaultMediaViewerHelp({
    required bool isApple,
    bool hasSlideshow = true,
    bool hasPlayPause = false,
    bool hasFullscreen = true,
    bool hasBookmark = true,
    bool hasLens = true,
    bool hasWallpaper = true,
    bool hasDelete = true,
  }) {
    final mod = isApple ? 'Cmd' : 'Ctrl';
    return [
      const DesktopShortcutEntry(
        keys: 'Left / Right',
        description: 'Previous or next item',
      ),
      if (hasPlayPause)
        const DesktopShortcutEntry(
          keys: 'Space',
          description: 'Play / Pause',
        ),
      if (hasFullscreen)
        const DesktopShortcutEntry(
          keys: 'F',
          description: 'Toggle overlay / fullscreen controls',
        ),
      if (hasBookmark)
        DesktopShortcutEntry(
          keys: '$mod+B or B',
          description: 'Bookmark / Save to collection',
        ),
      if (hasSlideshow)
        const DesktopShortcutEntry(
          keys: 'S',
          description: 'Start slideshow',
        ),
      if (hasLens)
        const DesktopShortcutEntry(
          keys: 'G',
          description: 'Search with Google Lens',
        ),
      if (hasWallpaper)
        const DesktopShortcutEntry(
          keys: 'W',
          description: 'Wallpaper options',
        ),
      if (hasDelete)
        const DesktopShortcutEntry(
          keys: 'Delete / Backspace',
          description: 'Delete current item',
        ),
      const DesktopShortcutEntry(
        keys: 'Esc',
        description: 'Exit fullscreen or close viewer',
      ),
      const DesktopShortcutEntry(
        keys: '? or F1',
        description: 'Show keyboard shortcuts',
      ),
    ];
  }

  @override
  State<DesktopMediaViewerShortcuts> createState() =>
      _DesktopMediaViewerShortcutsState();
}

class _DesktopMediaViewerShortcutsState
    extends State<DesktopMediaViewerShortcuts> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'DesktopMediaShortcuts');

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (!widget.enabled || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }

    final keyboard = HardwareKeyboard.instance;
    final isApple = isAppleDesktopPlatform();
    final isModPressed = isApple
        ? keyboard.isMetaPressed
        : keyboard.isControlPressed;
    final isShiftPressed = keyboard.isShiftPressed;
    final isAltPressed = keyboard.isAltPressed;
    final editingText = isEditableTextFocused();
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.escape && widget.onEscape != null) {
      widget.onEscape!();
      return KeyEventResult.handled;
    }

    if (isModPressed && key == LogicalKeyboardKey.keyB && widget.onBookmark != null) {
      widget.onBookmark!();
      return KeyEventResult.handled;
    }
    if (isModPressed && key == LogicalKeyboardKey.keyA && widget.onSelectAll != null && !editingText) {
      widget.onSelectAll!();
      return KeyEventResult.handled;
    }
    if (isModPressed && key == LogicalKeyboardKey.keyV && widget.onPaste != null && !editingText) {
      widget.onPaste!();
      return KeyEventResult.handled;
    }
    if (isModPressed && key == LogicalKeyboardKey.keyR && widget.onReload != null) {
      widget.onReload!();
      return KeyEventResult.handled;
    }

    if (editingText || isModPressed || isAltPressed) {
      return KeyEventResult.ignored;
    }

    if (key == LogicalKeyboardKey.arrowLeft && widget.onPrevious != null) {
      widget.onPrevious!();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight && widget.onNext != null) {
      widget.onNext!();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.space && widget.onPlayPause != null) {
      widget.onPlayPause!();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyF && widget.onToggleFullscreen != null) {
      widget.onToggleFullscreen!();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyB && widget.onBookmark != null) {
      widget.onBookmark!();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyS && widget.onSlideshow != null) {
      widget.onSlideshow!();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyG && widget.onGoogleLens != null) {
      widget.onGoogleLens!();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyW && widget.onWallpaper != null) {
      widget.onWallpaper!();
      return KeyEventResult.handled;
    }
    if ((key == LogicalKeyboardKey.delete ||
            key == LogicalKeyboardKey.backspace) &&
        widget.onDelete != null) {
      widget.onDelete!();
      return KeyEventResult.handled;
    }
    if ((key == LogicalKeyboardKey.f1 ||
            key == LogicalKeyboardKey.question ||
            (key == LogicalKeyboardKey.slash && isShiftPressed)) &&
        widget.helpEntries.isNotEmpty) {
      _showShortcutsDialog();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  void _showShortcutsDialog() {
    DesktopShortcutHelpDialog.show(
      context,
      entries: widget.helpEntries,
      accentColor: widget.accentColor,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return Focus(
      focusNode: _focusNode,
      autofocus: widget.autofocus,
      onKeyEvent: _handleKeyEvent,
      child: widget.child,
    );
  }
}

/// Modal dialog presenting active keyboard shortcuts for desktop users.
class DesktopShortcutHelpDialog extends StatelessWidget {
  final String title;
  final List<DesktopShortcutEntry> entries;
  final Color accentColor;

  const DesktopShortcutHelpDialog({
    super.key,
    this.title = 'Keyboard Shortcuts',
    required this.entries,
    this.accentColor = const Color(0xFFFF4081),
  });

  static Future<void> show(
    BuildContext context, {
    String title = 'Keyboard Shortcuts',
    required List<DesktopShortcutEntry> entries,
    Color accentColor = const Color(0xFFFF4081),
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => DesktopShortcutHelpDialog(
        title: title,
        entries: entries,
        accentColor: accentColor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF191628),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: accentColor.withValues(alpha: 0.35)),
      ),
      title: Row(
        children: [
          Icon(Icons.keyboard_rounded, color: accentColor, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final entry in entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.description,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.16),
                          ),
                        ),
                        child: Text(
                          entry.keys,
                          style: TextStyle(
                            color: accentColor,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            fontFamily: kIsWeb ? null : 'monospace',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Close', style: TextStyle(color: accentColor)),
        ),
      ],
    );
  }
}

/// Shared translucent drag-and-drop overlay shown over desktop screens when
/// dragging files from Finder / File Explorer into the app window.
class DesktopDropOverlay extends StatelessWidget {
  final Color accentColor;
  final String title;
  final String subtitle;

  const DesktopDropOverlay({
    super.key,
    required this.accentColor,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: Container(
          margin: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xD9100E1B),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: accentColor.withValues(alpha: 0.85),
              width: 2.2,
            ),
            boxShadow: [
              BoxShadow(
                color: accentColor.withValues(alpha: 0.25),
                blurRadius: 24,
              ),
            ],
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.5),
                      width: 1.5,
                    ),
                  ),
                  child: Icon(
                    Icons.file_download_outlined,
                    size: 42,
                    color: accentColor,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
