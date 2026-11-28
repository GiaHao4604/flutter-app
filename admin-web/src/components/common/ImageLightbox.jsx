import React from 'react';
import { X } from 'lucide-react';

const ImageLightbox = ({ src, alt = 'Ảnh chi tiết', onClose }) => {
  if (!src) return null;

  return (
    <div className="rc-lightbox-overlay" onClick={onClose}>
      <div className="rc-lightbox-content" onClick={(e) => e.stopPropagation()}>
        <button
          type="button"
          className="rc-lightbox-close"
          onClick={onClose}
          title="Đóng"
        >
          <X className="w-4 h-4" />
        </button>
        <img src={src} alt={alt} className="rc-lightbox-img" />
      </div>
    </div>
  );
};

export default ImageLightbox;
