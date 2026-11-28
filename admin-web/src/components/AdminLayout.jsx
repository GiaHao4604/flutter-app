import React, { useState, useEffect, useCallback } from 'react';
import { Outlet, NavLink, useNavigate, useLocation } from 'react-router-dom';
import { io } from 'socket.io-client';
import { useAuth } from '../context/AuthContext';
import axiosClient from '../api/axiosClient';
import { getFullImageUrl } from '../utils/adminHelpers';
import AdminProfileModal from './AdminProfileModal';
import { 
  Home, 
  Users, 
  Package, 
  Repeat, 
  LogOut, 
  ChevronDown,
  ChevronRight,
  Menu,
  X,
  User,
  UserCog,
  ShieldAlert,
  MessageSquare,
  Bell,
  Send,
  CheckCircle,
  History,
  Settings
} from 'lucide-react';
import '../styles/AdminLayout.css';

const SOCKET_ORIGIN = new URL(
  axiosClient.defaults.baseURL || window.location.origin,
  window.location.origin
).origin;

const AdminLayout = () => {
  const { user, token, logout } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();
  const [isUserMenuOpen, setIsUserMenuOpen] = useState(false);
  const [isProfileModalOpen, setIsProfileModalOpen] = useState(false);
  const [isMobileSidebarOpen, setIsMobileSidebarOpen] = useState(false);
  const [realtimeToast, setRealtimeToast] = useState(null);
  // Tài khoản sub-menu open state — auto-open if on /admins or /users
  const [isAccountMenuOpen, setIsAccountMenuOpen] = useState(
    () => ['/admins', '/users'].includes(window.location.pathname)
  );

  // Notification State
  const [isNotifOpen, setIsNotifOpen] = useState(false);
  const [alertsData, setAlertsData] = useState({
    unread_total: 0,
    pending_reports_count: 0,
    pending_feedbacks_count: 0,
    alerts: []
  });

  // Broadcast Modal State
  const [isBroadcastModalOpen, setIsBroadcastModalOpen] = useState(false);
  const [broadcastTab, setBroadcastTab] = useState('compose');
  const [broadcastTarget, setBroadcastTarget] = useState('all');
  const [broadcastTitle, setBroadcastTitle] = useState('');
  const [broadcastBody, setBroadcastBody] = useState('');
  const [isSendingBroadcast, setIsSendingBroadcast] = useState(false);
  const [broadcastSuccessMsg, setBroadcastSuccessMsg] = useState(null);
  const [broadcastHistory, setBroadcastHistory] = useState([]);
  const [isLoadingHistory, setIsLoadingHistory] = useState(false);

  const menuItems = [
    { name: 'Báo cáo vi phạm', path: '/reports', icon: ShieldAlert, badge: alertsData.pending_reports_count },
    { name: 'Góp ý & Báo lỗi', path: '/feedbacks', icon: MessageSquare, badge: alertsData.pending_feedbacks_count },
    { name: 'Nhật ký hoạt động', path: '/audit-logs', icon: History },
  ];

  const isAccountActive = ['/admins', '/users'].includes(location.pathname);

  const fetchAlerts = useCallback(async () => {
    try {
      const res = await axiosClient.get('/api/admin/notifications/alerts');
      if (res?.success) {
        setAlertsData({
          unread_total: res.unread_total || 0,
          pending_reports_count: res.pending_reports_count || 0,
          pending_feedbacks_count: res.pending_feedbacks_count || 0,
          alerts: res.alerts || []
        });
      }
    } catch (_) {}
  }, []);

  useEffect(() => {
    fetchAlerts();
    const interval = setInterval(fetchAlerts, 30000);
    return () => clearInterval(interval);
  }, [fetchAlerts]);

  // Kết nối Socket.IO realtime nhận thông báo tức thì khi có báo cáo / góp ý mới
  useEffect(() => {
    if (!token) return;
    const socket = io(SOCKET_ORIGIN, {
      auth: { token },
      transports: ['websocket', 'polling'],
    });

    socket.on('admin_new_alert', (payload) => {
      fetchAlerts();
      const label = payload?.type === 'report' ? 'Báo cáo vi phạm mới' : 'Ý kiến đóng góp mới';
      const detail = payload?.reason || payload?.topic || payload?.body || '';
      setRealtimeToast({ label, detail });
      setTimeout(() => setRealtimeToast(null), 5000);
    });

    return () => {
      socket.disconnect();
    };
  }, [token, fetchAlerts]);

  const handleLogout = () => {
    logout();
    navigate('/login');
  };

  const fetchBroadcastHistory = useCallback(async () => {
    try {
      setIsLoadingHistory(true);
      const res = await axiosClient.get('/api/admin/notifications/history?limit=30');
      if (res?.success) {
        setBroadcastHistory(res.data || []);
      }
    } catch (_) {
    } finally {
      setIsLoadingHistory(false);
    }
  }, []);

  const handleSendBroadcast = async (e) => {
    e.preventDefault();
    if (!broadcastTitle.trim() || !broadcastBody.trim()) {
      alert('Vui lòng nhập đầy đủ tiêu đề và nội dung');
      return;
    }

    try {
      setIsSendingBroadcast(true);
      const res = await axiosClient.post('/api/admin/notifications/broadcast', {
        target: broadcastTarget,
        title: broadcastTitle.trim(),
        body: broadcastBody.trim()
      });

      if (res?.success) {
        setBroadcastSuccessMsg(res.message || 'Đã gửi thông báo thành công!');
        setBroadcastTitle('');
        setBroadcastBody('');
        fetchBroadcastHistory();
        setTimeout(() => {
          setBroadcastSuccessMsg(null);
          setIsBroadcastModalOpen(false);
        }, 2000);
      }
    } catch (err) {
      alert(err.message || 'Lỗi khi gửi thông báo');
    } finally {
      setIsSendingBroadcast(false);
    }
  };

  return (
    <div className="admin-layout-root">
      {/* Mobile Sidebar Overlay */}
      {isMobileSidebarOpen && (
        <div 
          className="fixed inset-0 bg-black/50 z-40 lg:hidden"
          onClick={() => setIsMobileSidebarOpen(false)}
        />
      )}

      {/* 1. THANH SIDEBAR BÊN TRÁI */}
      <aside 
        className={`admin-sidebar ${
          isMobileSidebarOpen ? 'translate-x-0' : '-translate-x-full lg:translate-x-0'
        }`}
      >
        <div className="flex flex-col flex-1 min-h-0">
          {/* Khối Logo */}
          <div className="sidebar-logo-box">
            <div className="flex items-center gap-2.5">
              <div className="logo-leaf-icon">
                <svg 
                  xmlns="http://www.w3.org/2000/svg" 
                  viewBox="0 0 24 24" 
                  fill="currentColor" 
                  className="w-5 h-5"
                >
                  <path d="M21 3C11.5 3 4.5 10 4.5 19.5c0 .3.02.6.05.9L3 21.9l1.5-1.5c.3.03.6.05.9.05C15 20.5 22 13.5 22 4a1 1 0 0 0-1-1zm-9.9 14.9c-2.3-2.3-3.6-5.4-3.6-8.7 3.3 0 6.4 1.3 8.7 3.6-2 3.1-4.1 5.1-5.1 5.1z"/>
                </svg>
              </div>
              <span className="logo-brand-text">Admin</span>
            </div>

            <button 
              className="lg:hidden text-slate-400 hover:text-white"
              onClick={() => setIsMobileSidebarOpen(false)}
            >
              <X className="w-5 h-5" />
            </button>
          </div>

          {/* Danh sách Menu */}
          <nav className="sidebar-nav-menu">
            {/* Mục: Tổng quan & Thống kê */}
            <NavLink
              to="/dashboard"
              onClick={() => setIsMobileSidebarOpen(false)}
              className={({ isActive }) => `menu-nav-link ${isActive ? 'active' : ''}`}
            >
              <Home className="w-4 h-4 shrink-0" />
              <span className="flex-1">Tổng quan & Thống kê</span>
            </NavLink>

            {/* Mục: Tài khoản (collapsible) */}
            <div className="sidebar-group">
              <button
                className={`menu-nav-link w-full ${isAccountActive ? 'active' : ''}`}
                onClick={() => setIsAccountMenuOpen(prev => !prev)}
              >
                <Users className="w-4 h-4 shrink-0" />
                <span className="flex-1 text-left">Tài khoản</span>
                {isAccountMenuOpen
                  ? <ChevronDown className="w-3.5 h-3.5 text-slate-400 shrink-0 transition-transform" />
                  : <ChevronRight className="w-3.5 h-3.5 text-slate-400 shrink-0 transition-transform" />
                }
              </button>

              {/* Sub-menu trượt xuống */}
              <div className={`sidebar-submenu ${isAccountMenuOpen ? 'open' : ''}`}>
                <NavLink
                  to="/admins"
                  onClick={() => setIsMobileSidebarOpen(false)}
                  className={({ isActive }) => `submenu-nav-link ${isActive ? 'active' : ''}`}
                >
                  <UserCog className="w-3.5 h-3.5 shrink-0" />
                  <span>Admin</span>
                </NavLink>
                <NavLink
                  to="/users"
                  onClick={() => setIsMobileSidebarOpen(false)}
                  className={({ isActive }) => `submenu-nav-link ${isActive ? 'active' : ''}`}
                >
                  <User className="w-3.5 h-3.5 shrink-0" />
                  <span>Người dùng</span>
                </NavLink>
              </div>
            </div>

            {/* 3. Mục: Giao dịch */}
            <NavLink
              to="/transactions"
              onClick={() => setIsMobileSidebarOpen(false)}
              className={({ isActive }) => `menu-nav-link ${isActive ? 'active' : ''}`}
            >
              <Repeat className="w-4 h-4 shrink-0" />
              <span className="flex-1">Giao dịch</span>
            </NavLink>

            {/* 4. Mục: Bài đăng */}
            <NavLink
              to="/posts"
              onClick={() => setIsMobileSidebarOpen(false)}
              className={({ isActive }) => `menu-nav-link ${isActive ? 'active' : ''}`}
            >
              <Package className="w-4 h-4 shrink-0" />
              <span className="flex-1">Bài đăng</span>
            </NavLink>

            {/* Đường kẻ mờ nằm ngang phân cách nằm dưới số 4 */}
            <div className="sidebar-divider" />

            {/* Các mục hỗ trợ & kiểm duyệt: 5. Báo cáo vi phạm, 6. Góp ý & Báo lỗi */}
            {menuItems.map((item) => {
              const Icon = item.icon;
              return (
                <NavLink
                  key={item.path}
                  to={item.path}
                  onClick={() => setIsMobileSidebarOpen(false)}
                  className={({ isActive }) =>
                    `menu-nav-link ${isActive ? 'active' : ''}`
                  }
                >
                  <Icon className="w-4 h-4 shrink-0" />
                  <span className="flex-1">{item.name}</span>
                  {item.badge > 0 && (
                    <span className="px-1.5 py-0.5 text-[10px] font-extrabold bg-rose-500 text-white rounded-full">
                      {item.badge}
                    </span>
                  )}
                </NavLink>
              );
            })}
          </nav>
        </div>

        {/* Nút Đăng xuất ở chân Sidebar */}
        <div className="sidebar-footer-box">
          <button
            onClick={handleLogout}
            className="logout-sidebar-btn"
          >
            <LogOut className="w-4 h-4" />
            <span>Đăng xuất</span>
          </button>
        </div>
      </aside>

      {/* 2. KHU VỰC NỘI DUNG CHÍNH (RIGHT MAIN WRAPPER) */}
      <div className="admin-main-wrapper">
        {/* Thanh Header trên cùng */}
        <header className="admin-top-header">
          {/* Mobile Menu Toggle */}
          <button
            onClick={() => setIsMobileSidebarOpen(true)}
            className="lg:hidden p-2 rounded-lg text-slate-600 hover:bg-slate-100"
          >
            <Menu className="w-6 h-6" />
          </button>

          {/* Nhãn Hệ Thống */}
          <div className="hidden lg:block">
            <span className="header-system-label">
              LắcKy Quản Trị Hệ Thống
            </span>
          </div>

          <div className="relative ml-auto flex items-center gap-3">
            {/* Nút Nhanh: Gửi thông báo hệ thống */}
            <button
              onClick={() => setIsBroadcastModalOpen(true)}
              className="hidden sm:flex items-center gap-1.5 px-3 py-1.5 bg-teal-50 hover:bg-teal-100 text-teal-800 rounded-xl text-xs font-bold transition border border-teal-200"
              title="Soạn và gửi thông báo đến người dùng app"
            >
              <Send className="w-3.5 h-3.5" />
              <span>Gửi thông báo</span>
            </button>

            {/* CHUÔNG THÔNG BÁO TỪ NGƯỜI DÙNG (NOTIFICATION BELL) */}
            <div className="relative">
              <button
                onClick={() => setIsNotifOpen(!isNotifOpen)}
                className="relative p-2 rounded-xl text-slate-600 hover:bg-slate-100 transition"
                title="Thông báo mới từ người dùng"
              >
                <Bell className="w-5 h-5" />
                {alertsData.unread_total > 0 && (
                  <span className="absolute top-1 right-1 flex items-center justify-center min-w-[18px] h-[18px] px-1 text-[10px] font-extrabold bg-rose-600 text-white rounded-full animate-pulse">
                    {alertsData.unread_total}
                  </span>
                )}
              </button>

              {/* Dropdown Chuông Thông Báo */}
              {isNotifOpen && (
                <div 
                  className="absolute right-0 top-12 w-80 sm:w-96 bg-white rounded-2xl shadow-2xl border border-slate-200 py-3 z-50 animate-in fade-in slide-in-from-top-2 duration-150"
                  onClick={(e) => e.stopPropagation()}
                >
                  <div className="px-4 pb-2.5 border-b border-slate-100 flex items-center justify-between">
                    <div>
                      <h4 className="text-xs font-bold text-slate-800 uppercase tracking-wider">
                        Thông báo từ người dùng
                      </h4>
                      <p className="text-[11px] text-slate-400">
                        {alertsData.unread_total > 0
                          ? `Có ${alertsData.unread_total} khiếu nại & góp ý mới chờ xử lý`
                          : 'Hiện không có thông báo mới'}
                      </p>
                    </div>
                    <button
                      onClick={() => setIsBroadcastModalOpen(true)}
                      className="text-xs font-bold text-teal-600 hover:text-teal-700"
                    >
                      + Gửi tin
                    </button>
                  </div>

                  <div className="max-h-72 overflow-y-auto divide-y divide-slate-100">
                    {alertsData.alerts.length === 0 ? (
                      <div className="py-8 text-center text-slate-400 text-xs">
                        <CheckCircle className="w-8 h-8 mx-auto text-emerald-500 mb-1.5 opacity-80" />
                        <span>Hệ thống đang hoạt động ổn định</span>
                      </div>
                    ) : (
                      alertsData.alerts.map((alert, idx) => (
                        <div
                          key={idx}
                          onClick={() => {
                            setIsNotifOpen(false);
                            if (alert.type === 'report') navigate('/reports');
                            else navigate('/feedbacks');
                          }}
                          className="p-3 hover:bg-slate-50 transition cursor-pointer flex items-start gap-2.5"
                        >
                          {alert.type === 'report' ? (
                            <div className="p-1.5 rounded-lg bg-rose-50 text-rose-600 shrink-0 mt-0.5">
                              <ShieldAlert className="w-4 h-4" />
                            </div>
                          ) : (
                            <div className="p-1.5 rounded-lg bg-teal-50 text-teal-600 shrink-0 mt-0.5">
                              <MessageSquare className="w-4 h-4" />
                            </div>
                          )}
                          <div className="flex-1 min-w-0">
                            <p className="text-xs font-bold text-slate-800 truncate">
                              {alert.type === 'report' ? 'Báo cáo vi phạm mới' : 'Ý kiến đóng góp mới'}
                            </p>
                            <p className="text-[11px] text-slate-600 line-clamp-2 mt-0.5">
                              <strong>{alert.sender_name}:</strong> {alert.reason || alert.topic || alert.body}
                            </p>
                          </div>
                        </div>
                      ))
                    )}
                  </div>

                  <div className="px-4 pt-2 border-t border-slate-100 flex items-center justify-between text-xs">
                    <button 
                      onClick={() => { setIsNotifOpen(false); navigate('/reports'); }}
                      className="text-slate-600 hover:text-slate-900 font-semibold"
                    >
                      Xem Báo cáo ({alertsData.pending_reports_count})
                    </button>
                    <button 
                      onClick={() => { setIsNotifOpen(false); navigate('/feedbacks'); }}
                      className="text-teal-700 hover:text-teal-900 font-bold"
                    >
                      Xem Góp ý ({alertsData.pending_feedbacks_count})
                    </button>
                  </div>
                </div>
              )}
            </div>

            {/* Khối User Profile trên Header */}
            <div 
              onClick={() => setIsUserMenuOpen(!isUserMenuOpen)}
              className="header-profile-btn cursor-pointer"
            >
              <div className="header-user-avatar overflow-hidden">
                {user?.avatar_url ? (
                  <img
                    src={getFullImageUrl(user.avatar_url)}
                    alt={user.name}
                    className="w-full h-full object-cover"
                  />
                ) : (
                  <User className="w-4 h-4" />
                )}
              </div>

              <span className="header-user-name">
                {user?.name || 'Admin'}
              </span>

              <ChevronDown className="w-4 h-4 text-slate-400" />
            </div>

            {/* Dropdown Menu User */}
            {isUserMenuOpen && (
              <div className="absolute right-0 top-12 w-52 bg-white rounded-2xl shadow-xl border border-slate-100 py-2 z-50 animate-in fade-in slide-in-from-top-2 duration-150">
                <div className="px-4 py-2 border-b border-slate-100">
                  <p className="text-xs font-semibold text-slate-800">{user?.name || 'Admin'}</p>
                  <p className="text-[11px] text-slate-400 truncate">{user?.email}</p>
                </div>
                <button
                  onClick={() => {
                    setIsUserMenuOpen(false);
                    setIsProfileModalOpen(true);
                  }}
                  className="w-full text-left px-4 py-2 text-xs font-medium text-slate-700 hover:bg-slate-50 flex items-center gap-2"
                >
                  <Settings className="w-4 h-4 text-teal-700" />
                  <span>Hồ sơ & Đổi mật khẩu</span>
                </button>
                <button
                  onClick={handleLogout}
                  className="w-full text-left px-4 py-2 text-xs font-medium text-rose-600 hover:bg-rose-50 flex items-center gap-2"
                >
                  <LogOut className="w-4 h-4" />
                  <span>Đăng xuất</span>
                </button>
              </div>
            )}
          </div>
        </header>

        {/* Vùng chứa nội dung trang */}
        <main className="admin-content-area">
          <Outlet />
        </main>
      </div>

            {/* MODAL GỬI THÔNG BÁO HỆ THỐNG ĐẾN NGƯỜI DÙNG APP */}
      {isBroadcastModalOpen && (
        <div
          className="broadcast-modal-overlay"
          onClick={() => setIsBroadcastModalOpen(false)}
        >
          <div
            className="broadcast-modal-content"
            onClick={(e) => e.stopPropagation()}
          >
            <div className="p-5 border-b border-slate-100 flex items-center justify-between">
              <div className="flex items-center gap-2">
                <Send className="w-5 h-5 text-teal-600" />
                <h3 className="font-bold text-slate-800 text-base">Thông báo đến người dùng App</h3>
              </div>
              <button 
                onClick={() => setIsBroadcastModalOpen(false)}
                className="p-1 text-slate-400 hover:text-slate-600 rounded-lg hover:bg-slate-100"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <div className="px-5 pt-3 border-b border-slate-100 flex items-center gap-2">
              <button
                type="button"
                onClick={() => setBroadcastTab('compose')}
                className={`px-3 py-2 text-xs font-bold border-b-2 transition ${
                  broadcastTab === 'compose'
                    ? 'border-teal-600 text-teal-700'
                    : 'border-transparent text-slate-500 hover:text-slate-700'
                }`}
              >
                Soạn thông báo
              </button>
              <button
                type="button"
                onClick={() => {
                  setBroadcastTab('history');
                  fetchBroadcastHistory();
                }}
                className={`px-3 py-2 text-xs font-bold border-b-2 transition flex items-center gap-1.5 ${
                  broadcastTab === 'history'
                    ? 'border-teal-600 text-teal-700'
                    : 'border-transparent text-slate-500 hover:text-slate-700'
                }`}
              >
                <History className="w-3.5 h-3.5" />
                <span>Lịch sử đã gửi</span>
              </button>
            </div>

            {broadcastTab === 'compose' ? (
              <form onSubmit={handleSendBroadcast} className="broadcast-modal-body space-y-4">
                {broadcastSuccessMsg && (
                  <div className="p-3 bg-emerald-50 border border-emerald-200 text-emerald-800 rounded-xl text-xs font-bold flex items-center gap-2">
                    <CheckCircle className="w-4 h-4" />
                    <span>{broadcastSuccessMsg}</span>
                  </div>
                )}

                <div>
                  <label className="block text-xs font-bold text-slate-700 uppercase tracking-wider mb-1.5">
                    Đối tượng nhận thông báo:
                  </label>
                  <select 
                    value={broadcastTarget}
                    onChange={(e) => setBroadcastTarget(e.target.value)}
                    className="w-full p-2.5 text-xs border border-slate-200 rounded-xl focus:border-teal-600 focus:outline-none bg-slate-50"
                  >
                    <option value="all">📢 Tất cả người dùng trên hệ thống (Thông báo chung)</option>
                  </select>
                </div>

                <div>
                  <label className="block text-xs font-bold text-slate-700 uppercase tracking-wider mb-1.5">
                    Tiêu đề thông báo:
                  </label>
                  <input 
                    type="text"
                    value={broadcastTitle}
                    onChange={(e) => setBroadcastTitle(e.target.value)}
                    placeholder="Ví dụ: Chiến dịch Tuần lễ Trao tặng Đồ cũ Đà Nẵng..."
                    className="w-full p-2.5 text-xs border border-slate-200 rounded-xl focus:border-teal-600 focus:outline-none"
                    required
                  />
                </div>

                <div>
                  <label className="block text-xs font-bold text-slate-700 uppercase tracking-wider mb-1.5">
                    Nội dung thông báo:
                  </label>
                  <textarea 
                    value={broadcastBody}
                    onChange={(e) => setBroadcastBody(e.target.value)}
                    placeholder="Nhập nội dung thông báo... Thông báo này sẽ xuất hiện ngay trong tab Thông báo của ứng dụng trên điện thoại người dùng."
                    className="broadcast-textarea w-full p-3 text-xs border border-slate-200 rounded-xl focus:border-teal-600 focus:outline-none"
                    required
                  />
                </div>

                <div className="flex items-center justify-end gap-2.5 pt-2">
                  <button 
                    type="button"
                    onClick={() => setIsBroadcastModalOpen(false)}
                    className="px-4 py-2 text-xs font-semibold text-slate-600 hover:bg-slate-100 rounded-xl transition"
                  >
                    Hủy
                  </button>
                  <button 
                    type="submit"
                    disabled={isSendingBroadcast}
                    className="px-4 py-2 text-xs font-bold text-white bg-teal-600 hover:bg-teal-700 rounded-xl flex items-center gap-2 shadow-sm transition disabled:opacity-50"
                  >
                    <Send className="w-3.5 h-3.5" />
                    <span>{isSendingBroadcast ? 'Đang gửi...' : 'Gửi thông báo ngay'}</span>
                  </button>
                </div>
              </form>
            ) : (
              <div className="broadcast-modal-body space-y-2.5">
                {isLoadingHistory ? (
                  <p className="text-xs text-slate-400 text-center py-8">Đang tải lịch sử thông báo...</p>
                ) : broadcastHistory.length === 0 ? (
                  <p className="text-xs text-slate-400 text-center py-8">Chưa có thông báo nào được gửi.</p>
                ) : (
                  broadcastHistory.map((item) => (
                    <div key={item.id} className="p-3 rounded-xl border border-slate-100 bg-slate-50/70 space-y-1">
                      <div className="flex items-center justify-between gap-2">
                        <span className={`px-2 py-0.5 rounded-md text-[10px] font-bold ${
                          item.target_id === 'all'
                            ? 'bg-teal-50 text-teal-700'
                            : 'bg-amber-50 text-amber-700'
                        }`}>
                          {item.target_id === 'all' ? 'Toàn hệ thống' : `Người dùng #${item.target_id}`}
                        </span>
                        <span className="text-[11px] text-slate-400">
                          {item.created_at ? new Date(item.created_at).toLocaleString('vi-VN') : ''}
                        </span>
                      </div>
                      <p className="text-xs font-medium text-slate-700">{item.details || item.action}</p>
                      <p className="text-[11px] text-slate-400">Gửi bởi: {item.admin_name || item.admin_email || 'Admin'}</p>
                    </div>
                  ))
                )}
              </div>
            )}
          </div>
        </div>
      )}
      {/* Modal Hồ sơ & Đổi mật khẩu Admin */}
      <AdminProfileModal
        open={isProfileModalOpen}
        onClose={() => setIsProfileModalOpen(false)}
      />

      {/* Toast cảnh báo tức thì qua Socket.IO */}
      {realtimeToast && (
        <div className="rc-toast rc-toast-success cursor-pointer" onClick={() => setRealtimeToast(null)}>
          <Bell className="w-4 h-4 text-teal-700 shrink-0" />
          <div className="min-w-0">
            <p className="font-bold text-xs">{realtimeToast.label}</p>
            {realtimeToast.detail && (
              <p className="text-[11px] opacity-85 truncate max-w-[260px]">{realtimeToast.detail}</p>
            )}
          </div>
        </div>
      )}
    </div>
  );
};

export default AdminLayout;
