import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_application_1/services/auth_api_service.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';
import 'package:flutter_application_1/services/notification_service.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {}
}

class FcmService {
  static final FcmService _instance = FcmService._internal();
  factory FcmService() => _instance;
  FcmService._internal();

  bool _initialized = false;
  String? _latestToken;

  Future<void> init() async {
    if (_initialized || kIsWeb) return;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      // Lắng nghe khi nhận push lúc app đang mở (foreground)
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        final notif = message.notification;
        if (notif != null) {
          NotificationService().showCustomNotification(
            title: notif.title ?? 'LắcKy',
            body: notif.body ?? '',
            payloadData: message.data,
          );
        }
      });

      // Đồng bộ token mỗi khi Firebase cấp hoặc xoay vòng token mới
      messaging.onRegistered.listen((newToken) async {
        _latestToken = newToken;
        final jwt = await AuthSessionService().getToken();
        if (jwt != null && jwt.trim().isNotEmpty && newToken.isNotEmpty) {
          await AuthApiService().saveFcmToken(token: jwt, fcmToken: newToken);
        }
      });

      _initialized = true;
    } catch (_) {}
  }

  Future<void> syncTokenWithBackend() async {
    if (kIsWeb) return;
    try {
      if (!_initialized) {
        await init();
      }
      final jwt = await AuthSessionService().getToken();
      if (jwt == null || jwt.trim().isEmpty) return;

      if (_latestToken != null && _latestToken!.isNotEmpty) {
        await AuthApiService().saveFcmToken(token: jwt, fcmToken: _latestToken!);
      }
      await FirebaseMessaging.instance.register();
    } catch (_) {}
  }

  Future<void> clearTokenOnLogout() async {
    if (kIsWeb) return;
    try {
      final jwt = await AuthSessionService().getToken();
      if (jwt != null && jwt.trim().isNotEmpty) {
        await AuthApiService().clearFcmToken(token: jwt);
      }
    } catch (_) {}
  }
}
