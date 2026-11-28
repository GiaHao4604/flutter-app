const { pool } = require('../config/db');
const { uploadImageBuffer } = require('../utils/cloudinaryHelper');
const { getIO } = require('../utils/socket');
const { recordAuditLog } = require('../utils/auditLogger');
const { sendFcmToUser } = require('../utils/fcmHelper');

// 1. Người dùng gửi đóng góp ý kiến & báo lỗi (kèm ảnh minh chứng nếu có)
async function submitFeedback(req, res) {
  try {
    const userId = Number(req.user?.sub);
    const { topic = '💡 Đề xuất tính năng', rating = '😍 Rất thích', content } = req.body;

    if (!content || !content.trim()) {
      return res.status(400).json({ success: false, message: 'Vui lòng nhập nội dung góp ý' });
    }

    let imageUrl = null;
    if (req.file && req.file.buffer) {
      try {
        imageUrl = await uploadImageBuffer(req.file.buffer, 'lacky/feedbacks');
      } catch (uploadErr) {
        console.warn('Lỗi tải ảnh minh chứng feedback:', uploadErr.message);
      }
    }

    const [result] = await pool.query(
      `INSERT INTO feedbacks (user_id, topic, rating, content, image_url, status)
       VALUES (?, ?, ?, ?, ?, 'pending')`,
      [userId, topic.trim(), rating.trim(), content.trim(), imageUrl]
    );

    // Lấy thông tin user để gửi thông báo realtime cho Admin Web
    let userName = 'Người dùng';
    try {
      const [u] = await pool.query('SELECT name FROM users WHERE id = ?', [userId]);
      if (u[0]?.name) userName = u[0].name;

      const io = getIO();
      if (io) {
        io.emit('admin_new_alert', {
          id: result.insertId,
          type: 'feedback',
          title: `Ý kiến đóng góp mới từ ${userName}`,
          body: `[${topic}] ${content.substring(0, 80)}...`,
          created_at: new Date()
        });
      }
    } catch (_) {}

    return res.status(201).json({
      success: true,
      message: 'Cảm ơn bạn đã gửi ý kiến đóng góp cho LắcKy!',
      data: { id: result.insertId, image_url: imageUrl }
    });
  } catch (error) {
    console.error('submitFeedback error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi server khi gửi góp ý' });
  }
}

// 2. Admin lấy danh sách ý kiến đóng góp & báo lỗi
async function getAllFeedbacks(req, res) {
  try {
    const [rows] = await pool.query(`
      SELECT 
        f.id, f.topic, f.rating, f.content, f.image_url, f.status, f.admin_reply, f.created_at,
        u.id as user_id, u.name as user_name, u.email as user_email, u.avatar_url as user_avatar, u.phone_number as user_phone
      FROM feedbacks f
      JOIN users u ON f.user_id = u.id
      ORDER BY f.status ASC, f.created_at DESC
    `);

    return res.json({ success: true, data: rows });
  } catch (error) {
    console.error('getAllFeedbacks error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi khi tải danh sách góp ý' });
  }
}

// 3. Admin gửi phản hồi trực tiếp đến người dùng
async function replyFeedback(req, res) {
  try {
    const feedbackId = Number(req.params.id);
    const { reply } = req.body;

    if (!reply || !reply.trim()) {
      return res.status(400).json({ success: false, message: 'Vui lòng nhập nội dung phản hồi' });
    }

    const [rows] = await pool.query('SELECT * FROM feedbacks WHERE id = ?', [feedbackId]);
    if (rows.length === 0) {
      return res.status(404).json({ success: false, message: 'Không tìm thấy ý kiến đóng góp này' });
    }
    const fb = rows[0];

    // Cập nhật trạng thái
    await pool.query(
      'UPDATE feedbacks SET status = "responded", admin_reply = ? WHERE id = ?',
      [reply.trim(), feedbackId]
    );

    // Gửi thông báo vào hộp thư người dùng trong App
    const notifTitle = 'Phản hồi từ Ban Quản Trị LắcKy';
    const notifBody = `Về góp ý "${fb.topic}": ${reply.trim()}`;

    await pool.query(
      `INSERT INTO notifications (user_id, title, body, type, data_id)
       VALUES (?, ?, ?, 'system', ?)`,
      [fb.user_id, notifTitle, notifBody, feedbackId]
    );

    // Realtime notification qua Socket.IO tới người dùng
    try {
      const io = getIO();
      if (io) {
        io.to(`user_${fb.user_id}`).emit('system_notification', {
          title: notifTitle,
          body: notifBody,
          feedback_id: feedbackId
        });
      }
    } catch (_) {}

    sendFcmToUser(fb.user_id, {
      title: notifTitle,
      body: notifBody,
      data: { type: 'system', feedback_id: feedbackId },
    });

    await recordAuditLog(req, 'Phản hồi góp ý', 'feedback', feedbackId, `Trả lời góp ý: "${reply.trim().substring(0, 80)}"`);

    return res.json({
      success: true,
      message: 'Đã gửi phản hồi thành công đến người dùng!'
    });
  } catch (error) {
    console.error('replyFeedback error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi khi gửi phản hồi' });
  }
}

// 4. Xóa ý kiến đóng góp
async function deleteFeedback(req, res) {
  try {
    const feedbackId = Number(req.params.id);
    await pool.query('DELETE FROM feedbacks WHERE id = ?', [feedbackId]);
    await recordAuditLog(req, 'Xóa góp ý', 'feedback', feedbackId, 'Xóa ý kiến đóng góp của người dùng');
    return res.json({ success: true, message: 'Đã xóa ý kiến đóng góp' });
  } catch (error) {
    console.error('deleteFeedback error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi khi xóa ý kiến' });
  }
}

module.exports = {
  submitFeedback,
  getAllFeedbacks,
  replyFeedback,
  deleteFeedback
};
