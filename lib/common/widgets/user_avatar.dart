import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/features/auth/controller/auth_controller.dart';
import 'package:worship_chat/models/user_model.dart';

/// A consistent circular avatar used across every screen.
///
/// Always renders as a perfect circle with [radius].
/// Uses [CachedNetworkImage] so images are cached and never re-fetched.
/// Falls back to a person icon if [url] is null/empty or fails to load.
class UserAvatar extends StatelessWidget {
  final String? url;
  final double radius;
  final Color? backgroundColor;
  final bool? isOnline;
  final bool showOnlineIndicator;
  final Color? borderColor;

  const UserAvatar({
    super.key,
    required this.url,
    this.radius = 20,
    this.backgroundColor,
    this.isOnline,
    this.showOnlineIndicator = false,
    this.borderColor,
  });

  /// Sanitizes any profile picture URL: trims whitespace, skips "null",
  /// and automatically upgrades insecure http:// to https:// so Android/iOS
  /// network security policies do not block cleartext image loading.
  static String? sanitizeUrl(String? raw) => sanitizeMediaUrl(raw);

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ?? tabColor.withValues(alpha: 0.12);
    final double size = radius * 2;
    final cleanUrl = sanitizeUrl(url);

    final avatarWidget = ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: (cleanUrl != null && cleanUrl.isNotEmpty)
            ? CachedNetworkImage(
                imageUrl: cleanUrl,
                width: size,
                height: size,
                fit: BoxFit.cover,
                memCacheWidth: (size * 2).toInt(),
                memCacheHeight: (size * 2).toInt(),
                // Show a coloured circle while loading
                placeholder: (_, _) => _fallback(bg, size),
                errorWidget: (context, errorUrl, error) {
                  debugPrint('⚠️ UserAvatar CachedNetworkImage failed for $errorUrl: $error');
                  return _fallback(bg, size);
                },
              )
            : _fallback(bg, size),
      ),
    );

    if (!showOnlineIndicator || isOnline == null) {
      return avatarWidget;
    }

    final badgeSize = (radius * 0.55).clamp(8.0, 14.0);
    final rimColor = borderColor ?? appBarColor;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatarWidget,
        Positioned(
          bottom: 0,
          right: 0,
          child: Container(
            width: badgeSize,
            height: badgeSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isOnline == true
                  ? const Color(0xFF00E676)
                  : const Color(0xFF757575),
              border: Border.all(
                color: rimColor,
                width: (badgeSize * 0.18).clamp(1.5, 2.5),
              ),
              boxShadow: isOnline == true
                  ? [
                      BoxShadow(
                        color: const Color(0xFF00E676).withValues(alpha: 0.6),
                        blurRadius: 4,
                      ),
                    ]
                  : null,
            ),
          ),
        ),
      ],
    );
  }

  Widget _fallback(Color bg, double size) {
    return Container(
      width: size,
      height: size,
      color: bg,
      child: Icon(
        Icons.person_rounded,
        color: tabColor.withValues(alpha: 0.6),
        size: size * 0.55,
      ),
    );
  }
}

/// Resolves the freshest profile picture URL from a live [UserModel], falling
/// back to [fallbackUrl] only before live user data is available (or if
/// [liveUser.profilePic] itself is null). When the user removes their photo
/// (`profilePic == ''`), returns `null` rather than a stale fallback.
String? resolveLiveUserProfilePic(UserModel? liveUser, String? fallbackUrl) {
  if (liveUser != null) {
    final livePic = liveUser.profilePic?.trim();
    if (livePic != null) {
      return livePic.isNotEmpty ? UserAvatar.sanitizeUrl(livePic) : null;
    }
  }
  return UserAvatar.sanitizeUrl(fallbackUrl);
}

/// Resolves the freshest display name from [liveUser] with [fallbackName].
String resolveLiveUserDisplayName(UserModel? liveUser, String fallbackName) {
  final liveName = liveUser?.name?.trim();
  if (liveName != null && liveName.isNotEmpty) return liveName;
  return fallbackName;
}

bool _hasProviderScope(BuildContext context) {
  try {
    ProviderScope.containerOf(context, listen: false);
    return true;
  } catch (_) {
    return false;
  }
}

/// Subscribes to live Firestore/Hive updates for [userId] (via
/// [userByIdStreamProvider]) and passes resolved profile pic, display name,
/// and optional [UserModel] into [builder]. Safe outside [ProviderScope].
class LiveUserProfileBuilder extends StatelessWidget {
  final String userId;
  final String? fallbackUrl;
  final String fallbackName;
  final Widget Function(
    BuildContext context,
    String? profilePicUrl,
    String displayName,
    UserModel? liveUser,
  ) builder;

  const LiveUserProfileBuilder({
    super.key,
    required this.userId,
    this.fallbackUrl,
    this.fallbackName = '',
    required this.builder,
  });

  @override
  Widget build(BuildContext context) {
    final cleanUid = userId.trim();
    if (cleanUid.isEmpty || !_hasProviderScope(context)) {
      return builder(
        context,
        UserAvatar.sanitizeUrl(fallbackUrl),
        fallbackName,
        null,
      );
    }
    return Consumer(
      builder: (context, ref, _) {
        final liveUser = ref.watch(userByIdStreamProvider(cleanUid)).value;
        return builder(
          context,
          resolveLiveUserProfilePic(liveUser, fallbackUrl),
          resolveLiveUserDisplayName(liveUser, fallbackName),
          liveUser,
        );
      },
    );
  }
}

/// Drop-in live-updating wrapper around [UserAvatar] that listens to
/// [userByIdStreamProvider] so profile photo edits by any user reflect
/// immediately across groups, chats, contacts, statuses, and sheets.
class LiveUserAvatar extends StatelessWidget {
  final String userId;
  final String? fallbackUrl;
  final double radius;
  final Color? backgroundColor;
  final bool? isOnline;
  final bool showOnlineIndicator;
  final Color? borderColor;

  const LiveUserAvatar({
    super.key,
    required this.userId,
    this.fallbackUrl,
    this.radius = 20,
    this.backgroundColor,
    this.isOnline,
    this.showOnlineIndicator = false,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return LiveUserProfileBuilder(
      userId: userId,
      fallbackUrl: fallbackUrl,
      builder: (context, profilePicUrl, _, liveUser) {
        return UserAvatar(
          url: profilePicUrl,
          radius: radius,
          backgroundColor: backgroundColor,
          isOnline: isOnline ?? liveUser?.isOnline,
          showOnlineIndicator: showOnlineIndicator,
          borderColor: borderColor,
        );
      },
    );
  }
}

/// Safe [CircleAvatar] wrapper that upgrades legacy `http://` URLs via
/// [safeNetworkImageProvider], caches with [CachedNetworkImageProvider],
/// and suppresses unhandled image codec exceptions via [onBackgroundImageError].
class SafeNetworkCircleAvatar extends StatelessWidget {
  final String? imageUrl;
  final double radius;
  final Color? backgroundColor;
  final Widget? fallbackChild;

  const SafeNetworkCircleAvatar({
    super.key,
    required this.imageUrl,
    required this.radius,
    this.backgroundColor,
    this.fallbackChild,
  });

  @override
  Widget build(BuildContext context) {
    final bgImage = safeNetworkImageProvider(imageUrl);
    return CircleAvatar(
      radius: radius,
      backgroundColor: backgroundColor,
      backgroundImage: bgImage,
      onBackgroundImageError: bgImage != null ? (_, _) {} : null,
      child: bgImage == null ? fallbackChild : null,
    );
  }
}
