import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';
import 'package:flutter_application_1/services/calendar_api_service.dart';
import 'package:flutter_application_1/services/calendar_refresh_notifier.dart';
import 'package:flutter_application_1/services/calendar_storage_service.dart';
import 'package:flutter_application_1/services/post_api_service.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, this.onBack});
  final VoidCallback? onBack;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  DateTime _visibleMonth = DateTime.now();
  Map<int, List<Map<String, dynamic>>> _postsByDay = {};
  int _monthExpense = 0; // Đã Lan Tỏa (Màu Hồng)
  int _monthIncome = 0;  // Đã Nhận (Màu Xanh Lá)
  bool _isLoading = false;
  String _activeFilter = 'all'; // 'all', 'expense', 'income'

  final CalendarStorageService _storageService = CalendarStorageService();
  final AuthSessionService _sessionService = AuthSessionService();
  final CalendarApiService _apiService = CalendarApiService();
  late final VoidCallback _refreshListener;

  @override
  void initState() {
    super.initState();
    _refreshListener = () {
      if (mounted) {
        _loadMonthData();
      }
    };
    calendarRefreshNotifier.addListener(_refreshListener);
    _loadMonthData();
  }

  @override
  void dispose() {
    calendarRefreshNotifier.removeListener(_refreshListener);
    super.dispose();
  }

  Future<void> _loadMonthData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    final prefs = await SharedPreferences.getInstance();
    final storageKey = await _storageService.currentCalendarKey();

    // 1. Đọc dữ liệu từ local cache trước để hiển thị tức thì
    final Map<int, List<Map<String, dynamic>>> byDay = {};
    int expense = 0;
    int income = 0;

    final rawLocal = prefs.getString(storageKey);
    if (rawLocal != null && rawLocal.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawLocal);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              final post = Map<String, dynamic>.from(item);
              final dt = _resolvePostDate(post);
              if (dt != null && dt.year == _visibleMonth.year && dt.month == _visibleMonth.month) {
                byDay.putIfAbsent(dt.day, () => []).add(post);
                final amount = _parseAmount(post['amount']);
                if (post['isExpense'] == true) {
                  expense += amount;
                } else {
                  income += amount;
                }
              }
            }
          }
        }
      } catch (_) {}
    }

    // Cập nhật ngay dữ liệu từ cache local
    if (mounted) {
      setState(() {
        _postsByDay = byDay;
        _monthExpense = expense;
        _monthIncome = income;
      });
    }

    // 2. Tải dữ liệu chính xác mới nhất từ Backend
    try {
      final token = await _sessionService.getToken();
      if (token != null && token.trim().isNotEmpty) {
        final remote = await _apiService.getMonth(
          token: token,
          month: _visibleMonth,
        );

        if (remote.success && remote.data != null) {
          final server = Map<String, dynamic>.from(remote.data!);
          final entries = (server['entries'] is List) ? List.from(server['entries']) : [];

          final Map<int, List<Map<String, dynamic>>> serverByDay = {};
          int serverExpense = 0;
          int serverIncome = 0;

          for (final e in entries) {
            if (e is Map) {
              final post = Map<String, dynamic>.from(e);
              final dt = _resolvePostDate(post);
              if (dt != null && dt.year == _visibleMonth.year && dt.month == _visibleMonth.month) {
                serverByDay.putIfAbsent(dt.day, () => []).add(post);
                final amount = _parseAmount(post['amount']);
                if (post['isExpense'] == true) {
                  serverExpense += amount;
                } else {
                  serverIncome += amount;
                }
              }
            }
          }

          if (mounted) {
            setState(() {
              _postsByDay = serverByDay;
              _monthExpense = server['monthExpense'] != null
                  ? _parseAmount(server['monthExpense'])
                  : serverExpense;
              _monthIncome = server['monthIncome'] != null
                  ? _parseAmount(server['monthIncome'])
                  : serverIncome;
            });
          }
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  int _parseAmount(dynamic raw) {
    if (raw is int) return raw;
    if (raw is double) return raw.toInt();
    if (raw == null) return 0;
    return int.tryParse(raw.toString()) ?? 0;
  }

  DateTime? _resolvePostDate(Map<String, dynamic> map) {
    final rawDate = map['date'] ?? map['completed_at'] ?? map['localDateTime'] ?? map['created_at'];
    if (rawDate != null && rawDate.toString().trim().isNotEmpty) {
      final parsed = DateTime.tryParse(rawDate.toString().trim());
      if (parsed != null) {
        final local = parsed.toLocal();
        return DateTime(local.year, local.month, local.day);
      }
    }

    final dateKey = map['dateKey']?.toString().trim() ?? map['date_key']?.toString().trim();
    if (dateKey != null && dateKey.isNotEmpty) {
      final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(dateKey);
      if (m != null) {
        return DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
      }
    }
    return null;
  }

  String _formatPostTime(dynamic raw) {
    if (raw == null) return '';
    DateTime? dt;
    try {
      dt = DateTime.tryParse(raw.toString());
    } catch (_) {}
    if (dt == null) return '';
    final local = dt.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    return '$hour:$minute - $day/$month/${local.year}';
  }

  String _formatCompact(int value) {
    final negative = value < 0;
    final absValue = value.abs();
    if (absValue >= 1000000000) {
      final doubleVal = absValue / 1000000000;
      final formatted = (absValue % 1000000000 == 0) ? doubleVal.toStringAsFixed(0) : doubleVal.toStringAsFixed(1);
      return '${negative ? '-' : ''}${formatted}T';
    }
    if (absValue >= 1000000) {
      final doubleVal = absValue / 1000000;
      final formatted = (absValue % 1000000 == 0) ? doubleVal.toStringAsFixed(0) : doubleVal.toStringAsFixed(1);
      return '${negative ? '-' : ''}${formatted}tr';
    }
    return '${_formatVnd(value)}đ';
  }

  String _formatVnd(int amount) {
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
    return buffer.toString().split('').reversed.join();
  }

  ImageProvider? _getPostImageProvider(Map<String, dynamic> post) {
    // Luôn ưu tiên hiển thị ảnh gốc đăng bài của người cho để lịch luôn đẹp, rõ nét và chuẩn xác
    final rawPath = post['item_image_url'] ?? post['imageUrl'] ?? post['imagePath'] ?? post['image_url'] ?? post['proof_image_url'];
    if (rawPath == null) return null;
    final path = rawPath.toString().trim();
    if (path.isEmpty) return null;

    if (path.startsWith('http://') || path.startsWith('https://')) {
      return NetworkImage(path);
    }
    if (path.startsWith('/uploads/') || path.startsWith('uploads/')) {
      return NetworkImage(PostApiService.resolveMediaUrl(path));
    }

    try {
      final file = File(path);
      if (file.existsSync()) {
        return FileImage(file);
      }
    } catch (_) {}

    return NetworkImage(PostApiService.resolveMediaUrl(path));
  }

  void _prevMonth() {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month - 1, 1);
    });
    _loadMonthData();
  }

  void _nextMonth() {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + 1, 1);
    });
    _loadMonthData();
  }

  int _daysInMonth(DateTime m) => DateTime(m.year, m.month + 1, 0).day;
  int _firstWeekday(DateTime m) => DateTime(m.year, m.month, 1).weekday; // 1 = Thứ 2

  void _openDayPreview(BuildContext context, int dayIndex, List<Map<String, dynamic>> posts) {
    if (posts.isEmpty) return;

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'CloseMemoryCard',
      barrierColor: Colors.black.withOpacity(0.65),
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (dialogContext, anim1, anim2) {
        return const SizedBox.shrink();
      },
      transitionBuilder: (dialogContext, anim, secondaryAnim, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 8.0 * anim.value,
            sigmaY: 8.0 * anim.value,
          ),
          child: FadeTransition(
            opacity: anim,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.88, end: 1.0).animate(curved),
              child: _DayMemoryDialog(
                dayIndex: dayIndex,
                visibleMonth: _visibleMonth,
                posts: posts,
                getImageProvider: _getPostImageProvider,
                formatCompact: _formatCompact,
                formatPostTime: _formatPostTime,
                parseAmount: _parseAmount,
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final monthLabel = 'Tháng ${_visibleMonth.month} ${_visibleMonth.year}';
    final daysCount = _daysInMonth(_visibleMonth);
    final firstWeekday = _firstWeekday(_visibleMonth);

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'Lịch kỷ niệm sẻ chia',
          style: GoogleFonts.beVietnamPro(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.black87),
        ),
        automaticallyImplyLeading: false,
        actions: [
          if (widget.onBack != null)
            IconButton(
              icon: const Icon(Icons.arrow_forward_ios_rounded, color: Colors.black87),
              onPressed: widget.onBack,
            ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),

              // Chuyển tháng Trước / Sau
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    onPressed: _prevMonth,
                    icon: const Icon(Icons.chevron_left_rounded, color: Colors.black87, size: 28),
                  ),
                  Text(
                    monthLabel,
                    style: GoogleFonts.beVietnamPro(color: Colors.black87, fontSize: 16.5, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    onPressed: _nextMonth,
                    icon: const Icon(Icons.chevron_right_rounded, color: Colors.black87, size: 28),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              // Bảng Thống kê 2 thẻ có chức năng lọc: Đã Lan Tỏa (Hồng) & Đã Nhận (Xanh)
              Builder(
                builder: (context) {
                  final isExpenseActive = _activeFilter == 'expense';
                  final isIncomeActive = _activeFilter == 'income';

                  return Column(
                    children: [
                      Row(
                        children: [
                          // Thẻ Đã Lan Tỏa
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _activeFilter = isExpenseActive ? 'all' : 'expense';
                                });
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isExpenseActive ? const Color(0xFFFDF2F8) : Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isExpenseActive ? const Color(0xFFEC4899) : Colors.grey.shade200,
                                    width: isExpenseActive ? 2 : 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: isExpenseActive
                                          ? const Color(0xFFEC4899).withValues(alpha: 0.22)
                                          : Colors.black.withValues(alpha: 0.02),
                                      blurRadius: isExpenseActive ? 8 : 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Opacity(
                                  opacity: isIncomeActive ? 0.45 : 1.0,
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 38,
                                        height: 38,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFFFDF2F8),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Center(
                                          child: Icon(Icons.volunteer_activism_rounded, color: Color(0xFFEC4899), size: 20),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    'Đã Lan Tỏa',
                                                    style: GoogleFonts.beVietnamPro(color: Colors.grey.shade700, fontSize: 11.5, fontWeight: FontWeight.w600),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                if (isExpenseActive) ...[
                                                  const SizedBox(width: 4),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFEC4899),
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: const Text('Lọc', style: TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.bold)),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '-${_formatCompact(_monthExpense)}',
                                              style: GoogleFonts.beVietnamPro(color: const Color(0xFFEC4899), fontSize: 14.5, fontWeight: FontWeight.bold),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),

                          // Thẻ Đã Nhận
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _activeFilter = isIncomeActive ? 'all' : 'income';
                                });
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isIncomeActive ? const Color(0xFFF0FDF4) : Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isIncomeActive ? const Color(0xFF16A34A) : Colors.grey.shade200,
                                    width: isIncomeActive ? 2 : 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: isIncomeActive
                                          ? const Color(0xFF16A34A).withValues(alpha: 0.22)
                                          : Colors.black.withValues(alpha: 0.02),
                                      blurRadius: isIncomeActive ? 8 : 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Opacity(
                                  opacity: isExpenseActive ? 0.45 : 1.0,
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 38,
                                        height: 38,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFFF0FDF4),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Center(
                                          child: Icon(Icons.redeem_rounded, color: Color(0xFF16A34A), size: 20),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    'Đã Nhận',
                                                    style: GoogleFonts.beVietnamPro(color: Colors.grey.shade700, fontSize: 11.5, fontWeight: FontWeight.w600),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                if (isIncomeActive) ...[
                                                  const SizedBox(width: 4),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFF16A34A),
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: const Text('Lọc', style: TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.bold)),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '+${_formatCompact(_monthIncome)}',
                                              style: GoogleFonts.beVietnamPro(color: const Color(0xFF16A34A), fontSize: 14.5, fontWeight: FontWeight.bold),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                      // Thanh thông báo trạng thái lọc (nếu đang bật lọc)
                      if (_activeFilter != 'all') ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(
                              Icons.filter_alt_rounded,
                              size: 14,
                              color: isExpenseActive ? const Color(0xFFEC4899) : const Color(0xFF16A34A),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isExpenseActive
                                  ? 'Đang lọc ngày ĐÃ LAN TỎA'
                                  : 'Đang lọc ngày ĐÃ NHẬN',
                              style: GoogleFonts.beVietnamPro(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: isExpenseActive ? const Color(0xFFEC4899) : const Color(0xFF16A34A),
                              ),
                            ),
                            const Spacer(),
                            GestureDetector(
                              onTap: () => setState(() => _activeFilter = 'all'),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.grey.shade200,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Hiện tất cả',
                                  style: GoogleFonts.beVietnamPro(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.grey.shade700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  );
                },
              ),

              const SizedBox(height: 14),

              // Thứ trong tuần (T2 -> CN)
              Row(
                children: ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'].map((w) {
                  return Expanded(
                    child: Center(
                      child: Text(
                        w,
                        style: GoogleFonts.beVietnamPro(
                          color: (w == 'CN' || w == 'T7') ? const Color(0xFF0F766E) : Colors.grey.shade600,
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),

              const SizedBox(height: 10),

              // Lưới ngày trong tháng (áp dụng bộ lọc chính xác theo ngày)
              Expanded(
                child: _isLoading && _postsByDay.isEmpty
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFF0F766E)))
                    : GridView.builder(
                        physics: const BouncingScrollPhysics(),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 7,
                          crossAxisSpacing: 6,
                          mainAxisSpacing: 6,
                          childAspectRatio: 0.92,
                        ),
                        itemCount: (firstWeekday - 1) + daysCount,
                        itemBuilder: (context, index) {
                          if (index < firstWeekday - 1) {
                            return const SizedBox.shrink();
                          }
                          final dayIndex = index - (firstWeekday - 1) + 1;
                          final allPosts = _postsByDay[dayIndex] ?? [];

                          // Lọc bài đăng của ngày theo bộ lọc hiện tại
                          final posts = allPosts.where((p) {
                            if (_activeFilter == 'expense') return p['isExpense'] == true;
                            if (_activeFilter == 'income') return p['isExpense'] != true;
                            return true;
                          }).toList();

                          final hasPosts = posts.isNotEmpty;
                          final firstPost = hasPosts ? posts.first : null;
                          final imgProvider = firstPost != null ? _getPostImageProvider(firstPost) : null;
                          final cellBorderColor = _activeFilter == 'expense'
                              ? const Color(0xFFEC4899)
                              : (_activeFilter == 'income' ? const Color(0xFF16A34A) : const Color(0xFF0F766E));

                          return GestureDetector(
                            onTap: hasPosts ? () => _openDayPreview(context, dayIndex, posts) : null,
                            child: Container(
                              decoration: BoxDecoration(
                                color: hasPosts ? Colors.grey.shade900 : Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: hasPosts ? cellBorderColor : Colors.grey.shade200,
                                  width: hasPosts ? 1.5 : 1,
                                ),
                                boxShadow: hasPosts
                                    ? [
                                        BoxShadow(
                                          color: cellBorderColor.withValues(alpha: 0.18),
                                          blurRadius: 4,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  if (imgProvider != null)
                                    Positioned.fill(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(10.5),
                                        child: Image(
                                          image: imgProvider,
                                          fit: BoxFit.cover,
                                          color: Colors.black.withValues(alpha: 0.35),
                                          colorBlendMode: BlendMode.darken,
                                          errorBuilder: (context, error, stackTrace) => Container(
                                            color: Colors.grey.shade800,
                                          ),
                                        ),
                                      ),
                                    ),
                                  Text(
                                    '$dayIndex',
                                    style: GoogleFonts.beVietnamPro(
                                      color: hasPosts ? Colors.white : Colors.black87,
                                      fontSize: 14.5,
                                      fontWeight: hasPosts ? FontWeight.bold : FontWeight.w500,
                                      shadows: hasPosts
                                          ? const [Shadow(color: Colors.black87, blurRadius: 4, offset: Offset(0, 1))]
                                          : null,
                                    ),
                                  ),
                                  if (posts.length > 1)
                                    Positioned(
                                      right: 4,
                                      top: 4,
                                      child: Container(
                                        padding: const EdgeInsets.all(3),
                                        decoration: BoxDecoration(
                                          color: cellBorderColor,
                                          shape: BoxShape.circle,
                                        ),
                                        constraints: const BoxConstraints(minWidth: 14, minHeight: 14),
                                        child: Text(
                                          '${posts.length}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 8.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayMemoryDialog extends StatefulWidget {
  final int dayIndex;
  final DateTime visibleMonth;
  final List<Map<String, dynamic>> posts;
  final ImageProvider? Function(Map<String, dynamic>) getImageProvider;
  final String Function(int) formatCompact;
  final String Function(dynamic) formatPostTime;
  final int Function(dynamic) parseAmount;

  const _DayMemoryDialog({
    required this.dayIndex,
    required this.visibleMonth,
    required this.posts,
    required this.getImageProvider,
    required this.formatCompact,
    required this.formatPostTime,
    required this.parseAmount,
  });

  @override
  State<_DayMemoryDialog> createState() => _DayMemoryDialogState();
}

class _DayMemoryDialogState extends State<_DayMemoryDialog> {
  late final PageController _pageController;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Widget _buildMemoryCard(Map<String, dynamic> post) {
    final isExpense = post['isExpense'] == true;
    final amount = widget.parseAmount(post['amount']);
    final title = post['title'] ?? post['item_title'] ?? 'Món quà sẻ chia';
    final rawNote = (post['note'] ?? '').toString().trim();
    final timeStr = widget.formatPostTime(post['date'] ?? post['completed_at'] ?? post['localDateTime']);

    // Xác định tên đối tác người tặng / người nhận chuẩn xác
    String partnerName = (post['partner'] ?? post['partnerName'] ?? post['partner_name'] ?? (isExpense ? post['receiverName'] : post['giverName']) ?? '').toString().trim();
    if (partnerName.isEmpty) {
      if (rawNote.contains('Đã nhận từ ')) {
        partnerName = rawNote.replaceAll('Đã nhận từ ', '').trim();
      } else if (rawNote.contains('Đã tặng cho ')) {
        partnerName = rawNote.replaceAll('Đã tặng cho ', '').trim();
      }
    }

    final isDefaultNote = rawNote.isEmpty ||
        rawNote == 'Đã nhận từ $partnerName' ||
        rawNote == 'Đã tặng cho $partnerName' ||
        rawNote == 'Đã nhận từ: $partnerName' ||
        rawNote == 'Đã tặng cho: $partnerName';
    final note = isDefaultNote ? '' : rawNote;

    final imgProvider = widget.getImageProvider(post);

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Ảnh kỷ niệm to rõ, nổi bật với bo góc lớn
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Stack(
                children: [
                  Container(
                    width: double.infinity,
                    height: 290,
                    color: Colors.grey.shade100,
                    child: imgProvider != null
                        ? Image(
                            image: imgProvider,
                            width: double.infinity,
                            height: 290,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) => Container(
                              height: 290,
                              color: Colors.grey.shade200,
                              child: const Center(
                                child: Icon(Icons.image_not_supported_rounded, color: Colors.grey, size: 40),
                              ),
                            ),
                          )
                        : Container(
                            height: 290,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  const Color(0xFF0F766E).withValues(alpha: 0.15),
                                  const Color(0xFF0F766E).withValues(alpha: 0.05),
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                            ),
                            child: const Center(
                              child: Icon(Icons.card_giftcard_rounded, color: Color(0xFF0F766E), size: 56),
                            ),
                          ),
                  ),

                  // Huy hiệu giá trị sẻ chia gradient lớn & nổi bật
                  Positioned(
                    top: 14,
                    left: 14,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7.5),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isExpense
                              ? [const Color(0xFFF43F5E), const Color(0xFFE11D48)]
                              : [const Color(0xFF10B981), const Color(0xFF059669)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: (isExpense ? const Color(0xFFF43F5E) : const Color(0xFF10B981)).withValues(alpha: 0.35),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isExpense ? Icons.volunteer_activism_rounded : Icons.redeem_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${isExpense ? 'Đã lan tỏa' : 'Đã nhận'} ${isExpense ? '-' : '+'}${widget.formatCompact(amount)}',
                            style: GoogleFonts.beVietnamPro(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            // Tên món đồ to rõ, ấn tượng
            Text(
              title,
              style: GoogleFonts.beVietnamPro(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF1E293B),
                letterSpacing: -0.3,
                height: 1.25,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),

            const SizedBox(height: 12),

            // Thông tin Người tặng / Người nhận
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: isExpense
                          ? const Color(0xFFEC4899).withValues(alpha: 0.12)
                          : const Color(0xFF0F766E).withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Icon(
                        isExpense ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                        color: isExpense ? const Color(0xFFEC4899) : const Color(0xFF0F766E),
                        size: 18,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: RichText(
                      text: TextSpan(
                        style: GoogleFonts.beVietnamPro(fontSize: 14, color: Colors.grey.shade700),
                        children: [
                          TextSpan(text: isExpense ? 'Đã tặng cho: ' : 'Đã nhận từ: '),
                          TextSpan(
                            text: partnerName.isNotEmpty ? partnerName : (isExpense ? 'Người nhận' : 'Người tặng'),
                            style: GoogleFonts.beVietnamPro(
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0F766E),
                              fontSize: 14.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),

            // Thời gian
            if (timeStr.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  children: [
                    Icon(Icons.schedule_rounded, size: 15, color: Colors.grey.shade500),
                    const SizedBox(width: 6),
                    Text(
                      timeStr,
                      style: GoogleFonts.beVietnamPro(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),

            // Lời nhắn / Ghi chú (nếu có)
            if (note.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.format_quote_rounded, size: 20, color: Colors.grey.shade500),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        note,
                        style: GoogleFonts.beVietnamPro(
                          fontSize: 13,
                          fontStyle: FontStyle.italic,
                          color: const Color(0xFF334155),
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final posts = widget.posts;
    final isMulti = posts.length > 1;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 450,
            maxHeight: MediaQuery.of(context).size.height * 0.9,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 36,
                  offset: const Offset(0, 16),
                ),
                BoxShadow(
                  color: const Color(0xFF0F766E).withValues(alpha: 0.08),
                  blurRadius: 20,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(28),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Top Header Bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 16, 14),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F766E).withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.auto_awesome_rounded,
                            color: Color(0xFF0F766E),
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'KỶ NIỆM SẺ CHIA',
                                style: GoogleFonts.beVietnamPro(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF0F766E),
                                  letterSpacing: 0.7,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Ngày ${widget.dayIndex} tháng ${widget.visibleMonth.month}, ${widget.visibleMonth.year}',
                                style: GoogleFonts.beVietnamPro(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF1E293B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isMulti)
                          Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${_currentIndex + 1}/${posts.length}',
                              style: GoogleFonts.beVietnamPro(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.close_rounded, size: 20, color: Colors.black87),
                          ),
                          splashRadius: 22,
                          tooltip: 'Đóng',
                        ),
                      ],
                    ),
                  ),

                  const Divider(height: 1, thickness: 1, color: Color(0xFFF1F5F9)),
                  const SizedBox(height: 14),

                  // Content
                  Flexible(
                    child: isMulti
                        ? PageView.builder(
                            controller: _pageController,
                            itemCount: posts.length,
                            onPageChanged: (i) => setState(() => _currentIndex = i),
                            itemBuilder: (ctx, idx) => _buildMemoryCard(posts[idx]),
                          )
                        : _buildMemoryCard(posts.first),
                  ),

                  // Dots indicator if multiple
                  if (isMulti) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(posts.length, (idx) {
                          final active = idx == _currentIndex;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: active ? 20 : 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: active ? const Color(0xFF0F766E) : Colors.grey.shade300,
                              borderRadius: BorderRadius.circular(3.5),
                            ),
                          );
                        }),
                      ),
                    ),
                  ],

                  // Footer hint
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14, top: 4),
                    child: Text(
                      'Chạm ra ngoài để đóng',
                      style: GoogleFonts.beVietnamPro(
                        fontSize: 12,
                        color: Colors.grey.shade400,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
