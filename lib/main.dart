import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_application_1/screens/home.dart';
import 'package:flutter_application_1/screens/login.dart';
import 'package:flutter_application_1/screens/register.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_application_1/services/notification_service.dart';
import 'package:flutter_application_1/services/fcm_service.dart';
import 'package:flutter_application_1/services/auth_api_service.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Khởi tạo timezone (hardcode Asia/Ho_Chi_Minh cho ứng dụng Việt Nam)
  tz.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Asia/Ho_Chi_Minh'));

  // Cấu hình tối ưu bộ nhớ đệm tự động (Auto-LRU Memory Optimization)
  // Giữ tối đa 100 ảnh và tối đa 50MB RAM, tự động dọn ảnh cũ khi chạm trần
  PaintingBinding.instance.imageCache.maximumSize = 100;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 50 * 1024 * 1024;

  // Khởi tạo dịch vụ thông báo cục bộ và lên lịch tự động
  try {
    final notificationService = NotificationService();
    await notificationService.init();
    await notificationService.scheduleDailyNotifications();
    await FcmService().init();
  } catch (_) {
    // Bỏ qua nếu có lỗi, không crash app
  }

  // Ẩn thanh điều hướng điện thoại (3 nút dưới) khi mở ứng dụng; vuốt từ cạnh để hiện tạm rồi tự ẩn
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  // Làm trong suốt thanh Status Bar (pin, sóng, đồng hồ)
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));

  final sessionService = AuthSessionService();
  final token = await sessionService.getToken();

  String initialRoute = '/login';
  if (token != null && token.trim().isNotEmpty) {
    try {
      final me = await AuthApiService().getMe(token: token);
      if (me.success) {
        initialRoute = '/home';
      } else if (me.statusCode == 401 || me.statusCode == 403 || me.statusCode == 404) {
        await sessionService.clearToken();
      }
    } catch (_) {}
  }

  runApp(MainApp(initialRoute: initialRoute));
}

class MainApp extends StatelessWidget {
  final String initialRoute;
  const MainApp({super.key, required this.initialRoute});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: scaffoldMessengerKey,
      debugShowCheckedModeBanner: false,
      title: 'LắcKy',
      themeMode: ThemeMode.light,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        scaffoldBackgroundColor: Colors.white,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          primary: Colors.teal,
          brightness: Brightness.light,
        ),
        textTheme: GoogleFonts.beVietnamProTextTheme(ThemeData.light().textTheme),
      ),
      initialRoute: initialRoute,
      routes: {
        '/login': (context) => const Login(),
        '/register': (context) => const Register(),
        '/home': (context) => const HomeScreen(),
      },
    );
  }
}

// AppWrapper removed
