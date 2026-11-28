const fs = require('fs');
const path = require('path');

/**
 * Xóa file vật lý trên đĩa máy chủ một cách an toàn
 * @param {string} fileUrlOrPath - Đường dẫn tương đối (/uploads/...) hoặc URL đầy đủ
 */
function deleteDiskFile(fileUrlOrPath) {
  if (!fileUrlOrPath || typeof fileUrlOrPath !== 'string') return;

  try {
    // 1. Tách lấy phần đường dẫn sau /uploads/
    let relativePath = fileUrlOrPath;
    if (relativePath.includes('/uploads/')) {
      relativePath = relativePath.substring(relativePath.indexOf('/uploads/') + '/uploads/'.length);
    } else if (relativePath.startsWith('/uploads')) {
      relativePath = relativePath.replace('/uploads', '').replace(/^\//, '');
    }

    // Không xóa nếu là avatar mặc định hoặc rỗng
    if (!relativePath || relativePath.includes('default') || relativePath.includes('avatar-placeholder')) {
      return;
    }

    // 2. Tìm file trong thư mục backend/uploads/
    const uploadsBase = path.join(__dirname, '..', '..', 'uploads');
    const targetPath = path.join(uploadsBase, relativePath);

    // 3. Kiểm tra file có tồn tại trên đĩa không -> Xóa vĩnh viễn
    if (fs.existsSync(targetPath)) {
      fs.unlinkSync(targetPath);
      console.log(`[File Cleanup] Đã xóa file rác vĩnh viễn khỏi ổ đĩa: ${targetPath}`);
    }
  } catch (err) {
    console.warn('[File Cleanup Warning] Không thể xóa file:', err.message);
  }
}

module.exports = { deleteDiskFile };
