import React, { useState, useEffect, useCallback } from 'react';
import { useSearchParams, useNavigate } from 'react-router-dom';
import axiosClient from '../api/axiosClient';
import { getFullImageUrl } from '../utils/adminHelpers';
import PageHeader from '../components/common/PageHeader';
import ToastBanner from '../components/common/ToastBanner';
import ConfirmModal from '../components/common/ConfirmModal';
import ImageLightbox from '../components/common/ImageLightbox';
import SafeImage from '../components/common/SafeImage';
import { 
  Repeat, 
  Search, 
  RotateCcw, 
  Eye, 
  CheckCircle2, 
  Clock, 
  XCircle, 
  MapPin, 
  Phone, 
  Calendar, 
  Package, 
  ArrowRight, 
  Image as ImageIcon, 
  AlertTriangle, 
  Sparkles, 
  X,
  ExternalLink,
  ShieldCheck,
  UserCheck,
  History,
  Trash2
} from 'lucide-react';
import '../styles/TransactionsPage.css';

const formatCurrency = (val) => {
  if (!val || isNaN(val)) return '0 đ';
  return new Intl.NumberFormat('vi-VN', { style: 'currency', currency: 'VND' }).format(val);
};

const formatDate = (dateStr) => {
  if (!dateStr) return '---';
  const d = new Date(dateStr);
  return d.toLocaleString('vi-VN', {
    hour: '2-digit',
    minute: '2-digit',
    day: '2-digit',
    month: '2-digit',
    year: 'numeric',
  });
};

const TransactionsPage = () => {
  const [searchParams, setSearchParams] = useSearchParams();
  const navigate = useNavigate();
  const urlSearch = searchParams.get('search') || '';
  const urlItemId = searchParams.get('item_id') || '';
  const urlStatus = searchParams.get('status') || 'all';

  const [transactions, setTransactions] = useState([]);
  const [stats, setStats] = useState({
    total: 0,
    pending: 0,
    completed: 0,
    cancelled: 0,
    totalSavedValue: 0
  });
  const [isLoading, setIsLoading] = useState(true);
  const [search, setSearch] = useState(urlSearch);
  const [selectedStatus, setSelectedStatus] = useState(urlStatus);
  const [viewMode, setViewMode] = useState('grouped');

  // Modal State
  const [selectedTx, setSelectedTx] = useState(null);
  const [isDetailModalOpen, setIsDetailModalOpen] = useState(false);
  const [previewProofImage, setPreviewProofImage] = useState(null);
  const [cancelReason, setCancelReason] = useState('');
  const [isProcessing, setIsProcessing] = useState(false);
  const [feedbackMsg, setFeedbackMsg] = useState(null);
  const [confirmState, setConfirmState] = useState(null);

  // Đồng bộ URL params khi thay đổi
  useEffect(() => {
    const s = searchParams.get('search');
    if (s !== null && s !== search) {
      setSearch(s);
    }
    const st = searchParams.get('status');
    if (st && st !== selectedStatus) {
      setSelectedStatus(st);
    }
  }, [searchParams]);

  const fetchTransactions = useCallback(async () => {
    try {
      setIsLoading(true);
      const params = { mode: viewMode };
      if (search.trim()) params.search = search.trim();
      const currentItemId = searchParams.get('item_id');
      if (currentItemId) params.item_id = currentItemId;
      if (selectedStatus !== 'all') params.status = selectedStatus;

      const res = await axiosClient.get('/api/admin/transactions', { params });
      if (res?.success) {
        setTransactions(Array.isArray(res.data) ? res.data : []);
        if (res.stats) setStats(res.stats);
      }
    } catch (err) {
      console.error('Lỗi nạp danh sách giao dịch:', err);
    } finally {
      setIsLoading(false);
    }
  }, [search, selectedStatus, viewMode, searchParams]);

  useEffect(() => {
    fetchTransactions();
  }, [fetchTransactions]);

  const showToast = (msg, type = 'success') => {
    setFeedbackMsg({ text: msg, type });
    setTimeout(() => setFeedbackMsg(null), 4000);
  };

  const handleDeleteTransaction = (txId) => {
    setConfirmState({
      title: `Xóa giao dịch #${txId}`,
      message: `Bạn có chắc chắn muốn xóa vĩnh viễn giao dịch #${txId}?\nHành động này không thể hoàn tác.`,
      confirmText: 'Xóa giao dịch',
      variant: 'danger',
      onConfirm: async () => {
        try {
          setIsProcessing(true);
          const res = await axiosClient.delete(`/api/admin/transactions/${txId}`);
          if (res?.success) {
            showToast(res.message || 'Đã xóa giao dịch thành công!');
            fetchTransactions();
            setIsDetailModalOpen(false);
          }
        } catch (err) {
          showToast(err.message || 'Lỗi khi xóa giao dịch', 'error');
        } finally {
          setIsProcessing(false);
          setConfirmState(null);
        }
      },
    });
  };

  // Hủy giao dịch (khi phát hiện vi phạm / gian lận)
  const handleCancelTransaction = (txId) => {
    const reason = cancelReason || 'Quản trị viên hủy giao dịch do nghi ngờ gian lận hoặc vi phạm quy tắc';
    setConfirmState({
      title: `Hủy giao dịch #${txId}`,
      message: `Bạn có chắc chắn muốn hủy giao dịch #${txId}?\nMón đồ sẽ được mở lại trạng thái khả dụng cho người khác.`,
      confirmText: 'Hủy giao dịch',
      variant: 'danger',
      onConfirm: async () => {
        try {
          setIsProcessing(true);
          const res = await axiosClient.put(`/api/admin/transactions/${txId}/cancel`, { reason });
          if (res?.success) {
            showToast(res.message || 'Đã hủy giao dịch thành công!');
            fetchTransactions();
            setIsDetailModalOpen(false);
            setCancelReason('');
          }
        } catch (err) {
          showToast(err.message || 'Lỗi khi hủy giao dịch', 'error');
        } finally {
          setIsProcessing(false);
          setConfirmState(null);
        }
      },
    });
  };

  // Render nhãn trạng thái giao dịch
  const renderStatusBadge = (status) => {
    switch (status) {
      case 'completed':
        return (
          <span className="tx-status-pill status-completed">
            <CheckCircle2 className="w-3.5 h-3.5 text-emerald-600" />
            Đã trao tặng thành công
          </span>
        );
      case 'confirmed':
      case 'delivering':
      case 'scheduled':
        return (
          <span className="tx-status-pill status-pending">
            <Clock className="w-3.5 h-3.5 text-amber-600 animate-spin" />
            Đang hẹn bàn giao
          </span>
        );
      case 'cancelled':
        return (
          <span className="tx-status-pill status-cancelled">
            <XCircle className="w-3.5 h-3.5 text-rose-600" />
            Đã hủy giao dịch
          </span>
        );
      case 'requested':
        return (
          <span className="tx-status-pill status-requested">
            <Clock className="w-3.5 h-3.5 text-blue-600" />
            Chờ người cho duyệt
          </span>
        );
      default:
        return <span className="tx-status-pill status-pending">{status}</span>;
    }
  };

  return (
    <div className="tx-page-root">
      {/* Toast thông báo */}
      {feedbackMsg && (
        <div 
          className="fixed top-6 right-6 z-50 px-5 py-3 rounded-xl shadow-xl flex items-center gap-2.5 text-sm font-semibold animate-in slide-in-from-top duration-200"
          style={{
            backgroundColor: feedbackMsg.type === 'error' ? '#ffe4e6' : '#ecfdf5',
            color: feedbackMsg.type === 'error' ? '#9f1239' : '#065f46',
            border: `1px solid ${feedbackMsg.type === 'error' ? '#fecdd3' : '#a7f3d0'}`
          }}
        >
          {feedbackMsg.type === 'error' ? <AlertTriangle className="w-4 h-4" /> : <CheckCircle2 className="w-4 h-4" />}
          <span>{feedbackMsg.text}</span>
        </div>
      )}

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

      {/* 1. Header Trang */}
      <div className="tx-header-box">
        <div>
          <h1 className="tx-page-title">Quản lý Giao dịch & Minh chứng Bàn giao</h1>
          <p className="tx-page-subtitle">
            Giám sát toàn bộ tiến trình trao tặng đồ cũ, điểm hẹn và ảnh chụp thực tế Camera Proof chống gian lận
          </p>
        </div>
      </div>

      {/* 2. 4 Thẻ KPI Tương tác - Nhấn để lọc ngay */}
      <div className="tx-kpi-grid">
        {/* Nút 1: Tổng giao dịch */}
        <div 
          role="button"
          tabIndex={0}
          onClick={() => setSelectedStatus('all')}
          className={`tx-kpi-card ${selectedStatus === 'all' ? 'active-kpi-blue' : ''}`}
          title="Xem tất cả các cuộc trao tặng trên hệ thống"
        >
          <div className="kpi-icon-wrap kpi-icon-blue">
            <Repeat className="w-6 h-6" />
          </div>
          <div className="kpi-info-col">
            <span className="kpi-label">Tổng giao dịch</span>
            <div className="kpi-value-row">
              <span className="kpi-value">
                {viewMode === 'grouped' ? (stats.totalItems || transactions.length) : stats.total}
              </span>
              <span className="kpi-subtext">
                {viewMode === 'grouped' ? 'món đồ' : 'cuộc hẹn'}
              </span>
            </div>
          </div>
        </div>

        {/* Nút 2: Chờ duyệt (ở giữa Tổng giao dịch và Đang hẹn bàn giao) */}
        <div 
          role="button"
          tabIndex={0}
          onClick={() => setSelectedStatus('requested')}
          className={`tx-kpi-card ${selectedStatus === 'requested' ? 'active-kpi-indigo' : ''}`}
          title="Lọc các yêu cầu nhận đồ đang chờ người cho duyệt"
        >
          <div className="kpi-icon-wrap kpi-icon-indigo">
            <UserCheck className="w-6 h-6" />
          </div>
          <div className="kpi-info-col">
            <span className="kpi-label text-indigo-700">Chờ duyệt</span>
            <div className="kpi-value-row">
              <span className="kpi-value text-indigo-700">{stats.requested || 0}</span>
              <span className="kpi-subtext">chờ phản hồi</span>
            </div>
          </div>
        </div>

        {/* Nút 3: Đang hẹn lấy */}
        <div 
          role="button"
          tabIndex={0}
          onClick={() => setSelectedStatus('pending')}
          className={`tx-kpi-card ${selectedStatus === 'pending' ? 'active-kpi-amber' : ''}`}
          title="Lọc các cuộc hẹn đang được tiến hành bàn giao"
        >
          <div className="kpi-icon-wrap kpi-icon-amber">
            <Clock className="w-6 h-6" />
          </div>
          <div className="kpi-info-col">
            <span className="kpi-label">Đang hẹn bàn giao</span>
            <div className="kpi-value-row">
              <span className="kpi-value text-amber-600">{stats.pending}</span>
              <span className="kpi-subtext">đang diễn ra</span>
            </div>
          </div>
        </div>

        {/* Nút 3: Đã trao tặng thành công */}
        <div 
          role="button"
          tabIndex={0}
          onClick={() => setSelectedStatus('completed')}
          className={`tx-kpi-card ${selectedStatus === 'completed' ? 'active-kpi-emerald' : ''}`}
          title="Lọc các giao dịch đã hoàn tất và có ảnh Camera Proof"
        >
          <div className="kpi-icon-wrap kpi-icon-emerald">
            <CheckCircle2 className="w-6 h-6" />
          </div>
          <div className="kpi-info-col">
            <span className="kpi-label">Đã trao tặng thành công</span>
            <div className="kpi-value-row">
              <span className="kpi-value text-emerald-600">{stats.completed}</span>
              <span className="kpi-subtext">có ảnh Proof</span>
            </div>
          </div>
        </div>
      </div>

      {/* 3. Thanh tìm kiếm và bộ lọc */}
      <div className="tx-toolbar-card">
        <div className="toolbar-left-group">
          {/* Ô tìm kiếm */}
          <div className="tx-search-box">
            <Search className="w-4 h-4 search-icon-left" />
            <input
              type="text"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              placeholder="Tìm theo tên món đồ, người cho, người nhận, địa chỉ hẹn..."
              className="tx-search-input"
            />
          </div>

          {/* Lọc theo Trạng thái */}
          <select
            value={selectedStatus}
            onChange={(e) => setSelectedStatus(e.target.value)}
            className="toolbar-filter-select"
          >
            <option value="all">Tất cả trạng thái</option>
            <option value="requested">⚪ Chờ duyệt</option>
            <option value="pending">🟡 Đang hẹn bàn giao</option>
            <option value="completed">🟢 Đã trao tặng thành công</option>
          </select>
        </div>
      </div>

      {/* Banner thông báo nếu đang lọc theo một món đồ cụ thể từ trang Bài đăng */}
      {(search.trim() || searchParams.get('item_id')) && (
        <div className="flex items-center justify-between gap-3 px-4 py-2.5 mb-4 bg-teal-50 border border-teal-200 rounded-xl text-xs text-teal-900 animate-in fade-in">
          <div className="flex items-center gap-2">
            <Package className="w-4 h-4 text-teal-600 shrink-0" />
            <span>
              {search ? <>Đang hiển thị lịch sử trao tặng của món đồ: <strong>{search}</strong></> : 'Đang hiển thị lịch sử trao tặng của món đồ đã chọn'}
            </span>
          </div>
          <button
            type="button"
            onClick={() => {
              setSearch('');
              setSearchParams({});
            }}
            className="text-xs font-bold text-teal-700 hover:text-teal-950 underline shrink-0 cursor-pointer"
          >
            Xem tất cả giao dịch
          </button>
        </div>
      )}

      {/* 4. Bảng danh sách giao dịch */}
      <div className="tx-table-card">
        <div className="tx-table-responsive">
          <table className="tx-table">
            <thead>
              <tr>
                <th>Món đồ</th>
                <th>Tiến trình Cho → Nhận</th>
                <th>Điểm hẹn & SĐT</th>
                <th>Minh chứng bàn giao (Proof)</th>
                <th>Thời gian</th>
                <th>Trạng thái</th>
                <th className="text-right">Hành động</th>
              </tr>
            </thead>
            <tbody>
              {isLoading ? (
                <tr>
                  <td colSpan="7" className="text-center py-16 text-slate-400">
                    <div className="flex flex-col items-center justify-center gap-2">
                      <RotateCcw className="w-6 h-6 animate-spin text-teal-600" />
                      <span className="text-sm">Đang tải lịch sử giao dịch...</span>
                    </div>
                  </td>
                </tr>
              ) : transactions.length === 0 ? (
                <tr>
                  <td colSpan="7" className="text-center py-16 text-slate-400">
                    <Repeat className="w-10 h-10 mx-auto text-slate-300 mb-2" />
                    <p className="text-sm font-semibold text-slate-600">Không tìm thấy giao dịch nào</p>
                    <p className="text-xs text-slate-400 mt-1">Thử thay đổi từ khóa tìm kiếm hoặc chọn bộ lọc trạng thái khác.</p>
                  </td>
                </tr>
              ) : (
                transactions.map((tx) => {
                  const itemImg = getFullImageUrl(tx.item_image);
                  const proofImg = getFullImageUrl(tx.proof_image_url);

                  return (
                    <tr key={tx.id} className="tx-table-row">
                      {/* Mã GD & Món đồ */}
                      <td>
                        <div className="tx-item-col">
                          <div className="tx-thumbnail-box">
                            {itemImg ? (
                              <img src={itemImg} alt={tx.item_title} className="tx-thumbnail-img" />
                            ) : (
                              <Package className="w-5 h-5 text-slate-400" />
                            )}
                          </div>
                          <div>
                            <div className="flex items-center gap-1.5 flex-wrap">
                              <span className="tx-item-title" title={tx.item_title}>
                                {tx.item_title || 'Món đồ đã xóa'}
                              </span>
                            </div>

                            {viewMode === 'grouped' && tx.total_attempts > 1 && (
                              <div 
                                className="inline-flex items-center gap-1 mt-1 px-2 py-0.5 rounded-full text-[11px] font-semibold bg-amber-50 text-amber-800 border border-amber-200 cursor-pointer hover:bg-amber-100 transition-colors"
                                onClick={(e) => {
                                  e.stopPropagation();
                                  setSelectedTx(tx);
                                  setIsDetailModalOpen(true);
                                }}
                                title="Click để xem chi tiết lịch sử tất cả các lần hẹn"
                              >
                                <History className="w-3 h-3 text-amber-600" />
                                <span>{tx.total_attempts} lượt hẹn ({tx.cancelled_attempts} lần hủy)</span>
                              </div>
                            )}
                          </div>
                        </div>
                      </td>

                      {/* Tiến trình Cho -> Nhận */}
                      <td>
                        <div className="tx-flow-col">
                          {/* Người cho */}
                          <div className="tx-party-wrap" title={`Người cho: ${tx.giver_name}`}>
                            <div className="tx-avatar giver-avatar overflow-hidden">
                              <SafeImage
                                src={getFullImageUrl(tx.giver_avatar)}
                                alt={tx.giver_name}
                                className="w-full h-full object-cover"
                                fallback={<span>{tx.giver_name ? tx.giver_name.charAt(0).toUpperCase() : 'G'}</span>}
                              />
                            </div>
                            <div className="min-w-0">
                              <p className="tx-party-name truncate max-w-[120px]">{tx.giver_name || 'Người cho'}</p>
                              <span className="inline-block whitespace-nowrap text-[10px] text-teal-700 font-semibold bg-teal-50 px-1.5 py-0.5 rounded">
                                Cho tặng
                              </span>
                            </div>
                          </div>

                          <ArrowRight className="w-3.5 h-3.5 text-slate-400 shrink-0" />

                          {/* Người nhận */}
                          <div className="tx-party-wrap" title={`Người nhận: ${tx.receiver_name}`}>
                            <div className="tx-avatar receiver-avatar overflow-hidden">
                              <SafeImage
                                src={getFullImageUrl(tx.receiver_avatar)}
                                alt={tx.receiver_name}
                                className="w-full h-full object-cover"
                                fallback={<span>{tx.receiver_name ? tx.receiver_name.charAt(0).toUpperCase() : 'R'}</span>}
                              />
                            </div>
                            <div className="min-w-0">
                              <p className="tx-party-name truncate max-w-[120px]">{tx.receiver_name || 'Người nhận'}</p>
                              <span className="inline-block whitespace-nowrap text-[10px] text-blue-700 font-semibold bg-blue-50 px-1.5 py-0.5 rounded">
                                Nhận đồ
                              </span>
                            </div>
                          </div>
                        </div>
                      </td>

                      {/* Điểm hẹn & SĐT */}
                      <td>
                        <div className="tx-pickup-col">
                          <div className="flex items-center gap-1 text-slate-700 font-medium">
                            <MapPin className="w-3.5 h-3.5 text-slate-400 shrink-0" />
                            <span className="truncate max-w-[190px]" title={tx.pickup_address}>
                              {tx.pickup_address || 'Chưa hẹn địa điểm'}
                            </span>
                          </div>
                          {tx.phone_number && (
                            <div className="flex items-center gap-1 text-slate-500 text-xs mt-0.5">
                              <Phone className="w-3 h-3 text-slate-400" />
                              <span>{tx.phone_number}</span>
                            </div>
                          )}
                        </div>
                      </td>

                      {/* Minh chứng bàn giao Camera Proof */}
                      <td>
                        {proofImg ? (
                          <div 
                            className="tx-proof-preview-box group"
                            onClick={() => setPreviewProofImage(proofImg)}
                            title="Click để phóng to ảnh Camera Proof xác thực"
                          >
                            <img src={proofImg} alt="Proof" className="tx-proof-thumb" />
                            <div className="tx-proof-overlay">
                              <Eye className="w-3.5 h-3.5 text-white" />
                            </div>
                            <span className="tx-verified-chip">
                              <ShieldCheck className="w-3 h-3 text-emerald-600" />
                              Đã xác thực
                            </span>
                          </div>
                        ) : (
                          <span className="text-xs text-slate-400 italic">Chưa có ảnh Proof</span>
                        )}
                      </td>

                      {/* Thời gian */}
                      <td>
                        <div className="text-xs text-slate-600">
                          <p>{formatDate(tx.completed_at || tx.confirmed_at || tx.created_at)}</p>
                        </div>
                      </td>

                      {/* Trạng thái */}
                      <td>
                        {renderStatusBadge(tx.status)}
                      </td>

                      {/* Hành động */}
                      <td className="text-right">
                        <div className="flex items-center justify-end gap-1.5">
                          <button
                            onClick={() => {
                              setSelectedTx(tx);
                              setIsDetailModalOpen(true);
                            }}
                            className="tx-action-btn"
                            title="Xem chi tiết giao dịch"
                          >
                            <Eye className="w-4 h-4 text-teal-600" />
                          </button>

                          {tx.status !== 'completed' && tx.status !== 'cancelled' && (
                            <button
                              onClick={() => {
                                setSelectedTx(tx);
                                setIsDetailModalOpen(true);
                              }}
                              className="tx-action-btn text-rose-600 hover:bg-rose-50"
                              title="Hủy giao dịch nếu có vi phạm"
                            >
                              <XCircle className="w-4 h-4" />
                            </button>
                          )}

                          <button
                            onClick={() => handleDeleteTransaction(tx.id)}
                            className="tx-action-btn text-slate-500 hover:text-rose-600 hover:bg-rose-50"
                            title="Xóa giao dịch"
                          >
                            <Trash2 className="w-4 h-4" />
                          </button>
                        </div>
                      </td>
                    </tr>
                  );
                })
              )}
            </tbody>
          </table>
        </div>
      </div>

      {/* 5. MODAL XEM CHI TIẾT GIAO DỊCH & MINH CHỨNG PROOF */}
      {isDetailModalOpen && selectedTx && (
        <div className="modal-backdrop-blur" onClick={() => setIsDetailModalOpen(false)}>
          <div className="tx-modal-container" onClick={(e) => e.stopPropagation()}>
            {/* Header */}
            <div className="modal-header-section">
              <div>
                <span className="text-xs font-bold text-teal-700 uppercase tracking-wider">
                  Chi tiết giao dịch trao tặng
                </span>
                <h2 className="modal-title-text mt-0.5">{selectedTx.item_title}</h2>
              </div>
              <div className="flex items-center gap-2">
                {selectedTx.item_id && (
                  <button
                    type="button"
                    onClick={() => {
                      setIsDetailModalOpen(false);
                      navigate(`/posts?search=${encodeURIComponent(selectedTx.item_title)}`);
                    }}
                    className="inline-flex items-center gap-1.5 px-3 py-1.5 bg-slate-100 hover:bg-slate-200 text-slate-700 text-xs font-semibold rounded-lg border border-slate-300 transition-colors cursor-pointer"
                    title="Mở xem bài đăng gốc tại trang Bài đăng"
                  >
                    <Package className="w-3.5 h-3.5 text-teal-600" />
                    <span>Xem bài đăng gốc ↗</span>
                  </button>
                )}
                <button onClick={() => setIsDetailModalOpen(false)} className="modal-close-btn">
                  <X className="w-5 h-5" />
                </button>
              </div>
            </div>

            {/* Body */}
            <div className="modal-body-scrollable">
              {/* Khối Ảnh Minh Chứng Bàn Giao Thực Tế (Camera Proof) */}
              {selectedTx.proof_image_url ? (
                <div className="tx-modal-proof-card">
                  <div className="flex items-center gap-2 mb-2">
                    <ShieldCheck className="w-5 h-5 text-emerald-600" />
                    <span className="text-xs font-bold text-emerald-900 uppercase tracking-wide">
                      Minh chứng bàn giao thực tế (Camera Proof Photo)
                    </span>
                  </div>
                  <div
                    className="tx-modal-proof-img-wrap"
                    onClick={() => setPreviewProofImage(getFullImageUrl(selectedTx.proof_image_url))}
                    title="Nhấn để phóng to ảnh"
                  >
                    <img 
                      src={getFullImageUrl(selectedTx.proof_image_url)} 
                      alt="Camera Proof" 
                      className="tx-modal-proof-img"
                    />
                  </div>
                  <p className="text-[11px] text-slate-500 mt-2 text-center">
                    Ảnh chụp trực tiếp từ Camera của người nhận khi cầm trên tay món đồ lúc bàn giao (nhấn vào ảnh để phóng to).
                  </p>
                </div>
              ) : (
                <div className="p-4 bg-amber-50 border border-amber-200 rounded-xl text-xs text-amber-800 flex items-center gap-2">
                  <Clock className="w-4 h-4 text-amber-600 shrink-0" />
                  <span>Giao dịch này đang trong quá trình hẹn gặp và chưa có ảnh chụp bàn giao thực tế.</span>
                </div>
              )}

              {/* Thông tin 2 bên trao nhận */}
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                {/* Người Cho */}
                <div className="p-3.5 bg-slate-50 border border-slate-200 rounded-xl">
                  <span className="text-[11px] font-bold text-teal-700 uppercase">Bên trao tặng (Người cho)</span>
                  <div className="flex items-center gap-2.5 mt-2">
                    <div className="w-9 h-9 rounded-full bg-teal-600 text-white font-bold flex items-center justify-center text-xs overflow-hidden shrink-0">
                      <SafeImage
                        src={getFullImageUrl(selectedTx.giver_avatar)}
                        alt={selectedTx.giver_name}
                        className="w-full h-full object-cover"
                        fallback={<span>{selectedTx.giver_name ? selectedTx.giver_name.charAt(0).toUpperCase() : 'G'}</span>}
                      />
                    </div>
                    <div>
                      <p className="text-xs font-bold text-slate-900">{selectedTx.giver_name || 'Người cho'}</p>
                      <p className="text-[11px] text-slate-500">{selectedTx.giver_email || '---'}</p>
                    </div>
                  </div>
                </div>

                {/* Người Nhận */}
                <div className="p-3.5 bg-slate-50 border border-slate-200 rounded-xl">
                  <span className="text-[11px] font-bold text-blue-700 uppercase">Bên nhận đồ</span>
                  <div className="flex items-center gap-2.5 mt-2">
                    <div className="w-9 h-9 rounded-full bg-blue-600 text-white font-bold flex items-center justify-center text-xs overflow-hidden shrink-0">
                      <SafeImage
                        src={getFullImageUrl(selectedTx.receiver_avatar)}
                        alt={selectedTx.receiver_name}
                        className="w-full h-full object-cover"
                        fallback={<span>{selectedTx.receiver_name ? selectedTx.receiver_name.charAt(0).toUpperCase() : 'R'}</span>}
                      />
                    </div>
                    <div>
                      <p className="text-xs font-bold text-slate-900">{selectedTx.receiver_name || 'Người nhận'}</p>
                      <p className="text-[11px] text-slate-500">{selectedTx.receiver_email || '---'}</p>
                    </div>
                  </div>
                </div>
              </div>

              {/* Thông tin điểm hẹn */}
              <div className="p-3.5 bg-slate-50 border border-slate-200 rounded-xl space-y-2 text-xs">
                <div>
                  <span className="font-bold text-slate-500">Địa chỉ hẹn gặp: </span>
                  <span className="text-slate-800 font-semibold">{selectedTx.pickup_address || 'Chưa cập nhật'}</span>
                </div>
                {selectedTx.phone_number && (
                  <div>
                    <span className="font-bold text-slate-500">Số điện thoại liên lạc: </span>
                    <span className="text-slate-800 font-semibold">{selectedTx.phone_number}</span>
                  </div>
                )}
                {selectedTx.pickup_note && (
                  <div>
                    <span className="font-bold text-slate-500">Ghi chú hẹn gặp: </span>
                    <span className="text-slate-700 italic">{selectedTx.pickup_note}</span>
                  </div>
                )}
                <div>
                  <span className="font-bold text-slate-500">Trạng thái: </span>
                  <span>{renderStatusBadge(selectedTx.status)}</span>
                </div>
              </div>

              {/* Timeline Lịch sử các lần hẹn */}
              {selectedTx.history && selectedTx.history.length > 0 && (
                <div className="p-4 bg-slate-50 border border-slate-200 rounded-xl">
                  <div className="flex items-center justify-between mb-3">
                    <div className="flex items-center gap-2">
                      <History className="w-4 h-4 text-teal-700" />
                      <span className="text-xs font-bold text-slate-800 uppercase tracking-wide">
                        Lịch sử các lần hẹn ({selectedTx.history.length} lượt)
                      </span>
                    </div>
                    <span className="text-[11px] text-slate-400">Mới nhất xếp trên</span>
                  </div>

                  <div className="space-y-3 relative before:absolute before:top-3 before:bottom-3 before:left-[11px] before:w-[2px] before:bg-slate-200">
                    {selectedTx.history.map((h, idx) => {
                      const isCurrent = idx === 0;
                      const isCancelled = h.status === 'cancelled';
                      const isCompleted = h.status === 'completed';

                      return (
                        <div key={h.id} className="relative flex items-start gap-3 pl-0.5">
                          {/* Dot / Thứ tự lượt hẹn */}
                          <div
                            className={`w-6 h-6 rounded-full flex items-center justify-center shrink-0 z-10 text-[10px] font-bold border-2 ${
                              isCompleted
                                ? 'bg-emerald-500 border-emerald-100 text-white'
                                : isCancelled
                                ? 'bg-rose-500 border-rose-100 text-white'
                                : 'bg-teal-600 border-teal-100 text-white'
                            }`}
                          >
                            {selectedTx.history.length - idx}
                          </div>

                          {/* Content Box */}
                          <div className={`flex-1 p-3 rounded-xl border text-xs ${
                            isCurrent
                              ? 'bg-white border-teal-200 shadow-xs'
                              : 'bg-white/70 border-slate-200 text-slate-600'
                          }`}>
                            <div className="flex items-center justify-between gap-2 flex-wrap mb-1.5">
                              <div className="flex items-center gap-1.5">
                                <span className="font-bold text-slate-800">
                                  Lần hẹn {selectedTx.history.length - idx}
                                </span>
                                {isCurrent && (
                                  <span className="px-1.5 py-0.2 rounded text-[10px] font-bold bg-teal-100 text-teal-800">
                                    Hiện tại
                                  </span>
                                )}
                              </div>
                              <div>{renderStatusBadge(h.status)}</div>
                            </div>

                            <div className="text-[11px] text-slate-600 space-y-1">
                              <div className="flex items-center gap-1">
                                <span className="text-slate-400">Người nhận:</span>
                                <span className="font-semibold text-slate-800">{h.receiver_name || 'abc'}</span>
                                {h.phone_number && (
                                  <span className="text-slate-500"> • SĐT: {h.phone_number}</span>
                                )}
                              </div>
                              {h.pickup_address && (
                                <div className="flex items-start gap-1">
                                  <MapPin className="w-3 h-3 text-slate-400 shrink-0 mt-0.5" />
                                  <span className="text-slate-800 font-medium">{h.pickup_address}</span>
                                </div>
                              )}
                              {h.pickup_note && (
                                <p className="italic text-slate-500 bg-slate-50 p-1.5 rounded border border-slate-100">
                                  "{h.pickup_note}"
                                </p>
                              )}
                              <p className="text-[10px] text-slate-400 mt-1">
                                Thời gian: {formatDate(h.completed_at || h.confirmed_at || h.created_at)}
                              </p>
                            </div>
                          </div>
                        </div>
                      );
                    })}
                  </div>
                </div>
              )}

              {/* Ô nhập lý do nếu Admin hủy */}
              {selectedTx.status !== 'completed' && selectedTx.status !== 'cancelled' && (
                <div>
                  <label className="text-xs font-bold text-slate-700 uppercase tracking-wider mb-1 block">
                    Lý do can thiệp hủy giao dịch (nếu có gian lận):
                  </label>
                  <input
                    type="text"
                    value={cancelReason}
                    onChange={(e) => setCancelReason(e.target.value)}
                    placeholder="Ví dụ: Người nhận không đến lấy đúng hẹn, địa chỉ giả mạo..."
                    className="w-full text-xs p-2.5 rounded-lg border border-slate-300 focus:outline-none focus:border-rose-500"
                  />
                </div>
              )}
            </div>

            {/* Footer Modal */}
            <div className="modal-footer-section">
              <button
                type="button"
                onClick={() => setIsDetailModalOpen(false)}
                className="modal-btn-cancel"
              >
                Đóng
              </button>

              {selectedTx.status !== 'completed' && selectedTx.status !== 'cancelled' && (
                <button
                  type="button"
                  disabled={isProcessing}
                  onClick={() => handleCancelTransaction(selectedTx.id)}
                  className="modal-btn-ban"
                >
                  <XCircle className="w-4 h-4" />
                  <span>Hủy giao dịch này</span>
                </button>
              )}
            </div>
          </div>
        </div>
      )}
    </div>
  );
};

export default TransactionsPage;
