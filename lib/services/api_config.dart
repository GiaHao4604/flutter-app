import 'package:flutter/foundation.dart';

/// Cấu hình API tập trung cho toàn app.
/// Tất cả các service nên dùng class này thay vì hardcode IP riêng lẻ.
class ApiConfig {
  ApiConfig._();

  // ============================================================
  // Cấu hình địa chỉ server
  // Thay đổi IP này khi chạy trên mạng LAN khác
  // ============================================================
  static const String _lanIp = '192.168.1.240';
  static const int _port = 3000;

  /// URL gốc của server (không có /api/...)
  static String get baseOrigin {
    const envUrl = String.fromEnvironment('API_BASE_URL', defaultValue: '');
    if (envUrl.isNotEmpty) {
      // Lấy origin từ env URL: vd "http://host:3000/api/auth" -> "http://host:3000"
      final uri = Uri.tryParse(envUrl);
      if (uri != null) {
        final portPart = uri.hasPort ? ':${uri.port}' : '';
        return '${uri.scheme}://${uri.host}$portPart';
      }
      return envUrl;
    }

    if (kIsWeb) return 'http://localhost:$_port';

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'http://$_lanIp:$_port';
      case TargetPlatform.iOS:
        return 'http://$_lanIp:$_port';
      default:
        return 'http://localhost:$_port';
    }
  }

  /// URL gốc của emulator Android (10.0.2.2 maps về localhost của máy dev)
  static String get androidEmulatorOrigin => 'http://10.0.2.2:$_port';

  /// URL gốc LAN
  static String get lanOrigin => 'http://$_lanIp:$_port';

  // ============================================================
  // Các base URL theo từng module
  // ============================================================
  static String apiUrl(String module) => '$baseOrigin/api/$module';
  static String lanApiUrl(String module) => '$lanOrigin/api/$module';
  static String emulatorApiUrl(String module) => '$androidEmulatorOrigin/api/$module';

  // Shorthand cho từng module
  static String get authBaseUrl => apiUrl('auth');
  static String get chatBaseUrl => apiUrl('chat');
  static String get calendarBaseUrl => apiUrl('calendar');
  static String get profileBaseUrl => apiUrl('profile');

  static const bool hasConfiguredApiBaseUrl =
      String.fromEnvironment('API_BASE_URL', defaultValue: '') != '';

  /// Trả về danh sách các URL dự phòng cho từng module (vd: 'auth', 'items', 'chat', 'transactions', 'calendar').
  /// Khi build Production có truyền API_BASE_URL, chỉ dùng đúng URL cấu hình đó.
  static List<String> candidateApiUrls(String module, {String? activeBaseUrl}) {
    final seen = <String>{};
    final result = <String>[];

    void add(String value) {
      final normalized = value.trim();
      if (normalized.isEmpty || seen.contains(normalized)) return;
      seen.add(normalized);
      result.add(normalized);
    }

    if (activeBaseUrl != null) {
      add(activeBaseUrl);
    }

    if (hasConfiguredApiBaseUrl) {
      add(apiUrl(module));
      return result;
    }

    add(apiUrl(module));
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      add(emulatorApiUrl(module));
      add(lanApiUrl(module));
    } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      add(lanApiUrl(module));
    } else {
      add('http://localhost:$_port/api/$module');
      add('http://127.0.0.1:$_port/api/$module');
      add(lanApiUrl(module));
    }

    return result;
  }
}
