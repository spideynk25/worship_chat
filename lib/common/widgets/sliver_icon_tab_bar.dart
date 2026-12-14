import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';

typedef IconTabItem = ({IconData icon, IconData activeIcon, String label});

/// Horizontal icon + label tab bar with an animated active indicator dot.
class SliverIconTabBar extends StatefulWidget {
  final TabController controller;
  final Color color;
  final List<IconTabItem> tabs;

  const SliverIconTabBar({
    super.key,
    required this.controller,
    required this.color,
    required this.tabs,
  });

  @override
  State<SliverIconTabBar> createState() => _SliverIconTabBarState();
}

class _SliverIconTabBarState extends State<SliverIconTabBar> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTabChanged);
  }

  @override
  void didUpdateWidget(covariant SliverIconTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTabChanged);
      widget.controller.addListener(_onTabChanged);
    }
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTabChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(widget.tabs.length, (i) {
        final isActive = widget.controller.index == i;
        final tab = widget.tabs[i];
        return Expanded(
          child: GestureDetector(
            onTap: () => widget.controller.animateTo(i),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(height: 4),
                  Icon(
                    isActive ? tab.activeIcon : tab.icon,
                    size: 22,
                    color: isActive
                        ? widget.color
                        : Colors.white.withValues(alpha: 0.35),
                  ),
                  const SizedBox(height: 4),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        tab.label,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight:
                              isActive ? FontWeight.w600 : FontWeight.w400,
                          color: isActive
                              ? widget.color
                              : Colors.white.withValues(alpha: 0.35),
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    width: isActive ? 5 : 0,
                    height: isActive ? 5 : 0,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.color,
                      boxShadow: isActive
                          ? [
                              BoxShadow(
                                color: widget.color.withValues(alpha: 0.9),
                                blurRadius: 6,
                                spreadRadius: 1,
                              ),
                            ]
                          : null,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }
}

/// Pinned sliver header delegate hosting [SliverIconTabBar] with adaptive height
/// so larger accessibility text scales never overflow.
class SliverIconTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabController controller;
  final Color color;
  final List<IconTabItem> tabs;
  final double textScaleFactor;

  const SliverIconTabBarDelegate({
    required this.controller,
    required this.color,
    required this.tabs,
    this.textScaleFactor = 1.0,
  });

  double get _extent =>
      68.0 + (textScaleFactor - 1.0).clamp(0.0, 1.0) * 14.0;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: backgroundColor,
      child: Column(
        children: [
          Expanded(
            child: SliverIconTabBar(
              controller: controller,
              color: color,
              tabs: tabs,
            ),
          ),
          Container(height: 0.5, color: Colors.white.withValues(alpha: 0.08)),
        ],
      ),
    );
  }

  @override
  double get maxExtent => _extent;

  @override
  double get minExtent => _extent;

  @override
  bool shouldRebuild(SliverIconTabBarDelegate oldDelegate) =>
      oldDelegate.controller != controller ||
      oldDelegate.color != color ||
      oldDelegate.tabs != tabs ||
      oldDelegate.textScaleFactor != textScaleFactor;
}
