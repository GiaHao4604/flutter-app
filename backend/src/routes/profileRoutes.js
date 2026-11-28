const express = require('express');
const router = express.Router();

const { authMiddleware } = require('../middlewares/authMiddleware');
const {
  getMyProfile,
  getProfileById,
  updateMyProfile,
  updateMyPassword,
} = require('../controllers/profileController');

router.get('/me', authMiddleware, getMyProfile);
router.put('/me', authMiddleware, updateMyProfile);
router.patch('/me/password', authMiddleware, updateMyPassword);
router.get('/:id', getProfileById);

module.exports = router;
