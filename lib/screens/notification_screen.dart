import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_application_1/services/notification_api_service.dart';
import 'package:flutter_application_1/services/auth_api_service.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';
import 'package:flutter_application_1/models/notification_model.dart';
import 'package:flutter_application_1/screens/transaction_status_screen.dart';
import 'package:flutter_application_1/screens/transaction_list_screen.dart';

class _DisplayNotification {
  final NotificationModel primary;
  final List<NotificationModel> groupedItems;
  final String displayTitle;
  final String displayBody;
  final bool isGroup;

  _DisplayNotification({
    required this.primary,
    required this.groupedItems,
    required this.displayTitle,
    required this.displayBody,
    this.isGroup = false,
  });

  bool get hasUnread => groupedItems.any((n) => !n.isRead);
  DateTime get latestTime => primary.createdAt;
}

class NotificationScreen extends StatefulWidget {
  final int? currentUserId;
  const NotificationScreen({super.key, this.currentUserId});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  List<NotificationModel> _notifications = [];
  bool _isLoading = true;
  int? _userId;
  String _categoryFilter = 'all';

  @override
  void initState() {
    super.initState();
    _userId = widget.currentUserId;
    _initData();
  }

  Future<void> _initData() async {
    if (_userId == null) {
      final token = await AuthSessionService().getToken();
      if (token != null && token.isNotEmpty) {
        final me = await AuthApiService().getMe(token: token);
        if (me.success && me.data != null) {
          _userId = int.tryParse(me.data?['id']?.toString() ?? '');
        }
      }
    }
    await _fetchData();
  }

  Future<void> _fetchData() async {
    if (mounted) setState(() => _isLoading = true);
    try {
      final notifRes = await NotificationApiService.getNotifications();
      if (mounted) {
        setState(() {
          if (notifRes.success && notifRes.data != null) {
            _notifications = notifRes.data!;
          }
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _markAllAsRead() async {
    final unreadIds = _notifications.where((n) => !n.isRead).map((n) => n.id).toList();
    if (unreadIds.isEmpty) return;

    for (final id in unreadIds) {
      // ignore: unawaited_futures
      NotificationApiService.markAsRead(id);
    }
    setState(() {
      _notifications = _notifications.map((n) => n.copyWith(isRead: true)).toList();
    });
  }

  bool _isTransactionNotif(NotificationModel n) {
    if (n.type == 'transaction') return true;
    if (n.type == 'system') return false;
    final t = '${n.title} ${n.body}'.toLowerCase();
    return t.contains('tặng') ||
        t.contains('nhận') ||
        t.contains('xin món') ||
        t.contains('hẹn') ||
        t.contains('chốt') ||
        t.contains('từ chối') ||
        t.contains('giao dịch');
  }

  /// Chip "Trao nhận" chỉ hiển thị các thông báo tặng đồ / nhận đồ thành công (bỏ yêu cầu mới, từ chối, hủy)
  bool _isGiveawaySuccessNotif(NotificationModel n) {
    final t = '${n.title} ${n.body}'.toLowerCase();
    if (t.contains('từ chối') ||
        t.contains('đã được hủy') ||
        t.contains('bị hủy') ||
        t.contains('yêu cầu xin đồ mới') ||
        t.contains('đã gửi yêu cầu xin món')) {
      return false;
    }
    return t.contains('hoàn tất') ||
        t.contains('thành công') ||
        t.contains('được chấp nhận') ||
        t.contains('đồng ý tặng');
  }

  bool _isChatNoise(NotificationModel n) {
    final t = '${n.title} ${n.body}'.toLowerCase();
    return t.contains('tin nhắn') ||
        t.contains('nhắn tin') ||
        t.contains('gửi tin nhắn') ||
        t.contains('vừa nhắn');
  }

  /// Gộp các thông báo trùng lặp (nhiều người xin cùng 1 món trong ngày & bản ghi lặp nội dung)
  List<_DisplayNotification> _buildDeduplicatedList(List<NotificationModel> raw) {
    final clean = raw.where((n) => !_isChatNoise(n)).toList();
    clean.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final List<_DisplayNotification> result = [];
    final Set<int> consumedIds = {};
    final Set<String> seenExactKeys = {};
    final reqRegex = RegExp(r'^(.+?)\s+đã gửi yêu cầu xin món\s+"(.+?)"');

    for (int i = 0; i < clean.length; i++) {
      final n = clean[i];
      if (consumedIds.contains(n.id)) continue;

      // 1. Gộp các thông báo "Yêu cầu xin đồ mới" cho cùng 1 món đồ trong cùng ngày
      final match = reqRegex.firstMatch(n.body.trim());
      if (match != null) {
        final itemTitle = match.group(2)!.trim();
        final dayKey = '${n.createdAt.year}-${n.createdAt.month}-${n.createdAt.day}';
        final groupMembers = <NotificationModel>[n];
        final requesterNames = <String>[match.group(1)!.trim()];
        consumedIds.add(n.id);

        for (int j = i + 1; j < clean.length; j++) {
          final other = clean[j];
          if (consumedIds.contains(other.id)) continue;
          final otherDayKey =
              '${other.createdAt.year}-${other.createdAt.month}-${other.createdAt.day}';
          if (otherDayKey != dayKey) continue;

          final otherMatch = reqRegex.firstMatch(other.body.trim());
          if (otherMatch != null && otherMatch.group(2)!.trim() == itemTitle) {
            consumedIds.add(other.id);
            groupMembers.add(other);
            final name = otherMatch.group(1)!.trim();
            if (!requesterNames.contains(name)) {
              requesterNames.add(name);
            }
          }
        }

        if (groupMembers.length > 1) {
          final String bodyText;
          if (requesterNames.length == 1) {
            bodyText = '${requesterNames.first} đã gửi yêu cầu xin món "$itemTitle".';
          } else if (requesterNames.length == 2) {
            bodyText =
                '${requesterNames[0]} và ${requesterNames[1]} đã gửi yêu cầu xin món "$itemTitle".';
          } else {
            bodyText =
                '${requesterNames[0]}, ${requesterNames[1]} và ${requesterNames.length - 2} người khác đã xin món "$itemTitle".';
          }

          result.add(
            _DisplayNotification(
              primary: n,
              groupedItems: groupMembers,
              displayTitle: '📦 ${requesterNames.length} yêu cầu xin món "$itemTitle"',
              displayBody: bodyText,
              isGroup: true,
            ),
          );
          continue;
        }
      }

      // 2. Bỏ qua bản ghi trùng lặp y hệt title + body (chỉ giữ bản mới nhất)
      final exactKey = '${n.title.trim().toLowerCase()}|${n.body.trim().toLowerCase()}';
      if (seenExactKeys.contains(exactKey)) {
        consumedIds.add(n.id);
        continue;
      }
      seenExactKeys.add(exactKey);
      consumedIds.add(n.id);

      result.add(
        _DisplayNotification(
          primary: n,
          groupedItems: [n],
          displayTitle: n.title,
          displayBody: n.body,
        ),
      );
    }

    return result;
  }

  String _formatTime(DateTime dt) {
    final local = dt.toLocal();
    final diff = DateTime.now().difference(local);
    if (diff.inMinutes < 1) return 'Vừa xong';
    if (diff.inMinutes < 60) return '${diff.inMinutes} phút trước';
    if (diff.inHours < 24) return '${diff.inHours} giờ trước';
    if (diff.inDays == 1) return 'Hôm qua';
    return '${local.day}/${local.month}/${local.year}';
  }

  Future<void> _onNotificationTap(_DisplayNotification item) async {
    final unreadInGroup = item.groupedItems.where((n) => !n.isRead).toList();
    if (unreadInGroup.isNotEmpty) {
      final readIds = unreadInGroup.map((n) => n.id).toSet();
      for (final id in readIds) {
        // ignore: unawaited_futures
        NotificationApiService.markAsRead(id);
      }
      setState(() {
        _notifications = _notifications
            .map((n) => readIds.contains(n.id) ? n.copyWith(isRead: true) : n)
            .toList();
      });
    }

    if (!mounted) return;

    // Nếu là nhóm nhiều người xin cùng 1 món -> mở tab Chờ duyệt để duyệt nhanh
    if (item.isGroup) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TransactionListScreen(
            currentUserId: _userId,
            initialTabIndex: 1,
          ),
        ),
      );
      if (mounted) _fetchData();
      return;
    }

    final transId = item.primary.dataId ??
        int.tryParse(
          item.primary.postSnapshot?['transaction_id']?.toString() ??
              item.primary.postSnapshot?['id']?.toString() ??
              '',
        );

    if (transId != null && transId > 0 && _isTransactionNotif(item.primary)) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TransactionStatusScreen(
            transactionId: transId,
            currentUserId: _userId,
          ),
        ),
      );
      if (mounted) _fetchData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final allItems = _buildDeduplicatedList(_notifications);
    final unreadCount = allItems.where((e) => e.hasUnread).length;
    final giveawayCount = allItems.where((e) => !e.isGroup && _isGiveawaySuccessNotif(e.primary)).length;
    final systemCount = allItems.where((e) => !_isTransactionNotif(e.primary)).length;

    final filtered = allItems.where((item) {
      switch (_categoryFilter) {
        case 'unread':
          return item.hasUnread;
        case 'giveaway':
          return !item.isGroup && _isGiveawaySuccessNotif(item.primary);
        case 'system':
          return !_isTransactionNotif(item.primary);
        default:
          return true;
      }
    }).toList();

    final unreadSection = filtered.where((e) => e.hasUnread).toList();
    final readSection = filtered.where((e) => !e.hasUnread).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: Text(
          'Thông báo',
          style: GoogleFonts.beVietnamPro(
            color: Colors.black87,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          if (unreadCount > 0)
            TextButton(
              onPressed: _markAllAsRead,
              child: Text(
                'Đọc tất cả',
                style: GoogleFonts.beVietnamPro(
                  color: const Color(0xFF0F766E),
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                ),
              ),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          // Bộ lọc gọn 4 chip chuẩn xác
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildFilterChip('Tất cả', 'all', allItems.length),
                  const SizedBox(width: 8),
                  _buildFilterChip('Chưa đọc', 'unread', unreadCount, highlightUnread: unreadCount > 0),
                  const SizedBox(width: 8),
                  _buildFilterChip('Trao nhận', 'giveaway', giveawayCount),
                  const SizedBox(width: 8),
                  _buildFilterChip('Hệ thống', 'system', systemCount),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: Colors.grey.shade200),

          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFF0F766E)))
                : RefreshIndicator(
                    color: const Color(0xFF0F766E),
                    onRefresh: _fetchData,
                    child: filtered.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              SizedBox(
                                height: MediaQuery.of(context).size.height * 0.55,
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 72,
                                        height: 72,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF0F766E).withValues(alpha: 0.08),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.notifications_none_rounded,
                                          size: 36,
                                          color: Color(0xFF0F766E),
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      Text(
                                        _categoryFilter == 'unread'
                                            ? 'Bạn đã đọc hết tất cả thông báo!'
                                            : 'Chưa có thông báo nào.',
                                        style: GoogleFonts.beVietnamPro(
                                          color: Colors.grey.shade700,
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                            children: [
                              if (unreadSection.isNotEmpty) ...[
                                _buildSectionTitle('Mới (${unreadSection.length})', isUnreadSection: true),
                                const SizedBox(height: 8),
                                ...unreadSection.map(
                                  (item) => Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: _buildNotificationCard(item),
                                  ),
                                ),
                              ],
                              if (readSection.isNotEmpty) ...[
                                if (unreadSection.isNotEmpty) const SizedBox(height: 8),
                                _buildSectionTitle('Trước đó', isUnreadSection: false),
                                const SizedBox(height: 8),
                                ...readSection.map(
                                  (item) => Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: _buildNotificationCard(item),
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String text, {required bool isUnreadSection}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Text(
        text,
        style: GoogleFonts.beVietnamPro(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: isUnreadSection ? const Color(0xFF0F766E) : Colors.grey.shade500,
        ),
      ),
    );
  }

  Widget _buildFilterChip(String label, String key, int count, {bool highlightUnread = false}) {
    final isSelected = _categoryFilter == key;
    return GestureDetector(
      onTap: () => setState(() => _categoryFilter = key),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF0F766E) : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: GoogleFonts.beVietnamPro(
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? Colors.white : Colors.grey.shade700,
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.25)
                      : (highlightUnread ? const Color(0xFFEF4444) : Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: GoogleFonts.beVietnamPro(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: (isSelected || highlightUnread) ? Colors.white : Colors.grey.shade700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationCard(_DisplayNotification item) {
    final isUnread = item.hasUnread;
    final textLower = '${item.displayTitle} ${item.displayBody}'.toLowerCase();

    IconData iconData = Icons.notifications_active_rounded;
    Color iconColor = const Color(0xFF0F766E);
    Color iconBg = const Color(0xFFCCFBF1);

    if (textLower.contains('từ chối') || textLower.contains('hủy')) {
      iconData = Icons.cancel_rounded;
      iconColor = const Color(0xFFDC2626);
      iconBg = const Color(0xFFFEE2E2);
    } else if (textLower.contains('hoàn tất') || textLower.contains('chấp nhận') || textLower.contains('tặng')) {
      iconData = Icons.volunteer_activism_rounded;
      iconColor = const Color(0xFF16A34A);
      iconBg = const Color(0xFFDCFCE7);
    } else if (textLower.contains('yêu cầu') || textLower.contains('xin món')) {
      iconData = Icons.inventory_2_rounded;
      iconColor = const Color(0xFF0F766E);
      iconBg = const Color(0xFFCCFBF1);
    }

    final hasActionTarget = item.isGroup ||
        (item.primary.dataId != null && item.primary.dataId! > 0 && _isTransactionNotif(item.primary));

    final card = InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _onNotificationTap(item),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: isUnread ? const Color(0xFFECFDF5) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isUnread ? const Color(0xFF6EE7B7) : Colors.grey.shade200,
            width: isUnread ? 1.35 : 1,
          ),
          boxShadow: isUnread
              ? [
                  BoxShadow(
                    color: const Color(0xFF0F766E).withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isUnread ? iconBg : Colors.grey.shade100,
                shape: BoxShape.circle,
              ),
              child: Icon(
                iconData,
                color: isUnread ? iconColor : Colors.grey.shade500,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          item.displayTitle,
                          style: GoogleFonts.beVietnamPro(
                            fontSize: 13.5,
                            fontWeight: isUnread ? FontWeight.w800 : FontWeight.w500,
                            color: isUnread ? Colors.black : Colors.grey.shade700,
                          ),
                        ),
                      ),
                      if (isUnread) ...[
                        const SizedBox(width: 8),
                        Container(
                          width: 9,
                          height: 9,
                          margin: const EdgeInsets.only(top: 4),
                          decoration: const BoxDecoration(
                            color: Color(0xFF0F766E),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.displayBody,
                    style: GoogleFonts.beVietnamPro(
                      fontSize: 12.5,
                      fontWeight: isUnread ? FontWeight.w500 : FontWeight.normal,
                      color: isUnread ? Colors.black87 : Colors.grey.shade600,
                      height: 1.38,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        _formatTime(item.latestTime),
                        style: GoogleFonts.beVietnamPro(
                          fontSize: 11,
                          fontWeight: isUnread ? FontWeight.w700 : FontWeight.normal,
                          color: isUnread ? const Color(0xFF0F766E) : Colors.grey.shade400,
                        ),
                      ),
                      if (hasActionTarget && isUnread) ...[
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F766E),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            item.isGroup ? 'Xem yêu cầu ›' : 'Xem ngay ›',
                            style: GoogleFonts.beVietnamPro(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    // Đọc rồi thì làm mờ dịu đi để thông báo chưa đọc nổi bật rõ rệt
    return isUnread ? card : Opacity(opacity: 0.62, child: card);
  }
}
