import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:flutter_application_1/services/api_config.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';
import 'package:flutter_application_1/widgets/app_toast.dart';

class FeedbackScreen extends StatefulWidget {
  final String? userEmail;
  const FeedbackScreen({super.key, this.userEmail});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final TextEditingController _contentController = TextEditingController();
  String _selectedTopic = '💡 Đề xuất tính năng';
  String _selectedRating = '😍 Rất thích';
  bool _isSubmitting = false;

  Uint8List? _attachedImageBytes;
  String? _attachedImageName;

  final List<String> _topics = [
    '💡 Đề xuất tính năng',
    '🐞 Báo lỗi ứng dụng',
    '🎨 Góp ý giao diện',
    '💬 Ý kiến khác',
  ];

  final List<Map<String, String>> _ratings = [
    {'label': '😍 Rất thích', 'desc': 'Tuyệt vời'},
    {'label': '😊 Hài lòng', 'desc': 'Khá tốt'},
    {'label': '😐 Bình thường', 'desc': 'Tạm ổn'},
    {'label': '🙁 Cần cải thiện', 'desc': 'Chưa tốt'},
  ];

  @override
  void dispose() {
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    try {
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (picked != null) {
        final bytes = await picked.readAsBytes();
        setState(() {
          _attachedImageBytes = bytes;
          _attachedImageName = picked.name;
        });
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, 'Không thể chọn ảnh: $e');
      }
    }
  }

  void _removeImage() {
    setState(() {
      _attachedImageBytes = null;
      _attachedImageName = null;
    });
  }

  Future<void> _submitFeedback() async {
    final content = _contentController.text.trim();
    if (content.isEmpty) {
      AppToast.showWarning(context, 'Vui lòng nhập nội dung góp ý của bạn');
      return;
    }

    setState(() => _isSubmitting = true);
    AppToast.showInfo(context, 'Đang gửi phản hồi lên hệ thống...', isLoading: true);

    try {
      final token = await AuthSessionService().getToken();
      final url = ApiConfig.apiUrl('feedbacks');
      final request = http.MultipartRequest('POST', Uri.parse(url));

      if (token != null) {
        request.headers['Authorization'] = 'Bearer $token';
      }
      request.fields['topic'] = _selectedTopic;
      request.fields['rating'] = _selectedRating;
      request.fields['content'] = content;

      if (_attachedImageBytes != null) {
        request.files.add(http.MultipartFile.fromBytes(
          'image',
          _attachedImageBytes!,
          filename: _attachedImageName ?? 'evidence.jpg',
        ));
      }

      final streamedRes = await request.send().timeout(const Duration(seconds: 15));
      final res = await http.Response.fromStream(streamedRes);

      if (!mounted) return;
      setState(() => _isSubmitting = false);

      final data = jsonDecode(res.body);
      if (res.statusCode >= 200 && res.statusCode < 300 && data['success'] == true) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Colors.teal.shade50, shape: BoxShape.circle),
                  child: const Icon(Icons.favorite_rounded, color: Color(0xFF0F766E), size: 40),
                ),
                const SizedBox(height: 16),
                Text(
                  'Cảm ơn bạn đã đóng góp!',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.beVietnamPro(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87),
                ),
                const SizedBox(height: 8),
                Text(
                  'Ý kiến quý giá của bạn đã được gửi trực tiếp đến Ban Quản Trị LắcKy.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.beVietnamPro(fontSize: 13.5, color: Colors.grey.shade600, height: 1.4),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.pop(context);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0F766E),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text('Hoàn tất', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        AppToast.showError(context, data['message'] ?? 'Không thể gửi phản hồi lúc này');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      AppToast.showError(context, 'Lỗi kết nối khi gửi phản hồi: $e');
    }
  }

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
          'Đóng góp ý kiến & Báo lỗi',
          style: GoogleFonts.beVietnamPro(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 17),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Banner
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFE6F4EA),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFCEEAD6)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.chat_bubble_outline_rounded, color: Color(0xFF137333), size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'LắcKy luôn lắng nghe mọi phản hồi từ bạn để nâng cao trải nghiệm cho cộng đồng.',
                      style: GoogleFonts.beVietnamPro(fontSize: 13, color: const Color(0xFF137333), height: 1.4, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Chủ đề
            Text('CHỦ ĐỀ PHẢN HỒI', style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey.shade600, letterSpacing: 0.3)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _topics.map((t) {
                final isSelected = _selectedTopic == t;
                return ChoiceChip(
                  label: Text(t, style: GoogleFonts.beVietnamPro(fontSize: 12.5, fontWeight: isSelected ? FontWeight.bold : FontWeight.w500)),
                  selected: isSelected,
                  selectedColor: const Color(0xFF0F766E),
                  labelStyle: TextStyle(color: isSelected ? Colors.white : Colors.black87),
                  backgroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: isSelected ? const Color(0xFF0F766E) : Colors.grey.shade300)),
                  onSelected: (selected) {
                    if (selected) setState(() => _selectedTopic = t);
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            // Đánh giá trải nghiệm
            Text('MỨC ĐỘ HÀI LÒNG', style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey.shade600, letterSpacing: 0.3)),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: _ratings.map((r) {
                final isSelected = _selectedRating == r['label'];
                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedRating = r['label']!),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: isSelected ? const Color(0xFFE9F5EF) : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: isSelected ? const Color(0xFF0F766E) : Colors.grey.shade300, width: isSelected ? 1.8 : 1),
                      ),
                      child: Column(
                        children: [
                          Text(r['label']!.split(' ')[0], style: const TextStyle(fontSize: 22)),
                          const SizedBox(height: 4),
                          Text(r['desc']!, style: GoogleFonts.beVietnamPro(fontSize: 11, fontWeight: FontWeight.w600, color: isSelected ? const Color(0xFF0F766E) : Colors.grey.shade700)),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            // Đính kèm hình ảnh (Nằm TRÊN mô tả chi tiết, nhỏ gọn nằm bên trái)
            _buildCompactImageAttachmentPicker(),
            const SizedBox(height: 18),

            // Nội dung chi tiết
            Text('NỘI DUNG CHI TIẾT', style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey.shade600, letterSpacing: 0.3)),
            const SizedBox(height: 8),
            TextField(
              controller: _contentController,
              maxLines: 4,
              style: GoogleFonts.beVietnamPro(fontSize: 13.5),
              decoration: InputDecoration(
                hintText: 'Nhập ý kiến đóng góp, mô tả lỗi gặp phải hoặc tính năng bạn mong muốn...',
                hintStyle: GoogleFonts.beVietnamPro(fontSize: 13, color: Colors.grey.shade400),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.all(14),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Colors.grey.shade300)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Colors.grey.shade300)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF0F766E), width: 1.8)),
              ),
            ),
            const SizedBox(height: 28),

            // Nút gửi
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _isSubmitting ? null : _submitFeedback,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F766E),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                ),
                child: _isSubmitting
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : Text('Gửi phản hồi', style: GoogleFonts.beVietnamPro(fontSize: 14.5, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactImageAttachmentPicker() {
    if (_attachedImageBytes != null) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Khung ảnh đã chọn (84x84)
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFF0F766E), width: 1.5),
                  boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    _attachedImageBytes!,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              Positioned(
                top: -6,
                right: -6,
                child: GestureDetector(
                  onTap: _removeImage,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.redAccent,
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 4)],
                    ),
                    child: const Icon(Icons.close_rounded, size: 14, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 14),
          // Mô tả bên phải
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.check_circle_rounded, size: 16, color: Color(0xFF16A34A)),
                    const SizedBox(width: 6),
                    Text(
                      'Đã chọn 1 ảnh',
                      style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF16A34A)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _attachedImageName ?? 'Ảnh minh chứng',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: _pickImage,
                  child: Text(
                    'Chọn ảnh khác',
                    style: GoogleFonts.beVietnamPro(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0F766E),
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Khung nét đứt nhỏ gọn bên trái (84x84) - CHỈ CÓ ICON
        GestureDetector(
          onTap: _pickImage,
          child: CustomPaint(
            painter: _DashedRoundedBorderPainter(
              color: const Color(0xFF0F766E),
              fillColor: const Color(0xFFF0FDF4),
              strokeWidth: 1.6,
              radius: 14,
              dashLength: 5.5,
              gapLength: 3.5,
            ),
            child: const SizedBox(
              width: 84,
              height: 84,
              child: Center(
                child: Icon(
                  Icons.add_photo_alternate_rounded,
                  size: 32,
                  color: Color(0xFF0F766E),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),
        // Chữ bên phải
        Text(
          'Tải hình ảnh nếu có',
          style: GoogleFonts.beVietnamPro(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
      ],
    );
  }
}

/// CustomPainter vẽ đường viền nét đứt bo tròn sắc nét cả 4 cạnh
class _DashedRoundedBorderPainter extends CustomPainter {
  final Color color;
  final Color fillColor;
  final double strokeWidth;
  final double radius;
  final double dashLength;
  final double gapLength;

  _DashedRoundedBorderPainter({
    required this.color,
    required this.fillColor,
    this.strokeWidth = 1.6,
    this.radius = 14.0,
    this.dashLength = 5.5,
    this.gapLength = 3.5,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final halfStroke = strokeWidth / 2;
    final rect = Rect.fromLTWH(
      halfStroke,
      halfStroke,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    // Vẽ nền trong
    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    canvas.drawRRect(rrect, fillPaint);

    // Vẽ viền nét đứt
    final strokePaint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path()..addRRect(rrect);
    final metrics = path.computeMetrics();

    for (final metric in metrics) {
      var distance = 0.0;
      while (distance < metric.length) {
        final nextDistance = distance + dashLength;
        final extractPath = metric.extractPath(
          distance,
          nextDistance > metric.length ? metric.length : nextDistance,
        );
        canvas.drawPath(extractPath, strokePaint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedBorderPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.radius != radius ||
        oldDelegate.dashLength != dashLength ||
        oldDelegate.gapLength != gapLength;
  }
}
