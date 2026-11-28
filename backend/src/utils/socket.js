const jwt = require('jsonwebtoken');
const { pool } = require('../config/db');

let io;
const onlineUsers = new Map();

function isUserOnline(userId) {
  const uid = Number(userId);
  return onlineUsers.has(uid) && onlineUsers.get(uid).size > 0;
}

function init(server) {
  const { Server } = require('socket.io');
  io = new Server(server, {
    cors: { origin: '*' },
  });

  io.use((socket, next) => {
    const token = socket.handshake.auth?.token || socket.handshake.headers?.authorization?.split(' ')[1];
    if (!token) {
      return next(new Error('Unauthorized: missing token'));
    }
    try {
      const payload = jwt.verify(token, process.env.JWT_SECRET);
      socket.user = payload;
      return next();
    } catch (error) {
      return next(new Error('Unauthorized: invalid token'));
    }
  });

  io.on('connection', (socket) => {
    const userId = Number(socket.user?.sub);
    if (Number.isInteger(userId) && userId > 0) {
      const current = onlineUsers.get(userId) ?? new Set();
      current.add(socket.id);
      onlineUsers.set(userId, current);
      socket.join(`user_${userId}`);
      
      // Cập nhật last_seen_at khi user vừa kết nối
      pool.query('UPDATE users SET last_seen_at = NOW() WHERE id = ?', [userId]).catch(() => {});
      io.emit('user_presence', { userId, online: true });
    }

    // Cho phép client hỏi trạng thái online của một user cụ thể (khi mở màn hình chat)
    socket.on('check_presence', async (payload) => {
      const targetId = Number(payload?.userId || payload?.user_id);
      if (Number.isInteger(targetId) && targetId > 0) {
        const isOnline = isUserOnline(targetId);
        let lastSeen = null;
        try {
          const [rows] = await pool.query('SELECT last_seen_at FROM users WHERE id = ? LIMIT 1', [targetId]);
          lastSeen = rows[0]?.last_seen_at || null;
        } catch (_) {}

        socket.emit('user_presence', {
          userId: targetId,
          online: isOnline,
          last_seen_at: lastSeen,
        });
      }
    });

    socket.on('join_conversation', (conversationId) => {
      if (conversationId != null) {
        socket.join(`conversation_${conversationId}`);
        if (Number.isInteger(userId) && userId > 0) {
          pool.query('UPDATE users SET last_seen_at = NOW() WHERE id = ?', [userId]).catch(() => {});
        }
      }
    });

    socket.on('leave_conversation', (conversationId) => {
      if (conversationId != null) {
        socket.leave(`conversation_${conversationId}`);
      }
    });

    socket.on('typing', (payload) => {
      const conversationId = payload?.conversation_id;
      const isTyping = payload?.is_typing === true;
      if (conversationId != null) {
        if (Number.isInteger(userId) && userId > 0) {
          pool.query('UPDATE users SET last_seen_at = NOW() WHERE id = ?', [userId]).catch(() => {});
        }
        socket.to(`conversation_${conversationId}`).emit('typing', {
          conversation_id: conversationId,
          is_typing: isTyping,
        });
      }
    });

    socket.on('disconnect', () => {
      if (Number.isInteger(userId) && userId > 0) {
        const sockets = onlineUsers.get(userId);
        if (sockets != null) {
          sockets.delete(socket.id);
          if (sockets.size === 0) {
            onlineUsers.delete(userId);
            const now = new Date();
            pool.query('UPDATE users SET last_seen_at = NOW() WHERE id = ?', [userId]).catch(() => {});
            io.emit('user_presence', { userId, online: false, last_seen_at: now.toISOString() });
          }
        }
      }
    });
  });
}

function getIO() {
  if (!io) throw new Error('Socket.io not initialized');
  return io;
}

module.exports = { init, getIO, isUserOnline };
