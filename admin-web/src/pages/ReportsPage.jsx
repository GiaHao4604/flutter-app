import React, { useState, useEffect, useCallback } from 'react';
import axiosClient from '../api/axiosClient';
import { getFullImageUrl } from '../utils/adminHelpers';
import SafeImage from '../components/common/SafeImage';
import PageHeader from '../components/common/PageHeader';
import ToastBanner from '../components/common/ToastBanner';
import ConfirmModal from '../components/common/ConfirmModal';
import ImageLightbox from '../components/common/ImageLightbox';
import {
  ShieldAlert,
  Trash2,
  RotateCcw,
  Search,
  Package,
  X,
} from 'lucide-react';
import '../styles/ReportsPage.css';

const formatDate = (dateString) => {
  if (!dateString) return '---';
  const date = new Date(dateString);
  return date.toLocaleString('vi-VN', {
    hour: '2-digit',
    minute: '2-digit',
    day: '2-digit',
    month: '2-digit',
    year: 'numeric',
  });
};

const ReportsPage = () => {
  const [reports, setReports] = useState([]);
  const [isLoading, setIsLoading] = useState(true);
  const [search, setSearch] = useState('');
  const [lightboxImg, setLightboxImg] = useState(null);
  const [feedbackMsg, setFeedbackMsg] = useState(null);
  const [confirmState, setConfirmState] = useState(null);
  const [isProcessing, setIsProcessing] = useState(false);

  const showToast = (text, type = 'success') => {
    setFeedbackMsg({ text, type });
    setTimeout(() => setFeedbackMsg(null), 4000);
  };

  const fetchReports = useCallback(async () => {
    try {
      setIsLoading(true);
      const res = await axiosClient.get('/api/admin/reports');
      if (res?.success) {
        setReports(Array.isArray(res.data) ? res.data : []);
      }
    } catch (err) {
      console.error('Lỗi khi tải báo cáo vi phạm:', err);
      showToast('Không thể tải danh sách báo cáo vi phạm', 'error');
    } finally {
      setIsLoading(false);
    }
  }, []);

  useEffect(() => {
    fetchReports();
  }, [fetchReports]);

  // Xóa bài đăng vi phạm (biến mất khỏi cả App người dùng và danh sách Admin)
  const handleDeletePostAndReport = (report) => {
    setConfirmState({
      title: 'Xóa bài đăng vi phạm',
      message: `Xác nhận xóa bài đăng "${report.caption}"?\nBài đăng sẽ biến mất khỏi ứng dụng người dùng và báo cáo này cũng sẽ được gỡ khỏi Admin.`,
      confirmText: 'Xóa bài & Gỡ báo cáo',
      variant: 'danger',
      onConfirm: async () => {
        try {
          setIsProcessing(true);
          const res = await axiosClient.delete(`/api/admin/reports/${report.report_id}?deletePost=true`);
          showToast(res?.message || 'Đã xóa bài đăng vi phạm và gỡ báo cáo!');
          fetchReports();
        } catch (err) {
          showToast(err.message || 'Lỗi khi xóa bài vi phạm', 'error');
        } finally {
          setIsProcessing(false);
          setConfirmState(null);
        }
      },
    });
  };

  // Chỉ xóa báo cáo khỏi danh sách Admin (khi nội dung hợp lệ / báo nhầm)
  const handleDeleteReportOnly = (report) => {
    setConfirmState({
      title: 'Xóa báo cáo này',
      message: 'Xác nhận xóa báo cáo này khỏi danh sách Admin? Bài đăng gốc của người dùng vẫn được giữ nguyên.',
      confirmText: 'Xóa báo cáo',
      variant: 'warning',
      onConfirm: async () => {
        try {
          setIsProcessing(true);
          const res = await axiosClient.delete(`/api/admin/reports/${report.report_id}`);
          showToast(res?.message || 'Đã xóa báo cáo khỏi danh sách!');
          setReports((prev) => prev.filter((r) => r.report_id !== report.report_id));
        } catch (err) {
          showToast(err.message || 'Lỗi khi xóa báo cáo', 'error');
        } finally {
          setIsProcessing(false);
          setConfirmState(null);
        }
      },
    });
  };

  const filteredReports = reports.filter((r) => {
    if (!search.trim()) return true;
    const q = search.toLowerCase();
    const matchTitle = (r.caption || '').toLowerCase().includes(q);
    const matchReporter =
      (r.reporter_name || '').toLowerCase().includes(q) ||
      (r.reporter_email || '').toLowerCase().includes(q);
    const matchAuthor =
      (r.author_name || '').toLowerCase().includes(q) ||
      (r.author_email || '').toLowerCase().includes(q);
    const matchReason = (r.reason || '').toLowerCase().includes(q);
    return matchTitle || matchReporter || matchAuthor || matchReason;
  });

  return (
    <div className="reports-page-root">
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

      {/* 1. Header đồng bộ */}
      <PageHeader
        title="Báo cáo Vi phạm"
        subtitle="Xem xét các báo cáo và ảnh chứng minh do người dùng gửi lên"
        onRefresh={fetchReports}
        isLoading={isLoading}
      />

      {/* 2. Thanh tìm kiếm đơn giản */}
      <div className="reports-toolbar-card">
        <div className="reports-search-box" style={{ maxWidth: '460px', width: '100%' }}>
          <Search className="reports-search-icon" />
          <input
            type="text"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="Tìm theo món đồ, người gửi, người bị báo cáo, lý do..."
            className="reports-search-input"
          />
        </div>
      </div>

      {/* 3. Bảng danh sách Báo cáo & Ảnh chứng minh */}
      <div className="reports-table-card">
        <div className="reports-table-responsive">
          <table className="reports-table">
            <thead>
              <tr>
                <th>Món đồ / Sự việc</th>
                <th>Người gửi báo cáo</th>
                <th>Người bị báo cáo</th>
                <th>Nội dung khiếu nại</th>
                <th>Ảnh chứng minh</th>
                <th>Thời gian</th>
                <th className="text-right">Thao tác</th>
              </tr>
            </thead>
            <tbody>
              {isLoading ? (
                <tr>
                  <td colSpan="7" className="text-center py-16 text-slate-400">
                    <div className="flex flex-col items-center justify-center gap-2">
                      <RotateCcw className="w-6 h-6 animate-spin text-teal-600" />
                      <span className="text-sm">Đang tải danh sách báo cáo...</span>
                    </div>
                  </td>
                </tr>
              ) : filteredReports.length === 0 ? (
                <tr>
                  <td colSpan="7" className="text-center py-16 text-slate-400">
                    <ShieldAlert className="w-10 h-10 mx-auto text-slate-300 mb-2" />
                    <p className="text-sm font-semibold text-slate-600">
                      Hiện không có báo cáo vi phạm nào cần xem xét.
                    </p>
                  </td>
                </tr>
              ) : (
                filteredReports.map((report) => {
                  const itemImg = getFullImageUrl(report.item_image_url);
                  const evidenceImg = getFullImageUrl(report.evidence_image_url);

                  return (
                    <tr key={report.report_id} className="reports-table-row">
                      {/* Cột 1: Món đồ / Sự việc */}
                      <td>
                        <div className="report-post-col">
                          <SafeImage
                            key={`${report.report_id}-item`}
                            src={itemImg}
                            alt={report.caption}
                            className="report-thumb"
                            fallback={
                              <div className="report-thumb flex items-center justify-center bg-slate-100">
                                <Package className="w-4 h-4 text-slate-400" />
                              </div>
                            }
                          />
                          <div>
                            <p className="report-post-title" title={report.caption}>
                              {report.caption || 'Bài đăng trao tặng'}
                            </p>
                          </div>
                        </div>
                      </td>

                      {/* Cột 2: Người gửi báo cáo */}
                      <td>
                        <div>
                          <p className="font-semibold text-slate-800 text-xs">
                            {report.reporter_name || 'Người dùng ẩn danh'}
                          </p>
                          <p className="text-[11px] text-slate-500">{report.reporter_email || '---'}</p>
                        </div>
                      </td>

                      {/* Cột 3: Người bị báo cáo */}
                      <td>
                        <div>
                          <p className="font-semibold text-slate-800 text-xs">
                            {report.author_name || 'Chủ bài đăng'}
                          </p>
                          <p className="text-[11px] text-slate-500">{report.author_email || '---'}</p>
                        </div>
                      </td>

                      {/* Cột 4: Nội dung khiếu nại */}
                      <td>
                        <div className="report-reason-box">
                          <span className="report-reason-text">
                            {report.reason || 'Vi phạm tiêu chuẩn cộng đồng'}
                          </span>
                        </div>
                      </td>

                      {/* Cột 5: Ảnh chứng minh */}
                      <td>
                        <SafeImage
                          key={`${report.report_id}-evidence`}
                          src={evidenceImg}
                          alt="Ảnh chứng minh"
                          className="report-evidence-preview"
                          title="Nhấn để phóng to ảnh chứng minh"
                          onClick={() => setLightboxImg(evidenceImg)}
                          fallback={
                            <span className="text-xs text-slate-400 italic">
                              {evidenceImg ? 'Không tải được ảnh' : 'Không có ảnh'}
                            </span>
                          }
                        />
                      </td>

                      {/* Cột 6: Thời gian */}
                      <td>
                        <span className="text-xs text-slate-500 whitespace-nowrap">
                          {formatDate(report.report_date)}
                        </span>
                      </td>

                      {/* Cột 7: Thao tác */}
                      <td className="text-right">
                        <div className="flex items-center justify-end gap-2">
                          {report.post_id && (
                            <button
                              onClick={() => handleDeletePostAndReport(report)}
                              disabled={isProcessing}
                              className="report-btn report-btn-ban"
                              title="Xóa bài đăng khỏi ứng dụng và xóa báo cáo này"
                            >
                              <Trash2 className="w-3.5 h-3.5" />
                              <span>Xóa bài</span>
                            </button>
                          )}

                          <button
                            onClick={() => handleDeleteReportOnly(report)}
                            disabled={isProcessing}
                            className="report-btn report-btn-dismiss"
                            title="Chỉ xóa báo cáo khỏi danh sách Admin (giữ bài đăng)"
                          >
                            <X className="w-3.5 h-3.5" />
                            <span>Xóa báo cáo</span>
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

      {/* 4. MODAL PHÓNG TO ẢNH CHỨNG MINH */}
      <ImageLightbox
        src={lightboxImg}
        alt="Ảnh chứng minh báo cáo vi phạm"
        onClose={() => setLightboxImg(null)}
      />
    </div>
  );
};

export default ReportsPage;
