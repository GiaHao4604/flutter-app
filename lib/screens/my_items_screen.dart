import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_application_1/services/item_management_api_service.dart';
import 'package:flutter_application_1/services/transaction_api_service.dart';
import 'package:flutter_application_1/services/post_api_service.dart';
import 'package:flutter_application_1/screens/create_item_screen.dart';
import 'package:flutter_application_1/screens/transaction_status_screen.dart';
import 'package:flutter_application_1/widgets/app_toast.dart';

class MyItemsScreen extends StatefulWidget {
  final int? currentUserId;
  const MyItemsScreen({super.key, this.currentUserId});

  @override
  State<MyItemsScreen> createState() => _MyItemsScreenState();
}

class _MyItemsScreenState extends State<MyItemsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ItemManagementApiService _itemService = ItemManagementApiService();
  final TransactionApiService _transactionService = TransactionApiService();

  List<dynamic> _myGivenItems = [];
  List<dynamic> _myReceivedItems = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _statusFilter = 'all';
  final TextEditingController _searchController = TextEditingController();

  final List<String> _categories = [
    'Thời trang',
    'Điện tử',
    'Gia dụng',
    'Sách & Học tập',
    'Nội thất',
    'Đồ chơi & Mẹ bé',
    'Khác',
  ];

  ({String label, Color bg, Color textColor}) _formatConditionBadge(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return (label: 'Mới 85%', bg: const Color(0xFFEFF6FF), textColor: const Color(0xFF1D4ED8));
    }
    String s = raw.trim();
    if (s.toLowerCase() == 'đã qua sử dụng' || s.toLowerCase() == 'đã sử dụng') {
      return (label: 'Mới 85%', bg: const Color(0xFFEFF6FF), textColor: const Color(0xFF1D4ED8));
    }
    if (s.toLowerCase().contains('đã qua sử dụng - tốt') || s.toLowerCase().contains('đã sử dụng - tốt') || s.toLowerCase() == 'tốt') {
      return (label: '✨ Mới 90% (Rất tốt)', bg: const Color(0xFFE6F4EA), textColor: const Color(0xFF137333));
    }
    
    s = s.replaceAll(RegExp(r'^(đã qua sử dụng|đã sử dụng)\s*[-•]?\s*', caseSensitive: false), '').trim();
    if (s.isEmpty) {
      s = 'Mới 85%';
    }

    final matchPct = RegExp(r'(\d{2,3})%').firstMatch(s);
    int pct = 85;
    if (matchPct != null) {
      pct = int.tryParse(matchPct.group(1)!) ?? 85;
    }

    if (pct >= 90 || s.toLowerCase().contains('như mới') || s.toLowerCase().contains('mới 100%')) {
      String display = s;
      if (!display.startsWith('✨')) {
        display = '✨ $display';
      }
      return (label: display, bg: const Color(0xFFE6F4EA), textColor: const Color(0xFF137333));
    } else if (pct >= 75 || s.toLowerCase().contains('tốt') || s.toLowerCase().contains('khá')) {
      return (label: s, bg: const Color(0xFFEFF6FF), textColor: const Color(0xFF1D4ED8));
    } else {
      return (label: s, bg: const Color(0xFFF3F4F6), textColor: const Color(0xFF4B5563));
    }
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      // 1. Lấy danh sách đồ tôi đăng
      final itemsRes = await _itemService.getMyItems();
      // 2. Lấy danh sách giao dịch tôi đã nhận
      final transRes = await _transactionService.getMyTransactions();

      if (mounted) {
        setState(() {
          if (itemsRes.success) {
            _myGivenItems = itemsRes.data;
          }
          if (transRes.success) {
            // Lọc các giao dịch mình là Người nhận
            _myReceivedItems = transRes.data.where((t) {
              if (widget.currentUserId != null) {
                return t['receiver_id'] == widget.currentUserId;
              }
              return true;
            }).toList();
          }
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _formatVnd(dynamic amount) {
    if (amount == null) return 'Chờ thẩm định';
    final val = int.tryParse(amount.toString()) ?? 0;
    if (val <= 0) return 'Chờ thẩm định';
    final s = val.abs().toString();
    final buffer = StringBuffer();
    var count = 0;
    for (int i = s.length - 1; i >= 0; i--) {
      buffer.write(s[i]);
      count++;
      if (count == 3 && i != 0) {
        buffer.write('.');
        count = 0;
      }
    }
    return '${buffer.toString().split('').reversed.join()}đ';
  }

  // Mở BottomSheet chỉnh sửa thông tin món đồ (Cho phép sửa Tên, Danh mục, Mô tả; Khóa Ảnh, Tình trạng AI, Khu vực)
  void _openEditBottomSheet(Map<String, dynamic> item) {
    final titleController = TextEditingController(text: item['title'] ?? '');
    final descController = TextEditingController(text: item['description'] ?? '');
    final locationController = TextEditingController(text: item['location'] ?? '');
    
    String selectedCat = item['category'] ?? 'Khác';
    if (!_categories.contains(selectedCat)) {
      // Tìm danh mục gần đúng nhất
      final match = _categories.firstWhere(
        (c) => c.toLowerCase().contains(selectedCat.toLowerCase()) || selectedCat.toLowerCase().contains(c.toLowerCase()),
        orElse: () => 'Khác',
      );
      selectedCat = match;
    }
    
    final condBadge = _formatConditionBadge(item['condition_state']);
    final imageUrl = PostApiService.resolveMediaUrl(item['image_url'] ?? '');
    final aiValue = item['ai_estimated_value'];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Thanh gạt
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

                    // Tiêu đề
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Chỉnh sửa bài đăng',
                          style: GoogleFonts.beVietnamPro(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, color: Colors.grey),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const Divider(height: 1),
                    const SizedBox(height: 14),

                    // Khối hiển thị ảnh đã khóa (Read-only)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF9FAFB),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.network(
                              imageUrl,
                              width: 64,
                              height: 64,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) => Container(
                                width: 64,
                                height: 64,
                                color: Colors.grey[200],
                                child: const Icon(Icons.image_not_supported_rounded, color: Colors.grey),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.lock_rounded, size: 14, color: Color(0xFF0F766E)),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Ảnh đã thẩm định AI',
                                      style: GoogleFonts.beVietnamPro(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                        color: const Color(0xFF0F766E),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Ước tính: ${_formatVnd(aiValue)}',
                                  style: GoogleFonts.beVietnamPro(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF16A34A),
                                  ),
                                ),
                                Text(
                                  'Không thể đổi ảnh để bảo toàn giá trị AI',
                                  style: GoogleFonts.beVietnamPro(fontSize: 11, color: Colors.grey.shade600),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Tên món đồ (Cho phép sửa)
                    Text('Tên món đồ (*)', style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: titleController,
                      style: GoogleFonts.beVietnamPro(fontSize: 14),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: const Color(0xFFF9FAFB),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Danh mục món đồ (Cho phép sửa)
                    Text('Danh mục món đồ', style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      initialValue: _categories.contains(selectedCat) ? selectedCat : 'Khác',
                      style: GoogleFonts.beVietnamPro(fontSize: 14, color: Colors.black87),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: const Color(0xFFF9FAFB),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                      ),
                      items: _categories.map((cat) {
                        return DropdownMenuItem<String>(
                          value: cat,
                          child: Text(cat, style: GoogleFonts.beVietnamPro(fontSize: 14, color: Colors.black87)),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() {
                            selectedCat = val;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 14),

                    // Thông tin cố định đã thẩm định AI (Tình trạng, Khu vực)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F4F6),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.verified_rounded, size: 15, color: Color(0xFF0F766E)),
                              const SizedBox(width: 6),
                              Text(
                                'Thông tin cố định do AI & vị trí chốt:',
                                style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF0F766E)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Text('• Tình trạng: ', style: GoogleFonts.beVietnamPro(fontSize: 12.5, color: Colors.grey.shade700)),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: condBadge.bg,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  condBadge.label,
                                  style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.bold, color: condBadge.textColor),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text('(AI đã quét)', style: GoogleFonts.beVietnamPro(fontSize: 11, color: Colors.grey.shade500)),
                            ],
                          ),
                          if (item['location'] != null && item['location'].toString().isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Text('• Khu vực: ', style: GoogleFonts.beVietnamPro(fontSize: 12.5, color: Colors.grey.shade700)),
                                Expanded(
                                  child: Text(
                                    item['location'].toString(),
                                    style: GoogleFonts.beVietnamPro(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.black87),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Mô tả chi tiết (Cho phép sửa)
                    Text('Mô tả chi tiết', style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: descController,
                      maxLines: 3,
                      style: GoogleFonts.beVietnamPro(fontSize: 14),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: const Color(0xFFF9FAFB),
                        hintText: 'Nhập mô tả hoặc ghi chú thêm cho người nhận...',
                        hintStyle: GoogleFonts.beVietnamPro(fontSize: 13, color: Colors.grey),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Nút Lưu thay đổi
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: () async {
                          final newTitle = titleController.text.trim();
                          if (newTitle.isEmpty) {
                            AppToast.showWarning(context, 'Vui lòng nhập tên món đồ');
                            return;
                          }
                          Navigator.pop(ctx);
                          AppToast.showInfo(context, 'Đang cập nhật bài đăng...', isLoading: true);

                          final res = await _itemService.updateItem(
                            itemId: item['id'],
                            title: newTitle,
                            category: selectedCat,
                            conditionState: item['condition_state'] ?? 'Mới 85%',
                            description: descController.text.trim(),
                            location: locationController.text.trim(),
                          );

                          if (!mounted) return;
                          if (res.success) {
                            AppToast.showSuccess(this.context, 'Đã cập nhật bài đăng thành công!');
                            _loadData();
                          } else {
                            AppToast.showError(this.context, res.message);
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F766E),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text(
                          'Lưu Thay Đổi',
                          style: GoogleFonts.beVietnamPro(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // Xác nhận xóa bài đăng
  Future<void> _confirmDeleteItem(int itemId, String title) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('Xóa bài đăng?', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold)),
        content: Text(
          'Bạn có chắc chắn muốn gỡ bài "$title" khỏi bảng tin không?',
          style: GoogleFonts.beVietnamPro(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Hủy', style: GoogleFonts.beVietnamPro(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('Xóa bài', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    AppToast.showInfo(context, 'Đang xóa bài đăng...', isLoading: true);
    final res = await _itemService.deleteItem(itemId);

    if (mounted) {
      if (res.success) {
        AppToast.showSuccess(context, 'Đã xóa bài đăng thành công');
        _loadData();
      } else {
        AppToast.showError(context, res.message);
      }
    }
  }

  // Xác nhận hủy chốt tặng & Mở lại bài đăng
  Future<void> _confirmCancelGift(int transactionId, String title) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 22),
            const SizedBox(width: 8),
            Text('Hủy chốt tặng?', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: Text(
          'Bạn có chắc chắn muốn hủy chốt tặng món "$title" không?\n\nMón đồ sẽ ngay lập tức được mở lại và hiển thị trên Bảng tin cho người khác nhận.',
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
            child: Text('Hủy chốt & Mở lại', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    AppToast.showInfo(context, 'Đang hủy chốt và mở lại món đồ...', isLoading: true);
    final res = await _transactionService.cancelTransaction(transactionId: transactionId);

    if (mounted) {
      if (res.success) {
        AppToast.showSuccess(context, 'Đã hủy chốt tặng! Món đồ đã mở lại trên Bảng tin.');
        _loadData();
      } else {
        AppToast.showError(context, res.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Lọc danh sách theo từ khóa tìm kiếm
    final filteredGiven = _myGivenItems.where((item) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      final title = (item['title'] ?? '').toString().toLowerCase();
      final cat = (item['category'] ?? '').toString().toLowerCase();
      return title.contains(q) || cat.contains(q);
    }).toList();

    final filteredReceived = _myReceivedItems.where((item) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      final title = (item['item_title'] ?? item['title'] ?? '').toString().toLowerCase();
      return title.contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.black87, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Quản lý đồ của tôi',
          style: GoogleFonts.beVietnamPro(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            color: Colors.white,
            child: TabBar(
              controller: _tabController,
              indicatorColor: const Color(0xFF0F766E),
              indicatorWeight: 3,
              labelColor: const Color(0xFF0F766E),
              unselectedLabelColor: Colors.grey.shade600,
              labelStyle: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold, fontSize: 14.5),
              unselectedLabelStyle: GoogleFonts.beVietnamPro(fontWeight: FontWeight.w500, fontSize: 14.5),
              tabs: [
                Tab(text: 'Đang cho tặng (${_myGivenItems.length})'),
                Tab(text: 'Đã nhận về (${_myReceivedItems.length})'),
              ],
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          // Thanh tìm kiếm nhanh
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Container(
              height: 42,
              decoration: BoxDecoration(
                color: const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(12),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (val) => setState(() => _searchQuery = val.trim()),
                style: GoogleFonts.beVietnamPro(fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'Tìm kiếm món đồ...',
                  hintStyle: GoogleFonts.beVietnamPro(fontSize: 13.5, color: Colors.grey.shade500),
                  prefixIcon: const Icon(Icons.search_rounded, size: 20, color: Colors.grey),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18, color: Colors.grey),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),

          // Nội dung TabView
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFF0F766E)))
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _buildGivenList(filteredGiven),
                      _buildReceivedList(filteredReceived),
                    ],
                  ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: SafeArea(
          child: SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const CreateItemScreen()),
                );
                _loadData();
              },
              icon: const Icon(Icons.add_rounded, size: 22),
              label: Text(
                'Đăng thêm món đồ',
                style: GoogleFonts.beVietnamPro(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F766E),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusChip(String label, String key, int count) {
    final isSelected = _statusFilter == key;
    return GestureDetector(
      onTap: () {
        setState(() {
          _statusFilter = key;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF0F766E) : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? const Color(0xFF0F766E) : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: GoogleFonts.beVietnamPro(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? Colors.white : Colors.grey.shade700,
              ),
            ),
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: isSelected ? Colors.white.withValues(alpha: 0.25) : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: GoogleFonts.beVietnamPro(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? Colors.white : Colors.grey.shade700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Danh sách Đang cho tặng
  Widget _buildGivenList(List<dynamic> items) {
    final statusFiltered = items.where((item) {
      if (_statusFilter == 'all') return true;
      final st = (item['status'] ?? 'available').toString().toLowerCase();
      if (_statusFilter == 'available') return st == 'available';
      if (_statusFilter == 'pending') return st == 'pending';
      if (_statusFilter == 'completed') return st == 'completed';
      return true;
    }).toList();

    return Column(
      children: [
        // Thanh chọn trạng thái món đồ (Filter Chips)
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildStatusChip('Tất cả', 'all', items.length),
                const SizedBox(width: 8),
                _buildStatusChip('🟢 Đang mở', 'available', items.where((i) => (i['status'] ?? 'available').toString().toLowerCase() == 'available').length),
                const SizedBox(width: 8),
                _buildStatusChip('🚚 Đang hẹn lấy', 'pending', items.where((i) => (i['status'] ?? '').toString().toLowerCase() == 'pending').length),
                const SizedBox(width: 8),
                _buildStatusChip('✨ Đã tặng xong', 'completed', items.where((i) => (i['status'] ?? '').toString().toLowerCase() == 'completed').length),
              ],
            ),
          ),
        ),
        const Divider(height: 1),

        Expanded(
          child: statusFiltered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.volunteer_activism_outlined, size: 54, color: Colors.grey.shade300),
                      const SizedBox(height: 10),
                      Text(
                        _searchQuery.isNotEmpty
                            ? 'Không tìm thấy món đồ phù hợp.'
                            : 'Không có món đồ nào trong mục này.',
                        style: GoogleFonts.beVietnamPro(color: Colors.grey.shade600, fontSize: 13.5),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadData,
                  color: const Color(0xFF0F766E),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: statusFiltered.length,
                    separatorBuilder: (context, index) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final item = statusFiltered[index];
          final id = item['id'];
          final title = item['title'] ?? 'Món đồ';
          final status = (item['status'] ?? 'available').toString().toLowerCase();
          final aiValue = item['ai_estimated_value'];
          final imgUrl = PostApiService.resolveMediaUrl(item['image_url'] ?? '');
          final receiverName = item['receiver_name'] ?? 'Người nhận';
          final transactionId = item['transaction_id'];

          final condBadge = _formatConditionBadge(item['condition_state']);

          Color badgeBg;
          Color badgeText;
          String badgeLabel;

          if (status == 'completed') {
            badgeBg = const Color(0xFFF0FDF4);
            badgeText = const Color(0xFF16A34A);
            badgeLabel = '✨ Đã tặng xong';
          } else if (status == 'pending') {
            badgeBg = const Color(0xFFEFF6FF);
            badgeText = const Color(0xFF2563EB);
            badgeLabel = '🚚 Đang hẹn lấy';
          } else {
            badgeBg = const Color(0xFFECFDF5);
            badgeText = const Color(0xFF059669);
            badgeLabel = '🟢 Đang mở tặng';
          }

          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Ảnh món đồ
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        imgUrl,
                        width: 80,
                        height: 80,
                        fit: BoxFit.cover,
                        cacheWidth: 240,
                        cacheHeight: 240,
                        errorBuilder: (context, error, stackTrace) => Container(
                          width: 80,
                          height: 80,
                          color: Colors.grey[200],
                          child: const Icon(Icons.image_not_supported_rounded, color: Colors.grey),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Thông tin món đồ
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: GoogleFonts.beVietnamPro(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.black87),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 5,
                            runSpacing: 4,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  badgeLabel,
                                  style: GoogleFonts.beVietnamPro(fontSize: 11, fontWeight: FontWeight.bold, color: badgeText),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: Colors.grey.shade100,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  item['category'] ?? 'Khác',
                                  style: GoogleFonts.beVietnamPro(fontSize: 11, color: Colors.black87, fontWeight: FontWeight.w600),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: condBadge.bg,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  condBadge.label,
                                  style: GoogleFonts.beVietnamPro(fontSize: 11, fontWeight: FontWeight.bold, color: condBadge.textColor),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Text(
                                'AI ước tính: ',
                                style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey.shade600),
                              ),
                              Text(
                                _formatVnd(aiValue),
                                style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF16A34A)),
                              ),
                            ],
                          ),
                          if (status == 'pending') ...[
                            const SizedBox(height: 2),
                            Text(
                              'Hẹn với: $receiverName',
                              style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.blue.shade700, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Divider(height: 1),
                const SizedBox(height: 8),

                // Hàng nút thao tác theo trạng thái
                if (status == 'available')
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _confirmDeleteItem(id, title),
                      icon: const Icon(Icons.delete_outline_rounded, size: 15),
                      label: Text('Xóa bài đăng', style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                        side: const BorderSide(color: Colors.redAccent),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  )
                else if (status == 'pending' && transactionId != null)
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => TransactionStatusScreen(
                                  transactionId: transactionId,
                                  currentUserId: widget.currentUserId,
                                ),
                              ),
                            );
                            _loadData();
                          },
                          icon: const Icon(Icons.local_shipping_outlined, size: 15),
                          label: Text('Tiến trình hẹn', style: GoogleFonts.beVietnamPro(fontSize: 12.5, fontWeight: FontWeight.bold)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF2563EB),
                            side: const BorderSide(color: Color(0xFF2563EB)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: OutlinedButton.icon(
                          onPressed: () => _confirmCancelGift(transactionId, title),
                          icon: const Icon(Icons.cancel_outlined, size: 15),
                          label: Text('Hủy chốt', style: GoogleFonts.beVietnamPro(fontSize: 12.5, fontWeight: FontWeight.bold)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.redAccent,
                            side: const BorderSide(color: Colors.redAccent),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                        ),
                      ),
                    ],
                  )
                else if (status == 'completed' && transactionId != null)
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => TransactionStatusScreen(
                              transactionId: transactionId,
                              currentUserId: widget.currentUserId,
                            ),
                          ),
                        );
                        _loadData();
                      },
                      icon: const Icon(Icons.photo_camera_outlined, size: 16),
                      label: Text('Xem ảnh kỷ niệm bàn giao', style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF16A34A),
                        side: const BorderSide(color: Color(0xFF16A34A)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    ),
  ),
      ],
    );
  }

  // Danh sách Đã nhận về
  Widget _buildReceivedList(List<dynamic> items) {
    if (items.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.redeem_rounded, size: 64, color: Colors.grey.shade300),
            const SizedBox(height: 12),
            Text(
              _searchQuery.isNotEmpty ? 'Không tìm thấy món đồ phù hợp.' : 'Bạn chưa nhận món đồ nào từ cộng đồng.',
              style: GoogleFonts.beVietnamPro(color: Colors.grey.shade600, fontSize: 14),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      color: const Color(0xFF0F766E),
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        separatorBuilder: (context, index) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final item = items[index];
          final id = item['id'];
          final title = item['item_title'] ?? item['title'] ?? 'Món đồ nhận';
          final giverName = item['giver_name'] ?? 'Người tặng';
          final aiValue = item['ai_estimated_value'];
          final status = (item['status'] ?? 'completed').toString().toLowerCase();
          final rawImg = item['proof_image_url'] ?? item['item_image_url'] ?? '';
          final imgUrl = PostApiService.resolveMediaUrl(rawImg);

          final isDone = status == 'completed';

          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: imgUrl.isNotEmpty
                          ? Image.network(
                              imgUrl,
                              width: 80,
                              height: 80,
                              fit: BoxFit.cover,
                              cacheWidth: 240,
                              cacheHeight: 240,
                              errorBuilder: (context, error, stackTrace) => Container(
                                width: 80,
                                height: 80,
                                color: Colors.grey[200],
                                child: const Icon(Icons.image_not_supported_rounded, color: Colors.grey),
                              ),
                            )
                          : Container(
                              width: 80,
                              height: 80,
                              color: Colors.grey[200],
                              child: const Icon(Icons.card_giftcard_rounded, color: Colors.grey),
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: GoogleFonts.beVietnamPro(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.black87),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: isDone ? const Color(0xFFF0FDF4) : const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              isDone ? '✨ Đã nhận thành công' : '🚚 Đang chờ hẹn nhận',
                              style: GoogleFonts.beVietnamPro(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: isDone ? const Color(0xFF16A34A) : const Color(0xFF2563EB),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Tặng bởi: $giverName',
                            style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey.shade700),
                          ),
                          if (aiValue != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Ước tính: ${_formatVnd(aiValue)}',
                              style: GoogleFonts.beVietnamPro(fontSize: 12.5, fontWeight: FontWeight.bold, color: const Color(0xFF16A34A)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Divider(height: 1),
                const SizedBox(height: 8),

                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => TransactionStatusScreen(
                            transactionId: id,
                            currentUserId: widget.currentUserId,
                          ),
                        ),
                      );
                      _loadData();
                    },
                    icon: Icon(isDone ? Icons.photo_camera_outlined : Icons.local_shipping_outlined, size: 16),
                    label: Text(
                      isDone ? 'Xem ảnh xác nhận nhận đồ' : 'Xem tiến trình nhận',
                      style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isDone ? const Color(0xFF16A34A) : const Color(0xFF2563EB),
                      side: BorderSide(color: isDone ? const Color(0xFF16A34A) : const Color(0xFF2563EB)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
