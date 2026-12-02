import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:flutter_application_1/services/api_config.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';

class PostApiService {
  static String get baseUrl => ApiConfig.apiUrl('items');

  static String resolveMediaUrl(dynamic rawUrl) {
    if (rawUrl == null) return '';
    final url = rawUrl.toString().trim();
    if (url.isEmpty) return '';

    if (url.startsWith('http://') || url.startsWith('https://')) {
      return url;
    }

    final base = ApiConfig.baseOrigin;
    if (url.startsWith('/')) {
      return '$base$url';
    }
    return '$base/$url';
  }

  static String getFullImageUrl(dynamic rawUrl) => resolveMediaUrl(rawUrl);

  Future<({bool success, String message, Map<String, dynamic>? data})> getPosts({
    String? token,
    int? limit,
  }) async {
    try {
      final headers = <String, String>{};
      final resolvedToken = token ?? await AuthSessionService().getToken();
      if (resolvedToken != null && resolvedToken.isNotEmpty) {
        headers['Authorization'] = 'Bearer $resolvedToken';
      }

      final response = await http.get(Uri.parse(baseUrl), headers: headers).timeout(const Duration(seconds: 10));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final json = jsonDecode(response.body);
        if (json['success'] == true) {
          return (
            success: true,
            message: 'Thành công',
            data: json is Map<String, dynamic> ? json : {'data': json['data'] ?? []},
          );
        }
      }
      return (success: false, message: 'Không thể tải danh sách', data: null);
    } catch (e) {
      return (success: false, message: e.toString(), data: null);
    }
  }

  Future<({bool success, String message, String? code, Map<String, dynamic>? data})> classifyItem({
    required Uint8List imageBytes,
    required String imageName,
    Uint8List? detailImageBytes,
    String? detailImageName,
    String? token,
  }) async {
    try {
      final classifyUrl = ApiConfig.apiUrl('items/ai-classify');
      final resolvedToken = token ?? await AuthSessionService().getToken();
      final request = http.MultipartRequest('POST', Uri.parse(classifyUrl));

      if (resolvedToken != null && resolvedToken.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $resolvedToken';
      }

      final resolvedName = imageName.contains('.') ? imageName : '$imageName.jpg';
      request.files.add(http.MultipartFile.fromBytes(
        'image',
        imageBytes,
        filename: resolvedName,
      ));

      if (detailImageBytes != null) {
        final resolvedDetailName = (detailImageName != null && detailImageName.contains('.')) ? detailImageName : 'detail.jpg';
        request.files.add(http.MultipartFile.fromBytes(
          'detail_image',
          detailImageBytes,
          filename: resolvedDetailName,
        ));
      }

      final streamedResponse = await request.send().timeout(const Duration(seconds: 60));
      final response = await http.Response.fromStream(streamedResponse).timeout(const Duration(seconds: 60));
      final json = jsonDecode(response.body);

      if (response.statusCode >= 200 && response.statusCode < 300 && json['success'] == true) {
        return (
          success: true,
          message: (json['message'] ?? 'Nhận diện thành công').toString(),
          code: null,
          data: json['data'] is Map<String, dynamic> ? json['data'] as Map<String, dynamic> : null,
        );
      }
      return (
        success: false,
        message: (json['message'] ?? 'Ảnh không hợp lệ').toString(),
        code: json['code']?.toString(),
        data: null,
      );
    } on TimeoutException {
      return (
        success: false,
        message: 'Máy chủ đang xử lý chậm hoặc vừa khởi động lại. Bạn vui lòng bấm thử lại nhé!',
        code: 'NETWORK_ERROR',
        data: null,
      );
    } catch (e) {
      return (
        success: false,
        message: 'Không thể kết nối máy chủ (${e.toString()}). Vui lòng thử lại!',
        code: 'NETWORK_ERROR',
        data: null,
      );
    }
  }

  Future<({bool success, String message, Map<String, dynamic>? data})> searchByImage({
    required Uint8List imageBytes,
    required String imageName,
    String? token,
  }) async {
    try {
      final url = ApiConfig.apiUrl('items/ai-search-image');
      final resolvedToken = token ?? await AuthSessionService().getToken();
      final request = http.MultipartRequest('POST', Uri.parse(url));

      if (resolvedToken != null && resolvedToken.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $resolvedToken';
      }

      final resolvedName = imageName.contains('.') ? imageName : '$imageName.jpg';
      request.files.add(http.MultipartFile.fromBytes(
        'image',
        imageBytes,
        filename: resolvedName,
      ));

      final streamedResponse = await request.send().timeout(const Duration(seconds: 35));
      final response = await http.Response.fromStream(streamedResponse).timeout(const Duration(seconds: 15));

      Map<String, dynamic>? json;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          json = decoded;
        }
      } catch (_) {
        json = null;
      }

      if (response.statusCode >= 200 && response.statusCode < 300 && json != null && json['success'] == true) {
        return (
          success: true,
          message: 'Thành công',
          data: json,
        );
      }

      if (response.statusCode == 404) {
        return (
          success: false,
          message: 'Server chưa cập nhật API tìm bằng ảnh (404). Hãy khởi động lại backend!',
          data: null,
        );
      }

      final errMsg = json?['message']?.toString().trim();
      return (
        success: false,
        message: (errMsg != null && errMsg.isNotEmpty)
            ? errMsg
            : 'Không thể nhận diện hình ảnh lúc này (Mã ${response.statusCode})',
        data: null,
      );
    } catch (e) {
      final msg = e.toString().toLowerCase().contains('timeout')
          ? 'AI phản hồi quá lâu, bạn bấm Thử lại nhé!'
          : 'Không thể kết nối máy chủ để phân tích ảnh. Vui lòng thử lại!';
      return (success: false, message: msg, data: null);
    }
  }

  /// Xin chữ ký bảo mật SHA-1 từ Backend để đẩy ảnh THẲNG từ Flutter lên Cloudinary (Direct-to-Cloud)
  Future<Map<String, dynamic>?> getCloudinaryUploadSignature({String? token}) async {
    try {
      final resolvedToken = token ?? await AuthSessionService().getToken();
      if (resolvedToken == null || resolvedToken.isEmpty) return null;

      final url = ApiConfig.apiUrl('items/upload-signature');
      final response = await http
          .get(
            Uri.parse(url),
            headers: {'Authorization': 'Bearer $resolvedToken'},
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        if (json is Map<String, dynamic> && json['success'] == true && json['data'] is Map<String, dynamic>) {
          return json['data'] as Map<String, dynamic>;
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Đẩy 1 ảnh trực tiếp từ thiết bị người dùng lên Cloudinary (không đi qua Backend)
  Future<String?> uploadSingleImageToCloudinary({
    required Uint8List imageBytes,
    required String imageName,
    required Map<String, dynamic> signatureData,
  }) async {
    try {
      final cloudName = signatureData['cloud_name']?.toString() ?? '';
      final apiKey = signatureData['api_key']?.toString() ?? '';
      final timestamp = signatureData['timestamp']?.toString() ?? '';
      final folder = signatureData['folder']?.toString() ?? 'lacky/items';
      final allowedFormats = signatureData['allowed_formats']?.toString() ?? '';
      final signature = signatureData['signature']?.toString() ?? '';

      if (cloudName.isEmpty || apiKey.isEmpty || timestamp.isEmpty || signature.isEmpty) {
        return null;
      }

      final uploadUri = Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/image/upload');
      final request = http.MultipartRequest('POST', uploadUri);
      request.fields['api_key'] = apiKey;
      request.fields['timestamp'] = timestamp;
      request.fields['folder'] = folder;
      if (allowedFormats.isNotEmpty) {
        request.fields['allowed_formats'] = allowedFormats;
      }
      request.fields['signature'] = signature;

      final resolvedName = imageName.contains('.') ? imageName : '$imageName.jpg';
      request.files.add(http.MultipartFile.fromBytes(
        'file',
        imageBytes,
        filename: resolvedName,
      ));

      final streamed = await request.send().timeout(const Duration(seconds: 25));
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final json = jsonDecode(response.body);
        final secureUrl = json['secure_url']?.toString() ?? '';
        if (secureUrl.isNotEmpty) {
          return secureUrl.contains('/upload/f_auto,q_auto/')
              ? secureUrl
              : secureUrl.replaceFirst('/upload/', '/upload/f_auto,q_auto/');
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Đẩy song song ảnh chính (+ ảnh chi tiết nếu có) trực tiếp lên Cloudinary bằng 1 chữ ký bảo mật
  Future<({String? primaryUrl, String? detailUrl})> uploadImagesDirectToCloud({
    required Uint8List primaryBytes,
    required String primaryName,
    Uint8List? detailBytes,
    String? detailName,
    String? token,
  }) async {
    final sig = await getCloudinaryUploadSignature(token: token);
    if (sig == null) return (primaryUrl: null, detailUrl: null);

    final futures = <Future<String?>>[
      uploadSingleImageToCloudinary(
        imageBytes: primaryBytes,
        imageName: primaryName,
        signatureData: sig,
      ),
      if (detailBytes != null)
        uploadSingleImageToCloudinary(
          imageBytes: detailBytes,
          imageName: detailName ?? 'detail.jpg',
          signatureData: sig,
        )
      else
        Future.value(null),
    ];

    final results = await Future.wait(futures);
    return (primaryUrl: results[0], detailUrl: results[1]);
  }

  Future<({bool success, String message, dynamic data})> uploadItem({
    required Uint8List imageBytes,
    required String imageName,
    Uint8List? detailImageBytes,
    String? detailImageName,
    String? preUploadedImageUrl,
    String? preUploadedDetailImageUrl,
    required String title,
    required String category,
    required String conditionState,
    required String description,
    required String location,
    int? aiEstimatedValue,
    String? brand,
    String? model,
    String? aiConfidence,
    String? aiPricingBasis,
    String? token,
  }) async {
    try {
      final resolvedToken = token ?? await AuthSessionService().getToken();

      // ĐƯỜNG CHÍNH (Direct-to-Cloud): Ảnh đã nằm sẵn trên Cloudinary -> chỉ gửi gói JSON nhẹ ~1KB lên Backend!
      if (preUploadedImageUrl != null && preUploadedImageUrl.isNotEmpty) {
        final headers = <String, String>{'Content-Type': 'application/json'};
        if (resolvedToken != null && resolvedToken.isNotEmpty) {
          headers['Authorization'] = 'Bearer $resolvedToken';
        }
        final bodyMap = <String, dynamic>{
          'title': title,
          'category': category,
          'condition_state': conditionState,
          'description': description,
          'location': location,
          'image_url': preUploadedImageUrl,
          if (preUploadedDetailImageUrl != null && preUploadedDetailImageUrl.isNotEmpty)
            'detail_image_url': preUploadedDetailImageUrl,
          if (aiEstimatedValue != null && aiEstimatedValue > 0)
            'ai_estimated_value': aiEstimatedValue,
          if (brand != null && brand.isNotEmpty) 'brand': brand,
          if (model != null && model.isNotEmpty) 'model': model,
          if (aiConfidence != null && aiConfidence.isNotEmpty) 'ai_confidence': aiConfidence,
          if (aiPricingBasis != null && aiPricingBasis.isNotEmpty) 'ai_pricing_basis': aiPricingBasis,
        };

        final response = await http
            .post(Uri.parse(baseUrl), headers: headers, body: jsonEncode(bodyMap))
            .timeout(const Duration(seconds: 12));
        final json = jsonDecode(response.body);
        if (response.statusCode >= 200 && response.statusCode < 300 && json['success'] == true) {
          return (
            success: true,
            message: (json['message'] ?? 'Thành công').toString(),
            data: json['data'],
          );
        }
        return (
          success: false,
          message: (json['message'] ?? 'Thất bại').toString(),
          data: null,
        );
      }

      // FALLBACK: Gửi multipart qua Backend nếu chưa có link Direct-to-Cloud
      final request = http.MultipartRequest('POST', Uri.parse(baseUrl));

      if (resolvedToken != null && resolvedToken.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $resolvedToken';
      }

      request.fields['title'] = title;
      request.fields['category'] = category;
      request.fields['condition_state'] = conditionState;
      request.fields['description'] = description;
      request.fields['location'] = location;

      if (aiEstimatedValue != null && aiEstimatedValue > 0) {
        request.fields['ai_estimated_value'] = aiEstimatedValue.toString();
      }
      if (brand != null && brand.isNotEmpty) {
        request.fields['brand'] = brand;
      }
      if (model != null && model.isNotEmpty) {
        request.fields['model'] = model;
      }
      if (aiConfidence != null && aiConfidence.isNotEmpty) {
        request.fields['ai_confidence'] = aiConfidence;
      }
      if (aiPricingBasis != null && aiPricingBasis.isNotEmpty) {
        request.fields['ai_pricing_basis'] = aiPricingBasis;
      }

      final resolvedName = imageName.contains('.') ? imageName : '$imageName.jpg';
      request.files.add(http.MultipartFile.fromBytes(
        'image',
        imageBytes,
        filename: resolvedName,
      ));

      if (detailImageBytes != null) {
        final resolvedDetailName = (detailImageName != null && detailImageName.contains('.')) ? detailImageName : 'detail.jpg';
        request.files.add(http.MultipartFile.fromBytes(
          'detail_image',
          detailImageBytes,
          filename: resolvedDetailName,
        ));
      }

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      final json = jsonDecode(response.body);

      if (response.statusCode >= 200 && response.statusCode < 300 && json['success'] == true) {
        return (
          success: true,
          message: (json['message'] ?? 'Thành công').toString(),
          data: json['data'],
        );
      }
      return (
        success: false,
        message: (json['message'] ?? 'Thất bại').toString(),
        data: null,
      );
    } catch (e) {
      return (success: false, message: e.toString(), data: null);
    }
  }
}
