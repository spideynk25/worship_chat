import 'dart:async';
import 'dart:developer';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/adapters.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/providers/mutable_state_notifier.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/widgets/chat_unavailable_screen.dart';
import 'package:worship_chat/common/utils/active_chat_notifier.dart';
import 'package:worship_chat/common/utils/file_messages.dart';
import 'package:worship_chat/common/utils/firebase_notification_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/chat_status_indicator.dart';
import 'package:worship_chat/common/widgets/skeleton_loader.dart';
import 'package:worship_chat/common/widgets/user_avatar.dart';
import 'package:worship_chat/features/auth/controller/auth_controller.dart';
import 'package:worship_chat/features/chat/controller/chat_controller.dart';
import 'package:worship_chat/features/chat/screens/user_info_screen.dart';
import 'package:worship_chat/features/chat/widgets/chat_power_ups.dart';
import 'package:worship_chat/features/chat/widgets/one_to_one_bottom_chat_field_widget.dart';
import 'package:worship_chat/features/home/screens/home_screen.dart';
import 'package:worship_chat/models/user_model.dart';
import 'package:worship_chat/features/chat/widgets/one_to_one_chat_list_widget.dart';

final displayImageProvider =
    NotifierProvider<MutableStateNotifier<bool>, bool>(
      () => MutableStateNotifier<bool>(() => true),
    );

class OneToOneChatScreen extends ConsumerStatefulWidget {
  static const String routeName = '/mobile-chat-screen';
  final String name;
  final String uid;
  final String fcmToken;
  final String? profilePic;
  final bool? unseenCount;
  final String? chatBackgroundUrl;

  const OneToOneChatScreen({
    super.key,
    required this.name,
    required this.uid,
    required this.fcmToken,
    required this.unseenCount,
    required this.profilePic,
    required this.chatBackgroundUrl,
  });

  @override
  ConsumerState<ConsumerStatefulWidget> createState() =>
      _OneToOneChatScreenState();
}

class _OneToOneChatScreenState extends ConsumerState<OneToOneChatScreen>
    with WidgetsBindingObserver {
  // Cache the typing stream once so ref.watch is never called inside build().
  // Calling ref.watch(chatControllerProvider) in build() re-runs the full
  // build whenever a message is sent, causing the whole screen to blink.
  Stream<bool> _typingStream = Stream.value(false);
  Stream<UserModel> _peerUserStream = const Stream.empty();
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _backgroundSubscription;
  String? _currentChatBackgroundUrl;
  final ChatPowerUpController _powerUpController = ChatPowerUpController();
  AuthController? _authController;
  ChatController? _chatController;
  bool _isActiveInTree = true;

  @override
  void initState() {
    super.initState();
    _currentChatBackgroundUrl = widget.chatBackgroundUrl;
    _loadCachedBackground();
    if (!AppCapabilities.current.chatEnabled) return;
    _authController = ref.read(authControllerProvider);
    _chatController = ref.read(chatControllerProvider);
    WidgetsBinding.instance.addObserver(this);
    ActiveChatNotifier.instance.enter(widget.uid, chatName: widget.name);
    FirebaseNotificationService.cancelNotificationsForChat(
      widget.uid,
      chatName: widget.name,
    );
    // Initialise typing stream directly (ref is available in initState for
    // ConsumerStatefulWidget). Using ref.read (not watch) means
    // chatControllerProvider notifications will NOT trigger build().
    _typingStream = _chatController!.getTypingStatus(widget.uid);
    _peerUserStream = _authController!.userDataById(widget.uid);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(displayOrHideImage());
    });

    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    if (currentUserId != null) {
      _backgroundSubscription = FirebaseFirestore.instance
          .collection('users')
          .doc(currentUserId)
          .collection('chats')
          .doc(widget.uid)
          .snapshots()
          .listen((snapshot) {
            if (snapshot.exists && mounted) {
              final data = snapshot.data();
              final bg = data?['chatBackgroundUrl']?.toString();
              if (bg != null && bg.isNotEmpty && bg != _currentChatBackgroundUrl) {
                setState(() {
                  _currentChatBackgroundUrl = bg;
                });
                SharedPreferences.getInstance().then((prefs) {
                  prefs.setString('chat_bg_${widget.uid}', bg);
                }).catchError((_) {});
              }
            }
          });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isActiveInTree) return;
      _authController?.setUserState(true);
      FirebaseNotificationService.cancelNotificationsForChat(
        widget.uid,
        chatName: widget.name,
      );
      _chatController?.markChatAsSeen(widget.uid);
    });
  }

  @override
  void didUpdateWidget(covariant OneToOneChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid && AppCapabilities.current.chatEnabled) {
      _typingStream = _chatController!.getTypingStatus(widget.uid);
      _peerUserStream = _authController!.userDataById(widget.uid);
    }
  }

  @override
  void activate() {
    super.activate();
    _isActiveInTree = true;
  }

  @override
  void deactivate() {
    _isActiveInTree = false;
    super.deactivate();
  }

  Future<void> _loadCachedBackground() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedBg = prefs.getString('chat_bg_${widget.uid}');
      if (cachedBg != null && cachedBg.isNotEmpty && mounted) {
        if (_currentChatBackgroundUrl != cachedBg) {
          setState(() {
            _currentChatBackgroundUrl = cachedBg;
          });
        }
      } else if (widget.chatBackgroundUrl != null && widget.chatBackgroundUrl!.isNotEmpty) {
        prefs.setString('chat_bg_${widget.uid}', widget.chatBackgroundUrl!);
      }
    } catch (e) {
      log('Error loading cached chat background: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (!AppCapabilities.current.chatEnabled || !mounted || !_isActiveInTree) {
      return;
    }
    if (state == AppLifecycleState.resumed) {
      _authController?.setUserState(true);
      ActiveChatNotifier.instance.enter(widget.uid, chatName: widget.name);
      FirebaseNotificationService.cancelNotificationsForChat(
        widget.uid,
        chatName: widget.name,
      );
      _chatController?.markChatAsSeen(widget.uid);
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      _authController?.setUserState(false);
    }
  }

  @override
  void dispose() {
    _powerUpController.dispose();
    _backgroundSubscription?.cancel();
    if (!AppCapabilities.current.chatEnabled) {
      super.dispose();
      return;
    }
    WidgetsBinding.instance.removeObserver(this);
    ActiveChatNotifier.instance.leave();
    FirebaseNotificationService.cancelNotificationsForChat(
      widget.uid,
      chatName: widget.name,
    );
    super.dispose();
  }

  Future<void> displayOrHideImage() async {
    final displayImage = await readDisplayImagePreference();
    if (!mounted) return;
    runSafelyAfterBuild(
      () => mounted,
      () => ref.read(displayImageProvider.notifier).set(displayImage),
    );
  }

  Future<File?> _cropImage(File imageFile) async {
    try {
      final screenSize = MediaQuery.of(context).size;
      final padding = MediaQuery.of(context).padding;
      const appBarHeight = kToolbarHeight;
      const bottomChatHeight = 70.0;

      final usableHeight =
          screenSize.height -
          padding.top -
          padding.bottom -
          appBarHeight -
          bottomChatHeight;
      final usableWidth = screenSize.width;
      final aspectRatio = usableWidth / usableHeight;

      CroppedFile? croppedFile = await ImageCropper().cropImage(
        sourcePath: imageFile.path,
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 100,
        aspectRatio: CropAspectRatio(ratioX: aspectRatio, ratioY: 1),
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Crop Background Image',
            toolbarColor: appBarColor,
            toolbarWidgetColor: Colors.white,
            backgroundColor: Colors.black,
            activeControlsWidgetColor: tabColor,
            initAspectRatio: CropAspectRatioPreset.original,
            lockAspectRatio: false,
            hideBottomControls: true,
            showCropGrid: true,
            dimmedLayerColor: Colors.black.withValues(alpha: 0.8),
            cropFrameColor: Colors.white,
            cropGridColor: Colors.white.withValues(alpha: 0.5),
            cropFrameStrokeWidth: 2,
            cropGridRowCount: 3,
            cropGridColumnCount: 3,
          ),
          IOSUiSettings(
            title: 'Crop Background Image',
            doneButtonTitle: 'Done',
            cancelButtonTitle: 'Cancel',
            aspectRatioLockEnabled: false,
            resetAspectRatioEnabled: true,
            aspectRatioPickerButtonHidden: false,
          ),
        ],
      );

      if (croppedFile != null) return File(croppedFile.path);
      return null;
    } catch (e) {
      log('Error cropping image: $e');
      if (mounted) {
        AppSnackBar.error(context, 'Error cropping image: $e');
      }
      return null;
    }
  }

  Future<void> selectImageForBackground(
    WidgetRef ref,
    BuildContext context,
  ) async {
    File? image = await pickImageFromGallery(context);
    if (image == null) return;

    File? croppedImage = await _cropImage(image);
    if (croppedImage == null) return;

    if (mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const PopScope(
          canPop: false,
          child: AiCompanionDialogFrame(
            companionCue: 'is setting wallpaper...',
            badgeIcon: Icons.wallpaper_rounded,
            maxWidth: 300,
            body: Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text(
                    'Updating chat wallpaper...',
                    style: TextStyle(color: Colors.white, fontSize: 13.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    try {
      String? imageUrl = await uploadImageToCloudinary(croppedImage, "others");
      if (mounted) Navigator.pop(context);

      if (imageUrl != null) {
        if (!mounted) return;
        setState(() {
          _currentChatBackgroundUrl = imageUrl;
        });
        SharedPreferences.getInstance().then((prefs) {
          prefs.setString('chat_bg_${widget.uid}', imageUrl);
        }).catchError((_) {});

        // Automatically ensure background is visible when user sets a new wallpaper
        if (!ref.read(displayImageProvider)) {
          Box displayImageBox = Hive.isBoxOpen('displayImage')
              ? Hive.box('displayImage')
              : await Hive.openBox('displayImage');
          await displayImageBox.put('displayImage', true);
          if (!mounted) return;
          ref.read(displayImageProvider.notifier).set(true);
        }

        if (!mounted) return;
        await ref
            .read(chatControllerProvider)
            .updateChatBackground(widget.uid, imageUrl);
        if (mounted) {
          AppSnackBar.success(
            context,
            'Background updated successfully!',
          );
        }
      } else {
        if (mounted) {
          AppSnackBar.error(context, 'Failed to upload image');
        }
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        AppSnackBar.error(context, 'Error uploading image: $e');
      }
      log('Error uploading cropped image: $e');
    }
  }

  Future<void> showOrHideChatBackgroundImage() async {
    Box displayImageBox;
    if (!Hive.isBoxOpen('displayImage')) {
      displayImageBox = await Hive.openBox('displayImage');
    } else {
      displayImageBox = Hive.box('displayImage');
    }
    if (!mounted) return;
    final currentDisplayImage = ref.read(displayImageProvider);
    await displayImageBox.put('displayImage', !currentDisplayImage);
    if (!mounted) return;
    ref.read(displayImageProvider.notifier).set(!currentDisplayImage);
  }

  // ✅ Navigate to user info screen
  void _openUserInfo({String? name, String? pic}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => UserInfoScreen(
          userId: widget.uid,
          profilePic: pic ?? widget.profilePic ?? '',
          name: name ?? widget.name,
        ),
      ),
    );
  }

  void _handleBack() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const HomeScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AppCapabilities.current.chatEnabled) return const ChatUnavailableScreen();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBack();
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 64,
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: appBarColor,
          automaticallyImplyLeading: false,
          leadingWidth: 0,
          titleSpacing: 0,
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(0.6),
            child: Container(
              color: dividerColor.withValues(alpha: 0.5),
              height: 0.6,
            ),
          ),
          title: Padding(
            padding: const EdgeInsets.only(left: 4, right: 4),
            child: Row(
              children: [
                IconButton(
                  alignment: Alignment.centerLeft,
                  onPressed: _handleBack,
                  icon: const Icon(CupertinoIcons.back, size: 24),
                  padding: const EdgeInsets.only(left: 6, right: 4),
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 44),
                  tooltip: 'Back',
                ),
              Expanded(
                child: StreamBuilder<UserModel>(
                  stream: _peerUserStream,
                  builder: (context, snapshot) {
                    final user = snapshot.data;
                    final displayName =
                        (user?.name != null && user!.name!.isNotEmpty)
                            ? user.name!
                            : widget.name;
                    final displayPic =
                        resolveLiveUserProfilePic(user, widget.profilePic);

                    // Show skeleton only if both display name and profile are empty while connecting
                    if (displayName.isEmpty &&
                        (displayPic == null || displayPic.isEmpty) &&
                        snapshot.connectionState == ConnectionState.waiting) {
                      return const ChatAppBarSkeleton();
                    }

                    return GestureDetector(
                      onTap: () => _openUserInfo(
                        name: displayName,
                        pic: displayPic,
                      ),
                      behavior: HitTestBehavior.opaque,
                      child: Row(
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: user?.isOnline == true
                                    ? const Color(0xFF00E676)
                                        .withValues(alpha: 0.5)
                                    : Colors.white.withValues(alpha: 0.14),
                                width: 1.5,
                              ),
                              boxShadow: user?.isOnline == true
                                  ? [
                                      BoxShadow(
                                        color: const Color(0xFF00E676)
                                            .withValues(alpha: 0.22),
                                        blurRadius: 6,
                                        spreadRadius: 0.5,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: UserAvatar(
                              url: displayPic,
                              radius: 20,
                              isOnline: user?.isOnline,
                              showOnlineIndicator: user?.isOnline == true,
                              borderColor: appBarColor,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayName,
                                  style: const TextStyle(
                                    fontSize: 16.0,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.15,
                                    color: Colors.white,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                if (!snapshot.hasData && user == null)
                                  ShimmerEffect(
                                    child: Container(
                                      width: 44,
                                      height: 9,
                                      margin: const EdgeInsets.only(top: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.white24,
                                        borderRadius:
                                            BorderRadius.circular(4),
                                      ),
                                    ),
                                  )
                                else
                                  AppBarStatusSubtitle(
                                    isOnline: user?.isOnline == true,
                                    lastSeen: user?.lastSeen,
                                    accentColor: tabColor,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        actions: [
          Consumer(
            builder: (context, ref, _) {
              final displayImage = ref.watch(displayImageProvider);
              return PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert),
                padding: const EdgeInsets.only(left: 2, right: 8),
                constraints: const BoxConstraints(minWidth: 36, minHeight: 40),
                tooltip: 'More options',
                color: const Color(0xFF161622),
                elevation: 8,
                offset: const Offset(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: Colors.white.withValues(alpha: 0.12),
                    width: 0.8,
                  ),
                ),
                onSelected: (value) {
                  switch (value) {
                    case 'search_messages':
                      _powerUpController.toggleSearch();
                      break;
                    case 'pinned_messages':
                      PinnedMessagesBanner.showPinnedMessagesSheet(
                        context,
                        controller: _powerUpController,
                        accentColor: tabColor,
                        onUnpin: (id) async {
                          ref.read(chatControllerProvider).togglePinMessage(
                                messageId: id,
                                receiverUserId: widget.uid,
                                pin: false,
                              );
                        },
                      );
                      break;
                    case 'change_background':
                      selectImageForBackground(ref, context);
                      break;
                    case 'toggle_background':
                      showOrHideChatBackgroundImage();
                      break;
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem<String>(
                    value: 'search_messages',
                    height: 42,
                    child: Row(
                      children: [
                        Icon(
                          _powerUpController.searchOpenNotifier.value
                              ? Icons.search_off_rounded
                              : Icons.search_rounded,
                          size: 19,
                          color: _powerUpController.searchOpenNotifier.value
                              ? tabColor
                              : Colors.white70,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          _powerUpController.searchOpenNotifier.value
                              ? 'Close Search'
                              : 'Search Messages',
                          style: const TextStyle(
                            fontSize: 13.5,
                            color: Colors.white,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const PopupMenuItem<String>(
                    value: 'pinned_messages',
                    height: 42,
                    child: Row(
                      children: [
                        Icon(
                          Icons.push_pin_outlined,
                          size: 19,
                          color: Color(0xFFFFD700),
                        ),
                        SizedBox(width: 12),
                        Text(
                          'Pinned Messages',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: Colors.white,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'change_background',
                    height: 42,
                    child: Row(
                      children: [
                        const Icon(
                          CupertinoIcons.photo_on_rectangle,
                          size: 19,
                          color: Colors.white70,
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Change Background',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: Colors.white,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'toggle_background',
                    height: 42,
                    child: Row(
                      children: [
                        Icon(
                          displayImage
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 19,
                          color: Colors.white70,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          displayImage
                              ? 'Hide Background'
                              : 'Show Background',
                          style: const TextStyle(
                            fontSize: 13.5,
                            color: Colors.white,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          Consumer(
            builder: (context, ref, child) {
              final displayImage = ref.watch(displayImageProvider);
              final activeBackgroundUrl = sanitizeMediaUrl(
                _currentChatBackgroundUrl ?? widget.chatBackgroundUrl,
              );
              final bgProvider = safeNetworkImageProvider(activeBackgroundUrl);
              return bgProvider != null && displayImage
                  ? Container(
                      width: double.infinity,
                      height: double.infinity,
                      decoration: BoxDecoration(
                        image: DecorationImage(
                          image: bgProvider,
                          fit: BoxFit.cover,
                          onError: (_, _) {},
                        ),
                      ),
                    )
                  : const SizedBox.shrink();
            },
          ),
          Column(
            children: [
              ChatSearchToolbar(
                controller: _powerUpController,
                accentColor: tabColor,
              ),
              PinnedMessagesBanner(
                controller: _powerUpController,
                accentColor: tabColor,
                onUnpin: (id) async {
                  ref.read(chatControllerProvider).togglePinMessage(
                        messageId: id,
                        receiverUserId: widget.uid,
                        pin: false,
                      );
                },
              ),
              Expanded(
                child: OneToOneChatListWidget(
                  receiverUserId: widget.uid,
                  profilePic: widget.profilePic ?? "",
                  peerName: widget.name,
                  powerUpController: _powerUpController,
                ),
              ),
              // Floating in-chat typing bubble
              StreamBuilder<bool>(
                stream: _typingStream,
                builder: (context, snapshot) {
                  final isTyping = snapshot.data ?? false;
                  return LiveUserProfileBuilder(
                    userId: widget.uid,
                    fallbackUrl: widget.profilePic,
                    fallbackName: widget.name,
                    builder: (context, livePic, liveName, _) =>
                        InChatTypingBubble(
                      isTyping: isTyping,
                      userName: liveName,
                      profilePic: livePic,
                      accentColor: tabColor,
                    ),
                  );
                },
              ),
              OneToOneBottomChatFieldWidget(
                receiverUserId: widget.uid,
                fcmToken: widget.fcmToken,
                unseenCount: widget.unseenCount,
                chatBackgroundUrl: _currentChatBackgroundUrl ?? widget.chatBackgroundUrl,
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
}
