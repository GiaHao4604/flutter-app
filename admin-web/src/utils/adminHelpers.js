import axiosClient from '../api/axiosClient';

const API_ORIGIN = new URL(
  axiosClient.defaults.baseURL || window.location.origin,
  window.location.origin
).origin;

/**
 * Chuyển đường dẫn ảnh tương đối thành URL đầy đủ từ backend.
 */
export const getFullImageUrl = (path) => {
  if (!path) return null;
  if (path.startsWith('http://') || path.startsWith('https://')) return path;
  return new URL(path.startsWith('/') ? path : `/${path}`, API_ORIGIN).toString();
};

/**
 * Định dạng ngày giờ chuẩn Việt Nam (dd/mm/yyyy, HH:mm).
 */
export const formatDateTime = (dateString) => {
  if (!dateString) return { date: '---', time: '', full: '---' };
  const d = new Date(dateString);
  if (Number.isNaN(d.getTime())) return { date: '---', time: '', full: '---' };

  const date = d.toLocaleDateString('vi-VN', {
    day: '2-digit',
    month: '2-digit',
    year: 'numeric',
  });
  const time = d.toLocaleTimeString('vi-VN', {
    hour: '2-digit',
    minute: '2-digit',
  });

  return { date, time, full: `${time} ${date}` };
};
