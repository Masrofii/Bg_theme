import { useState } from "react";
import { useNavigate } from "react-router-dom";
import { useStudio } from "../state/studio";
import { PageContainer } from "../App";
import { PageHeader, Panel, PanelHeader } from "../components/ui/Surface";
import { Button, IconButton } from "../components/ui/Button";
import { Badge, StatusDot } from "../components/ui/Feedback";
import { Icon } from "../components/ui/Icon";
import { DesktopPreview } from "../components/desktop/DesktopPreview";
import { formatBytes, formatRelative, cx } from "../lib/utils";
import { fileUrl } from "../lib/bridge";

const stackRows = [
  { key: "theme", label: "Theme", icon: "palette", to: "/theme" },
  { key: "taskbar", label: "Taskbar", icon: "view_agenda", to: "/taskbar" },
  { key: "start", label: "Start Menu", icon: "grid_view", to: "/start" },
  { key: "widgets", label: "Widgets", icon: "widgets", to: "/widgets" },
  { key: "cursor", label: "Cursor", icon: "arrow_selector_tool", to: "/cursor" },
  { key: "crosshair", label: "Crosshair", icon: "gps_fixed", to: "/crosshair" },
] as const;

export function HomePage() {
  const data = useStudio((state) => state.data)!;
  const execute = useStudio((state) => state.execute);
  const refresh = useStudio((state) => state.refresh);
  const navigate = useNavigate();
  const [applying, setApplying] = useState<string | null>(null);
  const { status, settings, wallpapers, widgets, crosshair, taskbar, profiles, themes } = data;
  const activeTheme = themes.find((theme) => theme.name === settings.theme);
  const accent = activeTheme?.accent ?? "#22D3EE";
  const activeWallpaper = wallpapers.find((item) => item.applied) ?? wallpapers[0] ?? null;
  const enabledWidgets = widgets.filter((widget) => widget.enabled);
  const activeProfile = profiles.find((profile) => profile.active);
  const previews = wallpapers.filter((item) => item.status === "ready").slice(0, 5);

  const values: Record<(typeof stackRows)[number]["key"], { value: string; tone: "success" | "warning" | "muted" | "cyan" }> = {
    theme: { value: settings.theme, tone: "cyan" },
    taskbar: {
      value: taskbar.installed ? (taskbar.running ? taskbar.accent : "Installed · idle") : "Windows default",
      tone: taskbar.installed ? "success" : "muted",
    },
    start: { value: settings.startAccent ? "Accent synced" : "Default accent", tone: settings.startAccent ? "success" : "muted" },
    widgets: {
      value: `${enabledWidgets.length} of ${widgets.length} enabled`,
      tone: enabledWidgets.length ? "success" : "muted",
    },
    cursor: { value: settings.cursor ? `${settings.cursor} · ${settings.cursorShape}` : "Windows default", tone: settings.cursor ? "success" : "muted" },
    crosshair: { value: crosshair.running ? "Overlay active" : "Overlay idle", tone: crosshair.running ? "success" : "muted" },
  };

  const applyWallpaper = async (id: string) => {
    setApplying(id);
    const result = await execute("wallpaper_apply", { id }, { success: "Wallpaper applied" });
    setApplying(null);
    if (!result) return;
  };

  return (
    <PageContainer>
      <PageHeader
        eyebrow={
          <>
            <StatusDot tone="cyan" pulse />
            {status.os} · local engine
          </>
        }
        title="Live Desktop"
        description="Review the active Windows composition, switch scenes, and move directly into the studio that needs attention."
        actions={
          <>
            <IconButton icon="refresh" label="Refresh local state" onClick={() => refresh()} />
            <Button icon="photo_library" onClick={() => navigate("/wallpapers")}>
              Wallpaper Library
            </Button>
            <Button variant="primary" icon="open_in_new" onClick={() => navigate("/discover")}>
              Discover Scenes
            </Button>
          </>
        }
      />

      <div className="mt-5 grid grid-cols-1 gap-4 xl:grid-cols-[minmax(0,1fr)_312px]">
        <div className="min-w-0 space-y-4">
          <div className="relative">
            <DesktopPreview
              wallpaper={activeWallpaper}
              accent={accent}
              resolution={status.resolution}
              taskbar={{
                enabled: true,
                style: "acrylic",
                alignment: "center",
                color: accent,
                showSearch: true,
                showWidgets: true,
              }}
              widgets={{ enabled: true, clock: true, system: true, player: false, visualizer: true }}
              crosshair={crosshair.running ? crosshair : null}
              cursor={{ enabled: Boolean(settings.cursor), color: "#8AEBFF" }}
              moving
            >
              <div className="pointer-events-none absolute inset-x-0 top-0 z-20 flex items-start justify-between p-2.5">
                <div className="pointer-events-auto flex items-center gap-1.5 rounded-sm border border-white/10 bg-black/35 px-2 py-1 backdrop-blur-md">
                  <StatusDot tone={activeWallpaper?.status === "ready" ? "success" : "warning"} pulse />
                  <span className="font-mono text-[8px] uppercase tracking-[0.12em] text-white/70">
                    {activeWallpaper ? "Applied" : "No wallpaper"}
                  </span>
                </div>
                {activeProfile && (
                  <div className="pointer-events-auto flex items-center gap-1.5 rounded-sm border border-white/10 bg-black/35 px-2 py-1 backdrop-blur-md">
                    <Icon name="layers" size={11} className="text-white/60" />
                    <span className="font-mono text-[8px] uppercase tracking-[0.1em] text-white/65">{activeProfile.name}</span>
                  </div>
                )}
              </div>
            </DesktopPreview>
            <div className="absolute bottom-2.5 left-2.5 z-20 hidden items-center gap-2 rounded-sm border border-white/10 bg-black/40 px-2 py-1 backdrop-blur-md sm:flex">
              <Icon name="aspect_ratio" size={11} className="text-white/50" />
              <span className="font-mono text-[8px] text-white/55">{status.resolution}</span>
              <span className="h-2.5 w-px bg-white/15" />
              <span className="max-w-[180px] truncate font-mono text-[8px] text-white/55">{activeWallpaper?.title ?? "Choose a scene"}</span>
            </div>
          </div>

          <div className="grid gap-2 sm:grid-cols-2 xl:grid-cols-4">
            {[
              { label: "Resolution", value: status.resolution, icon: "monitor", hint: "Primary display" },
              { label: "Active theme", value: settings.theme, icon: "palette", hint: "Widget + accent palette" },
              { label: "Widgets", value: `${enabledWidgets.length} live`, icon: "widgets", hint: "Rainmeter skins enabled" },
              { label: "Last applied", value: formatRelative(status.lastApplied?.appliedAt), icon: "history", hint: status.lastApplied?.title ?? "No Studio wallpaper yet" },
            ].map((stat) => (
              <div key={stat.label} className="flex items-center gap-2.5 rounded-md border border-outline-variant/60 bg-surface-low/70 px-3 py-2.5">
                <span className="flex h-7 w-7 shrink-0 items-center justify-center rounded-sm border border-outline-variant/50 bg-surface-high text-primary">
                  <Icon name={stat.icon} size={15} />
                </span>
                <div className="min-w-0">
                  <p className="font-mono text-[8.5px] uppercase tracking-[0.12em] text-outline">{stat.label}</p>
                  <p className="truncate text-title-sm text-on-surface" title={stat.value}>{stat.value}</p>
                  <p className="truncate text-[10px] text-on-surface-variant/60" title={stat.hint}>{stat.hint}</p>
                </div>
              </div>
            ))}
          </div>

          <Panel>
            <PanelHeader
              title="Instant switch"
              hint="Apply a scene from the local library without leaving Home."
              icon="bolt"
              action={
                <Button size="sm" variant="ghost" iconRight="arrow_forward" onClick={() => navigate("/wallpapers")}>
                  All wallpapers
                </Button>
              }
            />
            <div className="grid grid-cols-2 gap-2 p-3 sm:grid-cols-3 lg:grid-cols-5">
              {previews.map((wallpaper) => {
                const isApplying = applying === wallpaper.id;
                return (
                  <button
                    key={wallpaper.id}
                    type="button"
                    disabled={isApplying}
                    onClick={() => applyWallpaper(wallpaper.id)}
                    className={cx(
                      "focus-ring group relative overflow-hidden rounded-md border text-left transition duration-100",
                      wallpaper.applied ? "border-primary/60 shadow-glow" : "border-outline-variant/60 hover:border-primary/40",
                    )}
                    title={`Apply ${wallpaper.title}`}
                  >
                    <div className="aspect-[16/9] overflow-hidden bg-surface-high">
                      <SceneImage wallpaper={wallpaper} />
                    </div>
                    {wallpaper.origin === "sample" && (
                      <span className="absolute left-1.5 top-1.5 rounded-sm bg-black/75 px-1.5 py-0.5 font-mono text-[7.5px] uppercase tracking-[0.12em] text-primary">
                        Sample
                      </span>
                    )}
                    <div className="absolute inset-x-0 bottom-0 bg-gradient-to-t from-black/90 to-transparent p-2">
                      <p className="truncate text-[10px] font-medium text-white/85">{wallpaper.title}</p>
                      <p className="font-mono text-[8px] uppercase tracking-[0.08em] text-white/45">
                        {isApplying ? "Applying…" : wallpaper.applied ? "Active" : wallpaper.kind}
                      </p>
                    </div>
                  </button>
                );
              })}
            </div>
          </Panel>

          <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
            {[
              { to: "/wallpapers", icon: "wallpaper", title: "Wallpaper Library", copy: "Scan, preview, and apply photos or seamless video loops." },
              { to: "/theme", icon: "palette", title: "Theme Studio", copy: "Tune the palette and sync widgets, Start, cursor, and crosshair." },
              { to: "/widgets", icon: "widgets", title: "Widget Studio", copy: "Enable Rainmeter skins and adjust the desktop composition." },
              { to: "/profiles", icon: "layers", title: "Profiles", copy: "Capture the full setup as a restorable desktop snapshot." },
            ].map((action) => (
              <button
                key={action.to}
                type="button"
                onClick={() => navigate(action.to)}
                className="focus-ring group flex flex-col items-start rounded-md border border-outline-variant/60 bg-surface-low/60 p-3 text-left transition duration-100 hover:border-primary/35 hover:bg-surface-low"
              >
                <span className="mb-2 flex h-7 w-7 items-center justify-center rounded-sm border border-outline-variant/50 bg-surface-high text-primary">
                  <Icon name={action.icon} size={15} />
                </span>
                <span className="text-title-sm text-on-surface">{action.title}</span>
                <span className="mt-0.5 text-[11px] leading-[16px] text-on-surface-variant/65">{action.copy}</span>
                <span className="mt-2 flex items-center gap-1 font-mono text-[9px] uppercase tracking-[0.08em] text-primary/80">
                  Open <Icon name="arrow_forward" size={11} className="transition-transform group-hover:translate-x-0.5" />
                </span>
              </button>
            ))}
          </div>
        </div>

        <aside className="space-y-3">
          <Panel>
            <PanelHeader title="Active stack" hint="Live state from Windows and Studio." icon="layers" />
            <div className="divide-y divide-outline-variant/40">
              {stackRows.map((row) => {
                const state = values[row.key];
                return (
                  <button
                    key={row.key}
                    type="button"
                    onClick={() => navigate(row.to)}
                    className="focus-ring group flex w-full items-center gap-2.5 px-3 py-2.5 text-left transition hover:bg-surface-high/40"
                  >
                    <span className="flex h-6 w-6 shrink-0 items-center justify-center rounded-sm border border-outline-variant/50 bg-surface-high/60 text-on-surface-variant/80">
                      <Icon name={row.icon} size={13} />
                    </span>
                    <span className="min-w-0 flex-1">
                      <span className="block text-[11px] font-medium text-on-surface">{row.label}</span>
                      <span className="flex items-center gap-1.5 text-[10px] text-on-surface-variant/60">
                        <span
                          className={cx(
                            "h-1 w-1 rounded-full",
                            state.tone === "success" ? "bg-success" : state.tone === "warning" ? "bg-warning" : state.tone === "cyan" ? "bg-primary" : "bg-outline",
                          )}
                        />
                        <span className="truncate">{state.value}</span>
                      </span>
                    </span>
                    <Icon name="chevron_right" size={13} className="shrink-0 text-outline transition-transform group-hover:translate-x-0.5 group-hover:text-primary" />
                  </button>
                );
              })}
            </div>
          </Panel>

          <Panel>
            <PanelHeader
              title="System readiness"
              hint={status.admin ? "Running with administrator rights." : "Some shell hooks need elevation."}
              icon="fact_check"
              action={<StatusDot tone={status.admin ? "success" : "warning"} pulse />}
            />
            <div className="space-y-1 p-2.5">
              {data.diagnostics.slice(0, 4).map((diagnostic) => (
                <div key={diagnostic.id} className="flex items-start gap-2 rounded-sm px-1.5 py-1.5">
                  <span
                    className={cx(
                      "mt-1 h-1.5 w-1.5 shrink-0 rounded-full",
                      diagnostic.status === "ready" ? "bg-success" : diagnostic.status === "warning" ? "bg-warning" : "bg-[#FF6B6B]",
                    )}
                  />
                  <div className="min-w-0 flex-1">
                    <p className="text-[11px] text-on-surface">{diagnostic.label}</p>
                    <p className="truncate text-[10px] text-on-surface-variant/55">{diagnostic.version ?? diagnostic.detail}</p>
                  </div>
                </div>
              ))}
            </div>
            <div className="border-t border-outline-variant/40 p-2.5">
              <Button size="sm" variant="outline" className="w-full" iconRight="arrow_forward" onClick={() => navigate("/setup")}>
                Open diagnostics
              </Button>
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Recent activity" icon="history" />
            <div className="p-3">
              {data.activity.length === 0 ? (
                <p className="text-[11px] leading-4 text-on-surface-variant/60">No Studio actions recorded yet. Applied changes will appear here.</p>
              ) : (
                <ol className="space-y-2.5">
                  {data.activity.slice(0, 5).map((entry, index) => (
                    <li key={`${entry.at}-${index}`} className="flex gap-2">
                      <span className="relative mt-1 flex h-2 w-2 shrink-0">
                        <span
                          className={cx(
                            "h-2 w-2 rounded-full",
                            entry.tone === "success" ? "bg-success/80" : entry.tone === "error" ? "bg-[#FF6B6B]" : "bg-primary/80",
                          )}
                        />
                        {index < Math.min(4, data.activity.length - 1) && <span className="absolute left-[3px] top-2.5 h-5 w-px bg-outline-variant/50" />}
                      </span>
                      <div className="min-w-0">
                        <p className="text-[10.5px] leading-4 text-on-surface-variant/80">{entry.text}</p>
                        <p className="font-mono text-[8px] uppercase tracking-[0.08em] text-outline/70">{formatRelative(entry.at)}</p>
                      </div>
                    </li>
                  ))}
                </ol>
              )}
            </div>
          </Panel>

          <div className="flex items-center justify-between rounded-md border border-outline-variant/50 bg-surface-low/40 px-3 py-2">
            <div className="flex items-center gap-2">
              <Icon name="storage" size={14} className="text-outline" />
              <div>
                <p className="font-mono text-[9px] uppercase tracking-[0.1em] text-outline">Studio storage</p>
                <p className="text-[10px] text-on-surface-variant/70">
                  {formatBytes(status.storage.libraryBytes)} used · {formatBytes(status.storage.freeBytes)} free
                </p>
              </div>
            </div>
            <Badge tone="muted">{status.arch}</Badge>
          </div>
        </aside>
      </div>
    </PageContainer>
  );
}

function SceneImage({ wallpaper }: { wallpaper: { thumb: string | null; title: string } }) {
  const src = fileUrl(wallpaper.thumb);
  return src ? (
    <img src={src} alt={wallpaper.title} className="h-full w-full object-cover transition duration-180 group-hover:scale-[1.03]" />
  ) : (
    <div className="h-full w-full bg-surface-high" />
  );
}
