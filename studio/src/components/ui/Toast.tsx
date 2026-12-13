import { useEffect } from "react";
import { AnimatePresence, motion } from "motion/react";
import { useStudio, type Toast } from "../../state/studio";
import { cx } from "../../lib/utils";
import { Icon } from "./Icon";

const tones = {
  success: { icon: "check_circle", color: "text-success", border: "border-success/25" },
  error: { icon: "error", color: "text-[#FFB4AB]", border: "border-[#B91C1C]/40" },
  info: { icon: "info", color: "text-primary", border: "border-primary/25" },
};

function ToastItem({ toast }: { toast: Toast }) {
  const dismiss = useStudio((state) => state.dismissToast);
  useEffect(() => {
    const timer = window.setTimeout(() => dismiss(toast.id), toast.tone === "error" ? 8000 : 5000);
    return () => window.clearTimeout(timer);
  }, [toast.id, toast.tone, dismiss]);
  const tone = tones[toast.tone];
  return (
    <motion.div
      layout
      initial={{ opacity: 0, y: 10, scale: 0.98 }}
      animate={{ opacity: 1, y: 0, scale: 1 }}
      exit={{ opacity: 0, x: 24 }}
      transition={{ duration: 0.18, ease: [0.2, 0, 0, 1] }}
      role="status"
      className={cx(
        "pointer-events-auto flex w-[320px] items-start gap-2.5 rounded-md border bg-surface-high/95 px-3 py-2.5 shadow-pop backdrop-blur-md",
        tone.border,
      )}
    >
      <Icon name={tone.icon} size={17} className={cx("mt-0.5 shrink-0", tone.color)} />
      <div className="min-w-0 flex-1">
        <p className="font-body text-[12px] font-semibold text-on-surface">{toast.title}</p>
        {toast.message && <p className="mt-0.5 line-clamp-3 text-[11px] leading-[16px] text-on-surface-variant/80">{toast.message}</p>}
      </div>
      <button
        type="button"
        aria-label="Dismiss notification"
        onClick={() => dismiss(toast.id)}
        className="focus-ring -mr-1 -mt-0.5 rounded p-1 text-outline hover:bg-surface-highest hover:text-on-surface"
      >
        <Icon name="close" size={14} />
      </button>
    </motion.div>
  );
}

export function ToastViewport() {
  const toasts = useStudio((state) => state.toasts);
  return (
    <div className="pointer-events-none fixed bottom-4 right-4 z-[100] flex flex-col items-end gap-2" aria-live="polite">
      <AnimatePresence initial={false}>
        {toasts.map((toast) => (
          <ToastItem key={toast.id} toast={toast} />
        ))}
      </AnimatePresence>
    </div>
  );
}
