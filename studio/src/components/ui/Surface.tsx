import type { ReactNode } from "react";
import { cx } from "../../lib/utils";
import { Icon } from "./Icon";

export function Panel({
  children,
  className,
  as: Component = "section",
}: {
  children: ReactNode;
  className?: string;
  as?: "section" | "div" | "article" | "aside";
}) {
  return <Component className={cx("panel", className)}>{children}</Component>;
}

export function PanelHeader({
  title,
  hint,
  icon,
  action,
  className,
}: {
  title: ReactNode;
  hint?: ReactNode;
  icon?: string;
  action?: ReactNode;
  className?: string;
}) {
  return (
    <div className={cx("flex items-start justify-between gap-3 border-b border-outline-variant/60 px-4 py-3", className)}>
      <div className="flex min-w-0 items-start gap-2.5">
        {icon && (
          <span className="mt-0.5 flex h-6 w-6 shrink-0 items-center justify-center rounded-sm border border-outline-variant/60 bg-surface-high text-primary">
            <Icon name={icon} size={14} />
          </span>
        )}
        <div className="min-w-0">
          <h2 className="font-body text-title-sm text-on-surface">{title}</h2>
          {hint && <p className="mt-0.5 text-body-sm text-on-surface-variant/80">{hint}</p>}
        </div>
      </div>
      {action && <div className="shrink-0">{action}</div>}
    </div>
  );
}

export function PageHeader({
  eyebrow,
  title,
  description,
  actions,
  className,
}: {
  eyebrow?: ReactNode;
  title: ReactNode;
  description?: ReactNode;
  actions?: ReactNode;
  className?: string;
}) {
  return (
    <header className={cx("flex flex-wrap items-start justify-between gap-4", className)}>
      <div className="min-w-0">
        {eyebrow && <div className="label-caps mb-1.5 flex items-center gap-2">{eyebrow}</div>}
        <h1 className="font-display text-headline-lg text-on-surface">{title}</h1>
        {description && <p className="mt-1 max-w-2xl text-body-md text-on-surface-variant/85">{description}</p>}
      </div>
      {actions && <div className="flex flex-wrap items-center gap-2">{actions}</div>}
    </header>
  );
}

export function SectionTitle({
  title,
  hint,
  action,
  className,
}: {
  title: ReactNode;
  hint?: ReactNode;
  action?: ReactNode;
  className?: string;
}) {
  return (
    <div className={cx("mb-3 flex items-end justify-between gap-3", className)}>
      <div>
        <h2 className="font-display text-headline-md text-on-surface">{title}</h2>
        {hint && <p className="mt-0.5 text-body-sm text-on-surface-variant/80">{hint}</p>}
      </div>
      {action}
    </div>
  );
}

export function Field({
  label,
  hint,
  children,
  className,
  htmlFor,
  value,
}: {
  label: ReactNode;
  hint?: ReactNode;
  children: ReactNode;
  className?: string;
  htmlFor?: string;
  value?: ReactNode;
}) {
  return (
    <div className={cx("space-y-1.5", className)}>
      <div className="flex items-baseline justify-between gap-3">
        <label htmlFor={htmlFor} className="font-body text-label-lg text-on-surface">
          {label}
        </label>
        {value && <span className="font-mono text-mono-sm tnum text-primary">{value}</span>}
      </div>
      {children}
      {hint && <p className="text-[11px] leading-[16px] text-outline">{hint}</p>}
    </div>
  );
}

export function Divider({ className }: { className?: string }) {
  return <div className={cx("h-px w-full bg-outline-variant/50", className)} />;
}

export function EmptyState({
  icon = "inbox",
  title,
  description,
  action,
  className,
}: {
  icon?: string;
  title: string;
  description: string;
  action?: ReactNode;
  className?: string;
}) {
  return (
    <div className={cx("flex flex-col items-center justify-center px-6 py-14 text-center", className)}>
      <div className="mb-4 flex h-11 w-11 items-center justify-center rounded-md border border-dashed border-outline-variant bg-surface-low text-outline">
        <Icon name={icon} size={20} />
      </div>
      <h3 className="font-body text-title-sm text-on-surface">{title}</h3>
      <p className="mt-1 max-w-sm text-body-sm text-on-surface-variant/75">{description}</p>
      {action && <div className="mt-4">{action}</div>}
    </div>
  );
}

export function ErrorState({
  title = "Something did not load",
  message,
  detail,
  action,
  compact,
}: {
  title?: string;
  message: string;
  detail?: string | null;
  action?: ReactNode;
  compact?: boolean;
}) {
  return (
    <div
      role="alert"
      className={cx(
        "rounded-md border border-[#7F1D1D]/70 bg-[#2A1012]/70",
        compact ? "p-3" : "flex flex-col items-center px-6 py-10 text-center",
      )}
    >
      <div className={cx("flex items-start gap-3", !compact && "flex-col items-center")}>
        <span className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full border border-[#B91C1C]/50 bg-[#5B1717]/60 text-[#FFB4AB]">
          <Icon name="error" size={17} />
        </span>
        <div>
          <h3 className="font-body text-title-sm text-[#FFDAD6]">{title}</h3>
          <p className="mt-0.5 text-body-sm text-[#FFB4AB]/85">{message}</p>
        </div>
      </div>
      {detail && (
        <pre className="mt-3 max-h-28 w-full overflow-auto rounded-sm border border-[#7F1D1D]/50 bg-[#16080A] p-2 text-left font-mono text-[10px] leading-4 text-[#FFB4AB]/70">
          {detail}
        </pre>
      )}
      {action && <div className="mt-4">{action}</div>}
    </div>
  );
}

export function Skeleton({ className }: { className?: string }) {
  return <div className={cx("skeleton", className)} aria-hidden="true" />;
}

export function LoadingPanel({ label = "Reading local state" }: { label?: string }) {
  return (
    <div className="space-y-3 p-4" role="status" aria-label={label}>
      <Skeleton className="h-3 w-32" />
      <Skeleton className="h-24 w-full" />
      <div className="grid grid-cols-3 gap-3">
        <Skeleton className="h-10" />
        <Skeleton className="h-10" />
        <Skeleton className="h-10" />
      </div>
    </div>
  );
}
