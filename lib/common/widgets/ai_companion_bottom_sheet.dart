import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/widgets/ai_chat_bubble_card.dart';
import 'package:worship_chat/common/widgets/desktop_layout.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';

class _SheetVoiceSpec {
  final String wish;
  final String edit;
  final String share;
  final String gallery;
  final String info;

  const _SheetVoiceSpec({
    required this.wish,
    required this.edit,
    required this.share,
    required this.gallery,
    required this.info,
  });
}

const Map<AiCharacterId, _SheetVoiceSpec> _sheetVoices = {
  AiCharacterId.sakura: _SheetVoiceSpec(
    wish: 'shares • Royal birthday wishes!',
    edit: 'helps • Let\'s set this up!',
    share: 'helps • Pick who receives this!',
    gallery: 'helps • Managing your gallery!',
    info: 'shares • Quick details for you!',
  ),
  AiCharacterId.hinata: _SheetVoiceSpec(
    wish: 'whispers • Sweet birthday wishes...',
    edit: 'helps • Gently updating details...',
    share: 'helps • Ready whenever you choose...',
    gallery: 'helps • Caring for your photos...',
    info: 'shares • Quiet details for you...',
  ),
  AiCharacterId.nami: _SheetVoiceSpec(
    wish: 'cheers • Let\'s celebrate in style!',
    edit: 'helps • Getting details organized!',
    share: 'helps • Pick your destination!',
    gallery: 'helps • Navigating the gallery!',
    info: 'shares • Everything lined up!',
  ),
  AiCharacterId.makima: _SheetVoiceSpec(
    wish: 'notes • Royal celebration details.',
    edit: 'guides • Configure as needed.',
    share: 'guides • Select the destination.',
    gallery: 'guides • Gallery controls ready.',
    info: 'notes • Here are the details.',
  ),
};

/// Resolves a natural sheet cue in [character]'s voice from an optional explicit
/// cue or lightweight [cueHint] keywords.
String resolveAiSheetCue(
  AiCharacterId character, {
  String? companionCue,
  String? cueHint,
}) {
  if (companionCue != null && companionCue.trim().isNotEmpty) {
    return companionCue.trim();
  }
  final spec = _sheetVoices[character]!;
  final lower = (cueHint ?? '').toLowerCase();
  if (lower.contains('wish') || lower.contains('birthday') || lower.contains('celebrat')) {
    return spec.wish;
  }
  if (lower.contains('share') || lower.contains('forward') || lower.contains('send')) {
    return spec.share;
  }
  if (lower.contains('photo') ||
      lower.contains('gallery') ||
      lower.contains('folder') ||
      lower.contains('upload') ||
      lower.contains('duplicate') ||
      lower.contains('shuffle') ||
      lower.contains('wallpaper') ||
      lower.contains('remover')) {
    return spec.gallery;
  }
  if (lower.contains('task') ||
      lower.contains('subtask') ||
      lower.contains('collection') ||
      lower.contains('category') ||
      lower.contains('edit') ||
      lower.contains('add') ||
      lower.contains('shortcut') ||
      lower.contains('roleplay') ||
      lower.contains('profile')) {
    return spec.edit;
  }
  return spec.info;
}

/// Infers a matching facial emotion mood for bottom-sheet companion headers.
AiCompanionAvatarMood resolveAiSheetMood(String? cueHint) {
  final lower = (cueHint ?? '').toLowerCase();
  if (lower.contains('wish') || lower.contains('birthday') || lower.contains('devotion')) {
    return AiCompanionAvatarMood.wishing;
  }
  if (lower.contains('delete') ||
      lower.contains('remove') ||
      lower.contains('clear') ||
      lower.contains('warn') ||
      lower.contains('duplicate')) {
    return AiCompanionAvatarMood.concerned;
  }
  if (lower.contains('celebrat') || lower.contains('done') || lower.contains('save')) {
    return AiCompanionAvatarMood.excited;
  }
  if (lower.contains('upload') ||
      lower.contains('download') ||
      lower.contains('progress') ||
      lower.contains('backup') ||
      lower.contains('update') ||
      lower.contains('sync')) {
    return AiCompanionAvatarMood.working;
  }
  if (lower.contains('photo') ||
      lower.contains('gallery') ||
      lower.contains('sort') ||
      lower.contains('edit') ||
      lower.contains('organis') ||
      lower.contains('pick') ||
      lower.contains('crop') ||
      lower.contains('filter')) {
    return AiCompanionAvatarMood.thinking;
  }
  return AiCompanionAvatarMood.idle;
}

/// Compact top header merging the active AI companion's avatar, voice cue, and
/// Queen Fuck Toy role pill onto any modal bottom sheet.
class AiCompanionBottomSheetHeader extends StatelessWidget {
  final Color? accentColor;
  final IconData badgeIcon;
  final String? companionCue;
  final String? cueHint;
  final AiCompanionAvatarMood? mood;
  final bool showDragHandle;
  final Widget? trailing;

  const AiCompanionBottomSheetHeader({
    super.key,
    this.accentColor,
    this.badgeIcon = Icons.auto_awesome_rounded,
    this.companionCue,
    this.cueHint,
    this.mood,
    this.showDragHandle = true,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final isDesktopDialog = DesktopLayout.useDesktopDialogForSheets(context);
    final effectiveShowDrag = showDragHandle && !isDesktopDialog;

    return AiCompanionStateBuilder(
      builder: (context, aiEnabled, character) {
        if (!aiEnabled) {
          if (!effectiveShowDrag && !isDesktopDialog) {
            return const SizedBox.shrink();
          }
          if (isDesktopDialog) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 10, 4),
              child: Row(
                children: [
                  const Spacer(),
                  ?trailing,
                  IconButton(
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: Colors.white60,
                    ),
                  ),
                ],
              ),
            );
          }
          return Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.24),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          );
        }

        final profile = aiCharacterById(character);
        final effectiveAccent = accentColor ?? profile.softColor;
        final cue = resolveAiSheetCue(
          character,
          companionCue: companionCue,
          cueHint: cueHint,
        );

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: EdgeInsets.fromLTRB(
                16,
                effectiveShowDrag ? 8 : 10,
                isDesktopDialog && trailing == null ? 8 : 14,
                9,
              ),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    profile.primaryColor.withValues(alpha: 0.16),
                    effectiveAccent.withValues(alpha: 0.05),
                  ],
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (effectiveShowDrag)
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: profile.softColor.withValues(alpha: 0.36),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      AiBubbleProfileAvatar(
                        avatarKey: Key('app_sheet_ai_avatar_${profile.id.name}'),
                        imageKey: ValueKey('sheet_${profile.assetPath}'),
                        profile: profile,
                        accentColor: effectiveAccent,
                        badgeIcon: badgeIcon,
                        size: 38,
                        mood: mood ?? resolveAiSheetMood(cueHint),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 3,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '🖤 ${profile.shortName} $cue',
                              style: TextStyle(
                                color: profile.softColor,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.15,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5.5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: profile.primaryColor.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: profile.primaryColor.withValues(alpha: 0.36),
                                  width: 0.7,
                                ),
                              ),
                              child: Text(
                                profile.sanctuaryRole,
                                style: TextStyle(
                                  color: profile.softColor,
                                  fontSize: 9.0,
                                  fontWeight: FontWeight.w700,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (trailing != null) ...[
                        const SizedBox(width: 6),
                        trailing!,
                      ] else if (isDesktopDialog) ...[
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Close',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => Navigator.maybePop(context),
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: Colors.white60,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            Container(
              height: 0.9,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    profile.primaryColor.withValues(alpha: 0.45),
                    effectiveAccent.withValues(alpha: 0.2),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Unified bottom-sheet surface styled with the active AI companion's gradient,
/// glowing top/side border, merged companion header, and safe-area padding.
class AiCompanionBottomSheet extends StatelessWidget {
  final Widget child;
  final Color? accentColor;
  final IconData badgeIcon;
  final String? companionCue;
  final String? cueHint;
  final Color? backgroundColor;
  final bool showHeader;
  final bool showDragHandle;
  final bool avoidKeyboard;
  final bool expandChild;
  final bool scrollable;
  final double? height;
  final BoxConstraints? constraints;
  final EdgeInsetsGeometry? padding;
  final Key? cardKey;

  const AiCompanionBottomSheet({
    super.key,
    required this.child,
    this.accentColor,
    this.badgeIcon = Icons.auto_awesome_rounded,
    this.companionCue,
    this.cueHint,
    this.backgroundColor,
    this.showHeader = true,
    this.showDragHandle = true,
    this.avoidKeyboard = false,
    this.expandChild = false,
    this.scrollable = false,
    this.height,
    this.constraints,
    this.padding,
    this.cardKey,
  });

  @override
  Widget build(BuildContext context) {
    final Widget contentChild;
    if (scrollable && !expandChild) {
      contentChild = SingleChildScrollView(
        padding: padding,
        child: child,
      );
    } else {
      contentChild = padding != null
          ? Padding(padding: padding!, child: child)
          : child;
    }
    final wrappedBody = SafeArea(top: false, child: contentChild);

    final isDesktopDialog = DesktopLayout.useDesktopDialogForSheets(context);

    final sheet = AiCompanionStateBuilder(
      builder: (context, aiEnabled, character) {
        final effectiveBg = backgroundColor ?? const Color(0xFF171324);
        final profile = aiEnabled ? aiCharacterById(character) : null;
        final effectiveAccent = accentColor ?? profile?.softColor ?? tabColor;
        final palette = profile != null
            ? AiBubblePalette.fromCharacter(profile, effectiveAccent)
            : null;

        final sheetRadius = isDesktopDialog
            ? const BorderRadius.all(Radius.circular(24))
            : const BorderRadius.vertical(top: Radius.circular(24));

        return Container(
          key: cardKey ??
              (profile != null
                  ? Key('app_sheet_ai_card_${profile.id.name}')
                  : const Key('app_sheet_neutral_card')),
          height: height,
          constraints: constraints,
          decoration: BoxDecoration(
            color: palette == null ? effectiveBg : null,
            gradient: palette != null
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [palette.surfaceStart, palette.surfaceEnd],
                  )
                : null,
            borderRadius: sheetRadius,
            border: Border.all(
              color: palette?.borderColor ??
                  effectiveAccent.withValues(alpha: 0.24),
              width: 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.62),
                blurRadius: 24,
                offset: isDesktopDialog ? const Offset(0, 12) : const Offset(0, -6),
              ),
              if (profile != null)
                BoxShadow(
                  color: profile.primaryColor.withValues(alpha: 0.18),
                  blurRadius: 16,
                  offset: isDesktopDialog ? const Offset(0, 4) : const Offset(0, -2),
                ),
            ],
          ),
          child: ClipRRect(
            borderRadius: sheetRadius,
            child: Column(
              mainAxisSize: expandChild ? MainAxisSize.max : MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showHeader)
                  AiCompanionBottomSheetHeader(
                    accentColor: effectiveAccent,
                    badgeIcon: badgeIcon,
                    companionCue: companionCue,
                    cueHint: cueHint,
                    showDragHandle: showDragHandle && !isDesktopDialog,
                  ),
                if (expandChild)
                  Expanded(child: wrappedBody)
                else
                  Flexible(fit: FlexFit.loose, child: wrappedBody),
              ],
            ),
          ),
        );
      },
    );

    if (!avoidKeyboard) return sheet;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: sheet,
    );
  }
}

/// Drop-in replacement for [showModalBottomSheet] that frames content inside
/// [AiCompanionBottomSheet] with the active AI companion's avatar & speech cue.
Future<T?> showAiModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? accentColor,
  IconData badgeIcon = Icons.auto_awesome_rounded,
  String? companionCue,
  String? cueHint,
  Color? backgroundColor,
  Color? barrierColor,
  bool isScrollControlled = true,
  bool useSafeArea = false,
  bool useRootNavigator = false,
  bool enableDrag = true,
  bool isDismissible = true,
  bool showHeader = true,
  bool showDragHandle = true,
  bool avoidKeyboard = false,
  bool scrollable = false,
  BoxConstraints? sheetConstraints,
  double? maxHeightFraction,
  EdgeInsetsGeometry? contentPadding,
  double maxDesktopWidth = 560,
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
        final effectiveMaxWidth = (sheetConstraints != null &&
                sheetConstraints.maxWidth.isFinite)
            ? sheetConstraints.maxWidth
            : maxDesktopWidth.clamp(340.0, size.width - 48);
        final effectiveMaxHeight = (sheetConstraints != null &&
                sheetConstraints.maxHeight.isFinite)
            ? sheetConstraints.maxHeight
            : size.height * (maxHeightFraction ?? 0.86);
        final effectiveConstraints = (sheetConstraints ?? const BoxConstraints())
            .copyWith(
              maxWidth: effectiveMaxWidth,
              maxHeight: effectiveMaxHeight.clamp(260.0, size.height - 40),
            );
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Material(
              color: Colors.transparent,
              child: AiCompanionBottomSheet(
                accentColor: accentColor,
                badgeIcon: badgeIcon,
                companionCue: companionCue,
                cueHint: cueHint,
                backgroundColor: backgroundColor,
                showHeader: showHeader,
                showDragHandle: false,
                avoidKeyboard: avoidKeyboard,
                scrollable: scrollable,
                constraints: effectiveConstraints,
                padding: contentPadding,
                child: builder(dialogCtx),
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
    enableDrag: enableDrag,
    isDismissible: isDismissible,
    builder: (sheetCtx) {
      final effectiveConstraints = sheetConstraints ??
          (maxHeightFraction != null
              ? BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(sheetCtx).height * maxHeightFraction,
                )
              : null);
      return AiCompanionBottomSheet(
        accentColor: accentColor,
        badgeIcon: badgeIcon,
        companionCue: companionCue,
        cueHint: cueHint,
        backgroundColor: backgroundColor,
        showHeader: showHeader,
        showDragHandle: showDragHandle,
        avoidKeyboard: avoidKeyboard,
        scrollable: scrollable,
        constraints: effectiveConstraints,
        padding: contentPadding,
        child: builder(sheetCtx),
      );
    },
  );
}
