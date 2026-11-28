const multer = require('multer');
const path = require('path');

// Đọc ảnh chat/báo cáo vào RAM buffer rồi đẩy thẳng lên Cloudinary (lacky/chat, lacky/reports)
const storage = multer.memoryStorage();

const acceptedTypes = new Set([
  'image/jpeg',
  'image/jpg',
  'image/png',
  'image/webp',
  'image/heic',
  'application/octet-stream',
]);
const acceptedExts = new Set(['.jpg', '.jpeg', '.png', '.webp', '.heic']);

const fileFilter = (_req, file, cb) => {
  const mime = String(file.mimetype || '').toLowerCase();
  const ext = path.extname(String(file.originalname || '')).toLowerCase();
  cb(null, acceptedTypes.has(mime) || acceptedExts.has(ext));
};

module.exports = multer({
  storage,
  fileFilter,
  limits: { fileSize: 8 * 1024 * 1024 },
});
