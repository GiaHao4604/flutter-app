const { pool } = require('../config/db');
const fs = require('fs');
const path = require('path');

// Function to parse month input
function parseMonthInput({ year, month, monthKey }) {
  let y, m;
  if (monthKey && typeof monthKey === 'string' && /^\d{4}-\d{2}$/.test(monthKey.trim())) {
    const parts = monthKey.trim().split('-');
    y = parseInt(parts[0], 10);
    m = parseInt(parts[1], 10);
  } else {
    y = parseInt(year, 10);
    m = parseInt(month, 10);
  }

  const now = new Date();
  if (isNaN(y) || y < 2000 || y > 2100) y = now.getFullYear();
  if (isNaN(m) || m < 1 || m > 12) m = now.getMonth() + 1;

  return { year: y, month: m };
}

// Function to get start and end dates for SQL
function monthRange({ year, month }) {
  const pad = (n) => String(n).padStart(2, '0');
  const startKey = `${year}-${pad(month)}-01`;
  
  // Calculate endKey (the 1st day of the next month)
  let nextY = year;
  let nextM = month + 1;
  if (nextM > 12) {
    nextM = 1;
    nextY++;
  }
  const endKey = `${nextY}-${pad(nextM)}-01`;
  
  return { startKey, endKey };
}

async function listMonthEntries(userId, { year, month, monthKey } = {}) {
  const parsed = parseMonthInput({ year, month, monthKey });
  const range = monthRange(parsed);

  // Lấy tất cả các giao dịch đã hoàn thành của người dùng (cả vai trò Người cho và Người nhận)
  const [transactions] = await pool.query(
    `SELECT t.id,
            t.item_id,
            t.giver_id,
            t.receiver_id,
            t.proof_image_url,
            t.completed_at,
            DATE(t.completed_at) as date_key,
            i.title as item_title,
            i.image_url as item_image_url,
            i.category,
            i.ai_estimated_value,
            g.name as giver_name,
            r.name as receiver_name
     FROM transactions t
     JOIN items i ON t.item_id = i.id
     JOIN users g ON t.giver_id = g.id
     JOIN users r ON t.receiver_id = r.id
     WHERE (t.giver_id = ? OR t.receiver_id = ?)
       AND t.status = 'completed'
       AND t.completed_at >= ? AND t.completed_at < ?
     ORDER BY t.completed_at DESC`,
    [userId, userId, range.startKey, range.endKey]
  );

  const postsByDay = {};
  const entries = [];
  let monthGivenValue = 0; // Đã Lan Tỏa (Màu Đỏ)
  let monthReceivedValue = 0; // Đã Nhận (Màu Xanh)

  for (const trans of transactions) {
    const completedDate = trans.completed_at ? new Date(trans.completed_at) : new Date();
    const dateIso = completedDate.toISOString();
    const day = completedDate.getDate();

    const isGiver = trans.giver_id === userId;
    const value = trans.ai_estimated_value || 0;
    
    // Luôn ưu tiên hiển thị ảnh gốc đăng bài của người cho để lịch luôn đẹp, rõ nét và chuẩn xác
    const img = trans.item_image_url || trans.proof_image_url || '';

    const entry = {
      id: `trans_${trans.id}`,
      date: dateIso,
      completed_at: dateIso,
      amount: value,
      isExpense: isGiver, // Cho đi = Expense (Đỏ), Nhận = Income (Xanh)
      is_expense: isGiver ? 1 : 0,
      imageUrl: img,
      imagePath: img,
      item_image_url: trans.item_image_url || '',
      proof_image_url: trans.proof_image_url || '',
      categoryLabel: trans.category || 'Đồ trao tặng',
      title: trans.item_title,
      note: isGiver ? `Đã tặng cho ${trans.receiver_name}` : `Đã nhận từ ${trans.giver_name}`,
      partnerName: isGiver ? trans.receiver_name : trans.giver_name,
      partner: isGiver ? trans.receiver_name : trans.giver_name,
      giverName: trans.giver_name,
      receiverName: trans.receiver_name,
      transactionId: trans.id
    };

    entries.push(entry);

    if (!postsByDay[day]) {
      postsByDay[day] = [];
    }
    postsByDay[day].push(entry);

    if (isGiver) {
      monthGivenValue += value;
    } else {
      monthReceivedValue += value;
    }
  }

  return {
    monthKey: `${parsed.year}-${String(parsed.month).padStart(2, '0')}`,
    year: parsed.year,
    month: parsed.month,
    entries: entries,
    postsByDay,
    monthExpense: monthGivenValue, // Đã Lan Tỏa (Đỏ)
    monthIncome: monthReceivedValue, // Đã Nhận (Xanh)
  };
}

module.exports = {
  listMonthEntries,
};