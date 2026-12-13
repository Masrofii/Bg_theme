export function LogoMark({ size = 18, className = "" }: { size?: number; className?: string }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" className={className} aria-hidden="true">
      <defs>
        <linearGradient id="teshii-mark" x1="4" y1="2" x2="20" y2="22" gradientUnits="userSpaceOnUse">
          <stop stopColor="#8AEBFF" />
          <stop offset="1" stopColor="#22D3EE" />
        </linearGradient>
      </defs>
      <path
        d="M12 1.75c.55 3.7 2.55 5.7 6.25 6.25-3.7.55-5.7 2.55-6.25 6.25-.55-3.7-2.55-5.7-6.25-6.25 3.7-.55 5.7-2.55 6.25-6.25Z"
        fill="url(#teshii-mark)"
      />
      <path
        d="M12 15.6c.38 2.53 1.75 3.9 4.28 4.28-2.53.38-3.9 1.75-4.28 4.28-.38-2.53-1.75-3.9-4.28-4.28 2.53-.38 3.9-1.75 4.28-4.28Z"
        fill="url(#teshii-mark)"
        opacity="0.72"
      />
      <circle cx="17.6" cy="17.6" r="1.9" fill="#22D3EE" opacity="0.9" />
    </svg>
  );
}
