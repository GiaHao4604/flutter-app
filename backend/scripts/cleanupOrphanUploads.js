/**
 * Script dọn dẹp an toàn các file ảnh rác (mồ côi) trong backend/uploads/
 * Cách chạy:
 *   1. Xem thử (không xóa): node scripts/cleanupOrphanUploads.js
 *   2. Xóa thật:           node scripts/cleanupOrphanUploads.js --delete
 */
const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '..', '.env') });
const fs = require('fs');
const { pool } = require('../src/config/db');

const shouldDelete = process.argv.includes('--delete');

async function safeQuery(sql) {
  try {
    const [rows] = await pool.query(sql);
    return rows;
  } catch (_) {
    return [];
  }
}

async function main() {
  const referenced = new Set();
  const addRef = (raw) => {
    if (!raw || typeof raw !== 'string') return;
    const match = raw.match(/\/uploads\/([^?#]+)/i);
    if (match) {
      referenced.add(match[1].replace(/\\/g, '/').toLowerCase());
    }
  };

  // Quét toàn bộ bảng có chứa đường dẫn ảnh trong MySQL
  (await safeQuery('SELECT image_url, detail_image_url FROM items')).forEach(r => {
    addRef(r.image_url);
    addRef(r.detail_image_url);
  });
  (await safeQuery('SELECT avatar_url FROM users')).forEach(r => addRef(r.avatar_url));
  (await safeQuery('SELECT proof_image_url FROM transactions')).forEach(r => addRef(r.proof_image_url));
  (await safeQuery('SELECT evidence_image_url FROM post_reports')).forEach(r => addRef(r.evidence_image_url));
  (await safeQuery('SELECT image_url, content FROM messages')).forEach(r => {
    addRef(r.image_url);
    addRef(r.content);
  });
  (await safeQuery('SELECT image_url FROM posts')).forEach(r => addRef(r.image_url));
  (await safeQuery('SELECT image_url FROM calendar')).forEach(r => addRef(r.image_url));

  const uploadsDir = path.join(__dirname, '..', 'uploads');
  let totalFiles = 0;
  let keptFiles = 0;
  let orphanFiles = [];
  let orphanBytes = 0;

  function scanDir(dir, prefix = '') {
    if (!fs.existsSync(dir)) return;
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const fullPath = path.join(dir, entry.name);
      const relPath = (prefix ? `${prefix}/${entry.name}` : entry.name).replace(/\\/g, '/');
      if (entry.isDirectory()) {
        scanDir(fullPath, relPath);
      } else if (entry.isFile()) {
        totalFiles++;
        const lower = relPath.toLowerCase();
        if (referenced.has(lower) || lower.includes('default') || lower.includes('placeholder')) {
          keptFiles++;
        } else {
          const size = fs.statSync(fullPath).size;
          orphanFiles.push({ fullPath, relPath, size });
          orphanBytes += size;
        }
      }
    }
  }

  scanDir(uploadsDir);

  console.log(`\n📊 Tổng số file trong backend/uploads: ${totalFiles}`);
  console.log(`✅ Đang được sử dụng trong MySQL (giữ lại): ${keptFiles}`);
  console.log(`🗑️ File rác mồ côi (không còn trong SQL): ${orphanFiles.length} file (${(orphanBytes / 1048576).toFixed(2)} MB)`);

  if (shouldDelete) {
    let deletedCount = 0;
    for (const file of orphanFiles) {
      try {
        fs.unlinkSync(file.fullPath);
        deletedCount++;
      } catch (err) {
        console.warn(`Không thể xóa ${file.relPath}:`, err.message);
      }
    }
    console.log(`\n✨ Đã xóa vĩnh viễn ${deletedCount} file rác mồ côi! Giải phóng ${(orphanBytes / 1048576).toFixed(2)} MB.`);
  } else {
    console.log('\n💡 Chế độ xem trước (chưa xóa gì). Để xóa thật, chạy lệnh:');
    console.log('   node scripts/cleanupOrphanUploads.js --delete');
  }

  await pool.end();
}

main().catch((err) => {
  console.error('Lỗi khi chạy script dọn dẹp:', err);
  process.exit(1);
});
