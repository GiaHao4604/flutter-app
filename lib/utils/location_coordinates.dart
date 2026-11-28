import 'package:latlong2/latlong.dart';

class LocationCoordinates {
  // Tọa độ trung tâm các Tỉnh / Thành phố lớn
  static final Map<String, LatLng> cityCoordinates = {
    'Hồ Chí Minh': const LatLng(10.7769, 106.7009),
    'Hà Nội': const LatLng(21.0285, 105.8542),
    'Đà Nẵng': const LatLng(16.0544, 108.2022),
    'Hải Phòng': const LatLng(20.8449, 106.6881),
    'Cần Thơ': const LatLng(10.0452, 105.7469),
    'An Giang': const LatLng(10.3759, 105.4185),
    'Bà Rịa - Vũng Tàu': const LatLng(10.3460, 107.0843),
    'Bắc Giang': const LatLng(21.2731, 106.1946),
    'Bắc Kạn': const LatLng(22.1470, 105.8348),
    'Bạc Liêu': const LatLng(9.2941, 105.7278),
    'Bắc Ninh': const LatLng(21.1861, 106.0763),
    'Bến Tre': const LatLng(10.2415, 106.3759),
    'Bình Định': const LatLng(13.7820, 109.2197),
    'Bình Dương': const LatLng(11.1664, 106.6521),
    'Bình Phước': const LatLng(11.7511, 106.9037),
    'Bình Thuận': const LatLng(10.9333, 108.1000),
    'Cà Mau': const LatLng(9.1769, 105.1524),
    'Cao Bằng': const LatLng(22.6666, 106.2500),
    'Đắk Lắk': const LatLng(12.6667, 108.0500),
    'Đắk Nông': const LatLng(12.0000, 107.7000),
    'Điện Biên': const LatLng(21.3833, 103.0167),
    'Đồng Nai': const LatLng(10.9574, 106.8427),
    'Đồng Tháp': const LatLng(10.4578, 105.6334),
    'Gia Lai': const LatLng(13.9833, 108.0000),
    'Hà Giang': const LatLng(22.8233, 104.9839),
    'Hà Nam': const LatLng(20.5453, 105.9122),
    'Hà Tĩnh': const LatLng(18.3435, 105.9058),
    'Hải Dương': const LatLng(20.9373, 106.3150),
    'Hậu Giang': const LatLng(9.7844, 105.4701),
    'Hòa Bình': const LatLng(20.8133, 105.3383),
    'Hưng Yên': const LatLng(20.6464, 106.0511),
    'Khánh Hòa': const LatLng(12.2388, 109.1967),
    'Kiên Giang': const LatLng(10.0125, 105.0809),
    'Kon Tum': const LatLng(14.3500, 108.0000),
    'Lai Châu': const LatLng(22.3964, 103.4684),
    'Lâm Đồng': const LatLng(11.9404, 108.4583),
    'Lạng Sơn': const LatLng(21.8537, 106.7620),
    'Lào Cai': const LatLng(22.4856, 103.9707),
    'Long An': const LatLng(10.5366, 106.4093),
    'Nam Định': const LatLng(20.4344, 106.1678),
    'Nghệ An': const LatLng(18.6796, 105.6813),
    'Ninh Bình': const LatLng(20.2506, 105.9745),
    'Ninh Thuận': const LatLng(11.5653, 108.9882),
    'Phú Thọ': const LatLng(21.3228, 105.4019),
    'Phú Yên': const LatLng(13.0882, 109.3136),
    'Quảng Bình': const LatLng(17.4687, 106.6225),
    'Quảng Nam': const LatLng(15.5651, 108.4820),
    'Quảng Ngãi': const LatLng(15.1205, 108.7923),
    'Quảng Ninh': const LatLng(20.9505, 107.0734),
    'Quảng Trị': const LatLng(16.8163, 107.1004),
    'Sóc Trăng': const LatLng(9.6035, 105.9800),
    'Sơn La': const LatLng(21.3283, 103.9148),
    'Tây Ninh': const LatLng(11.3103, 106.0983),
    'Thái Bình': const LatLng(20.4463, 106.3366),
    'Thái Nguyên': const LatLng(21.5942, 105.8482),
    'Thanh Hóa': const LatLng(19.8077, 105.7765),
    'Thừa Thiên Huế': const LatLng(16.4637, 107.5909),
    'Tiền Giang': const LatLng(10.3600, 106.3600),
    'Trà Vinh': const LatLng(9.9347, 106.3455),
    'Tuyên Quang': const LatLng(21.8234, 105.2140),
    'Vĩnh Long': const LatLng(10.2537, 105.9722),
    'Vĩnh Phúc': const LatLng(21.3089, 105.6049),
    'Yên Bái': const LatLng(21.7168, 104.8976),
  };

  // Tọa độ chi tiết các Quận / Huyện trọng điểm
  static final Map<String, Map<String, LatLng>> districtCoordinates = {
    'Hồ Chí Minh': {
      'Quận 1': const LatLng(10.7756, 106.7004),
      'Quận 3': const LatLng(10.7844, 106.6844),
      'Quận 4': const LatLng(10.7578, 106.7011),
      'Quận 5': const LatLng(10.7540, 106.6634),
      'Quận 6': const LatLng(10.7470, 106.6353),
      'Quận 7': const LatLng(10.7340, 106.7218),
      'Quận 8': const LatLng(10.7241, 106.6286),
      'Quận 10': const LatLng(10.7716, 106.6674),
      'Quận 11': const LatLng(10.7629, 106.6504),
      'Quận 12': const LatLng(10.8672, 106.6413),
      'Bình Thạnh': const LatLng(10.8105, 106.6978),
      'Bình Tân': const LatLng(10.7653, 106.6049),
      'Gò Vấp': const LatLng(10.8387, 106.6653),
      'Phú Nhuận': const LatLng(10.7992, 106.6803),
      'Tân Bình': const LatLng(10.7981, 106.6540),
      'Tân Phú': const LatLng(10.7901, 106.6284),
      'Thành phố Thủ Đức': const LatLng(10.8494, 106.7716),
      'Quận Thủ Đức': const LatLng(10.8494, 106.7716),
      'Huyện Bình Chánh': const LatLng(10.6874, 106.5925),
      'Huyện Củ Chi': const LatLng(11.0067, 106.4950),
      'Huyện Hóc Môn': const LatLng(10.8841, 106.5917),
      'Huyện Nhà Bè': const LatLng(10.6953, 106.7327),
      'Huyện Cần Giờ': const LatLng(10.4114, 106.9547),
    },
    'Hà Nội': {
      'Ba Đình': const LatLng(21.0348, 105.8342),
      'Hoàn Kiếm': const LatLng(21.0307, 105.8524),
      'Tây Hồ': const LatLng(21.0664, 105.8239),
      'Long Biên': const LatLng(21.0362, 105.8943),
      'Cầu Giấy': const LatLng(21.0333, 105.7833),
      'Đống Đa': const LatLng(21.0181, 105.8275),
      'Hai Bà Trưng': const LatLng(21.0056, 105.8575),
      'Hoàng Mai': const LatLng(20.9765, 105.8568),
      'Thanh Xuân': const LatLng(20.9937, 105.8122),
      'Hà Đông': const LatLng(20.9723, 105.7772),
      'Nam Từ Liêm': const LatLng(21.0142, 105.7656),
      'Bắc Từ Liêm': const LatLng(21.0631, 105.7667),
      'Gia Lâm': const LatLng(21.0189, 105.9422),
      'Đông Anh': const LatLng(21.1367, 105.8483),
      'Sóc Sơn': const LatLng(21.2828, 105.8472),
    },
    'Đà Nẵng': {
      'Hải Châu': const LatLng(16.0594, 108.2185),
      'Thanh Khê': const LatLng(16.0642, 108.1834),
      'Sơn Trà': const LatLng(16.0822, 108.2392),
      'Ngũ Hành Sơn': const LatLng(16.0250, 108.2450),
      'Liên Chiểu': const LatLng(16.0680, 108.1520),
      'Cẩm Lệ': const LatLng(16.0232, 108.2045),
      'Hòa Vang': const LatLng(16.0050, 108.1250),
    },
    'Cần Thơ': {
      'Ninh Kiều': const LatLng(10.0342, 105.7797),
      'Bình Thủy': const LatLng(10.0683, 105.7483),
      'Cái Răng': const LatLng(9.9883, 105.7783),
      'Ô Môn': const LatLng(10.1217, 105.6317),
      'Thốt Nốt': const LatLng(10.2783, 105.5350),
    },
    'Hải Phòng': {
      'Hồng Bàng': const LatLng(20.8667, 106.6667),
      'Ngô Quyền': const LatLng(20.8500, 106.7000),
      'Lê Chân': const LatLng(20.8417, 106.6750),
      'Hải An': const LatLng(20.8250, 106.7250),
      'Kiến An': const LatLng(20.8000, 106.6333),
      'Đồ Sơn': const LatLng(20.7083, 106.7833),
    }
  };

  /// Lấy tọa độ phù hợp cho Tỉnh/Thành và Quận/Huyện
  static LatLng getCoordinates(String city, [String? district]) {
    final cleanCity = city.replaceAll('TP ', '').replaceAll('Thành phố ', '').replaceAll('Tỉnh ', '').trim();

    // Tìm trong danh sách Tỉnh/Thành có chứa tên
    for (final entry in cityCoordinates.entries) {
      if (entry.key.toLowerCase().contains(cleanCity.toLowerCase()) ||
          cleanCity.toLowerCase().contains(entry.key.toLowerCase())) {
        
        // Nếu có truyền quận/huyện
        if (district != null && district.isNotEmpty) {
          final cleanDistrict = district.trim();
          final districtsMap = districtCoordinates[entry.key];
          if (districtsMap != null) {
            for (final distEntry in districtsMap.entries) {
              if (distEntry.key.toLowerCase().contains(cleanDistrict.toLowerCase()) ||
                  cleanDistrict.toLowerCase().contains(distEntry.key.toLowerCase())) {
                return distEntry.value;
              }
            }
          }
        }
        return entry.value;
      }
    }

    // Mặc định trả về Đà Nẵng / TP.HCM nếu không tìm thấy
    return const LatLng(16.0544, 108.2022);
  }

  /// Danh sách đầy đủ 63 Tỉnh/Thành phố và Quận/Huyện của Việt Nam
  static final Map<String, List<String>> vietnamLocations = {
    'Hà Nội': ['Ba Đình', 'Hoàn Kiếm', 'Tây Hồ', 'Long Biên', 'Cầu Giấy', 'Đống Đa', 'Hai Bà Trưng', 'Hoàng Mai', 'Thanh Xuân', 'Hà Đông', 'Nam Từ Liêm', 'Bắc Từ Liêm', 'Sơn Tây', 'Ba Vì', 'Chương Mỹ', 'Đan Phượng', 'Đông Anh', 'Gia Lâm', 'Hoài Đức', 'Mê Linh', 'Mỹ Đức', 'Phú Xuyên', 'Phúc Thọ', 'Quốc Oai', 'Sóc Sơn', 'Thạch Thất', 'Thanh Oai', 'Thanh Trì', 'Thường Tín', 'Ứng Hòa'],
    'Hồ Chí Minh': ['Quận 1', 'Quận 3', 'Quận 4', 'Quận 5', 'Quận 6', 'Quận 7', 'Quận 8', 'Quận 10', 'Quận 11', 'Quận 12', 'Bình Thạnh', 'Bình Tân', 'Gò Vấp', 'Phú Nhuận', 'Tân Bình', 'Tân Phú', 'Thành phố Thủ Đức', 'Huyện Bình Chánh', 'Huyện Cần Giờ', 'Huyện Củ Chi', 'Huyện Hóc Môn', 'Huyện Nhà Bè'],
    'Đà Nẵng': ['Hải Châu', 'Thanh Khê', 'Sơn Trà', 'Ngũ Hành Sơn', 'Liên Chiểu', 'Cẩm Lệ', 'Hòa Vang'],
    'Hải Phòng': ['Hồng Bàng', 'Ngô Quyền', 'Lê Chân', 'Hải An', 'Kiến An', 'Đồ Sơn', 'Dương Kinh', 'An Dương', 'An Lão', 'Bạch Long Vĩ', 'Cát Hải', 'Kiến Thụy', 'Thủy Nguyên', 'Tiên Lãng', 'Vĩnh Bảo'],
    'Cần Thơ': ['Ninh Kiều', 'Bình Thủy', 'Cái Răng', 'Ô Môn', 'Thốt Nốt', 'Cờ Đỏ', 'Phong Điền', 'Thới Lai', 'Vĩnh Thạnh'],
    'An Giang': ['TP Long Xuyên', 'TP Châu Đốc', 'TX Tân Châu', 'An Phú', 'Châu Phú', 'Châu Thành', 'Chợ Mới', 'Phú Tân', 'Thoại Sơn', 'Tịnh Biên', 'Tri Tôn'],
    'Bà Rịa - Vũng Tàu': ['TP Vũng Tàu', 'TP Bà Rịa', 'TX Phú Mỹ', 'Châu Đức', 'Côn Đảo', 'Đất Đỏ', 'Long Điền', 'Xuyên Mộc'],
    'Bắc Giang': ['TP Bắc Giang', 'Hiệp Hòa', 'Lạng Giang', 'Lục Nam', 'Lục Ngạn', 'Sơn Động', 'Tân Yên', 'Việt Yên', 'Yên Dũng', 'Yên Thế'],
    'Bắc Kạn': ['TP Bắc Kạn', 'Ba Bể', 'Bạch Thông', 'Chợ Đồn', 'Chợ Mới', 'Na Rì', 'Ngân Sơn', 'Pác Nặm'],
    'Bạc Liêu': ['TP Bạc Liêu', 'TX Giá Rai', 'Đông Hải', 'Hòa Bình', 'Hồng Dân', 'Phước Long', 'Vĩnh Lợi'],
    'Bắc Ninh': ['TP Bắc Ninh', 'TP Từ Sơn', 'TX Quế Võ', 'TX Thuận Thành', 'Gia Bình', 'Lương Tài', 'Tiên Du', 'Yên Phong'],
    'Bến Tre': ['TP Bến Tre', 'Ba Tri', 'Bình Đại', 'Châu Thành', 'Chợ Lách', 'Giồng Trôm', 'Mỏ Cày Bắc', 'Mỏ Cày Nam', 'Thạnh Phú'],
    'Bình Định': ['TP Quy Nhơn', 'TX An Nhơn', 'TX Hoài Nhơn', 'An Lão', 'Hoài Ân', 'Phù Cát', 'Phù Mỹ', 'Tây Sơn', 'Tuy Phước', 'Vân Canh', 'Vĩnh Thạnh'],
    'Bình Dương': ['TP Thủ Dầu Một', 'TP Dĩ An', 'TP Thuận An', 'TP Tân Uyên', 'TP Bến Cát', 'Bàu Bàng', 'Dầu Tiếng', 'Phú Giáo', 'Bắc Tân Uyên'],
    'Bình Phước': ['TP Đồng Xoài', 'TX Bình Long', 'TX Phước Long', 'TX Chơn Thành', 'Bù Đăng', 'Bù Đốp', 'Bù Gia Mập', 'Đồng Phú', 'Hớn Quản', 'Lộc Ninh', 'Phú Riềng'],
    'Bình Thuận': ['TP Phan Thiết', 'TX La Gi', 'Bắc Bình', 'Đức Linh', 'Hàm Tân', 'Hàm Thuận Bắc', 'Hàm Thuận Nam', 'Phú Quý', 'Tánh Linh', 'Tuy Phong'],
    'Cà Mau': ['TP Cà Mau', 'Cái Nước', 'Đầm Dơi', 'Năm Căn', 'Ngọc Hiển', 'Phú Tân', 'Thới Bình', 'Trần Văn Thời', 'U Minh'],
    'Cao Bằng': ['TP Cao Bằng', 'Bảo Lạc', 'Bảo Lâm', 'Hạ Lang', 'Hà Quảng', 'Hòa An', 'Nguyên Bình', 'Quảng Hòa', 'Thạch An', 'Trùng Khánh'],
    'Đắk Lắk': ['TP Buôn Ma Thuột', 'TX Buôn Hồ', 'Buôn Đôn', 'Cư Kuin', 'Cư M\'gar', 'Ea H\'leo', 'Ea Kar', 'Ea Súp', 'Krông Ana', 'Krông Bông', 'Krông Búk', 'Krông Năng', 'Krông Pắc', 'Lắk', 'M\'Đrắk'],
    'Đắk Nông': ['TP Gia Nghĩa', 'Cư Jút', 'Đắk Glong', 'Đắk Mil', 'Đắk R\'lấp', 'Đắk Song', 'Krông Nô', 'Tuy Đức'],
    'Điện Biên': ['TP Điện Biên Phủ', 'TX Mường Lay', 'Điện Biên', 'Điện Biên Đông', 'Mường Ảng', 'Mường Chà', 'Mường Nhé', 'Nậm Pồ', 'Tủa Chùa', 'Tuần Giáo'],
    'Đồng Nai': ['TP Biên Hòa', 'TP Long Khánh', 'Cẩm Mỹ', 'Định Quán', 'Long Thành', 'Nhơn Trạch', 'Tân Phú', 'Thống Nhất', 'Trảng Bom', 'Vĩnh Cửu', 'Xuân Lộc'],
    'Đồng Tháp': ['TP Cao Lãnh', 'TP Sa Đéc', 'TP Hồng Ngự', 'Cao Lãnh', 'Châu Thành', 'Hồng Ngự', 'Lai Vung', 'Lấp Vò', 'Tam Nông', 'Tân Hồng', 'Thanh Bình', 'Tháp Mười'],
    'Gia Lai': ['TP Pleiku', 'TX An Khê', 'TX Ayun Pa', 'Chư Păh', 'Chư Prông', 'Chư Pưh', 'Chư Sê', 'Đắk Đoa', 'Đắk Pơ', 'Đức Cơ', 'Ia Grai', 'Ia Pa', 'K\'Bang', 'Kông Chro', 'Krông Pa', 'Mang Yang', 'Phú Thiện'],
    'Hà Giang': ['TP Hà Giang', 'Bắc Mê', 'Bắc Quang', 'Đồng Văn', 'Hoàng Su Phì', 'Mèo Vạc', 'Quản Bạ', 'Quang Bình', 'Vị Xuyên', 'Xín Mần', 'Yên Minh'],
    'Hà Nam': ['TP Phủ Lý', 'TX Duy Tiên', 'Bình Lục', 'Kim Bảng', 'Lý Nhân', 'Thanh Liêm'],
    'Hà Tĩnh': ['TP Hà Tĩnh', 'TX Hồng Lĩnh', 'TX Kỳ Anh', 'Cẩm Xuyên', 'Can Lộc', 'Đức Thọ', 'Hương Khê', 'Hương Sơn', 'Kỳ Anh', 'Lộc Hà', 'Nghi Xuân', 'Thạch Hà', 'Vũ Quang'],
    'Hải Dương': ['TP Hải Dương', 'TP Chí Linh', 'TX Kinh Môn', 'Bình Giang', 'Cẩm Giàng', 'Gia Lộc', 'Kim Thành', 'Nam Sách', 'Ninh Giang', 'Thanh Hà', 'Thanh Miện', 'Tứ Kỳ'],
    'Hậu Giang': ['TP Vị Thanh', 'TP Ngã Bảy', 'TX Long Mỹ', 'Châu Thành', 'Châu Thành A', 'Long Mỹ', 'Phụng Hiệp', 'Vị Thủy'],
    'Hòa Bình': ['TP Hòa Bình', 'Cao Phong', 'Đà Bắc', 'Kim Bôi', 'Lạc Sơn', 'Lạc Thủy', 'Lương Sơn', 'Mai Châu', 'Tân Lạc', 'Yên Thủy'],
    'Hưng Yên': ['TP Hưng Yên', 'TX Mỹ Hào', 'Ân Thi', 'Khoái Châu', 'Kim Động', 'Phù Cừ', 'Tiên Lữ', 'Văn Giang', 'Văn Lâm', 'Yên Mỹ'],
    'Khánh Hòa': ['TP Nha Trang', 'TP Cam Ranh', 'TX Ninh Hòa', 'Cam Lâm', 'Diên Khánh', 'Khánh Sơn', 'Khánh Vĩnh', 'Trường Sa', 'Vạn Ninh'],
    'Kiên Giang': ['TP Rạch Giá', 'TP Hà Tiên', 'TP Phú Quốc', 'An Biên', 'An Minh', 'Châu Thành', 'Giang Thành', 'Giồng Riềng', 'Gò Quao', 'Hòn Đất', 'Kiên Hải', 'Kiên Lương', 'Tân Hiệp', 'U Minh Thượng', 'Vĩnh Thuận'],
    'Kon Tum': ['TP Kon Tum', 'Đắk Glei', 'Đắk Hà', 'Đắk Tô', 'Ia H\'Drai', 'Kon Plông', 'Kon Rẫy', 'Ngọc Hồi', 'Sa Thầy', 'Tu Mơ Rông'],
    'Lai Châu': ['TP Lai Châu', 'Mường Tè', 'Nậm Nhùn', 'Phong Thổ', 'Sìn Hồ', 'Tam Đường', 'Tân Uyên', 'Than Uyên'],
    'Lâm Đồng': ['TP Đà Lạt', 'TP Bảo Lộc', 'Bảo Lâm', 'Cát Tiên', 'Di Linh', 'Đạ Huoai', 'Đạ Tẻh', 'Đam Rông', 'Đơn Dương', 'Đức Trọng', 'Lạc Dương', 'Lâm Hà'],
    'Lạng Sơn': ['TP Lạng Sơn', 'Bắc Sơn', 'Bình Gia', 'Cao Lộc', 'Chi Lăng', 'Đình Lập', 'Hữu Lũng', 'Lộc Bình', 'Tràng Định', 'Văn Lãng', 'Văn Quan'],
    'Lào Cai': ['TP Lào Cai', 'TX Sa Pa', 'Bát Xát', 'Bảo Thắng', 'Bảo Yên', 'Bắc Hà', 'Mường Khương', 'Si Ma Cai', 'Văn Bàn'],
    'Long An': ['TP Tân An', 'TX Kiến Tường', 'Bến Lức', 'Cần Đước', 'Cần Giuộc', 'Châu Thành', 'Đức Hòa', 'Đức Huệ', 'Mộc Hóa', 'Tân Hưng', 'Tân Thạnh', 'Tân Trụ', 'Thạnh Hóa', 'Thủ Thừa', 'Vĩnh Hưng'],
    'Nam Định': ['TP Nam Định', 'Giao Thủy', 'Hải Hậu', 'Mỹ Lộc', 'Nam Trực', 'Nghĩa Hưng', 'Trực Ninh', 'Vụ Bản', 'Xuân Trường', 'Ý Yên'],
    'Nghệ An': ['TP Vinh', 'TX Cửa Lò', 'TX Hoàng Mai', 'TX Thái Hòa', 'Anh Sơn', 'Con Cuông', 'Diễn Châu', 'Đô Lương', 'Hưng Nguyên', 'Kỳ Sơn', 'Nam Đàn', 'Nghi Lộc', 'Nghĩa Đàn', 'Quế Phong', 'Quỳ Châu', 'Quỳ Hợp', 'Quỳnh Lưu', 'Tân Kỳ', 'Thanh Chương', 'Tương Dương', 'Yên Thành'],
    'Ninh Bình': ['TP Ninh Bình', 'TP Tam Điệp', 'Gia Viễn', 'Hoa Lư', 'Kim Sơn', 'Nho Quan', 'Yên Khánh', 'Yên Mô'],
    'Ninh Thuận': ['TP Phan Rang - Tháp Chàm', 'Bác Ái', 'Ninh Hải', 'Ninh Phước', 'Ninh Sơn', 'Thuận Bắc', 'Thuận Nam'],
    'Phú Thọ': ['TP Việt Trì', 'TX Phú Thọ', 'Cẩm Khê', 'Đoan Hùng', 'Hạ Hòa', 'Lâm Thao', 'Phù Ninh', 'Tam Nông', 'Tân Sơn', 'Thanh Ba', 'Thanh Sơn', 'Thanh Thủy', 'Yên Lập'],
    'Phú Yên': ['TP Tuy Hòa', 'TX Sông Cầu', 'TX Đông Hòa', 'Đồng Xuân', 'Phú Hòa', 'Sơn Hòa', 'Sông Hinh', 'Tây Hòa', 'Tuy An'],
    'Quảng Bình': ['TP Đồng Hới', 'TX Ba Đồn', 'Bố Trạch', 'Lệ Thủy', 'Minh Hóa', 'Quảng Ninh', 'Quảng Trạch', 'Tuyên Hóa'],
    'Quảng Nam': ['TP Tam Kỳ', 'TP Hội An', 'TX Điện Bàn', 'Bắc Trà My', 'Đại Lộc', 'Đông Giang', 'Duy Xuyên', 'Hiệp Đức', 'Nam Giang', 'Nam Trà My', 'Nông Sơn', 'Núi Thành', 'Phú Ninh', 'Phước Sơn', 'Quế Sơn', 'Tây Giang', 'Thăng Bình', 'Tiên Phước'],
    'Quảng Ngãi': ['TP Quảng Ngãi', 'TX Đức Phổ', 'Ba Tơ', 'Bình Sơn', 'Lý Sơn', 'Minh Long', 'Mộ Đức', 'Nghĩa Hành', 'Sơn Hà', 'Sơn Tây', 'Sơn Tịnh', 'Trà Bồng', 'Tư Nghĩa'],
    'Quảng Ninh': ['TP Hạ Long', 'TP Cẩm Phả', 'TP Móng Cái', 'TP Uông Bí', 'TX Đông Triều', 'TX Quảng Yên', 'Ba Chẽ', 'Bình Liêu', 'Cô Tô', 'Đầm Hà', 'Hải Hà', 'Tiên Yên', 'Vân Đồn'],
    'Quảng Trị': ['TP Đông Hà', 'TX Quảng Trị', 'Cam Lộ', 'Cồn Cỏ', 'Đa Krông', 'Gio Linh', 'Hải Lăng', 'Hướng Hóa', 'Triệu Phong', 'Vĩnh Linh'],
    'Sóc Trăng': ['TP Sóc Trăng', 'TX Ngã Năm', 'TX Vĩnh Châu', 'Châu Thành', 'Cù Lao Dung', 'Kế Sách', 'Long Phú', 'Mỹ Tú', 'Mỹ Xuyên', 'Thạnh Trị', 'Trần Đề'],
    'Sơn La': ['TP Sơn La', 'Bắc Yên', 'Mai Sơn', 'Mộc Châu', 'Mường La', 'Phù Yên', 'Quỳnh Nhai', 'Sông Mã', 'Sốp Cộp', 'Thuận Châu', 'Vân Hồ', 'Yên Châu'],
    'Tây Ninh': ['TP Tây Ninh', 'TX Hòa Thành', 'TX Trảng Bàng', 'Bến Cầu', 'Châu Thành', 'Dương Minh Châu', 'Gò Dầu', 'Tân Biên', 'Tân Châu'],
    'Thái Bình': ['TP Thái Bình', 'Đông Hưng', 'Hưng Hà', 'Kiến Xương', 'Quỳnh Phụ', 'Thái Thụy', 'Tiền Hải', 'Vũ Thư'],
    'Thái Nguyên': ['TP Thái Nguyên', 'TP Sông Công', 'TP Phổ Yên', 'Đại Từ', 'Định Hóa', 'Đồng Hỷ', 'Phú Bình', 'Phú Lương', 'Võ Nhai'],
    'Thanh Hóa': ['TP Thanh Hóa', 'TP Sầm Sơn', 'TX Bỉm Sơn', 'TX Nghi Sơn', 'Bá Thước', 'Cẩm Thủy', 'Đông Sơn', 'Hà Trung', 'Hậu Lộc', 'Hoằng Hóa', 'Lang Chánh', 'Mường Lát', 'Nga Sơn', 'Ngọc Lặc', 'Như Thanh', 'Như Xuân', 'Nông Cống', 'Quan Hóa', 'Quan Sơn', 'Quảng Xương', 'Thạch Thành', 'Thiệu Hóa', 'Thọ Xuân', 'Thường Xuân', 'Triệu Sơn', 'Vĩnh Lộc', 'Yên Định'],
    'Thừa Thiên Huế': ['TP Huế', 'TX Hương Thủy', 'TX Hương Trà', 'A Lưới', 'Nam Đông', 'Phong Điền', 'Phú Lộc', 'Phú Vang', 'Quảng Điền'],
    'Tiền Giang': ['TP Mỹ Tho', 'TX Gò Công', 'TX Cai Lậy', 'Cái Bè', 'Cai Lậy', 'Châu Thành', 'Chợ Gạo', 'Gò Công Đông', 'Gò Công Tây', 'Tân Phú Đông', 'Tân Phước'],
    'Trà Vinh': ['TP Trà Vinh', 'TX Duyên Hải', 'Càng Long', 'Cầu Kè', 'Cầu Ngang', 'Châu Thành', 'Duyên Hải', 'Tiểu Cần', 'Trà Cú'],
    'Tuyên Quang': ['TP Tuyên Quang', 'Chiêm Hóa', 'Hàm Yên', 'Lâm Bình', 'Na Hang', 'Sơn Dương', 'Yên Sơn'],
    'Vĩnh Long': ['TP Vĩnh Long', 'TX Bình Minh', 'Bình Tân', 'Long Hồ', 'Mang Thít', 'Tam Bình', 'Trà Ôn', 'Vũng Liêm'],
    'Vĩnh Phúc': ['TP Vĩnh Yên', 'TP Phúc Yên', 'Bình Xuyên', 'Lập Thạch', 'Sông Lô', 'Tam Dương', 'Tam Đảo', 'Vĩnh Tường', 'Yên Lạc'],
    'Yên Bái': ['TP Yên Bái', 'TX Nghĩa Lộ', 'Lục Yên', 'Mù Cang Chải', 'Trạm Tấu', 'Trấn Yên', 'Văn Chấn', 'Văn Yên', 'Yên Bình']
  };

  /// Tính tọa độ tâm chuẩn của đa giác hình học (Polygon Area Centroid)
  static LatLng calculateCentroid(List<LatLng> points) {
    if (points.isEmpty) return const LatLng(16.0544, 108.2022);
    if (points.length == 1) return points.first;
    if (points.length == 2) {
      return LatLng(
        (points[0].latitude + points[1].latitude) / 2,
        (points[0].longitude + points[1].longitude) / 2,
      );
    }

    // 1. Áp dụng công thức trọng tâm diện tích đa giác phẳng (Green's Theorem)
    double signedArea = 0.0;
    double centroidX = 0.0; // Longitude
    double centroidY = 0.0; // Latitude

    final int n = points.length;
    for (int i = 0; i < n; i++) {
      final p0 = points[i];
      final p1 = points[(i + 1) % n];

      final double x0 = p0.longitude;
      final double y0 = p0.latitude;
      final double x1 = p1.longitude;
      final double y1 = p1.latitude;

      final double a = x0 * y1 - x1 * y0;
      signedArea += a;
      centroidX += (x0 + x1) * a;
      centroidY += (y0 + y1) * a;
    }

    signedArea *= 0.5;
    if (signedArea.abs() > 1e-7) {
      final double cLng = centroidX / (6.0 * signedArea);
      final double cLat = centroidY / (6.0 * signedArea);
      
      if (!cLat.isNaN && !cLng.isNaN && !cLat.isInfinite && !cLng.isInfinite) {
        return LatLng(cLat, cLng);
      }
    }

    // 2. Dự phòng: Tính trung tâm Bounding Box
    double minLat = points[0].latitude;
    double maxLat = points[0].latitude;
    double minLng = points[0].longitude;
    double maxLng = points[0].longitude;

    for (final p in points) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }

    return LatLng((minLat + maxLat) / 2, (minLng + maxLng) / 2);
  }
}
