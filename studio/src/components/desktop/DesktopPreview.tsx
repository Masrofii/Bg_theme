import { useEffect, useRef, useState } from "react";
import { fileUrl } from "../../lib/bridge";
import { formatClock, formatDay, hexToRgba, cx } from "../../lib/utils";
import { useClock } from "../../lib/hooks";
import type { CrosshairState, PinnedApp, WallpaperItem } from "../../lib/types";
import { Icon } from "../ui/Icon";

export type TaskbarStyle = "blur" | "acrylic" | "clear" | "opaque";
export type TaskbarAlign = "left" | "center";

interface DesktopPreviewProps {
  wallpaper: WallpaperItem | null;
  accent?: string;
  resolution?: string;
  className?: string;
  aspect?: string;
  taskbar?: {
    enabled: boolean;
    style: TaskbarStyle;
    alignment: TaskbarAlign;
    color?: string;
    showSearch?: boolean;
    showWidgets?: boolean;
  };
  start?: {
    open: boolean;
    layout: "grid" | "list";
    pinned: PinnedApp[];
    suggestions: boolean;
  };
  widgets?: {
    enabled: boolean;
    clock?: boolean;
    system?: boolean;
    player?: boolean;
    visualizer?: boolean;
  };
  crosshair?: CrosshairState | null;
  cursor?: { enabled: boolean; color?: string } | null;
  moving?: boolean;
  hud?: boolean;
  compact?: boolean;
  children?: React.ReactNode;
}

const pinIcons: Record<string, string> = {
  "teshii studio": "space_dashboard",
  "teshii setup": "settings_suggest",
  rainmeter: "monitor_heart",
  lively: "wallpaper",
  settings: "settings",
  explorer: "folder",
  browser: "public",
  notepad: "description",
  terminal: "terminal",
  powershell: "terminal",
  edge: "public",
  steam: "sports_esports",
};

function pinIcon(name: string): string {
  return pinIcons[name.toLowerCase()] ?? "apps";
}

function Taskbar({
  style,
  alignment,
  accent,
  pinned,
  showSearch,
  showWidgets,
  compact,
}: {
  style: TaskbarStyle;
  alignment: TaskbarAlign;
  accent: string;
  pinned: PinnedApp[];
  showSearch?: boolean;
  showWidgets?: boolean;
  compact?: boolean;
}) {
  const now = useClock(15_000);
  const surfaces: Record<TaskbarStyle, string> = {
    blur: "border-white/10 bg-[#0A1114]/60 backdrop-blur-xl",
    acrylic: "border-white/12 bg-[#11191C]/72 backdrop-blur-2xl",
    clear: "border-white/10 bg-transparent",
    opaque: "border-white/10 bg-[#12191B]/95",
  };
  const icons = pinned.length
    ? pinned.slice(0, compact ? 5 : 7)
    : [
        { name: "Explorer", target: "", args: "", kind: "", icon: "" },
        { name: "Browser", target: "", args: "", kind: "", icon: "" },
        { name: "Terminal", target: "", args: "", kind: "", icon: "" },
        { name: "Notepad", target: "", args: "", kind: "", icon: "" },
      ];
  const order = alignment === "center" ? "justify-center" : "justify-start pl-2";
  return (
    <div className={cx("absolute inset-x-0 bottom-0 z-20 flex items-center gap-2 border-t px-2.5", surfaces[style], compact ? "h-7" : "h-8")}>
      <div className={cx("flex min-w-0 flex-1 items-center gap-1", order)}>
        <span
          className="flex h-5 w-5 items-center justify-center rounded-sm text-[#001F26]"
          style={{ background: accent, boxShadow: `0 0 14px ${hexToRgba(accent, 0.45)}` }}
        >
          <Icon name="storm" size={13} filled />
        </span>
        {showSearch && (
          <span className="flex h-5 items-center gap-1 rounded-sm border border-white/10 bg-white/[0.045] px-1.5 text-white/55">
            <Icon name="search" size={11} />
            <span className="hidden text-[8px] sm:inline">Search</span>
          </span>
        )}
        <span className="mx-1 h-4 w-px bg-white/10" />
        {icons.map((app) => (
          <span key={app.name} className="relative flex h-5 w-5 items-center justify-center rounded-[3px] text-white/70 transition hover:bg-white/10 hover:text-white">
            <Icon name={pinIcon(app.name)} size={14} />
            <span className="absolute -bottom-0.5 left-1/2 h-[2px] w-2 -translate-x-1/2 rounded-full bg-white/40" />
          </span>
        ))}
      </div>
      <div className="flex shrink-0 items-center gap-2 text-white/55">
        {showWidgets && <Icon name="signal_cellular_alt" size={12} />}
        <Icon name="wifi" size={12} />
        <Icon name="volume_up" size={12} />
        <div className="text-right leading-none">
          <div className="font-mono text-[8.5px] text-white/75">{formatClock(now)}</div>
          <div className="mt-0.5 font-mono text-[7px] text-white/40">{formatDay(now)}</div>
        </div>
      </div>
    </div>
  );
}

function StartMenu({
  layout,
  pinned,
  accent,
  suggestions,
  compact,
}: {
  layout: "grid" | "list";
  pinned: PinnedApp[];
  accent: string;
  suggestions: boolean;
  compact?: boolean;
}) {
  const apps = pinned.slice(0, compact ? 6 : 9);
  return (
    <div
      className={cx(
        "absolute bottom-10 left-1/2 z-30 -translate-x-1/2 overflow-hidden rounded-md border border-white/15 bg-[#0C1214]/88 shadow-[0_22px_60px_-18px_rgba(0,0,0,0.9)] backdrop-blur-2xl",
        compact ? "w-[260px]" : "w-[340px]",
      )}
    >
      <div className="flex items-center gap-2 border-b border-white/10 px-3 py-2.5">
        <span className="flex h-5 w-5 items-center justify-center rounded-sm text-[#001F26]" style={{ background: accent }}>
          <Icon name="storm" size={12} filled />
        </span>
        <span className="h-5 flex-1 rounded-sm border border-white/10 bg-white/[0.05] px-2 text-[8.5px] leading-5 text-white/35">Search apps, settings, documents</span>
      </div>
      <div className="px-3 py-2.5">
        <div className="mb-1.5 flex items-center justify-between">
          <span className="font-mono text-[7.5px] uppercase tracking-[0.14em] text-white/45">Pinned</span>
          <span className="text-[7.5px] text-white/35">{layout === "grid" ? "Grid" : "List"}</span>
        </div>
        <div className={cx(layout === "grid" ? "grid grid-cols-3 gap-1" : "space-y-0.5")}>
          {apps.map((app, i) => (
            <div
              key={`${app.name}-${i}`}
              className={cx(
                "flex items-center gap-1.5 rounded-sm px-1.5 py-1 transition hover:bg-white/[0.06]",
                layout === "grid" && "flex-col gap-1 py-1.5 text-center",
              )}
            >
              <span className="flex h-5 w-5 items-center justify-center rounded-[3px] border border-white/10 bg-white/[0.06] text-white/70">
                <Icon name={pinIcon(app.name)} size={13} />
              </span>
              <span className={cx("truncate text-[8px] text-white/70", layout === "grid" ? "w-full" : "flex-1")}>{app.name}</span>
            </div>
          ))}
        </div>
      </div>
      {suggestions && (
        <div className="border-t border-white/10 px-3 py-2">
          <div className="mb-1 font-mono text-[7.5px] uppercase tracking-[0.14em] text-white/40">Recommended</div>
          <div className="space-y-1">
            {["Studio profile snapshot", "Recent wallpaper build"].map((item) => (
              <div key={item} className="flex items-center gap-1.5 text-[8px] text-white/55">
                <span className="h-4 w-4 rounded-[2px] border border-white/10 bg-white/[0.05]" />
                <span className="truncate">{item}</span>
              </div>
            ))}
          </div>
        </div>
      )}
      <div className="flex items-center justify-between border-t border-white/10 px-3 py-1.5 text-white/45">
        <span className="flex items-center gap-1 text-[8px]"><Icon name="person" size={11} /> Local profile</span>
        <Icon name="power_settings_new" size={12} />
      </div>
    </div>
  );
}

function CrosshairOverlay({ crosshair }: { crosshair: CrosshairState }) {
  const { color, gap, size, thickness, opacity, outline, style } = crosshair;
  const alpha = Math.max(0, Math.min(1, opacity / 100));
  const line = (extra: React.CSSProperties) => ({
    position: "absolute" as const,
    background: color,
    opacity: alpha,
    boxShadow: outline ? "0 0 0 1px rgba(0,0,0,0.75), 0 0 6px rgba(0,0,0,0.4)" : undefined,
    ...extra,
  });
  return (
    <div className="pointer-events-none absolute inset-0 z-30 flex items-center justify-center" aria-hidden="true">
      {style === "Dot" ? (
        <span
          className="rounded-full"
          style={{ width: thickness * 2.2, height: thickness * 2.2, background: color, opacity: alpha, boxShadow: outline ? "0 0 0 1px rgba(0,0,0,0.8)" : undefined }}
        />
      ) : style === "Circle" ? (
        <span
          className="rounded-full"
          style={{
            width: size * 2,
            height: size * 2,
            border: `${thickness}px solid ${color}`,
            opacity: alpha,
            boxShadow: outline ? "0 0 0 1px rgba(0,0,0,0.6)" : undefined,
          }}
        />
      ) : (
        <>
          <span style={line({ width: thickness, height: size, top: `calc(50% - ${gap + size}px)`, left: `calc(50% - ${thickness / 2}px)` })} />
          <span style={line({ width: thickness, height: size, top: `calc(50% + ${gap}px)`, left: `calc(50% - ${thickness / 2}px)` })} />
          <span style={line({ height: thickness, width: size, left: `calc(50% - ${gap + size}px)`, top: `calc(50% - ${thickness / 2}px)` })} />
          <span style={line({ height: thickness, width: size, left: `calc(50% + ${gap}px)`, top: `calc(50% - ${thickness / 2}px)` })} />
          <span style={line({ width: thickness, height: thickness, left: `calc(50% - ${thickness / 2}px)`, top: `calc(50% - ${thickness / 2}px)` })} />
        </>
      )}
    </div>
  );
}

export function DesktopPreview({
  wallpaper,
  accent = "#22D3EE",
  resolution = "2560 × 1440",
  className,
  aspect = "16 / 9",
  taskbar,
  start,
  widgets,
  crosshair,
  cursor,
  moving = true,
  hud = true,
  compact = false,
  children,
}: DesktopPreviewProps) {
  const src = fileUrl(wallpaper?.thumb);
  const source = fileUrl(wallpaper?.source);
  const videoRef = useRef<HTMLVideoElement>(null);
  const [videoFailed, setVideoFailed] = useState(false);
  const showVideo = moving && wallpaper?.kind === "video" && source && !videoFailed;

  useEffect(() => {
    setVideoFailed(false);
  }, [wallpaper?.id]);

  useEffect(() => {
    const node = videoRef.current;
    if (!node) return;
    if (moving) node.play().catch(() => undefined);
    else node.pause();
  }, [moving, showVideo]);

  return (
    <div
      className={cx(
        "relative isolate overflow-hidden rounded-lg border border-outline-variant/80 bg-[#05090B] shadow-[0_18px_50px_-24px_rgba(0,0,0,0.9)]",
        className,
      )}
      style={{ aspectRatio: aspect }}
    >
      {showVideo ? (
        <video
          ref={videoRef}
          src={source}
          poster={src}
          muted
          loop
          playsInline
          autoPlay={moving}
          onError={() => setVideoFailed(true)}
          className="absolute inset-0 h-full w-full object-cover"
        />
      ) : src ? (
        <img src={src} alt={wallpaper ? `${wallpaper.title} desktop preview` : "Desktop preview"} className="absolute inset-0 h-full w-full object-cover" draggable={false} />
      ) : (
        <div className="absolute inset-0 bg-[radial-gradient(circle_at_30%_35%,#12303A_0%,#0A1215_46%,#060A0C_100%)]" />
      )}

      <div
        className="pointer-events-none absolute inset-0"
        style={{
          background: `radial-gradient(120% 90% at 72% 18%, ${hexToRgba(accent, 0.1)} 0%, transparent 55%), linear-gradient(180deg, rgba(4,8,10,0.06) 0%, rgba(4,8,10,0.22) 64%, rgba(4,8,10,0.5) 100%)`,
        }}
      />

      {hud && (
        <div className="absolute left-2.5 top-2.5 z-20 flex items-center gap-1.5">
          <span className="flex h-[17px] items-center gap-1 rounded-sm border border-white/10 bg-black/35 px-1.5 font-mono text-[7.5px] uppercase tracking-[0.1em] text-white/65 backdrop-blur-md">
            <span className="h-1 w-1 rounded-full" style={{ background: accent }} />
            Display 1
          </span>
          <span className="hidden h-[17px] items-center rounded-sm border border-white/10 bg-black/30 px-1.5 font-mono text-[7.5px] text-white/45 backdrop-blur-md sm:flex">
            {resolution}
          </span>
        </div>
      )}

      {!compact && (
        <div className="absolute left-2.5 top-8 z-10 hidden w-[86px] flex-col gap-1.5 sm:flex">
          {[
            { icon: "computer", label: "This PC" },
            { icon: "photo_library", label: "Wallpapers" },
            { icon: "folder", label: "Projects" },
            { icon: "delete", label: "Recycle Bin" },
          ].map((icon) => (
            <div key={icon.label} className="flex flex-col items-center gap-0.5 py-0.5">
              <span className="flex h-6 w-6 items-center justify-center rounded-[3px] border border-white/12 bg-black/20 text-white/70 backdrop-blur-[2px]">
                <Icon name={icon.icon} size={14} />
              </span>
              <span className="max-w-full truncate text-[7px] text-white/60 [text-shadow:0_1px_2px_rgba(0,0,0,0.9)]">{icon.label}</span>
            </div>
          ))}
        </div>
      )}

      {widgets?.enabled && (
        <div className="pointer-events-none absolute right-2.5 top-8 z-10 flex flex-col items-end gap-1.5">
          {widgets.clock && <ClockWidget accent={accent} compact={compact} />}
          {widgets.system && (
            <div className="w-[118px] rounded-sm border border-white/10 bg-black/35 px-2 py-1.5 backdrop-blur-md">
              <div className="mb-1 flex items-center justify-between font-mono text-[7px] uppercase tracking-[0.08em] text-white/50">
                <span>System</span>
                <span style={{ color: accent }}>Live</span>
              </div>
              <div className="flex items-end gap-1">
                {[38, 54, 30, 62, 44, 72, 50, 58].map((height, i) => (
                  <span key={i} className="w-1 rounded-sm" style={{ height: `${height * 0.28}px`, background: hexToRgba(accent, 0.72) }} />
                ))}
              </div>
              <div className="mt-1 flex justify-between font-mono text-[7px] text-white/40"><span>CPU</span><span>Local</span></div>
            </div>
          )}
        </div>
      )}

      {cursor?.enabled && (
        <svg
          className="pointer-events-none absolute z-20 drop-shadow-[0_2px_3px_rgba(0,0,0,0.7)]"
          style={{ left: "58%", top: "46%", width: 14, height: 20 }}
          viewBox="0 0 14 20"
          fill="none"
          aria-hidden="true"
        >
          <path d="M1 1L12.4 10.2L7.1 11.1L9.8 18.2L7.6 19.1L4.9 12L1 15.2V1Z" fill={cursor.color ?? "#8AEBFF"} stroke="#0A1012" strokeWidth="1.2" />
        </svg>
      )}

      {start?.open && (
        <StartMenu
          layout={start.layout}
          pinned={start.pinned}
          accent={accent}
          suggestions={start.suggestions}
          compact={compact}
        />
      )}

      {crosshair && <CrosshairOverlay crosshair={crosshair} />}

      {taskbar?.enabled && (
        <Taskbar
          style={taskbar.style}
          alignment={taskbar.alignment}
          accent={taskbar.color ?? accent}
          pinned={start?.pinned ?? []}
          showSearch={taskbar.showSearch}
          showWidgets={taskbar.showWidgets}
          compact={compact}
        />
      )}

      {children}

      {!src && (
        <div className="absolute inset-0 z-10 flex items-center justify-center">
          <div className="rounded-md border border-white/10 bg-black/40 px-3 py-2 text-[11px] text-white/60 backdrop-blur-md">
            Choose a wallpaper to preview this desktop
          </div>
        </div>
      )}
    </div>
  );
}

function ClockWidget({ accent, compact }: { accent: string; compact?: boolean }) {
  const now = useClock(10_000);
  return (
    <div className="rounded-sm border border-white/10 bg-black/30 px-2.5 py-1.5 text-right backdrop-blur-md">
      <div className={cx("font-display leading-none text-white/90", compact ? "text-[18px]" : "text-[24px]")}>{formatClock(now)}</div>
      <div className="mt-0.5 font-mono text-[7.5px] uppercase tracking-[0.1em] text-white/45">{formatDay(now)}</div>
      <div className="mt-1 h-px w-full" style={{ background: `linear-gradient(90deg, transparent, ${accent}, transparent)` }} />
    </div>
  );
}
