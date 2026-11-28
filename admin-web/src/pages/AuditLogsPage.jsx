import React, { useState, useEffect, useCallback, useMemo } from 'react';
import axiosClient from '../api/axiosClient';
import { getFullImageUrl } from '../utils/adminHelpers';
import SafeImage from '../components/common/SafeImage';
import PageHeader from '../components/common/PageHeader';
import ToastBanner from '../components/common/ToastBanner';
import {
  History,
  Search,
  RotateCcw,
  LogIn,
  Trash2,
  Edit3,
  Calendar,
  User,
  ShieldAlert,
} from 'lucide-react';

const EVENT_TABS = [
  { key: 'all', label: 'Tất cả' },
  { key: 'login', label: 'Đăng nhập' },
  { key: 'post', label: 'Xóa & Sửa bài viết' },
  { key: 'report', label: 'Báo cáo vi phạm' },
];

const formatTimeOnly = (dateString) => {
  if (!dateString) return '--:--';
  const d = new Date(dateString);
  return d.toLocaleTimeString('vi-VN', {
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
  });
};

const getDayLabel = (dateString) => {
  const d = new Date(dateString);
  const now = new Date();
  const todayStr = now.toDateString();
  const yesterday = new Date(now);
  yesterday.setDate(now.getDate() - 1);

  if (d.toDateString() === todayStr) return 'Hôm nay';
  if (d.toDateString() === yesterday.toDateString()) return 'Hôm qua';
  return d.toLocaleDateString('vi-VN', {
    weekday: 'long',
    day: '2-digit',
    month: '2-digit',
    year: 'numeric',
  });
};

const getEventMeta = (action = '') => {
  const a = action.toLowerCase();
  if (a.includes('đăng nhập')) {
    return {
      icon: LogIn,
      dotBg: 'bg-indigo-600',
      badge: 'bg-indigo-50 text-indigo-700 border-indigo-200',
    };
  }
  if (a.includes('báo cáo')) {
    return {
      icon: ShieldAlert,
      dotBg: 'bg-teal-600',
      badge: 'bg-teal-50 text-teal-800 border-teal-200',
    };
  }
  if (a.includes('xóa')) {
    return {
      icon: Trash2,
      dotBg: 'bg-rose-600',
      badge: 'bg-rose-50 text-rose-700 border-rose-200',
    };
  }
  return {
    icon: Edit3,
    dotBg: 'bg-amber-500',
    badge: 'bg-amber-50 text-amber-800 border-amber-200',
  };
};

const AuditLogsPage = () => {
  const [logs, setLogs] = useState([]);
  const [isLoading, setIsLoading] = useState(true);
  const [eventType, setEventType] = useState('all');
  const [range, setRange] = useState('all');
  const [search, setSearch] = useState('');
  const [feedbackMsg, setFeedbackMsg] = useState(null);

  const fetchLogs = useCallback(async () => {
    try {
      setIsLoading(true);
      const params = { eventType, range };
      if (search.trim()) params.search = search.trim();
      const res = await axiosClient.get('/api/admin/audit-logs', { params });
      if (res?.success) {
        setLogs(Array.isArray(res.data) ? res.data : []);
      }
    } catch (err) {
      setFeedbackMsg({ type: 'error', text: err.message || 'Không thể tải nhật ký hoạt động' });
      setTimeout(() => setFeedbackMsg(null), 4000);
    } finally {
      setIsLoading(false);
    }
  }, [search, eventType, range]);

  useEffect(() => {
    fetchLogs();
  }, [fetchLogs]);

  // Gom nhóm log theo từng ngày cho Timeline
  const groupedDays = useMemo(() => {
    const groups = [];
    const map = new Map();

    for (const log of logs) {
      const dateKey = new Date(log.created_at).toDateString();
      if (!map.has(dateKey)) {
        const entry = {
          key: dateKey,
          label: getDayLabel(log.created_at),
          items: [],
        };
        map.set(dateKey, entry);
        groups.push(entry);
      }
      map.get(dateKey).items.push(log);
    }
    return groups;
  }, [logs]);

  return (
    <div className="space-y-4">
      <ToastBanner feedback={feedbackMsg} />

      <PageHeader
        title="Nhật ký hoạt động Admin"
        subtitle="Theo dõi dòng thời gian đăng nhập và thao tác xóa / chỉnh sửa bài viết của từng Quản trị viên"
        onRefresh={fetchLogs}
        isLoading={isLoading}
      />

      {/* Bộ lọc Timeline */}
      <div className="bg-white border border-slate-200 rounded-2xl p-4 shadow-2xs flex flex-wrap items-center justify-between gap-3">
        {/* Tabs loại sự kiện */}
        <div className="inline-flex flex-wrap items-center gap-1 bg-slate-100 p-1 rounded-xl border border-slate-200">
          {EVENT_TABS.map((tab) => (
            <button
              key={tab.key}
              type="button"
              onClick={() => setEventType(tab.key)}
              className={`px-3 py-1.5 rounded-lg text-xs font-semibold transition ${
                eventType === tab.key
                  ? 'bg-white text-teal-800 shadow-2xs border border-slate-200'
                  : 'text-slate-600 hover:text-slate-900'
              }`}
            >
              {tab.label}
            </button>
          ))}
        </div>

        {/* Lọc Thời gian + Tìm kiếm */}
        <div className="flex flex-wrap items-center gap-2.5">
          <div className="relative">
            <Calendar className="w-3.5 h-3.5 text-slate-400 absolute left-3 top-1/2 -translate-y-1/2 pointer-events-none" />
            <select
              value={range}
              onChange={(e) => setRange(e.target.value)}
              className="pl-8 pr-3 py-2 text-xs font-semibold text-slate-700 bg-slate-50 border border-slate-200 rounded-xl focus:bg-white focus:border-teal-600 focus:outline-none cursor-pointer"
            >
              <option value="all">Tất cả thời gian</option>
              <option value="today">Hôm nay</option>
              <option value="yesterday">Hôm qua</option>
              <option value="7days">7 ngày trước</option>
            </select>
          </div>

          <div className="relative w-full sm:w-64">
            <Search className="w-3.5 h-3.5 text-slate-400 absolute left-3 top-1/2 -translate-y-1/2 pointer-events-none" />
            <input
              type="text"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              placeholder="Tìm tên bài viết, Admin..."
              className="w-full pl-8 pr-3 py-2 text-xs bg-slate-50 border border-slate-200 rounded-xl focus:bg-white focus:border-teal-600 focus:outline-none"
            />
          </div>
        </div>
      </div>

      {/* Timeline gom theo ngày */}
      <div className="bg-white border border-slate-200 rounded-2xl p-5 shadow-2xs">
        {isLoading ? (
          <div className="text-center py-16 text-slate-400 text-xs">
            <RotateCcw className="w-6 h-6 animate-spin text-teal-600 mx-auto mb-2" />
            <span>Đang tải dòng thời gian hoạt động...</span>
          </div>
        ) : groupedDays.length === 0 ? (
          <div className="text-center py-16 text-slate-400">
            <History className="w-10 h-10 mx-auto text-slate-300 mb-2" />
            <p className="text-sm font-semibold text-slate-600">
              Chưa có hoạt động đăng nhập hay xóa/sửa bài viết nào
            </p>
          </div>
        ) : (
          <div className="space-y-7">
            {groupedDays.map((group) => (
              <div key={group.key}>
                {/* Nhãn Ngày */}
                <div className="flex items-center gap-3 mb-4">
                  <span className="px-3 py-1 rounded-full bg-teal-50 text-teal-800 border border-teal-200 text-xs font-bold capitalize">
                    {group.label}
                  </span>
                  <div className="h-px flex-1 bg-slate-100" />
                  <span className="text-[11px] font-semibold text-slate-400">
                    {group.items.length} hoạt động
                  </span>
                </div>

                {/* Danh sách mốc thời gian trong ngày */}
                <div className="relative pl-6 space-y-4 before:absolute before:left-[11px] before:top-2 before:bottom-2 before:w-[2px] before:bg-slate-100">
                  {group.items.map((log) => {
                    const meta = getEventMeta(log.action);
                    const Icon = meta.icon;

                    return (
                      <div key={log.id} className="relative flex items-start gap-3">
                        {/* Chấm tròn icon trên đường Timeline */}
                        <div
                          className={`absolute -left-6 top-1.5 w-6 h-6 rounded-full ${meta.dotBg} text-white flex items-center justify-center ring-4 ring-white shadow-xs`}
                        >
                          <Icon className="w-3 h-3" />
                        </div>

                        {/* Card sự kiện */}
                        <div className="flex-1 bg-slate-50/70 hover:bg-slate-50 border border-slate-200/80 rounded-xl p-3.5 transition">
                          <div className="flex items-center justify-between gap-2 flex-wrap">
                            <div className="flex items-center gap-2.5">
                              <div className="w-7 h-7 rounded-full bg-teal-100 text-teal-800 font-bold text-xs flex items-center justify-center overflow-hidden border border-teal-200 shrink-0">
                                <SafeImage
                                  src={getFullImageUrl(log.admin_avatar)}
                                  alt={log.admin_name}
                                  className="w-full h-full object-cover"
                                  fallback={
                                    <span>{log.admin_name ? log.admin_name.charAt(0).toUpperCase() : 'A'}</span>
                                  }
                                />
                              </div>

                              <div>
                                <span className="text-xs font-bold text-slate-900">{log.admin_name}</span>
                                <span className="text-[11px] text-slate-400 ml-1.5">({log.admin_email})</span>
                              </div>

                              <span className={`inline-flex px-2 py-0.5 rounded-md text-[11px] font-bold border ${meta.badge}`}>
                                {log.action}
                              </span>
                            </div>

                            <span className="text-[11px] font-semibold text-slate-500 tabular-nums">
                              {formatTimeOnly(log.created_at)}
                            </span>
                          </div>

                          {log.details && (
                            <p className="text-xs text-slate-700 mt-2 pl-9">
                              {log.details}
                            </p>
                          )}
                        </div>
                      </div>
                    );
                  })}
                </div>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
};

export default AuditLogsPage;
