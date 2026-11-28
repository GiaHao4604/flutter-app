import 'dart:convert';

class NotificationModel {
  final int id;
  final int userId;
  final String title;
  final String body;
  final String? type;
  final int? dataId;
  final bool isRead;
  final DateTime createdAt;
  final Map<String, dynamic>? postSnapshot;

  NotificationModel({
    required this.id,
    required this.userId,
    required this.title,
    required this.body,
    this.type,
    this.dataId,
    required this.isRead,
    required this.createdAt,
    this.postSnapshot,
  });

  NotificationModel copyWith({bool? isRead}) {
    return NotificationModel(
      id: id,
      userId: userId,
      title: title,
      body: body,
      type: type,
      dataId: dataId,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
      postSnapshot: postSnapshot,
    );
  }

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic>? parsedSnapshot;
    if (json['post_snapshot'] != null) {
      if (json['post_snapshot'] is String) {
        try {
          parsedSnapshot = jsonDecode(json['post_snapshot']);
        } catch (e) {
          // parse error
        }
      } else if (json['post_snapshot'] is Map) {
        parsedSnapshot = Map<String, dynamic>.from(json['post_snapshot']);
      }
    }

    return NotificationModel(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      userId: int.tryParse(json['user_id']?.toString() ?? '') ?? 0,
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      type: json['type']?.toString(),
      dataId: int.tryParse(json['data_id']?.toString() ?? ''),
      isRead: (json['is_read'] == 1 || json['is_read'] == true),
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'].toString()).toLocal()
          : DateTime.now(),
      postSnapshot: parsedSnapshot,
    );
  }
}
