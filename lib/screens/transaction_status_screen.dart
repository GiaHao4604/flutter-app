import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:flutter_application_1/utils/phone_dialer.dart';
import 'package:flutter_application_1/services/transaction_api_service.dart';
import 'package:flutter_application_1/services/post_api_service.dart';
import 'package:flutter_application_1/services/location_service.dart';
import 'package:flutter_application_1/services/calendar_storage_service.dart';
import 'package:flutter_application_1/services/calendar_refresh_notifier.dart';
import 'package:flutter_application_1/widgets/app_toast.dart';

class TransactionStatusScreen extends StatefulWidget {
  final int transactionId;
  final int? currentUserId;

  const TransactionStatusScreen({
    super.key,
    required this.transactionId,
    this.currentUserId,
  });

  @override
  State<TransactionStatusScreen> createState() => _TransactionStatusScreenState();
}

class _TransactionStatusScreenState extends State<TransactionStatusScreen> {
  final TransactionApiService _apiService = TransactionApiService();
  final CalendarStorageService _calendarStorage = CalendarStorageService();
  
  Map<String, dynamic>? _transaction;
  bool _isLoading = true;
  bool _isUploadingProof = false;

  @override
  void initState() {
    super.initState();
    _loadTransaction();
  }

  Future<void> _loadTransaction() async {
    final result = await _apiService.getTransactionById(transactionId: widget.transactionId);
    if (mounted) {
      setState(() {
        if (result.success && result.data != null) {
          _transaction = Map<String, dynamic>.from(result.data);
        }
        _isLoading = false;
      });
    }
  }

  Future<void> _confirmAsGiver() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Xác nhận cho đồ', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold)),
        content: Text(
          'Bạn có chắc chắn đồng ý trao tặng món đồ này cho người nhận không?',
          style: GoogleFonts.beVietnamPro(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Để sau', style: GoogleFonts.beVietnamPro(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F766E),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('Đồng ý', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    AppToast.showInfo(context, 'Đang xác nhận tặng đồ...', isLoading: true);
    final result = await _apiService.confirmTransaction(transactionId: widget.transactionId);

    if (mounted) {
      if (result.success) {
        AppToast.showSuccess(context, 'Đã xác nhận tặng! Đang chờ trao đồ.');
        _loadTransaction();
      } else {
        AppToast.showError(context, result.message);
      }
    }
  }

  Future<void> _cancelTransaction() async {
    final t = _transaction;
    final isGiver = widget.currentUserId != null && widget.currentUserId == t?['giver_id'];
    final itemTitle = t?['item_title'] ?? 'Món đồ';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 22),
            const SizedBox(width: 8),
            Text(
              isGiver ? 'Hủy chốt tặng?' : 'Hủy yêu cầu xin đồ?',
              style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ],
        ),
        content: Text(
          isGiver
              ? 'Bạn có chắc muốn hủy chốt tặng món "$itemTitle"?\n\nMón đồ sẽ lập tức mở lại và hiển thị trên Bảng tin cho người khác nhận.'
              : 'Bạn có chắc muốn hủy yêu cầu nhận món "$itemTitle"?',
          style: GoogleFonts.beVietnamPro(fontSize: 13.5, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Giữ lại', style: GoogleFonts.beVietnamPro(color: Colors.grey.shade600)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(
              isGiver ? 'Hủy chốt & Mở lại bài' : 'Xác nhận hủy',
              style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    AppToast.showInfo(context, 'Đang hủy giao dịch...', isLoading: true);
    final result = await _apiService.cancelTransaction(transactionId: widget.transactionId);

    if (mounted) {
      if (result.success) {
        AppToast.showSuccess(context, result.message);
        _loadTransaction();
      } else {
        AppToast.showError(context, result.message);
      }
    }
  }

  Future<void> _pickAndUploadProof() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.camera, 
        maxWidth: 1024, 
        maxHeight: 1024, 
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;

      final bytes = await picked.readAsBytes();
      final fileName = picked.name;

      if (!mounted) return;
      setState(() => _isUploadingProof = true);
      AppToast.showInfo(context, 'Đang tải ảnh xác nhận hoàn tất...', isLoading: true);

      final result = await _apiService.completeTransaction(
        transactionId: widget.transactionId,
        proofBytes: bytes,
        fileName: fileName,
      );

      if (!mounted) return;
      setState(() => _isUploadingProof = false);

      if (mounted) {
        if (result.success) {
          AppToast.showSuccess(context, 'Giao dịch hoàn tất! Món đồ đã được lưu vào Lịch 🌱');
          await _saveToLocalCalendar(result.data ?? _transaction);
          _loadTransaction();
        } else {
          AppToast.showError(context, result.message);
        }
      }
    } catch (e) {
      setState(() => _isUploadingProof = false);
      if (mounted) {
        AppToast.showError(context, 'Lỗi tải ảnh: $e');
      }
    }
  }

  Future<void> _saveToLocalCalendar(Map<String, dynamic>? data) async {
    if (data == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final storageKey = await _calendarStorage.currentCalendarKey();

      final raw = prefs.getString(storageKey);
      List<dynamic> list = [];
      if (raw != null && raw.isNotEmpty) {
        try {
          list = jsonDecode(raw) as List<dynamic>;
        } catch (_) {}
      }

      final now = DateTime.now();
      final itemTitle = data['item_title'] ?? data['title'] ?? 'Món đồ chia sẻ';
      final giverName = data['giver_name'] ?? 'Người tặng';
      final receiverName = data['receiver_name'] ?? 'Người nhận';
      final proofUrl = data['proof_image_url'] ?? data['item_image_url'] ?? '';
      final isGiver = widget.currentUserId != null && widget.currentUserId == data['giver_id'];
      final rawAmount = data['ai_estimated_value'] ?? data['estimated_value'] ?? data['amount'] ?? 0;
      final amount = (rawAmount is int) ? rawAmount : int.tryParse(rawAmount.toString()) ?? 0;

      final newPost = {
        'id': 'trans_${data['id']}_${now.millisecondsSinceEpoch}',
        'title': itemTitle,
        'note': 'Trao nhận thành công: $itemTitle (${isGiver ? "Đã tặng cho $receiverName" : "Đã nhận từ $giverName"})',
        'image_path': proofUrl,
        'imageUrl': proofUrl,
        'date': now.toIso8601String(),
        'localDateTime': now.toIso8601String(),
        'category': data['category'] ?? 'Đồ cũ',
        'categoryLabel': data['category'] ?? 'Đồ trao tặng',
        'isCompletedHandover': true,
        'amount': amount,
        'isExpense': isGiver, // Cho đi = Expense (Đỏ), Nhận = Income (Xanh)
        'transactionData': data,
      };

      list.insert(0, newPost);
      await prefs.setString(storageKey, jsonEncode(list));
      calendarRefreshNotifier.value++;
    } catch (e) {
      debugPrint('[saveToLocalCalendar error] $e');
    }
  }

  String _formatDateTime(dynamic raw) {
    if (raw == null) return '';
    DateTime? dt;
    try {
      dt = DateTime.tryParse(raw.toString());
    } catch (_) {}
    if (dt == null) return '';
    final local = dt.isUtc ? dt.toLocal() : dt;
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final year = local.year;
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/$year - $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(child: CircularProgressIndicator(color: Color(0xFF0F766E))),
      );
    }

    if (_transaction == null) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.black87),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text('Trạng thái giao dịch', style: GoogleFonts.beVietnamPro(color: Colors.black87, fontWeight: FontWeight.bold)),
        ),
        body: const Center(child: Text('Không tìm thấy thông tin giao dịch')),
      );
    }

    final t = _transaction!;
    final status = (t['status'] ?? 'requested').toString().toLowerCase();
    final isGiver = widget.currentUserId != null && widget.currentUserId == t['giver_id'];
    final isReceiver = widget.currentUserId != null && widget.currentUserId == t['receiver_id'];

    // Các mốc thời gian
    final requestedTime = _formatDateTime(t['requested_at'] ?? t['created_at']);
    final confirmedTime = _formatDateTime(t['confirmed_at']);
    final scheduledTime = _formatDateTime(t['scheduled_at'] ?? t['confirmed_at']);
    final completedTime = _formatDateTime(t['completed_at']);

    // Xác định trạng thái các bước (1, 2, 3, 4, 5)
    final isStep1Done = true;
    final isStep2Done = status == 'confirmed' || status == 'delivering' || status == 'completed';
    final isStep3Done = status == 'confirmed' || status == 'delivering' || status == 'completed';
    final isStep4Done = status == 'completed';
    final isStep5Done = status == 'completed';

    final itemTitle = t['item_title'] ?? 'Món đồ';
    final rawItemImg = t['item_image_url'] ?? '';
    final itemImg = PostApiService.resolveMediaUrl(rawItemImg);
    final rawProofImg = t['proof_image_url'] ?? '';
    final proofImg = TransactionApiService.resolveMediaUrl(rawProofImg);

    final giverName = t['giver_name'] ?? 'Người cho';
    final receiverName = t['receiver_name'] ?? 'Người nhận';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: Text(
          'Trạng thái giao dịch',
          style: GoogleFonts.beVietnamPro(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Thẻ thông báo nếu giao dịch đã bị hủy
            if (status == 'cancelled')
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.cancel_outlined, color: Color(0xFFDC2626), size: 24),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Giao dịch đã bị hủy', style: GoogleFonts.beVietnamPro(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF991B1B))),
                          const SizedBox(height: 2),
                          Text('Món đồ này đã được mở lại và hiển thị trên Bảng tin cho cộng đồng.', style: GoogleFonts.beVietnamPro(fontSize: 12, color: const Color(0xFFB91C1C))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            // Thẻ món đồ tóm tắt
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF9FAFB),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: itemImg.isNotEmpty
                        ? Image.network(
                            itemImg,
                            width: 64,
                            height: 64,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) => Container(width: 64, height: 64, color: Colors.grey[200]),
                          )
                        : Container(width: 64, height: 64, color: Colors.grey[200]),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          itemTitle,
                          style: GoogleFonts.beVietnamPro(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.black87),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Người cho: $giverName',
                          style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey.shade700),
                        ),
                        Text(
                          'Người nhận: $receiverName',
                          style: GoogleFonts.beVietnamPro(fontSize: 12, color: const Color(0xFF0F766E), fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Vertical Timeline (Chuẩn 5 bước)
            _buildTimelineStep(
              stepNumber: 1,
              title: 'Đã gửi yêu cầu',
              timeStr: requestedTime,
              isDone: isStep1Done && status != 'cancelled',
              isLast: false,
            ),
            _buildTimelineStep(
              stepNumber: 2,
              title: 'Người cho đã xác nhận',
              timeStr: isStep2Done ? confirmedTime : null,
              isDone: isStep2Done,
              isLast: false,
              trailingWidget: (!isStep2Done && status != 'cancelled')
                  ? Padding(
                      padding: const EdgeInsets.only(top: 8.0),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (isGiver)
                            ElevatedButton.icon(
                              onPressed: _confirmAsGiver,
                              icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
                              label: Text('Đồng ý tặng ngay', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0F766E),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          OutlinedButton(
                            onPressed: _cancelTransaction,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.redAccent,
                              side: const BorderSide(color: Colors.redAccent),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            child: Text(isGiver ? 'Từ chối' : 'Hủy yêu cầu', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    )
                  : null,
            ),
            _buildTimelineStep(
              stepNumber: 3,
              title: 'Đang giao / Hẹn nhận',
              timeStr: isStep3Done ? scheduledTime : null,
              isDone: isStep3Done,
              isLast: false,
              trailingWidget: (isStep3Done && !isStep4Done)
                  ? Padding(
                      padding: const EdgeInsets.only(top: 10.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0FDF4),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFF86EFAC)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.place_rounded, size: 18, color: Color(0xFF0F766E)),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Điểm hẹn: ${t['pickup_address'] ?? t['location'] ?? 'Chưa cập nhật'}',
                                        style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.black87),
                                      ),
                                    ),
                                  ],
                                ),
                                if ((t['phone_number'] ?? '').toString().isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      const Icon(Icons.phone_rounded, size: 16, color: Color(0xFF0F766E)),
                                      const SizedBox(width: 6),
                                      Text(
                                        'SĐT: ${t['phone_number']}',
                                        style: GoogleFonts.beVietnamPro(fontSize: 12.5, color: Colors.black87, fontWeight: FontWeight.w600),
                                      ),
                                    ],
                                  ),
                                ],
                                if ((t['pickup_note'] ?? '').toString().isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Icon(Icons.notes_rounded, size: 16, color: Colors.grey),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          'Ghi chú: ${t['pickup_note']}',
                                          style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey.shade700, fontStyle: FontStyle.italic),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () async {
                                          final addr = (t['pickup_address'] ?? t['location'] ?? '').toString();
                                          final opened = await LocationService.openGoogleMaps(address: addr);
                                          if (!opened && context.mounted) {
                                            AppToast.showInfo(context, 'Không thể mở Google Maps');
                                          }
                                        },
                                        icon: const Icon(Icons.directions_rounded, size: 16),
                                        label: Text('Mở Maps chỉ đường', style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.bold)),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: const Color(0xFF0F766E),
                                          side: const BorderSide(color: Color(0xFF0F766E)),
                                          padding: const EdgeInsets.symmetric(vertical: 8),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                        ),
                                      ),
                                    ),
                                    if ((t['phone_number'] ?? '').toString().isNotEmpty) ...[
                                      const SizedBox(width: 8),
                                      ElevatedButton.icon(
                                        onPressed: () async {
                                          try {
                                            await PhoneDialer.openDialer(t['phone_number'].toString());
                                          } catch (_) {}
                                        },
                                        icon: const Icon(Icons.call_rounded, size: 16),
                                        label: Text('Gọi', style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.bold)),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFF0F766E),
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          // Nút Chụp ảnh xác nhận (Dành cho Người nhận)
                          if (isReceiver || !isGiver)
                            SizedBox(
                              width: double.infinity,
                              height: 46,
                              child: ElevatedButton.icon(
                                onPressed: _isUploadingProof ? null : _pickAndUploadProof,
                                icon: const Icon(Icons.camera_alt_rounded, size: 20),
                                label: Text(
                                  '📸 Chụp ảnh xác nhận đã nhận đồ',
                                  style: GoogleFonts.beVietnamPro(fontSize: 14, fontWeight: FontWeight.bold),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF16A34A), // Xanh lá cây nổi bật
                                  foregroundColor: Colors.white,
                                  elevation: 2,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ),
                          if (isGiver && (status == 'confirmed' || status == 'delivering')) ...[
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: _cancelTransaction,
                                icon: const Icon(Icons.cancel_outlined, size: 16),
                                label: Text('Hủy chốt tặng & Mở lại bài đăng', style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold)),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.redAccent,
                                  side: const BorderSide(color: Colors.redAccent),
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    )
                  : null,
            ),
            _buildTimelineStep(
              stepNumber: 4,
              title: 'Đã nhận đồ',
              timeStr: isStep4Done ? completedTime : null,
              isDone: isStep4Done,
              isLast: false,
              trailingWidget: (isStep4Done && proofImg.isNotEmpty)
                  ? Padding(
                      padding: const EdgeInsets.only(top: 8.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Ảnh xác nhận bàn giao:', style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey[700], fontWeight: FontWeight.w500)),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(
                              proofImg,
                              width: 140,
                              height: 140,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) => const SizedBox(),
                            ),
                          ),
                        ],
                      ),
                    )
                  : null,
            ),
            _buildTimelineStep(
              stepNumber: 5,
              title: 'Hoàn thành',
              timeStr: isStep5Done ? 'Giao dịch thành công' : null,
              isDone: isStep5Done,
              isLast: true,
              trailingWidget: isStep5Done
                  ? Container(
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFBBF7D0)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.eco_rounded, color: Color(0xFF16A34A), size: 28),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Cảm ơn bạn đã lan tỏa yêu thương!',
                                  style: GoogleFonts.beVietnamPro(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: const Color(0xFF166534),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Món đồ và kỷ niệm đã được tự động lưu vào Lịch của bạn 🌱',
                                  style: GoogleFonts.beVietnamPro(fontSize: 11.5, color: const Color(0xFF15803D)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimelineStep({
    required int stepNumber,
    required String title,
    String? timeStr,
    required bool isDone,
    required bool isLast,
    Widget? trailingWidget,
  }) {
    final activeColor = const Color(0xFF16A34A);
    final inactiveColor = Colors.grey.shade300;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cột chứa Icon Checkmark và đường kẻ nối
          Column(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: isDone ? activeColor : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDone ? activeColor : inactiveColor,
                    width: 2,
                  ),
                ),
                child: Center(
                  child: isDone
                      ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
                      : Text(
                          '$stepNumber',
                          style: GoogleFonts.beVietnamPro(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey.shade500,
                          ),
                        ),
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2.5,
                    color: isDone ? activeColor : inactiveColor,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 14),

          // Nội dung bước
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 26.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.beVietnamPro(
                      fontSize: 15.5,
                      fontWeight: isDone ? FontWeight.bold : FontWeight.w500,
                      color: isDone ? const Color(0xFF111827) : Colors.grey.shade500,
                    ),
                  ),
                  if (timeStr != null && timeStr.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      timeStr,
                      style: GoogleFonts.beVietnamPro(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                  ?trailingWidget,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
