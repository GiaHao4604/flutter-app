const express = require('express');
const { query } = require('express-validator');
const calendarController = require('../controllers/calendarController');
const { authMiddleware } = require('../middlewares/authMiddleware');

const router = express.Router();

// Bắt buộc xác thực JWT cho toàn bộ API Lịch kỷ niệm sẻ chia
router.use(authMiddleware);

router.get(
  '/month',
  [
    query('year').optional().isInt({ min: 1970, max: 3000 }),
    query('month').optional().isInt({ min: 1, max: 12 }),
    query('monthKey').optional().isString()
  ],
  calendarController.getMonth
);

router.get(
  '/entries',
  [
    query('year').optional().isInt({ min: 1970, max: 3000 }),
    query('month').optional().isInt({ min: 1, max: 12 }),
    query('monthKey').optional().isString()
  ],
  calendarController.getEntries
);

module.exports = router;
