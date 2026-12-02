import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_application_1/services/post_api_service.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';
import 'package:flutter_application_1/services/location_service.dart';
import 'package:flutter_application_1/screens/location_picker_screen.dart';
import 'package:flutter_application_1/widgets/app_toast.dart';

class CreateItemScreen extends StatefulWidget {
  final VoidCallback? onItemCreated;
  const CreateItemScreen({super.key, this.onItemCreated});

  @override
  State<CreateItemScreen> createState() => _CreateItemScreenState();
}

class _CreateItemScreenState extends State<CreateItemScreen> with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  // 1: Nhập thông tin tinh gọn, 2: Màn hình quét AI Laser, 3: Xem lại & Đăng bài
  int _step = 1;

  String? _selectedCategory;
  String? _selectedCity;
  String? _selectedDistrict;
  String? _primaryDistrict;
  String? _secondaryDistrict;

  Uint8List? _imageBytes;
  String? _imageName;
  Uint8List? _detailImageBytes;
  String? _detailImageName;

  bool _isSubmitting = false;
  String _userCondition = 'Còn rất tốt';
  int? _aiEstimatedValue;
  String? _aiPricingBasis;
  String? _aiConfidence;
  String? _detectedBrand;
  String? _detectedModel;

  // Animation cho thanh quét laser ngang
  late AnimationController _scannerController;
  late Animation<double> _scanAnimation;

  // Text chạy tuần tự khi AI quét
  int _scanMessageIndex = 0;
  Timer? _scanMessageTimer;
  final List<String> _scanMessages = [
    '🔍 Đang soi ngoại quan & chi tiết phần cứng...',
    '🧹 Đang nhận diện vết ố, bám bụi & hao mòn...',
    '💎 Đang đối soát và tính toán giá trị thị trường...',
  ];

  @override
  void initState() {
    super.initState();
    _scannerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _scanAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _scannerController, curve: Curves.easeInOut),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDefaultLocation();
    });
  }

  @override
  void dispose() {
    _scanMessageTimer?.cancel();
    _scannerController.dispose();
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  String _formatCurrency(int value) {
    return value.toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]}.');
  }

  Future<void> _loadDefaultLocation() async {
    final saved = await LocationService.getSavedLocation();
    if (saved != null && mounted) {
      setState(() {
        _selectedCity = saved['city'];
        _primaryDistrict = (saved['primaryDistrict'] != null && saved['primaryDistrict']!.isNotEmpty)
            ? saved['primaryDistrict']
            : ((saved['district'] != null && saved['district']!.isNotEmpty) ? saved['district'] : null);
        _secondaryDistrict = (saved['secondaryDistrict'] != null && saved['secondaryDistrict']!.isNotEmpty)
            ? saved['secondaryDistrict']
            : null;
        _selectedDistrict = _primaryDistrict;
      });
      return;
    }

    final detected = await LocationService.detectCurrentLocation();
    if (detected != null && mounted) {
      setState(() {
        _selectedCity = detected['city'];
        _primaryDistrict = (detected['primaryDistrict'] != null && detected['primaryDistrict']!.isNotEmpty)
            ? detected['primaryDistrict']
            : detected['district'];
        _secondaryDistrict = null;
        _selectedDistrict = _primaryDistrict;
      });
    }
  }

  final List<Map<String, dynamic>> _categories = [
    {'name': 'Thời trang', 'icon': Icons.checkroom_rounded, 'desc': 'Quần áo, giày dép, phụ kiện...'},
    {'name': 'Điện tử', 'icon': Icons.devices_other_rounded, 'desc': 'Điện thoại, máy tính, tai nghe, đồ công nghệ...'},
    {'name': 'Gia dụng', 'icon': Icons.kitchen_rounded, 'desc': 'Quạt, nồi cơm, bếp, đồ dùng gia đình...'},
    {'name': 'Sách & Học tập', 'icon': Icons.menu_book_rounded, 'desc': 'Sách, giáo trình, dụng cụ học sinh...'},
    {'name': 'Nội thất', 'icon': Icons.chair_rounded, 'desc': 'Bàn ghế, tủ, giường, kệ sách...'},
    {'name': 'Đồ chơi & Mẹ bé', 'icon': Icons.toys_rounded, 'desc': 'Đồ chơi trẻ em, xe đẩy, bỉm sữa...'},
    {'name': 'Khác', 'icon': Icons.category_rounded, 'desc': 'Các loại vật phẩm và đồ dùng khác...'},
  ];

  Future<void> _pickImage({required bool isPrimary}) async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 80,
      );
      if (pickedFile != null) {
        final bytes = await pickedFile.readAsBytes();
        setState(() {
          if (isPrimary) {
            _imageBytes = bytes;
            _imageName = pickedFile.name;
          } else {
            _detailImageBytes = bytes;
            _detailImageName = pickedFile.name;
          }
        });
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, 'Không thể mở Camera hoặc bị từ chối quyền truy cập: $e');
      }
    }
  }

  // Bắt đầu quá trình quét AI Laser & chuyển sang Step 2
  Future<void> _startAIScanning() async {
    if (_imageBytes == null) {
      AppToast.showWarning(context, 'Vui lòng chụp ảnh thực tế toàn thân món đồ (*)');
      return;
    }

    setState(() {
      _step = 2;
      _scanMessageIndex = 0;
    });

    _scannerController.repeat(reverse: true);

    _scanMessageTimer?.cancel();
    _scanMessageTimer = Timer.periodic(const Duration(milliseconds: 1400), (timer) {
      if (!mounted) return;
      setState(() {
        _scanMessageIndex = (_scanMessageIndex + 1) % _scanMessages.length;
      });
    });

    try {
      final result = await PostApiService().classifyItem(
        imageBytes: _imageBytes!,
        imageName: _imageName ?? 'upload.jpg',
        detailImageBytes: _detailImageBytes,
        detailImageName: _detailImageName,
      );

      _scanMessageTimer?.cancel();
      _scannerController.stop();

      if (!mounted) return;

      if (!result.success) {
        setState(() {
          _step = 1;
        });
        if (result.code == 'NETWORK_ERROR') {
          AppToast.showError(context, result.message);
        } else {
          _showInvalidImageDialog(result.message);
        }
        return;
      }

      if (result.data != null) {
        final data = result.data!;
        setState(() {
          // Tự động gán tên món đồ do Gemini AI thẩm định & nhận diện
          if (data['identified_product'] != null && data['identified_product'].toString().isNotEmpty) {
            _titleController.text = data['identified_product'].toString();
          }
          if (data['suggested_category'] != null && data['suggested_category'].toString().trim().isNotEmpty) {
            _selectedCategory = data['suggested_category'].toString().trim();
          } else {
            _selectedCategory ??= 'Khác';
          }
          if (data['description'] != null && data['description'].toString().isNotEmpty) {
            _descriptionController.text = data['description'].toString();
          }
          if (data['condition_state'] != null && data['condition_state'].toString().isNotEmpty) {
            _userCondition = data['condition_state'].toString();
          }
          if (data['estimated_value'] != null && data['estimated_value'] is num) {
            _aiEstimatedValue = (data['estimated_value'] as num).round();
          }
          _aiPricingBasis = data['pricing_basis']?.toString();
          _aiConfidence = data['confidence']?.toString() ?? 'MEDIUM';
          _detectedBrand = data['brand']?.toString();
          _detectedModel = data['model']?.toString();
          _step = 3; // Chuyển sang Bước 3: Xem lại & Đăng bài
        });

        AppToast.showSuccess(context, '✨ AI đã thẩm định: ${data['identified_product']}');
      }
    } catch (e) {
      _scanMessageTimer?.cancel();
      _scannerController.stop();
      if (mounted) {
        setState(() {
          _step = 1;
        });
        AppToast.showError(context, 'Lỗi khi quét AI: $e');
      }
    }
  }

  void _showInvalidImageDialog(String message) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 26),
            const SizedBox(width: 8),
            Text('Ảnh chưa đạt chuẩn', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: Text(
          message.isNotEmpty
              ? message
              : 'Ảnh của bạn quá mờ hoặc không nhận diện được món đồ. Vui lòng chụp lại ảnh rõ nét, đủ ánh sáng để tiếp tục!',
          style: GoogleFonts.beVietnamPro(fontSize: 13.5, height: 1.4),
        ),
        actions: [
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _pickImage(isPrimary: true);
            },
            icon: const Icon(Icons.camera_alt_rounded, size: 18),
            label: Text('Chụp lại ngay', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F766E),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openMapLocationPicker() async {
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (context) => LocationPickerScreen(
          isMandatory: false,
          initialCity: _selectedCity,
          initialDistrict: _primaryDistrict,
          initialSecondaryDistrict: _secondaryDistrict,
        ),
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _selectedCity = result['city'];
        _primaryDistrict = result['primaryDistrict'] ?? result['district'];
        _secondaryDistrict = result['secondaryDistrict'];
        _selectedDistrict = _primaryDistrict;
      });
    }
  }

  Widget _buildLocationOptionTile({
    required String indexLabel,
    required String district,
    required String city,
    required String subLabel,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFE9F5EF) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? const Color(0xFF0F766E) : Colors.grey.shade300,
            width: isSelected ? 1.8 : 1.2,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFF0F766E) : Colors.grey.shade200,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  indexLabel,
                  style: GoogleFonts.beVietnamPro(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: isSelected ? Colors.white : Colors.black87,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$district, $city',
                    style: GoogleFonts.beVietnamPro(
                      fontSize: 14.5,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                      color: isSelected ? const Color(0xFF0F766E) : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subLabel,
                    style: GoogleFonts.beVietnamPro(
                      fontSize: 11.5,
                      color: isSelected ? const Color(0xFF0F766E).withValues(alpha: 0.8) : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              isSelected ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
              color: isSelected ? const Color(0xFF0F766E) : Colors.grey.shade400,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  void _showLocationPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (BuildContext ctx) {
        final hasLocations = _primaryDistrict != null && _selectedCity != null;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Chọn khu vực đăng bài',
                      style: GoogleFonts.beVietnamPro(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.black87),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const Divider(height: 1),
                const SizedBox(height: 16),

                if (hasLocations) ...[
                  _buildLocationOptionTile(
                    indexLabel: '1',
                    district: _primaryDistrict!,
                    city: _selectedCity!,
                    subLabel: 'Khu vực chính',
                    isSelected: _selectedDistrict == _primaryDistrict,
                    onTap: () {
                      setState(() {
                        _selectedDistrict = _primaryDistrict;
                      });
                      Navigator.pop(ctx);
                    },
                  ),
                  const SizedBox(height: 10),
                  if (_secondaryDistrict != null && _secondaryDistrict!.isNotEmpty) ...[
                    _buildLocationOptionTile(
                      indexLabel: '2',
                      district: _secondaryDistrict!,
                      city: _selectedCity!,
                      subLabel: 'Khu vực lân cận',
                      isSelected: _selectedDistrict == _secondaryDistrict,
                      onTap: () {
                        setState(() {
                          _selectedDistrict = _secondaryDistrict;
                        });
                        Navigator.pop(ctx);
                      },
                    ),
                  ] else ...[
                    GestureDetector(
                      onTap: () async {
                        Navigator.pop(ctx);
                        await _openMapLocationPicker();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: Colors.grey.shade200,
                                shape: BoxShape.circle,
                              ),
                              child: const Center(
                                child: Icon(Icons.add, size: 18, color: Colors.black54),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '+ Thêm Khu vực 2 (Lân cận)',
                                    style: GoogleFonts.beVietnamPro(fontSize: 14, fontWeight: FontWeight.w600, color: const Color(0xFF0F766E)),
                                  ),
                                  Text(
                                    'Mở bản đồ để thêm quận phụ',
                                    style: GoogleFonts.beVietnamPro(fontSize: 11.5, color: Colors.black45),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded, color: Colors.black38, size: 20),
                          ],
                        ),
                      ),
                    ),
                  ],
                ] else ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'Bạn chưa thiết lập khu vực mặc định',
                        style: GoogleFonts.beVietnamPro(color: Colors.black54),
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 18),
                const Divider(height: 1),
                const SizedBox(height: 12),

                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline_rounded, size: 16, color: Colors.black45),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          text: '* Địa chỉ của bạn có thay đổi? Hãy cập nhật lại khu vực trên bản đồ tại đây ',
                          style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.black54, height: 1.4),
                          children: [
                            WidgetSpan(
                              alignment: PlaceholderAlignment.baseline,
                              baseline: TextBaseline.alphabetic,
                              child: GestureDetector(
                                onTap: () async {
                                  Navigator.pop(ctx);
                                  await _openMapLocationPicker();
                                },
                                child: Text(
                                  '[Thay đổi]',
                                  style: GoogleFonts.beVietnamPro(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF0F766E),
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showCategoryPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (BuildContext context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10)),
                ),
                const SizedBox(height: 16),
                Text(
                  'Chọn Danh Mục Đồ Vật',
                  style: GoogleFonts.beVietnamPro(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87),
                ),
                const SizedBox(height: 12),
                const Divider(height: 1),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _categories.length,
                    separatorBuilder: (context, index) => const Divider(height: 1, indent: 64, endIndent: 16),
                    itemBuilder: (context, index) {
                      final cat = _categories[index];
                      final isSelected = _selectedCategory == cat['name'];
                      return ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: isSelected ? Colors.teal.shade50 : Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            cat['icon'] as IconData,
                            color: isSelected ? Colors.teal : Colors.grey.shade700,
                            size: 22,
                          ),
                        ),
                        title: Text(
                          cat['name'] as String,
                          style: GoogleFonts.beVietnamPro(
                            fontSize: 15,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                            color: isSelected ? Colors.teal : Colors.black87,
                          ),
                        ),
                        subtitle: Text(
                          cat['desc'] as String,
                          style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.black54),
                        ),
                        trailing: isSelected ? const Icon(Icons.check_circle_rounded, color: Colors.teal, size: 20) : null,
                        onTap: () {
                          setState(() {
                            _selectedCategory = cat['name'] as String;
                          });
                          Navigator.pop(context);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _submitForm() async {
    if (!_formKey.currentState!.validate() || _imageBytes == null || _selectedDistrict == null || _selectedCategory == null) {
      final msg = _imageBytes == null
          ? 'Vui lòng chụp ảnh toàn thân món đồ (*)'
          : _selectedCategory == null
              ? 'Vui lòng chọn danh mục cho món đồ'
              : 'Vui lòng chụp ảnh và chọn khu vực';
      AppToast.showWarning(context, msg);
      return;
    }

    final token = await AuthSessionService().getToken();
    if (token == null || token.isEmpty) {
      _showDialog('Lỗi', 'Bạn chưa đăng nhập!');
      return;
    }

    setState(() => _isSubmitting = true);

    final locationString = '$_selectedDistrict, $_selectedCity';

    // Phương án A: Chỉ đẩy ảnh THẲNG từ Flutter lên Cloudinary đúng lúc bấm Đăng bài (0% ảnh mồ côi!)
    String? cloudPrimaryUrl;
    String? cloudDetailUrl;
    try {
      final uploaded = await PostApiService().uploadImagesDirectToCloud(
        primaryBytes: _imageBytes!,
        primaryName: _imageName ?? 'upload.jpg',
        detailBytes: _detailImageBytes,
        detailName: _detailImageName,
        token: token,
      );
      cloudPrimaryUrl = uploaded.primaryUrl;
      cloudDetailUrl = uploaded.detailUrl;
    } catch (_) {}

    final result = await PostApiService().uploadItem(
      token: token,
      imageBytes: _imageBytes!,
      imageName: _imageName ?? 'upload.jpg',
      detailImageBytes: _detailImageBytes,
      detailImageName: _detailImageName,
      preUploadedImageUrl: cloudPrimaryUrl,
      preUploadedDetailImageUrl: cloudDetailUrl,
      title: _titleController.text,
      category: _selectedCategory!,
      conditionState: _userCondition,
      description: _descriptionController.text,
      location: locationString,
      aiEstimatedValue: _aiEstimatedValue,
      brand: _detectedBrand,
      model: _detectedModel,
      aiConfidence: _aiConfidence,
      aiPricingBasis: _aiPricingBasis,
    );

    setState(() => _isSubmitting = false);

    if (!mounted) return;

    if (result.success) {
      _resetForm();
      AppToast.showSuccess(context, '✨ Đăng bài thành công!');
      if (widget.onItemCreated != null) {
        widget.onItemCreated!();
      } else if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      }
    } else {
      _showDialog('Lỗi', result.message);
    }
  }

  void _resetForm() {
    _formKey.currentState?.reset();
    _titleController.clear();
    _descriptionController.clear();
    setState(() {
      _step = 1;
      _imageBytes = null;
      _imageName = null;
      _detailImageBytes = null;
      _detailImageName = null;
      _selectedCategory = null;
      _aiEstimatedValue = null;
      _aiPricingBasis = null;
      _aiConfidence = null;
      _detectedBrand = null;
      _detectedModel = null;
      _userCondition = 'Còn rất tốt';
      if (_primaryDistrict != null && _primaryDistrict!.isNotEmpty) {
        _selectedDistrict = _primaryDistrict;
      }
    });
    _loadDefaultLocation();
  }

  void _showDialog(String title, String content) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(title, style: GoogleFonts.beVietnamPro(color: Colors.black87, fontWeight: FontWeight.bold)),
        content: Text(content, style: GoogleFonts.beVietnamPro(color: Colors.black87)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('OK', style: GoogleFonts.beVietnamPro(color: Colors.teal, fontWeight: FontWeight.bold)),
          )
        ],
      ),
    );
  }

  Widget _buildPhotoSlot({
    required String title,
    required String subtitle,
    required bool isRequired,
    required Uint8List? imageBytes,
    required VoidCallback onTap,
    required VoidCallback onRemove,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 180,
          decoration: BoxDecoration(
            color: const Color(0xFFF9FAFB),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: imageBytes != null ? const Color(0xFF0F766E) : Colors.grey.shade300,
              width: imageBytes != null ? 2 : 1.5,
            ),
          ),
          child: Stack(
            children: [
              if (imageBytes != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    width: double.infinity,
                    height: double.infinity,
                    child: Image.memory(imageBytes, fit: BoxFit.cover),
                  ),
                )
              else
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 12),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isRequired ? const Color(0xFFE9F5EF) : Colors.grey.shade200,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            isRequired ? Icons.add_a_photo_rounded : Icons.photo_camera_outlined,
                            size: 28,
                            color: isRequired ? const Color(0xFF0F766E) : Colors.grey.shade700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.beVietnamPro(
                            color: isRequired ? const Color(0xFF0F766E) : Colors.black87,
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.beVietnamPro(
                            color: Colors.black54,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (imageBytes != null)
                Positioned(
                  top: 8,
                  right: 8,
                  child: GestureDetector(
                    onTap: onRemove,
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close, color: Colors.white, size: 16),
                    ),
                  ),
                ),
              if (imageBytes != null)
                Positioned(
                  bottom: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F766E).withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isRequired ? 'Ảnh chính' : 'Ảnh phụ',
                      style: GoogleFonts.beVietnamPro(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // GIAI ĐOẠN 1: MÀN HÌNH KHỞI TẠO TINH GỌN
  // ==========================================
  Widget _buildStep1InitView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 14.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 2 Khung ảnh (Ảnh chính & Ảnh chi tiết chụp trực tiếp qua Camera)
          Text('1. Chụp ảnh thực tế món đồ (*)', style: GoogleFonts.beVietnamPro(fontSize: 14.5, fontWeight: FontWeight.bold, color: Colors.black87)),
          const SizedBox(height: 10),
          Row(
            children: [
              _buildPhotoSlot(
                title: 'Ảnh toàn thân (*)',
                subtitle: 'Camera chụp trực tiếp',
                isRequired: true,
                imageBytes: _imageBytes,
                onTap: () => _pickImage(isPrimary: true),
                onRemove: () => setState(() {
                  _imageBytes = null;
                  _imageName = null;
                }),
              ),
              const SizedBox(width: 12),
              _buildPhotoSlot(
                title: 'Ảnh chi tiết / lỗi',
                subtitle: 'Tem mác, vết xước (Camera)',
                isRequired: false,
                imageBytes: _detailImageBytes,
                onTap: () => _pickImage(isPrimary: false),
                onRemove: () => setState(() {
                  _detailImageBytes = null;
                  _detailImageName = null;
                }),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Banner cơ chế AI tự động trích xuất & khóa thông tin chống gian lận
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDFA),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF99F6E4)),
            ),
            child: Row(
              children: [
                const Icon(Icons.verified_user_rounded, color: Color(0xFF0F766E), size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cơ chế AI tự động hóa & Chống gian lận',
                        style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF0F766E)),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Tiêu đề, mô tả và định giá sẽ do AI tự động nhận diện từ ảnh chụp thực tế và khóa cố định.',
                        style: GoogleFonts.beVietnamPro(fontSize: 11.5, color: const Color(0xFF134E4A), height: 1.3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Nút chọn khu vực
          Text('2. Khu vực cho tặng (*)', style: GoogleFonts.beVietnamPro(fontSize: 14.5, fontWeight: FontWeight.bold, color: Colors.black87)),
          const SizedBox(height: 8),
          _buildSelectableField(
            label: 'Khu vực',
            hintText: 'Chạm để chọn Quận / Thành phố',
            value: _selectedDistrict != null ? '$_selectedDistrict, $_selectedCity' : null,
            onTap: _showLocationPicker,
          ),
          const SizedBox(height: 32),

          // NÚT CHÍNH: [ ✨ THẨM ĐỊNH AI ]
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F766E),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                elevation: 2,
                shadowColor: const Color(0xFF0F766E).withValues(alpha: 0.4),
              ),
              onPressed: _startAIScanning,
              icon: const Icon(Icons.auto_awesome, size: 20),
              label: Text(
                'Thẩm định AI & Tiếp tục',
                style: GoogleFonts.beVietnamPro(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ==========================================
  // GIAI ĐOẠN 2: MÀN HÌNH QUÉT AI LASER SCANNER
  // ==========================================
  Widget _buildStep2ScanningView() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Khung ảnh có hiệu ứng tia laser quét ngang từ trái sang phải
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 340, maxWidth: 360),
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0F766E).withValues(alpha: 0.25),
                    blurRadius: 20,
                    spreadRadius: 4,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Ảnh món đồ người dùng vừa chụp
                    if (_imageBytes != null)
                      Image.memory(_imageBytes!, fit: BoxFit.cover)
                    else
                      Container(color: Colors.grey.shade900),

                    // Lớp phủ mờ công nghệ cao
                    Container(
                      color: const Color(0xFF0F766E).withValues(alpha: 0.12),
                    ),

                    // 4 Góc ngắm Radar (HUD Corner Brackets)
                    Positioned(
                      top: 12,
                      left: 12,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: const BoxDecoration(
                          border: Border(
                            top: BorderSide(color: Color(0xFF10B981), width: 3.5),
                            left: BorderSide(color: Color(0xFF10B981), width: 3.5),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 12,
                      right: 12,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: const BoxDecoration(
                          border: Border(
                            top: BorderSide(color: Color(0xFF10B981), width: 3.5),
                            right: BorderSide(color: Color(0xFF10B981), width: 3.5),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 12,
                      left: 12,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: Color(0xFF10B981), width: 3.5),
                            left: BorderSide(color: Color(0xFF10B981), width: 3.5),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 12,
                      right: 12,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: Color(0xFF10B981), width: 3.5),
                            right: BorderSide(color: Color(0xFF10B981), width: 3.5),
                          ),
                        ),
                      ),
                    ),

                    // THANH QUÉT LASER CHẠY TỪ TRÁI SANG PHẢI (Có hiệu ứng vệt sáng Neon)
                    AnimatedBuilder(
                      animation: _scanAnimation,
                      builder: (context, child) {
                        return LayoutBuilder(
                          builder: (context, constraints) {
                            final width = constraints.maxWidth;
                            final leftPos = _scanAnimation.value * (width - 4);
                            return Stack(
                              children: [
                                // Vệt sáng sau tia laser
                                Positioned(
                                  left: (leftPos - 40).clamp(0.0, width),
                                  width: 44,
                                  top: 0,
                                  bottom: 0,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          Colors.transparent,
                                          const Color(0xFF10B981).withValues(alpha: 0.35),
                                        ],
                                        begin: Alignment.centerLeft,
                                        end: Alignment.centerRight,
                                      ),
                                    ),
                                  ),
                                ),
                                // Tia laser chính
                                Positioned(
                                  left: leftPos,
                                  top: 0,
                                  bottom: 0,
                                  width: 4,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF34D399),
                                      borderRadius: BorderRadius.circular(2),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Color(0xFF10B981),
                                          blurRadius: 12,
                                          spreadRadius: 3,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        );
                      },
                    ),

                    // Huy hiệu ảnh phụ nhỏ góc dưới bên phải (nếu có)
                    if (_detailImageBytes != null)
                      Positioned(
                        bottom: 16,
                        right: 16,
                        child: Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFF10B981), width: 2),
                            boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 6)],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.memory(_detailImageBytes!, fit: BoxFit.cover),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 28),

            // Icon AI xoay phát sáng
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFE9F5EF),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0F766E).withValues(alpha: 0.15),
                    blurRadius: 10,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: const Icon(Icons.auto_awesome, color: Color(0xFF0F766E), size: 28),
            ),
            const SizedBox(height: 16),

            // Tiêu đề
            Text(
              'AI Đang Thẩm Định Món Đồ...',
              style: GoogleFonts.beVietnamPro(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87),
            ),
            const SizedBox(height: 8),

            // Dòng chữ trạng thái động
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: Text(
                _scanMessages[_scanMessageIndex],
                key: ValueKey<int>(_scanMessageIndex),
                textAlign: TextAlign.center,
                style: GoogleFonts.beVietnamPro(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF0F766E),
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Thanh Linear Progress Bar mượt mà
            SizedBox(
              width: 200,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: const LinearProgressIndicator(
                  minHeight: 6,
                  backgroundColor: Color(0xFFE5E7EB),
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0F766E)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // GIAI ĐOẠN 3: MÀN HÌNH XEM LẠI & ĐĂNG BÀI
  // ==========================================
  Widget _buildStep3ReviewView() {
    return Form(
      key: _formKey,
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Hiển thị các bức ảnh đã chụp (cao rộng rõ nét hơn)
                  if (_imageBytes != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 18),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 188,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: Colors.grey.shade200),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.04),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(15),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.memory(_imageBytes!, fit: BoxFit.cover),
                                    Positioned(
                                      bottom: 8,
                                      left: 8,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF0F766E).withValues(alpha: 0.88),
                                          borderRadius: BorderRadius.circular(7),
                                        ),
                                        child: Text(
                                          'Ảnh toàn thân',
                                          style: GoogleFonts.beVietnamPro(
                                            color: Colors.white,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (_detailImageBytes != null) ...[
                            const SizedBox(width: 12),
                            Expanded(
                              child: Container(
                                height: 188,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: Colors.grey.shade200),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.04),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(15),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Image.memory(_detailImageBytes!, fit: BoxFit.cover),
                                      Positioned(
                                        bottom: 8,
                                        left: 8,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(alpha: 0.78),
                                            borderRadius: BorderRadius.circular(7),
                                          ),
                                          child: Text(
                                            'Ảnh chi tiết',
                                            style: GoogleFonts.beVietnamPro(
                                              color: Colors.white,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                  // Thẻ tóm tắt duy nhất toàn bộ thông tin cố định do AI thẩm định
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 18),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE5E7EB), width: 1.2),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header: Thẩm định AI + Giá trị ước tính
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F766E).withValues(alpha: 0.09),
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(17)),
                            border: const Border(
                              bottom: BorderSide(color: Color(0xFFE5E7EB), width: 1),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0F766E).withValues(alpha: 0.15),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.auto_awesome, color: Color(0xFF0F766E), size: 19),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Thẩm định AI',
                                  style: GoogleFonts.beVietnamPro(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF0F766E),
                                  ),
                                ),
                              ),
                              if (_aiEstimatedValue != null && _aiEstimatedValue! > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0F766E),
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: Text(
                                    '${_formatCurrency(_aiEstimatedValue!)} đ',
                                    style: GoogleFonts.beVietnamPro(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),

                        // Nội dung cố định: Tên + Danh mục + Tình trạng + Mô tả đầy đủ
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _titleController.text.trim().isNotEmpty
                                    ? _titleController.text.trim()
                                    : 'Món đồ chia sẻ',
                                style: GoogleFonts.beVietnamPro(
                                  fontSize: 18.5,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black87,
                                  height: 1.3,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFD1D5DB)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.category_outlined, size: 15, color: Color(0xFF0F766E)),
                                        const SizedBox(width: 6),
                                        Text(
                                          _selectedCategory ?? 'Khác',
                                          style: GoogleFonts.beVietnamPro(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.grey.shade800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFD1D5DB)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.verified_outlined, size: 15, color: Colors.grey.shade700),
                                        const SizedBox(width: 6),
                                        Text(
                                          _userCondition,
                                          style: GoogleFonts.beVietnamPro(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.grey.shade800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (_detectedBrand != null && _detectedBrand!.trim().isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFECFDF5),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: const Color(0xFFA7F3D0)),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.sell_outlined, size: 15, color: Color(0xFF0F766E)),
                                          const SizedBox(width: 6),
                                          Text(
                                            _detectedBrand!.trim(),
                                            style: GoogleFonts.beVietnamPro(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                              color: const Color(0xFF0F766E),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                              if (_descriptionController.text.trim().isNotEmpty) ...[
                                const SizedBox(height: 14),
                                Divider(height: 1, color: Colors.grey.shade300),
                                const SizedBox(height: 12),
                                Text(
                                  'Mô tả chi tiết',
                                  style: GoogleFonts.beVietnamPro(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _descriptionController.text.trim(),
                                  style: GoogleFonts.beVietnamPro(
                                    fontSize: 15,
                                    color: Colors.grey.shade800,
                                    height: 1.55,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Phần người dùng chọn: Khu vực nhận đồ
                  _buildSelectableField(
                    label: 'Khu vực',
                    hintText: 'Chạm để chọn Quận/Thành phố',
                    value: _selectedDistrict != null ? '$_selectedDistrict, $_selectedCity' : null,
                    onTap: _showLocationPicker,
                  ),
                ],
              ),
            ),
          ),

          // Nút Đăng bài ghim gọn ở đáy màn hình, loại bỏ khoảng trắng thừa
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Colors.grey.shade200, width: 1)),
            ),
            child: SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F766E),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  elevation: 1,
                ),
                onPressed: _submitForm,
                child: Text(
                  'Đăng bài lên Trang chủ',
                  style: GoogleFonts.beVietnamPro(
                    color: Colors.white,
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 1,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_step == 3) {
          setState(() => _step = 1);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          title: Text(
            _step == 2
                ? 'Quét Thẩm Định AI'
                : (_step == 3 ? 'Xem Lại & Đăng Bài' : 'Đăng Đồ Chia Sẻ'),
            style: GoogleFonts.beVietnamPro(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 18),
          ),
          leading: _step == 3
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.black87, size: 18),
                  onPressed: () => setState(() => _step = 1),
                )
              : null,
          iconTheme: const IconThemeData(color: Colors.black87),
          centerTitle: true,
        ),
        body: _isSubmitting
            ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const CircularProgressIndicator(color: Color(0xFF0F766E)),
                    const SizedBox(height: 16),
                    Text('Đang đăng bài lên Trang chủ...', style: GoogleFonts.beVietnamPro(color: const Color(0xFF0F766E), fontWeight: FontWeight.w600)),
                  ],
                ),
              )
            : (_step == 1
                ? _buildStep1InitView()
                : (_step == 2 ? _buildStep2ScanningView() : _buildStep3ReviewView())),
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label, {
    int maxLines = 1,
    bool readOnly = false,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      readOnly: readOnly,
      enabled: !readOnly,
      style: GoogleFonts.beVietnamPro(
        color: readOnly ? Colors.grey.shade700 : Colors.black87,
        fontWeight: readOnly ? FontWeight.w500 : FontWeight.normal,
        fontSize: 14.5,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.beVietnamPro(color: Colors.grey.shade600, fontSize: 13),
        filled: true,
        fillColor: readOnly ? const Color(0xFFF3F4F6) : Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: readOnly ? const Color(0xFFE5E7EB) : Colors.grey.shade300),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF0F766E)),
        ),
      ),
      validator: (value) => (value == null || value.trim().isEmpty) && label != 'Mô tả chi tiết'
          ? 'Chưa có thông tin $label từ ảnh chụp AI'
          : null,
    );
  }

  Widget _buildLockedValueField({
    required String label,
    required String value,
  }) {
    return TextFormField(
      key: ValueKey('locked_${label}_$value'),
      initialValue: value,
      readOnly: true,
      enabled: false,
      style: GoogleFonts.beVietnamPro(
        color: Colors.grey.shade700,
        fontWeight: FontWeight.w500,
        fontSize: 14.5,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.beVietnamPro(color: Colors.grey.shade600, fontSize: 13),
        filled: true,
        fillColor: const Color(0xFFF3F4F6),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
        ),
      ),
    );
  }

  Widget _buildSelectableField({
    required String label,
    required String hintText,
    required String? value,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AbsorbPointer(
        child: TextFormField(
          key: ValueKey(value),
          initialValue: value ?? '',
          style: GoogleFonts.beVietnamPro(color: Colors.black87, fontWeight: FontWeight.w500),
          decoration: InputDecoration(
            labelText: label,
            hintText: hintText,
            hintStyle: GoogleFonts.beVietnamPro(color: Colors.black38, fontSize: 14),
            labelStyle: GoogleFonts.beVietnamPro(color: Colors.grey[500]),
            floatingLabelBehavior: FloatingLabelBehavior.auto,
            filled: true,
            fillColor: Colors.white,
            suffixIcon: const Icon(Icons.arrow_drop_down, color: Colors.black54),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey[300]!)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey[300]!)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF0F766E))),
          ),
        ),
      ),
    );
  }
}
