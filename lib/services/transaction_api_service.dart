import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:flutter_application_1/services/api_config.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';

class TransactionApiResult {
  final bool success;
  final String message;
  final int statusCode;
  final dynamic data;

  const TransactionApiResult({
    required this.success,
    required this.message,
    required this.statusCode,
    this.data,
  });
}

class TransactionApiService {
  static String? _activeBaseUrl;

  static final String _baseUrl = ApiConfig.apiUrl('transactions');
  static String get baseUrl => _activeBaseUrl ?? _baseUrl;

  static List<String> get _candidateBaseUrls =>
      ApiConfig.candidateApiUrls('transactions', activeBaseUrl: _activeBaseUrl);

  static String resolveMediaUrl(String? value) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) return '';
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return raw;
    }
    final activeBaseUrl = _activeBaseUrl ?? _baseUrl;
    final origin = Uri.parse(activeBaseUrl).origin;
    final normalizedPath = raw.startsWith('/') ? raw : '/$raw';
    return '$origin$normalizedPath';
  }

  /// 1. Gửi yêu cầu xin đồ
  Future<TransactionApiResult> requestTransaction({required int itemId}) async {
    final token = await AuthSessionService().getToken();
    if (token == null || token.isEmpty) {
      return const TransactionApiResult(success: false, message: 'Chưa đăng nhập', statusCode: 401);
    }

    for (final base in _candidateBaseUrls) {
      try {
        final uri = Uri.parse('$base/request');
        final response = await http.post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'item_id': itemId}),
        ).timeout(const Duration(seconds: 8));

        final data = jsonDecode(response.body);
        if (response.statusCode >= 200 && response.statusCode < 300 && data['success'] == true) {
          _activeBaseUrl = base;
          return TransactionApiResult(
            success: true,
            message: data['message'] ?? 'Thành công',
            statusCode: response.statusCode,
            data: data['data'],
          );
        }
      } catch (_) {}
    }

    return const TransactionApiResult(
      success: false,
      message: 'Không thể kết nối đến máy chủ',
      statusCode: 500,
    );
  }

  /// 2. Người cho bấm "Đồng ý tặng"
  Future<TransactionApiResult> confirmTransaction({
    required int transactionId,
    String? pickupAddress,
    String? phoneNumber,
    String? pickupNote,
    double? pickupLat,
    double? pickupLng,
  }) async {
    final token = await AuthSessionService().getToken();
    if (token == null || token.isEmpty) {
      return const TransactionApiResult(success: false, message: 'Chưa đăng nhập', statusCode: 401);
    }

    for (final base in _candidateBaseUrls) {
      try {
        final uri = Uri.parse('$base/$transactionId/confirm');
        final response = await http.post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'pickup_address': pickupAddress,
            'phone_number': phoneNumber,
            'pickup_note': pickupNote,
            if (pickupLat != null) 'pickup_lat': pickupLat,
            if (pickupLng != null) 'pickup_lng': pickupLng,
          }),
        ).timeout(const Duration(seconds: 8));

        final data = jsonDecode(response.body);
        if (response.statusCode >= 200 && response.statusCode < 300 && data['success'] == true) {
          _activeBaseUrl = base;
          return TransactionApiResult(
            success: true,
            message: data['message'] ?? 'Thành công',
            statusCode: response.statusCode,
            data: data['data'],
          );
        }
      } catch (_) {}
    }

    return const TransactionApiResult(
      success: false,
      message: 'Không thể xác nhận giao dịch',
      statusCode: 500,
    );
  }

  /// 3. Người nhận tải ảnh xác nhận đã nhận đồ -> Hoàn thành giao dịch
  Future<TransactionApiResult> completeTransaction({
    required int transactionId,
    required Uint8List proofBytes,
    required String fileName,
  }) async {
    final token = await AuthSessionService().getToken();
    if (token == null || token.isEmpty) {
      return const TransactionApiResult(success: false, message: 'Chưa đăng nhập', statusCode: 401);
    }

    for (final base in _candidateBaseUrls) {
      try {
        final uri = Uri.parse('$base/$transactionId/complete');
        final request = http.MultipartRequest('POST', uri);
        request.headers['Authorization'] = 'Bearer $token';

        final ext = fileName.toLowerCase().endsWith('.png') ? 'png' : 'jpeg';
        request.files.add(
          http.MultipartFile.fromBytes(
            'proof_image',
            proofBytes,
            filename: fileName,
            contentType: MediaType('image', ext),
          ),
        );

        final streamed = await request.send().timeout(const Duration(seconds: 15));
        final response = await http.Response.fromStream(streamed);
        final data = jsonDecode(response.body);

        if (response.statusCode >= 200 && response.statusCode < 300 && data['success'] == true) {
          _activeBaseUrl = base;
          return TransactionApiResult(
            success: true,
            message: data['message'] ?? 'Hoàn tất giao dịch!',
            statusCode: response.statusCode,
            data: data['data'],
          );
        }
      } catch (_) {}
    }

    return const TransactionApiResult(
      success: false,
      message: 'Lỗi tải ảnh xác nhận giao dịch',
      statusCode: 500,
    );
  }

  /// 4. Lấy danh sách giao dịch của tôi
  Future<TransactionApiResult> getMyTransactions() async {
    final token = await AuthSessionService().getToken();
    if (token == null || token.isEmpty) {
      return const TransactionApiResult(success: false, message: 'Chưa đăng nhập', statusCode: 401);
    }

    for (final base in _candidateBaseUrls) {
      try {
        final uri = Uri.parse('$base/my-transactions');
        final response = await http.get(
          uri,
          headers: {'Authorization': 'Bearer $token'},
        ).timeout(const Duration(seconds: 8));

        final data = jsonDecode(response.body);
        if (response.statusCode >= 200 && response.statusCode < 300 && data['success'] == true) {
          _activeBaseUrl = base;
          return TransactionApiResult(
            success: true,
            message: 'Thành công',
            statusCode: response.statusCode,
            data: data['data'],
          );
        }
      } catch (_) {}
    }

    return const TransactionApiResult(
      success: false,
      message: 'Không thể lấy danh sách giao dịch',
      statusCode: 500,
      data: [],
    );
  }

  /// 5. Lấy giao dịch theo Item ID
  Future<TransactionApiResult> getTransactionByItem({required int itemId}) async {
    final token = await AuthSessionService().getToken();
    if (token == null || token.isEmpty) {
      return const TransactionApiResult(success: false, message: 'Chưa đăng nhập', statusCode: 401);
    }

    for (final base in _candidateBaseUrls) {
      try {
        final uri = Uri.parse('$base/item/$itemId');
        final response = await http.get(
          uri,
          headers: {'Authorization': 'Bearer $token'},
        ).timeout(const Duration(seconds: 8));

        final data = jsonDecode(response.body);
        if (response.statusCode >= 200 && response.statusCode < 300 && data['success'] == true) {
          _activeBaseUrl = base;
          return TransactionApiResult(
            success: true,
            message: 'Thành công',
            statusCode: response.statusCode,
            data: data['data'],
          );
        }
      } catch (_) {}
    }

    return const TransactionApiResult(
      success: false,
      message: 'Lỗi lấy thông tin giao dịch',
      statusCode: 500,
    );
  }

  /// 6. Lấy chi tiết giao dịch theo ID
  Future<TransactionApiResult> getTransactionById({required int transactionId}) async {
    final token = await AuthSessionService().getToken();
    if (token == null || token.isEmpty) {
      return const TransactionApiResult(success: false, message: 'Chưa đăng nhập', statusCode: 401);
    }

    for (final base in _candidateBaseUrls) {
      try {
        final uri = Uri.parse('$base/$transactionId');
        final response = await http.get(
          uri,
          headers: {'Authorization': 'Bearer $token'},
        ).timeout(const Duration(seconds: 8));

        final data = jsonDecode(response.body);
        if (response.statusCode >= 200 && response.statusCode < 300 && data['success'] == true) {
          _activeBaseUrl = base;
          return TransactionApiResult(
            success: true,
            message: 'Thành công',
            statusCode: response.statusCode,
            data: data['data'],
          );
        }
      } catch (_) {}
    }

    return const TransactionApiResult(
      success: false,
      message: 'Không tìm thấy giao dịch',
      statusCode: 500,
    );
  }

  /// 7. Hủy giao dịch (Người cho hủy chốt tặng hoặc người nhận hủy xin)
  Future<TransactionApiResult> cancelTransaction({
    required int transactionId,
    String? reason,
  }) async {
    final token = await AuthSessionService().getToken();
    if (token == null || token.isEmpty) {
      return const TransactionApiResult(success: false, message: 'Chưa đăng nhập', statusCode: 401);
    }

    for (final base in _candidateBaseUrls) {
      try {
        final uri = Uri.parse('$base/$transactionId/cancel');
        final response = await http.post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'reason': reason}),
        ).timeout(const Duration(seconds: 8));

        final data = jsonDecode(response.body);
        if (response.statusCode >= 200 && response.statusCode < 300 && data['success'] == true) {
          _activeBaseUrl = base;
          return TransactionApiResult(
            success: true,
            message: data['message'] ?? 'Đã hủy giao dịch',
            statusCode: response.statusCode,
            data: data['data'],
          );
        } else if (data['message'] != null) {
          return TransactionApiResult(
            success: false,
            message: data['message'],
            statusCode: response.statusCode,
          );
        }
      } catch (_) {}
    }

    return const TransactionApiResult(
      success: false,
      message: 'Không thể kết nối đến máy chủ để hủy giao dịch',
      statusCode: 500,
    );
  }

  /// 8. Lấy giao dịch gần nhất giữa tôi và đối tác
  Future<TransactionApiResult> getTransactionWithPartner({required int partnerId}) async {
    final token = await AuthSessionService().getToken();
    if (token == null || token.isEmpty) {
      return const TransactionApiResult(success: false, message: 'Chưa đăng nhập', statusCode: 401);
    }

    for (final base in _candidateBaseUrls) {
      try {
        final uri = Uri.parse('$base/partner/$partnerId');
        final response = await http.get(
          uri,
          headers: {'Authorization': 'Bearer $token'},
        ).timeout(const Duration(seconds: 8));

        final data = jsonDecode(response.body);
        if (response.statusCode >= 200 && response.statusCode < 300 && data['success'] == true) {
          _activeBaseUrl = base;
          return TransactionApiResult(
            success: true,
            message: 'Thành công',
            statusCode: response.statusCode,
            data: data['data'],
          );
        }
      } catch (_) {}
    }

    return const TransactionApiResult(
      success: false,
      message: 'Không tìm thấy giao dịch với đối tác',
      statusCode: 500,
    );
  }
}
