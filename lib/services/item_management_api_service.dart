import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:flutter_application_1/services/api_config.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';

class ItemManagementApiService {
  static String? _activeBaseUrl;

  final AuthSessionService _sessionService = AuthSessionService();

  static final String _baseUrl = ApiConfig.apiUrl('items');
  static String get baseUrl => _activeBaseUrl ?? _baseUrl;

  static List<String> get _candidateBaseUrls =>
      ApiConfig.candidateApiUrls('items', activeBaseUrl: _activeBaseUrl);

  // 1. Lấy danh sách đồ do chính tôi đăng
  Future<({bool success, String message, List<dynamic> data})>
  getMyItems() async {
    final token = await _sessionService.getToken();
    if (token == null || token.isEmpty) {
      return (success: false, message: 'Chưa đăng nhập', data: []);
    }

    for (final base in _candidateBaseUrls) {
      try {
        final uri = Uri.parse('$base/my-items');
        final response = await http
            .get(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
            )
            .timeout(const Duration(seconds: 8));

        final json = jsonDecode(response.body);
        if (response.statusCode >= 200 &&
            response.statusCode < 300 &&
            json['success'] == true) {
          _activeBaseUrl = base;
          return (
            success: true,
            message: 'Thành công',
            data: (json['data'] as List? ?? []),
          );
        }
      } catch (_) {}
    }

    return (success: false, message: 'Không thể kết nối đến máy chủ', data: []);
  }

  // 2. Chỉnh sửa thông tin bài đăng (KHÔNG sửa ảnh để bảo vệ định giá AI)
  Future<({bool success, String message, Map<String, dynamic>? data})>
  updateItem({
    required int itemId,
    required String title,
    required String category,
    required String conditionState,
    required String description,
    required String location,
  }) async {
    final token = await _sessionService.getToken();
    if (token == null || token.isEmpty) {
      return (success: false, message: 'Chưa đăng nhập', data: null);
    }

    for (final base in _candidateBaseUrls) {
      try {
        final uri = Uri.parse('$base/$itemId');
        final response = await http
            .put(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
              body: jsonEncode({
                'title': title,
                'category': category,
                'condition_state': conditionState,
                'description': description,
                'location': location,
              }),
            )
            .timeout(const Duration(seconds: 8));

        final json = jsonDecode(response.body);
        if (response.statusCode >= 200 &&
            response.statusCode < 300 &&
            json['success'] == true) {
          _activeBaseUrl = base;
          final d = json['data'] is Map
              ? Map<String, dynamic>.from(json['data'] as Map)
              : null;
          return (
            success: true,
            message: json['message']?.toString() ?? 'Cập nhật thành công',
            data: d,
          );
        }
      } catch (_) {}
    }

    return (success: false, message: 'Lỗi cập nhật bài đăng', data: null);
  }

  // 3. Xóa bài đăng
  Future<({bool success, String message})> deleteItem(int itemId) async {
    final token = await _sessionService.getToken();
    if (token == null || token.isEmpty) {
      return (success: false, message: 'Chưa đăng nhập');
    }

    for (final base in _candidateBaseUrls) {
      try {
        final uri = Uri.parse('$base/$itemId');
        final response = await http
            .delete(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
            )
            .timeout(const Duration(seconds: 8));

        final json = jsonDecode(response.body);
        if (response.statusCode >= 200 &&
            response.statusCode < 300 &&
            json['success'] == true) {
          _activeBaseUrl = base;
          return (
            success: true,
            message: json['message']?.toString() ?? 'Đã xóa bài đăng',
          );
        }
      } catch (_) {}
    }

    return (success: false, message: 'Lỗi xóa bài đăng');
  }

  // 4. Báo cáo bài đăng vi phạm (hỗ trợ kèm ảnh minh chứng dạng bytes)
  Future<({bool success, String message})> reportItem(
    int itemId,
    String reason, {
    Uint8List? imageBytes,
    String? fileName,
  }) async {
    final token = await _sessionService.getToken();
    if (token == null || token.isEmpty) {
      return (success: false, message: 'Vui lòng đăng nhập để gửi báo cáo');
    }

    for (final base in _candidateBaseUrls) {
      try {
        final uri = Uri.parse('$base/$itemId/report');
        http.Response response;

        if (imageBytes != null && imageBytes.isNotEmpty) {
          final request = http.MultipartRequest('POST', uri);
          request.headers['Authorization'] = 'Bearer $token';
          request.fields['reason'] = reason;
          request.files.add(
            http.MultipartFile.fromBytes(
              'image',
              imageBytes,
              filename:
                  fileName ??
                  'evidence_${DateTime.now().millisecondsSinceEpoch}.jpg',
              contentType: MediaType('image', 'jpeg'),
            ),
          );

          final streamed = await request.send().timeout(
            const Duration(seconds: 25),
          );
          response = await http.Response.fromStream(streamed);
        } else {
          response = await http
              .post(
                uri,
                headers: {
                  'Content-Type': 'application/json',
                  'Authorization': 'Bearer $token',
                },
                body: jsonEncode({'reason': reason}),
              )
              .timeout(const Duration(seconds: 10));
        }

        final json = jsonDecode(response.body);
        if (response.statusCode >= 200 &&
            response.statusCode < 300 &&
            json['success'] == true) {
          _activeBaseUrl = base;
          return (
            success: true,
            message: json['message']?.toString() ?? 'Báo cáo thành công',
          );
        } else if (json['message'] != null) {
          return (success: false, message: json['message'].toString());
        }
      } catch (e) {
        debugPrint('[reportItem error on $base]: $e');
      }
    }

    return (success: false, message: 'Lỗi gửi báo cáo bài đăng');
  }
}
