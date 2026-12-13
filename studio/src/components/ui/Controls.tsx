import {
  forwardRef,
  useId,
  type InputHTMLAttributes,
  type ReactNode,
  type SelectHTMLAttributes,
} from "react";
import { cx, isHex } from "../../lib/utils";
import { Icon } from "./Icon";

export function Toggle({
  checked,
  onChange,
  disabled,
  label,
  id,
}: {
  checked: boolean;
  onChange: (next: boolean) => void;
  disabled?: boolean;
  label: string;
  id?: string;
}) {
  return (
    <button
      id={id}
      type="button"
      role="switch"
      aria-checked={checked}
      aria-label={label}
      disabled={disabled}
      onClick={() => onChange(!checked)}
      className={cx(
        "focus-ring relative inline-flex h-[18px] w-[34px] shrink-0 items-center rounded-full border transition-colors duration-100",
        checked ? "border-primary/70 bg-primary-container" : "border-outline-variant bg-surface-highest",
        disabled && "cursor-not-allowed opacity-40",
      )}
    >
      <span
        className={cx(
          "pointer-events-none block h-3 w-3 rounded-full bg-surface-lowest shadow transition-transform duration-100 ease-out",
          checked ? "translate-x-[17px] bg-[#00343D]" : "translate-x-[3px] bg-[#B9C6CA]",
        )}
      />
    </button>
  );
}

export function ToggleRow({
  title,
  description,
  checked,
  onChange,
  disabled,
  badge,
}: {
  title: ReactNode;
  description?: ReactNode;
  checked: boolean;
  onChange: (next: boolean) => void;
  disabled?: boolean;
  badge?: ReactNode;
}) {
  const id = useId();
  return (
    <div className={cx("flex items-start justify-between gap-4 py-3", disabled && "opacity-60")}>
      <div className="min-w-0">
        <div className="flex items-center gap-2">
          <label htmlFor={id} className="cursor-pointer font-body text-title-sm text-on-surface">
            {title}
          </label>
          {badge}
        </div>
        {description && <p className="mt-0.5 max-w-xl text-body-sm leading-[17px] text-on-surface-variant/75">{description}</p>}
      </div>
      <Toggle id={id} label={typeof title === "string" ? title : "Toggle setting"} checked={checked} onChange={onChange} disabled={disabled} />
    </div>
  );
}

export function Slider({
  label,
  value,
  min,
  max,
  step = 1,
  onChange,
  format,
  hint,
  disabled,
}: {
  label: ReactNode;
  value: number;
  min: number;
  max: number;
  step?: number;
  onChange: (value: number) => void;
  format?: (value: number) => string;
  hint?: ReactNode;
  disabled?: boolean;
}) {
  const id = useId();
  const progress = ((value - min) / (max - min)) * 100;
  return (
    <div className="space-y-1.5">
      <div className="flex items-baseline justify-between gap-3">
        <label htmlFor={id} className="text-label-lg text-on-surface">
          {label}
        </label>
        <span className="font-mono text-mono-sm tnum text-primary">{format ? format(value) : value}</span>
      </div>
      <input
        id={id}
        type="range"
        className="range"
        min={min}
        max={max}
        step={step}
        value={value}
        disabled={disabled}
        aria-valuetext={format ? format(value) : String(value)}
        onChange={(event) => onChange(Number(event.target.value))}
        style={{ "--range-progress": `${Math.max(0, Math.min(100, progress))}%` } as React.CSSProperties}
      />
      {hint && <p className="text-[11px] leading-4 text-outline">{hint}</p>}
    </div>
  );
}

export interface TabOption<T extends string = string> {
  value: T;
  label: ReactNode;
  icon?: string;
  count?: number;
}

export function Tabs<T extends string>({
  options,
  value,
  onChange,
  size = "md",
  className,
  ariaLabel,
}: {
  options: TabOption<T>[];
  value: T;
  onChange: (value: T) => void;
  size?: "sm" | "md";
  className?: string;
  ariaLabel: string;
}) {
  return (
    <div
      role="tablist"
      aria-label={ariaLabel}
      className={cx(
        "inline-flex items-center gap-0.5 rounded border border-outline-variant/60 bg-surface-lowest/60 p-0.5",
        className,
      )}
    >
      {options.map((option) => {
        const active = option.value === value;
        return (
          <button
            key={option.value}
            role="tab"
            aria-selected={active}
            onClick={() => onChange(option.value)}
            className={cx(
              "focus-ring inline-flex items-center gap-1.5 rounded-sm font-body font-medium transition duration-100",
              size === "sm" ? "h-6 px-2 text-[11px]" : "h-7 px-2.5 text-[12px]",
              active
                ? "bg-surface-high text-on-surface shadow-[inset_0_1px_0_rgba(255,255,255,0.05)]"
                : "text-on-surface-variant/75 hover:bg-surface-high/50 hover:text-on-surface",
            )}
          >
            {option.icon && <Icon name={option.icon} size={14} className={active ? "text-primary" : ""} />}
            {option.label}
            {typeof option.count === "number" && (
              <span className={cx("font-mono text-[10px] tnum", active ? "text-primary" : "text-outline")}>{option.count}</span>
            )}
          </button>
        );
      })}
    </div>
  );
}

export const SearchInput = forwardRef<
  HTMLInputElement,
  InputHTMLAttributes<HTMLInputElement> & { shortcut?: string; wrapperClassName?: string }
>(function SearchInput({ className, wrapperClassName, shortcut, placeholder = "Search", ...props }, ref) {
  return (
    <div
      className={cx(
        "flex h-8 items-center gap-2 rounded border border-outline-variant/70 bg-surface-lowest/70 px-2.5 text-on-surface-variant transition focus-within:border-primary/50 focus-within:bg-surface-lowest",
        wrapperClassName,
      )}
    >
      <Icon name="search" size={15} className="shrink-0 text-outline" />
      <input
        ref={ref}
        type="search"
        placeholder={placeholder}
        className={cx(
          "h-full min-w-0 flex-1 bg-transparent font-body text-[12px] text-on-surface outline-none placeholder:text-outline/80 [&::-webkit-search-cancel-button]:hidden",
          className,
        )}
        {...props}
      />
      {shortcut && <kbd className="hidden rounded-sm border border-outline-variant/70 px-1 font-mono text-[9px] text-outline sm:block">{shortcut}</kbd>}
    </div>
  );
});

export const TextInput = forwardRef<HTMLInputElement, InputHTMLAttributes<HTMLInputElement>>(function TextInput(
  { className, ...props },
  ref,
) {
  return (
    <input
      ref={ref}
      className={cx(
        "h-8 w-full rounded border border-outline-variant/80 bg-surface-lowest/80 px-2.5 font-body text-[12px] text-on-surface outline-none transition placeholder:text-outline/70 focus:border-primary/60 focus:bg-surface-lowest disabled:opacity-50",
        className,
      )}
      {...props}
    />
  );
});

export function Select({
  className,
  children,
  ...props
}: SelectHTMLAttributes<HTMLSelectElement> & { children: ReactNode }) {
  return (
    <div className={cx("relative", className)}>
      <select
        className="h-8 w-full appearance-none rounded border border-outline-variant/80 bg-surface-lowest/80 pl-2.5 pr-7 font-body text-[12px] text-on-surface outline-none transition focus:border-primary/60"
        {...props}
      >
        {children}
      </select>
      <Icon name="expand_more" size={15} className="pointer-events-none absolute right-1.5 top-1/2 -translate-y-1/2 text-outline" />
    </div>
  );
}

export function ColorField({
  label,
  value,
  onChange,
  disabled,
}: {
  label: string;
  value: string;
  onChange: (value: string) => void;
  disabled?: boolean;
}) {
  const id = useId();
  return (
    <div className="space-y-1.5">
      <label htmlFor={id} className="text-label-lg text-on-surface">
        {label}
      </label>
      <div className="flex items-center gap-2">
        <span className="relative flex h-8 w-8 shrink-0 overflow-hidden rounded border border-white/10">
          <input
            id={id}
            type="color"
            value={isHex(value) ? value : "#22D3EE"}
            disabled={disabled}
            onChange={(event) => onChange(event.target.value.toUpperCase())}
            className="absolute -left-2 -top-2 h-14 w-14 cursor-pointer border-0 bg-transparent p-0"
            aria-label={`${label} color picker`}
          />
        </span>
        <TextInput
          value={value}
          disabled={disabled}
          spellCheck={false}
          aria-label={`${label} hex value`}
          onChange={(event) => {
            const next = event.target.value.toUpperCase();
            if (next.length <= 7) onChange(next.startsWith("#") ? next : `#${next}`);
          }}
          className="font-mono uppercase tnum"
        />
      </div>
    </div>
  );
}

export function Segmented<T extends string>({
  options,
  value,
  onChange,
  label,
  disabled,
}: {
  options: { value: T; label: string; icon?: string }[];
  value: T;
  onChange: (value: T) => void;
  label: string;
  disabled?: boolean;
}) {
  return (
    <div role="group" aria-label={label} className="inline-flex w-full overflow-hidden rounded border border-outline-variant/80 bg-surface-lowest/70 p-0.5">
      {options.map((option) => (
        <button
          key={option.value}
          type="button"
          disabled={disabled}
          aria-pressed={value === option.value}
          onClick={() => onChange(option.value)}
          className={cx(
            "focus-ring inline-flex h-6 flex-1 items-center justify-center gap-1 rounded-sm px-2 text-[11px] font-medium transition",
            value === option.value
              ? "bg-surface-high text-primary shadow-[inset_0_0_0_1px_rgba(34,211,238,0.22)]"
              : "text-on-surface-variant/70 hover:text-on-surface",
          )}
        >
          {option.icon && <Icon name={option.icon} size={13} />}
          {option.label}
        </button>
      ))}
    </div>
  );
}
