import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AboutAppScreen extends StatelessWidget {
  const AboutAppScreen({super.key});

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
          'Về LắcKy',
          style: GoogleFonts.beVietnamPro(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        children: [
          // Logo & Tên ứng dụng
          Center(
            child: Column(
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0F766E), Color(0xFF065F46)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: const Color(0xFF0F766E).withValues(alpha: 0.3), blurRadius: 14, offset: const Offset(0, 4)),
                    ],
                  ),
                  child: const Center(
                    child: Icon(Icons.eco_rounded, color: Colors.white, size: 44),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'LắcKy',
                  style: GoogleFonts.beVietnamPro(fontSize: 24, fontWeight: FontWeight.w900, color: const Color(0xFF0F766E)),
                ),
                const SizedBox(height: 4),
                Text(
                  'Phiên bản 1.0.0 (Bản thử nghiệm)',
                  style: GoogleFonts.beVietnamPro(fontSize: 13, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE6F4EA),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '🌱 Sống Xanh • Sẻ Chia • Yêu Thương',
                    style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF137333)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Giới thiệu
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('GIỚI THIỆU DỰ ÁN', style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF0F766E))),
                const SizedBox(height: 8),
                Text(
                  'LắcKy là nền tảng di động hỗ trợ kết nối và trao tặng đồ dùng cũ phi lợi nhuận, tích hợp Trí tuệ Nhân tạo (Google Gemini AI) để tự động nhận diện, kiểm định độ mới và định giá món đồ.',
                  style: GoogleFonts.beVietnamPro(fontSize: 13.5, color: Colors.grey.shade800, height: 1.5),
                ),
                const SizedBox(height: 10),
                Text(
                  'Sứ mệnh của chúng tôi là giảm thiểu rác thải sinh hoạt ra môi trường, thúc đẩy nền kinh tế tuần hoàn và gắn kết cộng đồng bằng những món quà ý nghĩa.',
                  style: GoogleFonts.beVietnamPro(fontSize: 13.5, color: Colors.grey.shade800, height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Thông tin hỗ trợ & bản quyền
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('THÔNG TIN LIÊN HỆ & PHÁT TRIỂN', style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF0F766E))),
                const SizedBox(height: 10),
                _buildInfoRow(Icons.school_rounded, 'Đơn vị phát triển', 'Dự án Sinh viên Đại học Kiến trúc Đà Nẵng (DAU)'),
                const Divider(height: 16),
                _buildInfoRow(Icons.email_outlined, 'Email hỗ trợ', 'support@lucky.vn'),
                const Divider(height: 16),
                _buildInfoRow(Icons.security_rounded, 'Bảo mật', 'Chuẩn mã hóa mật khẩu & AI Validation'),
              ],
            ),
          ),
          const SizedBox(height: 24),

          Center(
            child: Text(
              '© 2026 LắcKy Team. All rights reserved.',
              style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey.shade400),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String title, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: const Color(0xFF0F766E)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey.shade500)),
              const SizedBox(height: 2),
              Text(value, style: GoogleFonts.beVietnamPro(fontSize: 13.5, fontWeight: FontWeight.w600, color: Colors.black87)),
            ],
          ),
        ),
      ],
    );
  }
}
