import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/features/group/utils/queendom_emblem_helper.dart';

/// Descriptor for a single Queendom rank/category rendered in the Queendom
/// category rail / desktop sidebar.
class QueendomCategoryNavEntry {
  final String title;
  final String position;
  final Color color;
  final String emoji;
  final int groupCount;
  final int unseenCount;

  const QueendomCategoryNavEntry({
    required this.title,
    required this.position,
    required this.color,
    required this.emoji,
    required this.groupCount,
    required this.unseenCount,
  });
}

/// Wide desktop category sidebar displaying the Queendom emblem alongside the
/// rank title and live mistress count so desktop users don't have to guess
/// icon-only rail buttons.
class QueendomDesktopCategorySidebar extends StatefulWidget {
  final List<QueendomCategoryNavEntry> entries;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final ScrollController? controller;

  const QueendomDesktopCategorySidebar({
    super.key,
    required this.entries,
    required this.selectedIndex,
    required this.onSelect,
    this.controller,
  });

  @override
  State<QueendomDesktopCategorySidebar> createState() =>
      _QueendomDesktopCategorySidebarState();
}

class _QueendomDesktopCategorySidebarState
    extends State<QueendomDesktopCategorySidebar> {
  ScrollController? _fallbackController;

  ScrollController get _effectiveController =>
      widget.controller ?? (_fallbackController ??= ScrollController());

  @override
  void dispose() {
    _fallbackController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scrollController = _effectiveController;
    return Container(
      width: 226,
      decoration: BoxDecoration(
        color: const Color(0xFF0E0C17),
        border: Border(
          right: BorderSide(
            color: Colors.white.withValues(alpha: 0.08),
            width: 1,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(
              'HIERARCHY',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.42),
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
              ),
            ),
          ),
          Expanded(
            child: Scrollbar(
              controller: scrollController,
              thumbVisibility: AppCapabilities.current.isDesktop,
              interactive: true,
              child: ListView.separated(
                controller: scrollController,
                scrollCacheExtent: const ScrollCacheExtent.pixels(400),
                padding: const EdgeInsets.fromLTRB(10, 4, 12, 16),
                itemCount: widget.entries.length,
                separatorBuilder: (_, _) => const SizedBox(height: 5),
                itemBuilder: (context, index) {
                  final entry = widget.entries[index];
                  final isSelected = widget.selectedIndex == index;
                  return RepaintBoundary(
                    child: _DesktopCategoryTile(
                      entry: entry,
                      isSelected: isSelected,
                      onTap: () => widget.onSelect(index),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DesktopCategoryTile extends StatefulWidget {
  final QueendomCategoryNavEntry entry;
  final bool isSelected;
  final VoidCallback onTap;

  const _DesktopCategoryTile({
    required this.entry,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_DesktopCategoryTile> createState() => _DesktopCategoryTileState();
}

class _DesktopCategoryTileState extends State<_DesktopCategoryTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final isSelected = widget.isSelected;
    final safeColor = _safeAccent(entry.color);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: isSelected
                ? safeColor.withValues(alpha: 0.18)
                : (_hovered
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.transparent),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? safeColor.withValues(alpha: 0.65)
                  : (_hovered
                      ? Colors.white.withValues(alpha: 0.1)
                      : Colors.transparent),
              width: 1.1,
            ),
          ),
          child: Row(
            children: [
              QueendomEmblemWidget(
                position: entry.position,
                emoji: entry.emoji,
                size: 28,
                interactive3d: true,
                idleFloating: isSelected || _hovered,
                enableShadow: false,
                enableInspect: false,
                glowColor: safeColor,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  entry.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isSelected
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.78),
                    fontSize: 12.8,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              if (entry.unseenCount > 0 && !AppCapabilities.current.isDesktop)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.redAccent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    entry.unseenCount > 9 ? '9+' : '${entry.unseenCount}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? safeColor.withValues(alpha: 0.24)
                        : Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${entry.groupCount}',
                    style: TextStyle(
                      color: isSelected ? Colors.white : Colors.white54,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static Color _safeAccent(Color color) {
    final hsl = HSLColor.fromColor(color);
    if (hsl.lightness < 0.25) {
      return hsl.withLightness(0.55).withSaturation(0.7).toColor();
    }
    return color;
  }
}

/// Renders variable-height Queendom group cards in a responsive 1/2/3-column
/// layout on desktop without clipping taller subgroup cards.
class ResponsiveQueendomCardList extends StatefulWidget {
  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;
  final ScrollController? controller;
  final Key? listKey;
  final EdgeInsetsGeometry padding;
  final ScrollViewKeyboardDismissBehavior? keyboardDismissBehavior;

  const ResponsiveQueendomCardList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.controller,
    this.listKey,
    this.padding = const EdgeInsets.all(12),
    this.keyboardDismissBehavior,
  });

  @override
  State<ResponsiveQueendomCardList> createState() =>
      _ResponsiveQueendomCardListState();
}

class _ResponsiveQueendomCardListState
    extends State<ResponsiveQueendomCardList> {
  ScrollController? _fallbackController;

  ScrollController get _effectiveController =>
      widget.controller ?? (_fallbackController ??= ScrollController());

  @override
  void dispose() {
    _fallbackController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scrollController = _effectiveController;
    final showThumb = AppCapabilities.current.isDesktop;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 1180
            ? 3
            : width >= 720
                ? 2
                : 1;

        if (columns == 1) {
          return Scrollbar(
            controller: scrollController,
            thumbVisibility: showThumb,
            interactive: true,
            child: ListView.builder(
              key: widget.listKey,
              controller: scrollController,
              scrollCacheExtent: const ScrollCacheExtent.pixels(600),
              keyboardDismissBehavior: widget.keyboardDismissBehavior,
              padding: widget.padding,
              itemCount: widget.itemCount,
              itemBuilder: widget.itemBuilder,
            ),
          );
        }

        final rowCount = (widget.itemCount + columns - 1) ~/ columns;
        return Scrollbar(
          controller: scrollController,
          thumbVisibility: showThumb,
          interactive: true,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1460),
              child: ListView.builder(
                key: widget.listKey,
                controller: scrollController,
                scrollCacheExtent: const ScrollCacheExtent.pixels(600),
                keyboardDismissBehavior: widget.keyboardDismissBehavior,
                padding: const EdgeInsets.fromLTRB(20, 16, 22, 28),
                itemCount: rowCount,
                itemBuilder: (context, rowIndex) {
                  final firstIndex = rowIndex * columns;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var col = 0; col < columns; col++) ...[
                          if (col > 0) const SizedBox(width: 14),
                          Expanded(
                            child: firstIndex + col < widget.itemCount
                                ? RepaintBoundary(
                                    child: widget.itemBuilder(
                                      context,
                                      firstIndex + col,
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
