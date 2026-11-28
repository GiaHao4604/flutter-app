const { pool } = require('../config/db');

/**
 * Ghi lại nhật ký thao tác của Quản trị viên vào bảng admin_audit_logs.
 * Không ném lỗi để tránh làm gián đoạn luồng nghiệp vụ chính.
 */
async function recordAuditLog(req, action, targetType = null, targetId = null, details = null) {
  try {
    const adminId = Number(req.user?.sub || req.user?.id || 0);
    if (!adminId) return;

    let adminName = req.user?.name || '';
    let adminEmail = req.user?.email || '';

    if (!adminName) {
      const [rows] = await pool.query('SELECT name, email FROM users WHERE id = ? LIMIT 1', [adminId]);
      adminName = rows[0]?.name || `Admin ${adminId}`;
      adminEmail = rows[0]?.email || adminEmail;
    }

    await pool.query(
      `INSERT INTO admin_audit_logs (admin_id, admin_name, admin_email, action, target_type, target_id, details)
       VALUES (?, ?, ?, ?, ?, ?, ?)`,
      [
        adminId,
        adminName,
        adminEmail || null,
        action,
        targetType,
        targetId != null ? String(targetId) : null,
        details,
      ]
    );
  } catch (err) {
    console.warn('[AuditLog] Không thể ghi log:', err.message);
  }
}

module.exports = { recordAuditLog };
