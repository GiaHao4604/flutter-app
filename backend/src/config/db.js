require('dotenv').config();
const mysql = require('mysql2/promise');

const pool = mysql.createPool({
  host: process.env.DB_HOST || '127.0.0.1',
  user: process.env.DB_USER || 'root',
  password: process.env.DB_PASSWORD || '',
  database: process.env.DB_NAME || 'flutter_app',
  port: Number(process.env.DB_PORT || 3306),
  ...(String(process.env.DB_SSL || '').toLowerCase() === 'true' ? { ssl: { rejectUnauthorized: false } } : {}),
  waitForConnections: true,
  connectionLimit: 10,
  queueLimit: 0,
});

async function testConnection() {
  const connection = await pool.getConnection();
  connection.release();
  const dbName = process.env.DB_NAME || 'flutter_app';
  console.log('Connected to MySQL successfully (DB_NAME=' + dbName + ')');

  try {
    // Tự động tạo các bảng nếu chưa tồn tại
    await pool.query(`
      CREATE TABLE IF NOT EXISTS users (
        id INT UNSIGNED NOT NULL AUTO_INCREMENT,
        name VARCHAR(100) NOT NULL,
        email VARCHAR(150) NOT NULL,
        password_hash VARCHAR(255) NOT NULL,
        avatar_url VARCHAR(255) DEFAULT NULL,
        role ENUM('user', 'admin', 'director_admin') NOT NULL DEFAULT 'user',
        is_banned TINYINT(1) NOT NULL DEFAULT 0,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        UNIQUE KEY uq_users_email (email)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    `);

    await pool.query(`
      CREATE TABLE IF NOT EXISTS items (
        id INT UNSIGNED NOT NULL AUTO_INCREMENT,
        user_id INT UNSIGNED NOT NULL,
        title VARCHAR(255) NOT NULL,
        category VARCHAR(100) NOT NULL,
        condition_state VARCHAR(100) NOT NULL,
        description TEXT,
        image_url VARCHAR(255) NOT NULL,
        detail_image_url VARCHAR(255) DEFAULT NULL,
        location VARCHAR(255) NOT NULL,
        ai_estimated_value INT DEFAULT 0,
        status ENUM('available', 'pending', 'completed') DEFAULT 'available',
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        CONSTRAINT fk_items_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    `);

    try {
      await pool.query('ALTER TABLE users ADD COLUMN phone_number VARCHAR(50) DEFAULT NULL');
    } catch (_) {}

    try {
      await pool.query('ALTER TABLE users ADD COLUMN address VARCHAR(255) DEFAULT NULL');
    } catch (_) {}

    try {
      await pool.query('ALTER TABLE users ADD COLUMN permanent_address VARCHAR(255) DEFAULT NULL');
    } catch (_) {}

    try {
      await pool.query('ALTER TABLE users ADD COLUMN last_seen_at TIMESTAMP NULL DEFAULT CURRENT_TIMESTAMP');
    } catch (_) {}

    try {
      await pool.query('ALTER TABLE users ADD COLUMN fcm_token VARCHAR(255) DEFAULT NULL');
    } catch (_) {}

    try {
      await pool.query('ALTER TABLE items ADD COLUMN detail_image_url VARCHAR(255) DEFAULT NULL AFTER image_url');
    } catch (_) {}

    try {
      await pool.query('ALTER TABLE items ADD COLUMN hold_until TIMESTAMP NULL DEFAULT NULL');
    } catch (_) {}

    try {
      await pool.query('ALTER TABLE items ADD COLUMN brand VARCHAR(100) DEFAULT NULL');
    } catch (_) {}

    try {
      await pool.query('ALTER TABLE items ADD COLUMN model VARCHAR(100) DEFAULT NULL');
    } catch (_) {}

    try {
      await pool.query('ALTER TABLE items ADD COLUMN ai_confidence VARCHAR(20) DEFAULT NULL');
    } catch (_) {}

    try {
      await pool.query('ALTER TABLE items ADD COLUMN ai_pricing_basis TEXT DEFAULT NULL');
    } catch (_) {}

    try {
      await pool.query('ALTER TABLE items ADD COLUMN embedding JSON DEFAULT NULL');
    } catch (_) {}

    try {
      await pool.query("ALTER TABLE items MODIFY COLUMN status ENUM('available', 'pending', 'completed', 'deleted') DEFAULT 'available'");
    } catch (_) {}

    await pool.query(`
      CREATE TABLE IF NOT EXISTS post_reports (
        id INT UNSIGNED NOT NULL AUTO_INCREMENT,
        item_id INT UNSIGNED DEFAULT NULL,
        post_id INT UNSIGNED DEFAULT NULL,
        user_id INT UNSIGNED NOT NULL,
        reason TEXT NOT NULL,
        status ENUM('pending', 'resolved', 'rejected') DEFAULT 'pending',
        admin_note TEXT DEFAULT NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        KEY idx_item (item_id),
        KEY idx_post (post_id),
        KEY idx_user (user_id),
        KEY idx_status (status)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    `);

    try { await pool.query('ALTER TABLE post_reports ADD COLUMN item_id INT UNSIGNED DEFAULT NULL'); } catch (_) {}
    try { await pool.query('ALTER TABLE post_reports ADD COLUMN post_id INT UNSIGNED DEFAULT NULL'); } catch (_) {}
    try { await pool.query('ALTER TABLE post_reports ADD COLUMN admin_note TEXT DEFAULT NULL'); } catch (_) {}
    try { await pool.query('ALTER TABLE post_reports ADD COLUMN evidence_image_url TEXT DEFAULT NULL'); } catch (_) {}
    try { await pool.query('ALTER TABLE post_reports ADD COLUMN reported_user_id INT UNSIGNED DEFAULT NULL'); } catch (_) {}
    try { await pool.query('ALTER TABLE post_reports ADD COLUMN item_title VARCHAR(255) DEFAULT NULL'); } catch (_) {}
    try { await pool.query('ALTER TABLE post_reports ADD COLUMN item_image_url TEXT DEFAULT NULL'); } catch (_) {}
    try { await pool.query('ALTER TABLE conversation_members ADD COLUMN cleared_at TIMESTAMP NULL DEFAULT NULL'); } catch (_) {}

    await pool.query(`
      CREATE TABLE IF NOT EXISTS admin_audit_logs (
        id INT UNSIGNED NOT NULL AUTO_INCREMENT,
        admin_id INT UNSIGNED NOT NULL,
        admin_name VARCHAR(100) NOT NULL,
        admin_email VARCHAR(255) DEFAULT NULL,
        action VARCHAR(100) NOT NULL,
        target_type VARCHAR(50) DEFAULT NULL,
        target_id VARCHAR(64) DEFAULT NULL,
        details TEXT DEFAULT NULL,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        KEY idx_admin (admin_id),
        KEY idx_created (created_at)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    `);

    await pool.query(`
      CREATE TABLE IF NOT EXISTS conversations (
        id INT UNSIGNED NOT NULL AUTO_INCREMENT,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (id)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    `);

    await pool.query(`
      CREATE TABLE IF NOT EXISTS conversation_members (
        id INT UNSIGNED NOT NULL AUTO_INCREMENT,
        conversation_id INT UNSIGNED NOT NULL,
        user_id INT UNSIGNED NOT NULL,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        UNIQUE KEY uq_conv_user (conversation_id, user_id),
        CONSTRAINT fk_cm_conv FOREIGN KEY (conversation_id) REFERENCES conversations(id) ON DELETE CASCADE,
        cleared_at TIMESTAMP NULL DEFAULT NULL,
        CONSTRAINT fk_cm_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    `);

    await pool.query(`
      CREATE TABLE IF NOT EXISTS messages (
        id INT UNSIGNED NOT NULL AUTO_INCREMENT,
        conversation_id INT UNSIGNED NOT NULL,
        sender_id INT UNSIGNED NOT NULL,
        message TEXT,
        image_url VARCHAR(255) DEFAULT NULL,
        shared_post_id INT UNSIGNED DEFAULT NULL,
        reply_to_id INT UNSIGNED DEFAULT NULL,
        is_seen TINYINT(1) NOT NULL DEFAULT 0,
        is_deleted TINYINT(1) NOT NULL DEFAULT 0,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        CONSTRAINT fk_msg_conv FOREIGN KEY (conversation_id) REFERENCES conversations(id) ON DELETE CASCADE,
        CONSTRAINT fk_msg_sender FOREIGN KEY (sender_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    `);

    await pool.query(`
      CREATE TABLE IF NOT EXISTS transactions (
        id INT UNSIGNED NOT NULL AUTO_INCREMENT,
        item_id INT UNSIGNED NOT NULL,
        giver_id INT UNSIGNED NOT NULL,
        receiver_id INT UNSIGNED NOT NULL,
        status VARCHAR(50) DEFAULT 'requested',
        proof_image_url VARCHAR(255) DEFAULT NULL,
        requested_at TIMESTAMP NULL DEFAULT CURRENT_TIMESTAMP,
        confirmed_at TIMESTAMP NULL DEFAULT NULL,
        scheduled_at TIMESTAMP NULL DEFAULT NULL,
        completed_at TIMESTAMP NULL DEFAULT NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        CONSTRAINT fk_trans_item FOREIGN KEY (item_id) REFERENCES items(id) ON DELETE CASCADE,
        CONSTRAINT fk_trans_giver FOREIGN KEY (giver_id) REFERENCES users(id) ON DELETE CASCADE,
        CONSTRAINT fk_trans_receiver FOREIGN KEY (receiver_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    `);

    // Thêm các cột thời gian nếu bảng đã tồn tại từ trước
    try { await pool.query('ALTER TABLE transactions MODIFY status VARCHAR(50) DEFAULT "requested"'); } catch (_) {}
    try { await pool.query('ALTER TABLE transactions ADD COLUMN requested_at TIMESTAMP NULL DEFAULT CURRENT_TIMESTAMP'); } catch (_) {}
    try { await pool.query('ALTER TABLE transactions ADD COLUMN confirmed_at TIMESTAMP NULL DEFAULT NULL'); } catch (_) {}
    try { await pool.query('ALTER TABLE transactions ADD COLUMN scheduled_at TIMESTAMP NULL DEFAULT NULL'); } catch (_) {}
    try { await pool.query('ALTER TABLE transactions ADD COLUMN completed_at TIMESTAMP NULL DEFAULT NULL'); } catch (_) {}
    try { await pool.query('ALTER TABLE transactions ADD COLUMN pickup_address VARCHAR(255) DEFAULT NULL'); } catch (_) {}
    try { await pool.query('ALTER TABLE transactions ADD COLUMN phone_number VARCHAR(50) DEFAULT NULL'); } catch (_) {}
    try { await pool.query('ALTER TABLE transactions ADD COLUMN pickup_note TEXT DEFAULT NULL'); } catch (_) {}

    await pool.query(`
      CREATE TABLE IF NOT EXISTS notifications (
        id INT UNSIGNED NOT NULL AUTO_INCREMENT,
        user_id INT UNSIGNED NOT NULL,
        title VARCHAR(255) NOT NULL,
        body TEXT NOT NULL,
        type VARCHAR(50) DEFAULT 'transaction',
        data_id INT UNSIGNED DEFAULT NULL,
        is_read TINYINT(1) NOT NULL DEFAULT 0,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        CONSTRAINT fk_notif_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    `);

    await pool.query(`
      CREATE TABLE IF NOT EXISTS password_reset_otps (
        id INT UNSIGNED NOT NULL AUTO_INCREMENT,
        user_id INT UNSIGNED NOT NULL,
        otp_code VARCHAR(10) NOT NULL,
        used TINYINT(1) NOT NULL DEFAULT 0,
        expires_at DATETIME NOT NULL,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        KEY idx_user_otp (user_id, otp_code, used)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    `);

    await pool.query(`
      CREATE TABLE IF NOT EXISTS feedbacks (
        id INT UNSIGNED NOT NULL AUTO_INCREMENT,
        user_id INT UNSIGNED NOT NULL,
        topic VARCHAR(100) NOT NULL,
        rating VARCHAR(50) DEFAULT NULL,
        content TEXT NOT NULL,
        image_url VARCHAR(255) DEFAULT NULL,
        status ENUM('pending','responded') NOT NULL DEFAULT 'pending',
        admin_reply TEXT DEFAULT NULL,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        KEY fk_feedback_user (user_id),
        CONSTRAINT fk_feedback_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    `);

        // Dọn dẹp vĩnh viễn toàn bộ các bài đăng cũ có status = 'deleted'
    try {
      await pool.query("DELETE FROM items WHERE status = 'deleted'");
    } catch (_) {}

    console.log('[db] Auto-migration: Đã đảm bảo tất cả bảng ReConnect, Chat, Transactions, Notifications & OTPs tồn tại.');

  } catch (e) {
    console.error('[db] Error ensuring tables:', e);
  }
}

module.exports = {
  pool,
  testConnection,
};
