import React, { useState } from 'react';

const SafeImage = ({ src, alt, className, fallback = null, onClick, title }) => {
  const [failedSrc, setFailedSrc] = useState(null);

  if (!src || failedSrc === src) return fallback;

  return (
    <img
      src={src}
      alt={alt}
      className={className}
      title={title}
      onClick={onClick}
      onError={() => setFailedSrc(src)}
    />
  );
};

export default SafeImage;
