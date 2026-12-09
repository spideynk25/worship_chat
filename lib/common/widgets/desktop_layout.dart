import 'dart:ui' show PointerDeviceKind;

import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';

/// Shared responsive layout primitives so desktop (macOS & Windows) surfaces
/// render as spacious multi-column layouts, crisp hover cards, and centered
/// dialogs while preserving phone & compact layouts below breakpoints.
class DesktopLayout {
  DesktopLayout._();

  static const double compactRailBreakpoint = 720;
  static const double splitLayoutBreakpoint = 860;
  static const double fullSidebarBreakpoint = 1040;
  static const double wideDesktopBreakpoint = 1280;

  static bool isDesktopPlatform() => AppCapabilities.current.isDesktop;

  static bool isWideViewport(
    BuildContext context, {
    double minWidth = splitLayoutBreakpoint,
  }) {
    return MediaQuery.sizeOf(context).width >= minWidth;
  }

  /// True when the app is running on macOS/Windows/Linux and the window is wide
  /// enough (`>= 720dp`) to use desktop modal dialogs instead of phone sheets.
  static bool useDesktopDialogForSheets(BuildContext context) {
    return AppCapabilities.current.isDesktop &&
        MediaQuery.sizeOf(context).width >= compactRailBreakpoint;
  }

  /// Computes a responsive grid column count for a given available width.
  static int gridColumnsForWidth(
    double width, {
    double targetTileWidth = 210,
    int minCount = 3,
    int maxCount = 8,
  }) {
    if (!width.isFinite || width <= 0) return minCount;
    return (width / targetTileWidth).floor().clamp(minCount, maxCount);
  }
}

/// Custom scroll behavior enabling mouse drag + trackpad/touch scrolling across
/// carousels, galleries, and story strips on desktop platforms.
class DesktopAppScrollBehavior extends MaterialScrollBehavior {
  const DesktopAppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
  };
}

/// Centers content cleanly within [maxWidth] on large desktop monitors while
/// keeping smaller viewports edge-to-edge or minimally padded.
class DesktopConstrainedBody extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  const DesktopConstrainedBody({
    super.key,
    required this.child,
    this.maxWidth = 1360,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final content = Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
    if (padding == null) return content;
    return Padding(padding: padding!, child: content);
  }
}

/// Interactive desktop-ready dark glass surface card with hover border glow
/// and subtle lift transitions.
class DesktopHoverCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onSecondaryTap;
  final Color accentColor;
  final Color? backgroundColor;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;

  const DesktopHoverCard({
    super.key,
    required this.child,
    this.onTap,
    this.onSecondaryTap,
    this.accentColor = tabColor,
    this.backgroundColor,
    this.borderRadius = const BorderRadius.all(Radius.circular(18)),
    this.padding = const EdgeInsets.all(16),
  });

  @override
  State<DesktopHoverCard> createState() => _DesktopHoverCardState();
}

class _DesktopHoverCardState extends State<DesktopHoverCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = widget.backgroundColor ?? const Color(0xFF151324);
    final isInteractive = widget.onTap != null;

    Widget card = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      padding: widget.padding,
      decoration: BoxDecoration(
        color: _hovered
            ? Color.lerp(bg, widget.accentColor, 0.06)
            : bg,
        borderRadius: widget.borderRadius,
        border: Border.all(
          color: _hovered
              ? widget.accentColor.withValues(alpha: 0.45)
              : Colors.white.withValues(alpha: 0.08),
          width: _hovered ? 1.2 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: _hovered
                ? widget.accentColor.withValues(alpha: 0.14)
                : Colors.black.withValues(alpha: 0.28),
            blurRadius: _hovered ? 18 : 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: widget.child,
    );

    if (isInteractive) {
      card = Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onSecondaryTap: widget.onSecondaryTap,
          borderRadius: widget.borderRadius,
          splashColor: widget.accentColor.withValues(alpha: 0.14),
          hoverColor: Colors.transparent,
          child: card,
        ),
      );
    }

    return MouseRegion(
      cursor: isInteractive ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: card,
    );
  }
}

/// Presents a phone bottom sheet as a centered desktop modal dialog when
/// running inside a wide desktop window, while leaving phones untouched.
Future<T?> showAdaptiveModalDialogOrSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double maxDialogWidth = 560,
  double maxHeightFraction = 0.86,
  bool isScrollControlled = true,
  bool useSafeArea = false,
  bool useRootNavigator = false,
  bool isDismissible = true,
  bool enableDrag = true,
  Color? barrierColor,
  Color accentColor = tabColor,
}) {
  if (DesktopLayout.useDesktopDialogForSheets(context)) {
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: isDismissible,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: barrierColor ?? Colors.black.withValues(alpha: 0.68),
      useRootNavigator: useRootNavigator,
      transitionDuration: const Duration(milliseconds: 190),
      pageBuilder: (dialogCtx, _, _) {
        final size = MediaQuery.sizeOf(dialogCtx);
        final effectiveMaxWidth = maxDialogWidth.clamp(320.0, size.width - 48);
        final effectiveMaxHeight = (size.height * maxHeightFraction)
            .clamp(280.0, size.height - 40);
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: effectiveMaxWidth,
                maxHeight: effectiveMaxHeight,
              ),
              child: Material(
                color: Colors.transparent,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xFF141122),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.34),
                        width: 1.1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.65),
                          blurRadius: 32,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: builder(dialogCtx),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: barrierColor,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    useRootNavigator: useRootNavigator,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    builder: builder,
  );
}
