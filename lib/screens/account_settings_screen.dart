import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_application_1/services/auth_api_service.dart';
import 'package:flutter_application_1/services/auth_session_service.dart';
import 'package:flutter_application_1/services/post_api_service.dart';
import 'package:flutter_application_1/widgets/app_toast.dart';

class AccountSettingsScreen extends StatefulWidget {
  final Map<String, dynamic>? userData;
  final VoidCallback onProfileUpdated;

  const AccountSettingsScreen({
    super.key,
    required this.userData,
    required this.onProfileUpdated,
  });

  @override
  State<AccountSettingsScreen> createState() => _AccountSettingsScreenState();
}

class _AccountSettingsScreenState extends State<AccountSettingsScreen> {
  final AuthApiService _authApiService = AuthApiService();
  final AuthSessionService _sessionService = AuthSessionService();

  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _addressController;
  late String _email;
  String? _avatarUrl;
  bool _isSavingName = false;
  bool _isSavingPhone = false;
  bool _isSavingAddress = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.userData?['name'] ?? '');
    _phoneController = TextEditingController(
      text: (widget.userData?['phone_number'] ?? widget.userData?['phone'] ?? '').toString(),
    );
    _addressController = TextEditingController(
      text: (widget.userData?['address'] ?? widget.userData?['current_address'] ?? '').toString(),
    );
    _email = widget.userData?['email'] ?? 'Chưa có email';
    _avatarUrl = widget.userData?['avatar_url']?.toString();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadAvatar() async {
    final picker = ImagePicker();
    try {
      final pickedFile = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );

      if (pickedFile == null) return;

      final token = await _sessionService.getToken();
      if (token == null || token.isEmpty) {
        if (mounted) AppToast.showWarning(context, 'Bạn chưa đăng nhập');
        return;
      }

      if (mounted) {
        AppToast.showInfo(context, 'Đang cập nhật ảnh đại diện...', isLoading: true);
      }

      final bytes = await pickedFile.readAsBytes();
      final result = await _authApiService.uploadAvatar(
        imageBytes: bytes,
        imageName: pickedFile.name,
        token: token,
      );

      if (!mounted) return;

      if (result.success) {
        AppToast.showSuccess(context, 'Đã cập nhật ảnh đại diện thành công!');
        widget.onProfileUpdated();
        final me = await _authApiService.getMe(token: token);
        if (me.success && mounted) {
          setState(() {
            _avatarUrl = me.data?['avatar_url']?.toString();
          });
        }
      } else {
        AppToast.showError(context, result.message);
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, 'Lỗi chọn ảnh: $e');
      }
    }
  }

  Future<void> _saveName() async {
    final newName = _nameController.text.trim();
    if (newName.isEmpty) {
      AppToast.showWarning(context, 'Tên không được để trống');
      return;
    }

    final token = await _sessionService.getToken();
    if (!mounted || token == null) return;

    setState(() => _isSavingName = true);
    AppToast.showInfo(context, 'Đang lưu tên mới...', isLoading: true);

    final res = await _authApiService.updateProfile(token: token, name: newName);
    if (!mounted) return;
    setState(() => _isSavingName = false);

    if (res.success) {
      AppToast.showSuccess(context, 'Đã đổi tên thành công!');
      widget.onProfileUpdated();
    } else {
      AppToast.showError(context, res.message);
    }
  }

  Future<void> _savePhone() async {
    final newPhone = _phoneController.text.trim();

    final token = await _sessionService.getToken();
    if (!mounted || token == null) return;

    setState(() => _isSavingPhone = true);
    AppToast.showInfo(context, 'Đang lưu số điện thoại...', isLoading: true);

    final res = await _authApiService.updateProfile(token: token, phoneNumber: newPhone);
    if (!mounted) return;
    setState(() => _isSavingPhone = false);

    if (res.success) {
      AppToast.showSuccess(context, 'Đã cập nhật số điện thoại thành công!');
      widget.onProfileUpdated();
    } else {
      AppToast.showError(context, res.message);
    }
  }

  Future<void> _saveAddress() async {
    final newAddress = _addressController.text.trim();

    final token = await _sessionService.getToken();
    if (!mounted || token == null) return;

    setState(() => _isSavingAddress = true);
    AppToast.showInfo(context, 'Đang lưu địa chỉ...', isLoading: true);

    final res = await _authApiService.updateProfile(token: token, address: newAddress);
    if (!mounted) return;
    setState(() => _isSavingAddress = false);

    if (res.success) {
      AppToast.showSuccess(context, 'Đã cập nhật địa chỉ thành công!');
      widget.onProfileUpdated();
    } else {
      AppToast.showError(context, res.message);
    }
  }

  void _showChangePasswordBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (_) => _ChangePasswordDialog(
        authApiService: _authApiService,
        sessionService: _sessionService,
        onForgotPassword: () {
          Navigator.pop(context);
          _showForgotPasswordOtpSheet();
        },
      ),
    );
  }

  void _showForgotPasswordOtpSheet() {
    String step = 'email'; // 'email' -> 'otp' -> 'reset'
    final fpEmailController = TextEditingController(text: _email != 'Chưa có email' ? _email : '');
    final fpOtpController = TextEditingController();
    final fpOtpFocusNode = FocusNode();
    final fpPasswordController = TextEditingController();
    final fpConfirmPassController = TextEditingController();
    bool isProcessing = false;
    bool obscureNew = true;
    bool obscureConfirm = true;
    bool hasOtpError = false;
    int failedOtpAttempts = 0;
    String? errorMessage;
    String? successMessage;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (dialogCtx, setSheetState) {
            Widget buildInputField({
              required String label,
              required String hint,
              required TextEditingController controller,
              required bool obscure,
              required VoidCallback onToggleObscure,
            }) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: GoogleFonts.beVietnamPro(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey.shade700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: controller,
                    obscureText: obscure,
                    style: GoogleFonts.beVietnamPro(fontSize: 13.5, color: Colors.grey.shade900),
                    decoration: InputDecoration(
                      hintText: hint,
                      hintStyle: GoogleFonts.beVietnamPro(fontSize: 13, color: Colors.grey.shade400),
                      prefixIcon: Icon(Icons.lock_outline_rounded, size: 18, color: Colors.grey.shade500),
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                          size: 18,
                          color: Colors.grey.shade500,
                        ),
                        splashRadius: 18,
                        onPressed: onToggleObscure,
                      ),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: Colors.grey.shade200),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: Colors.grey.shade200),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFF0F766E), width: 1.4),
                      ),
                    ),
                  ),
                ],
              );
            }

            Future<void> submitEmail() async {
              final email = fpEmailController.text.trim();
              if (email.isEmpty || !email.contains('@')) {
                setSheetState(() => errorMessage = 'Email không hợp lệ');
                return;
              }
              setSheetState(() {
                isProcessing = true;
                errorMessage = null;
                successMessage = null;
                hasOtpError = false;
                failedOtpAttempts = 0;
                fpOtpController.clear();
              });

              final result = await _authApiService.forgotPassword(email: email);
              setSheetState(() {
                isProcessing = false;
                if (result.success) {
                  step = 'otp';
                  successMessage = result.message.isNotEmpty ? result.message : 'Mã OTP đã được gửi về email của bạn.';
                } else {
                  errorMessage = result.message;
                }
              });
            }

            Future<void> verifyOtpStep() async {
              if (isProcessing) return;
              final email = fpEmailController.text.trim();
              final otp = fpOtpController.text.trim();

              if (otp.length < 6) {
                setSheetState(() {
                  hasOtpError = true;
                  errorMessage = 'Vui lòng nhập đủ 6 chữ số OTP';
                });
                return;
              }

              setSheetState(() {
                isProcessing = true;
                errorMessage = null;
                hasOtpError = false;
              });

              final result = await _authApiService.verifyResetOtp(
                email: email,
                otpCode: otp,
              );

              setSheetState(() => isProcessing = false);

              if (result.success) {
                setSheetState(() {
                  hasOtpError = false;
                  failedOtpAttempts = 0;
                  errorMessage = null;
                  successMessage = null;
                  step = 'reset';
                });
              } else {
                failedOtpAttempts++;
                fpOtpController.clear();
                if (failedOtpAttempts >= 3) {
                  setSheetState(() {
                    hasOtpError = false;
                    failedOtpAttempts = 0;
                    step = 'email';
                    errorMessage = 'Bạn đã nhập sai mã OTP 3 lần. Vui lòng yêu cầu gửi lại mã mới.';
                  });
                } else {
                  final remaining = 3 - failedOtpAttempts;
                  setSheetState(() {
                    hasOtpError = true;
                    errorMessage = 'Mã OTP không đúng. Bạn còn $remaining lần thử.';
                  });
                }
              }
            }

            Future<void> submitReset() async {
              if (isProcessing) return;
              final email = fpEmailController.text.trim();
              final otp = fpOtpController.text.trim();
              final newPass = fpPasswordController.text.trim();
              final confirmPass = fpConfirmPassController.text.trim();

              if (newPass.length < 6) {
                setSheetState(() => errorMessage = 'Mật khẩu mới phải từ 6 ký tự trở lên');
                return;
              }
              if (newPass != confirmPass) {
                setSheetState(() => errorMessage = 'Xác nhận mật khẩu không khớp');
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

              setSheetState(() => isProcessing = false);

              if (result.success) {
                if (dialogCtx.mounted) {
                  Navigator.pop(dialogCtx);
                }
                if (mounted) {
                  AppToast.showSuccess(context, 'Đặt lại mật khẩu thành công!');
                }
              } else {
                setSheetState(() => errorMessage = result.message);
              }
            }

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 12,
                bottom: MediaQuery.of(dialogCtx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Handle bar
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),

                    // Header (No back button)
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0x140F766E),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            step == 'reset' ? Icons.lock_reset_rounded : Icons.mark_email_read_rounded,
                            size: 20,
                            color: const Color(0xFF0F766E),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                step == 'email'
                                    ? 'Khôi phục mật khẩu'
                                    : (step == 'otp' ? 'Xác thực mã OTP' : 'Đặt lại mật khẩu'),
                                style: GoogleFonts.beVietnamPro(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.grey.shade900),
                              ),
                              Text(
                                step == 'email'
                                    ? 'Nhập email để nhận mã OTP'
                                    : (step == 'otp' ? 'Nhập mã 6 số đã gửi về email' : 'Tạo mật khẩu mới cho tài khoản'),
                                style: GoogleFonts.beVietnamPro(fontSize: 11.5, color: Colors.grey.shade500),
                              ),
                            ],
                          ),
                        ),
                        InkWell(
                          onTap: () => Navigator.pop(dialogCtx),
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.close_rounded, size: 16, color: Colors.grey.shade600),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    if (successMessage != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFBBF7D0)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                successMessage!,
                                style: GoogleFonts.beVietnamPro(color: const Color(0xFF15803D), fontSize: 12, fontWeight: FontWeight.w500),
                              ),
                            ),
                          ],
                        ),
                      ),

                    if (errorMessage != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626), size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                errorMessage!,
                                style: GoogleFonts.beVietnamPro(color: const Color(0xFFB91C1C), fontSize: 12, fontWeight: FontWeight.w500),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // STEP 1: NHẬP EMAIL
                    if (step == 'email') ...[
                      Text(
                        'Nhập email tài khoản của bạn để nhận mã xác thực OTP khôi phục mật khẩu.',
                        style: GoogleFonts.beVietnamPro(fontSize: 12.5, color: Colors.grey.shade600, height: 1.4),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Email tài khoản',
                        style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade700),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: fpEmailController,
                        keyboardType: TextInputType.emailAddress,
                        style: GoogleFonts.beVietnamPro(fontSize: 13.5, color: Colors.grey.shade900),
                        decoration: InputDecoration(
                          hintText: 'name@example.com',
                          hintStyle: GoogleFonts.beVietnamPro(fontSize: 13, color: Colors.grey.shade400),
                          prefixIcon: Icon(Icons.email_outlined, size: 18, color: Colors.grey.shade500),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade200)),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade200)),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF0F766E), width: 1.4)),
                        ),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: ElevatedButton(
                          onPressed: isProcessing ? null : submitEmail,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0F766E),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: isProcessing
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                              : Text('Gửi mã OTP', style: GoogleFonts.beVietnamPro(fontSize: 13.5, fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ]

                    // STEP 2: NHẬP 6 Ô OTP HÌNH VUÔNG (CÓ DẤU CHẤM TRÒN Ở GIỮA, ĐỎ VIỀN KHI SAI)
                    else if (step == 'otp') ...[
                      Text(
                        'Mã OTP 6 chữ số đã được gửi đến email ${fpEmailController.text.trim()}. Vui lòng kiểm tra hộp thư.',
                        style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey.shade600, height: 1.4),
                      ),
                      const SizedBox(height: 18),

                      // 6 Square OTP Boxes
                      Center(
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: List.generate(6, (index) {
                                final text = fpOtpController.text;
                                final hasChar = index < text.length;
                                final char = hasChar ? text[index] : '';
                                final isCurrent = fpOtpFocusNode.hasFocus && index == text.length;

                                Color boxBorderColor;
                                Color boxBgColor = const Color(0xFFF8FAFC);
                                if (hasOtpError) {
                                  boxBorderColor = Colors.redAccent;
                                  boxBgColor = const Color(0xFFFEF2F2);
                                } else if (isCurrent) {
                                  boxBorderColor = const Color(0xFF0F766E);
                                } else if (hasChar) {
                                  boxBorderColor = const Color(0xFF0F766E);
                                } else {
                                  boxBorderColor = Colors.grey.shade300;
                                }

                                return AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  width: 44,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: boxBgColor,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: boxBorderColor,
                                      width: (isCurrent || hasOtpError) ? 1.6 : 1.2,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: hasChar
                                      ? Text(
                                          char,
                                          style: GoogleFonts.beVietnamPro(
                                            fontSize: 18,
                                            fontWeight: FontWeight.bold,
                                            color: hasOtpError ? Colors.redAccent : const Color(0xFF0F766E),
                                          ),
                                        )
                                      : Container(
                                          width: 7,
                                          height: 7,
                                          decoration: BoxDecoration(
                                            color: hasOtpError ? Colors.red.shade300 : Colors.grey.shade400,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                );
                              }),
                            ),
                            Opacity(
                              opacity: 0.0,
                              child: TextField(
                                controller: fpOtpController,
                                focusNode: fpOtpFocusNode,
                                keyboardType: TextInputType.number,
                                maxLength: 6,
                                autofocus: true,
                                onChanged: (val) {
                                  setSheetState(() {
                                    if (hasOtpError) hasOtpError = false;
                                    if (errorMessage != null) errorMessage = null;
                                  });
                                  if (val.trim().length == 6) {
                                    verifyOtpStep();
                                  }
                                },
                                decoration: const InputDecoration(
                                  counterText: '',
                                  border: InputBorder.none,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: ElevatedButton(
                          onPressed: isProcessing ? null : verifyOtpStep,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0F766E),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: isProcessing
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                              : Text('Xác nhận mã OTP', style: GoogleFonts.beVietnamPro(fontSize: 13.5, fontWeight: FontWeight.w600)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Center(
                        child: TextButton(
                          onPressed: isProcessing ? null : submitEmail,
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            isProcessing ? 'Đang gửi lại mã...' : 'Chưa nhận được mã? Gửi lại OTP',
                            style: GoogleFonts.beVietnamPro(fontSize: 12, color: const Color(0xFF0F766E), fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ]

                    // STEP 3: ĐẶT LẠI MẬT KHẨU MỚI
                    else if (step == 'reset') ...[
                      Text(
                        'Mã OTP hợp lệ. Vui lòng nhập mật khẩu mới để hoàn tất khôi phục tài khoản.',
                        style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey.shade600, height: 1.4),
                      ),
                      const SizedBox(height: 14),
                      buildInputField(
                        label: 'Mật khẩu mới',
                        hint: 'Tối thiểu 6 ký tự',
                        controller: fpPasswordController,
                        obscure: obscureNew,
                        onToggleObscure: () => setSheetState(() => obscureNew = !obscureNew),
                      ),
                      const SizedBox(height: 12),
                      buildInputField(
                        label: 'Xác nhận mật khẩu mới',
                        hint: 'Nhập lại mật khẩu mới',
                        controller: fpConfirmPassController,
                        obscure: obscureConfirm,
                        onToggleObscure: () => setSheetState(() => obscureConfirm = !obscureConfirm),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: ElevatedButton(
                          onPressed: isProcessing ? null : submitReset,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0F766E),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: isProcessing
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                              : Text('Đặt lại mật khẩu', style: GoogleFonts.beVietnamPro(fontSize: 13.5, fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final resolvedAvatar = PostApiService.resolveMediaUrl(_avatarUrl);
    final name = _nameController.text.trim();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.black87, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: Text(
          'Cài đặt tài khoản',
          style: GoogleFonts.beVietnamPro(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Khối Avatar & Đổi ảnh
            Container(
              width: double.infinity,
              color: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              child: Column(
                children: [
                  Stack(
                    children: [
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.teal.shade50,
                          border: Border.all(color: Colors.teal.shade100, width: 2),
                          boxShadow: const [
                            BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2)),
                          ],
                        ),
                        child: ClipOval(
                          child: resolvedAvatar.isNotEmpty
                              ? Image.network(
                                  resolvedAvatar,
                                  width: 96,
                                  height: 96,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) => Center(
                                    child: Text(
                                      name.isNotEmpty ? name[0].toUpperCase() : 'U',
                                      style: GoogleFonts.beVietnamPro(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.teal.shade800),
                                    ),
                                  ),
                                )
                              : Center(
                                  child: Text(
                                    name.isNotEmpty ? name[0].toUpperCase() : 'U',
                                    style: GoogleFonts.beVietnamPro(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.teal.shade800),
                                  ),
                                ),
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: GestureDetector(
                          onTap: _pickAndUploadAvatar,
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: const Color(0xFF0F766E),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                              boxShadow: const [
                                BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2)),
                              ],
                            ),
                            child: const Center(
                              child: Icon(Icons.photo_library_rounded, color: Colors.white, size: 15),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: _pickAndUploadAvatar,
                    icon: const Icon(Icons.photo_library_rounded, size: 16, color: Color(0xFF0F766E)),
                    label: Text(
                      'Đổi ảnh đại diện từ thư viện',
                      style: GoogleFonts.beVietnamPro(color: const Color(0xFF0F766E), fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Nhóm 1: THÔNG TIN CÁ NHÂN
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(
                'THÔNG TIN CÁ NHÂN',
                style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey.shade600, letterSpacing: 0.5),
              ),
            ),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Tài khoản Email
                  Text('Email', style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.grey.shade700)),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF9FAFB),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.email_outlined, size: 18, color: Color(0xFF0F766E)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _email,
                            style: GoogleFonts.beVietnamPro(fontSize: 14, color: Colors.grey.shade800, fontWeight: FontWeight.w500),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 2. Tên hiển thị (Cho phép sửa)
                  Text('Tên hiển thị', style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.grey.shade700)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _nameController,
                          style: GoogleFonts.beVietnamPro(fontSize: 14),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: const Color(0xFFF9FAFB),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF0F766E), width: 1.8)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        onPressed: _isSavingName ? null : _saveName,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F766E),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                        child: Text('Lưu', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // 3. Số điện thoại (Cho phép sửa & tự động điền khi chốt tặng đồ)
                  Text('Số điện thoại liên lạc', style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.grey.shade700)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          style: GoogleFonts.beVietnamPro(fontSize: 14),
                          decoration: InputDecoration(
                            hintText: 'Nhập SĐT để tự điền khi tặng đồ...',
                            hintStyle: GoogleFonts.beVietnamPro(fontSize: 13, color: Colors.grey.shade400),
                            prefixIcon: const Icon(Icons.phone_outlined, color: Color(0xFF0F766E), size: 18),
                            filled: true,
                            fillColor: const Color(0xFFF9FAFB),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF0F766E), width: 1.8)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        onPressed: _isSavingPhone ? null : _savePhone,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F766E),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                        child: Text('Lưu', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('* Số điện thoại sẽ tự động điền khi bạn chốt tặng đồ cho người khác', style: GoogleFonts.beVietnamPro(fontSize: 11.5, color: Colors.grey.shade500)),
                  const SizedBox(height: 18),

                  // 4. Địa chỉ (Điểm hẹn mặc định)
                  Text('Địa chỉ', style: GoogleFonts.beVietnamPro(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.grey.shade700)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _addressController,
                          style: GoogleFonts.beVietnamPro(fontSize: 14),
                          decoration: InputDecoration(
                            hintText: 'VD: 123 Lê Duẩn, Hải Châu, Đà Nẵng...',
                            hintStyle: GoogleFonts.beVietnamPro(fontSize: 13, color: Colors.grey.shade400),
                            prefixIcon: const Icon(Icons.location_on_outlined, color: Color(0xFF0F766E), size: 18),
                            filled: true,
                            fillColor: const Color(0xFFF9FAFB),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF0F766E), width: 1.8)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        onPressed: _isSavingAddress ? null : _saveAddress,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F766E),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                        child: Text('Lưu', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('* Tự động điền làm địa chỉ hẹn lấy đồ khi bạn đồng ý tặng đồ', style: GoogleFonts.beVietnamPro(fontSize: 11.5, color: Colors.grey.shade500)),
                  const SizedBox(height: 16),

                  // Khung ghi chú bảo mật thông tin
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBBF7D0)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.verified_user_outlined, color: Color(0xFF16A34A), size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Mọi thông tin hồ sơ của bạn đều được bảo mật an toàn và chỉ hiển thị trong cuộc trò chuyện khi bạn chủ động xác nhận trao tặng đồ.',
                            style: GoogleFonts.beVietnamPro(
                              fontSize: 11.5,
                              color: const Color(0xFF15803D),
                              height: 1.4,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Nhóm 2: BẢO MẬT TÀI KHOẢN
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(
                'BẢO MẬT TÀI KHOẢN',
                style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey.shade600, letterSpacing: 0.5),
              ),
            ),
            Container(
              color: Colors.white,
              child: ListTile(
                leading: const Icon(Icons.lock_outline_rounded, color: Color(0xFF0F766E)),
                title: Text('Đổi mật khẩu', style: GoogleFonts.beVietnamPro(fontWeight: FontWeight.w600, fontSize: 14.5)),
                subtitle: Text('Bảo mật tài khoản định kỳ', style: GoogleFonts.beVietnamPro(fontSize: 12, color: Colors.grey)),
                trailing: const Icon(Icons.chevron_right_rounded, color: Colors.grey),
                onTap: _showChangePasswordBottomSheet,
              ),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog({
    required this.authApiService,
    required this.sessionService,
    this.onForgotPassword,
  });

  final AuthApiService authApiService;
  final AuthSessionService sessionService;
  final VoidCallback? onForgotPassword;

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  late final TextEditingController _currentController;
  late final TextEditingController _newController;
  late final TextEditingController _confirmController;

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isSubmitting = false;
  String? _currentPasswordError;
  String? _newPasswordError;
  String? _confirmPasswordError;

  @override
  void initState() {
    super.initState();
    _currentController = TextEditingController();
    _newController = TextEditingController();
    _confirmController = TextEditingController();
  }

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _validateAndSubmit() async {
    if (_isSubmitting) return;

    final current = _currentController.text.trim();
    final next = _newController.text.trim();
    final confirm = _confirmController.text.trim();

    setState(() {
      _currentPasswordError = current.isEmpty ? 'Vui lòng nhập mật khẩu hiện tại' : null;
      _newPasswordError = next.isEmpty || next.length < 6 ? 'Mật khẩu tối thiểu 6 kí tự' : null;
      _confirmPasswordError = confirm.isEmpty
          ? 'Vui lòng xác nhận mật khẩu mới'
          : (confirm != next ? 'Mật khẩu xác nhận không khớp' : null);
    });

    if (_currentPasswordError != null || _newPasswordError != null || _confirmPasswordError != null) {
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    final token = await widget.sessionService.getToken();
    if (token == null || token.trim().isEmpty) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _currentPasswordError = 'Phiên đăng nhập hết hạn, vui lòng đăng nhập lại';
      });
      return;
    }

    final res = await widget.authApiService.changePassword(
      token: token,
      currentPassword: current,
      newPassword: next,
      confirmPassword: confirm,
    );

    if (!mounted) return;

    if (res.success) {
      FocusManager.instance.primaryFocus?.unfocus();
      Navigator.of(context).pop();
      AppToast.showSuccess(context, 'Đổi mật khẩu thành công!');
    } else {
      setState(() {
        _isSubmitting = false;
        final msg = res.message.trim();
        _currentPasswordError = msg.isNotEmpty ? msg : 'Mật khẩu hiện tại không đúng';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.86,
          ),
          child: Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0x140F766E),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.lock_reset_rounded, size: 20, color: Color(0xFF0F766E)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Đổi mật khẩu',
                              style: GoogleFonts.beVietnamPro(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.grey.shade900),
                            ),
                            Text(
                              'Nhập mật khẩu hiện tại và mật khẩu mới để cập nhật.',
                              style: GoogleFonts.beVietnamPro(fontSize: 11.5, color: Colors.grey.shade500),
                            ),
                          ],
                        ),
                      ),
                      InkWell(
                        onTap: () => Navigator.pop(context),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade100,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.close_rounded, size: 16, color: Colors.grey.shade600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Mật khẩu hiện tại',
                    style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _currentController,
                    obscureText: _obscureCurrent,
                    style: GoogleFonts.beVietnamPro(fontSize: 13.5, color: Colors.grey.shade900),
                    onChanged: (_) {
                      if (_currentPasswordError != null) {
                        setState(() => _currentPasswordError = null);
                      }
                    },
                    decoration: InputDecoration(
                      hintText: 'Nhập mật khẩu hiện tại',
                      hintStyle: GoogleFonts.beVietnamPro(fontSize: 13, color: Colors.grey.shade400),
                      prefixIcon: Icon(Icons.lock_outline_rounded, size: 18, color: Colors.grey.shade500),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade200)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: _currentPasswordError != null ? Colors.redAccent : Colors.grey.shade200),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: _currentPasswordError != null ? Colors.redAccent : const Color(0xFF0F766E), width: 1.4),
                      ),
                      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Colors.redAccent, width: 1.4)),
                      focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Colors.redAccent, width: 1.6)),
                      errorText: _currentPasswordError,
                      errorStyle: GoogleFonts.beVietnamPro(fontSize: 11.5, color: Colors.redAccent),
                      suffixIcon: IconButton(
                        icon: Icon(_obscureCurrent ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18, color: Colors.grey.shade500),
                        splashRadius: 18,
                        onPressed: () => setState(() => _obscureCurrent = !_obscureCurrent),
                      ),
                    ),
                  ),
                  if (widget.onForgotPassword != null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: widget.onForgotPassword,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          'Quên mật khẩu hiện tại?',
                          style: GoogleFonts.beVietnamPro(
                            fontSize: 12,
                            color: const Color(0xFF0F766E),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    'Mật khẩu mới',
                    style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _newController,
                    obscureText: _obscureNew,
                    style: GoogleFonts.beVietnamPro(fontSize: 13.5, color: Colors.grey.shade900),
                    onChanged: (_) {
                      if (_newPasswordError != null) {
                        setState(() => _newPasswordError = null);
                      }
                    },
                    decoration: InputDecoration(
                      hintText: 'Tối thiểu 6 ký tự',
                      hintStyle: GoogleFonts.beVietnamPro(fontSize: 13, color: Colors.grey.shade400),
                      prefixIcon: Icon(Icons.lock_outline_rounded, size: 18, color: Colors.grey.shade500),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade200)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: _newPasswordError != null ? Colors.redAccent : Colors.grey.shade200),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: _newPasswordError != null ? Colors.redAccent : const Color(0xFF0F766E), width: 1.4),
                      ),
                      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Colors.redAccent, width: 1.4)),
                      focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Colors.redAccent, width: 1.6)),
                      errorText: _newPasswordError,
                      errorStyle: GoogleFonts.beVietnamPro(fontSize: 11.5, color: Colors.redAccent),
                      suffixIcon: IconButton(
                        icon: Icon(_obscureNew ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18, color: Colors.grey.shade500),
                        splashRadius: 18,
                        onPressed: () => setState(() => _obscureNew = !_obscureNew),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Xác nhận mật khẩu mới',
                    style: GoogleFonts.beVietnamPro(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _confirmController,
                    obscureText: _obscureConfirm,
                    style: GoogleFonts.beVietnamPro(fontSize: 13.5, color: Colors.grey.shade900),
                    onChanged: (_) {
                      if (_confirmPasswordError != null) {
                        setState(() => _confirmPasswordError = null);
                      }
                    },
                    decoration: InputDecoration(
                      hintText: 'Nhập lại mật khẩu mới',
                      hintStyle: GoogleFonts.beVietnamPro(fontSize: 13, color: Colors.grey.shade400),
                      prefixIcon: Icon(Icons.lock_outline_rounded, size: 18, color: Colors.grey.shade500),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade200)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: _confirmPasswordError != null ? Colors.redAccent : Colors.grey.shade200),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: _confirmPasswordError != null ? Colors.redAccent : const Color(0xFF0F766E), width: 1.4),
                      ),
                      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Colors.redAccent, width: 1.4)),
                      focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Colors.redAccent, width: 1.6)),
                      errorText: _confirmPasswordError,
                      errorStyle: GoogleFonts.beVietnamPro(fontSize: 11.5, color: Colors.redAccent),
                      suffixIcon: IconButton(
                        icon: Icon(_obscureConfirm ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18, color: Colors.grey.shade500),
                        splashRadius: 18,
                        onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.grey.shade700,
                            side: BorderSide(color: Colors.grey.shade300),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: _isSubmitting
                              ? null
                              : () async {
                                  final navigator = Navigator.of(context);
                                  FocusManager.instance.primaryFocus?.unfocus();
                                  await Future<void>.delayed(const Duration(milliseconds: 80));
                                  if (!mounted) return;
                                  navigator.pop(null);
                                },
                          child: Text('Hủy', style: GoogleFonts.beVietnamPro(fontSize: 13.5, fontWeight: FontWeight.w600)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0F766E),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: _isSubmitting ? null : _validateAndSubmit,
                          child: _isSubmitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : Text('Lưu', style: GoogleFonts.beVietnamPro(fontSize: 13.5, fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
