import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';

/// Smooth, finger-tracking horizontal swipe-to-reply wrapper.
///
/// Tracks the user's horizontal drag 1:1 up to [triggerDistance] with gentle
/// rubber-band resistance beyond it, reveals a scaling reply badge with a
/// subtle haptic tick at activation, triggers the callback immediately upon
/// release, and springs smoothly back via GPU-composited translation.
class SmoothSwipeToReply extends StatefulWidget {
  final Widget child;
  final VoidCallback? onRightSwipe;
  final VoidCallback? onLeftSwipe;
  final double triggerDistance;
  final double maxDragDistance;
  final Color? accentColor;

  const SmoothSwipeToReply({
    super.key,
    required this.child,
    this.onRightSwipe,
    this.onLeftSwipe,
    this.triggerDistance = 52.0,
    this.maxDragDistance = 80.0,
    this.accentColor,
  });

  @override
  State<SmoothSwipeToReply> createState() => _SmoothSwipeToReplyState();
}

class _SmoothSwipeToReplyState extends State<SmoothSwipeToReply>
    with SingleTickerProviderStateMixin {
  late final AnimationController _resetController;
  Animation<double>? _resetAnimation;

  double _rawDragOffset = 0.0;
  double _displayOffset = 0.0;
  bool _didReachThreshold = false;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    _resetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 210),
    )..addListener(() {
        final anim = _resetAnimation;
        if (anim != null && mounted) {
          setState(() {
            _displayOffset = anim.value;
          });
        }
      });
  }

  @override
  void dispose() {
    _resetController.dispose();
    super.dispose();
  }

  bool get _hasAnySwipe =>
      widget.onRightSwipe != null || widget.onLeftSwipe != null;

  double _applyRubberBand(double raw) {
    if (raw == 0.0) return 0.0;
    final sign = raw.sign;
    final absRaw = raw.abs();
    final threshold = widget.triggerDistance;
    final maxDrag = widget.maxDragDistance;
    if (absRaw <= threshold) {
      return raw;
    }
    final extra = absRaw - threshold;
    final headRoom = (maxDrag - threshold).clamp(8.0, 60.0);
    final damped = threshold + headRoom * (extra / (extra + headRoom * 1.4));
    return sign * damped;
  }

  double _clampRaw(double raw) {
    final minOffset = widget.onLeftSwipe != null ? -widget.maxDragDistance * 1.8 : 0.0;
    final maxOffset = widget.onRightSwipe != null ? widget.maxDragDistance * 1.8 : 0.0;
    return raw.clamp(minOffset, maxOffset);
  }

  void _onDragStart(DragStartDetails details) {
    if (!_hasAnySwipe) return;
    _resetController.stop();
    _isDragging = true;
    _rawDragOffset = _displayOffset;
    _didReachThreshold = _rawDragOffset.abs() >= widget.triggerDistance;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!_hasAnySwipe || !_isDragging) return;
    final nextRaw = _clampRaw(_rawDragOffset + details.delta.dx);
    final reachedNow = nextRaw.abs() >= widget.triggerDistance;
    if (reachedNow && !_didReachThreshold) {
      _didReachThreshold = true;
      HapticFeedback.lightImpact();
    } else if (!reachedNow && _didReachThreshold) {
      _didReachThreshold = false;
    }
    setState(() {
      _rawDragOffset = nextRaw;
      _displayOffset = _applyRubberBand(nextRaw);
    });
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_isDragging) return;
    _isDragging = false;

    final velocityX = details.primaryVelocity ?? 0.0;
    final absRaw = _rawDragOffset.abs();
    final flingRight =
        velocityX > 520 && _rawDragOffset > 14 && widget.onRightSwipe != null;
    final flingLeft =
        velocityX < -520 && _rawDragOffset < -14 && widget.onLeftSwipe != null;

    final shouldTrigger = absRaw >= widget.triggerDistance || flingRight || flingLeft;
    if (shouldTrigger) {
      if (!_didReachThreshold) {
        HapticFeedback.lightImpact();
      }
      if (_rawDragOffset > 0 && widget.onRightSwipe != null) {
        widget.onRightSwipe!();
      } else if (_rawDragOffset < 0 && widget.onLeftSwipe != null) {
        widget.onLeftSwipe!();
      }
    }

    _animateBackToRest();
  }

  void _onDragCancel() {
    if (!_isDragging) return;
    _isDragging = false;
    _didReachThreshold = false;
    _animateBackToRest();
  }

  void _animateBackToRest() {
    _rawDragOffset = 0.0;
    _didReachThreshold = false;
    if (_displayOffset == 0.0) return;

    _resetAnimation = Tween<double>(
      begin: _displayOffset,
      end: 0.0,
    ).animate(
      CurvedAnimation(
        parent: _resetController,
        curve: Curves.easeOutCubic,
      ),
    );
    _resetController.forward(from: 0.0);
  }

  Widget _buildReplyBadge(double progress, bool isActive) {
    final color = widget.accentColor ?? tabColor;
    final scale = (0.45 + 0.55 * progress) * (isActive ? 1.08 : 1.0);
    return Opacity(
      opacity: progress.clamp(0.0, 1.0),
      child: Transform.scale(
        scale: scale,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: isActive
                ? color.withValues(alpha: 0.28)
                : Colors.white.withValues(alpha: 0.10),
            shape: BoxShape.circle,
            border: Border.all(
              color: isActive
                  ? color.withValues(alpha: 0.85)
                  : Colors.white.withValues(alpha: 0.22),
              width: 1.2,
            ),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.35),
                      blurRadius: 10,
                    ),
                  ]
                : null,
          ),
          child: Icon(
            Icons.reply_rounded,
            size: 18,
            color: isActive ? Colors.white : Colors.white70,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasAnySwipe) {
      return widget.child;
    }

    final absOffset = _displayOffset.abs();
    final showBadge = absOffset > 1.0;
    final progress = (absOffset / widget.triggerDistance).clamp(0.0, 1.0);
    final isActive = progress >= 1.0;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: _onDragStart,
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
      onHorizontalDragCancel: _onDragCancel,
      child: Stack(
        alignment: Alignment.center,
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          if (showBadge)
            Positioned(
              left: _displayOffset > 0 ? 10 : null,
              right: _displayOffset < 0 ? 10 : null,
              child: _buildReplyBadge(progress, isActive),
            ),
          Transform.translate(
            offset: Offset(_displayOffset, 0.0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}
