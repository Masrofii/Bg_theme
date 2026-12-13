import type { ReactNode } from "react";
import { cx } from "../../lib/utils";
import { Icon } from "./Icon";

type BadgeTone = "neutral" | "cyan" | "success" | "warning" | "danger" | "tertiary" | "muted";

const tones: Record<BadgeTone, string> = {
  neutral: "border-outline-variant/80 bg-surface-high/70 text-on-surface-variant",
  cyan: "border-primary/30 bg-primary/10 text-primary",
  success: "border-success/30 bg-success/10 text-success",
  warning: "border-warning/35 bg-warning/10 text-warning",
  danger: "border-[#B91C1C]/40 bg-[#5B1717]/40 text-[#FFB4AB]",
  tertiary: "border-tertiary-container/30 bg-tertiary-container/10 text-tertiary",
  muted: "border-outline-variant/50 bg-transparent text-outline",
};

export function Badge({
  children,
  tone = "neutral",
  icon,
  className,
  dot,
}: {
  children: ReactNode;
  tone?: BadgeTone;
  icon?: string;
  className?: string;
  dot?: boolean;
}) {
  return (
    <span
      className={cx(
        "inline-flex h-[18px] items-center gap-1 rounded-sm border px-1.5 font-body text-[9px] font-semibold uppercase leading-none tracking-[0.12em]",
        tones[tone],
        className,
      )}
    >
      {dot && <span className="h-1 w-1 rounded-full bg-current" />}
      {icon && <Icon name={icon} size={11} />}
      {children}
    </span>
  );
}

export function StatusDot({
  tone = "success",
  pulse,
  className,
}: {
  tone?: "success" | "warning" | "danger" | "cyan" | "muted";
  pulse?: boolean;
  className?: string;
}) {
  const colors = {
    success: "bg-success",
    warning: "bg-warning",
    danger: "bg-[#FF6B6B]",
    cyan: "bg-primary-container",
    muted: "bg-outline",
  };
  return (
    <span className={cx("relative inline-flex h-1.5 w-1.5 shrink-0", className)}>
      {pulse && <span className={cx("absolute inset-0 animate-ping rounded-full opacity-50", colors[tone])} />}
      <span className={cx("relative inline-flex h-1.5 w-1.5 rounded-full", colors[tone])} />
    </span>
  );
}

export function Kbd({ children }: { children: ReactNode }) {
  return (
    <kbd className="inline-flex h-[18px] min-w-[18px] items-center justify-center rounded-sm border border-outline-variant/80 bg-surface-high px-1 font-mono text-[10px] leading-none text-on-surface-variant">
      {children}
    </kbd>
  );
}

export function Meter({
  value,
  tone = "cyan",
  className,
  label,
}: {
  value: number;
  tone?: "cyan" | "warning" | "danger" | "muted";
  className?: string;
  label?: string;
}) {
  const colors = {
    cyan: "bg-primary-container",
    warning: "bg-warning",
    danger: "bg-[#FF6B6B]",
    muted: "bg-outline",
  };
  return (
    <div
      className={cx("h-1 w-full overflow-hidden rounded-full bg-surface-highest", className)}
      role="progressbar"
      aria-label={label}
      aria-valuemin={0}
      aria-valuemax={100}
      aria-valuenow={Math.round(value)}
    >
      <div className={cx("h-full rounded-full transition-[width] duration-180", colors[tone])} style={{ width: `${Math.max(0, Math.min(100, value))}%` }} />
    </div>
  );
}

export function Tip({ label, children, side = "right" }: { label: string; children: ReactNode; side?: "right" | "top" }) {
  return (
    <span className="group/tip relative inline-flex">
      {children}
      <span
        role="tooltip"
        className={cx(
          "pointer-events-none absolute z-50 whitespace-nowrap rounded-sm border border-outline-variant bg-surface-highest px-2 py-1 font-body text-[11px] text-on-surface opacity-0 shadow-pop transition-opacity duration-100 group-hover/tip:opacity-100 group-focus-within/tip:opacity-100",
          side === "right" ? "left-full top-1/2 ml-2 -translate-y-1/2" : "bottom-full left-1/2 mb-2 -translate-x-1/2",
        )}
      >
        {label}
      </span>
    </span>
  );
}
