import 'package:shared_preferences/shared_preferences.dart';

class NotificationPreferencesService {
  static const String _keyNotificationsEnabled = 'app_notifications_enabled';
  static bool _cachedEnabled = true;
  static bool _isLoaded = false;

  /// Tải cấu hình thông báo từ SharedPreferences
  static Future<bool> isEnabled() async {
    if (!_isLoaded) {
      final prefs = await SharedPreferences.getInstance();
      _cachedEnabled = prefs.getBool(_keyNotificationsEnabled) ?? true;
      _isLoaded = true;
    }
    return _cachedEnabled;
  }

  /// Lấy nhanh giá trị đã lưu trong bộ nhớ tạm (sync)
  static bool get isEnabledSync => _cachedEnabled;

  /// Cập nhật trạng thái bật/tắt thông báo
  static Future<void> setEnabled(bool enabled) async {
    _cachedEnabled = enabled;
    _isLoaded = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyNotificationsEnabled, enabled);
  }
}
