const { GoogleGenerativeAI } = require('@google/generative-ai');

const genAI = new GoogleGenerativeAI(process.env.GEMINI_API_KEY || 'MISSING_API_KEY');

const EMBEDDING_MODELS = [
  'gemini-embedding-001',
  'text-embedding-004',
];

// Cache tạm các query vector thường gặp trong RAM (< 0.1ms cho query lặp lại)
const queryVectorCache = new Map();
const MAX_CACHE_SIZE = 300;

/**
 * Xây dựng đoạn văn bản giàu ngữ nghĩa từ thông tin món đồ để tạo Vector
 * @param {Object} item 
 * @returns {string}
 */
function buildItemEmbeddingText(item) {
  if (!item) return '';
  const parts = [];
  if (item.title) parts.push(`Món đồ: ${item.title}`);
  if (item.category) parts.push(`Danh mục: ${item.category}`);
  if (item.brand || item.model) parts.push(`Hãng model: ${[item.brand, item.model].filter(Boolean).join(' ')}`);
  if (item.condition_state) parts.push(`Tình trạng: ${item.condition_state}`);
  if (item.description) parts.push(`Chi tiết: ${item.description}`);
  if (item.location) parts.push(`Khu vực: ${item.location}`);
  return parts.join('. ').trim();
}

/**
 * Biến đoạn văn bản thành Vector bằng Google Gemini Embedding
 * @param {string} text - Đoạn văn bản cần embedding
 * @param {boolean} useCache - Có sử dụng cache RAM không (thường bật cho query người dùng tìm kiếm)
 * @returns {Promise<number[] | null>} Mảng số thực hoặc null nếu lỗi
 */
async function getEmbedding(text, useCache = false) {
  if (!text || typeof text !== 'string') return null;
  const cleanText = text.trim().slice(0, 2048);
  if (!cleanText) return null;

  const cacheKey = cleanText.toLowerCase();
  if (useCache && queryVectorCache.has(cacheKey)) {
    return queryVectorCache.get(cacheKey);
  }

  for (const modelName of EMBEDDING_MODELS) {
    try {
      const model = genAI.getGenerativeModel({ model: modelName });
      const result = await model.embedContent(cleanText);
      const vector = result.embedding?.values;

      if (Array.isArray(vector) && vector.length > 0) {
        if (useCache) {
          if (queryVectorCache.size >= MAX_CACHE_SIZE) {
            const firstKey = queryVectorCache.keys().next().value;
            queryVectorCache.delete(firstKey);
          }
          queryVectorCache.set(cacheKey, vector);
        }
        return vector;
      }
    } catch (error) {
      // Thử model tiếp theo trong danh sách nếu 404
    }
  }

  console.warn('[VectorHelper] Không thể tạo embedding cho đoạn text:', cleanText.slice(0, 50));
  return null;
}

/**
 * Tính toán độ tương đồng Cosine Similarity giữa 2 vector số
 * @param {number[]} vecA 
 * @param {number[]} vecB 
 * @returns {number} Điểm tương đồng từ -1.0 đến 1.0 (thường từ 0.0 đến 1.0 cho text)
 */
function cosineSimilarity(vecA, vecB) {
  if (!Array.isArray(vecA) || !Array.isArray(vecB) || vecA.length === 0 || vecB.length === 0) {
    return 0;
  }
  const len = Math.min(vecA.length, vecB.length);
  let dotProduct = 0;
  let normA = 0;
  let normB = 0;

  for (let i = 0; i < len; i++) {
    const a = vecA[i];
    const b = vecB[i];
    dotProduct += a * b;
    normA += a * a;
    normB += b * b;
  }

  if (normA === 0 || normB === 0) return 0;
  return dotProduct / (Math.sqrt(normA) * Math.sqrt(normB));
}

module.exports = {
  buildItemEmbeddingText,
  getEmbedding,
  cosineSimilarity,
};
