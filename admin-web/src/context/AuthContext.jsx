import React, { createContext, useContext, useState, useEffect } from 'react';
import axiosClient from '../api/axiosClient';

const AuthContext = createContext(null);

export const AuthProvider = ({ children }) => {
  const [user, setUser] = useState(null);
  const [token, setToken] = useState(null);
  const [isLoading, setIsLoading] = useState(true);

  useEffect(() => {
    // Tải thông tin phiên đăng nhập đã lưu
    try {
      const savedToken = localStorage.getItem('reconnect_admin_token');
      const savedUser = localStorage.getItem('reconnect_admin_user');

      if (savedToken && savedUser) {
        const parsedUser = JSON.parse(savedUser);
        if (parsedUser.role === 'admin' || parsedUser.role === 'director_admin') {
          setToken(savedToken);
          setUser(parsedUser);
        } else {
          // Xóa nếu không phải quyền admin
          localStorage.removeItem('reconnect_admin_token');
          localStorage.removeItem('reconnect_admin_user');
        }
      }
    } catch (e) {
      console.error('Lỗi khôi phục session:', e);
    } finally {
      setIsLoading(false);
    }
  }, []);

  const login = async (email, password) => {
    const res = await axiosClient.post('/api/auth/login', { email, password });
    
    if (!res.success || !res.data) {
      throw new Error(res.message || 'Đăng nhập không thành công');
    }

    const userData = res.data;
    const userRole = userData.role;

    // Kiểm tra nghiêm ngặt quyền Admin
    if (userRole !== 'admin' && userRole !== 'director_admin') {
      throw new Error('Tài khoản của bạn không có quyền truy cập Cổng Quản trị viên (Chỉ dành cho Admin).');
    }

    // Lưu vào LocalStorage
    localStorage.setItem('reconnect_admin_token', userData.token);
    localStorage.setItem('reconnect_admin_user', JSON.stringify(userData));

    setToken(userData.token);
    setUser(userData);
    return userData;
  };

  const logout = () => {
    localStorage.removeItem('reconnect_admin_token');
    localStorage.removeItem('reconnect_admin_user');
    setUser(null);
    setToken(null);
  };

  const updateUser = (partialUser) => {
    setUser((prev) => {
      if (!prev) return prev;
      const merged = { ...prev, ...partialUser };
      localStorage.setItem('reconnect_admin_user', JSON.stringify(merged));
      return merged;
    });
  };

  return (
    <AuthContext.Provider value={{ user, token, isAuthenticated: !!token, isLoading, login, logout, updateUser }}>
      {children}
    </AuthContext.Provider>
  );
};

export const useAuth = () => {
  const context = useContext(AuthContext);
  if (!context) {
    throw new Error('useAuth must be used within an AuthProvider');
  }
  return context;
};
