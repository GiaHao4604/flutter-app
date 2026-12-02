import React, { useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router-dom';
import { useAuth } from '../context/AuthContext';
import { 
  ShieldCheck, 
  Mail, 
  Lock, 
  Eye, 
  EyeOff, 
  ArrowRight, 
  AlertCircle, 
  Loader2,
  Server
} from 'lucide-react';
import '../styles/LoginPage.css';

const LoginPage = () => {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [errorMsg, setErrorMsg] = useState('');
  const [isSubmitting, setIsSubmitting] = useState(false);

  const { login } = useAuth();
  const navigate = useNavigate();
  const [searchParams] = useSearchParams();
  const isExpired = searchParams.get('expired') === '1';

  const handleSubmit = async (e) => {
    e.preventDefault();
    setErrorMsg('');

    if (!email.trim() || !password) {
      setErrorMsg('Vui lòng nhập đầy đủ Email nhân viên và Mật khẩu.');
      return;
    }

    try {
      setIsSubmitting(true);
      await login(email.trim(), password);
      navigate('/dashboard', { replace: true });
    } catch (err) {
      setErrorMsg(err.message || 'Đăng nhập thất bại. Vui lòng kiểm tra lại thông tin.');
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <div className="login-page-root">
      {/* Hiệu ứng nền */}
      <div className="glow-circle-top" />
      <div className="glow-circle-bottom" />

      <div className="login-content-box">
        {/* Logo & Header */}
        <div className="login-header-block">
          <div className="login-clover-logo">
            <img src="/logo.jpg" alt="LắcKy Logo" />
          </div>
          <h1 className="login-app-title">
            LắcKy <span className="portal-tag">Portal</span>
          </h1>
          <p className="login-app-desc">
            Hệ thống Quản trị & Điều hành Nền tảng Cho/Nhận Đồ Cũ
          </p>
        </div>

        {/* Card Đăng nhập */}
        <div className="login-card">
          <div>
            <h2 className="login-card-title">Đăng nhập Quản trị viên</h2>
            <p className="login-card-subtitle">
              Dành riêng cho nhân sự được phân quyền quản trị hệ thống.
            </p>
          </div>

          {/* Cảnh báo hết phiên */}
          {isExpired && !errorMsg && (
            <div className="login-error-alert" style={{ backgroundColor: 'rgba(245, 158, 11, 0.12)', borderColor: 'rgba(245, 158, 11, 0.3)', color: '#fcd34d' }}>
              <AlertCircle className="w-4 h-4 shrink-0 mt-0.5" />
              <span>Phiên làm việc đã hết hạn. Vui lòng đăng nhập lại để tiếp tục.</span>
            </div>
          )}

          {/* Cảnh báo lỗi */}
          {errorMsg && (
            <div className="login-error-alert">
              <AlertCircle className="w-4 h-4 shrink-0 mt-0.5" />
              <span>{errorMsg}</span>
            </div>
          )}

          <form onSubmit={handleSubmit}>
            {/* Trường Email */}
            <div className="login-field-group">
              <label className="login-label">
                Email nhân viên
              </label>
              <div className="input-with-icon-wrap">
                <Mail className="w-4 h-4 input-icon-left" />
                <input
                  type="email"
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  placeholder="admin@reconnect.com"
                  required
                  autoFocus
                  className="login-input"
                />
              </div>
            </div>

            {/* Trường Mật khẩu */}
            <div className="login-field-group">
              <label className="login-label">
                Mật khẩu
              </label>
              <div className="input-with-icon-wrap">
                <Lock className="w-4 h-4 input-icon-left" />
                <input
                  type={showPassword ? 'text' : 'password'}
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  placeholder="••••••••"
                  required
                  className="login-input"
                  style={{ paddingRight: '44px' }}
                />
                <button
                  type="button"
                  onClick={() => setShowPassword(!showPassword)}
                  className="toggle-password-btn"
                  tabIndex={-1}
                >
                  {showPassword ? <EyeOff className="w-4 h-4" /> : <Eye className="w-4 h-4" />}
                </button>
              </div>
            </div>

            {/* Nút Submit */}
            <button
              type="submit"
              disabled={isSubmitting}
              className="login-submit-btn"
            >
              {isSubmitting ? (
                <>
                  <Loader2 className="w-4 h-4 animate-spin" />
                  <span>Đang xác thực...</span>
                </>
              ) : (
                <>
                  <span>Đăng nhập hệ thống</span>
                  <ArrowRight className="w-4 h-4" />
                </>
              )}
            </button>
          </form>

          {/* Chú thích bảo mật */}
          <div className="security-badge-footer">
            <Server className="w-3.5 h-3.5 text-teal-600" />
            <span>Xác thực RBAC phân quyền bảo mật 2 tầng</span>
          </div>
        </div>

        {/* Footer info */}
        <p className="text-center text-xs text-white/80 mt-6">
          © {new Date().getFullYear()} LắcKy Platform. Bảo mật chuẩn Enterprise.
        </p>
      </div>
    </div>
  );
};

export default LoginPage;
