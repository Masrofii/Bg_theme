import { useCallback, type ReactNode } from "react";
import { createPortal } from "react-dom";
import { AnimatePresence, motion } from "motion/react";
import { useDialogFocus } from "../../lib/hooks";
import { cx } from "../../lib/utils";
import { IconButton } from "./Button";
import { Icon } from "./Icon";

export function Modal({
  open,
  onClose,
  title,
  description,
  children,
  footer,
  size = "md",
  icon,
}: {
  open: boolean;
  onClose: () => void;
  title: ReactNode;
  description?: ReactNode;
  children: ReactNode;
  footer?: ReactNode;
  size?: "sm" | "md" | "lg";
  icon?: string;
}) {
  const close = useCallback(() => onClose(), [onClose]);
  const ref = useDialogFocus<HTMLDivElement>(open, close);
  const width = { sm: "max-w-sm", md: "max-w-lg", lg: "max-w-2xl" }[size];

  return createPortal(
    <AnimatePresence>
      {open && (
        <motion.div
          className="fixed inset-0 z-[90] flex items-center justify-center p-6"
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          transition={{ duration: 0.12 }}
        >
          <div className="absolute inset-0 bg-[#04080A]/75 backdrop-blur-sm" onClick={close} aria-hidden="true" />
          <motion.div
            ref={ref}
            role="dialog"
            aria-modal="true"
            aria-label={typeof title === "string" ? title : "Dialog"}
            initial={{ opacity: 0, y: 8, scale: 0.99 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, y: 4, scale: 0.995 }}
            transition={{ duration: 0.18, ease: [0.2, 0, 0, 1] }}
            className={cx(
              "relative flex max-h-[82vh] w-full flex-col overflow-hidden rounded-lg border border-outline-variant/80 bg-surface-low shadow-pop",
              width,
            )}
          >
            <div className="flex items-start gap-3 border-b border-outline-variant/60 px-4 py-3.5">
              {icon && (
                <span className="flex h-8 w-8 shrink-0 items-center justify-center rounded border border-primary/25 bg-primary/10 text-primary">
                  <Icon name={icon} size={17} />
                </span>
              )}
              <div className="min-w-0 flex-1">
                <h2 className="font-display text-headline-md text-on-surface">{title}</h2>
                {description && <p className="mt-1 text-body-sm text-on-surface-variant/80">{description}</p>}
              </div>
              <IconButton icon="close" label="Close dialog" onClick={close} className="-mr-1 -mt-1" />
            </div>
            <div className="scroll-area flex-1 px-4 py-4">{children}</div>
            {footer && <div className="flex items-center justify-end gap-2 border-t border-outline-variant/60 bg-surface-lowest/40 px-4 py-3">{footer}</div>}
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>,
    document.body,
  );
}
