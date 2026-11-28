const calendarModel = require('../models/calendarModel');

function getUserId(req, res) {
  // Try to get from JWT first, fallback to testing 'user_id' in body/query
  const userId = Number(req.user?.sub || req.user?.id || req.query.user_id || req.body.user_id);
  if (!Number.isInteger(userId) || userId <= 0) {
    res.status(401).json({ success: false, message: 'Unauthorized' });
    return null;
  }
  return userId;
}

async function getMonth(req, res) {
  try {
    const userId = getUserId(req, res);
    if (!userId) return;

    const data = await calendarModel.listMonthEntries(userId, {
      year: req.query.year,
      month: req.query.month,
      monthKey: req.query.monthKey,
    });

    return res.json({ success: true, data });
  } catch (error) {
    console.error('[calendar] getMonth error:', error);
    return res.status(500).json({ success: false, message: 'Server error' });
  }
}

async function getEntries(req, res) {
  try {
    const userId = getUserId(req, res);
    if (!userId) return;

    const data = await calendarModel.listMonthEntries(userId, {
      year: req.query.year,
      month: req.query.month,
      monthKey: req.query.monthKey,
    });

    return res.json({ success: true, data: data.entries });
  } catch (error) {
    console.error('[calendar] getEntries error:', error);
    return res.status(500).json({ success: false, message: 'Server error' });
  }
}

module.exports = {
  getMonth,
  getEntries,
};