const crypto = require('crypto');
const { pool } = require('../config/db');
const { getIO } = require('../utils/socket');
const fs = require('fs/promises');
const path = require('path');
const { deleteCloudOrDiskFile } = require('../utils/cloudinaryHelper');
const { recordAuditLog } = require('../utils/auditLogger');

function hashPassword(password, salt = crypto.randomBytes(16).toString('hex')) {
  const hash = crypto.scryptSync(password, salt, 64).toString('hex');
  return `${salt}:${hash}`;
}

function calculateGrowth(currentCount, prevCount) {
  const current = Number(currentCount) || 0;
  const prev = Number(prevCount) || 0;
  if (prev === 0) {
    if (current > 0) return '+100%';
    return '0%';
  }
  const pct = Math.round(((current - prev) / prev) * 100);
  return `${pct >= 0 ? '+' : ''}${pct}%`;
}

// ==========================================
// 1. DASHBOARD & THỐNG KÊ
// ==========================================

async function getUsersChart(req, res) {
  try {
    // Thống kê số lượng user đăng ký theo từng ngày trong 30 ngày qua
    const [rows] = await pool.query(`
      SELECT DATE(created_at) as date, COUNT(*) as count 
      FROM users 
      WHERE role = "user" AND created_at >= DATE_SUB(CURDATE(), INTERVAL 30 DAY)
      GROUP BY DATE(created_at)
      ORDER BY date ASC
    `);
    
    // Thống kê tổng quan từ Database (chỉ tính tài khoản người dùng thường, không gộp admin)
    const [totalUsersRows] = await pool.query('SELECT COUNT(*) as total FROM users WHERE role = "user"');
    const [totalAdminsRows] = await pool.query('SELECT COUNT(*) as total FROM users WHERE role IN ("admin", "director_admin")');
    const [totalItemsRows] = await pool.query('SELECT COUNT(*) as total FROM items WHERE status != "deleted"');
    
    let totalTransactions = 0;
    try {
      const [transRows] = await pool.query('SELECT COUNT(*) as total FROM transactions');
      totalTransactions = transRows[0]?.total || 0;
    } catch (_) {}

    let totalReports = 0;
    try {
      const [reportRows] = await pool.query('SELECT COUNT(*) as total FROM post_reports WHERE status = "pending"');
      totalReports = reportRows[0]?.total || 0;
    } catch (_) {}

    // Lấy bài đăng thực tế theo từng tháng
    const [postsByMonth] = await pool.query(`
      SELECT MONTH(created_at) as month_idx, COUNT(*) as count
      FROM items
      WHERE created_at >= DATE_SUB(NOW(), INTERVAL 12 MONTH)
      GROUP BY MONTH(created_at)
    `);
    const postMap = {};
    postsByMonth.forEach(r => { postMap[r.month_idx] = r.count; });

    // Lấy giao dịch thực tế theo từng tháng
    const transMap = {};
    try {
      const [transByMonth] = await pool.query(`
        SELECT MONTH(created_at) as month_idx, COUNT(*) as count
        FROM transactions
        WHERE created_at >= DATE_SUB(NOW(), INTERVAL 12 MONTH)
        GROUP BY MONTH(created_at)
      `);
      transByMonth.forEach(r => { transMap[r.month_idx] = r.count; });
    } catch (_) {}

    const months = ['T1', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'T8', 'T9', 'T10', 'T11', 'T12'];
    const monthlyStats = months.map((name, idx) => ({
      month: name,
      posts: postMap[idx + 1] || 0,
      transactions: transMap[idx + 1] || 0,
    }));

    // TÍNH TOÁN TỶ LỆ TĂNG TRƯỞNG THỰC TẾ (THÁNG NÀY SO VỚI THÁNG TRƯỚC)
    // 1. Tăng trưởng Người dùng
    const [userGrowthRows] = await pool.query(`
      SELECT 
        SUM(CASE WHEN created_at >= DATE_FORMAT(NOW(), '%Y-%m-01') THEN 1 ELSE 0 END) as this_month,
        SUM(CASE WHEN created_at >= DATE_SUB(DATE_FORMAT(NOW(), '%Y-%m-01'), INTERVAL 1 MONTH) AND created_at < DATE_FORMAT(NOW(), '%Y-%m-01') THEN 1 ELSE 0 END) as last_month
      FROM users
      WHERE role = "user"
    `);
    const userGrowth = calculateGrowth(userGrowthRows[0]?.this_month, userGrowthRows[0]?.last_month);

    // 2. Tăng trưởng Bài đăng
    const [postGrowthRows] = await pool.query(`
      SELECT 
        SUM(CASE WHEN created_at >= DATE_FORMAT(NOW(), '%Y-%m-01') THEN 1 ELSE 0 END) as this_month,
        SUM(CASE WHEN created_at >= DATE_SUB(DATE_FORMAT(NOW(), '%Y-%m-01'), INTERVAL 1 MONTH) AND created_at < DATE_FORMAT(NOW(), '%Y-%m-01') THEN 1 ELSE 0 END) as last_month
      FROM items
      WHERE status != "deleted"
    `);
    const postGrowth = calculateGrowth(postGrowthRows[0]?.this_month, postGrowthRows[0]?.last_month);

    // 3. Tăng trưởng Giao dịch
    let transactionGrowth = '0%';
    try {
      const [transGrowthRows] = await pool.query(`
        SELECT 
          SUM(CASE WHEN created_at >= DATE_FORMAT(NOW(), '%Y-%m-01') THEN 1 ELSE 0 END) as this_month,
          SUM(CASE WHEN created_at >= DATE_SUB(DATE_FORMAT(NOW(), '%Y-%m-01'), INTERVAL 1 MONTH) AND created_at < DATE_FORMAT(NOW(), '%Y-%m-01') THEN 1 ELSE 0 END) as last_month
        FROM transactions
      `);
      transactionGrowth = calculateGrowth(transGrowthRows[0]?.this_month, transGrowthRows[0]?.last_month);
    } catch (_) {}

    // 4. Tăng trưởng Báo cáo vi phạm
    let reportGrowth = '0%';
    try {
      const [reportGrowthRows] = await pool.query(`
        SELECT 
          SUM(CASE WHEN created_at >= DATE_FORMAT(NOW(), '%Y-%m-01') THEN 1 ELSE 0 END) as this_month,
          SUM(CASE WHEN created_at >= DATE_SUB(DATE_FORMAT(NOW(), '%Y-%m-01'), INTERVAL 1 MONTH) AND created_at < DATE_FORMAT(NOW(), '%Y-%m-01') THEN 1 ELSE 0 END) as last_month
        FROM post_reports
      `);
      reportGrowth = calculateGrowth(reportGrowthRows[0]?.this_month, reportGrowthRows[0]?.last_month);
    } catch (_) {}

    return res.json({
      success: true,
      data: {
        chartData: rows,
        monthlyStats,
        totalUsers: totalUsersRows[0]?.total || 0,
        totalAdmins: totalAdminsRows[0]?.total || 0,
        totalPosts: totalItemsRows[0]?.total || 0,
        totalTransactions: totalTransactions,
        totalReports: totalReports,
        userGrowth,
        postGrowth,
        transactionGrowth,
        reportGrowth
      }
    });
  } catch (error) {
    console.error('getUsersChart error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi server' });
  }
}

// ==========================================
// 2. QUẢN LÝ NGƯỜI DÙNG (USER MANAGEMENT)
// ==========================================

const { isUserOnline } = require('../utils/socket');

async function getAllUsers(req, res) {
  try {
    const roleFilter = req.query.role;
    let query = `
      SELECT 
        u.id, u.name, u.email, u.phone_number, u.address, u.avatar_url, u.role, u.is_banned, u.created_at, u.last_seen_at,
        (SELECT COUNT(*) FROM items i WHERE i.user_id = u.id AND i.status != 'deleted') as total_posts,
        (SELECT COUNT(*) FROM transactions t WHERE t.giver_id = u.id AND t.status = 'completed') as total_given,
        (SELECT COUNT(*) FROM transactions t WHERE t.receiver_id = u.id AND t.status = 'completed') as total_received
      FROM users u
    `;
    let params = [];
    if (roleFilter === 'user') {
      query += ' WHERE u.role = "user"';
    } else if (roleFilter === 'admin') {
      query += ' WHERE u.role IN ("admin", "director_admin")';
    }
    query += ' ORDER BY u.created_at DESC';
    const [users] = await pool.query(query, params);

    const data = users.map(u => {
      let isOnline = false;
      try {
        isOnline = isUserOnline(u.id);
      } catch (_) {}
      if (!isOnline && u.last_seen_at) {
        const diff = Date.now() - new Date(u.last_seen_at).getTime();
        if (diff >= 0 && diff < 5 * 60 * 1000) {
          isOnline = true;
        }
      }
      return {
        ...u,
        is_online: isOnline,
      };
    });

    return res.json({ success: true, data });
  } catch (error) {
    console.error('getAllUsers error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi server' });
  }
}

async function getAllAdmins(req, res) {
  try {
    // Phương án A: Chỉ liệt kê các Admin cấp dưới, ẩn tài khoản Giám đốc Quản trị khỏi danh sách
    const [admins] = await pool.query(
      'SELECT id, name, email, phone_number, avatar_url, role, is_banned, created_at FROM users WHERE role = "admin" ORDER BY created_at ASC'
    );
    return res.json({ success: true, data: admins });
  } catch (error) {
    console.error('getAllAdmins error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi server' });
  }
}

async function createAdminUser(req, res) {
  try {
    // Chỉ Director Admin mới có quyền tạo tài khoản Admin
    if (req.user.role !== 'director_admin') {
      return res.status(403).json({ 
        success: false, 
        message: 'Chỉ Giám đốc Quản trị (Director Admin) mới có quyền tạo tài khoản Quản trị viên mới' 
      });
    }

    const { name, email, password } = req.body;
    if (!name || !email || !password) {
      return res.status(400).json({ success: false, message: 'Vui lòng điền đầy đủ Tên, Email và Mật khẩu' });
    }

    const cleanEmail = String(email).trim().toLowerCase();
    const [existing] = await pool.query('SELECT id FROM users WHERE email = ? LIMIT 1', [cleanEmail]);
    if (existing.length > 0) {
      return res.status(409).json({ success: false, message: 'Email này đã tồn tại trên hệ thống' });
    }

    const hashedPassword = hashPassword(String(password));
    const [result] = await pool.query(
      'INSERT INTO users (name, email, password_hash, role, is_banned) VALUES (?, ?, ?, "admin", 0)',
      [String(name).trim(), cleanEmail, hashedPassword]
    );
    await recordAuditLog(req, 'Tạo Admin mới', 'user', result.insertId, `Cấp tài khoản Admin cho ${String(name).trim()} (${cleanEmail})`);

    return res.status(201).json({
      success: true,
      message: 'Tạo tài khoản Quản trị viên thành công!',
      data: {
        id: result.insertId,
        name: String(name).trim(),
        email: cleanEmail,
        role: 'admin'
      }
    });
  } catch (error) {
    console.error('createAdminUser error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi server khi tạo Admin' });
  }
}

async function toggleUserRole(req, res) {
  try {
    const userId = req.params.id;
    if (userId == req.user.sub) {
      return res.status(400).json({ success: false, message: 'Không thể tự đổi quyền của chính mình' });
    }

    const [users] = await pool.query('SELECT role FROM users WHERE id = ?', [userId]);
    if (users.length === 0) return res.status(404).json({ success: false, message: 'Không tìm thấy user' });
    
    if (users[0].role === 'director_admin') {
      return res.status(403).json({ success: false, message: 'Không thể thao tác lên Giám đốc Quản trị' });
    }

    const newRole = users[0].role === 'admin' ? 'user' : 'admin';
    await pool.query('UPDATE users SET role = ? WHERE id = ?', [newRole, userId]);

    return res.json({ success: true, message: `Đã chuyển quyền thành ${newRole}` });
  } catch (error) {
    console.error('toggleUserRole error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi server' });
  }
}

async function toggleUserBan(req, res) {
  try {
    const userId = req.params.id;
    if (userId == req.user.sub) {
      return res.status(400).json({ success: false, message: 'Không thể tự khóa tài khoản của chính mình' });
    }

    const [users] = await pool.query('SELECT role, is_banned FROM users WHERE id = ?', [userId]);
    if (users.length === 0) return res.status(404).json({ success: false, message: 'Không tìm thấy user' });

    if (users[0].role === 'director_admin') {
      return res.status(403).json({ success: false, message: 'Không thể khóa Giám đốc Quản trị' });
    }

    const newBanStatus = users[0].is_banned === 1 ? 0 : 1;
    await pool.query('UPDATE users SET is_banned = ? WHERE id = ?', [newBanStatus, userId]);
    await recordAuditLog(
      req,
      newBanStatus === 1 ? 'Khóa tài khoản' : 'Mở khóa tài khoản',
      'user',
      userId,
      `${newBanStatus === 1 ? 'Khóa' : 'Mở khóa'} tài khoản (role: ${users[0].role})`
    );

    return res.json({ success: true, message: newBanStatus === 1 ? 'Đã khóa tài khoản' : 'Đã mở khóa tài khoản' });
  } catch (error) {
    console.error('toggleUserBan error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi server' });
  }
}

async function deleteUser(req, res) {
  try {
    const userId = req.params.id;
    if (userId == req.user.sub) {
      return res.status(400).json({ success: false, message: 'Không thể tự xóa tài khoản của chính mình' });
    }

    // 1. Lấy thông tin user và role
    const [users] = await pool.query('SELECT role, avatar_url FROM users WHERE id = ?', [userId]);
    if (users.length === 0) return res.status(404).json({ success: false, message: 'Không tìm thấy user' });

    if (users[0].role === 'director_admin') {
      return res.status(403).json({ success: false, message: 'Không thể xóa Giám đốc Quản trị' });
    }

    // 2. Dọn sạch toàn bộ hình ảnh trên Cloudinary & ổ đĩa liên quan đến người dùng
    if (users[0].avatar_url) {
      await deleteCloudOrDiskFile(users[0].avatar_url);
    }

    try {
      const [posts] = await pool.query('SELECT image_url, detail_image_url FROM items WHERE user_id = ?', [userId]);
      for (const p of posts) {
        if (p.image_url) await deleteCloudOrDiskFile(p.image_url);
        if (p.detail_image_url) await deleteCloudOrDiskFile(p.detail_image_url);
      }
    } catch (_) {}

    try {
      const [messages] = await pool.query('SELECT image_url FROM messages WHERE sender_id = ?', [userId]);
      for (const m of messages) {
        if (m.image_url) await deleteCloudOrDiskFile(m.image_url);
      }
    } catch (_) {}

    try {
      const [calendars] = await pool.query('SELECT image_url FROM calendar_entries WHERE user_id = ?', [userId]);
      for (const cal of calendars) {
        if (cal.image_url) await deleteCloudOrDiskFile(cal.image_url);
      }
    } catch (_) {}

    try {
      const [reports] = await pool.query('SELECT evidence_image_url FROM post_reports WHERE user_id = ?', [userId]);
      for (const rep of reports) {
        if (rep.evidence_image_url) await deleteCloudOrDiskFile(rep.evidence_image_url);
      }
    } catch (_) {}

    try {
      const [transProofs] = await pool.query(
        'SELECT proof_image_url FROM transactions WHERE (giver_id = ? OR receiver_id = ?) AND proof_image_url IS NOT NULL',
        [userId, userId]
      );
      for (const tp of transProofs) {
        if (tp.proof_image_url) await deleteCloudOrDiskFile(tp.proof_image_url);
      }
    } catch (_) {}

    // 3. Xóa dữ liệu liên quan trong Database (bọc an toàn từng bảng để không lỗi nếu bảng/cột không tồn tại)
    const cleanupQueries = [
      ['DELETE FROM transactions WHERE giver_id = ? OR receiver_id = ?', [userId, userId]],
      ['DELETE FROM post_reports WHERE user_id = ?', [userId]],
      ['DELETE FROM feedbacks WHERE user_id = ?', [userId]],
      ['DELETE FROM notifications WHERE user_id = ?', [userId]],
      ['DELETE FROM password_reset_otps WHERE user_id = ?', [userId]],
      ['DELETE FROM messages WHERE sender_id = ?', [userId]],
      ['DELETE FROM conversation_members WHERE user_id = ?', [userId]],
      ['DELETE FROM items WHERE user_id = ?', [userId]],
    ];
    for (const [sql, params] of cleanupQueries) {
      try {
        await pool.query(sql, params);
      } catch (_) {}
    }

    // 4. Cuối cùng, Xóa người dùng
    await pool.query('DELETE FROM users WHERE id = ?', [userId]);
    await recordAuditLog(req, 'Xóa tài khoản', 'user', userId, `Xóa vĩnh viễn tài khoản (role: ${users[0].role})`);
    return res.json({ success: true, message: 'Đã xóa người dùng và dữ liệu liên quan vĩnh viễn' });
  } catch (error) {
    console.error('deleteUser error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi server' });
  }
}

// ==========================================
// 3. QUẢN LÝ NỘI DUNG (CONTENT MODERATION)
// ==========================================

async function getReportedPosts(req, res) {
  try {
    const [reports] = await pool.query(`
      SELECT 
        pr.id as report_id, pr.reason, pr.status, pr.created_at as report_date,
        COALESCE(p.id, pr.item_id, pr.post_id) as post_id,
        COALESCE(
          p.title,
          pr.item_title,
          IF(pr.reason LIKE '%Báo cáo chat%', 'Báo cáo trò chuyện', 'Bài đăng không còn tồn tại')
        ) as caption,
        COALESCE(p.image_url, pr.item_image_url) as item_image_url,
        pr.evidence_image_url,
        pr.user_id as reporter_id,
        COALESCE(reporter.name, CONCAT('Tài khoản ', pr.user_id)) as reporter_name,
        reporter.email as reporter_email,
        author.name as author_name, author.email as author_email
      FROM post_reports pr
      LEFT JOIN items p ON (pr.item_id = p.id OR pr.post_id = p.id)
      LEFT JOIN users reporter ON pr.user_id = reporter.id
      LEFT JOIN users author ON COALESCE(p.user_id, pr.reported_user_id) = author.id
      WHERE pr.status = 'pending'
      ORDER BY pr.created_at DESC
    `);
    return res.json({ success: true, data: reports });
  } catch (error) {
    console.error('getReportedPosts error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi server' });
  }
}

// Xóa báo cáo (và tùy chọn xóa luôn bài đăng vi phạm khỏi app người dùng + admin)
async function deleteReport(req, res) {
  try {
    const reportId = req.params.id;
    const deletePostFlag = req.query.deletePost === 'true';

    const [rows] = await pool.query('SELECT * FROM post_reports WHERE id = ?', [reportId]);
    if (rows.length === 0) {
      return res.status(404).json({ success: false, message: 'Báo cáo không tồn tại' });
    }

    const report = rows[0];
    const targetPostId = report.item_id || report.post_id;
    let itemTitle = report.item_title || '';

    if (targetPostId && !itemTitle) {
      const [tRows] = await pool.query('SELECT title FROM items WHERE id = ? LIMIT 1', [targetPostId]);
      itemTitle = tRows[0]?.title || '';
    }

    if (deletePostFlag && targetPostId) {
      const [items] = await pool.query('SELECT * FROM items WHERE id = ?', [targetPostId]);
      if (items.length > 0) {
        const item = items[0];
        itemTitle = item.title || itemTitle;
        if (item.image_url) await deleteCloudOrDiskFile(item.image_url);
        if (item.detail_image_url) await deleteCloudOrDiskFile(item.detail_image_url);

        try {
          const [transRows] = await pool.query('SELECT proof_image_url FROM transactions WHERE item_id = ? AND proof_image_url IS NOT NULL', [targetPostId]);
          for (const tx of transRows) {
            if (tx.proof_image_url) await deleteCloudOrDiskFile(tx.proof_image_url);
          }
        } catch (_) {}

        if (item.user_id) {
          const title = 'Bài đăng của bạn đã bị gỡ do vi phạm';
          const body = `Bài đăng "${item.title}" đã bị Quản trị viên gỡ bỏ do vi phạm tiêu chuẩn cộng đồng.`;
          try {
            await pool.query(
              'INSERT INTO notifications (user_id, title, body, type, data_id) VALUES (?, ?, ?, ?, ?)',
              [item.user_id, title, body, 'system', null]
            );
            const io = getIO();
            io.to(`user_${item.user_id}`).emit('system_notification', { title, body });
          } catch (_) {}
        }

        try { await pool.query('DELETE FROM item_requests WHERE item_id = ?', [targetPostId]); } catch (_) {}
        await pool.query('DELETE FROM items WHERE id = ?', [targetPostId]);
      }

      // Xóa ảnh bằng chứng & toàn bộ báo cáo của bài đăng này khỏi Admin
      try {
        const [allReps] = await pool.query('SELECT evidence_image_url FROM post_reports WHERE id = ? OR item_id = ? OR post_id = ?', [reportId, targetPostId, targetPostId]);
        for (const r of allReps) {
          if (r.evidence_image_url) await deleteCloudOrDiskFile(r.evidence_image_url);
        }
      } catch (_) {}

      await pool.query('DELETE FROM post_reports WHERE id = ? OR item_id = ? OR post_id = ?', [reportId, targetPostId, targetPostId]);
      await recordAuditLog(
        req,
        'Xóa bài vi phạm',
        'report',
        reportId,
        `Xóa bài "${itemTitle || 'không xác định'}" (Lý do: ${report.reason || 'Vi phạm'})`
      );
      return res.json({ success: true, message: 'Đã xóa bài đăng vi phạm khỏi hệ thống và gỡ báo cáo!' });
    }

    // Chỉ xóa báo cáo khỏi Admin (giữ nguyên bài đăng)
    if (report.evidence_image_url) {
      try { await deleteCloudOrDiskFile(report.evidence_image_url); } catch (_) {}
    }
    await pool.query('DELETE FROM post_reports WHERE id = ?', [reportId]);
    await recordAuditLog(
      req,
      'Duyệt / Xóa báo cáo',
      'report',
      reportId,
      `Giữ bài "${itemTitle || 'trao tặng'}", xóa báo cáo (Lý do: ${report.reason || '---'})`
    );
    return res.json({ success: true, message: 'Đã xóa báo cáo khỏi danh sách!' });
  } catch (error) {
    console.error('deleteReport error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi server khi xóa báo cáo' });
  }
}

// ==========================================
// 4. QUẢN LÝ BÀI ĐĂNG (POSTS / ITEMS MANAGEMENT)
// ==========================================

async function getAllPosts(req, res) {
  try {
    const { search = '', category = 'all', status = 'all' } = req.query;

    // Tự động dọn sạch vĩnh viễn các bài đăng cũ có status = 'deleted' trong DB
    try {
      const [delRows] = await pool.query("SELECT id, image_url, detail_image_url FROM items WHERE status = 'deleted'");
      if (delRows.length > 0) {
        const { deleteCloudOrDiskFile } = require('../utils/cloudinaryHelper');
const { recordAuditLog } = require('../utils/auditLogger');
        for (const it of delRows) {
          if (it.image_url) await deleteCloudOrDiskFile(it.image_url);
          if (it.detail_image_url) await deleteCloudOrDiskFile(it.detail_image_url);
        }
        await pool.query("DELETE FROM post_reports WHERE item_id IN (SELECT id FROM items WHERE status = 'deleted') OR post_id IN (SELECT id FROM items WHERE status = 'deleted')").catch(() => {});
        await pool.query("DELETE FROM items WHERE status = 'deleted'");
      }
    } catch (_) {}

    let whereSql = "WHERE i.status != 'deleted'";
    const params = [];

    if (search && search.trim() !== '') {
      whereSql += ` AND (i.title LIKE ? OR i.description LIKE ? OR i.location LIKE ? OR u.name LIKE ? OR u.email LIKE ? OR i.id = ?)`;
      const s = `%${search.trim()}%`;
      const idNum = Number(search.trim()) || 0;
      params.push(s, s, s, s, s, idNum);
    }

    if (category && category !== 'all') {
      whereSql += ` AND i.category = ?`;
      params.push(category);
    }

    if (status && status !== 'all') {
      if (status === 'reported') {
        whereSql += ` AND COALESCE(rep.pending_reports_count, 0) > 0`;
      } else {
        whereSql += ` AND i.status = ?`;
        params.push(status);
      }
    }

    const query = `
      SELECT 
        i.id,
        i.user_id,
        i.title,
        i.category,
        i.condition_state,
        i.description,
        i.image_url,
        i.detail_image_url,
        i.location,
        i.ai_estimated_value,
        i.status,
        i.created_at,
        i.updated_at,
        i.brand,
        i.model,
        i.ai_confidence,
        i.ai_pricing_basis,
        u.name as author_name,
        u.email as author_email,
        u.avatar_url as author_avatar,
        u.phone_number as author_phone,
        COALESCE(rep.pending_reports_count, 0) as pending_reports_count,
        rep.report_reasons,
        rep.latest_report_time,
        tx.latest_transaction_id,
        tx.latest_transaction_status
      FROM items i
      LEFT JOIN users u ON i.user_id = u.id
      LEFT JOIN (
        SELECT 
          COALESCE(pr.item_id, pr.post_id) as reported_item_id,
          COUNT(*) as pending_reports_count,
          GROUP_CONCAT(CONCAT(pr.reason, ' (báo cáo bởi: ', COALESCE(ru.name, 'Ẩn danh'), ')') SEPARATOR ' | ') as report_reasons,
          MAX(pr.created_at) as latest_report_time
        FROM post_reports pr
        LEFT JOIN users ru ON pr.user_id = ru.id
        WHERE pr.status = 'pending'
        GROUP BY COALESCE(pr.item_id, pr.post_id)
      ) rep ON rep.reported_item_id = i.id
      LEFT JOIN (
        SELECT 
          t.item_id,
          t.id as latest_transaction_id,
          t.status as latest_transaction_status
        FROM transactions t
        INNER JOIN (
          SELECT item_id, MAX(id) as max_id
          FROM transactions
          GROUP BY item_id
        ) latest ON t.id = latest.max_id
      ) tx ON tx.item_id = i.id
      ${whereSql}
      ORDER BY 
        CASE WHEN COALESCE(rep.pending_reports_count, 0) > 0 THEN 0 ELSE 1 END ASC,
        i.created_at DESC
    `;

    const [posts] = await pool.query(query, params);

    // Tính toán thống kê tổng quan (Mini KPIs - Khớp với 2 trạng thái hiển thị trên UI: Đang hiển thị & Đã trao tặng)
    const [statsRows] = await pool.query(`
      SELECT 
        COUNT(*) as total_items,
        SUM(CASE WHEN status = 'available' THEN 1 ELSE 0 END) as available_count,
        SUM(CASE WHEN status = 'pending' THEN 1 ELSE 0 END) as pending_count,
        SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) as completed_count,
        SUM(COALESCE(ai_estimated_value, 0)) as total_ai_value
      FROM items
      WHERE status IN ('available', 'completed')
    `);

    // Đếm số lượng bài đăng có báo cáo vi phạm cần duyệt
    let reportedCount = 0;
    try {
      const [repRows] = await pool.query(`
        SELECT COUNT(DISTINCT COALESCE(item_id, post_id)) as total 
        FROM post_reports 
        WHERE status = 'pending'
      `);
      reportedCount = repRows[0]?.total || 0;
    } catch (_) {}

    // Danh sách các danh mục thực tế đang có
    const [categoryRows] = await pool.query(`
      SELECT category, COUNT(*) as count 
      FROM items 
      WHERE category IS NOT NULL AND category != '' 
      GROUP BY category
    `);

    return res.json({
      success: true,
      stats: {
        total: statsRows[0]?.total_items || 0,
        available: statsRows[0]?.available_count || 0,
        pending: statsRows[0]?.pending_count || 0,
        completed: statsRows[0]?.completed_count || 0,
        deleted: statsRows[0]?.deleted_count || 0,
        reported: reportedCount,
        totalAiValue: statsRows[0]?.total_ai_value || 0,
      },
      categories: categoryRows,
      data: posts
    });
  } catch (error) {
    console.error('getAllPosts error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi lấy danh sách bài đăng' });
  }
}

async function updatePostStatus(req, res) {
  try {
    const postId = req.params.id;
    const { status, reason } = req.body;

    const validStatuses = ['available', 'pending', 'completed', 'deleted'];
    if (!validStatuses.includes(status)) {
      return res.status(400).json({ success: false, message: 'Trạng thái không hợp lệ' });
    }

    const [existing] = await pool.query('SELECT * FROM items WHERE id = ?', [postId]);
    if (existing.length === 0) {
      return res.status(404).json({ success: false, message: 'Bài đăng không tồn tại' });
    }

    const post = existing[0];
    await pool.query('UPDATE items SET status = ?, updated_at = NOW() WHERE id = ?', [status, postId]);
    await recordAuditLog(req, 'Chỉnh sửa bài viết', 'post', postId, `Cập nhật bài "${post.title}" sang trạng thái ${status}`);

    // Nếu chuyển sang trạng thái 'deleted' (Gỡ/Ẩn vi phạm), gửi thông báo cho chủ bài
    if (status === 'deleted' && post.user_id) {
      const title = 'Bài đăng của bạn đã bị ẩn/gỡ';
      const body = reason || `Bài đăng "${post.title}" đã bị Quản trị viên gỡ khỏi hệ thống do vi phạm tiêu chuẩn cộng đồng hoặc thông tin không chính xác.`;
      
      try {
        await pool.query(
          'INSERT INTO notifications (user_id, title, body, type, data_id) VALUES (?, ?, ?, ?, ?)',
          [post.user_id, title, body, 'system', postId]
        );
        const io = getIO();
        io.to(`user_${post.user_id}`).emit('system_notification', { title, body });
      } catch (notifErr) {
        console.warn('Gửi thông báo vi phạm lỗi:', notifErr.message);
      }
    }

    return res.json({
      success: true,
      message: `Đã cập nhật trạng thái bài đăng thành "${status}" thành công!`,
      status
    });
  } catch (error) {
    console.error('updatePostStatus error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi server khi cập nhật trạng thái' });
  }
}

async function deletePost(req, res) {
  try {
    const postId = req.params.id;
    const { reason } = req.body || {};

    const [items] = await pool.query('SELECT * FROM items WHERE id = ?', [postId]);
    
    if (items.length > 0) {
      const item = items[0];
      const userId = item.user_id;

      // 1. Xóa file ảnh trên Cloudinary hoặc trên đĩa
      if (item.image_url) await deleteCloudOrDiskFile(item.image_url);
      if (item.detail_image_url) await deleteCloudOrDiskFile(item.detail_image_url);

      // Xóa ảnh bằng chứng vi phạm và ảnh bàn giao liên quan
      try {
        const [reports] = await pool.query('SELECT evidence_image_url FROM post_reports WHERE item_id = ? OR post_id = ?', [postId, postId]);
        for (const rep of reports) {
          if (rep.evidence_image_url) await deleteCloudOrDiskFile(rep.evidence_image_url);
        }
      } catch (_) {}

      try {
        const [transRows] = await pool.query('SELECT proof_image_url FROM transactions WHERE item_id = ? AND proof_image_url IS NOT NULL', [postId]);
        for (const tx of transRows) {
          if (tx.proof_image_url) await deleteCloudOrDiskFile(tx.proof_image_url);
        }
      } catch (_) {}

      // 2. Gửi thông báo cho người dùng
      if (userId) {
        const title = 'Bài đăng của bạn đã bị xóa';
        const body = reason || `Bài đăng "${item.title}" của bạn đã bị Quản trị viên xóa khỏi hệ thống.`;
        
        try {
          await pool.query(
            'INSERT INTO notifications (user_id, title, body, type, data_id) VALUES (?, ?, ?, ?, ?)',
            [userId, title, body, 'system', null]
          );

          const io = getIO();
          io.to(`user_${userId}`).emit('system_notification', { title, body });
        } catch (e) {
          console.error('Lỗi emit system_notification:', e);
        }
      }

      // 3. Xóa các dữ liệu liên quan và xóa hẳn bản ghi khỏi bảng items
      try { await pool.query('DELETE FROM post_reports WHERE item_id = ? OR post_id = ?', [postId, postId]); } catch (_) {}
      try { await pool.query('DELETE FROM item_requests WHERE item_id = ?', [postId]); } catch (_) {}
      await pool.query('DELETE FROM items WHERE id = ?', [postId]);
      await recordAuditLog(req, 'Xóa bài đăng', 'post', postId, `Xóa bài "${item.title}"`);
    }
    return res.json({ success: true, message: 'Đã xóa bài đăng vĩnh viễn khỏi hệ thống' });
  } catch (error) {
    console.error('deletePost error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi server khi xóa bài viết' });
  }
}

async function transferDirectorAdmin(req, res) {
  try {
    if (req.user.role !== 'director_admin') {
      return res.status(403).json({ success: false, message: 'Chỉ Director Admin mới có quyền chuyển giao' });
    }

    const targetUserId = req.params.id;
    const currentUserId = req.user.sub;

    if (targetUserId == currentUserId) {
      return res.status(400).json({ success: false, message: 'Không thể chuyển giao cho chính mình' });
    }

    const [targetUsers] = await pool.query('SELECT role FROM users WHERE id = ?', [targetUserId]);
    if (targetUsers.length === 0) {
      return res.status(404).json({ success: false, message: 'Người dùng không tồn tại' });
    }

    if (targetUsers[0].role !== 'admin') {
      return res.status(400).json({ success: false, message: 'Chỉ có thể chuyển giao cho Admin (màu xanh)' });
    }

    // Đổi target user thành director_admin, và user hiện tại thành admin
    await pool.query('UPDATE users SET role = "director_admin" WHERE id = ?', [targetUserId]);
    await pool.query('UPDATE users SET role = "admin" WHERE id = ?', [currentUserId]);

    return res.json({ success: true, message: 'Đã chuyển giao quyền Giám đốc Quản trị thành công!' });
  } catch (error) {
    console.error('transferDirectorAdmin error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi server' });
  }
}



// ==========================================
// 5. QUẢN LÝ GIAO DỊCH (TRANSACTIONS MANAGEMENT)
// ==========================================

async function getAllTransactions(req, res) {
  try {
    const { search = '', item_id, status = 'all', mode = 'grouped' } = req.query;

    let whereSql = 'WHERE 1=1';
    const params = [];

    if (item_id) {
      whereSql += ` AND t.item_id = ?`;
      params.push(item_id);
    }

    if (search && search.trim() !== '') {
      whereSql += ` AND (i.title LIKE ? OR g.name LIKE ? OR r.name LIKE ? OR t.pickup_address LIKE ? OR t.phone_number LIKE ? OR t.id = ? OR t.item_id = ?)`;
      const s = `%${search.trim()}%`;
      const idNum = Number(search.trim()) || 0;
      params.push(s, s, s, s, s, idNum, idNum);
    }

    if (mode === 'flat' && status && status !== 'all') {
      if (status === 'pending') {
        whereSql += ` AND t.status IN ('confirmed', 'delivering', 'scheduled')`;
      } else {
        whereSql += ` AND t.status = ?`;
        params.push(status);
      }
    }

    const query = `
      SELECT 
        t.id,
        t.item_id,
        t.giver_id,
        t.receiver_id,
        t.status,
        t.proof_image_url,
        t.pickup_address,
        t.phone_number,
        t.pickup_note,
        t.requested_at,
        t.confirmed_at,
        t.scheduled_at,
        t.completed_at,
        t.created_at,
        t.updated_at,
        i.title as item_title,
        i.image_url as item_image,
        i.category as item_category,
        i.condition_state as item_condition,
        i.ai_estimated_value as item_ai_value,
        g.name as giver_name,
        g.email as giver_email,
        g.avatar_url as giver_avatar,
        g.phone_number as giver_phone,
        r.name as receiver_name,
        r.email as receiver_email,
        r.avatar_url as receiver_avatar,
        r.phone_number as receiver_phone
      FROM transactions t
      LEFT JOIN items i ON t.item_id = i.id
      LEFT JOIN users g ON t.giver_id = g.id
      LEFT JOIN users r ON t.receiver_id = r.id
      ${whereSql}
      ORDER BY t.created_at DESC
    `;

    const [transactions] = await pool.query(query, params);

    // Tính toán thống kê KPI Giao dịch
    const [statsRows] = await pool.query(`
      SELECT 
        COUNT(*) as total_count,
        SUM(CASE WHEN t.status = 'requested' THEN 1 ELSE 0 END) as requested_count,
        SUM(CASE WHEN t.status IN ('confirmed', 'delivering', 'scheduled') THEN 1 ELSE 0 END) as pending_count,
        SUM(CASE WHEN t.status = 'completed' THEN 1 ELSE 0 END) as completed_count,
        SUM(CASE WHEN t.status = 'cancelled' THEN 1 ELSE 0 END) as cancelled_count,
        SUM(CASE WHEN t.status = 'completed' THEN COALESCE(i.ai_estimated_value, 0) ELSE 0 END) as total_saved_value
      FROM transactions t
      LEFT JOIN items i ON t.item_id = i.id
    `);

    let finalData = transactions;
    const totalUniqueItems = new Set(transactions.filter(t => t.item_id).map(t => t.item_id)).size;

    if (mode !== 'flat') {
      const itemGroupsMap = new Map();

      for (const tx of transactions) {
        const itemId = tx.item_id ? `item_${tx.item_id}` : `tx_${tx.id}`;
        if (!itemGroupsMap.has(itemId)) {
          itemGroupsMap.set(itemId, {
            item_id: tx.item_id,
            item_title: tx.item_title,
            item_image: tx.item_image,
            item_category: tx.item_category,
            item_condition: tx.item_condition,
            item_ai_value: tx.item_ai_value,
            giver_id: tx.giver_id,
            giver_name: tx.giver_name,
            giver_email: tx.giver_email,
            giver_avatar: tx.giver_avatar,
            giver_phone: tx.giver_phone,
            history: [],
          });
        }

        const group = itemGroupsMap.get(itemId);
        group.history.push({
          id: tx.id,
          status: tx.status,
          receiver_id: tx.receiver_id,
          receiver_name: tx.receiver_name,
          receiver_email: tx.receiver_email,
          receiver_avatar: tx.receiver_avatar,
          receiver_phone: tx.receiver_phone,
          pickup_address: tx.pickup_address,
          phone_number: tx.phone_number,
          pickup_note: tx.pickup_note,
          proof_image_url: tx.proof_image_url,
          requested_at: tx.requested_at,
          confirmed_at: tx.confirmed_at,
          scheduled_at: tx.scheduled_at,
          completed_at: tx.completed_at,
          created_at: tx.created_at,
          updated_at: tx.updated_at,
        });
      }

      // Xây dựng danh sách giao dịch đại diện cho từng món đồ
      finalData = Array.from(itemGroupsMap.values()).map(group => {
        // Sắp xếp history theo created_at DESC (mới nhất lên đầu)
        group.history.sort((a, b) => new Date(b.created_at) - new Date(a.created_at));

        // Thứ tự ưu tiên bản ghi đại diện:
        // 1. Đang diễn ra (confirmed, delivering, scheduled, requested)
        // 2. Đã hoàn thành (completed)
        // 3. Bản ghi mới nhất (history[0])
        const active = group.history.find(h => ['confirmed', 'delivering', 'scheduled', 'requested'].includes(h.status));
        const completed = group.history.find(h => h.status === 'completed');
        const primary = active || completed || group.history[0];

        return {
          id: primary.id,
          item_id: group.item_id,
          item_title: group.item_title,
          item_image: group.item_image,
          item_category: group.item_category,
          item_condition: group.item_condition,
          item_ai_value: group.item_ai_value,
          giver_id: group.giver_id,
          giver_name: group.giver_name,
          giver_email: group.giver_email,
          giver_avatar: group.giver_avatar,
          giver_phone: group.giver_phone,

          receiver_id: primary.receiver_id,
          receiver_name: primary.receiver_name,
          receiver_email: primary.receiver_email,
          receiver_avatar: primary.receiver_avatar,
          receiver_phone: primary.receiver_phone,
          status: primary.status,
          proof_image_url: primary.proof_image_url,
          pickup_address: primary.pickup_address,
          phone_number: primary.phone_number,
          pickup_note: primary.pickup_note,
          requested_at: primary.requested_at,
          confirmed_at: primary.confirmed_at,
          scheduled_at: primary.scheduled_at,
          completed_at: primary.completed_at,
          created_at: primary.created_at,
          updated_at: primary.updated_at,

          total_attempts: group.history.length,
          cancelled_attempts: group.history.filter(h => h.status === 'cancelled').length,
          active_attempts: group.history.filter(h => ['confirmed', 'delivering', 'scheduled', 'requested'].includes(h.status)).length,
          completed_attempts: group.history.filter(h => h.status === 'completed').length,
          history: group.history,
        };
      });

      // Lọc theo trạng thái cho mode grouped (nếu người dùng chọn filter)
      const groupedStats = {
        total: finalData.length,
        totalItems: finalData.length,
        requested: finalData.filter(d => d.status === 'requested').length,
        pending: finalData.filter(d => ['confirmed', 'delivering', 'scheduled'].includes(d.status)).length,
        completed: finalData.filter(d => d.status === 'completed').length,
        cancelled: finalData.filter(d => d.status === 'cancelled').length,
        totalSavedValue: finalData
          .filter(d => d.status === 'completed')
          .reduce((sum, d) => sum + Number(d.item_ai_value || 0), 0),
      };

      if (status && status !== 'all') {
        if (status === 'pending') {
          finalData = finalData.filter(d => ['confirmed', 'delivering', 'scheduled'].includes(d.status));
        } else {
          finalData = finalData.filter(d => d.status === status);
        }
      }

      return res.json({
        success: true,
        stats: groupedStats,
        data: finalData
      });
    }

    return res.json({
      success: true,
      stats: {
        total: statsRows[0]?.total_count || 0,
        totalItems: totalUniqueItems,
        requested: statsRows[0]?.requested_count || 0,
        pending: statsRows[0]?.pending_count || 0,
        completed: statsRows[0]?.completed_count || 0,
        cancelled: statsRows[0]?.cancelled_count || 0,
        totalSavedValue: statsRows[0]?.total_saved_value || 0
      },
      data: finalData
    });
  } catch (error) {
    console.error('getAllTransactions error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi lấy danh sách giao dịch' });
  }
}

async function cancelTransactionByAdmin(req, res) {
  try {
    const transactionId = req.params.id;
    const { reason = 'Quản trị viên hủy giao dịch do nghi ngờ gian lận hoặc vi phạm quy định' } = req.body || {};

    const [trans] = await pool.query('SELECT * FROM transactions WHERE id = ?', [transactionId]);
    if (trans.length === 0) {
      return res.status(404).json({ success: false, message: 'Giao dịch không tồn tại' });
    }

    const transaction = trans[0];

    // Cập nhật trạng thái giao dịch
    await pool.query('UPDATE transactions SET status = "cancelled", updated_at = NOW() WHERE id = ?', [transactionId]);

    // Mở lại món đồ về available nếu món đồ chưa completed
    await pool.query('UPDATE items SET status = "available", hold_until = NULL WHERE id = ? AND status = "pending"', [transaction.item_id]);
    await recordAuditLog(req, 'Hủy giao dịch', 'transaction', transactionId, `Lý do: ${reason}`);

    // Gửi thông báo đến cả người cho và người nhận
    const title = 'Giao dịch đã bị Quản trị viên hủy';
    const body = reason;
    try {
      if (transaction.giver_id) {
        await pool.query('INSERT INTO notifications (user_id, title, body, type, data_id) VALUES (?, ?, ?, "transaction", ?)', [transaction.giver_id, title, body, transactionId]);
        getIO().to(`user_${transaction.giver_id}`).emit('system_notification', { title, body });
      }
      if (transaction.receiver_id) {
        await pool.query('INSERT INTO notifications (user_id, title, body, type, data_id) VALUES (?, ?, ?, "transaction", ?)', [transaction.receiver_id, title, body, transactionId]);
        getIO().to(`user_${transaction.receiver_id}`).emit('system_notification', { title, body });
      }
    } catch (_) {}

    return res.json({ success: true, message: 'Đã hủy giao dịch thành công' });
  } catch (error) {
    console.error('cancelTransactionByAdmin error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi khi hủy giao dịch' });
  }
}

async function deleteTransactionByAdmin(req, res) {
  try {
    const transactionId = req.params.id;
    const [trans] = await pool.query('SELECT * FROM transactions WHERE id = ?', [transactionId]);
    if (trans.length === 0) {
      return res.status(404).json({ success: false, message: 'Giao dịch không tồn tại' });
    }

    const transaction = trans[0];
    if (transaction.proof_image_url) {
      try { await deleteCloudOrDiskFile(transaction.proof_image_url); } catch (_) {}
    }

    await pool.query('DELETE FROM transactions WHERE id = ?', [transactionId]);
    if (transaction.status !== 'completed' && transaction.item_id) {
      await pool.query('UPDATE items SET status = "available", hold_until = NULL WHERE id = ? AND status = "pending"', [transaction.item_id]);
    }

    await recordAuditLog(req, 'Xóa giao dịch', 'transaction', transactionId, `Xóa giao dịch #${transactionId} (item_id: ${transaction.item_id})`);
    return res.json({ success: true, message: 'Đã xóa giao dịch thành công' });
  } catch (error) {
    console.error('deleteTransactionByAdmin error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi khi xóa giao dịch' });
  }
}

async function getAuditLogs(req, res) {
  try {
    const { search = '', eventType = 'all', adminId = 'all', range = 'all', limit = 200 } = req.query;
    const safeLimit = Math.min(Math.max(Number(limit) || 200, 1), 400);

    // Lấy 4 nhóm sự kiện cốt lõi: Đăng nhập Admin, Xóa bài viết, Chỉnh sửa bài viết, Báo cáo vi phạm
    let whereSql = `WHERE (l.action LIKE '%Đăng nhập%' OR l.action LIKE '%Xóa bài%' OR l.action LIKE '%Chỉnh sửa bài%' OR l.target_type = 'report' OR l.action LIKE '%báo cáo%')`;
    const params = [];

    if (eventType === 'login') {
      whereSql += ` AND l.action LIKE '%Đăng nhập%'`;
    } else if (eventType === 'post') {
      whereSql += ` AND (l.action LIKE '%Xóa bài%' OR l.action LIKE '%Chỉnh sửa bài%') AND l.target_type != 'report'`;
    } else if (eventType === 'report') {
      whereSql += ` AND (l.target_type = 'report' OR l.action LIKE '%báo cáo%')`;
    }

    if (adminId && adminId !== 'all') {
      whereSql += ` AND l.admin_id = ?`;
      params.push(Number(adminId));
    }

    if (range === 'today') {
      whereSql += ` AND DATE(l.created_at) = CURDATE()`;
    } else if (range === 'yesterday') {
      whereSql += ` AND DATE(l.created_at) = DATE_SUB(CURDATE(), INTERVAL 1 DAY)`;
    } else if (range === '7days') {
      whereSql += ` AND l.created_at >= DATE_SUB(NOW(), INTERVAL 7 DAY)`;
    }

    if (search && search.trim()) {
      whereSql += ' AND (l.admin_name LIKE ? OR l.admin_email LIKE ? OR l.action LIKE ? OR l.details LIKE ?)';
      const q = `%${search.trim()}%`;
      params.push(q, q, q, q);
    }

    const [rows] = await pool.query(
      `SELECT l.id, l.admin_id, l.admin_name, l.admin_email, u.avatar_url as admin_avatar,
              l.action, l.target_type, l.target_id, l.details, l.created_at
       FROM admin_audit_logs l
       LEFT JOIN users u ON l.admin_id = u.id
       ${whereSql}
       ORDER BY l.created_at DESC
       LIMIT ?`,
      [...params, safeLimit]
    );

    const [adminOptions] = await pool.query(
      `SELECT DISTINCT admin_id as id, admin_name as name, admin_email as email
       FROM admin_audit_logs
       WHERE (action LIKE '%Đăng nhập%' OR action LIKE '%Xóa bài%' OR action LIKE '%Chỉnh sửa bài%')
       ORDER BY admin_name ASC`
    );

    return res.json({ success: true, data: rows, admins: adminOptions });
  } catch (error) {
    console.error('getAuditLogs error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi khi tải nhật ký hoạt động' });
  }
}

module.exports = {
  getUsersChart,
  getAllUsers,
  getAllAdmins,
  createAdminUser,
  toggleUserRole,
  toggleUserBan,
  deleteUser,
  getAllPosts,
  updatePostStatus,
  getReportedPosts,
  deleteReport,
  deletePost,
  transferDirectorAdmin,
  getAllTransactions,
  cancelTransactionByAdmin,
  deleteTransactionByAdmin,
  getAuditLogs
};