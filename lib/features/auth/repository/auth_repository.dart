import 'dart:async';
import 'dart:developer';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/adapters.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/fcm_token_manager.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/cloudinary_storage_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/features/auth/screens/login_screen.dart';
import 'package:worship_chat/features/auth/controller/auth_controller.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';
import 'package:worship_chat/features/home/screens/home_screen.dart';
import 'package:worship_chat/models/user_model.dart';

final authRepositoryProvider = Provider(
  (ref) => AuthRepository(
    auth: FirebaseAuth.instance,
    firestore: FirebaseFirestore.instance,
  ),
);

class AuthRepository {
  final FirebaseAuth auth;
  final FirebaseFirestore firestore;
  AuthRepository({required this.auth, required this.firestore});

  String? _normalizeHttpsUrl(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://')) {
      return trimmed.replaceFirst('http://', 'https://');
    }
    return trimmed;
  }

  Future<void> _saveUserToHive(UserModel user) async {
    await cacheCurrentUserSafely(user);
    final uid = user.uid?.trim() ?? '';
    if (uid.isNotEmpty) {
      await cacheUserInHiveSafely(uid, user);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cached_current_user_pic', user.profilePic ?? '');
    } catch (_) {}
  }

  Future<UserModel?> getCurrentUserData() async {
    final userId = auth.currentUser?.uid ?? (Hive.isBoxOpen('userBox') ? Hive.box<UserModel>('userBox').get('currentUser')?.uid : null);
    if (userId == null) return null;
    try {
      var userData = await firestore
          .collection('users')
          .doc(userId)
          .get();
      // A previous account's in-flight read must not overwrite the new cache.
      if (auth.currentUser?.uid != null && auth.currentUser?.uid != userId) return null;
      UserModel? user;
      if (userData.data() != null) {
        user = UserModel.fromMap(userData.data()!);
        await _saveUserToHive(user); // Save to Hive
      }
      return user ?? (Hive.isBoxOpen('userBox') ? Hive.box<UserModel>('userBox').get('currentUser') : null);
    } catch (_) {
      if (Hive.isBoxOpen('userBox')) {
        return Hive.box<UserModel>('userBox').get('currentUser');
      }
      return null;
    }
  }

  Future<void> registerWithEmail(
    BuildContext context,
    String name,
    String userName,
    String email,
    String password,
  ) async {
    try {
      // 🔍 Check if username already exists in Firestore
      final usernameQuery = await firestore
          .collection('users')
          .where('userName', isEqualTo: userName)
          .get();

      if (usernameQuery.docs.isNotEmpty) {
        AppSnackBar.error(
          context,
          'Username is already taken. Please choose another.',
        );
        return;
      }

      // 👤 Create user with Firebase Auth
      final response = await auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password.trim(),
      );

      final user = response.user;
      if (user == null) {
        throw Exception('User creation failed.');
      }

      // 🆔 Update display name
      await user.updateDisplayName(userName);

      // 📧 Send email verification
      await user.sendEmailVerification();

      // Notification registration is optional and only available on phones.
      String? token;
      if (AppCapabilities.current.notificationsEnabled) {
        try {
          // Backend notify/index.js targets FCM registration tokens rather than FIDs.
          // ignore: deprecated_member_use
          token = await FirebaseMessaging.instance.getToken();
        } catch (e) {
          log('Could not get FCM token during registration: $e');
        }
      }

      // 🗃️ Save user to Firestore
      await firestore.collection('users').doc(user.uid).set({
        'uid': user.uid,
        'name': name,
        'userName': userName,
        'email': email.trim(),
        'profilePic': '',
        'isOnline': AppCapabilities.current.chatEnabled,
        'groupId': [],
        'createdAt': FieldValue.serverTimestamp(),
        'lastSeen': FieldValue.serverTimestamp(),
        if (token != null && token.isNotEmpty) 'fcmToken': token,
      });

      // 💾 Save to Hive immediately so HomeScreen can show name/userName right away
      final newUser = UserModel(
        userName: userName,
        name: name,
        uid: user.uid,
        profilePic: '',
        isOnline: AppCapabilities.current.chatEnabled,
        email: email.trim(),
        groupId: [],
        fcmToken: token,
        lastSeen: DateTime.now(),
      );
      await _saveUserToHive(newUser);
      log('✅ New user saved to Hive: ${newUser.name}');

      AppSnackBar.success(
        context,
        'Registration successful! Please verify your email.',
      );

      log("Registration successful for user: ${user.uid}");
    } on FirebaseAuthException catch (e) {
      String errorMessage;
      switch (e.code) {
        case 'weak-password':
          errorMessage = 'The password is too weak.';
          break;
        case 'email-already-in-use':
          errorMessage = 'This email is already in use.';
          break;
        case 'invalid-email':
          errorMessage = 'The email address is invalid.';
          break;
        case 'operation-not-allowed':
          errorMessage = 'Email/password sign-in is not enabled.';
          break;
        default:
          errorMessage = 'Registration failed: ${e.message}';
      }

      AppSnackBar.error(context, errorMessage);
    } catch (e) {
      AppSnackBar.error(context, 'Unexpected error: ${e.toString()}');
    }
  }

  Future<void> loginWithEmail(
    BuildContext context,
    String email,
    String password,
  ) async {
    try {
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.trim(),
        password: password.trim(),
      );

      // 🔥 THIS FIXES POCO
      await credential.user?.getIdToken(true);

      // 🔥 SMALL DELAY (HyperOS needs it)
      await Future.delayed(const Duration(milliseconds: 400));

      if (!credential.user!.emailVerified) {
        AppSnackBar.warning(context, 'Please verify your email');
        return;
      }

      // Ensure fresh FCM token is stored for group and 1-to-1 notifications
      if (AppCapabilities.current.notificationsEnabled) {
        FCMTokenManager.refreshAndSaveFCMToken();
      }

      // 💾 Eagerly fetch & cache user data to Hive so HomeScreen shows
      // name / userName / profilePic immediately (no waiting for a message).
      try {
        await getCurrentUserData();
        log('✅ User data cached to Hive on login');
      } catch (e) {
        log('⚠️ Could not pre-cache user data on login: $e');
      }

      AiLiveTaskController.instance.setAuthenticated(true);
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          settings: const RouteSettings(name: HomeScreen.routeName),
          builder: (_) => const HomeScreen(),
        ),
        (_) => false,
      );
    } on FirebaseAuthException catch (e) {
      String errorMessage;
      switch (e.code) {
        case 'invalid-credential':
        case 'wrong-password':
        case 'user-not-found':
          errorMessage = 'Incorrect email or password. Please check your credentials or reset your password.';
          break;
        case 'user-disabled':
          errorMessage = 'This user account has been disabled.';
          break;
        case 'too-many-requests':
          errorMessage =
              'Too many failed attempts. Please reset your password or try again later.';
          break;
        case 'keychain-error':
          errorMessage =
              'macOS Keychain access restricted. Enable Keychain Sharing in Xcode or use "Enter Gallery Directly".';
          break;
        case 'network-request-failed':
          errorMessage = 'Network error. Please check your internet connection.';
          break;
        default:
          errorMessage = e.message ?? 'Login failed. Please try again.';
      }
      AppSnackBar.error(context, errorMessage);
    }
  }

  void resetPassword(BuildContext context, String email) async {
    try {
      log(email);
      await auth.sendPasswordResetEmail(email: email);
      AppSnackBar.info(context, 'Check your inbox for password reset link');
    } catch (e) {
      showSnackBar(context: context, content: e.toString());
    }
  }

  Future<bool> saveUserDataToFirebase({
    required String name,
    required File? profilePic,
    String? userName, // Added userName parameter
    String? profilePicUrlOverride,
    required Ref ref,
    required BuildContext? context,
    bool navigateHomeOnComplete = true,
    bool removeProfilePic = false,
  }) async {
    try {
      final currentUserData = auth.currentUser;
      if (currentUserData == null) {
        if (context != null && context.mounted) {
          AppSnackBar.error(context, 'Not signed in. Please log in again.');
        }
        return false;
      }

      final cleanName = name.trim();
      final cleanUserName = userName?.trim();

      if (cleanName.isEmpty) {
        if (context != null && context.mounted) {
          AppSnackBar.warning(context, 'Display name cannot be empty.');
        }
        return false;
      }

      // Validate username format & uniqueness BEFORE uploading any new photo.
      if (cleanUserName != null) {
        if (cleanUserName.isEmpty) {
          if (context != null && context.mounted) {
            AppSnackBar.warning(context, 'Username cannot be empty.');
          }
          return false;
        }
        if (RegExp(r'\s').hasMatch(cleanUserName)) {
          if (context != null && context.mounted) {
            AppSnackBar.warning(context, 'Username cannot contain spaces.');
          }
          return false;
        }
        if (cleanUserName != currentUserData.displayName) {
          final usernameQuery = await firestore
              .collection('users')
              .where('userName', isEqualTo: cleanUserName)
              .get();
          if (usernameQuery.docs.isNotEmpty &&
              usernameQuery.docs.first.id != currentUserData.uid) {
            if (context != null && context.mounted) {
              AppSnackBar.error(
                context,
                'Username is already taken. Please choose another.',
              );
            }
            return false;
          }
        }
      }

      String? photoUrl = removeProfilePic ? '' : currentUserData.photoURL;
      if (!removeProfilePic && profilePic != null) {
        final uploadedUrl = await uploadImageToCloudinary(profilePic);
        if (uploadedUrl == null || uploadedUrl.isEmpty) {
          if (context != null && context.mounted) {
            AppSnackBar.error(
              context,
              'Failed to upload profile photo. Please try again.',
            );
          }
          return false;
        }
        photoUrl = uploadedUrl;
      } else if (!removeProfilePic &&
          profilePicUrlOverride != null &&
          profilePicUrlOverride.trim().isNotEmpty) {
        photoUrl = _normalizeHttpsUrl(profilePicUrlOverride);
      }
      if (photoUrl != null && photoUrl.isNotEmpty) {
        photoUrl = _normalizeHttpsUrl(photoUrl);
      }

      try {
        await currentUserData.updateProfile(
          displayName: cleanUserName ?? currentUserData.displayName,
          photoURL: removeProfilePic ? null : photoUrl,
        );
      } catch (e) {
        log('⚠️ FirebaseAuth updateProfile skipped (continuing with Firestore sync): $e');
      }

      // Preserve existing user fields like fcmToken and groupId
      final cachedUser = Hive.isBoxOpen('userBox')
          ? Hive.box<UserModel>('userBox').get('currentUser')
          : null;
      final currentCache =
          cachedUser?.uid == currentUserData.uid ? cachedUser : null;
      String existingFcm = currentCache?.fcmToken ?? "";
      List<String> existingGroup = currentCache?.groupId ?? [];
      bool existingOnline = currentCache?.isOnline ?? false;
      DateTime? existingLastSeen = currentCache?.lastSeen;
      try {
        final existingDoc = await firestore
            .collection('users')
            .doc(currentUserData.uid)
            .get();
        if (existingDoc.exists && existingDoc.data() != null) {
          final data = existingDoc.data()!;
          existingFcm = data['fcmToken']?.toString() ?? "";
          existingGroup = List<String>.from(data['groupId'] ?? []);
          existingOnline = data['isOnline'] == true;
          final rawLastSeen = data['lastSeen'];
          if (rawLastSeen is Timestamp) {
            existingLastSeen = rawLastSeen.toDate();
          } else if (rawLastSeen is DateTime) {
            existingLastSeen = rawLastSeen;
          } else if (rawLastSeen is int) {
            existingLastSeen = DateTime.fromMillisecondsSinceEpoch(rawLastSeen);
          }
        }
      } catch (_) {}

      if (AppCapabilities.current.notificationsEnabled && existingFcm.isEmpty) {
        try {
          // Backend notify/index.js targets FCM registration tokens rather than FIDs.
          // ignore: deprecated_member_use
          existingFcm = await FirebaseMessaging.instance.getToken() ?? "";
        } catch (_) {}
      }

      var user = UserModel(
        userName: cleanUserName ?? currentUserData.displayName ?? '',
        name: cleanName,
        uid: currentUserData.uid,
        profilePic: photoUrl ?? "",
        isOnline: AppCapabilities.current.chatEnabled ? true : existingOnline,
        email: currentUserData.email ?? '',
        groupId: existingGroup,
        fcmToken: existingFcm,
        lastSeen: existingLastSeen,
      );

      final profileUpdate = user.toMap();
      // Profile edits cannot change membership, including when metadata is offline.
      profileUpdate.remove('groupId');
      profileUpdate.remove('lastSeen');
      if (!AppCapabilities.current.notificationsEnabled) {
        // A gallery session must never replace a token registered by a phone.
        profileUpdate.remove('fcmToken');
      }
      if (!AppCapabilities.current.chatEnabled) {
        // Online presence describes the user's phone chat session.
        profileUpdate.remove('isOnline');
      }
      await firestore
          .collection('users')
          .doc(currentUserData.uid)
          .set(profileUpdate, SetOptions(merge: true));

      await _saveUserToHive(user);
      ref.invalidate(userDataAuthProvider);
      log('User data saved to Firestore and Hive: ${user.toMap()}');

      // Keep denormalized user profile snapshots (bookmarks, statuses) in sync.
      await Future.wait([
        _syncDenormalizedUserDocs(
          collection: 'bookmarks',
          uidField: 'userId',
          uid: currentUserData.uid,
          updates: {
            'userProfilePic': photoUrl ?? '',
            'userName': cleanName,
          },
        ),
        _syncDenormalizedUserDocs(
          collection: 'status',
          uidField: 'uid',
          uid: currentUserData.uid,
          updates: {
            'profilePic': photoUrl ?? '',
            'userName': cleanName,
          },
        ),
      ]);

      if (navigateHomeOnComplete && context != null && context.mounted) {
        AiLiveTaskController.instance.setAuthenticated(true);
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            settings: const RouteSettings(name: HomeScreen.routeName),
            builder: (context) => const HomeScreen(),
          ),
          (route) => false,
        );
      }
      return true;
    } catch (e) {
      log("Error saving user data: $e");
      if (context != null && context.mounted) {
        AppSnackBar.error(context, e.toString());
      }
      return false;
    }
  }

  /// Updates only the current user's profile picture from either a local/cropped
  /// [imageFile] (uploads to Cloudinary) or an already-hosted [imageUrl] (applies directly).
  Future<bool> updateCurrentUserProfilePic({
    required Ref ref,
    BuildContext? context,
    File? imageFile,
    String? imageUrl,
  }) async {
    if (imageFile == null && (imageUrl == null || imageUrl.trim().isEmpty)) {
      return false;
    }

    final currentUserData = auth.currentUser;
    if (currentUserData == null) {
      if (context != null && context.mounted) {
        AppSnackBar.error(context, 'Not signed in. Please log in again.');
      }
      return false;
    }

    UserModel? cachedUser = Hive.isBoxOpen('userBox')
        ? Hive.box<UserModel>('userBox').get('currentUser')
        : null;
    if (cachedUser?.uid != currentUserData.uid) {
      cachedUser = null;
    }

    String resolvedName = cachedUser?.name?.trim() ?? '';
    String? resolvedUserName = cachedUser?.userName?.trim();

    if (resolvedName.isEmpty) {
      try {
        final doc =
            await firestore.collection('users').doc(currentUserData.uid).get();
        final data = doc.data();
        if (data != null) {
          resolvedName = data['name']?.toString().trim() ?? '';
          final docUserName = data['userName']?.toString().trim();
          if (docUserName != null && docUserName.isNotEmpty) {
            resolvedUserName = docUserName;
          }
        }
      } catch (_) {}
    }

    if (resolvedName.isEmpty) {
      resolvedName = currentUserData.displayName?.trim() ?? '';
    }
    if (resolvedName.isEmpty) {
      resolvedName = 'Devotee';
    }

    return saveUserDataToFirebase(
      name: resolvedName,
      profilePic: imageFile,
      userName:
          (resolvedUserName != null && resolvedUserName.isNotEmpty)
              ? resolvedUserName
              : null,
      profilePicUrlOverride: imageFile == null ? imageUrl : null,
      ref: ref,
      context: context,
      navigateHomeOnComplete: false,
      removeProfilePic: false,
    );
  }

  Future<void> _syncDenormalizedUserDocs({
    required String collection,
    required String uidField,
    required String uid,
    required Map<String, dynamic> updates,
  }) async {
    try {
      final query = await firestore
          .collection(collection)
          .where(uidField, isEqualTo: uid)
          .get();
      if (query.docs.isEmpty) return;
      final docs = query.docs;
      for (var i = 0; i < docs.length; i += 450) {
        final chunk = docs.sublist(
          i,
          i + 450 > docs.length ? docs.length : i + 450,
        );
        final batch = firestore.batch();
        for (final doc in chunk) {
          batch.update(doc.reference, updates);
        }
        await batch.commit();
      }
      log('✅ Synced ${docs.length} $collection docs for user $uid');
    } catch (e) {
      log('⚠️ Could not sync $collection docs on profile update: $e');
    }
  }

  /// Streams a user's live [UserModel] from Firestore `users/{userId}`, seeding
  /// immediately from Hive cache and keeping Hive synchronized on every update.
  Stream<UserModel?> watchUserById(String userId) async* {
    final cleanUid = userId.trim();
    if (cleanUid.isEmpty) return;

    String? currentAuthUid;
    try {
      currentAuthUid = auth.currentUser?.uid;
    } catch (_) {}

    try {
      if (Hive.isBoxOpen('userBox')) {
        final box = Hive.box<UserModel>('userBox');
        final UserModel? cached =
            (currentAuthUid != null && cleanUid == currentAuthUid)
                ? (box.get('currentUser') ?? box.get(cleanUid))
                : box.get(cleanUid);
        if (cached != null) {
          yield cached;
        }
      }
    } catch (_) {}

    try {
      yield* firestore
          .collection('users')
          .doc(cleanUid)
          .snapshots()
          .where((event) => event.exists && event.data() != null)
          .map((event) {
            final user = UserModel.fromMap(event.data()!);
            if (currentAuthUid != null && cleanUid == currentAuthUid) {
              unawaited(_saveUserToHive(user));
            } else {
              unawaited(cacheUserInHiveSafely(cleanUid, user));
            }
            return user;
          });
    } catch (e) {
      log('⚠️ watchUserById stream unavailable for $cleanUid: $e');
    }
  }

  Stream<UserModel> userData(String userId) {
    return watchUserById(userId).where((u) => u != null).cast<UserModel>();
  }

  void setUserState(bool isOnline) async {
    if (!AppCapabilities.current.chatEnabled) return;
    final userId = auth.currentUser?.uid;
    if (userId == null) return;
    try {
      final updateData = <String, dynamic>{
        'isOnline': isOnline,
      };
      if (!isOnline) {
        updateData['lastSeen'] = FieldValue.serverTimestamp();
      }
      await firestore.collection('users').doc(userId).update(updateData);
    } catch (e) {
      log('Error updating user state: $e');
    }
  }

  void logout(BuildContext context) async {
    try {
      final userId = auth.currentUser?.uid;
      if (userId != null) {
        if (AppCapabilities.current.notificationsEnabled) {
          try {
            await FCMTokenManager.clearCurrentDeviceTokenForUser(
              userId,
            ).timeout(const Duration(seconds: 2));
          } catch (_) {}
        }
        try {
          await firestore.collection('users').doc(userId).update({
            'isOnline': false,
            'lastSeen': FieldValue.serverTimestamp(),
          });
        } catch (e) {
          log('Error setting offline status on logout: $e');
        }
      }
      await auth.signOut();
      await clearCachedCurrentUserSafely();
      AiLiveTaskController.instance.setAuthenticated(false);
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          settings: const RouteSettings(name: LoginScreen.routeName),
          builder: (context) => const LoginScreen(),
        ),
        (route) => false,
      );
    } catch (e) {
      showSnackBar(
        context: context,
        content: 'Error during logout: ${e.toString()}',
      );
    }
  }

  Future<String?> uploadImageToCloudinary(File file) async {
    try {
      log("reached image cloundinary");
      final dio = Dio();
      final cloud = CloudinaryStorageService.instance.activeCloudName;
      final preset = CloudinaryStorageService.instance.activeUploadPreset;
      final url = CloudinaryStorageService.instance.uploadUrl('upload', cloudName: cloud);

      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(file.path),
        'upload_preset': preset,
      });

      final response = await dio.post(url, data: formData);
      log("image response $response");
      if (response.statusCode == 200) {
        final raw = response.data["secure_url"] as String? ??
            response.data["url"] as String? ??
            '';
        final cleanUrl = raw.startsWith('http://')
            ? raw.replaceFirst('http://', 'https://')
            : raw;
        unawaited(CloudinaryStorageService.instance.recordUploadSuccess(cloud));
        log("Cloudinary image URL: $cleanUrl");
        return cleanUrl;
      } else {
        throw Exception('Failed to upload image: ${response.data}');
      }
    } catch (e) {
      debugPrint('Error uploading image: $e');
      return null;
    }
  }
}
