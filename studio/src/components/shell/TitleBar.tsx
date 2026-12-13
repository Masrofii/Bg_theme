import { useEffect, useState } from "react";
import { useNavigate } from "react-router-dom";
import { useStudio } from "../../state/studio";
import { isTauri, windowAction } from "../../lib/bridge";
import { cx, initials } from "../../lib/utils";
import { Icon } from "../ui/Icon";
import { LogoMark } from "./LogoMark";
import { StatusDot } from "../ui/Feedback";

function WindowButton({
  icon,
  label,
  onClick,
  danger,
}: {
  icon: string;
  label: string;
  onClick: () => void;
  danger?: boolean;
}) {
  return (
    <button
      type="button"
      aria-label={label}
      title={label}
      onClick={onClick}
      className={cx(
        "no-drag focus-ring flex h-7 w-8 items-center justify-center rounded-sm text-on-surface-variant transition duration-100",
        danger ? "hover:bg-[#C42B1C] hover:text-white" : "hover:bg-surface-high hover:text-on-surface",
      )}
    >
      <Icon name={icon} size={15} />
    </button>
  );
}

export function TitleBar({ sidebarCollapsed }: { sidebarCollapsed: boolean }) {
  const navigate = useNavigate();
  const data = useStudio((state) => state.data);
  const phase = useStudio((state) => state.phase);
  const setCommandOpen = useStudio((state) => state.setCommandOpen);
  const toast = useStudio((state) => state.toast);
  const [maximized, setMaximized] = useState(false);

  useEffect(() => {
    if (!isTauri) return;
    let cancelled = false;
    windowAction("isMaximized").then((value) => {
      if (!cancelled) setMaximized(value);
    });
    const onResize = () => {
      windowAction("isMaximized").then(setMaximized);
    };
    window.addEventListener("resize", onResize);
    return () => {
      cancelled = true;
      window.removeEventListener("resize", onResize);
    };
  }, []);

  const runWindow = async (action: "minimize" | "toggleMaximize" | "close") => {
    if (!isTauri) {
      toast("Desktop window controls are unavailable in the browser preview", "info");
      return;
    }
    if (action === "toggleMaximize") {
      const value = await windowAction(action);
      setMaximized(value);
    } else {
      await windowAction(action);
    }
  };

  const profile = data?.status.activeProfile ?? "Local profile";
  const statusLabel =
    phase === "error"
      ? "Engine offline"
      : phase === "loading"
        ? "Connecting"
        : data?.status.admin
          ? "Administrator"
          : "Standard user";

  return (
    <header
      data-tauri-drag-region
      onDoubleClick={() => runWindow("toggleMaximize")}
      className="relative z-40 flex h-titlebar shrink-0 items-center border-b border-outline-variant/60 bg-surface-lowest/95 select-none"
    >
      <div
        data-tauri-drag-region
        className={cx(
          "flex h-full shrink-0 items-center gap-2 overflow-hidden border-r border-outline-variant/50 px-3 transition-[width] duration-180 ease-fluent",
          sidebarCollapsed ? "w-sidebar-collapsed" : "w-sidebar",
        )}
      >
        <LogoMark size={17} />
        <span data-tauri-drag-region className={cx("font-display text-[13px] tracking-[0.01em] text-on-surface", sidebarCollapsed && "hidden")}>
          Teshii <span className="text-primary/90">Studio</span>
        </span>
      </div>

      <button
        type="button"
        onClick={() => navigate("/profiles")}
        className="no-drag focus-ring mx-2 hidden h-6 max-w-[190px] items-center gap-1.5 rounded-sm border border-outline-variant/60 bg-surface-low/70 px-2 text-[10px] text-on-surface-variant transition hover:border-primary/30 hover:text-on-surface md:flex"
        title="Active desktop profile"
      >
        <StatusDot tone="cyan" pulse />
        <span className="truncate">{profile}</span>
      </button>

      <div data-tauri-drag-region className="pointer-events-none flex min-w-0 flex-1 justify-center px-3">
        <button
          type="button"
          onClick={() => setCommandOpen(true)}
          className="no-drag focus-ring pointer-events-auto flex h-6 w-full max-w-[360px] items-center gap-2 rounded-sm border border-outline-variant/60 bg-surface-low/70 px-2.5 text-left text-[11px] text-outline transition hover:border-primary/30 hover:bg-surface-low hover:text-on-surface-variant"
          aria-label="Open command palette"
        >
          <Icon name="search" size={14} className="shrink-0" />
          <span className="min-w-0 flex-1 truncate">Search studios, wallpapers, profiles...</span>
          <span className="hidden rounded-sm border border-outline-variant/70 px-1 font-mono text-[9px] sm:block">Ctrl K</span>
        </button>
      </div>

      <div className="no-drag flex h-full shrink-0 items-center gap-2 pl-1">
        <div
          className="hidden h-6 items-center gap-1.5 rounded-sm border border-outline-variant/50 bg-surface-low/50 px-2 lg:flex"
          title={isTauri ? "Teshii local engine connected" : "Browser development mode · local PowerShell API"}
        >
          <StatusDot tone={phase === "error" ? "danger" : phase === "loading" ? "warning" : "success"} pulse={phase === "loading"} />
          <span className="font-mono text-[9px] uppercase tracking-[0.08em] text-on-surface-variant/80">{statusLabel}</span>
        </div>
        <div className="hidden h-6 items-center rounded-sm border border-outline-variant/50 bg-surface-low/50 px-2 font-mono text-[9px] uppercase tracking-[0.08em] text-primary/80 sm:flex">
          {isTauri ? "Tauri" : "Dev API"}
        </div>
        <div className="ml-1 flex items-center gap-0.5">
          <WindowButton icon="remove" label="Minimize window" onClick={() => runWindow("minimize")} />
          <WindowButton icon={maximized ? "filter_none" : "crop_square"} label={maximized ? "Restore window" : "Maximize window"} onClick={() => runWindow("toggleMaximize")} />
          <WindowButton icon="close" label="Close window" onClick={() => runWindow("close")} danger />
        </div>
      </div>
    </header>
  );
}

export function ProfileAvatar({ name }: { name: string }) {
  return (
    <span className="flex h-6 w-6 items-center justify-center rounded-sm border border-primary/25 bg-primary/10 font-mono text-[9px] font-semibold text-primary">
      {initials(name)}
    </span>
  );
}
