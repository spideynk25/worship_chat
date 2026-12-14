import 'dart:async';
import 'dart:developer';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/models/user_model.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/common/utils/utils.dart';

class FCMTokenManager {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  static StreamSubscription<String>? _tokenRefreshSubscription;
  static StreamSubscription<User?>? _authStateSubscription;
  static Future<String?>? _inFlightTokenRefresh;
  static String? _inFlightTokenUserId;

  /// Removes an old tablet installation token after upgrading from chat support.
  /// Only the token for this installation is deleted; the account's phone token
  /// in Firestore is deliberately left untouched.
  static Future<void> disableForGalleryDevice() async {
    final capabilities = AppCapabilities.current;
    if (capabilities.notificationsEnabled || capabilities.isWeb) return;
    if (capabilities.platform != TargetPlatform.android &&
        capabilities.platform != TargetPlatform.iOS) {
      return;
    }
    try {
      await _messaging.setAutoInitEnabled(false);
      // Backend notify/index.js targets FCM registration tokens rather than FIDs.
      // ignore: deprecated_member_use
      await _messaging.deleteToken().timeout(const Duration(seconds: 5));
    } catch (e) {
      log('Could not clear this tablet installation notification token: $e');
    }
  }

  // Initialize FCM and save token
  static Future<void> initializeFCM() async {
    if (!AppCapabilities.current.notificationsEnabled) return;
    try {
      await _messaging.setAutoInitEnabled(true);
      // Request permission (iOS / Android 13+)
      try {
        await _messaging.requestPermission(
          alert: true,
          announcement: false,
          badge: true,
          carPlay: false,
          criticalAlert: false,
          provisional: false,
          sound: true,
        );
      } catch (e) {
        log('Warning: requestPermission error: $e');
      }

      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        _messaging.subscribeToTopic('app_updates').catchError((e) {
          log('⚠️ Could not subscribe to app_updates topic: $e');
        });
      }

      // Always listen for token refresh (replace any prior listener)
      await _tokenRefreshSubscription?.cancel();
      // Backend notify/index.js targets FCM registration tokens rather than FIDs.
      // ignore: deprecated_member_use
      _tokenRefreshSubscription = _messaging.onTokenRefresh.listen((newToken) {
        log('🔄 FCM token refreshed: $newToken');
        _saveFCMTokenToFirestore(newToken);
      });

      // Always listen for auth state changes so when user logs in, token is immediately saved
      await _authStateSubscription?.cancel();
      _authStateSubscription = _auth.authStateChanges().listen((user) {
        if (user != null) {
          log(
            '👤 User authenticated (${user.uid}) - refreshing and saving FCM token',
          );
          refreshAndSaveFCMToken();
        }
      });

      // Try initial token refresh if user is currently logged in
      if (_auth.currentUser != null) {
        await refreshAndSaveFCMToken();
      }
    } catch (e) {
      log('❌ Error initializing FCM: $e');
    }
  }

  /// Clears stored push tokens on [userId]'s Firestore doc only when they
  /// still match this device's current FCM registration token.
  static Future<void> clearCurrentDeviceTokenForUser(String userId) async {
    final cleanUid = userId.trim();
    if (cleanUid.isEmpty || !AppCapabilities.current.notificationsEnabled) {
      return;
    }
    try {
      final deviceToken = await _messaging
          // Backend notify/index.js targets FCM registration tokens rather than FIDs.
          // ignore: deprecated_member_use
          .getToken()
          .timeout(const Duration(seconds: 2));
      final cleanToken = deviceToken?.trim() ?? '';
      if (cleanToken.isEmpty) return;

      final docRef = _firestore.collection('users').doc(cleanUid);
      final doc = await docRef.get().timeout(const Duration(seconds: 2));
      if (!doc.exists || doc.data() == null) return;
      final data = doc.data()!;
      final stored =
          (data['fcmToken'] ?? data['token'] ?? data['pushToken'] ?? '')
              .toString()
              .trim();
      if (stored == cleanToken) {
        await docRef.set({
          'fcmToken': '',
          'token': '',
          'pushToken': '',
          'fcmTokenUpdatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        log('🧹 Cleared matching device FCM token on logout for $cleanUid');
      }
    } catch (e) {
      log('Note: could not clear device FCM token on logout: $e');
    }
  }

  // Get current FCM token and save to Firestore + local Hive
  static Future<String?> refreshAndSaveFCMToken({int maxRetries = 3}) {
    if (!AppCapabilities.current.notificationsEnabled) {
      return Future<String?>.value(null);
    }
    final activeUid = _auth.currentUser?.uid;
    if (_inFlightTokenRefresh != null && _inFlightTokenUserId == activeUid) {
      return _inFlightTokenRefresh!;
    }
    final future = _refreshAndSaveFCMTokenInternal(maxRetries: maxRetries);
    _inFlightTokenRefresh = future;
    _inFlightTokenUserId = activeUid;
    return future.whenComplete(() {
      if (identical(_inFlightTokenRefresh, future)) {
        _inFlightTokenRefresh = null;
        _inFlightTokenUserId = null;
      }
    });
  }

  static Future<String?> _refreshAndSaveFCMTokenInternal({
    int maxRetries = 3,
  }) async {
    if (!AppCapabilities.current.notificationsEnabled) return null;
    try {
      // 1. Wait briefly for auth to resolve if still initializing
      String? userId = _auth.currentUser?.uid;
      if (userId == null) {
        for (int i = 0; i < 6; i++) {
          await Future.delayed(const Duration(milliseconds: 250));
          userId = _auth.currentUser?.uid;
          if (userId != null) break;
        }
      }

      if (userId == null) {
        log('⚠️ No user logged in - cannot save FCM token');
        return null;
      }

      // 2. Fetch token with retries
      String? token;
      for (int attempt = 1; attempt <= maxRetries; attempt++) {
        try {
          // Backend notify/index.js targets FCM registration tokens rather than FIDs.
          // ignore: deprecated_member_use
          token = await _messaging.getToken();
          if (token != null && token.isNotEmpty) break;
        } catch (e) {
          log('⚠️ getToken attempt $attempt failed: $e');
          if (attempt < maxRetries) {
            await Future.delayed(Duration(milliseconds: 500 * attempt));
          }
        }
      }

      if (token != null && token.isNotEmpty) {
        log('✅ Got FCM token: ${token.substring(0, token.length > 20 ? 20 : token.length)}...');
        await _saveFCMTokenToFirestore(token, targetUserId: userId);
        return token;
      } else {
        log('⚠️ FCM token is null or empty after $maxRetries attempts');
        return null;
      }
    } catch (e) {
      log('❌ Error getting FCM token: $e');
      return null;
    }
  }

  // Save FCM token to user document in Firestore and sync to Hive cache
  static Future<void> _saveFCMTokenToFirestore(String token, {String? targetUserId}) async {
    if (!AppCapabilities.current.notificationsEnabled) return;
    try {
      final userId = targetUserId ?? _auth.currentUser?.uid;
      if (userId == null) return;

      // 1. Save to Firestore
      await _firestore.collection('users').doc(userId).set({
        'fcmToken': token,
        'token': token,
        'pushToken': token,
        'fcmTokenUpdatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      log('✅ FCM token saved to Firestore for user: $userId');

      // 2. Sync to local Hive user cache and SharedPreferences
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('cached_current_user_id', userId);

        if (Hive.isBoxOpen('userBox')) {
          final box = Hive.box<UserModel>('userBox');
          final current = box.get('currentUser');
          if (current != null && current.uid == userId) {
            final updated = UserModel(
              userName: current.userName,
              name: current.name,
              uid: current.uid,
              profilePic: current.profilePic,
              isOnline: current.isOnline,
              email: current.email,
              groupId: current.groupId,
              fcmToken: token,
              lastSeen: current.lastSeen,
            );
            final wrote = await cacheCurrentUserSafely(updated, boxOverride: box);
            if (wrote) {
              log('✅ Synced fresh FCM token to Hive userBox');
            }

            if (current.name != null && current.name!.isNotEmpty) {
              await prefs.setString('cached_current_user_name', current.name!);
            }
            if (current.profilePic != null && current.profilePic!.isNotEmpty) {
              await prefs.setString('cached_current_user_pic', current.profilePic!);
            }
          }
        }
      } catch (e) {
        log('Note: could not update token in userBox/prefs: $e');
      }
    } catch (e) {
      log('❌ Error saving FCM token to Firestore: $e');
    }
  }

  // Get fresh FCM tokens for a list of user IDs (server-first with cache fallback)
  static Future<List<String>> getFreshFCMTokens(List<String> userIds) async {
    if (!AppCapabilities.current.notificationsEnabled) return [];
    if (userIds.isEmpty) return [];

    try {
      final futures = userIds.map((userId) async {
        try {
          DocumentSnapshot<Map<String, dynamic>> userDoc;
          try {
            userDoc = await _firestore
                .collection('users')
                .doc(userId)
                .get(const GetOptions(source: Source.server))
                .timeout(const Duration(seconds: 3));
          } catch (_) {
            userDoc = await _firestore
                .collection('users')
                .doc(userId)
                .get();
          }

          if (userDoc.exists) {
            final data = userDoc.data();
            final token = data?['fcmToken'] ?? data?['token'] ?? data?['pushToken'];
            if (token != null && token is String && token.isNotEmpty) {
              log('✅ Got token for user $userId: ${token.substring(0, 20)}...');
              return token;
            } else {
              log('⚠️ No valid token for user: $userId');
            }
          } else {
            log('⚠️ User document not found: $userId');
          }
        } catch (e) {
          log('❌ Error fetching token for user $userId: $e');
        }
        return null;
      }).toList();

      final results = await Future.wait(futures);
      final tokens = results
          .where((t) => t != null && t.isNotEmpty)
          .cast<String>()
          .toSet()
          .toList();

      log('📊 Total valid tokens: ${tokens.length} out of ${userIds.length}');
      return tokens;
    } catch (e) {
      log('❌ Error fetching FCM tokens: $e');
      return [];
    }
  }

  // Get FCM tokens for group members (excluding current user)
  static Future<List<String>> getGroupMemberTokens(String groupId) async {
    if (!AppCapabilities.current.notificationsEnabled) return [];
    try {
      final groupDoc = await _firestore.collection('groups').doc(groupId).get();

      if (!groupDoc.exists || groupDoc.data() == null) {
        log('⚠️ Group not found: $groupId');
        return [];
      }

      final groupData = groupDoc.data()!;
      final membersUid = List<String>.from(groupData['membersUid'] ?? []);
      final currentUserId = _auth.currentUser?.uid;

      // Remove current user from list
      final otherMembers = membersUid
          .where((uid) => uid != currentUserId)
          .toList();

      log('👥 Getting tokens for ${otherMembers.length} group members');

      List<String> tokens = await getFreshFCMTokens(otherMembers);

      // Fallback: If no tokens found from user documents, check group.fcmTokens
      if (tokens.isEmpty) {
        log(
          '⚠️ No tokens from user documents, checking stored group.fcmTokens as fallback',
        );
        final storedTokens = List<String>.from(groupData['fcmTokens'] ?? []);
        // Backend notify/index.js targets FCM registration tokens rather than FIDs.
        // ignore: deprecated_member_use
        final currentToken = await _messaging.getToken();
        tokens = storedTokens
            .where((t) => t.isNotEmpty && t != currentToken)
            .toSet()
            .toList();
        log('📦 Fallback group tokens count: ${tokens.length}');
      }

      return tokens;
    } catch (e) {
      log('❌ Error getting group member tokens: $e');
      return [];
    }
  }

  // Verify if user has valid FCM token
  static Future<bool> hasValidFCMToken(String userId) async {
    if (!AppCapabilities.current.notificationsEnabled) return false;
    try {
      final userDoc = await _firestore.collection('users').doc(userId).get();

      if (userDoc.exists) {
        final token = userDoc.data()?['fcmToken'];
        return token != null && token is String && token.isNotEmpty;
      }
      return false;
    } catch (e) {
      log('❌ Error checking FCM token: $e');
      return false;
    }
  }

  // Debug: Print all FCM tokens in a group
  static Future<void> debugGroupTokens(String groupId) async {
    if (!AppCapabilities.current.notificationsEnabled) return;
    try {
      log('🔍 === FCM TOKEN DEBUG FOR GROUP: $groupId ===');

      final groupDoc = await _firestore.collection('groups').doc(groupId).get();

      if (!groupDoc.exists) {
        log('❌ Group not found');
        return;
      }

      final groupData = groupDoc.data()!;
      final membersUid = List<String>.from(groupData['membersUid'] ?? []);
      final storedTokens = List<String>.from(groupData['fcmTokens'] ?? []);

      log('👥 Group has ${membersUid.length} members');
      log('📱 Stored FCM tokens in group: ${storedTokens.length}');

      for (var uid in membersUid) {
        final userDoc = await _firestore.collection('users').doc(uid).get();
        if (userDoc.exists) {
          final token = userDoc.data()?['fcmToken'];
          log('User $uid: ${token != null ? "✅ Has token" : "❌ No token"}');
        } else {
          log('User $uid: ❌ User document not found');
        }
      }

      log('🔍 === END DEBUG ===');
    } catch (e) {
      log('❌ Debug error: $e');
    }
  }
}
