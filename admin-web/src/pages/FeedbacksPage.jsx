import React, { useState, useEffect, useCallback, useMemo } from 'react';
import axiosClient from '../api/axiosClient';
import { getFullImageUrl } from '../utils/adminHelpers';
import SafeImage from '../components/common/SafeImage';
import PageHeader from '../components/common/PageHeader';
import ToastBanner from '../components/common/ToastBanner';
import ConfirmModal from '../components/common/ConfirmModal';
import ImageLightbox from '../components/common/ImageLightbox';
import {
  MessageSquare,
  RotateCcw,
  Search,
  Trash2,
  CheckCircle,
  Clock,
  Send,
  Star,
  Image as ImageIcon,
  Mail,
  Phone,
  Sparkles,
  Edit3,
} from 'lucide-react';
import '../styles/FeedbacksPage.css';

const QUICK_REPLIES = [
  {
    label: 'Cảm ơn góp ý',
    text: 'Cảm ơn bạn đã đóng góp ý kiến cho LắcKy! Chúng tôi đã ghi nhận và sẽ cải thiện trải nghiệm tốt hơn.',
  },
  {
    label: 'Đang xử lý lỗi',
    text: 'Cảm ơn bạn đã báo lỗi! Đội ngũ kỹ thuật của chúng tôi đã tiếp nhận và đang tiến hành khắc phục sớm nhất.',
  },
  {
    label: 'Đã khắc phục',
    text: 'Sự cố bạn phản ánh đã được chúng tôi khắc phục thành công. Bạn vui lòng kiểm tra lại ứng dụng nhé!',
  },
];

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

const getTopicClass = (topic = '') => {
  if (topic.includes('Báo lỗi')) return 'topic-bug';
  if (topic.includes('Đề xuất')) return 'topic-feature';
  if (topic.includes('Giao diện')) return 'topic-ui';
  return 'topic-other';
};

const FeedbacksPage = () => {
  const [feedbacks, setFeedbacks] = useState([]);
  const [isLoading, setIsLoading] = useState(true);
  const [activeTab, setActiveTab] = useState('pending'); // 'pending' | 'responded'
  const [topicFilter, setTopicFilter] = useState('all');
  const [search, setSearch] = useState('');

  const [selectedId, setSelectedId] = useState(null);
  const [replyText, setReplyText] = useState('');
  const [isEditingReply, setIsEditingReply] = useState(false);
  const [isSubmitting, setIsSubmitting] = useState(false);

  const [lightboxImg, setLightboxImg] = useState(null);
  const [feedbackMsg, setFeedbackMsg] = useState(null);
  const [confirmState, setConfirmState] = useState(null);

  const showToast = (text, type = 'success') => {
    setFeedbackMsg({ text, type });
    setTimeout(() => setFeedbackMsg(null), 4000);
  };

  const fetchFeedbacks = useCallback(async () => {
    try {
      setIsLoading(true);
      const res = await axiosClient.get('/api/feedbacks/admin');
      if (res?.success) {
        setFeedbacks(Array.isArray(res.data) ? res.data : []);
      }
    } catch (err) {
      console.error('Lỗi khi tải ý kiến đóng góp:', err);
      showToast('Không thể tải danh sách ý kiến đóng góp', 'error');
    } finally {
      setIsLoading(false);
    }
  }, []);

  useEffect(() => {
    fetchFeedbacks();
  }, [fetchFeedbacks]);

  const pendingCount = feedbacks.filter((f) => f.status === 'pending').length;
  const respondedCount = feedbacks.filter((f) => f.status === 'responded').length;

  const filteredFeedbacks = useMemo(() => {
    return feedbacks.filter((f) => {
      if (activeTab === 'pending' && f.status !== 'pending') return false;
      if (activeTab === 'responded' && f.status !== 'responded') return false;

      if (topicFilter !== 'all') {
        const t = (f.topic || '').toLowerCase();
        if (topicFilter === 'bug' && !t.includes('báo lỗi')) return false;
        if (topicFilter === 'feature' && !t.includes('đề xuất')) return false;
        if (topicFilter === 'ui' && !t.includes('giao diện')) return false;
        if (topicFilter === 'other' && (t.includes('báo lỗi') || t.includes('đề xuất') || t.includes('giao diện'))) {
          return false;
        }
      }

      if (search.trim()) {
        const q = search.toLowerCase();
        const matchUser =
          (f.user_name || '').toLowerCase().includes(q) ||
          (f.user_email || '').toLowerCase().includes(q);
        const matchTopic = (f.topic || '').toLowerCase().includes(q);
        const matchContent = (f.content || '').toLowerCase().includes(q);
        return matchUser || matchTopic || matchContent;
      }

      return true;
    });
  }, [feedbacks, activeTab, topicFilter, search]);

  const activeFeedback = useMemo(() => {
    return (
      filteredFeedbacks.find((f) => f.id === selectedId) ||
      filteredFeedbacks[0] ||
      null
    );
  }, [filteredFeedbacks, selectedId]);

  // Đồng bộ ô nhập phản hồi khi chuyển sang mục góp ý khác
  useEffect(() => {
    if (activeFeedback) {
      setReplyText(activeFeedback.admin_reply || '');
      setIsEditingReply(activeFeedback.status === 'pending');
    } else {
      setReplyText('');
      setIsEditingReply(false);
    }
  }, [activeFeedback?.id]);

  // Gửi phản hồi trực tiếp
  const handleSendReply = async (e) => {
    e?.preventDefault();
    if (!activeFeedback) return;
    if (!replyText.trim()) {
      showToast('Vui lòng nhập nội dung phản hồi', 'error');
      return;
    }

    try {
      setIsSubmitting(true);
      const res = await axiosClient.post(`/api/feedbacks/admin/${activeFeedback.id}/reply`, {
        reply: replyText.trim(),
      });

      if (res?.success) {
        showToast('Đã gửi phản hồi thành công đến ứng dụng người dùng!');
        setIsEditingReply(false);
        fetchFeedbacks();
      }
    } catch (err) {
      showToast(err.message || 'Lỗi khi gửi phản hồi', 'error');
    } finally {
      setIsSubmitting(false);
    }
  };

  // Xóa góp ý
  const handleDelete = (id) => {
    setConfirmState({
      title: 'Xóa ý kiến đóng góp',
      message: 'Bạn có chắc chắn muốn xóa ý kiến đóng góp này khỏi hệ thống?',
      confirmText: 'Xóa ý kiến',
      variant: 'danger',
      onConfirm: async () => {
        try {
          await axiosClient.delete(`/api/feedbacks/admin/${id}`);
          showToast('Đã xóa ý kiến đóng góp');
          setFeedbacks((prev) => prev.filter((f) => f.id !== id));
          if (selectedId === id) setSelectedId(null);
        } catch (err) {
          showToast('Lỗi khi xóa ý kiến', 'error');
        } finally {
          setConfirmState(null);
        }
      },
    });
  };

  return (
    <div className="feedbacks-page-root">
      <ToastBanner feedback={feedbackMsg} />

      <ConfirmModal
        open={Boolean(confirmState)}
        title={confirmState?.title}
        message={confirmState?.message}
        confirmText={confirmState?.confirmText}
        variant={confirmState?.variant}
        onConfirm={confirmState?.onConfirm}
        onCancel={() => setConfirmState(null)}
      />

      {/* 1. Header đồng bộ */}
      <PageHeader
        title="Đóng góp Ý kiến & Báo lỗi"
        subtitle="Hộp thư tiếp nhận phản hồi, ảnh chụp lỗi và trả lời trực tiếp tới người dùng LắcKy"
        onRefresh={fetchFeedbacks}
        isLoading={isLoading}
      />

      {/* 2. Toolbar & Segmented Tabs */}
      <div className="feedbacks-toolbar-card">
        <div className="feedbacks-tab-group">
          <button
            type="button"
            className={`feedbacks-tab-btn ${activeTab === 'pending' ? 'active' : ''}`}
            onClick={() => {
              setActiveTab('pending');
              setSelectedId(null);
            }}
          >
            <Clock className="w-4 h-4 text-amber-600" />
            <span>Chờ phản hồi</span>
            {pendingCount > 0 && (
              <span className="feedbacks-badge-count feedbacks-badge-amber">{pendingCount}</span>
            )}
          </button>

          <button
            type="button"
            className={`feedbacks-tab-btn ${activeTab === 'responded' ? 'active' : ''}`}
            onClick={() => {
              setActiveTab('responded');
              setSelectedId(null);
            }}
          >
            <CheckCircle className="w-4 h-4 text-emerald-600" />
            <span>Đã phản hồi</span>
            <span className="feedbacks-badge-count">{respondedCount}</span>
          </button>
        </div>

        <div className="feedbacks-filter-right">
          <select
            value={topicFilter}
            onChange={(e) => setTopicFilter(e.target.value)}
            className="feedbacks-topic-select"
          >
            <option value="all">Tất cả chủ đề</option>
            <option value="bug">🐞 Báo lỗi</option>
            <option value="feature">💡 Đề xuất</option>
            <option value="ui">🎨 Giao diện</option>
            <option value="other">💬 Khác</option>
          </select>

          <div className="feedbacks-search-box">
            <Search className="feedbacks-search-icon" />
            <input
              type="text"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              placeholder="Tìm theo người gửi, nội dung..."
              className="feedbacks-search-input"
            />
          </div>
        </div>
      </div>

      {/* 3. Bố cục Hộp thư 2 cột (Master - Detail) */}
      <div className="feedbacks-inbox-layout">
        {/* Cột Trái: Danh sách góp ý */}
        <div className="feedbacks-list-panel">
          <div className="feedbacks-list-header">
            Danh sách ({filteredFeedbacks.length})
          </div>

          <div className="feedbacks-list-scroll">
            {isLoading ? (
              <div className="py-16 text-center text-slate-400 text-xs">
                <RotateCcw className="w-5 h-5 animate-spin text-teal-600 mx-auto mb-2" />
                <span>Đang tải danh sách...</span>
              </div>
            ) : filteredFeedbacks.length === 0 ? (
              <div className="py-16 px-4 text-center text-slate-400">
                <MessageSquare className="w-9 h-9 mx-auto text-slate-300 mb-2" />
                <p className="text-xs font-semibold text-slate-600">
                  Không có ý kiến nào trong mục này
                </p>
              </div>
            ) : (
              filteredFeedbacks.map((fb) => {
                const isSelected = activeFeedback?.id === fb.id;
                return (
                  <div
                    key={fb.id}
                    onClick={() => setSelectedId(fb.id)}
                    className={`feedback-list-item ${isSelected ? 'selected' : ''}`}
                  >
                    <div className="flex items-start gap-2.5">
                      <div className="w-9 h-9 rounded-full bg-teal-100 text-teal-800 font-bold flex items-center justify-center text-xs shrink-0 overflow-hidden border border-teal-200">
                        <SafeImage
                          src={getFullImageUrl(fb.user_avatar)}
                          alt={fb.user_name}
                          className="w-full h-full object-cover"
                          fallback={<span>{fb.user_name ? fb.user_name.charAt(0).toUpperCase() : 'U'}</span>}
                        />
                      </div>

                      <div className="flex-1 min-w-0">
                        <div className="flex items-center justify-between gap-2">
                          <p className="text-xs font-bold text-slate-900 truncate">
                            {fb.user_name || 'Người dùng'}
                          </p>
                          <span className="text-[10.5px] text-slate-400 shrink-0">
                            {new Date(fb.created_at).toLocaleDateString('vi-VN')}
                          </span>
                        </div>

                        <div className="flex items-center gap-1.5 mt-1 flex-wrap">
                          <span className={`topic-badge ${getTopicClass(fb.topic)}`}>
                            {fb.topic}
                          </span>
                          {fb.image_url && (
                            <span className="inline-flex items-center gap-0.5 text-[10px] font-semibold text-slate-500 bg-slate-100 px-1.5 py-0.5 rounded">
                              <ImageIcon className="w-2.5 h-2.5" /> Ảnh
                            </span>
                          )}
                        </div>

                        <p className="text-xs text-slate-600 line-clamp-2 mt-1.5 leading-relaxed">
                          {fb.content}
                        </p>
                      </div>
                    </div>
                  </div>
                );
              })
            )}
          </div>
        </div>

        {/* Cột Phải: Chi tiết góp ý & Trả lời trực tiếp */}
        <div className="feedbacks-detail-panel">
          {!activeFeedback ? (
            <div className="flex-1 flex flex-col items-center justify-center py-20 text-slate-400">
              <MessageSquare className="w-12 h-12 text-slate-200 mb-3" />
              <p className="text-sm font-semibold text-slate-500">
                Chọn một ý kiến ở cột bên trái để xem chi tiết và phản hồi
              </p>
            </div>
          ) : (
            <>
              {/* Header chi tiết */}
              <div className="feedback-detail-header">
                <div className="flex items-start gap-3">
                  <div className="w-11 h-11 rounded-full bg-teal-100 text-teal-800 font-bold flex items-center justify-center text-sm shrink-0 overflow-hidden border border-teal-200">
                    <SafeImage
                      src={getFullImageUrl(activeFeedback.user_avatar)}
                      alt={activeFeedback.user_name}
                      className="w-full h-full object-cover"
                      fallback={
                        <span>
                          {activeFeedback.user_name ? activeFeedback.user_name.charAt(0).toUpperCase() : 'U'}
                        </span>
                      }
                    />
                  </div>

                  <div>
                    <div className="flex items-center gap-2 flex-wrap">
                      <h3 className="text-base font-bold text-slate-900">
                        {activeFeedback.user_name || 'Người dùng'}
                      </h3>
                      <span className={`topic-badge ${getTopicClass(activeFeedback.topic)}`}>
                        {activeFeedback.topic}
                      </span>
                      {activeFeedback.rating && (
                        <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[11px] font-bold bg-amber-50 text-amber-700 border border-amber-200">
                          <Star className="w-3 h-3 fill-amber-400 text-amber-500" />
                          {activeFeedback.rating}
                        </span>
                      )}
                    </div>

                    <div className="flex items-center gap-3 flex-wrap mt-1 text-xs text-slate-500">
                      <span className="inline-flex items-center gap-1">
                        <Mail className="w-3.5 h-3.5 text-slate-400" />
                        {activeFeedback.user_email || '---'}
                      </span>
                      {activeFeedback.user_phone && (
                        <span className="inline-flex items-center gap-1">
                          <Phone className="w-3.5 h-3.5 text-slate-400" />
                          {activeFeedback.user_phone}
                        </span>
                      )}
                      <span>• {formatDate(activeFeedback.created_at)}</span>
                    </div>
                  </div>
                </div>

                <button
                  type="button"
                  onClick={() => handleDelete(activeFeedback.id)}
                  className="p-2 text-slate-400 hover:text-rose-600 hover:bg-rose-50 rounded-xl transition"
                  title="Xóa ý kiến này"
                >
                  <Trash2 className="w-4 h-4" />
                </button>
              </div>

              {/* Nội dung & Ảnh minh chứng */}
              <div className="feedback-detail-body">
                <div>
                  <p className="text-[11px] font-bold text-slate-400 uppercase tracking-wider mb-2">
                    Nội dung chi tiết
                  </p>
                  <div className="feedback-message-bubble">
                    {activeFeedback.content}
                  </div>
                </div>

                {activeFeedback.image_url && (
                  <div>
                    <p className="text-[11px] font-bold text-slate-400 uppercase tracking-wider mb-2">
                      Ảnh chụp màn hình / Minh chứng
                    </p>
                    <div className="feedback-evidence-box">
                      <img
                        src={getFullImageUrl(activeFeedback.image_url)}
                        alt="Ảnh minh chứng"
                        className="feedback-evidence-img-lg"
                        onClick={() => setLightboxImg(getFullImageUrl(activeFeedback.image_url))}
                        title="Nhấn để phóng to"
                      />
                      <span className="text-[11px] text-slate-500 text-center">
                        Nhấn vào ảnh để phóng to
                      </span>
                    </div>
                  </div>
                )}
              </div>

              {/* Khung Trả lời trực tiếp */}
              <div className="feedback-reply-box">
                {activeFeedback.status === 'responded' && !isEditingReply ? (
                  <div className="space-y-2.5">
                    <div className="flex items-center justify-between">
                      <span className="inline-flex items-center gap-1.5 text-xs font-bold text-emerald-700">
                        <CheckCircle className="w-4 h-4" />
                        Đã gửi phản hồi đến người dùng
                      </span>
                      <button
                        type="button"
                        onClick={() => setIsEditingReply(true)}
                        className="inline-flex items-center gap-1 text-xs font-semibold text-teal-700 hover:text-teal-900"
                      >
                        <Edit3 className="w-3.5 h-3.5" />
                        Sửa câu trả lời
                      </button>
                    </div>
                    <div className="p-3.5 bg-teal-50 border border-teal-200 rounded-xl text-xs text-teal-950 leading-relaxed whitespace-pre-wrap">
                      {activeFeedback.admin_reply}
                    </div>
                  </div>
                ) : (
                  <form onSubmit={handleSendReply} className="space-y-3">
                    <div className="flex items-center justify-between flex-wrap gap-2">
                      <span className="inline-flex items-center gap-1.5 text-xs font-bold text-slate-700">
                        <Sparkles className="w-3.5 h-3.5 text-teal-600" />
                        Trả lời trực tiếp vào App người dùng
                      </span>
                      <div className="flex items-center gap-1.5 flex-wrap">
                        {QUICK_REPLIES.map((qr) => (
                          <button
                            key={qr.label}
                            type="button"
                            onClick={() => setReplyText(qr.text)}
                            className="quick-reply-chip"
                          >
                            + {qr.label}
                          </button>
                        ))}
                      </div>
                    </div>

                    <textarea
                      rows={3}
                      value={replyText}
                      onChange={(e) => setReplyText(e.target.value)}
                      placeholder="Nhập nội dung phản hồi... Tin nhắn sẽ gửi thông báo trực tiếp đến điện thoại của người dùng."
                      className="w-full p-3 text-xs bg-white border border-slate-200 rounded-xl focus:border-teal-600 focus:outline-none"
                    />

                    <div className="flex items-center justify-end gap-2">
                      {activeFeedback.status === 'responded' && (
                        <button
                          type="button"
                          onClick={() => {
                            setIsEditingReply(false);
                            setReplyText(activeFeedback.admin_reply || '');
                          }}
                          className="px-3.5 py-2 text-xs font-semibold text-slate-600 hover:bg-slate-200 rounded-xl transition"
                        >
                          Hủy
                        </button>
                      )}
                      <button
                        type="submit"
                        disabled={isSubmitting}
                        className="rc-btn-primary"
                      >
                        <Send className="w-3.5 h-3.5" />
                        <span>{isSubmitting ? 'Đang gửi...' : 'Gửi phản hồi ngay'}</span>
                      </button>
                    </div>
                  </form>
                )}
              </div>
            </>
          )}
        </div>
      </div>

      {/* 4. MODAL LIGHTBOX PHÓNG TO ẢNH */}
      <ImageLightbox
        src={lightboxImg}
        alt="Ảnh chụp màn hình lỗi / Minh chứng"
        onClose={() => setLightboxImg(null)}
      />
    </div>
  );
};

export default FeedbacksPage;
