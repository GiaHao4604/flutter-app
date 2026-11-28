const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '..', '.env') });
const { pool } = require('../src/config/db');
const { getEmbedding, buildItemEmbeddingText } = require('../src/utils/vectorHelper');

async function main() {
  console.log('\n======================================================');
  console.log('   BẮT ĐẦU NẠP VECTOR EMBEDDING CHO KHO ĐỒ HIỆN TẠI   ');
  console.log('======================================================\n');

  try {
    await pool.query('ALTER TABLE items ADD COLUMN embedding JSON DEFAULT NULL');
    console.log('✅ Đã đảm bảo cột `embedding` tồn tại trong bảng `items`.');
  } catch (e) {
    // Cột đã tồn tại
  }

  const [items] = await pool.query(
    'SELECT id, title, category, description, brand, model, condition_state, location, embedding FROM items'
  );

  console.log(`🔍 Tổng số món đồ trong database: ${items.length}`);

  let updatedCount = 0;
  let skippedCount = 0;

  for (const item of items) {
    let hasEmbedding = false;
    if (item.embedding) {
      try {
        const parsed = typeof item.embedding === 'string' ? JSON.parse(item.embedding) : item.embedding;
        if (Array.isArray(parsed) && parsed.length > 0) {
          hasEmbedding = true;
        }
      } catch (_) {}
    }

    if (hasEmbedding) {
      console.log(`⏩ [Món #${item.id}] "${item.title}" đã có Vector (${typeof item.embedding === 'string' ? JSON.parse(item.embedding).length : item.embedding.length} chiều). Bỏ qua.`);
      skippedCount++;
      continue;
    }

    const textToEmbed = buildItemEmbeddingText(item);
    console.log(`\n⏳ [Món #${item.id}] Đang tính Vector cho "${item.title}"...`);
    console.log(`   Văn bản ngữ nghĩa: "${textToEmbed}"`);

    const t0 = Date.now();
    const vector = await getEmbedding(textToEmbed);

    if (vector && Array.isArray(vector)) {
      await pool.query('UPDATE items SET embedding = ? WHERE id = ?', [JSON.stringify(vector), item.id]);
      console.log(`   ✅ Đã lưu Vector (${vector.length} chiều) vào database sau ${Date.now() - t0}ms!`);
      updatedCount++;
    } else {
      console.warn(`   ⚠️ Không thể tạo vector cho món #${item.id}`);
    }

    // Nghỉ nhẹ 150ms để không vượt rate limit
    await new Promise(r => setTimeout(r, 150));
  }

  console.log('\n======================================================');
  console.log(`🎉 HOÀN TẤT! Đã tạo vector cho ${updatedCount} món đồ mới, bỏ qua ${skippedCount} món đã có.`);
  console.log('======================================================\n');

  await pool.end();
}

main().catch((err) => {
  console.error('Lỗi khi chạy backfill:', err);
  process.exit(1);
});
