import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/screens/chat_detail_screen.dart';
import 'package:flutter_application_1/screens/transaction_status_screen.dart';
import 'package:flutter_application_1/screens/notification_screen.dart';
import 'package:flutter_application_1/services/notification_preferences_service.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  // 1. Phân tách kênh và nhóm thông báo Chat
  static const String _chatGroupKey = 'com.reconnect.chat.group';
  static const int _chatSummaryId = 1000;
  static final List<String> _recentChatLines = [];

  // 2. Phân tách kênh và nhóm thông báo Tiến trình Trao tặng
  static const String _progressGroupKey = 'com.reconnect.progress.group';
  static const int _progressSummaryId = 2000;
  static final List<String> _recentProgressLines = [];

  // 3. Phân tách kênh và nhóm thông báo Nhắc hẹn 48h
  static const String _reminderGroupKey = 'com.reconnect.reminders.group';
  static const int _reminderSummaryId = 3000;
  static final List<String> _recentReminderLines = [];

  Future<void> init() async {
    if (_initialized) return;

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initializationSettings =
        InitializationSettings(
      android: initializationSettingsAndroid,
    );

    await _plugin.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        _handleNotificationTap(response.payload);
      },
    );

    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();

    _initialized = true;
  }

  /// Xử lý điều hướng khi người dùng bấm vào bất kỳ thông báo nào trên màn hình khóa/thanh thông báo
  static void _handleNotificationTap(String? payload) {
    if (payload == null || payload.isEmpty) return;

    try {
      final Map<String, dynamic> data = jsonDecode(payload);
      final type = data['type']?.toString();

      final navState = navigatorKey.currentState;
      if (navState == null) return;

      if (type == 'chat') {
        final conversationId = int.tryParse(data['conversationId']?.toString() ?? '');
        final recipientId = int.tryParse(data['recipientId']?.toString() ?? '') ?? 0;
        final recipientName = data['recipientName']?.toString() ?? 'Người dùng';
        final recipientAvatar = data['recipientAvatar']?.toString();
        final currentUserId = int.tryParse(data['currentUserId']?.toString() ?? '') ?? 0;

        navState.push(
          MaterialPageRoute(
            builder: (_) => ChatDetailScreen(
              currentUserId: currentUserId,
              conversationId: conversationId,
              recipientId: recipientId,
              recipientName: recipientName,
              recipientAvatarUrl: recipientAvatar,
            ),
          ),
        );
      } else if (type == 'transaction') {
        final transId = int.tryParse(data['transactionId']?.toString() ?? '') ?? 0;
        if (transId > 0) {
          navState.push(
            MaterialPageRoute(
              builder: (_) => TransactionStatusScreen(
                transactionId: transId,
              ),
            ),
          );
        }
      } else {
        navState.push(
          MaterialPageRoute(
            builder: (_) => const NotificationScreen(),
          ),
        );
      }
    } catch (e) {
      debugPrint('[NotificationService] Lỗi parse payload: $e');
    }
  }

  /// 1. THÔNG BÁO TRAO TẶNG & TIẾN TRÌNH ĐỒ (Xếp chồng trong nhóm Tiến trình riêng)
  Future<void> showGiveawayNotification({
    required String title,
    required String body,
    int? transactionId,
    int? currentUserId,
  }) async {
    if (!NotificationPreferencesService.isEnabledSync) return;
    await init();

    final id = DateTime.now().millisecondsSinceEpoch.remainder(1000000) + 10;
    final payload = jsonEncode({
      'type': 'transaction',
      'transactionId': transactionId,
      'currentUserId': currentUserId,
    });

    final androidDetails = AndroidNotificationDetails(
      'reconnect_giveaways',
      '📦 Tiến trình & Trao tặng',
      channelDescription: 'Thông báo về chốt tặng đồ, điểm hẹn lấy đồ và hoàn tất giao dịch',
      importance: Importance.max,
      priority: Priority.high,
      groupKey: _progressGroupKey,
      setAsGroupSummary: false,
      styleInformation: BigTextStyleInformation(
        body,
        contentTitle: title,
      ),
    );

    await _plugin.show(
      id,
      title,
      body,
      NotificationDetails(android: androidDetails),
      payload: payload,
    );

    await _updateProgressGroupSummary(title);
  }

  /// 2. THÔNG BÁO TIN NHẮN MỚI (Xếp chồng và phân biệt rõ từng người gửi)
  Future<void> showMessageNotification({
    required String senderName,
    required String message,
    int? conversationId,
    int? senderId,
    String? avatarUrl,
    int? currentUserId,
  }) async {
    if (!NotificationPreferencesService.isEnabledSync) return;
    await init();

    // ID riêng biệt theo từng cuộc trò chuyện / người gửi để người A và người B không bị đè lên nhau
    final notifId = (conversationId != null && conversationId > 0)
        ? (conversationId + 10000)
        : ((senderId != null && senderId > 0) ? (senderId + 20000) : (DateTime.now().millisecondsSinceEpoch.remainder(100000) + 20));

    final title = '💬 $senderName';
    final payload = jsonEncode({
      'type': 'chat',
      'conversationId': conversationId,
      'recipientId': senderId,
      'recipientName': senderName,
      'recipientAvatar': avatarUrl,
      'currentUserId': currentUserId,
    });

    final androidDetails = AndroidNotificationDetails(
      'reconnect_messages',
      '💬 Tin nhắn & Trò chuyện',
      channelDescription: 'Thông báo tin nhắn xin đồ và trao đổi trong phòng chat',
      importance: Importance.max,
      priority: Priority.high,
      groupKey: _chatGroupKey,
      setAsGroupSummary: false,
      styleInformation: BigTextStyleInformation(
        message,
        contentTitle: title,
        summaryText: senderName,
      ),
    );

    await _plugin.show(
      notifId,
      title,
      message,
      NotificationDetails(android: androidDetails),
      payload: payload,
    );

    await _updateChatGroupSummary('$senderName: $message');
  }

  /// 3. THÔNG BÁO NHẮC NHỞ HẾT HẠN GIỮ CHỖ 48H (Xếp chồng trong nhóm Nhắc hẹn)
  Future<void> showReminderNotification({
    required String title,
    required String body,
    int? transactionId,
    int? currentUserId,
  }) async {
    if (!NotificationPreferencesService.isEnabledSync) return;
    await init();

    final id = DateTime.now().millisecondsSinceEpoch.remainder(1000000) + 30;
    final payload = jsonEncode({
      'type': 'transaction',
      'transactionId': transactionId,
      'currentUserId': currentUserId,
    });

    final androidDetails = AndroidNotificationDetails(
      'reconnect_reminders',
      '⏰ Nhắc nhở hẹn lấy đồ',
      channelDescription: 'Nhắc nhở lịch hẹn lấy đồ và cập nhật giao dịch',
      importance: Importance.max,
      priority: Priority.high,
      groupKey: _reminderGroupKey,
      setAsGroupSummary: false,
      styleInformation: BigTextStyleInformation(
        body,
        contentTitle: title,
      ),
    );

    await _plugin.show(
      id,
      title,
      body,
      NotificationDetails(android: androidDetails),
      payload: payload,
    );

    await _updateReminderGroupSummary(title);
  }

  /// 4. THÔNG BÁO TÙY CHỌN CHUNG (Custom Notification)
  Future<void> showCustomNotification({
    required String title,
    required String body,
    Map<String, dynamic>? payloadData,
  }) async {
    if (!NotificationPreferencesService.isEnabledSync) return;
    await init();

    final id = DateTime.now().millisecondsSinceEpoch.remainder(1000000) + 40;
    final payload = payloadData != null ? jsonEncode(payloadData) : null;

    final androidDetails = AndroidNotificationDetails(
      'reconnect_general',
      '🔔 Thông báo chung LắcKy',
      channelDescription: 'Thông báo hệ thống và cộng đồng',
      importance: Importance.max,
      priority: Priority.high,
      groupKey: _progressGroupKey,
      setAsGroupSummary: false,
      styleInformation: BigTextStyleInformation(
        body,
        contentTitle: title,
      ),
    );

    await _plugin.show(
      id,
      title,
      body,
      NotificationDetails(android: androidDetails),
      payload: payload,
    );

    await _updateProgressGroupSummary(title);
  }

  /// Cập nhật thẻ tóm tắt nhóm Chat (Chat Group Summary)
  Future<void> _updateChatGroupSummary(String recentLine) async {
    _recentChatLines.insert(0, recentLine);
    if (_recentChatLines.length > 5) {
      _recentChatLines.removeLast();
    }

    final inboxStyle = InboxStyleInformation(
      _recentChatLines,
      contentTitle: '💬 Tin nhắn (${_recentChatLines.length} tin mới)',
      summaryText: 'LắcKy Chat',
    );

    final summaryDetails = AndroidNotificationDetails(
      'reconnect_messages_summary',
      'Tổng hợp tin nhắn',
      channelDescription: 'Cụm thông báo tin nhắn trò chuyện',
      importance: Importance.max,
      priority: Priority.high,
      groupKey: _chatGroupKey,
      setAsGroupSummary: true,
      styleInformation: inboxStyle,
    );

    await _plugin.show(
      _chatSummaryId,
      'LắcKy Chat',
      'Bạn có ${_recentChatLines.length} tin nhắn mới',
      NotificationDetails(android: summaryDetails),
      payload: jsonEncode({'type': 'notification_center'}),
    );
  }

  /// Cập nhật thẻ tóm tắt nhóm Tiến trình Trao tặng (Progress Group Summary)
  Future<void> _updateProgressGroupSummary(String recentLine) async {
    _recentProgressLines.insert(0, recentLine);
    if (_recentProgressLines.length > 5) {
      _recentProgressLines.removeLast();
    }

    final inboxStyle = InboxStyleInformation(
      _recentProgressLines,
      contentTitle: '📦 Tiến trình (${_recentProgressLines.length} cập nhật mới)',
      summaryText: 'LắcKy Trao tặng',
    );

    final summaryDetails = AndroidNotificationDetails(
      'reconnect_progress_summary',
      'Tổng hợp tiến trình trao tặng',
      channelDescription: 'Cụm thông báo tiến trình giao dịch và trao nhận',
      importance: Importance.max,
      priority: Priority.high,
      groupKey: _progressGroupKey,
      setAsGroupSummary: true,
      styleInformation: inboxStyle,
    );

    await _plugin.show(
      _progressSummaryId,
      'LắcKy Trao tặng',
      'Có ${_recentProgressLines.length} cập nhật giao dịch mới',
      NotificationDetails(android: summaryDetails),
      payload: jsonEncode({'type': 'notification_center'}),
    );
  }

  /// Cập nhật thẻ tóm tắt nhóm Nhắc hẹn 48h
  Future<void> _updateReminderGroupSummary(String recentLine) async {
    _recentReminderLines.insert(0, recentLine);
    if (_recentReminderLines.length > 5) {
      _recentReminderLines.removeLast();
    }

    final inboxStyle = InboxStyleInformation(
      _recentReminderLines,
      contentTitle: '⏰ Nhắc hẹn lấy đồ (${_recentReminderLines.length} nhắc nhở)',
      summaryText: 'LắcKy Hẹn lấy đồ',
    );

    final summaryDetails = AndroidNotificationDetails(
      'reconnect_reminders_summary',
      'Tổng hợp nhắc hẹn',
      channelDescription: 'Cụm thông báo nhắc nhở hẹn lấy đồ',
      importance: Importance.max,
      priority: Priority.high,
      groupKey: _reminderGroupKey,
      setAsGroupSummary: true,
      styleInformation: inboxStyle,
    );

    await _plugin.show(
      _reminderSummaryId,
      'LắcKy Nhắc hẹn',
      'Bạn có ${_recentReminderLines.length} nhắc hẹn cần lưu ý',
      NotificationDetails(android: summaryDetails),
      payload: jsonEncode({'type': 'notification_center'}),
    );
  }

  Future<void> scheduleDailyNotifications() async {
    // Có thể bổ sung lịch nhắc nhở định kỳ nếu cần
  }
}
