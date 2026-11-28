import 'dart:convert';

class ChatUser {
  const ChatUser({
    required this.id,
    required this.name,
    this.avatarUrl,
  });

  final int id;
  final String name;
  final String? avatarUrl;

  factory ChatUser.fromJson(Map<String, dynamic> json) {
    return ChatUser(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      name: json['partner_name']?.toString() ?? json['name']?.toString() ?? 'Người dùng',
      avatarUrl: json['partner_avatar']?.toString() ?? json['avatar_url']?.toString(),
    );
  }
}

class ChatConversation {
  const ChatConversation({
    required this.conversationId,
    required this.partner,
    required this.lastMessage,
    required this.lastMessageTime,
    required this.unreadCount,
    required this.hasImage,
  });

  /// Chuyển đổi các tin nhắn hệ thống / thẻ hẹn / vị trí JSON thành định dạng tóm tắt thân thiện
  static String formatLastMessage(String rawMessage, {String? imageUrl}) {
    if (imageUrl != null && imageUrl.isNotEmpty) {
      return '📷 [Hình ảnh]';
    }
    final raw = rawMessage.trim();
    if (raw.isEmpty) {
      return 'Bắt đầu cuộc trò chuyện...';
    }
    if (raw.startsWith('[APPOINTMENT_CARD]:')) {
      try {
        final jsonStr = raw.replaceFirst('[APPOINTMENT_CARD]:', '');
        final data = jsonDecode(jsonStr);
        final itemTitle = data['item_title']?.toString() ?? '';
        if (itemTitle.isNotEmpty) {
          return '📅 [Lịch hẹn] Hẹn lấy: $itemTitle';
        }
        return '📅 [Lịch hẹn] Thông tin hẹn lấy đồ';
      } catch (_) {
        return '📅 [Lịch hẹn] Thông tin hẹn lấy đồ';
      }
    }
    if (raw.startsWith('[LOCATION_CARD]:')) {
      try {
        final jsonStr = raw.replaceFirst('[LOCATION_CARD]:', '');
        final data = jsonDecode(jsonStr);
        final addr = data['address']?.toString() ?? '';
        if (addr.isNotEmpty) {
          return '📍 [Vị trí] $addr';
        }
        return '📍 [Vị trí] Đã chia sẻ điểm hẹn';
      } catch (_) {
        return '📍 [Vị trí] Đã chia sẻ điểm hẹn';
      }
    }
    if (raw.startsWith('[TRANSACTION_CANCELLED]:')) {
      try {
        final jsonStr = raw.replaceFirst('[TRANSACTION_CANCELLED]:', '');
        final data = jsonDecode(jsonStr);
        final itemTitle = data['item_title']?.toString() ?? '';
        if (itemTitle.isNotEmpty) {
          return '❌ [Hủy hẹn] Đã hủy chốt: $itemTitle';
        }
        return '❌ [Hủy hẹn] Đã hủy hẹn lấy đồ';
      } catch (_) {
        return '❌ [Hủy hẹn] Đã hủy hẹn lấy đồ';
      }
    }
    if (raw.startsWith('[SHARED_POST]:')) {
      return '🎁 [Món đồ chia sẻ]';
    }
    return raw;
  }

  factory ChatConversation.fromJson(Map<String, dynamic> json) {
    final rawMessage = json['last_message']?.toString() ?? '';
    final lastImage = json['last_image_url']?.toString();
    final preview = formatLastMessage(rawMessage, imageUrl: lastImage);

    return ChatConversation(
      conversationId: int.tryParse(json['conversation_id']?.toString() ?? '') ?? 0,
      partner: ChatUser.fromJson(json),
      lastMessage: preview,
      lastMessageTime: json['last_message_at']?.toString() ?? '',
      unreadCount: int.tryParse(json['unread_count']?.toString() ?? '0') ?? 0,
      hasImage: lastImage != null && lastImage.isNotEmpty,
    );
  }

  final int conversationId;
  final ChatUser partner;
  final String lastMessage;
  final String lastMessageTime;
  final int unreadCount;
  final bool hasImage;
}

class SharedPost {
  const SharedPost({
    required this.id,
    this.imageUrl,
    this.caption,
    this.authorId,
    this.authorName,
    this.authorAvatar,
    this.createdAt,
  });

  final int id;
  final String? imageUrl;
  final String? caption;
  final int? authorId;
  final String? authorName;
  final String? authorAvatar;
  final DateTime? createdAt;

  factory SharedPost.fromJson(Map<String, dynamic> json) {
    return SharedPost(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      imageUrl: json['image_url']?.toString(),
      caption: json['caption']?.toString(),
      authorId: int.tryParse(json['author_id']?.toString() ?? ''),
      authorName: json['author_name']?.toString(),
      authorAvatar: json['author_avatar']?.toString(),
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString())?.toLocal() : null,
    );
  }
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    this.text,
    this.imageUrl,
    this.sharedPost,
    required this.isSeen,
    required this.createdAt,
    required this.isMe,
    this.status,
    this.isDeleted = false,
    this.replyTo,
  });

  final int id;
  final int conversationId;
  final int senderId;
  final String? text;
  final String? imageUrl;
  final SharedPost? sharedPost;
  final bool isSeen;
  final DateTime createdAt;
  final bool isMe;
  final String? status;
  final bool isDeleted;
  final ReplyToMessage? replyTo;

  factory ChatMessage.fromJson(Map<String, dynamic> json, int currentUserId) {
    final imageUrl = json['image_url']?.toString();
    final sharedPostData = json['shared_post'];
    return ChatMessage(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      conversationId: int.tryParse(json['conversation_id']?.toString() ?? '') ?? 0,
      senderId: int.tryParse(json['sender_id']?.toString() ?? '') ?? 0,
      text: json['text']?.toString() ?? json['message']?.toString(),
      imageUrl: imageUrl != null && imageUrl.isNotEmpty ? imageUrl : null,
      sharedPost: sharedPostData is Map<String, dynamic> ? SharedPost.fromJson(sharedPostData) : null,
      isSeen: json['is_seen'] == 1 || json['is_seen'] == true,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
      isMe: int.tryParse(json['sender_id']?.toString() ?? '') == currentUserId,
      status: json['status']?.toString(),
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
      replyTo: json['reply_to'] != null ? ReplyToMessage.fromJson(json['reply_to']) : null,
    );
  }

  String get previewText {
    if (isDeleted) {
      return 'Tin nhắn đã thu hồi';
    }
    if (sharedPost != null) {
      return '📸 Đã chia sẻ một bài viết';
    }
    if (imageUrl != null && imageUrl!.isNotEmpty) {
      return '📷 Ảnh';
    }
    return ChatConversation.formatLastMessage(text ?? '');
  }
}

class ReplyToMessage {
  const ReplyToMessage({
    required this.id,
    required this.text,
    required this.senderName,
  });

  final int id;
  final String text;
  final String senderName;

  factory ReplyToMessage.fromJson(Map<String, dynamic> json) {
    return ReplyToMessage(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      text: json['text']?.toString() ?? '',
      senderName: json['sender_name']?.toString() ?? 'Người dùng',
    );
  }
}
