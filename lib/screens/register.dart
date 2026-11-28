import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_application_1/services/auth_api_service.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';

class Register extends StatefulWidget {
  const Register({super.key});

  @override
  State<Register> createState() => _RegisterState();
}

class _RegisterState extends State<Register> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();
  bool _isPasswordVisible = false;
  bool _isConfirmPasswordVisible = false;
  bool _showValidation = false;
  bool _isSubmitting = false;

  final AuthApiService _authApiService = AuthApiService();
  final AuthSessionService _sessionService = AuthSessionService();

  String? _nameError;
  String? _emailError;
  String? _passwordError;
  String? _confirmPasswordError;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _onRegisterPressed() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;

    final emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

    final nameError = name.isNotEmpty ? null : 'Vui lòng nhập tên';
    final emailError = emailPattern.hasMatch(email) ? null : 'Email không hợp lệ';
    final passwordError = password.length >= 6 ? null : 'Mật khẩu phải từ 6 ký tự';
    final confirmPasswordError = confirmPassword == password ? null : 'Mật khẩu không khớp';

    setState(() {
      _showValidation = true;
      _nameError = nameError;
      _emailError = emailError;
      _passwordError = passwordError;
      _confirmPasswordError = confirmPasswordError;
    });

    if (nameError != null || emailError != null || passwordError != null || confirmPasswordError != null) {
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    final result = await _authApiService.register(
      name: name,
      email: email,
      password: password,
    );

    if (!mounted) return;

    setState(() {
      _isSubmitting = false;
    });

    if (result.success) {
      final token = (result.data?['token'] as String?)?.trim() ?? '';
      var dialogMessage = result.message;
      if (token.isNotEmpty) {
        await _sessionService.saveToken(token);
        final meResult = await _authApiService.getMe(token: token);
        if (meResult.success) {
          final returnedName = (meResult.data?['name'] as String?)?.trim() ?? '';
          final returnedEmail = (meResult.data?['email'] as String?)?.trim() ?? '';
          if (returnedEmail.isNotEmpty) {
            await _sessionService.saveCurrentUserEmail(returnedEmail);
          }
          if (returnedName.isNotEmpty) {
            dialogMessage = 'Đăng ký thành công. Xin chào $returnedName';
          }
        }
      }

      if (mounted) {
        _showRegisterResult(
          success: true,
          message: dialogMessage,
          role: (result.data?['role'] as String?)?.trim() ?? 'user',
        );
      }
    } else {
      _showRegisterResult(
        success: false,
        message: result.message,
      );
    }
  }

  Future<void> _showRegisterResult({required bool success, String? message, String role = 'user'}) {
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
                  success ? 'Thành công' : 'Đăng ký không thành công',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF212121),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  success ? 'Đăng ký thành công' : (message ?? 'Email có thể đã tồn tại'),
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
      backgroundColor: const Color(0xFF0F766E),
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
                          height: size.height * 0.18,
                          child: _buildTopBrandSection(),
                        ),
                        
                        // Khối Form trắng
                        Expanded(
                          child: Container(
                            width: double.infinity,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.only(
                                topRight: Radius.circular(60),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 28.0),
                              child: Column(
                                children: [
                                  _buildFormSection(),
                                  const Spacer(),
                                  _buildBottomLogin(),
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'LắcKy',
            style: GoogleFonts.outfit(
              color: Colors.white,
              fontSize: 34,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Center(
          child: Text(
            'Đăng ký tài khoản',
            style: GoogleFonts.beVietnamPro(
              fontSize: 26,
              fontWeight: FontWeight.w900,
              color: const Color(0xFF0F766E),
            ),
          ),
        ),
        const SizedBox(height: 24),
        
        // --- NAME ---
        const Text(
          'Họ và tên',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: Colors.black,
          ),
        ),
        const SizedBox(height: 6),
        _buildInputField(
          controller: _nameController,
          hintText: 'Nhập họ và tên',
          hasError: _showValidation && _nameError != null,
        ),
        if (_showValidation && _nameError != null) _buildErrorText(_nameError!),
        const SizedBox(height: 16),

        // --- EMAIL ---
        const Text(
          'Email',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: Colors.black,
          ),
        ),
        const SizedBox(height: 6),
        _buildInputField(
          controller: _emailController,
          hintText: 'Hãy nhập email',
          keyboardType: TextInputType.emailAddress,
          hasError: _showValidation && _emailError != null,
        ),
        if (_showValidation && _emailError != null) _buildErrorText(_emailError!),
        const SizedBox(height: 16),

        // --- PASSWORD ---
        const Text(
          'Mật khẩu',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: Colors.black,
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
              color: const Color(0xFF9E9E9E),
            ),
          ),
        ),
        if (_showValidation && _passwordError != null) _buildErrorText(_passwordError!),
        
        const SizedBox(height: 16),

        // --- CONFIRM PASSWORD ---
        const Text(
          'Xác nhận mật khẩu',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: Colors.black,
          ),
        ),
        const SizedBox(height: 6),
        _buildInputField(
          controller: _confirmPasswordController,
          hintText: '••••••••',
          obscureText: !_isConfirmPasswordVisible,
          hasError: _showValidation && _confirmPasswordError != null,
          suffix: IconButton(
            splashRadius: 20,
            onPressed: () {
              setState(() => _isConfirmPasswordVisible = !_isConfirmPasswordVisible);
            },
            icon: Icon(
              _isConfirmPasswordVisible ? Icons.visibility_off : Icons.visibility,
              size: 20,
              color: const Color(0xFF9E9E9E),
            ),
          ),
        ),
        if (_showValidation && _confirmPasswordError != null) _buildErrorText(_confirmPasswordError!),
        
        const SizedBox(height: 32),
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
            onPressed: _isSubmitting ? null : _onRegisterPressed,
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
                    'Đăng ký tài khoản',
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

  Widget _buildBottomLogin() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text(
          "Đã có tài khoản? ",
          style: TextStyle(
            color: Color(0xFF555555),
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        GestureDetector(
          onTap: () => Navigator.pushReplacementNamed(context, '/login'),
          child: Text(
            'Đăng nhập ngay',
            style: GoogleFonts.beVietnamPro(
              color: const Color(0xFF0F766E),
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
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
}
