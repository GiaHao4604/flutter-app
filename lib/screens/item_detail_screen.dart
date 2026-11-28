import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:flutter_application_1/services/post_api_service.dart';
import 'package:flutter_application_1/services/auth_api_service.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';
import 'package:flutter_application_1/services/item_management_api_service.dart';
import 'package:flutter_application_1/screens/chat_detail_screen.dart';
import 'package:flutter_application_1/widgets/app_toast.dart';

class ItemDetailScreen extends StatefulWidget {
  final dynamic item;
  final int? currentUserId;

  const ItemDetailScreen({super.key, required this.item, this.currentUserId});

  @override
  State<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends State<ItemDetailScreen> {
  final PageController _pageController = PageController();
  int _currentImageIndex = 0;
  int? _currentUserId;
  late Map<String, dynamic> _itemData;

  @override
  void initState() {
    super.initState();
    _itemData = widget.item is Map
        ? Map<String, dynamic>.from(widget.item as Map)
        : <String, dynamic>{};
    _currentUserId = widget.currentUserId;
    _loadCurrentUserId();
  }

  Future<void> _loadCurrentUserId() async {
    if (_currentUserId != null) return;
    try {
      final token = await AuthSessionService().getToken();
      if (token != null && token.isNotEmpty) {
        final res = await AuthApiService().getMe(token: token);
        if (res.success && res.data != null && mounted) {
          setState(() {
            _currentUserId = int.tryParse(res.data!['id']?.toString() ?? '');
          });
        }
      }
    } catch (_) {}
  }

  List<Map<String, String>> _extractImages() {
    final List<Map<String, String>> list = [];
    final rawMain = widget.item['image_url']?.toString() ?? '';
    if (rawMain.isNotEmpty) {
      list.add({
        'url': PostApiService.resolveMediaUrl(rawMain),
        'label': 'Ảnh tổng thể',
      });
    }

    final rawDetail = widget.item['detail_image_url']?.toString() ?? '';
    if (rawDetail.isNotEmpty) {
      list.add({
        'url': PostApiService.resolveMediaUrl(rawDetail),
        'label': 'Ảnh chi tiết / Lỗi',
      });
    }

    return list;
  }

  void _onChatPressed() {
    if (widget.currentUserId == null) {
      AppToast.showWarning(
        context,
        'Vui lòng đăng nhập để gửi yêu cầu nhận đồ.',
      );
      return;
    }

    final recipientId =
        int.tryParse(widget.item['user_id']?.toString() ?? '') ?? 0;
    if (recipientId == 0 || recipientId == widget.currentUserId) {
      AppToast.showWarning(context, 'Không thể gửi yêu cầu cho chính mình.');
      return;
    }

    final recipientName = widget.item['user_name'] ?? 'Người dùng';
    final recipientAvatarUrl = widget.item['avatar_url'];
    final itemId = int.tryParse(widget.item['id']?.toString() ?? '');

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatDetailScreen(
          currentUserId: widget.currentUserId!,
          conversationId: null,
          recipientId: recipientId,
          recipientName: recipientName,
          recipientAvatarUrl: recipientAvatarUrl,
          sharedPostId: itemId,
          initialMessage:
              'Chào bạn, mình muốn xin món "${widget.item['title']}" bạn đang đăng.',
        ),
      ),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  ({String label, Color bg, Color textColor}) _formatConditionBadge(
    String? raw,
  ) {
    if (raw == null || raw.trim().isEmpty) {
      return (
        label: 'Mới 85%',
        bg: const Color(0xFFEFF6FF),
        textColor: const Color(0xFF1D4ED8),
      );
    }
    String s = raw.trim();
    if (s.toLowerCase() == 'đã qua sử dụng' ||
        s.toLowerCase() == 'đã sử dụng') {
      return (
        label: 'Mới 85%',
        bg: const Color(0xFFEFF6FF),
        textColor: const Color(0xFF1D4ED8),
      );
    }
    if (s.toLowerCase().contains('đã qua sử dụng - tốt') ||
        s.toLowerCase().contains('đã sử dụng - tốt') ||
        s.toLowerCase() == 'tốt') {
      return (
        label: '✨ Mới 90% (Rất tốt)',
        bg: const Color(0xFFE6F4EA),
        textColor: const Color(0xFF137333),
      );
    }

    s = s
        .replaceAll(
          RegExp(
            r'^(đã qua sử dụng|đã sử dụng)\s*[-•]?\s*',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
    if (s.isEmpty) {
      s = 'Mới 85%';
    }

    final matchPct = RegExp(r'(\d{2,3})%').firstMatch(s);
    int pct = 85;
    if (matchPct != null) {
      pct = int.tryParse(matchPct.group(1)!) ?? 85;
    }

    if (pct >= 90 ||
        s.toLowerCase().contains('như mới') ||
        s.toLowerCase().contains('mới 100%')) {
      String display = s;
      if (!display.startsWith('✨')) {
        display = '✨ $display';
      }
      return (
        label: display,
        bg: const Color(0xFFE6F4EA),
        textColor: const Color(0xFF137333),
      );
    } else if (pct >= 75 ||
        s.toLowerCase().contains('tốt') ||
        s.toLowerCase().contains('khá')) {
      return (
        label: s,
        bg: const Color(0xFFEFF6FF),
        textColor: const Color(0xFF1D4ED8),
      );
    } else {
      return (
        label: s,
        bg: const Color(0xFFF3F4F6),
        textColor: const Color(0xFF4B5563),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final itemUserId = int.tryParse(_itemData['user_id']?.toString() ?? '');
    final isOwner =
        _currentUserId != null &&
        itemUserId != null &&
        _currentUserId == itemUserId;

    final title = (_itemData['title'] ?? 'Không có tiêu đề').toString().trim();
    final description = (_itemData['description'] ?? '').toString().trim();
    final rawCondition = (_itemData['condition_state'] ?? '').toString().trim();
    final conditionBadge = _formatConditionBadge(rawCondition);
    final location = (_itemData['location'] ?? 'Chưa cập nhật địa chỉ')
        .toString()
        .trim();
    final category = _itemData['category'] ?? 'Khác';

    final rawPrice = _itemData['ai_estimated_value'];
    final priceVal = (rawPrice != null)
        ? (int.tryParse(rawPrice.toString()) ?? 0)
        : 0;
    final hasPrice = priceVal > 0;
    final priceStr = hasPrice
        ? '${priceVal.toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.')}đ'
        : 'Chờ thẩm định';

    final images = _extractImages();
    final screenWidth = MediaQuery.of(context).size.width;
    final imageHeight = (screenWidth * 0.95).clamp(
      300.0,
      440.0,
    ); // Tỷ lệ chuẩn mọi màn hình

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // Nội dung cuộn
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Ảnh to tràn viền
                SizedBox(
                  height: imageHeight,
                  width: screenWidth,
                  child: Stack(
                    children: [
                      images.isEmpty
                          ? Container(
                              color: Colors.grey.shade200,
                              child: Center(
                                child: Icon(
                                  Icons.image_not_supported_outlined,
                                  size: 70,
                                  color: Colors.grey.shade400,
                                ),
                              ),
                            )
                          : PageView.builder(
                              controller: _pageController,
                              itemCount: images.length,
                              onPageChanged: (index) {
                                setState(() {
                                  _currentImageIndex = index;
                                });
                              },
                              itemBuilder: (context, index) {
                                final img = images[index];
                                return Image.network(
                                  img['url']!,
                                  width: screenWidth,
                                  height: imageHeight,
                                  fit: BoxFit.cover,
                                  cacheWidth: 1080,
                                  errorBuilder: (context, error, stackTrace) =>
                                      Container(
                                        color: Colors.grey.shade200,
                                        child: Center(
                                          child: Icon(
                                            Icons.broken_image_rounded,
                                            size: 60,
                                            color: Colors.grey.shade400,
                                          ),
                                        ),
                                      ),
                                );
                              },
                            ),

                      // Nút chấm tròn xanh lướt ảnh (nếu có từ 2 ảnh trở lên)
                      if (images.length > 1)
                        Positioned(
                          bottom: 16,
                          left: 0,
                          right: 0,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(images.length, (index) {
                              final isActive = _currentImageIndex == index;
                              return GestureDetector(
                                onTap: () {
                                  _pageController.animateToPage(
                                    index,
                                    duration: const Duration(milliseconds: 300),
                                    curve: Curves.easeInOut,
                                  );
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 250),
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  width: isActive ? 18 : 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: isActive
                                        ? const Color(0xFF1B7A43)
                                        : Colors.white.withValues(alpha: 0.7),
                                    borderRadius: BorderRadius.circular(4),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Colors.black26,
                                        blurRadius: 3,
                                        offset: Offset(0, 1),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                    ],
                  ),
                ),

                // 2. Toàn bộ phần thông tin chi tiết dưới ảnh
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20.0,
                    vertical: 16.0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Tiêu đề món đồ
                      Text(
                        title,
                        style: GoogleFonts.beVietnamPro(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Hàng Tag Danh mục & Tình trạng (Wrap tự rớt dòng nếu màn hình nhỏ)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.grey.shade300),
                            ),
                            child: Text(
                              category,
                              style: GoogleFonts.beVietnamPro(
                                fontSize: 13,
                                color: Colors.black87,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: conditionBadge.bg,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              conditionBadge.label,
                              style: GoogleFonts.beVietnamPro(
                                fontSize: 13,
                                color: conditionBadge.textColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // Thẻ: Giá trị ước tính + AI định giá (Chống tràn chữ & hỗ trợ Chờ thẩm định)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: hasPrice
                              ? const Color(0xFFF2F9F5)
                              : const Color(
                                  0xFFFFFBEB,
                                ), // Xanh lá pastel hoặc Vàng pastel rất nhẹ
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    hasPrice
                                        ? 'Giá trị ước tính'
                                        : 'Thẩm định giá trị',
                                    style: GoogleFonts.beVietnamPro(
                                      fontSize: 13,
                                      color: Colors.grey.shade600,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      priceStr,
                                      style: GoogleFonts.beVietnamPro(
                                        fontSize: hasPrice ? 22 : 18,
                                        fontWeight: FontWeight.w800,
                                        color: hasPrice
                                            ? const Color(0xFF1B7A43)
                                            : const Color(0xFFD97706),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: hasPrice
                                    ? const Color(0xFFDCFCE7)
                                    : const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: BoxDecoration(
                                      color: hasPrice
                                          ? const Color(0xFF1B7A43)
                                          : const Color(0xFFD97706),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      hasPrice
                                          ? Icons.auto_awesome
                                          : Icons.hourglass_top_rounded,
                                      size: 11,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    hasPrice ? 'AI định giá' : 'Đang xử lý',
                                    style: GoogleFonts.beVietnamPro(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: hasPrice
                                          ? const Color(0xFF1B7A43)
                                          : const Color(0xFFD97706),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),

                      // Phần Mô tả
                      Text(
                        'Mô tả',
                        style: GoogleFonts.beVietnamPro(
                          fontSize: 16.5,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        description.isNotEmpty
                            ? description
                            : 'Chưa có mô tả chi tiết từ người đăng.',
                        style: GoogleFonts.beVietnamPro(
                          fontSize: 14.5,
                          color: Colors.black87,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Phần Địa điểm nhận
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on,
                            color: Color(0xFF1B7A43),
                            size: 20,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Địa điểm nhận',
                            style: GoogleFonts.beVietnamPro(
                              fontSize: 15.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.only(left: 26.0),
                        child: Text(
                          location,
                          style: GoogleFonts.beVietnamPro(
                            fontSize: 14,
                            color: Colors.black87,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // 3. Top Navigation Bar (Nút quay lại góc trái & 3 chấm góc phải)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16.0,
                  vertical: 8.0,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.85),
                          shape: BoxShape.circle,
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black12,
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.chevron_left_rounded,
                          size: 28,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: _showActionMenuBottomSheet,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.85),
                          shape: BoxShape.circle,
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black12,
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.more_vert_rounded,
                          size: 22,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 4. Nút bấm "Gửi yêu cầu nhận" (Dính ở đáy màn hình chuẩn ảnh mẫu - chỉ hiển thị cho người xem, không hiển thị nút chỉnh sửa cho chủ bài)
          if (!isOwner)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 10,
                      offset: const Offset(0, -4),
                    ),
                  ],
                ),
                child: SafeArea(
                  top: false,
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _onChatPressed,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1B7A43),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          'Gửi yêu cầu nhận',
                          style: GoogleFonts.beVietnamPro(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ============================================================
  // ACTION MENU BOTTOM SHEET CHO NÚT 3 CHẤM (MORE_VERT)
  // ============================================================
  void _showActionMenuBottomSheet() {
    final itemUserId = int.tryParse(_itemData['user_id']?.toString() ?? '');
    final isOwner =
        _currentUserId != null &&
        itemUserId != null &&
        _currentUserId == itemUserId;
    final itemId = int.tryParse(_itemData['id']?.toString() ?? '') ?? 0;
    final itemTitle = _itemData['title']?.toString() ?? 'Món đồ';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isOwner
                          ? 'Quản lý bài đăng của bạn'
                          : 'Tùy chọn bài đăng',
                      style: GoogleFonts.beVietnamPro(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 8),

              // Phân loại theo quyền: CHỦ BÀI ĐĂNG vs NGƯỜI XEM
              if (isOwner) ...[
                _buildActionMenuItem(
                  icon: Icons.delete_outline_rounded,
                  iconColor: const Color(0xFFEF4444),
                  title: 'Xóa bài đăng này',
                  subtitle: 'Gỡ món đồ vĩnh viễn khỏi nền tảng LắcKy',
                  isDestructive: true,
                  onTap: () {
                    Navigator.pop(ctx);
                    _confirmDeleteItem(itemId);
                  },
                ),
              ] else ...[
                _buildActionMenuItem(
                  icon: Icons.share_outlined,
                  iconColor: const Color(0xFF0F766E),
                  title: 'Chia sẻ món đồ này',
                  subtitle:
                      'Sao chép liên kết để gửi cho bạn bè hoặc người cần',
                  onTap: () {
                    Navigator.pop(ctx);
                    _shareItem(itemId, itemTitle);
                  },
                ),
                _buildActionMenuItem(
                  icon: Icons.location_on_outlined,
                  iconColor: const Color(0xFF10B981),
                  title: 'Xem khu vực nhận đồ',
                  subtitle:
                      _itemData['location']?.toString() ??
                      'Chưa cập nhật địa chỉ',
                  onTap: () {
                    Navigator.pop(ctx);
                    _showLocationInfoDialog();
                  },
                ),
                _buildActionMenuItem(
                  icon: Icons.flag_outlined,
                  iconColor: const Color(0xFFDC2626),
                  title: 'Báo cáo bài đăng vi phạm',
                  subtitle: 'Báo cáo đòi tiền cọc, hàng cấm hoặc thông tin sai',
                  isDestructive: true,
                  onTap: () {
                    Navigator.pop(ctx);
                    _showReportDialog(itemId);
                  },
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildActionMenuItem({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool isDestructive = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.beVietnamPro(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isDestructive
                          ? const Color(0xFFDC2626)
                          : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: GoogleFonts.beVietnamPro(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios_rounded,
              size: 14,
              color: Colors.grey.shade400,
            ),
          ],
        ),
      ),
    );
  }

  void _shareItem(int itemId, String title) {
    final link = 'https://lucky.vn/items/$itemId';
    Clipboard.setData(ClipboardData(text: '$title - Xem trên LắcKy: $link'));
    AppToast.showSuccess(
      context,
      'Đã sao chép liên kết bài đăng vào bộ nhớ tạm!',
    );
  }

  void _showLocationInfoDialog() {
    final location = _itemData['location']?.toString() ?? 'Chưa xác định';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const Icon(Icons.location_on_rounded, color: Color(0xFF0F766E)),
            const SizedBox(width: 8),
            Text(
              'Địa điểm nhận đồ',
              style: GoogleFonts.beVietnamPro(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Người tặng đã đặt khu vực hẹn nhận đồ tại:',
              style: GoogleFonts.beVietnamPro(
                fontSize: 13,
                color: Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF0F766E).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF0F766E).withValues(alpha: 0.2),
                ),
              ),
              child: Text(
                location,
                style: GoogleFonts.beVietnamPro(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0F766E),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '💡 Mẹo: Khi liên hệ qua Chat, hãy thống nhất địa điểm công cộng an toàn và thuận tiện cho cả hai bên nhé!',
              style: GoogleFonts.beVietnamPro(
                fontSize: 12,
                color: Colors.grey.shade600,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Đã hiểu',
              style: GoogleFonts.beVietnamPro(
                color: const Color(0xFF0F766E),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showReportDialog(int itemId) {
    final List<String> reasons = [
      'Yêu cầu tiền cọc / thu phí nhận đồ',
      'Món đồ không giống như hình ảnh hoặc mô tả',
      'Đồ dùng hư hỏng nặng, không còn sử dụng được',
      'Hàng cấm / nguy hiểm / văn hóa phẩm không phù hợp',
      'Người tặng có hành vi hoặc ngôn từ khiếm nhã',
      'Món đồ đã trao tặng rồi nhưng không đóng bài',
    ];

    String selectedReason = reasons.first;
    final otherReasonController = TextEditingController();
    Uint8List? selectedEvidenceBytes;
    String? selectedEvidenceFileName;
    bool isSubmitting = false;

    Future<void> pickEvidenceFromGallery(StateSetter setModalState) async {
      try {
        final picker = ImagePicker();
        final picked = await picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 1200,
          maxHeight: 1200,
          imageQuality: 85,
        );
        if (picked != null) {
          final bytes = await picked.readAsBytes();
          final decodedImage = img.decodeImage(bytes);
          if (decodedImage == null) {
            if (mounted) {
              AppToast.showError(
                context,
                'Định dạng ảnh không được hỗ trợ. Vui lòng chọn ảnh JPG hoặc PNG.',
              );
            }
            return;
          }
          final normalizedBytes = Uint8List.fromList(
            img.encodeJpg(img.bakeOrientation(decodedImage), quality: 85),
          );
          setModalState(() {
            selectedEvidenceBytes = normalizedBytes;
            selectedEvidenceFileName = 'report_evidence.jpg';
          });
        }
      } catch (e) {
        if (mounted) {
          AppToast.showError(context, 'Không thể đọc ảnh minh chứng: $e');
        }
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(modalCtx).viewInsets.bottom,
              ),
              child: Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFFDC2626,
                              ).withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.flag_rounded,
                              color: Color(0xFFDC2626),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Báo cáo bài đăng vi phạm',
                            style: GoogleFonts.beVietnamPro(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Giúp LắcKy giữ gìn một cộng đồng văn minh, an toàn và tử tế.',
                        style: GoogleFonts.beVietnamPro(
                          fontSize: 12.5,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Divider(height: 1),
                      const SizedBox(height: 10),

                      ...reasons.map((r) {
                        final isSelected = selectedReason == r;
                        return InkWell(
                          onTap: () {
                            setModalState(() => selectedReason = r);
                          },
                          borderRadius: BorderRadius.circular(10),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 4,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_off,
                                  color: isSelected
                                      ? const Color(0xFF0F766E)
                                      : Colors.grey.shade400,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    r,
                                    style: GoogleFonts.beVietnamPro(
                                      fontSize: 13.5,
                                      color: isSelected
                                          ? Colors.black87
                                          : Colors.grey.shade700,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),

                      const SizedBox(height: 10),
                      TextField(
                        controller: otherReasonController,
                        maxLines: 2,
                        style: GoogleFonts.beVietnamPro(fontSize: 13),
                        decoration: InputDecoration(
                          hintText:
                              'Mô tả chi tiết thêm nếu có (không bắt buộc)...',
                          hintStyle: GoogleFonts.beVietnamPro(
                            fontSize: 12.5,
                            color: Colors.grey.shade400,
                          ),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          contentPadding: const EdgeInsets.all(12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: Colors.grey.shade300),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: Colors.grey.shade200),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: Color(0xFF0F766E),
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Icon(
                            Icons.image_outlined,
                            size: 16,
                            color: Colors.grey.shade700,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Ảnh minh chứng (nếu có)',
                            style: GoogleFonts.beVietnamPro(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      if (selectedEvidenceBytes == null)
                        InkWell(
                          onTap: () => pickEvidenceFromGallery(setModalState),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                              horizontal: 16,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.grey.shade300),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.add_photo_alternate_outlined,
                                  size: 20,
                                  color: Color(0xFF0F766E),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Tải ảnh từ thư viện',
                                  style: GoogleFonts.beVietnamPro(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF0F766E),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              height: 90,
                              width: 120,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.grey.shade300),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(11),
                                child: Image.memory(
                                  selectedEvidenceBytes!,
                                  fit: BoxFit.cover,
                                  width: 120,
                                  height: 90,
                                  errorBuilder: (context, error, stackTrace) =>
                                      const Center(
                                        child: Icon(
                                          Icons.broken_image_outlined,
                                          color: Colors.redAccent,
                                        ),
                                      ),
                                ),
                              ),
                            ),
                            Positioned(
                              top: -6,
                              right: -6,
                              child: InkWell(
                                onTap: () {
                                  setModalState(() {
                                    selectedEvidenceBytes = null;
                                    selectedEvidenceFileName = null;
                                  });
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFDC2626),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.close,
                                    color: Colors.white,
                                    size: 14,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),

                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          onPressed: isSubmitting
                              ? null
                              : () async {
                                  setModalState(() => isSubmitting = true);
                                  final extra = otherReasonController.text
                                      .trim();
                                  final fullReason = extra.isNotEmpty
                                      ? '$selectedReason - Chi tiết: $extra'
                                      : selectedReason;

                                  final res = await ItemManagementApiService()
                                      .reportItem(
                                        itemId,
                                        fullReason,
                                        imageBytes: selectedEvidenceBytes,
                                        fileName: selectedEvidenceFileName,
                                      );
                                  if (!sheetCtx.mounted) return;
                                  Navigator.pop(sheetCtx);

                                  if (!mounted) return;
                                  if (res.success) {
                                    AppToast.showSuccess(context, res.message);
                                  } else {
                                    AppToast.showWarning(context, res.message);
                                  }
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFDC2626),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: isSubmitting
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  'Gửi báo cáo vi phạm',
                                  style: GoogleFonts.beVietnamPro(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _confirmDeleteItem(int itemId) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          'Xóa bài đăng này?',
          style: GoogleFonts.beVietnamPro(
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          'Bài đăng và hình ảnh liên quan sẽ bị xóa vĩnh viễn khỏi LắcKy. Bạn có chắc chắn muốn xóa không?',
          style: GoogleFonts.beVietnamPro(
            fontSize: 13,
            color: Colors.grey.shade700,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Hủy',
              style: GoogleFonts.beVietnamPro(
                color: Colors.grey.shade600,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final res = await ItemManagementApiService().deleteItem(itemId);
              if (res.success && mounted) {
                AppToast.showSuccess(context, 'Đã xóa bài đăng thành công');
                Navigator.pop(context, true);
              } else if (mounted) {
                AppToast.showWarning(context, res.message);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              'Xóa vĩnh viễn',
              style: GoogleFonts.beVietnamPro(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

}