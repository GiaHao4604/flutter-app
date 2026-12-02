import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_application_1/services/item_management_api_service.dart';
import 'package:flutter_application_1/services/transaction_api_service.dart';
import 'package:flutter_application_1/services/auth_api_service.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';
import 'package:flutter_application_1/services/post_api_service.dart';

enum StatsMode { giving, receiving }
enum TimeRange { all, week, month, year }
enum ChartType { bar, pie }

class PersonalValueStatsScreen extends StatefulWidget {
  final int? initialUserId;
  const PersonalValueStatsScreen({super.key, this.initialUserId});

  @override
  State<PersonalValueStatsScreen> createState() => _PersonalValueStatsScreenState();
}

class _PersonalValueStatsScreenState extends State<PersonalValueStatsScreen> {
  final ItemManagementApiService _itemService = ItemManagementApiService();
  final TransactionApiService _transactionService = TransactionApiService();
  final AuthApiService _authApiService = AuthApiService();
  final AuthSessionService _sessionService = AuthSessionService();

  StatsMode _currentMode = StatsMode.giving;
  TimeRange _currentTimeRange = TimeRange.all;
  ChartType _selectedChartType = ChartType.pie;
  bool _isLoading = true;

  int? _currentUserId;
  List<Map<String, dynamic>> _givingItems = [];
  List<Map<String, dynamic>> _receivingItems = [];
  int? _selectedBarIndex;

  @override
  void initState() {
    super.initState();
    _currentUserId = widget.initialUserId;
    _currentTimeRange = TimeRange.all;
    _loadAllData();
  }

  int _parseItemValue(Map<String, dynamic> item) {
    final raw = item['ai_estimated_value'] ?? item['ai_value'] ?? item['estimated_value'];
    if (raw == null) return 0;
    if (raw is num) return raw.toInt();
    final s = raw.toString().replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(s) ?? 0;
  }

  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);
    try {
      _currentUserId = widget.initialUserId;

      final token = await _sessionService.getToken();
      if (_currentUserId == null && token != null && token.isNotEmpty) {
        // 1. Thử giải mã trực tiếp từ JWT payload (nhanh, chính xác 100%, không phụ thuộc mạng)
        try {
          final parts = token.split('.');
          if (parts.length == 3) {
            final normalized = base64Url.normalize(parts[1]);
            final payloadStr = utf8.decode(base64Url.decode(normalized));
            final payloadJson = jsonDecode(payloadStr);
            _currentUserId = int.tryParse(payloadJson['sub']?.toString() ?? payloadJson['id']?.toString() ?? '');
          }
        } catch (_) {}
      }

      if (_currentUserId == null && token != null && token.isNotEmpty) {
        try {
          final me = await _authApiService.getMe(token: token);
          if (me.success && me.data != null) {
            final rawId = me.data!['id'] ?? (me.data!['data'] is Map ? me.data!['data']['id'] : null);
            _currentUserId = int.tryParse(rawId?.toString() ?? '');
          }
        } catch (_) {}
      }

      // 1. Lấy danh sách đồ cho tặng (My Items có status = 'completed' hoặc transaction_status = 'completed')
      final List<Map<String, dynamic>> loadedGiving = [];
      try {
        final myItemsRes = await _itemService.getMyItems();
        if (myItemsRes.success && myItemsRes.data is List) {
          for (final raw in myItemsRes.data as List) {
            if (raw is! Map) continue;
            final item = Map<String, dynamic>.from(raw);
            final status = (item['status'] ?? '').toString().toLowerCase();
            final transStatus = (item['transaction_status'] ?? '').toString().toLowerCase();
            if (status == 'completed' || transStatus == 'completed') {
              loadedGiving.add(item);
            }
          }
        }
      } catch (e) {
        debugPrint('[PersonalStats] Lỗi nạp myItems: $e');
      }

      // 2. Lấy danh sách giao dịch (My Transactions)
      final List<Map<String, dynamic>> loadedReceiving = [];
      try {
        final transRes = await _transactionService.getMyTransactions();
        if (transRes.success && transRes.data is List) {
          for (final raw in transRes.data as List) {
            if (raw is! Map) continue;
            final t = Map<String, dynamic>.from(raw);
            final status = (t['status'] ?? '').toString().toLowerCase();
            final receiverId = int.tryParse(t['receiver_id']?.toString() ?? '');
            final giverId = int.tryParse(t['giver_id']?.toString() ?? '');

            if (status == 'completed') {
              if (_currentUserId != null) {
                if (receiverId == _currentUserId) {
                  loadedReceiving.add(t);
                }
                if (giverId == _currentUserId) {
                  final alreadyInGiving = loadedGiving.any((g) =>
                      g['id'] == t['item_id'] || g['transaction_id'] == t['id']);
                  if (!alreadyInGiving) {
                    loadedGiving.add({
                      ...t,
                      'title': t['item_title'] ?? t['title'],
                      'image_url': t['item_image_url'] ?? t['image_url'],
                    });
                  }
                }
              } else {
                // Fallback nếu không xác định được user id
                loadedReceiving.add(t);
              }
            }
          }
        }
      } catch (e) {
        debugPrint('[PersonalStats] Lỗi nạp transactions: $e');
      }

      _givingItems = loadedGiving;
      _receivingItems = loadedReceiving;

      // Tự động chuyển mode thông minh: Nếu không có món cho tặng nào mà có món nhận được -> tự chuyển sang 'Nhận được'
      if (_givingItems.isEmpty && _receivingItems.isNotEmpty) {
        _currentMode = StatsMode.receiving;
      }
    } catch (err) {
      debugPrint('[PersonalStats] Lỗi tổng thể: $err');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String _formatVnd(int amount) {
    final s = amount.abs().toString();
    final buffer = StringBuffer();
    var count = 0;
    for (int i = s.length - 1; i >= 0; i--) {
      buffer.write(s[i]);
      count++;
      if (count % 3 == 0 && i > 0) {
        buffer.write('.');
      }
    }
    return '${buffer.toString().split('').reversed.join()}đ';
  }

  List<Map<String, dynamic>> get _activeItemList {
    return _currentMode == StatsMode.giving ? _givingItems : _receivingItems;
  }

  // Danh sách món đồ đã được lọc theo mốc thời gian đã chọn (Tất cả / Tuần / Tháng / Năm)
  List<Map<String, dynamic>> get _filteredItemList {
    final now = DateTime.now();
    final items = _activeItemList;

    return items.where((item) {
      if (_currentTimeRange == TimeRange.all) {
        return true;
      }

      final dateStr = item['completed_at']?.toString() ??
          item['updated_at']?.toString() ??
          item['created_at']?.toString();
      if (dateStr == null) return false;
      final d = DateTime.tryParse(dateStr)?.toLocal();
      if (d == null) return false;

      if (_currentTimeRange == TimeRange.week) {
        // Tuần hiện tại: Thứ 2 đến Chủ nhật
        final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
        final nextMonday = monday.add(const Duration(days: 7));
        return !d.isBefore(monday) && d.isBefore(nextMonday);
      } else if (_currentTimeRange == TimeRange.month) {
        // Tháng hiện tại
        return d.year == now.year && d.month == now.month;
      } else if (_currentTimeRange == TimeRange.year) {
        // Năm hiện tại
        return d.year == now.year;
      }
      return true;
    }).toList();
  }

  int get _totalValue {
    var sum = 0;
    for (final item in _filteredItemList) {
      sum += _parseItemValue(item);
    }
    return sum;
  }

  int get _totalItemCount => _filteredItemList.length;

  // Xây dựng dữ liệu cho biểu đồ cột (Xu hướng)
  List<_BarData> _calculateBarData() {
    final now = DateTime.now();
    final items = _activeItemList;

    if (_currentTimeRange == TimeRange.week) {
      // 7 ngày trong tuần từ Thứ 2 đến Chủ nhật
      final weekday = now.weekday; // 1: T2 -> 7: CN
      final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: weekday - 1));
      final labels = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
      final values = List<int>.filled(7, 0);
      final counts = List<int>.filled(7, 0);

      for (final item in items) {
        final dateStr = item['completed_at']?.toString() ??
            item['updated_at']?.toString() ??
            item['created_at']?.toString();
        if (dateStr == null) continue;
        final d = DateTime.tryParse(dateStr)?.toLocal();
        if (d == null) continue;

        final diff = d.difference(monday).inDays;
        if (diff >= 0 && diff < 7) {
          final val = _parseItemValue(item);
          values[diff] += val;
          counts[diff] += 1;
        }
      }

      return List.generate(7, (i) => _BarData(
        label: labels[i],
        fullLabel: 'Thứ ${i == 6 ? "Chủ nhật" : "${i + 2}"}',
        value: values[i],
        itemCount: counts[i],
      ));
    } else if (_currentTimeRange == TimeRange.month) {
      // Các tuần trong tháng hiện tại (Tuần 1 -> Tuần 4/5)
      final totalDays = DateTime(now.year, now.month + 1, 0).day;
      final weeks = <Map<String, dynamic>>[
        {'label': 'Tuần 1', 'full': 'Tuần 1 (01-07/${now.month})', 'start': 1, 'end': 7},
        {'label': 'Tuần 2', 'full': 'Tuần 2 (08-14/${now.month})', 'start': 8, 'end': 14},
        {'label': 'Tuần 3', 'full': 'Tuần 3 (15-21/${now.month})', 'start': 15, 'end': 21},
        {'label': 'Tuần 4', 'full': 'Tuần 4 (22-28/${now.month})', 'start': 22, 'end': 28},
      ];
      if (totalDays > 28) {
        weeks.add({
          'label': 'Tuần 5',
          'full': 'Tuần 5 (29-$totalDays/${now.month})',
          'start': 29,
          'end': totalDays,
        });
      }

      final result = <_BarData>[];
      for (final w in weeks) {
        final startDay = w['start'] as int;
        final endDay = w['end'] as int;
        var weekVal = 0;
        var weekCount = 0;

        for (final item in items) {
          final dateStr = item['completed_at']?.toString() ??
              item['updated_at']?.toString() ??
              item['created_at']?.toString();
          if (dateStr == null) continue;
          final d = DateTime.tryParse(dateStr)?.toLocal();
          if (d == null) continue;

          if (d.year == now.year && d.month == now.month && d.day >= startDay && d.day <= endDay) {
            final val = _parseItemValue(item);
            weekVal += val;
            weekCount += 1;
          }
        }

        result.add(_BarData(
          label: w['label'] as String,
          fullLabel: w['full'] as String,
          value: weekVal,
          itemCount: weekCount,
        ));
      }
      return result;
    } else {
      // 12 tháng trong năm hiện tại (T1 -> T12) hoặc Toàn bộ các tháng
      final currentYear = now.year;
      final result = <_BarData>[];

      for (int m = 1; m <= 12; m++) {
        var monthVal = 0;
        var monthCount = 0;

        for (final item in items) {
          final dateStr = item['completed_at']?.toString() ??
              item['updated_at']?.toString() ??
              item['created_at']?.toString();
          if (dateStr == null) continue;
          final d = DateTime.tryParse(dateStr)?.toLocal();
          if (d == null) continue;

          if (_currentTimeRange == TimeRange.all || d.year == currentYear) {
            if (d.month == m) {
              final val = _parseItemValue(item);
              monthVal += val;
              monthCount += 1;
            }
          }
        }

        result.add(_BarData(
          label: 'T$m',
          fullLabel: 'Tháng $m/$currentYear',
          value: monthVal,
          itemCount: monthCount,
        ));
      }
      return result;
    }
  }

  // Thống kê phân bổ theo danh mục (Được lọc đồng bộ theo Tuần / Tháng / Năm)
  List<_CategoryStat> _calculateCategoryBreakdown() {
    final map = <String, int>{};
    final countMap = <String, int>{};
    final itemsMap = <String, List<Map<String, dynamic>>>{};
    var totalVal = 0;
    final items = _filteredItemList;

    for (final item in items) {
      final cat = (item['category']?.toString() ?? 'Khác').trim();
      final finalCat = cat.isEmpty ? 'Khác' : cat;
      final val = _parseItemValue(item);

      map[finalCat] = (map[finalCat] ?? 0) + val;
      countMap[finalCat] = (countMap[finalCat] ?? 0) + 1;
      itemsMap.putIfAbsent(finalCat, () => []).add(item);
      totalVal += val;
    }

    final list = <_CategoryStat>[];
    map.forEach((cat, val) {
      double percent;
      if (totalVal > 0) {
        percent = (val / totalVal) * 100;
      } else if (items.isNotEmpty) {
        percent = ((countMap[cat] ?? 0) / items.length) * 100;
      } else {
        percent = 0.0;
      }

      list.add(_CategoryStat(
        category: cat,
        value: val,
        count: countMap[cat] ?? 0,
        percentage: percent,
        items: itemsMap[cat] ?? [],
      ));
    });

    list.sort((a, b) => b.value.compareTo(a.value));
    return list;
  }

  // Mở Bottom Sheet xem chi tiết các món đồ thuộc 1 danh mục
  void _showCategoryDetailsBottomSheet(_CategoryStat cat) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final icon = _getCategoryIcon(cat.category);
        final color = _getCategoryColor(cat.category);
        final isGiving = _currentMode == StatsMode.giving;

        return DraggableScrollableSheet(
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (_, scrollController) {
            return Column(
              children: [
                // Thanh kéo
                Container(
                  width: 44,
                  height: 5,
                  margin: const EdgeInsets.only(top: 10, bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                // Header Bottom Sheet
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icon, color: color, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cat.category,
                              style: GoogleFonts.beVietnamPro(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${cat.count} món • ${_formatVnd(cat.value)} (${isGiving ? "Đã cho tặng" : "Đã nhận"})',
                              style: GoogleFonts.beVietnamPro(
                                fontSize: 12.5,
                                color: isGiving ? const Color(0xFFEC4899) : const Color(0xFF0F766E),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 16),

                // Danh sách món đồ
                Expanded(
                  child: cat.items.isEmpty
                      ? Center(
                          child: Text('Không có món đồ nào', style: GoogleFonts.beVietnamPro(color: Colors.grey)),
                        )
                      : ListView.separated(
                          controller: scrollController,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          itemCount: cat.items.length,
                          separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final item = cat.items[index];
                            final title = item['title']?.toString() ?? item['item_title']?.toString() ?? 'Món đồ';
                            final rawImg = item['image_url']?.toString() ?? item['item_image_url']?.toString();
                            final resolvedImg = PostApiService.resolveMediaUrl(rawImg);
                            final val = _parseItemValue(item);
                            final dateStr = item['completed_at']?.toString() ??
                                item['updated_at']?.toString() ??
                                item['created_at']?.toString() ??
                                '';
                            DateTime? date;
                            if (dateStr.isNotEmpty) {
                              date = DateTime.tryParse(dateStr)?.toLocal();
                            }
                            final dateFormatted = date != null
                                ? '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}'
                                : '';

                            final otherName = isGiving
                                ? (item['receiver_name']?.toString() ?? 'Người nhận')
                                : (item['giver_name']?.toString() ?? 'Người cho');

                            return Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Colors.grey.shade200),
                              ),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: resolvedImg.isNotEmpty
                                        ? Image.network(
                                            resolvedImg,
                                            width: 60,
                                            height: 60,
                                            fit: BoxFit.cover,
                                            cacheWidth: 160,
                                            cacheHeight: 160,
                                            errorBuilder: (ctx, err, stack) => Container(
                                              width: 60,
                                              height: 60,
                                              color: Colors.grey.shade200,
                                              child: const Icon(Icons.broken_image_rounded, size: 24, color: Colors.grey),
                                            ),
                                          )
                                        : Container(
                                            width: 60,
                                            height: 60,
                                            color: Colors.grey.shade200,
                                            child: const Icon(Icons.image_outlined, size: 24, color: Colors.grey),
                                          ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.beVietnamPro(fontSize: 13.5, fontWeight: FontWeight.bold, color: Colors.black87),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          isGiving ? 'Đã tặng cho: $otherName' : 'Nhận từ: $otherName',
                                          style: GoogleFonts.beVietnamPro(fontSize: 11.5, color: Colors.grey.shade600),
                                        ),
                                        if (dateFormatted.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            'Ngày: $dateFormatted',
                                            style: GoogleFonts.beVietnamPro(fontSize: 11, color: Colors.grey.shade400),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        _formatVnd(val),
                                        style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF16A34A)),
                                      ),
                                      const SizedBox(height: 4),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFE6F4EA),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          'Hoàn tất ✓',
                                          style: GoogleFonts.beVietnamPro(fontSize: 10, fontWeight: FontWeight.bold, color: const Color(0xFF137333)),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final barDataList = _calculateBarData();
    final categoryList = _calculateCategoryBreakdown();
    final maxBarValue = barDataList.map((e) => e.value).fold<int>(0, (max, e) => e > max ? e : max);
    final themeColor = _currentMode == StatsMode.giving ? const Color(0xFFEC4899) : const Color(0xFF0F766E);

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
          'Thống kê giá trị cá nhân',
          style: GoogleFonts.beVietnamPro(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 17),
        ),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: themeColor))
          : RefreshIndicator(
              color: themeColor,
              onRefresh: _loadAllData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. Tab Chiều giao dịch: Cho tặng | Nhận được
                    _buildModeSelector(),
                    const SizedBox(height: 14),

                    // 2. Tab Mốc thời gian: Tuần | Tháng | Năm
                    _buildTimeRangeSelector(),
                    const SizedBox(height: 16),

                    // 3. Hero Card: Tổng giá trị
                    _buildHeroCard(),
                    const SizedBox(height: 20),

                    // 4. Biểu đồ chung 2 trong 1 (Xu hướng Cột / Phân bổ Tròn)
                    _buildUnifiedChartCard(barDataList, maxBarValue, categoryList),
                    const SizedBox(height: 20),

                    // 5. Phân bổ theo Danh mục (Có thể bấm xem chi tiết từng loại)
                    _buildCategoryBreakdownCard(categoryList),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildModeSelector() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFE2E8F0),
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          Expanded(
            child: _buildModeTab(
              title: 'Cho tặng',
              icon: Icons.volunteer_activism_rounded,
              isActive: _currentMode == StatsMode.giving,
              activeColor: const Color(0xFFEC4899),
              onTap: () {
                if (_currentMode != StatsMode.giving) {
                  setState(() {
                    _currentMode = StatsMode.giving;
                    _selectedBarIndex = null;
                  });
                }
              },
            ),
          ),
          Expanded(
            child: _buildModeTab(
              title: 'Nhận được',
              icon: Icons.inventory_2_rounded,
              isActive: _currentMode == StatsMode.receiving,
              activeColor: const Color(0xFF0F766E),
              onTap: () {
                if (_currentMode != StatsMode.receiving) {
                  setState(() {
                    _currentMode = StatsMode.receiving;
                    _selectedBarIndex = null;
                  });
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModeTab({
    required String title,
    required IconData icon,
    required bool isActive,
    required Color activeColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isActive ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: isActive
              ? [const BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))]
              : [],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: isActive ? activeColor : Colors.grey.shade600,
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: GoogleFonts.beVietnamPro(
                fontSize: 14,
                fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                color: isActive ? activeColor : Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimeRangeSelector() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _buildTimeRangeChip('Tất cả', TimeRange.all),
          const SizedBox(width: 8),
          _buildTimeRangeChip('Tuần', TimeRange.week),
          const SizedBox(width: 8),
          _buildTimeRangeChip('Tháng', TimeRange.month),
          const SizedBox(width: 8),
          _buildTimeRangeChip('Năm', TimeRange.year),
        ],
      ),
    );
  }

  Widget _buildTimeRangeChip(String label, TimeRange range) {
    final isSelected = _currentTimeRange == range;
    final activeColor = _currentMode == StatsMode.giving ? const Color(0xFFEC4899) : const Color(0xFF0F766E);
    return GestureDetector(
      onTap: () {
        if (_currentTimeRange != range) {
          setState(() {
            _currentTimeRange = range;
            _selectedBarIndex = null;
          });
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6.5),
        decoration: BoxDecoration(
          color: isSelected ? activeColor : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? activeColor : Colors.grey.shade300,
          ),
          boxShadow: isSelected
              ? [BoxShadow(color: activeColor.withValues(alpha: 0.25), blurRadius: 6, offset: const Offset(0, 2))]
              : [],
        ),
        child: Text(
          label,
          style: GoogleFonts.beVietnamPro(
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected ? Colors.white : Colors.grey.shade700,
          ),
        ),
      ),
    );
  }

  Widget _buildHeroCard() {
    final isGiving = _currentMode == StatsMode.giving;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isGiving
              ? [const Color(0xFFDB2777), const Color(0xFFF43F5E)]
              : [const Color(0xFF0F766E), const Color(0xFF14B8A6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: (isGiving ? const Color(0xFFEC4899) : const Color(0xFF0F766E)).withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isGiving ? 'Tổng giá trị đã cho tặng' : 'Tổng giá trị đã tiết kiệm được',
                style: GoogleFonts.beVietnamPro(fontSize: 13.5, color: Colors.white.withValues(alpha: 0.9), fontWeight: FontWeight.w500),
              ),
              Icon(
                isGiving ? Icons.volunteer_activism_rounded : Icons.savings_rounded,
                color: Colors.white70,
                size: 22,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _formatVnd(_totalValue),
            style: GoogleFonts.beVietnamPro(fontSize: 28, fontWeight: FontWeight.w900, color: Colors.white),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                isGiving ? Icons.check_circle_outline_rounded : Icons.card_giftcard_rounded,
                color: Colors.white70,
                size: 15,
              ),
              const SizedBox(width: 6),
              Text(
                isGiving
                    ? 'Đã san sẻ thành công $_totalItemCount món đồ'
                    : 'Đã nhận thành công $_totalItemCount món đồ từ cộng đồng',
                style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.white.withValues(alpha: 0.85)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Khung biểu đồ dùng chung 2 trong 1 (Xu hướng Cột & Phân bổ Tròn)
  Widget _buildUnifiedChartCard(List<_BarData> barDataList, int maxBarValue, List<_CategoryStat> categoryList) {
    final isBar = _selectedChartType == ChartType.bar;
    final selectedBar = _selectedBarIndex != null && _selectedBarIndex! < barDataList.length
        ? barDataList[_selectedBarIndex!]
        : null;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Tiêu đề Biểu đồ giá trị bên trái + Nút toggle thu gọn thông minh bên phải
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Biểu đồ giá trị',
                    style: GoogleFonts.beVietnamPro(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.black87),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isBar
                        ? (_currentTimeRange == TimeRange.all
                            ? 'Toàn bộ thời gian'
                            : (_currentTimeRange == TimeRange.week
                                ? '7 ngày trong tuần'
                                : (_currentTimeRange == TimeRange.month
                                    ? 'Các tuần tháng ${DateTime.now().month}'
                                    : '12 tháng năm ${DateTime.now().year}')))
                        : (_currentTimeRange == TimeRange.all
                            ? 'Cơ cấu toàn bộ thời gian'
                            : (_currentTimeRange == TimeRange.week
                                ? 'Cơ cấu tuần này'
                                : (_currentTimeRange == TimeRange.month
                                    ? 'Cơ cấu tháng ${DateTime.now().month}'
                                    : 'Cơ cấu năm ${DateTime.now().year}'))),
                    style: GoogleFonts.beVietnamPro(fontSize: 11.5, color: Colors.grey.shade500),
                  ),
                ],
              ),
              // Nút toggle: Chỉ hiện chữ cho biểu đồ đang chọn (ẩn chữ của biểu đồ còn lại để siêu gọn gàng)
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                padding: const EdgeInsets.all(2.5),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Nút Phân bổ (Bên trái)
                    _buildDynamicChartPill(
                      icon: Icons.pie_chart_rounded,
                      label: 'Phân bổ',
                      isActive: !isBar,
                      onTap: () {
                        if (isBar) {
                          setState(() {
                            _selectedChartType = ChartType.pie;
                          });
                        }
                      },
                    ),
                    const SizedBox(width: 3),
                    // Nút Xu hướng (Bên phải)
                    _buildDynamicChartPill(
                      icon: Icons.bar_chart_rounded,
                      label: 'Xu hướng',
                      isActive: isBar,
                      onTap: () {
                        if (!isBar) {
                          setState(() {
                            _selectedChartType = ChartType.bar;
                            _selectedBarIndex = null;
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Hiển thị nội dung biểu đồ tương ứng
          if (isBar)
            _buildBarChartView(barDataList, maxBarValue, selectedBar)
          else
            _buildPieChartView(categoryList),
        ],
      ),
    );
  }

  Widget _buildDynamicChartPill({
    required IconData icon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    final activeColor = _currentMode == StatsMode.giving ? const Color(0xFFEC4899) : const Color(0xFF0F766E);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(horizontal: isActive ? 10 : 8, vertical: 5),
        decoration: BoxDecoration(
          color: isActive ? activeColor : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: isActive
              ? [BoxShadow(color: activeColor.withValues(alpha: 0.25), blurRadius: 4, offset: const Offset(0, 1))]
              : [],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 17,
              color: isActive ? Colors.white : Colors.grey.shade600,
            ),
            if (isActive) ...[
              const SizedBox(width: 5),
              Text(
                label,
                style: GoogleFonts.beVietnamPro(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // 1. Giao diện Biểu đồ Cột (Xu hướng)
  Widget _buildBarChartView(List<_BarData> barDataList, int maxBarValue, _BarData? selectedBar) {
    final isGiving = _currentMode == StatsMode.giving;
    final primaryColor = isGiving ? const Color(0xFFEC4899) : const Color(0xFF0F766E);
    final accentColor = isGiving ? const Color(0xFFF43F5E) : const Color(0xFF14B8A6);
    final darkAccent = isGiving ? const Color(0xFFBE185D) : const Color(0xFF047857);

    return Column(
      children: [
        if (selectedBar != null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: isGiving ? const Color(0xFFFDF2F8) : const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: isGiving ? const Color(0xFFFBCFE8) : const Color(0xFFBBF7D0)),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: isGiving ? const Color(0xFFDB2777) : const Color(0xFF16A34A)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${selectedBar.fullLabel}: ${_formatVnd(selectedBar.value)} (${selectedBar.itemCount} món)',
                    style: GoogleFonts.beVietnamPro(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isGiving ? const Color(0xFFDB2777) : const Color(0xFF16A34A),
                    ),
                  ),
                ),
              ],
            ),
          ),

        SizedBox(
          height: 180,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(barDataList.length, (index) {
              final bar = barDataList[index];
              final isSelected = _selectedBarIndex == index;
              final heightFactor = maxBarValue > 0 ? (bar.value / maxBarValue).clamp(0.06, 1.0) : 0.06;

              return Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedBarIndex = isSelected ? null : index;
                    });
                  },
                  child: Container(
                    color: Colors.transparent,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOutCubic,
                          height: 130 * heightFactor,
                          width: barDataList.length > 7 ? 13 : 22,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isSelected
                                  ? [darkAccent, primaryColor]
                                  : (bar.value > 0
                                      ? [primaryColor, accentColor]
                                      : [Colors.grey.shade300, Colors.grey.shade200]),
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                            ),
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                            boxShadow: isSelected
                                ? [BoxShadow(color: primaryColor.withValues(alpha: 0.4), blurRadius: 6, offset: const Offset(0, -2))]
                                : [],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          bar.label,
                          style: GoogleFonts.beVietnamPro(
                            fontSize: barDataList.length > 7 ? 10 : 11.5,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                            color: isSelected ? primaryColor : Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            '💡 Chạm vào từng cột để xem chi tiết',
            style: GoogleFonts.beVietnamPro(fontSize: 11, color: Colors.grey.shade400),
          ),
        ),
      ],
    );
  }

  // 2. Giao diện Biểu đồ Tròn (Phân bổ)
  Widget _buildPieChartView(List<_CategoryStat> categoryList) {
    final activeColor = _currentMode == StatsMode.giving ? const Color(0xFFEC4899) : const Color(0xFF0F766E);

    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
        const SizedBox(height: 10),
        // Vùng vẽ Biểu đồ Tròn Donut
        SizedBox(
          height: 160,
          width: 160,
          child: CustomPaint(
            painter: _DonutChartPainter(
              categoryList: categoryList,
              getCategoryColor: _getCategoryColor,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$_totalItemCount',
                    style: GoogleFonts.beVietnamPro(fontSize: 24, fontWeight: FontWeight.bold, color: activeColor),
                  ),
                  Text(
                    'Món đồ',
                    style: GoogleFonts.beVietnamPro(fontSize: 11.5, color: Colors.grey.shade500, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),

        if (categoryList.isEmpty)
          Center(
            child: Text(
              'Chưa có dữ liệu danh mục hoàn tất',
              style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey.shade400),
            ),
          )
        else
          // Chú thích danh mục dạng chip gọn gàng
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: categoryList.map((cat) {
              final color = _getCategoryColor(cat.category);
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '${cat.category} (${cat.percentage.toStringAsFixed(0)}%)',
                    style: GoogleFonts.beVietnamPro(fontSize: 11.5, color: Colors.grey.shade700, fontWeight: FontWeight.w500),
                  ),
                ],
              );
            }).toList(),
          ),
        const SizedBox(height: 6),
        ],
      ),
    );
  }

  // Khung danh sách Phân bổ theo Danh mục (Có thể chạm vào từng dòng để xem chi tiết)
  Widget _buildCategoryBreakdownCard(List<_CategoryStat> categoryList) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Phân bổ theo Danh mục',
                style: GoogleFonts.beVietnamPro(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.black87),
              ),
              Text(
                '${categoryList.length} danh mục',
                style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey.shade500),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (categoryList.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      _currentMode == StatsMode.giving ? Icons.volunteer_activism_outlined : Icons.inventory_2_outlined,
                      color: Colors.grey.shade400,
                      size: 38,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _currentMode == StatsMode.giving
                          ? 'Chưa có món đồ nào hoàn tất trao tặng'
                          : 'Chưa có món đồ nào hoàn tất nhận',
                      style: GoogleFonts.beVietnamPro(color: Colors.grey.shade600, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Khi giao dịch trao nhận hoàn tất (người nhận chụp ảnh xác nhận), giá trị và danh mục sẽ tự động được ghi nhận tại đây.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.beVietnamPro(color: Colors.grey.shade400, fontSize: 11.5, height: 1.4),
                    ),
                  ],
                ),
              ),
            )
          else
            ...categoryList.map((cat) => _buildInteractiveCategoryRow(cat)),
        ],
      ),
    );
  }

  Widget _buildInteractiveCategoryRow(_CategoryStat cat) {
    final icon = _getCategoryIcon(cat.category);
    final color = _getCategoryColor(cat.category);

    return InkWell(
      onTap: () => _showCategoryDetailsBottomSheet(cat),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 16, color: color),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    cat.category,
                    style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.black87),
                  ),
                ),
                Text(
                  _formatVnd(cat.value),
                  style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.black87),
                ),
                const SizedBox(width: 4),
                Text(
                  '(${cat.percentage.toStringAsFixed(0)}%)',
                  style: GoogleFonts.beVietnamPro(fontSize: 11.5, color: Colors.grey.shade500),
                ),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, size: 18, color: Colors.grey.shade400),
              ],
            ),
            const SizedBox(height: 6),
            // Progress bar
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (cat.percentage / 100).clamp(0.02, 1.0),
                backgroundColor: Colors.grey.shade100,
                valueColor: AlwaysStoppedAnimation<Color>(color),
                minHeight: 6,
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getCategoryIcon(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('thời trang') || lower.contains('quần') || lower.contains('áo')) {
      return Icons.checkroom_rounded;
    }
    if (lower.contains('điện tử') || lower.contains('công nghệ') || lower.contains('điện thoại')) {
      return Icons.devices_other_rounded;
    }
    if (lower.contains('gia dụng') || lower.contains('nội thất')) {
      return Icons.chair_rounded;
    }
    if (lower.contains('sách') || lower.contains('học tập')) {
      return Icons.menu_book_rounded;
    }
    if (lower.contains('đồ chơi') || lower.contains('mẹ')) {
      return Icons.toys_rounded;
    }
    return Icons.category_rounded;
  }

  Color _getCategoryColor(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('thời trang')) return const Color(0xFFEC4899);
    if (lower.contains('điện tử')) return const Color(0xFF3B82F6);
    if (lower.contains('gia dụng')) return const Color(0xFFF59E0B);
    if (lower.contains('sách')) return const Color(0xFF10B981);
    return const Color(0xFF8B5CF6);
  }
}

class _BarData {
  final String label;
  final String fullLabel;
  final int value;
  final int itemCount;

  _BarData({
    required this.label,
    required this.fullLabel,
    required this.value,
    required this.itemCount,
  });
}

class _CategoryStat {
  final String category;
  final int value;
  final int count;
  final double percentage;
  final List<Map<String, dynamic>> items;

  _CategoryStat({
    required this.category,
    required this.value,
    required this.count,
    required this.percentage,
    required this.items,
  });
}

/// CustomPainter vẽ Biểu đồ Tròn Donut Chart
class _DonutChartPainter extends CustomPainter {
  final List<_CategoryStat> categoryList;
  final Color Function(String category) getCategoryColor;

  _DonutChartPainter({
    required this.categoryList,
    required this.getCategoryColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;
    const strokeWidth = 24.0;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    if (categoryList.isEmpty) {
      paint.color = const Color(0xFFE2E8F0);
      canvas.drawCircle(center, radius - strokeWidth / 2, paint);
      return;
    }

    var startAngle = -math.pi / 2;

    for (final cat in categoryList) {
      final sweepAngle = (cat.percentage / 100) * 2 * math.pi;
      if (sweepAngle <= 0) continue;

      paint.color = getCategoryColor(cat.category);
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius - strokeWidth / 2),
        startAngle,
        sweepAngle - 0.04, // Khe hở nhỏ tinh tế giữa các lát cắt
        false,
        paint,
      );

      startAngle += sweepAngle;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) {
    return oldDelegate.categoryList != categoryList;
  }
}
