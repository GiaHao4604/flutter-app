import React, { useState, useEffect, useCallback, useMemo } from 'react';
import { useNavigate } from 'react-router-dom';
import axiosClient from '../api/axiosClient';
import { getFullImageUrl, formatDateTime as formatDate } from '../utils/adminHelpers';
import PageHeader from '../components/common/PageHeader';
import ToastBanner from '../components/common/ToastBanner';
import ConfirmModal from '../components/common/ConfirmModal';
import { 
  Package, 
  Search, 
  RotateCcw, 
  Trash2, 
  CheckCircle2, 
  EyeOff, 
  Layers, 
  User, 
  MapPin, 
  Clock, 
  ChevronLeft, 
  ChevronRight,
  ShieldAlert,
  Tag,
  Sparkles,
  Repeat
} from 'lucide-react';
import '../styles/PostsPage.css';

const APP_CATEGORIES = [
  'Thời trang',
  'Điện tử',
  'Gia dụng',
  'Sách & Học tập',
  'Nội thất',
  'Đồ chơi & Mẹ bé',
  'Khác',
];

const formatCurrency = (val) => {
  const num = Number(val);
  if (!num || isNaN(num)) return 'Chưa định giá';
  return `${new Intl.NumberFormat('vi-VN').format(num)} đ`;
};

const renderPostStatusPill = (status) => {
  if (status === 'pending') {
    return (
      <span className="status-pill status-hidden">
        <EyeOff className="w-3.5 h-3.5 text-orange-600" />
        Đã ẩn
      </span>
    );
  }
  if (status === 'completed') {
    return (
      <span className="status-pill bg-teal-50 text-teal-700 border border-teal-200">
        <CheckCircle2 className="w-3.5 h-3.5 text-teal-600" />
        Đã trao tặng
      </span>
    );
  }
  return (
    <span className="status-pill status-active">
      <span className="w-2 h-2 rounded-full bg-emerald-500" />
      Đang hiển thị
    </span>
  );
};

const getCategoryStyle = (category = '') => {
  const cat = category.toLowerCase();
  if (cat.includes('điện thoại') || cat.includes('di động')) return 'cat-blue';
  if (cat.includes('máy tính') || cat.includes('laptop') || cat.includes('công nghệ')) return 'cat-purple';
  if (cat.includes('thời trang') || cat.includes('quần áo') || cat.includes('giày')) return 'cat-green';
  if (cat.includes('điện tử') || cat.includes('tai nghe') || cat.includes('âm thanh')) return 'cat-cyan';
  if (cat.includes('gia dụng') || cat.includes('quạt') || cat.includes('bếp')) return 'cat-green';
  return 'cat-gray';
};

const PostsPage = () => {
  const navigate = useNavigate();
  const [posts, setPosts] = useState([]);
  const [stats, setStats] = useState({
    total: 0,
    available: 0,
    pending: 0,
    completed: 0,
    deleted: 0,
  });
  const [categories, setCategories] = useState([]);
  const [isLoading, setIsLoading] = useState(true);

  // Filters State (Tinh gọn: Tìm kiếm, Danh mục, Trạng thái)
  const [search, setSearch] = useState('');
  const [selectedCategory, setSelectedCategory] = useState('all');
  const [selectedStatus, setSelectedStatus] = useState('available');

  // Pagination & Selected Post
  const [pageSize, setPageSize] = useState(5);
  const [currentPage, setCurrentPage] = useState(1);
  const [selectedPostId, setSelectedPostId] = useState(null);
  const [feedbackMsg, setFeedbackMsg] = useState(null);
  const [confirmState, setConfirmState] = useState(null);
  const [isProcessing, setIsProcessing] = useState(false);

  const showToast = (text, type = 'success') => {
    setFeedbackMsg({ text, type });
    setTimeout(() => setFeedbackMsg(null), 4000);
  };

  const fetchPosts = useCallback(async () => {
    try {
      setIsLoading(true);
      const params = {};
      if (search.trim()) params.search = search.trim();
      if (selectedCategory !== 'all') params.category = selectedCategory;
      if (selectedStatus !== 'all') params.status = selectedStatus;

      const res = await axiosClient.get('/api/admin/posts', { params });
      if (res?.success) {
        const data = Array.isArray(res.data) ? res.data : [];
        setPosts(data);
        if (res.stats) {
          setStats({
            total: res.stats.total || data.length,
            available: res.stats.available || data.filter(p => p.status === 'available').length,
            pending: res.stats.pending || data.filter(p => p.status === 'pending').length,
            completed: res.stats.completed || 0,
            deleted: res.stats.deleted || 0,
          });
        }
        if (res.categories) setCategories(res.categories);

        // Tự động chọn bài đầu tiên để hiển thị ở card chi tiết dưới
        if (data.length > 0 && (!selectedPostId || !data.some(p => p.id === selectedPostId))) {
          setSelectedPostId(data[0].id);
        }
      }
    } catch (err) {
      console.error('Lỗi khi tải bài đăng:', err);
    } finally {
      setIsLoading(false);
    }
  }, [search, selectedCategory, selectedStatus, selectedPostId]);

  useEffect(() => {
    fetchPosts();
  }, [fetchPosts]);

  const allCategories = useMemo(() => {
    const set = new Set(APP_CATEGORIES);
    categories.forEach((c) => {
      if (c?.category) set.add(c.category);
    });
    return Array.from(set);
  }, [categories]);

  // Phân trang
  const totalItems = posts.length;
  const totalPages = Math.ceil(totalItems / pageSize) || 1;
  const paginatedPosts = useMemo(() => {
    const start = (currentPage - 1) * pageSize;
    return posts.slice(start, start + pageSize);
  }, [posts, currentPage, pageSize]);

  // Bài đăng đang được chọn xem ở khung dưới
  const activePost = useMemo(() => {
    return posts.find(p => p.id === selectedPostId) || paginatedPosts[0] || posts[0] || null;
  }, [posts, selectedPostId, paginatedPosts]);

  // Hành động: Xóa vĩnh viễn bài đăng
  const handleDeletePost = (postId) => {
    setConfirmState({
      title: 'Xóa vĩnh viễn bài đăng',
      message: 'Bạn có chắc chắn muốn xóa bài đăng này khỏi hệ thống? Dữ liệu và hình ảnh sẽ được gỡ bỏ hoàn toàn.',
      confirmText: 'Xóa bài đăng',
      variant: 'danger',
      onConfirm: async () => {
        try {
          setIsProcessing(true);
          const res = await axiosClient.delete(`/api/admin/posts/${postId}`, {
            data: { reason: 'Quản trị viên xóa bài đăng' }
          });
          if (res?.success) {
            showToast('Đã xóa bài đăng thành công!');
            fetchPosts();
          }
        } catch (err) {
          showToast('Lỗi khi xóa bài đăng', 'error');
        } finally {
          setIsProcessing(false);
          setConfirmState(null);
        }
      },
    });
  };

  // Hành động: Gửi cảnh báo vi phạm tới người đăng
  const handleMarkViolation = async (post) => {
    const reason = prompt('Nhập nội dung cảnh báo vi phạm gửi tới người đăng:', 'Bài đăng có thông tin không chính xác hoặc vi phạm quy tắc cộng đồng LắcKy.');
    if (!reason) return;

    try {
      setIsProcessing(true);
      await axiosClient.post('/api/admin/notifications/broadcast', {
        target: 'single',
        userId: post.user_id,
        title: 'Cảnh báo vi phạm nội dung',
        body: `Về bài đăng "${post.title}": ${reason}`
      });
      showToast('Đã gửi cảnh báo vi phạm đến app người đăng!');
    } catch (err) {
      showToast(err.message || 'Lỗi khi gửi cảnh báo', 'error');
    } finally {
      setIsProcessing(false);
    }
  };

  // Làm mới bộ lọc (giữ cố định mặc định Đang hiển thị)
  const handleResetFilters = () => {
    setSearch('');
    setSelectedCategory('all');
    setSelectedStatus('available');
    setCurrentPage(1);
    fetchPosts();
  };

  return (
    <div className="posts-page-root">
      <ToastBanner feedback={feedbackMsg} />

      <ConfirmModal
        open={Boolean(confirmState)}
        title={confirmState?.title}
        message={confirmState?.message}
        confirmText={confirmState?.confirmText}
        variant={confirmState?.variant}
        isLoading={isProcessing}
        onConfirm={confirmState?.onConfirm}
        onCancel={() => setConfirmState(null)}
      />

      {/* 1. HEADER ĐỒNG BỘ */}
      <PageHeader
        title="Quản lý bài đăng"
        subtitle="Xem, kiểm duyệt và xử lý các bài đăng cho tặng trên hệ thống LắcKy"
        onRefresh={handleResetFilters}
        isLoading={isLoading}
      />

      {/* 3 Thẻ thống kê nhanh */}
      <div className="posts-top-stats-grid" style={{ gridTemplateColumns: 'repeat(3, minmax(0, 1fr))' }}>
        <div className="posts-stat-card">
          <div className="stat-icon-wrap bg-teal-50">
            <Package className="w-5 h-5 text-teal-700" />
          </div>
          <div className="stat-info-col">
            <span className="stat-number">{stats.total || 0}</span>
            <span className="stat-label-text">Tổng bài đăng</span>
          </div>
        </div>

        <div className="posts-stat-card">
          <div className="stat-icon-wrap stat-icon-green">
            <CheckCircle2 className="w-5 h-5 text-emerald-600" />
          </div>
          <div className="stat-info-col">
            <span className="stat-number text-emerald-600">{stats.available || 0}</span>
            <span className="stat-label-text label-green">Đang hiển thị</span>
          </div>
        </div>

        <div className="posts-stat-card">
          <div className="stat-icon-wrap bg-teal-50">
            <Repeat className="w-5 h-5 text-teal-700" />
          </div>
          <div className="stat-info-col">
            <span className="stat-number text-teal-700">{stats.completed || 0}</span>
            <span className="stat-label-text text-teal-700">Đã trao tặng</span>
          </div>
        </div>
      </div>

      {/* 2. THANH BỘ LỌC TINH GỌN (TÌM KIẾM + DANH MỤC + TRẠNG THÁI + NÚT LÀM MỚI) */}
      <div className="posts-filters-card">
        <div className="posts-filters-grid">
          {/* Ô 1: Tìm kiếm */}
          <div className="filter-field-group filter-field-search">
            <label className="filter-label-text">Tìm kiếm</label>
            <div className="filter-input-wrap">
              <Search className="filter-input-icon" />
              <input
                type="text"
                value={search}
                onChange={(e) => { setSearch(e.target.value); setCurrentPage(1); }}
                placeholder="Nhập tên món đồ, mô tả, người đăng..."
                className="filter-input-control"
              />
            </div>
          </div>

          {/* Ô 2: Danh mục */}
          <div className="filter-field-group filter-field-select">
            <label className="filter-label-text">Danh mục</label>
            <div className="filter-input-wrap">
              <Layers className="filter-input-icon" />
              <select
                value={selectedCategory}
                onChange={(e) => { setSelectedCategory(e.target.value); setCurrentPage(1); }}
                className="filter-select-control"
              >
                <option value="all">Tất cả danh mục</option>
                {allCategories.map((cat) => (
                  <option key={cat} value={cat}>{cat}</option>
                ))}
              </select>
            </div>
          </div>

          {/* Ô 3: Trạng thái */}
          <div className="filter-field-group filter-field-select">
            <label className="filter-label-text">Trạng thái</label>
            <div className="filter-input-wrap">
              <Tag className="filter-input-icon" />
              <select
                value={selectedStatus}
                onChange={(e) => { setSelectedStatus(e.target.value); setCurrentPage(1); }}
                className="filter-select-control"
              >
                <option value="available">🟢 Đang hiển thị</option>
                <option value="completed">✓ Đã trao tặng</option>
              </select>
            </div>
          </div>
        </div>
      </div>

      {/* 3. BẢNG DỮ LIỆU BÀI ĐĂNG (BỎ CỘT CHECKBOX VÔ DỤNG, BẢNG RỘNG VÀ ĐẸP) */}
      <div className="posts-table-card">
        <div className="posts-table-responsive">
          <table className="mock-posts-table">
            <thead>
              <tr>
                <th>Ảnh sản phẩm</th>
                <th>Thông tin bài đăng</th>
                <th>Danh mục</th>
                <th>Người đăng</th>
                <th>Thời gian đăng</th>
                <th>Trạng thái</th>
                <th style={{ textAlign: 'right' }}>Thao tác</th>
              </tr>
            </thead>
            <tbody>
              {isLoading ? (
                <tr>
                  <td colSpan="7" className="text-center py-16 text-slate-400">
                    <div className="flex flex-col items-center justify-center gap-2">
                      <RotateCcw className="w-6 h-6 animate-spin text-blue-600" />
                      <span className="text-sm">Đang tải danh sách bài đăng...</span>
                    </div>
                  </td>
                </tr>
              ) : paginatedPosts.length === 0 ? (
                <tr>
                  <td colSpan="7" className="text-center py-16 text-slate-400">
                    <Package className="w-10 h-10 mx-auto text-slate-300 mb-2" />
                    <p className="text-sm font-semibold text-slate-600">
                      Không tìm thấy bài đăng nào phù hợp
                    </p>
                    <p className="text-xs text-slate-400 mt-1">
                      Thử thay đổi từ khóa tìm kiếm hoặc chọn danh mục khác.
                    </p>
                  </td>
                </tr>
              ) : (
                paginatedPosts.map((post) => {
                  const imgUrl = getFullImageUrl(post.image_url);
                  const isSelected = post.id === (activePost?.id);
                  const isHidden = post.status === 'pending';
                  const dateObj = formatDate(post.created_at);
                  const username = post.author_email ? `@${post.author_email.split('@')[0]}` : '@user';

                  return (
                    <tr 
                      key={post.id}
                      onClick={() => setSelectedPostId(post.id)}
                      className={`mock-table-row ${isSelected ? 'row-selected' : ''}`}
                    >
                      {/* Cột Ảnh sản phẩm */}
                      <td>
                        {imgUrl ? (
                          <img 
                            src={imgUrl} 
                            alt={post.title} 
                            className="table-post-thumb"
                            onError={(e) => { e.target.style.display = 'none'; }}
                          />
                        ) : (
                          <div className="table-post-thumb flex items-center justify-center text-slate-300">
                            <Package className="w-6 h-6" />
                          </div>
                        )}
                      </td>

                      {/* Cột Thông tin bài đăng */}
                      <td>
                        <div className="max-w-[280px]">
                          <p className="font-bold text-slate-900 text-sm leading-snug line-clamp-1" title={post.title}>
                            {post.title}
                          </p>
                          <p className="text-xs text-slate-500 line-clamp-1 mt-0.5">
                            {post.description || 'Chưa có mô tả chi tiết...'}
                          </p>
                        </div>
                      </td>

                      {/* Cột Danh mục */}
                      <td>
                        <span className={`cat-pill ${getCategoryStyle(post.category)}`}>
                          {post.category || 'Khác'}
                        </span>
                      </td>

                      {/* Cột Người đăng */}
                      <td>
                        <div className="flex items-center gap-2.5">
                          <div className="w-8 h-8 rounded-full bg-slate-200 overflow-hidden flex items-center justify-center shrink-0 border border-slate-100">
                            {post.author_avatar ? (
                              <img 
                                src={getFullImageUrl(post.author_avatar)} 
                                alt={post.author_name} 
                                className="w-full h-full object-cover" 
                              />
                            ) : (
                              <span className="text-xs font-bold text-slate-600">
                                {post.author_name ? post.author_name.charAt(0).toUpperCase() : 'U'}
                              </span>
                            )}
                          </div>
                          <div className="min-w-0">
                            <p className="text-xs font-bold text-slate-800 truncate">{post.author_name || 'Người dùng'}</p>
                            <p className="text-[11px] text-slate-400 truncate">{username}</p>
                          </div>
                        </div>
                      </td>

                      {/* Cột Thời gian đăng */}
                      <td>
                        <div className="text-xs text-slate-600">
                          <p className="font-medium text-slate-700">{dateObj.date}</p>
                          <p className="text-[11px] text-slate-400">{dateObj.time}</p>
                        </div>
                      </td>

                      {/* Cột Trạng thái */}
                      <td>
                        {renderPostStatusPill(post.status)}
                      </td>

                      {/* Cột Thao tác */}
                      <td style={{ textAlign: 'right' }} onClick={(e) => e.stopPropagation()}>
                        <div className="table-action-group justify-end">
                          {post.status !== 'completed' ? (
                            <button 
                              onClick={() => handleDeletePost(post.id)}
                              disabled={isProcessing}
                              className="btn-table-action btn-action-delete"
                              title="Xóa vĩnh viễn bài đăng"
                            >
                              <Trash2 className="w-4 h-4" />
                            </button>
                          ) : (
                            <span className="text-xs text-slate-400">Đã đóng</span>
                          )}
                        </div>
                      </td>
                    </tr>
                  );
                })
              )}
            </tbody>
          </table>
        </div>

        {/* Thanh Phân Trang chân bảng */}
        <div className="posts-table-footer">
          <span>
            Hiển thị <strong>{(currentPage - 1) * pageSize + 1}</strong> – <strong>{Math.min(currentPage * pageSize, totalItems)}</strong> trên <strong>{totalItems}</strong> bài đăng
          </span>

          <div className="pagination-controls-row">
            <button
              onClick={() => setCurrentPage(p => Math.max(p - 1, 1))}
              disabled={currentPage === 1}
              className="page-num-btn"
              title="Trang trước"
            >
              <ChevronLeft className="w-4 h-4" />
            </button>

            {Array.from({ length: Math.min(totalPages, 5) }, (_, i) => {
              const page = i + 1;
              return (
                <button
                  key={page}
                  onClick={() => setCurrentPage(page)}
                  className={`page-num-btn ${currentPage === page ? 'active' : ''}`}
                >
                  {page}
                </button>
              );
            })}

            <button
              onClick={() => setCurrentPage(p => Math.min(p + 1, totalPages))}
              disabled={currentPage === totalPages}
              className="page-num-btn"
              title="Trang sau"
            >
              <ChevronRight className="w-4 h-4" />
            </button>

            <select
              value={pageSize}
              onChange={(e) => { setPageSize(Number(e.target.value)); setCurrentPage(1); }}
              className="page-size-select"
            >
              <option value={5}>5 / trang</option>
              <option value={10}>10 / trang</option>
              <option value={20}>20 / trang</option>
            </select>
          </div>
        </div>
      </div>

      {/* 4. KHỐI 2 CARD DƯỚI CÙNG (CÂN ĐỐI 70% / 30% - ĐÃ LOẠI BỎ CARD THỐNG KÊ TRÙNG LẶP) */}
      <div className="posts-bottom-grid">
        {/* CARD 1: CHI TIẾT BÀI ĐĂNG (CHIẾM 70% KHÔNG GIAN) */}
        <div className="bottom-card-box">
          <h3 className="bottom-card-title">Chi tiết bài đăng</h3>
          {activePost ? (
            <div className="detail-card-content">
              {/* Ảnh to bên trái */}
              {activePost.image_url ? (
                <img 
                  src={getFullImageUrl(activePost.image_url)} 
                  alt={activePost.title} 
                  className="detail-main-img"
                />
              ) : (
                <div className="detail-main-img flex items-center justify-center text-slate-300">
                  <Package className="w-12 h-12" />
                </div>
              )}

              {/* Thông tin bên phải */}
              <div className="detail-info-col">
                <div className="detail-item-title-row">
                  <h4 className="detail-item-title">{activePost.title}</h4>
                  {renderPostStatusPill(activePost.status)}
                </div>

                <div className="detail-meta-list">
                  <div className="detail-meta-item">
                    <Tag className="w-4 h-4 text-slate-400 shrink-0" />
                    <span><strong>Danh mục:</strong> {activePost.category || 'Khác'}</span>
                  </div>

                  <div className="detail-meta-item">
                    <User className="w-4 h-4 text-slate-400 shrink-0" />
                    <span><strong>Người đăng:</strong> {activePost.author_name || 'Người dùng'} ({activePost.author_email ? `@${activePost.author_email.split('@')[0]}` : '@user'})</span>
                  </div>

                  <div className="detail-meta-item">
                    <Clock className="w-4 h-4 text-slate-400 shrink-0" />
                    <span><strong>Thời gian đăng:</strong> {formatDate(activePost.created_at).full}</span>
                  </div>

                  <div className="detail-meta-item">
                    <MapPin className="w-4 h-4 text-slate-400 shrink-0" />
                    <span><strong>Vị trí:</strong> {activePost.location || 'Chưa cập nhật'}</span>
                  </div>

                  {activePost.ai_estimated_value && (
                    <div className="detail-meta-item text-teal-700 font-semibold">
                      <Sparkles className="w-4 h-4 text-teal-600 shrink-0" />
                      <span><strong>Định giá Gemini AI:</strong> {formatCurrency(activePost.ai_estimated_value)}</span>
                    </div>
                  )}
                </div>

                <p className="detail-desc-text">
                  {activePost.description || 'Chưa có mô tả chi tiết cho món đồ này.'}
                </p>
              </div>
            </div>
          ) : (
            <div className="py-12 text-center text-slate-400 text-xs">
              <Package className="w-8 h-8 mx-auto text-slate-300 mb-2" />
              <span>Chọn một bài đăng ở bảng trên để xem chi tiết</span>
            </div>
          )}
        </div>

        {/* CARD 2: HÀNH ĐỘNG KIỂM DUYỆT (CHIẾM 30% KHÔNG GIAN) */}
        <div className="bottom-card-box">
          <h3 className="bottom-card-title">Hành động kiểm duyệt</h3>
          {activePost ? (
            activePost.status === 'completed' ? (
              <div className="flex flex-col flex-1 justify-between gap-3">
                <div className="p-3.5 rounded-xl bg-teal-50 border border-teal-200 text-teal-900">
                  <div className="flex items-center gap-2 font-bold text-xs">
                    <CheckCircle2 className="w-4 h-4 text-teal-700 shrink-0" />
                    <span>Giao dịch đã hoàn tất</span>
                  </div>
                  <p className="text-[11px] text-teal-700 mt-1 leading-relaxed">
                    Món đồ này đã được trao tặng thành công và tự động đóng khỏi bảng tin. Dữ liệu được giữ lại để đối soát lịch sử giao dịch.
                  </p>
                </div>

                <button
                  type="button"
                  onClick={() => navigate(`/transactions?item_id=${activePost.id}`)}
                  className="quick-action-btn-item action-btn-blue-soft"
                >
                  <div className="action-btn-icon-wrap text-teal-700">
                    <Repeat className="w-5 h-5" />
                  </div>
                  <div>
                    <p className="action-btn-label">Xem lịch sử giao dịch</p>
                    <p className="action-btn-sublabel">Mở chi tiết biên bản & ảnh bàn giao</p>
                  </div>
                </button>
              </div>
            ) : (
            <div className="flex flex-col flex-1 justify-center gap-3">
              {/* Nút 1: Xóa bài đăng */}
              <button 
                onClick={() => handleDeletePost(activePost.id)}
                disabled={isProcessing}
                className="quick-action-btn-item action-btn-red-soft"
              >
                <div className="action-btn-icon-wrap text-rose-600">
                  <Trash2 className="w-5 h-5" />
                </div>
                <div>
                  <p className="action-btn-label">Xóa bài đăng</p>
                  <p className="action-btn-sublabel">Gỡ bỏ vĩnh viễn bài đăng</p>
                </div>
              </button>

              {/* Nút 2: Gửi cảnh báo vi phạm */}
              <button 
                onClick={() => handleMarkViolation(activePost)}
                disabled={isProcessing}
                className="quick-action-btn-item action-btn-orange-soft"
              >
                <div className="action-btn-icon-wrap text-orange-600">
                  <ShieldAlert className="w-5 h-5" />
                </div>
                <div>
                  <p className="action-btn-label">Cảnh báo vi phạm</p>
                  <p className="action-btn-sublabel">Gửi cảnh báo đến app người đăng</p>
                </div>
              </button>
            </div>
            )
          ) : (
            <div className="py-8 text-center text-slate-400 text-xs">
              <span>Chưa có bài đăng nào được chọn</span>
            </div>
          )}
        </div>
      </div>
    </div>
  );
};

export default PostsPage;
