import React from 'react';
import { AlertTriangle, CheckCircle } from 'lucide-react';

const ToastBanner = ({ feedback }) => {
  if (!feedback || !feedback.text) return null;
  const isError = feedback.type === 'error';

  return (
    <div className={`rc-toast ${isError ? 'rc-toast-error' : 'rc-toast-success'}`}>
      {isError ? (
        <AlertTriangle className="w-4 h-4 shrink-0" />
      ) : (
        <CheckCircle className="w-4 h-4 shrink-0" />
      )}
      <span>{feedback.text}</span>
    </div>
  );
};

export default ToastBanner;
