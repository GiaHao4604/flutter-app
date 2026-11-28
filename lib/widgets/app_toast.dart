import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

enum ToastType { success, warning, error, info }

class AppToast {
  /// Tắt hoàn toàn Toast thành công (thao tác mượt mà, không làm gián đoạn màn hình)
  static void showSuccess(BuildContext context, String message) {
    // Silent - Không làm phiền người dùng
  }

  /// Chỉ hiển thị khi có cảnh báo quan trọng
  static void showWarning(BuildContext context, String message) {
    _show(context, message, ToastType.warning);
  }

  /// Chỉ hiển thị khi có lỗi thật sự
  static void showError(BuildContext context, String message) {
    _show(context, message, ToastType.error);
  }

  /// Tắt Toast thông tin / đang tải rườm rà
  static void showInfo(BuildContext context, String message, {bool isLoading = false}) {
    // Silent - Không làm phiền người dùng
  }

  static void _show(
    BuildContext context,
    String message,
    ToastType type,
  ) {
    // Ẩn thông báo cũ nếu đang hiện
    final scaffold = ScaffoldMessenger.of(context);
    scaffold.hideCurrentSnackBar();

    Color iconBgColor;
    Color iconColor;
    IconData iconData;
    Color borderColor;

    switch (type) {
      case ToastType.warning:
        iconBgColor = const Color(0xFFFEF3C7);
        iconColor = const Color(0xFFD97706);
        iconData = Icons.warning_amber_rounded;
        borderColor = const Color(0xFFFDE68A);
        break;
      case ToastType.error:
        iconBgColor = const Color(0xFFFEE2E2);
        iconColor = const Color(0xFFDC2626);
        iconData = Icons.error_outline_rounded;
        borderColor = const Color(0xFFFECACA);
        break;
      default:
        return;
    }

    final snackBar = SnackBar(
      elevation: 0,
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.transparent,
      dismissDirection: DismissDirection.horizontal,
      duration: const Duration(milliseconds: 2500),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 76),
      content: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 14,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: iconBgColor,
                shape: BoxShape.circle,
              ),
              child: Icon(iconData, color: iconColor, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: GoogleFonts.beVietnamPro(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF1F2937),
                  height: 1.3,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );

    scaffold.showSnackBar(snackBar);
  }
}
