import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class HelpAndFaqScreen extends StatelessWidget {
  const HelpAndFaqScreen({super.key});

  final List<Map<String, String>> _faqs = const [
    {
      'q': '1. AI thẩm định món đồ dựa trên những yếu tố nào?',
      'a': 'Trợ lý AI (Google Gemini) phân tích ảnh chụp tổng quan, ảnh cận cảnh chi tiết (tem mác, độ mới, vết trầy xước), danh mục và vị trí để tự động ước tính độ mới (ví dụ: Mới 90%) và giá trị thị trường trung bình của món đồ.'
    },
    {
      'q': '2. Quy trình hẹn giao nhận quà tặng như thế nào?',
      'a': 'Khi bạn ưng ý một món đồ, hãy bấm "Nhắn tin nhận đồ" để trao đổi với người cho. Sau khi thống nhất địa điểm và giờ hẹn, người cho xác nhận giao dịch. Khi gặp mặt nhận đồ, hai bên chụp 1 bức ảnh xác nhận để hoàn tất giao dịch.'
    },
    {
      'q': '3. Tại sao một số thông tin bài đăng bị khóa không thể sửa?',
      'a': 'Để bảo vệ tính trung thực và ngăn chặn gian lận (như đăng đồ xịn rồi đổi sang đồ hư hỏng), hệ thống khóa cố định: Ảnh chụp gốc, Tình trạng % độ mới do AI quét và Khu vực. Bạn vẫn có thể thoải mái sửa Tên, Danh mục và Mô tả chi tiết.'
    },
    {
      'q': '4. Lời khuyên an toàn khi gặp mặt giao nhận đồ?',
      'a': 'Nên hẹn gặp vào ban ngày tại các địa điểm công cộng đông người (cổng trường, quán cà phê, sảnh chung cư, trạm xe buýt). Luôn kiểm tra đồ cẩn thận trước khi xác nhận nhận quà.'
    },
    {
      'q': '5. Làm gì khi người nhận hẹn nhưng không đến lấy?',
      'a': 'Người cho có thể bấm nút hủy giao dịch trong mục "Quản lý đồ của tôi" để mở lại món đồ trên Bảng tin cho những người cần khác có cơ hội nhận.'
    },
    {
      'q': '6. LắcKy có thu phí người dùng không?',
      'a': 'Hoàn toàn KHÔNG. LắcKy là nền tảng phi lợi nhuận nhằm kết nối cộng đồng sống xanh, chia sẻ đồ cũ và lan tỏa tình yêu thương đến mọi người.'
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
          'Trung tâm Trợ giúp & FAQs',
          style: GoogleFonts.beVietnamPro(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        children: [
          // Banner trợ giúp
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0F766E), Color(0xFF065F46)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.help_outline_rounded, color: Colors.white, size: 32),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Chúng tôi có thể giúp gì cho bạn?',
                        style: GoogleFonts.beVietnamPro(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Giải đáp các câu hỏi thường gặp khi tham gia cộng đồng LắcKy.',
                        style: GoogleFonts.beVietnamPro(color: Colors.white70, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          Text(
            'CÂU HỎI THƯỜNG GẶP',
            style: GoogleFonts.beVietnamPro(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.grey.shade600, letterSpacing: 0.5),
          ),
          const SizedBox(height: 10),

          // Danh sách FAQs
          ...List.generate(_faqs.length, (index) {
            final item = _faqs[index];
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                title: Text(
                  item['q']!,
                  style: GoogleFonts.beVietnamPro(fontSize: 14.5, fontWeight: FontWeight.w600, color: Colors.black87),
                ),
                iconColor: const Color(0xFF0F766E),
                collapsedIconColor: Colors.grey,
                children: [
                  const Divider(height: 1),
                  const SizedBox(height: 10),
                  Text(
                    item['a']!,
                    style: GoogleFonts.beVietnamPro(fontSize: 13.5, color: const Color(0xFF374151), height: 1.5),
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
