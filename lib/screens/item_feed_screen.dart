import 'package:flutter/material.dart';
import 'package:flutter_application_1/services/post_api_service.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';
import 'package:flutter_application_1/services/notification_api_service.dart';
import 'package:flutter_application_1/screens/ai_search_screen.dart';
import 'package:flutter_application_1/screens/item_detail_screen.dart';
import 'package:flutter_application_1/screens/location_picker_screen.dart';
import 'package:flutter_application_1/screens/notification_screen.dart';
import 'package:flutter_application_1/services/location_service.dart';
import 'package:flutter_application_1/utils/location_coordinates.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:flutter_application_1/widgets/app_toast.dart';
import 'package:google_fonts/google_fonts.dart';

class ItemFeedScreen extends StatefulWidget {
  final int? currentUserId;
  const ItemFeedScreen({super.key, this.currentUserId});

  @override
  State<ItemFeedScreen> createState() => _ItemFeedScreenState();
}

class _ItemFeedScreenState extends State<ItemFeedScreen> {
  List<dynamic> _items = [];
  bool _isLoading = true;
  String _selectedCategory = 'Tất cả';
  String _activeFilter = '🔥 Mới đăng';
  String? _userCity;
  String? _userDistrict;
  String? _userSecondaryDistrict;
  int _unreadNotifCount = 0;
  bool _isLocationChecking = false;

  @override
  void initState() {
    super.initState();
    _fetchItems();
    _initLocation();
    _loadUnreadNotifications();
  }

  Future<void> _loadUnreadNotifications() async {
    try {
      final res = await NotificationApiService.getUnreadCount();
      if (res.success && res.data != null && mounted) {
        setState(() {
          _unreadNotifCount = res.data!;
        });
      }
    } catch (_) {}
  }

  Future<void> _initLocation() async {
    if (_isLocationChecking) return;
    _isLocationChecking = true;

    // 1. Đọc vị trí đã lưu trước đó nếu có
    final saved = await LocationService.getSavedLocation();
    if (saved != null && mounted) {
      setState(() {
        _userCity = saved['city'];
        _userDistrict = saved['primaryDistrict'] ?? saved['district'];
        _userSecondaryDistrict = saved['secondaryDistrict'];
      });
      return;
    }

    // 2. Nếu chưa lưu vị trí, tự động kích hoạt popup GPS gốc của Android
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final detected = await LocationService.detectCurrentLocation();
      if (detected != null && mounted) {
        setState(() {
          _userCity = detected['city'];
          _userDistrict = detected['district'];
          _activeFilter = '📍 ${detected['city']}';
        });
        AppToast.showSuccess(context, 'Đã nhận diện: ${detected['locationString']}');
      } else if (mounted && _userCity == null) {
        // Nếu người dùng bấm [ KHÔNG ] hoặc tắt GPS -> Lập tức chuyển sang Bản đồ chọn thủ công
        _openLocationPicker(isMandatory: false);
      }
    });
  }

  Future<void> _openLocationPicker({bool isMandatory = false}) async {
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (context) => LocationPickerScreen(
          isMandatory: isMandatory,
          initialCity: _userCity,
          initialDistrict: _userDistrict,
          initialSecondaryDistrict: _userSecondaryDistrict,
        ),
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _userCity = result['city'];
        _userDistrict = result['primaryDistrict'] ?? result['district'];
        _userSecondaryDistrict = result['secondaryDistrict'];
      });
      _fetchItems();
    }
  }

  Future<void> _fetchItems() async {
    final token = await AuthSessionService().getToken();
    if (token == null || token.isEmpty) return;

    try {
      final result = await PostApiService().getPosts(token: token, limit: 20);
      if (mounted) {
        if (result.success) {
          setState(() {
            _items = result.data?['data'] ?? [];
            _isLoading = false;
          });
        } else {
          setState(() {
            _isLoading = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.message)));
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  String _formatTimeAgo(dynamic rawDate) {
    if (rawDate == null) return '';
    DateTime? dt;
    try {
      if (rawDate is DateTime) {
        dt = rawDate;
      } else {
        dt = DateTime.tryParse(rawDate.toString());
      }
    } catch (_) {
      return '';
    }
    if (dt == null) return '';

    final now = DateTime.now();
    final difference = now.difference(dt.isUtc ? dt.toLocal() : dt);

    if (difference.inSeconds < 60) {
      return 'Vừa xong';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}p trước';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h trước';
    } else if (difference.inDays < 7) {
      return '${difference.inDays} ngày trước';
    } else {
      return '${dt.day}/${dt.month}';
    }
  }

  ({String label, Color bg, Color textColor}) _formatConditionBadge(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return (label: 'Mới 85%', bg: const Color(0xFFEFF6FF), textColor: const Color(0xFF1D4ED8));
    }
    String s = raw.trim();
    // Thay thế các nhãn cũ chung chung "Đã qua sử dụng" bằng % thực tế
    if (s.toLowerCase() == 'đã qua sử dụng' || s.toLowerCase() == 'đã sử dụng') {
      return (label: 'Mới 85%', bg: const Color(0xFFEFF6FF), textColor: const Color(0xFF1D4ED8));
    }
    if (s.toLowerCase().contains('đã qua sử dụng - tốt') || s.toLowerCase().contains('đã sử dụng - tốt') || s.toLowerCase() == 'tốt') {
      return (label: '✨ Mới 90% (Rất tốt)', bg: const Color(0xFFE6F4EA), textColor: const Color(0xFF137333));
    }
    
    // Gọt bỏ tiền tố "Đã qua sử dụng - " nếu có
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

  List<dynamic> _getFilteredItems() {
    List<dynamic> list;
    if (_selectedCategory == 'Tất cả') {
      list = List.from(_items);
    } else {
      final sel = _selectedCategory.toLowerCase();
      list = _items.where((i) {
        final cat = (i['category'] ?? '').toString().toLowerCase();
        if (cat.contains(sel)) return true;
        if (sel == 'sách & học tập' && (cat.contains('sách') || cat.contains('học tập'))) return true;
        if (sel == 'đồ chơi & mẹ bé' && (cat.contains('đồ chơi') || cat.contains('mẹ bé'))) return true;
        return false;
      }).toList();
    }

    if (_activeFilter == '🔥 Mới đăng') {
      list.sort((a, b) {
        final dtA = DateTime.tryParse(a['created_at']?.toString() ?? a['createdAt']?.toString() ?? '');
        final dtB = DateTime.tryParse(b['created_at']?.toString() ?? b['createdAt']?.toString() ?? '');
        if (dtA != null && dtB != null) {
          return dtB.compareTo(dtA);
        }
        final idA = int.tryParse(a['id']?.toString() ?? '') ?? 0;
        final idB = int.tryParse(b['id']?.toString() ?? '') ?? 0;
        return idB.compareTo(idA);
      });
    } else if (_activeFilter == '📍 Cùng khu vực') {
      if (_userCity != null && _userCity!.isNotEmpty) {
        final userCoord = LocationCoordinates.getCoordinates(_userCity!, _userDistrict);
        final List<Map<String, dynamic>> nearList = [];

        for (final item in list) {
          final loc = (item['location'] ?? '').toString();
          if (loc.isEmpty) continue;

          final parts = loc.split(',');
          final itemDistrict = parts.isNotEmpty ? parts[0].trim() : loc.trim();
          final itemCity = parts.length > 1 ? parts[1].trim() : _userCity!;

          final itemCoord = LocationCoordinates.getCoordinates(itemCity, itemDistrict);
          final meter = const Distance().as(LengthUnit.Meter, userCoord, itemCoord);

          // Giới hạn khoảng cách dưới 2km (<= 2000m)
          if (meter <= 2000) {
            nearList.add({
              'item': item,
              'meter': meter,
            });
          }
        }

        // Sắp xếp theo khoảng cách từ gần nhất đến xa nhất trong bán kính 2km
        nearList.sort((a, b) => (a['meter'] as num).compareTo(b['meter'] as num));
        list = nearList.map((e) => e['item']).toList();
      }
    } else if (_activeFilter == '✨ Tình trạng tốt') {
      // Lọc các món đồ có tình trạng tốt (Mới, 90%, 95%, 100%, Tốt, Còn mới)
      list = list.where((i) {
        final condition = (i['condition_state'] ?? '').toString().toLowerCase();
        return condition.contains('mới') ||
            condition.contains('tốt') ||
            condition.contains('90%') ||
            condition.contains('95%') ||
            condition.contains('100%') ||
            condition.contains('còn');
      }).toList();
    }

    return list;
  }

  @override
  Widget build(BuildContext context) {
    final filteredItems = _getFilteredItems();

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FA), // Nền sáng nhẹ phong cách sàn thương mại
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _fetchItems,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                _buildBanner(),
                _buildCategories(),
                _buildFilterChips(),
                _buildSectionHeader(filteredItems.length),
                _buildGridItemList(filteredItems),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16.0, 10.0, 16.0, 8.0),
      child: Row(
        children: [
          // Thanh tìm kiếm AI
          Expanded(
            child: GestureDetector(
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const AISearchScreen()),
                );
                if (mounted) _fetchItems();
              },
              child: Container(
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24.0),
                  border: Border.all(color: Colors.grey.shade200),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 16),
                    Icon(Icons.search_rounded, color: Colors.grey.shade500, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Tìm kiếm bằng AI...',
                        style: GoogleFonts.beVietnamPro(color: Colors.grey.shade400, fontSize: 14.5),
                      ),
                    ),
                    Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0F766E), Color(0xFF0D9488)],
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'AI',
                        style: GoogleFonts.outfit(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    )
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Nút thông báo chuông
          GestureDetector(
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => NotificationScreen(currentUserId: widget.currentUserId),
                ),
              );
              _loadUnreadNotifications();
            },
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.grey.shade200),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Icon(Icons.notifications_outlined, size: 24, color: Colors.black87),
                  if (_unreadNotifCount > 0)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 16,
                          minHeight: 16,
                        ),
                        child: Text(
                          _unreadNotifCount > 99 ? '99+' : '$_unreadNotifCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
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

  Widget _buildBanner() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16.0),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0F766E), // Teal đậm
            Color(0xFF065F46), // Emerald đậm
            Color(0xFF042F2E), // Deep Forest Green
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20.0),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF065F46).withValues(alpha: 0.32),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20.0),
        child: Stack(
          children: [
            // Họa tiết vòng tròn 3D mờ trang trí phía sau
            Positioned(
              right: -25,
              top: -25,
              child: Container(
                width: 130,
                height: 130,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
            ),
            Positioned(
              right: 65,
              bottom: -40,
              child: Container(
                width: 95,
                height: 95,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.05),
                ),
              ),
            ),
            // Nội dung chính của banner
            Padding(
              padding: const EdgeInsets.all(18.0),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.eco_rounded, color: Color(0xFF6EE7B7), size: 12),
                              const SizedBox(width: 4),
                              Text(
                                'CỘNG ĐỒNG SỐNG XANH',
                                style: GoogleFonts.beVietnamPro(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Cho đi đồ cũ\nLan tỏa yêu thương',
                          style: GoogleFonts.beVietnamPro(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 12),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _activeFilter = '🔥 Mới đăng';
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black12,
                                  blurRadius: 6,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Khám phá ngay',
                                  style: GoogleFonts.beVietnamPro(
                                    color: const Color(0xFF065F46),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 14,
                                  color: Color(0xFF065F46),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Icon chiếc lá 3D phát sáng nhẹ
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.12),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.25), width: 1.5),
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.eco_rounded,
                        color: Colors.white,
                        size: 46,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategories() {
    final categories = [
      {'icon': Icons.grid_view_rounded, 'label': 'Tất cả', 'bgColor': const Color(0xFFF1F5F9), 'iconColor': const Color(0xFF0F766E)},
      {'icon': Icons.checkroom_rounded, 'label': 'Thời trang', 'bgColor': const Color(0xFFFDF2F8), 'iconColor': const Color(0xFFDB2777)},
      {'icon': Icons.devices_other_rounded, 'label': 'Điện tử', 'bgColor': const Color(0xFFEFF6FF), 'iconColor': const Color(0xFF2563EB)},
      {'icon': Icons.kitchen_rounded, 'label': 'Gia dụng', 'bgColor': const Color(0xFFF0FDF4), 'iconColor': const Color(0xFF16A34A)},
      {'icon': Icons.menu_book_rounded, 'label': 'Sách & Học tập', 'bgColor': const Color(0xFFFFFBEB), 'iconColor': const Color(0xFFD97706)},
      {'icon': Icons.chair_rounded, 'label': 'Nội thất', 'bgColor': const Color(0xFFF5F3FF), 'iconColor': const Color(0xFF7C3AED)},
      {'icon': Icons.toys_rounded, 'label': 'Đồ chơi & Mẹ bé', 'bgColor': const Color(0xFFFFF1F2), 'iconColor': const Color(0xFFE11D48)},
      {'icon': Icons.category_rounded, 'label': 'Khác', 'bgColor': const Color(0xFFF8FAFC), 'iconColor': const Color(0xFF475569)},
    ];

    return Padding(
      padding: const EdgeInsets.only(top: 18.0, bottom: 4.0),
      child: SizedBox(
        height: 94,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12.0),
          itemCount: categories.length,
          itemBuilder: (context, index) {
            final cat = categories[index];
            final label = cat['label'] as String;
            final isSelected = _selectedCategory == label;
            final bgColor = isSelected ? const Color(0xFF0F766E) : (cat['bgColor'] as Color);
            final iconColor = isSelected ? Colors.white : (cat['iconColor'] as Color);

            return GestureDetector(
              onTap: () {
                setState(() {
                  _selectedCategory = label;
                });
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7.0),
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: bgColor,
                        shape: BoxShape.circle,
                        border: isSelected ? Border.all(color: const Color(0xFF065F46), width: 2) : null,
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color: const Color(0xFF0F766E).withValues(alpha: 0.35),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ]
                            : null,
                      ),
                      child: Icon(
                        cat['icon'] as IconData,
                        color: iconColor,
                        size: 24,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      label,
                      style: GoogleFonts.beVietnamPro(
                        fontSize: 12,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                        color: isSelected ? const Color(0xFF0F766E) : Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildFilterChips() {
    final filters = ['🔥 Mới đăng', '📍 Cùng khu vực', '✨ Tình trạng tốt'];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: SizedBox(
        height: 38,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: filters.length,
          separatorBuilder: (context, index) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final filter = filters[index];
            final isActive = _activeFilter == filter;

            return GestureDetector(
              onTap: () {
                if (filter == '📍 Cùng khu vực' && _userCity == null && _userDistrict == null) {
                  _openLocationPicker(isMandatory: false);
                  return;
                }
                setState(() {
                  _activeFilter = filter;
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: isActive ? const Color(0xFF0F766E) : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isActive ? const Color(0xFF0F766E) : Colors.grey.shade300,
                  ),
                  boxShadow: isActive
                      ? [
                          BoxShadow(
                            color: const Color(0xFF0F766E).withValues(alpha: 0.25),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Center(
                  child: Text(
                    filter,
                    style: GoogleFonts.beVietnamPro(
                      color: isActive ? Colors.white : const Color(0xFF374151),
                      fontSize: 12.5,
                      fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSectionHeader(int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 12.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(Icons.explore_rounded, color: Colors.teal, size: 22),
              const SizedBox(width: 8),
              Text(
                _selectedCategory == 'Tất cả' ? 'Gợi ý cho bạn' : 'Mục: $_selectedCategory',
                style: GoogleFonts.beVietnamPro(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.teal.shade50,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: GoogleFonts.beVietnamPro(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.teal.shade800,
                  ),
                ),
              ),
            ],
          ),
          if (_selectedCategory != 'Tất cả')
            GestureDetector(
              onTap: () => setState(() => _selectedCategory = 'Tất cả'),
              child: Text(
                'Xem tất cả',
                style: GoogleFonts.beVietnamPro(color: Colors.teal, fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showItemDetail(dynamic item) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ItemDetailScreen(
          item: item,
          currentUserId: widget.currentUserId,
        ),
      ),
    );
    if (changed == true && mounted) {
      final deletedId = item is Map ? item['id'] : null;
      if (deletedId != null) {
        setState(() {
          _items.removeWhere((e) => e is Map && e['id'] == deletedId);
        });
      }
      _fetchItems();
    }
  }

  Widget _buildGridItemList(List<dynamic> items) {
    if (_isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(48.0),
          child: CircularProgressIndicator(color: Colors.teal),
        ),
      );
    }

    if (items.isEmpty) {
      String emptyMessage = _selectedCategory == 'Tất cả'
          ? 'Chưa có sản phẩm nào được đăng.'
          : 'Chưa có món đồ nào thuộc mục "$_selectedCategory".';

      if (_activeFilter == '📍 Cùng khu vực') {
        emptyMessage = 'Chưa có món đồ nào ở cùng khu vực của bạn.\nHãy thử xem tab "🔥 Mới đăng" nhé!';
      } else if (_activeFilter == '✨ Tình trạng tốt') {
        emptyMessage = 'Chưa có món đồ nào đạt tình trạng tốt trong danh mục này.';
      }

      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 48.0, horizontal: 24.0),
          child: Column(
            children: [
              Icon(Icons.inventory_2_outlined, size: 56, color: Colors.grey.shade400),
              const SizedBox(height: 12),
              Text(
                emptyMessage,
                textAlign: TextAlign.center,
                style: GoogleFonts.beVietnamPro(color: Colors.grey.shade600, fontSize: 14, height: 1.4),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14.0),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: items.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          childAspectRatio: 0.68,
          crossAxisSpacing: 10,
          mainAxisSpacing: 12,
        ),
        itemBuilder: (context, index) {
          final item = items[index];
          return _buildGridCard(item);
        },
      ),
    );
  }

  Widget _buildGridCard(dynamic item) {
    final title = (item['title'] ?? 'Không có tiêu đề').toString().trim();
    final location = (item['location'] ?? 'Chưa cập nhật').toString().trim();
    final rawCondition = (item['condition_state'] ?? '').toString().trim();
    final conditionBadge = _formatConditionBadge(rawCondition);
    final hasDetailImg = (item['detail_image_url'] ?? '').toString().isNotEmpty;
    final rawPrice = item['ai_estimated_value'];
    final priceVal = (rawPrice != null) ? (int.tryParse(rawPrice.toString()) ?? 0) : 0;
    final hasPrice = priceVal > 0;
    final priceStr = hasPrice 
        ? '${priceVal.toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.')}đ'
        : 'Chờ thẩm định';
    final rawImageUrl = item['image_url'] ?? '';
    final imageUrl = PostApiService.resolveMediaUrl(rawImageUrl);
    final timeStr = _formatTimeAgo(item['created_at'] ?? item['createdAt']);
    final userName = (item['user_name'] ?? 'Người dùng').toString().trim();
    final userAvatar = PostApiService.resolveMediaUrl(item['avatar_url']);

    // Hiển thị khu vực thực tế của bài đăng (không gắn khoảng cách km ảo)
    final String displayLocation = location.isNotEmpty ? location : 'Chưa cập nhật';

    return GestureDetector(
      onTap: () => _showItemDetail(item),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12.0),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Ảnh sản phẩm nhỏ gọn, thanh thoát (Tỉ lệ 4:3 chuẩn, không méo hình)
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(11.0)),
                  child: AspectRatio(
                    aspectRatio: 1.45,
                    child: Image.network(
                      imageUrl,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      cacheWidth: 400,
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          color: Colors.grey[100],
                          child: const Icon(Icons.image_not_supported, color: Colors.grey),
                        );
                      },
                    ),
                  ),
                ),
                // Badge thông báo có 2 ảnh (nếu có)
                if (hasDetailImg)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.photo_library_rounded, color: Colors.white, size: 9),
                          const SizedBox(width: 3),
                          Text(
                            '2 ảnh',
                            style: GoogleFonts.beVietnamPro(
                              color: Colors.white,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),

            // 2. Nội dung thông tin món đồ cân đối, thanh thoát
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Tên món đồ (Vừa vặn, thanh lịch)
                    Text(
                      title,
                      style: GoogleFonts.beVietnamPro(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: const Color(0xFF111827),
                        height: 1.25,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),

                    // Tình trạng (Tag Huy hiệu Pill tinh tế với màu sắc theo % chất lượng)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2.0),
                      decoration: BoxDecoration(
                        color: conditionBadge.bg,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        conditionBadge.label,
                        style: GoogleFonts.beVietnamPro(
                          color: conditionBadge.textColor,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(height: 4),

                    // Nhãn: Giá trị ước tính
                    Text(
                      hasPrice ? 'Giá trị ước tính' : 'Thẩm định AI',
                      style: GoogleFonts.beVietnamPro(
                        fontSize: 10.0,
                        color: const Color(0xFF6B7280),
                        fontWeight: FontWeight.w400,
                      ),
                    ),

                    // Giá tiền màu Xanh lá (#1B7A43) hoặc Chờ thẩm định màu Amber
                    Text(
                      priceStr,
                      style: GoogleFonts.beVietnamPro(
                        color: hasPrice ? const Color(0xFF1B7A43) : const Color(0xFFD97706),
                        fontWeight: hasPrice ? FontWeight.w800 : FontWeight.w600,
                        fontSize: hasPrice ? 14.0 : 12.0,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const Spacer(),

                    // Avatar & Tên người đăng bài
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 9.5,
                          backgroundColor: const Color(0xFF0F766E).withValues(alpha: 0.12),
                          backgroundImage: userAvatar.isNotEmpty ? NetworkImage(userAvatar) : null,
                          child: userAvatar.isEmpty
                              ? Text(
                                  userName.isNotEmpty ? userName[0].toUpperCase() : 'U',
                                  style: GoogleFonts.beVietnamPro(
                                    color: const Color(0xFF0F766E),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            userName.isNotEmpty ? userName : 'Người dùng',
                            style: GoogleFonts.beVietnamPro(
                              color: const Color(0xFF374151),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),

                    // Vị trí khu vực (kèm km) & Thời gian ở đáy thẻ
                    Row(
                      children: [
                        const Icon(
                          Icons.place_outlined,
                          color: Color(0xFF1B7A43),
                          size: 11.5,
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Text(
                            displayLocation,
                            style: GoogleFonts.beVietnamPro(
                              color: const Color(0xFF6B7280),
                              fontSize: 10.0,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (timeStr.isNotEmpty) ...[
                          const SizedBox(width: 2),
                          Text(
                            '• $timeStr',
                            style: GoogleFonts.beVietnamPro(
                              color: const Color(0xFF9CA3AF),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
