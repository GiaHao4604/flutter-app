import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class CommunityGuidelinesScreen extends StatelessWidget {
  const CommunityGuidelinesScreen({super.key});

  final List<Map<String, dynamic>> _rules = const [
    {
      'icon': Icons.check_circle_outline_rounded,
      'title': '1. Đồ tặng phải còn giá trị sử dụng',
      'desc': 'Chỉ đăng các món đồ còn hoạt động hoặc còn dùng được. Tuyệt đối không đăng rác thải, đồ hỏng nát không còn giá trị, chất độc hại hoặc hàng hóa cấm.',
      'color': Color(0xFF16A34A),
    },
    {
      'icon': Icons.cleaning_services_rounded,
      'title': '2. Vệ sinh sạch sẽ trước khi trao tặng',
      'desc': 'Hãy giặt giũ quần áo, lau chùi đồ gia dụng/sách vở trước khi bàn giao. Món quà sạch sẽ thể hiện sự tôn trọng và trân quý đối với người nhận.',
      'color': Color(0xFF0F766E),
    },
    {
      'icon': Icons.verified_user_outlined,
      'title': '3. Trung thực về tình trạng món đồ',
      'desc': 'Chụp ảnh thật, rõ nét và mô tả trung thực nếu đồ có vết xước, lỗi nhẹ để người nhận nắm rõ thông tin trước khi hẹn lấy.',
      'color': Color(0xFF2563EB),
    },
    {
      'icon': Icons.access_time_rounded,
      'title': '4. Tôn trọng thời gian & Giữ đúng lời hẹn',
      'desc': 'Đến đúng giờ theo lịch đã hẹn giữa 2 bên. Nếu có việc đột xuất bận, vui lòng nhắn tin thông báo trước ít nhất 1-2 tiếng.',
      'color': Color(0xFFD97706),
    },
    {
      'icon': Icons.favorite_rounded,
      'title': '5. Ứng xử văn minh & Biết ơn',
      'desc': 'Giao tiếp lịch sự, hòa nhã và luôn nói lời cảm ơn khi nhận quà. Cùng nhau xây dựng cộng đồng LắcKy tử tế và lan tỏa yêu thương.',
      'color': Color(0xFFE11D48),
    },
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.black87, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: Text(
          'Quy tắc văn hóa Cho - Nhận',
          style: GoogleFonts.beVietnamPro(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        children: [
          // Banner tiêu đề
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF065F46), Color(0xFF042F2E)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                const Icon(Icons.volunteer_activism_rounded, color: Color(0xFF6EE7B7), size: 36),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '5 Tiêu Chuẩn Vàng',
                        style: GoogleFonts.beVietnamPro(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Cùng nhau xây dựng cộng đồng sống xanh, sẻ chia tử tế và bền vững.',
                        style: GoogleFonts.beVietnamPro(color: Colors.white70, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Danh sách quy tắc
          ..._rules.map((rule) {
            final color = rule['color'] as Color;
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
                boxShadow: const [
                  BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 1)),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(rule['icon'] as IconData, color: color, size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rule['title'] as String,
                          style: GoogleFonts.beVietnamPro(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.black87),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          rule['desc'] as String,
                          style: GoogleFonts.beVietnamPro(fontSize: 13, color: Colors.grey.shade700, height: 1.45),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
