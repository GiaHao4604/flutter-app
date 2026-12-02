import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_application_1/services/auth_api_service.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';
import 'package:flutter_application_1/services/post_api_service.dart';
import 'package:flutter_application_1/services/transaction_api_service.dart';
import 'package:flutter_application_1/services/calendar_refresh_notifier.dart';
import 'package:flutter_application_1/services/notification_preferences_service.dart';
import 'package:flutter_application_1/screens/login.dart';
import 'package:flutter_application_1/screens/location_picker_screen.dart';
import 'package:flutter_application_1/screens/my_items_screen.dart';
import 'package:flutter_application_1/screens/transaction_list_screen.dart';
import 'package:flutter_application_1/screens/account_settings_screen.dart';
import 'package:flutter_application_1/screens/personal_value_stats_screen.dart';
import 'package:flutter_application_1/screens/help_and_faq_screen.dart';
import 'package:flutter_application_1/screens/community_guidelines_screen.dart';
import 'package:flutter_application_1/screens/feedback_screen.dart';
import 'package:flutter_application_1/screens/about_app_screen.dart';
import 'package:flutter_application_1/services/location_service.dart';
import 'package:flutter_application_1/widgets/app_toast.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final AuthApiService _authApiService = AuthApiService();
  final AuthSessionService _sessionService = AuthSessionService();
  final TransactionApiService _transactionService = TransactionApiService();
  
  Map<String, dynamic>? _userData;
  bool _isLoading = true;
  bool _notificationsEnabled = true;
  int _pendingTransCount = 0;
  int _activeTransCount = 0;
  List<Map<String, dynamic>> _needProofTransactions = [];
  bool _isSubmittingProof = false;
  String? _savedLocationString;
  String? _savedCity;
  String? _savedDistrict;
  String? _savedSecondaryDistrict;

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _loadSavedLocation();
    _loadNotificationPreference();
  }

  Future<void> _loadTransactionCounts({int? overrideUserId}) async {
    try {
      final res = await _transactionService.getMyTransactions();
      if (mounted && res.success && res.data is List) {
        final currentUserId =
            overrideUserId ?? int.tryParse(_userData?['id']?.toString() ?? '');
        int pending = 0;
        int active = 0;
        final List<Map<String, dynamic>> needProofList = [];
        for (final item in res.data as List) {
          if (item is! Map) continue;
          final mapItem = Map<String, dynamic>.from(item);
          final status = (mapItem['status'] ?? 'requested').toString().toLowerCase();
          final receiverId = int.tryParse(mapItem['receiver_id']?.toString() ?? '');
          final proofUrl = (mapItem['proof_image_url']?.toString() ?? '').trim();
          if (status == 'requested') {
            pending++;
          } else if (status == 'confirmed' || status == 'delivering') {
            active++;
            if (currentUserId != null &&
                receiverId == currentUserId &&
                proofUrl.isEmpty) {
              needProofList.add(mapItem);
            }
          }
        }
        setState(() {
          _pendingTransCount = pending;
          _activeTransCount = active;
          _needProofTransactions = needProofList;
        });
      }
    } catch (_) {}
  }

  Future<void> _handleVerifyPhotoTap() async {
    if (_needProofTransactions.isEmpty || _isSubmittingProof) return;

    if (_needProofTransactions.length == 1) {
      final t = _needProofTransactions.first;
      final transId = int.tryParse(t['id']?.toString() ?? '') ?? 0;
      final itemTitle = t['item_title']?.toString() ?? 'Món đồ chia sẻ';
      if (transId > 0) {
        await _captureAndCompleteFromProfile(transId, itemTitle);
      }
      return;
    }

    // Nếu có từ 2 món trở lên đang chờ nhận -> chọn nhanh món đồ rồi mở thẳng Camera
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                Text(
                  'Chọn món đồ cần chụp xác minh',
                  style: GoogleFonts.beVietnamPro(
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 10),
                ..._needProofTransactions.map((t) {
                  final transId = int.tryParse(t['id']?.toString() ?? '') ?? 0;
                  final itemTitle = t['item_title']?.toString() ?? 'Món đồ chia sẻ';
                  final giverName = t['giver_name']?.toString() ?? 'Người cho';
                  final itemImg = PostApiService.resolveMediaUrl(t['item_image_url']?.toString());
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: itemImg.isNotEmpty
                          ? Image.network(itemImg, width: 46, height: 46, fit: BoxFit.cover)
                          : Container(
                              width: 46,
                              height: 46,
                              color: Colors.grey.shade100,
                              child: const Icon(Icons.inventory_2_outlined, color: Color(0xFF0F766E)),
                            ),
                    ),
                    title: Text(
                      itemTitle,
                      style: GoogleFonts.beVietnamPro(fontSize: 14, fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      'Từ $giverName',
                      style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey.shade600),
                    ),
                    trailing: const Icon(Icons.camera_alt_rounded, color: Color(0xFF0F766E)),
                    onTap: () {
                      Navigator.pop(ctx);
                      if (transId > 0) {
                        _captureAndCompleteFromProfile(transId, itemTitle);
                      }
                    },
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _captureAndCompleteFromProfile(int transId, String itemTitle) async {
    if (_isSubmittingProof) return;
    try {
      final picker = ImagePicker();
      XFile? picked;
      try {
        picked = await picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 1280,
          maxHeight: 1280,
          imageQuality: 85,
        );
      } catch (_) {
        picked = await picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 1280,
          maxHeight: 1280,
          imageQuality: 85,
        );
      }

      if (picked == null || !mounted) return;

      final bytes = await picked.readAsBytes();
      final fileName = picked.name;
      if (!mounted) return;

      final bool? proceed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: const BoxDecoration(
                  color: Color(0xFFDCFCE7),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.camera_alt_rounded, color: Color(0xFF16A34A), size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Xác nhận nhận đồ',
                  style: GoogleFonts.beVietnamPro(
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Món đồ: $itemTitle',
                style: GoogleFonts.beVietnamPro(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F766E),
                ),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.memory(
                  bytes,
                  width: double.infinity,
                  height: 220,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Bức ảnh này sẽ được lưu làm bằng chứng xác minh nhận đồ và hoàn tất giao dịch.',
                style: GoogleFonts.beVietnamPro(
                  fontSize: 12,
                  color: Colors.grey.shade600,
                  height: 1.35,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                'Chụp lại',
                style: GoogleFonts.beVietnamPro(
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.check_circle_rounded, size: 18),
              label: Text(
                'Gửi xác nhận',
                style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF16A34A),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      );

      if (proceed != true) {
        if (proceed == false && mounted) {
          _captureAndCompleteFromProfile(transId, itemTitle);
        }
        return;
      }

      if (!mounted) return;
      setState(() => _isSubmittingProof = true);
      AppToast.showInfo(context, 'Đang gửi ảnh xác minh hoàn tất...', isLoading: true);

      final result = await _transactionService.completeTransaction(
        transactionId: transId,
        proofBytes: bytes,
        fileName: fileName,
      );

      if (!mounted) return;
      setState(() => _isSubmittingProof = false);

      if (result.success) {
        AppToast.showSuccess(context, 'Đã xác minh nhận đồ thành công! 🎉');
        calendarRefreshNotifier.value++;
        await _loadTransactionCounts();
      } else {
        AppToast.showError(context, result.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmittingProof = false);
        AppToast.showError(context, 'Không thể chụp ảnh: $e');
      }
    }
  }

  Future<void> _openTransactionList(int initialTabIndex) async {
    final userId = int.tryParse(_userData?['id']?.toString() ?? '');
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TransactionListScreen(
          currentUserId: userId,
          initialTabIndex: initialTabIndex,
        ),
      ),
    );
    _loadTransactionCounts();
  }

  Future<void> _loadNotificationPreference() async {
    final enabled = await NotificationPreferencesService.isEnabled();
    if (mounted) {
      setState(() {
        _notificationsEnabled = enabled;
      });
    }
  }

  Future<void> _toggleNotifications(bool value) async {
    setState(() {
      _notificationsEnabled = value;
    });
    await NotificationPreferencesService.setEnabled(value);
    if (mounted) {
      if (value) {
        AppToast.showSuccess(context, 'Đã bật thông báo ứng dụng');
      } else {
        AppToast.showInfo(context, 'Đã tắt thông báo ứng dụng');
      }
    }
  }

  Future<void> _loadSavedLocation() async {
    final loc = await LocationService.getSavedLocation();
    if (loc != null && mounted) {
      setState(() {
        _savedLocationString = loc['locationString'];
        _savedCity = loc['city'];
        _savedDistrict = loc['primaryDistrict'] ?? loc['district'];
        _savedSecondaryDistrict = loc['secondaryDistrict'];
      });
    }
  }

  Future<void> _loadProfile() async {
    try {
      final token = await _sessionService.getToken();
      if (token == null || token.isEmpty) {
        setState(() => _isLoading = false);
        return;
      }
      
      final result = await _authApiService.getMe(token: token);
      if (mounted) {
        if (!result.success && (result.statusCode == 401 || result.statusCode == 403 || result.statusCode == 404)) {
          await _sessionService.clearToken();
          if (mounted) {
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (context) => const Login()),
              (route) => false,
            );
          }
          return;
        }
        setState(() {
          if (result.success) {
            _userData = result.data;
          }
          _isLoading = false;
        });
        final userId = int.tryParse(_userData?['id']?.toString() ?? '');
        _loadTransactionCounts(overrideUserId: userId);
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _logout() async {
    await _sessionService.clearToken();
    if (mounted) {
      AppToast.showSuccess(context, 'Đã đăng xuất thành công');
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const Login()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(child: CircularProgressIndicator(color: Colors.teal)),
      );
    }

    final name = _userData?['name'] ?? 'Người dùng chưa đăng nhập';
    final email = _userData?['email'] ?? 'Vui lòng đăng nhập để tiếp tục';
    final rawAvatar = _userData?['avatar_url']?.toString();
    final resolvedAvatar = PostApiService.resolveMediaUrl(rawAvatar);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'Hồ sơ của tôi',
          style: GoogleFonts.beVietnamPro(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: RefreshIndicator(
        color: const Color(0xFF0F766E),
        onRefresh: () async {
          await Future.wait([_loadProfile(), _loadTransactionCounts()]);
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
            // Header: Avatar + Tên + Email
            Container(
              width: double.infinity,
              color: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 24.0, horizontal: 16.0),
              child: Column(
                children: [
                  Container(
                    width: 116,
                    height: 116,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.teal.shade50,
                      border: Border.all(color: Colors.teal.shade100, width: 2.5),
                      boxShadow: const [
                        BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2)),
                      ],
                    ),
                    child: ClipOval(
                      child: resolvedAvatar.isNotEmpty
                          ? Image.network(
                              resolvedAvatar,
                              width: 116,
                              height: 116,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) => Center(
                                child: Text(
                                  name.isNotEmpty ? name[0].toUpperCase() : 'U',
                                  style: GoogleFonts.beVietnamPro(fontSize: 34, fontWeight: FontWeight.bold, color: Colors.teal.shade800),
                                ),
                              ),
                            )
                          : Center(
                              child: Text(
                                name.isNotEmpty ? name[0].toUpperCase() : 'U',
                                style: GoogleFonts.beVietnamPro(fontSize: 34, fontWeight: FontWeight.bold, color: Colors.teal.shade800),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    name,
                    style: GoogleFonts.beVietnamPro(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    email,
                    style: GoogleFonts.beVietnamPro(fontSize: 13, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Khối Tiến trình Cho - Nhận (4 nút ngang chuẩn Shopee)
            _buildTransactionProgressCard(),
            const SizedBox(height: 14),

            // Nhóm 1: TÀI KHOẢN & HOẠT ĐỘNG
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(
                'TÀI KHOẢN & HOẠT ĐỘNG',
                style: GoogleFonts.beVietnamPro(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.grey.shade600, letterSpacing: 0.3),
              ),
            ),
            _buildMenuTile(
              icon: Icons.settings_outlined,
              title: 'Cài đặt tài khoản',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => AccountSettingsScreen(
                      userData: _userData,
                      onProfileUpdated: _loadProfile,
                    ),
                  ),
                );
              },
            ),
            _buildMenuTile(
              icon: Icons.place_outlined,
              title: 'Khu vực mặc định',
              valueText: _savedLocationString,
              onTap: _showLocationPickerBottomSheet,
            ),
            _buildMenuTile(
              icon: Icons.inventory_2_outlined,
              title: 'Quản lý đồ của tôi',
              onTap: () {
                final userId = int.tryParse(_userData?['id']?.toString() ?? '');
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => MyItemsScreen(currentUserId: userId),
                  ),
                );
              },
            ),
            _buildMenuTile(
              icon: Icons.bar_chart_rounded,
              title: 'Thống kê giá trị cá nhân',
              onTap: () {
                final userId = int.tryParse(_userData?['id']?.toString() ?? '');
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => PersonalValueStatsScreen(initialUserId: userId)),
                );
              },
            ),
            _buildSwitchTile(
              icon: Icons.notifications_active_outlined,
              title: 'Thông báo đẩy',
              value: _notificationsEnabled,
              onChanged: _toggleNotifications,
            ),
            const SizedBox(height: 14),

            // Nhóm 2: TRỢ GIÚP & ĐÓNG GÓP
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(
                'TRỢ GIÚP',
                style: GoogleFonts.beVietnamPro(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.grey.shade600, letterSpacing: 0.3),
              ),
            ),
            _buildMenuTile(
              icon: Icons.help_outline_rounded,
              title: 'Trung tâm Trợ giúp & FAQs',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const HelpAndFaqScreen()),
                );
              },
            ),
            _buildMenuTile(
              icon: Icons.rule_rounded,
              title: 'Quy tắc văn hóa Cho - Nhận',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const CommunityGuidelinesScreen()),
                );
              },
            ),
            _buildMenuTile(
              icon: Icons.chat_bubble_outline_rounded,
              title: 'Đóng góp ý kiến & Báo lỗi',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => FeedbackScreen(userEmail: email),
                  ),
                );
              },
            ),
            _buildMenuTile(
              icon: Icons.info_outline_rounded,
              title: 'Về ứng dụng LắcKy',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const AboutAppScreen()),
                );
              },
            ),
            const SizedBox(height: 14),

            // Nhóm 3: ĐĂNG XUẤT
            _buildMenuTile(
              icon: Icons.logout,
              title: 'Đăng xuất',
              titleColor: Colors.red,
              showChevron: false,
              onTap: _logout,
            ),
            const SizedBox(height: 28),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildTransactionProgressCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                'Tiến trình Cho - Nhận',
                style: GoogleFonts.beVietnamPro(
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: () => _openTransactionList(0),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Xem tất cả',
                        style: GoogleFonts.beVietnamPro(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: Colors.grey.shade500,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildTransactionShortcutItem(
                  icon: Icons.hourglass_top_rounded,
                  label: 'Chờ duyệt',
                  badgeCount: _pendingTransCount,
                  onTap: () => _openTransactionList(1),
                ),
              ),
              Expanded(
                child: _buildTransactionShortcutItem(
                  icon: Icons.inventory_2_outlined,
                  label: 'Đang hẹn lấy',
                  badgeCount: _activeTransCount,
                  onTap: () => _openTransactionList(2),
                ),
              ),
              Expanded(
                child: _buildTransactionShortcutItem(
                  icon: Icons.camera_alt_outlined,
                  label: 'Chụp xác minh',
                  badgeCount: _needProofTransactions.length,
                  isDisabled: _needProofTransactions.isEmpty,
                  onTap: _needProofTransactions.isEmpty ? null : _handleVerifyPhotoTap,
                ),
              ),
              Expanded(
                child: _buildTransactionShortcutItem(
                  icon: Icons.check_circle_outline_rounded,
                  label: 'Hoàn thành',
                  badgeCount: 0,
                  onTap: () => _openTransactionList(3),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionShortcutItem({
    required IconData icon,
    required String label,
    required int badgeCount,
    VoidCallback? onTap,
    bool isDisabled = false,
  }) {
    final iconColor = isDisabled ? Colors.grey.shade400 : const Color(0xFF0F766E);
    final labelColor = isDisabled ? Colors.grey.shade400 : Colors.black87;

    return InkWell(
      onTap: isDisabled ? null : onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  icon,
                  size: 27,
                  color: iconColor,
                ),
                if (badgeCount > 0 && !isDisabled)
                  Positioned(
                    right: -8,
                    top: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: Center(
                        child: Text(
                          badgeCount > 99 ? '99+' : '$badgeCount',
                          style: GoogleFonts.beVietnamPro(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: GoogleFonts.beVietnamPro(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: labelColor,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showLocationPickerBottomSheet() async {
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (context) => LocationPickerScreen(
          isMandatory: false,
          initialCity: _savedCity,
          initialDistrict: _savedDistrict,
          initialSecondaryDistrict: _savedSecondaryDistrict,
        ),
      ),
    );

    if (result != null && mounted) {
      _loadSavedLocation();
    }
  }

  Widget _buildSwitchTile({
    required IconData icon,
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 1),
      color: Colors.white,
      child: ListTile(
        dense: true,
        visualDensity: const VisualDensity(horizontal: 0, vertical: -1),
        leading: Icon(
          icon,
          size: 20,
          color: value ? const Color(0xFF0F766E) : Colors.grey.shade400,
        ),
        title: Text(
          title,
          style: GoogleFonts.beVietnamPro(
            color: Colors.black87,
            fontWeight: FontWeight.w500,
            fontSize: 13.5,
          ),
        ),
        trailing: Transform.scale(
          scale: 0.82,
          child: CupertinoSwitch(
            value: value,
            activeTrackColor: const Color(0xFF0F766E),
            onChanged: onChanged,
          ),
        ),
        onTap: () => onChanged(!value),
      ),
    );
  }

  Widget _buildMenuTile({
    required IconData icon,
    required String title,
    String? valueText,
    Color titleColor = Colors.black87,
    bool showChevron = true,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 1),
      color: Colors.white,
      child: ListTile(
        dense: true,
        visualDensity: const VisualDensity(horizontal: 0, vertical: -1),
        leading: Icon(icon, size: 20, color: titleColor == Colors.red ? Colors.red : const Color(0xFF0F766E)),
        title: Text(
          title,
          style: GoogleFonts.beVietnamPro(color: titleColor, fontWeight: FontWeight.w500, fontSize: 13.5),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (valueText != null && valueText.isNotEmpty) ...[
              Text(
                valueText,
                style: GoogleFonts.beVietnamPro(color: Colors.grey.shade500, fontSize: 12),
              ),
              const SizedBox(width: 4),
            ],
            if (showChevron)
              Icon(Icons.chevron_right_rounded, size: 18, color: Colors.grey.shade400),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
}
