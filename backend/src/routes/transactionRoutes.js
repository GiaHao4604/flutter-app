const express = require('express');
const router = express.Router();
const multer = require('multer');
const transactionController = require('../controllers/transactionController');
const { authMiddleware } = require('../middlewares/authMiddleware');

// Đọc ảnh xác minh nhận đồ vào RAM buffer rồi đẩy thẳng lên Cloudinary (lacky/proofs)
const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 8 * 1024 * 1024 },
});

router.use(authMiddleware);

// Gửi yêu cầu xin đồ
router.post('/request', transactionController.requestTransaction);

// Người cho xác nhận tặng
router.post('/:id/confirm', transactionController.confirmTransaction);

// Người cho hoặc Người nhận Hủy chốt tặng / Hủy yêu cầu
router.post('/:id/cancel', transactionController.cancelTransaction);

// Người nhận chụp ảnh xác nhận đã nhận đồ (RAM -> Cloudinary lacky/proofs)
router.post('/:id/complete', upload.single('proof_image'), transactionController.completeTransaction);

// Lấy danh sách giao dịch của tôi
router.get('/my-transactions', transactionController.getMyTransactions);

// Lấy giao dịch theo itemId
router.get('/item/:itemId', transactionController.getTransactionByItem);

// Lấy giao dịch gần nhất giữa tôi và đối tác (partner)
router.get('/partner/:partnerId', transactionController.getTransactionWithPartner);

// Lấy chi tiết 1 giao dịch
router.get('/:id', transactionController.getTransactionById);

module.exports = router;
