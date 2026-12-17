import 'package:cloud_firestore/cloud_firestore.dart';

class SubtaskModel {
  final String? id;
  final String title;
  final String description;
  final bool completed;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String parentTaskId;
  final List<String> photoUrls;

  SubtaskModel({
    this.id,
    required this.title,
    this.description = '',
    this.completed = false,
    this.createdAt,
    this.updatedAt,
    required this.parentTaskId,
    this.photoUrls = const [],
  });

  static List<String> _parsePhotoUrls(Map<String, dynamic> data) {
    final urls = <String>[];
    final rawList = data['photoUrls'];
    if (rawList is List) {
      for (final item in rawList) {
        final clean = item?.toString().trim() ?? '';
        if (clean.isNotEmpty && !urls.contains(clean)) {
          urls.add(clean);
        }
      }
    }
    final legacySingle = data['photoUrl']?.toString().trim() ?? '';
    if (legacySingle.isNotEmpty && !urls.contains(legacySingle)) {
      urls.add(legacySingle);
    }
    return urls;
  }

  factory SubtaskModel.fromFirestore(DocumentSnapshot doc) {
    final data = (doc.data() as Map<String, dynamic>?) ?? const {};
    return SubtaskModel(
      id: doc.id,
      title: data['title'] ?? '',
      description: data['description'] ?? '',
      completed: data['completed'] ?? false,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
      parentTaskId: data['parentTaskId'] ?? '',
      photoUrls: _parsePhotoUrls(data),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'title': title,
      'description': description,
      'completed': completed,
      'createdAt': createdAt != null ? Timestamp.fromDate(createdAt!) : FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      'parentTaskId': parentTaskId,
      'photoUrls': photoUrls,
    };
  }

  SubtaskModel copyWith({
    String? id,
    String? title,
    String? description,
    bool? completed,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? parentTaskId,
    List<String>? photoUrls,
  }) {
    return SubtaskModel(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      completed: completed ?? this.completed,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      parentTaskId: parentTaskId ?? this.parentTaskId,
      photoUrls: photoUrls ?? this.photoUrls,
    );
  }
}