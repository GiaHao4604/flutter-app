import 'package:shared_preferences/shared_preferences.dart';

class AuthSessionService {
  static const String _tokenKey = 'auth_token';
  static const String _emailKey = 'current_user_email';

  static const String _roleKey = 'user_role';

  Future<void> saveToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
  }

  Future<void> saveCurrentUserEmail(String email) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_emailKey, email.trim());
  }

  Future<void> saveUserRole(String role) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_roleKey, role.trim());
  }

  Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_tokenKey);
  }

  Future<String?> getUserRole() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_roleKey);
  }

  Future<void> clearToken() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
  }

  /// Tự động xử lý khi Token hết hạn (401): Xóa session và văng về Login
  static bool _isLoggingOut = false;
  static Future<void> handleSessionExpired() async {
    if (_isLoggingOut) return;
    _isLoggingOut = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
    } catch (_) {}

    // Reset cờ sau 2 giây
    Future.delayed(const Duration(seconds: 2), () {
      _isLoggingOut = false;
    });
  }
}
