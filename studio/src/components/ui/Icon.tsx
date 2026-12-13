import type { CSSProperties } from "react";

interface IconProps {
  name: string;
  size?: number;
  className?: string;
  filled?: boolean;
  weight?: number;
  style?: CSSProperties;
}

export function Icon({ name, size = 18, className = "", filled = false, weight = 400, style }: IconProps) {
  return (
    <span
      aria-hidden="true"
      className={`material-symbols-outlined ${className}`}
      style={{
        fontSize: `${size}px`,
        fontVariationSettings: `'FILL' ${filled ? 1 : 0}, 'wght' ${weight}, 'GRAD' 0, 'opsz' ${Math.max(20, size)}`,
        ...style,
      }}
    >
      {name}
    </span>
  );
}
