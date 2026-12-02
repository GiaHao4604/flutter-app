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

  runApp(const MainApp());
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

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
      initialRoute: '/',
      routes: {
        '/': (context) => const SplashScreen(),
        '/login': (context) => const Login(),
        '/register': (context) => const Register(),
        '/home': (context) => const HomeScreen(),
      },
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  late final Animation<double> _fadeAnim;
  late final Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _scaleAnim = Tween<double>(begin: 0.86, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutBack),
    );
    _animController.forward();
    _navigateNext();
  }

  Future<String> _resolveInitialRoute() async {
    final sessionService = AuthSessionService();
    final token = await sessionService.getToken();
    if (token == null || token.trim().isEmpty) {
      return '/login';
    }
    try {
      final me = await AuthApiService().getMe(token: token);
      if (me.success) {
        return '/home';
      }
      if (me.statusCode == 401 || me.statusCode == 403 || me.statusCode == 404) {
        await sessionService.clearToken();
      }
    } catch (_) {}
    return '/login';
  }

  Future<void> _navigateNext() async {
    final results = await Future.wait<dynamic>([
      Future.delayed(const Duration(milliseconds: 1600)),
      _resolveInitialRoute(),
    ]);
    if (!mounted) return;
    final targetRoute = results[1] as String;
    Navigator.pushReplacementNamed(context, targetRoute);
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF0D7377),
              Color(0xFF0F766E),
              Color(0xFF0A5C5A),
            ],
          ),
        ),
        child: FadeTransition(
          opacity: _fadeAnim,
          child: ScaleTransition(
            scale: _scaleAnim,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.18),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.18),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/logo.jpg',
                      width: 112,
                      height: 112,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  'LắcKy',
                  style: GoogleFonts.beVietnamPro(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Cho đi đồ cũ - Lan tỏa yêu thương',
                  style: GoogleFonts.beVietnamPro(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// AppWrapper removed
