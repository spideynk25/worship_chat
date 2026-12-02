// Complete GroupModel class with the hasUnseenForUser method

import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/features/group/utils/group_template_helper.dart';

class GroupModel {
  final String senderId;
  final String name;
  final String groupId;
  final String lastMessage;
  final String groupPic;
  final List<String> membersUid;
  final DateTime? timeSent;
  final List<String> fcmTokens;
  final Map<String, dynamic> unseenMessages;
  final String? queendom;
  final int? order;
  final int? priority;
  final String? family;
  final String? position;
  final String? chatBackgroundUrl;
  final String? wish;
  final String? livingPlace;
  final int galleryCount;
  final DateTime? lastGalleryUpdate;
  final String? parentGroupId;
  final String? parentGroupName;
  final bool isSubGroup;
  final String? subGroupType;
  final bool isRoleplayActive;
  final String? roleplayStartedBy;
  final int roleplayIntervalSeconds;
  final String roleplayMode;

  GroupModel({
    required this.senderId,
    required this.name,
    required this.groupId,
    required this.lastMessage,
    required this.groupPic,
    required this.membersUid,
    this.timeSent,
    required this.fcmTokens,
    required this.unseenMessages,
    this.queendom,
    this.family,
    this.position,
    this.order,
    this.priority,
    this.chatBackgroundUrl,
    this.wish,
    this.livingPlace,
    this.galleryCount = 0,
    this.lastGalleryUpdate,
    this.parentGroupId,
    this.parentGroupName,
    this.isSubGroup = false,
    this.subGroupType,
    this.isRoleplayActive = false,
    this.roleplayStartedBy,
    this.roleplayIntervalSeconds = 15,
    this.roleplayMode = 'automatic',
  });

  /// Helper getter to get living place or fallback to name
  String get effectiveLivingPlace {
    if (livingPlace != null && livingPlace!.trim().isNotEmpty) {
      return GroupTemplateHelper.cleanLivingPlace(
        livingPlace!.trim(),
        position: position,
        family: family,
      );
    }
    if (position != null && position!.isNotEmpty && position != 'None') {
      final template = GroupTemplateHelper.generateTemplate(
        position: position!,
        name: name,
        family: family ?? '',
      );
      if (template.livingPlace.isNotEmpty) {
        return template.livingPlace;
      }
    }
    return name;
  }

  /// Helper getter to get deity/member name with position (e.g. Queen Pooja, Princess Krithi, Wife of Queen Pooja - Samantha, Fuck Toy of Queen Pooja - Samantha)
  String get nameWithPosition => GroupTemplateHelper.getNameWithPosition(
        name: name,
        position: position,
        family: family,
        isSubGroup: isSubGroup,
        parentGroupName: parentGroupName,
        subGroupType: subGroupType,
      );

  bool get isFuckToySubGroup =>
      isSubGroup &&
      (subGroupType == 'fuckToy' ||
          subGroupType == 'fuck_toy' ||
          subGroupType == 'fuck toy');

  bool get isWifeSubGroup => isSubGroup && !isFuckToySubGroup;

  String get subGroupDisplayCategory =>
      isFuckToySubGroup ? 'Fuck Toy' : 'Wife';

  // Helper method to check if a specific user has unseen messages
  bool hasUnseenForUser(String userId) {
    return unseenMessages[userId] == true;
  }

  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'senderId': senderId,
      'name': name,
      'groupId': groupId,
      'lastMessage': lastMessage,
      'groupPic': groupPic,
      'membersUid': membersUid,
      'timeSent': timeSent?.millisecondsSinceEpoch,
      'fcmTokens': fcmTokens,
      'unseenMessages': unseenMessages,
      'queendom': queendom,
      'order': priority ?? order,
      'priority': priority ?? order,
      'family': family,
      'position': position,
      'wish': wish,
      'livingPlace': livingPlace,
      'galleryCount': galleryCount,
      'parentGroupId': parentGroupId,
      'parentGroupName': parentGroupName,
      'isSubGroup': isSubGroup,
      'subGroupType': subGroupType,
      'isRoleplayActive': isRoleplayActive,
      'roleplayStartedBy': roleplayStartedBy,
      'roleplayIntervalSeconds': roleplayIntervalSeconds,
      'roleplayMode': roleplayMode,
    };
    if (lastGalleryUpdate != null) {
      map['lastGalleryUpdate'] = lastGalleryUpdate!.millisecondsSinceEpoch;
    }
    if (chatBackgroundUrl != null && chatBackgroundUrl!.trim().isNotEmpty) {
      map['chatBackgroundUrl'] = chatBackgroundUrl!.trim();
    }
    return map;
  }

  @override
  String toString() {
    return lastMessage;
  }

  GroupModel copyWith({
    String? senderId,
    String? name,
    String? groupId,
    String? lastMessage,
    String? groupPic,
    List<String>? membersUid,
    DateTime? timeSent,
    List<String>? fcmTokens,
    Map<String, dynamic>? unseenMessages,
    String? queendom,
    int? order,
    int? priority,
    String? family,
    String? position,
    String? chatBackgroundUrl,
    String? wish,
    String? livingPlace,
    int? galleryCount,
    DateTime? lastGalleryUpdate,
    String? parentGroupId,
    String? parentGroupName,
    bool? isSubGroup,
    String? subGroupType,
    bool? isRoleplayActive,
    String? roleplayStartedBy,
    int? roleplayIntervalSeconds,
    String? roleplayMode,
  }) {
    return GroupModel(
      senderId: senderId ?? this.senderId,
      name: name ?? this.name,
      groupId: groupId ?? this.groupId,
      lastMessage: lastMessage ?? this.lastMessage,
      groupPic: groupPic ?? this.groupPic,
      membersUid: membersUid ?? this.membersUid,
      timeSent: timeSent ?? this.timeSent,
      fcmTokens: fcmTokens ?? this.fcmTokens,
      unseenMessages: unseenMessages ?? this.unseenMessages,
      queendom: queendom ?? this.queendom,
      order: order ?? this.order,
      priority: priority ?? this.priority,
      family: family ?? this.family,
      position: position ?? this.position,
      chatBackgroundUrl: chatBackgroundUrl ?? this.chatBackgroundUrl,
      wish: wish ?? this.wish,
      livingPlace: livingPlace ?? this.livingPlace,
      galleryCount: galleryCount ?? this.galleryCount,
      lastGalleryUpdate: lastGalleryUpdate ?? this.lastGalleryUpdate,
      parentGroupId: parentGroupId ?? this.parentGroupId,
      parentGroupName: parentGroupName ?? this.parentGroupName,
      isSubGroup: isSubGroup ?? this.isSubGroup,
      subGroupType: subGroupType ?? this.subGroupType,
      isRoleplayActive: isRoleplayActive ?? this.isRoleplayActive,
      roleplayStartedBy: roleplayStartedBy ?? this.roleplayStartedBy,
      roleplayIntervalSeconds:
          roleplayIntervalSeconds ?? this.roleplayIntervalSeconds,
      roleplayMode: roleplayMode ?? this.roleplayMode,
    );
  }

  factory GroupModel.fromMap(Map<String, dynamic> map) {
    // Handle backward compatibility
    Map<String, dynamic> unseenMap = {};

    if (map.containsKey('unseenMessages') && map['unseenMessages'] != null) {
      unseenMap = Map<String, dynamic>.from(map['unseenMessages']);
    } else if (map.containsKey('unseenCount')) {
      final bool oldUnseenCount = map['unseenCount'] as bool? ?? false;
      final senderId = map['senderId'] as String?;
      final members = map['membersUid'] != null
          ? List<String>.from(map['membersUid'])
          : <String>[];

      for (var uid in members) {
        if (uid != senderId) {
          unseenMap[uid] = oldUnseenCount;
        } else {
          unseenMap[uid] = false;
        }
      }
    }

    final priorityVal =
        (map['priority'] as num?)?.toInt() ?? (map['order'] as num?)?.toInt();

    final parentGrpId = map['parentGroupId'] as String?;
    final isSubGrp = (map['isSubGroup'] as bool?) ??
        (parentGrpId != null && parentGrpId.isNotEmpty);

    return GroupModel(
      senderId: map['senderId'] ?? '',
      name: map['name'] ?? '',
      groupId: map['groupId'] ?? '',
      lastMessage: map['lastMessage'] ?? '',
      groupPic: sanitizeMediaUrl(map['groupPic']?.toString()) ?? '',
      membersUid: map['membersUid'] != null
          ? List<String>.from(map['membersUid'])
          : [],
      timeSent: map['timeSent'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['timeSent'])
          : null,
      fcmTokens: map['fcmTokens'] != null
          ? List<String>.from(map['fcmTokens'])
          : [],
      unseenMessages: unseenMap,
      queendom: map['queendom'],
      order: priorityVal,
      priority: priorityVal,
      family: map['family'],
      position: map['position'],
      chatBackgroundUrl: sanitizeMediaUrl(map['chatBackgroundUrl']?.toString()),
      wish: map['wish'],
      livingPlace: map['livingPlace'] as String?,
      galleryCount: (map['galleryCount'] as num?)?.toInt() ?? 0,
      lastGalleryUpdate: _parseOptionalEpoch(map['lastGalleryUpdate']),
      parentGroupId: parentGrpId,
      parentGroupName: map['parentGroupName'] as String?,
      isSubGroup: isSubGrp,
      subGroupType: map['subGroupType'] as String?,
      isRoleplayActive: (map['isRoleplayActive'] as bool?) ?? false,
      roleplayStartedBy: map['roleplayStartedBy'] as String?,
      roleplayIntervalSeconds:
          (map['roleplayIntervalSeconds'] as num?)?.toInt() ?? 15,
      roleplayMode: (map['roleplayMode'] as String?) ?? 'automatic',
    );
  }

  static DateTime? _parseOptionalEpoch(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) {
      return DateTime.fromMillisecondsSinceEpoch(raw.toInt());
    }
    if (raw is DateTime) return raw;
    try {
      final dynamic converted = (raw as dynamic).toDate();
      if (converted is DateTime) return converted;
    } catch (_) {}
    return null;
  }
}
