const fs = require('fs');
const path = require('path');
const { pool } = require('../config/db');

let firebaseApp = null;
let initAttempted = false;

function initFirebase() {
  if (firebaseApp) return firebaseApp;
  if (initAttempted) return null;
  initAttempted = true;

  try {
    const admin = require('firebase-admin');
    let serviceAccount = null;

    if (process.env.FIREBASE_SERVICE_ACCOUNT_JSON) {
      serviceAccount = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT_JSON);
    } else {
      const localPath = path.join(__dirname, '..', '..', 'firebase-service-account.json');
      if (fs.existsSync(localPath)) {
        serviceAccount = JSON.parse(fs.readFileSync(localPath, 'utf8'));
      }
    }

    if (!serviceAccount) {
      console.warn('[fcm] Chưa cấu hình Firebase Service Account, bỏ qua push FCM.');
      return null;
    }

    firebaseApp = admin.apps.length > 0
      ? admin.app()
      : admin.initializeApp({
          credential: admin.credential.cert(serviceAccount),
        });
    console.log('[fcm] Khởi tạo Firebase Admin SDK thành công.');
    return firebaseApp;
  } catch (err) {
    console.warn('[fcm] Lỗi khởi tạo Firebase Admin SDK:', err.message);
    return null;
  }
}

function normalizeData(data = {}) {
  const out = {};
  for (const [k, v] of Object.entries(data)) {
    if (v !== undefined && v !== null) {
      out[k] = String(v);
    }
  }
  return out;
}

async function sendFcmToUser(userId, { title, body, data = {} }) {
  try {
    const app = initFirebase();
    if (!app || !userId) return;

    const [rows] = await pool.query(
      'SELECT fcm_token FROM users WHERE id = ? AND fcm_token IS NOT NULL AND fcm_token != "" LIMIT 1',
      [userId]
    );
    const token = rows[0]?.fcm_token;
    if (!token) return;

    const admin = require('firebase-admin');
    await admin.messaging(app).send({
      token,
      notification: {
        title: String(title || 'LắcKy'),
        body: String(body || ''),
      },
      data: normalizeData(data),
      android: {
        priority: 'high',
        notification: {
          sound: 'default',
          channelId: 'reconnect_general',
        },
      },
    });
  } catch (err) {
    const code = err?.code || '';
    if (
      code === 'messaging/registration-token-not-registered' ||
      code === 'messaging/invalid-registration-token'
    ) {
      try {
        await pool.query('UPDATE users SET fcm_token = NULL WHERE id = ?', [userId]);
      } catch (_) {}
    } else {
      console.warn('[fcm] sendFcmToUser error:', err.message);
    }
  }
}

async function sendFcmToUsers(userIds, { title, body, data = {} }) {
  try {
    const app = initFirebase();
    if (!app || !Array.isArray(userIds) || userIds.length === 0) return;

    const [rows] = await pool.query(
      'SELECT id, fcm_token FROM users WHERE id IN (?) AND fcm_token IS NOT NULL AND fcm_token != ""',
      [userIds]
    );
    if (rows.length === 0) return;

    const admin = require('firebase-admin');
    const tokens = rows.map((r) => r.fcm_token);
    const resp = await admin.messaging(app).sendEachForMulticast({
      tokens,
      notification: {
        title: String(title || 'LắcKy'),
        body: String(body || ''),
      },
      data: normalizeData(data),
      android: {
        priority: 'high',
        notification: {
          sound: 'default',
          channelId: 'reconnect_general',
        },
      },
    });

    if (resp.failureCount > 0) {
      const invalidIds = [];
      resp.responses.forEach((r, idx) => {
        const code = r.error?.code || '';
        if (
          code === 'messaging/registration-token-not-registered' ||
          code === 'messaging/invalid-registration-token'
        ) {
          invalidIds.push(rows[idx].id);
        }
      });
      if (invalidIds.length > 0) {
        await pool.query('UPDATE users SET fcm_token = NULL WHERE id IN (?)', [invalidIds]);
      }
    }
  } catch (err) {
    console.warn('[fcm] sendFcmToUsers error:', err.message);
  }
}

module.exports = {
  initFirebase,
  sendFcmToUser,
  sendFcmToUsers,
};
