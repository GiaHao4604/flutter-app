import axios from 'axios';

const axiosClient = axios.create({
  baseURL: import.meta.env.VITE_API_URL || '',
  headers: {
    'Content-Type': 'application/json',
  },
  timeout: 15000,
});

// Tự động đính kèm Token xác thực vào Header
axiosClient.interceptors.request.use(
  (config) => {
    const token = localStorage.getItem('reconnect_admin_token');
    if (token) {
      config.headers.Authorization = `Bearer ${token}`;
    }
    return config;
  },
  (error) => Promise.reject(error)
);

// Xử lý phản hồi từ Server (Bắt lỗi hết hạn token)
axiosClient.interceptors.response.use(
  (response) => response.data,
  (error) => {
    const status = error.response?.status;
    if (status === 401) {
      localStorage.removeItem('reconnect_admin_token');
      localStorage.removeItem('reconnect_admin_user');
      if (window.location.pathname !== '/login') {
        window.location.href = '/login?expired=1';
      }
    }
    return Promise.reject(error.response?.data || { message: error.message || 'Lỗi mạng' });
  }
);

export default axiosClient;
