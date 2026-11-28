const express = require('express');
const router = express.Router();
const multer = require('multer');
const itemController = require('../controllers/itemController');
const { authMiddleware } = require('../middlewares/authMiddleware');

// Toàn bộ module Bài đăng dùng RAM buffer (không ghi file tạm ra ổ đĩa uploads/)
const memoryUpload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 10 * 1024 * 1024 },
});

// API lấy Bảng tin đồ cũ
router.get('/', itemController.getItems);

// API tìm kiếm bằng AI (Hiểu hoàn cảnh & đọc trực tiếp kho đồ)
router.post('/ai-search', itemController.aiSearch);

// API tìm kiếm đồ tương tự bằng Hình ảnh (Visual AI Search - RAM buffer)
router.post('/ai-search-image', memoryUpload.single('image'), itemController.aiSearchByImage);

// API nhận diện món đồ & kiểm định chất lượng ảnh bằng AI (RAM buffer - không ghi file tạm ra đĩa)
router.post(
  '/ai-classify',
  memoryUpload.fields([
    { name: 'image', maxCount: 1 },
    { name: 'detail_image', maxCount: 1 }
  ]),
  itemController.aiClassify
);

// API lấy chữ ký bảo mật Direct-to-Cloud Signed Upload (Flutter đẩy ảnh thẳng lên Cloudinary, không qua Backend)
router.get('/upload-signature', authMiddleware, itemController.getUploadSignature);

// API đăng bài đồ cũ (Chuẩn Direct-to-Cloud JSON URL; fallback RAM buffer -> Cloudinary nếu cần)
router.post(
  '/',
  authMiddleware,
  memoryUpload.fields([
    { name: 'image', maxCount: 1 },
    { name: 'detail_image', maxCount: 1 }
  ]),
  itemController.createItem
);

// API lấy danh sách đồ do tôi đăng
router.get('/my-items', authMiddleware, itemController.getMyItems);

// API chỉnh sửa thông tin món đồ (KHÔNG cho phép sửa ảnh)
router.put('/:id', authMiddleware, itemController.updateItem);

// API xóa bài đăng đồ cũ (tự động xóa luôn ảnh trên Cloudinary)
router.delete('/:id', authMiddleware, itemController.deleteItem);

// API báo cáo bài đăng vi phạm (hỗ trợ upload ảnh minh chứng vào RAM buffer)
router.post('/:id/report', authMiddleware, memoryUpload.single('image'), itemController.reportItem);

module.exports = router;
