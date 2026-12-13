import { forwardRef, type ButtonHTMLAttributes, type ReactNode } from "react";
import { cx } from "../../lib/utils";
import { Icon } from "./Icon";

type Variant = "primary" | "secondary" | "outline" | "ghost" | "danger" | "link";
type Size = "sm" | "md" | "lg";

export interface ButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: Variant;
  size?: Size;
  icon?: string;
  iconRight?: string;
  loading?: boolean;
  children?: ReactNode;
}

const variants: Record<Variant, string> = {
  primary:
    "border border-primary-container/70 bg-primary-container text-[#002129] hover:bg-primary hover:border-primary shadow-[inset_0_1px_0_rgba(255,255,255,0.28)]",
  secondary:
    "border border-outline-variant/80 bg-surface-high text-on-surface hover:border-outline hover:bg-surface-highest",
  outline:
    "border border-outline-variant/90 bg-transparent text-on-surface-variant hover:border-primary/60 hover:text-primary hover:bg-primary/5",
  ghost: "border border-transparent text-on-surface-variant hover:bg-surface-high hover:text-on-surface",
  danger:
    "border border-[#7F1D1D] bg-[#5B1717] text-[#FFE4E1] hover:bg-[#741C1C] hover:border-[#B91C1C]",
  link: "border border-transparent text-primary hover:text-primary/80 underline-offset-4 hover:underline px-0",
};

const sizes: Record<Size, string> = {
  sm: "h-7 px-2.5 text-[12px] gap-1.5",
  md: "h-8 px-3 text-[13px] gap-2",
  lg: "h-9 px-4 text-[13px] gap-2",
};

export const Button = forwardRef<HTMLButtonElement, ButtonProps>(function Button(
  { variant = "secondary", size = "md", icon, iconRight, loading, className, children, disabled, type = "button", ...props },
  ref,
) {
  return (
    <button
      ref={ref}
      type={type}
      disabled={disabled || loading}
      className={cx(
        "focus-ring inline-flex select-none items-center justify-center whitespace-nowrap rounded font-body font-semibold transition duration-100 ease-out disabled:cursor-not-allowed disabled:opacity-45",
        variants[variant],
        sizes[size],
        variant === "link" && "h-auto p-0",
        className,
      )}
      {...props}
    >
      {loading ? (
        <span
          className="inline-block h-3.5 w-3.5 animate-spin rounded-full border border-current border-t-transparent"
          aria-hidden="true"
        />
      ) : (
        icon && <Icon name={icon} size={size === "sm" ? 15 : 17} />
      )}
      {children}
      {iconRight && <Icon name={iconRight} size={size === "sm" ? 15 : 17} />}
    </button>
  );
});

interface IconButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  icon: string;
  label: string;
  size?: number;
  active?: boolean;
  filled?: boolean;
}

export function IconButton({
  icon,
  label,
  size = 17,
  active,
  filled,
  className,
  type = "button",
  ...props
}: IconButtonProps) {
  return (
    <button
      type={type}
      aria-label={label}
      title={label}
      className={cx(
        "focus-ring inline-flex h-8 w-8 shrink-0 items-center justify-center rounded border transition duration-100",
        active
          ? "border-primary/40 bg-primary/10 text-primary"
          : "border-transparent text-on-surface-variant hover:border-outline-variant/70 hover:bg-surface-high hover:text-on-surface",
        className,
      )}
      {...props}
    >
      <Icon name={icon} size={size} filled={filled} />
    </button>
  );
}
