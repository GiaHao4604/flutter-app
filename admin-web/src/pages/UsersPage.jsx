import React, { useState, useEffect } from 'react';
import axiosClient from '../api/axiosClient';
import { useAuth } from '../context/AuthContext';
import { getFullImageUrl } from '../utils/adminHelpers';
import PageHeader from '../components/common/PageHeader';
import ToastBanner from '../components/common/ToastBanner';
import ConfirmModal from '../components/common/ConfirmModal';
import { 
  Users, 
  Search, 
  UserX, 
  UserCheck, 
  Trash2, 
  RefreshCw, 
  Mail, 
  Phone, 
  Calendar, 
  User, 
  Gift, 
  Inbox 
} from 'lucide-react';
import '../styles/UsersPage.css';

function formatLastSeen(lastSeenAt) {
  if (!lastSeenAt) return 'Offline';
  const diffMs = Date.now() - new Date(lastSeenAt).getTime();
  if (diffMs < 0 || isNaN(diffMs)) return 'Vừa xong';
  const mins = Math.floor(diffMs / (60 * 1000));
  if (mins < 1) return 'Vừa xong';
  if (mins < 60) return `${mins} phút trước`;
  const hours = Math.floor(mins / 60);
  if (hours < 24) return `${hours} giờ trước`;
  const days = Math.floor(hours / 24);
  if (days === 1) return 'Hôm qua';
  if (days < 30) return `${days} ngày trước`;
  return new Date(lastSeenAt).toLocaleDateString('vi-VN');
}

const UsersPage = () => {
  const { user: currentUser } = useAuth();
  const [users, setUsers] = useState([]);
  const [isLoading, setIsLoading] = useState(true);
  const [searchQuery, setSearchQuery] = useState('');
  const [statusFilter, setStatusFilter] = useState('ALL');
  const [actionLoadingId, setActionLoadingId] = useState(null);
  const [feedbackMsg, setFeedbackMsg] = useState({ type: '', text: '' });
  const [confirmState, setConfirmState] = useState(null);

  // Fetch all regular users from Backend API
  const fetchUsers = async () => {
    try {
      setIsLoading(true);
      const res = await axiosClient.get('/api/admin/users?role=user');
      if (res.success && Array.isArray(res.data)) {
        setUsers(res.data);
      }
    } catch (err) {
      console.error('Lỗi khi tải danh sách người dùng:', err);
      showFeedback('error', err.message || 'Không thể tải danh sách người dùng');
    } finally {
      setIsLoading(false);
    }
  };

  useEffect(() => {
    fetchUsers();
    const interval = setInterval(fetchUsers, 30000);
    return () => clearInterval(interval);
  }, []);

  const showFeedback = (type, text) => {
    setFeedbackMsg({ type, text });
    setTimeout(() => {
      setFeedbackMsg({ type: '', text: '' });
    }, 4000);
  };

  // Toggle Ban / Unban
  const handleToggleBan = (targetUser) => {
    if (targetUser.id === currentUser?.id) {
      showFeedback('error', 'Bạn không thể tự khóa tài khoản của chính mình!');
      return;
    }

    const actionText = targetUser.is_banned === 1 ? 'mở khóa' : 'khóa';
    setConfirmState({
      title: `${targetUser.is_banned === 1 ? 'Mở khóa' : 'Khóa'} tài khoản người dùng`,
      message: `Bạn có chắc chắn muốn ${actionText} tài khoản "${targetUser.name}" (${targetUser.email})?`,
      confirmText: targetUser.is_banned === 1 ? 'Mở khóa' : 'Khóa tài khoản',
      variant: targetUser.is_banned === 1 ? 'primary' : 'warning',
      onConfirm: async () => {
        try {
          setActionLoadingId(targetUser.id);
          const res = await axiosClient.put(`/api/admin/users/${targetUser.id}/ban`);
          if (res.success) {
            showFeedback('success', res.message || `Đã ${actionText} tài khoản thành công!`);
            setUsers(prev => prev.map(u => u.id === targetUser.id ? { ...u, is_banned: targetUser.is_banned === 1 ? 0 : 1 } : u));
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

  // Delete User
  const handleDeleteUser = (targetUser) => {
    if (targetUser.id === currentUser?.id) {
      showFeedback('error', 'Bạn không thể tự xóa tài khoản của chính mình!');
      return;
    }

    setConfirmState({
      title: 'Xóa vĩnh viễn người dùng',
      message: `Bạn có chắc chắn muốn XÓA VĨNH VIỄN tài khoản "${targetUser.name}" (${targetUser.email}) cùng toàn bộ bài đăng liên quan?\nHành động này không thể hoàn tác.`,
      confirmText: 'Xóa vĩnh viễn',
      variant: 'danger',
      onConfirm: async () => {
        try {
          setActionLoadingId(targetUser.id);
          const res = await axiosClient.delete(`/api/admin/users/${targetUser.id}`);
          if (res.success) {
            showFeedback('success', 'Đã xóa tài khoản người dùng vĩnh viễn khỏi hệ thống!');
            setUsers(prev => prev.filter(u => u.id !== targetUser.id));
          }
        } catch (err) {
          showFeedback('error', err.message || 'Lỗi khi xóa người dùng');
        } finally {
          setActionLoadingId(null);
          setConfirmState(null);
        }
      },
    });
  };

  // Filtered Users List
  const filteredUsers = users.filter(u => {
    const q = searchQuery.toLowerCase().trim();
    const matchSearch = 
      !q ||
      u.name?.toLowerCase().includes(q) ||
      u.email?.toLowerCase().includes(q) ||
      u.phone_number?.toLowerCase().includes(q) ||
      u.address?.toLowerCase().includes(q) ||
      u.id?.toString().includes(q);

    const matchStatus = 
      statusFilter === 'ALL' ||
      (statusFilter === 'ONLINE' && u.is_banned === 0 && u.is_online) ||
      (statusFilter === 'OFFLINE' && u.is_banned === 0 && !u.is_online) ||
      (statusFilter === 'BANNED' && u.is_banned === 1);

    return matchSearch && matchStatus;
  });

  // KPI calculations
  const totalCount = users.length;
  const onlineCount = users.filter(u => u.is_banned === 0 && u.is_online).length;
  const bannedCount = users.filter(u => u.is_banned === 1).length;

  return (
    <div className="users-container">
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

      {/* 1. Header & Title đồng bộ */}
      <PageHeader
        title={`Quản lý Người dùng (${totalCount})`}
        subtitle="Danh sách người dùng đăng ký tham gia cho/nhận đồ trên ứng dụng LắcKy."
        onRefresh={fetchUsers}
        isLoading={isLoading}
        refreshText="Làm mới danh sách"
      />

      {/* 2. Bộ 3 Thẻ KPI Mini */}
      <div className="users-kpi-grid">
        <div className="users-kpi-card">
          <div className="users-kpi-icon icon-blue">
            <Users className="w-5 h-5" />
          </div>
          <div>
            <p className="users-kpi-label">Tổng người dùng</p>
            <h4 className="users-kpi-value">{totalCount}</h4>
          </div>
        </div>

        <div className="users-kpi-card">
          <div className="users-kpi-icon icon-emerald">
            <span className="w-3.5 h-3.5 rounded-full bg-emerald-500 animate-pulse"></span>
          </div>
          <div>
            <p className="users-kpi-label">Đang Online</p>
            <h4 className="users-kpi-value green">{onlineCount} trực tuyến</h4>
          </div>
        </div>

        <div className="users-kpi-card">
          <div className="users-kpi-icon icon-rose">
            <UserX className="w-5 h-5" />
          </div>
          <div>
            <p className="users-kpi-label">Tài khoản bị khóa</p>
            <h4 className="users-kpi-value red">{bannedCount}</h4>
          </div>
        </div>
      </div>

      {/* 3. Thanh tìm kiếm và Bộ lọc */}
      <div className="users-toolbar">
        <div className="search-box-wrap">
          <Search className="w-4 h-4 search-icon-pos" />
          <input
            type="text"
            value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
            placeholder="Tìm theo Tên, Email, SĐT, ID..."
            className="search-input"
          />
        </div>

        <div>
          <select
            value={statusFilter}
            onChange={(e) => setStatusFilter(e.target.value)}
            className="filter-select"
          >
            <option value="ALL">Tất cả trạng thái</option>
            <option value="ONLINE">🟢 Đang Online</option>
            <option value="OFFLINE">⚪ Đang Offline</option>
            <option value="BANNED">🔴 Đã bị khóa</option>
          </select>
        </div>
      </div>

      {/* 4. Bảng danh sách người dùng */}
      <div className="table-card">
        <div className="table-responsive">
          <table className="data-table">
            <thead>
              <tr className="table-head-row">
                <th className="table-head-cell">Người dùng</th>
                <th className="table-head-cell">Liên hệ</th>
                <th className="table-head-cell">Hoạt động</th>
                <th className="table-head-cell">Trạng thái</th>
                <th className="table-head-cell">Ngày tham gia</th>
                <th className="table-head-cell" style={{ textAlign: 'right' }}>Thao tác</th>
              </tr>
            </thead>
            <tbody>
              {isLoading ? (
                <tr>
                  <td colSpan="6" className="table-cell" style={{ textAlign: 'center', padding: '48px 0', color: '#94a3b8' }}>
                    <div style={{ display: 'inline-flex', alignItems: 'center', gap: '8px' }}>
                      <RefreshCw className="w-5 h-5 animate-spin text-emerald-600" />
                      <span>Đang tải danh sách người dùng...</span>
                    </div>
                  </td>
                </tr>
              ) : filteredUsers.length === 0 ? (
                <tr>
                  <td colSpan="6" className="table-cell" style={{ textAlign: 'center', padding: '48px 0', color: '#94a3b8' }}>
                    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: '8px' }}>
                      <Users className="w-8 h-8 text-slate-300" />
                      <p style={{ fontSize: '14px', fontWeight: 500 }}>Không tìm thấy người dùng nào phù hợp</p>
                    </div>
                  </td>
                </tr>
              ) : (
                filteredUsers.map((u) => {
                  const isBanned = u.is_banned === 1;
                  const isProcessing = actionLoadingId === u.id;
                  const givenCount = Number(u.total_given) || 0;
                  const receivedCount = Number(u.total_received) || 0;

                  return (
                    <tr 
                      key={u.id}
                      className={`table-body-row ${isBanned ? 'banned' : ''}`}
                    >
                      {/* Cột 1: Người dùng */}
                      <td className="table-cell">
                        <div className="user-profile-cell">
                          <div className="user-avatar-circle">
                            {u.avatar_url ? (
                              <img src={getFullImageUrl(u.avatar_url)} alt={u.name} className="user-avatar-img" />
                            ) : (
                              <User className="w-5 h-5 text-slate-500" />
                            )}
                          </div>
                          <div>
                            <span className="user-name-text">{u.name || 'Chưa đặt tên'}</span>
                          </div>
                        </div>
                      </td>

                      {/* Cột 2: Liên hệ */}
                      <td className="table-cell">
                        <div className="contact-stack">
                          <div className="contact-item">
                            <Mail className="w-3.5 h-3.5 text-slate-400 shrink-0" />
                            <span style={{ fontFamily: 'monospace' }}>{u.email}</span>
                          </div>
                          {u.phone_number && (
                            <div className="contact-item sub">
                              <Phone className="w-3.5 h-3.5 text-slate-400 shrink-0" />
                              <span>{u.phone_number}</span>
                            </div>
                          )}
                        </div>
                      </td>

                      {/* Cột 3: Hoạt động (Đã cho & Đã nhận) */}
                      <td className="table-cell">
                        <div className="activity-badges-wrap">
                          {/* Nút Đã cho */}
                          <span 
                            className={`activity-badge ${givenCount > 0 ? 'given-active' : 'empty'}`}
                            title={`${givenCount} món đồ đã trao tặng`}
                          >
                            <Gift className="w-3.5 h-3.5" />
                            <span>{givenCount} đã cho</span>
                          </span>

                          {/* Nút Đã nhận */}
                          <span 
                            className={`activity-badge ${receivedCount > 0 ? 'received-active' : 'empty'}`}
                            title={`${receivedCount} món đồ đã nhận`}
                          >
                            <Inbox className="w-3.5 h-3.5" />
                            <span>{receivedCount} đã nhận</span>
                          </span>
                        </div>
                      </td>

                      {/* Cột 4: Trạng thái (Online / Offline / Banned) */}
                      <td className="table-cell">
                        {isBanned ? (
                          <span className="status-pill banned">
                            <UserX className="w-3.5 h-3.5 text-rose-600" />
                            <span>Đã bị khóa</span>
                          </span>
                        ) : u.is_online ? (
                          <span className="status-pill online">
                            <span className="pulse-dot-green animate-pulse"></span>
                            <span>Online</span>
                          </span>
                        ) : (
                          <span 
                            className="status-pill offline"
                            title={u.last_seen_at ? `Lần cuối hoạt động: ${new Date(u.last_seen_at).toLocaleString('vi-VN')}` : 'Chưa có hoạt động'}
                          >
                            <span className="dot-grey"></span>
                            <span>{formatLastSeen(u.last_seen_at)}</span>
                          </span>
                        )}
                      </td>

                      {/* Cột 5: Ngày tham gia */}
                      <td className="table-cell" style={{ fontSize: '12px', color: '#64748b' }}>
                        <div style={{ display: 'flex', alignItems: 'center', gap: '6px' }}>
                          <Calendar className="w-3.5 h-3.5 text-slate-400" />
                          <span>
                            {u.created_at ? new Date(u.created_at).toLocaleDateString('vi-VN', {
                              day: '2-digit',
                              month: '2-digit',
                              year: 'numeric'
                            }) : 'N/A'}
                          </span>
                        </div>
                      </td>

                      {/* Cột 6: Thao tác */}
                      <td className="table-cell" style={{ textAlign: 'right' }}>
                        <div className="actions-wrap">
                          {/* Khóa / Mở khóa */}
                          <button
                            onClick={() => handleToggleBan(u)}
                            disabled={isProcessing}
                            className={`btn-ban-action ${isBanned ? 'unlock' : 'lock'}`}
                            title={isBanned ? 'Mở khóa tài khoản' : 'Khóa tài khoản do vi phạm'}
                          >
                            {isBanned ? (
                              <>
                                <UserCheck className="w-3.5 h-3.5" />
                                <span>Mở khóa</span>
                              </>
                            ) : (
                              <>
                                <UserX className="w-3.5 h-3.5" />
                                <span>Khóa</span>
                              </>
                            )}
                          </button>

                          {/* Xóa vĩnh viễn */}
                          <button
                            onClick={() => handleDeleteUser(u)}
                            disabled={isProcessing}
                            className="btn-delete-action"
                            title="Xóa tài khoản vĩnh viễn"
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
    </div>
  );
};

export default UsersPage;

