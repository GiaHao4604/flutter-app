import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:location/location.dart' as loc;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_application_1/utils/location_coordinates.dart';

class LocationService {
  static const String _keyCity = 'user_detected_city';
  static const String _keyDistrict = 'user_detected_district';
  static const String _keySecondaryDistrict = 'user_secondary_district';
  static const String _keyLocation = 'user_detected_location';

  // 63 Tỉnh/Thành phố chuẩn của Việt Nam để so khớp chuẩn hóa
  static const List<String> vietnamCities = [
    'Hà Nội', 'Hồ Chí Minh', 'Đà Nẵng', 'Hải Phòng', 'Cần Thơ',
    'An Giang', 'Bà Rịa - Vũng Tàu', 'Bắc Giang', 'Bắc Kạn', 'Bạc Liêu',
    'Bắc Ninh', 'Bến Tre', 'Bình Định', 'Bình Dương', 'Bình Phước',
    'Bình Thuận', 'Cà Mau', 'Cao Bằng', 'Đắk Lắk', 'Đắk Nông',
    'Điện Biên', 'Đồng Nai', 'Đồng Tháp', 'Gia Lai', 'Hà Giang',
    'Hà Nam', 'Hà Tĩnh', 'Hải Dương', 'Hậu Giang', 'Hòa Bình',
    'Hưng Yên', 'Khánh Hòa', 'Kiên Giang', 'Kon Tum', 'Lai Châu',
    'Lâm Đồng', 'Lạng Sơn', 'Lào Cai', 'Long An', 'Nam Định',
    'Nghệ An', 'Ninh Bình', 'Ninh Thuận', 'Phú Thọ', 'Phú Yên',
    'Quảng Bình', 'Quảng Nam', 'Quảng Ngãi', 'Quảng Ninh', 'Quảng Trị',
    'Sóc Trăng', 'Sơn La', 'Tây Ninh', 'Thái Bình', 'Thái Nguyên',
    'Thanh Hóa', 'Thừa Thiên Huế', 'Tiền Giang', 'Trà Vinh', 'Tuyên Quang',
    'Vĩnh Long', 'Vĩnh Phúc', 'Yên Bái'
  ];

  /// Chuẩn hóa chuỗi tìm kiếm (bỏ dấu, chuyển chữ thường)
  static String _normalize(String input) {
    var str = input.toLowerCase().trim();
    // Bỏ các từ tiền tố thông dụng
    str = str.replaceAll('thành phố', '').replaceAll('tp.', '').replaceAll('tp', '');
    str = str.replaceAll('tỉnh', '').replaceAll('quận', '').replaceAll('huyện', '').replaceAll('thị xã', '');
    str = str.replaceAll(RegExp(r'\s+'), ' ').trim();

    const withDiacritics = 'áàảãạăắằẳẵặâấầẩẫậéèẻẽẹêếềểễệíìỉĩịóòỏõọôốồổỗộơớờởỡợúùủũụưứừửữựýỳỷỹỵđ';
    const withoutDiacritics = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
    for (int i = 0; i < withDiacritics.length; i++) {
      str = str.replaceAll(withDiacritics[i], withoutDiacritics[i]);
    }
    return str.trim();
  }

  /// Tìm Tỉnh/Thành phố chuẩn từ chuỗi địa chỉ
  static String? matchCity(String rawText) {
    if (rawText.isEmpty) return null;
    final normalizedRaw = _normalize(rawText);

    // Kiểm tra các trường hợp đặc biệt (TP.HCM / Sài Gòn)
    if (normalizedRaw.contains('ho chi minh') ||
        normalizedRaw.contains('hcm') ||
        normalizedRaw.contains('sai gon') ||
        normalizedRaw.contains('hcmc')) {
      return 'Hồ Chí Minh';
    }
    if (normalizedRaw.contains('ha noi') || normalizedRaw.contains('hn')) {
      return 'Hà Nội';
    }
    if (normalizedRaw.contains('da nang')) {
      return 'Đà Nẵng';
    }

    for (final city in vietnamCities) {
      final normalizedCity = _normalize(city);
      if (normalizedRaw.contains(normalizedCity) || normalizedCity.contains(normalizedRaw)) {
        return city;
      }
    }
    return null;
  }

  /// Tìm Tỉnh/Thành phố gần nhất theo tọa độ GPS (Dự phòng thông minh khi Geocoder offline)
  static String findNearestCityByCoordinates(double lat, double lng) {
    String bestCity = 'Đà Nẵng';
    double minDistanceSquared = double.infinity;

    LocationCoordinates.cityCoordinates.forEach((city, centerLatLng) {
      final dLat = lat - centerLatLng.latitude;
      final dLng = lng - centerLatLng.longitude;
      final distSq = dLat * dLat + dLng * dLng;
      if (distSq < minDistanceSquared) {
        minDistanceSquared = distSq;
        bestCity = city;
      }
    });

    return bestCity;
  }

  static Future<Map<String, String>?>? _ongoingDetection;

  /// Yêu cầu quyền và lấy vị trí GPS hiện tại chuẩn xác.
  /// Sử dụng cơ chế Future Singleton để đảm bảo không bao giờ bị kích hoạt 2 popup cùng lúc.
  static Future<Map<String, String>?> detectCurrentLocation() {
    if (_ongoingDetection != null) {
      debugPrint('[LocationService] Reusing ongoing GPS detection request...');
      return _ongoingDetection!;
    }
    _ongoingDetection = _performDetection();
    return _ongoingDetection!;
  }

  static Future<Map<String, String>?> _performDetection() async {
    try {
      final loc.Location locationPlugin = loc.Location();
      bool serviceEnabled = await locationPlugin.serviceEnabled();

      if (!serviceEnabled) {
        // Gọi popup Google Play Services (1-chạm bật GPS)
        try {
          serviceEnabled = await locationPlugin.requestService();
        } catch (_) {}

        // Nếu vẫn tắt (người dùng từ chối) → return null, không hiện thêm gì
        if (!serviceEnabled) {
          debugPrint('[LocationService] GPS is disabled on device');
          return null;
        }
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        debugPrint('[LocationService] Location permission was denied');
        return null;
      }

      // Lấy tọa độ GPS thực tế từ thiết bị
      Position? position = await Geolocator.getLastKnownPosition();
      if (position == null) {
        try {
          position = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 6),
            ),
          );
        } catch (posErr) {
          debugPrint('[LocationService getCurrentPosition Error] $posErr');
        }
      }

      if (position == null) {
        debugPrint('[LocationService] Could not acquire GPS position');
        return null;
      }

      String? matchedCity;
      String district = '';

      // 1. Giải mã tọa độ bằng Google Geocoder
      try {
        final List<Placemark> placemarks = await placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        ).timeout(const Duration(seconds: 4));

        if (placemarks.isNotEmpty) {
          final place = placemarks.first;
          final rawCity = place.administrativeArea ?? place.locality ?? '';
          final rawDistrict = place.subAdministrativeArea ?? place.subLocality ?? place.locality ?? '';

          matchedCity = matchCity(rawCity) ?? matchCity(rawDistrict);
          district = rawDistrict.isNotEmpty ? rawDistrict : '';
        }
      } catch (geoErr) {
        debugPrint('[LocationService Geocoder Error] $geoErr');
      }

      // 2. Dự phòng: Nếu Geocoder không trả về tên, tính theo tọa độ gần nhất
      if (matchedCity == null || matchedCity.isEmpty) {
        matchedCity = findNearestCityByCoordinates(position.latitude, position.longitude);
        if (district.isEmpty) {
          district = LocationCoordinates.vietnamLocations[matchedCity]?.first ?? '';
        }
      }

      final fullLocation = district.isNotEmpty ? '$district, $matchedCity' : matchedCity;

      // Lưu vào bộ nhớ cục bộ
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyCity, matchedCity);
      await prefs.setString(_keyDistrict, district);
      await prefs.setString(_keyLocation, fullLocation);
      await prefs.setBool('has_prompted_location', true);

      return {
        'city': matchedCity,
        'district': district,
        'primaryDistrict': district,
        'secondaryDistrict': '',
        'locationString': fullLocation,
      };
    } catch (e) {
      debugPrint('[LocationService Error] $e');
    } finally {
      _ongoingDetection = null;
    }

    return null;
  }

  /// Đọc vị trí đã lưu trước đó từ SharedPreferences
  static Future<Map<String, String>?> getSavedLocation() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final city = prefs.getString(_keyCity);
      if (city != null && city.isNotEmpty) {
        final district = prefs.getString(_keyDistrict) ?? '';
        final secondaryDistrict = prefs.getString(_keySecondaryDistrict) ?? '';
        final location = prefs.getString(_keyLocation) ?? city;
        return {
          'city': city,
          'district': district,
          'primaryDistrict': district,
          'secondaryDistrict': secondaryDistrict,
          'locationString': location,
        };
      }
    } catch (_) {}
    return null;
  }

  /// Lưu vị trí khi người dùng chọn thủ công (Hỗ trợ 2 khu vực: Chính & Phụ)
  static Future<void> saveManualLocation(String city, [String? primaryDistrict, String? secondaryDistrict]) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final fullLoc = (primaryDistrict != null && primaryDistrict.isNotEmpty) ? '$primaryDistrict, $city' : city;
      await prefs.setString(_keyCity, city);
      await prefs.setString(_keyDistrict, primaryDistrict ?? '');
      if (secondaryDistrict != null && secondaryDistrict.isNotEmpty) {
        await prefs.setString(_keySecondaryDistrict, secondaryDistrict);
      } else {
        await prefs.remove(_keySecondaryDistrict);
      }
      await prefs.setString(_keyLocation, fullLoc);
      await prefs.setBool('has_prompted_location', true);
    } catch (_) {}
  }

  /// Alias cho saveManualLocation
  static Future<void> saveUserLocation(String city, [String? primaryDistrict, String? secondaryDistrict]) =>
      saveManualLocation(city, primaryDistrict, secondaryDistrict);

  /// Kiểm tra xem đã từng hiển thị hộp thoại hỏi quyền vị trí chưa
  static Future<bool> hasPromptedPermission() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool('has_prompted_location') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Đánh dấu đã hiển thị hộp thoại hỏi quyền vị trí
  static Future<void> setPromptedPermission() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('has_prompted_location', true);
    } catch (_) {}
  }

  /// Lấy địa chỉ chi tiết đầy đủ (số nhà, tên đường, phường, quận, thành phố) + tọa độ GPS
  static Future<Map<String, dynamic>?> detectDetailedAddress() async {
    try {
      final loc.Location locationPlugin = loc.Location();
      bool serviceEnabled = await locationPlugin.serviceEnabled();
      if (!serviceEnabled) {
        try {
          serviceEnabled = await locationPlugin.requestService();
        } catch (_) {}
        if (!serviceEnabled) return null;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }

      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 8),
          ),
        );
      } catch (_) {
        position = await Geolocator.getLastKnownPosition();
      }
      if (position == null) return null;

      String streetPart = '';
      String areaPart = '';
      String fullAddress = '';

      try {
        final placemarks = await placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        ).timeout(const Duration(seconds: 5));

        if (placemarks.isNotEmpty) {
          final p = placemarks.first;
          final rawSubThoroughfare = (p.subThoroughfare ?? '').trim();
          final rawThoroughfare = (p.thoroughfare ?? '').trim();
          final rawStreet = (p.street ?? '').trim();
          final rawSubLocality = (p.subLocality ?? '').trim();
          final rawSubAdmin = (p.subAdministrativeArea ?? '').trim();
          final rawAdmin = (p.administrativeArea ?? '').trim();
          final matchedCity = matchCity(rawAdmin) ?? rawAdmin;

          if (rawThoroughfare.isNotEmpty) {
            streetPart = rawSubThoroughfare.isNotEmpty
                ? '$rawSubThoroughfare $rawThoroughfare'
                : rawThoroughfare;
          } else if (rawStreet.isNotEmpty && !rawStreet.contains('+')) {
            streetPart = rawStreet;
          }

          final areaParts = <String>[];
          for (final part in [rawSubLocality, rawSubAdmin, matchedCity]) {
            if (part.isNotEmpty &&
                !areaParts.any((e) => e.toLowerCase() == part.toLowerCase())) {
              areaParts.add(part);
            }
          }
          areaPart = areaParts.join(', ');

          final fullParts = <String>[];
          if (streetPart.isNotEmpty) fullParts.add(streetPart);
          if (areaPart.isNotEmpty) fullParts.add(areaPart);
          fullAddress = fullParts.join(', ');
        }
      } catch (e) {
        debugPrint('[LocationService detectDetailedAddress Geocoder Error] $e');
      }

      if (fullAddress.isEmpty) {
        final fallbackCity =
            findNearestCityByCoordinates(position.latitude, position.longitude);
        areaPart = fallbackCity;
        fullAddress = fallbackCity;
      }

      return {
        'fullAddress': fullAddress,
        'street': streetPart,
        'area': areaPart,
        'lat': position.latitude,
        'lng': position.longitude,
      };
    } catch (e) {
      debugPrint('[LocationService detectDetailedAddress Error] $e');
      return null;
    }
  }

  /// Mở Google Maps hiển thị đúng địa chỉ & chỉ đường (tương thích Android, iOS, Web)
  static Future<bool> openGoogleMaps({
    required String address,
    double? lat,
    double? lng,
  }) async {
    final trimmed = address.trim();
    if (trimmed.isEmpty && (lat == null || lng == null)) return false;

    final hasCountry = trimmed.toLowerCase().contains('việt nam') ||
        trimmed.toLowerCase().contains('vietnam');
    final searchAddress =
        trimmed.isNotEmpty ? (hasCountry ? trimmed : '$trimmed, Việt Nam') : '';

    final List<Uri> candidateUris = [];

    if (lat != null && lng != null) {
      final label = Uri.encodeComponent(trimmed.isNotEmpty ? trimmed : '$lat,$lng');
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        candidateUris.add(Uri.parse('geo:$lat,$lng?q=$lat,$lng($label)'));
      }
      candidateUris.add(
        Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng'),
      );
      candidateUris.add(
        Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng'),
      );
    }

    if (searchAddress.isNotEmpty) {
      final encodedQuery = Uri.encodeComponent(searchAddress);
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        candidateUris.add(Uri.parse('geo:0,0?q=$encodedQuery'));
      }
      candidateUris.add(
        Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$encodedQuery'),
      );
      candidateUris.add(
        Uri.parse('https://www.google.com/maps/search/?api=1&query=$encodedQuery'),
      );
    }

    for (final uri in candidateUris) {
      try {
        final launched = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
        if (launched) return true;
      } catch (_) {}
    }

    // Fallback cuối cùng bằng trình duyệt mặc định
    if (candidateUris.isNotEmpty) {
      try {
        return await launchUrl(
          candidateUris.last,
          mode: LaunchMode.platformDefault,
        );
      } catch (_) {}
    }
    return false;
  }
}
