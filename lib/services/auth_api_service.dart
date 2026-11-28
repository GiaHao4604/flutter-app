import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_application_1/services/api_config.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

class AuthApiResult {
  const AuthApiResult({
    required this.success,
    required this.message,
    required this.statusCode,
    this.data,
  });

  final bool success;
  final String message;
  final int statusCode;
  final Map<String, dynamic>? data;
}

class AuthApiService {
  static final String _baseUrl = ApiConfig.authBaseUrl;
  static String? _activeBaseUrl;
  static List<String> _lastTriedBaseUrls = <String>[];

  Future<AuthApiResult> sendRegisterOtp({required String email}) {
    return _post(path: '/register/send-otp', body: {'email': email});
  }

  Future<AuthApiResult> register({
    required String name,
    required String email,
    required String password,
    String? otpCode,
  }) {
    final body = <String, dynamic>{
      'name': name,
      'email': email,
      'password': password,
    };
    if (otpCode != null && otpCode.isNotEmpty) {
      body['otp_code'] = otpCode;
    }
    return _post(
      path: '/register',
      body: body,
    );
  }

  Future<AuthApiResult> login({
    required String email,
    required String password,
  }) {
    return _post(path: '/login', body: {'email': email, 'password': password});
  }

  Future<AuthApiResult> forgotPassword({required String email}) {
    return _post(path: '/forgot-password', body: {'email': email});
  }

  Future<AuthApiResult> verifyResetOtp({
    required String email,
    required String otpCode,
  }) {
    return _post(
      path: '/verify-reset-otp',
      body: {
        'email': email,
        'otp_code': otpCode,
      },
    );
  }

  Future<AuthApiResult> resetPassword({
    required String email,
    required String otpCode,
    required String newPassword,
  }) {
    return _post(
      path: '/reset-password',
      body: {
        'email': email,
        'otp_code': otpCode,
        'new_password': newPassword,
      },
    );
  }

  Future<AuthApiResult> getMe({required String token}) async {
    try {
      final response = await _runWithBaseUrlFallback(
        (baseUrl) => http
            .get(
              Uri.parse('$baseUrl/me'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
            )
            .timeout(const Duration(seconds: 10)),
      );

      final decoded = _decodeJson(response.body);
      final success = decoded['success'] == true;
      final message = _buildHttpMessage(
        success: success,
        decoded: decoded,
        statusCode: response.statusCode,
        rawBody: response.body,
        fallbackFailMessage: 'Yêu cầu thất bại khi tải thông tin tài khoản',
      );
      
        // Chống lỗi null dữ liệu thông tin cá nhân
        final data = decoded['data'] is Map<String, dynamic>
          ? decoded['data'] as Map<String, dynamic>
          : decoded;

      return AuthApiResult(
        success: success,
        message: message,
        statusCode: response.statusCode,
        data: data,
      );
    } catch (error) {
      return AuthApiResult(
        success: false,
        message: _buildLocalServerErrorMessage(
          error,
          action: 'tải thông tin tài khoản',
        ),
        statusCode: 0,
      );
    }
  }
  
  Future<AuthApiResult> uploadAvatar({
    File? imageFile,
    Uint8List? imageBytes,
    String? imageName,
    required String token,
  }) async {
    try {
      final bytes = imageBytes ?? (imageFile != null ? await imageFile.readAsBytes() : null);
      if (bytes == null || bytes.isEmpty) {
        return const AuthApiResult(
          success: false,
          message: 'Không tìm thấy dữ liệu file ảnh',
          statusCode: 400,
        );
      }

      final fileName = imageName ?? (imageFile != null ? imageFile.path.split(Platform.pathSeparator).last : 'avatar.jpg');
      final ext = fileName.toLowerCase().endsWith('.png') ? 'png' : 'jpeg';

      final streamedResponse = await _runWithBaseUrlFallback((baseUrl) async {
        final uri = Uri.parse('$baseUrl/upload-avatar');
        final request = http.MultipartRequest('POST', uri);
        request.headers['Authorization'] = 'Bearer $token';
        request.files.add(
          http.MultipartFile.fromBytes(
            'avatar',
            bytes,
            filename: fileName.isNotEmpty ? fileName : 'avatar.jpg',
            contentType: MediaType('image', ext),
          ),
        );

        return request.send().timeout(const Duration(seconds: 20));
      });

      final response = await http.Response.fromStream(streamedResponse);

      final decoded = _decodeJson(response.body);
      final success = decoded['success'] == true;
      final message = _buildHttpMessage(
        success: success,
        decoded: decoded,
        statusCode: response.statusCode,
        rawBody: response.body,
        fallbackFailMessage: 'Yêu cầu thất bại khi tải ảnh đại diện',
      );
      
      final data = <String, dynamic>{
        'avatarUrl': decoded['avatarUrl'] ?? decoded['avatar_url'] ?? decoded['data']?['avatar_url'],
      };

      return AuthApiResult(
        success: success,
        message: message,
        statusCode: response.statusCode,
        data: data,
      );
    } catch (error) {
      return AuthApiResult(
        success: false,
        message: _buildLocalServerErrorMessage(
          error,
          action: 'tải ảnh đại diện',
        ),
        statusCode: 0,
      );
    }
  }

  Future<AuthApiResult> updateProfile({
    required String token,
    String? name,
    String? phoneNumber,
    String? address,
  }) async {
    try {
      final payload = <String, dynamic>{};
      if (name != null) payload['name'] = name;
      if (phoneNumber != null) payload['phone_number'] = phoneNumber;
      if (address != null) payload['address'] = address;

      final response = await _runWithBaseUrlFallback(
        (baseUrl) => http
            .put(
              Uri.parse('$baseUrl/me'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 10)),
      );

      final decoded = _decodeJson(response.body);
      final success = decoded['success'] == true;
      final message = _buildHttpMessage(
        success: success,
        decoded: decoded,
        statusCode: response.statusCode,
        rawBody: response.body,
        fallbackFailMessage: 'Yêu cầu thất bại khi cập nhật hồ sơ',
      );

      final data = decoded['data'] is Map<String, dynamic>
          ? decoded['data'] as Map<String, dynamic>
          : <String, dynamic>{};

      return AuthApiResult(
        success: success,
        message: message,
        statusCode: response.statusCode,
        data: data,
      );
    } catch (error) {
      return AuthApiResult(
        success: false,
        message: _buildLocalServerErrorMessage(
          error,
          action: 'cập nhật hồ sơ',
        ),
        statusCode: 0,
      );
    }
  }

  Future<AuthApiResult> changePassword({
    required String token,
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    try {
      final response = await _runWithBaseUrlFallback(
        (baseUrl) => http
            .patch(
              Uri.parse('$baseUrl/me/password'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
              body: jsonEncode({
                'currentPassword': currentPassword,
                'newPassword': newPassword,
                'confirmPassword': confirmPassword,
              }),
            )
            .timeout(const Duration(seconds: 10)),
      );

      final decoded = _decodeJson(response.body);
      final success = decoded['success'] == true;
      final message = _buildHttpMessage(
        success: success,
        decoded: decoded,
        statusCode: response.statusCode,
        rawBody: response.body,
        fallbackFailMessage: 'Yêu cầu thất bại khi đổi mật khẩu',
      );

      final data = decoded['data'] is Map<String, dynamic>
          ? decoded['data'] as Map<String, dynamic>
          : <String, dynamic>{};

      return AuthApiResult(
        success: success,
        message: message,
        statusCode: response.statusCode,
        data: data,
      );
    } catch (error) {
      return AuthApiResult(
        success: false,
        message: _buildLocalServerErrorMessage(
          error,
          action: 'đổi mật khẩu',
        ),
        statusCode: 0,
      );
    }
  }

  Future<AuthApiResult> _post({
    required String path,
    required Map<String, dynamic> body,
  }) async {
    try {
      final response = await _runWithBaseUrlFallback(
        (baseUrl) => http
            .post(
              Uri.parse('$baseUrl$path'),
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode(body),
            )
            .timeout(const Duration(seconds: 30)),
      );

      final decoded = _decodeJson(response.body);
      final success = decoded['success'] == true;
      final message = _buildHttpMessage(
        success: success,
        decoded: decoded,
        statusCode: response.statusCode,
        rawBody: response.body,
        fallbackFailMessage: 'Yêu cầu thất bại',
      );
      
      // 🧠 ĐOẠN FIX CHIẾN THUẬT: Tự động gom Token bọc vào Map data nếu backend trả kiểu phẳng
      Map<String, dynamic> data = {};
      if (decoded['data'] is Map<String, dynamic>) {
        data = Map<String, dynamic>.from(decoded['data'] as Map);
      } else {
        data = Map<String, dynamic>.from(decoded);
      }

      // Đảm bảo token luôn tồn tại trong trường data nếu server có trả về
      if (decoded['token'] != null && data['token'] == null) {
        data['token'] = decoded['token'];
      }

      return AuthApiResult(
        success: success,
        message: message,
        statusCode: response.statusCode,
        data: data,
      );
    } catch (error) {
      return AuthApiResult(
        success: false,
        message: _buildLocalServerErrorMessage(
          error,
          action: 'gửi yêu cầu đăng nhập/đăng ký',
        ),
        statusCode: 0,
      );
    }
  }

  String _buildLocalServerErrorMessage(
    Object error, {
    required String action,
  }) {
    final activeBaseUrl = _activeBaseUrl ?? _baseUrl;
    final attempts = _lastTriedBaseUrls.isEmpty
        ? activeBaseUrl
        : _lastTriedBaseUrls.join(', ');

    if (error is SocketException) {
      final details = error.osError?.message ?? error.message;
      return 'Không kết nối được server cục bộ khi $action. Da thu: $attempts. Chi tiết: $details';
    }

    if (error is TimeoutException) {
      return 'Server cục bộ phản hồi quá chậm khi $action. Da thu: $attempts.';
    }

    if (error is FileSystemException) {
      return 'Không đọc được file ảnh để upload: ${error.message}';
    }

    if (error is http.ClientException) {
      return 'Lỗi client HTTP khi $action: ${error.message}';
    }

    return 'Lỗi khi kết nối server cục bộ ($activeBaseUrl) lúc $action: $error';
  }

  Future<T> _runWithBaseUrlFallback<T>(
    Future<T> Function(String baseUrl) request,
  ) async {
    Object? lastError;
    final tried = <String>[];

    for (final baseUrl in _candidateBaseUrls()) {
      tried.add(baseUrl);
      _lastTriedBaseUrls = List<String>.from(tried);
      try {
        final result = await request(baseUrl);
        _activeBaseUrl = baseUrl;
        return result;
      } on SocketException catch (error) {
        lastError = error;
      } on TimeoutException catch (error) {
        lastError = error;
      } on http.ClientException catch (error) {
        lastError = error;
      }
    }

    if (lastError != null) {
      throw lastError;
    }

    return request(_baseUrl);
  }

  Future<void> saveFcmToken({
    required String token,
    required String fcmToken,
  }) async {
    try {
      await _runWithBaseUrlFallback(
        (baseUrl) => http
            .post(
              Uri.parse('$baseUrl/fcm-token'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
              body: jsonEncode({'fcm_token': fcmToken}),
            )
            .timeout(const Duration(seconds: 10)),
      );
    } catch (_) {}
  }

  Future<void> clearFcmToken({required String token}) async {
    try {
      await _runWithBaseUrlFallback(
        (baseUrl) => http
            .delete(
              Uri.parse('$baseUrl/fcm-token'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
            )
            .timeout(const Duration(seconds: 8)),
      );
    } catch (_) {}
  }

  List<String> _candidateBaseUrls() {
    return ApiConfig.candidateApiUrls('auth', activeBaseUrl: _activeBaseUrl);
  }

  String _buildHttpMessage({
    required bool success,
    required Map<String, dynamic> decoded,
    required int statusCode,
    required String rawBody,
    required String fallbackFailMessage,
  }) {
    final apiMessage = (decoded['message'] as String?)?.trim();
    if (apiMessage != null && apiMessage.isNotEmpty) {
      return apiMessage;
    }

    if (success) {
      return 'Thành công';
    }

    final compactBody = rawBody.trim().replaceAll(RegExp(r'\s+'), ' ');
    final preview = compactBody.length > 120
        ? '${compactBody.substring(0, 120)}...'
        : compactBody;

    if (preview.isNotEmpty) {
      return 'Lỗi server cục bộ (HTTP $statusCode): $preview';
    }

    return 'Lỗi server cục bộ (HTTP $statusCode): $fallbackFailMessage';
  }

  Map<String, dynamic> _decodeJson(String raw) {
    try {
      final parsed = jsonDecode(raw);
      if (parsed is Map<String, dynamic>) {
        return parsed;
      }
      return <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }
}