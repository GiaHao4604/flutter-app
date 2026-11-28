const fs = require('fs');
const { v2: cloudinary } = require('cloudinary');
const { deleteDiskFile } = require('./fileHelper');

function isCloudinaryConfigured() {
  const cloudName = (process.env.CLOUDINARY_CLOUD_NAME || '').trim();
  const apiKey = (process.env.CLOUDINARY_API_KEY || '').trim();
  const apiSecret = (process.env.CLOUDINARY_API_SECRET || '').trim();
  return Boolean(cloudName && apiKey && apiSecret);
}

function ensureConfigured() {
  if (!isCloudinaryConfigured()) return false;
  cloudinary.config({
    cloud_name: process.env.CLOUDINARY_CLOUD_NAME.trim(),
    api_key: process.env.CLOUDINARY_API_KEY.trim(),
    api_secret: process.env.CLOUDINARY_API_SECRET.trim(),
    secure: true,
  });
  return true;
}

/**
 * Chèn tham số tối ưu CDN (f_auto,q_auto) vào URL để Cloudinary tự nén WebP/AVIF lúc tải về
 */
function toOptimizedDeliveryUrl(secureUrl) {
  if (!secureUrl || typeof secureUrl !== 'string') return secureUrl;
  if (secureUrl.includes('/upload/f_auto,q_auto/')) return secureUrl;
  return secureUrl.replace('/upload/', '/upload/f_auto,q_auto/');
}

/**
 * Cấp chữ ký bảo mật SHA-1 cho kiến trúc Direct-to-Cloud Signed Upload:
 * Client (Flutter) dùng chữ ký này đẩy ảnh THẲNG lên Cloudinary mà KHÔNG đi qua Backend và KHÔNG lộ API_SECRET.
 */
function generateUploadSignature(folder = 'lacky/items') {
  if (!ensureConfigured()) return null;

  const timestamp = Math.round(Date.now() / 1000);
  const allowed_formats = 'jpg,jpeg,png,webp';
  const paramsToSign = { timestamp, folder, allowed_formats };
  const signature = cloudinary.utils.api_sign_request(
    paramsToSign,
    process.env.CLOUDINARY_API_SECRET.trim()
  );

  return {
    cloud_name: process.env.CLOUDINARY_CLOUD_NAME.trim(),
    api_key: process.env.CLOUDINARY_API_KEY.trim(),
    timestamp,
    folder,
    allowed_formats,
    signature,
  };
}

/**
 * Xác thực URL ảnh gửi lên từ Client đúng là thuộc tài khoản Cloudinary của hệ thống (chống chèn link lạ)
 */
function isValidOwnCloudinaryUrl(rawUrl) {
  if (!rawUrl || typeof rawUrl !== 'string') return false;
  const trimmed = rawUrl.trim();
  const cloudName = (process.env.CLOUDINARY_CLOUD_NAME || '').trim();
  if (!cloudName) return false;
  return trimmed.startsWith(`https://res.cloudinary.com/${cloudName}/image/upload/`);
}

/**
 * Đẩy Buffer ảnh trực tiếp từ RAM lên Cloudinary (KHÔNG ghi file tạm ra ổ cứng)
 */
async function uploadImageBuffer(buffer, folder = 'lacky/items') {
  if (!buffer || !Buffer.isBuffer(buffer) || buffer.length === 0) return null;
  if (!ensureConfigured()) return null;

  return new Promise((resolve) => {
    const startTs = Date.now();
    const uploadStream = cloudinary.uploader.upload_stream(
      {
        folder,
        resource_type: 'image',
      },
      (err, result) => {
        if (err || !result || !result.secure_url) {
          console.warn(`[Cloudinary Buffer Upload Warning (${folder})]:`, err?.message || err);
          return resolve(null);
        }
        const optimizedUrl = toOptimizedDeliveryUrl(result.secure_url);
        console.log(`[Cloudinary] Uploaded buffer (${folder}) in ${Date.now() - startTs}ms -> ${optimizedUrl}`);
        return resolve(optimizedUrl);
      }
    );
    uploadStream.end(buffer);
  });
}

/**
 * Fallback upload từ file trên ổ đĩa (nếu cần)
 */
async function uploadImageFile(localFilePath, folder = 'lacky/items') {
  if (!localFilePath || !fs.existsSync(localFilePath)) return null;
  if (!ensureConfigured()) return null;

  try {
    const startTs = Date.now();
    const result = await cloudinary.uploader.upload(localFilePath, {
      folder,
      resource_type: 'image',
    });

    if (result && result.secure_url) {
      const optimizedUrl = toOptimizedDeliveryUrl(result.secure_url);
      console.log(`[Cloudinary] Fallback uploaded in ${Date.now() - startTs}ms -> ${optimizedUrl}`);
      try {
        if (fs.existsSync(localFilePath)) fs.unlinkSync(localFilePath);
      } catch (_) {}
      return optimizedUrl;
    }
    return null;
  } catch (err) {
    console.warn('[Cloudinary Upload Warning - Keep local disk]:', err.message || err);
    return null;
  }
}

/**
 * Trích xuất public_id từ URL Cloudinary (hỗ trợ cả URL có f_auto,q_auto và v123456789)
 */
function extractCloudinaryPublicId(url) {
  if (!url || typeof url !== 'string' || !url.includes('res.cloudinary.com')) return null;
  try {
    const cleanUrl = url.split('?')[0];
    const uploadIdx = cleanUrl.indexOf('/upload/');
    if (uploadIdx === -1) return null;
    const afterUpload = cleanUrl.substring(uploadIdx + '/upload/'.length);
    const parts = afterUpload.split('/');
    const filtered = parts.filter((seg, idx) => {
      if (/^v\d+$/.test(seg)) return false;
      if (idx === 0 && (seg.includes(',') || /^(f|q|w|h|c)_/.test(seg))) return false;
      return true;
    });
    const joined = filtered.join('/');
    return joined.replace(/\.[^/.]+$/, '');
  } catch (_) {
    return null;
  }
}

/**
 * Xóa ảnh trên Cloudinary (nếu là link Cloud) hoặc trên ổ đĩa local (nếu là ảnh cũ /uploads/...)
 */
async function deleteCloudOrDiskFile(fileUrlOrPath) {
  if (!fileUrlOrPath || typeof fileUrlOrPath !== 'string') return;

  if (fileUrlOrPath.includes('res.cloudinary.com')) {
    if (!ensureConfigured()) return;
    const publicId = extractCloudinaryPublicId(fileUrlOrPath);
    if (!publicId) return;
    try {
      const res = await cloudinary.uploader.destroy(publicId, { resource_type: 'image' });
      console.log(`[Cloudinary] Deleted public_id="${publicId}" ->`, res?.result || 'done');
    } catch (err) {
      console.warn('[Cloudinary Delete Warning]:', err.message || err);
    }
    return;
  }

  deleteDiskFile(fileUrlOrPath);
}

module.exports = {
  isCloudinaryConfigured,
  generateUploadSignature,
  isValidOwnCloudinaryUrl,
  toOptimizedDeliveryUrl,
  uploadImageBuffer,
  uploadImageFile,
  deleteCloudOrDiskFile,
};
