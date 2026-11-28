const { pool } = require('../config/db');
const { getIO } = require('../utils/socket');
const { invalidateAvailableItemsCache } = require('./itemController');
const { uploadImageBuffer } = require('../utils/cloudinaryHelper');
const { sendFcmToUser } = require('../utils/fcmHelper');

function emitUserNotification(userId, { title, body, transactionId }) {
  try {
    const io = getIO();
    if (io && userId) {
      io.to(`user_${userId}`).emit('system_notification', {
        title,
        body,
        transaction_id: transactionId || null,
      });
    }
  } catch (e) {
    console.warn('[emitUserNotification warning]', e.message);
  }
  if (userId) {
    sendFcmToUser(userId, {
      title,
      body,
      data: { type: 'transaction', transaction_id: transactionId || '' },
    });
  }
}

// Helper lấy chi tiết giao dịch kèm thông tin món đồ & người tham gia
async function getTransactionDetailById(transactionId) {
  const [rows] = await pool.query(`
    SELECT t.*, 
           i.title as item_title, i.image_url as item_image_url, i.detail_image_url, i.category, i.condition_state, i.location, i.ai_estimated_value, i.hold_until,
           g.name as giver_name, g.avatar_url as giver_avatar,
           r.name as receiver_name, r.avatar_url as receiver_avatar
    FROM transactions t
    JOIN items i ON t.item_id = i.id
    JOIN users g ON t.giver_id = g.id
    JOIN users r ON t.receiver_id = r.id
    WHERE t.id = ?
    LIMIT 1
  `, [transactionId]);
  return rows[0] || null;
}

// 1. Gửi yêu cầu xin đồ
exports.requestTransaction = async (req, res) => {
  try {
    const receiverId = Number(req.user?.sub || req.user?.id || req.body.receiver_id);
    const { item_id } = req.body;

    if (!item_id) {
      return res.status(400).json({ success: false, message: 'Thiếu item_id' });
    }

    // Lấy thông tin món đồ và người cho
    const [items] = await pool.query('SELECT * FROM items WHERE id = ?', [item_id]);
    if (items.length === 0) {
      return res.status(404).json({ success: false, message: 'Món đồ không tồn tại' });
    }

    const item = items[0];
    const giverId = item.user_id;

    if (giverId === receiverId) {
      return res.status(400).json({ success: false, message: 'Không thể xin món đồ của chính mình' });
    }

    // Kiểm tra xem đã có giao dịch đang hoạt động giữa 2 người cho món đồ này chưa
    const [existing] = await pool.query(
      `SELECT * FROM transactions
       WHERE item_id = ? AND receiver_id = ? AND status != 'cancelled'
       ORDER BY id DESC LIMIT 1`,
      [item_id, receiverId]
    );

    let transactionId;
    if (existing.length > 0) {
      transactionId = existing[0].id;
    } else {
      // Nếu món đồ đã được duyệt cho người khác (pending) hoặc đã hoàn thành (completed) thì không nhận thêm yêu cầu
      if (item.status !== 'available') {
        return res.status(400).json({
          success: false,
          message: 'Món đồ này đã được duyệt tặng cho người khác hoặc đã hoàn thành',
        });
      }

      // Nhiều người có thể xin cùng lúc — món đồ vẫn giữ status = 'available' để hiển thị trên Bảng tin
      const [insertResult] = await pool.query(
        `INSERT INTO transactions (item_id, giver_id, receiver_id, status, requested_at)
         VALUES (?, ?, ?, 'requested', NOW())`,
        [item_id, giverId, receiverId]
      );
      transactionId = insertResult.insertId;

      // Lấy tên người xin để tạo thông báo cho người cho
      const [receivers] = await pool.query('SELECT name FROM users WHERE id = ?', [receiverId]);
      const receiverName = receivers[0]?.name || 'Một người dùng';

      const reqTitle = '📦 Yêu cầu xin đồ mới';
      const reqBody = `${receiverName} đã gửi yêu cầu xin món "${item.title}".`;
      await pool.query(
        `INSERT INTO notifications (user_id, title, body, type, data_id)
         VALUES (?, ?, ?, 'transaction', ?)`,
        [giverId, reqTitle, reqBody, transactionId]
      );
      emitUserNotification(giverId, { title: reqTitle, body: reqBody, transactionId });
    }

    const detail = await getTransactionDetailById(transactionId);
    res.json({ success: true, data: detail });

  } catch (error) {
    console.error('[requestTransaction Error]', error);
    res.status(500).json({ success: false, message: 'Lỗi server khi tạo yêu cầu giao dịch' });
  }
};

// 2. Người cho bấm "Đồng ý tặng"
exports.confirmTransaction = async (req, res) => {
  try {
    const userId = Number(req.user?.sub || req.user?.id);
    const transactionId = req.params.id;
    const { pickup_address, phone_number, pickup_note, pickup_lat, pickup_lng } = req.body;

    const [trans] = await pool.query('SELECT * FROM transactions WHERE id = ?', [transactionId]);
    if (trans.length === 0) {
      return res.status(404).json({ success: false, message: 'Giao dịch không tồn tại' });
    }

    const transaction = trans[0];
    if (transaction.giver_id !== userId) {
      return res.status(403).json({ success: false, message: 'Chỉ người cho món đồ mới có quyền xác nhận tặng' });
    }

    // Kiểm tra xem món đồ đã được duyệt cho giao dịch khác chưa
    const [otherApproved] = await pool.query(
      `SELECT id FROM transactions
       WHERE item_id = ? AND id != ? AND status IN ('confirmed', 'delivering', 'completed')
       LIMIT 1`,
      [transaction.item_id, transactionId]
    );
    if (otherApproved.length > 0) {
      return res.status(400).json({
        success: false,
        message: 'Món đồ này đã được duyệt tặng cho một người khác trước đó.',
      });
    }

    const finalAddress = pickup_address || 'Chưa cập nhật điểm hẹn';
    const finalPhone = phone_number || '';
    const finalNote = pickup_note || '';

    // Cập nhật trạng thái giao dịch được duyệt kèm thông tin hẹn
    await pool.query(
      `UPDATE transactions 
       SET status = 'confirmed', confirmed_at = NOW(), scheduled_at = NOW(),
           pickup_address = ?, phone_number = ?, pickup_note = ?
       WHERE id = ?`,
      [finalAddress, finalPhone, finalNote, transactionId]
    );

    // Ẩn món đồ khỏi Bảng tin ngay khi có người được duyệt (không giới hạn 48h)
    await pool.query(
      `UPDATE items 
       SET status = 'pending', hold_until = NULL 
       WHERE id = ?`,
      [transaction.item_id]
    );
    invalidateAvailableItemsCache();

    // Lấy thông tin người cho & món đồ
    const [givers] = await pool.query('SELECT name FROM users WHERE id = ?', [userId]);
    const [items] = await pool.query('SELECT title FROM items WHERE id = ?', [transaction.item_id]);
    const giverName = givers[0]?.name || 'Người cho';
    const itemTitle = items[0]?.title || 'món đồ';

    // Tự động chuyển các yêu cầu chờ duyệt khác của cùng món đồ sang 'cancelled' & báo nhẹ cho họ
    try {
      const [otherRequests] = await pool.query(
        `SELECT id, receiver_id FROM transactions
         WHERE item_id = ? AND id != ? AND status = 'requested'`,
        [transaction.item_id, transactionId]
      );
      if (otherRequests.length > 0) {
        await pool.query(
          `UPDATE transactions SET status = 'cancelled'
           WHERE item_id = ? AND id != ? AND status = 'requested'`,
          [transaction.item_id, transactionId]
        );
        for (const other of otherRequests) {
          const rejectTitle = '❌ Yêu cầu đã bị từ chối';
          const rejectBody = `Yêu cầu xin món "${itemTitle}" của bạn đã bị từ chối.`;
          await pool.query(
            `INSERT INTO notifications (user_id, title, body, type, data_id)
             VALUES (?, ?, ?, 'transaction', ?)`,
            [other.receiver_id, rejectTitle, rejectBody, other.id]
          );
          emitUserNotification(other.receiver_id, {
            title: rejectTitle,
            body: rejectBody,
            transactionId: other.id,
          });
        }
      }
    } catch (otherErr) {
      console.warn('[confirmTransaction cancel other requests warning]', otherErr.message);
    }

    // 1. Gửi thông báo đến mục chuông của Người nhận được duyệt
    const isUpdate = transaction.status === 'confirmed' || transaction.status === 'delivering';
    const acceptTitle = isUpdate ? '📍 Điểm hẹn đã được cập nhật' : '🎉 Yêu cầu đã được chấp nhận!';
    const acceptBody = isUpdate
      ? `${giverName} đã cập nhật thông tin hẹn lấy món "${itemTitle}". Điểm hẹn: ${finalAddress}.`
      : `${giverName} đã đồng ý tặng món "${itemTitle}". Điểm hẹn: ${finalAddress}. Chạm để xem chi tiết.`;
    await pool.query(
      `INSERT INTO notifications (user_id, title, body, type, data_id)
       VALUES (?, ?, ?, 'transaction', ?)`,
      [transaction.receiver_id, acceptTitle, acceptBody, transactionId]
    );
    emitUserNotification(transaction.receiver_id, {
      title: acceptTitle,
      body: acceptBody,
      transactionId,
    });

    // 2. Tìm cuộc hội thoại giữa 2 người và chèn tin nhắn Thẻ Hẹn Lấy Đồ tự động
    try {
      const [convRows] = await pool.query(`
        SELECT c.id FROM conversations c
        JOIN conversation_members cm1 ON c.id = cm1.conversation_id AND cm1.user_id = ?
        JOIN conversation_members cm2 ON c.id = cm2.conversation_id AND cm2.user_id = ?
        LIMIT 1
      `, [transaction.giver_id, transaction.receiver_id]);

      let conversationId = convRows[0]?.id;
      if (!conversationId) {
        const [newConv] = await pool.query('INSERT INTO conversations () VALUES ()');
        conversationId = newConv.insertId;
        await pool.query('INSERT INTO conversation_members (conversation_id, user_id) VALUES (?, ?), (?, ?)',
          [conversationId, transaction.giver_id, conversationId, transaction.receiver_id]);
      }

      const cardPayload = JSON.stringify({
        type: 'APPOINTMENT_CARD',
        transaction_id: transactionId,
        item_id: transaction.item_id,
        item_title: itemTitle,
        pickup_address: finalAddress,
        phone_number: finalPhone,
        pickup_note: finalNote,
        is_updated: isUpdate,
        ...(pickup_lat != null && pickup_lng != null
          ? { pickup_lat: Number(pickup_lat), pickup_lng: Number(pickup_lng) }
          : {}),
      });

      const [insertResult] = await pool.query(`
        INSERT INTO messages (conversation_id, sender_id, message, shared_post_id)
        VALUES (?, ?, ?, ?)
      `, [conversationId, userId, `[APPOINTMENT_CARD]:${cardPayload}`, transaction.item_id]);

      try {
        const { getIO } = require('../utils/socket');
        const io = getIO();
        if (io) {
          io.to(`conversation_${conversationId}`).emit('new_message', {
            conversation_id: conversationId,
            message: {
              id: insertResult.insertId,
              conversation_id: conversationId,
              sender_id: userId,
              message: `[APPOINTMENT_CARD]:${cardPayload}`,
              text: `[APPOINTMENT_CARD]:${cardPayload}`,
              shared_post_id: transaction.item_id,
              created_at: new Date().toISOString(),
              is_seen: false,
            },
          });
        }
      } catch (ioErr) {
        console.warn('[confirmTransaction socket emit warning]', ioErr.message);
      }

    } catch (chatMsgErr) {
      console.warn('[confirmTransaction chatMsg Warning]', chatMsgErr.message);
    }

    const detail = await getTransactionDetailById(transactionId);
    res.json({
      success: true,
      message: isUpdate ? 'Đã cập nhật thông tin hẹn thành công!' : 'Đã xác nhận tặng và gửi thông tin hẹn thành công!',
      data: detail,
    });

  } catch (error) {
    console.error('[confirmTransaction Error]', error);
    res.status(500).json({ success: false, message: 'Lỗi server khi xác nhận giao dịch' });
  }
};

// 3. Người nhận Chụp ảnh xác nhận đã nhận đồ -> Hoàn thành giao dịch
exports.completeTransaction = async (req, res) => {
  try {
    const userId = Number(req.user?.sub || req.user?.id);
    const transactionId = req.params.id;
    const proofFile = req.file;

    const [trans] = await pool.query('SELECT * FROM transactions WHERE id = ?', [transactionId]);
    if (trans.length === 0) {
      return res.status(404).json({ success: false, message: 'Giao dịch không tồn tại' });
    }

    const transaction = trans[0];
    if (transaction.receiver_id !== userId) {
      return res.status(403).json({ success: false, message: 'Chỉ người nhận mới có quyền xác nhận đã nhận đồ' });
    }

    if (!proofFile || proofFile.size < 500) {
      return res.status(400).json({ success: false, message: 'Bắt buộc phải chụp ảnh món đồ thực tế để xác minh nhận hàng!' });
    }

    const proofImageUrl = proofFile.buffer
      ? await uploadImageBuffer(proofFile.buffer, 'lacky/proofs')
      : ('/uploads/' + proofFile.filename);

    if (!proofImageUrl) {
      return res.status(503).json({ success: false, message: 'Không thể tải ảnh xác minh lên Cloud lúc này. Vui lòng thử lại!' });
    }

    // Cập nhật giao dịch thành "completed"
    await pool.query(
      `UPDATE transactions 
       SET status = 'completed', completed_at = NOW(), proof_image_url = ? 
       WHERE id = ?`,
      [proofImageUrl, transactionId]
    );

    // Cập nhật món đồ thành "completed" và xóa hold_until
    await pool.query('UPDATE items SET status = "completed", hold_until = NULL WHERE id = ?', [transaction.item_id]);
    invalidateAvailableItemsCache();

    // Gửi thông báo hoàn tất cho cả người cho và người nhận
    const [receivers] = await pool.query('SELECT name FROM users WHERE id = ?', [userId]);
    const [givers] = await pool.query('SELECT name FROM users WHERE id = ?', [transaction.giver_id]);
    const [items] = await pool.query('SELECT title FROM items WHERE id = ?', [transaction.item_id]);
    const receiverName = receivers[0]?.name || 'Người nhận';
    const giverName = givers[0]?.name || 'Người tặng';
    const itemTitle = items[0]?.title || 'món đồ';

    const doneTitle = '✨ Tặng đồ thành công!';
    const doneBody = `${receiverName} đã chụp ảnh xác nhận nhận thành công món "${itemTitle}". Cảm ơn bạn đã sẻ chia!`;
    await pool.query(
      `INSERT INTO notifications (user_id, title, body, type, data_id)
       VALUES (?, ?, ?, 'transaction', ?)`,
      [transaction.giver_id, doneTitle, doneBody, transactionId]
    );
    emitUserNotification(transaction.giver_id, {
      title: doneTitle,
      body: doneBody,
      transactionId,
    });

    const receivedTitle = '🎉 Nhận đồ thành công!';
    const receivedBody = `Bạn đã xác nhận nhận thành công món "${itemTitle}" từ ${giverName}.`;
    await pool.query(
      `INSERT INTO notifications (user_id, title, body, type, data_id)
       VALUES (?, ?, ?, 'transaction', ?)`,
      [transaction.receiver_id, receivedTitle, receivedBody, transactionId]
    );
    emitUserNotification(transaction.receiver_id, {
      title: receivedTitle,
      body: receivedBody,
      transactionId,
    });

    const [updated] = await pool.query(`
      SELECT t.*, 
             i.title as item_title, i.image_url as item_image_url, i.category, i.condition_state, i.location, i.ai_estimated_value, i.hold_until,
             g.name as giver_name, g.avatar_url as giver_avatar,
             r.name as receiver_name, r.avatar_url as receiver_avatar
          FROM transactions t
      JOIN items i ON t.item_id = i.id
      JOIN users g ON t.giver_id = g.id
      JOIN users r ON t.receiver_id = r.id
      WHERE t.id = ?
    `, [transactionId]);

    res.json({ 
      success: true, 
      message: 'Xác nhận nhận đồ thành công! Giao dịch đã hoàn tất.', 
      data: updated[0] 
    });

  } catch (error) {
    console.error('[completeTransaction Error]', error);
    res.status(500).json({ success: false, message: 'Lỗi server khi hoàn tất giao dịch' });
  }
};

// 4. Lấy danh sách giao dịch của tôi (Đang thực hiện hoặc đã hoàn thành)
exports.getMyTransactions = async (req, res) => {
  try {
    const userId = Number(req.user?.sub || req.user?.id);

    const [rows] = await pool.query(`
      SELECT t.*, 
             i.title as item_title, i.image_url as item_image_url, i.category, i.condition_state, i.location, i.ai_estimated_value, i.hold_until,
             g.name as giver_name, g.avatar_url as giver_avatar,
             r.name as receiver_name, r.avatar_url as receiver_avatar
      FROM transactions t
      JOIN items i ON t.item_id = i.id
      JOIN users g ON t.giver_id = g.id
      JOIN users r ON t.receiver_id = r.id
      WHERE t.giver_id = ? OR t.receiver_id = ?
      ORDER BY t.updated_at DESC
    `, [userId, userId]);

    res.json({ success: true, data: rows });

  } catch (error) {
    console.error('[getMyTransactions Error]', error);
    res.status(500).json({ success: false, message: 'Lỗi server khi lấy danh sách giao dịch' });
  }
};

// 5. Lấy chi tiết 1 giao dịch
exports.getTransactionById = async (req, res) => {
  try {
    const transactionId = req.params.id;
    const row = await getTransactionDetailById(transactionId);

    if (!row) {
      return res.status(404).json({ success: false, message: 'Giao dịch không tồn tại' });
    }

    res.json({ success: true, data: row });

  } catch (error) {
    console.error('[getTransactionById Error]', error);
    res.status(500).json({ success: false, message: 'Lỗi server khi lấy chi tiết giao dịch' });
  }
};

// 6. Lấy giao dịch theo Item ID và User ID
exports.getTransactionByItem = async (req, res) => {
  try {
    const userId = Number(req.user?.sub || req.user?.id);
    const itemId = req.params.itemId;

    const [rows] = await pool.query(`
      SELECT t.*, 
             i.title as item_title, i.image_url as item_image_url, i.detail_image_url, i.category, i.condition_state, i.location, i.ai_estimated_value, i.hold_until,
             g.name as giver_name, g.avatar_url as giver_avatar,
             r.name as receiver_name, r.avatar_url as receiver_avatar
      FROM transactions t
      JOIN items i ON t.item_id = i.id
      JOIN users g ON t.giver_id = g.id
      JOIN users r ON t.receiver_id = r.id
      WHERE t.item_id = ? AND (t.giver_id = ? OR t.receiver_id = ?)
      ORDER BY 
        (CASE 
          WHEN t.status IN ('confirmed', 'delivering') THEN 1 
          WHEN t.status = 'requested' THEN 2 
          WHEN t.status = 'completed' THEN 3 
          ELSE 4 
        END),
        t.id DESC LIMIT 1
    `, [itemId, userId, userId]);

    if (rows.length === 0) {
      return res.json({ success: true, data: null });
    }

    res.json({ success: true, data: rows[0] });

  } catch (error) {
    console.error('[getTransactionByItem Error]', error);
    res.status(500).json({ success: false, message: 'Lỗi server khi lấy giao dịch món đồ' });
  }
};

// 7. Người cho hoặc Người nhận Hủy chốt tặng / Re-list bài đăng (Cơ chế 1)
exports.cancelTransaction = async (req, res) => {
  try {
    const userId = Number(req.user?.sub || req.user?.id);
    const transactionId = req.params.id;
    const { reason } = req.body || {};

    const [trans] = await pool.query('SELECT * FROM transactions WHERE id = ?', [transactionId]);
    if (trans.length === 0) {
      return res.status(404).json({ success: false, message: 'Giao dịch không tồn tại' });
    }

    const transaction = trans[0];
    const isGiver = transaction.giver_id === userId;
    const isReceiver = transaction.receiver_id === userId;

    if (!isGiver && !isReceiver) {
      return res.status(403).json({ success: false, message: 'Bạn không có quyền hủy giao dịch này' });
    }

    if (transaction.status === 'completed') {
      return res.status(400).json({ success: false, message: 'Giao dịch đã hoàn tất, không thể hủy' });
    }

    // Cập nhật trạng thái giao dịch sang "cancelled"
    await pool.query(
      `UPDATE transactions SET status = 'cancelled', updated_at = NOW() WHERE id = ?`,
      [transactionId]
    );

    // Mở lại món đồ sang "available" và xóa thời hạn giữ chỗ hold_until (Cơ chế 1)
    await pool.query(
      `UPDATE items SET status = 'available', hold_until = NULL WHERE id = ?`,
      [transaction.item_id]
    );
    invalidateAvailableItemsCache();

    // Lấy thông tin món đồ
    const [items] = await pool.query('SELECT title FROM items WHERE id = ?', [transaction.item_id]);
    const itemTitle = items[0]?.title || 'món đồ';
    const otherUserId = isGiver ? transaction.receiver_id : transaction.giver_id;
    const cancelNote = reason || (isGiver
      ? 'Người tặng đã hủy chốt tặng. Món đồ đã được mở lại trên Bảng tin cho người khác.'
      : 'Người nhận đã hủy yêu cầu nhận món đồ.');

    // Gửi thông báo cho đối phương
    const cancelTitle = '⚠️ Giao dịch đã được hủy';
    const cancelBody = `Món đồ "${itemTitle}": ${cancelNote}`;
    await pool.query(
      `INSERT INTO notifications (user_id, title, body, type, data_id)
       VALUES (?, ?, ?, 'transaction', ?)`,
      [otherUserId, cancelTitle, cancelBody, transactionId]
    );
    emitUserNotification(otherUserId, {
      title: cancelTitle,
      body: cancelBody,
      transactionId,
    });

    // Gửi tin nhắn thông báo vào phòng chat giữa 2 người
    try {
      const [convRows] = await pool.query(`
        SELECT c.id FROM conversations c
        JOIN conversation_members cm1 ON c.id = cm1.conversation_id AND cm1.user_id = ?
        JOIN conversation_members cm2 ON c.id = cm2.conversation_id AND cm2.user_id = ?
        LIMIT 1
      `, [transaction.giver_id, transaction.receiver_id]);

      if (convRows.length > 0) {
        const cardPayload = JSON.stringify({
          type: 'TRANSACTION_CANCELLED',
          transaction_id: transactionId,
          item_id: transaction.item_id,
          item_title: itemTitle,
          cancelled_by: isGiver ? 'giver' : 'receiver',
          reason: cancelNote,
        });

        await pool.query(`
          INSERT INTO messages (conversation_id, sender_id, message, shared_post_id)
          VALUES (?, ?, ?, ?)
        `, [convRows[0].id, userId, `[TRANSACTION_CANCELLED]:${cardPayload}`, transaction.item_id]);
      }
    } catch (chatErr) {
      console.warn('[cancelTransaction chat Warning]', chatErr.message);
    }

    res.json({
      success: true,
      message: isGiver
        ? 'Đã hủy chốt tặng thành công. Món đồ đã hiển thị lại trên Bảng tin!'
        : 'Đã hủy yêu cầu nhận đồ thành công.',
    });
  } catch (error) {
    console.error('[cancelTransaction Error]', error);
    res.status(500).json({ success: false, message: 'Lỗi server khi hủy giao dịch' });
  }
};

// 8. Lấy giao dịch gần nhất giữa tôi và đối tác (partner)
exports.getTransactionWithPartner = async (req, res) => {
  try {
    const userId = Number(req.user?.sub || req.user?.id);
    const partnerId = Number(req.params.partnerId);

    if (!partnerId) {
      return res.json({ success: true, data: null });
    }

    const [rows] = await pool.query(`
      SELECT t.*, 
             i.title as item_title, i.image_url as item_image_url, i.detail_image_url, i.category, i.condition_state, i.location, i.ai_estimated_value, i.hold_until,
             g.name as giver_name, g.avatar_url as giver_avatar,
             r.name as receiver_name, r.avatar_url as receiver_avatar
      FROM transactions t
      JOIN items i ON t.item_id = i.id
      JOIN users g ON t.giver_id = g.id
      JOIN users r ON t.receiver_id = r.id
      WHERE ((t.giver_id = ? AND t.receiver_id = ?) OR (t.giver_id = ? AND t.receiver_id = ?))
      ORDER BY 
        (CASE 
          WHEN t.status IN ('confirmed', 'delivering') THEN 1 
          WHEN t.status = 'requested' THEN 2 
          ELSE 3 
        END),
        t.id DESC
      LIMIT 1
    `, [userId, partnerId, partnerId, userId]);

    if (rows.length === 0) {
      return res.json({ success: true, data: null });
    }

    res.json({ success: true, data: rows[0] });

  } catch (error) {
    console.error('[getTransactionWithPartner Error]', error);
    res.status(500).json({ success: false, message: 'Lỗi server khi tìm giao dịch với đối tác' });
  }
};
