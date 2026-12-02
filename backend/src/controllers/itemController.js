const { pool } = require('../config/db');
const { GoogleGenerativeAI } = require('@google/generative-ai');
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const { deleteDiskFile } = require('../utils/fileHelper');
const {
  buildItemEmbeddingText,
  getEmbedding,
  cosineSimilarity,
} = require('../utils/vectorHelper');
const {
  generateUploadSignature,
  isValidOwnCloudinaryUrl,
  toOptimizedDeliveryUrl,
  uploadImageBuffer,
  uploadImageFile,
  deleteCloudOrDiskFile,
} = require('../utils/cloudinaryHelper');

// Khởi tạo Gemini AI bằng API Key trong file .env
const genAI = new GoogleGenerativeAI(process.env.GEMINI_API_KEY || 'MISSING_API_KEY');

// Khôi phục đúng danh sách model Gemini hoạt động ổn định trên API Key hiện tại
const CANDIDATE_MODELS = [
  'gemini-3.1-flash-lite',
  'gemini-flash-lite-latest',
  'gemini-3.8-flash',
  'gemini-3.5-flash-lite',
  'gemini-flash-latest'
];

// Ghi nhớ model chạy nhanh/ổn định gần nhất & tạm bỏ qua model lỗi (404/429) trong 5 phút
let preferredModelName = CANDIDATE_MODELS[0];
const failedModelCooldown = new Map(); // modelName -> expiresAt (ms)
const MODEL_COOLDOWN_MS = 5 * 60 * 1000;

function getOrderedCandidateModels() {
  const now = Date.now();
  const active = [];
  const cooling = [];
  const ordered = [
    preferredModelName,
    ...CANDIDATE_MODELS.filter(m => m !== preferredModelName),
  ];
  for (const m of ordered) {
    const exp = failedModelCooldown.get(m);
    if (exp && exp > now) {
      cooling.push(m);
    } else {
      if (exp) failedModelCooldown.delete(m);
      active.push(m);
    }
  }
  return active.length > 0 ? active : cooling;
}

function markModelSuccess(modelName) {
  preferredModelName = modelName;
  failedModelCooldown.delete(modelName);
}

function markModelFailure(modelName, errMessage = '') {
  const msg = String(errMessage || '').toLowerCase();
  if (msg.includes('404') || msg.includes('not found') || msg.includes('429') || msg.includes('quota')) {
    failedModelCooldown.set(modelName, Date.now() + MODEL_COOLDOWN_MS);
  }
}

// Cache kết quả tìm kiếm AI trong RAM (TTL 2 phút, tự đổi key theo phiên bản kho đồ nên không bao giờ trả dữ liệu cũ)
const aiSearchCache = new Map(); // key -> { data, expiresAt }
const AI_SEARCH_CACHE_TTL_MS = 2 * 60 * 1000;
const AI_SEARCH_CACHE_MAX_ENTRIES = 100;

// Gom các request AI giống nhau đang chạy cùng lúc (In-Flight Deduplication) để 100 người tìm trùng chỉ gọi Gemini 1 lần
const inFlightAiRequests = new Map(); // cacheKey -> Promise<payload>

// Cache danh sách kho đồ đang mở tặng trong RAM (TTL 10 giây + gom query DB trùng lúc 100 người tìm cùng giây)
let availableItemsCache = null; // { items, expiresAt }
let availableItemsInFlight = null;
const AVAILABLE_ITEMS_CACHE_TTL_MS = 10 * 1000;

function invalidateAvailableItemsCache() {
  availableItemsCache = null;
}

async function getAvailableItemsCached() {
  const now = Date.now();
  if (availableItemsCache && availableItemsCache.expiresAt > now) {
    return availableItemsCache.items;
  }
  if (availableItemsInFlight) {
    return availableItemsInFlight;
  }
  availableItemsInFlight = pool
    .query(`
      SELECT items.*, users.name as user_name, users.avatar_url
      FROM items
      JOIN users ON items.user_id = users.id
      WHERE items.status = 'available'
      ORDER BY items.created_at DESC
    `)
    .then(([rows]) => {
      availableItemsCache = {
        items: rows,
        expiresAt: Date.now() + AVAILABLE_ITEMS_CACHE_TTL_MS,
      };
      return rows;
    })
    .finally(() => {
      availableItemsInFlight = null;
    });
  return availableItemsInFlight;
}

exports.invalidateAvailableItemsCache = invalidateAvailableItemsCache;

function getCatalogSignature(allItems) {
  if (!allItems || allItems.length === 0) return '0:0';
  let latestTs = 0;
  let idSum = 0;
  for (const item of allItems) {
    idSum += Number(item.id) || 0;
    const t = new Date(item.updated_at || item.created_at || 0).getTime() || 0;
    if (t > latestTs) latestTs = t;
  }
  return `${allItems.length}:${idSum}:${latestTs}`;
}

function getCachedAiSearch(cacheKey) {
  const entry = aiSearchCache.get(cacheKey);
  if (!entry) return null;
  if (Date.now() > entry.expiresAt) {
    aiSearchCache.delete(cacheKey);
    return null;
  }
  return entry.data;
}

function setCachedAiSearch(cacheKey, payload) {
  if (aiSearchCache.size >= AI_SEARCH_CACHE_MAX_ENTRIES) {
    const oldestKey = aiSearchCache.keys().next().value;
    if (oldestKey) aiSearchCache.delete(oldestKey);
  }
  aiSearchCache.set(cacheKey, {
    data: payload,
    expiresAt: Date.now() + AI_SEARCH_CACHE_TTL_MS,
  });
}

function getSameCategorySuggestions(allItems, targetCategory, excludeItems = [], limit = 10) {
  const cat = String(targetCategory || '').trim().toLowerCase();
  if (!cat || cat === 'tất cả') return [];
  const excludedIds = new Set((excludeItems || []).map(i => Number(i.id)));
  return allItems
    .filter(item => !excludedIds.has(Number(item.id)) && String(item.category || '').trim().toLowerCase() === cat)
    .slice(0, limit);
}

// Tạo danh sách kho đồ gọn nhẹ gửi cho AI (lược trường rỗng để giảm ~50% input tokens nhưng vẫn giữ đủ thông tin phân biệt kiểu dáng)
function buildCompactCatalog(allItems, maxDescLen = 110) {
  return allItems.slice(0, 60).map(item => {
    const entry = {
      id: item.id,
      t: item.title || '',
      c: item.category || '',
    };
    if (item.brand) entry.b = item.brand;
    if (item.model) entry.m = item.model;
    if (item.ai_estimated_value) entry.v = item.ai_estimated_value;
    if (item.location) entry.l = item.location;
    if (item.description) entry.d = item.description.slice(0, maxDescLen);
    return entry;
  });
}

// Helper chuyển Buffer ảnh trong RAM thành định dạng cho Gemini với MIME type chuẩn xác từ magic bytes
function bufferToGenerativePart(buffer, mimeType, fileNameHint = '') {
  let resolvedMime = '';

  // Đọc magic bytes thật của file để tránh lệch đuôi file khi Android nén ảnh PNG/WebP thành JPEG
  if (buffer && buffer.length >= 12) {
    if (buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff) {
      resolvedMime = 'image/jpeg';
    } else if (
      buffer[0] === 0x89 &&
      buffer[1] === 0x50 &&
      buffer[2] === 0x4e &&
      buffer[3] === 0x47
    ) {
      resolvedMime = 'image/png';
    } else if (
      buffer.toString('ascii', 0, 4) === 'RIFF' &&
      buffer.toString('ascii', 8, 12) === 'WEBP'
    ) {
      resolvedMime = 'image/webp';
    } else if (buffer.toString('ascii', 0, 4) === 'GIF8') {
      resolvedMime = 'image/gif';
    }
  }

  if (!resolvedMime) {
    resolvedMime = mimeType;
    if (!resolvedMime || resolvedMime === 'application/octet-stream' || !resolvedMime.startsWith('image/')) {
      const ext = path.extname(fileNameHint || '').toLowerCase();
      if (ext === '.png') resolvedMime = 'image/png';
      else if (ext === '.webp') resolvedMime = 'image/webp';
      else if (ext === '.heic') resolvedMime = 'image/heic';
      else resolvedMime = 'image/jpeg';
    }
  }

  return {
    inlineData: {
      data: buffer.toString('base64'),
      mimeType: resolvedMime
    },
  };
}

// Helper function chuyển đổi file ảnh trên ổ đĩa thành định dạng cho Gemini
function fileToGenerativePart(filePath, mimeType) {
  const buffer = fs.readFileSync(filePath);
  return bufferToGenerativePart(buffer, mimeType, filePath);
}

// Helper: Tự động dọn dẹp vĩnh viễn các bài viết trong thùng rác quá 3 ngày (72h)
async function purgeExpiredTrash() {
  try {
    const [trashItems] = await pool.query(`
      SELECT id, image_url, detail_image_url 
      FROM items 
      WHERE status = 'deleted' AND updated_at < DATE_SUB(NOW(), INTERVAL 3 DAY)
    `);

    if (trashItems.length > 0) {
      for (const item of trashItems) {
        if (item.image_url) await deleteCloudOrDiskFile(item.image_url);
        if (item.detail_image_url) await deleteCloudOrDiskFile(item.detail_image_url);
        await pool.query('DELETE FROM items WHERE id = ?', [item.id]);
        console.log(`[Trash Auto-Purge] Đã dọn dẹp vĩnh viễn bài đăng ID ${item.id} và file ảnh sau 3 ngày.`);
      }
    }
  } catch (err) {
    console.warn('[Trash Auto-Purge Warning]', err.message);
  }
}

// Chạy dọn dẹp mỗi 6 tiếng một lần
setInterval(purgeExpiredTrash, 6 * 60 * 60 * 1000);

// Lấy danh sách đồ cũ (Bảng tin)
exports.getItems = async (req, res) => {
  try {
    // 1. Dọn dẹp thùng rác 3 ngày
    purgeExpiredTrash();

    // Chỉ hiển thị các món đồ đang mở (available); món đã duyệt (pending) hoặc hoàn thành (completed) sẽ ẩn
    const [items] = await pool.query(`
      SELECT items.*, users.name as user_name, users.avatar_url 
      FROM items 
      JOIN users ON items.user_id = users.id 
      WHERE items.status = 'available'
      ORDER BY items.created_at DESC
    `);
    res.json({ success: true, data: items });
  } catch (error) {
    console.error('[getItems Error]', error);
    res.status(500).json({ success: false, message: 'Lỗi server khi lấy bảng tin' });
  }
};

// Helper function trích xuất JSON an toàn từ text phản hồi của AI
function extractJsonFromText(rawText) {
  if (!rawText) return null;
  const cleaned = rawText.trim();
  const match = cleaned.match(/\{[\s\S]*\}/);
  if (match) {
    try {
      return JSON.parse(match[0]);
    } catch (e) {
      console.warn('[extractJsonFromText JSON Parse Error]:', e.message);
    }
  }
  return null;
}

// Helper function kiểm tra chéo và chuẩn hóa danh mục với tên sản phẩm
function sanitizeCategory(identifiedProduct, suggestedCategory) {
  const p = (identifiedProduct || '').toLowerCase();
  
  // 1. Điện tử & Đồ công nghệ
  if (/\b(laptop|máy tính|pc|chuột|bàn phím|điện thoại|smartphone|iphone|samsung|tai nghe|headphone|earphone|loa|speaker|màn hình|monitor|macbook|sạc|cáp sạc|pin dự phòng|ipad|tablet|camera|máy ảnh|usb|ổ cứng|linh kiện)\b/i.test(p)) {
    return 'Điện tử';
  }
  
  // 2. Thời trang & Phụ kiện
  if (/\b(áo|quần|váy|đầm|giày|dép|sandal|túi xách|balo|nón|mũ|thắt lưng|dây nịt|khăn quàng|đồng hồ|kính mắt|khoác|jacket|hoodie|jean|sơ mi|t-shirt)\b/i.test(p)) {
    return 'Thời trang';
  }
  
  // 3. Nội thất & Bàn ghế
  if (/\b(bàn|ghế|tủ|giường|kệ sách|kệ để đồ|sofa|salon|đôn|gương soi|nệm|đệm)\b/i.test(p)) {
    return 'Nội thất';
  }
  
  // 4. Gia dụng & Thiết bị nhà bếp
  if (/\b(quạt|nồi cơm|bếp|ấm nước|bình đun|máy sấy|lò vi sóng|bàn là|bàn ủi|chổi|chảo|nồi|bát đĩa|ly cốc|dao thớt)\b/i.test(p)) {
    return 'Gia dụng';
  }
  
  // 5. Sách & Học tập
  if (/\b(sách|truyện|giáo trình|vở|tập|bút|cặp sách|từ điển|tài liệu|thước|hộp bút)\b/i.test(p)) {
    return 'Sách & Học tập';
  }
  
  // 6. Đồ chơi & Mẹ bé
  if (/\b(đồ chơi|búp bê|lego|xe đẩy|nôi|cũi|xe tập đi|bình sữa|tã|bỉm)\b/i.test(p)) {
    return 'Đồ chơi & Mẹ bé';
  }

  const validCategories = [
    'Thời trang',
    'Điện tử',
    'Gia dụng',
    'Sách & Học tập',
    'Nội thất',
    'Đồ chơi & Mẹ bé',
    'Khác'
  ];

  if (suggestedCategory && validCategories.includes(suggestedCategory)) {
    return suggestedCategory;
  }
  return 'Khác';
}

// Hàm dọn dẹp mô tả: Loại bỏ nội dung phần mềm/ứng dụng trên màn hình nếu AI vô tình đọc phải
function cleanDescriptionText(rawDesc) {
  if (!rawDesc || typeof rawDesc !== 'string') return '';
  let cleaned = rawDesc.trim();

  const patternsToRemove = [
    /(?:đang\s+)?(?:mở|chạy|hiển thị)\s+(?:phần mềm|ứng dụng|trình duyệt|tab|cửa sổ|file|tập tin|mã nguồn|code|visual\s*studio(?:\s*code)?|vscode|chrome|zalo|facebook|youtube|word|excel|game)[^,.;\n]*/gi,
    /(?:màn hình\s+)?(?:đang\s+)?(?:hiển thị|mở|bật)\s+(?:giao diện|dự án|project|visual\s*studio|vscode|code|trang web)[^,.;\n]*/gi,
    /(?:có\s+)?(?:nhiều|các)\s+tab\s+(?:code|trình duyệt|web|ứng dụng)[^,.;\n]*/gi
  ];

  for (const pattern of patternsToRemove) {
    cleaned = cleaned.replace(pattern, '');
  }

  cleaned = cleaned
    .replace(/\s*,\s*,+/g, ',')
    .replace(/\s*;\s*;/g, ';')
    .replace(/,\s*\./g, '.')
    .replace(/\s*,\s*$/g, '')
    .replace(/\s{2,}/g, ' ')
    .trim();

  if (cleaned.length > 0) {
    cleaned = cleaned.charAt(0).toUpperCase() + cleaned.slice(1);
  }

  return cleaned;
}

// 1. API Nhận diện & Kiểm định chất lượng ảnh (Tự động điền Form Đăng bài & Ước tính giá trị)
exports.aiClassify = async (req, res) => {
  const primaryFile = req.files?.image ? req.files.image[0] : (req.file || null);
  const detailFile = req.files?.detail_image ? req.files.detail_image[0] : null;

  if (!primaryFile) {
    return res.status(400).json({ success: false, message: 'Vui lòng tải lên ảnh chụp món đồ' });
  }

  try {
    let classificationResult = null;

    for (const modelName of CANDIDATE_MODELS) {
      try {
        console.log(`[aiClassify] Đang nhận diện & thẩm định ảnh bằng model ${modelName}...`);
        const model = genAI.getGenerativeModel({ model: modelName });

        const prompt = `
          Bạn là chuyên gia thẩm định thị giác AI cho nền tảng cho tặng LắcKy.
          Hãy quan sát thật kỹ (các) hình ảnh được đính kèm và nhận diện ĐÚNG đồ vật trung tâm trong ảnh (ví dụ: Laptop, Chuột máy tính, Bàn phím, Điện thoại, Quạt, Nồi cơm, Bàn ghế, Quần áo, Sách...).
          TUYỆT ĐỐI KHÔNG ĐƯỢC BỊA ĐẶT đồ vật không có trong ảnh.

          QUY TẮC THẨM ĐỊNH:
          1. Chỉ báo {"error": "INVALID_IMAGE"} khi ảnh hoàn toàn tối đen 100%, bị che kín ống kính hoặc chỉ chụp mặt tường/sàn nhà trống trơn không có bất kỳ đồ vật nào.
          2. Khi có đồ vật, hãy nhận diện thật chính xác và CHỦ ĐỘNG SOI KỸ LOGO / TEM MÁC / CHỮ IN trên cả ảnh toàn thân và ảnh chi tiết để đọc tên thương hiệu:
             - "identified_product": Tên chính xác của đồ vật KÈM THƯƠNG HIỆU nếu nhận diện được (Ví dụ: "Laptop Lenovo ThinkPad", "Chuột không dây Logitech", "Quạt đứng Senko", "Điện thoại Samsung Galaxy", "Nồi cơm điện Sharp", "Áo khoác Nike"...).
             - "brand": Tên thương hiệu chuẩn (viết hoa chữ cái đầu, ví dụ: "Logitech", "Dell", "HP", "Lenovo", "Asus", "Apple", "Samsung", "Xiaomi", "Senko", "Toshiba", "Lock&Lock", "Nike", "Adidas"...). Soi kỹ logo/chữ dập nổi/tem nhãn/kiểu dáng đặc trưng; chỉ để "" nếu thực sự là đồ không nhãn hiệu hoặc không thể nhận biết.
             - "model": Mã model/dòng sản phẩm nếu đọc được từ tem mác hoặc nhận diện chắc chắn (hoặc "").
             - "suggested_category": Chọn 1 trong 7 danh mục: ["Thời trang", "Điện tử", "Gia dụng", "Sách & Học tập", "Nội thất", "Đồ chơi & Mẹ bé", "Khác"].
             - "description": Mô tả siêu ngắn gọn, trung thực (1-2 câu, dưới 35 từ) TUÂN THỦ CÔNG THỨC 3 VẾ:
                 + VẾ 1 (Tên & Màu sắc): Loại đồ vật + màu sắc/chất liệu chính.
                 + VẾ 2 (Chi tiết ngoại quan, hao mòn & nguyên nhân thực tế):
                     * Chuột/Bàn phím: phím mờ nhẹ do gõ nhiều, bề mặt bóng nhẹ do ma sát ngón tay, khe phím bám bụi qua thời gian sử dụng, đèn LED bàn phím/nút nguồn sáng đều...
                     * Quạt/Gia dụng: cánh và lồng quạt bám bụi do để lâu, lồng sắt gỉ sét nhẹ theo thời gian, các nút bấm và dây cắm nguyên vẹn...
                     * Điện thoại/Laptop: màn hình hiển thị sáng đẹp HOẶC phát hiện sọc màn hình (sọc xanh, sọc hồng, sọc trắng), chảy mực góc, nứt kính, viền xước dăm...
                     * Quần áo/Nội thất: cổ áo ngả màu nhẹ do giặt nhiều, mặt bàn có vết ố nước...
                 + VẾ 3 (Đánh giá tổng thể): Kết luận ngắn "Tổng thể còn rất tốt / khá / trung bình, hoạt động ổn định / cần lau chùi / cần sửa nhẹ."
                 + ĐIỀU CẤM KỴ: TUYỆT ĐỐI KHÔNG đọc hay mô tả nội dung hiển thị trên màn hình (không nhắc tên app, IDE, Visual Studio, Chrome, Zalo, YouTube, file code, video...).
             - "condition_state": Đánh giá công tâm, đa dạng theo đúng thực tế ảnh chụp (KHÔNG tự mặc định "Có trầy xước" cho mọi đồ cũ), chọn ĐÚNG 1 trong 6 mức sau:
                 + "Mới 100%": Đồ mới tinh, còn nguyên hộp/tem mác, chưa qua sử dụng.
                 + "Như mới (95%)": Đã bóc/dùng rất ít, bề mặt sạch đẹp gần như mới.
                 + "Còn rất tốt": Đã qua sử dụng nhưng còn nguyên vẹn, sạch sẽ, thẩm mỹ đẹp, hao mòn rất ít.
                 + "Khá tốt (Đã dùng)": Có dấu hiệu cũ nhẹ tự nhiên theo thời gian (sách hơi quăn mép/ngả màu nhẹ, quần áo hơi nhăn/bạc nhẹ, bụi nhẹ có thể lau chùi), vẫn dùng tốt bình thường.
                 + "Có trầy xước": CHỈ chọn khi thấy rõ vết trầy xước, xước dăm nhiều, cấn móp hoặc bong tróc sơn trên bề mặt cứng (đồ điện tử, nhựa, kim loại, gỗ). KHÔNG dùng nhãn này cho sách giấy hoặc quần áo.
                 + "Cần sửa nhẹ": Màn hình bị sọc, nứt kính, chảy mực, mất nút bấm, rách nặng, gãy mẻ chi tiết hoặc cần sửa chữa.
             - "estimated_value": Con số VNĐ nguyên dương ước tính giá trị đồ cũ thanh lý hợp lý (nếu có bám bụi/ố nhẹ/bóng bề mặt thì trừ hao 15%-30%; nếu bị sọc màn hình/chảy mực/nứt kính thì tự động trừ 60%-80% chỉ tính giá trị linh kiện).
             - "pricing_basis": 1 câu cực ngắn giải thích lý do định giá (ví dụ: "Thiết bị hoạt động tốt, phím có đèn LED" hoặc "Điện thoại bị sọc màn hình, định giá theo linh kiện").
             - "confidence": "HIGH" hoặc "MEDIUM".

          BẮT BUỘC TRẢ VỀ DUY NHẤT MỘT KHỐI JSON:
          {
            "identified_product": "<Tên chính xác>",
            "brand": "<Thương hiệu>",
            "model": "<Model>",
            "suggested_category": "<Danh mục>",
            "description": "<Mô tả ngắn 3 vế>",
            "condition_state": "<Tình trạng>",
            "estimated_value": <Số nguyên VNĐ>,
            "pricing_basis": "<Cơ sở định giá>",
            "confidence": "HIGH"
          }
        `;

        const primaryPart = primaryFile.buffer
          ? bufferToGenerativePart(primaryFile.buffer, primaryFile.mimetype, primaryFile.originalname)
          : fileToGenerativePart(primaryFile.path, primaryFile.mimetype);
        const detailPart = detailFile
          ? (detailFile.buffer
              ? bufferToGenerativePart(detailFile.buffer, detailFile.mimetype, detailFile.originalname)
              : fileToGenerativePart(detailFile.path, detailFile.mimetype))
          : null;

        const parts = [
          primaryPart,
          ...(detailPart ? [detailPart] : []),
          prompt
        ];

        const aiPromise = model.generateContent(parts);
        const timeoutPromise = new Promise((_, reject) => setTimeout(() => reject(new Error('AI_TIMEOUT')), 25000));
        const result = await Promise.race([aiPromise, timeoutPromise]);

        const rawText = result.response.text();
        console.log(`[aiClassify AI Response on ${modelName}]:\n`, rawText);
        const parsedData = extractJsonFromText(rawText);

        if (!parsedData) {
          throw new Error('Could not parse JSON from AI response');
        }

        if (parsedData.error === 'INVALID_IMAGE') {
          return res.status(400).json({
            success: false,
            code: 'INVALID_IMAGE',
            message: parsedData.reason || 'Ảnh quá mờ, tối hoặc không phát hiện món đồ cụ thể nào trong ảnh. Vui lòng chụp lại rõ nét!'
          });
        }

        // Kiểm tra chéo và chuẩn hóa danh mục
        const matchedCategory = sanitizeCategory(parsedData.identified_product, parsedData.suggested_category);

        let matchedCondition = 'Còn rất tốt';
        const allowedConditions = [
          'Mới 100%',
          'Như mới (95%)',
          'Còn rất tốt',
          'Khá tốt (Đã dùng)',
          'Có trầy xước',
          'Cần sửa nhẹ',
        ];
        if (allowedConditions.includes(parsedData.condition_state)) {
          matchedCondition = parsedData.condition_state;
        }

        const cleanedDescription = cleanDescriptionText(parsedData.description || '');
        const detectedBrand = String(parsedData.brand || '').trim();
        const detectedModel = String(parsedData.model || '').trim();
        let detectedProduct = String(parsedData.identified_product || 'Món đồ chia sẻ').trim();
        if (detectedBrand && !detectedProduct.toLowerCase().includes(detectedBrand.toLowerCase())) {
          detectedProduct = `${detectedProduct} ${detectedBrand}`;
        }

        classificationResult = {
          identified_product: detectedProduct,
          brand: detectedBrand,
          model: detectedModel,
          suggested_category: matchedCategory,
          description: cleanedDescription,
          condition_state: matchedCondition,
          estimated_value: (typeof parsedData.estimated_value === 'number' && parsedData.estimated_value > 0) ? Math.round(parsedData.estimated_value) : null,
          pricing_basis: cleanDescriptionText(parsedData.pricing_basis || ''),
          confidence: (parsedData.confidence === 'HIGH' || parsedData.confidence === 'LOW') ? parsedData.confidence : 'MEDIUM'
        };

        break;
      } catch (aiErr) {
        console.warn(`[aiClassify Warning on ${modelName}]:`, aiErr.message);
      }
    }

    if (!classificationResult) {
      // Nếu AI tạm thời quá tải/timeout chứ không phải ảnh đen/trống, cho phép người dùng tự điền ở bước 3
      classificationResult = {
        identified_product: 'Món đồ chia sẻ',
        brand: '',
        model: '',
        suggested_category: 'Khác',
        description: 'Đồ dùng đã qua sử dụng, còn sử dụng tốt.',
        condition_state: 'Khá tốt (Đã dùng)',
        estimated_value: null,
        pricing_basis: 'AI tạm thời chưa định giá được, bạn có thể tự kiểm tra lại thông tin.',
        confidence: 'LOW'
      };
    }

    res.json({
      success: true,
      data: classificationResult
    });
  } catch (err) {
    console.error('[aiClassify Error]', err);
    res.status(500).json({ success: false, message: 'Lỗi server khi nhận diện ảnh' });
  } finally {
    // Xóa file upload tạm sau khi kiểm tra xong
    try {
      if (primaryFile && fs.existsSync(primaryFile.path)) {
        fs.unlinkSync(primaryFile.path);
      }
      if (detailFile && fs.existsSync(detailFile.path)) {
        fs.unlinkSync(detailFile.path);
      }
    } catch (_) {}
  }
};

// Rate limit nhẹ cho API cấp chữ ký Direct-to-Cloud (tối đa 10 lần/phút/tài khoản chống spam)
const uploadSigRateMap = new Map(); // userId -> timestamps[]
const UPLOAD_SIG_LIMIT_PER_MIN = 10;

// 1b. Cấp chữ ký bảo mật Direct-to-Cloud Signed Upload (Flutter đẩy ảnh thẳng lên Cloudinary)
exports.getUploadSignature = (req, res) => {
  try {
    const userId = String(req.user?.sub || req.user?.id || req.ip || 'anon');
    const now = Date.now();
    const recent = (uploadSigRateMap.get(userId) || []).filter(ts => now - ts < 60 * 1000);
    if (recent.length >= UPLOAD_SIG_LIMIT_PER_MIN) {
      return res.status(429).json({
        success: false,
        message: 'Bạn thao tác quá nhanh, vui lòng thử lại sau 1 phút nhé!',
      });
    }
    recent.push(now);
    uploadSigRateMap.set(userId, recent);

    const signed = generateUploadSignature('lacky/items');
    if (!signed) {
      return res.status(503).json({
        success: false,
        message: 'Cloudinary chưa được cấu hình trên server',
      });
    }
    return res.json({
      success: true,
      data: signed,
    });
  } catch (err) {
    console.error('[getUploadSignature Error]', err);
    return res.status(500).json({ success: false, message: 'Không thể tạo chữ ký upload' });
  }
};

// 2. Đăng bài đồ cũ (Chuẩn Direct-to-Cloud: nhận JSON URL đã upload thẳng lên Cloudinary; fallback multipart nếu cần)
exports.createItem = async (req, res) => {
  try {
    const userId = req.user ? (req.user.sub || req.user.id) : (req.body.user_id || 1); 
    const { 
      title, 
      category, 
      description, 
      location, 
      condition_state,
      ai_estimated_value,
      brand: reqBrand,
      model: reqModel,
      ai_confidence: reqConfidence,
      ai_pricing_basis: reqPricingBasis,
      image_url: reqImageUrl,
      detail_image_url: reqDetailImageUrl,
    } = req.body;
    
    const primaryFile = req.files?.image ? req.files.image[0] : (req.file || null);
    const detailFile = req.files?.detail_image ? req.files.detail_image[0] : null;

    const hasValidDirectPrimary = isValidOwnCloudinaryUrl(reqImageUrl);
    const hasValidDirectDetail = isValidOwnCloudinaryUrl(reqDetailImageUrl);

    if (!hasValidDirectPrimary && !primaryFile) {
      return res.status(400).json({ success: false, message: 'Bắt buộc phải tải ảnh tổng quan món đồ' });
    }
    
    let imageUrl = hasValidDirectPrimary
      ? toOptimizedDeliveryUrl(reqImageUrl.trim())
      : (primaryFile?.filename ? '/uploads/' + primaryFile.filename : '');
    let detailImageUrl = hasValidDirectDetail
      ? toOptimizedDeliveryUrl(reqDetailImageUrl.trim())
      : (detailFile?.filename ? '/uploads/' + detailFile.filename : null);

    let finalCondition = condition_state && condition_state !== 'AI_WILL_DECIDE' ? condition_state : 'Còn rất tốt';
    const finalCategory = sanitizeCategory(title, category);

    let estimatedValue = null;
    let brand = reqBrand || '';
    let modelNameExtracted = reqModel || '';
    let aiConfidence = reqConfidence || 'MEDIUM';
    let aiPricingBasis = reqPricingBasis || '';

    // Nếu đã có giá ước tính từ bước aiClassify (Single Source of Truth) -> Lưu trực tiếp, không gọi lại Gemini lần 2!
    if (ai_estimated_value && !isNaN(parseInt(ai_estimated_value)) && parseInt(ai_estimated_value) > 0) {
      estimatedValue = parseInt(ai_estimated_value);
      console.log(`[createItem Fast-Path] Tái sử dụng giá trị thẩm định từ màn hình: ${estimatedValue} VNĐ`);
    } else if (primaryFile) {
      // Fallback: Chỉ chạy Gemini khi client gửi file cũ và chưa có giá định trước
      for (const modelName of CANDIDATE_MODELS) {
        try {
          console.log(`[createItem AI Fallback] Đang thẩm định định giá bằng model ${modelName}...`);
          const model = genAI.getGenerativeModel({ model: modelName });
          
          const prompt = `
            Bạn là chuyên gia thẩm định giá trị và chất lượng đồ cũ cho nền tảng từ thiện LắcKy.
            THÔNG TIN DO NGƯỜI DÙNG CUNG CẤP:
            - Tiêu đề / Tên món đồ: "${title || ''}"
            - Danh mục: "${finalCategory}"
            - Mô tả chi tiết: "${description || ''}"
            - Tình trạng: "${finalCondition}"

            QUY TẮC:
            1. Soi kỹ ảnh để phát hiện khuyết điểm ngoại quan (bám bụi, ố vàng, bóng bề mặt, sọc màn hình, nứt vỡ).
            2. Định giá VNĐ hợp lý (trừ 15%-30% nếu có hao mòn nhẹ; trừ 60%-80% nếu bị sọc màn hình/hỏng tấm nền/nứt vỡ).
            3. Tuyệt đối không đọc nội dung phần mềm trên màn hình.

            BẮT BUỘC TRẢ VỀ DUY NHẤT MỘT KHỐI JSON:
            {
              "brand": "<Tên thương hiệu nếu có>",
              "model": "<Model nếu có>",
              "condition": "<Nhận xét ngắn gọn>",
              "estimated_value": <Số nguyên VNĐ ước tính giá trị hợp lý>,
              "confidence": "<HIGH / MEDIUM / LOW>",
              "pricing_basis": "<1 câu cực ngắn giải thích cơ sở định giá>"
            }
          `;

          const fallbackPrimaryPart = primaryFile.buffer
            ? bufferToGenerativePart(primaryFile.buffer, primaryFile.mimetype, primaryFile.originalname)
            : fileToGenerativePart(primaryFile.path, primaryFile.mimetype);
          const fallbackDetailPart = detailFile
            ? (detailFile.buffer
                ? bufferToGenerativePart(detailFile.buffer, detailFile.mimetype, detailFile.originalname)
                : fileToGenerativePart(detailFile.path, detailFile.mimetype))
            : null;
          const parts = [
            fallbackPrimaryPart,
            ...(fallbackDetailPart ? [fallbackDetailPart] : []),
            prompt
          ];

          const aiPromise = model.generateContent(parts);
          const timeoutPromise = new Promise((_, reject) => setTimeout(() => reject(new Error('AI_TIMEOUT')), 10000));
          const result = await Promise.race([aiPromise, timeoutPromise]);

          const rawText = result.response.text();
          const parsedData = extractJsonFromText(rawText);

          if (parsedData && parsedData.estimated_value && typeof parsedData.estimated_value === 'number' && parsedData.estimated_value > 0) {
            estimatedValue = Math.round(parsedData.estimated_value);
            brand = parsedData.brand || brand;
            modelNameExtracted = parsedData.model || modelNameExtracted;
            aiConfidence = (parsedData.confidence === 'HIGH' || parsedData.confidence === 'LOW') ? parsedData.confidence : 'MEDIUM';
            aiPricingBasis = parsedData.pricing_basis || aiPricingBasis;
            console.log(`[createItem AI Success]: ${estimatedValue} VNĐ`);
            break;
          }
        } catch (aiError) {
          console.warn(`[createItem AI Warning on ${modelName}]:`, aiError.message);
        }
      }
    }

    // Fallback: Nếu client chưa dùng Direct-to-Cloud mà gửi multipart -> đẩy trực tiếp từ RAM lên Cloudinary
    if (!hasValidDirectPrimary && primaryFile) {
      const uploadOne = (file) =>
        file.buffer
          ? uploadImageBuffer(file.buffer, 'lacky/items')
          : uploadImageFile(file.path, 'lacky/items');
      const [cloudPrimaryUrl, cloudDetailUrl] = await Promise.all([
        uploadOne(primaryFile),
        detailFile ? uploadOne(detailFile) : Promise.resolve(null),
      ]);
      if (cloudPrimaryUrl) imageUrl = cloudPrimaryUrl;
      if (cloudDetailUrl) detailImageUrl = cloudDetailUrl;
      if (!imageUrl) {
        return res.status(503).json({
          success: false,
          message: 'Không thể tải ảnh lên Cloud lúc này. Vui lòng kiểm tra mạng và thử lại!',
        });
      }
    }

    const [insertResult] = await pool.query(`
      INSERT INTO items (
        user_id, title, category, condition_state, description, 
        image_url, detail_image_url, location, ai_estimated_value,
        brand, model, ai_confidence, ai_pricing_basis
      )
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    `, [
      userId, title, finalCategory, finalCondition, description, 
      imageUrl, detailImageUrl, location, estimatedValue,
      brand, modelNameExtracted, aiConfidence, aiPricingBasis
    ]);

    const newItemId = insertResult.insertId;
    invalidateAvailableItemsCache();
    console.log(`[createItem ${hasValidDirectPrimary ? 'Direct-to-Cloud' : 'Multipart'}] Saved item #${newItemId} -> ${imageUrl}`);

    // Tự động sinh Vector Embedding cho món đồ mới vào database trong background
    (async () => {
      try {
        const itemInfo = {
          title,
          category: finalCategory,
          condition_state: finalCondition,
          description,
          location,
          brand,
          model: modelNameExtracted
        };
        const textToEmbed = buildItemEmbeddingText(itemInfo);
        const vector = await getEmbedding(textToEmbed);
        if (vector && Array.isArray(vector)) {
          await pool.query('UPDATE items SET embedding = ? WHERE id = ?', [JSON.stringify(vector), newItemId]);
          invalidateAvailableItemsCache();
          console.log(`[Vector Embedding] Generated & saved vector (${vector.length} dims) for item #${newItemId}`);
        }
      } catch (err) {
        console.warn(`[Vector Embedding Warning] Failed for item #${newItemId}:`, err?.message || err);
      }
    })();

    res.json({ 
      success: true, 
      message: 'Đăng bài thành công!',
      data: {
        id: newItemId,
        title,
        category: finalCategory,
        condition: finalCondition,
        ai_estimated_value: estimatedValue,
        brand,
        model: modelNameExtracted,
        image_url: imageUrl,
        detail_image_url: detailImageUrl
      }
    });

  } catch (error) {
    console.error('[createItem Error]', error);
    res.status(500).json({ success: false, message: 'Lỗi server khi đăng bài' });
  }
};

// Tìm kiếm bằng AI (Trí tuệ nhân tạo Đa Tầng + Mở rộng Ngữ nghĩa + Relevance Scoring)
exports.aiSearch = async (req, res) => {
  try {
    const { query } = req.body;
    const trimmedQuery = (query || '').trim();
    if (!trimmedQuery) {
      return res.status(400).json({ success: false, message: 'Vui lòng nhập câu tìm kiếm' });
    }

    console.log('[AI Search] User query:', trimmedQuery);

    // 0. Hàm chuẩn hóa không dấu & từ viết tắt tiếng Việt
    function removeDiacritics(str) {
      if (!str) return '';
      return str
        .normalize('NFD')
        .replace(/[\u0300-\u036f]/g, '')
        .replace(/đ/g, 'd')
        .replace(/Đ/g, 'D')
        .toLowerCase()
        .trim();
    }

    function hasVietnameseDiacritics(str) {
      return /[àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ]/i.test(str || '');
    }

    function escapeRegex(str) {
      return (str || '').replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    }

    function sanitizeNoiseForTerm(text, term) {
      let safe = (text || '').toLowerCase();
      const t = (term || '').toLowerCase();
      if (t === 'bàn' || t.startsWith('bàn ') || t === 'ban') {
        safe = safe
          .replace(/quạt\s*bàn/gi, 'fan')
          .replace(/bàn\s*phím/gi, 'keyboard')
          .replace(/bàn\s*chải/gi, 'brush')
          .replace(/bàn\s*(là|ủi)/gi, 'iron')
          .replace(/bàn\s*giao/gi, 'handover')
          .replace(/bàn\s*bạc/gi, 'discuss')
          .replace(/bàn\s*tay/gi, 'hand')
          .replace(/bàn\s*chân/gi, 'foot');
      }
      if (t === 'sách' || t === 'sach') {
        safe = safe
          .replace(/chính\s*sách/gi, 'policy')
          .replace(/danh\s*sách/gi, 'list');
      }
      return safe;
    }

    function matchesWholePhrase(haystack, needle) {
      const n = (needle || '').toLowerCase().trim();
      if (n.length < 2) return false;
      const h = sanitizeNoiseForTerm(haystack, n);

      // 1. Luôn kiểm tra khớp nguyên từ CÓ DẤU trước
      const exactPattern = new RegExp(`(?<![a-zA-ZÀ-ỹ0-9])${escapeRegex(n)}(?![a-zA-ZÀ-ỹ0-9])`, 'i');
      if (exactPattern.test(h)) return true;

      // 2. CHỈ bỏ dấu khi người dùng gõ từ khóa KHÔNG CÓ DẤU (vd: "ban hoc", "sach")
      // Tránh biến "bàn" -> "ban" rồi khớp nhầm với "bẩn" (bụi bẩn), "bán", "bạn", "bản"!
      if (!hasVietnameseDiacritics(n)) {
        const noDiaNeedle = removeDiacritics(n);
        if (noDiaNeedle.length < 2) return false;
        const noDiaPattern = new RegExp(`(?<![a-z0-9])${escapeRegex(noDiaNeedle)}(?![a-z0-9])`, 'i');
        return noDiaPattern.test(removeDiacritics(h));
      }
      return false;
    }

    function extractLocalKeywordsAndLocation(raw) {
      let text = raw.toLowerCase();
      let detectedLocation = '';

      // Ánh xạ từ viết tắt thông dụng
      const slangMap = {
        'dt': 'điện thoại',
        'dthoai': 'điện thoại',
        'lap': 'laptop',
        'sgk': 'sách giáo khoa',
        'ip': 'iphone',
        'tai nge': 'tai nghe',
        'xe dap': 'xe đạp',
        'ao quan': 'quần áo',
        'do choi': 'đồ chơi'
      };

      for (const [slang, fullWord] of Object.entries(slangMap)) {
        const regex = new RegExp(`\\b${slang}\\b`, 'gi');
        text = text.replace(regex, fullWord);
      }

      const locationList = [
        'đà nẵng', 'hà nội', 'hồ chí minh', 'sài gòn', 'hải phòng', 'cần thơ',
        'hải châu', 'thanh khê', 'sơn trà', 'ngũ hành sơn', 'liên chiểu', 'cẩm lệ', 'hòa vang',
        'cầu giấy', 'đống đa', 'ba đình', 'hoàn kiếm', 'thanh xuân', 'hai bà trưng', 'hoàng mai',
        'quận 1', 'quận 3', 'quận 5', 'quận 7', 'quận 10', 'bình thạnh', 'thủ đức', 'gò vấp', 'tân bình'
      ];

      for (const loc of locationList) {
        if (text.includes(loc) || removeDiacritics(text).includes(removeDiacritics(loc))) {
          detectedLocation = loc;
          text = text.replace(loc, ' ');
          break;
        }
      }

      // Loại bỏ các từ dừng (Stop words) & lượng từ thừa
      const stopWords = new Set([
        'tìm', 'kiếm', 'cần', 'muốn', 'xin', 'ở', 'tại', 'quanh', 'gần', 'cho', 'tặng',
        'đồ', 'cũ', 'nào', 'có', 'ko', 'không', 'món', 'cái', 'chiếc', 'một', 'quyển',
        'cuốn', 'cây', 'bộ', 'tờ', 'tôi', 'mình', 'em', 'bạn', 'giùm', 'hộ', 'với',
        'nhé', 'ạ', 'xem', 'nha', 'đi', 'giúp'
      ]);

      // Tách nhiều đối tượng khi câu có "hoặc", "hay", "và", ","
      const rawClauses = text
        .split(/\s+(?:hoặc|hay|và|hoac)\s+|[,;/]+/i)
        .map(clause =>
          clause
            .split(/\s+/)
            .filter(w => w.length > 0 && !stopWords.has(w))
            .join(' ')
            .trim()
        )
        .filter(c => c.length >= 2);

      const isMultiTarget = rawClauses.length > 1;
      const cleanKeyword = rawClauses.length > 0 ? rawClauses.join(', ') : raw.trim();

      return {
        keyword: cleanKeyword,
        location: detectedLocation,
        clauses: rawClauses,
        isMultiTarget,
        tokens: rawClauses
      };
    }

    const localNLP = extractLocalKeywordsAndLocation(trimmedQuery);

    let filters = {
      keyword: localNLP.keyword,
      expanded_keywords: [...localNLP.clauses],
      category: '',
      condition: '',
      max_price: 999999999,
      location: localNLP.location,
      price_text: ''
    };

    // 1. Lấy kho đồ đang mở tặng từ RAM Cache (100 người tìm cùng giây chỉ tốn 0-1 query MySQL)
    const startTs = Date.now();
    const allItems = await getAvailableItemsCached();

    // Kiểm tra Cache theo phiên bản kho đồ (trả kết quả < 50ms nếu lặp câu hỏi và kho chưa thay đổi)
    const catalogSig = getCatalogSignature(allItems);
    const textCacheKey = `text:${catalogSig}:${trimmedQuery.toLowerCase()}`;
    const cachedTextRes = getCachedAiSearch(textCacheKey);
    if (cachedTextRes) {
      console.log(`[AI Search Cache Hit in ${Date.now() - startTs}ms]: "${trimmedQuery}"`);
      return res.json(cachedTextRes);
    }

    // Nếu câu hỏi giống hệt đang được gọi AI bởi người dùng khác -> chờ chung kết quả (không gọi Gemini trùng)
    if (inFlightAiRequests.has(textCacheKey)) {
      const sharedPayload = await inFlightAiRequests.get(textCacheKey);
      console.log(`[AI Search Coalesced in ${Date.now() - startTs}ms]: "${trimmedQuery}"`);
      return res.json(sharedPayload);
    }

    // 1b. TẦNG 1 — Bộ hiểu ngữ nghĩa nhanh nội bộ (< 15ms, KHÔNG chờ Gemini cho truy vấn rõ ràng / phổ biến!)
    let maxPriceFilter = null;
    let minPriceFilter = null;
    let priceTextDetected = '';
    const lowerRaw = trimmedQuery.toLowerCase();

    const underMatch = lowerRaw.match(/(?:dưới|duoi|<|<=|không quá|khong qua)\s*(\d+(?:[.,]\d+)?)\s*(k|nghìn|nghin|ngàn|ngan|tr|triệu|trieu|đ|vnd)?/i);
    if (underMatch) {
      const num = parseFloat(underMatch[1].replace(',', '.'));
      const unit = (underMatch[2] || '').toLowerCase();
      maxPriceFilter = unit.startsWith('tr') ? num * 1000000 : (unit === 'k' || unit.startsWith('ng') ? num * 1000 : (num < 1000 ? num * 1000 : num));
      priceTextDetected = `Dưới ${underMatch[1]}${underMatch[2] || ''}`.trim();
      filters.max_price = maxPriceFilter;
      filters.price_text = priceTextDetected;
    }
    const overMatch = lowerRaw.match(/(?:trên|tren|>|>=|từ|tu)\s*(\d+(?:[.,]\d+)?)\s*(k|nghìn|nghin|ngàn|ngan|tr|triệu|trieu|đ|vnd)?/i);
    if (!underMatch && overMatch) {
      const num = parseFloat(overMatch[1].replace(',', '.'));
      const unit = (overMatch[2] || '').toLowerCase();
      minPriceFilter = unit.startsWith('tr') ? num * 1000000 : (unit === 'k' || unit.startsWith('ng') ? num * 1000 : (num < 1000 ? num * 1000 : num));
      priceTextDetected = `Từ ${overMatch[1]}${overMatch[2] || ''}`.trim();
      filters.price_text = priceTextDetected;
    }

    // Bản đồ ngữ cảnh / ý định phổ biến tiếng Việt
    const intentRules = [
      {
        triggers: ['làm mát', 'lam mat', 'phòng trọ nóng', 'phong tro nong', 'trời nóng', 'troi nong', 'nóng quá', 'nong qua', 'giải nhiệt', 'mùa hè'],
        terms: ['quạt', 'máy lạnh', 'điều hòa'],
        label: 'đồ làm mát',
      },
      {
        triggers: ['học tiếng anh', 'hoc tieng anh', 'tài liệu tiếng anh', 'tai lieu tieng anh', 'ngữ pháp', 'ielts', 'toeic', 'tiếng anh'],
        terms: ['tiếng anh', 'english', 'ielts', 'toeic', 'sách', 'giáo trình', 'tài liệu'],
        strictTerms: ['tiếng anh', 'english', 'ielts', 'toeic'],
        label: 'tài liệu học tiếng Anh',
      },
      {
        triggers: ['tài liệu học tập', 'tai lieu hoc tap', 'sách & tài liệu', 'sách học tập', 'ôn thi'],
        terms: ['sách', 'giáo trình', 'tài liệu', 'vở', 'từ điển'],
        label: 'sách & tài liệu học tập',
      },
      {
        triggers: ['áo ấm', 'ao am', 'mùa đông', 'mua dong', 'trời lạnh', 'giữ ấm'],
        terms: ['áo khoác', 'áo ấm', 'áo len', 'hoodie', 'chăn', 'mền'],
        label: 'đồ giữ ấm mùa đông',
      },
      {
        triggers: ['quần áo còn mới', 'quan ao con moi', 'quần áo còn tốt', 'quan ao con tot'],
        terms: ['áo', 'quần', 'váy', 'đầm', 'khoác', 'hoodie'],
        label: 'quần áo',
      },
      {
        triggers: ['laptop học tập', 'laptop hoc tap', 'máy tính học tập'],
        terms: ['laptop', 'macbook', 'máy tính'],
        label: 'laptop học tập',
      },
      {
        triggers: ['bàn học sinh viên', 'ban hoc sinh vien', 'bàn học', 'ban hoc', 'bàn làm việc'],
        terms: ['bàn'],
        label: 'bàn học',
      },
      {
        triggers: ['đồ bếp', 'do bep', 'nhà bếp', 'nấu ăn', 'nau an'],
        terms: ['nồi', 'chảo', 'bếp', 'ấm', 'bát', 'đĩa', 'ly', 'cốc'],
        label: 'đồ dùng nhà bếp',
      },
    ];

    const matchedIntent = intentRules.find(rule =>
      rule.triggers.some(tr => lowerRaw.includes(tr))
    );

    // Làm sạch cụm giá tiền khỏi câu trước khi kiểm tra truy vấn trực tiếp
    const queryWithoutPrice = lowerRaw
      .replace(/(?:giá|gia)?\s*(?:dưới|duoi|trên|tren|từ|tu|không quá|khong qua|<|<=|>|>=)\s*\d+(?:[.,]\d+)?\s*(?:k|nghìn|nghin|ngàn|ngan|tr|triệu|trieu|đ|vnd)?/gi, ' ')
      .trim();
    const cleanLocalNLP = extractLocalKeywordsAndLocation(queryWithoutPrice);
    const nonEmptyClauses = cleanLocalNLP.clauses.filter(c => c.length >= 2 && c !== 'giá' && c !== 'gia');
    const isSimpleDirectQuery =
      nonEmptyClauses.length > 0 &&
      nonEmptyClauses.every(c => c.split(/\s+/).length <= 3) &&
      trimmedQuery.split(/\s+/).length <= 7;
    const isPriceOrLocationOnly =
      nonEmptyClauses.length === 0 && (maxPriceFilter !== null || minPriceFilter !== null || Boolean(cleanLocalNLP.location));

    const applyPriceAndLocationFilter = (items) => {
      const searchLoc = (filters.location || cleanLocalNLP.location || '').toLowerCase();
      return items.filter(item => {
        const val = Number(item.ai_estimated_value || 0);
        if (maxPriceFilter !== null && (val <= 0 || val > maxPriceFilter)) return false;
        if (minPriceFilter !== null && val < minPriceFilter) return false;
        if (searchLoc) {
          const loc = (item.location || '').toLowerCase();
          if (!loc.includes(searchLoc) && !removeDiacritics(loc).includes(removeDiacritics(searchLoc))) {
            return false;
          }
        }
        return true;
      });
    };

    // Nếu xử lý chắc chắn 100% ở Tầng 1 (< 15ms) -> trả kết quả ngay lập tức, KHÔNG cần chờ Gemini!
    if (matchedIntent || isSimpleDirectQuery || isPriceOrLocationOnly) {
      const basePool = applyPriceAndLocationFilter(allItems);
      let instantMatched = [];

      if (isPriceOrLocationOnly) {
        instantMatched = basePool;
      } else if (matchedIntent) {
        const scoreWithTerms = (terms) =>
          basePool
            .map(item => {
              const title = (item.title || '').toLowerCase();
              const cat = (item.category || '').toLowerCase();
              const desc = (item.description || '').toLowerCase();
              let score = 0;
              for (const t of terms) {
                if (matchesWholePhrase(title, t)) score = Math.max(score, 80);
                else if (matchesWholePhrase(cat, t)) score = Math.max(score, 45);
                else if (matchesWholePhrase(desc, t)) score = Math.max(score, 25);
              }
              return { item, score };
            })
            .filter(x => x.score > 0)
            .sort((a, b) => b.score - a.score)
            .map(x => x.item);

        if (matchedIntent.strictTerms) {
          instantMatched = scoreWithTerms(matchedIntent.strictTerms);
        }
        if (instantMatched.length === 0) {
          instantMatched = scoreWithTerms(matchedIntent.terms);
        }
      } else {
        // Truy vấn trực tiếp (vd: "ghế", "bàn", "quạt hộp", "bàn phím", "quạt giá dưới 100k", "tìm sách hoặc bàn")
        const accessoryTerms = ['bàn phím', 'chuột', 'balo', 'ba lô', 'túi chống sốc', 'cục sạc', 'dây sạc', 'sạc laptop', 'đế tản nhiệt'];
        const scoredDirect = basePool
          .map(item => {
            const title = (item.title || '').toLowerCase();
            const cat = (item.category || '').toLowerCase();
            const desc = (item.description || '').toLowerCase();
            let score = 0;
            for (const clause of nonEmptyClauses) {
              // Nếu người dùng tìm "laptop" (không tìm phụ kiện) -> không lấy "Bàn phím laptop" / "Sạc laptop"
              if ((clause === 'laptop' || clause === 'máy tính xách tay') && accessoryTerms.some(acc => title.includes(acc))) {
                continue;
              }
              if (matchesWholePhrase(title, clause)) score = Math.max(score, 80);
              else if (matchesWholePhrase(cat, clause)) score = Math.max(score, 40);
              else if (matchesWholePhrase(desc, clause)) score = Math.max(score, 20);
            }
            return { item, score };
          })
          .filter(x => x.score > 0)
          .sort((a, b) => b.score - a.score);

        // Nếu đã có món khớp trực tiếp trong TIÊU ĐỀ (score >= 80) -> chỉ giữ nhóm khớp tiêu đề
        // (tránh tìm "bàn phím" mà kéo thêm "Laptop" chỉ vì mô tả laptop có câu "bàn phím có đèn LED")
        const titleDirectMatches = scoredDirect.filter(x => x.score >= 80);
        instantMatched = (titleDirectMatches.length > 0 ? titleDirectMatches : scoredDirect).map(x => x.item);
      }

      const labelText = matchedIntent
        ? matchedIntent.label
        : (nonEmptyClauses.length > 0 ? nonEmptyClauses.join(', ') : (priceTextDetected || cleanLocalNLP.location || trimmedQuery));
      const instantSummary = instantMatched.length > 0
        ? `Mình tìm thấy ${instantMatched.length} món phù hợp với "${labelText}" đang mở tặng!`
        : `Hiện kho chưa có món nào khớp với "${labelText}".`;

      const fastPayload = {
        success: true,
        mode: 'ai_fast',
        ai_summary: instantSummary,
        filters,
        is_fallback: instantMatched.length === 0,
        total_found: instantMatched.length,
        data: instantMatched,
        suggested_items: getSameCategorySuggestions(allItems, filters.category, instantMatched, 10),
      };
      setCachedAiSearch(textCacheKey, fastPayload);
      console.log(`[AI Search Instant Engine in ${Date.now() - startTs}ms]: "${trimmedQuery}" -> ${instantMatched.length} items`);
      return res.json(fastPayload);
    }

    const catalogForAI = buildCompactCatalog(allItems, 80);

    // 2. TẦNG 2 — Trí tuệ Vector Search (Cosine Similarity) kết hợp Gemini Fallback
    const executeCloudTextSearch = async () => {
      let aiSelectedIds = null;
      let aiSummary = '';

      // TẦNG 2a. Vector Search bằng model gemini-embedding-001 (So khớp toán học trực tiếp trên RAM < 50ms)
      try {
        const queryVector = await getEmbedding(trimmedQuery, true);
        if (queryVector && Array.isArray(queryVector)) {
          const scored = allItems
            .filter(item => Array.isArray(item.embedding) && item.embedding.length > 0)
            .map(item => ({
              item,
              similarity: cosineSimilarity(queryVector, item.embedding),
            }))
            .sort((a, b) => b.similarity - a.similarity);

          const topScore = scored.length > 0 ? scored[0].similarity : 0;
          if (topScore >= 0.61) {
            const cutoff = Math.max(0.61, topScore - 0.07);
            const vectorMatched = scored.filter(s => s.similarity >= cutoff).map(s => s.item);
            aiSelectedIds = vectorMatched.map(it => it.id);
            aiSummary = `Dựa trên phân tích ngữ nghĩa AI, mình tìm thấy ${vectorMatched.length} món đồ phù hợp nhất với "${trimmedQuery}"!`;
            console.log(`[Vector Search Success in ${Date.now() - startTs}ms] Query: "${trimmedQuery}" -> ${vectorMatched.length} items (top similarity: ${(topScore * 100).toFixed(1)}%)`);
          } else {
            console.log(`[Vector Search No Match in ${Date.now() - startTs}ms] Query: "${trimmedQuery}" -> top score only ${(topScore * 100).toFixed(1)}% (< 61%)`);
            aiSelectedIds = [];
            aiSummary = `Hiện tại kho đồ chưa có món nào phù hợp với yêu cầu "${trimmedQuery}".`;
          }
        }
      } catch (vecErr) {
        console.warn('[Vector Search Warning] Fallback to Gemini generative search:', vecErr.message);
      }

      // TẦNG 2b. Fallback Gemini Generative Search nếu chưa có kết quả từ Vector
      if (aiSelectedIds === null && catalogForAI.length > 0) {
        const prompt = `Tìm đồ cũ LắcKy. Nhu cầu: "${trimmedQuery}".
Kho(t=tên,c=loại,v=giá,l=nơi,d=mô tả):${JSON.stringify(catalogForAI)}
Chọn ids khớp thật sự (không có thì [], tuyệt đối không chọn bừa). msg: 1 câu tiếng Việt ngắn (<22 từ).
JSON:{"ids":[],"msg":"","kw":"","cat":"","loc":"","price":""}`;

        for (const modelName of getOrderedCandidateModels()) {
          try {
            const model = genAI.getGenerativeModel({ model: modelName });
            const aiCallPromise = model.generateContent(prompt);
            const timeoutPromise = new Promise((_, reject) => setTimeout(() => reject(new Error('AI_TIMEOUT')), 8000));
            const result = await Promise.race([aiCallPromise, timeoutPromise]);
            const parsed = extractJsonFromText(result.response.text());
            const rawIds = parsed?.ids ?? parsed?.matched_ids;
            if (parsed && Array.isArray(rawIds)) {
              markModelSuccess(modelName);
              aiSelectedIds = rawIds.map(id => Number(id)).filter(id => Number.isInteger(id) && id > 0);
              aiSummary = String(parsed.msg || parsed.ai_summary || '').trim();
              if (parsed.kw || parsed.keyword) filters.keyword = String(parsed.kw || parsed.keyword).trim();
              if (parsed.cat || parsed.category) filters.category = String(parsed.cat || parsed.category).trim();
              if (parsed.loc || parsed.location) filters.location = String(parsed.loc || parsed.location).trim();
              if (parsed.price || parsed.price_text) filters.price_text = String(parsed.price || parsed.price_text).trim();
              console.log(`[AI Search Cloud ${modelName} in ${Date.now() - startTs}ms]: matched=${JSON.stringify(aiSelectedIds)}`);
              break;
            }
          } catch (err) {
            markModelFailure(modelName, err.message);
            console.warn(`[AI Search Warning on ${modelName}]:`, err.message);
          }
        }
      }

      let matchedResults = [];

      if (aiSelectedIds !== null) {
        const itemMap = new Map(allItems.map(item => [Number(item.id), item]));
        matchedResults = aiSelectedIds.map(id => itemMap.get(id)).filter(Boolean);
        if (!aiSummary) {
          aiSummary = matchedResults.length > 0
            ? `Mình tìm thấy ${matchedResults.length} món đồ phù hợp với nhu cầu của bạn!`
            : 'Hiện kho chưa có món đồ nào khớp với nhu cầu này. Bạn xem thử các món khác bên dưới nhé!';
        }
      } else {
        // Fallback an toàn nếu AI timeout/offline: dùng thuật toán khớp nguyên từ có dấu chuẩn tiếng Việt
        const primaryTerms = Array.from(
          new Set([
            ...localNLP.clauses,
            ...(filters.keyword || '')
              .split(/\s+(?:hoặc|hay|và|hoac)\s+|[,;/]+/i)
              .map(s => s.trim())
              .filter(s => s.length >= 2),
          ])
        );

        const searchLocation = (filters.location || localNLP.location || '').toLowerCase();
        const scoredItems = allItems.map(item => {
          let score = 0;
          const title = (item.title || '').toLowerCase();
          const desc = (item.description || '').toLowerCase();
          const location = (item.location || '').toLowerCase();
          const locationNoDiacritics = removeDiacritics(location);

          let hasMatch = false;
          for (const term of primaryTerms) {
            if (matchesWholePhrase(title, term)) {
              hasMatch = true;
              score += 60;
              break;
            }
            if (matchesWholePhrase(desc, term)) {
              hasMatch = true;
              score += 25;
              break;
            }
          }
          if (hasMatch && searchLocation && (location.includes(searchLocation) || locationNoDiacritics.includes(removeDiacritics(searchLocation)))) {
            score += 10;
          }
          return { item, score: hasMatch ? score : 0 };
        });

        matchedResults = scoredItems
          .filter(entry => entry.score > 0)
          .sort((a, b) => b.score - a.score)
          .map(entry => entry.item);

        aiSummary = matchedResults.length > 0
          ? `Tìm thấy ${matchedResults.length} món đồ khớp với "${trimmedQuery}".`
          : `Chưa tìm thấy món đồ nào khớp với "${trimmedQuery}".`;
      }

      const payload = {
        success: true,
        mode: 'ai',
        ai_summary: aiSummary,
        filters: filters,
        is_fallback: matchedResults.length === 0,
        total_found: matchedResults.length,
        data: matchedResults,
        suggested_items: getSameCategorySuggestions(allItems, filters.category, matchedResults, 10)
      };

      if (aiSelectedIds !== null) {
        setCachedAiSearch(textCacheKey, payload);
      }
      return payload;
    };

    const textPromise = executeCloudTextSearch();
    inFlightAiRequests.set(textCacheKey, textPromise);
    try {
      const responsePayload = await textPromise;
      res.json(responsePayload);
    } finally {
      inFlightAiRequests.delete(textCacheKey);
    }

  } catch (error) {
    console.error('[aiSearch Error]', error);
    try {
      const [items] = await pool.query(`
        SELECT items.*, users.name as user_name, users.avatar_url 
        FROM items 
        JOIN users ON items.user_id = users.id 
        WHERE items.status = 'available'
        ORDER BY items.created_at DESC LIMIT 30
      `);

      return res.json({
        success: true,
        filters: { keyword: (req.body?.query || '').trim(), price_text: '' },
        is_fallback: true,
        total_found: 0,
        data: [],
        suggested_items: items
      });
    } catch (_) {
      res.status(500).json({ success: false, message: 'Lỗi server khi tìm kiếm' });
    }
  }
};

// 3b. Tìm kiếm đồ tương tự bằng Hình ảnh (Visual AI Search - RAM Buffer + Sticky Model + Cache)
exports.aiSearchByImage = async (req, res) => {
  const startTs = Date.now();
  const uploadedFile = req.file;
  const cleanupTemp = () => {
    if (uploadedFile && uploadedFile.path && fs.existsSync(uploadedFile.path)) {
      try { fs.unlinkSync(uploadedFile.path); } catch (_) {}
    }
  };

  try {
    if (!uploadedFile) {
      return res.status(400).json({ success: false, message: 'Vui lòng chọn hoặc chụp ảnh món đồ cần tìm' });
    }

    // Đọc ảnh trực tiếp từ RAM buffer (không cần ghi ổ đĩa), hỗ trợ fallback nếu file ở disk
    const imageBuffer = uploadedFile.buffer || fs.readFileSync(uploadedFile.path);
    cleanupTemp();

    const allItems = await getAvailableItemsCached();

    // Kiểm tra Cache theo SHA-256 ảnh + chữ ký kho đồ hiện tại (< 50ms nếu tìm lại cùng ảnh)
    const catalogSig = getCatalogSignature(allItems);
    const imgHash = crypto.createHash('sha256').update(imageBuffer).digest('hex').slice(0, 24);
    const visualCacheKey = `img:${catalogSig}:${imgHash}`;
    const cachedVisualRes = getCachedAiSearch(visualCacheKey);
    if (cachedVisualRes) {
      console.log(`[AI Visual Search Cache Hit in ${Date.now() - startTs}ms]: hash=${imgHash}`);
      return res.json(cachedVisualRes);
    }

    // Nếu nhiều người cùng gửi 1 ảnh giống hệt tại cùng thời điểm -> gom chờ chung 1 lần gọi Gemini
    if (inFlightAiRequests.has(visualCacheKey)) {
      const sharedRes = await inFlightAiRequests.get(visualCacheKey);
      console.log(`[AI Visual Search Coalesced in ${Date.now() - startTs}ms]: hash=${imgHash}`);
      return res.status(sharedRes.httpStatus || 200).json(sharedRes.body);
    }

    const executeVisualSearch = async () => {
      const imagePart = bufferToGenerativePart(imageBuffer, uploadedFile.mimetype, uploadedFile.originalname);
      console.log(`[Fast Visual Vector Search] Image ${(imageBuffer.length / 1024).toFixed(1)}KB (${imagePart.inlineData.mimeType})`);

      let detectedItem = '';
      let detectedCategory = '';
      let aiSummary = '';
      let aiSelectedIds = [];
      let aiRelatedIds = [];
      let aiSucceeded = false;

      // 1. Prompt siêu gọn CHỈ nhận diện vật thể trong ảnh (KHÔNG gửi catalog kho đồ -> giảm 95% token và thời gian chờ!)
      const prompt = `Nhìn ảnh và cho biết ngắn gọn bằng tiếng Việt:
1.item: tên món đồ cụ thể kèm kiểu dáng (ví dụ: Quạt hộp, Quạt đứng, Quạt bàn, Laptop, Bàn phím cơ, Chuột, Balo, Áo khoác, Nồi cơm điện, Ghế xoay).
2.cat: danh mục (Điện tử, Gia dụng, Học tập, Nội thất, Thời trang).
Bắt buộc trả về duy nhất JSON: {"item": "<tên>", "cat": "<loại>"}`;

      for (const modelName of getOrderedCandidateModels()) {
        try {
          const model = genAI.getGenerativeModel({ model: modelName });
          const aiCallPromise = model.generateContent([imagePart, prompt]);
          const timeoutPromise = new Promise((_, reject) => setTimeout(() => reject(new Error('AI_TIMEOUT')), 8000));
          const result = await Promise.race([aiCallPromise, timeoutPromise]);
          const parsed = extractJsonFromText(result.response.text());
          if (parsed && (parsed.item || parsed.detected_item)) {
            markModelSuccess(modelName);
            detectedItem = String(parsed.item || parsed.detected_item || '').trim();
            detectedCategory = String(parsed.cat || parsed.detected_category || '').trim();
            aiSucceeded = true;
            console.log(`[Fast Vision Recognition ${modelName} in ${Date.now() - startTs}ms]: detected="${detectedItem}", cat="${detectedCategory}"`);
            break;
          }
        } catch (err) {
          markModelFailure(modelName, err.message);
          console.warn(`[AI Visual Recognition Warning on ${modelName}]:`, err.message);
        }
      }

      if (!aiSucceeded || !detectedItem) {
        return {
          httpStatus: 503,
          body: {
            success: false,
            code: 'AI_UNAVAILABLE',
            message: 'Trợ lý AI nhận diện ảnh đang bận hoặc ảnh chưa rõ nét, bạn vui lòng thử lại nhé!',
          },
        };
      }

      // 2. Chạy Vector Cosine Similarity so khớp trực tiếp trên RAM (< 20ms)
      try {
        const visualVector = await getEmbedding(detectedItem, true);
        if (visualVector && Array.isArray(visualVector)) {
          const visualScored = allItems
            .filter(item => Array.isArray(item.embedding) && item.embedding.length > 0)
            .map(item => ({ item, similarity: cosineSimilarity(visualVector, item.embedding) }))
            .sort((a, b) => b.similarity - a.similarity);

          const topSim = visualScored.length > 0 ? visualScored[0].similarity : 0;
          if (topSim >= 0.61) {
            const cutoff = Math.max(0.61, topSim - 0.07);
            const matchedByVec = visualScored.filter(s => s.similarity >= cutoff).map(s => s.item);
            aiSelectedIds = matchedByVec.map(it => it.id);
            aiSummary = `Mình nhận diện được "${detectedItem}" và tìm thấy ${aiSelectedIds.length} món đồ tương tự trong kho!`;
            console.log(`[Visual Vector Search Match in ${Date.now() - startTs}ms]: detected "${detectedItem}" -> ${aiSelectedIds.length} items (top similarity: ${(topSim * 100).toFixed(1)}%)`);
          } else {
            aiSelectedIds = [];
            aiSummary = `Mình nhận diện được "${detectedItem}" nhưng hiện tại kho đồ chưa có món nào tương tự.`;
          }
        }
      } catch (visVecErr) {
        console.warn('[Visual Vector Search Warning]:', visVecErr.message);
      }

      const itemMap = new Map(allItems.map(item => [Number(item.id), item]));
      let matchedResults = aiSelectedIds.map(id => itemMap.get(id)).filter(Boolean);
      const relatedSet = new Set(aiRelatedIds);

      // Bộ kiểm soát độ chính xác kiểu dáng (Subtype Guard)
      const specificSubtypes = [
        { key: 'quạt hộp', aliases: ['quạt hộp', 'box fan'], conflicts: ['quạt đứng', 'quạt cây', 'quạt treo tường', 'quạt trần', 'quạt mini', 'cầm tay', 'thân cao', 'cổ cao'] },
        { key: 'quạt đứng', aliases: ['quạt đứng', 'quạt cây', 'standing fan'], conflicts: ['quạt hộp', 'quạt treo tường', 'quạt trần', 'quạt mini', 'cầm tay'] },
        { key: 'quạt bàn', aliases: ['quạt bàn', 'desk fan'], conflicts: ['quạt hộp', 'quạt đứng', 'quạt cây', 'quạt treo tường', 'quạt trần'] },
        { key: 'quạt treo tường', aliases: ['quạt treo tường'], conflicts: ['quạt hộp', 'quạt đứng', 'quạt cây', 'quạt bàn', 'quạt trần'] },
        { key: 'quạt mini', aliases: ['quạt mini', 'quạt cầm tay', 'quạt tích điện'], conflicts: ['quạt hộp', 'quạt đứng', 'quạt cây', 'quạt treo tường', 'quạt trần'] },
        { key: 'quạt trần', aliases: ['quạt trần'], conflicts: ['quạt hộp', 'quạt đứng', 'quạt cây', 'quạt bàn', 'quạt mini'] },
        { key: 'bàn phím', aliases: ['bàn phím', 'keyboard'], conflicts: ['chuột', 'màn hình', 'tai nghe'] },
        { key: 'chuột', aliases: ['chuột máy tính', 'chuột không dây', 'chuột có dây', 'chuột', 'mouse'], conflicts: ['bàn phím', 'tai nghe'] },
        { key: 'balo', aliases: ['balo', 'ba lô', 'túi chống sốc', 'cặp laptop'], conflicts: ['giày', 'dép'] },
        { key: 'sạc', aliases: ['cục sạc', 'dây sạc', 'sạc laptop', 'sạc dự phòng', 'adapter'], conflicts: ['bàn phím', 'chuột'] },
        { key: 'laptop', aliases: ['laptop', 'máy tính xách tay', 'macbook', 'notebook'], conflicts: ['bàn phím', 'chuột', 'balo', 'ba lô', 'túi chống sốc', 'sạc', 'đế tản nhiệt', 'màn hình'] },
        { key: 'áo khoác', aliases: ['áo khoác', 'jacket', 'hoodie', 'khoác'], conflicts: ['áo sơ mi', 'áo thun', 'quần', 'váy', 'đầm'] },
        { key: 'áo sơ mi', aliases: ['áo sơ mi', 'sơ mi'], conflicts: ['áo khoác', 'áo thun', 'hoodie', 'quần', 'váy'] },
        { key: 'áo thun', aliases: ['áo thun', 'áo phông', 't-shirt'], conflicts: ['áo khoác', 'áo sơ mi', 'quần', 'váy'] },
        { key: 'giày', aliases: ['giày', 'sneaker'], conflicts: ['dép', 'sandal'] },
        { key: 'dép', aliases: ['dép', 'sandal'], conflicts: ['giày', 'sneaker'] },
      ];

      const detLower = detectedItem.toLowerCase();
      const matchedSubtypeRule = specificSubtypes.find(rule =>
        rule.aliases.some(alias => detLower.includes(alias))
      );

      if (matchedSubtypeRule) {
        matchedResults = matchedResults.filter(item => {
          const title = (item.title || '').toLowerCase();
          const hasConflict = matchedSubtypeRule.conflicts.some(c => title.includes(c));
          return !hasConflict;
        });
      }

      const finalMatched = matchedResults;
      const relatedResults = Array.from(relatedSet).map(id => itemMap.get(id)).filter(Boolean);

      return {
        httpStatus: 200,
        body: {
          success: true,
          mode: 'ai_visual',
          detected_item: detectedItem,
          detected_category: detectedCategory,
          ai_summary: aiSummary,
          filters: { keyword: detectedItem, category: detectedCategory },
          total_found: finalMatched.length,
          data: finalMatched,
          related_items: relatedResults,
          suggested_items: getSameCategorySuggestions(allItems, detectedCategory, finalMatched, 10),
        }
      };
    };

    const visualPromise = executeVisualSearch();
    inFlightAiRequests.set(visualCacheKey, visualPromise);
    try {
      const result = await visualPromise;
      return res.status(result.httpStatus).json(result.body);
    } finally {
      inFlightAiRequests.delete(visualCacheKey);
    }
  } catch (error) {
    cleanupTemp();
    console.error('[aiSearchByImage Error]', error);
    return res.status(500).json({ success: false, message: 'Lỗi server khi tìm kiếm bằng hình ảnh' });
  }
};

// 4. Lấy danh sách đồ do chính người dùng đăng
exports.getMyItems = async (req, res) => {
  try {
    const userId = Number(req.user?.sub || req.user?.id);
    const [items] = await pool.query(`
      SELECT items.*, 
             t.id as transaction_id, 
             t.status as transaction_status, 
             t.pickup_address, 
             t.phone_number as transaction_phone, 
             t.proof_image_url,
             r.name as receiver_name, 
             r.avatar_url as receiver_avatar
      FROM items
      LEFT JOIN transactions t ON items.id = t.item_id AND t.status IN ('confirmed', 'delivering', 'completed')
      LEFT JOIN users r ON t.receiver_id = r.id
      WHERE items.user_id = ? AND items.status != 'deleted'
      ORDER BY items.created_at DESC
    `, [userId]);

    res.json({ success: true, data: items });
  } catch (error) {
    console.error('[getMyItems Error]', error);
    res.status(500).json({ success: false, message: 'Lỗi server khi lấy danh sách đồ của tôi' });
  }
};

// 5. Chỉnh sửa thông tin món đồ (KHÔNG cho phép sửa ảnh để bảo vệ định giá AI)
exports.updateItem = async (req, res) => {
  try {
    const userId = Number(req.user?.sub || req.user?.id);
    const itemId = req.params.id;
    const { title, category, condition_state, description, location } = req.body;

    const [existing] = await pool.query('SELECT * FROM items WHERE id = ?', [itemId]);
    if (existing.length === 0) {
      return res.status(404).json({ success: false, message: 'Món đồ không tồn tại' });
    }

    const item = existing[0];
    if (item.user_id !== userId) {
      return res.status(403).json({ success: false, message: 'Bạn không có quyền chỉnh sửa bài đăng này' });
    }

    if (item.status === 'completed') {
      return res.status(400).json({ success: false, message: 'Món đồ đã trao tặng thành công, không thể chỉnh sửa' });
    }

    await pool.query(`
      UPDATE items 
      SET title = COALESCE(?, title),
          category = COALESCE(?, category),
          condition_state = COALESCE(?, condition_state),
          description = COALESCE(?, description),
          location = COALESCE(?, location),
          updated_at = NOW()
      WHERE id = ?
    `, [title, category, condition_state, description, location, itemId]);

    invalidateAvailableItemsCache();

    const [updated] = await pool.query('SELECT * FROM items WHERE id = ?', [itemId]);

    // Cập nhật lại Vector Embedding cho món đồ nếu có thay đổi thông tin
    (async () => {
      try {
        const textToEmbed = buildItemEmbeddingText(updated[0]);
        const vector = await getEmbedding(textToEmbed);
        if (vector && Array.isArray(vector)) {
          await pool.query('UPDATE items SET embedding = ? WHERE id = ?', [JSON.stringify(vector), itemId]);
          invalidateAvailableItemsCache();
          console.log(`[Vector Embedding] Re-generated vector for updated item #${itemId}`);
        }
      } catch (err) {
        console.warn(`[Vector Embedding Update Warning] Failed for item #${itemId}:`, err?.message || err);
      }
    })();

    res.json({ success: true, message: 'Cập nhật bài đăng thành công!', data: updated[0] });

  } catch (error) {
    console.error('[updateItem Error]', error);
    res.status(500).json({ success: false, message: 'Lỗi server khi cập nhật bài đăng' });
  }
};

// 6. Xóa món đồ: Xóa vĩnh viễn khỏi CSDL và xóa file ảnh trên đĩa cứng
exports.deleteItem = async (req, res) => {
  try {
    const userId = Number(req.user?.sub || req.user?.id);
    const itemId = req.params.id;

    const [existing] = await pool.query('SELECT * FROM items WHERE id = ?', [itemId]);
    if (existing.length === 0) {
      return res.status(404).json({ success: false, message: 'Món đồ không tồn tại' });
    }

    const item = existing[0];
    if (item.user_id !== userId) {
      return res.status(403).json({ success: false, message: 'Bạn không có quyền xóa bài đăng này' });
    }

    if (item.status === 'completed') {
      return res.status(400).json({ success: false, message: 'Món đồ đã tặng thành công, không thể xóa để lưu giữ lịch sử' });
    }

    // 1. Xóa file ảnh trên Cloudinary hoặc trên ổ cứng local
    if (item.image_url) await deleteCloudOrDiskFile(item.image_url);
    if (item.detail_image_url) await deleteCloudOrDiskFile(item.detail_image_url);

    // 2. Xóa các dữ liệu liên quan trong DB
    try { await pool.query('DELETE FROM post_reports WHERE item_id = ? OR post_id = ?', [itemId, itemId]); } catch (_) {}
    try { await pool.query('DELETE FROM notifications WHERE data_id = ?', [itemId]); } catch (_) {}
    try { await pool.query('DELETE FROM item_requests WHERE item_id = ?', [itemId]); } catch (_) {}

    // 3. Xóa vĩnh viễn bản ghi bài đăng khỏi bảng items
    await pool.query('DELETE FROM items WHERE id = ?', [itemId]);
    invalidateAvailableItemsCache();

    res.json({ 
      success: true, 
      message: 'Đã xóa bài đăng và dữ liệu hình ảnh liên quan vĩnh viễn khỏi hệ thống.' 
    });

  } catch (error) {
    console.error('[deleteItem Error]', error);
    res.status(500).json({ success: false, message: 'Lỗi server khi xóa bài đăng' });
  }
};

// 7. Báo cáo bài đăng vi phạm (Report Item)
exports.reportItem = async (req, res) => {
  try {
    const userId = Number(req.user?.sub || req.user?.id);
    const itemId = Number(req.params.id);
    const reason = req.body?.reason;

    if (!reason || typeof reason !== 'string' || reason.trim().length === 0) {
      return res.status(400).json({ success: false, message: 'Vui lòng chọn hoặc nhập lý do báo cáo' });
    }

    const [items] = await pool.query('SELECT id, user_id, title, image_url FROM items WHERE id = ?', [itemId]);
    if (items.length === 0) {
      return res.status(404).json({ success: false, message: 'Món đồ không tồn tại' });
    }

    if (items[0].user_id === userId) {
      return res.status(400).json({ success: false, message: 'Bạn không thể tự báo cáo bài đăng của chính mình' });
    }

    const [existing] = await pool.query(
      'SELECT id FROM post_reports WHERE (item_id = ? OR post_id = ?) AND user_id = ? AND status = "pending"',
      [itemId, itemId, userId]
    );

    if (existing.length > 0) {
      return res.status(400).json({ success: false, message: 'Bạn đã gửi báo cáo cho món đồ này rồi. Ban quản trị đang xử lý.' });
    }

    let evidenceImageUrl = null;
    if (req.file && req.file.buffer) {
      evidenceImageUrl = await uploadImageBuffer(req.file.buffer, 'lacky/reports');
      if (!evidenceImageUrl) {
        return res.status(502).json({
          success: false,
          message: 'Không thể tải ảnh minh chứng lên. Vui lòng thử lại.',
        });
      }
    }

    await pool.query(
      'INSERT INTO post_reports (item_id, post_id, user_id, reported_user_id, item_title, item_image_url, reason, evidence_image_url, status) VALUES (?, ?, ?, ?, ?, ?, ?, ?, "pending")',
      [itemId, itemId, userId, items[0].user_id, items[0].title, items[0].image_url, reason.trim(), evidenceImageUrl]
    );

    // Gửi tín hiệu thông báo cho Admin qua Socket.IO nếu có
    try {
      const { getIO } = require('../utils/socket');
      const io = getIO();
      if (io) {
        io.emit('admin_new_alert', {
          type: 'report',
          reason: reason.trim(),
          sender_name: req.user.name || 'Người dùng',
          evidence_image_url: evidenceImageUrl
        });
      }
    } catch (_) {}

    res.json({
      success: true,
      message: 'Cảm ơn bạn. Báo cáo vi phạm đã được gửi tới Ban quản trị LắcKy để xác minh.'
    });
  } catch (error) {
    console.error('[reportItem Error]', error);
    res.status(500).json({ success: false, message: 'Lỗi server khi gửi báo cáo' });
  }
};
