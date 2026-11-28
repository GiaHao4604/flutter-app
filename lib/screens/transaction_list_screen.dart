import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_application_1/services/transaction_api_service.dart';
import 'package:flutter_application_1/services/post_api_service.dart';
import 'package:flutter_application_1/screens/transaction_status_screen.dart';

class TransactionListScreen extends StatefulWidget {
  final int? currentUserId;
  final int initialTabIndex;

  const TransactionListScreen({
    super.key,
    this.currentUserId,
    this.initialTabIndex = 0,
  });

  @override
  State<TransactionListScreen> createState() => _TransactionListScreenState();
}

class _TransactionListScreenState extends State<TransactionListScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TransactionApiService _transactionService = TransactionApiService();

  List<Map<String, dynamic>> _transactions = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    final safeIndex = widget.initialTabIndex.clamp(0, 3);
    _tabController = TabController(
      length: 4,
      vsync: this,
      initialIndex: safeIndex,
    );
    _loadTransactions();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadTransactions() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final res = await _transactionService.getMyTransactions();
      if (mounted) {
        setState(() {
          if (res.success && res.data is List) {
            _transactions = (res.data as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          } else {
            _transactions = [];
          }
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  List<Map<String, dynamic>> _filterByTab(int tabIndex) {
    if (tabIndex == 0) return _transactions;
    if (tabIndex == 1) {
      // Gộp Chờ duyệt (xếp trên) + Đã hủy / Từ chối (xếp dưới)
      final requested = <Map<String, dynamic>>[];
      final cancelled = <Map<String, dynamic>>[];
      for (final t in _transactions) {
        final status = (t['status'] ?? 'requested').toString().toLowerCase();
        if (status == 'requested') {
          requested.add(t);
        } else if (status == 'cancelled') {
          cancelled.add(t);
        }
      }
      return [...requested, ...cancelled];
    }
    return _transactions.where((t) {
      final status = (t['status'] ?? 'requested').toString().toLowerCase();
      switch (tabIndex) {
        case 2:
          return status == 'confirmed' || status == 'delivering';
        case 3:
          return status == 'completed';
        default:
          return true;
      }
    }).toList();
  }

  String _formatVnd(dynamic raw) {
    int amount = 0;
    if (raw is int) {
      amount = raw;
    } else if (raw != null) {
      amount = int.tryParse(raw.toString()) ?? 0;
    }
    if (amount <= 0) return '';
    final s = amount.abs().toString();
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
    return '${buffer.toString().split('').reversed.join('')}đ';
  }

  String _formatDate(dynamic raw) {
    if (raw == null) return '';
    final dt = DateTime.tryParse(raw.toString());
    if (dt == null) return '';
    final local = dt.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/${local.year} • $hour:$minute';
  }

  ({String label, Color color, Color bgColor, int step}) _statusMeta(String status) {
    switch (status) {
      case 'confirmed':
      case 'delivering':
        return (
          label: 'Đang hẹn lấy',
          color: const Color(0xFF0F766E),
          bgColor: const Color(0xFFCCFBF1),
          step: 3,
        );
      case 'completed':
        return (
          label: 'Hoàn thành',
          color: const Color(0xFF16A34A),
          bgColor: const Color(0xFFDCFCE7),
          step: 4,
        );
      case 'cancelled':
        return (
          label: 'Đã hủy',
          color: const Color(0xFFDC2626),
          bgColor: const Color(0xFFFEE2E2),
          step: 0,
        );
      default:
        return (
          label: 'Chờ duyệt',
          color: const Color(0xFFD97706),
          bgColor: const Color(0xFFFEF3C7),
          step: 1,
        );
    }
  }

  Future<void> _openTransactionDetail(Map<String, dynamic> t) async {
    final transId = int.tryParse(t['id']?.toString() ?? '') ?? 0;
    if (transId <= 0) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TransactionStatusScreen(
          transactionId: transId,
          currentUserId: widget.currentUserId,
        ),
      ),
    );
    _loadTransactions();
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = _transactions
        .where((t) => (t['status'] ?? 'requested').toString().toLowerCase() == 'requested')
        .length;
    final activeCount = _filterByTab(2).length;
    final completedCount = _filterByTab(3).length;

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
          'Tiến trình Cho - Nhận',
          style: GoogleFonts.beVietnamPro(
            color: Colors.black87,
            fontWeight: FontWeight.bold,
            fontSize: 17,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(46),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(
                bottom: BorderSide(color: Colors.grey.shade200, width: 1),
              ),
            ),
            child: TabBar(
              controller: _tabController,
              isScrollable: false,
              labelPadding: const EdgeInsets.symmetric(horizontal: 4),
              labelColor: const Color(0xFF0F766E),
              unselectedLabelColor: Colors.grey.shade600,
              indicatorColor: const Color(0xFF0F766E),
              indicatorWeight: 2.5,
              indicatorSize: TabBarIndicatorSize.tab,
              labelStyle: GoogleFonts.beVietnamPro(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
              ),
              unselectedLabelStyle: GoogleFonts.beVietnamPro(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
              tabs: [
                Tab(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Tất cả (${_transactions.length})', maxLines: 1),
                  ),
                ),
                Tab(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      pendingCount > 0 ? 'Chờ duyệt ($pendingCount)' : 'Chờ duyệt',
                      maxLines: 1,
                    ),
                  ),
                ),
                Tab(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      activeCount > 0 ? 'Đang hẹn lấy ($activeCount)' : 'Đang hẹn lấy',
                      maxLines: 1,
                    ),
                  ),
                ),
                Tab(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      completedCount > 0 ? 'Hoàn thành ($completedCount)' : 'Hoàn thành',
                      maxLines: 1,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF0F766E)),
            )
          : TabBarView(
              controller: _tabController,
              children: List.generate(4, (tabIndex) => _buildTabContent(tabIndex)),
            ),
    );
  }

  Widget _buildTabContent(int tabIndex) {
    final list = _filterByTab(tabIndex);
    if (list.isEmpty) {
      final emptyLabels = [
        'Chưa có giao dịch Cho - Nhận nào',
        'Không có yêu cầu chờ duyệt hay đã hủy',
        'Không có món đồ nào đang hẹn lấy',
        'Chưa có giao dịch nào hoàn thành',
      ];
      return RefreshIndicator(
        color: const Color(0xFF0F766E),
        onRefresh: _loadTransactions,
        child: ListView(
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
                        Icons.inventory_2_outlined,
                        size: 34,
                        color: Color(0xFF0F766E),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      emptyLabels[tabIndex],
                      style: GoogleFonts.beVietnamPro(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Các giao dịch của bạn sẽ được cập nhật tại đây',
                      style: GoogleFonts.beVietnamPro(
                        fontSize: 12.5,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: const Color(0xFF0F766E),
      onRefresh: _loadTransactions,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, index) => _buildTransactionCard(list[index]),
      ),
    );
  }

  Widget _buildTransactionCard(Map<String, dynamic> t) {
    final status = (t['status'] ?? 'requested').toString().toLowerCase();
    final meta = _statusMeta(status);
    final giverId = int.tryParse(t['giver_id']?.toString() ?? '');
    final isGiver = widget.currentUserId != null && widget.currentUserId == giverId;

    final itemTitle = t['item_title']?.toString() ?? 'Món đồ chia sẻ';
    final category = t['category']?.toString() ?? 'Đồ dùng sẻ chia';
    final itemImg = PostApiService.resolveMediaUrl(t['item_image_url']?.toString());
    final partnerName = isGiver
        ? (t['receiver_name']?.toString() ?? 'Người nhận')
        : (t['giver_name']?.toString() ?? 'Người cho');
    final estPrice = _formatVnd(t['ai_estimated_value'] ?? t['estimated_value']);
    final updatedTime = _formatDate(t['updated_at'] ?? t['created_at']);
    final hasProof = (t['proof_image_url']?.toString() ?? '').isNotEmpty;

    return InkWell(
      onTap: () => _openTransactionDetail(t),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hàng 1: Vai trò + Đối tác + Badge trạng thái
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isGiver
                        ? const Color(0xFF0F766E).withValues(alpha: 0.1)
                        : const Color(0xFF2563EB).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    isGiver ? 'Bạn tặng' : 'Bạn nhận',
                    style: GoogleFonts.beVietnamPro(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isGiver ? const Color(0xFF0F766E) : const Color(0xFF2563EB),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isGiver ? 'Cho $partnerName' : 'Từ $partnerName',
                    style: GoogleFonts.beVietnamPro(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: meta.bgColor,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    status == 'cancelled' && !isGiver ? 'Từ chối' : meta.label,
                    style: GoogleFonts.beVietnamPro(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: meta.color,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Hàng 2: Ảnh món đồ + Thông tin
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 66,
                    height: 66,
                    color: Colors.grey.shade100,
                    child: itemImg.isNotEmpty
                        ? Image.network(
                            itemImg,
                            width: 66,
                            height: 66,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.inventory_2_outlined,
                              color: Color(0xFF0F766E),
                              size: 28,
                            ),
                          )
                        : const Icon(
                            Icons.inventory_2_outlined,
                            color: Color(0xFF0F766E),
                            size: 28,
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        itemTitle,
                        style: GoogleFonts.beVietnamPro(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        category,
                        style: GoogleFonts.beVietnamPro(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (estPrice.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: 'AI định giá: ',
                                style: GoogleFonts.beVietnamPro(
                                  fontSize: 11.5,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                              TextSpan(
                                text: estPrice,
                                style: GoogleFonts.beVietnamPro(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF0F766E),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),

            // Hàng 3: Thanh tiến trình mini 4 bước (chỉ hiện khi chưa hủy)
            if (status != 'cancelled') ...[
              const SizedBox(height: 12),
              _buildMiniProgressBar(meta.step),
            ],

            const SizedBox(height: 10),
            Divider(height: 1, color: Colors.grey.shade100),
            const SizedBox(height: 8),

            // Hàng 4: Thời gian + nút Xem tiến trình
            Row(
              children: [
                Expanded(
                  child: Text(
                    hasProof && status == 'completed'
                        ? '📷 Đã xác minh ảnh • $updatedTime'
                        : updatedTime,
                    style: GoogleFonts.beVietnamPro(
                      fontSize: 11.5,
                      color: Colors.grey.shade500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Xem tiến trình',
                      style: GoogleFonts.beVietnamPro(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0F766E),
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 11,
                      color: Color(0xFF0F766E),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMiniProgressBar(int currentStep) {
    final labels = ['Yêu cầu', 'Đã duyệt', 'Hẹn lấy', 'Hoàn tất'];
    return Row(
      children: List.generate(labels.length * 2 - 1, (index) {
        if (index.isOdd) {
          final lineStep = (index + 1) ~/ 2;
          final isPassed = currentStep > lineStep;
          return Expanded(
            child: Container(
              height: 2,
              margin: const EdgeInsets.only(bottom: 16),
              color: isPassed ? const Color(0xFF0F766E) : Colors.grey.shade200,
            ),
          );
        }
        final stepNumber = (index ~/ 2) + 1;
        final isDone = currentStep >= stepNumber;
        final isActive = currentStep == stepNumber && currentStep < 4;

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDone ? const Color(0xFF0F766E) : Colors.grey.shade200,
                border: isActive
                    ? Border.all(
                        color: const Color(0xFF0F766E).withValues(alpha: 0.35),
                        width: 3,
                      )
                    : null,
              ),
              child: isDone
                  ? const Icon(Icons.check_rounded, size: 11, color: Colors.white)
                  : null,
            ),
            const SizedBox(height: 4),
            Text(
              labels[stepNumber - 1],
              style: GoogleFonts.beVietnamPro(
                fontSize: 10,
                fontWeight: isDone ? FontWeight.w600 : FontWeight.normal,
                color: isDone ? const Color(0xFF0F766E) : Colors.grey.shade500,
              ),
            ),
          ],
        );
      }),
    );
  }
}
