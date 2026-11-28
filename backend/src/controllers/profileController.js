const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const { pool } = require('../config/db');
const { deleteDiskFile } = require('../utils/fileHelper');
const { uploadImageBuffer, deleteCloudOrDiskFile } = require('../utils/cloudinaryHelper');
const { recordAuditLog } = require('../utils/auditLogger');

function hashPassword(password, salt = crypto.randomBytes(16).toString('hex')) {
  const hash = crypto.scryptSync(password, salt, 64).toString('hex');
  return `${salt}:${hash}`;
}

function verifyPassword(password, storedValue) {
  const [salt, originalHash] = String(storedValue).split(':');

  if (!salt || !originalHash) {
    return false;
  }

  const hashBuffer = crypto.scryptSync(password, salt, 64);
  const originalBuffer = Buffer.from(originalHash, 'hex');

  if (originalBuffer.length !== hashBuffer.length) {
    return false;
  }

  return crypto.timingSafeEqual(originalBuffer, hashBuffer);
}

function getMediaUrl(req, rawUrl) {
  if (!rawUrl) return null;
  const value = rawUrl.toString().trim();
  if (!value) return null;
  if (value.startsWith('http://') || value.startsWith('https://')) {
    return value;
  }
  const root = `${req.protocol}://${req.get('host')}`;
  if (value.startsWith('/')) {
    return `${root}${value}`;
  }
  return `${root}/${value}`;
}

function normalizeUserRow(req, row) {
  return {
    id: row.id,
    name: row.name,
    email: row.email,
    phone_number: row.phone_number || null,
    address: row.address || null,
    current_address: row.address || null,
    avatar_url: getMediaUrl(req, row.avatar_url) || null,
    created_at: row.created_at,
    updated_at: row.updated_at,
  };
}

async function getMyProfile(req, res) {
  try {
    const userId = Number(req.user?.sub);
    if (!Number.isInteger(userId) || userId <= 0) {
      return res.status(401).json({ success: false, message: 'Unauthorized' });
    }

    const [rows] = await pool.query(
      'SELECT id, name, email, phone_number, address, avatar_url, created_at, updated_at FROM users WHERE id = ? LIMIT 1',
      [userId],
    );

    if (!rows.length) {
      return res.status(404).json({ success: false, message: 'User not found' });
    }

    return res.json({ success: true, message: 'Get profile successful', data: normalizeUserRow(req, rows[0]) });
  } catch (error) {
    console.error('[profile] getMyProfile error:', error);
    return res.status(500).json({ success: false, message: 'Internal server error' });
  }
}

async function getProfileById(req, res) {
  try {
    const userId = Number(req.params.id);
    if (!Number.isInteger(userId) || userId <= 0) {
      return res.status(400).json({ success: false, message: 'Invalid profile id' });
    }

    const [rows] = await pool.query(
      'SELECT id, name, avatar_url, created_at, updated_at FROM users WHERE id = ? LIMIT 1',
      [userId],
    );

    if (!rows.length) {
      return res.status(404).json({ success: false, message: 'User not found' });
    }

    return res.json({ success: true, message: 'Get public profile successful', data: normalizeUserRow(req, rows[0]) });
  } catch (error) {
    console.error('[profile] getProfileById error:', error);
    return res.status(500).json({ success: false, message: 'Internal server error' });
  }
}

async function updateMyProfile(req, res) {
  try {
    const userId = Number(req.user?.sub);
    if (!Number.isInteger(userId) || userId <= 0) {
      return res.status(401).json({ success: false, message: 'Unauthorized' });
    }

    const name = req.body.name != null ? String(req.body.name).trim() : undefined;
    const phone = req.body.phone_number !== undefined
      ? req.body.phone_number
      : (req.body.phoneNumber !== undefined ? req.body.phoneNumber : req.body.phone);

    const address = req.body.address !== undefined
      ? req.body.address
      : (req.body.current_address !== undefined ? req.body.current_address : req.body.currentAddress);

    const updates = [];
    const values = [];

    if (name !== undefined) {
      if (!name) {
        return res.status(400).json({ success: false, message: 'Tên không được để trống' });
      }
      if (name.length > 100) {
        return res.status(400).json({ success: false, message: 'Tên quá dài' });
      }
      updates.push('name = ?');
      values.push(name);
    }

    if (phone !== undefined) {
      const trimmedPhone = phone != null ? String(phone).trim() : '';
      if (trimmedPhone.length > 50) {
        return res.status(400).json({ success: false, message: 'Số điện thoại không hợp lệ' });
      }
      updates.push('phone_number = ?');
      values.push(trimmedPhone || null);
    }

    if (address !== undefined) {
      const trimmedAddress = address != null ? String(address).trim() : '';
      if (trimmedAddress.length > 255) {
        return res.status(400).json({ success: false, message: 'Địa chỉ quá dài (tối đa 255 ký tự)' });
      }
      updates.push('address = ?');
      values.push(trimmedAddress || null);
    }

    if (!updates.length) {
      return res.status(400).json({ success: false, message: 'Không có thông tin nào cần cập nhật' });
    }

    values.push(userId);
    await pool.query(`UPDATE users SET ${updates.join(', ')} WHERE id = ?`, values);

    const [rows] = await pool.query(
      'SELECT id, name, email, phone_number, address, permanent_address, avatar_url, created_at, updated_at FROM users WHERE id = ? LIMIT 1',
      [userId],
    );

    if (req.user?.role === 'admin' || req.user?.role === 'director_admin') {
      await recordAuditLog(req, 'Cập nhật hồ sơ Admin', 'auth', userId, `Cập nhật thông tin cá nhân (${rows[0]?.name || ''})`);
    }

    return res.json({ success: true, message: 'Profile updated successfully', data: normalizeUserRow(req, rows[0]) });
  } catch (error) {
    console.error('[profile] updateMyProfile error:', error);
    return res.status(500).json({ success: false, message: 'Internal server error' });
  }
}

async function updateMyAvatar(req, res) {
  try {
    const userId = Number(req.user?.sub);
    if (!Number.isInteger(userId) || userId <= 0) {
      return res.status(401).json({ success: false, message: 'Unauthorized' });
    }

    if (!req.file) {
      return res.status(400).json({ success: false, message: 'Please choose an image file' });
    }

    const avatarUrl = req.file.buffer
      ? await uploadImageBuffer(req.file.buffer, 'lacky/avatars')
      : `${req.protocol}://${req.headers.host}/uploads/avatars/${req.file.filename}`;

    if (!avatarUrl) {
      return res.status(503).json({ success: false, message: 'Không thể tải ảnh đại diện lên Cloud lúc này' });
    }

    // 1. Tìm và xóa file avatar cũ (trên Cloudinary hoặc ổ cứng)
    const [oldRows] = await pool.query('SELECT avatar_url FROM users WHERE id = ?', [userId]);
    if (oldRows.length > 0 && oldRows[0].avatar_url) {
      await deleteCloudOrDiskFile(oldRows[0].avatar_url);
    }

    // 2. Cập nhật đường dẫn avatar mới
    await pool.query('UPDATE users SET avatar_url = ? WHERE id = ?', [avatarUrl, userId]);

    const [rows] = await pool.query(
      'SELECT id, name, email, avatar_url, created_at, updated_at FROM users WHERE id = ? LIMIT 1',
      [userId],
    );

    return res.status(200).json({
      success: true,
      message: 'Avatar updated successfully',
      avatar_url: avatarUrl,
      data: normalizeUserRow(req, rows[0]),
    });
  } catch (error) {
    console.error('[profile] updateMyAvatar error:', error);
    return res.status(500).json({ success: false, message: 'Internal server error' });
  }
}

async function updateMyPassword(req, res) {
  try {
    const userId = Number(req.user?.sub);
    if (!Number.isInteger(userId) || userId <= 0) {
      return res.status(401).json({ success: false, message: 'Unauthorized' });
    }

    const currentPassword = String(req.body.currentPassword || '').trim();
    const newPassword = String(req.body.newPassword || '').trim();
    const confirmPassword = String(req.body.confirmPassword || '').trim();

    if (!currentPassword || !newPassword || !confirmPassword) {
      return res.status(400).json({ success: false, message: 'Vui lòng nhập đủ mật khẩu hiện tại, mật khẩu mới và xác nhận mật khẩu' });
    }

    if (newPassword.length < 6) {
      return res.status(400).json({ success: false, message: 'Mật khẩu mới phải có ít nhất 6 ký tự' });
    }

    if (newPassword !== confirmPassword) {
      return res.status(400).json({ success: false, message: 'Mật khẩu xác nhận không khớp' });
    }

    const [rows] = await pool.query(
      'SELECT password_hash FROM users WHERE id = ? LIMIT 1',
      [userId],
    );

    if (!rows.length) {
      return res.status(404).json({ success: false, message: 'User not found' });
    }

    const isValid = verifyPassword(currentPassword, rows[0].password_hash);
    if (!isValid) {
      return res.status(401).json({ success: false, message: 'Mật khẩu hiện tại không đúng' });
    }

    const nextPasswordHash = hashPassword(newPassword);
    await pool.query('UPDATE users SET password_hash = ? WHERE id = ?', [nextPasswordHash, userId]);

    if (req.user?.role === 'admin' || req.user?.role === 'director_admin') {
      await recordAuditLog(req, 'Đổi mật khẩu Admin', 'auth', userId, 'Thay đổi mật khẩu đăng nhập cổng quản trị');
    }

    return res.json({
      success: true,
      message: 'Đổi mật khẩu thành công',
    });
  } catch (error) {
    console.error('[profile] updateMyPassword error:', error);
    return res.status(500).json({ success: false, message: 'Internal server error' });
  }
}

module.exports = {
  getMyProfile,
  getProfileById,
  updateMyProfile,
  updateMyPassword,
};