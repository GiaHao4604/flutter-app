import React from 'react';
import { RefreshCw } from 'lucide-react';

const PageHeader = ({
  title,
  subtitle,
  onRefresh,
  isLoading = false,
  refreshText = 'Làm mới',
  extraActions = null,
}) => {
  return (
    <div className="rc-page-header">
      <div>
        <h1 className="rc-page-title">{title}</h1>
        {subtitle && <p className="rc-page-subtitle">{subtitle}</p>}
      </div>

      {(onRefresh || extraActions) && (
        <div className="rc-header-actions">
          {onRefresh && (
            <button
              type="button"
              onClick={onRefresh}
              disabled={isLoading}
              className="rc-btn-refresh"
              title="Tải lại dữ liệu"
            >
              <RefreshCw
                className={`w-3.5 h-3.5 text-teal-700 ${isLoading ? 'animate-spin' : ''}`}
              />
              <span>{refreshText}</span>
            </button>
          )}
          {extraActions}
        </div>
      )}
    </div>
  );
};

export default PageHeader;
