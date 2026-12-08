import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/widgets/ai_chat_bubble_card.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';

enum _AiDialogTone {
  destructive,
  wish,
  warning,
  update,
  edit,
  confirm,
}

class _DialogVoiceSpec {
  final String destructive;
  final String wish;
  final String warning;
  final String update;
  final String edit;
  final String confirm;

  const _DialogVoiceSpec({
    required this.destructive,
    required this.wish,
    required this.warning,
    required this.update,
    required this.edit,
    required this.confirm,
  });

  String cueFor(_AiDialogTone tone) => switch (tone) {
        _AiDialogTone.destructive => destructive,
        _AiDialogTone.wish => wish,
        _AiDialogTone.warning => warning,
        _AiDialogTone.update => update,
        _AiDialogTone.edit => edit,
        _AiDialogTone.confirm => confirm,
      };
}

const Map<AiCharacterId, _DialogVoiceSpec> _dialogVoices = {
  AiCharacterId.sakura: _DialogVoiceSpec(
    destructive: 'asks • Just making sure!',
    wish: 'asks • Ready to send wishes?',
    warning: 'says • Quick heads-up first!',
    update: 'says • New update ready!',
    edit: 'helps • Let\'s set this up!',
    confirm: 'asks • Are you sure?',
  ),
  AiCharacterId.hinata: _DialogVoiceSpec(
    destructive: 'asks • May I check with you?',
    wish: 'asks • Send these warm wishes?',
    warning: 'says • Please check this...',
    update: 'says • Soft update ready...',
    edit: 'helps • I\'ll help adjust this...',
    confirm: 'asks • Should we go ahead?',
  ),
  AiCharacterId.nami: _DialogVoiceSpec(
    destructive: 'asks • Want to be sure first!',
    wish: 'asks • Send these royal wishes?',
    warning: 'says • Hold on, quick check!',
    update: 'says • Update awaiting you!',
    edit: 'helps • Let\'s tune this cleanly!',
    confirm: 'asks • Ready to confirm?',
  ),
  AiCharacterId.makima: _DialogVoiceSpec(
    destructive: 'asks • Please confirm first.',
    wish: 'asks • Proceed with wishes?',
    warning: 'says • Review before continuing.',
    update: 'says • Update ready to install.',
    edit: 'helps • Adjust as you wish.',
    confirm: 'asks • Confirm your choice.',
  ),
};

/// Drop-in AI-companion-merged replacement for Material [AlertDialog] across Worship Chat.
///
/// Merges the active companion avatar (Sakura, Hinata, Nami, or Makima) seamlessly
/// onto the top-left corner of a glowing speech-bubble dialog card with
/// context-aware companion cues, overflow-safe scrolling, and automatic dark
/// neutral fallback when the AI companion is disabled in Settings.
class AiAlertDialog extends AlertDialog {
  final Color? accentColor;
  final IconData? badgeIcon;
  final String? companionCue;
  final double maxWidth;
  final Key? cardKey;

  const AiAlertDialog({
    super.key,
    super.icon,
    super.title,
    super.content,
    super.actions,
    super.titlePadding,
    super.contentPadding,
    super.actionsPadding,
    super.insetPadding,
    super.backgroundColor,
    super.shape,
    super.scrollable = false,
    this.accentColor,
    this.badgeIcon,
    this.companionCue,
    this.maxWidth = 430,
    this.cardKey,
  });

  @override
  Widget build(BuildContext context) {
    final hintBuffer = StringBuffer();
    _collectPlainText(title, hintBuffer, maxDepth: 6);
    if (hintBuffer.isNotEmpty) hintBuffer.write(' ');
    _collectPlainText(content, hintBuffer, maxDepth: 5);
    final mood = _inferMood(hintBuffer.toString());

    return AiCompanionDialogFrame(
      insetPadding: insetPadding,
      maxWidth: maxWidth,
      cardKey: cardKey,
      accentColor: accentColor ?? mood.defaultAccent,
      badgeIcon: badgeIcon ?? mood.defaultBadgeIcon,
      companionCue: companionCue,
      toneResolver: (character) => _dialogVoices[character]!.cueFor(mood.tone),
      mood: _avatarMoodForTone(mood.tone),
      backgroundColor: backgroundColor,
      body: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (icon != null || title != null)
              Padding(
                padding:
                    titlePadding ?? const EdgeInsets.fromLTRB(20, 14, 20, 4),
                child: DefaultTextStyle.merge(
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    height: 1.25,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (icon != null) ...[
                        Center(child: icon!),
                        const SizedBox(height: 10),
                      ],
                      ?title,
                    ],
                  ),
                ),
              ),
            if (content != null)
              Padding(
                padding:
                    contentPadding ?? const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                  child: content!,
                ),
              ),
            if (actions != null && actions!.isNotEmpty)
              Padding(
                padding:
                    actionsPadding ?? const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: actions!,
                  ),
                ),
              )
            else
              const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  static void _collectPlainText(
    Widget? widget,
    StringBuffer out, {
    required int maxDepth,
  }) {
    if (widget == null || maxDepth <= 0 || out.length > 260) return;

    if (widget is Text) {
      final data = widget.data;
      if (data != null && data.isNotEmpty) {
        out
          ..write(data)
          ..write(' ');
      }
      final span = widget.textSpan;
      if (span != null) {
        out
          ..write(span.toPlainText())
          ..write(' ');
      }
      return;
    }

    if (widget is SingleChildRenderObjectWidget && widget.child != null) {
      _collectPlainText(widget.child, out, maxDepth: maxDepth - 1);
    } else if (widget is ProxyWidget) {
      _collectPlainText(widget.child, out, maxDepth: maxDepth - 1);
    } else if (widget is MultiChildRenderObjectWidget) {
      for (final child in widget.children) {
        _collectPlainText(child, out, maxDepth: maxDepth - 1);
      }
    } else if (widget is StatelessWidget) {
      // Avoid invoking build() on arbitrary StatelessWidgets outside build phase;
      // top-level Row/Column/Padding/Text cover Worship Chat's dialog titles cleanly.
    }
  }

  static ({_AiDialogTone tone, Color? defaultAccent, IconData defaultBadgeIcon})
      _inferMood(String text) {
    final lower = text.toLowerCase();
    if (_matchesAny(lower, const [
      'delete',
      'remove',
      'clear',
      'reset',
      'sign out',
      'log out',
      'stop sharing',
      'crash',
      'erase',
      'permanently',
    ])) {
      return (
        tone: _AiDialogTone.destructive,
        defaultAccent: const Color(0xFFFF5252),
        defaultBadgeIcon: Icons.delete_outline_rounded,
      );
    }
    if (_matchesAny(lower, const ['wish', 'birthday', 'bday', 'devotion'])) {
      return (
        tone: _AiDialogTone.wish,
        defaultAccent: const Color(0xFFFFD700),
        defaultBadgeIcon: Icons.favorite_rounded,
      );
    }
    if (_matchesAny(lower, const [
      'duplicate',
      'permission',
      'warning',
      'skip',
      'required',
    ])) {
      return (
        tone: _AiDialogTone.warning,
        defaultAccent: const Color(0xFFFFB300),
        defaultBadgeIcon: Icons.warning_amber_rounded,
      );
    }
    if (_matchesAny(lower, const ['update available', 'required update', 'apk'])) {
      return (
        tone: _AiDialogTone.update,
        defaultAccent: tabColor,
        defaultBadgeIcon: Icons.system_update_rounded,
      );
    }
    if (_matchesAny(lower, const [
      'add ',
      'create',
      'edit',
      'rename',
      'new collection',
      'accent color',
      'sensitivity',
      'family',
      'download gallery',
    ])) {
      return (
        tone: _AiDialogTone.edit,
        defaultAccent: null,
        defaultBadgeIcon: Icons.auto_awesome_rounded,
      );
    }
    return (
      tone: _AiDialogTone.confirm,
      defaultAccent: null,
      defaultBadgeIcon: Icons.help_outline_rounded,
    );
  }

  static bool _matchesAny(String source, List<String> terms) {
    for (final term in terms) {
      if (source.contains(term)) return true;
    }
    return false;
  }

  static AiCompanionAvatarMood _avatarMoodForTone(_AiDialogTone tone) =>
      switch (tone) {
        _AiDialogTone.destructive ||
        _AiDialogTone.warning =>
          AiCompanionAvatarMood.concerned,
        _AiDialogTone.wish => AiCompanionAvatarMood.wishing,
        _AiDialogTone.update => AiCompanionAvatarMood.working,
        _AiDialogTone.edit => AiCompanionAvatarMood.thinking,
        _AiDialogTone.confirm => AiCompanionAvatarMood.idle,
      };
}

/// Shared speech-bubble dialog shell that merges the single floating AI companion
/// avatar seamlessly onto the dialog card's top-left corner when visible (and renders
/// a compact inline companion badge only when floating overlay is unavailable).
class AiCompanionDialogFrame extends StatefulWidget {
  final Widget body;
  final EdgeInsets? insetPadding;
  final double maxWidth;
  final Color? accentColor;
  final IconData badgeIcon;
  final String? companionCue;
  final String Function(AiCharacterId character)? toneResolver;
  final AiCompanionAvatarMood mood;
  final Color? backgroundColor;
  final Key? cardKey;

  const AiCompanionDialogFrame({
    super.key,
    required this.body,
    this.insetPadding,
    this.maxWidth = 430,
    this.accentColor,
    this.badgeIcon = Icons.help_outline_rounded,
    this.companionCue,
    this.toneResolver,
    this.mood = AiCompanionAvatarMood.idle,
    this.backgroundColor,
    this.cardKey,
  });

  @override
  State<AiCompanionDialogFrame> createState() => _AiCompanionDialogFrameState();
}

class _AiCompanionDialogFrameState extends State<AiCompanionDialogFrame>
    with WidgetsBindingObserver {
  final GlobalKey _cardGlobalKey = GlobalKey();
  late final int _dialogId = AiLiveTaskController.instance.nextDialogId();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    _scheduleAnchorSync(shouldDock: _lastShouldDock);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AiLiveTaskController.instance.clearDialogAnchor(_dialogId);
    super.dispose();
  }

  bool _lastShouldDock = false;

  void _scheduleAnchorSync({required bool shouldDock}) {
    _lastShouldDock = shouldDock;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctrl = AiLiveTaskController.instance;
      if (!shouldDock || !ctrl.floatingOverlayVisibleNotifier.value) {
        ctrl.clearDialogAnchor(_dialogId);
        return;
      }
      final box =
          _cardGlobalKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize || !box.attached) return;
      final globalTopLeft = box.localToGlobal(Offset.zero);
      ctrl.setDialogAnchor(
        AiDialogAnchorState(
          dialogId: _dialogId,
          cardGlobalRect: globalTopLeft & box.size,
          mood: widget.mood,
          accentColor: widget.accentColor,
          badgeIcon: widget.badgeIcon,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: widget.insetPadding ??
          const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: widget.maxWidth),
        child: ValueListenableBuilder<bool>(
          valueListenable:
              AiLiveTaskController.instance.floatingOverlayVisibleNotifier,
          builder: (context, floatingVisible, _) {
            return AiCompanionStateBuilder(
              builder: (context, aiEnabled, character) {
                if (!aiEnabled) {
                  _scheduleAnchorSync(shouldDock: false);
                  return Container(
                    key: widget.cardKey ?? const Key('app_dialog_neutral_card'),
                    decoration: BoxDecoration(
                      color: widget.backgroundColor ?? const Color(0xFF1A172B),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: (widget.accentColor ?? Colors.white)
                            .withValues(alpha: 0.16),
                        width: 1.1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.55),
                          blurRadius: 24,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Flexible(fit: FlexFit.loose, child: widget.body),
                      ],
                    ),
                  );
                }

                final mergeWithFloatingAvatar = floatingVisible;
                _scheduleAnchorSync(shouldDock: mergeWithFloatingAvatar);

                final profile = aiCharacterById(character);
                final effectiveAccent = widget.accentColor ?? profile.softColor;
                final palette = AiBubblePalette.fromCharacter(
                  profile,
                  effectiveAccent,
                );
                final resolvedCue = widget.companionCue ??
                    widget.toneResolver?.call(character) ??
                    _dialogVoices[character]!.confirm;

                const bubbleRadius = BorderRadius.only(
                  topLeft: Radius.circular(14),
                  topRight: Radius.circular(22),
                  bottomLeft: Radius.circular(22),
                  bottomRight: Radius.circular(22),
                );

                return Padding(
                  padding: const EdgeInsets.only(top: 22),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      KeyedSubtree(
                        key: _cardGlobalKey,
                        child: Container(
                          key: widget.cardKey ??
                              Key('app_dialog_ai_card_${profile.id.name}'),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [palette.surfaceStart, palette.surfaceEnd],
                            ),
                            borderRadius: bubbleRadius,
                            border: Border.all(
                              color: palette.borderColor,
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.56),
                                blurRadius: 24,
                                spreadRadius: 1,
                                offset: const Offset(0, 10),
                              ),
                              BoxShadow(
                                color:
                                    profile.primaryColor.withValues(alpha: 0.22),
                                blurRadius: 16,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: bubbleRadius,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Container(
                                  padding:
                                      const EdgeInsets.fromLTRB(76, 10, 14, 9),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        profile.primaryColor
                                            .withValues(alpha: 0.16),
                                        effectiveAccent.withValues(alpha: 0.05),
                                      ],
                                    ),
                                  ),
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        '🖤 ${profile.shortName} $resolvedCue',
                                        style: TextStyle(
                                          color: profile.softColor,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.15,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: profile.primaryColor
                                              .withValues(alpha: 0.16),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          border: Border.all(
                                            color: profile.primaryColor
                                                .withValues(alpha: 0.36),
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
                                Container(
                                  height: 0.9,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        profile.primaryColor
                                            .withValues(alpha: 0.45),
                                        effectiveAccent.withValues(alpha: 0.2),
                                        Colors.transparent,
                                      ],
                                    ),
                                  ),
                                ),
                                Flexible(
                                  fit: FlexFit.loose,
                                  child: widget.body,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (!mergeWithFloatingAvatar)
                        Positioned(
                          top: -22,
                          left: 16,
                          child: Container(
                            padding: const EdgeInsets.all(2.5),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              color: const Color(0xFF141122),
                              boxShadow: [
                                BoxShadow(
                                  color: profile.primaryColor
                                      .withValues(alpha: 0.34),
                                  blurRadius: 12,
                                  spreadRadius: 0.5,
                                ),
                              ],
                            ),
                            child: AiBubbleProfileAvatar(
                              avatarKey:
                                  Key('app_dialog_ai_avatar_${profile.id.name}'),
                              imageKey: ValueKey('dialog_${profile.assetPath}'),
                              profile: profile,
                              accentColor: effectiveAccent,
                              badgeIcon: widget.badgeIcon,
                              size: 50,
                              mood: widget.mood,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
