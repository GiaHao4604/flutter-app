import 'dart:io';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Mở trình quay số điện thoại với số đã được điền sẵn.
class PhoneDialer {
  static const MethodChannel _channel = MethodChannel('com.example.flutter_application_1/dialer');

  static Future<bool> openDialer(String rawPhone) async {
    final cleanPhone = rawPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleanPhone.isEmpty) return false;

    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod('dial', {'phone': cleanPhone});
        return true;
      } catch (_) {
        // Fallback nếu MethodChannel gặp lỗi
      }
    }

    final telUri = Uri(scheme: 'tel', path: cleanPhone);
    return launchUrl(telUri, mode: LaunchMode.externalApplication);
  }
}
