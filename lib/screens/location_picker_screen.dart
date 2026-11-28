import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:flutter_application_1/services/location_service.dart';
import 'package:flutter_application_1/utils/location_coordinates.dart';
import 'package:flutter_application_1/widgets/app_toast.dart';

class LocationPickerScreen extends StatefulWidget {
  final bool isMandatory; // Bắt buộc chọn nếu từ chối GPS ban đầu
  final String? initialCity;
  final String? initialDistrict;
  final String? initialSecondaryDistrict;

  const LocationPickerScreen({
    super.key,
    this.isMandatory = false,
    this.initialCity,
    this.initialDistrict,
    this.initialSecondaryDistrict,
  });

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> with TickerProviderStateMixin {
  late final MapController _mapController;
  
  String _selectedCity = 'Đà Nẵng';
  String _primaryDistrict = 'Cẩm Lệ';  // Khu vực 1: Cố định bắt buộc, KHÔNG THỂ XÓA
  String? _secondaryDistrict;           // Khu vực 2: Tuỳ chọn, có thể thêm / xóa
  int _activeSlot = 1;                  // 1: Đang xem/chọn Khu vực 1, 2: Đang xem/chọn Khu vực 2

  LatLng _currentCenter = const LatLng(16.0232, 108.2045);
  double _currentZoom = 13.0;
  bool _isLocating = false;

  // Dữ liệu đầy đủ 63 Tỉnh/Thành & Quận/Huyện
  static Map<String, List<String>> get _vietnamLocations => LocationCoordinates.vietnamLocations;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();

    if (widget.initialCity != null && widget.initialCity!.isNotEmpty) {
      _selectedCity = widget.initialCity!;
    }
    
    final available = _vietnamLocations[_selectedCity] ?? [];
    if (widget.initialDistrict != null && widget.initialDistrict!.isNotEmpty) {
      _primaryDistrict = widget.initialDistrict!;
    } else if (available.isNotEmpty) {
      _primaryDistrict = available.first;
    }

    if (widget.initialSecondaryDistrict != null && widget.initialSecondaryDistrict!.isNotEmpty) {
      _secondaryDistrict = widget.initialSecondaryDistrict;
    }

    _loadExistingSavedIfAvailable();
  }



  Future<void> _loadExistingSavedIfAvailable() async {
    if (widget.initialDistrict == null) {
      final saved = await LocationService.getSavedLocation();
      if (saved != null && mounted) {
        setState(() {
          if (saved['city'] != null && saved['city']!.isNotEmpty) {
            _selectedCity = saved['city']!;
          }
          if (saved['primaryDistrict'] != null && saved['primaryDistrict']!.isNotEmpty) {
            _primaryDistrict = saved['primaryDistrict']!;
          }
          if (saved['secondaryDistrict'] != null && saved['secondaryDistrict']!.isNotEmpty) {
            _secondaryDistrict = saved['secondaryDistrict']!;
          }
        });
      }
    }
    _updateCoordinatesAndCenter(animate: false);
  }

  /// Cập nhật tức thì tâm bản đồ vào tọa độ chuẩn xác của Quận (Giải pháp 1 Grab/ShopeeFood)
  void _updateCoordinatesAndCenter({bool animate = false}) {
    final targetDistrict = (_activeSlot == 2 && _secondaryDistrict != null)
        ? _secondaryDistrict!
        : _primaryDistrict;

    final targetCenter = LocationCoordinates.getCoordinates(_selectedCity, targetDistrict);
    const targetZoom = 13.0;

    setState(() {
      _currentCenter = targetCenter;
      _currentZoom = targetZoom;
    });

    if (animate) {
      _animatedMapMove(targetCenter, targetZoom);
    }
  }

  void _animatedMapMove(LatLng destLocation, double destZoom) {
    final latTween = Tween<double>(begin: _mapController.camera.center.latitude, end: destLocation.latitude);
    final lngTween = Tween<double>(begin: _mapController.camera.center.longitude, end: destLocation.longitude);
    final zoomTween = Tween<double>(begin: _mapController.camera.zoom, end: destZoom);

    final controller = AnimationController(duration: const Duration(milliseconds: 500), vsync: this);
    final Animation<double> animation = CurvedAnimation(parent: controller, curve: Curves.easeInOutCubic);

    controller.addListener(() {
      _mapController.move(
        LatLng(latTween.evaluate(animation), lngTween.evaluate(animation)),
        zoomTween.evaluate(animation),
      );
    });

    animation.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        controller.dispose();
      }
    });

    controller.forward();
  }

  Future<void> _handleGetCurrentLocation() async {
    setState(() => _isLocating = true);
    AppToast.showInfo(context, 'Đang dò vị trí GPS...', isLoading: true);

    try {
      final detected = await LocationService.detectCurrentLocation();
      if (detected != null && mounted) {
        final detectedCity = detected['city'] ?? _selectedCity;
        final detectedDistrict = detected['district'];

        setState(() {
          _selectedCity = detectedCity;
          if (detectedDistrict != null && detectedDistrict.isNotEmpty) {
            _primaryDistrict = detectedDistrict;
          }
          _secondaryDistrict = null; // Reset khu vực 2 khi lấy GPS
          _activeSlot = 1;
        });

        _updateCoordinatesAndCenter(animate: true);
        AppToast.showSuccess(context, 'Đã nhận diện: ${detected['locationString']}');
      } else if (mounted) {
        AppToast.showWarning(context, 'Không thể lấy GPS. Vui lòng bật vị trí hoặc chọn khu vực thủ công.');
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, 'Lỗi định vị: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isLocating = false);
      }
    }
  }

  void _showSelectDistrictModal({required bool isPrimary}) {
    final availableDistricts = _vietnamLocations[_selectedCity] ?? [];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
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
                      isPrimary ? 'Đổi Khu vực 1 (Chính)' : 'Chọn Khu vực 2 (Lân cận)',
                      style: GoogleFonts.beVietnamPro(fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const Divider(height: 1),
                const SizedBox(height: 8),
                Text(
                  isPrimary
                      ? 'Khu vực chính bạn muốn giao dịch (cố định bắt buộc)'
                      : 'Khu vực phụ lân cận để bạn mở rộng phạm vi giao dịch',
                  style: GoogleFonts.beVietnamPro(fontSize: 12.5, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView.separated(
                    itemCount: availableDistricts.length,
                    separatorBuilder: (context, index) => const Divider(height: 1),
                    itemBuilder: (ctx, index) {
                      final district = availableDistricts[index];
                      final isCurrentPrimary = _primaryDistrict == district;
                      final isCurrentSecondary = _secondaryDistrict == district;
                      final isSelected = isPrimary ? isCurrentPrimary : isCurrentSecondary;

                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        title: Text(
                          district,
                          style: GoogleFonts.beVietnamPro(
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            color: isSelected ? const Color(0xFF0F766E) : Colors.black87,
                          ),
                        ),
                        trailing: isSelected
                            ? const Icon(Icons.radio_button_checked, color: Color(0xFF0F766E))
                            : const Icon(Icons.radio_button_unchecked, color: Colors.grey),
                        onTap: () {
                          Navigator.pop(ctx);
                          setState(() {
                            if (isPrimary) {
                              _primaryDistrict = district;
                              _activeSlot = 1;
                              if (_secondaryDistrict == district) {
                                _secondaryDistrict = null;
                              }
                            } else {
                              if (_primaryDistrict == district) {
                                AppToast.showWarning(context, '$district đã được chọn làm Khu vực 1');
                                return;
                              }
                              _secondaryDistrict = district;
                              _activeSlot = 2;
                            }
                          });
                          _updateCoordinatesAndCenter(animate: true);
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

  void _showCityPickerModal() {
    final cities = _vietnamLocations.keys.toList();

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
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
                      'Chọn Tỉnh / Thành phố',
                      style: GoogleFonts.beVietnamPro(fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const Divider(height: 1),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView.separated(
                    itemCount: cities.length,
                    separatorBuilder: (context, index) => const Divider(height: 1),
                    itemBuilder: (ctx, index) {
                      final city = cities[index];
                      final isSelected = city == _selectedCity;
                      return ListTile(
                        title: Text(
                          city,
                          style: GoogleFonts.beVietnamPro(
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            color: isSelected ? const Color(0xFF0F766E) : Colors.black87,
                          ),
                        ),
                        trailing: isSelected
                            ? const Icon(Icons.check_circle_rounded, color: Color(0xFF0F766E))
                            : null,
                        onTap: () {
                          Navigator.pop(ctx);
                          setState(() {
                            _selectedCity = city;
                            final defDistricts = _vietnamLocations[city];
                            _primaryDistrict = (defDistricts != null && defDistricts.isNotEmpty)
                                ? defDistricts.first
                                : 'Quận trung tâm';
                            _secondaryDistrict = null; // Reset khu vực 2 khi đổi tỉnh
                            _activeSlot = 1;
                          });
                          _updateCoordinatesAndCenter(animate: true);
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

  Future<void> _handleApply() async {
    final List<String> activeDistricts = [_primaryDistrict];
    if (_secondaryDistrict != null && _secondaryDistrict!.isNotEmpty) {
      activeDistricts.add(_secondaryDistrict!);
    }

    await LocationService.saveUserLocation(_selectedCity, _primaryDistrict, _secondaryDistrict);
    await LocationService.setPromptedPermission();

    if (mounted) {
      Navigator.pop(context, {
        'city': _selectedCity,
        'district': _primaryDistrict,
        'primaryDistrict': _primaryDistrict,
        'secondaryDistrict': _secondaryDistrict,
        'districts': activeDistricts,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeDistrict = (_activeSlot == 2 && _secondaryDistrict != null)
        ? _secondaryDistrict!
        : _primaryDistrict;

    // Tọa độ chuẩn xác tuyệt đối của Quận đang kích hoạt
    final LatLng activePos = LocationCoordinates.getCoordinates(_selectedCity, activeDistrict);

    // 1. Lớp Vùng phủ sóng Radar mờ ảo phong cách Grab / ShopeeFood (2 tầng bán kính)
    final List<CircleMarker> circleLayers = [
      // Vòng ngoài: Vùng bao quát quận (~2600m)
      CircleMarker(
        point: activePos,
        color: const Color(0xFF0F766E).withValues(alpha: 0.08),
        borderColor: const Color(0xFF0F766E).withValues(alpha: 0.28),
        borderStrokeWidth: 1.5,
        radius: 2600,
        useRadiusInMeter: true,
      ),
      // Vòng trong: Vùng lõi trung tâm (~1200m)
      CircleMarker(
        point: activePos,
        color: const Color(0xFF0F766E).withValues(alpha: 0.18),
        borderColor: const Color(0xFF0F766E).withValues(alpha: 0.45),
        borderStrokeWidth: 1.5,
        radius: 1200,
        useRadiusInMeter: true,
      ),
    ];

    // 2. Ghim trung tâm chuẩn xác: Chấm định vị mặt đất + Thẻ nhãn chỉ thẳng vào tâm
    final markers = [
      // 2.1. Chấm tròn định vị mặt đất (Ground Anchor Dot) cắm chuẩn 100% tại activePos
      Marker(
        point: activePos,
        width: 14,
        height: 14,
        alignment: Alignment.center,
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF0F766E),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
        ),
      ),

      // 2.2. Thẻ nhãn nổi bật có mũi tên chỉ thẳng vào chấm tâm
      Marker(
        point: activePos,
        width: 160,
        height: 46,
        alignment: const Alignment(0, -1.35),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF0F766E),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.28),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: Color(0xFF34D399),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$_activeSlot. $activeDistrict',
                    style: GoogleFonts.beVietnamPro(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            CustomPaint(
              size: const Size(10, 5),
              painter: _TrianglePainter(color: const Color(0xFF0F766E)),
            ),
          ],
        ),
      ),
    ];

    return PopScope(
      canPop: !widget.isMandatory,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Stack(
          children: [
            // 1. Bản đồ Google Maps Tiếng Việt chuẩn HD (Google Roadmap Tiles)
            Positioned.fill(
              bottom: 290, // Chừa không gian cho bottom panel
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _currentCenter,
                  initialZoom: _currentZoom,
                  minZoom: 4.0,
                  maxZoom: 20.0,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all,
                  ),
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://mt{s}.google.com/vt/lyrs=m&x={x}&y={y}&z={z}&hl=vi',
                    subdomains: const ['0', '1', '2', '3'],
                    userAgentPackageName: 'com.reconnect.app',
                  ),
                  CircleLayer(circles: circleLayers),
                  MarkerLayer(markers: markers),
                ],
              ),
            ),

            // Nút điều khiển Phóng to / Thu nhỏ & Căn giữa nổi trên bản đồ
            Positioned(
              right: 16,
              bottom: 305,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Nút Căn giữa (Recenter vào Ghim hiện tại)
                  GestureDetector(
                    onTap: () {
                      _animatedMapMove(activePos, 13.0);
                    },
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.15),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.my_location_rounded,
                        color: Color(0xFF0F766E),
                        size: 22,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Cụm nút Phóng to / Thu nhỏ (+ / -)
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Nút Phóng to (+)
                        GestureDetector(
                          onTap: () {
                            final currentZoom = _mapController.camera.zoom;
                            if (currentZoom < 19.0) {
                              _animatedMapMove(_mapController.camera.center, currentZoom + 1.0);
                            }
                          },
                          child: const SizedBox(
                            width: 44,
                            height: 44,
                            child: Icon(
                              Icons.add_rounded,
                              color: Color(0xFF0F766E),
                              size: 24,
                            ),
                          ),
                        ),
                        Container(
                          width: 28,
                          height: 1,
                          color: Colors.grey.shade200,
                        ),
                        // Nút Thu nhỏ (-)
                        GestureDetector(
                          onTap: () {
                            final currentZoom = _mapController.camera.zoom;
                            if (currentZoom > 4.0) {
                              _animatedMapMove(_mapController.camera.center, currentZoom - 1.0);
                            }
                          },
                          child: const SizedBox(
                            width: 44,
                            height: 44,
                            child: Icon(
                              Icons.remove_rounded,
                              color: Color(0xFF0F766E),
                              size: 24,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Nút Back trên đầu bản đồ (nếu không bắt buộc)
            Positioned(
              top: MediaQuery.of(context).padding.top + 12,
              left: 16,
              child: GestureDetector(
                onTap: () {
                  if (!widget.isMandatory) {
                    Navigator.pop(context);
                  } else {
                    AppToast.showInfo(context, 'Vui lòng chọn khu vực để bắt đầu khám phá đồ cũ');
                  }
                },
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Icon(
                    widget.isMandatory ? Icons.location_on_rounded : Icons.arrow_back_ios_new_rounded,
                    color: const Color(0xFF0F766E),
                    size: 20,
                  ),
                ),
              ),
            ),

            // 2. Bảng điều khiển chọn khu vực (Bottom Control Panel)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 20,
                      offset: const Offset(0, -6),
                    ),
                  ],
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Nút 1: Lấy vị trí hiện tại (GPS Toggle)
                      GestureDetector(
                        onTap: _isLocating ? null : _handleGetCurrentLocation,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade50,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          child: Row(
                            children: [
                              _isLocating
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Color(0xFF0F766E),
                                      ),
                                    )
                                  : const Icon(Icons.gps_fixed_rounded, color: Color(0xFF0F766E), size: 18),
                              const SizedBox(width: 10),
                              Text(
                                'Lấy vị trí hiện tại qua GPS',
                                style: GoogleFonts.beVietnamPro(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black87,
                                ),
                              ),
                              const Spacer(),
                              const Icon(Icons.chevron_right_rounded, color: Colors.grey, size: 20),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Tỉnh / Thành phố hiện tại
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.location_city_rounded, size: 18, color: Color(0xFF0F766E)),
                              const SizedBox(width: 6),
                              Text(
                                'Tỉnh / Thành phố: ',
                                style: GoogleFonts.beVietnamPro(fontSize: 13.5, color: Colors.grey.shade600),
                              ),
                              GestureDetector(
                                onTap: _showCityPickerModal,
                                child: Text(
                                  _selectedCity,
                                  style: GoogleFonts.beVietnamPro(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF0F766E),
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          GestureDetector(
                            onTap: _showCityPickerModal,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE9F5EF),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Đổi tỉnh',
                                style: GoogleFonts.beVietnamPro(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF0F766E),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // HÀNG CỐ ĐỊNH 2 NÚT KHU VỰC (Khu vực 1 Bắt buộc & Khu vực 2 Tuỳ chọn)
                      Row(
                        children: [
                          // NÚT 1: KHU VỰC CHÍNH (Cố định, không thể xóa)
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                if (_activeSlot != 1) {
                                  setState(() => _activeSlot = 1);
                                  _updateCoordinatesAndCenter(animate: true);
                                } else {
                                  _showSelectDistrictModal(isPrimary: true);
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                                decoration: BoxDecoration(
                                  color: _activeSlot == 1 ? const Color(0xFFE9F5EF) : Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: _activeSlot == 1 ? const Color(0xFF0F766E) : Colors.grey.shade300,
                                    width: _activeSlot == 1 ? 1.8 : 1.2,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      _activeSlot == 1 ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                                      color: _activeSlot == 1 ? const Color(0xFF0F766E) : Colors.grey.shade400,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'Khu vực 1',
                                            style: GoogleFonts.beVietnamPro(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: _activeSlot == 1 ? const Color(0xFF0F766E) : Colors.grey.shade600,
                                            ),
                                          ),
                                          Text(
                                            _primaryDistrict,
                                            style: GoogleFonts.beVietnamPro(
                                              fontSize: 13,
                                              fontWeight: FontWeight.bold,
                                              color: _activeSlot == 1 ? const Color(0xFF0F766E) : Colors.black87,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    GestureDetector(
                                      onTap: () => _showSelectDistrictModal(isPrimary: true),
                                      child: const Padding(
                                        padding: EdgeInsets.only(left: 2),
                                        child: Icon(Icons.edit_outlined, color: Color(0xFF0F766E), size: 16),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),

                          // NÚT 2: KHU VỰC PHỤ / LÂN CẬN (Tuỳ chọn, có thể xóa gỡ)
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                if (_secondaryDistrict == null) {
                                  _showSelectDistrictModal(isPrimary: false);
                                } else if (_activeSlot != 2) {
                                  setState(() => _activeSlot = 2);
                                  _updateCoordinatesAndCenter(animate: true);
                                } else {
                                  _showSelectDistrictModal(isPrimary: false);
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                                decoration: BoxDecoration(
                                  color: (_activeSlot == 2 && _secondaryDistrict != null)
                                      ? const Color(0xFFE9F5EF)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: (_activeSlot == 2 && _secondaryDistrict != null)
                                        ? const Color(0xFF0F766E)
                                        : Colors.grey.shade300,
                                    width: (_activeSlot == 2 && _secondaryDistrict != null) ? 1.8 : 1.2,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      _secondaryDistrict == null
                                          ? Icons.add_circle_outline_rounded
                                          : (_activeSlot == 2 ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                                      color: (_activeSlot == 2 && _secondaryDistrict != null)
                                          ? const Color(0xFF0F766E)
                                          : Colors.grey.shade400,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'Khu vực 2',
                                            style: GoogleFonts.beVietnamPro(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: (_activeSlot == 2 && _secondaryDistrict != null)
                                                  ? const Color(0xFF0F766E)
                                                  : Colors.grey.shade600,
                                            ),
                                          ),
                                          Text(
                                            _secondaryDistrict ?? 'Thêm quận 2',
                                            style: GoogleFonts.beVietnamPro(
                                              fontSize: 13,
                                              fontWeight: _secondaryDistrict != null ? FontWeight.bold : FontWeight.w500,
                                              color: _secondaryDistrict != null
                                                  ? ((_activeSlot == 2) ? const Color(0xFF0F766E) : Colors.black87)
                                                  : Colors.grey.shade500,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (_secondaryDistrict != null)
                                      GestureDetector(
                                        onTap: () {
                                          setState(() {
                                            _secondaryDistrict = null;
                                            _activeSlot = 1;
                                          });
                                          _updateCoordinatesAndCenter(animate: true);
                                        },
                                        child: const Padding(
                                          padding: EdgeInsets.only(left: 2),
                                          child: Icon(Icons.cancel, color: Colors.black45, size: 18),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Nút Áp dụng to bản
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0F766E),
                            foregroundColor: Colors.white,
                            elevation: 2,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: _handleApply,
                          child: Text(
                            'Áp dụng',
                            style: GoogleFonts.beVietnamPro(
                              fontSize: 15.5,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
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
        ),
      ),
    );
  }
}

class _TrianglePainter extends CustomPainter {
  final Color color;
  const _TrianglePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _TrianglePainter oldDelegate) => oldDelegate.color != color;
}
