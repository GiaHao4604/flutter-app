const express = require('express');
const router = express.Router();

const { authMiddleware, isAdmin } = require('../middlewares/authMiddleware');
const {
  getUsersChart,
  getAllUsers,
  getAllAdmins,
  createAdminUser,
  toggleUserRole,
  toggleUserBan,
  deleteUser,
  getAllPosts,
  updatePostStatus,
  getReportedPosts,
  deleteReport,
  deletePost,
  transferDirectorAdmin,
  getAllTransactions,
  cancelTransactionByAdmin,
  deleteTransactionByAdmin,
  getAuditLogs
} = require('../controllers/adminController');
const {
  getAdminAlerts,
  broadcastNotification,
  getBroadcastHistory
} = require('../controllers/adminNotificationController');

// Mọi route ở đây đều yêu cầu đăng nhập và có quyền Admin
router.use(authMiddleware);
router.use(isAdmin);

// Alerts & Broadcast Notifications
router.get('/notifications/alerts', getAdminAlerts);
router.post('/notifications/broadcast', broadcastNotification);
router.get('/notifications/history', getBroadcastHistory);

// Dashboard
router.get('/dashboard/users-chart', getUsersChart);

// User Management (Khách hàng)
router.get('/users', getAllUsers);
router.put('/users/:id/role', toggleUserRole);
router.put('/users/:id/ban', toggleUserBan);
router.delete('/users/:id', deleteUser);

// Staff / Admin Management (Ban Quản Trị)
router.get('/admins', getAllAdmins);
router.post('/admins', createAdminUser);
router.post('/users/:id/transfer', transferDirectorAdmin);

// Posts Management (Quản lý Bài đăng)
router.get('/posts', getAllPosts);
router.put('/posts/:id/status', updatePostStatus);
router.delete('/posts/:id', deletePost);

// Content Moderation (Reports)
router.get('/reports', getReportedPosts);
router.delete('/reports/:id', deleteReport);


// Transactions Management (Quản lý Giao dịch & Bàn giao)
router.get('/transactions', getAllTransactions);
router.put('/transactions/:id/cancel', cancelTransactionByAdmin);
router.delete('/transactions/:id', deleteTransactionByAdmin);

// Audit Logs (Nhật ký thao tác Admin)
router.get('/audit-logs', getAuditLogs);

module.exports = router;

