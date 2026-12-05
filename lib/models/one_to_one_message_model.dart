import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hive_ce/hive.dart';
import 'package:worship_chat/common/utils/utils.dart';

part 'one_to_one_message_model.g.dart';

@HiveType(typeId: 1)
class OneToOneMessageModel {
  @HiveField(0)
  final String senderId;

  @HiveField(1)
  final String receiverId;

  @HiveField(2)
  final String text;

  @HiveField(3)
  final String messageType;

  @HiveField(4)
  final DateTime timeSent;

  @HiveField(5)
  final String messageId;

  @HiveField(6)
  final bool? _isSeen;
  bool get isSeen => _isSeen ?? false;

  @HiveField(7)
  String? fileMessageData;

  @HiveField(8)
  final String repliedMessage;

  @HiveField(9)
  final String repliedTo;

  @HiveField(10)
  final String repliedMessageType;

  @HiveField(11)
  final bool? _isDelivered;
  bool get isDelivered => _isDelivered ?? false;

  final bool? _isSending;
  bool get isSending => _isSending ?? false;

  @HiveField(12)
  final Map<String, String> reactions; // userId -> emoji

  @HiveField(13)
  final bool? _isEdited;
  bool get isEdited => _isEdited ?? false;

  @HiveField(14)
  final bool? _isDeleted;
  bool get isDeleted => _isDeleted ?? false;

  @HiveField(15)
  final List<String>? _deletedFor;
  List<String> get deletedFor => _deletedFor ?? const [];

  @HiveField(16)
  final bool? _isPinned;
  bool get isPinned => _isPinned ?? false;

  @HiveField(17)
  final DateTime? pinnedAt;

  @HiveField(18)
  final String? pinnedBy;

  OneToOneMessageModel({
    required this.senderId,
    required this.receiverId,
    required this.text,
    required this.messageType,
    required this.timeSent,
    required this.messageId,
    bool? isSeen,
    bool? isDelivered,
    bool? isSending,
    this.fileMessageData,
    required this.repliedMessage,
    required this.repliedTo,
    required this.repliedMessageType,
    Map<String, String>? reactions,
    bool? isEdited,
    bool? isDeleted,
    List<String>? deletedFor,
    bool? isPinned,
    this.pinnedAt,
    this.pinnedBy,
  }) : _isSeen = isSeen ?? false,
       _isDelivered = isDelivered ?? false,
       _isSending = isSending ?? false,
       reactions = reactions ?? const {},
       _isEdited = isEdited ?? false,
       _isDeleted = isDeleted ?? false,
       _deletedFor = deletedFor ?? const [],
       _isPinned = isPinned ?? false;

  OneToOneMessageModel copyWith({
    String? senderId,
    String? receiverId,
    String? text,
    String? messageType,
    DateTime? timeSent,
    String? messageId,
    bool? isSeen,
    bool? isDelivered,
    bool? isSending,
    String? fileMessageData,
    String? repliedMessage,
    String? repliedTo,
    String? repliedMessageType,
    Map<String, String>? reactions,
    bool? isEdited,
    bool? isDeleted,
    List<String>? deletedFor,
    bool? isPinned,
    DateTime? pinnedAt,
    String? pinnedBy,
    bool clearPin = false,
  }) {
    return OneToOneMessageModel(
      senderId: senderId ?? this.senderId,
      receiverId: receiverId ?? this.receiverId,
      text: text ?? this.text,
      messageType: messageType ?? this.messageType,
      timeSent: timeSent ?? this.timeSent,
      messageId: messageId ?? this.messageId,
      isSeen: isSeen ?? this.isSeen,
      isDelivered: isDelivered ?? this.isDelivered,
      isSending: isSending ?? this.isSending,
      fileMessageData: fileMessageData ?? this.fileMessageData,
      repliedMessage: repliedMessage ?? this.repliedMessage,
      repliedTo: repliedTo ?? this.repliedTo,
      repliedMessageType: repliedMessageType ?? this.repliedMessageType,
      reactions: reactions ?? this.reactions,
      isEdited: isEdited ?? this.isEdited,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedFor: deletedFor ?? this.deletedFor,
      isPinned: clearPin ? false : (isPinned ?? this.isPinned),
      pinnedAt: clearPin ? null : (pinnedAt ?? this.pinnedAt),
      pinnedBy: clearPin ? null : (pinnedBy ?? this.pinnedBy),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'senderId': senderId,
      'receiverId': receiverId,
      'text': text,
      'messageType': messageType,
      'timeSent': timeSent.millisecondsSinceEpoch,
      'messageId': messageId,
      'isSeen': isSeen,
      'isDelivered': isDelivered,
      'fileMessageData': fileMessageData,
      'repliedMessage': repliedMessage,
      'repliedTo': repliedTo,
      'repliedMessageType': repliedMessageType,
      'reactions': reactions,
      'isEdited': isEdited,
      'isDeleted': isDeleted,
      'deletedFor': deletedFor,
      'isPinned': isPinned,
      'pinnedAt': pinnedAt?.millisecondsSinceEpoch,
      'pinnedBy': pinnedBy,
    };
  }

  static DateTime? _parseOptionalTime(dynamic rawTime) {
    if (rawTime == null) return null;
    if (rawTime is int) return DateTime.fromMillisecondsSinceEpoch(rawTime);
    if (rawTime is Timestamp) return rawTime.toDate();
    if (rawTime is String) {
      final asInt = int.tryParse(rawTime);
      return asInt != null
          ? DateTime.fromMillisecondsSinceEpoch(asInt)
          : DateTime.tryParse(rawTime);
    }
    return null;
  }

  factory OneToOneMessageModel.fromMap(Map<String, dynamic> map) {
    final parsedTime = _parseOptionalTime(map['timeSent']) ?? DateTime.now();

    Map<String, String> parsedReactions = {};
    if (map['reactions'] is Map) {
      (map['reactions'] as Map).forEach((k, v) {
        if (k != null && v != null) {
          parsedReactions[k.toString()] = v.toString();
        }
      });
    }

    return OneToOneMessageModel(
      senderId: map['senderId']?.toString() ?? '',
      receiverId: map['receiverId']?.toString() ?? '',
      text: map['text']?.toString() ?? '',
      messageType: map['messageType']?.toString() ?? "text",
      timeSent: parsedTime,
      messageId: map['messageId']?.toString() ?? '',
      isSeen: map['isSeen'] as bool? ?? false,
      isDelivered:
          map['isDelivered'] as bool? ?? (map['isSeen'] as bool? ?? false),
      isSending: false,
      fileMessageData: sanitizeMessageMediaField(
        map['fileMessageData']?.toString(),
      ),
      repliedMessage: map['repliedMessage']?.toString() ?? '',
      repliedTo: map['repliedTo']?.toString() ?? '',
      repliedMessageType: map['repliedMessageType']?.toString() ?? 'text',
      reactions: parsedReactions,
      isEdited: map['isEdited'] as bool? ?? false,
      isDeleted: map['isDeleted'] as bool? ?? false,
      deletedFor:
          (map['deletedFor'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      isPinned: map['isPinned'] as bool? ?? false,
      pinnedAt: _parseOptionalTime(map['pinnedAt']),
      pinnedBy: map['pinnedBy']?.toString(),
    );
  }
}
