import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_application_1/screens/item_feed_screen.dart';
import 'package:flutter_application_1/screens/create_item_screen.dart';
import 'package:flutter_application_1/screens/chat_list_screen.dart';
import 'package:flutter_application_1/screens/chat_detail_screen.dart';
import 'package:flutter_application_1/screens/transaction_status_screen.dart';
import 'package:flutter_application_1/screens/profile.dart';
import 'package:flutter_application_1/screens/calendar.dart';
import 'package:flutter_application_1/services/auth_api_service.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';
import 'package:flutter_application_1/services/chat_api_service.dart';
import 'package:flutter_application_1/services/socket_service.dart';
import 'package:flutter_application_1/services/in_app_notification_service.dart';
import 'package:flutter_application_1/services/notification_service.dart';
import 'package:flutter_application_1/services/fcm_service.dart';
import 'package:flutter_application_1/models/chat_models.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;
  int _unreadCount = 0;
  int? _userId;
  int _feedKey = 0;
  int _calendarKey = 0;
  int _createKey = 0;
  int _chatKey = 0;
  int _profileKey = 0;

  final AuthApiService _authApiService = AuthApiService();
  final AuthSessionService _sessionService = AuthSessionService();
  final ChatApiService _chatApiService = ChatApiService();
  final SocketService _socketService = SocketService();
  final NotificationService _notificationService = NotificationService();

  Timer? _chatRefreshTimer;
  StreamSubscription? _newMessageSub;
  StreamSubscription? _systemNotifSub;

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _initSocketAndNotifications();
    // Tự động làm mới số lượng tin nhắn chưa đọc mỗi 15 giây
    _chatRefreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      _loadUnreadCount();
    });
  }

  @override
  void dispose() {
    _chatRefreshTimer?.cancel();
    _newMessageSub?.cancel();
    _systemNotifSub?.cancel();
    super.dispose();
  }

  Future<void> _initSocketAndNotifications() async {
    try {
      await _notificationService.init();
      await _socketService.connect();
      FcmService().syncTokenWithBackend();

      _newMessageSub = _socketService.onNewMessage.listen((data) {
        final senderId = int.tryParse(data['sender_id']?.toString() ?? data['senderId']?.toString() ?? '');
        if (senderId == null || senderId == _userId) return;

        final conversationId = int.tryParse(data['conversation_id']?.toString() ?? data['conversationId']?.toString() ?? '');
        // Không pop thông báo nếu người dùng đang mở đúng cuộc trò chuyện này
        if (conversationId != null && conversationId == InAppNotificationService.activeConversationId) {
          return;
        }

        final senderName = data['sender_name']?.toString() ?? data['senderName']?.toString() ?? 'Người dùng';
        final senderAvatar = data['sender_avatar']?.toString() ?? data['senderAvatar']?.toString();
        final content = data['text']?.toString() ?? data['message']?.toString() ?? 'Đã gửi một tin nhắn';

        _loadUnreadCount();

        // 1. Tầng 1: Hiển thị Banner nổi trượt từ trên đỉnh màn hình xuống (In-App Top Banner)
        InAppNotificationService.show(
          title: senderName,
          body: content.startsWith('[APPOINTMENT_CARD]:') ? '🎁 Đã gửi Thẻ Hẹn lấy đồ cho bạn' : content,
          type: InAppNotificationType.message,
          avatarUrl: senderAvatar,
          onTap: () {
            if (_userId != null && conversationId != null) {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ChatDetailScreen(
                    currentUserId: _userId!,
                    conversationId: conversationId,
                    recipientId: senderId,
                    recipientName: senderName,
                    recipientAvatarUrl: senderAvatar,
                  ),
                ),
              );
            }
          },
        );

        // 2. Tầng 2: Đẩy thông báo xếp chồng ra hệ điều hành (Grouped Stack Notification)
        _notificationService.showMessageNotification(
          senderName: senderName,
          message: content.startsWith('[APPOINTMENT_CARD]:') ? '🎁 Đã gửi Thẻ Hẹn lấy đồ cho bạn' : content,
          conversationId: conversationId,
          senderId: senderId,
          avatarUrl: senderAvatar,
          currentUserId: _userId,
        );
      });

      _systemNotifSub = _socketService.onSystemNotification.listen((data) {
        final title = data['title']?.toString() ?? 'Thông báo từ LắcKy';
        final body = data['body']?.toString() ?? data['message']?.toString() ?? '';
        final transId = int.tryParse(data['transaction_id']?.toString() ?? '');

        // 1. Tầng 1: In-App Top Banner
        InAppNotificationService.show(
          title: title,
          body: body,
          type: InAppNotificationType.gift,
          onTap: () {
            if (transId != null && transId > 0) {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TransactionStatusScreen(
                    transactionId: transId,
                    currentUserId: _userId,
                  ),
                ),
              );
            }
          },
        );

        // 2. Tầng 2: Push ngoài màn hình khóa (Grouped Stack)
        _notificationService.showGiveawayNotification(
          title: title,
          body: body,
          transactionId: transId,
          currentUserId: _userId,
        );
      });
    } catch (_) {}
  }

  Future<void> _loadProfile() async {
    try {
      final token = await _sessionService.getToken();
      if (token == null || token.isEmpty) return;

      final result = await _authApiService.getMe(token: token);
      if (mounted && result.success && result.data != null) {
        setState(() {
          _userId = int.tryParse(result.data?['id']?.toString() ?? '');
        });
        _loadUnreadCount(); // Lấy số tin nhắn ngay sau khi biết userId
      }
    } catch (_) {}
  }

  Future<void> _loadUnreadCount() async {
    if (_userId == null) return;
    try {
      final result = await _chatApiService.getConversations();
      if (!mounted) return;
      if (result.success && result.data is List) {
        int total = 0;
        for (final item in result.data as List) {
          if (item is Map<String, dynamic>) {
            final conv = ChatConversation.fromJson(item);
            total += conv.unreadCount;
          }
        }
        if (mounted) {
          setState(() {
            _unreadCount = total;
          });
        }
      }
    } catch (_) {}
  }

  void _onTabTapped(int index) {
    setState(() {
      if (index == 0 && _currentIndex != 0) {
        _feedKey++;
      }
      if (index == 1) {
        _calendarKey++; // Tự động làm mới Lịch sẻ chia khi bấm vào tab Lịch
      }
      if (index == 2 && _currentIndex != 2) {
        _createKey++; // Làm mới form sạch sẽ khi chuyển vào tab Đăng đồ
      }
      if (index == 3) {
        _chatKey++; // Tự động làm mới danh sách tin nhắn khi chuyển vào tab Tin nhắn
      }
      if (index == 4) {
        _profileKey++;
      }
      _currentIndex = index;
    });
    if (index == 3) {
      _loadUnreadCount();
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> screens = [
      ItemFeedScreen(key: ValueKey(_feedKey), currentUserId: _userId),
      CalendarScreen(key: ValueKey(_calendarKey)),
      CreateItemScreen(
        key: ValueKey(_createKey),
        onItemCreated: () {
          setState(() {
            _currentIndex = 0;
            _feedKey++;
            _createKey++;
          });
        },
      ),
      ChatListScreen(
        key: ValueKey(_chatKey),
        currentUserId: _userId ?? 0,
      ),
      ProfileScreen(key: ValueKey(_profileKey)),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: screens,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 14,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 64,
            child: Row(
              children: [
                _buildNavItem(
                  0,
                  _currentIndex == 0 ? Icons.home_rounded : Icons.home_outlined,
                  'Trang chủ',
                ),
                _buildNavItem(
                  1,
                  _currentIndex == 1 ? Icons.calendar_month_rounded : Icons.calendar_month_outlined,
                  'Lịch',
                ),
                _buildCenterPostButton(),
                _buildMessengerNavItem(),
                _buildNavItem(
                  4,
                  _currentIndex == 4 ? Icons.person_rounded : Icons.person_outline_rounded,
                  'Cá nhân',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, String label) {
    final isSelected = _currentIndex == index;
    final color = isSelected ? Colors.teal : Colors.grey.shade400;

    return Expanded(
      child: InkWell(
        onTap: () => _onTabTapped(index),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 24, color: color),
              const SizedBox(height: 3),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2.0),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: GoogleFonts.beVietnamPro(
                      fontSize: 11,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCenterPostButton() {
    final isSelected = _currentIndex == 2;
    return Expanded(
      child: InkWell(
        onTap: () => _onTabTapped(2),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: Center(
          child: Container(
            width: 48,
            height: 34,
            decoration: BoxDecoration(
              color: isSelected ? Colors.teal : Colors.teal.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.add_rounded,
              color: isSelected ? Colors.white : Colors.teal.shade800,
              size: 28,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMessengerNavItem() {
    final isSelected = _currentIndex == 3;
    final color = isSelected ? Colors.teal : Colors.grey.shade400;

    return Expanded(
      child: InkWell(
        onTap: () => _onTabTapped(3),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  SvgPicture.string(
                    '''<svg viewBox="0 0 24 24"><path fill="currentColor" d="M12 2C6.477 2 2 6.145 2 11.258c0 2.914 1.455 5.518 3.735 7.185V22l3.419-1.876c.907.251 1.865.388 2.846.388 5.523 0 10-4.145 10-9.254C22 6.145 17.523 2 12 2z"/></svg>''',
                    width: 23,
                    height: 23,
                    colorFilter: ColorFilter.mode(
                      color,
                      BlendMode.srcIn,
                    ),
                  ),
                  if (_unreadCount > 0)
                    Positioned(
                      right: -6,
                      top: -3,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(
                          color: Colors.redAccent,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                        child: Text(
                          _unreadCount > 99 ? '99+' : _unreadCount.toString(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2.0),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Tin nhắn',
                    maxLines: 1,
                    style: GoogleFonts.beVietnamPro(
                      fontSize: 11,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}