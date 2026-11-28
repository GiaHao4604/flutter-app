import React, { useState, useEffect } from 'react';
import axiosClient from '../api/axiosClient';
import { useAuth } from '../context/AuthContext';
import { getFullImageUrl } from '../utils/adminHelpers';
import { X, User, Lock, CheckCircle, AlertTriangle, Camera } from 'lucide-react';

const AdminProfileModal = ({ open, onClose }) => {
  const { user, updateUser } = useAuth();
  const [activeTab, setActiveTab] = useState('profile'); // 'profile' | 'password'

  // Profile form
  const [name, setName] = useState('');
  const [phone, setPhone] = useState('');
  const [isSavingProfile, setIsSavingProfile] = useState(false);
  const [isUploadingAvatar, setIsUploadingAvatar] = useState(false);

  // Password form
  const [currentPassword, setCurrentPassword] = useState('');
  const [newPassword, setNewPassword] = useState('');
  const [confirmPassword, setConfirmPassword] = useState('');
  const [isSavingPwd, setIsSavingPwd] = useState(false);

  const [feedback, setFeedback] = useState(null);

  useEffect(() => {
    if (open && user) {
      setName(user.name || '');
      setPhone(user.phone_number || '');
      setCurrentPassword('');
      setNewPassword('');
      setConfirmPassword('');
      setFeedback(null);
    }
  }, [open, user]);

  if (!open) return null;

  const handleSaveProfile = async (e) => {
    e.preventDefault();
    if (!name.trim()) {
      setFeedback({ type: 'error', text: 'Tên hiển thị không được để trống' });
      return;
    }

    try {
      setIsSavingProfile(true);
      setFeedback(null);
      const res = await axiosClient.put('/api/auth/me', {
        name: name.trim(),
        phone_number: phone.trim(),
      });
      if (res?.success) {
        updateUser({
          name: res.data?.name || name.trim(),
          phone_number: res.data?.phone_number || phone.trim(),
        });
        setFeedback({ type: 'success', text: 'Đã cập nhật thông tin cá nhân thành công!' });
      }
    } catch (err) {
      setFeedback({ type: 'error', text: err.message || 'Lỗi khi cập nhật hồ sơ' });
    } finally {
      setIsSavingProfile(false);
    }
  };

  const handleAvatarChange = async (e) => {
    const file = e.target.files?.[0];
    if (!file) return;

    try {
      setIsUploadingAvatar(true);
      setFeedback(null);
      const formData = new FormData();
      formData.append('avatar', file);
      const res = await axiosClient.post('/api/auth/upload-avatar', formData, {
        headers: { 'Content-Type': 'multipart/form-data' },
      });
      if (res?.success && res?.avatar_url) {
        updateUser({ avatar_url: res.avatar_url });
        setFeedback({ type: 'success', text: 'Đã cập nhật ảnh đại diện!' });
      }
    } catch (err) {
      setFeedback({ type: 'error', text: err.message || 'Không thể tải ảnh đại diện' });
    } finally {
      setIsUploadingAvatar(false);
    }
  };

  const handleChangePassword = async (e) => {
    e.preventDefault();
    if (!currentPassword || !newPassword || !confirmPassword) {
      setFeedback({ type: 'error', text: 'Vui lòng điền đầy đủ thông tin mật khẩu' });
      return;
    }
    if (newPassword.length < 6) {
      setFeedback({ type: 'error', text: 'Mật khẩu mới phải có ít nhất 6 ký tự' });
      return;
    }
    if (newPassword !== confirmPassword) {
      setFeedback({ type: 'error', text: 'Mật khẩu xác nhận không khớp' });
      return;
    }

    try {
      setIsSavingPwd(true);
      setFeedback(null);
      const res = await axiosClient.patch('/api/auth/me/password', {
        currentPassword,
        newPassword,
        confirmPassword,
      });
      if (res?.success) {
        setFeedback({ type: 'success', text: 'Đổi mật khẩu thành công!' });
        setCurrentPassword('');
        setNewPassword('');
        setConfirmPassword('');
      }
    } catch (err) {
      setFeedback({ type: 'error', text: err.message || 'Mật khẩu hiện tại không đúng' });
    } finally {
      setIsSavingPwd(false);
    }
  };

  return (
    <div className="rc-modal-overlay" onClick={onClose}>
      <div
        className="w-full max-w-md bg-white rounded-2xl shadow-2xl border border-slate-200 overflow-hidden"
        onClick={(e) => e.stopPropagation()}
      >
        {/* Header */}
        <div className="px-5 py-4 border-b border-slate-100 flex items-center justify-between">
          <div>
            <h3 className="font-bold text-slate-900 text-base">Tài khoản Quản trị viên</h3>
            <p className="text-[11px] text-slate-500">{user?.email}</p>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="p-1.5 text-slate-400 hover:text-slate-600 rounded-lg hover:bg-slate-100"
          >
            <X className="w-4 h-4" />
          </button>
        </div>

        {/* Tabs */}
        <div className="px-5 pt-3 flex gap-2 border-b border-slate-100 bg-slate-50">
          <button
            type="button"
            onClick={() => { setActiveTab('profile'); setFeedback(null); }}
            className={`px-3.5 py-2 text-xs font-bold border-b-2 transition flex items-center gap-1.5 ${
              activeTab === 'profile'
                ? 'border-teal-700 text-teal-800'
                : 'border-transparent text-slate-500 hover:text-slate-800'
            }`}
          >
            <User className="w-3.5 h-3.5" />
            <span>Hồ sơ cá nhân</span>
          </button>
          <button
            type="button"
            onClick={() => { setActiveTab('password'); setFeedback(null); }}
            className={`px-3.5 py-2 text-xs font-bold border-b-2 transition flex items-center gap-1.5 ${
              activeTab === 'password'
                ? 'border-teal-700 text-teal-800'
                : 'border-transparent text-slate-500 hover:text-slate-800'
            }`}
          >
            <Lock className="w-3.5 h-3.5" />
            <span>Đổi mật khẩu</span>
          </button>
        </div>

        <div className="p-5 space-y-4">
          {feedback && (
            <div
              className={`p-3 rounded-xl text-xs font-semibold flex items-center gap-2 border ${
                feedback.type === 'error'
                  ? 'bg-rose-50 text-rose-800 border-rose-200'
                  : 'bg-emerald-50 text-emerald-800 border-emerald-200'
              }`}
            >
              {feedback.type === 'error' ? (
                <AlertTriangle className="w-4 h-4 shrink-0" />
              ) : (
                <CheckCircle className="w-4 h-4 shrink-0" />
              )}
              <span>{feedback.text}</span>
            </div>
          )}

          {activeTab === 'profile' ? (
            <form onSubmit={handleSaveProfile} className="space-y-4">
              {/* Avatar */}
              <div className="flex items-center gap-4">
                <div className="relative w-16 h-16 rounded-full bg-teal-100 text-teal-800 font-bold flex items-center justify-center text-lg overflow-hidden border border-teal-200 shrink-0">
                  {user?.avatar_url ? (
                    <img
                      src={getFullImageUrl(user.avatar_url)}
                      alt={user.name}
                      className="w-full h-full object-cover"
                    />
                  ) : (
                    <span>{user?.name ? user.name.charAt(0).toUpperCase() : 'A'}</span>
                  )}
                </div>
                <div>
                  <label className="inline-flex items-center gap-1.5 px-3 py-1.5 bg-slate-100 hover:bg-slate-200 text-slate-700 rounded-lg text-xs font-semibold cursor-pointer transition">
                    <Camera className="w-3.5 h-3.5" />
                    <span>{isUploadingAvatar ? 'Đang tải...' : 'Đổi ảnh đại diện'}</span>
                    <input
                      type="file"
                      accept="image/*"
                      onChange={handleAvatarChange}
                      disabled={isUploadingAvatar}
                      className="hidden"
                    />
                  </label>
                  <p className="text-[11px] text-slate-400 mt-1">
                    Vai trò: <strong>{user?.role === 'director_admin' ? 'Giám đốc Quản trị' : 'Quản trị viên'}</strong>
                  </p>
                </div>
              </div>

              <div>
                <label className="block text-xs font-bold text-slate-700 mb-1">Tên hiển thị</label>
                <input
                  type="text"
                  value={name}
                  onChange={(e) => setName(e.target.value)}
                  className="w-full p-2.5 text-xs border border-slate-200 rounded-xl focus:border-teal-600 focus:outline-none"
                  required
                />
              </div>

              <div>
                <label className="block text-xs font-bold text-slate-700 mb-1">Số điện thoại (tùy chọn)</label>
                <input
                  type="text"
                  value={phone}
                  onChange={(e) => setPhone(e.target.value)}
                  placeholder="Nhập số điện thoại liên hệ..."
                  className="w-full p-2.5 text-xs border border-slate-200 rounded-xl focus:border-teal-600 focus:outline-none"
                />
              </div>

              <div className="flex justify-end gap-2 pt-2">
                <button
                  type="button"
                  onClick={onClose}
                  className="px-4 py-2 text-xs font-semibold text-slate-600 hover:bg-slate-100 rounded-xl"
                >
                  Đóng
                </button>
                <button type="submit" disabled={isSavingProfile} className="rc-btn-primary">
                  {isSavingProfile ? 'Đang lưu...' : 'Lưu thay đổi'}
                </button>
              </div>
            </form>
          ) : (
            <form onSubmit={handleChangePassword} className="space-y-3.5">
              <div>
                <label className="block text-xs font-bold text-slate-700 mb-1">Mật khẩu hiện tại</label>
                <input
                  type="password"
                  value={currentPassword}
                  onChange={(e) => setCurrentPassword(e.target.value)}
                  placeholder="Nhập mật khẩu đang dùng..."
                  className="w-full p-2.5 text-xs border border-slate-200 rounded-xl focus:border-teal-600 focus:outline-none"
                  required
                />
              </div>

              <div>
                <label className="block text-xs font-bold text-slate-700 mb-1">Mật khẩu mới</label>
                <input
                  type="password"
                  value={newPassword}
                  onChange={(e) => setNewPassword(e.target.value)}
                  placeholder="Ít nhất 6 ký tự..."
                  className="w-full p-2.5 text-xs border border-slate-200 rounded-xl focus:border-teal-600 focus:outline-none"
                  required
                />
              </div>

              <div>
                <label className="block text-xs font-bold text-slate-700 mb-1">Xác nhận mật khẩu mới</label>
                <input
                  type="password"
                  value={confirmPassword}
                  onChange={(e) => setConfirmPassword(e.target.value)}
                  placeholder="Nhập lại mật khẩu mới..."
                  className="w-full p-2.5 text-xs border border-slate-200 rounded-xl focus:border-teal-600 focus:outline-none"
                  required
                />
              </div>

              <div className="flex justify-end gap-2 pt-2">
                <button
                  type="button"
                  onClick={onClose}
                  className="px-4 py-2 text-xs font-semibold text-slate-600 hover:bg-slate-100 rounded-xl"
                >
                  Đóng
                </button>
                <button type="submit" disabled={isSavingPwd} className="rc-btn-primary">
                  {isSavingPwd ? 'Đang cập nhật...' : 'Cập nhật mật khẩu'}
                </button>
              </div>
            </form>
          )}
        </div>
      </div>
    </div>
  );
};

export default AdminProfileModal;
