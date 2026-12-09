import 'dart:developer';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:worship_chat/common/providers/message_reply_provider.dart';
import 'package:worship_chat/common/utils/share_intent_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/features/auth/controller/auth_controller.dart';
import 'package:worship_chat/features/chat/repositories/chat_repository.dart';
import 'package:worship_chat/models/chat_contact.dart';
import 'package:worship_chat/models/one_to_one_message_model.dart';
import 'package:worship_chat/models/user_model.dart';

final chatControllerProvider = Provider((ref) {
  final chatRepository = ref.watch(chatRepositoryProvider);
  return ChatController(chatRepository: chatRepository, ref: ref);
});

class ChatController {
  final ChatRepository chatRepository;
  final Ref ref;

  ChatController({required this.chatRepository, required this.ref});

  List<ChatContact> getCachedContacts({required bool isAllChats}) {
    return chatRepository.getCachedContacts(isAllChats: isAllChats);
  }

  Stream<List<ChatContact>> chatContacts() {
    return chatRepository.getChatContact();
  }

  Stream<List<ChatContact>> fetchAllContacts() {
    return chatRepository.fetchAllContacts();
  }

  Stream<List<OneToOneMessageModel>> chatStream(String receiverUserId) {
    return chatRepository.getChatStream(receiverUserId);
  }

  Future<void> updateChatBackground(
    String receiverUserId,
    String backgroundImageUrl,
  ) async {
    try {
      chatRepository.updateChatBackground(receiverUserId, backgroundImageUrl);
    } catch (e) {
      log("error on setChatBackground: $e");
    }
  }

  Stream<bool> getTypingStatus(String receiverUserId) {
    return chatRepository.getTypingStatus(receiverUserId);
  }

  void setTypingStatus(String receiverUserId, bool isTyping) {
    chatRepository.setTypingStatus(receiverUserId, isTyping);
  }

  Future<void> sendTextMessage(
    BuildContext context,
    String text,
    String receiverUserId,
    String messageType,
    dynamic file,
    String fcmToken,
    bool? unseenCount,
    String? chatBackgroundUrl,
    String type, {
    String? groupId,
    MessageReply? messageReplyOverride,
    bool clearReply = false,
  }) async {
    MediaSendTracker.clear();
    try {
      final messageReply = clearReply
          ? null
          : (messageReplyOverride ?? ref.read(messageReplyProvider));
      log("controller sendTextMessage: $fcmToken");

      // Check local Hive cache synchronously (0ms) so cold start doesn't freeze the first message
      UserModel? senderUser;
      if (Hive.isBoxOpen('userBox')) {
        senderUser = Hive.box<UserModel>('userBox').get('currentUser');
      }
      senderUser ??= ref.read(userDataAuthProvider).asData?.value;
      if (senderUser == null) {
        final authUser = FirebaseAuth.instance.currentUser;
        if (authUser != null) {
          senderUser = UserModel(
            name: authUser.displayName ?? 'User',
            userName: authUser.displayName ?? 'User',
            uid: authUser.uid,
            profilePic: authUser.photoURL ?? '',
            isOnline: true,
            email: authUser.email ?? '',
            groupId: [],
            fcmToken: null,
          );
        }
      }
      if (senderUser == null) {
        try {
          senderUser = await ref.read(userDataAuthProvider.future).timeout(
            const Duration(milliseconds: 1500),
            onTimeout: () => null,
          );
        } catch (_) {}
      }

      if (senderUser != null) {
        await chatRepository.sendTextMessage(
          messageReply: messageReply,
          messageType: messageType,
          file: file,
          context: context,
          text: text,
          receiverUserId: receiverUserId,
          senderUser: senderUser,
          fcmToken: fcmToken,
          unseenCount: unseenCount,
          chatBackgroundUrl: chatBackgroundUrl,
          type: type,
          groupId: groupId,
        );
        ref.read(messageReplyProvider.notifier).set(null);
      } else {
        MediaSendTracker.recordFailure('Unable to verify sender profile');
        log("User data is null");
        if (context.mounted) {
          AppSnackBar.error(context, 'Unable to send message');
        }
      }
    } catch (e) {
      MediaSendTracker.recordFailure(e);
      log("error in send text message chat_controller: $e");
      if (context.mounted) {
        AppSnackBar.error(context, 'Failed to send message');
      }
    }
  }

  // ✅ Now async and properly awaited
  Future<void> setChatMessageSeen(
    BuildContext context,
    String receiverUserId,
    String messageId,
  ) async {
    try {
      await chatRepository.setChatMessageSeen(
        context,
        receiverUserId,
        messageId,
      );
    } catch (e) {
      log("error on setChatMessageSeen: $e");
    }
  }

  void markChatAsSeen(String partnerUserId) {
    try {
      chatRepository.markChatAsSeen(partnerUserId);
    } catch (e) {
      log("error on markChatAsSeen: $e");
    }
  }

  // ── Add these two methods to ChatController ──────────────────────────────────

  Future<List<OneToOneMessageModel>> getSharedMedia(
    String receiverUserId,
  ) async {
    try {
      return await chatRepository.getSharedMedia(receiverUserId);
    } catch (e) {
      log('error on getSharedMedia: $e');
      return [];
    }
  }

  Future<List<OneToOneMessageModel>> getSharedLinks(
    String receiverUserId,
  ) async {
    try {
      return await chatRepository.getSharedLinks(receiverUserId);
    } catch (e) {
      log('error on getSharedLinks: $e');
      return [];
    }
  }

  void toggleReaction({
    required String messageId,
    required String receiverUserId,
    required String emoji,
  }) {
    chatRepository.toggleReaction(
      messageId: messageId,
      receiverUserId: receiverUserId,
      emoji: emoji,
    );
  }

  void editMessage({
    required String messageId,
    required String receiverUserId,
    required String newText,
  }) {
    chatRepository.editMessage(
      messageId: messageId,
      receiverUserId: receiverUserId,
      newText: newText,
    );
  }

  void togglePinMessage({
    required String messageId,
    required String receiverUserId,
    required bool pin,
  }) {
    chatRepository.togglePinMessage(
      messageId: messageId,
      receiverUserId: receiverUserId,
      pin: pin,
    );
  }

  void deleteMessageForMe({
    required String messageId,
    required String receiverUserId,
  }) {
    chatRepository.deleteMessageForMe(
      messageId: messageId,
      receiverUserId: receiverUserId,
    );
  }

  void deleteMessageForEveryone({
    required String messageId,
    required String receiverUserId,
  }) {
    chatRepository.deleteMessageForEveryone(
      messageId: messageId,
      receiverUserId: receiverUserId,
    );
  }
}
