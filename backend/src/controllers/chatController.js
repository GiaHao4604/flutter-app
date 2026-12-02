const { pool } = require('../config/db');
const { uploadImageBuffer } = require('../utils/cloudinaryHelper');
const { sendFcmToUser } = require('../utils/fcmHelper');

function normalizeUser(row) {
  return {
    id: row.id,
    name: row.name,
    avatar_url: row.avatar_url || null,
    email: row.email || null,
  };
}

function normalizeMessage(row, currentUserId) {
  let sharedPost = null;
  if (row.shared_post_id) {
    sharedPost = {
      id: row.shared_post_id,
      image_url: row.post_image_url || null,
      caption: row.post_caption || null,
      author_id: row.post_author_id || null,
      author_name: row.post_author_name || null,
      author_avatar: row.post_author_avatar || null,
      created_at: row.post_created_at || null,
    };
  }
  let replyTo = null;
  if (row.reply_to_id) {
    replyTo = {
      id: row.reply_to_id,
      text: row.reply_is_deleted ? 'Tin nhắn đã thu hồi' : (row.reply_to_text || (row.reply_to_image ? '[Hình ảnh]' : (row.reply_shared_post_id ? '[Bài viết]' : ''))),
      sender_name: row.reply_sender_name || 'Người dùng',
    };
  }

  return {
    id: row.id,
    conversation_id: row.conversation_id,
    sender_id: row.sender_id,
    text: row.is_deleted ? null : (row.message || null),
    image_url: row.is_deleted ? null : (row.image_url || null),
    shared_post: row.is_deleted ? null : sharedPost,
    is_seen: !!row.is_seen,
    created_at: row.created_at,
    is_me: row.sender_id === currentUserId,
    status: row.sender_id === currentUserId ? (row.is_seen ? 'seen' : 'delivered') : null,
    is_deleted: !!row.is_deleted,
    reply_to: replyTo,
  };
}

async function getConversations(req, res) {
  try {
    const currentUserId = Number(req.user?.sub);
    if (!Number.isInteger(currentUserId) || currentUserId <= 0) {
      return res.status(401).json({ success: false, message: 'Unauthorized' });
    }

    const [conversations] = await pool.query(
      `SELECT
         c.id AS conversation_id,
         c.created_at AS created_at,
         partner.id AS partner_id,
         partner.name AS partner_name,
         partner.avatar_url AS partner_avatar,
         m.message AS last_message,
         m.image_url AS last_image_url,
         m.sender_id AS last_sender_id,
         m.created_at AS last_message_at,
         COALESCE(unread_unseen.unread_count, 0) AS unread_count
       FROM conversations c
       JOIN conversation_members cm ON cm.conversation_id = c.id AND cm.user_id = ?
       JOIN conversation_members other_member ON other_member.conversation_id = c.id AND other_member.user_id <> ?
       JOIN users partner ON partner.id = other_member.user_id
       LEFT JOIN (
         SELECT m1.*
         FROM messages m1
         INNER JOIN (
           SELECT conversation_id, MAX(id) AS max_id
           FROM messages
           GROUP BY conversation_id
         ) latest ON m1.id = latest.max_id
       ) m ON m.conversation_id = c.id
       LEFT JOIN (
         SELECT conversation_id, COUNT(*) AS unread_count
         FROM messages
         WHERE is_seen = 0 AND sender_id <> ?
         GROUP BY conversation_id
       ) unread_unseen ON unread_unseen.conversation_id = c.id
       WHERE cm.cleared_at IS NULL OR (m.created_at IS NOT NULL AND m.created_at > cm.cleared_at)
       ORDER BY m.created_at DESC, c.created_at DESC;
      `,
      [currentUserId, currentUserId, currentUserId],
    );

    return res.json({ success: true, message: 'Conversations loaded', data: conversations });
  } catch (error) {
    console.error('getConversations error:', error);
    return res.status(500).json({ success: false, message: 'Internal server error' });
  }
}

async function getMessages(req, res) {
  try {
    const currentUserId = Number(req.user?.sub);
    const conversationId = Number(req.params.conversationId);

    if (!Number.isInteger(conversationId) || conversationId <= 0) {
      return res.status(400).json({ success: false, message: 'Invalid conversation id' });
    }

    const [members] = await pool.query(
      'SELECT id, cleared_at FROM conversation_members WHERE conversation_id = ? AND user_id = ? LIMIT 1',
      [conversationId, currentUserId],
    );

    if (members.length === 0) {
      return res.status(403).json({ success: false, message: 'Không có quyền truy cập cuộc trò chuyện này' });
    }

    const clearedAt = members[0].cleared_at;
    const clearedFilter = clearedAt ? 'AND m.created_at > ?' : '';
    const queryParams = clearedAt ? [conversationId, clearedAt] : [conversationId];

    const [messages] = await pool.query(
      `SELECT m.*,
              u.name AS sender_name, u.avatar_url AS sender_avatar,
              p.image_url AS post_image_url,
              p.title AS post_caption,
              p.user_id AS post_author_id,
              p.created_at AS post_created_at,
              pa.name AS post_author_name,
              pa.avatar_url AS post_author_avatar,
              r.message AS reply_to_text,
              r.image_url AS reply_to_image,
              r.shared_post_id AS reply_shared_post_id,
              r.is_deleted AS reply_is_deleted,
              ru.name AS reply_sender_name
       FROM messages m
       JOIN users u ON u.id = m.sender_id
       LEFT JOIN items p ON p.id = m.shared_post_id
       LEFT JOIN users pa ON pa.id = p.user_id
       LEFT JOIN messages r ON r.id = m.reply_to_id
       LEFT JOIN users ru ON ru.id = r.sender_id
       WHERE m.conversation_id = ? ${clearedFilter}
       ORDER BY m.created_at ASC`,
      queryParams,
    );

    return res.json({
      success: true,
      message: 'Messages loaded',
      data: messages.map((row) => normalizeMessage(row, currentUserId)),
    });
  } catch (error) {
    console.error('getMessages error:', error);
    return res.status(500).json({ success: false, message: 'Internal server error' });
  }
}

async function sendMessage(req, res) {
  try {
    const currentUserId = Number(req.user?.sub);
    const { conversation_id, recipient_id, message, image_url, shared_post_id, reply_to_id } = req.body;
    const textMessage = String(message || '').trim();
    const imageUrl = String(image_url || '').trim() || null;
    const sharedPostId = shared_post_id ? Number(shared_post_id) : null;
    const replyToId = reply_to_id ? Number(reply_to_id) : null;

    if (!conversation_id && !recipient_id) {
      return res.status(400).json({ success: false, message: 'conversation_id hoặc recipient_id bắt buộc' });
    }

    let conversationId = Number(conversation_id || 0);
    let recipientId = Number(recipient_id || 0);

    if (recipientId === currentUserId) {
      return res.status(400).json({ success: false, message: 'Không thể gửi tin nhắn cho chính bạn' });
    }

    if (!conversationId) {
      if (!Number.isInteger(recipientId) || recipientId <= 0) {
        return res.status(400).json({ success: false, message: 'recipient_id không hợp lệ' });
      }

      const [users] = await pool.query('SELECT id FROM users WHERE id = ? LIMIT 1', [recipientId]);
      if (users.length === 0) {
        return res.status(404).json({ success: false, message: 'Người nhận không tồn tại' });
      }

      // Kiểm tra nếu đã có cuộc trò chuyện 1-1 với recipient_id
      const [existingConv] = await pool.query(
        `SELECT cm1.conversation_id FROM conversation_members cm1
         JOIN conversation_members cm2 ON cm2.conversation_id = cm1.conversation_id
         WHERE cm1.user_id = ? AND cm2.user_id = ?
         LIMIT 1`,
        [currentUserId, recipientId]
      );

      if (existingConv.length > 0) {
        conversationId = existingConv[0].conversation_id;
      } else {
        const [createdConversation] = await pool.query('INSERT INTO conversations () VALUES ()');
        conversationId = createdConversation.insertId;
        await pool.query(
          'INSERT INTO conversation_members (conversation_id, user_id) VALUES (?, ?), (?, ?)',
          [conversationId, currentUserId, conversationId, recipientId],
        );
      }
    } else {
      const [members] = await pool.query(
        'SELECT id FROM conversation_members WHERE conversation_id = ? AND user_id = ? LIMIT 1',
        [conversationId, currentUserId],
      );
      if (members.length === 0) {
        return res.status(403).json({ success: false, message: 'Không thể gửi tin nhắn vào cuộc trò chuyện này' });
      }

      if (!recipientId) {
        const [partner] = await pool.query(
          'SELECT user_id FROM conversation_members WHERE conversation_id = ? AND user_id <> ? LIMIT 1',
          [conversationId, currentUserId],
        );
        recipientId = partner.length > 0 ? partner[0].user_id : 0;
      }
    }

    if (!textMessage && !imageUrl && !sharedPostId) {
      return res.status(400).json({ success: false, message: 'Tin nhắn trống' });
    }

    const [result] = await pool.query(
      'INSERT INTO messages (conversation_id, sender_id, message, image_url, shared_post_id, reply_to_id) VALUES (?, ?, ?, ?, ?, ?)',
      [conversationId, currentUserId, textMessage || null, imageUrl, sharedPostId, replyToId],
    );

    const [savedRows] = await pool.query(
      `SELECT m.*,
              p.image_url AS post_image_url,
              p.title AS post_caption,
              p.user_id AS post_author_id,
              p.created_at AS post_created_at,
              pa.name AS post_author_name,
              pa.avatar_url AS post_author_avatar,
              r.message AS reply_to_text,
              r.image_url AS reply_to_image,
              r.shared_post_id AS reply_shared_post_id,
              r.is_deleted AS reply_is_deleted,
              ru.name AS reply_sender_name
       FROM messages m
       LEFT JOIN items p ON p.id = m.shared_post_id
       LEFT JOIN users pa ON pa.id = p.user_id
       LEFT JOIN messages r ON r.id = m.reply_to_id
       LEFT JOIN users ru ON ru.id = r.sender_id
       WHERE m.id = ? LIMIT 1`,
      [result.insertId]
    );
    const savedMessage = savedRows[0];

    const messagePayload = normalizeMessage(savedMessage, currentUserId);
    try {
      const io = require('../utils/socket').getIO();
      io.to(`conversation_${conversationId}`).emit('new_message', {
        conversation_id: conversationId,
        message: messagePayload,
      });

      if (recipientId && recipientId !== currentUserId) {
        io.to(`user_${recipientId}`).emit('new_conversation', {
          conversation_id: conversationId,
          sender_id: currentUserId,
        });
      }
    } catch (socketErr) {
      console.warn('Socket emit error in sendMessage (non-fatal):', socketErr.message);
    }

    if (recipientId && recipientId !== currentUserId) {
      const senderName = savedMessage?.sender_name || 'Tin nhắn mới';
      const previewBody = messagePayload?.image_url && !(messagePayload?.content || '').trim()
        ? '📷 Đã gửi một hình ảnh'
        : (messagePayload?.content || 'Bạn có tin nhắn mới');
      sendFcmToUser(recipientId, {
        title: `💬 ${senderName}`,
        body: previewBody,
        data: { type: 'chat', conversation_id: conversationId },
      });
    }

    return res.json({
      success: true,
      message: 'Message sent',
      data: {
        conversation_id: conversationId,
        message: messagePayload,
        ...messagePayload,
      },
    });
  } catch (error) {
    console.error('sendMessage error:', error);
    return res.status(500).json({ success: false, message: 'Internal server error' });
  }
}

async function deleteMessage(req, res) {
  try {
    const currentUserId = Number(req.user?.sub);
    const messageId = Number(req.params.messageId);

    if (!Number.isInteger(messageId) || messageId <= 0) {
      return res.status(400).json({ success: false, message: 'Invalid message ID' });
    }

    const [msgs] = await pool.query('SELECT conversation_id, sender_id FROM messages WHERE id = ? LIMIT 1', [messageId]);
    if (msgs.length === 0) {
      return res.status(404).json({ success: false, message: 'Message not found' });
    }

    const msg = msgs[0];
    if (msg.sender_id !== currentUserId) {
      return res.status(403).json({ success: false, message: 'Bạn không có quyền thu hồi tin nhắn này' });
    }

    await pool.query(
      'UPDATE messages SET is_deleted = 1, message = NULL, image_url = NULL, shared_post_id = NULL WHERE id = ?',
      [messageId]
    );

    try {
      const io = require('../utils/socket').getIO();
      io.to(`conversation_${msg.conversation_id}`).emit('message_deleted', {
        conversation_id: msg.conversation_id,
        message_id: messageId,
      });
    } catch (socketErr) {
      console.warn('Socket emit error in deleteMessage (non-fatal):', socketErr.message);
    }

    return res.json({ success: true, message: 'Message deleted successfully' });
  } catch (error) {
    console.error('deleteMessage error:', error);
    return res.status(500).json({ success: false, message: 'Internal server error' });
  }
}


async function markMessagesSeen(req, res) {
  try {
    const currentUserId = Number(req.user?.sub);
    const conversationId = Number(req.body.conversation_id);

    if (!Number.isInteger(conversationId) || conversationId <= 0) {
      return res.status(400).json({ success: false, message: 'conversation_id không hợp lệ' });
    }

    const [members] = await pool.query(
      'SELECT id FROM conversation_members WHERE conversation_id = ? AND user_id = ? LIMIT 1',
      [conversationId, currentUserId],
    );
    if (members.length === 0) {
      return res.status(403).json({ success: false, message: 'Không có quyền truy cập cuộc trò chuyện này' });
    }

    await pool.query(
      'UPDATE messages SET is_seen = 1 WHERE conversation_id = ? AND sender_id <> ? AND is_seen = 0',
      [conversationId, currentUserId],
    );

    try {
      const io = require('../utils/socket').getIO();
      io.to(`conversation_${conversationId}`).emit('messages_seen', { conversation_id: conversationId, user_id: currentUserId });
    } catch (socketErr) {
      console.warn('Socket emit error in markMessagesSeen (non-fatal):', socketErr.message);
    }

    return res.json({ success: true, message: 'Đã đánh dấu đã xem' });
  } catch (error) {
    console.error('markMessagesSeen error:', error);
    return res.status(500).json({ success: false, message: 'Internal server error' });
  }
}

async function uploadMessageImage(req, res) {
  try {
    if (!req.file) {
      return res.status(400).json({ success: false, message: 'Chưa có ảnh để tải lên' });
    }

    const imageUrl = req.file.buffer
      ? await uploadImageBuffer(req.file.buffer, 'lacky/chat')
      : `${req.protocol}://${req.headers.host}/uploads/chat/${req.file.filename}`;

    if (!imageUrl) {
      return res.status(503).json({ success: false, message: 'Không thể tải ảnh lên Cloud lúc này' });
    }
    return res.json({ success: true, message: 'Ảnh đã tải lên', data: { image_url: imageUrl } });
  } catch (error) {
    console.error('uploadMessageImage error:', error);
    return res.status(500).json({ success: false, message: 'Internal server error' });
  }
}

async function searchUsers(req, res) {
  try {
    const currentUserId = Number(req.user?.sub);
    const query = String(req.query.q || '').trim();

    if (query.length < 2) {
      return res.json({ success: true, message: 'OK', data: [] });
    }

    const searchPattern = `%${query}%`;
    const [rows] = await pool.query(
      `SELECT id, name, avatar_url
       FROM users
       WHERE id <> ? AND (name LIKE ? OR email LIKE ?)
       ORDER BY name ASC
       LIMIT 20`,
      [currentUserId, searchPattern, searchPattern],
    );

    return res.json({ success: true, message: 'Tìm thấy người dùng', data: rows });
  } catch (error) {
    console.error('searchUsers error:', error);
    return res.status(500).json({ success: false, message: 'Internal server error' });
  }
}

async function deleteConversation(req, res) {
  try {
    const currentUserId = Number(req.user?.sub);
    const conversationId = Number(req.params.conversationId);

    if (!Number.isInteger(conversationId) || conversationId <= 0) {
      return res.status(400).json({ success: false, message: 'ID cuộc trò chuyện không hợp lệ' });
    }

    const [members] = await pool.query(
      'SELECT id FROM conversation_members WHERE conversation_id = ? AND user_id = ? LIMIT 1',
      [conversationId, currentUserId],
    );
    if (members.length === 0) {
      return res.status(403).json({ success: false, message: 'Không có quyền xóa cuộc trò chuyện này' });
    }

    // Xóa lịch sử cuộc trò chuyện về phía người dùng hiện tại (không ảnh hưởng đối phương)
    await pool.query(
      'UPDATE conversation_members SET cleared_at = NOW() WHERE conversation_id = ? AND user_id = ?',
      [conversationId, currentUserId],
    );
    await pool.query(
      'UPDATE messages SET is_seen = 1 WHERE conversation_id = ? AND sender_id <> ? AND is_seen = 0',
      [conversationId, currentUserId],
    );

    return res.json({ success: true, message: 'Đã xóa cuộc trò chuyện thành công' });
  } catch (error) {
    console.error('deleteConversation error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi server khi xóa cuộc trò chuyện' });
  }
}

async function reportConversation(req, res) {
  try {
    const currentUserId = Number(req.user?.sub);
    const conversationId = Number(req.params.conversationId);
    const rawReason = String(req.body?.reason || '').trim();
    const detail = String(req.body?.detail || '').trim();
    const partnerId = Number(req.body?.partner_id || 0);
    const itemId = Number(req.body?.item_id || 0) || null;

    if (!rawReason) {
      return res.status(400).json({ success: false, message: 'Vui lòng chọn hoặc nhập lý do báo cáo' });
    }

    let partnerName = '';
    if (partnerId > 0) {
      const [users] = await pool.query('SELECT name FROM users WHERE id = ? LIMIT 1', [partnerId]);
      partnerName = users[0]?.name || '';
    }

    const targetLabel = partnerName
      ? `${partnerName} (ID: ${partnerId})`
      : (partnerId > 0 ? `User ID: ${partnerId}` : `Hội thoại #${conversationId}`);

    const fullReason = detail
      ? `[Báo cáo chat - ${targetLabel}] ${rawReason} | Chi tiết: ${detail}`
      : `[Báo cáo chat - ${targetLabel}] ${rawReason}`;

    let evidenceImageUrl = null;
    if (req.file) {
      evidenceImageUrl = req.file.buffer
        ? await uploadImageBuffer(req.file.buffer, 'lacky/reports')
        : `/uploads/chat/${req.file.filename}`;
    }

    let itemTitle = null;
    let itemImageUrl = null;
    if (itemId) {
      const [itemRows] = await pool.query('SELECT title, image_url FROM items WHERE id = ? LIMIT 1', [itemId]);
      itemTitle = itemRows[0]?.title || null;
      itemImageUrl = itemRows[0]?.image_url || null;
    }

    const [reportResult] = await pool.query(
      `INSERT INTO post_reports (item_id, post_id, user_id, reported_user_id, item_title, item_image_url, reason, evidence_image_url, status)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'pending')`,
      [itemId, itemId, currentUserId, partnerId > 0 ? partnerId : null, itemTitle, itemImageUrl, fullReason, evidenceImageUrl],
    );

    try {
      const io = require('../utils/socket').getIO();
      if (io) {
        io.emit('admin_new_alert', {
          id: reportResult.insertId,
          type: 'report',
          title: 'Báo cáo vi phạm mới',
          body: fullReason.substring(0, 100),
          created_at: new Date()
        });
      }
    } catch (_) {}

    return res.json({
      success: true,
      message: 'Đã gửi báo cáo thành công. Cảm ơn bạn đã góp phần bảo vệ cộng đồng!',
      data: { evidence_image_url: evidenceImageUrl },
    });
  } catch (error) {
    console.error('reportConversation error:', error);
    return res.status(500).json({ success: false, message: 'Lỗi server khi gửi báo cáo' });
  }
}

module.exports = {
  getConversations,
  getMessages,
  sendMessage,
  markMessagesSeen,
  uploadMessageImage,
  searchUsers,
  deleteMessage,
  deleteConversation,
  reportConversation,
};
