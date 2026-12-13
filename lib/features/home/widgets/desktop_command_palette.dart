import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/widgets/desktop_shortcuts.dart';
import 'package:worship_chat/features/assistant/screens/ai_assistant_screen.dart';
import 'package:worship_chat/features/bookmark/screens/bookmark_screen.dart';
import 'package:worship_chat/features/dashboard/screens/event_calender_page.dart';
import 'package:worship_chat/features/dashboard/widgets/todo_page.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/features/group/screens/create_group_screen.dart';
import 'package:worship_chat/features/group/screens/duplicate_finder_screen.dart';
import 'package:worship_chat/features/group/screens/folder_gallery_screen.dart';
import 'package:worship_chat/features/group/screens/group_gallery_screen.dart';
import 'package:worship_chat/features/group/screens/recent_gallery_photos_screen.dart';
import 'package:worship_chat/features/group/screens/royal_crown_armory_screen.dart';
import 'package:worship_chat/features/group/services/recent_folders_service.dart';
import 'package:worship_chat/features/group/widgets/multi_gallery_shuffle_sheet.dart';
import 'package:worship_chat/features/home/screens/photo_count_screen.dart';
import 'package:worship_chat/features/settings/providers/queendom_customization_provider.dart';
import 'package:worship_chat/features/settings/screens/display_settings_screen.dart';
import 'package:worship_chat/features/settings/screens/settings_screen.dart';
import 'package:worship_chat/models/group.dart';

enum CommandPaletteItemCategory {
  tab('Tab'),
  screen('App Tool'),
  group('Queendom Gallery'),
  folder('Local Folder');

  final String label;
  const CommandPaletteItemCategory(this.label);
}

class CommandPaletteEntry {
  final String id;
  final String title;
  final String subtitle;
  final CommandPaletteItemCategory category;
  final IconData icon;
  final Color accentColor;
  final String? shortcutHint;
  final String searchBlob;
  final VoidCallback onSelect;

  CommandPaletteEntry({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.icon,
    required this.accentColor,
    required this.onSelect,
    this.shortcutHint,
    String? extraKeywords,
  }) : searchBlob = '$title $subtitle ${category.label} ${extraKeywords ?? ''}'
            .toLowerCase();
}

/// Spotlight-style desktop Command Palette (`Cmd+K` / `Ctrl+K`) for quickly
/// jumping to Queendom galleries, local folders, tabs, or app tools.
class DesktopCommandPalette extends ConsumerStatefulWidget {
  final ValueChanged<int>? onSelectTab;
  final List<String> tabLabels;
  final List<GroupModel>? overrideGroups;
  final List<RecentFolderItem>? overrideRecentFolders;

  const DesktopCommandPalette({
    super.key,
    this.onSelectTab,
    this.tabLabels = const ['Home', 'Pooja', 'Rashmika'],
    this.overrideGroups,
    this.overrideRecentFolders,
  });

  static Future<void> show(
    BuildContext context, {
    ValueChanged<int>? onSelectTab,
    List<String> tabLabels = const ['Home', 'Pooja', 'Rashmika'],
    List<GroupModel>? overrideGroups,
    List<RecentFolderItem>? overrideRecentFolders,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.72),
      builder: (_) => DesktopCommandPalette(
        onSelectTab: onSelectTab,
        tabLabels: tabLabels,
        overrideGroups: overrideGroups,
        overrideRecentFolders: overrideRecentFolders,
      ),
    );
  }

  @override
  ConsumerState<DesktopCommandPalette> createState() =>
      _DesktopCommandPaletteState();
}

class _DesktopCommandPaletteState extends ConsumerState<DesktopCommandPalette> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode(debugLabel: 'CommandPaletteSearch');
  final ScrollController _scrollController = ScrollController();

  List<GroupModel> _groups = const [];
  List<RecentFolderItem> _recentFolders = const [];
  bool _isLoadingDynamic = true;
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadDynamicItems();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _searchFocusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadDynamicItems() async {
    List<GroupModel> loadedGroups = widget.overrideGroups ?? const [];
    List<RecentFolderItem> loadedFolders =
        widget.overrideRecentFolders ?? const [];

    if (widget.overrideGroups == null) {
      try {
        final ctrl = ref.read(groupControllerProvider);
        loadedGroups = await ctrl.getAllGroupsForPicker();
      } catch (_) {
        loadedGroups = const [];
      }
    }

    if (widget.overrideRecentFolders == null) {
      try {
        loadedFolders = await RecentFoldersService.getRecentFolders();
      } catch (_) {
        loadedFolders = const [];
      }
    }

    if (!mounted) return;
    setState(() {
      _groups = loadedGroups;
      _recentFolders = loadedFolders;
      _isLoadingDynamic = false;
    });
  }

  List<CommandPaletteEntry> _buildAllEntries(BuildContext rootNavContext) {
    final isApple = isAppleDesktopPlatform();
    final mod = isApple ? 'Cmd' : 'Ctrl';
    final customization = ref.read(queendomCustomizationProvider);
    final entries = <CommandPaletteEntry>[];

    // 1. Home tabs
    for (int i = 0; i < widget.tabLabels.length; i++) {
      final label = widget.tabLabels[i];
      entries.add(
        CommandPaletteEntry(
          id: 'tab_$i',
          title: '$label Tab',
          subtitle: 'Switch Home screen view to $label',
          category: CommandPaletteItemCategory.tab,
          icon: i == 0
              ? Icons.grid_view_rounded
              : (label.toLowerCase().contains('chat')
                    ? Icons.chat_bubble_rounded
                    : Icons.auto_awesome_rounded),
          accentColor: tabColor,
          shortcutHint: '$mod+${i + 1}',
          extraKeywords: 'tab switch home navigation $label',
          onSelect: () => widget.onSelectTab?.call(i),
        ),
      );
    }

    // 2. App Tools & Screens
    entries.addAll([
      CommandPaletteEntry(
        id: 'tool_ai',
        title: 'AI Companion',
        subtitle: 'Open Worship Chat AI Assistant',
        category: CommandPaletteItemCategory.screen,
        icon: Icons.auto_awesome_rounded,
        accentColor: const Color(0xFFFF7EB3),
        extraKeywords: 'sakura hinata nami makima assistant chat ai',
        onSelect: () => Navigator.pushNamed(
          rootNavContext,
          AiAssistantScreen.routeName,
        ),
      ),
      CommandPaletteEntry(
        id: 'tool_crown_armory',
        title: 'Royal 3D Crown Armory',
        subtitle: 'Inspect all 14 rank crowns & 14 Royal House crests in live 3D',
        category: CommandPaletteItemCategory.screen,
        icon: Icons.workspace_premium_rounded,
        accentColor: const Color(0xFFFFD700),
        extraKeywords: '3d crown armory museum vault compare crests family',
        onSelect: () => Navigator.push(
          rootNavContext,
          MaterialPageRoute(builder: (_) => const RoyalCrownArmoryScreen()),
        ),
      ),
      CommandPaletteEntry(
        id: 'tool_bookmarks',
        title: 'Bookmarks & Collections',
        subtitle: 'Browse saved photos and custom collections',
        category: CommandPaletteItemCategory.screen,
        icon: Icons.bookmark_rounded,
        accentColor: const Color(0xFFFFD700),
        extraKeywords: 'saved favorites collections',
        onSelect: () => Navigator.push(
          rootNavContext,
          MaterialPageRoute(builder: (_) => const BookmarkScreen()),
        ),
      ),
      CommandPaletteEntry(
        id: 'tool_folder',
        title: 'Local Folder & ZIP Gallery',
        subtitle: 'Open a local folder or ZIP archive viewer',
        category: CommandPaletteItemCategory.screen,
        icon: Icons.folder_open_rounded,
        accentColor: const Color(0xFF64B5F6),
        extraKeywords: 'disk local drive zip photos',
        onSelect: () => FolderGalleryScreen.showPickerOptions(rootNavContext),
      ),
      CommandPaletteEntry(
        id: 'tool_shuffle',
        title: 'Multi-Gallery Shuffled Slideshow',
        subtitle: 'Combine multiple Queendom galleries into one slideshow',
        category: CommandPaletteItemCategory.screen,
        icon: Icons.shuffle_rounded,
        accentColor: const Color(0xFFBA68C8),
        extraKeywords: 'slideshow same slide alternate multi',
        onSelect: () => MultiGalleryShuffleSheet.show(rootNavContext),
      ),
      CommandPaletteEntry(
        id: 'tool_duplicates',
        title: 'Duplicate Photo Finder',
        subtitle: 'Scan galleries for exact and near-duplicate photos',
        category: CommandPaletteItemCategory.screen,
        icon: Icons.compare_rounded,
        accentColor: const Color(0xFFFFB74D),
        extraKeywords: 'cleanup duplicates scan similar',
        onSelect: () => Navigator.push(
          rootNavContext,
          MaterialPageRoute(builder: (_) => const DuplicateFinderScreen()),
        ),
      ),
      CommandPaletteEntry(
        id: 'tool_tasks',
        title: 'Tasks & To-Do List',
        subtitle: 'Open tasks, subtasks, and checklists',
        category: CommandPaletteItemCategory.screen,
        icon: Icons.checklist_rounded,
        accentColor: const Color(0xFF4DD0E1),
        extraKeywords: 'todo checklist reminders',
        onSelect: () => Navigator.push(
          rootNavContext,
          MaterialPageRoute(builder: (_) => const TodoPage()),
        ),
      ),
      CommandPaletteEntry(
        id: 'tool_calendar',
        title: 'Birthdays & Event Calendar',
        subtitle: 'View upcoming birthdays and celebrations',
        category: CommandPaletteItemCategory.screen,
        icon: Icons.cake_outlined,
        accentColor: const Color(0xFFFF8A65),
        extraKeywords: 'events birthday dates calendar',
        onSelect: () => Navigator.push(
          rootNavContext,
          MaterialPageRoute(builder: (_) => const EventsCalendarPage()),
        ),
      ),
      CommandPaletteEntry(
        id: 'tool_counts',
        title: 'Photo Counts & Sanctuary Analytics',
        subtitle: 'Inspect photo totals and breakdowns across groups',
        category: CommandPaletteItemCategory.screen,
        icon: Icons.collections_rounded,
        accentColor: const Color(0xFFFFD700),
        extraKeywords: 'stats numbers count gallery analytics',
        onSelect: () => Navigator.push(
          rootNavContext,
          MaterialPageRoute(builder: (_) => const PhotoCountScreen()),
        ),
      ),
      if (AppCapabilities.current.chatEnabled)
        CommandPaletteEntry(
          id: 'tool_create_group',
          title: 'Create New Group',
          subtitle: 'Start a new group or Queendom gallery',
          category: CommandPaletteItemCategory.screen,
          icon: Icons.group_add_rounded,
          accentColor: const Color(0xFF00E676),
          extraKeywords: 'new group add queendom',
          onSelect: () => Navigator.pushNamed(
            rootNavContext,
            CreateGroupScreen.routeName,
          ),
        ),
      CommandPaletteEntry(
        id: 'tool_display_settings',
        title: 'Display Settings',
        subtitle: 'Tune wallpaper and overlay transparency',
        category: CommandPaletteItemCategory.screen,
        icon: Icons.tune_rounded,
        accentColor: const Color(0xFF81C784),
        extraKeywords: 'theme backdrop appearance transparency',
        onSelect: () => Navigator.push(
          rootNavContext,
          MaterialPageRoute(builder: (_) => const DisplaySettingsScreen()),
        ),
      ),
      CommandPaletteEntry(
        id: 'tool_settings',
        title: 'Settings',
        subtitle: 'Open app, Queendom, and AI Assistant preferences',
        category: CommandPaletteItemCategory.screen,
        icon: Icons.settings_rounded,
        accentColor: const Color(0xFF00D2D3),
        extraKeywords: 'preferences profile account customization',
        onSelect: () => Navigator.push(
          rootNavContext,
          MaterialPageRoute(
            settings: const RouteSettings(name: SettingsScreen.routeName),
            builder: (_) => const SettingsScreen(),
          ),
        ),
      ),
    ]);

    // 3. Queendom Groups -> Open Gallery directly
    for (final group in _groups) {
      final accent = resolveGroupAccentColor(group, customization);
      final count = group.galleryCount;
      final queendomName = group.queendom?.trim() ?? '';
      final familyName = group.family?.trim() ?? '';
      final subtitleParts = <String>[
        if (queendomName.isNotEmpty) queendomName,
        if (familyName.isNotEmpty) familyName,
        if (count > 0) '$count ${count == 1 ? 'photo' : 'photos'}',
      ];
      entries.add(
        CommandPaletteEntry(
          id: 'group_${group.groupId}',
          title: group.nameWithPosition,
          subtitle: subtitleParts.join(' • '),
          category: CommandPaletteItemCategory.group,
          icon: Icons.photo_library_rounded,
          accentColor: accent,
          extraKeywords:
              '${group.name} ${group.queendom} ${group.family} ${group.position} ${group.livingPlace ?? ''}',
          onSelect: () => Navigator.push(
            rootNavContext,
            MaterialPageRoute(
              builder: (_) => GroupGalleryScreen(
                groupId: group.groupId,
                groupName: group.nameWithPosition,
                accentColor: accent,
                initialGroup: group,
              ),
            ),
          ),
        ),
      );
    }

    // 4. Recent Local Folders
    for (final folder in _recentFolders) {
      entries.add(
        CommandPaletteEntry(
          id: 'folder_${folder.path}',
          title: folder.name,
          subtitle: folder.path,
          category: CommandPaletteItemCategory.folder,
          icon: folder.isZip ? Icons.folder_zip_rounded : Icons.folder_rounded,
          accentColor: const Color(0xFF64B5F6),
          extraKeywords: 'recent local ${folder.isZip ? 'zip' : 'folder'}',
          onSelect: () => Navigator.push(
            rootNavContext,
            MaterialPageRoute(
              builder: (_) => FolderGalleryScreen(
                initialFolderPath: folder.path,
              ),
            ),
          ),
        ),
      );
    }

    return entries;
  }

  List<CommandPaletteEntry> _filterEntries(List<CommandPaletteEntry> all) {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return all;

    final tokens = query.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    final scored = <({CommandPaletteEntry entry, int score})>[];

    for (final entry in all) {
      final titleLower = entry.title.toLowerCase();
      final matchesAll = tokens.every((t) => entry.searchBlob.contains(t));
      if (!matchesAll) continue;

      var score = 0;
      if (titleLower == query) {
        score += 100;
      } else if (titleLower.startsWith(query)) {
        score += 50;
      } else if (titleLower.contains(query)) {
        score += 25;
      }
      if (entry.category == CommandPaletteItemCategory.group) score += 4;
      scored.add((entry: entry, score: score));
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.map((e) => e.entry).toList();
  }

  void _executeEntry(CommandPaletteEntry entry) {
    final nav = Navigator.of(context, rootNavigator: false);
    nav.pop();
    scheduleMicrotask(entry.onSelect);
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final entries = _filterEntries(_buildAllEntries(context));
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }

    if (entries.isEmpty) return KeyEventResult.ignored;

    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() {
        _selectedIndex = (_selectedIndex + 1) % entries.length;
      });
      _ensureSelectedVisible();
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowUp) {
      setState(() {
        _selectedIndex = (_selectedIndex - 1 + entries.length) % entries.length;
      });
      _ensureSelectedVisible();
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      final safeIdx = _selectedIndex.clamp(0, entries.length - 1);
      _executeEntry(entries[safeIdx]);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  void _ensureSelectedVisible() {
    if (!_scrollController.hasClients) return;
    const approxRowHeight = 62.0;
    final targetOffset = _selectedIndex * approxRowHeight;
    final viewTop = _scrollController.offset;
    final viewHeight = _scrollController.position.viewportDimension;
    if (targetOffset < viewTop) {
      _scrollController.jumpTo(targetOffset);
    } else if (targetOffset + approxRowHeight > viewTop + viewHeight) {
      _scrollController.jumpTo(
        (targetOffset + approxRowHeight - viewHeight).clamp(
          0.0,
          _scrollController.position.maxScrollExtent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final allEntries = _buildAllEntries(context);
    final visibleEntries = _filterEntries(allEntries);
    final safeIndex = visibleEntries.isEmpty
        ? 0
        : _selectedIndex.clamp(0, visibleEntries.length - 1);
    final isApple = isAppleDesktopPlatform();
    final mod = isApple ? 'Cmd' : 'Ctrl';

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      child: Focus(
        onKeyEvent: _handleKeyEvent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620, maxHeight: 540),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF151323),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: tabColor.withValues(alpha: 0.4),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.65),
                  blurRadius: 32,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Search Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 14, 10),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.search_rounded,
                        color: tabColor,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          focusNode: _searchFocusNode,
                          autofocus: true,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                          decoration: InputDecoration(
                            hintText:
                                'Jump to group gallery, folder, bookmarks, AI companion...',
                            hintStyle: TextStyle(
                              color: Colors.white.withValues(alpha: 0.42),
                              fontSize: 14,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                          onChanged: (_) => setState(() => _selectedIndex = 0),
                          onSubmitted: (_) {
                            if (visibleEntries.isNotEmpty) {
                              _executeEntry(visibleEntries[safeIndex]);
                            }
                          },
                        ),
                      ),
                      if (_isLoadingDynamic)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: tabColor,
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            '$mod+K',
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Divider(
                  height: 1,
                  color: Colors.white.withValues(alpha: 0.10),
                ),

                // Results List
                Flexible(
                  child: visibleEntries.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 44),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.travel_explore_rounded,
                                color: Colors.white.withValues(alpha: 0.25),
                                size: 38,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'No matching groups, folders, or tools',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.6),
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollController,
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          itemCount: visibleEntries.length,
                          itemBuilder: (context, index) {
                            final entry = visibleEntries[index];
                            final selected = index == safeIndex;
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Material(
                                color: selected
                                    ? entry.accentColor.withValues(alpha: 0.18)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () => _executeEntry(entry),
                                  onHover: (hovering) {
                                    if (hovering && _selectedIndex != index) {
                                      setState(() => _selectedIndex = index);
                                    }
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 9,
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 34,
                                          height: 34,
                                          decoration: BoxDecoration(
                                            color: entry.accentColor
                                                .withValues(alpha: 0.16),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            border: Border.all(
                                              color: entry.accentColor
                                                  .withValues(alpha: 0.35),
                                            ),
                                          ),
                                          child: Icon(
                                            entry.icon,
                                            color: entry.accentColor,
                                            size: 18,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                entry.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              const SizedBox(height: 1),
                                              Text(
                                                entry.subtitle,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: Colors.white
                                                      .withValues(alpha: 0.55),
                                                  fontSize: 11.5,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        if (entry.shortcutHint != null)
                                          Container(
                                            margin: const EdgeInsets.only(right: 6),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.white
                                                  .withValues(alpha: 0.08),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              entry.shortcutHint!,
                                              style: const TextStyle(
                                                color: Colors.white70,
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: entry.accentColor
                                                .withValues(alpha: 0.14),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            entry.category.label,
                                            style: TextStyle(
                                              color: entry.accentColor,
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),

                // Footer Key Hints
                Divider(
                  height: 1,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      _keyHintBadge('Up / Down', 'Select'),
                      const SizedBox(width: 12),
                      _keyHintBadge('Enter', 'Open'),
                      const SizedBox(width: 12),
                      _keyHintBadge('Esc', 'Close'),
                      const Spacer(),
                      Text(
                        '${visibleEntries.length} items',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.42),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _keyHintBadge(String keyText, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            keyText,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.5),
            fontSize: 10.5,
          ),
        ),
      ],
    );
  }
}
