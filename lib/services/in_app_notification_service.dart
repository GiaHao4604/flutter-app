import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/services/post_api_service.dart';
import 'package:flutter_application_1/services/notification_preferences_service.dart';

enum InAppNotificationType {
  gift,
  message,
  reminder,
  system,
}

class InAppNotificationItem {
  final String title;
  final String body;
  final InAppNotificationType type;
  final String? avatarUrl;
  final VoidCallback? onTap;
  final DateTime createdAt;

  InAppNotificationItem({
    required this.title,
    required this.body,
    this.type = InAppNotificationType.system,
    this.avatarUrl,
    this.onTap,
  }) : createdAt = DateTime.now();
}

class InAppNotificationService {
  static final List<InAppNotificationItem> _queue = [];
  static bool _isShowing = false;
  static OverlayEntry? _currentEntry;
  static int? activeConversationId;
  static String? _lastNotificationKey;
  static DateTime? _lastNotificationTime;

  /// Hiển thị thông báo nổi trượt từ trên đỉnh màn hình xuống (In-App Top Banner)
  static void show({
    required String title,
    required String body,
    InAppNotificationType type = InAppNotificationType.system,
    String? avatarUrl,
    VoidCallback? onTap,
  }) {
    // 0. Kiểm tra nếu người dùng đã TẮT thông báo trong Cài đặt Profile
    if (!NotificationPreferencesService.isEnabledSync) {
      return;
    }

    // 1. Chống lặp thông báo (Debounce / Anti-Spam trong vòng 1.5 giây)
    final notifKey = '$title:$body';
    final now = DateTime.now();
    if (_lastNotificationKey == notifKey &&
        _lastNotificationTime != null &&
        now.difference(_lastNotificationTime!).inMilliseconds < 1500) {
      return; // Bỏ qua thông báo trùng lặp liên tiếp
    }
    _lastNotificationKey = notifKey;
    _lastNotificationTime = now;

    // 2. Giới hạn hàng đợi tối đa 3 thông báo liên tiếp để tránh nghẽn
    if (_queue.length >= 3) {
      _queue.removeAt(0);
    }

    final item = InAppNotificationItem(
      title: title,
      body: body,
      type: type,
      avatarUrl: avatarUrl,
      onTap: onTap,
    );

    _queue.add(item);
    _processQueue();
  }

  static void _processQueue() {
    if (_isShowing || _queue.isEmpty) return;

    final overlayState = navigatorKey.currentState?.overlay;
    if (overlayState == null) {
      // Nếu chưa sẵn sàng overlay, thử lại sau 300ms
      Future.delayed(const Duration(milliseconds: 300), _processQueue);
      return;
    }

    _isShowing = true;
    final item = _queue.removeAt(0);

    _currentEntry = OverlayEntry(
      builder: (context) => _TopNotificationBannerWidget(
        item: item,
        onDismissed: () {
          _removeCurrentEntry();
          // Chờ 250ms sau khi đóng để hiển thị thông báo tiếp theo nếu có trong hàng đợi
          Future.delayed(const Duration(milliseconds: 250), () {
            _isShowing = false;
            _processQueue();
          });
        },
      ),
    );

    overlayState.insert(_currentEntry!);
  }

  static void _removeCurrentEntry() {
    try {
      _currentEntry?.remove();
    } catch (_) {}
    _currentEntry = null;
  }
}

class _TopNotificationBannerWidget extends StatefulWidget {
  final InAppNotificationItem item;
  final VoidCallback onDismissed;

  const _TopNotificationBannerWidget({
    required this.item,
    required this.onDismissed,
  });

  @override
  State<_TopNotificationBannerWidget> createState() => _TopNotificationBannerWidgetState();
}

class _TopNotificationBannerWidgetState extends State<_TopNotificationBannerWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _offsetAnimation;
  late Animation<double> _fadeAnimation;
  Timer? _autoDismissTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
      reverseDuration: const Duration(milliseconds: 280),
    );

    _offsetAnimation = Tween<Offset>(
      begin: const Offset(0, -1.2),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack, reverseCurve: Curves.easeInQuad));

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(_controller);

    _controller.forward();

    // Tự động đóng sau 3.8 giây
    _autoDismissTimer = Timer(const Duration(milliseconds: 3800), _dismiss);
  }

  @override
  void dispose() {
    _autoDismissTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _dismiss() {
    _autoDismissTimer?.cancel();
    if (mounted) {
      _controller.reverse().then((_) {
        widget.onDismissed();
      });
    } else {
      widget.onDismissed();
    }
  }

  ({Color iconBg, Color iconColor, IconData iconData, Color borderColor, Color topBarColor}) _getStyle() {
    switch (widget.item.type) {
      case InAppNotificationType.gift:
        return (
          iconBg: const Color(0xFFDCFCE7),
          iconColor: const Color(0xFF15803D),
          iconData: Icons.volunteer_activism_rounded,
          borderColor: const Color(0xFF86EFAC),
          topBarColor: const Color(0xFF16A34A),
        );
      case InAppNotificationType.message:
        return (
          iconBg: const Color(0xFFEFF6FF),
          iconColor: const Color(0xFF2563EB),
          iconData: Icons.chat_bubble_rounded,
          borderColor: const Color(0xFF93C5FD),
          topBarColor: const Color(0xFF2563EB),
        );
      case InAppNotificationType.reminder:
        return (
          iconBg: const Color(0xFFFEF3C7),
          iconColor: const Color(0xFFD97706),
          iconData: Icons.timer_outlined,
          borderColor: const Color(0xFFFDE68A),
          topBarColor: const Color(0xFFD97706),
        );
      case InAppNotificationType.system:
        return (
          iconBg: const Color(0xFFF0FDFA),
          iconColor: const Color(0xFF0F766E),
          iconData: Icons.notifications_active_rounded,
          borderColor: const Color(0xFF99F6E4),
          topBarColor: const Color(0xFF0F766E),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = _getStyle();
    final topPadding = MediaQuery.of(context).padding.top;

    return Positioned(
      top: topPadding > 0 ? topPadding + 6 : 14,
      left: 14,
      right: 14,
      child: SlideTransition(
        position: _offsetAnimation,
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: Dismissible(
            key: UniqueKey(),
            direction: DismissDirection.up,
            onDismissed: (_) => _dismiss(),
            child: Material(
              color: Colors.transparent,
              child: GestureDetector(
                onTap: () {
                  _dismiss();
                  widget.item.onTap?.call();
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: style.borderColor, width: 1.2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 20,
                        offset: const Offset(0, 6),
                      ),
                      BoxShadow(
                        color: style.iconColor.withValues(alpha: 0.08),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Thanh màu chỉ thị loại thông báo
                        Container(
                          height: 3.5,
                          width: double.infinity,
                          color: style.topBarColor,
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              // Avatar hoặc Icon
                              if (widget.item.avatarUrl != null && widget.item.avatarUrl!.isNotEmpty)
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.network(
                                    PostApiService.resolveMediaUrl(widget.item.avatarUrl!),
                                    width: 42,
                                    height: 42,
                                    fit: BoxFit.cover,
                                    errorBuilder: (context, error, stackTrace) => Container(
                                      width: 42,
                                      height: 42,
                                      color: style.iconBg,
                                      child: Icon(style.iconData, color: style.iconColor, size: 22),
                                    ),
                                  ),
                                )
                              else
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: style.iconBg,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(style.iconData, color: style.iconColor, size: 22),
                                ),
                              const SizedBox(width: 12),

                              // Nội dung thông báo
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            widget.item.title,
                                            style: GoogleFonts.beVietnamPro(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.grey.shade900,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        Text(
                                          'Vừa xong',
                                          style: GoogleFonts.beVietnamPro(
                                            fontSize: 10.5,
                                            color: Colors.grey.shade400,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2.5),
                                    Text(
                                      widget.item.body,
                                      style: GoogleFonts.beVietnamPro(
                                        fontSize: 12,
                                        color: Colors.grey.shade700,
                                        height: 1.3,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(Icons.chevron_right_rounded, color: Colors.grey.shade400, size: 20),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
