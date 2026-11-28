const { pool } = require('../config/db');
const { getIO } = require('../utils/socket');
const { recordAuditLog } = require('../utils/auditLogger');
const { sendFcmToUser, sendFcmToUsers } = require('../utils/fcmHelper');

// 1. Lấy thông báo tổng hợp cho Admin (Báo cáo vi phạm + Góp ý mới chưa đọc)
async function getAdminAlerts(req, res) {
  try {
    const [[{ pending_reports_count }]] = await pool.query(
      'SELECT COUNT(*) as pending_reports_count FROM post_reports WHERE status = "pending"'
    );

    const [[{ pending_feedbacks_count }]] = await pool.query(
      'SELECT COUNT(*) as pending_feedbacks_count FROM feedbacks WHERE status = "pending"'
    );

    // Lấy 5 báo cáo mới nhất
    const [recentReports] = await pool.query(`
      SELECT 
        pr.id, pr.reason, pr.created_at, 'report' as type,
        COALESCE(u.name, 'Người dùng') as sender_name
      FROM post_reports pr
      LEFT JOIN users u ON pr.user_id = u.id
      WHERE pr.status = 'pending'
      ORDER BY pr.created_at DESC
      LIMIT 5
    `);

    // Lấy 5 góp ý mới nhất
    const [recentFeedbacks] = await pool.query(`
      SELECT 
        f.id, f.topic, f.content as reason, f.created_at, 'feedback' as type,
        COALESCE(u.name, 'Người dùng') as sender_name
      FROM feedbacks f
      LEFT JOIN users u ON f.user_id = u.id
      WHERE f.status = 'pending'
      ORDER BY f.created_at DESC
      LIMIT 5
    `);

    const alerts = [...recentReports, ...recentFeedbacks].sort(
      (a, b) => new Date(b.created_at) - new Date(a.created_at)
    );

    return res.json({
      success: true,
      unread_total: Number(pending_reports_count) + Number(pending_feedbacks_count),
      pending_reports_count: Number(pending_reports_count),
      pending_feedbacks_count: Number(pending_feedbacks_count),
      alerts: alerts.slice(0, 8)
    });
  } catch (error) {
    console.error('getAdminAlerts error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi khi lấy thông báo Admin' });
  }
}

// 2. Admin chủ động gửi thông báo hệ thống đến người dùng (Broadcast hoặc Cá nhân)
async function broadcastNotification(req, res) {
  try {
    const { target = 'all', userId, title, body } = req.body;

    if (!title || !title.trim() || !body || !body.trim()) {
      return res.status(400).json({ success: false, message: 'Vui lòng nhập tiêu đề và nội dung thông báo' });
    }

    const cleanTitle = title.trim();
    const cleanBody = body.trim();
    const io = getIO();

    if (target === 'single' && userId) {
      // Gửi riêng cho 1 người dùng
      await pool.query(
        `INSERT INTO notifications (user_id, title, body, type, data_id)
         VALUES (?, ?, ?, 'system', NULL)`,
        [userId, cleanTitle, cleanBody]
      );

      if (io) {
        io.to(`user_${userId}`).emit('system_notification', {
          title: cleanTitle,
          body: cleanBody
        });
      }

      sendFcmToUser(userId, {
        title: cleanTitle,
        body: cleanBody,
        data: { type: 'system' },
      });

      await recordAuditLog(req, 'Gửi cảnh báo / thông báo', 'notification', userId, `Tiêu đề: "${cleanTitle}"`);

      return res.json({ success: true, message: 'Đã gửi thông báo đến người dùng thành công!' });
    }

    // Gửi cho TOÀN BỘ người dùng
    const [users] = await pool.query('SELECT id FROM users');
    if (users.length > 0) {
      const values = users.map(u => [u.id, cleanTitle, cleanBody, 'system', null]);
      await pool.query(
        'INSERT INTO notifications (user_id, title, body, type, data_id) VALUES ?',
        [values]
      );

      if (io) {
        io.emit('system_notification', {
          title: cleanTitle,
          body: cleanBody
        });
      }

      sendFcmToUsers(users.map((u) => u.id), {
        title: cleanTitle,
        body: cleanBody,
        data: { type: 'system' },
      });
    }

    await recordAuditLog(req, 'Phát thông báo hệ thống', 'notification', 'all', `Gửi toàn hệ thống (${users.length} tài khoản): "${cleanTitle}"`);

    return res.json({
      success: true,
      message: `Đã gửi thông báo đến tất cả ${users.length} người dùng trên hệ thống!`
    });
  } catch (error) {
    console.error('broadcastNotification error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi server khi gửi thông báo' });
  }
}

// 3. Lấy lịch sử thông báo đã gửi từ admin_audit_logs
async function getBroadcastHistory(req, res) {
  try {
    const safeLimit = Math.min(Math.max(Number(req.query.limit) || 30, 1), 100);
    const [rows] = await pool.query(
      `SELECT id, admin_id, admin_name, admin_email, action, target_id, details, created_at
       FROM admin_audit_logs
       WHERE target_type = 'notification'
       ORDER BY created_at DESC
       LIMIT ?`,
      [safeLimit]
    );
    return res.json({ success: true, data: rows });
  } catch (error) {
    console.error('getBroadcastHistory error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi server khi tải lịch sử thông báo' });
  }
}

module.exports = {
  getAdminAlerts,
  broadcastNotification,
  getBroadcastHistory
};
