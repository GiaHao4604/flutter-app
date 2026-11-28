import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_application_1/services/api_config.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

class ChatApiResult {
  const ChatApiResult({
    required this.success,
    required this.message,
    required this.statusCode,
    this.data,
  });

  final bool success;
  final String message;
  final int statusCode;
  final dynamic data;
}

class ChatApiService {
  static String? _activeBaseUrl;
  static List<String> _lastTriedBaseUrls = <String>[];
  static final String _basePath = ApiConfig.chatBaseUrl;
  final AuthSessionService _sessionService = AuthSessionService();

  static String get activeOrigin {
    final activeUrl = _activeBaseUrl ?? _basePath;
    final uri = Uri.tryParse(activeUrl);
    if (uri != null) {
      final portPart = uri.hasPort ? ':${uri.port}' : '';
      return '${uri.scheme}://${uri.host}$portPart';
    }
    return ApiConfig.baseOrigin;
  }

  Future<String?> _getToken() async {
    return _sessionService.getToken();
  }

  Future<ChatApiResult> _request(
    Future<http.Response> Function(String token, String baseUrl) fn,
  ) async {
    try {
      final token = await _getToken();
      if (token == null) {
        return const ChatApiResult(success: false, message: 'Chưa đăng nhập', statusCode: 401);
      }
      final response = await _runWithBaseUrlFallback((baseUrl) {
        return fn(token, baseUrl);
      }).timeout(const Duration(seconds: 10));
      final decoded = _decodeJson(response.body);
      final success = decoded['success'] == true;
      final message = decoded['message']?.toString() ?? '';
      return ChatApiResult(success: success, message: message, statusCode: response.statusCode, data: decoded['data']);
    } catch (error) {
      return ChatApiResult(success: false, message: _buildErrorMessage(error), statusCode: 0);
    }
  }

  Future<ChatApiResult> getConversations() {
    return _request((token, baseUrl) => http.get(
          Uri.parse('$baseUrl/conversations'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
        ));
  }

  Future<ChatApiResult> getMessages(int conversationId) {
    return _request((token, baseUrl) => http.get(
          Uri.parse('$baseUrl/messages/$conversationId'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
        ));
  }

  Future<ChatApiResult> sendMessage({
    int? conversationId,
    int? recipientId,
    String? message,
    String? imageUrl,
    int? sharedPostId,
    int? replyToId,
  }) {
    final payload = <String, dynamic>{};

    if (conversationId != null) {
      payload['conversation_id'] = conversationId;
    }
    if (recipientId != null) {
      payload['recipient_id'] = recipientId;
    }
    if (message != null) {
      payload['message'] = message;
    }
    if (imageUrl != null) {
      payload['image_url'] = imageUrl;
    }
    if (sharedPostId != null) {
      payload['shared_post_id'] = sharedPostId;
    }
    if (replyToId != null) {
      payload['reply_to_id'] = replyToId;
    }

    return _request((token, baseUrl) => http.post(
          Uri.parse('$baseUrl/messages'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode(payload),
        ));
  }

  Future<ChatApiResult> deleteMessage(int messageId) {
    return _request((token, baseUrl) => http.delete(
          Uri.parse('$baseUrl/messages/$messageId'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
        ));
  }

  Future<ChatApiResult> markMessagesSeen(int conversationId) {
    return _request((token, baseUrl) => http.put(
          Uri.parse('$baseUrl/messages/seen'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'conversation_id': conversationId,
          }),
        ));
  }

  Future<ChatApiResult> searchUsers(String query) {
    final encoded = Uri.encodeQueryComponent(query);
    return _request((token, baseUrl) => http.get(
          Uri.parse('$baseUrl/users/search?q=$encoded'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
        ));
  }

  Future<ChatApiResult> uploadImage(File imageFile) async {
    try {
      final token = await _getToken();
      if (token == null) {
        return const ChatApiResult(success: false, message: 'Chưa đăng nhập', statusCode: 401);
      }
      final streamedResponse = await _runWithBaseUrlFallback((baseUrl) async {
        final uri = Uri.parse('$baseUrl/messages/image');
        final request = http.MultipartRequest('POST', uri);
        request.headers['Authorization'] = 'Bearer $token';
        request.files.add(await http.MultipartFile.fromPath(
          'image', 
          imageFile.path,
          contentType: MediaType('image', 'jpeg'),
        ));
        return request.send().timeout(const Duration(seconds: 30));
      });
      final response = await http.Response.fromStream(streamedResponse);
      final decoded = _decodeJson(response.body);
      final success = decoded['success'] == true;
      final message = decoded['message']?.toString() ?? '';
      return ChatApiResult(success: success, message: message, statusCode: response.statusCode, data: decoded);
    } catch (error) {
      return ChatApiResult(success: false, message: _buildErrorMessage(error), statusCode: 0);
    }
  }

  Future<ChatApiResult> deleteConversation({
    required int conversationId,
  }) async {
    try {
      final token = await _sessionService.getToken();
      if (token == null) {
        return const ChatApiResult(success: false, message: 'Chưa đăng nhập', statusCode: 401);
      }
      final response = await _runWithBaseUrlFallback(
        (baseUrl) => http
            .delete(
              Uri.parse('$baseUrl/conversations/$conversationId'),
              headers: {'Authorization': 'Bearer $token'},
            )
            .timeout(const Duration(seconds: 12)),
      );
      final decoded = _decodeJson(response.body);
      return ChatApiResult(
        success: decoded['success'] == true,
        message: decoded['message']?.toString() ?? 'Đã xóa cuộc trò chuyện',
        statusCode: response.statusCode,
        data: decoded,
      );
    } catch (error) {
      return ChatApiResult(success: false, message: _buildErrorMessage(error), statusCode: 0);
    }
  }

  Future<ChatApiResult> reportConversation({
    required int conversationId,
    required int partnerId,
    required String reason,
    String? detail,
    int? itemId,
    Uint8List? evidenceBytes,
    String? evidenceFileName,
  }) async {
    try {
      final token = await _sessionService.getToken();
      if (token == null) {
        return const ChatApiResult(success: false, message: 'Chưa đăng nhập', statusCode: 401);
      }

      if (evidenceBytes != null && evidenceBytes.isNotEmpty) {
        final safeName = (evidenceFileName != null && evidenceFileName.trim().isNotEmpty)
            ? evidenceFileName.trim()
            : 'evidence_${DateTime.now().millisecondsSinceEpoch}.jpg';
        final lower = safeName.toLowerCase();
        final subType = lower.endsWith('.png')
            ? 'png'
            : (lower.endsWith('.webp') ? 'webp' : 'jpeg');

        final streamedResponse = await _runWithBaseUrlFallback((baseUrl) async {
          final uri = Uri.parse('$baseUrl/conversations/$conversationId/report');
          final request = http.MultipartRequest('POST', uri);
          request.headers['Authorization'] = 'Bearer $token';
          request.fields['partner_id'] = partnerId.toString();
          request.fields['reason'] = reason;
          if (detail != null && detail.trim().isNotEmpty) {
            request.fields['detail'] = detail.trim();
          }
          if (itemId != null && itemId > 0) {
            request.fields['item_id'] = itemId.toString();
          }
          request.files.add(
            http.MultipartFile.fromBytes(
              'evidence_image',
              evidenceBytes,
              filename: safeName,
              contentType: MediaType('image', subType),
            ),
          );
          return request.send().timeout(const Duration(seconds: 25));
        });
        final response = await http.Response.fromStream(streamedResponse);
        final decoded = _decodeJson(response.body);
        return ChatApiResult(
          success: decoded['success'] == true,
          message: decoded['message']?.toString() ?? 'Đã gửi báo cáo',
          statusCode: response.statusCode,
          data: decoded,
        );
      }

      final response = await _runWithBaseUrlFallback(
        (baseUrl) => http
            .post(
              Uri.parse('$baseUrl/conversations/$conversationId/report'),
              headers: {
                'Authorization': 'Bearer $token',
                'Content-Type': 'application/json',
              },
              body: jsonEncode({
                'partner_id': partnerId,
                'reason': reason,
                if (detail != null && detail.trim().isNotEmpty) 'detail': detail.trim(),
                if (itemId != null && itemId > 0) 'item_id': itemId,
              }),
            )
            .timeout(const Duration(seconds: 12)),
      );
      final decoded = _decodeJson(response.body);
      return ChatApiResult(
        success: decoded['success'] == true,
        message: decoded['message']?.toString() ?? 'Đã gửi báo cáo',
        statusCode: response.statusCode,
        data: decoded,
      );
    } catch (error) {
      return ChatApiResult(success: false, message: _buildErrorMessage(error), statusCode: 0);
    }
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

    return request(_basePath);
  }

  List<String> _candidateBaseUrls() {
    return ApiConfig.candidateApiUrls('chat', activeBaseUrl: _activeBaseUrl);
  }

  Map<String, dynamic> _decodeJson(String body) {
    try {
      return jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  String _buildErrorMessage(Object error) {
    final attempts = _lastTriedBaseUrls.isEmpty ? _basePath : _lastTriedBaseUrls.join(', ');
    if (error is TimeoutException) {
      return 'Yêu cầu quá thời gian chờ';
    }
    return 'Lỗi kết nối khi truy cập $_basePath (đã thử: $attempts): ${error.toString()}';
  }
}
