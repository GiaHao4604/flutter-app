import React, { useState, useEffect } from 'react';
import axiosClient from '../api/axiosClient';
import { useAuth } from '../context/AuthContext';
import { getFullImageUrl } from '../utils/adminHelpers';
import PageHeader from '../components/common/PageHeader';
import ToastBanner from '../components/common/ToastBanner';
import ConfirmModal from '../components/common/ConfirmModal';
import { 
  ShieldCheck, 
  Shield, 
  UserPlus, 
  RefreshCw, 
  AlertCircle, 
  Mail, 
  Calendar, 
  Trash2, 
  UserX, 
  UserCheck, 
  X, 
  User 
} from 'lucide-react';
import '../styles/AdminsPage.css';

const AdminsPage = () => {
  const { user: currentUser } = useAuth();
  const [admins, setAdmins] = useState([]);
  const [isLoading, setIsLoading] = useState(true);
  const [isModalOpen, setIsModalOpen] = useState(false);
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [actionLoadingId, setActionLoadingId] = useState(null);
  const [feedbackMsg, setFeedbackMsg] = useState({ type: '', text: '' });
  const [confirmState, setConfirmState] = useState(null);

  // Form State
  const [formName, setFormName] = useState('');
  const [formEmail, setFormEmail] = useState('');
  const [formPassword, setFormPassword] = useState('');
  const [formError, setFormError] = useState('');

  const isDirector = currentUser?.role === 'director_admin';

  const fetchAdmins = async () => {
    try {
      setIsLoading(true);
      const res = await axiosClient.get('/api/admin/admins');
      if (res.success && Array.isArray(res.data)) {
        setAdmins(res.data);
      }
    } catch (err) {
      console.error('Lỗi khi tải danh sách admin:', err);
      showFeedback('error', err.message || 'Không thể tải danh sách ban quản trị');
    } finally {
      setIsLoading(false);
    }
  };

  useEffect(() => {
    fetchAdmins();
  }, []);

  const showFeedback = (type, text) => {
    setFeedbackMsg({ type, text });
    setTimeout(() => {
      setFeedbackMsg({ type: '', text: '' });
    }, 4000);
  };

  // Create new Admin
  const handleCreateAdmin = async (e) => {
    e.preventDefault();
    setFormError('');

    if (!formName.trim() || !formEmail.trim() || !formPassword.trim()) {
      setFormError('Vui lòng điền đầy đủ Tên nhân viên, Email và Mật khẩu.');
      return;
    }

    try {
      setIsSubmitting(true);
      const res = await axiosClient.post('/api/admin/admins', {
        name: formName.trim(),
        email: formEmail.trim().toLowerCase(),
        password: formPassword.trim(),
      });

      if (res.success) {
        showFeedback('success', `Đã cấp tài khoản Quản trị viên mới thành công cho ${formName}!`);
        setIsModalOpen(false);
        setFormName('');
        setFormEmail('');
        setFormPassword('');
        fetchAdmins();
      }
    } catch (err) {
      setFormError(err.message || 'Lỗi khi tạo tài khoản Admin');
    } finally {
      setIsSubmitting(false);
    }
  };

  // Toggle Ban / Unban Admin
  const handleToggleBanAdmin = (targetAdmin) => {
    if (targetAdmin.id === currentUser?.id) {
      showFeedback('error', 'Bạn không thể tự khóa tài khoản của chính mình!');
      return;
    }
    if (targetAdmin.role === 'director_admin') {
      showFeedback('error', 'Không thể khóa tài khoản Giám đốc Quản trị!');
      return;
    }

    const actionText = targetAdmin.is_banned === 1 ? 'mở khóa' : 'khóa';
    setConfirmState({
      title: `${targetAdmin.is_banned === 1 ? 'Mở khóa' : 'Khóa'} tài khoản Quản trị viên`,
      message: `Bạn có chắc chắn muốn ${actionText} quyền truy cập của "${targetAdmin.name}" (${targetAdmin.email})?`,
      confirmText: targetAdmin.is_banned === 1 ? 'Mở khóa' : 'Khóa tài khoản',
      variant: targetAdmin.is_banned === 1 ? 'primary' : 'warning',
      onConfirm: async () => {
        try {
          setActionLoadingId(targetAdmin.id);
          const res = await axiosClient.put(`/api/admin/users/${targetAdmin.id}/ban`);
          if (res.success) {
            showFeedback('success', res.message || `Đã ${actionText} tài khoản thành công!`);
            setAdmins(prev => prev.map(a => a.id === targetAdmin.id ? { ...a, is_banned: targetAdmin.is_banned === 1 ? 0 : 1 } : a));
          }
        } catch (err) {
          showFeedback('error', err.message || `Lỗi khi ${actionText} tài khoản`);
        } finally {
          setActionLoadingId(null);
          setConfirmState(null);
        }
      },
    });
  };

  // Delete Admin
  const handleDeleteAdmin = (targetAdmin) => {
    if (targetAdmin.id === currentUser?.id) {
      showFeedback('error', 'Bạn không thể tự xóa tài khoản của chính mình!');
      return;
    }
    if (targetAdmin.role === 'director_admin') {
      showFeedback('error', 'Không thể xóa tài khoản Giám đốc Quản trị!');
      return;
    }

    setConfirmState({
      title: 'Xóa vĩnh viễn Quản trị viên',
      message: `Bạn có chắc muốn XÓA VĨNH VIỄN tài khoản Quản trị viên của "${targetAdmin.name}" (${targetAdmin.email})?\nNhân sự này sẽ mất toàn bộ quyền truy cập vào Cổng Quản trị.`,
      confirmText: 'Xóa vĩnh viễn',
      variant: 'danger',
      onConfirm: async () => {
        try {
          setActionLoadingId(targetAdmin.id);
          const res = await axiosClient.delete(`/api/admin/users/${targetAdmin.id}`);
          if (res.success) {
            showFeedback('success', 'Đã xóa tài khoản Quản trị viên khỏi hệ thống!');
            setAdmins(prev => prev.filter(a => a.id !== targetAdmin.id));
          }
        } catch (err) {
          showFeedback('error', err.message || 'Lỗi khi xóa quản trị viên');
        } finally {
          setActionLoadingId(null);
          setConfirmState(null);
        }
      },
    });
  };

  return (
    <div className="admins-container">
      <ToastBanner feedback={feedbackMsg} />

      <ConfirmModal
        open={Boolean(confirmState)}
        title={confirmState?.title}
        message={confirmState?.message}
        confirmText={confirmState?.confirmText}
        variant={confirmState?.variant}
        isLoading={actionLoadingId !== null}
        onConfirm={confirmState?.onConfirm}
        onCancel={() => setConfirmState(null)}
      />

      {/* 1. Header & Tiêu đề đồng bộ */}
      <PageHeader
        title={`Ban Quản Trị Hệ Thống (${admins.length})`}
        subtitle="Quản lý danh sách nhân sự nội bộ, cấp tài khoản và bảo vệ quyền hạn quản trị LắcKy."
        onRefresh={fetchAdmins}
        isLoading={isLoading}
        extraActions={
          isDirector && (
            <button
              type="button"
              onClick={() => setIsModalOpen(true)}
              className="rc-btn-primary"
            >
              <UserPlus className="w-4 h-4" />
              <span>Thêm Quản trị viên</span>
            </button>
          )
        }
      />

      {/* 2. Lưới thẻ nhân sự quản trị */}
      <div className="admins-grid">
        {isLoading ? (
          <div style={{ gridColumn: '1 / -1', padding: '64px 0', textAlign: 'center', color: '#94a3b8' }}>
            <RefreshCw className="w-6 h-6 animate-spin text-emerald-600" style={{ margin: '0 auto 8px auto' }} />
            <p style={{ fontSize: '14px' }}>Đang tải danh sách Ban Quản Trị...</p>
          </div>
        ) : (
          admins.map((adm) => {
            const isDir = adm.role === 'director_admin';
            const isBanned = adm.is_banned === 1;
            const isSelf = adm.id === currentUser?.id;
            const isProcessing = actionLoadingId === adm.id;

            return (
              <div 
                key={adm.id}
                className={`admin-card ${isDir ? 'director' : isBanned ? 'banned' : ''}`}
              >
                <div>
                  {/* Top Role Badge */}
                  <div className="admin-card-top">
                    {isDir ? (
                      <span className="role-tag director">
                        <Shield className="w-3.5 h-3.5 text-amber-700" />
                        <span>Giám Đốc Quản Trị</span>
                      </span>
                    ) : (
                      <span className="role-tag staff">
                        <ShieldCheck className="w-3.5 h-3.5 text-emerald-700" />
                        <span>Quản Trị Viên (Admin)</span>
                      </span>
                    )}

                    {isSelf && (
                      <span className="self-badge">
                        Bạn
                      </span>
                    )}
                  </div>

                  {/* Thông tin Admin */}
                  <div className="admin-info-stack">
                    <div className="admin-avatar-box">
                      {adm.avatar_url ? (
                        <img src={getFullImageUrl(adm.avatar_url)} alt={adm.name} />
                      ) : (
                        <User className="w-6 h-6 text-slate-500" />
                      )}
                    </div>
                    <div>
                      <h3 className="admin-name-title">{adm.name}</h3>
                    </div>
                  </div>

                  {/* Email & Chi tiết */}
                  <div className="admin-details-list">
                    <div className="admin-detail-row">
                      <Mail className="w-4 h-4 text-slate-400 shrink-0" />
                      <span style={{ fontFamily: 'monospace', fontWeight: 600, color: '#1e293b' }}>{adm.email}</span>
                    </div>
                    <div className="admin-detail-row">
                      <Calendar className="w-4 h-4 text-slate-400 shrink-0" />
                      <span>Ngày cấp quyền: {adm.created_at ? new Date(adm.created_at).toLocaleDateString('vi-VN') : 'N/A'}</span>
                    </div>
                    <div className="admin-detail-row">
                      {isBanned ? (
                        <span style={{ display: 'inline-flex', alignItems: 'center', gap: '4px', color: '#e11d48', fontWeight: 600 }}>
                          <UserX className="w-4 h-4" />
                          <span>Tài khoản đang bị tạm khóa</span>
                        </span>
                      ) : (
                        <span style={{ display: 'inline-flex', alignItems: 'center', gap: '4px', color: '#059669', fontWeight: 600 }}>
                          <UserCheck className="w-4 h-4" />
                          <span>Đang hoạt động bình thường</span>
                        </span>
                      )}
                    </div>
                  </div>
                </div>

                {/* Bottom Actions */}
                <div className="admin-card-actions">
                  {isSelf || isDir ? (
                    <span style={{ fontSize: '12px', color: '#94a3b8', fontStyle: 'italic' }}>Quyền hạn tối cao</span>
                  ) : (
                    <>
                      {/* Khóa / Mở khóa Admin */}
                      <button
                        onClick={() => handleToggleBanAdmin(adm)}
                        disabled={isProcessing}
                        className={`btn-ban-action ${isBanned ? 'unlock' : 'lock'}`}
                      >
                        {isBanned ? <UserCheck className="w-3.5 h-3.5" /> : <UserX className="w-3.5 h-3.5" />}
                        <span>{isBanned ? 'Mở khóa' : 'Khóa'}</span>
                      </button>

                      {/* Xóa Admin */}
                      {isDirector && (
                        <button
                          onClick={() => handleDeleteAdmin(adm)}
                          disabled={isProcessing}
                          className="btn-delete-action"
                          title="Xóa nhân sự quản trị"
                        >
                          <Trash2 className="w-4 h-4" />
                        </button>
                      )}
                    </>
                  )}
                </div>
              </div>
            );
          })
        )}
      </div>

      {/* 3. MODAL THÊM QUẢN TRỊ VIÊN MỚI */}
      {isModalOpen && (
        <div className="modal-overlay">
          <div className="modal-content-card">
            {/* Modal Header */}
            <div className="modal-header-row">
              <div style={{ display: 'flex', alignItems: 'center', gap: '10px' }}>
                <div style={{ width: '38px', height: '38px', borderRadius: '10px', backgroundColor: '#d1fae5', color: '#047857', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                  <UserPlus className="w-5 h-5" />
                </div>
                <div>
                  <h3 className="modal-title-text">Thêm Quản Trị Viên</h3>
                  <p style={{ fontSize: '11px', color: '#94a3b8' }}>Cấp tài khoản nội bộ cho nhân sự mới</p>
                </div>
              </div>

              <button 
                onClick={() => setIsModalOpen(false)}
                style={{ background: 'transparent', border: 'none', cursor: 'pointer', color: '#94a3b8' }}
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            {/* Error trong modal */}
            {formError && (
              <div style={{ marginTop: '14px', padding: '10px 14px', borderRadius: '10px', backgroundColor: '#fff1f2', border: '1px solid #fecdd3', color: '#be123c', fontSize: '12px', display: 'flex', alignItems: 'center', gap: '8px' }}>
                <AlertCircle className="w-4 h-4 shrink-0" />
                <span>{formError}</span>
              </div>
            )}

            {/* Form */}
            <form onSubmit={handleCreateAdmin} className="modal-form">
              <div>
                <label className="form-label">
                  Tên nhân viên
                </label>
                <input
                  type="text"
                  value={formName}
                  onChange={(e) => setFormName(e.target.value)}
                  placeholder="Ví dụ: Nguyễn Văn A"
                  required
                  className="form-input-field"
                />
              </div>

              <div>
                <label className="form-label">
                  Email nội bộ công ty
                </label>
                <input
                  type="email"
                  value={formEmail}
                  onChange={(e) => setFormEmail(e.target.value)}
                  placeholder="admin_ten@lucky.com"
                  required
                  className="form-input-field"
                />
              </div>

              <div>
                <label className="form-label">
                  Mật khẩu khởi tạo
                </label>
                <input
                  type="password"
                  value={formPassword}
                  onChange={(e) => setFormPassword(e.target.value)}
                  placeholder="••••••••"
                  required
                  className="form-input-field"
                />
              </div>

              {/* Modal Buttons */}
              <div className="modal-footer-btns">
                <button
                  type="button"
                  onClick={() => setIsModalOpen(false)}
                  style={{ padding: '8px 16px', borderRadius: '10px', fontSize: '13px', fontWeight: 600, color: '#64748b', background: '#f1f5f9', border: 'none', cursor: 'pointer' }}
                >
                  Hủy bỏ
                </button>
                <button
                  type="submit"
                  disabled={isSubmitting}
                  className="btn-add-admin"
                  style={{ display: 'inline-flex', alignItems: 'center', gap: '8px' }}
                >
                  {isSubmitting ? (
                    <>
                      <RefreshCw className="w-3.5 h-3.5 animate-spin" />
                      <span>Đang tạo...</span>
                    </>
                  ) : (
                    <span>Tạo Quản trị viên</span>
                  )}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
};

export default AdminsPage;

