import React, { useState, useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import axiosClient from '../api/axiosClient';
import PageHeader from '../components/common/PageHeader';
import { 
  User, 
  FileText, 
  CheckCircle2, 
  AlertTriangle
} from 'lucide-react';
import { 
  ResponsiveContainer, 
  AreaChart, 
  Area, 
  XAxis, 
  YAxis, 
  CartesianGrid, 
  Tooltip
} from 'recharts';
import '../styles/Dashboard.css';

const defaultMonthlyData = [
  { month: 'T1', posts: 0, transactions: 0 },
  { month: 'T2', posts: 0, transactions: 0 },
  { month: 'T3', posts: 0, transactions: 0 },
  { month: 'T4', posts: 0, transactions: 0 },
  { month: 'T5', posts: 0, transactions: 0 },
  { month: 'T6', posts: 0, transactions: 0 },
  { month: 'T7', posts: 0, transactions: 0 },
  { month: 'T8', posts: 0, transactions: 0 },
  { month: 'T9', posts: 0, transactions: 0 },
  { month: 'T10', posts: 0, transactions: 0 },
  { month: 'T11', posts: 0, transactions: 0 },
  { month: 'T12', posts: 0, transactions: 0 },
];

const DashboardPage = () => {
  const navigate = useNavigate();
  const [stats, setStats] = useState({
    totalUsers: '0',
    totalPosts: '0',
    totalTransactions: '0',
    totalReports: '0',
    totalSavedValue: '0 đ',
    userGrowth: '+12%',
    postGrowth: '+8%',
    transactionGrowth: '+15%',
    reportGrowth: '-5%',
    monthlyData: defaultMonthlyData
  });
  const [isLoading, setIsLoading] = useState(true);

  const fetchDashboardData = async () => {
    try {
      setIsLoading(true);
      const [chartRes, txRes] = await Promise.all([
        axiosClient.get('/api/admin/dashboard/users-chart').catch(() => null),
        axiosClient.get('/api/admin/transactions').catch(() => null),
      ]);

      let totalSaved = 0;
      if (txRes?.success && txRes.stats) {
        totalSaved = txRes.stats.totalSavedValue || 0;
      }

      if (chartRes?.success && chartRes.data) {
        const d = chartRes.data;
        setStats({
          totalUsers: (d.totalUsers ?? 0).toLocaleString('vi-VN'),
          totalPosts: (d.totalPosts ?? 0).toLocaleString('vi-VN'),
          totalTransactions: (d.totalTransactions ?? 0).toLocaleString('vi-VN'),
          totalReports: (d.totalReports ?? 0).toLocaleString('vi-VN'),
          totalSavedValue: new Intl.NumberFormat('vi-VN', { style: 'currency', currency: 'VND' }).format(totalSaved),
          userGrowth: d.userGrowth || '+12%',
          postGrowth: d.postGrowth || '+8%',
          transactionGrowth: d.transactionGrowth || '+15%',
          reportGrowth: d.reportGrowth || '-5%',
          monthlyData: (d.monthlyStats && d.monthlyStats.length > 0) ? d.monthlyStats : defaultMonthlyData
        });
      }
    } catch (err) {
      console.warn('Lỗi tải dữ liệu Dashboard:', err);
    } finally {
      setIsLoading(false);
    }
  };

  useEffect(() => {
    fetchDashboardData();
  }, []);

  const getBadgeClass = (growth, isReport = false) => {
    if (!growth || growth === '0%') return 'kpi-badge-slate';
    if (isReport) {
      return growth.startsWith('-') ? 'kpi-badge-green' : 'kpi-badge-red';
    }
    return growth.startsWith('-') ? 'kpi-badge-red' : 'kpi-badge-green';
  };

  return (
    <div className="dashboard-container">
      {/* 1. Tiêu đề trang và Nút làm mới */}
      <PageHeader
        title="Tổng quan & Thống kê Hệ thống"
        subtitle="Theo dõi tổng quan chỉ số hoạt động, tăng trưởng cộng đồng và giá trị kinh tế xã hội LắcKy"
        onRefresh={fetchDashboardData}
        isLoading={isLoading}
      />

      {/* 2. Lưới 4 Thẻ KPI Chính (Nhấn để đi tới trang quản lý tương ứng) */}
      <div className="kpi-grid">
        {/* Thẻ 1: Tổng người dùng */}
        <div
          className="kpi-card cursor-pointer hover:border-teal-300 transition"
          onClick={() => navigate('/users')}
          title="Xem danh sách người dùng"
        >
          <div className="kpi-card-content">
            <div className="kpi-icon-circle icon-emerald">
              <User className="w-5 h-5 stroke-[2.2]" />
            </div>
            <div>
              <p className="kpi-label">Tổng người dùng</p>
              <h3 className="kpi-number">{stats.totalUsers}</h3>
            </div>
          </div>
          <div className="kpi-badge-wrap">
            <span className={getBadgeClass(stats.userGrowth)} title="Tăng trưởng so với tháng trước">
              {stats.userGrowth}
            </span>
          </div>
        </div>

        {/* Thẻ 2: Tổng bài đăng khả dụng */}
        <div
          className="kpi-card cursor-pointer hover:border-teal-300 transition"
          onClick={() => navigate('/posts')}
          title="Xem danh sách bài đăng"
        >
          <div className="kpi-card-content">
            <div className="kpi-icon-circle icon-emerald">
              <FileText className="w-5 h-5 stroke-[2.2]" />
            </div>
            <div>
              <p className="kpi-label">Bài đăng chia sẻ</p>
              <h3 className="kpi-number">{stats.totalPosts}</h3>
            </div>
          </div>
          <div className="kpi-badge-wrap">
            <span className={getBadgeClass(stats.postGrowth)} title="Tăng trưởng so với tháng trước">
              {stats.postGrowth}
            </span>
          </div>
        </div>

        {/* Thẻ 3: Tổng giao dịch hoàn tất */}
        <div
          className="kpi-card cursor-pointer hover:border-teal-300 transition"
          onClick={() => navigate('/transactions')}
          title="Xem danh sách giao dịch"
        >
          <div className="kpi-card-content">
            <div className="kpi-icon-circle icon-green-dark">
              <CheckCircle2 className="w-5 h-5 stroke-[2.2]" />
            </div>
            <div>
              <p className="kpi-label">Cuộc hẹn trao tặng</p>
              <h3 className="kpi-number">{stats.totalTransactions}</h3>
            </div>
          </div>
          <div className="kpi-badge-wrap">
            <span className={getBadgeClass(stats.transactionGrowth)} title="Tăng trưởng so với tháng trước">
              {stats.transactionGrowth}
            </span>
          </div>
        </div>

        {/* Thẻ 4: Bài đăng bị báo cáo */}
        <div
          className="kpi-card cursor-pointer hover:border-rose-300 transition"
          onClick={() => navigate('/reports')}
          title="Đi tới kiểm duyệt báo cáo vi phạm"
        >
          <div className="kpi-card-content">
            <div className="kpi-icon-circle icon-rose">
              <AlertTriangle className="w-5 h-5 stroke-[2.2]" />
            </div>
            <div>
              <p className="kpi-label text-rose-700">Bài đăng bị báo cáo</p>
              <h3 className="kpi-number text-rose-600">{stats.totalReports}</h3>
            </div>
          </div>
          <div className="kpi-badge-wrap">
            <span className={getBadgeClass(stats.reportGrowth, true)} title="Biến động báo cáo so với tháng trước">
              {stats.reportGrowth}
            </span>
          </div>
        </div>
      </div>

      {/* 3. Biểu đồ tăng trưởng theo tháng */}
      <div className="chart-card mb-6">
        <div className="chart-header">
          <div>
            <h2 className="chart-heading">Tăng trưởng Bài đăng & Giao dịch</h2>
            <p className="text-xs text-slate-400 mt-0.5">Biến động số lượng món đồ đăng tải và cuộc hẹn thành công qua 12 tháng</p>
          </div>

          <div className="chart-legend">
            <div className="legend-item">
              <span className="dot-blue"></span>
              <span>Bài đăng</span>
            </div>
            <div className="legend-item">
              <span className="w-2.5 h-2.5 rounded-full inline-block" style={{ backgroundColor: '#10b981' }}></span>
              <span>Giao dịch</span>
            </div>
          </div>
        </div>

        <div className="chart-container-box">
          <ResponsiveContainer width="100%" height="100%">
            <AreaChart
              data={stats.monthlyData}
              margin={{ top: 8, right: 8, left: -24, bottom: 0 }}
            >
              <defs>
                <linearGradient id="colorPosts" x1="0" y1="0" x2="0" y2="1">
                  <stop offset="5%" stopColor="#0284c7" stopOpacity={0.18}/>
                  <stop offset="95%" stopColor="#0284c7" stopOpacity={0.0}/>
                </linearGradient>
                <linearGradient id="colorTrans" x1="0" y1="0" x2="0" y2="1">
                  <stop offset="5%" stopColor="#10b981" stopOpacity={0.15}/>
                  <stop offset="95%" stopColor="#10b981" stopOpacity={0.0}/>
                </linearGradient>
              </defs>

              <CartesianGrid strokeDasharray="3 3" vertical={false} stroke="#f1f5f9" />
              
              <XAxis 
                dataKey="month" 
                tickLine={false} 
                axisLine={{ stroke: '#e2e8f0' }}
                tick={{ fill: '#64748b', fontSize: 11, fontWeight: 500 }}
              />
              
              <YAxis 
                domain={[0, 'auto']} 
                tickLine={false} 
                axisLine={false}
                tick={{ fill: '#94a3b8', fontSize: 11 }}
              />

              <Tooltip 
                contentStyle={{ 
                  backgroundColor: '#ffffff', 
                  borderRadius: '12px', 
                  boxShadow: '0 4px 20px rgba(0,0,0,0.08)', 
                  border: '1px solid #e2e8f0', 
                  fontSize: '12px', 
                  fontWeight: '600' 
                }}
              />

              <Area 
                type="monotone" 
                dataKey="transactions" 
                name="Giao dịch"
                stroke="#10b981" 
                strokeWidth={2}
                fillOpacity={1} 
                fill="url(#colorTrans)" 
                dot={{ r: 3, fill: '#10b981', strokeWidth: 1, stroke: '#ffffff' }}
                activeDot={{ r: 4.5, fill: '#059669' }}
              />

              <Area 
                type="monotone" 
                dataKey="posts" 
                name="Bài đăng"
                stroke="#0284c7" 
                strokeWidth={2}
                fillOpacity={1} 
                fill="url(#colorPosts)" 
                dot={{ r: 3.5, fill: '#0284c7', strokeWidth: 1, stroke: '#ffffff' }}
                activeDot={{ r: 5, fill: '#0284c7' }}
              />
            </AreaChart>
          </ResponsiveContainer>
        </div>
      </div>
    </div>
  );
};

export default DashboardPage;
