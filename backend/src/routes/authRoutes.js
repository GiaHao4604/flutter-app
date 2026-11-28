const express = require('express');
const router = express.Router();

// Import các hàm từ controller
const { sendRegisterOtp, register, login, getMe, uploadAvatar, forgotPassword, verifyResetOtp, resetPassword, saveFcmToken, clearFcmToken } = require('../controllers/authController');
const {
  updateMyProfile,
  updateMyPassword,
} = require('../controllers/profileController');

// Import các middleware (Đảm bảo đúng chính tả thư mục 'middlewares')
const { authMiddleware } = require('../middlewares/authMiddleware');
const uploadAvatarMiddleware = require('../middleware/uploadAvatar'); 

const avatarUploadHandler = typeof uploadAvatarMiddleware.single === 'function'
  ? uploadAvatarMiddleware.single('avatar')
  : uploadAvatarMiddleware;

router.post('/register/send-otp', sendRegisterOtp);
router.post('/register', register);
router.post('/login', login);
router.post('/forgot-password', forgotPassword);
router.post('/verify-reset-otp', verifyResetOtp);
router.post('/reset-password', resetPassword);
router.get('/me', authMiddleware, getMe);
router.put('/me', authMiddleware, updateMyProfile);
router.patch('/me/password', authMiddleware, updateMyPassword);
router.post('/fcm-token', authMiddleware, saveFcmToken);
router.delete('/fcm-token', authMiddleware, clearFcmToken);

// Route Upload ảnh đại diện
router.post(
  '/upload-avatar', 
  authMiddleware, 
  avatarUploadHandler,
  uploadAvatar
);

module.exports = router;