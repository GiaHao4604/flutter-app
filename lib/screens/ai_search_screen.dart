import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_application_1/services/post_api_service.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';
import 'package:flutter_application_1/services/location_service.dart';
import 'package:flutter_application_1/utils/location_coordinates.dart';
import 'package:flutter_application_1/screens/item_detail_screen.dart';
import 'package:flutter_application_1/widgets/app_toast.dart';

class AISearchScreen extends StatefulWidget {
  final String? initialQuery;
  const AISearchScreen({super.key, this.initialQuery});

  @override
  State<AISearchScreen> createState() => _AISearchScreenState();
}

class _AISearchScreenState extends State<AISearchScreen> {
  static const String _keyRecentSearches = 'recent_search_queries_history';

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  Timer? _debounceTimer;

  bool _isLoading = false;
  bool _hasSearched = false;
  bool _isAiMode = false;
  String? _aiSummary;
  Uint8List? _visualSearchBytes;
  String? _visualSearchFileName;
  bool _visualSearchFailed = false;
  Map<String, dynamic>? _aiFilters;
  List<dynamic> _catalogItems = [];
  List<dynamic> _allItems = [];
  List<dynamic> _suggestedItems = [];
  List<String> _recentSearches = [];

  final List<String> _suggestedPrompts = [
    'Đồ làm mát phòng trọ',
    'Tài liệu học tiếng Anh',
    'Quạt giá dưới 100k',
    'Laptop học tập',
    'Bàn học sinh viên',
    'Áo ấm mùa đông',
  ];

  // Vị trí người dùng để tính khoảng cách
  String? _userCity;
  String? _userDistrict;

  // Bộ lọc nâng cao
  String _selectedCategory = 'Tất cả';
  String _selectedDistanceFilter = 'Tất cả'; // 'Tất cả', '📍 Cùng Quận', '✨ Tình trạng tốt'
  String _selectedCondition = 'Tất cả';
  String _sortBy = 'nearest'; // 'nearest', 'newest', 'price_high', 'price_low'

  // Danh mục trực quan khớp chuẩn 7 danh mục của app
  final List<({String title, IconData icon, Color bg, Color color})> _categoryCards = [
    (title: 'Thời trang', icon: Icons.checkroom_rounded, bg: Color(0xFFFDF2F8), color: Color(0xFFBE185D)),
    (title: 'Điện tử', icon: Icons.devices_rounded, bg: Color(0xFFEFF6FF), color: Color(0xFF1D4ED8)),
    (title: 'Gia dụng', icon: Icons.kitchen_rounded, bg: Color(0xFFFEF3C7), color: Color(0xFFB45309)),
    (title: 'Sách & Học tập', icon: Icons.menu_book_rounded, bg: Color(0xFFECFDF5), color: Color(0xFF047857)),
    (title: 'Nội thất', icon: Icons.chair_outlined, bg: Color(0xFFF3E8FF), color: Color(0xFF7E22CE)),
    (title: 'Đồ chơi & Mẹ bé', icon: Icons.toys_outlined, bg: Color(0xFFFFF1F2), color: Color(0xFFE11D48)),
    (title: 'Khác', icon: Icons.category_rounded, bg: Color(0xFFE0F2FE), color: Color(0xFF0369A1)),
  ];

  final List<String> _distanceOptions = [
    'Tất cả',
    '📍 Cùng Quận',
    '✨ Tình trạng tốt',
  ];

  final List<String> _categories = [
    'Tất cả',
    'Thời trang',
    'Điện tử',
    'Gia dụng',
    'Sách & Học tập',
    'Nội thất',
    'Đồ chơi & Mẹ bé',
    'Khác',
  ];

  final List<String> _conditions = [
    'Tất cả',
    '✨ Mới 100%',
    '🟢 Mới 90%',
    '🔵 Mới 80-85%',
    'Đã qua sử dụng',
  ];

  @override
  void initState() {
    super.initState();
    _loadRecentSearches();
    _loadUserLocation();
    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      _searchController.text = widget.initialQuery!;
      _performAISearch();
    } else {
      _fetchRecentItems();
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadRecentSearches() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyRecentSearches) ?? [];
    if (mounted) {
      setState(() {
        _recentSearches = list;
      });
    }
  }

  Future<void> _saveRecentSearch(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    _recentSearches.remove(clean);
    _recentSearches.insert(0, clean);
    if (_recentSearches.length > 8) {
      _recentSearches = _recentSearches.sublist(0, 8);
    }
    await prefs.setStringList(_keyRecentSearches, _recentSearches);
    if (mounted) setState(() {});
  }

  Future<void> _removeRecentSearch(String query) async {
    final prefs = await SharedPreferences.getInstance();
    _recentSearches.remove(query);
    await prefs.setStringList(_keyRecentSearches, _recentSearches);
    if (mounted) setState(() {});
  }

  Future<void> _clearAllRecentSearches() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyRecentSearches);
    if (mounted) {
      setState(() {
        _recentSearches.clear();
      });
    }
  }

  Future<void> _loadUserLocation() async {
    final loc = await LocationService.getSavedLocation();
    if (loc != null && mounted) {
      setState(() {
        _userCity = loc['city'];
        _userDistrict = loc['primaryDistrict'] ?? loc['district'];
      });
    }
  }

  String _stripVietnamese(String input) {
    const withDia = 'áàảãạăắằẳẵặâấầẩẫậéèẻẽẹêếềểễệíìỉĩịóòỏõọôốồổỗộơớờởỡợúùủũụưứừửữựýỳỷỹỵđ';
    const withoutDia = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
    var s = input.toLowerCase();
    for (int i = 0; i < withDia.length; i++) {
      s = s.replaceAll(withDia[i], withoutDia[i]);
    }
    return s;
  }

  bool _hasVietnameseDiacritics(String input) {
    return RegExp(r'[àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ]', caseSensitive: false)
        .hasMatch(input);
  }

  /// Tải danh sách đồ đang mở tặng 1 lần để phục vụ cả trang Khám phá và Tìm nhanh tức thì
  Future<void> _fetchRecentItems() async {
    setState(() => _isLoading = true);
    try {
      final token = await AuthSessionService().getToken() ?? '';
      final res = await PostApiService().getPosts(token: token, limit: 60);
      if (mounted && res.success && res.data != null) {
        final loaded = (res.data?['data'] as List?) ?? [];
        setState(() {
          _catalogItems = loaded;
          if (!_hasSearched) {
            _allItems = loaded;
          }
          _isLoading = false;
        });
      } else if (mounted) {
        setState(() => _isLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// CHẾ ĐỘ 1: Tìm kiếm thường tức thì (< 50ms) ngay khi gõ chữ — không chờ AI, chính xác tuyệt đối
  void _performInstantSearch(String rawQuery) {
    final query = rawQuery.trim();
    if (query.isEmpty) {
      setState(() {
        _hasSearched = false;
        _isAiMode = false;
        _aiSummary = null;
        _visualSearchBytes = null;
        _visualSearchFileName = null;
        _visualSearchFailed = false;
        _aiFilters = null;
        _allItems = _catalogItems;
      });
      return;
    }

    final lowerQuery = query.toLowerCase();
    final hasDia = _hasVietnameseDiacritics(lowerQuery);
    final strippedQuery = _stripVietnamese(lowerQuery);

    final matched = _catalogItems.where((item) {
      final title = (item['title'] ?? '').toString().toLowerCase();
      final category = (item['category'] ?? '').toString().toLowerCase();
      final location = (item['location'] ?? '').toString().toLowerCase();
      final combined = '$title $category $location';

      if (hasDia) {
        return combined.contains(lowerQuery);
      }
      return _stripVietnamese(combined).contains(strippedQuery);
    }).toList();

    setState(() {
      _hasSearched = true;
      _isAiMode = false;
      _isLoading = false;
      _aiSummary = null;
      _visualSearchBytes = null;
      _visualSearchFileName = null;
      _visualSearchFailed = false;
      _aiFilters = null;
      _allItems = matched;
      _suggestedItems = _selectedCategory != 'Tất cả'
          ? _catalogItems
              .where((item) => (item['category'] ?? '').toString() == _selectedCategory && !matched.any((m) => m['id'] == item['id']))
              .take(10)
              .toList()
          : [];
    });
  }

  /// CHẾ ĐỘ 2: Hỏi Trợ lý AI hiểu hoàn cảnh & đọc trực tiếp kho đồ
  Future<void> _performAISearch([String? explicitQuery]) async {
    final query = (explicitQuery ?? _searchController.text).trim();
    if (query.isEmpty) {
      _fetchRecentItems();
      return;
    }

    if (explicitQuery != null) {
      _searchController.text = explicitQuery;
    }

    _debounceTimer?.cancel();
    FocusScope.of(context).unfocus();
    _saveRecentSearch(query);

    setState(() {
      _isLoading = true;
      _hasSearched = true;
      _isAiMode = true;
      _visualSearchBytes = null;
      _visualSearchFileName = null;
      _visualSearchFailed = false;
      _aiSummary = null;
      _aiFilters = null;
    });

    try {
      final baseUrl = PostApiService.baseUrl.replaceAll('/items', '/items/ai-search');
      final response = await http
          .post(
            Uri.parse(baseUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'query': query}),
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 200 && mounted) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          setState(() {
            _aiFilters = data['filters'];
            _aiSummary = data['ai_summary']?.toString();
            _allItems = data['data'] ?? [];
            _suggestedItems = data['suggested_items'] is List ? data['suggested_items'] : [];
          });
        }
      }
    } catch (e) {
      debugPrint('[AISearch] Lỗi tìm kiếm AI: $e');
      if (mounted) {
        _performInstantSearch(query);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// CHẾ ĐỘ 3: Tìm kiếm đồ tương tự bằng Hình ảnh từ Album (Visual AI Search)
  Future<void> _pickAndVisualSearch(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 72,
      );
      if (picked == null || !mounted) return;

      final bytes = await picked.readAsBytes();
      final fileName = picked.name.isNotEmpty ? picked.name : 'visual_search.jpg';
      await _runVisualSearchRequest(bytes, fileName);
    } catch (e) {
      debugPrint('[VisualSearch Pick Error]: $e');
      if (mounted) {
        AppToast.showError(context, 'Không thể đọc ảnh từ album. Vui lòng thử ảnh khác!');
      }
    }
  }

  Future<void> _runVisualSearchRequest(Uint8List bytes, String fileName) async {
    setState(() {
      _isLoading = true;
      _hasSearched = true;
      _isAiMode = true;
      _visualSearchBytes = bytes;
      _visualSearchFileName = fileName;
      _visualSearchFailed = false;
      _aiSummary = null;
      _aiFilters = null;
      _allItems = [];
      _suggestedItems = [];
      _searchController.clear();
    });

    try {
      final result = await PostApiService().searchByImage(
        imageBytes: bytes,
        imageName: fileName,
      );

      if (!mounted) return;

      if (result.success && result.data != null) {
        final data = result.data!;
        final detected = (data['detected_item'] ?? '').toString().trim();
        setState(() {
          if (detected.isNotEmpty) {
            _searchController.text = detected;
          }
          _visualSearchFailed = false;
          _aiFilters = data['filters'] is Map<String, dynamic>
              ? data['filters'] as Map<String, dynamic>
              : null;
          _aiSummary = data['ai_summary']?.toString() ??
              (detected.isNotEmpty
                  ? 'Đã nhận diện: $detected'
                  : 'Đã hoàn tất phân tích hình ảnh.');
          _allItems = data['data'] is List ? data['data'] as List : [];
          _suggestedItems = data['suggested_items'] is List
              ? data['suggested_items'] as List
              : [];
        });
      } else {
        setState(() {
          _visualSearchFailed = true;
          _aiSummary = result.message;
          _allItems = [];
          _suggestedItems = [];
        });
        AppToast.showError(context, result.message);
      }
    } catch (e) {
      debugPrint('[VisualSearch Request Error]: $e');
      if (mounted) {
        setState(() {
          _visualSearchFailed = true;
          _aiSummary = 'Không thể phân tích hình ảnh lúc này. Bạn bấm Thử lại nhé!';
          _allItems = [];
          _suggestedItems = [];
        });
        AppToast.showError(context, 'Lỗi tìm kiếm bằng hình ảnh');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onSearchChanged(String text) {
    _debounceTimer?.cancel();
    // Gõ chữ -> Lọc tức thì (nhanh như tìm kiếm thường, không chờ AI)
    _debounceTimer = Timer(const Duration(milliseconds: 120), () {
      _performInstantSearch(text);
    });
  }

  /// Tính khoảng cách (mét) giữa người dùng và vị trí món đồ
  double? _calculateDistanceInMeters(String? itemLocation) {
    if (itemLocation == null || itemLocation.isEmpty) return null;
    final userCity = _userCity;
    final userDistrict = _userDistrict;
    if (userCity == null || userCity.isEmpty) return null;

    final userCoord = LocationCoordinates.getCoordinates(userCity, userDistrict);

    final parts = itemLocation.split(',');
    final itemDistrict = parts.isNotEmpty ? parts[0].trim() : itemLocation.trim();
    final itemCity = parts.length > 1 ? parts[1].trim() : userCity;

    final itemCoord = LocationCoordinates.getCoordinates(itemCity, itemDistrict);

    try {
      return const Distance().as(LengthUnit.Meter, userCoord, itemCoord);
    } catch (_) {
      return null;
    }
  }

  /// Áp dụng bộ lọc khoảng cách, danh mục, tình trạng và sắp xếp
  List<dynamic> _getFilteredAndSortedItems() {
    List<dynamic> list = List.from(_allItems);

    // 1. Lọc theo danh mục
    if (_selectedCategory != 'Tất cả') {
      list = list.where((item) {
        final cat = (item['category'] ?? '').toString().toLowerCase();
        return cat.contains(_selectedCategory.toLowerCase());
      }).toList();
    }

    // 2. Lọc theo tình trạng
    if (_selectedCondition != 'Tất cả') {
      list = list.where((item) {
        final cond = (item['condition_state'] ?? '').toString().toLowerCase();
        if (_selectedCondition.contains('100%')) return cond.contains('100') || cond.contains('mới');
        if (_selectedCondition.contains('90%')) return cond.contains('90') || cond.contains('rất tốt');
        if (_selectedCondition.contains('80')) return cond.contains('80') || cond.contains('85') || cond.contains('tốt');
        return true;
      }).toList();
    }

    // 3. Lọc nhanh theo khu vực / tình trạng
    if (_selectedDistanceFilter != 'Tất cả') {
      list = list.where((item) {
        if (_selectedDistanceFilter == '📍 Cùng Quận') {
          if (_userDistrict == null) return true;
          final itemLoc = (item['location'] ?? '').toString().toLowerCase();
          return itemLoc.contains(_userDistrict!.toLowerCase());
        }
        if (_selectedDistanceFilter == '✨ Tình trạng tốt') {
          final cond = (item['condition_state'] ?? '').toString().toLowerCase();
          return cond.contains('mới') ||
              cond.contains('tốt') ||
              cond.contains('95%') ||
              cond.contains('100%') ||
              cond.contains('còn');
        }
        return true;
      }).toList();
    }

    // 4. Sắp xếp danh sách
    list.sort((a, b) {
      if (_sortBy == 'nearest') {
        final distA = _calculateDistanceInMeters(a['location']) ?? 99999999;
        final distB = _calculateDistanceInMeters(b['location']) ?? 99999999;
        return distA.compareTo(distB);
      } else if (_sortBy == 'price_high') {
        final valA = (a['ai_estimated_value'] is num) ? a['ai_estimated_value'] : 0;
        final valB = (b['ai_estimated_value'] is num) ? b['ai_estimated_value'] : 0;
        return valB.compareTo(valA);
      } else if (_sortBy == 'price_low') {
        final valA = (a['ai_estimated_value'] is num) ? a['ai_estimated_value'] : 0;
        final valB = (b['ai_estimated_value'] is num) ? b['ai_estimated_value'] : 0;
        return valA.compareTo(valB);
      } else {
        // 'newest'
        final dateA = a['created_at']?.toString() ?? '';
        final dateB = b['created_at']?.toString() ?? '';
        return dateB.compareTo(dateA);
      }
    });

    return list;
  }

  @override
  Widget build(BuildContext context) {
    final isShowingDiscovery = !_hasSearched && _searchController.text.trim().isEmpty;
    final displayItems = _getFilteredAndSortedItems();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. THANH TÌM KIẾM VIÊN THUỐC HIỆN ĐẠI
            _buildSearchBar(),

            // 2. HÀNG GỢI Ý TÌM KIẾM AI (CHỈ HIỆN Ở MÀN KHÁM PHÁ, ẨN KHI ĐANG TÌM KIẾM ĐỂ KHÔNG LẠC QUẺ)
            if (isShowingDiscovery) _buildSuggestedPromptsBar(),

            // 3. NỘI DUNG CHÍNH (KHÁM PHÁ HUB HOẶC KẾT QUẢ TÌM KIẾM)
            Expanded(
              child: isShowingDiscovery
                  ? _buildDiscoveryHubView()
                  : _buildSearchResultsView(displayItems),
            ),
          ],
        ),
      ),
    );
  }

  /// 1. Thanh tìm kiếm hiện đại tích hợp nút AI & Clear
  Widget _buildSearchBar() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(25),
          border: Border.all(color: const Color(0xFF0F766E).withValues(alpha: 0.25), width: 1.2),
        ),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.black54, size: 18),
              onPressed: () => Navigator.pop(context),
            ),
            Expanded(
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                style: GoogleFonts.beVietnamPro(fontSize: 14.5, color: Colors.black87),
                decoration: InputDecoration(
                  hintText: 'Tìm nhanh hoặc hỏi AI...',
                  hintStyle: GoogleFonts.beVietnamPro(color: Colors.black45, fontSize: 13.5),
                  border: InputBorder.none,
                  isDense: true,
                ),
                onChanged: _onSearchChanged,
                onSubmitted: (val) {
                  final trimmed = val.trim();
                  if (trimmed.isEmpty) return;
                  _saveRecentSearch(trimmed);
                  _performAISearch(trimmed);
                },
              ),
            ),
            if (_searchController.text.isNotEmpty || _visualSearchBytes != null)
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                icon: const Icon(Icons.cancel, color: Colors.black38, size: 18),
                onPressed: () {
                  _searchController.clear();
                  setState(() {
                    _hasSearched = false;
                    _isAiMode = false;
                    _aiSummary = null;
                    _visualSearchBytes = null;
                    _visualSearchFileName = null;
                    _visualSearchFailed = false;
                    _aiFilters = null;
                    _suggestedItems = [];
                    _allItems = _catalogItems;
                  });
                },
              ),
            IconButton(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              icon: const Icon(Icons.camera_alt_outlined, color: Color(0xFF0F766E), size: 22),
              tooltip: 'Tìm đồ từ album ảnh',
              onPressed: () {
                FocusScope.of(context).unfocus();
                _pickAndVisualSearch(ImageSource.gallery);
              },
            ),
            GestureDetector(
              onTap: () => _performAISearch(),
              child: Container(
                margin: const EdgeInsets.only(right: 4),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0F766E), Color(0xFF10B981)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0F766E).withValues(alpha: 0.3),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.auto_awesome, color: Colors.white, size: 13),
                    const SizedBox(width: 4),
                    Text(
                      'AI',
                      style: GoogleFonts.outfit(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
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

  /// Sinh gợi ý tìm kiếm thông minh dựa trên ĐỒ THẬT đang có trong kho
  List<String> _getDynamicSuggestedPrompts() {
    if (_catalogItems.isEmpty) return _suggestedPrompts;

    final prompts = <String>[];
    final combinedTitles = _catalogItems
        .map((e) => '${e['title'] ?? ''} ${e['category'] ?? ''}'.toLowerCase())
        .join(' | ');

    if (combinedTitles.contains('quạt')) prompts.add('Đồ làm mát phòng trọ');
    if (combinedTitles.contains('laptop')) prompts.add('Laptop học tập');
    if (combinedTitles.contains('bàn')) prompts.add('Bàn học sinh viên');
    if (combinedTitles.contains('sách') || combinedTitles.contains('tài liệu')) {
      prompts.add('Sách & tài liệu học tập');
    }
    if (combinedTitles.contains('áo') || combinedTitles.contains('quần')) {
      prompts.add('Quần áo còn tốt');
    }
    final hasUnder100k = _catalogItems.any((e) {
      final v = e['ai_estimated_value'];
      return v is num && v > 0 && v <= 100000;
    });
    if (hasUnder100k) prompts.add('Đồ giá dưới 100k');

    // Nếu ít hơn 4 gợi ý, bổ sung thêm trực tiếp từ tiêu đề món thật trong kho
    for (final item in _catalogItems) {
      if (prompts.length >= 5) break;
      final title = (item['title'] ?? '').toString().trim();
      if (title.isNotEmpty && title.length <= 28 && !prompts.contains(title)) {
        prompts.add(title);
      }
    }

    return prompts.isNotEmpty ? prompts : _suggestedPrompts;
  }

  /// Hàng nút gợi ý tìm kiếm AI bo tròn, hiện đại (chỉ hiện ở màn Khám phá)
  Widget _buildSuggestedPromptsBar() {
    final prompts = _getDynamicSuggestedPrompts();
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFF0F766E).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.tips_and_updates_rounded, size: 13, color: Color(0xFF0F766E)),
                const SizedBox(width: 4),
                Text(
                  'Gợi ý:',
                  style: GoogleFonts.beVietnamPro(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0F766E),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 28,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: prompts.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (context, index) {
                  final prompt = prompts[index];
                  return InkWell(
                    onTap: () {
                      _searchController.text = prompt;
                      _performAISearch(prompt);
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.auto_awesome, size: 11, color: Color(0xFF0F766E)),
                          const SizedBox(width: 4),
                          Text(
                            prompt,
                            style: GoogleFonts.beVietnamPro(
                              fontSize: 11.5,
                              color: Colors.black87,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// GIAO DIỆN KHÁM PHÁ (KHI CHƯA GÕ TỪ KHÓA TÌM KIẾM)
  Widget _buildDiscoveryHubView() {
    final nearbyItems = _allItems.take(6).toList();

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Lịch sử tìm kiếm gần đây
          if (_recentSearches.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.history_rounded, size: 18, color: Color(0xFF0F766E)),
                      const SizedBox(width: 6),
                      Text(
                        'Tìm kiếm gần đây',
                        style: GoogleFonts.beVietnamPro(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
                      ),
                    ],
                  ),
                  TextButton(
                    onPressed: _clearAllRecentSearches,
                    child: Text(
                      'Xóa tất cả',
                      style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey.shade600, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _recentSearches.map((item) {
                  return Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.grey.shade200),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 4, offset: const Offset(0, 1)),
                      ],
                    ),
                    child: InkWell(
                      onTap: () => _performAISearch(item),
                      borderRadius: BorderRadius.circular(18),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              item,
                              style: GoogleFonts.beVietnamPro(fontSize: 12.5, color: Colors.black87, fontWeight: FontWeight.w500),
                            ),
                            const SizedBox(width: 4),
                            GestureDetector(
                              onTap: () => _removeRecentSearch(item),
                              child: Icon(Icons.close_rounded, size: 16, color: Colors.grey.shade500),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 18),
          ],

          // 2. Khám phá theo Danh mục nổi bật
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                const Icon(Icons.dashboard_customize_rounded, size: 18, color: Color(0xFF0F766E)),
                const SizedBox(width: 8),
                Text(
                  'Khám phá theo danh mục',
                  style: GoogleFonts.beVietnamPro(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.15,
              ),
              itemCount: _categoryCards.length,
              itemBuilder: (context, index) {
                final cat = _categoryCards[index];
                return InkWell(
                  onTap: () {
                    setState(() {
                      _selectedCategory = cat.title;
                      _hasSearched = true;
                    });
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    decoration: BoxDecoration(
                      color: cat.bg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: cat.color.withValues(alpha: 0.15)),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(color: cat.color.withValues(alpha: 0.15), blurRadius: 6, offset: const Offset(0, 2)),
                            ],
                          ),
                          child: Icon(cat.icon, color: cat.color, size: 20),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          cat.title,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.beVietnamPro(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: cat.color,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 22),

          // 4. Gợi ý đồ cho tặng quanh bạn
          if (nearbyItems.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const Icon(Icons.near_me_rounded, size: 18, color: Color(0xFF0F766E)),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            _userDistrict != null
                                ? 'Đồ tặng mới quanh bạn ($_userDistrict)'
                                : 'Đồ tặng mới quanh bạn',
                            style: GoogleFonts.beVietnamPro(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _selectedDistanceFilter = '📍 Cùng Quận';
                        _hasSearched = true;
                      });
                    },
                    child: Text(
                      'Xem tất cả',
                      style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF0F766E)),
                    ),
                  ),
                ],
              ),
            ),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                childAspectRatio: 0.64,
              ),
              itemCount: nearbyItems.length,
              itemBuilder: (context, index) {
                return _buildProductCard(nearbyItems[index]);
              },
            ),
          ],
        ],
      ),
    );
  }

  /// GIAO DIỆN KẾT QUẢ TÌM KIẾM
  Widget _buildSearchResultsView(List<dynamic> displayItems) {
    
    final showAiSummaryCard = (_aiSummary != null || _visualSearchBytes != null) &&
        (_isLoading || _visualSearchFailed || displayItems.isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showAiSummaryCard) _buildAiAssistantSummaryCard(),
        if (_aiFilters != null && _aiSummary == null && displayItems.isNotEmpty) _buildAiExtractedFiltersBanner(),
        _buildHorizontalFiltersRow(),
        if (displayItems.isNotEmpty) _buildResultsCounterHeader(displayItems.length),
        Expanded(
          child: _isLoading
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(color: Color(0xFF0F766E)),
                      if (_isAiMode) ...[
                        const SizedBox(height: 12),
                        Text(
                          _visualSearchBytes != null
                              ? 'AI đang nhận diện hình ảnh & tìm đồ tương tự...'
                              : 'Trợ lý AI đang phân tích kho đồ theo nhu cầu của bạn...',
                          style: GoogleFonts.beVietnamPro(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF0F766E),
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ],
                  ),
                )
              : displayItems.isEmpty
                  ? _buildEmptyResultsView()
                  : RefreshIndicator(
                      color: const Color(0xFF0F766E),
                      onRefresh: _isAiMode ? _performAISearch : _fetchRecentItems,
                      child: GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                          childAspectRatio: 0.64,
                        ),
                        itemCount: displayItems.length,
                        itemBuilder: (context, index) {
                          return _buildProductCard(displayItems[index]);
                        },
                      ),
                    ),
        ),
      ],
    );
  }

  /// Thẻ phản hồi thông minh của Trợ lý AI (kèm ảnh nếu tìm bằng hình ảnh)
  Widget _buildAiAssistantSummaryCard() {
    final isError = _visualSearchFailed && !_isLoading;
    final accentColor = isError ? const Color(0xFFB45309) : const Color(0xFF0F766E);
    final summaryText = _aiSummary ??
        (_isLoading
            ? 'Đang phân tích hình ảnh & tìm món đồ tương tự...'
            : 'Chưa có kết quả phân tích cho hình ảnh này.');

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isError
              ? [const Color(0xFFFFFBEB), const Color(0xFFFEF3C7)]
              : [
                  const Color(0xFF0F766E).withValues(alpha: 0.08),
                  const Color(0xFF10B981).withValues(alpha: 0.12),
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isError
              ? const Color(0xFFF59E0B).withValues(alpha: 0.45)
              : const Color(0xFF0F766E).withValues(alpha: 0.28),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (_visualSearchBytes != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.memory(
                _visualSearchBytes!,
                width: 48,
                height: 48,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isError ? Icons.warning_amber_rounded : Icons.auto_awesome,
                color: accentColor,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isError
                      ? 'Không thể nhận diện hình ảnh'
                      : (_visualSearchBytes != null ? 'Tìm kiếm bằng hình ảnh AI' : 'Trợ lý AI LắcKy'),
                  style: GoogleFonts.beVietnamPro(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: accentColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  summaryText,
                  style: GoogleFonts.beVietnamPro(
                    fontSize: 13,
                    color: Colors.black87,
                    height: 1.38,
                  ),
                ),
              ],
            ),
          ),
          if (isError && _visualSearchBytes != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => _runVisualSearchRequest(
                _visualSearchBytes!,
                _visualSearchFileName ?? 'visual_search.jpg',
              ),
              style: TextButton.styleFrom(
                backgroundColor: const Color(0xFF0F766E),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                minimumSize: const Size(0, 32),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              ),
              child: Text(
                'Thử lại',
                style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Hiển thị các tiêu chí được AI tự động bóc tách từ câu tìm kiếm tự nhiên
  Widget _buildAiExtractedFiltersBanner() {
    final filters = _aiFilters!;
    final List<Widget> chips = [];

    if (filters['keyword'] != null && filters['keyword'].toString().isNotEmpty) {
      chips.add(_buildAiTag('Từ khóa: ${filters['keyword']}'));
    }
    if (filters['location'] != null && filters['location'].toString().isNotEmpty) {
      chips.add(_buildAiTag('Khu vực: ${filters['location']}'));
    }
    if (filters['category'] != null && filters['category'].toString().isNotEmpty) {
      chips.add(_buildAiTag('Danh mục: ${filters['category']}'));
    }
    if (filters['price_text'] != null && filters['price_text'].toString().isNotEmpty) {
      chips.add(_buildAiTag('Mức giá: ${filters['price_text']}'));
    }

    if (chips.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            const Icon(Icons.auto_awesome, size: 14, color: Color(0xFF0F766E)),
            const SizedBox(width: 6),
            ...chips,
          ],
        ),
      ),
    );
  }

  Widget _buildAiTag(String text) {
    return Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF0F766E).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF0F766E).withValues(alpha: 0.25)),
      ),
      child: Text(
        text,
        style: GoogleFonts.beVietnamPro(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF0F766E),
        ),
      ),
    );
  }

  /// Hàng bộ lọc Chips ngang (Khoảng cách, Danh mục, Sắp xếp, Nút mở rộng)
  Widget _buildHorizontalFiltersRow() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            // Nút mở BottomSheet bộ lọc chuyên sâu
            InkWell(
              onTap: _showDeepFilterBottomSheet,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F766E).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF0F766E).withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.tune_rounded, size: 16, color: Color(0xFF0F766E)),
                    const SizedBox(width: 4),
                    Text(
                      'Bộ lọc',
                      style: GoogleFonts.beVietnamPro(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F766E),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Filter Chip: Khoảng cách
            ..._distanceOptions.map((opt) {
              final isSelected = _selectedDistanceFilter == opt;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(opt),
                  selected: isSelected,
                  selectedColor: const Color(0xFF0F766E),
                  backgroundColor: const Color(0xFFF1F5F9),
                  labelStyle: GoogleFonts.beVietnamPro(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected ? Colors.white : Colors.black87,
                  ),
                  side: BorderSide(
                    color: isSelected ? const Color(0xFF0F766E) : Colors.transparent,
                  ),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  onSelected: (_) {
                    setState(() {
                      _selectedDistanceFilter = opt;
                    });
                  },
                ),
              );
            }),

            // Filter Chip: Danh mục
            ..._categories.where((c) => c != 'Tất cả').map((cat) {
              final isSelected = _selectedCategory == cat;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(cat),
                  selected: isSelected,
                  selectedColor: const Color(0xFF0F766E),
                  backgroundColor: const Color(0xFFF1F5F9),
                  labelStyle: GoogleFonts.beVietnamPro(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected ? Colors.white : Colors.black87,
                  ),
                  side: BorderSide(
                    color: isSelected ? const Color(0xFF0F766E) : Colors.transparent,
                  ),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  onSelected: (val) {
                    setState(() {
                      _selectedCategory = val ? cat : 'Tất cả';
                    });
                  },
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  /// Tiêu đề số lượng kết quả và nút đổi sắp xếp
  Widget _buildResultsCounterHeader(int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          RichText(
            text: TextSpan(
              style: GoogleFonts.beVietnamPro(fontSize: 13, color: Colors.grey.shade700),
              children: [
                const TextSpan(text: 'Tìm thấy '),
                TextSpan(
                  text: '$count món đồ',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F766E)),
                ),
                if (_userDistrict != null && _userDistrict!.isNotEmpty)
                  TextSpan(text: ' quanh $_userDistrict'),
              ],
            ),
          ),
          PopupMenuButton<String>(
            initialValue: _sortBy,
            onSelected: (val) {
              setState(() {
                _sortBy = val;
              });
            },
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                Icon(Icons.sort_rounded, size: 16, color: Colors.grey.shade700),
                const SizedBox(width: 4),
                Text(
                  _sortBy == 'nearest'
                      ? 'Gần tôi nhất'
                      : (_sortBy == 'newest' ? 'Mới đăng' : (_sortBy == 'price_high' ? 'Giá trị cao' : 'Giá trị thấp')),
                  style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade800),
                ),
                Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: Colors.grey.shade600),
              ],
            ),
            itemBuilder: (context) => [
              PopupMenuItem(value: 'nearest', child: Text('📍 Gần tôi nhất', style: GoogleFonts.beVietnamPro(fontSize: 13))),
              PopupMenuItem(value: 'newest', child: Text('🕒 Mới đăng nhất', style: GoogleFonts.beVietnamPro(fontSize: 13))),
              PopupMenuItem(value: 'price_high', child: Text('💎 Giá trị ước tính cao', style: GoogleFonts.beVietnamPro(fontSize: 13))),
              PopupMenuItem(value: 'price_low', child: Text('🪙 Giá trị ước tính thấp', style: GoogleFonts.beVietnamPro(fontSize: 13))),
            ],
          ),
        ],
      ),
    );
  }

  /// Thẻ sản phẩm chuẩn thương mại điện tử
  Widget _buildProductCard(dynamic item) {
    final title = item['title']?.toString() ?? 'Món đồ';
    final rawImg = item['image_url']?.toString();
    final imgUrl = PostApiService.resolveMediaUrl(rawImg);
    final location = item['location']?.toString() ?? 'Chưa cập nhật';
    final amount = (item['ai_estimated_value'] is num) ? (item['ai_estimated_value'] as num).toInt() : 0;
    final condition = item['condition_state']?.toString() ?? 'Mới 85%';
    final userName = item['user_name']?.toString() ?? 'Người dùng';

    return GestureDetector(
      onTap: () async {
        final changed = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (context) => ItemDetailScreen(item: item),
          ),
        );
        if (changed == true && mounted) {
          final deletedId = item is Map ? item['id'] : null;
          if (deletedId != null) {
            setState(() {
              _catalogItems.removeWhere((e) => e is Map && e['id'] == deletedId);
              _allItems.removeWhere((e) => e is Map && e['id'] == deletedId);
              _suggestedItems.removeWhere((e) => e is Map && e['id'] == deletedId);
            });
          }
        }
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Ảnh món đồ + Badge khoảng cách + Badge độ mới
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                      child: imgUrl.isNotEmpty
                          ? Image.network(
                              imgUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) => Container(
                                color: Colors.grey.shade200,
                                child: const Center(child: Icon(Icons.image_not_supported_outlined, color: Colors.grey)),
                              ),
                            )
                          : Container(color: Colors.grey.shade200),
                    ),
                  ),
                  // Badge độ mới góc dưới bên trái
                  Positioned(
                    bottom: 6,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        condition.replaceAll('Đã qua sử dụng - ', ''),
                        style: GoogleFonts.beVietnamPro(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // 2. Nội dung thông tin bên dưới
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.beVietnamPro(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Text(
                        amount > 0 ? '${_formatCompact(amount)}đ' : 'Chờ thẩm định',
                        style: GoogleFonts.beVietnamPro(
                          fontSize: amount > 0 ? 14 : 12,
                          fontWeight: FontWeight.bold,
                          color: amount > 0 ? const Color(0xFF0F766E) : const Color(0xFFD97706),
                        ),
                      ),
                      if (amount > 0) ...[
                        const SizedBox(width: 4),
                        Text(
                          'ước tính',
                          style: GoogleFonts.beVietnamPro(fontSize: 10, color: Colors.grey.shade500),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.person_outline_rounded, size: 12, color: Colors.grey.shade600),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          userName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.beVietnamPro(fontSize: 10.5, color: Colors.grey.shade600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(Icons.location_on_outlined, size: 12, color: Colors.grey),
                            const SizedBox(width: 2),
                            Expanded(
                              child: Text(
                                location,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.beVietnamPro(fontSize: 10.5, color: Colors.grey.shade600),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F766E).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Nhận đồ',
                          style: GoogleFonts.beVietnamPro(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF0F766E),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Giao diện khi không tìm thấy kết quả
  Widget _buildEmptyResultsView() {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!_visualSearchFailed)
            Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              children: [
                if (_visualSearchBytes != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      _visualSearchBytes!,
                      width: 60,
                      height: 60,
                      fit: BoxFit.cover,
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F766E).withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.search_off_rounded, size: 38, color: Color(0xFF0F766E)),
                  ),
                const SizedBox(height: 12),
                Text(
                  'Không tìm thấy món đồ phù hợp',
                  style: GoogleFonts.beVietnamPro(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.black87),
                ),
                const SizedBox(height: 6),
                Text(
                  (_visualSearchBytes != null && _aiSummary != null && _aiSummary!.isNotEmpty)
                      ? _aiSummary!
                      : (_searchController.text.isNotEmpty
                          ? 'Rất tiếc, hiện chưa có món đồ nào khớp với từ khóa "${_searchController.text}".'
                          : 'Không có món đồ nào thỏa mãn bộ lọc hiện tại.'),
                  textAlign: TextAlign.center,
                  style: GoogleFonts.beVietnamPro(fontSize: 12.5, color: Colors.grey.shade600, height: 1.4),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        _searchController.clear();
                        setState(() {
                          _selectedCategory = 'Tất cả';
                          _selectedDistanceFilter = 'Tất cả';
                          _selectedCondition = 'Tất cả';
                          _sortBy = 'nearest';
                          _hasSearched = false;
                          _isAiMode = false;
                          _aiSummary = null;
                          _visualSearchBytes = null;
                          _visualSearchFileName = null;
                          _visualSearchFailed = false;
                          _aiFilters = null;
                          _suggestedItems = [];
                        });
                        _fetchRecentItems();
                      },
                      icon: const Icon(Icons.refresh_rounded, size: 15, color: Color(0xFF0F766E)),
                      label: Text('Xóa tìm kiếm & Khám phá tất cả', style: GoogleFonts.beVietnamPro(color: const Color(0xFF0F766E), fontSize: 12, fontWeight: FontWeight.w600)),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFF0F766E)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_suggestedItems.isNotEmpty) ...[
            const SizedBox(height: 24),
            Row(
              children: [
                const Icon(Icons.auto_awesome, size: 16, color: Color(0xFF0F766E)),
                const SizedBox(width: 6),
                Text(
                  (_aiFilters?['category'] != null && _aiFilters!['category'].toString().isNotEmpty && _aiFilters!['category'] != 'Tất cả')
                      ? 'Đồ ${_aiFilters!['category']} khác đang có sẵn trên LắcKy'
                      : 'Gợi ý cùng danh mục đang có sẵn trên LắcKy',
                  style: GoogleFonts.beVietnamPro(fontSize: 13.5, fontWeight: FontWeight.bold, color: Colors.black87),
                ),
              ],
            ),
            const SizedBox(height: 12),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                childAspectRatio: 0.64,
              ),
              itemCount: _suggestedItems.length,
              itemBuilder: (context, index) {
                return _buildProductCard(_suggestedItems[index]);
              },
            ),
          ],
        ],
      ),
    );
  }

  /// Bottom Sheet Bộ Lọc Chuyên Sâu
  void _showDeepFilterBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return Container(
              height: MediaQuery.of(context).size.height * 0.72,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Bộ lọc tìm kiếm chuyên sâu',
                        style: GoogleFonts.beVietnamPro(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.black87),
                      ),
                      TextButton(
                        onPressed: () {
                          setModalState(() {
                            _selectedCategory = 'Tất cả';
                            _selectedDistanceFilter = 'Tất cả';
                            _selectedCondition = 'Tất cả';
                            _sortBy = 'nearest';
                          });
                        },
                        child: Text(
                          'Đặt lại',
                          style: GoogleFonts.beVietnamPro(color: const Color(0xFF0F766E), fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const Divider(),

                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 1. Khoảng cách & Bán kính
                          Text(
                            '📍 Bán kính khoảng cách',
                            style: GoogleFonts.beVietnamPro(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _distanceOptions.map((opt) {
                              final isSelected = _selectedDistanceFilter == opt;
                              return ChoiceChip(
                                label: Text(opt),
                                selected: isSelected,
                                selectedColor: const Color(0xFF0F766E),
                                backgroundColor: Colors.grey.shade100,
                                labelStyle: GoogleFonts.beVietnamPro(
                                  fontSize: 12,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                  color: isSelected ? Colors.white : Colors.black87,
                                ),
                                onSelected: (_) {
                                  setModalState(() {
                                    _selectedDistanceFilter = opt;
                                  });
                                },
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 18),

                          // 2. Danh mục món đồ
                          Text(
                            '📦 Danh mục',
                            style: GoogleFonts.beVietnamPro(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _categories.map((cat) {
                              final isSelected = _selectedCategory == cat;
                              return ChoiceChip(
                                label: Text(cat),
                                selected: isSelected,
                                selectedColor: const Color(0xFF0F766E),
                                backgroundColor: Colors.grey.shade100,
                                labelStyle: GoogleFonts.beVietnamPro(
                                  fontSize: 12,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                  color: isSelected ? Colors.white : Colors.black87,
                                ),
                                onSelected: (_) {
                                  setModalState(() {
                                    _selectedCategory = cat;
                                  });
                                },
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 18),

                          // 3. Tình trạng món đồ
                          Text(
                            '✨ Tình trạng độ mới',
                            style: GoogleFonts.beVietnamPro(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _conditions.map((cond) {
                              final isSelected = _selectedCondition == cond;
                              return ChoiceChip(
                                label: Text(cond),
                                selected: isSelected,
                                selectedColor: const Color(0xFF0F766E),
                                backgroundColor: Colors.grey.shade100,
                                labelStyle: GoogleFonts.beVietnamPro(
                                  fontSize: 12,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                  color: isSelected ? Colors.white : Colors.black87,
                                ),
                                onSelected: (_) {
                                  setModalState(() {
                                    _selectedCondition = cond;
                                  });
                                },
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 18),

                          // 4. Tiêu chí sắp xếp
                          Text(
                            '🔄 Sắp xếp theo',
                            style: GoogleFonts.beVietnamPro(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _buildSortChoiceChip('📍 Gần tôi nhất', 'nearest', _sortBy, (v) => setModalState(() => _sortBy = v)),
                              _buildSortChoiceChip('🕒 Mới đăng nhất', 'newest', _sortBy, (v) => setModalState(() => _sortBy = v)),
                              _buildSortChoiceChip('💎 Giá trị cao', 'price_high', _sortBy, (v) => setModalState(() => _sortBy = v)),
                              _buildSortChoiceChip('🪙 Giá trị thấp', 'price_low', _sortBy, (v) => setModalState(() => _sortBy = v)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Nút Áp Dụng Bộ Lọc
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        setState(() {});
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F766E),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        elevation: 0,
                      ),
                      child: Text(
                        'Áp dụng bộ lọc',
                        style: GoogleFonts.beVietnamPro(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSortChoiceChip(String label, String value, String current, ValueChanged<String> onSelect) {
    final isSelected = current == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      selectedColor: const Color(0xFF0F766E),
      backgroundColor: Colors.grey.shade100,
      labelStyle: GoogleFonts.beVietnamPro(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
        color: isSelected ? Colors.white : Colors.black87,
      ),
      onSelected: (_) => onSelect(value),
    );
  }

  String _formatCompact(int value) {
    if (value >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(1).replaceAll('.0', '')}tr';
    } else if (value >= 1000) {
      return '${(value / 1000).toStringAsFixed(0)}k';
    }
    return value.toString();
  }
}
