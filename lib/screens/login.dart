import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_application_1/services/auth_api_service.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';

// Cleaned up old theme tokens

class Login extends StatefulWidget {
  const Login({super.key});

  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isPasswordVisible = false;
  bool _showValidation = false;
  bool _isSubmitting = false;

  final AuthApiService _authApiService = AuthApiService();
  final AuthSessionService _sessionService = AuthSessionService();

  String? _emailError;
  String? _passwordError;

  @override
  void initState() {
    super.initState();
    _tryAutoLogin();
  }

  Future<void> _tryAutoLogin() async {
    final token = await _sessionService.getToken();

    if (token == null || token.trim().isEmpty) {
      return;
    }

    final meResult = await _authApiService.getMe(token: token);

    if (!mounted) {
      return;
    }

    if (meResult.success) {
      final role = meResult.data?['role'] ?? 'user';
      await _sessionService.saveUserRole(role);
      if (!mounted) {
        return;
      }
      if (role == 'admin' || role == 'director_admin') {
        Navigator.pushReplacementNamed(context, '/admin_home');
      } else {
        Navigator.pushReplacementNamed(context, '/home');
      }
      return;
    }

    await _sessionService.clearToken();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _onLoginPressed() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    final emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    final emailError = emailPattern.hasMatch(email)
        ? null
        : 'Email không hợp lệ';
    final passwordError = password.isNotEmpty ? null : 'Vui lòng nhập mật khẩu';

    setState(() {
      _showValidation = true;
      _emailError = emailError;
      _passwordError = passwordError;
    });

    if (emailError != null || passwordError != null) {
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    final result = await _authApiService.login(
      email: email,
      password: password,
    );

    var dialogMessage = result.message;

    if (result.success) {
      final token = (result.data?['token'] as String?)?.trim() ?? '';
      final loginRole = (result.data?['role'] as String?)?.trim() ?? 'user';

      if (token.isNotEmpty) {
        await _sessionService.saveToken(token);
        await _sessionService.saveUserRole(loginRole);
        final meResult = await _authApiService.getMe(token: token);
        if (meResult.success) {
          final name = (meResult.data?['name'] as String?)?.trim() ?? '';
          final email = (meResult.data?['email'] as String?)?.trim() ?? '';
          final roleFromMe = (meResult.data?['role'] as String?)?.trim() ?? loginRole;
          if (email.isNotEmpty) {
            await _sessionService.saveCurrentUserEmail(email);
          }
          await _sessionService.saveUserRole(roleFromMe);
          if (name.isNotEmpty) {
            dialogMessage = 'Đăng nhập thành công. Xin chào $name';
          }
        }
      }
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _isSubmitting = false;
    });

    _showLoginResult(
      success: result.success, 
      message: dialogMessage, 
      role: (result.data?['role'] as String?)?.trim() ?? 'user'
    );
  }

  Future<void> _showLoginResult({required bool success, String? message, String role = 'user'}) {
    // 💡 GIẢI PHÁP: Lưu lại BuildContext của màn hình Login trước khi build Dialog
    final mainContext = context;

    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          child: Container(
            width: 292,
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 24,
                  offset: Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: success ? const Color(0xFF0F766E) : const Color(0xFFEF4444),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    success ? Icons.check_rounded : Icons.priority_high_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  success ? 'Thành công' : 'Đăng nhập không thành công',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF212121),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  success
                      ? 'Đăng nhập thành công'
                      : (message ?? 'Email hoặc mật khẩu không đúng'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF8C8C8C),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 40,
                  child: FilledButton(
                    onPressed: () {
                      Navigator.of(dialogContext).pop();
                      
                      if (success && mainContext.mounted) {
                        if (role == 'admin' || role == 'director_admin') {
                          Navigator.pushReplacementNamed(mainContext, '/admin_home');
                        } else {
                          Navigator.pushReplacementNamed(mainContext, '/home');
                        }
                      }
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF0F766E),
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      success ? 'OK' : 'Thử lại',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: const Color(0xFF0F766E), // Nền chuẩn thương hiệu LắcKy
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0F766E), Color(0xFF14B8A6)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight,
                  ),
                  child: IntrinsicHeight(
                    child: Column(
                      children: [
                        // Header thương hiệu LắcKy
                        SizedBox(
                          height: size.height * 0.28,
                          child: _buildTopBrandSection(),
                        ),
                        
                        // Khối Form trắng bo góc lớn
                        Expanded(
                          child: Container(
                            width: double.infinity,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.only(
                                topLeft: Radius.circular(60),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 28.0),
                              child: Column(
                                children: [
                                  _buildFormSection(),
                                  const Spacer(),
                                  _buildBottomSignUp(),
                                  const SizedBox(height: 42),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTopBrandSection() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(40),
            child: Image.asset(
              'assets/logo.jpg',
              width: 76,
              height: 76,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) {
                return Image.asset(
                  'assets/logo.png',
                  width: 76,
                  height: 76,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Container(
                    width: 76,
                    height: 76,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.recycling_rounded,
                      size: 44,
                      color: Color(0xFF0F766E),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'LắcKy',
          style: GoogleFonts.outfit(
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
          ),
        ),
      ],
    );
  }

  Widget _buildFormSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Center(
          child: Text(
            'Đăng nhập',
            style: GoogleFonts.beVietnamPro(
              fontSize: 28,
              fontWeight: FontWeight.w900,
              color: const Color(0xFF0F766E),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'Email',
          style: GoogleFonts.beVietnamPro(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1E293B),
          ),
        ),
        const SizedBox(height: 6),
        _buildInputField(
          controller: _emailController,
          hintText: 'Nhập địa chỉ email...',
          keyboardType: TextInputType.emailAddress,
          hasError: _showValidation && _emailError != null,
        ),
        if (_showValidation && _emailError != null) _buildErrorText(_emailError!),
        
        const SizedBox(height: 16),
        Text(
          'Mật khẩu',
          style: GoogleFonts.beVietnamPro(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1E293B),
          ),
        ),
        const SizedBox(height: 6),
        _buildInputField(
          controller: _passwordController,
          hintText: '••••••••',
          obscureText: !_isPasswordVisible,
          hasError: _showValidation && _passwordError != null,
          suffix: IconButton(
            splashRadius: 20,
            onPressed: () {
              setState(() => _isPasswordVisible = !_isPasswordVisible);
            },
            icon: Icon(
              _isPasswordVisible ? Icons.visibility_off : Icons.visibility,
              size: 20,
              color: const Color(0xFF0F766E),
            ),
          ),
        ),
        if (_showValidation && _passwordError != null) _buildErrorText(_passwordError!),
        
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _showForgotPasswordSheet,
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              'Quên mật khẩu?',
              style: GoogleFonts.beVietnamPro(
                color: const Color(0xFF0F766E),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        const SizedBox(height: 22),
        Container(
          width: double.infinity,
          height: 50,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F766E), Color(0xFF10B981)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0F766E).withValues(alpha: 0.35),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ElevatedButton(
            onPressed: _isSubmitting ? null : _onLoginPressed,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: _isSubmitting
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                  )
                : Text(
                    'Đăng nhập',
                    style: GoogleFonts.beVietnamPro(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildBottomSignUp() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              "Chưa có tài khoản? ",
              style: GoogleFonts.beVietnamPro(
                color: const Color(0xFF64748B),
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            GestureDetector(
              onTap: () => Navigator.pushReplacementNamed(context, '/register'),
              child: Text(
                'Đăng ký ngay',
                style: GoogleFonts.beVietnamPro(
                  color: const Color(0xFF0F766E),
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Phần giao diện cũ (_buildBrand, _buildFormCard) đã được thay thế hoàn toàn

  void _showForgotPasswordSheet() {
    String step = 'email'; // 'email' hoặc 'otp'
    final fpEmailController = TextEditingController();
    final fpOtpController = TextEditingController();
    final fpPasswordController = TextEditingController();
    bool isProcessing = false;
    String? errorMessage;
    String? successMessage;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            Future<void> submitEmail() async {
              final email = fpEmailController.text.trim();
              if (email.isEmpty || !email.contains('@')) {
                setSheetState(() => errorMessage = 'Email không hợp lệ');
                return;
              }
              setSheetState(() {
                isProcessing = true;
                errorMessage = null;
              });

              final result = await _authApiService.forgotPassword(email: email);
              
              setSheetState(() {
                isProcessing = false;
                if (result.success) {
                  step = 'otp';
                  successMessage = result.message;
                } else {
                  errorMessage = result.message;
                }
              });
            }

            Future<void> submitReset() async {
              final email = fpEmailController.text.trim();
              final otp = fpOtpController.text.trim();
              final newPass = fpPasswordController.text;

              if (otp.isEmpty || newPass.length < 6) {
                setSheetState(() => errorMessage = 'OTP trống hoặc mật khẩu < 6 ký tự');
                return;
              }

              setSheetState(() {
                isProcessing = true;
                errorMessage = null;
              });

              final result = await _authApiService.resetPassword(
                email: email,
                otpCode: otp,
                newPassword: newPass,
              );

              setSheetState(() {
                isProcessing = false;
              });

              if (result.success) {
                if (!sheetContext.mounted) return;
                Navigator.pop(sheetContext);
                _showLoginResult(success: true, message: result.message);
              } else {
                setSheetState(() => errorMessage = result.message);
              }
            }

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                left: 20,
                right: 20,
                top: 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Quên mật khẩu',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF2A2A2A),
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  if (successMessage != null)
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(color: const Color(0xFFE3F7ED), borderRadius: BorderRadius.circular(8)),
                      child: Text(successMessage!, style: const TextStyle(color: Color(0xFF1E9D5B), fontSize: 13)),
                    ),
                  if (errorMessage != null)
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(color: const Color(0xFFFDE7E7), borderRadius: BorderRadius.circular(8)),
                      child: Text(errorMessage!, style: const TextStyle(color: Color(0xFFFF3B3B), fontSize: 13)),
                    ),
                  if (step == 'email') ...[
                    const Text('Nhập email của bạn để nhận mã OTP khôi phục.', style: TextStyle(color: Color(0xFF61636F), fontSize: 13)),
                    const SizedBox(height: 16),
                    _buildInputField(
                      controller: fpEmailController,
                      hintText: 'Email của bạn',
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: isProcessing ? null : submitEmail,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF0F766E),
                        minimumSize: const Size(double.infinity, 48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: Text(isProcessing ? 'Đang gửi...' : 'Nhận mã OTP'),
                    ),
                  ] else ...[
                    _buildInputField(
                      controller: fpOtpController,
                      hintText: 'Mã OTP (6 số)',
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 12),
                    _buildInputField(
                      controller: fpPasswordController,
                      hintText: 'Mật khẩu mới (ít nhất 6 ký tự)',
                      obscureText: true,
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: isProcessing ? null : submitReset,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF0F766E),
                        minimumSize: const Size(double.infinity, 48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: Text(isProcessing ? 'Đang xử lý...' : 'Đặt lại mật khẩu'),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: isProcessing ? null : submitEmail,
                      child: Text(
                        isProcessing ? 'Đang gửi lại...' : 'Chưa nhận được mã? Gửi lại',
                        style: const TextStyle(color: Color(0xFF0F766E), fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                  const SizedBox(height: 32),
                ],
              ),
            );
          },
        );
      },
    );
  }


  Widget _buildInputField({
    required TextEditingController controller,
    required String hintText,
    Widget? suffix,
    bool obscureText = false,
    TextInputType? keyboardType,
    bool hasError = false,
  }) {
    final borderColor = hasError ? const Color(0xFFFF3B3B) : const Color(0xFFE2E8F0);

    return TextField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      style: GoogleFonts.beVietnamPro(
        fontSize: 14.5,
        fontWeight: FontWeight.w500,
        color: const Color(0xFF0F172A),
      ),
      decoration: InputDecoration(
        isDense: true,
        hintText: hintText,
        hintStyle: GoogleFonts.beVietnamPro(
          color: const Color(0xFF94A3B8),
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        suffixIcon: suffix,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor, width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF0F766E), width: 1.8),
        ),
      ),
    );
  }

  Widget _buildErrorText(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, left: 10),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: const TextStyle(
            color: Color(0xFFFF3B3B),
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
  // TabItem was removed
}