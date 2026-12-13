import { useMemo, useRef, useState } from "react";
import { motion } from "motion/react";
import { useStudio } from "../state/studio";
import { PageContainer } from "../App";
import { PageHeader, Panel, PanelHeader, Divider, Field } from "../components/ui/Surface";
import { Button, IconButton } from "../components/ui/Button";
import { Badge, StatusDot } from "../components/ui/Feedback";
import { Segmented, Select, Slider, Toggle } from "../components/ui/Controls";
import { Icon } from "../components/ui/Icon";
import { DesktopPreview } from "../components/desktop/DesktopPreview";
import { useClock } from "../lib/hooks";
import { clamp, formatClock, formatDay, cx } from "../lib/utils";
import type { WidgetItem, WidgetSettings } from "../lib/types";

const stylePresets: Record<string, Omit<WidgetSettings, "style" | "fontUI" | "fontDisplay" | "clockFormat" | "dateFormat" | "systemDrive" | "dataDrive">> = {
  Signature: { corner: 12, opacity: 74, hideTags: false, hideAccent: false },
  Glass: { corner: 18, opacity: 48, hideTags: false, hideAccent: false },
  Minimal: { corner: 6, opacity: 66, hideTags: true, hideAccent: true },
  Neon: { corner: 4, opacity: 82, hideTags: false, hideAccent: false },
  Terminal: { corner: 0, opacity: 88, hideTags: false, hideAccent: false },
  Nordic: { corner: 10, opacity: 70, hideTags: true, hideAccent: false },
  Sakura: { corner: 22, opacity: 56, hideTags: true, hideAccent: false },
  Bold: { corner: 0, opacity: 94, hideTags: false, hideAccent: false },
};

const fontOptions = ["Segoe UI", "Segoe UI Semibold", "Segoe UI Light", "Segoe UI Black", "Bahnschrift", "Bahnschrift Light", "Consolas", "Cascadia Mono"];

function parseResolution(value: string): { width: number; height: number } {
  const match = /(\d+)\s*[×x]\s*(\d+)/.exec(value);
  return { width: match ? Number(match[1]) : 2560, height: match ? Number(match[2]) : 1440 };
}

function widgetIcon(id: string): string {
  const map: Record<string, string> = {
    Clock: "schedule",
    Date: "calendar_month",
    System: "monitor_heart",
    Player: "play_circle",
    Visualizer: "graphic_eq",
    Battery: "battery_full",
    Network: "lan",
    Volume: "volume_up",
    Drives: "hard_drive",
    Countdown: "timer",
    Notes: "sticky_note_2",
    Launcher: "apps",
  };
  return map[id] ?? "widgets";
}

function MiniWidget({ widget, accent }: { widget: WidgetItem; accent: string }) {
  const now = useClock(10_000);
  if (widget.id === "Clock") {
    return (
      <div className="text-right">
        <p className="font-display text-[17px] leading-none text-white/90">{formatClock(now)}</p>
        <p className="mt-0.5 font-mono text-[6.5px] uppercase tracking-[0.08em] text-white/45">{formatDay(now)}</p>
      </div>
    );
  }
  if (widget.id === "Visualizer") {
    return (
      <div className="flex h-6 items-end gap-[2px]">
        {[40, 70, 30, 82, 55, 90, 44, 66, 35, 74].map((height, i) => (
          <span key={i} className="w-[2px] rounded-sm" style={{ height: `${height * 0.22}px`, background: accent }} />
        ))}
      </div>
    );
  }
  if (widget.id === "System") {
    return (
      <div>
        <p className="font-mono text-[6.5px] uppercase tracking-[0.1em] text-white/45">System</p>
        <div className="mt-1 flex items-end gap-[2px]">
          {[35, 65, 48, 80].map((height, i) => (
            <span key={i} className="w-1 rounded-sm" style={{ height: `${height * 0.18}px`, background: accent }} />
          ))}
        </div>
      </div>
    );
  }
  return (
    <div className="flex items-center gap-1.5">
      <Icon name={widgetIcon(widget.id)} size={13} style={{ color: accent }} />
      <div className="min-w-0">
        <p className="truncate text-[8px] font-medium text-white/80">{widget.name}</p>
        <p className="font-mono text-[6px] uppercase tracking-[0.08em] text-white/35">{widget.runtime === "native" ? "ShellHost" : "Rainmeter"}</p>
      </div>
    </div>
  );
}

export function WidgetStudioPage() {
  const data = useStudio((state) => state.data)!;
  const execute = useStudio((state) => state.execute);
  const toast = useStudio((state) => state.toast);
  const { widgets, widgetSettings, themes, settings, wallpapers, status, shell } = data;
  const accent = themes.find((theme) => theme.name === settings.theme)?.accent ?? "#22D3EE";
  const activeWallpaper = wallpapers.find((item) => item.applied) ?? wallpapers[0] ?? null;
  const screen = parseResolution(status.resolution);
  const canvasRef = useRef<HTMLDivElement>(null);
  const [positions, setPositions] = useState<Record<string, { x: number; y: number }>>({});
  const [selectedId, setSelectedId] = useState<string>(widgets.find((widget) => widget.enabled)?.id ?? widgets[0]?.id ?? "Clock");
  const [style, setStyle] = useState(widgetSettings.style || "Signature");
  const [corner, setCorner] = useState(widgetSettings.corner);
  const [opacity, setOpacity] = useState(widgetSettings.opacity);
  const [hideTags, setHideTags] = useState(widgetSettings.hideTags);
  const [hideAccent, setHideAccent] = useState(widgetSettings.hideAccent);
  const [fontUI, setFontUI] = useState(widgetSettings.fontUI);
  const [fontDisplay, setFontDisplay] = useState(widgetSettings.fontDisplay);
  const [clockFormat, setClockFormat] = useState(widgetSettings.clockFormat);
  const [dateFormat, setDateFormat] = useState(widgetSettings.dateFormat);
  const [applying, setApplying] = useState(false);
  const [busyWidget, setBusyWidget] = useState<string | null>(null);

  const enabled = widgets.filter((widget) => widget.enabled);
  const selected = widgets.find((widget) => widget.id === selectedId) ?? widgets[0];

  const fallbackPositions = useMemo(() => {
    const map: Record<string, { x: number; y: number }> = {};
    widgets.forEach((widget, index) => {
      if (widget.x > 0 || widget.y > 0) return;
      map[widget.id] = { x: Math.round(screen.width * 0.62), y: Math.round(screen.height * (0.12 + index * 0.12)) };
    });
    return map;
  }, [widgets, screen.width, screen.height]);
  const posFor = (widget: WidgetItem) => positions[widget.id] ?? fallbackPositions[widget.id] ?? { x: widget.x, y: widget.y };

  const applyPreset = (name: string) => {
    setStyle(name);
    const preset = stylePresets[name];
    if (preset) {
      setCorner(preset.corner);
      setOpacity(preset.opacity);
      setHideTags(preset.hideTags);
      setHideAccent(preset.hideAccent);
    }
  };

  const applySettings = async () => {
    setApplying(true);
    await execute(
      "widgets_apply",
      { style, corner, opacity, hideTags, hideAccent, fontUI, fontDisplay, clockFormat, dateFormat },
      { success: "Widget style applied to Rainmeter" },
    );
    setApplying(false);
  };

  const toggleWidget = async (widget: WidgetItem, enabledNext: boolean) => {
    setBusyWidget(widget.id);
    const result = await execute<{ native?: boolean; warning?: string | null }>(
      "widgets_toggle",
      { id: widget.id, enabled: enabledNext },
      { refresh: true },
    );
    if (result?.warning) toast(`${widget.name} used a fallback`, "info", result.warning);
    else toast(`${widget.name} ${enabledNext ? "enabled" : "disabled"}`, "success", result?.native ? "Native ShellHost module updated." : "Rainmeter skin updated.");
    setBusyWidget(null);
  };

  const savePosition = async (widget: WidgetItem, x: number, y: number) => {
    setPositions((current) => ({ ...current, [widget.id]: { x, y } }));
    await execute("widget_position", { id: widget.id, x, y }, { refresh: false, silent: true });
    toast(`${widget.name} moved`, "success", `${Math.round(x)}, ${Math.round(y)} px`);
  };

  const nudge = (dx: number, dy: number) => {
    if (!selected) return;
    const current = posFor(selected);
    const next = {
      x: clamp(current.x + dx, 0, screen.width - 120),
      y: clamp(current.y + dy, 0, screen.height - 80),
    };
    savePosition(selected, next.x, next.y);
  };

  const onDragEnd = (widget: WidgetItem, offset: { x: number; y: number }) => {
    const node = canvasRef.current;
    if (!node) return;
    const rect = node.getBoundingClientRect();
    const scaleX = rect.width / screen.width;
    const scaleY = rect.height / screen.height;
    const current = posFor(widget);
    const next = {
      x: clamp(Math.round(current.x + offset.x / Math.max(scaleX, 0.01)), 0, screen.width - 120),
      y: clamp(Math.round(current.y + offset.y / Math.max(scaleY, 0.01)), 0, screen.height - 80),
    };
    savePosition(widget, next.x, next.y);
  };

  return (
    <PageContainer>
      <PageHeader
        eyebrow={
          <>
            <StatusDot tone={status.rainmeter.installed ? (status.rainmeter.running ? "success" : "warning") : "danger"} pulse={status.rainmeter.running} />
            {enabled.length} of {widgets.length} widgets enabled
          </>
        }
        title="Widget Studio"
        description="Now Playing and Spectrum run in ShellHost; the remaining widgets are Rainmeter skins. Drag positions, toggle modules, and write the shared style every widget reads."
        actions={
          <>
            <Button icon="open_in_new" onClick={() => execute("open_target", { target: status.rainmeter.path ?? "" }, { success: "Opening Rainmeter", refresh: false })} disabled={!status.rainmeter.path}>
              Open Rainmeter
            </Button>
            <Button icon="refresh" onClick={() => execute("rainmeter_refresh", {}, { success: "Rainmeter refreshed" })} disabled={!status.rainmeter.running}>
              Refresh skins
            </Button>
            <Button variant="primary" icon="check" loading={applying} onClick={applySettings} disabled={!status.rainmeter.installed}>
              Apply style
            </Button>
          </>
        }
      />

      {!status.rainmeter.installed && (
        <div className="mt-4 flex items-start gap-2.5 rounded-md border border-warning/30 bg-warning/[0.06] px-3.5 py-2.5">
          <Icon name="warning" size={17} className="mt-0.5 text-warning" />
          <div>
            <p className="text-title-sm text-tertiary">Rainmeter is not installed</p>
            <p className="mt-0.5 text-[11px] text-on-surface-variant/70">Widget toggles, positioning, and style writes are disabled. The preview remains available.</p>
          </div>
        </div>
      )}

      <div className="mt-4 grid gap-4 xl:grid-cols-[minmax(0,1fr)_330px]">
        <div className="min-w-0 space-y-4">
          <Panel className="overflow-hidden">
            <PanelHeader
              title="Desktop composition"
              hint="Drag an enabled widget to write native ShellHost positions or Rainmeter WindowX / WindowY values."
              icon="dashboard_customize"
              action={<Badge tone="cyan">{enabled.length} live</Badge>}
            />
            <div className="bg-[radial-gradient(circle_at_50%_20%,#102028_0%,#080D0F_70%)] p-3">
              <div ref={canvasRef} className="relative">
                <DesktopPreview
                  wallpaper={activeWallpaper}
                  accent={accent}
                  resolution={status.resolution}
                  taskbar={{ enabled: true, style: "acrylic", alignment: "center", color: accent, showSearch: false, showWidgets: false }}
                  widgets={{ enabled: false }}
                  hud={false}
                />
                {enabled.map((widget) => {
                  const position = posFor(widget);
                  const left = `${(position.x / screen.width) * 100}%`;
                  const top = `${(position.y / screen.height) * 100}%`;
                  return (
                    <motion.div
                      key={`${widget.id}-${position.x}-${position.y}`}
                      drag={status.rainmeter.installed}
                      dragMomentum={false}
                      dragElastic={0}
                      onDragEnd={(_, info) => onDragEnd(widget, info.offset)}
                      onClick={() => setSelectedId(widget.id)}
                      className={cx(
                        "absolute z-20 cursor-grab rounded-sm border bg-black/45 px-2 py-1.5 backdrop-blur-md active:cursor-grabbing",
                        selected?.id === widget.id ? "border-primary/70 shadow-glow" : "border-white/10 hover:border-white/30",
                      )}
                      style={{ left, top, minWidth: widget.id === "Clock" ? 74 : 96 }}
                      whileTap={{ cursor: "grabbing" }}
                    >
                      <MiniWidget widget={widget} accent={accent} />
                      <span className="absolute -left-1 -top-1 h-1.5 w-1.5 rounded-full border border-black/50" style={{ background: accent }} />
                    </motion.div>
                  );
                })}
              </div>
            </div>
            <div className="flex flex-wrap items-center justify-between gap-2 border-t border-outline-variant/40 px-3 py-2.5">
              <p className="font-mono text-[9px] text-outline">
                {selected ? `${selected.name} · ${Math.round(posFor(selected).x)}, ${Math.round(posFor(selected).y)} px` : "No widget selected"}
              </p>
              <div className="flex items-center gap-0.5">
                <IconButton icon="arrow_back" label="Nudge left 8 px" size={14} disabled={!selected || !status.rainmeter.installed} onClick={() => nudge(-8, 0)} />
                <IconButton icon="arrow_upward" label="Nudge up 8 px" size={14} disabled={!selected || !status.rainmeter.installed} onClick={() => nudge(0, -8)} />
                <IconButton icon="arrow_downward" label="Nudge down 8 px" size={14} disabled={!selected || !status.rainmeter.installed} onClick={() => nudge(0, 8)} />
                <IconButton icon="arrow_forward" label="Nudge right 8 px" size={14} disabled={!selected || !status.rainmeter.installed} onClick={() => nudge(8, 0)} />
              </div>
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Widget style" hint="Shared variables written to @Resources\\Options.inc and widgets.json." icon="style" />
            <div className="grid grid-cols-2 gap-2 p-3 sm:grid-cols-4">
              {Object.keys(stylePresets).map((name) => (
                <button
                  key={name}
                  type="button"
                  onClick={() => applyPreset(name)}
                  aria-pressed={style === name}
                  className={cx(
                    "focus-ring rounded-md border p-2 text-left transition",
                    style === name ? "border-primary/60 bg-primary/[0.06] shadow-glow" : "border-outline-variant/60 bg-surface-lowest/40 hover:border-primary/30",
                  )}
                >
                  <div className="mb-1.5 flex items-center justify-between">
                    <span className="text-[11px] font-semibold text-on-surface">{name}</span>
                    {style === name && <Icon name="check_circle" size={12} className="text-primary" filled />}
                  </div>
                  <div className="flex gap-0.5">
                    {[0.35, 0.55, 0.75, 0.95].map((alpha, i) => (
                      <span key={i} className="h-3 flex-1 rounded-[1px]" style={{ background: `${accent}${Math.round(alpha * 255).toString(16).padStart(2, "0")}` }} />
                    ))}
                  </div>
                </button>
              ))}
            </div>
            <Divider />
            <div className="grid gap-4 p-3 sm:grid-cols-2">
              <Slider label="Corner radius" value={corner} min={0} max={24} onChange={setCorner} format={(value) => `${value} px`} />
              <Slider label="Panel opacity" value={opacity} min={18} max={100} onChange={setOpacity} format={(value) => `${value}%`} />
              <Field label="UI font">
                <Select value={fontUI} onChange={(event) => setFontUI(event.target.value)}>
                  {Array.from(new Set([fontUI, ...fontOptions])).map((font) => <option key={font} value={font}>{font}</option>)}
                </Select>
              </Field>
              <Field label="Display font">
                <Select value={fontDisplay} onChange={(event) => setFontDisplay(event.target.value)}>
                  {Array.from(new Set([fontDisplay, ...fontOptions])).map((font) => <option key={font} value={font}>{font}</option>)}
                </Select>
              </Field>
              <Field label="Clock format">
                <Segmented
                  label="Clock format"
                  value={clockFormat}
                  onChange={setClockFormat}
                  options={[{ value: "24h", label: "24-hour" }, { value: "12h", label: "12-hour" }]}
                />
              </Field>
              <Field label="Date format">
                <Segmented
                  label="Date format"
                  value={dateFormat}
                  onChange={setDateFormat}
                  options={[{ value: "long", label: "Long" }, { value: "short", label: "Short" }]}
                />
              </Field>
            </div>
            <div className="grid gap-2 border-t border-outline-variant/40 px-3 py-2.5 sm:grid-cols-2">
              <label className="flex items-center justify-between gap-3 rounded-sm border border-outline-variant/40 px-2.5 py-2">
                <span className="text-[11px] text-on-surface-variant">Hide widget tags</span>
                <Toggle label="Hide widget tags" checked={hideTags} onChange={setHideTags} />
              </label>
              <label className="flex items-center justify-between gap-3 rounded-sm border border-outline-variant/40 px-2.5 py-2">
                <span className="text-[11px] text-on-surface-variant">Hide accent bars</span>
                <Toggle label="Hide accent bars" checked={hideAccent} onChange={setHideAccent} />
              </label>
            </div>
          </Panel>
        </div>

        <aside className="space-y-3">
          <Panel>
            <PanelHeader
              title="Widget set"
              hint="Now Playing and Spectrum run in ShellHost; the rest use Rainmeter."
              icon="checklist"
              action={<Badge tone="muted">{enabled.length}/{widgets.length}</Badge>}
            />
            <div className="scroll-area max-h-[380px] divide-y divide-outline-variant/30">
              {widgets.map((widget) => (
                <div
                  key={widget.id}
                  className={cx("flex items-center gap-2 px-3 py-2 transition", selected?.id === widget.id ? "bg-primary/[0.06]" : "hover:bg-surface-high/30")}
                >
                  <button type="button" onClick={() => setSelectedId(widget.id)} className="flex min-w-0 flex-1 items-center gap-2 text-left">
                    <span className={cx("flex h-6 w-6 shrink-0 items-center justify-center rounded-sm border", widget.enabled ? "border-primary/25 bg-primary/10 text-primary" : "border-outline-variant/50 bg-surface-high/50 text-outline")}>
                      <Icon name={widgetIcon(widget.id)} size={13} />
                    </span>
                    <span className="min-w-0">
                      <span className="block truncate text-[11px] text-on-surface">{widget.name}</span>
                      <span className="block truncate text-[9px] text-outline">
                        {widget.runtime === "native"
                          ? widget.warning ?? (widget.active ? "Native · live" : widget.enabled ? "Native · enabled" : "Native · hidden")
                          : widget.active
                            ? "Active in Rainmeter"
                            : widget.enabled
                              ? "Enabled"
                              : "Hidden"}
                      </span>
                    </span>
                  </button>
                  <Toggle
                    label={`Toggle ${widget.name}`}
                    checked={widget.enabled}
                    disabled={(widget.runtime === "native" ? !shell.available : !status.rainmeter.installed) || busyWidget === widget.id}
                    onChange={(value) => toggleWidget(widget, value)}
                  />
                </div>
              ))}
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Selected widget" hint={selected?.description ?? "Choose a widget on the canvas."} icon="ads_click" />
            <div className="p-3">
              {selected ? (
                <>
                  <div className="flex items-center gap-2">
                    <span className="flex h-8 w-8 items-center justify-center rounded-sm border border-primary/25 bg-primary/10 text-primary">
                      <Icon name={widgetIcon(selected.id)} size={16} />
                    </span>
                    <div className="min-w-0 flex-1">
                      <p className="truncate text-title-sm text-on-surface">{selected.name}</p>
                      <p className="font-mono text-[9px] text-outline">
                        {selected.category} · {selected.runtime === "native" ? "ShellHost" : "Rainmeter"} · {selected.enabled ? "Enabled" : "Hidden"}
                      </p>
                    </div>
                    <Badge tone={selected.active ? "success" : "muted"} dot={selected.active}>{selected.active ? "Live" : "Idle"}</Badge>
                  </div>
                  <div className="mt-3 grid grid-cols-2 gap-2">
                    <div className="rounded-sm border border-outline-variant/40 bg-surface-lowest/40 px-2 py-1.5">
                      <p className="font-mono text-[8px] uppercase tracking-[0.1em] text-outline">Window X</p>
                      <p className="font-mono text-[12px] text-on-surface">{Math.round(posFor(selected).x)}</p>
                    </div>
                    <div className="rounded-sm border border-outline-variant/40 bg-surface-lowest/40 px-2 py-1.5">
                      <p className="font-mono text-[8px] uppercase tracking-[0.1em] text-outline">Window Y</p>
                      <p className="font-mono text-[12px] text-on-surface">{Math.round(posFor(selected).y)}</p>
                    </div>
                  </div>
                  <p className="mt-2 text-[10px] leading-4 text-on-surface-variant/60">
                    Drag the widget on the canvas or use the nudge controls. Studio writes the pixel position into Rainmeter.ini and calls !Move.
                  </p>
                </>
              ) : (
                <p className="text-[11px] text-outline">Select a widget to inspect its position.</p>
              )}
            </div>
          </Panel>

          <Panel>
            <PanelHeader title="Rainmeter" hint="Engine and skin folder status." icon="sensors" action={<StatusDot tone={status.rainmeter.running ? "success" : status.rainmeter.installed ? "warning" : "danger"} pulse={status.rainmeter.running} />} />
            <div className="space-y-2 p-3 text-[11px]">
              {[
                ["Installed", status.rainmeter.installed ? "Yes" : "No"],
                ["Process", status.rainmeter.running ? "Running" : "Stopped"],
                ["Version", status.rainmeter.version ?? "Unknown"],
                ["Skin folder", "Documents\\Rainmeter\\Skins\\Mavuika"],
              ].map(([label, value]) => (
                <div key={label} className="flex items-center justify-between gap-2 border-b border-outline-variant/30 pb-1.5 last:border-0">
                  <span className="text-outline">{label}</span>
                  <span className="max-w-[180px] truncate text-right text-on-surface-variant">{value}</span>
                </div>
              ))}
              <div className="grid grid-cols-2 gap-2 pt-1">
                <Button size="sm" icon="folder_open" onClick={() => execute("open_path", { path: "C:\\Users\\Administrator\\Documents\\Rainmeter\\Skins\\Mavuika" }, { success: "Opened skin folder" })}>Skins</Button>
                <Button size="sm" icon="play_arrow" disabled={!status.rainmeter.path} onClick={() => execute("open_target", { target: status.rainmeter.path ?? "" }, { refresh: false })}>Launch</Button>
              </div>
            </div>
          </Panel>

          <div className="rounded-md border border-outline-variant/50 bg-surface-low/40 p-3">
            <div className="flex items-start gap-2">
              <Icon name="info" size={14} className="mt-0.5 text-outline" />
              <p className="text-[10px] leading-4 text-on-surface-variant/60">
                Widgets read shared variables from <span className="font-mono">Options.inc</span> on every refresh. A toggle only reports success after Rainmeter accepts the skin command.
              </p>
            </div>
          </div>
        </aside>
      </div>
    </PageContainer>
  );
}
