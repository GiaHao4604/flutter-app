const express = require('express');
const router = express.Router();
const { authMiddleware, isAdmin } = require('../middlewares/authMiddleware');
const uploadChatImage = require('../middleware/uploadChatImage');
const {
  submitFeedback,
  getAllFeedbacks,
  replyFeedback,
  deleteFeedback
} = require('../controllers/feedbackController');

// 1. User routes
router.post('/', authMiddleware, uploadChatImage.single('image'), submitFeedback);

// 2. Admin routes
router.get('/admin', authMiddleware, isAdmin, getAllFeedbacks);
router.post('/admin/:id/reply', authMiddleware, isAdmin, replyFeedback);
router.delete('/admin/:id', authMiddleware, isAdmin, deleteFeedback);

module.exports = router;
